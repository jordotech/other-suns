import Foundation

/// What sizes, years and distances are compared with. Earth until people can choose their own (#67).
public struct HomeWorld: Sendable {
    public let name, star: String
    /// Days, Earth radii and AU.
    public let year, radius, axis: Double
    public init(name: String, star: String, year: Double, radius: Double, axis: Double) {
        self.name = name; self.star = star; self.year = year; self.radius = radius; self.axis = axis
    }
    public static let earth = HomeWorld(name: "Earth", star: "Sun", year: 365.25, radius: 1, axis: 1)
}

/// A few plain sentences about a star or a planet, for people who want to feel the distances rather than study them.
public enum Facts {
    public static func of(_ s: Star, year: Int) -> [String] {
        var lines: [String] = []
        if s.distance == 0 {
            lines.append("This is home. Sunlight takes about eight minutes to reach Earth.")
        } else if let d = s.distance {
            let ly = d * 3.26156
            lines.append("\(away(s)). \(lightLeft(lightYears: ly, year: year))")
            if let kind = kind(of: s) { lines.append(kind) }
        } else {
            lines.append("Its distance has not been measured.")
            if s.kind != "star" { lines.append(object(of: s)) }
        }
        if s.id == "Andromeda" {
            lines.append("Up close it is an illustration shaped by real ultraviolet and infrared images. Its depth is invented.")
        }
        // Andromeda's satellites (#60): what they are and how big, from the sources in
        // docs/non-stellar-objects.md. The line above already says a galaxy in Andromeda.
        if s.id == "M32" {
            lines.append("A compact dwarf elliptical galaxy, a satellite of the Andromeda Galaxy, "
                         + "about 8,000 light years across.")
        }
        if s.id == "M110" {
            lines.append("A dwarf elliptical galaxy, a satellite of the Andromeda Galaxy, "
                         + "about 17,000 light years across.")
        }
        // A cluster or a galaxy is not a star with no known planets; say what it is and stop.
        guard s.kind == "star" else { return lines }
        let n = s.planets.count
        guard n > 0 else { return lines + ["No planets are known here."] }
        var count = "\(n) known planet\(n == 1 ? "" : "s")."
        if let zone = s.zone {
            let warm = s.orbits.filter { zone.contains($0.orbit.axis) }.count
            if warm > 0 { count += " \(warm) orbit\(warm == 1 ? "s" : "") where water could be liquid." }
        }
        lines.append(count)
        let round = s.planets.filter { $0.ecc == nil }.count
        if round > 0 {
            lines.append(round == n ? "Orbit shapes are unknown here, so they are drawn as circles."
                : "Some orbit shapes are unknown, so those are drawn as circles.")
        }
        if s.planets.contains(where: { directionGuessed($0) || sizeEstimated($0) }) {
            lines.append("Some orbit sizes or directions are estimates.")
        }
        if !s.positionsKnown {
            lines.append(s.orbits.contains { $0.orbit.phaseKnown } ? "Where some planets are on any date is a guess."
                : "Where the planets are on any date is a guess.")
        }
        return lines
    }

    // What orbit.js and Orbit fill in when the archive is blank: a circle, a direction, a size from the year.
    private static func directionGuessed(_ p: Planet) -> Bool { (p.ecc ?? 0) > 0 && p.argPeri == nil }
    private static func sizeEstimated(_ p: Planet) -> Bool { p.axis == nil && p.period != nil }

    public static func of(_ p: Planet, around s: Star, home: HomeWorld = .earth) -> [String] {
        var lines: [String] = []
        let orbit = Orbit(p, starMass: s.mass)
        let isHome = p.name == home.name && s.name == home.star
        let its = s.name == "Sun" ? "the Sun" : "its star"
        if let o = orbit {
            lines.append("A year there lasts \(p.period == nil ? "about " : "")\(duration(days: o.period, home: home)).")
            let a = o.axis / home.axis
            if !isHome {
                lines.append(a < 0.8 ? "It circles \(rough(1 / a)) times closer to \(its) than \(home.name) does\(s.name == home.star ? "" : " to the \(home.star)")."
                    : a <= 1.25 ? "It circles about as far from \(its) as \(home.name) does\(s.name == home.star ? "" : " from the \(home.star)")."
                    : "It circles \(rough(a)) times as far from \(its) as \(home.name) does\(s.name == home.star ? "" : " from the \(home.star)").")
            }
        }
        if let radius = p.radius, !isHome {
            let r = radius / home.radius
            lines.append(r < 0.8 ? "It's \(Int((r * 100).rounded()))% as wide as \(home.name)."
                : r <= 1.25 ? "It's about the same size as \(home.name)."
                : "It's \(rough(r)) times as wide as \(home.name).")
        }
        if isHome { lines.append("This is home.") }
        if let k = p.temp {
            let celsius = Int(((k - 273.15) / 10).rounded()) * 10
            let warmer = s.name == "Sun" ? "The Sun" : "Its star"
            lines.append("\(warmer) warms it to roughly \(celsius.formatted(english).replacingOccurrences(of: "-", with: "−")) °C.")
        }
        if let o = orbit, s.zone?.contains(o.axis) == true { lines.append("Water could stay liquid at that distance.") }
        if let method = p.method {
            lines.append("Found\(p.year.map { " in \($0)," } ?? "") \(found[method] ?? "by " + method.lowercased()).")
        }
        if orbit?.phaseKnown == false { lines.append("Where it is along its orbit is a guess.") }
        if orbit != nil {
            if p.ecc == nil { lines.append("The shape of its orbit is unknown, so it is drawn as a circle.") }
            if directionGuessed(p) { lines.append("Which way its orbit points is a guess.") }
            if sizeEstimated(p) { lines.append("The size of its orbit is an estimate.") }
        }
        return lines
    }

    /// How far away a star is, in a few words.
    public static func away(_ s: Star) -> String {
        guard let d = s.distance else { return "Distance not measured" }
        return d == 0 ? "Home" : "\(rough(d * 3.26156)) light years away"
    }

    public static func lightLeft(lightYears ly: Double, year: Int) -> String {
        if ly < 100 { return "Its light left in \(year - Int(ly.rounded()))." }
        let left = Double(year) - ly
        if left >= 100 { return "Its light left around \(Int((left / 10).rounded()) * 10)." }
        return "Its light left about \(rough(ly)) years ago."
    }

    private static let english = IntegerFormatStyle<Int>.number.locale(Locale(identifier: "en_US"))

    /// Two significant figures, grouped: 8.6, 41, 3,400.
    private static func rough(_ x: Double) -> String {
        x.formatted(.number.precision(.significantDigits(1...2)).locale(Locale(identifier: "en_US")))
    }

    /// Hours and days as they are; years are the home world's.
    private static func duration(days: Double, home: HomeWorld) -> String {
        if days < 2 { return "\(Int((days * 24).rounded())) hours" }
        if days < 1000 { return days < 10 ? "\(rough(days)) days" : "\(Int(days.rounded())) days" }
        let years = days / home.year
        return "\(years < 10 ? rough(years) : String(Int(years.rounded()))) \(home.name) years"
    }

    /// The constellations the catalog's non-stars sit in, by IAU code (docs/non-stellar-objects.md).
    private static let constellationNames = ["And": "Andromeda", "Aur": "Auriga", "Cnc": "Cancer",
                                             "Car": "Carina", "Tuc": "Tucana"]

    /// What a non-star is: "A globular cluster in Carina." (the distance line above says how far).
    private static func object(of s: Star) -> String {
        let article = "aeiou".contains(s.kind.first ?? " ") ? "An" : "A"
        let place = s.constellation.flatMap { constellationNames[$0] }.map { " in \($0)" } ?? ""
        return "\(article) \(s.kind)\(place)."
    }

    private static func kind(of s: Star) -> String? {
        if s.kind != "star" { return object(of: s) }
        guard let t = s.teff else { return nil }
        let kind = t < 3900 ? "A cool red star" : t < 5300 ? "An orange star" : t < 6000 ? "A yellow star like the Sun"
            : t < 7500 ? "A white star" : "A hot blue-white star"
        guard let r = s.radius else { return kind + "." }
        return kind + (r < 0.9 ? ", \(Int((r * 100).rounded()))% as wide as the Sun."
            : r <= 1.1 ? ", about as wide as the Sun." : ", \(rough(r)) times as wide as the Sun.")
    }

    private static let found = [
        "Radial Velocity": "by the wobble it gives its star",
        "Transit": "as it dimmed its star's light",
        "Imaging": "in a photograph",
        "Microlensing": "by how it bent a distant star's light",
        "Astrometry": "by the sway it gives its star",
        "Transit Timing Variations": "by tiny shifts in its neighbours' timing",
        "Eclipse Timing Variations": "by tiny shifts in its stars' eclipses",
        "Pulsar Timing": "by tiny shifts in a pulsar's beat",
        "Pulsation Timing Variations": "by tiny shifts in its star's pulse",
        "Orbital Brightness Modulation": "by the light it reflects as it orbits",
        "Disk Kinematics": "by the swirl it makes in a disk of gas",
    ]
}
