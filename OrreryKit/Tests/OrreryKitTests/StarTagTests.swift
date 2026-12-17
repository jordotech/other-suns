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
