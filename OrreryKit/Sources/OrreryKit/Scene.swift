import Foundation

// Screen geometry shared by drawing and tapping, so a tap finds exactly what was drawn.

/// A planet as drawn: its orbit line, its dot at a date, and how the dot looks.
public struct PlanetMark: Sendable {
    public let planet: Planet
    public let path: [SIMD2<Double>]
    public let at: SIMD2<Double>
    /// How far toward the viewer the planet is at this date, in AU: larger is nearer. See `Warp.depth(of:)`.
    public let depth: Double
    public let radius: Double
    public let color: UInt32
    /// Its place along the orbit is made up, so the line is dashed.
    public let dashed: Bool

    /// One of the giants, which the party look makes most of.
    var isBig: Bool { radius > 5 }
    /// How big its dot is drawn, in points: the party look swells them.
    public func drawn(party: Bool) -> Double { party ? radius * (isBig ? 1.7 : 1.2) : radius }
}

extension Warp {
    /// How far toward the viewer a point is, in AU: larger is nearer. The projection in `callAsFunction`
    /// maps a point onto screen-right `(cos spin, -sin spin, 0)` and screen-up
    /// `(sin spin * squash, cos spin * squash, lift)`; the viewer sits along right × up, the one
    /// direction the projection throws away, so depth is the point's component along it. Face-on
    /// (squash 1, lift 0) that is z; tilted, the near side of the orbit plane comes toward the viewer.
    public func depth(of p: SIMD3<Double>) -> Double {
        let viewer = SIMD3(-sin(spin) * lift, -cos(spin) * lift, squash)
        let length = (viewer * viewer).sum().squareRoot()
        return length == 0 ? 0 : (p * viewer).sum() / length
    }

    public func marks(for star: Star, at jd: Double) -> [PlanetMark] {
        star.orbits.map { planet, orbit in
            let orbit = orbit.drifted(to: jd)
            let position = orbit.position(at: jd)
            return PlanetMark(planet: planet, path: (0...240).map { self(orbit.point(at: Double($0) / 240 * 2 * .pi)) },
                              at: self(position), depth: depth(of: position),
                              radius: max(3, min(11, 2.2 * (planet.radius ?? 1.5).squareRoot())),
                              color: planetColor(temp: planet.temp), dashed: !orbit.phaseKnown)
        }
    }

    /// Outer and inner edges of the habitable zone, or nil when it is unknown or wider than `limit` times the outermost orbit.
    public func zone(of star: Star, limit: Double = .infinity) -> (outer: [SIMD2<Double>], inner: [SIMD2<Double>])? {
        guard let zone = star.zone, zone.upperBound <= reach * limit else { return nil }
        let edge = { (r: Double) in (0...120).map { i in self(SIMD3(r * cos(Double(i) / 120 * 2 * .pi), r * sin(Double(i) / 120 * 2 * .pi), 0)) } }
        return (edge(zone.upperBound), edge(zone.lowerBound))
    }
}

public enum Hit: Equatable, Sendable {
    case star
    case planet(Planet.ID)
}

/// The nearest dot within reach, the star's among them; failing that, the nearest orbit line within reach.
public func hit(_ marks: [PlanetMark], star: SIMD2<Double>?, at point: SIMD2<Double>, within reach: Double = 22) -> Hit? {
    let length = { (v: SIMD2<Double>) in (v * v).sum().squareRoot() }
    let dots = marks.map { (Hit.planet($0.planet.id), length($0.at - point)) } + (star.map { [(Hit.star, length($0 - point))] } ?? [])
    if let dot = dots.filter({ $0.1 < reach }).min(by: { $0.1 < $1.1 }) { return dot.0 }
    let lines = marks.map { (Hit.planet($0.planet.id), pathDistance($0.path, to: point)) }
    return lines.filter { $0.1 < reach }.min { $0.1 < $1.1 }?.0
}

/// A galaxy star's dot: stars with more planets are bigger, and in compressed scale so are nearer ones. The web draws a
/// small one as a square a third of its size, and a big one as a glow whose solid core is 12/64 of it; with no glow, the
/// dot is that core.
public func galaxyDotDiameter(depth: Double, planets: Int, scale: Scale) -> Double {
    let size = scale == .real ? 3 + Double(min(8, planets)) : min(40, 4 + 220 / depth + Double(planets))
    return size < 14 ? size / 3 : max(14.0 / 3, size * 12 / 64)
}
