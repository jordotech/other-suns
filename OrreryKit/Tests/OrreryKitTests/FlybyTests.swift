import Foundation
import Testing
@testable import OrreryKit

// Orbits on a close fly-by in free roam. The web's drawFlyby() only runs at compressed scale, where its
// 1.5-unit threshold is a compressed distance; free roam is true scale, so the fade is the web's true-scale
// one from drawFocus(): orbits fade in as their widest orbit grows from 4 to 34 points on screen. They fade
// out again once that orbit outgrows the screen, as the web's depth fade does when the camera passes through.

/// An eye dead ahead of the star, far enough off that its widest orbit spans `radius` points.
func eyeNear(_ star: Star, radius: Double) -> Pose {
    let depth = star.reach! * Scale.au * phone.width * 0.95 / radius
    return Pose(position: star.place(.real)! - [0, 0, depth], yaw: 0, pitch: 0)
}

@Test func flybyFadeIsTheWebsTrueScaleFade() {
    // (radius - 4) / 30, clamped: the expression drawFocus() uses at true scale.
    #expect(flybyAlpha(radius: 0, inner: 0, side: phone.width) == 0)
    #expect(flybyAlpha(radius: 4, inner: 4, side: phone.width) == 0)
    #expect(flybyAlpha(radius: 19, inner: 19, side: phone.width) == 0.5)
    #expect(flybyAlpha(radius: 34, inner: 34, side: phone.width) == 1)
    #expect(flybyAlpha(radius: 100, inner: 100, side: phone.width) == 1)
}

@Test func flybyOrbitsFadeOutOnceTheyOutgrowTheScreen() {
    #expect(flybyAlpha(radius: phone.width, inner: phone.width, side: phone.width) == 1)
    #expect(flybyAlpha(radius: phone.width * 1.5, inner: phone.width * 1.5, side: phone.width) == 0.5)
    #expect(flybyAlpha(radius: phone.width * 2, inner: phone.width * 2, side: phone.width) == 0)
    #expect(flybyAlpha(radius: phone.width * 3, inner: phone.width * 3, side: phone.width) == 0)
    // A wide system stays while its narrowest orbit is still in view.
    #expect(flybyAlpha(radius: phone.width * 3, inner: phone.width / 2, side: phone.width) == 1)
}

@Test func passingCloseToAHostShowsItsOrbitsFadingInAndOut() throws {
    for (radius, alpha) in [(34.0, 1.0), (19.0, 0.5)] {
        let layouts = small.flybys(snap(.roam(eyeNear(host, radius: radius))), phone)
        let layout = try #require(layouts.first)
        #expect(layouts.count == 1 && layout.star.id == "Host")
        #expect(close(layout.alpha, alpha) && close(layout.radius, radius))
        #expect(gap(layout.center, middle) < 1e-6)
        #expect(layout.marks.map(\.planet.id) == ["Host b"])
    }
    // Farther off, the widest orbit spans under 4 points and nothing shows.
    #expect(small.flybys(snap(.roam(eyeNear(host, radius: 3.9))), phone).isEmpty) // exactly 4 sits on the cut, where rounding decides
    #expect(small.flybys(snap(.roam(eyeNear(host, radius: 1))), phone).isEmpty)
    // Through the system and out the other side of the fade: the orbit outgrows the screen.
    #expect(small.flybys(snap(.roam(eyeNear(host, radius: phone.width * 2))), phone).isEmpty)
}

@Test func flyingIntoAWideSystemKeepsItsInnerPlanets() throws {
    // Kepler-90 from 0.4 AU: the outer orbit is far off screen, the inner ones are not.
    let star = star("Kepler-90")
    let eye = Pose(position: star.place(.real)! - [0, 0, 0.4 * Scale.au], yaw: 0, pitch: 0)
    let layout = try #require(galaxy.flybys(snap(.roam(eye)), phone).first { $0.star.id == star.id })
    #expect(layout.alpha == 1 && layout.radius > 2 * phone.width)
}

@Test func theSunShowsItsOrbitsOnAClosePassToo() throws {
    let layouts = small.flybys(snap(.roam(eyeNear(.sun, radius: 19))), phone)
    #expect(layouts.map(\.star.id) == ["Sun"] && close(layouts[0].alpha, 0.5))
    #expect(layouts[0].marks.count == Star.sun.planets.count)
}

@Test func aStarWithNoPlanetsNeverShowsOrbits() {
    let eye = Pose(position: far.place(.real)! - [0, 0, 1e-6], yaw: 0, pitch: 0)
    #expect(small.flybys(snap(.roam(eye)), phone).isEmpty)
}

@Test func nothingShowsFromTheOverviewOrFacingAway() {
    #expect(small.flybys(snap(.roam(overview(.real).pose)), phone).isEmpty)
    var away = eyeNear(host, radius: 34)
    away.yaw = .pi // the host is behind the eye now
    #expect(small.flybys(snap(.roam(away)), phone).isEmpty)
}

@Test func atMostTheTwoNearestHostsShowOrbits() {
    // Three hosts along the same line of sight, each a little farther than the last.
    func host(_ name: String, _ distance: Double, _ axis: Double) -> Star {
        Star(name: name, distance: distance, ra: 90, dec: 0, teff: 5000, radius: 1, mass: 1, spectral: nil,
             planets: [Planet(name: "\(name) b", period: 365 * pow(axis, 1.5), axis: axis, transitTime: 2461000)])
    }
    let crowd = Galaxy(Catalog(stars: [.sun, host("Near", 100, 1), host("Next", 100.00003, 2), host("Third", 100.00006, 3)]))
    let layouts = crowd.flybys(snap(.roam(eyeNear(host("Near", 100, 1), radius: 19))), phone)
    #expect(layouts.map(\.star.id) == ["Near", "Next"])
}

@Test func flybyOrbitsAreFreeRoamOnly() {
    // The locked view already draws its star's orbits through focus(); flybys must not double them.
    #expect(small.flybys(snap(.locked("Host", circling(.real))), phone).isEmpty)
    #expect(small.flybys(snap(.system("Host", planet: nil, camera: overview(.real))), phone).isEmpty)
}

@Test(arguments: ["TRAPPIST-1", "HR 8799"]) func flyingCloseToARealHostShowsItsOrbits(_ name: String) throws {
    let layouts = galaxy.flybys(snap(.roam(eyeNear(star(name), radius: 100))), phone)
    let layout = try #require(layouts.first { $0.star.id == name })
    #expect(layout.alpha == 1 && !layout.marks.isEmpty)
    #expect(layouts.count <= 2)
}
