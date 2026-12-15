import OrreryKit
import SwiftUI

/// Draws one frame from a snapshot. Flat dots, no glow: one path per colour for the thousands of galaxy stars.
struct Renderer {
    let galaxy: Galaxy
    let snap: Snapshot
    let viewport: Viewport

    /// Returns how many galaxy stars it drew.
    @discardableResult
    func draw(_ ctx: inout GraphicsContext) -> Int {
        switch snap.place {
        case .galaxy(let focus): return drawGalaxy(&ctx, focus: focus)
        case .system(_, let planet): drawSystem(&ctx, selected: planet); return 0
        }
    }

    private func drawGalaxy(_ ctx: inout GraphicsContext, focus: Star.ID?) -> Int {
        let stars = galaxy.catalog.stars
        var paths: [UInt32: Path] = [:], drawn = 0
        galaxy.forEachDot(snap.camera, viewport, skipping: focus.flatMap(galaxy.index(of:))) { i, p in
            let d = galaxyDotDiameter(depth: p.z, planets: stars[i].planets.count, scale: snap.camera.scale)
            paths[starColor(teff: stars[i].teff), default: Path()].addEllipse(in: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d))
            drawn += 1
        }
        var sky = ctx
        sky.opacity = focus == nil ? 1 : 0.45 // the circled star stands out
        for (color, path) in paths { sky.fill(path, with: .color(Color(hex: color))) }

        let layout = galaxy.focus(snap, viewport)
        if let layout { drawFocus(&ctx, layout, circled: focus) }
        if focus != "Sun", !(focus == nil && layout != nil), let sun = snap.camera.project(.zero, width: viewport.width, height: viewport.height) {
            let at = CGPoint(x: sun.x, y: sun.y)
            ctx.stroke(Path(ellipseIn: CGRect(x: at.x - 7, y: at.y - 7, width: 14, height: 14)), with: .color(Theme.pink))
            label(&ctx, "Sun (you)", at: CGPoint(x: at.x + 11, y: at.y), anchor: .leading, color: Theme.pink, backed: true)
        }
        return drawn
    }

    private func drawFocus(_ ctx: inout GraphicsContext, _ layout: FocusLayout, circled: Star.ID?) {
        let center = CGPoint(x: layout.center.x, y: layout.center.y), r = layout.radius
        if layout.alpha > 0 {
            var orbits = ctx
            orbits.opacity = layout.alpha
            if snap.camera.scale == .compressed { // enlarged orbits cover real stars, so dim those behind them
                let shade = Gradient(stops: [.init(color: Theme.void.opacity(0.9), location: 0.75), .init(color: Theme.void.opacity(0), location: 1)])
                orbits.fill(Path(ellipseIn: CGRect(x: center.x - r * 1.25, y: center.y - r * 1.25, width: r * 2.5, height: r * 2.5)),
                            with: .radialGradient(shade, center: center, startRadius: 0, endRadius: r * 1.25))
            }
            drawOrbits(&orbits, layout.warp, layout.star, layout.marks, selected: nil, zoneLimit: 1.5)
        }
        dot(&ctx, at: center, diameter: 9, color: Color(hex: starColor(teff: layout.star.teff)))
        let squash = max(0.2, abs(sin(snap.camera.pitch)))
        let below = CGPoint(x: center.x, y: center.y + min(viewport.height * 0.35, r * squash) + 16)
        label(&ctx, layout.star.name, at: below, anchor: .top, color: Theme.ink)
        if circled == layout.star.id, snap.arrived >= 1, galaxy.isClose(to: layout.star, snap.camera) {
            label(&ctx, "Tap to open", at: CGPoint(x: below.x, y: below.y + 18), anchor: .top, color: Theme.dim)
        }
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
        for mark in marks {
            dot(&ctx, at: point(mark.at), diameter: mark.radius * 2, color: Color(hex: mark.color))
            label(&ctx, mark.planet.shortName, at: CGPoint(x: mark.at.x + mark.radius + 4, y: mark.at.y), anchor: .leading, color: Theme.ink)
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
