import Foundation
import Testing
@testable import OrreryKit

private let names = ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"]
private func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }

/// How far a planet has turned to the east, in degrees, from -180 to 180.
private func turn(_ from: GlobeAxes, _ to: GlobeAxes) -> Double {
    atan2(dot(to.prime, from.east), dot(to.prime, from.prime)) * 180 / .pi
}

/// Jupiter `seconds` after the clock was last set, running at `pace` days a second.
private func jupiter(_ pace: Double, _ seconds: Double) throws -> GlobeAxes {
    try #require(globeAxes(of: "Jupiter", at: 2461401 + pace * seconds, pace: pace, seconds: seconds))
}

@Test func theSunIsOverTheRightPlaceOnEarth() throws {
    // 2026-12-26 16:18 UTC: over 23.3 S, 64.3 W.
    let jd = 2461401.1798, axes = try #require(globeAxes(of: "Earth", at: jd))
    let sun = try #require(pvGalaxy.sunward(from: "Earth", at: jd))
    #expect(abs(asin(dot(sun, axes.north)) * 180 / .pi + 23.3) < 0.5)
    #expect(abs(atan2(dot(sun, axes.east), dot(sun, axes.prime)) * 180 / .pi + 64.3) < 1.5)
}

@Test(arguments: names) func aPlanetsAxesAreSquareAndRightHanded(_ name: String) throws {
    let a = try #require(globeAxes(of: name, at: 2461401))
    for (one, other) in [(a.prime, a.east), (a.east, a.north), (a.north, a.prime)] { #expect(abs(dot(one, other)) < 1e-9) }
    for axis in [a.prime, a.east, a.north] { #expect(abs(dot(axis, axis) - 1) < 1e-9) }
    let cross = SIMD3(a.prime.y * a.east.z - a.prime.z * a.east.y, a.prime.z * a.east.x - a.prime.x * a.east.z,
                      a.prime.x * a.east.y - a.prime.y * a.east.x)
    #expect(dot(cross, a.north) > 0.999999)
}

@Test func onlyThePlanetsWithAKnownSpinHaveAxes() {
    #expect(globeAxes(of: "Host b", at: 2461401) == nil)
}

@Test func aSlowClockTurnsAPlanetAtItsRealRate() throws {
    // An hour of Jupiter's day is 36.3 degrees.
    let pace = 1.0 / 24
    #expect(abs(turn(try jupiter(pace, 0), try jupiter(pace, 1)) - 870.536 / 24) < 1e-3)
}

@Test func aFastClockTurnsAPlanetOnceEveryFourSeconds() throws {
    #expect(abs(turn(try jupiter(100, 0), try jupiter(100, 1)) - 90) < 1e-3)
    #expect(abs(turn(try jupiter(100, 0), try jupiter(100, 4))) < 1e-3)
}

@Test func aFastClockBackwardsTurnsItBackwards() throws {
    #expect(abs(turn(try jupiter(-100, 0), try jupiter(-100, 1)) + 90) < 1e-3)
}

@Test func pressingPlayDoesNotMakeAPlanetJump() throws {
    let paused = try #require(globeAxes(of: "Jupiter", at: 2461401))
    #expect(abs(turn(paused, try jupiter(100, 0))) < 1e-6)
}

@Test func aPausedClockHoldsAPlanetStill() throws {
    #expect(abs(turn(try jupiter(0, 0), try jupiter(0, 1000))) < 1e-9)
}

@Test func aRingIsDrawnHalfBehindItsPlanetAndHalfInFront() throws {
    let angles = try #require(pvGalaxy.daySide(of: "Saturn", at: 2461401))
    let axes = try #require(globeAxes(of: "Saturn", at: 2461401)).seen(at: angles)
    for near in [true, false] {
        let half = axes.ring(near: near)
        // Every point is a unit from the middle, in the plane of the equator, and on its own side.
        for p in half { #expect(abs(dot(p, p) - 1) < 1e-9 && abs(dot(p, axes.north)) < 1e-9) }
        for p in half.dropFirst().dropLast() { #expect(near ? p.z > -0.05 : p.z < 0.05) }
    }
    // The far half runs a little past the near one at both ends, so no gap shows between them.
    let far = axes.ring(near: false)
    #expect(try #require(far.first).z > 0 && (try #require(far.last)).z > 0)
}
