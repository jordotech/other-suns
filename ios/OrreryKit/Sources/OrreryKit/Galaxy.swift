import Foundation

// What is where on screen for one frame, and what a tap there means. Port of drawGalaxy(), drawFocus(), drawSystem()
// and the pointer handler in index.html.

/// Where the viewer is: out among the stars, perhaps circling one, or inside one star's system.
public enum Place: Equatable, Sendable {
    case galaxy(focus: Star.ID?)
    case system(Star.ID, planet: Planet.ID?)
}

/// The view state at one moment, as the renderer and the tap handler both read it.
public struct Snapshot: Sendable {
    public let place: Place
    public let camera: Camera
    /// How far a flight has come toward showing its star's orbits, 0 to 1.
    public let arrived: Double
    public let jd: Double
    /// The system view's tilt in radians and zoom factor.
    public let tilt, zoom: Double

    public init(place: Place, camera: Camera, arrived: Double, jd: Double, tilt: Double, zoom: Double) {
        self.place = place; self.camera = camera; self.arrived = arrived; self.jd = jd; self.tilt = tilt; self.zoom = zoom
    }
}

/// The screen in points: its size, the safe area at the top, and how much the sheet covers at the bottom.
public struct Viewport: Sendable, Equatable {
    public let width, height, top, bottom: Double

    public init(width: Double, height: Double, top: Double, bottom: Double) {
        self.width = width; self.height = height; self.top = top; self.bottom = bottom
    }

    /// A system is centred in the sky left visible between the top and the sheet.
    public var systemCenter: SIMD2<Double> { SIMD2(width / 2, (top + height - bottom) / 2) }
    public var systemRadius: Double { min(width, height - top - bottom) * 0.37 }
}

/// The star the galaxy camera circles, with its orbits as they fade in.
public struct FocusLayout: Sendable {
    public let star: Star
    public let center: SIMD2<Double>
    public let radius: Double
    /// Opacity of the orbits: they show only once the camera is close and the flight is nearly over.
    public let alpha: Double
    public let warp: Warp
    public let marks: [PlanetMark]
}

public enum TapResult: Equatable, Sendable {
    case fly(Star.ID)
    case open(Star.ID, planet: Planet.ID?)
    case select(Planet.ID?)
    case nothing
}

/// The catalog placed in the galaxy. Built once; every frame reads it.
public struct Galaxy: Sendable {
    public let catalog: Catalog
    /// Each star's position at each scale, in catalog order; nil for the few with no measured distance.
    private let real, compressed: [SIMD3<Double>?]
    private let index: [Star.ID: Int]

    public init(_ catalog: Catalog) {
        self.catalog = catalog
        real = catalog.stars.map { $0.place(.real) }
        compressed = catalog.stars.map { $0.place(.compressed) }
        index = Dictionary(catalog.stars.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private func places(_ scale: Scale) -> [SIMD3<Double>?] { scale == .real ? real : compressed }
    public func star(_ id: Star.ID) -> Star? { index[id].map { catalog.stars[$0] } }
    public func place(of id: Star.ID, _ scale: Scale) -> SIMD3<Double>? { index[id].flatMap { places(scale)[$0] } }
    public func index(of id: Star.ID) -> Int? { index[id] }

    /// Close enough to a circled star that a tap on it opens it rather than flying nearer: within three arrival
    /// distances, or from anywhere when the star has nothing to fit.
    public func isClose(to star: Star, _ camera: Camera) -> Bool {
        camera.scale.arrival(at: star).map { camera.dist <= 3 * $0 } ?? true
    }

    /// Calls `body` with each star's index and screen position (x, y, depth) that lands on or near the screen.
    public func forEachDot(_ camera: Camera, _ vp: Viewport, skipping skip: Int?, _ body: (Int, SIMD3<Double>) -> Void) {
        for (i, place) in places(camera.scale).enumerated() where i != skip {
            guard let place, let p = camera.project(place, width: vp.width, height: vp.height),
                  p.x > -20, p.x < vp.width + 20, p.y > -20, p.y < vp.height + 20 else { continue }
            body(i, p)
        }
    }

    /// The circled star, or with nothing chosen the Sun once the camera is close and centred on it.
    public func focus(_ snap: Snapshot, _ vp: Viewport) -> FocusLayout? {
        guard case .galaxy(let focus) = snap.place else { return nil }
        let i = focus.flatMap { index[$0] } ?? 0 // the Sun is the catalog's first star
        let camera = snap.camera, real = camera.scale == .real, star = catalog.stars[i], side = min(vp.width, vp.height)
        guard let place = places(camera.scale)[i], let p = camera.project(place, width: vp.width, height: vp.height) else { return nil }
        // At true scale the orbits are as big on screen as their real size makes them. Compressed, they are enlarged.
        let radius = real ? (star.reach ?? 1) * Scale.au * side * 0.95 / camera.dist : side * 1.8 / camera.dist
        let alpha = max(0, min(1, real ? (radius - 4) / 30 : (40 - camera.dist) / 25, snap.arrived))
        if focus == nil, alpha == 0 || (camera.target * camera.target).sum() > 0.0001 { return nil }
        let center = SIMD2(p.x, p.y)
        // The orbit plane lies level in the galaxy, so it turns and tilts with the camera.
        let warp = Warp(star: star, center: center, radius: radius, squash: max(0.2, abs(sin(camera.pitch))),
                        lift: cos(camera.pitch), spin: camera.yaw, power: real ? 1 : 0.45)
        return FocusLayout(star: star, center: center, radius: radius, alpha: alpha, warp: warp,
                           marks: alpha > 0 ? warp.marks(for: star, at: snap.jd) : [])
    }

    /// The opened system, face-on at tilt 0, filling the sky above the sheet.
    public func system(_ snap: Snapshot, _ vp: Viewport) -> (star: Star, warp: Warp, marks: [PlanetMark])? {
        guard case .system(let id, _) = snap.place, let star = star(id) else { return nil }
        let warp = Warp(star: star, center: vp.systemCenter, radius: vp.systemRadius * snap.zoom,
                        squash: cos(snap.tilt), lift: sin(snap.tilt), spin: 0, power: snap.camera.scale == .real ? 1 : 0.45)
        return (star, warp, warp.marks(for: star, at: snap.jd))
    }

    public func tap(at point: SIMD2<Double>, _ snap: Snapshot, _ vp: Viewport, within reach: Double = 22) -> TapResult {
        switch snap.place {
        case .system:
            guard let system = system(snap, vp), case .planet(let p)? = hit(system.marks, star: vp.systemCenter, at: point, within: reach)
            else { return .select(nil) }
            return .select(p)
        case .galaxy(let focus):
            let layout = self.focus(snap, vp)
            if let layout, let target = hit(layout.marks, star: layout.center, at: point, within: reach) {
                guard focus == layout.star.id, isClose(to: layout.star, snap.camera) else { return .fly(layout.star.id) }
                if case .planet(let p) = target { return .open(layout.star.id, planet: p) }
                return .open(layout.star.id, planet: nil)
            }
            var best: (index: Int, distance: Double)?
            forEachDot(snap.camera, vp, skipping: focus.flatMap { index[$0] }) { i, p in
                let at = SIMD2(p.x, p.y), d = ((at - point) * (at - point)).sum().squareRoot()
                // Enlarged orbits cover the stars behind them, which are dimmed and cannot be tapped.
                if let layout, layout.alpha > 0, snap.camera.scale == .compressed, ((at - layout.center) * (at - layout.center)).sum().squareRoot() <= layout.radius { return }
                if d < best?.distance ?? reach { best = (i, d) }
            }
            return best.map { .fly(catalog.stars[$0.index].id) } ?? .nothing
        }
    }
}
