import Foundation
import Testing
@testable import OrreryKit

// The system view's clock (#31): the web time bar's slider is log10 of days a second, -3 to 4.

@Test func theRateInWordsAtTheSlidersEndsAndInBetween() {
    #expect(rateText(speed: -3) == "1.4 minutes a second") // 0.001 days a second, about a minute and a half
    #expect(rateText(speed: log10(1.0 / 24)) == "1 hour a second") // not "1 hours"
    #expect(rateText(speed: log10(20.0 / 24)) == "20 hours a second")
    #expect(rateText(speed: 0) == "1 day a second")
    #expect(rateText(speed: log10(7.0)) == "7 days a second")
    #expect(rateText(speed: log10(365.25)) == "1 year a second")
    #expect(rateText(speed: 4) == "27.4 years a second") // 10,000 days a second
}

@Test func todaySetsTheDateAndLeavesSpeedAndPlayAlone() {
    // 1 January 2001, the reference date itself: Julian date 2451910.5.
    for playing in [true, false] {
        var clock = Clock(jd: 2460000, since: -100, playing: playing, speed: 2)
        clock.setNow(at: 0)
        #expect(abs(clock.jd(at: 0) - 2451910.5) < 1.0 / 86400) // within a second
        #expect(clock.speed == 2)
        #expect(clock.playing == playing)
    }
}

@Test func theJulianDateOfTheUnixEpoch() {
    #expect(julianDate(at: -978307200) == 2440587.5) // 1 January 1970, as the web's Date.now() reckons it
}

@Test func theSliderValueAndTheSpeedAreTheSameNumberBothWays() {
    #expect(Clock.speedRange == -3...4)
    #expect(abs(Clock.daysPerSecond(speed: -3) - 0.001) < 1e-15)
    #expect(abs(Clock.daysPerSecond(speed: 4) - 10000) < 1e-9)
    for speed in stride(from: -3.0, through: 4, by: 0.01) {
        #expect(abs(Clock.speed(daysPerSecond: Clock.daysPerSecond(speed: speed)) - speed) < 1e-12)
    }
}

@Test func aPlayingClockRunsAtTenToTheSpeedDaysASecond() {
    let clock = Clock(jd: 2460000, since: 10, playing: true, speed: 0)
    #expect(clock.jd(at: 12) == 2460002)
    var paused = Clock(jd: 2460000, since: 10, playing: false, speed: 0)
    #expect(paused.jd(at: 12) == 2460000)
    paused.set(playing: true, at: 12)
    #expect(paused.jd(at: 13) == 2460001)
}

@Test func theClockStartsAtFiveHoursASecond() {
    #expect(rateText(speed: Clock(jd: 2460000, since: 0).speed) == "5 hours a second")
}
