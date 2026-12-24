import Foundation

// The system view's clock, from the web time bar in Orrery/index.html (#31): a Julian date running at 10^speed days
// a second while playing, the speed slider's -3 to 4 being that exponent, as the web's #speed range is.

/// The Julian date at a moment `t` seconds after the reference date, as the web reckons it from Date.now().
public func julianDate(at t: TimeInterval) -> Double {
    Date(timeIntervalSinceReferenceDate: t).timeIntervalSince1970 / 86400 + 2440587.5
}

/// Julian date, running at 10^speed days a second while playing.
public struct Clock: Sendable {
    /// The speed slider's ends, log10 of days a second: 0.001 to 10,000, as on the web.
    public static let speedRange = -3.0...4.0

    /// Five hours a second: the pace the clock starts at, and returns to on opening a star or a planet.
    public static let defaultSpeed = log10(5.0 / 24)

    public private(set) var jd: Double
    public private(set) var since: TimeInterval
    public private(set) var playing: Bool
    public private(set) var speed: Double

    public init(jd: Double, since: TimeInterval, playing: Bool = true, speed: Double = Clock.defaultSpeed) {
        self.jd = jd
        self.since = since
        self.playing = playing
        self.speed = speed
    }

    public func jd(at t: TimeInterval) -> Double { playing ? jd + (t - since) * Self.daysPerSecond(speed: speed) : jd }

    public mutating func set(playing: Bool? = nil, speed: Double? = nil, at t: TimeInterval) {
        jd = jd(at: t)
        since = t
        if let playing { self.playing = playing }
        if let speed { self.speed = speed }
    }

    /// Today: the date jumps back to now, speed and play state left alone, as the web's Today button does.
    public mutating func setNow(at t: TimeInterval) {
        jd = julianDate(at: t)
        since = t
    }

    public static func daysPerSecond(speed: Double) -> Double { pow(10, speed) }
    public static func speed(daysPerSecond days: Double) -> Double { log10(days) }
}

/// How fast the clock runs, in words: minutes under an hour, hours under a day, days under a year, years above.
public func rateText(speed: Double) -> String {
    let days = Clock.daysPerSecond(speed: speed)
    let number = { (value: Double) in
        value.formatted(.number.precision(.significantDigits(1...2)).locale(Locale(identifier: "en_US")))
    }
    // The epsilon keeps an exact hour, reached through log10 and back, out of the minutes.
    if days * 24 < 1 - 1e-9 {
        let minutes = number(days * 1440)
        return "\(minutes) minute\(minutes == "1" ? "" : "s") a second"
    }
    if days < 1 {
        let hours = max(1, Int((days * 24).rounded()))
        return "\(hours) hour\(hours == 1 ? "" : "s") a second"
    }
    if days < 365 {
        let shown = number(days)
        return "\(shown) day\(shown == "1" ? "" : "s") a second"
    }
    let years = (days / 365.25).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US")))
    return years == "1.0" ? "1 year a second" : "\(years) years a second"
}
