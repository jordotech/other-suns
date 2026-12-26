import Foundation

/// Which way a planet's globe is turned: where its prime meridian meets its equator, the point 90 degrees east of
/// that, and its north pole. Unit vectors in ecliptic axes, as the planet view has its moons.
public struct GlobeAxes: Sendable {
    public let prime, east, north: SIMD3<Double>

    /// The same axes as the screen shows them: x right, y up, z toward the viewer.
    public func seen(at angles: SystemAngles) -> GlobeAxes {
        GlobeAxes(prime: angles.apply(prime), east: angles.apply(east), north: angles.apply(north))
    }

    /// Half of a ring over the equator, a unit out, as points on the screen's axes: the half nearer the viewer, or the
    /// farther one, which runs a little past it at both ends so that no gap shows.
    public func ring(near: Bool, segments: Int = 60) -> [SIMD3<Double>] {
        let start = atan2(-prime.z, east.z) // where the ring comes toward the viewer
        let from = near ? start : start + .pi - 0.02, length = near ? .pi : .pi + 0.04
        return (0...segments).map { i in
            let angle = from + length * Double(i) / Double(segments)
            return prime * cos(angle) + east * sin(angle)
        }
    }
}

/// North pole (right ascension and declination, J2000) and prime meridian (at J2000, and its turn a day), in degrees:
/// IAU WGCCRE values, without the small slow drifts.
private let spins: [String: (ra: Double, dec: Double, w: Double, rate: Double)] = [
    "Mercury": (281.0103, 61.4155, 329.5988, 6.1385108),
    "Venus": (272.76, 67.16, 160.20, -1.4813688),
    "Earth": (0, 90, 190.147, 360.9856235),
    "Mars": (317.681, 52.887, 176.630, 350.891982),
    "Jupiter": (268.057, 64.495, 284.95, 870.536),
    "Saturn": (40.589, 83.537, 38.90, 810.7939024),
    "Uranus": (257.311, -15.175, 203.81, -501.1600928),
    "Neptune": (299.36, 43.46, 249.978, 541.1397757),
]

/// How one of the Sun's planets is turned at a date. `pace` is how many days a second the clock runs, 0 when paused,
/// and `seconds` how long it has run since it was last set. A clock that would turn the planet faster than once every
/// 4 seconds turns it at that rate instead, or it would only flicker.
/// shortcut: a held planet jumps to its true angle when the clock is paused or slowed; keep the drawn angle between
/// frames if that shows.
public func globeAxes(of planet: String, at jd: Double, pace: Double = 0, seconds: Double = 0) -> GlobeAxes? {
    guard let spin = spins[planet] else { return nil }
    let held = abs(pace * spin.rate) > 90
    let from = held ? jd - pace * seconds : jd
    let degrees = spin.w + (spin.rate * (from - 2_451_545)).remainder(dividingBy: 360)
        + (held ? (pace * spin.rate > 0 ? 90 : -90) * seconds : 0)
    let ra = spin.ra * .pi / 180, dec = spin.dec * .pi / 180, w = degrees * .pi / 180
    // The meridian is measured along the equator from where it rises through the J2000 equator, 90 degrees past the pole.
    let north = SIMD3(cos(dec) * cos(ra), cos(dec) * sin(ra), sin(dec)), node = SIMD3(-sin(ra), cos(ra), 0)
    let ahead = cross(north, node), prime = node * cos(w) + ahead * sin(w)
    return GlobeAxes(prime: ecliptic(prime), east: ecliptic(cross(north, prime)), north: ecliptic(north))
}

/// J2000 equatorial axes to ecliptic ones: a turn about the vernal equinox by the obliquity.
func ecliptic(_ p: SIMD3<Double>) -> SIMD3<Double> {
    let obliquity = 23.43928 * .pi / 180
    return SIMD3(p.x, cos(obliquity) * p.y + sin(obliquity) * p.z, -sin(obliquity) * p.y + cos(obliquity) * p.z)
}

func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
