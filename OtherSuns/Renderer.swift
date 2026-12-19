import OrreryKit
import SwiftUI

/// Draws one frame from a snapshot. The thousands of galaxy stars are flat dots batched into one path
/// per colour and opacity level; with Realism on, a soft glow sits under only the brightest handful.
struct Renderer {
    let galaxy: Galaxy
    let snap: Snapshot
    let viewport: Viewport
    /// The Realism preference: real brightness and size at true scale, instead of the classic dots.
    var realism = false

    /// Opacity levels the galaxy dots are batched into, roughly geometric so Realism's faint end keeps
    /// its ratios. A dot is drawn at the nearest level (by ratio, so the thresholds are the levels'
    /// geometric means); the lowest level is the faintest anything is drawn, never quite nothing.
    private static let opacityLevels = [0.01, 0.03, 0.08, 0.16, 0.32, 0.55, 0.8, 1.0]
    private static let opacityThresholds = zip(opacityLevels, opacityLevels.dropFirst()).map { ($0 * $1).squareRoot() }
    /// At most this many stars get a glow: those with the smallest apparent magnitudes among the dots
    /// at least 4.5 points wide.
    private static let maxGlows = 24

    /// Returns how many galaxy stars it drew.
    @discardableResult
    func draw(_ ctx: inout GraphicsContext) -> Int {
        switch snap.place {
        case .roam: return drawGalaxy(&ctx, circling: nil)
        case .locked(let id, let camera): return drawGalaxy(&ctx, circling: (id, camera))
        case .system(_, let planet, _):
            if let view = galaxy.planetView(snap, viewport) { drawPlanetView(&ctx, view) }
            else { drawSystem(&ctx, selected: planet) }
            return 0
        }
    }

    private func drawGalaxy(_ ctx: inout GraphicsContext, circling: (id: Star.ID, camera: Camera)?) -> Int {
        let stars = galaxy.catalog.stars, scale = snap.place.scale
        let focal = min(viewport.width, viewport.height) * 0.95
        // One path per colour and opacity level: a few dozen paths, never one per star.
        var paths: [UInt64: Path] = [:], drawn = 0
        let thresholds = Self.opacityThresholds // hoisted: a static read per star costs a lazy-init check
        let real = realism && scale == .real // only real starlight glows; the classic dots never did
        var glows: [(magnitude: Double, at: CGPoint, diameter: Double, color: UInt32, opacity: Double)] = []
        galaxy.forEachDot(snap, viewport, skipping: circling.flatMap { galaxy.index(of: $0.id) }) { i, p in
            // Colour by planets, as the web app: turquoise with planets, purple with none known, in place of temperature.
            let color = snap.tint ? (stars[i].planets.isEmpty ? 0x8B5CF6 : 0x19E3D0) : starColor(teff: stars[i].teff)
            // Realism off: main's classic dot, unchanged. On: brightness and size from the eye (#20).
            let x = (p.x - viewport.width / 2) / focal, y = (p.y - viewport.height / 2) / focal
            let dot = galaxyDot(stars[i], depth: p.z, offset: x * x + y * y, focal: focal, scale: scale, realism: realism)
            let diameter = dot.diameter, opacity = dot.opacity
            if real, diameter >= 4.5 { glows.append((dot.magnitude, CGPoint(x: p.x, y: p.y), diameter, color, opacity)) }
            var level = 0
            while level < thresholds.count, opacity >= thresholds[level] { level += 1 }
            let key = UInt64(color) << 3 | UInt64(level) // colour and level both live in the key, so one lookup per star
            paths[key, default: Path()].addEllipse(in: CGRect(x: p.x - diameter / 2, y: p.y - diameter / 2, width: diameter, height: diameter))
            drawn += 1
        }
        var sky = ctx
        sky.opacity = circling == nil ? 1 : 0.45 // the circled star stands out
        // Glows first, under the dots, brightest handful only.
        for glow in glows.sorted(by: { $0.magnitude < $1.magnitude }).prefix(Self.maxGlows) {
            let r = glow.diameter * 2.2
            let fade = Gradient(stops: [.init(color: Color(hex: glow.color).opacity(0.35 * glow.opacity), location: 0),
                                        .init(color: Color(hex: glow.color).opacity(0), location: 1)])
            sky.fill(Path(ellipseIn: CGRect(x: glow.at.x - r, y: glow.at.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(fade, center: glow.at, startRadius: 0, endRadius: r))
        }
        for (key, path) in paths {
            sky.fill(path, with: .color(Color(hex: UInt32(key >> 3), opacity: Self.opacityLevels[Int(key & 7)])))
        }

        // In free roam, a star passed close enough shows its orbits, drawn as the locked view draws its star's.
        let flybys = circling == nil ? galaxy.flybys(snap, viewport) : []
        for layout in flybys { drawFocus(&ctx, layout, camera: nil) }
        if let circling, let layout = galaxy.focus(snap, viewport) { drawFocus(&ctx, layout, camera: circling.camera) }
        if circling?.id != "Sun", !flybys.contains(where: { $0.star.id == "Sun" }),
           let sun = snap.place.project(.zero, viewport) {
            let at = CGPoint(x: sun.x, y: sun.y)
            ctx.stroke(Path(ellipseIn: CGRect(x: at.x - 7, y: at.y - 7, width: 14, height: 14)), with: .color(Theme.pink))
            label(&ctx, "Sun (you)", at: CGPoint(x: at.x + 11, y: at.y), anchor: .leading, color: Theme.pink, backed: true)
        }
        return drawn
    }

    /// `camera` is the locked view's; nil for a star passed in free roam, whose dot and name fade with its orbits
    /// and which has no "Tap to open" (a tap there flies to it, as for any star in free roam).
    private func drawFocus(_ ctx: inout GraphicsContext, _ layout: FocusLayout, camera: Camera?) {
        let center = CGPoint(x: layout.center.x, y: layout.center.y), r = layout.radius
        if layout.alpha > 0 {
            var orbits = ctx
            orbits.opacity = layout.alpha
            if camera?.scale == .compressed { // enlarged orbits cover real stars, so dim those behind them
                let shade = Gradient(stops: [.init(color: Theme.void.opacity(0.9), location: 0.75), .init(color: Theme.void.opacity(0), location: 1)])
                orbits.fill(Path(ellipseIn: CGRect(x: center.x - r * 1.25, y: center.y - r * 1.25, width: r * 2.5, height: r * 2.5)),
                            with: .radialGradient(shade, center: center, startRadius: 0, endRadius: r * 1.25))
            }
            drawOrbits(&orbits, layout.warp, layout.star, layout.marks, selected: nil, zoneLimit: 1.5)
        }
        var rest = ctx
        if camera == nil { rest.opacity = layout.alpha }
        dot(&rest, at: center, diameter: 9, color: Color(hex: starColor(teff: layout.star.teff)))
        // The name only: "Tap to open" under it is a real button over the sky (SkyView's OpenButton), in the
        // layout's open box, so what is drawn is what is tappable.
        label(&rest, layout.star.name, at: CGPoint(x: layout.nameAt.x, y: layout.nameAt.y), anchor: .top, color: Theme.ink)
    }

    private func drawSystem(_ ctx: inout GraphicsContext, selected: Planet.ID?) {
        guard let system = galaxy.system(snap, viewport) else { return }
        drawOrbits(&ctx, system.warp, system.star, system.marks, selected: selected, zoneLimit: .infinity)
        let center = CGPoint(x: viewport.systemCenter.x, y: viewport.systemCenter.y)
        dot(&ctx, at: center, diameter: 12, color: Color(hex: starColor(teff: system.star.teff)))
        if system.marks.isEmpty {
            let note = system.star.planets.isEmpty ? "No planets are known around this star." : "No planet here has a measured orbit."
            label(&ctx, note, at: CGPoint(x: center.x, y: center.y - 40), anchor: .bottom, color: Theme.dim)
        }
        if system.star.name != "Sun" {
            // Other systems are drawn face-on as seen from Earth; seen from the other side, Earth is below.
            let flipped = cos(snap.tilt) < 0
            label(&ctx, flipped ? "↓ toward Earth" : "↑ toward Earth",
                  at: CGPoint(x: center.x, y: flipped ? viewport.height - viewport.bottom - 12 : viewport.top + 64),
                  anchor: flipped ? .bottom : .top, color: Theme.dim)
        }
    }

    private func drawOrbits(_ ctx: inout GraphicsContext, _ warp: Warp, _ star: Star, _ marks: [PlanetMark],
                            selected: Planet.ID?, zoneLimit: Double) {
        let point = { (p: SIMD2<Double>) in CGPoint(x: p.x, y: p.y) }
        if let zone = warp.zone(of: star, limit: zoneLimit) {
            var band = Path()
            band.addLines(zone.outer.map(point)); band.closeSubpath()
            band.addLines(zone.inner.map(point)); band.closeSubpath()
            ctx.fill(band, with: .color(Theme.zone), style: FillStyle(eoFill: true))
        }
        for mark in marks {
            var line = Path()
            line.addLines(mark.path.map(point))
            let picked = mark.planet.id == selected
            ctx.stroke(line, with: .color(picked ? Theme.pink : Theme.orbit),
                       style: StrokeStyle(lineWidth: picked ? 1.5 : 1, dash: mark.dashed ? [4, 5] : []))
        }
        // Labels are colored per planet (#37) so overlapping names can be told apart, and where they
        // collide the nearest planet's label stays legible while the ones behind it dim. A handful of
        // labels per system, so each is resolved and measured per frame and the same resolved text is
        // drawn; measuring per frame also keeps the size right when the caption font changes.
        let colors = planetLabelColors(marks.map(\.planet.name))
        let labels = marks.enumerated().map { index, mark in
            let resolved = ctx.resolve(Text(mark.planet.shortName).font(.caption.weight(.medium))
                .foregroundStyle(Color(hex: colors[index])))
            let size = resolved.measure(in: CGSize(width: 400, height: 100))
            // Beside the dot, on the left when the right would run off the screen and the left fits.
            let right = mark.at.x + mark.radius + 4, left = mark.at.x - mark.radius - 4
            let flipped = right + size.width > viewport.width - 4 && left - size.width >= 4
            let at = CGPoint(x: flipped ? left : right, y: mark.at.y)
            let rect = LabelRect(x: flipped ? left - size.width : right, y: mark.at.y - size.height / 2,
                                 width: size.width, height: size.height)
            return (resolved: resolved, at: at, anchor: flipped ? UnitPoint.trailing : .leading, rect: rect)
        }
        let depths = marks.map(\.depth)
        let picked = marks.firstIndex { $0.planet.id == selected }
        let opacities = planetLabelOpacities(rects: labels.map(\.rect), depths: depths, selected: picked)
        // Back to front, so the nearest label is painted last and sits on top of the dimmed ones.
        for index in planetLabelOrder(depths: depths, selected: picked).reversed() {
            let mark = marks[index]
            dot(&ctx, at: point(mark.at), diameter: mark.radius * 2, color: Color(hex: mark.color))
            var labelCtx = ctx
            labelCtx.opacity *= opacities[index]
            labelCtx.draw(labels[index].resolved, at: labels[index].at, anchor: labels[index].anchor)
        }
    }

    /// A planet's own view (#46): the planet centred and named, its moons enlarged
    /// around it, and no other planets' orbits. The centre holds still as the clock
    /// runs — the view follows the planet — while the moons move around it.
    private func drawPlanetView(_ ctx: inout GraphicsContext, _ view: PlanetViewLayout) {
        drawMoons(&ctx, view.marks)
        let center = CGPoint(x: view.center.x, y: view.center.y)
        dot(&ctx, at: center, diameter: view.planetRadius * 2, color: Color(hex: view.color))
        label(&ctx, view.planet.name, at: CGPoint(x: center.x, y: center.y - view.planetRadius - 6),
              anchor: .bottom, color: Theme.ink)
    }

    /// The centred planet's moons (#46), enlarged around it on the log scale
    /// MoonOrbit lays out. Orbit lines first, then dots and the largest moons' names
    /// in the planet-label palette, dimmed where they collide as planet labels are.
    private func drawMoons(_ ctx: inout GraphicsContext, _ marks: [MoonMark]) {
        guard !marks.isEmpty else { return }
        for mark in marks where mark.showsOrbit {
            var line = Path()
            line.addLines(mark.path.map { CGPoint(x: $0.x, y: $0.y) })
            let picked = mark.moon.code == snap.selectedMoon
            ctx.stroke(line, with: .color(picked ? Theme.pink : Theme.orbit.opacity(0.55)),
                       style: StrokeStyle(lineWidth: picked ? 1.5 : 1))
        }
        let named = marks.filter(\.labelled)
        let colors = planetLabelColors(named.map(\.moon.name))
        let labels = named.enumerated().map { index, mark in
            let resolved = ctx.resolve(Text(mark.moon.name).font(.caption.weight(.medium))
                .foregroundStyle(Color(hex: colors[index])))
            let size = resolved.measure(in: CGSize(width: 400, height: 100))
            let right = mark.at.x + mark.radius + 3, left = mark.at.x - mark.radius - 3
            let flipped = right + size.width > viewport.width - 4 && left - size.width >= 4
            return (resolved: resolved, at: CGPoint(x: flipped ? left : right, y: mark.at.y),
                    anchor: flipped ? UnitPoint.trailing : .leading,
                    rect: LabelRect(x: flipped ? left - size.width : right, y: mark.at.y - size.height / 2,
                                    width: size.width, height: size.height))
        }
        let depths = named.map(\.depth)
        let picked = named.firstIndex { $0.moon.code == snap.selectedMoon }
        let opacities = planetLabelOpacities(rects: labels.map(\.rect), depths: depths, selected: picked)
        for mark in marks {
            dot(&ctx, at: CGPoint(x: mark.at.x, y: mark.at.y), diameter: mark.radius * 2,
                color: mark.labelled ? Theme.ink : Theme.dim.opacity(0.7))
            if mark.moon.code == snap.selectedMoon {
                let r = mark.radius + 4
                ctx.stroke(Path(ellipseIn: CGRect(x: mark.at.x - r, y: mark.at.y - r, width: r * 2, height: r * 2)),
                           with: .color(Theme.pink), style: StrokeStyle(lineWidth: 1.5))
            }
        }
        for index in planetLabelOrder(depths: depths, selected: picked).reversed() {
            var labelCtx = ctx
            labelCtx.opacity *= opacities[index]
            labelCtx.draw(labels[index].resolved, at: labels[index].at, anchor: labels[index].anchor)
        }
    }

    private func dot(_ ctx: inout GraphicsContext, at p: CGPoint, diameter d: Double, color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(color))
    }

    private func label(_ ctx: inout GraphicsContext, _ text: String, at p: CGPoint, anchor: UnitPoint, color: Color, backed: Bool = false) {
        let resolved = ctx.resolve(Text(text).font(.caption.weight(.medium)).foregroundStyle(color))
        if backed {
            let size = resolved.measure(in: CGSize(width: 400, height: 100))
            let box = CGRect(x: p.x - anchor.x * size.width - 4, y: p.y - anchor.y * size.height - 2, width: size.width + 8, height: size.height + 4)
            ctx.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(Theme.void.opacity(0.85)))
        }
        ctx.draw(resolved, at: p, anchor: anchor)
    }
}
