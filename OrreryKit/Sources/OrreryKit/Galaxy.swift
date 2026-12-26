import Foundation

// What is where on screen for one frame, and what a tap there means. Port of drawGalaxy(), drawFocus(), drawSystem()
// and the pointer handler in index.html.

/// Where the viewer is, and the camera that goes with it.
public enum Place: Equatable, Sendable {
    /// Free roam: an eye anywhere in the galaxy at true scale, tied to nothing.
    case roam(Pose)
    /// Locked view: the camera circles one star, and turns and zooms about it.
    case locked(Star.ID, Camera)
    /// Inside one star's system. `camera` is the galaxy camera behind it: it sets the scale and the way back.
    case system(Star.ID, planet: Planet.ID?, camera: Camera)

    /// The picked planet inside a system, if any.
    public var planetID: Planet.ID? {
        if case .system(_, let planet, _) = self { return planet }
        return nil
    }

    /// How the galaxy is laid out. Free roam is always true scale.
    public var scale: Scale {
        switch self {
        case .roam: .real
        case .locked(_, let camera), .system(_, _, let camera): camera.scale
        }
    }

    /// The eye the galaxy is drawn from, and how near it draws; nil inside a system.
    public var eye: (pose: Pose, near: Double)? {
        switch self {
        case .roam(let pose): (pose, Pose.near)
        case .locked(_, let camera): (camera.pose, camera.scale.near(camera.dist))
        case .system: nil
        }
    }

    /// Screen x and y in points, and depth, of a place in the galaxy; nil when it is not drawn.
    public func project(_ point: SIMD3<Double>, _ vp: Viewport) -> SIMD3<Double>? {
        eye.flatMap { $0.pose.project(point, width: vp.width, height: vp.height, near: $0.near) }
    }
}

/// The view state at one moment, as the renderer and the tap handler both read it.
public struct Snapshot: Sendable {
    public let place: Place
    /// How far a flight has come toward showing its star's orbits, 0 to 1.
    public let arrived: Double
    public let jd: Double
    /// The system view's tilt and yaw (spin) in radians, and its zoom factor,
    /// or the planet view's when one is open.
    public let tilt, zoom, spin, roll: Double
    /// The planet whose own view is open, one level below its star's system: the
    /// planet centred, its moons enlarged around it. nil in the plain system view.
    /// Only one of the Sun's planets can be here, and it is the picked planet.
    public let planetView: Planet.ID?
    /// The sky options from Preferences: which stars show, and whether they are coloured by planets.
    public let show: StarsToShow
    public let tint: Bool
    /// The star a trip is heading for, which shows even when the filter would hide it.
    public let destination: Star.ID?
    /// Whether the stars around the one being viewed show. Free roam always shows them.
    public var background = true
    /// The party look, whose giant planets and their moons are drawn bigger.
    public var party = false
    /// The picked moon's JPL code, in the planet view with its parent centred (#46).
    public let selectedMoon: Int?
    /// How far the open system has slid from the middle of the screen by looking around.
    public var pan = SIMD2<Double>()
    /// The dates the open planet's spin and sunlight are drawn for, which fall behind `jd` when time runs too fast to
    /// show them; nil for `jd` itself.
    public var spinDate, lightDate: Double?
    /// Whether the open planet is still as `Galaxy.daySide` turned it.
    public var onDaySide = false

    /// Where the open system or planet view is centred.
    func center(_ vp: Viewport) -> SIMD2<Double> { vp.systemCenter + pan }

    public init(place: Place, arrived: Double, jd: Double, tilt: Double, zoom: Double,
                show: StarsToShow = .all, tint: Bool = false, destination: Star.ID? = nil,
                selectedMoon: Int? = nil, spin: Double = 0, planetView: Planet.ID? = nil, roll: Double = 0) {
        self.place = place; self.arrived = arrived; self.jd = jd; self.tilt = tilt; self.zoom = zoom
        self.show = show; self.tint = tint; self.destination = destination; self.selectedMoon = selectedMoon
        self.spin = spin; self.planetView = planetView; self.roll = roll
    }
}

/// The screen in points: its size, the safe area at the top, and how much the sheet covers at the bottom.
public struct Viewport: Sendable, Equatable {
    public let width, height, top, bottom: Double
    /// Taken by panels docked down the left side of a wide window.
    public let left: Double

    public init(width: Double, height: Double, top: Double, bottom: Double, left: Double = 0) {
        self.width = width; self.height = height; self.top = top; self.bottom = bottom; self.left = left
    }

    /// A system is centred in the sky left visible between the top and the sheet.
    public var systemCenter: SIMD2<Double> { SIMD2((left + width) / 2, (top + height - bottom) / 2) }
    public var systemRadius: Double { min(width - left, height - top - bottom) * 0.37 }
}

/// The "Tap to open" target under a circled star: one box holding the star's name and the pill below it, computed
/// here so the button drawn over the sky and `Galaxy.tap` agree on exactly what is tappable.
public struct OpenBox: Equatable, Sendable {
    public let center: SIMD2<Double>
    public let size: SIMD2<Double>

    /// Where the "Tap to open" pill's top edge sits: the box's foot, one pill height up (#57).
    public var pillTop: Double { center.y + size.y / 2 - FocusLayout.openPillHeight }

    public func contains(_ point: SIMD2<Double>) -> Bool {
        abs(point.x - center.x) <= size.x / 2 && abs(point.y - center.y) <= size.y / 2
    }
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
    /// Where the star's name is drawn, by its top centre, below the orbits.
    public let nameAt: SIMD2<Double>
    /// The name's line, the gap under it, and the "Tap to open" pill, in points (#57): the pill sits
    /// `openGap` below the name, and the box holding both moves with it.
    public static let openNameHeight = 18.0
    public static let openGap = 16.0
    public static let openPillHeight = 44.0

    /// The name and the "Tap to open" pill below it as one tap target: the name's line, the 16-point
    /// gap, and the 44-point pill, and wide enough for the name at caption size (about 7 points a
    /// character) or the pill, whichever is wider.
    public let openBox: OpenBox

    /// Whether a point is inside the object's protected footprint: the orbits' bounding circle, or the label
    /// box below it. A star with no known planets has no footprint and no "Tap to open", so nothing is protected.
    /// A planet host with no measured orbit has only the label box: there are no orbits to bound.
    public func covers(_ point: SIMD2<Double>) -> Bool {
        guard !star.planets.isEmpty else { return false }
        let off = point - center
        return openBox.contains(point) || (star.reach != nil && (off * off).sum() <= radius * radius)
    }

    /// The name's place and the label box under a star at `center` whose orbits span `radius` points, squashed
    /// by the camera's tilt. The name sits below the orbits, capped so a huge system does not push it off the
    /// screen; the box runs from the name's top through the gap to the pill's foot (#57).
    static func label(center: SIMD2<Double>, radius: Double, squash: Double, name: String, viewport vp: Viewport)
        -> (nameAt: SIMD2<Double>, box: OpenBox) {
        let below = center.y + min(vp.height * 0.35, radius * max(0.2, abs(squash))) + 16
        let width = min(max(168, 32 + Double(name.count) * 7), max(168, vp.width - 16))
        let height = openNameHeight + openGap + openPillHeight
        return (SIMD2(center.x, below), OpenBox(center: SIMD2(center.x, below + height / 2), size: SIMD2(width, height)))
    }
}

/// How strongly to show a passed star's orbits, by how many points its widest orbit spans on a screen whose
/// shorter side is `side`. The web's drawFlyby() runs only at compressed scale, where its 1.5-unit threshold
/// is a compressed distance, so free roam (true scale only) uses the web's true-scale fade from drawFocus():
/// in as the widest orbit grows from 4 to 34 points. Out again once the narrowest one (`inner`) spans the screen,
/// so a star flown through does not fill the sky, but inner planets stay while their orbits are still in view.
public func flybyAlpha(radius: Double, inner: Double, side: Double) -> Double {
    max(0, min(1, (radius - 4) / 30, (2 * side - inner) / side))
}

public enum TapResult: Equatable, Sendable {
    case fly(Star.ID)
    case open(Star.ID, planet: Planet.ID?)
    /// One of the Sun's planets, tapped in its system: open its own view.
    case openPlanet(Planet.ID)
    case select(Planet.ID?)
    /// A moon picked by its JPL code; nil puts the moon down, keeping its parent picked.
    case selectMoon(Int?)
    case nothing
}

/// How a system (or the planet view inside it) is turned, and the sky around it: a spin in the orbit plane, then a
/// tilt, then a roll on the screen. A drag turns everything about the screen's own axes, both at the same rate, so
/// sideways and up and down behave the same however it is already turned.
public struct SystemAngles: Equatable, Sendable {
    public let tilt, spin, roll: Double

    public init(tilt: Double, spin: Double, roll: Double = 0) { self.tilt = tilt; self.spin = spin; self.roll = roll }

    /// An orbit-frame direction as the screen shows it: x right, y up, z toward the viewer.
    public func apply(_ p: SIMD3<Double>) -> SIMD3<Double> {
        let x = p.x * cos(spin) - p.y * sin(spin), across = p.x * sin(spin) + p.y * cos(spin)
        let y = across * cos(tilt) + p.z * sin(tilt), z = -across * sin(tilt) + p.z * cos(tilt)
        return SIMD3(x * cos(roll) - y * sin(roll), x * sin(roll) + y * cos(roll), z)
    }

    public func turned(dx: Double, dy: Double) -> SystemAngles {
        let a = dy * 0.008, b = dx * 0.008
        // Where the three axes end up: turned about the screen's horizontal, then its vertical.
        let axes: [SIMD3<Double>] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        let m = axes.map { axis in
            let p = apply(axis)
            let y = p.y * cos(a) + p.z * sin(a), z = -p.y * sin(a) + p.z * cos(a)
            return SIMD3(p.x * cos(b) + z * sin(b), y, -p.x * sin(b) + z * cos(b))
        }
        return SystemAngles(columns: m[0], m[1], m[2])
    }

    /// The angles that put the three axes at these places.
    init(columns x: SIMD3<Double>, _ y: SIMD3<Double>, _ z: SIMD3<Double>) {
        let flat = hypot(x.z, y.z)
        guard flat > 1e-9 else { // face-on or back-on: spin and roll are one turn, kept as spin
            self.init(tilt: z.z > 0 ? 0 : .pi, spin: atan2(z.z > 0 ? x.y : -x.y, x.x))
            return
        }
        var tilt = -atan2(flat, z.z), spin = atan2(x.z, y.z), roll = atan2(z.x, -z.y)
        if abs(roll) > .pi / 2 { // the same turn read the other way round, with the smaller roll
            tilt = -tilt
            spin += spin > 0 ? -.pi : .pi
            roll += roll > 0 ? -.pi : .pi
        }
        self.init(tilt: tilt, spin: spin, roll: roll)
    }
}

/// One step back from where the viewer is: a planet view returns to its star's
/// system (the planet still picked), a system returns to the galaxy, and anywhere
/// else the back button is not this step's to take.
public enum BackStep: Equatable, Sendable {
    case planetViewToSystem(Planet.ID)
    case systemToGalaxy
    case none
}

/// What the back switch says (#57): both segments of the breadcrumb — `title`, the place one
/// press returns to, named for the hierarchy (a planet view goes back to its star's system, so
/// it reads the star's name, and a system goes back to the galaxy), and `currentTitle`, where
/// the viewer is, the filled segment: the planet in its view, the star in its system.
public struct BackLabel: Equatable, Sendable {
    public let title: String
    public let currentTitle: String
    public let accessibilityLabel: String
}

/// A planet's own view: the planet centred (the view follows it as the clock
/// runs, so the centre holds still and the moons move), its moons enlarged
/// around it out to `radius`, and no other planets' orbits.
public struct PlanetViewLayout: Sendable {
    public let star: Star
    public let planet: Planet
    public let center: SIMD2<Double>
    /// How far the outermost moon's orbit reaches from the centre, in points.
    public let radius: Double
    /// The centred planet's, which grows and shrinks with the zoom.
    public let planetRadius: Double
    public let color: UInt32
    public let marks: [MoonMark]

    /// Whether the planet covers this moon.
    public func hides(_ mark: MoonMark) -> Bool { mark.depth < 0 && overlaps(mark) }
    /// Whether this moon is in front of the planet's face.
    public func crosses(_ mark: MoonMark) -> Bool { mark.depth >= 0 && overlaps(mark) }
    private func overlaps(_ mark: MoonMark) -> Bool { hypot(mark.at.x - center.x, mark.at.y - center.y) < planetRadius }
}

/// The catalog placed in the galaxy. Built once; every frame reads it.
public struct Galaxy: Sendable {
    public let catalog: Catalog
    /// The Solar System's moons (#46); empty when the caller did not load moons.csv.
    public let moons: [Moon]
    /// The dots that give Andromeda its shape; nil when the caller did not load them.
    public let andromeda: Andromeda?
    /// Each star's position at each scale, in catalog order; nil for the few with no measured distance.
    private let real, compressed: [SIMD3<Double>?]
    /// Each star's widest orbit in AU, in catalog order; nil when no orbit can be drawn. Worked out once, so a
    /// frame passing a star does not recompute every host's orbits to find the near ones.
    private let reaches: [Double?]
    private let widestReach: Double
    private let index: [Star.ID: Int]

    public init(_ catalog: Catalog, moons: [Moon] = [], andromeda: Data? = nil) {
        self.catalog = catalog
        self.moons = moons
        real = catalog.stars.map { $0.place(.real) }
        let center = catalog.stars.first { $0.id == "Andromeda" }?.place(.real)
        self.andromeda = center.flatMap { center in andromeda.flatMap { Andromeda($0, center: center) } }
        compressed = catalog.stars.map { $0.place(.compressed) }
        reaches = catalog.stars.map(\.reach)
        widestReach = reaches.compactMap { $0 }.max() ?? 0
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

    /// Whether a star is drawn and can be tapped under the sky options: the filter, except the Sun always shows, so
    /// home cannot be lost, and neither a trip's destination nor the star being viewed is hidden under the viewer.
    func shown(_ star: Star, _ snap: Snapshot) -> Bool {
        let kept = star.id == "Sun" || star.id == snap.destination
        switch snap.place {
        case .locked(let id, _), .system(let id, _, _):
            if star.id == id { return true }
            if !snap.background { return false }
        case .roam: break
        }
        return kept || snap.show.shows(star)
    }

    /// Calls `body` with each shown star's index and screen position (x, y, depth) that lands on or near the screen.
    public func forEachDot(_ snap: Snapshot, _ vp: Viewport, skipping skip: Int?, _ body: (Int, SIMD3<Double>) -> Void) {
        guard let eye = snap.place.eye else { return }
        for (i, at) in places(snap.place.scale).enumerated() where i != skip {
            guard let at, shown(catalog.stars[i], snap),
                  let p = eye.pose.project(at, width: vp.width, height: vp.height, near: eye.near),
                  p.x > -20, p.x < vp.width + 20, p.y > -20, p.y < vp.height + 20 else { continue }
            body(i, p)
        }
    }

    /// Near enough that Andromeda's own dots show it, so its single catalog dot is left out.
    public func showsAndromedaShape(_ snap: Snapshot) -> Bool {
        guard let andromeda, snap.place.scale == .real, let eye = snap.place.eye else { return false }
        let off = eye.pose.off(to: andromeda.center)
        return (off * off).sum() < 100 * Andromeda.radius * Andromeda.radius
    }

    /// Whether `id` is drawn by its dots here, so its single catalog dot is left out: Andromeda or a satellite of it.
    public func drawsAsCloud(_ id: Star.ID, _ snap: Snapshot) -> Bool {
        (id == "Andromeda" || andromeda?.clouds[id] != nil) && showsAndromedaShape(snap)
    }

    /// Calls `body` with each dot of Andromeda and its satellites that lands on screen. True scale only: compressed,
    /// each stays one dot.
    public func forEachAndromedaDot(_ snap: Snapshot, _ vp: Viewport, _ body: (Andromeda.Kind, SIMD3<Double>) -> Void) {
        guard let andromeda, snap.place.scale == .real, let eye = snap.place.eye else { return }
        func dot(_ place: SIMD3<Double>, _ kind: Andromeda.Kind) {
            guard let p = eye.pose.project(place, width: vp.width, height: vp.height, near: eye.near),
                  p.x > 0, p.x < vp.width, p.y > 0, p.y < vp.height else { return }
            body(kind, p)
        }
        for (name, cloud) in andromeda.clouds {
            guard let star = star(name), shown(star, snap), let center = star.place(.real) else { continue }
            for offset in cloud { dot(center + offset, .old) }
        }
        guard let star = star("Andromeda"), shown(star, snap) else { return }
        let off = eye.pose.off(to: andromeda.center), depth = (off * eye.pose.forward).sum()
        if depth < -Andromeda.radius { return } // wholly behind the eye
        let distance = (off * off).sum().squareRoot()
        let size = Andromeda.radius * min(vp.width, vp.height) * 0.95 / max(distance, Andromeda.radius)
        for point in andromeda.points.prefix(Andromeda.dotCount(screenRadius: size, total: andromeda.points.count)) {
            dot(point.place, point.kind)
        }
    }

    /// The star the locked view circles, with its orbits as they fade in.
    public func focus(_ snap: Snapshot, _ vp: Viewport) -> FocusLayout? {
        guard case .locked(let id, let camera) = snap.place, let i = index[id] else { return nil }
        let real = camera.scale == .real, star = catalog.stars[i], side = min(vp.width, vp.height)
        guard let place = places(camera.scale)[i], let p = camera.project(place, width: vp.width, height: vp.height) else { return nil }
        // At true scale the orbits are as big on screen as their real size makes them. Compressed, they are enlarged.
        let radius = real ? (star.reach ?? 1) * Scale.au * side * 0.95 / camera.dist : side * 1.8 / camera.dist
        let alpha = max(0, min(1, real ? (radius - 4) / 30 : (40 - camera.dist) / 25, snap.arrived))
        let center = SIMD2(p.x, p.y)
        // The orbit plane lies still in the galaxy, so it turns and tilts with the camera, over and under.
        let seen = OrbitAxes(of: star).seen(from: Heading(yaw: camera.yaw, pitch: camera.pitch, roll: camera.pose.roll))
        let warp = Warp(star: star, center: center, radius: radius, squash: cos(seen.tilt),
                        lift: sin(seen.tilt), spin: seen.spin, power: real ? 1 : 0.45, roll: seen.roll)
        let label = FocusLayout.label(center: center, radius: radius, squash: warp.squash, name: star.name, viewport: vp)
        return FocusLayout(star: star, center: center, radius: radius, alpha: alpha, warp: warp,
                           marks: alpha > 0 ? warp.marks(for: star, at: snap.jd) : [],
                           nameAt: label.nameAt, openBox: label.box)
    }

    /// The "Tap to open" button under the circled star, when there is one: the locked view, the flight arrived,
    /// close enough that a tap opens the system, and planets known to open. A star with no known planets has no
    /// such button, and neither does a non-star (a cluster or a galaxy has no system to open). The box is the
    /// layout's, so the button drawn is the box `tap` protects.
    public func openLabel(_ snap: Snapshot, _ vp: Viewport) -> (star: Star, nameAt: SIMD2<Double>, box: OpenBox)? {
        guard case .locked(_, let camera) = snap.place, snap.arrived >= 1, let layout = focus(snap, vp),
              layout.star.kind == "star", !layout.star.planets.isEmpty, isClose(to: layout.star, camera) else { return nil }
        return (layout.star, layout.nameAt, layout.openBox)
    }

    /// Stars whose orbits show because the eye is passing close to them in free roam, nearest first: the web's
    /// drawFlyby() choice (the two planet hosts nearest by depth), drawn at true size with `flybyAlpha`, while any of
    /// their orbits can reach the screen: a star just off its edge still has planets in view. Empty outside free roam, where the locked view already draws its star's orbits.
    public func flybys(_ snap: Snapshot, _ vp: Viewport) -> [FocusLayout] {
        guard case .roam(let pose) = snap.place, widestReach > 0 else { return [] }
        let side = min(vp.width, vp.height), focal = side * 0.95
        // Nothing can show from farther than this: even the widest orbit spans 4 points at `maxDepth`, a point on screen
        // is at most the screen's half-diagonal over the focal length farther than its depth, and the star is at most
        // its orbits' reach, across and down, from one.
        let maxDepth = widestReach * Scale.au * focal / 4
        let cutoff = maxDepth * (1 + pow(vp.width / 2 / focal, 2) + pow(vp.height / 2 / focal, 2)).squareRoot() + 1.5 * widestReach * Scale.au
        var found: [(depth: Double, star: Star, center: SIMD2<Double>, radius: Double, alpha: Double)] = []
        for (i, at) in real.enumerated() {
            guard let at, let reach = reaches[i], shown(catalog.stars[i], snap) else { continue }
            let off = pose.off(to: at)
            if (off * off).sum() > cutoff * cutoff { continue }
            guard let p = pose.project(at, width: vp.width, height: vp.height, near: Pose.near) else { continue }
            let radius = reach * Scale.au * focal / p.z
            guard p.x > -radius, p.x < vp.width + radius, p.y > -radius, p.y < vp.height + radius else { continue }
            let narrowest = catalog.stars[i].orbits.map(\.orbit.axis).min() ?? reach
            let alpha = flybyAlpha(radius: radius, inner: radius * narrowest / reach, side: side)
            if alpha > 0 { found.append((p.z, catalog.stars[i], SIMD2(p.x, p.y), radius, alpha)) }
        }
        // The orbit plane lies still in the galaxy, so it is seen from the direction the star is in, not the one the eye
        // faces: turning in place moves a system across the screen without tilting or spinning it.
        return found.sorted { $0.depth < $1.depth }.prefix(2).map { near in
            let at = near.star.place(.real)!, to = pose.off(to: at), away = (to * to).sum().squareRoot()
            let yaw = atan2(to.x, to.z), pitch = asin(to.y / away)
            // The screen turns by however the eye shows the level line across the sight, its own roll included.
            let across = at + SIMD3(cos(yaw), 0, -sin(yaw)) * away * 1e-6
            let side = pose.project(across, width: vp.width, height: vp.height, near: Pose.near)
            let roll = side.map { atan2(near.center.y - $0.y, $0.x - near.center.x) } ?? pose.roll
            let seen = OrbitAxes(of: near.star).seen(from: Heading(yaw: yaw, pitch: pitch, roll: roll))
            let warp = Warp(star: near.star, center: near.center, radius: near.radius,
                            squash: cos(seen.tilt), lift: sin(seen.tilt), spin: seen.spin, power: 1, roll: seen.roll)
            let label = FocusLayout.label(center: near.center, radius: near.radius, squash: warp.squash,
                                          name: near.star.name, viewport: vp)
            return FocusLayout(star: near.star, center: near.center, radius: near.radius, alpha: near.alpha,
                               warp: warp, marks: warp.marks(for: near.star, at: snap.jd),
                               nameAt: label.nameAt, openBox: label.box)
        }
    }

    /// The opened system, face-on at tilt 0, filling the sky above the sheet. nil
    /// inside a planet view, where no other planets' orbits are drawn.
    public func system(_ snap: Snapshot, _ vp: Viewport) -> (star: Star, warp: Warp, marks: [PlanetMark])? {
        guard snap.planetView == nil, case .system(let id, _, _) = snap.place, let star = star(id) else { return nil }
        let warp = Warp(star: star, center: snap.center(vp), radius: vp.systemRadius * snap.zoom,
                        squash: cos(snap.tilt), lift: sin(snap.tilt), spin: snap.spin,
                        power: snap.place.scale == .real ? 1 : 0.45, roll: snap.roll)
        return (star, warp, warp.marks(for: star, at: snap.jd))
    }

    /// The sky behind the open system or planet view, seen from its star and turned with it: each star's catalog
    /// index and where it shows. Empty elsewhere.
    public func backdrop(_ snap: Snapshot, _ vp: Viewport) -> [(index: Int, at: SIMD2<Double>)] {
        guard case .system(let id, _, _) = snap.place, let home = index(of: id) else { return [] }
        let places = places(.real), angles = SystemAngles(tilt: snap.tilt, spin: snap.spin, roll: snap.roll)
        guard let here = places[home] else { return [] }
        // The orbit frame's axes among the stars. Other systems lie face-on to Earth, north up; our own lies in the
        // ecliptic, x toward the equinox. (The catalog's y is the north pole, its z right ascension 90°.)
        let distance = (here * here).sum().squareRoot()
        let right, up, out: SIMD3<Double>
        if distance < 1e-9 {
            let ecliptic = OrbitAxes(of: .sun)
            (right, up, out) = (ecliptic.x, ecliptic.y, ecliptic.z)
        } else {
            let away = here / distance
            let north = SIMD3(0, 1, 0) - away * away.y
            up = north / max(1e-9, (north * north).sum().squareRoot())
            right = [up.y * away.z - up.z * away.y, up.z * away.x - up.x * away.z, up.x * away.y - up.y * away.x]
            out = -away
        }
        let focal = min(vp.width, vp.height) * 0.95, center = snap.center(vp)
        var dots: [(index: Int, at: SIMD2<Double>)] = []
        for (i, place) in places.enumerated() where i != home {
            guard let place, shown(catalog.stars[i], snap) else { continue }
            let off = place - here, length = (off * off).sum().squareRoot()
            guard length > 0 else { continue }
            let d = angles.apply(SIMD3((off * right).sum(), (off * up).sum(), (off * out).sum()) / length)
            guard d.z < -0.05 else { continue } // beside or behind the viewer
            let at = SIMD2(center.x - d.x / d.z * focal, center.y + d.y / d.z * focal)
            if at.x > 0, at.x < vp.width, at.y > 0, at.y < vp.height { dots.append((i, at)) }
        }
        return dots
    }

    /// The major moons as small dots round the Sun's planet dots, wherever its orbits are drawn: the system view,
    /// circling the Sun and flying past it. Only the fitted moons, whose positions are accurate. Directions are
    /// true, distances a few points on a log scale. None while the orbits, or a planet's distance from the Sun, are
    /// too small for them to read.
    public func moonDots(_ star: Star, _ warp: Warp, _ marks: [PlanetMark], at jd: Double, party: Bool = false) -> [MoonMark] {
        guard star.name == "Sun", warp.radius >= 60 else { return [] }
        let fitted = moons.filter { MoonFit.dotted.contains($0.code) }
        return marks.flatMap { mark in
            let outer = mark.drawn(party: party) + (party && mark.isBig ? 33 : 12)
            let out = mark.at - warp.center
            guard hypot(out.x, out.y) > outer + 6 else { return [MoonMark]() } // they would sit on the Sun
            return OrreryKit.moonMarks(fitted, star: star.name, parent: mark.planet.name, center: mark.at,
                                       maxRadius: outer, squash: warp.squash, lift: warp.lift, spin: warp.spin,
                                       roll: warp.roll, dotScale: party ? 0.6 : 0.75, inner: (mark.drawn(party: party) + 4) / outer,
                                       paths: false, selectedCode: nil, at: jd)
        }
    }

    /// Whether tapping this planet in its star's system opens its own view: only the
    /// Sun's planets do. Every exoplanet is just selected.
    public func opensPlanetView(star: Star.ID, planet: Planet.ID) -> Bool {
        star == "Sun" && self.star(star)?.planets.contains { $0.id == planet } == true
    }

    /// The open planet view, or nil when none is open: the picked planet must be
    /// the one whose view it is. The moons fill the sky above
    /// the sheet as a system does, enlarged on the log scale, turned by the same
    /// tilt and spin as the system behind it.
    public func planetView(_ snap: Snapshot, _ vp: Viewport) -> PlanetViewLayout? {
        guard case .system(let id, let picked?, _) = snap.place, snap.planetView == picked,
              opensPlanetView(star: id, planet: picked),
              let star = star(id), let planet = star.planets.first(where: { $0.id == picked }) else { return nil }
        let radius = vp.systemRadius * snap.zoom
        let planetRadius = planetShare(of: picked) * nearestOrbit * radius
        // The moons' dots stop growing once the planet is `full` points in radius: the system-view dot (Warp.marks)
        // grown for the centre, within bounds.
        let dot = max(3, min(11, 2.2 * (planet.radius ?? 1.5).squareRoot())), full = max(9, min(20, dot * 2.5))
        let marks = OrreryKit.moonMarks(moons, star: id, parent: picked, center: snap.center(vp),
                                        maxRadius: radius, squash: cos(snap.tilt), lift: sin(snap.tilt),
                                        spin: snap.spin, roll: snap.roll, dotScale: 1.6 * min(full, planetRadius) / full,
                                        selectedCode: snap.selectedMoon, at: snap.jd)
        return PlanetViewLayout(star: star, planet: planet, center: snap.center(vp), radius: radius,
                                planetRadius: planetRadius,
                                color: planetColor(temp: planet.temp), marks: marks)
    }

    /// The planet view's moons, the ones that can be tapped; empty outside it. The
    /// small dots drawn elsewhere come from `moonDots`.
    public func moonMarks(_ snap: Snapshot, _ vp: Viewport) -> [MoonMark] {
        planetView(snap, vp)?.marks ?? []
    }

    /// What the back switch reads from here, matching `backStep` (#57): in a planet view
    /// ( Sun | Jupiter ), in a system ( Galaxy | Sun ), and nil where there is no back switch.
    public func backLabel(place: Place, planetView: Planet.ID?) -> BackLabel? {
        switch place {
        case .system(let id, let planet?, _) where planetView == planet:
            let name = star(id)?.name ?? id
            let current = star(id)?.planets.first { $0.id == planet }?.shortName ?? planet
            return BackLabel(title: name, currentTitle: current,
                             accessibilityLabel: "Back to the \(name) system")
        case .system(let id, _, _):
            return BackLabel(title: "Galaxy", currentTitle: star(id)?.name ?? id,
                             accessibilityLabel: "Back to the galaxy")
        case .roam, .locked:
            return nil
        }
    }

    /// Where one press of the back button goes from here.
    public func backStep(_ snap: Snapshot) -> BackStep {
        switch snap.place {
        case .system(_, let planet?, _) where snap.planetView == planet: .planetViewToSystem(planet)
        case .system: .systemToGalaxy
        case .roam, .locked: .none
        }
    }

    /// What the facts panel's title names, and so what the flat heart left of the title acts on (#55): a moon
    /// picked in its planet's view, the planet picked in a system, the star whose system is open with no
    /// planet picked, or a non-star (a cluster, a galaxy) circled in the locked view, whose facts are its
    /// panel. nil where there is no panel title: free roam, and a circled star, whose heart is on the sky
    /// left of its name instead. `moon` is the picked moon, as `SavedLocation` takes it; a moon code with no
    /// moon handed in, or the wrong one, falls back to the planet, never to the wrong object. The object is
    /// the one saving from here keeps, so the heart's filled state and its tap always agree.
    public func titleObject(_ snap: Snapshot, moon: Moon?) -> SavedLocation.Object? {
        switch snap.place {
        case .system(let id, let planetID, _):
            guard let star = star(id) else { return nil }
            guard let planetID, let planet = star.planets.first(where: { $0.id == planetID }) else {
                return .star(id)
            }
            if snap.planetView == planetID, let code = snap.selectedMoon,
               let moon, moon.code == code, moon.parent == planetID {
                return .moon(name: moon.name, code: code, planet: planetID, star: id)
            }
            return .planet(planet.id, star: id)
        case .locked(let id, _):
            guard let star = star(id), star.kind != "star" else { return nil }
            return .star(id)
        case .roam:
            return nil
        }
    }

    /// How far you are from the selected object, such as "0.12 AU", for the control bar: the circled one in the locked
    /// view, the picked planet or moon, else the star or planet in the middle. Outside the locked view the eye is as
    /// far off as it would be to see the orbits this big (in a planet view, the outer moon's, the inner ones being
    /// log-spaced). nil at compressed scale, where no drawn distance is real. Free roam names it on the sky.
    public func awayText(_ snap: Snapshot, _ vp: Viewport) -> String? {
        guard snap.place.scale == .real else { return nil }
        let units: Double
        switch snap.place {
        case .locked(let id, let camera):
            guard let at = star(id)?.place(.real) else { return nil }
            let off = camera.pose.off(to: at)
            units = (off * off).sum().squareRoot()
        case .system(_, let picked, _):
            let focal = min(vp.width, vp.height) * 0.95
            if let view = planetView(snap, vp) {
                let orbits = view.marks.map(\.moon.aKm)
                var km: Double
                if let outer = orbits.max(), let inner = orbits.min() {
                    // Where `moonMarks` draws the outer orbit: a lone moon sits at 0.7 of the radius.
                    km = focal * outer / (view.radius * (outer > inner ? 1 : 0.7))
                } else {
                    // With no moons, the planet itself is what is seen this big.
                    guard let earths = view.planet.radius else { return nil }
                    km = focal * earths * 6371 / view.planetRadius
                }
                if let mark = view.marks.first(where: { $0.moon.code == snap.selectedMoon }) {
                    // `depth` is the cosine between the moon's direction and the eye's.
                    let p = mark.moon.positionKm(at: snap.jd), r = (p * p).sum().squareRoot()
                    km = max(0, km * km + r * r - 2 * km * r * mark.depth).squareRoot()
                }
                units = km / OrbitAxes.kmPerAU * Scale.au
            } else {
                guard let system = system(snap, vp), !system.marks.isEmpty else { return nil }
                let perPoint = system.warp.reach / system.warp.radius
                var au = focal * perPoint
                if let mark = system.marks.first(where: { $0.planet.id == picked }) {
                    let across = mark.at - system.warp.center
                    au = hypot((across * across).sum().squareRoot() * perPoint, au - mark.depth)
                }
                units = au * Scale.au
            }
        case .roam:
            return nil
        }
        return countdownText(parsecs: units * Scale.parsecs, speed: 0)
            .replacingOccurrences(of: " light years", with: " ly")
    }

    /// How strongly the flat heart left of a circled star's name on the sky shows, 0 to 1 (#55): it is for
    /// the star you are close to, where a tap opens it — full within two arrival distances, gone at three,
    /// where `isClose` ends. A star with nothing to fit always has it, and a galaxy has it too. Everywhere
    /// else there is no sky heart: in a system and circling a cluster the heart is in the panel, by the
    /// title, and free roam picks nothing.
    public func skyHeartAlpha(_ snap: Snapshot) -> Double {
        switch snap.place {
        case .locked(let id, let camera):
            guard let star = star(id), star.kind == "star" || star.kind == "galaxy" else { return 0 }
            return camera.scale.arrival(at: star).map { max(0, min(1, 3 - camera.dist / $0)) } ?? 1
        case .roam, .system:
            return 0
        }
    }

    /// How near the Sun a tap goes to it: its 7-point ring, and a fingertip.
    static let sunRing = 12.0

    /// The moon a tap means: a dot under the finger, else the nearest orbit line
    /// drawn under it, else a dot within reach. Inner dots sit close enough to
    /// other moons' lines that reach alone would swallow them. A dot the planet
    /// covers cannot be tapped, but the line it is on can.
    private func moon(at point: SIMD2<Double>, in view: PlanetViewLayout, within reach: Double) -> Int? {
        let near = reach / 2
        let dot = view.marks.filter { !view.hides($0) }.map { (code: $0.moon.code, gap: hypot($0.at.x - point.x, $0.at.y - point.y)) }
            .min { $0.gap < $1.gap }
        if let dot, dot.gap < near { return dot.code }
        if let line = line(at: point, in: view, within: near, { [$0.path] }) { return line }
        return dot.flatMap { $0.gap < reach ? $0.code : nil }
    }

    /// The moon whose orbit line, or the given part of it, runs nearest a tap.
    private func line(at point: SIMD2<Double>, in view: PlanetViewLayout, within reach: Double,
                      _ parts: (MoonMark) -> [[SIMD2<Double>]]) -> Int? {
        view.marks.filter(\.showsOrbit).map { mark in
            (code: mark.moon.code,
             gap: parts(mark).flatMap { zip($0, $0.dropFirst()) }.map { distance(from: point, to: $0, $1) }.min() ?? .infinity)
        }
        .filter { $0.gap < reach }.min { $0.gap < $1.gap }?.code
    }

    private func distance(from p: SIMD2<Double>, to a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let along = b - a
        let length = (along * along).sum()
        let t = length > 0 ? max(0, min(1, ((p - a) * along).sum() / length)) : 0
        let off = p - (a + along * t)
        return hypot(off.x, off.y)
    }

    public func tap(at point: SIMD2<Double>, _ snap: Snapshot, _ vp: Viewport, within reach: Double = 22) -> TapResult {
        let layout = focus(snap, vp)
        var circled: Star.ID?
        switch snap.place {
        case .system(let id, _, _):
            // Inside a planet view a tap picks a moon, or puts the picked moon down;
            // it never leaves the view (the back button does that) and a moon has
            // no view of its own to open.
            if snap.planetView != nil {
                guard let view = planetView(snap, vp) else { return .nothing }
                // The centred planet wins over a moon dot behind it, but not over one crossing its face.
                if hypot(view.center.x - point.x, view.center.y - point.y) <= view.planetRadius + 4 {
                    let gap = { (mark: MoonMark) in hypot(mark.at.x - point.x, mark.at.y - point.y) }
                    let crossing = view.marks.filter { $0.depth >= 0 && gap($0) <= $0.radius + 4 }.min { gap($0) < gap($1) }
                    if let crossing { return .selectMoon(crossing.moon.code) }
                    // Nor over an orbit line in front of it. On a small planet the finger has to be nearer the line.
                    let near = min(reach / 2, view.planetRadius / 8)
                    if let line = line(at: point, in: view, within: near, { $0.orbit(near: true) }) { return .selectMoon(line) }
                    return snap.selectedMoon == nil ? .nothing : .selectMoon(nil)
                }
                if let moon = moon(at: point, in: view, within: reach) { return .selectMoon(moon) }
                return snap.selectedMoon == nil ? .nothing : .selectMoon(nil)
            }
            guard let system = system(snap, vp) else { return .select(nil) }
            guard case .planet(let p)? = hit(system.marks, star: snap.center(vp), at: point, within: reach)
            else { return .select(nil) }
            return opensPlanetView(star: id, planet: p) ? .openPlanet(p) : .select(p)
        case .roam:
            // What you are passing is in front of every star, so its planets are tapped and never a star behind them.
            for passed in flybys(snap, vp) where passed.alpha > Self.solid {
                switch hit(passed.marks, star: passed.center, at: point, within: reach) {
                case .planet(let planet)?: return .open(passed.star.id, planet: planet)
                case .star?: return .fly(passed.star.id)
                case nil: break
                }
                let moon = moonDots(passed.star, passed.warp, passed.marks, at: snap.jd, party: snap.party)
                    .map { (parent: $0.moon.parent, gap: hypot($0.at.x - point.x, $0.at.y - point.y)) }.min { $0.gap < $1.gap }
                if let moon, moon.gap <= reach, let mark = passed.marks.first(where: { $0.planet.name == moon.parent }) {
                    return .open(passed.star.id, planet: mark.planet.id)
                }
            }
        case .locked(let id, let camera):
            circled = id
            if let layout {
                if let target = hit(layout.marks, star: layout.center, at: point, within: reach) {
                    // A non-star has no system to open; its facts are already up (Sky.sheet).
                    guard layout.star.kind == "star" else { return .nothing }
                    guard isClose(to: layout.star, camera) else { return .fly(id) }
                    if case .planet(let p) = target { return .open(id, planet: p) }
                    return .open(id, planet: nil)
                }
                // Close to a star with planets, a tap anywhere in its footprint — the orbits' bounding circle
                // or the "Tap to open" box — opens the system. It never falls through to a background star (or
                // the Sun) that happens to lie under the finger, at true scale as at compressed.
                if isClose(to: layout.star, camera), layout.covers(point) { return .open(id, planet: nil) }
            }
        }
        // The Sun's labelled ring wins over the crowd of stars that surround it on screen from afar.
        if circled != "Sun", let sun = snap.place.project(.zero, vp) {
            let off = SIMD2(sun.x, sun.y) - point
            if (off * off).sum() <= Self.sunRing * Self.sunRing { return .fly("Sun") }
        }
        // Enlarged orbits cover the stars behind them, which are dimmed and cannot be tapped. Close to a star
        // with planets the footprint above has already opened it; this still guards the rest.
        let cover = layout.flatMap { $0.alpha > 0 && snap.place.scale == .compressed ? $0 : nil }
        var best: (index: Int, distance: Double)?
        forEachDot(snap, vp, skipping: circled.flatMap { index[$0] }) { i, p in
            let at = SIMD2(p.x, p.y), d = ((at - point) * (at - point)).sum().squareRoot()
            if let cover, ((at - cover.center) * (at - cover.center)).sum().squareRoot() <= cover.radius { return }
            if d < best?.distance ?? reach { best = (i, d) }
        }
        return best.map { .fly(catalog.stars[$0.index].id) } ?? .nothing
    }
}

extension Galaxy {
    /// A spread by `ratio` brings the eye ratio^6 times nearer a star dead ahead: twice the locked view's true-scale zoom,
    /// so a walk crosses the star cloud in tens of pinches rather than hundreds.
    static let walkSpeed = 6.0
    /// Beside a star, a step is as long as if the star were this far: a tenth of an AU, so a spread still moves.
    static let walkFloor = 0.1 * Scale.au

    /// Free roam's pinch, one touch event at a time. The eye moves the way it faces by a share of the distance to the
    /// nearest star, so it is slow beside a star and fast in the void, and it stays within the roam edge
    /// of the Sun. A ratio under 1 walks backward.
    public func walked(_ pose: Pose, by ratio: Double) -> Pose {
        var moved = pose
        moved.offset += pose.forward * max(Self.walkFloor, nearest(to: pose.position)?.distance ?? .infinity) * (1 - pow(ratio, -Self.walkSpeed))
        let edge = Scale.roamEdge, out = (moved.position * moved.position).sum().squareRoot()
        if out > edge { moved.position *= edge / out }
        return moved
    }

    /// The center cross points at a star within this many radians of dead ahead: a degree, about 6 points on a phone.
    public static let aim = Double.pi / 180
    /// A star nearer the eye than this is named wherever the eye looks: a light year, about where the Sun's Oort cloud
    /// ends, so it means being among a star's own comets, and the nearest neighbors are still several times farther.
    public static let nearby = Scale.lightYear

    /// With Realism, the cross only points at a star at least this opaque, about magnitude 5, so it never names a star
    /// too faint to see: the renderer draws a magnitude-6 star, 5% opaque, as a speck no one can make out.
    public static let seen = 0.15

    /// The one star free roam names under the center cross, and how far it is: the shown star the cross points at,
    /// nearest dead ahead, or else the nearest shown star within `nearby`. nil outside free roam.
    public func tagged(_ snap: Snapshot, realism: Bool = false) -> (star: Star, distance: Double)? {
        guard case .roam(let pose) = snap.place else { return nil }
        let forward = pose.forward, within = cos(Self.aim)
        var pointed: (index: Int, cosine: Double, distance: Double)?, close: (index: Int, distance: Double)?
        for (i, at) in real.enumerated() {
            guard let at else { continue }
            let off = pose.off(to: at), distance = (off * off).sum().squareRoot()
            guard distance > 0, shown(catalog.stars[i], snap) else { continue }
            let cosine = (off * forward).sum() / distance
            if cosine >= within, cosine > pointed?.cosine ?? -1,
               !realism || catalog.stars[i].id == "Sun" // always ringed and named, so always seen
                || starDot(catalog.stars[i], distance: distance * Scale.parsecs, focal: 1).opacity >= Self.seen {
                pointed = (i, cosine, distance)
            }
            if distance < Self.nearby, distance < close?.distance ?? .infinity { close = (i, distance) }
        }
        return (pointed.map { ($0.index, $0.distance) } ?? close).map { (catalog.stars[$0.0], $0.1) }
    }

    /// How far a passed star's planets must have faded in to be pointed at or tapped.
    static let solid = 0.3

    /// The planet under the center cross in free roam, and how far it is: one the eye is passing close enough to for its
    /// dot to show. Its dot covers whatever star lies behind it, so it is named instead; but not when its own star is nearer the cross.
    public func taggedPlanet(_ snap: Snapshot, _ vp: Viewport) -> (planet: Planet, distance: Double)? {
        guard case .roam(let pose) = snap.place else { return nil }
        let middle = SIMD2(vp.width, vp.height) / 2, aim = min(vp.width, vp.height) * 0.95 * tan(Self.aim)
        let miss = { (at: SIMD2<Double>) in hypot(at.x - middle.x, at.y - middle.y) }
        let under = flybys(snap, vp).filter { $0.alpha > Self.solid }.flatMap { passed in
            passed.marks.filter { miss($0.at) <= max(aim, $0.radius * 2) && miss($0.at) < miss(passed.center) }.map { (passed.star, $0) }
        }
        guard let (star, mark) = under.min(by: { miss($0.1.at) < miss($1.1.at) }), let at = star.place(.real),
              let km = offsetKm(of: .planet(mark.planet.id, star: star.id), at: snap.jd) else { return nil }
        let off = pose.off(to: at) + km * Scale.km
        return (mark.planet, (off * off).sum().squareRoot())
    }

    /// The star nearest a place in the galaxy at true scale, and how far it is.
    public func nearest(to point: SIMD3<Double>) -> (id: Star.ID, distance: Double)? {
        var best: (index: Int, squared: Double)?
        for (i, at) in real.enumerated() {
            guard let at else { continue }
            let squared = ((at - point) * (at - point)).sum()
            if squared < best?.squared ?? .infinity { best = (i, squared) }
        }
        return best.map { (catalog.stars[$0.index].id, $0.squared.squareRoot()) }
    }
}
