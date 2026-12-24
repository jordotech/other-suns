import Foundation

// The travel HUD (docs/superpowers/specs/2026-12-23-travel-hud-design.md): while free roam travels, a corner readout
// of target, range and ETA, and with the Cockpit HUD setting, tapes and brackets drawn round it.

/// What the travel readout says, from the trip and the eye: nil while floating idle, with no destination and the eye
/// still. The corner readout and the cockpit HUD both draw from it. Lengths in galaxy units at true scale.
public struct TravelReadout: Equatable, Sendable {
    /// The destination's name; nil with none.
    public let target: String?
    /// How far the eye has still to go to the destination, or with none, how far it is from home.
    public let distance: Double
    /// Galaxy units a second, signed as `Trip.speed`: negative backing up.
    public let speed: Double
    /// Seconds until arrival, the final slowdown included. Only while traveling forward to a destination: during a halt
    /// the trip's next change is the halt itself, not the arrival.
    public let eta: Double?

    public init?(_ trip: Trip, eye: Pose, home: SIMD3<Double>) {
        let there = trip.destination
        guard there != nil || trip.speed != 0 else { return nil }
        let off = eye.position - home
        target = there?.saved.name
        distance = there?.left(from: eye) ?? (off * off).sum().squareRoot()
        speed = trip.speed
        eta = if case .traveling(_, let speed) = trip, speed > 0 { trip.untilChange(from: eye) } else { nil }
    }
}

/// What marks the middle of free roam. The Center cross setting decides whether anything does; while the cockpit HUD
/// shows, its flight path marker takes the cross's place, so there is never more than one mark.
public enum CenterMark: Sendable {
    case none, cross, flightPath

    /// `traveling`: the travel readout is showing, and with it the cockpit HUD when that is on.
    public init(cross: Bool, cockpit: Bool, traveling: Bool) {
        self = !cross ? .none : cockpit && traveling ? .flightPath : .cross
    }
}

/// Time to arrival in three tiers of units: "14s", "3m 20s", "3h 00m", "3d 12h", "100y 3d 12h", the last unit two
/// digits wide after the first. Each tier rounds to its last unit before choosing, so 59.6 seconds is "1m 00s", never
/// "60s". A year is 365.25 days.
public func etaText(seconds: Double) -> String {
    let x = max(0, seconds), two = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
    let s = Int(x.rounded())
    if s < 60 { return "\(s)s" }
    if s < 3600 { return "\(s / 60)m \(two(s % 60))s" }
    let m = Int((x / 60).rounded())
    if m < 1440 { return "\(m / 60)h \(two(m % 60))m" }
    let h = Int((x / 3600).rounded()), year = 8766 // hours in 365.25 days
    if h < year { return "\(h / 24)d \(two(h % 24))h" }
    return "\(h / year)y \(h % year / 24)d \(two(h % year % 24))h"
}

/// A length for the cockpit's tapes: light years, or AU under a tenth of a light year, where `lengthText` switches.
public func tapeReading(parsecs: Double) -> (value: Double, unit: String) {
    let years = parsecs * 3.26156
    return years < 0.1 ? (parsecs * 206265, "AU") : (years, "LY")
}
