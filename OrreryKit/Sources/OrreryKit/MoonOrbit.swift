import Foundation

// Where a moon is at the system clock's date, and where its dot lands on screen (#46).
// Moons with a listed radius use orbits fitted to JPL Horizons (MoonFits.swift). The rest use the
// mean elements in moons.csv: mean anomaly advanced from the epoch by elapsed /
// periodDays, then rotated by node, inclination and periapsis. Both give ecliptic
// coordinates, the system view's plane.

/// A precessing ellipse fitted to a moon's real positions over 2000-2050. Angles are radians,
/// times are days from 2025-01-01, lengths km. The model is `position` in tools/fit-moons.py.
struct MoonFit: Sendable {
    let a, l0, n, q, e, peri0, periRate, i, node0, nodeRate: Double
    /// The plane the node turns in, in ecliptic axes; z is the axis it precesses about.
    let x, y, z: SIMD3<Double>
    /// Periodic terms in mean longitude: period in days, sine and cosine amplitudes.
    let wobbles: [(period: Double, sin: Double, cos: Double)]

    /// The major moons, also dotted beside their planet outside its own view. The other fitted moons are
    /// too many and too small to read there.
    static let dotted: Set<Int> = [301, 401, 402, 501, 502, 503, 504, 601, 602, 603, 604, 605, 606, 608,
                                   701, 702, 703, 704, 705, 801]

    static func days(_ jd: Double) -> Double { jd - 2460676.5 }

    func anomaly(at jd: Double) -> Double {
        let t = Self.days(jd)
        var longitude = l0 + n * t + q * (t / 1e4) * (t / 1e4)
        for w in wobbles {
            let phase = 2 * .pi * t / w.period
            longitude += w.sin * sin(phase) + w.cos * cos(phase)
        }
        return longitude - (peri0 + periRate * t)
    }

    /// The point at an eccentric anomaly on the ellipse as it lies at `jd`.
    func point(eccentricAnomaly anomaly: Double, at jd: Double) -> SIMD3<Double> {
        let t = Self.days(jd)
        let node = node0 + nodeRate * t, periapsis = peri0 + periRate * t - node
        let px = a * (cos(anomaly) - e), py = a * (1 - e * e).squareRoot() * sin(anomaly)
        let u = atan2(py, px) + periapsis, r = (px * px + py * py).squareRoot()
        let along = x * cos(node) + y * sin(node)
        let across = (y * cos(node) - x * sin(node)) * cos(i) + z * sin(i)
        return (along * cos(u) + across * sin(u)) * r
    }
}

extension Moon {
    /// The epoch string ("2000-01-01.5") as a Julian date. The fraction is the part
    /// of that civil day, so 2000-01-01.5 is J2000, JD 2451545.0.
    public var epochJD: Double {
        let parts = epoch.split(separator: "-").map { Double($0) ?? 0 }
        guard parts.count == 3 else { return 2451545 }
        let (year, month, day) = (Int(parts[0]), Int(parts[1]), parts[2])
        // Days from civil (Howard Hinnant's algorithm), then to a Julian date:
        // 1970-01-01 is JD 2440587.5 at midnight.
        let shifted = year - (month <= 2 ? 1 : 0)
        let era = (shifted >= 0 ? shifted : shifted - 399) / 400
        let yearOfEra = shifted - era * 400
        let monthPrime = (month + 9) % 12
        let dayOfYear = (153 * monthPrime + 2) / 5 + Int(day) - 1
        let days = era * 146097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719468
        return Double(days) + 2440587.5 + (day - Double(Int(day)))
    }

    /// Position relative to the parent at a Julian date, in km, ecliptic axes
    /// (x toward the vernal equinox, z toward the north ecliptic pole). A retrograde
    /// moon (inclination over 90 degrees, Triton) moves the other way on its own:
    /// the sign is in the inclination, the period stays positive.
    public func positionKm(at jd: Double) -> SIMD3<Double> {
        if code == 301 { return LunarSeries.positionKm(at: jd) }
        if let fit = MoonFit.byCode[code] {
            return fit.point(eccentricAnomaly: Orbit.eccentricAnomaly(mean: fit.anomaly(at: jd), e: fit.e), at: jd)
        }
        let mean = meanAnomalyDeg * .pi / 180 + 2 * .pi * (jd - epochJD) / periodDays
        return pointKm(eccentricAnomaly: Orbit.eccentricAnomaly(mean: mean, e: e))
    }

    /// The orbit's outline at a date, for drawing: points round the ellipse by eccentric anomaly.
    public func orbitPathKm(at jd: Double, segments: Int = 72) -> [SIMD3<Double>] {
        let fit = MoonFit.byCode[code]
        return (0...segments).map {
            let anomaly = Double($0) / Double(segments) * 2 * .pi
            return fit?.point(eccentricAnomaly: anomaly, at: jd) ?? pointKm(eccentricAnomaly: anomaly)
        }
    }

    private func pointKm(eccentricAnomaly anomaly: Double) -> SIMD3<Double> {
        // Perifocal coordinates: x toward periapsis, y a quarter turn along the motion.
        let x = aKm * (cos(anomaly) - e), y = aKm * (1 - e * e).squareRoot() * sin(anomaly)
        let (node, tilt, periapsis) = (nodeDeg * .pi / 180, iDeg * .pi / 180, omegaDeg * .pi / 180)
        let (cn, sn, ci, si, cw, sw) = (cos(node), sin(node), cos(tilt), sin(tilt), cos(periapsis), sin(periapsis))
        // The perifocal axes in the reference plane the elements are measured from.
        let p = SIMD3(cn * cw - sn * sw * ci, sn * cw + cn * sw * ci, sw * si)
        let q = SIMD3(-cn * sw - sn * cw * ci, -sn * sw + cn * cw * ci, cw * si)
        let inFrame = p * x + q * y
        guard frame != "ecliptic", let basis = Self.frameBasis(parent: parent) else { return inFrame }
        return basis.x * inFrame.x + basis.y * inFrame.y + basis.z * inFrame.z
    }

    /// Spin poles (right ascension, declination, degrees, J2000) for the parents whose
    /// moons are measured from their equator or Laplace plane. IAU WGCCRE values
    /// (Archinal et al. 2018); Uranus's is the antipode of its IAU north pole, because
    /// its obliquity is 97.8 degrees and its moons' small inclinations are measured
    /// from the spin pole, not the geographic one. Pluto is missing on purpose: it is
    /// not one of the Sun's drawn planets, so its moons are never placed.
    private static let spinPoles: [String: (ra: Double, dec: Double)] = [
        "Earth": (0, 90), "Mars": (317.68, 52.89), "Jupiter": (268.06, 64.50),
        "Saturn": (40.589, 83.537), "Uranus": (77.311, 15.175), "Neptune": (299.36, 43.46),
    ]

    /// The parent-equator frame in ecliptic axes: z along the spin pole, x along where
    /// the equator crosses the ecliptic.
    /// Only for moons with no MoonFit.
    /// shortcut: Laplace-plane moons are drawn in the parent's equatorial plane and the
    /// node is measured from the equator/ecliptic crossing, because moons.csv carries
    /// no Laplace-plane orientation (JPL's RA/Dec/Tilt columns were not kept); upgrade
    /// when the CSV grows those columns or the frame convention is confirmed with JPL.
    private static func frameBasis(parent: String) -> (x: SIMD3<Double>, y: SIMD3<Double>, z: SIMD3<Double>)? {
        guard let pole = spinPoles[parent] else { return nil }
        let (ra, dec) = (pole.ra * .pi / 180, pole.dec * .pi / 180)
        let z = ecliptic(SIMD3(cos(dec) * cos(ra), cos(dec) * sin(ra), sin(dec)))
        var x = SIMD3(-z.y, z.x, 0)
        let length = (x * x).sum().squareRoot()
        x = length < 1e-9 ? SIMD3(1, 0, 0) : x / length
        let y = cross(z, x)
        return (x, y, z)
    }
}

/// The moons to draw around a planet. There are no confirmed exomoons, so only the
/// Sun's planets have any; every other star returns none, whatever the parent is called.
public func systemMoons(_ all: [Moon], star: String, parent: String) -> [Moon] {
    star == "Sun" ? all.filter { $0.parent == parent }.sorted { $0.aKm < $1.aKm } : []
}

/// A moon as drawn around its centred parent in the planet view: dot, orbit
/// outline, and whether it is named. Screen points, like PlanetMark.
public struct MoonMark: Sendable {
    public let moon: Moon
    public let at: SIMD2<Double>
    public let path: [SIMD2<Double>]
    /// How far toward the viewer each point of the path is.
    let pathDepths: [Double]
    /// How far toward the viewer, for label dimming as with planets.
    public let depth: Double
    public let radius: Double
    public let labelled: Bool
    public let showsOrbit: Bool

    /// The stretches of the orbit on the viewer's side of the planet, or on the far side.
    public func orbit(near: Bool) -> [[SIMD2<Double>]] {
        var runs: [[SIMD2<Double>]] = [], joined = false
        for i in path.indices.dropLast() {
            guard (pathDepths[i] + pathDepths[i + 1] >= 0) == near else { joined = false; continue }
            if joined { runs[runs.count - 1].append(path[i + 1]) } else { runs.append([path[i], path[i + 1]]) }
            joined = true
        }
        return runs
    }
}

/// The most of its nearest moon's distance a planet's dot may fill where moon orbits are drawn, which is its own view.
/// Planets are drawn far too big, and this keeps them clear of that orbit.
/// Saturn's is smaller, to leave room for its rings.
public func planetShare(of planet: String) -> Double { planet == "Saturn" ? 0.4 : 0.6 }

/// Where Saturn's rings start and end, in Saturn's radii: the C ring's inner edge to the A ring's outer one.
public let saturnRings = 1.24...2.27

/// How far out the nearest moon's orbit is drawn in a planet's own view, as a share of the farthest one's.
public let nearestOrbit = 0.18

/// The zoom a planet's own view opens at: the planet, or Saturn's rings, filling the space a system's orbits do.
public func openingZoom(of planet: String) -> Double {
    (planet == "Saturn" ? 1.2 / saturnRings.upperBound : 1) / (planetShare(of: planet) * nearestOrbit)
}

/// Lay a planet's moons out around it. Real distances are invisible at system
/// scale (the Moon's orbit is 0.26% of Earth's), so distances are enlarged onto a log
/// scale: the innermost moon sits at 18% of `maxRadius`, the outermost at `maxRadius`,
/// order preserved, each moon keeping its true direction from the parent. Squash and
/// lift are the view's tilt and spin its yaw, turned as Warp turns a system, so a
/// sideways drag swings the moons round the planet. `dotScale` grows the dots for
/// the planet view's larger stage. Only the eight largest moons are
/// labelled (Saturn has 292), plus the selected one; orbit lines follow the same rule
/// for the big swarms, while smaller systems draw every orbit.
public func moonMarks(_ all: [Moon], star: String, parent: String, center: SIMD2<Double>,
                      maxRadius: Double, squash: Double, lift: Double, spin: Double = 0, roll: Double = 0,
                      dotScale: Double = 1, inner: Double = nearestOrbit, paths: Bool = true,
                      selectedCode: Int?, at jd: Double) -> [MoonMark] {
    let moons = systemMoons(all, star: star, parent: parent)
    guard let innermost = moons.first?.aKm, let outermost = moons.last?.aKm else { return [] }
    let labelled = Set(moons.sorted { ($0.radiusKm ?? 0) > ($1.radiusKm ?? 0) }.prefix(8).map(\.code))
    let displayRadius = { (km: Double) -> Double in
        guard outermost > innermost else { return maxRadius * 0.7 }
        let share = (log(max(km, 1)) - log(innermost)) / (log(outermost) - log(innermost))
        return maxRadius * (inner + (1 - inner) * min(1, max(0, share)))
    }
    let c = cos(spin), n = sin(spin)
    let place = { (km: SIMD3<Double>) -> SIMD2<Double> in
        let distance = (km * km).sum().squareRoot()
        guard distance > 0 else { return center }
        let unit = km / distance, shown = displayRadius(distance)
        // Turned in the orbit plane by the spin, as Warp turns a point.
        let turned = SIMD3(unit.x * c - unit.y * n, unit.x * n + unit.y * c, unit.z)
        let x = turned.x * shown, y = (turned.y * squash + turned.z * lift) * shown
        return SIMD2(center.x + x * cos(roll) - y * sin(roll), center.y - (x * sin(roll) + y * cos(roll)))
    }
    // The viewer's direction, as Warp.depth works it out, for label dimming.
    let viewer = SIMD3(-n * lift, -c * lift, squash)
    let viewerLength = (viewer * viewer).sum().squareRoot()
    let depth = { (km: SIMD3<Double>) -> Double in
        let length = (km * km).sum().squareRoot() * viewerLength
        return length > 0 ? (km * viewer).sum() / length : 0
    }
    return moons.map { moon in
        let position = moon.positionKm(at: jd), path = paths ? moon.orbitPathKm(at: jd) : []
        let selected = moon.code == selectedCode
        return MoonMark(moon: moon, at: place(position), path: path.map(place), pathDepths: path.map(depth),
                        depth: depth(position),
                        radius: (moon.radiusKm.map { min(4.5, max(2, 1.2 * ($0 / 100).squareRoot())) } ?? 1.5) * dotScale,
                        labelled: labelled.contains(moon.code) || selected,
                        showsOrbit: moons.count <= 40 || moon.radiusKm != nil || selected)
    }
}

/// Said wherever moon distances are shown, because they are not to scale.
public let moonScaleNote = "Moon distances are enlarged around the planet (a log scale, innermost to outermost) "
    + "so the inner moons can be seen; moon sizes are not to scale either."

/// A few plain sentences about a moon, for the facts sheet.
public func moonFacts(_ moon: Moon) -> [String] {
    var lines = ["It circles \(moon.parent) every \(moonPeriodText(moon.periodDays)), "
        + "about \(grouped(moon.aKm)) km out."]
    if moon.isRetrograde {
        lines.append("It goes around backwards, against \(moon.parent)'s spin.")
    }
    if let radius = moon.radiusKm {
        lines.append("Its radius is about \(grouped(radius)) km.")
    }
    switch (moon.discoverer, moon.yearDiscovered) {
    case let (discoverer?, year?): lines.append("\(discoverer) found it in \(year).")
    case let (discoverer?, nil): lines.append("\(discoverer) found it.")
    case let (nil, year?): lines.append("Found in \(year).")
    case (nil, nil) where moon.parent == "Earth": lines.append("People have known it since antiquity.")
    case (nil, nil): break
    }
    return lines + [moonScaleNote]
}

private func grouped(_ value: Double) -> String {
    Int(value.rounded()).formatted(.number.locale(Locale(identifier: "en_US")))
}

private func moonPeriodText(_ days: Double) -> String {
    if days < 1 {
        let hours = days * 24
        return "\(hours.formatted(.number.precision(.significantDigits(1...3)).locale(Locale(identifier: "en_US")))) hours"
    }
    if days < 1000 {
        return "\(days.formatted(.number.precision(.significantDigits(1...3)).locale(Locale(identifier: "en_US")))) days"
    }
    let years = days / 365.25
    return "\(years.formatted(.number.precision(.significantDigits(1...3)).locale(Locale(identifier: "en_US")))) Earth years"
}
