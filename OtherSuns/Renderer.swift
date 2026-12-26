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
    /// The party look, whole or in part; nil for the calm one.
    var party: Party?
    /// Last frame's planet-view label sides, so names keep their side instead of
    /// jumping about as the clock runs. Held by SkyView across frames.
    var labelMemory: LabelHistoryMemory?

    /// Opacity levels the galaxy dots are batched into, roughly geometric so Realism's faint end keeps
    /// its ratios. A dot is drawn at the nearest level (by ratio, so the thresholds are the levels'
    /// geometric means); the lowest level is the faintest anything is drawn, never quite nothing.
    private static let opacityLevels = [0.01, 0.03, 0.08, 0.16, 0.32, 0.55, 0.8, 1.0]
    private static let opacityThresholds = zip(opacityLevels, opacityLevels.dropFirst()).map { ($0 * $1).squareRoot() }
    /// At most this many stars get a glow: those with the smallest apparent magnitudes among the dots
    /// at least 4.5 points wide.
    private static let maxGlows = 24

    /// Returns how many galaxy stars it drew.
    @MainActor @discardableResult
    func draw(_ ctx: inout GraphicsContext) -> Int {
        switch snap.place {
        case .roam: return drawGalaxy(&ctx, circling: nil)
        case .locked(let id, let camera): return drawGalaxy(&ctx, circling: (id, camera))
        case .system(_, let planet, _):
            drawBackdrop(&ctx)
            if let view = galaxy.planetView(snap, viewport) { drawPlanetView(&ctx, view) }
            else { drawSystem(&ctx, selected: planet) }
            return 0
        }
    }

    @MainActor private func drawGalaxy(_ ctx: inout GraphicsContext, circling: (id: Star.ID, camera: Camera)?) -> Int {
        let stars = galaxy.catalog.stars, scale = snap.place.scale
        let focal = min(viewport.width, viewport.height) * 0.95
        // One path per colour and opacity level: a few dozen paths, never one per star.
        var paths: [UInt64: Path] = [:], drawn = 0
        let thresholds = Self.opacityThresholds // hoisted: a static read per star costs a lazy-init check
        let real = realism && scale == .real // only real starlight glows; the classic dots never did
        var glows: [(magnitude: Double, at: CGPoint, diameter: Double, color: UInt32, opacity: Double)] = []
        let clouds = Set((["Andromeda"] + Andromeda.satellites.keys).filter { galaxy.drawsAsCloud($0, snap) }.compactMap(galaxy.index(of:)))
        var brightest: [(magnitude: Double, at: CGPoint, color: UInt32, group: Int)] = []
        galaxy.forEachDot(snap, viewport, skipping: circling.flatMap { galaxy.index(of: $0.id) }) { i, p in
            if clouds.contains(i) { return }
            let scrambled = party == nil ? nil : Party.star(i), confetti = party?.effects.contains(.confetti) == true ? scrambled : nil
            var group = scrambled?.group ?? 0
            var color = snap.tint ? lightColor(stars[i]) : confetti?.color ?? lightColor(stars[i])
            // Realism off: main's classic dot, unchanged. On: brightness and size from the eye (#20).
            let x = (p.x - viewport.width / 2) / focal, y = (p.y - viewport.height / 2) / focal
            let dot = galaxyDot(stars[i], depth: p.z, offset: x * x + y * y, focal: focal, scale: scale, realism: realism)
            var diameter = dot.diameter, opacity = dot.opacity
            if scale == .real, let party {
                let light = real ? dot : starDot(stars[i], distance: p.z * (1 + x * x + y * y).squareRoot() * Scale.parsecs, focal: focal), m = light.magnitude
                if confetti != nil {
                    diameter = min(7, max(1.8, 5.6 - 0.42 * m)) // every star shows, the brighter ones bigger
                    opacity = m > 8 ? 0.55 : 1
                }
                if light.isDisk { (color, group, diameter, opacity) = (lightColor(stars[i]), Party.steady, light.diameter, 1) } // a sun up close
                if party.effects.contains(.flares), m < 2.2, m > -12 { // nearer than that it has its own burst
                    brightest.append((m, CGPoint(x: p.x, y: p.y), color, group)) }
            }
            if real, diameter >= 4.5 { glows.append((dot.magnitude, CGPoint(x: p.x, y: p.y), diameter, color, opacity)) }
            var level = 0
            while level < thresholds.count, opacity >= thresholds[level] { level += 1 }
            let key = UInt64(group) << 32 | UInt64(color) << 3 | UInt64(level) // colour and level both live in the key, so one lookup per star
            paths[key, default: Path()].addEllipse(in: CGRect(x: p.x - diameter / 2, y: p.y - diameter / 2, width: diameter, height: diameter))
            drawn += 1
        }
        drawAndromeda(&ctx)
        var sky = ctx
        sky.opacity = circling == nil ? 1 : party?.effects.contains(.confetti) == true ? 0.8 : 0.45 // the circled star stands out
        // Glows first, under the dots, brightest handful only.
        for glow in glows.sorted(by: { $0.magnitude < $1.magnitude }).prefix(Self.maxGlows) {
            halo(&sky, at: glow.at, diameter: glow.diameter, color: glow.color, opacity: glow.opacity)
        }
        for (key, path) in paths {
            sky.fill(path, with: .color(Color(hex: UInt32(key >> 3 & 0xFFFFFF), opacity: Self.opacityLevels[Int(key & 7)] * (party?.shine(Int(key >> 32)) ?? 1))))
        }

        for star in brightest.sorted(by: { $0.magnitude < $1.magnitude }).prefix(22) {
            sky.sparkle(at: star.at, reach: max(7, 15 - 3 * star.magnitude) * (0.55 + 0.45 * (party?.shine(star.group) ?? 1)), color: Color(hex: star.color))
        }

        // In free roam, a star passed close enough shows its orbits, drawn as the locked view draws its star's.
        let flybys = circling == nil ? galaxy.flybys(snap, viewport) : []
        for layout in flybys { drawFocus(&ctx, layout, camera: nil) }
        if let circling, let layout = galaxy.focus(snap, viewport) {
            starlight(&ctx, layout.star, at: CGPoint(x: layout.center.x, y: layout.center.y), distance: circling.camera.dist)
            drawFocus(&ctx, layout, camera: circling.camera)
        }
        if circling?.id != "Sun", !flybys.contains(where: { $0.star.id == "Sun" }),
           let sun = snap.place.project(.zero, viewport) {
            let at = CGPoint(x: sun.x, y: sun.y)
            ctx.stroke(Path(ellipseIn: CGRect(x: at.x - 7, y: at.y - 7, width: 14, height: 14)), with: .color(Theme.pink))
            label(&ctx, "Sun (you)", at: CGPoint(x: at.x + 11, y: at.y), anchor: .leading, color: Theme.pink, backed: true)
        }
        return drawn
    }

    /// Colour by planets, as the web app: turquoise with planets, purple with none known, in place of temperature.
    private func lightColor(_ star: Star) -> UInt32 {
        snap.tint ? (star.planets.isEmpty ? 0x8B5CF6 : 0x19E3D0) : starColor(teff: star.teff)
    }

    private func halo(_ ctx: inout GraphicsContext, at p: CGPoint, diameter: Double, color: UInt32, opacity: Double) {
        let r = diameter * 2.2
        let fade = Gradient(stops: [.init(color: Color(hex: color).opacity(0.35 * opacity), location: 0),
                                    .init(color: Color(hex: color).opacity(0), location: 1)])
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                 with: .radialGradient(fade, center: p, startRadius: 0, endRadius: r))
    }

    /// The light of the star being viewed, under its own dot, as free roam shows it from `distance` galaxy units: the
    /// other stars are dimmed around it, so it is not drawn with them.
    private func starlight(_ ctx: inout GraphicsContext, _ star: Star, at p: CGPoint, distance: Double) {
        guard snap.place.scale == .real, !galaxy.drawsAsCloud(star.id, snap) else { return }
        let light = starDot(star, distance: distance * Scale.parsecs, focal: min(viewport.width, viewport.height) * 0.95)
        guard realism || party != nil && light.isDisk else { return } // the party flare always gives way to the disk
        if light.diameter >= 4.5 { halo(&ctx, at: p, diameter: light.diameter, color: lightColor(star), opacity: light.opacity) }
        dot(&ctx, at: p, diameter: light.diameter, color: Color(hex: lightColor(star)).opacity(light.opacity))
    }

    /// The party look's flare, from `distance` galaxy units. Drawn before the orbits, so planets and names are on top.
    private func flare(_ ctx: GraphicsContext, _ star: Star, at p: CGPoint, distance: Double) {
        guard let party, party.effects.contains(.flares), star.kind == "star" else { return }
        var (reach, strength) = (110.0, 1.0) // squeezed distances say nothing about brightness
        if snap.place.scale == .real {
            (reach, strength) = starDot(star, distance: distance * Scale.parsecs, focal: min(viewport.width, viewport.height) * 0.95).flare
        }
        guard strength > 0 else { return }
        var light = ctx
        light.opacity *= strength
        light.sunburst(at: p, size: reach, color: Color(hex: starColor(teff: star.teff)), t: party.t)
    }

    /// Andromeda's dots, one path per kind of light: warm for old stars, blue for young ones.
    private func drawAndromeda(_ ctx: inout GraphicsContext) {
        var paths = [Path](repeating: Path(), count: Andromeda.Kind.allCases.count)
        galaxy.forEachAndromedaDot(snap, viewport) { kind, p in
            paths[Int(kind.rawValue)].addRect(CGRect(x: p.x - 0.6, y: p.y - 0.6, width: 1.2, height: 1.2))
        }
        for (path, color) in zip(paths, [0xFFBE87, 0x6EAAFF, 0xFFD7AA] as [UInt32]) {
            ctx.fill(path, with: .color(Color(hex: color, opacity: 0.6)))
        }
    }

    /// `camera` is the locked view's; nil for a star passed in free roam, whose dot and name fade with its orbits
    /// and which has no "Tap to open" (a tap there flies to it, as for any star in free roam).
    @MainActor private func drawFocus(_ ctx: inout GraphicsContext, _ layout: FocusLayout, camera: Camera?) {
        let center = CGPoint(x: layout.center.x, y: layout.center.y), r = layout.radius
        var distance = camera?.dist ?? 0
        if case .roam(let pose) = snap.place, let at = galaxy.place(of: layout.star.id, .real) {
            distance = (pose.off(to: at) * pose.off(to: at)).sum().squareRoot()
        }
        var rest = ctx
        if camera == nil { rest.opacity = layout.alpha }
        if layout.alpha > 0 {
            var orbits = ctx
            orbits.opacity = layout.alpha
            if camera?.scale == .compressed { // enlarged orbits cover real stars, so dim those behind them
                let shade = Gradient(stops: [.init(color: Theme.void.opacity(0.9), location: 0.75), .init(color: Theme.void.opacity(0), location: 1)])
                orbits.fill(Path(ellipseIn: CGRect(x: center.x - r * 1.25, y: center.y - r * 1.25, width: r * 2.5, height: r * 2.5)),
                            with: .radialGradient(shade, center: center, startRadius: 0, endRadius: r * 1.25))
            }
            flare(rest, layout.star, at: center, distance: distance)
            drawOrbits(&orbits, layout.warp, layout.star, layout.marks, selected: nil, zoneLimit: 1.5)
        } else { flare(rest, layout.star, at: center, distance: distance) }
        if !galaxy.drawsAsCloud(layout.star.id, snap) {
            dot(&rest, at: center, diameter: 9, color: Color(hex: starColor(teff: layout.star.teff)))
        }
        // A passed star's name only: the circled object's name is a real view over the sky
        // (SkyView's LockedStarName), with the flat heart left of it (#55), and "Tap to open" under
        // it is a real button in the layout's open box, so what is drawn is what is tappable.
        if camera == nil {
            label(&rest, layout.star.name, at: CGPoint(x: layout.nameAt.x, y: layout.nameAt.y), anchor: .top, color: Theme.ink)
        }
    }

    @MainActor private func drawSystem(_ ctx: inout GraphicsContext, selected: Planet.ID?) {
        guard let system = galaxy.system(snap, viewport) else { return }
        let center = CGPoint(x: viewport.systemCenter.x + snap.pan.x, y: viewport.systemCenter.y + snap.pan.y)
        // From as far off as the orbits' size says, as `awayText` has it; 1 AU when there are none to go by.
        let away = system.marks.isEmpty ? 1 : min(viewport.width, viewport.height) * 0.95 * system.warp.reach / system.warp.radius
        starlight(&ctx, system.star, at: center, distance: away * Scale.au)
        flare(ctx, system.star, at: center, distance: away * Scale.au)
        drawOrbits(&ctx, system.warp, system.star, system.marks, selected: selected, zoneLimit: .infinity)
        dot(&ctx, at: center, diameter: 12, color: Color(hex: starColor(teff: system.star.teff)))
        if system.marks.isEmpty {
            let note = system.star.planets.isEmpty ? "No planets are known around this star." : "No planet here has a measured orbit."
            label(&ctx, note, at: CGPoint(x: center.x, y: center.y - 40), anchor: .bottom, color: Theme.dim)
        }
        if system.star.name != "Sun" { drawEarthward(&ctx) }
    }

    /// The other stars, seen from the open system and turned with it, so a drag turns the whole sky about the centre.
    private func drawBackdrop(_ ctx: inout GraphicsContext) {
        var bright = Path(), faint = Path(), confetti: [UInt64: Path] = [:]
        for star in galaxy.backdrop(snap, viewport) {
            let isBright = (galaxy.catalog.stars[star.index].vmag ?? 20) < 8
            let size = isBright ? 2.4 : 1.4
            let rect = CGRect(x: star.at.x - size / 2, y: star.at.y - size / 2, width: size, height: size)
            if let party, !party.effects.isDisjoint(with: [.confetti, .twinkle]) {
                let (hue, group) = Party.star(star.index), colored = party.effects.contains(.confetti)
                let color = colored ? hue : 0xF4F0FF, d = colored ? isBright ? 4.2 : 2.4 : size
                let key = UInt64(group) << 32 | (isBright ? 1 << 24 : 0) | UInt64(color)
                confetti[key, default: Path()].addEllipse(in: CGRect(x: star.at.x - d / 2, y: star.at.y - d / 2, width: d, height: d))
                continue
            }
            if isBright { bright.addEllipse(in: rect) } else { faint.addEllipse(in: rect) }
        }
        for (key, path) in confetti {
            let level = party?.effects.contains(.confetti) == true ? 0.75 : key >> 24 & 1 == 1 ? 0.6 : 0.3
            ctx.fill(path, with: .color(Color(hex: UInt32(key & 0xFFFFFF), opacity: level * (party?.shine(Int(key >> 32)) ?? 1))))
        }
        ctx.fill(bright, with: .color(World.light.opacity(0.6)))
        ctx.fill(faint, with: .color(World.light.opacity(0.3)))
    }

    /// Which way Earth lies from here: an arrow at the edge it is off, or a note when it is straight ahead or behind.
    @MainActor private func drawEarthward(_ ctx: inout GraphicsContext) {
        // Systems are first drawn face-on as seen from Earth, so Earth is out of the screen until the view is turned.
        let earth = SystemAngles(tilt: snap.tilt, spin: snap.spin, roll: snap.roll).apply([0, 0, 1])
        let center = viewport.systemCenter + snap.pan, side = hypot(earth.x, earth.y)
        let top = viewport.top + 72, bottom = viewport.height - viewport.bottom - 20
        guard side > 0.2 else {
            label(&ctx, earth.z > 0 ? "Earth is behind you" : "Earth is beyond this star",
                  at: CGPoint(x: center.x, y: top), anchor: .center, color: Theme.dim)
            return
        }
        // Along its direction on screen as far as the edge of the clear area.
        let x = earth.x / side, y = -earth.y / side
        // The right side keeps further in, clear of the menu rail.
        let reach = min(abs(x) > 1e-6 ? ((viewport.width - viewport.left) / 2 - (x > 0 ? 118 : 62)) / abs(x) : .infinity,
                        y < -1e-6 ? (center.y - top) / -y : y > 1e-6 ? (bottom - center.y) / y : .infinity)
        let arrows = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"]
        let arrow = arrows[(Int((atan2(y, x) / (.pi / 4)).rounded()) + 8) % 8]
        label(&ctx, "\(arrow) toward Earth", at: CGPoint(x: center.x + x * reach, y: center.y + y * reach),
              anchor: .center, color: Theme.dim)
    }

    @MainActor private func drawOrbits(_ ctx: inout GraphicsContext, _ warp: Warp, _ star: Star, _ marks: [PlanetMark],
                            selected: Planet.ID?, zoneLimit: Double) {
        let point = { (p: SIMD2<Double>) in CGPoint(x: p.x, y: p.y) }
        if let zone = warp.zone(of: star, limit: zoneLimit) {
            var band = Path()
            band.addLines(zone.outer.map(point)); band.closeSubpath()
            band.addLines(zone.inner.map(point)); band.closeSubpath()
            ctx.fill(band, with: .color(World.zone), style: FillStyle(eoFill: true))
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
            let radius = mark.drawn(party: snap.party), right = mark.at.x + radius + 4, left = mark.at.x - radius - 4
            let flipped = right + size.width > viewport.width - 4 && left - size.width >= 4
            let at = CGPoint(x: flipped ? left : right, y: mark.at.y)
            let rect = LabelRect(x: flipped ? left - size.width : right, y: mark.at.y - size.height / 2,
                                 width: size.width, height: size.height)
            return (resolved: resolved, at: at, anchor: flipped ? UnitPoint.trailing : .leading, rect: rect)
        }
        let depths = marks.map(\.depth)
        let picked = marks.firstIndex { $0.planet.id == selected }
        let opacities = planetLabelOpacities(rects: labels.map(\.rect), depths: depths, selected: picked)
        let moons = galaxy.moonDots(star, warp, marks, at: snap.jd, party: snap.party)
        // Back to front, so the nearest label is painted last and sits on top of the dimmed ones.
        for index in planetLabelOrder(depths: depths, selected: picked).reversed() {
            let mark = marks[index]
            // A planet's moons on its far side go under its dot, the near ones over it.
            let own = moons.filter { $0.moon.parent == mark.planet.name }
            for moon in own where moon.depth < 0 { dot(&ctx, at: point(moon.at), diameter: moon.radius * 2, color: World.light) }
            if snap.party { ctx.globe(at: point(mark.at), radius: mark.drawn(party: true), color: mark.color, from: point(warp.center)) }
            else { dot(&ctx, at: point(mark.at), diameter: mark.radius * 2, color: Color(hex: mark.color)) }
            for moon in own where moon.depth >= 0 { dot(&ctx, at: point(moon.at), diameter: moon.radius * 2, color: World.light) }
            var labelCtx = ctx
            labelCtx.opacity *= opacities[index]
            if party?.effects.contains(.flares) == true { labelCtx.addFilter(.shadow(color: Theme.void, radius: 2)) } // legible over the flare
            labelCtx.draw(labels[index].resolved, at: labels[index].at, anchor: labels[index].anchor)
        }
    }

    /// A planet's own view (#46): the planet centred and named, its moons enlarged
    /// around it, and no other planets' orbits. The centre holds still as the clock
    /// runs — the view follows the planet — while the moons move around it.
    @MainActor
    private func drawPlanetView(_ ctx: inout GraphicsContext, _ view: PlanetViewLayout) {
        // The orbits and moons on the far side go under the planet, the near ones over it, as in the system view.
        orbits(&ctx, view, near: false)
        for mark in view.marks where mark.depth < 0 { moon(&ctx, mark) }
        globe(&ctx, view)
        orbits(&ctx, view, near: true)
        for mark in view.marks where mark.depth >= 0 { moon(&ctx, mark, crossing: view.crosses(mark)) }
        drawPlanetLabels(&ctx, view)
    }

    @MainActor private func orbits(_ ctx: inout GraphicsContext, _ view: PlanetViewLayout, near: Bool) {
        for mark in view.marks where mark.showsOrbit {
            var line = Path()
            for run in mark.orbit(near: near) { line.addLines(run.map { CGPoint(x: $0.x, y: $0.y) }) }
            let picked = mark.moon.code == snap.selectedMoon
            ctx.stroke(line, with: .color(picked ? Theme.pink : Theme.orbit.opacity(0.55)),
                       style: StrokeStyle(lineWidth: picked ? 1.5 : 1))
        }
    }

    /// The light at each planet's rim and around it.
    private static let glows: [String: UInt32] = [
        "Mercury": 0xD8CCC8, "Venus": 0xFFF0B8, "Earth": 0x8CC8FF, "Mars": 0xFFB48A,
        "Jupiter": 0xFFE0B8, "Saturn": 0xFFEBB8, "Uranus": 0xC8FAFA, "Neptune": 0x8CB4FF,
    ]
    /// Saturn's rings in its radii, from the inside out: C, B, and A past the dark Cassini Division.
    private static let rings: [(ClosedRange<Double>, UInt32)] = [
        (saturnRings.lowerBound...1.53, 0x8F7B5E), (1.53...1.95, 0xE8D3A2), (2.03...saturnRings.upperBound, 0xC4AC7C),
    ]

    /// The planet as a cartoon ball: its flat map wrapped round it, turned as it is at this date and lit by the Sun.
    @MainActor private func globe(_ ctx: inout GraphicsContext, _ view: PlanetViewLayout) {
        let center = CGPoint(x: view.center.x, y: view.center.y), r = view.planetRadius, name = view.planet.name
        let angles = SystemAngles(tilt: snap.tilt, spin: snap.spin, roll: snap.roll)
        guard let glow = Self.glows[name], let sun = galaxy.sunward(from: name, at: snap.lightDate ?? snap.jd).map(angles.apply),
              let axes = globeAxes(of: name, at: snap.spinDate ?? snap.jd)?.seen(at: angles)
        else { return dot(&ctx, at: center, diameter: r * 2, color: Color(hex: view.color)) }
        let circle = { (r: Double) in Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)) }
        let float3 = { (v: SIMD3<Double>) in Shader.Argument.float3(v.x, v.y, v.z) }
        ctx.fill(circle(r * 1.35), with: .radialGradient(Gradient(colors: [Color(hex: glow, opacity: 0.35), Color(hex: glow, opacity: 0)]),
                                                         center: center, startRadius: r * 0.98, endRadius: r * 1.35))
        if name == "Saturn" { rings(&ctx, center, r, axes, near: false) }
        ctx.fill(circle(r + 1), with: .shader(ShaderLibrary.globe(
            .float2(center), .float(r), .float(1 / ctx.environment.displayScale), float3(axes.prime), float3(axes.east), float3(axes.north),
            float3(sun), .color(Color(hex: glow)), .image(Image("Planets/\(name)")))))
        if name == "Saturn" { rings(&ctx, center, r, axes, near: true) }
    }

    private func rings(_ ctx: inout GraphicsContext, _ center: CGPoint, _ r: Double, _ axes: GlobeAxes, near: Bool) {
        let half = axes.ring(near: near)
        for (band, color) in Self.rings {
            let edge = { (out: Double) in half.map { CGPoint(x: center.x + $0.x * out * r, y: center.y - $0.y * out * r) } }
            var path = Path()
            path.addLines(edge(band.lowerBound) + edge(band.upperBound).reversed())
            path.closeSubpath()
            ctx.fill(path, with: .color(Color(hex: color)))
        }
    }

    /// A moon in its planet's view, ringed when it is the picked one. Crossing the planet's face a named one gets a
    /// dark rim, or it would be lost on pale clouds.
    @MainActor private func moon(_ ctx: inout GraphicsContext, _ mark: MoonMark, crossing: Bool = false) {
        if crossing, mark.labelled { dot(&ctx, at: CGPoint(x: mark.at.x, y: mark.at.y), diameter: mark.radius * 2 + 3, color: Theme.void) }
        dot(&ctx, at: CGPoint(x: mark.at.x, y: mark.at.y), diameter: mark.radius * 2,
            color: mark.labelled ? World.light : World.dim.opacity(0.7))
        if mark.moon.code == snap.selectedMoon {
            let r = mark.radius + 4
            ctx.stroke(Path(ellipseIn: CGRect(x: mark.at.x - r, y: mark.at.y - r, width: r * 2, height: r * 2)),
                       with: .color(Theme.pink), style: StrokeStyle(lineWidth: 1.5))
        }
    }

    /// The largest moons' names, placed together so none
    /// prints over another name or over any body's dot: a name moves to another
    /// side of its dot or hides. The picked moon reads first, then larger moons.
    /// The planet has none: the place switch names it, and its label jumped about
    /// to dodge the inner moons. Sides are remembered between frames
    /// (LabelHistoryMemory) so names do not flicker or jump sides while the
    /// clock runs. Unlike the system view's planet labels, these do not dim:
    /// with nine names around one planet, dimmed names were still unreadable.
    @MainActor
    private func drawPlanetLabels(_ ctx: inout GraphicsContext, _ view: PlanetViewLayout) {
        let named = view.marks.filter { $0.labelled && !view.hides($0) }
        let colors = planetLabelColors(named.map(\.moon.name))
        let texts = named.enumerated().map { index, mark in
            ctx.resolve(Text(mark.moon.name).font(.caption.weight(.medium))
                .foregroundStyle(Color(hex: colors[index])))
        }
        let sizes = texts.map { $0.measure(in: CGSize(width: 400, height: 100)) }
        let planet = LabelDot(center: view.center, radius: view.planetRadius)
        let requests = named.enumerated().map { index, mark in
            LabelRequest(dot: LabelDot(center: mark.at, radius: mark.radius),
                         size: [sizes[index].width, sizes[index].height],
                         priority: mark.moon.radiusKm ?? 0,
                         mustShow: mark.moon.code == snap.selectedMoon,
                         over: view.crosses(mark) ? planet : nil)
        }
        let keys = named.map { "moon:\($0.moon.code)" }
        let previous = keys.map { labelMemory?.history[$0] ?? .unseen }
        let dots = [planet] + view.marks.map { LabelDot(center: $0.at, radius: $0.radius) }
        // The sky between the chrome row and the facts sheet.
        let top = viewport.top + 56
        let bounds = LabelRect(x: viewport.left + 4, y: top, width: viewport.width - viewport.left - 8,
                               height: max(0, viewport.height - viewport.bottom - 4 - top))
        let selected = named.firstIndex { $0.moon.code == snap.selectedMoon }
        let placed = placeLabels(requests, selected: selected, dots: dots, bounds: bounds, previous: previous)
        for (key, label) in zip(keys, placed) { labelMemory?.history[key] = label.history }
        for (index, (text, label)) in zip(texts, placed).enumerated() {
            guard let rect = label.rect else { continue }
            if view.crosses(named[index]) { // legible over the planet
                ctx.fill(Path(roundedRect: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height).insetBy(dx: -3, dy: 0),
                              cornerRadius: 4), with: .color(Theme.void.opacity(0.85)))
            }
            ctx.draw(text, at: CGPoint(x: rect.x, y: rect.y), anchor: UnitPoint(x: 0, y: 0))
        }
    }

    private func dot(_ ctx: inout GraphicsContext, at p: CGPoint, diameter d: Double, color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(color))
    }

    @MainActor private func label(_ ctx: inout GraphicsContext, _ text: String, at p: CGPoint, anchor: UnitPoint, color: Color, backed: Bool = false) {
        let resolved = ctx.resolve(Text(text).font(.caption.weight(.medium)).foregroundStyle(color))
        if backed {
            let size = resolved.measure(in: CGSize(width: 400, height: 100))
            let box = CGRect(x: p.x - anchor.x * size.width - 4, y: p.y - anchor.y * size.height - 2, width: size.width + 8, height: size.height + 4)
            ctx.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(Theme.void.opacity(0.85)))
        }
        ctx.draw(resolved, at: p, anchor: anchor)
    }
}

/// Where each planet-view label sat last frame, by body ("planet:Jupiter",
/// "moon:501"), held by SkyView so the stateless per-frame Renderer can place
/// labels with hysteresis instead of re-deciding every side every frame.
@MainActor
final class LabelHistoryMemory {
    var history: [String: LabelHistory] = [:]
}
