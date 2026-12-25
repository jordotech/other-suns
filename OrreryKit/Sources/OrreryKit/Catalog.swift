import Foundation

// Port of the catalog half of Orrery/orbit.js: the archive's planets grouped by host, the Sun, and the bright stars.

public struct Planet: Sendable, Identifiable {
    public let name: String
    public let period, axis, ecc, argPeri, periastronTime, transitTime, radius, temp: Double?
    public let year: Int?
    public let method: String?
    /// Tilt and node, in degrees, from Earth's orbital plane. Only the Solar System has them.
    public let tilt, node: Double?
    /// How its orbit changes over the centuries. Only the Solar System has it.
    let drift: SolarElements?
    public var id: String { name }

    public init(name: String, period: Double? = nil, axis: Double? = nil, ecc: Double? = nil, argPeri: Double? = nil,
                periastronTime: Double? = nil, transitTime: Double? = nil, radius: Double? = nil, temp: Double? = nil,
                year: Int? = nil, method: String? = nil, tilt: Double? = nil, node: Double? = nil) {
        self.init(name: name, period: period, axis: axis, ecc: ecc, argPeri: argPeri, periastronTime: periastronTime,
                  transitTime: transitTime, radius: radius, temp: temp, year: year, method: method, tilt: tilt, node: node, drift: nil)
    }

    init(name: String, period: Double? = nil, axis: Double? = nil, ecc: Double? = nil, argPeri: Double? = nil,
         periastronTime: Double? = nil, transitTime: Double? = nil, radius: Double? = nil, temp: Double? = nil,
         year: Int? = nil, method: String? = nil, tilt: Double? = nil, node: Double? = nil, drift: SolarElements?) {
        self.name = name; self.period = period; self.axis = axis; self.ecc = ecc; self.argPeri = argPeri
        self.periastronTime = periastronTime; self.transitTime = transitTime; self.radius = radius; self.temp = temp
        self.year = year; self.method = method; self.tilt = tilt; self.node = node
        self.drift = drift
    }

    /// "Kepler-90 i" is labelled "i"; a name without a planet letter stays whole.
    public static func shortName(_ name: String) -> String {
        let s = Array(name.unicodeScalars)
        guard s.count >= 2, s[s.count - 2] == " ", ("a"..."z").contains(s[s.count - 1]) else { return name }
        return String(s[s.count - 1])
    }
    public var shortName: String { Self.shortName(name) }
}

public struct Star: Sendable, Identifiable {
    public let name: String
    /// Parsecs from the Sun; degrees on the sky; kelvin; Suns.
    public let distance, ra, dec, teff, radius, mass: Double?
    public let spectral: String?
    /// Apparent visual magnitude from the Sun, where the catalog gives one (the bright stars; not the
    /// planet hosts, and not the Sun, whose size and temperature say it all).
    public let vmag: Double?
    /// IAU constellation code (for example "UMa") from the catalogs' `con` column; nil for the Sun.
    public let constellation: String?
    /// What the object is, from stars.csv's `kind` column: "star" unless the catalog row is one of the
    /// few fuzzy non-stars (a globular cluster, an open cluster, a galaxy; docs/non-stellar-objects.md).
    public let kind: String
    /// Absolute magnitude: how bright the star is, as its apparent magnitude from 10 parsecs. Worked out
    /// once here, at load, so a frame never recomputes it. From the visual magnitude and distance where
    /// both are known (M = V - 5 log10(d/10)), else from radius and temperature through the luminosity
    /// L = R^2 (Teff/5772)^4 in Suns (M = 4.83 - 2.5 log10(L)). With neither, an estimate: M = 6, a
    /// middling star, so no star with a position ever disappears for want of data.
    public let absoluteMagnitude: Double
    /// Radius in Suns for drawing the real disk up close: the measured radius where there is one, else
    /// estimated from the absolute magnitude's luminosity and the temperature (R = sqrt(L) / (Teff/5772)^2),
    /// else 1, an estimate like the fallback magnitude above.
    public let diskRadius: Double
    public internal(set) var planets: [Planet]
    public var id: String { name }

    public init(name: String, distance: Double?, ra: Double?, dec: Double?, teff: Double?, radius: Double?, mass: Double?,
                spectral: String?, vmag: Double? = nil, constellation: String? = nil, kind: String = "star", planets: [Planet]) {
        self.name = name; self.distance = distance; self.ra = ra; self.dec = dec; self.teff = teff
        self.radius = radius; self.mass = mass; self.spectral = spectral; self.vmag = vmag
        self.constellation = constellation; self.kind = kind; self.planets = planets
        if let vmag, let distance, distance > 0 {
            absoluteMagnitude = vmag - 5 * log10(distance / 10)
        } else if let radius, radius > 0, let teff, teff > 0 {
            absoluteMagnitude = 4.83 - 2.5 * log10(radius * radius * pow(teff / 5772, 4))
        } else {
            absoluteMagnitude = 6 // estimate, see above
        }
        if let radius, radius > 0 {
            diskRadius = radius
        } else if let teff, teff > 0 {
            diskRadius = pow(10, (4.83 - absoluteMagnitude) / 5) / pow(teff / 5772, 2)
        } else {
            diskRadius = 1 // estimate, see above
        }
    }

    /// Rough habitable zone in AU, or nil when the star's size or heat is unknown.
    public var zone: ClosedRange<Double>? {
        guard let radius, radius != 0, let teff, teff != 0 else { return nil }
        let root = radius * pow(teff / 5772, 2) // square root of the luminosity
        return 0.95 * root ... 1.67 * root
    }

    /// False when any planet's place along its orbit is made up, so no date shows where they really are.
    public var positionsKnown: Bool { orbits.allSatisfy(\.orbit.phaseKnown) }

    /// The planets whose orbits can be drawn: those with a period or an orbit size.
    public var orbits: [(planet: Planet, orbit: Orbit)] {
        planets.compactMap { p in Orbit(p, starMass: mass).map { (p, $0) } }
    }

    /// Farthest point of any orbit from the star, in AU, or nil when no orbit can be drawn.
    public var reach: Double? { orbits.map { $0.orbit.axis * (1 + $0.orbit.e) }.max() }

    /// Position in the galaxy at that scale.
    public func place(_ scale: Scale) -> SIMD3<Double>? {
        guard let distance, let ra, let dec else { return nil }
        let r = scale == .real ? distance / Scale.parsecs : distance.squareRoot(), a = ra * .pi / 180, d = dec * .pi / 180
        return SIMD3(r * cos(d) * cos(a), r * sin(d), r * cos(d) * sin(a))
    }

    /// The Solar System, from JPL's approximate elements at J2000 (the archive lists only other stars' planets).
    /// These match the web's; `drift` is what says where a planet is.
    public static let sun: Star = {
        // name, year in days, orbit in AU, eccentricity, mean longitude, longitude of perihelion, size in Earths, K, tilt, node
        let solar: [(String, Double, Double, Double, Double, Double, Double, Double, Double, Double)] = [
            ("Mercury", 87.969, 0.38710, 0.20563, 252.251, 77.457, 0.383, 440, 7.005, 48.331),
            ("Venus", 224.701, 0.72333, 0.00677, 181.980, 131.602, 0.949, 227, 3.395, 76.680),
            ("Earth", 365.256, 1.00000, 0.01671, 100.466, 102.937, 1, 255, 0, 0),
            ("Mars", 686.980, 1.52371, 0.09339, 355.453, 336.060, 0.532, 210, 1.850, 49.560),
            ("Jupiter", 4332.59, 5.2029, 0.04839, 34.396, 14.728, 11.21, 110, 1.304, 100.474),
            ("Saturn", 10759.22, 9.5367, 0.05386, 49.954, 92.599, 9.45, 81, 2.486, 113.662),
            ("Uranus", 30688.5, 19.189, 0.04726, 313.238, 170.954, 4.01, 58, 0.773, 74.017),
            ("Neptune", 60182, 30.070, 0.00859, 304.880, 44.965, 3.88, 46, 1.770, 131.784),
        ]
        let planets = solar.map { name, period, axis, ecc, longitude, perihelion, radius, temp, tilt, node in
            let anomaly = ((longitude - perihelion).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            return Planet(name: name, period: period, axis: axis, ecc: ecc, argPeri: perihelion,
                          periastronTime: 2451545 - anomaly / 360 * period, radius: radius, temp: temp, tilt: tilt, node: node,
                          drift: SolarElements.planets[name])
        }
        return Star(name: "Sun", distance: 0, ra: 0, dec: 0, teff: 5772, radius: 1, mass: 1, spectral: nil, planets: planets)
    }()
}

/// Dot colour by temperature: cool stars pink, Sun-like near white, hot ones turquoise then purple.
public func starColor(teff: Double?) -> UInt32 {
    let k = teff.flatMap { $0 == 0 ? nil : $0 } ?? 5500
    return k < 5000 ? 0xFF2E93 : k < 5600 ? 0xFF93C6 : k < 6200 ? 0xC4B5FD : k < 8000 ? 0x19E3D0 : 0x8B5CF6
}

/// Which stars the galaxy shows, as the web app's Stars to show (`O.shows` in orbit.js), with its values, so the
/// persisted choice reads the same. "No known planets" is an empty planet list, which includes the Yale catalog stars.
public enum StarsToShow: String, CaseIterable, Sendable {
    case all, planets, bare

    public func shows(_ star: Star) -> Bool { self == .all || (self == .planets) == !star.planets.isEmpty }
}

/// Hot planets pink, temperate or unknown turquoise, cold purple.
public func planetColor(temp: Double?) -> UInt32 {
    guard let temp, temp != 0 else { return 0x19E3D0 }
    return temp > 400 ? 0xFF2E93 : temp >= 220 ? 0x19E3D0 : 0x8B5CF6
}

public struct Catalog: Sendable {
    /// The Sun, then the planet hosts, then the bright stars with no known planets.
    public let stars: [Star]

    public init(stars: [Star]) { self.stars = stars }

    public init(planets: String, brightStars: String) {
        let hosts = Self.hosts(csv: planets)
        self.init(stars: [.sun] + hosts + Self.otherStars(near: hosts + [.sun], csv: brightStars))
    }

    /// Stars whose own name, another name it is known by, or one of whose planets' names contains
    /// the query, those that start with it first.
    public func search(_ query: String) -> [Star] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        let names = { (s: Star) in [s.name] + (Self.alsoKnownAs[s.name] ?? []) }
        let hits = stars.filter { s in names(s).contains { $0.lowercased().contains(q) }
            || s.planets.contains { $0.name.lowercased().contains(q) } }
        let starts = { (s: Star) in names(s).contains { $0.lowercased().hasPrefix(q) } }
        return hits.filter(starts) + hits.filter { !starts($0) }
    }

    /// Other names an object is found by (#60): Andromeda's satellites are Messier objects with
    /// NGC numbers too, and people write the Messier number with and without its space. The web
    /// search carries the same list (Orrery/orbit.js).
    static let alsoKnownAs = ["M32": ["M 32", "Messier 32", "NGC 221"],
                              "M110": ["M 110", "Messier 110", "NGC 205"]]

    /// Hosts the archive lists under a survey number although people know them by another name.
    static let knownAs = ["KOI-351": "Kepler-90"]

    /// The NASA Exoplanet Archive's rows, one per planet, grouped by host in the order hosts first appear.
    public static func hosts(csv: String) -> [Star] {
        let rows = rows(csv)
        guard let keys = rows.first else { return [] }
        let column = Dictionary(keys.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var stars: [Star] = [], index: [String: Int] = [:]
        for row in rows.dropFirst() {
            let text = { (key: String) in column[key].flatMap { $0 < row.count ? row[$0] : nil } ?? "" }
            let number = { (key: String) in Double(text(key)) }
            let host = text("hostname"), alias = knownAs[host]
            var name = text("pl_name")
            if let alias, let r = name.range(of: host) { name.replaceSubrange(r, with: alias) }
            let i = index[host] ?? {
                stars.append(Star(name: alias ?? host, distance: number("sy_dist"), ra: number("ra"), dec: number("dec"),
                                  teff: number("st_teff"), radius: number("st_rad"), mass: number("st_mass"), spectral: nil,
                                  constellation: text("con").isEmpty ? nil : text("con"), planets: []))
                index[host] = stars.count - 1
                return stars.count - 1
            }()
            stars[i].planets.append(Planet(
                name: name, period: number("pl_orbper"), axis: number("pl_orbsmax"), ecc: number("pl_orbeccen"),
                argPeri: number("pl_orblper"), periastronTime: number("pl_orbtper"), transitTime: number("pl_tranmid"),
                radius: number("pl_rade"), temp: number("pl_eqt"), year: Int(text("disc_year")),
                method: text("discoverymethod").isEmpty ? nil : text("discoverymethod")))
        }
        return stars
    }

    /// Rough temperature of each spectral class, used only for a dot's colour.
    static let classTemp: [Character: Double] = ["O": 30000, "B": 15000, "A": 8800, "F": 6800, "G": 5600, "K": 4500, "M": 3200]

    /// The bright-star catalog's stars that are not already in the list of planet hosts.
    public static func otherStars(near hosts: [Star], csv: String) -> [Star] {
        // Hosts in bands of declination as wide as the match, so each catalog star checks three bands, not every host.
        let width = 0.02
        let band = { (dec: Double) in Int((dec / width).rounded(.down)) }
        var bands: [Int: [(ra: Double, dec: Double)]] = [:]
        for h in hosts { bands[band(h.dec ?? 0), default: []].append((h.ra ?? 0, h.dec ?? 0)) }
        let near = { (ra: Double, dec: Double) in
            (band(dec) - 1 ... band(dec) + 1).contains { b in
                bands[b, default: []].contains { abs($0.dec - dec) < width && abs($0.ra - ra) * cos(dec * .pi / 180) < width }
            }
        }
        let all = rows(csv)
        // `kind` and `con` are trailing columns, found by name so an older CSV without either still loads.
        let column = Dictionary((all.first ?? []).enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return all.dropFirst().compactMap { f in
            guard f.count >= 5, let ra = Double(f[1]), let dec = Double(f[2]), !near(ra, dec) else { return nil }
            let spectral = f[4]
            let field = { (key: String) in column[key].flatMap { $0 < f.count && !f[$0].isEmpty ? f[$0] : nil } }
            return Star(name: f[0], distance: Double(f[3]), ra: ra, dec: dec,
                        // No spectral class (for example "~") means no temperature is known; none is invented.
                        // The dot's colour still falls back in starColor, which claims nothing about the star.
                        teff: spectral.first { classTemp[$0] != nil }.flatMap { classTemp[$0] },
                        radius: nil, mass: nil, spectral: spectral,
                        vmag: f.count > 5 ? Double(f[5]) : nil, constellation: field("con"),
                        kind: field("kind") ?? "star", planets: [])
        }
    }

    /// Lines of comma-separated fields, where a quoted field may hold commas and doubled quotes.
    static func rows(_ csv: String) -> [[String]] {
        let quote = UInt8(ascii: "\""), comma = UInt8(ascii: ","), cr = UInt8(ascii: "\r")
        return Array(csv.utf8).split(separator: UInt8(ascii: "\n")).map { raw in
            let line = raw.last == cr ? raw.dropLast() : raw
            var fields: [String] = [], i = line.startIndex
            while true {
                var field: [UInt8] = []
                if i < line.endIndex, line[i] == quote {
                    i += 1
                    while i < line.endIndex {
                        if line[i] == quote {
                            if i + 1 < line.endIndex, line[i + 1] == quote { field.append(quote); i += 2 } else { i += 1; break }
                        } else { field.append(line[i]); i += 1 }
                    }
                }
                while i < line.endIndex, line[i] != comma { field.append(line[i]); i += 1 }
                fields.append(String(decoding: field, as: UTF8.self))
                guard i < line.endIndex else { return fields }
                i += 1
            }
        }
    }
}
