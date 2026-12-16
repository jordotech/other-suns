import Foundation
import Testing
@testable import OrreryKit

// #26: the saved list's distances, the trip countdown that always moves, and which stars the sky shows.

/// A place `lightYears` from the Sun along x, in galaxy units.
func at(_ lightYears: Double) -> SIMD3<Double> { SIMD3(lightYears / 3.26156 / Scale.parsecs, 0, 0) }

// The saved list: from you and from home, in light years or AU, with the Sun's row saying Home.

@Test func aSavedRowSaysHowFarFromYouAndFromHome() {
    #expect(savedDistanceText(place: at(1200), you: at(250), home: .zero)
            == "950 light years from you · 1,200 light years from home")
    #expect(savedDistanceText(place: at(41), you: .zero, home: .zero)
            == "41 light years from you · 41 light years from home")
}

@Test func theSunRowSaysHomeAndStillSaysHowFarFromYou() {
    #expect(savedDistanceText(place: .zero, you: at(41), home: .zero) == "41 light years from you · Home")
}

@Test func aSavedRowNearByCountsInAUAndOneLightYearIsSingular() {
    let halfAU = SIMD3(0.5 * Scale.au, 0, 0)
    #expect(savedDistanceText(place: halfAU, you: .zero, home: .zero) == "0.5 AU from you · 0.5 AU from home")
    #expect(savedDistanceText(place: at(1), you: .zero, home: .zero)
            == "1 light year from you · 1 light year from home")
}

// The countdown: at any non-zero lever speed the number changes at least once a second, however far there is to go.

@Test func theCountdownChangesEverySecondAtAnySpeedAndDistance() {
    let auPerSecond = 1.0 / 206265 // parsecs a second
    // 1, 10 and 1,000 AU a second, then 0.01 to 40 light years a second, all in parsecs a second.
    let speeds = [auPerSecond, 10 * auPerSecond, 1000 * auPerSecond]
        + [0.01, 0.1, 1, 20, 40].map { $0 / 3.26156 }
    for lightYears in [0.01, 0.05, 0.09, 0.1, 0.5, 1, 4.24, 41, 950, 6900, 30000] {
        for speed in speeds {
            let now = countdownText(parsecs: lightYears / 3.26156, speed: speed)
            let later = countdownText(parsecs: max(0, lightYears / 3.26156 - speed), speed: speed)
            #expect(now != later, "\(lightYears) ly at \(speed * 3.26156) ly/s stayed \(now)")
        }
    }
}

@Test func theCountdownKeepsEnoughDecimalsForTheLastDigitToMove() {
    let auPerSecond = 1.0 / 206265
    // The build 7 case: 6,900 light years at 1,000 AU a second used to sit unchanged for about a day.
    #expect(countdownText(parsecs: 6900 / 3.26156, speed: 1000 * auPerSecond) == "6,900.00 light years")
    #expect(countdownText(parsecs: 6900 / 3.26156 - 1000 * auPerSecond, speed: 1000 * auPerSecond)
            == "6,899.98 light years")
    #expect(countdownText(parsecs: 30000 / 3.26156, speed: auPerSecond) == "30,000.00000 light years")
    #expect(countdownText(parsecs: 41 / 3.26156, speed: auPerSecond) == "41.00000 light years")
}

@Test func theCountdownCountsInAUUnderATenthOfALightYear() {
    let auPerSecond = 1.0 / 206265
    #expect(countdownText(parsecs: 0.01 / 3.26156, speed: auPerSecond) == "632 AU")
    #expect(countdownText(parsecs: 0.01 / 3.26156 - auPerSecond, speed: auPerSecond) == "631 AU")
}

@Test func aStoppedCountdownHoldsStill() {
    #expect(countdownText(parsecs: 1000 / 3.26156, speed: 0) == "1,000 light years")
    #expect(countdownText(parsecs: 1000 / 3.26156, speed: 0)
            == countdownText(parsecs: 1000 / 3.26156, speed: 0))
}

// Stars to show, as the web app's `shows`: all, with planets, or no known planets.

@Test func starsToShowFollowsTheWebRule() {
    #expect(StarsToShow.all.shows(host) && StarsToShow.all.shows(far))
    #expect(StarsToShow.planets.shows(host) && !StarsToShow.planets.shows(far))
    #expect(!StarsToShow.bare.shows(host) && StarsToShow.bare.shows(far))
    // The Sun has planets, so the bare rule alone would hide it; the galaxy keeps it regardless (below).
    #expect(!StarsToShow.bare.shows(.sun))
}

@Test func theSunTheDestinationAndTheViewedStarAlwaysShow() {
    let roaming = snap(.roam(Camera.overview.pose), show: .bare)
    #expect(small.shown(.sun, roaming)) // home cannot be lost
    #expect(!small.shown(host, roaming))
    #expect(small.shown(far, roaming))
    let heading = snap(.roam(Camera.overview.pose), show: .planets, destination: "Far")
    #expect(small.shown(far, heading)) // a trip's destination stays, even filtered out
    let viewing = snap(.locked("Far", overview(.real)), show: .planets)
    #expect(small.shown(far, viewing)) // and so does the star being viewed
}

@Test func aFilteredOutStarCannotBeTapped() {
    let at = screen(far, overview(.real)) + [8, -8]
    #expect(small.tap(at: at, snap(.locked("Sun", overview(.real)), show: .planets), phone) == .nothing)
    #expect(small.tap(at: at, snap(.locked("Sun", overview(.real)), show: .bare), phone) == .fly("Far"))
    // Unless it is where the trip is going.
    #expect(small.tap(at: at, snap(.locked("Sun", overview(.real)), show: .planets, destination: "Far"), phone)
            == .fly("Far"))
}

@Test func aFilteredOutStarShowsNoFlybyOrbits() {
    let passing = snap(.roam(circling(.real).pose))
    #expect(small.flybys(passing, phone).map(\.star.id) == ["Host"])
    #expect(small.flybys(snap(.roam(circling(.real).pose), show: .bare), phone).isEmpty)
    #expect(small.flybys(snap(.roam(circling(.real).pose), show: .bare, destination: "Host"), phone)
            .map(\.star.id) == ["Host"])
}
