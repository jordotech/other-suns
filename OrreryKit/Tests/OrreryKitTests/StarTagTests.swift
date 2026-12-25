import Foundation
import Testing
@testable import OrreryKit

// Free roam names one star under the center cross: the one it points at, or else the one the eye is passing close to.

let farPlace = far.place(.real)!, hostPlace = host.place(.real)!
/// Halfway from the Sun to Host: no star within a light year.
let between = hostPlace / 2

func roaming(_ pose: Pose, show: StarsToShow = .all) -> Snapshot { snap(.roam(pose), show: show) }
func turned(_ pose: Pose, degrees: Double) -> Pose { Pose(position: pose.position, yaw: pose.yaw + degrees * .pi / 180, pitch: pose.pitch) }
func length(_ v: SIMD3<Double>) -> Double { (v * v).sum().squareRoot() }

@Test func theCrossNamesTheStarItPointsAtHoweverFar() throws {
    let eye = Pose(position: between, yaw: 0, pitch: 0).facing(farPlace)
    let tag = try #require(small.tagged(roaming(eye)))
    #expect(tag.star.name == "Far")
    #expect(close(tag.distance, length(farPlace - between), 1e-12))
    // Within a degree of dead ahead it still points at it; past that, at nothing.
    #expect(small.tagged(roaming(turned(eye, degrees: 0.8)))?.star.name == "Far")
    #expect(small.tagged(roaming(turned(eye, degrees: 1.5))) == nil)
    #expect(Galaxy.aim == .pi / 180)
}

@Test func aStarBehindTheEyeIsNotPointedAt() {
    let away = turned(Pose(position: between, yaw: 0, pitch: 0).facing(farPlace), degrees: 180)
    #expect(small.tagged(roaming(away)) == nil)
}

@Test func aStarWithinALightYearIsNamedWhereverTheEyeLooks() throws {
    let lightYear = Scale.lightYear, offset = SIMD3(0, lightYear / 2, 0)
    let near = Pose(position: hostPlace + offset, yaw: 0, pitch: 0).facing(hostPlace + offset * 2) // looking away
    let tag = try #require(small.tagged(roaming(near)))
    #expect(tag.star.name == "Host")
    #expect(close(tag.distance, lightYear / 2, 1e-9))
    let outside = Pose(position: hostPlace + offset * 3, yaw: 0, pitch: 0).facing(hostPlace + offset * 4)
    #expect(small.tagged(roaming(outside)) == nil)
    #expect(Galaxy.nearby == lightYear)
}

@Test func pointingWinsOverPassingClose() {
    let near = Pose(position: hostPlace + SIMD3(0, Scale.lightYear / 2, 0), yaw: 0, pitch: 0).facing(farPlace)
    #expect(small.tagged(roaming(near))?.star.name == "Far")
}

@Test func aStarTheFilterHidesIsNotNamed() {
    let near = Pose(position: hostPlace + SIMD3(0, Scale.lightYear / 2, 0), yaw: 0, pitch: 0).facing(farPlace)
    #expect(small.tagged(roaming(near, show: .planets))?.star.name == "Host") // Far hidden: Host, close by, instead
    #expect(small.tagged(roaming(near, show: .bare))?.star.name == "Far")
    let pointed = Pose(position: between, yaw: 0, pitch: 0).facing(farPlace)
    #expect(small.tagged(roaming(pointed, show: .planets)) == nil)
}

@Test func onlyFreeRoamNamesAStar() {
    #expect(small.tagged(snap(.locked("Far", overview(.real)))) == nil)
}

@Test func theTagSaysTheNamePlanetsAndHowFar() {
    let two = Star(name: "Two", distance: 10, ra: 0, dec: 0, teff: 5000, radius: 1, mass: 1, spectral: nil,
                   planets: [Planet(name: "Two b", axis: 1), Planet(name: "Two c", axis: 2)])
    #expect(starTagText(host, parsecs: 1, speed: 0) == "Host · 1 planet · 3.3 light years away")
    #expect(starTagText(two, parsecs: 1, speed: 0) == "Two · 2 planets · 3.3 light years away")
    #expect(starTagText(far, parsecs: 1, speed: 0) == "Far · No known planets · 3.3 light years away")
    // On the move it counts down as the trip does, with digits that change every second.
    #expect(starTagText(host, parsecs: 1, speed: 0.001) == "Host · 1 planet · \(countdownText(parsecs: 1, speed: 0.001)) away")
}

@Test func withRealismTheCrossOnlyPointsAtAStarBrightEnoughToSee() throws {
    // Far is a middling star, magnitude 6 from 10 parsecs: invisible from 350 parsecs, bright from 5.
    let distant = Pose(position: between, yaw: 0, pitch: 0).facing(farPlace)
    #expect(small.tagged(roaming(distant), realism: true) == nil)
    let toFar = farPlace - between, closeBy = farPlace - toFar / length(toFar) * (5 / Scale.parsecs)
    let near = Pose(position: closeBy, yaw: 0, pitch: 0).facing(farPlace)
    #expect(small.tagged(roaming(near), realism: true)?.star.name == "Far")
    // The Sun is always ringed and named on screen, so it can always be pointed at.
    #expect(small.tagged(roaming(Pose(position: between, yaw: 0, pitch: 0).facing(.zero)), realism: true)?.star.name == "Sun")
}

func roaming(_ pose: Pose, on jd: Double) -> Snapshot { Snapshot(place: .roam(pose), arrived: 1, jd: jd, tilt: 0, zoom: 1) }

/// The opening, turned until Jupiter's dot is in the middle of the screen.
private func atJupiter(_ sky: Galaxy, on jd: Double) throws -> (eye: Pose, dot: SIMD2<Double>) {
    let start = try #require(sky.opening(at: jd))
    var eye = try #require(sky.pose(start)), dot = SIMD2<Double>()
    for _ in 0..<8 {
        dot = try #require(sky.flybys(roaming(eye, on: jd), phone).first?.marks.first { $0.planet.name == "Jupiter" }).at
        eye = eye.turned(dx: phone.width / 2 - dot.x, dy: phone.height / 2 - dot.y, side: phone.width)
    }
    return (eye, dot)
}

@Test func thePlanetUnderTheCrossIsNamedAndNotAStarBehindIt() throws {
    let sky = Galaxy(catalog), jd = 2461400.0, start = try #require(sky.opening(at: jd)), opening = try #require(sky.pose(start))
    let (eye, _) = try atJupiter(sky, on: jd)
    #expect(sky.tagged(roaming(eye, on: jd)) != nil) // there is a star to be mistaken for
    let tag = try #require(sky.taggedPlanet(roaming(eye, on: jd), phone))
    #expect(tag.planet.name == "Jupiter")
    // Ten AU from the Sun, with Jupiter 5.3 AU out and 50 degrees round from the eye.
    #expect(abs(tag.distance / Scale.au - 7.9) < 0.2, "\(tag.distance / Scale.au)")
    #expect(planetTagText(tag.planet, parsecs: 1, speed: 0) == "Jupiter · 3.3 light years away")
    // On the Sun, or with Jupiter well off the cross, no planet is named.
    #expect(sky.taggedPlanet(roaming(opening, on: jd), phone) == nil)
    #expect(sky.taggedPlanet(roaming(turned(eye, degrees: 6), on: jd), phone) == nil)
}

@Test func tappingAPassedPlanetNeverPicksAStarBehindIt() throws {
    let sky = Galaxy(catalog, moons: moons), jd = 2461400.0
    let (eye, dot) = try atJupiter(sky, on: jd)
    var there = roaming(eye, on: jd)
    for party in [false, true] {
        there.party = party
        for off in [SIMD2(0.0, 0), [15, 0], [-10, -14]] { #expect(sky.tap(at: dot + off, there, phone) == .open("Sun", planet: "Jupiter")) }
        let passed = try #require(sky.flybys(there, phone).first)
        for moon in sky.moonDots(passed.star, passed.warp, passed.marks, at: jd, party: party) where moon.moon.parent == "Jupiter" {
            #expect(sky.tap(at: moon.at, there, phone) == .open("Sun", planet: "Jupiter"))
        }
        #expect(sky.tap(at: passed.center, there, phone) == .fly("Sun"))
    }
    // Clear of the planets, the stars can still be tapped.
    let below = stride(from: 20.0, to: 380, by: 20).map { sky.tap(at: [$0, dot.y + 200], there, phone) }
    #expect(below.contains { if case .fly(let id) = $0 { id != "Sun" } else { false } })
}

/// Every four months for 12 years, a whole orbit of Jupiter's.
@Test(arguments: stride(from: 2461400.0, to: 2461400 + 4400, by: 120).map { $0 }) func theOpeningAlwaysHasTheSunAndJupiterInView(_ jd: Double) throws {
    let sky = Galaxy(catalog), start = try #require(sky.opening(at: jd)), eye = try #require(sky.pose(start))
    let shown = try #require(sky.flybys(roaming(eye, on: jd), phone).first)
    #expect(shown.star.name == "Sun" && shown.alpha == 1)
    #expect(hypot(shown.center.x - phone.width / 2, shown.center.y - phone.height / 2) < 1)
    let jupiter = try #require(shown.marks.first { $0.planet.name == "Jupiter" }).at
    // Left of the Sun, on the screen, and clear of the menu above and the panel below.
    #expect(jupiter.x > 24 && jupiter.x < phone.width / 2 - 60 && jupiter.y > 200 && jupiter.y < 520, "\(jd): \(jupiter)")
}
