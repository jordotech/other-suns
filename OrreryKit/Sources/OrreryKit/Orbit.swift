import Foundation

// Port of the Keplerian half of Orrery/orbit.js, and of the closure drawOrbits() in index.html uses to fit a system on screen.

private let tau = 2 * Double.pi, rad = Double.pi / 180

public struct Orbit: Sendable, Equatable {
    /// Days, AU, eccentricity, and radians for omega, tilt and node.
    public let period, axis, e, omega, periastronTime: Double
    /// False when the planet's place along its orbit is made up.
    public let phaseKnown: Bool
    public let tilt, node: Double
    /// How the orbit itself changes, for the Sun's planets.
    let drift: SolarElements?

    /// nil when neither the period nor the orbit size is known.
    public init?(_ p: Planet, starMass: Double?) {
        let mass = starMass.flatMap { $0 == 0 ? nil : $0 } ?? 1
        var period = p.period.flatMap { $0 == 0 ? nil : $0 }, axis = p.axis.flatMap { $0 == 0 ? nil : $0 }
        if period == nil, axis == nil { return nil }
        if period == nil { period = 365.25 * (pow(axis!, 3) / mass).squareRoot() }
        if axis == nil { axis = cbrt(mass * pow(period! / 365.25, 2)) }
        let e = min(max(p.ecc ?? 0, 0), 0.999)
        // Archive argument of periastron is the star's; transit is at true anomaly 90° - omega.
        let omega = (p.argPeri ?? 90) * rad
        var t = p.periastronTime, phaseKnown = true
        if t == nil, let transit = p.transitTime {
            let nu = Double.pi / 2 - omega
            let E = 2 * atan(((1 - e) / (1 + e)).squareRoot() * tan(nu / 2))
            t = transit - (E - e * sin(E)) * period! / tau
        }
        if t == nil {
            phaseKnown = false
            // The web hashes the name's code points by their first UTF-16 unit; this must match it exactly.
            let hash = p.name.unicodeScalars.reduce(7) { h, c in (h * 31 + Int(c.utf16[0])) % 9973 }
            t = Double(hash) / 9973 * period!
        }
        self.period = period!; self.axis = axis!; self.e = e; self.omega = omega; self.periastronTime = t!
        self.phaseKnown = phaseKnown; self.tilt = (p.tilt ?? 0) * rad; self.node = (p.node ?? 0) * rad
        drift = p.drift
    }

    /// The orbit as it lies at a date.
    public func drifted(to jd: Double) -> Orbit { drift.map { Orbit($0, at: jd) } ?? self }

    private init(_ s: SolarElements, at jd: Double) {
        let t = (jd - 2451545) / 36525, h = SolarElements.held(t)
        period = s.period; axis = s.axis + s.axisRate * h; e = s.e + s.eRate * h
        omega = (s.perihelion + s.perihelionRate * h) * rad
        tilt = (s.tilt + s.tiltRate * h) * rad; node = (s.node + s.nodeRate * h) * rad
        periastronTime = jd - s.anomaly(t) / 360 * s.period
        phaseKnown = true; drift = nil
    }

    public static func eccentricAnomaly(mean: Double, e: Double) -> Double {
        let m = mean - tau * jsRound(mean / tau)
        // Bisection-guarded Newton: plain Newton can diverge near e = 1.
        var lo = -Double.pi, hi = Double.pi, E = e > 0.8 ? Double.pi * (m > 0 ? 1 : m < 0 ? -1 : m) : m
        for _ in 0..<60 {
            let f = E - e * sin(E) - m
            if abs(f) < 1e-12 { break }
            if f > 0 { hi = E } else { lo = E }
            E -= f / (1 - e * cos(E))
            if E <= lo || E >= hi { E = (lo + hi) / 2 }
        }
        return E
    }

    /// Point in AU at eccentric anomaly E. For other stars Earth lies toward +y and z is 0.
    public func point(at E: Double) -> SIMD3<Double> {
        let x = axis * (cos(E) - e), y = axis * (1 - e * e).squareRoot() * sin(E)
        let c = cos(omega), s = sin(omega)
        let px = x * c - y * s, py = x * s + y * c
        if tilt == 0 { return SIMD3(px, py, 0) }
        // Swing the flat orbit about the line where it crosses the reference plane.
        let cn = cos(node), sn = sin(node)
        let along = px * cn + py * sn, across = py * cn - px * sn, flat = across * cos(tilt)
        return SIMD3(along * cn - flat * sn, along * sn + flat * cn, across * sin(tilt))
    }

    public func position(at jd: Double) -> SIMD3<Double> {
        if drift != nil { return drifted(to: jd).position(at: jd) }
        return point(at: Self.eccentricAnomaly(mean: tau * (jd - periastronTime).truncatingRemainder(dividingBy: period) / period, e: e))
    }
}

/// JavaScript's Math.round: halves go up.
private func jsRound(_ x: Double) -> Double {
    let down = x.rounded(.down)
    return x - down >= 0.5 ? down + 1 : down
}

/// Share of a flight covered after share p of its time: ease in, ease out.
public func glide(_ p: Double) -> Double {
    p <= 0 ? 0 : p >= 1 ? 1 : p < 0.5 ? 4 * pow(p, 3) : 1 - 4 * pow(1 - p, 3)
}

/// Galaxy camera part way through a flight: what it looks at, and from how far. Moves and zooms together. True scale
/// spans nine powers of ten, so it zooms by ratio, pulls back mid-flight and closes on the target early enough to keep
/// it on screen.
public func flightPose(from: SIMD3<Double>, to goal: SIMD3<Double>, fromDist: Double, toDist: Double, done: Double, scale: Scale)
    -> (target: SIMD3<Double>, dist: Double) {
    if done >= 1 { return (goal, toDist) }
    let k = glide(done), target = goal - (goal - from) * (scale == .real ? (1 - k) * (1 - k) : 1 - k)
    guard scale == .real else { return (target, fromDist + (toDist - fromDist) * k) }
    let gap = ((goal - from) * (goal - from)).sum().squareRoot()
    return (target, fromDist * pow(toDist / fromDist, k * k) + gap * 0.8 * sin(.pi * k))
}

/// How far a screen point is from a line drawn through these points.
public func pathDistance(_ path: [SIMD2<Double>], to point: SIMD2<Double>) -> Double {
    zip(path, path.dropFirst()).reduce(Double.infinity) { best, segment in
        let (a, b) = segment, d = b - a, lengthSquared = (d * d).sum()
        let t = max(0, min(1, ((point - a) * d).sum() / (lengthSquared == 0 ? 1 : lengthSquared)))
        let off = point - a - t * d
        return min(best, hypot(off.x, off.y))
    }
}

/// Fits a system on screen. Orbits are enlarged by distance to the power `power`, so inner and outer ones both show.
/// squash and lift are how much the view shows of the orbit plane and of the height above it; spin turns the plane.
public struct Warp: Sendable {
    public let center: SIMD2<Double>
    public let radius, squash, lift, spin, power, roll: Double
    /// Farthest point of any orbit, in AU: it lands at `radius` from the centre.
    public let reach: Double

    public init(star: Star, center: SIMD2<Double>, radius: Double, squash: Double, lift: Double, spin: Double, power: Double, roll: Double = 0) {
        self.center = center; self.radius = radius; self.squash = squash; self.lift = lift; self.spin = spin; self.power = power; self.roll = roll
        reach = max(1e-6, star.reach ?? 0)
    }

    public func callAsFunction(_ p: SIMD3<Double>) -> SIMD2<Double> {
        let r = (p * p).sum().squareRoot(), safe = r == 0 ? 1e-12 : r
        let k = radius * pow(safe / reach, power) / safe, c = cos(spin), n = sin(spin)
        let x = (p.x * c - p.y * n) * k, y = ((p.x * n + p.y * c) * squash + p.z * lift) * k
        return SIMD2(center.x + x * cos(roll) - y * sin(roll), center.y - (x * sin(roll) + y * cos(roll)))
    }
}
