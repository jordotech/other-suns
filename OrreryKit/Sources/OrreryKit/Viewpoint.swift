import Foundation

/// Everything that decides what a viewer sees, in space and time, and nothing about their screen: where the eye is,
/// which way it faces, the date, and how fast time runs. As JSON it can be sent to a friend, and a list of them is a
/// flight path. The place is measured from a nearby object, so it stays precise far from the Sun, and stays put beside
/// the object when a later catalog or orbit moves it.
public struct Viewpoint: Codable, Equatable, Sendable {
    /// Raised when an older app would misread a newer viewpoint, so that it refuses it instead.
    public static let version = 1

    /// The star the place is measured from, or its planet, or that planet's moon by its JPL code.
    public struct Anchor: Codable, Equatable, Sendable {
        public var star: Star.ID
        public var planet: Planet.ID?
        public var moon: Int?

        public init(star: Star.ID, planet: Planet.ID? = nil, moon: Int? = nil) {
            self.star = star; self.planet = planet; self.moon = moon
        }

        /// nil for a moon of no planet.
        var object: SavedLocation.Object? {
            switch (planet, moon) {
            case (nil, nil): .star(star)
            case (let planet?, nil): .planet(planet, star: star)
            case (let planet?, let code?): .moon(name: "", code: code, planet: planet, star: star) // found by its code
            case (nil, _?): nil
            }
        }
    }

    public let version: Int
    public let anchor: Anchor
    /// Km from the anchor's centre along the galaxy's axes: x to the March equinox, y to the celestial north pole, z to
    /// right ascension 6 h.
    public let offsetKm: SIMD3<Double>
    /// Radians, as `Heading` has them.
    public let yaw, pitch, roll: Double
    /// The date by the clock on the wall, as a Julian date.
    public let jd: Double
    /// How fast time runs, or would if it were not paused.
    public let daysPerSecond: Double
    public let playing: Bool
}

extension Viewpoint {
    /// One line of JSON, its keys in order, so equal viewpoints read the same.
    public var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try! encoder.encode(self), as: UTF8.self) // every number in one is finite
    }

    /// nil when the text is no viewpoint, is a newer kind, or holds a date or speed the clock does not reach: it may
    /// have come from anyone.
    public init?(json: String) {
        guard let read = try? JSONDecoder().decode(Viewpoint.self, from: Data(json.utf8)), read.isSound else { return nil }
        self = read
    }

    fileprivate var isSound: Bool {
        version == Self.version && [offsetKm.x, offsetKm.y, offsetKm.z, yaw, pitch, roll].allSatisfy(\.isFinite)
            && abs(jd) <= 1e8 && daysPerSecond > 0
            && (Clock.speedRange.lowerBound - 1e-9...Clock.speedRange.upperBound + 1e-9).contains(Clock.speed(daysPerSecond: daysPerSecond))
    }

    /// The clock as it was, running on from `t`.
    public func clock(at t: TimeInterval) -> Clock {
        Clock(jd: jd, since: t, playing: playing, speed: Clock.speed(daysPerSecond: daysPerSecond))
    }
}

extension Galaxy {
    /// The eye and the clock at a moment, written down from the star nearest the eye. nil if a number in them is not one,
    /// or time has run past what a viewpoint holds.
    public func viewpoint(_ pose: Pose, _ clock: Clock, at t: TimeInterval) -> Viewpoint? {
        guard let star = nearest(to: pose.position)?.id else { return nil }
        return viewpoint(pose, clock, from: .init(star: star), at: t)
    }

    /// The same, measured from an object of your choice.
    public func viewpoint(_ pose: Pose, _ clock: Clock, from anchor: Viewpoint.Anchor, at t: TimeInterval) -> Viewpoint? {
        let jd = clock.jd(at: t)
        guard pose.isFinite, let at = locate(anchor, jd) else { return nil }
        let km = -pose.off(to: at.star) / Scale.km - at.offsetKm
        let view = Viewpoint(version: Viewpoint.version, anchor: anchor, offsetKm: km, yaw: pose.yaw, pitch: pose.pitch, roll: pose.roll,
                             jd: jd, daysPerSecond: Clock.daysPerSecond(speed: clock.speed), playing: clock.playing)
        return view.isSound ? view : nil
    }

    /// The eye a viewpoint puts you behind. nil when the catalog has lost what it is measured from, or it is past the
    /// edge of free roam.
    public func pose(_ view: Viewpoint) -> Pose? {
        guard let at = locate(view.anchor, view.jd) else { return nil }
        let pose = Pose(origin: at.star, offset: (at.offsetKm + view.offsetKm) * Scale.km, yaw: view.yaw, pitch: view.pitch, roll: view.roll)
        let out = (pose.position * pose.position).sum().squareRoot()
        return pose.isFinite && out <= Scale.roamEdge * (1 + 1e-9) ? pose : nil
    }

    private func locate(_ anchor: Viewpoint.Anchor, _ jd: Double) -> (star: SIMD3<Double>, offsetKm: SIMD3<Double>)? {
        guard let star = place(of: anchor.star, .real), let object = anchor.object,
              let km = offsetKm(of: object, at: dynamicalDate(jd)) else { return nil }
        return (star, km)
    }

    /// The same eye, measured from the star nearest it.
    public func anchored(_ pose: Pose) -> Pose {
        guard let star = nearest(to: pose.position)?.id, let origin = place(of: star, .real), origin != pose.origin else { return pose }
        return Pose(origin: origin, offset: -pose.off(to: origin), yaw: pose.yaw, pitch: pose.pitch, roll: pose.roll)
    }
}
