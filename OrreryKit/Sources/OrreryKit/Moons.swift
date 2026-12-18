import Foundation

// The Solar System's moons, from JPL's mean elements (Orrery/moons.csv, built by
// tools/build-moons.py; sources in docs/moon-data-sources.md). Data only for now:
// nothing draws these yet. There are no confirmed exomoons, so this is every
// known moon there is to list.

public struct Moon: Sendable, Identifiable {
    public let parent: String
    public let name: String
    /// JPL satellite code: Io is 501, Titan 606, the Moon 301.
    public let code: Int
    /// Semi-major axis in km, eccentricity, then angles in degrees: inclination to
    /// the reference plane named by `frame`, ascending node, argument of periapsis,
    /// and mean anomaly at `epoch`. Period is always positive; an inclination over
    /// 90 degrees (Triton, 157.3) is what makes an orbit retrograde.
    public let aKm, e, iDeg, nodeDeg, omegaDeg, meanAnomalyDeg: Double
    public let epoch: String
    /// Which plane the angles are measured from: "ecliptic", "Laplace" (the local
    /// Laplace plane) or "equatorial" (the parent's equator). It varies by system,
    /// and drawing Uranus's moons in the wrong plane puts them on the wrong tilt.
    public let frame: String
    public let periodDays: Double
    /// Mean radius in km where JPL lists one — only the largest ~45 moons.
    public let radiusKm: Double?
    /// Verbatim from JPL, so it can be a list of names or a mission. Nil for
    /// Earth's Moon, which has no discoverer; `yearDiscovered` is text because a
    /// few moons were seen, lost and recovered ("1975, 2000").
    public let discoverer, yearDiscovered: String?
    public var id: Int { code }
    public var isRetrograde: Bool { iDeg > 90 }

    /// The parent's GM in km^3/s^2, from JPL's physical-parameters table. Pluto's
    /// is the Pluto–Charon system value (869.3 + Charon's 106.1): its moons orbit
    /// the pair's barycentre, so Pluto alone predicts periods ~6–10% too long.
    static let parentGM: [String: Double] = [
        "Earth": 398600.436, "Mars": 42828.37362, "Jupiter": 126686531.9,
        "Saturn": 37931206.23, "Uranus": 5793951.3, "Neptune": 6835099.97,
        "Pluto": 975.4,
    ]

    /// Period in days from the axis alone, by Kepler's third law. A check on the
    /// table, not a replacement for it: JPL rounds axes to ~100 km, so this lands
    /// within a percent of `periodDays` for nearly every moon.
    public var periodFromAxisDays: Double? {
        Self.parentGM[parent].map { 2 * .pi * sqrt(aKm * aKm * aKm / $0) / 86400 }
    }

    /// Orrery/moons.csv: `#` comment lines, a header row, then one moon per row.
    public static func parse(csv: String) -> [Moon] {
        let body = csv.split(separator: "\n").filter { !$0.hasPrefix("#") }.joined(separator: "\n")
        return Catalog.rows(body).dropFirst().compactMap { f in
            guard f.count >= 15, let code = Int(f[2]), let a = Double(f[3]), let e = Double(f[4]),
                  let i = Double(f[5]), let node = Double(f[6]), let omega = Double(f[7]),
                  let anomaly = Double(f[8]), let period = Double(f[11]) else { return nil }
            return Moon(parent: f[0], name: f[1], code: code, aKm: a, e: e, iDeg: i, nodeDeg: node,
                        omegaDeg: omega, meanAnomalyDeg: anomaly, epoch: f[9], frame: f[10],
                        periodDays: period, radiusKm: Double(f[12]),
                        discoverer: f[13].isEmpty ? nil : f[13],
                        yearDiscovered: f[14].isEmpty ? nil : f[14])
        }
    }
}
