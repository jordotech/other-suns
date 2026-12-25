import Foundation

// Port of index.html's trueScale switch and of O.lengthText in orbit.js. Every rule that differs between the two scales
// lives here.

/// How the galaxy is laid out.
public enum Scale: String, Codable, Sendable {
    /// Real distances between stars and real orbit sizes. They span about nine powers of ten.
    case real
    /// Distances from the Sun square-rooted so near and far stars both show, and orbits hugely enlarged.
    case compressed

    /// Parsecs per galaxy unit at true scale.
    public static let parsecs = 30.0
    /// One Earth-Sun distance in galaxy units at true scale.
    public static let au = 1 / 206265 / parsecs
    /// One kilometre in galaxy units at true scale.
    static let km = au / OrbitAxes.kmPerAU
    /// One light year in galaxy units at true scale, with the parsec `lengthText` uses.
    static let lightYear = 1 / 3.26156 / parsecs

    /// How far from the Sun free roam goes, in galaxy units: past Andromeda's far side.
    static let roamEdge = 30_000.0

    /// Galaxy camera distances the viewer can zoom between.
    public var zoomRange: ClosedRange<Double> { self == .real ? 1e-9...2000 : 1.5...300 }

    /// Power a pinch's ratio is raised to: true scale has nine powers of ten to cross, so it zooms three times as far.
    public var zoomSpeed: Double { self == .real ? 3 : 1 }

    /// Points nearer the camera than this are not drawn. At true scale the camera gets far closer than one unit.
    func near(_ dist: Double) -> Double { self == .real ? dist * 0.05 : 0.2 }

    /// Camera distance from a star on arriving there, where its widest orbit spans 60% of the screen's shorter side.
    /// Compressed scale warps every system to the same size, so one distance fits them all. At true scale a star with
    /// no known orbit size has nothing to fit: nil, and the camera keeps its distance.
    public func arrival(at star: Star) -> Double? {
        guard self == .real else { return 8 }
        // A satellite is far smaller than Andromeda, so a flight to it stops far closer.
        if star.kind == "galaxy" { return Andromeda.satellites[star.id].map { 5 * $0.radius } ?? Andromeda.standoff }
        return star.reach.map { $0 * Self.au * 0.95 / 0.3 }
    }

    /// The zoom ruler's words for a bar `bar` points long, measured at the camera's target. `side` is the screen's
    /// shorter side. Compressed distances are square roots of the real ones, so a bar only has one meaning from the Sun.
    public func ruler(bar: Double, dist: Double, side: Double, orbitsShown: Bool) -> (from: String, length: String, note: String) {
        let units = bar * dist / (side * 0.95)
        if self == .real { return ("1 inch ≈", lengthText(parsecs: units * Self.parsecs), "") }
        return ("First inch from the Sun ≈", lengthText(parsecs: units * units),
                orbitsShown ? "Orbits are not to scale." : "Farther out, each inch covers more.")
    }
}

/// A length as two significant figures of light years, or of AU when it is under a tenth of a light year.
public func lengthText(parsecs: Double) -> String {
    let years = parsecs * 3.26156, small = years < 0.1
    // %.1e rounds the binary value to two figures, as JavaScript's toPrecision(2) does.
    let value = Double(String(format: "%.1e", small ? parsecs * 206265 : years))!
    return value.formatted(.number.precision(.significantDigits(1...2)).locale(Locale(identifier: "en_US")))
        + (small ? " AU" : " light years")
}

/// "1 light years" is the one length `lengthText` writes ungrammatically; the saved list and the countdown fix it.
private func singular(_ text: String) -> String { text == "1 light years" ? "1 light year" : text }

/// A list row's distances: how far the place is from where the eye is, and from home when that reads differently, all
/// in galaxy units at true scale. A planet measures from its star, as its place is its star's.
public func savedDistanceText(place: SIMD3<Double>, you: SIMD3<Double>, home: SIMD3<Double>) -> String {
    let away = { (from: SIMD3<Double>) in
        let off = place - from
        let text = lengthText(parsecs: (off * off).sum().squareRoot() * Scale.parsecs)
        return text.replacingOccurrences(of: " light years", with: " ly")
    }
    let here = away(you), fromHome = away(home)
    let first = here == "0 AU" ? "You are here" : "\(here) away"
    if place == home { return "\(first) · Home" }
    return fromHome == here ? first : "\(first) · \(fromHome) from home"
}

/// The tag under free roam's center cross: "Host · 1 planet · 3.3 light years away". The distance counts down as the
/// trip countdown does at `speed` parsecs a second.
public func starTagText(_ star: Star, parsecs: Double, speed: Double) -> String {
    let n = star.planets.count
    let what = star.kind == "star" ? (n == 0 ? "No known planets" : "\(n) planet\(n == 1 ? "" : "s")")
        : star.kind.prefix(1).uppercased() + star.kind.dropFirst()
    return "\(star.name) · \(what) · "
        + "\(countdownText(parsecs: parsecs, speed: speed)) away"
}

/// The same for a planet the cross is on: "Jupiter · 6.2 AU away".
public func planetTagText(_ planet: Planet, parsecs: Double, speed: Double) -> String {
    "\(planet.name) · \(countdownText(parsecs: parsecs, speed: speed)) away"
}

/// The trip countdown's distance, with enough decimals that the last digit shown moves within a second at `speed`
/// parsecs a second: one unit in the last place is at most a second of travel. Light years above a tenth of one, AU
/// below, as `lengthText`. The number is capped at about twelve characters, commas and point included, which the
/// farthest star at the lever's slowest still fits. Stopped, it is `lengthText` and holds still; a halt's last
/// moments, slower than the lever's slowest, keep that speed's decimals rather than growing more as they slow.
public func countdownText(parsecs: Double, speed: Double) -> String {
    guard speed != 0 else { return singular(lengthText(parsecs: parsecs)) }
    let years = max(0, parsecs) * 3.26156, small = years < 0.1
    let value = small ? max(0, parsecs) * 206265 : years
    let perSecond = max(abs(speed), 1 / 206265) * (small ? 206265 : 3.26156)
    var decimals = perSecond >= 1 ? 0 : Int(ceil(-log10(perSecond)))
    let whole = value.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))
    decimals = min(decimals, max(0, 12 - whole.count - (decimals > 0 ? 1 : 0)))
    let number = value.formatted(.number.precision(.fractionLength(decimals)).locale(Locale(identifier: "en_US")))
    return singular(number + (small ? " AU" : " light years"))
}
