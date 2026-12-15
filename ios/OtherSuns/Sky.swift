import Foundation
import Observation
import OrreryKit

/// The app's one view model. It owns where the viewer is, the galaxy camera, the system view's tilt and zoom, the clock,
/// and which extra sheet is up. Motion is a function of time: a frame reads `snapshot(at:)` and nothing changes per frame.
@MainActor @Observable
final class Sky {
    enum Sheet: String, Identifiable {
        case facts, search, about
        var id: Self { self }
    }

    struct Flight {
        static let duration = 2.0 // every trip takes this long, so longer ones move faster
        let start: TimeInterval
        let from, goal: SIMD3<Double>
        let fromDist: Double
        /// nil once the viewer pinches: their zoom wins.
        var toDist: Double?
    }

    /// Julian date, running at 10^speed days a second while playing.
    struct Clock {
        private(set) var jd: Double
        private(set) var since: TimeInterval
        private(set) var playing = true
        private(set) var speed = 0.7

        func jd(at t: TimeInterval) -> Double { playing ? jd + (t - since) * pow(10, speed) : jd }

        mutating func set(playing: Bool? = nil, speed: Double? = nil, at t: TimeInterval) {
            jd = jd(at: t)
            since = t
            if let playing { self.playing = playing }
            if let speed { self.speed = speed }
        }
    }

    static let overview = Camera(yaw: 0.6, pitch: 0.35, dist: 70, target: .zero)
    static let zoomRange = 1.5...300.0

    let galaxy: Galaxy
    private(set) var place: Place = .galaxy(focus: nil)
    /// Search or About, over whatever else is showing.
    var overlay: Sheet?
    private(set) var clock: Clock
    var reduceMotion = false
    /// Radians a second the galaxy turns by itself once left alone for `driftDelay` seconds.
    var driftRate = 0.02
    var driftDelay = 4.0

    private var camera = overview
    private var flight: Flight?
    private var idleSince: TimeInterval
    private var tilt = 0.0
    private var zoom = 1.0
    private var pinchFrom: Double?

    init(galaxy: Galaxy, now t: TimeInterval) {
        self.galaxy = galaxy
        clock = Clock(jd: Date(timeIntervalSinceReferenceDate: t).timeIntervalSince1970 / 86400 + 2440587.5, since: t)
        idleSince = t
    }

    /// The facts sheet belongs to the system view; Search and About replace it while they are up.
    var sheet: Sheet? {
        if let overlay { return overlay }
        if case .system = place { return .facts }
        return nil
    }

    func snapshot(at t: TimeInterval) -> Snapshot {
        Snapshot(place: place, camera: camera(at: t), arrived: flight.map { max(0, (progress($0, t) - 0.6) / 0.4) } ?? 1,
                 jd: clock.jd(at: t), tilt: tilt, zoom: zoom)
    }

    // MARK: Intents

    func drag(dx: Double, dy: Double, at t: TimeInterval) {
        switch place {
        case .galaxy:
            settle(t)
            camera.yaw += dx * 0.005
            camera.pitch = max(-1.5, min(1.5, camera.pitch + dy * 0.005))
        case .system:
            tilt = (tilt + dy * 0.008).truncatingRemainder(dividingBy: 2 * .pi)
        }
    }

    /// `scale` is the pinch's magnification since it began.
    func pinch(_ scale: Double, at t: TimeInterval) {
        switch place {
        case .galaxy:
            settle(t)
            if pinchFrom == nil { pinchFrom = camera.dist; flight?.toDist = nil }
            camera.dist = max(Self.zoomRange.lowerBound, min(Self.zoomRange.upperBound, pinchFrom! / scale))
        case .system:
            if pinchFrom == nil { pinchFrom = zoom }
            zoom = max(0.3, min(20, pinchFrom! * scale))
        }
    }

    func pinchEnded() { pinchFrom = nil }

    func tap(at point: SIMD2<Double>, in viewport: Viewport, at t: TimeInterval) {
        switch galaxy.tap(at: point, snapshot(at: t), viewport) {
        case .fly(let id): fly(to: id, at: t)
        case .open(let id, let planet): open(id, planet: planet, at: t)
        case .select(let planet): if case .system(let id, _) = place { place = .system(id, planet: planet) }
        case .nothing: break
        }
    }

    /// Fly to a star in the galaxy, or with nil back out to the Sun.
    func fly(to id: Star.ID?, at t: TimeInterval) {
        settle(t)
        flight = Flight(start: t, from: camera.target, goal: id.flatMap(galaxy.place(of:)) ?? .zero,
                        fromDist: camera.dist, toDist: id == nil ? Self.overview.dist : Galaxy.arrival)
        place = .galaxy(focus: id)
        if let id { pace(for: id, at: t) }
    }

    func open(_ id: Star.ID, planet: Planet.ID? = nil, at t: TimeInterval) {
        settle(t)
        flight = nil
        if case .galaxy(let focus) = place, focus != id { pace(for: id, at: t) }
        place = .system(id, planet: planet)
        tilt = 0
        zoom = 1
    }

    /// Out of a system, beside its star; or, already in the galaxy, back out to the Sun.
    func back(at t: TimeInterval) {
        guard case .system(let id, _) = place else { return fly(to: nil, at: t) }
        let at = galaxy.place(of: id)
        camera.target = at ?? .zero
        camera.dist = at == nil ? Self.overview.dist : Galaxy.arrival
        flight = nil
        idleSince = t
        place = .galaxy(focus: at == nil ? nil : id)
    }

    /// From search: fly there through the galaxy, or open the system straight away if it has no place in it.
    func visit(_ id: Star.ID, at t: TimeInterval) {
        overlay = nil
        guard galaxy.place(of: id) != nil else { return open(id, at: t) }
        if case .system = place { back(at: t) }
        fly(to: id, at: t)
    }

    func togglePlay(at t: TimeInterval) { clock.set(playing: !clock.playing, at: t) }
    func setSpeed(_ speed: Double, at t: TimeInterval) { clock.set(speed: speed, at: t) }

    // MARK: Motion

    private func progress(_ f: Flight, _ t: TimeInterval) -> Double { reduceMotion ? 1 : (t - f.start) / Flight.duration }

    private func camera(at t: TimeInterval) -> Camera {
        var c = camera
        if !reduceMotion { c.yaw += max(0, t - idleSince - driftDelay) * driftRate }
        if let f = flight {
            let pose = flightPose(from: f.from, to: f.goal, fromDist: f.fromDist, toDist: f.toDist ?? c.dist, done: progress(f, t))
            c.target = pose.target
            c.dist = pose.dist
        }
        return c
    }

    /// Writes the moving camera down at time t, before a touch changes it.
    private func settle(_ t: TimeInterval) {
        camera = camera(at: t)
        idleSince = t
        if let f = flight, progress(f, t) >= 1 { flight = nil }
    }

    /// A speed that takes the innermost planet round in about four seconds.
    private func pace(for id: Star.ID, at t: TimeInterval) {
        guard let fastest = galaxy.star(id)?.orbits.map(\.orbit.period).min() else { return }
        clock.set(speed: log10(fastest / 4), at: t)
    }
}
