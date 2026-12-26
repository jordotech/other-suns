import Foundation
import Testing
@testable import OrreryKit

private let names = ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"]
private func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }

/// How far a planet has turned to the east, in degrees, from -180 to 180.
private func turn(_ from: GlobeAxes, _ to: GlobeAxes) -> Double {
    atan2(dot(to.prime, from.east), dot(to.prime, from.prime)) * 180 / .pi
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

private func running(_ daysPerSecond: Double, playing: Bool = true) -> Clock {
    Clock(jd: 2461401, since: 0, playing: playing, speed: Clock.speed(daysPerSecond: daysPerSecond))
}
private let jupiterDay = 360 / 870.536

/// How far apart two dates are in turns, ignoring whole ones: -0.5 to 0.5.
private func apart(_ a: Double, _ b: Double, _ days: Double) -> Double { ((b - a) / days).remainder(dividingBy: 1) }

@Test func aSlowClockTurnsAPlanetAtItsRealRate() {
    let clock = running(1.0 / 24), turn = SteadyTurn(days: jupiterDay)
    for t in [0.0, 1, 50] { #expect(abs(turn.date(clock, at: t) - clock.jd(at: t)) < 1e-6) }
}

@Test func aFastClockTurnsAPlanetOnceEveryFourSeconds() {
    let clock = running(100), turn = SteadyTurn(days: jupiterDay), start = turn.date(clock, at: 0)
    #expect(abs(turn.date(clock, at: 1) - start - jupiterDay / 4) < 1e-6)
    #expect(abs(turn.date(clock, at: 4) - start - jupiterDay) < 1e-6)
}

@Test(arguments: [0.2, 260, 10_000.0]) func theLightNeverGoesRoundFasterThanOnceInFourSeconds(_ pace: Double) {
    for year in [88.0, 365.25, 60_190] {
        let clock = running(pace), turn = SteadyTurn(days: year)
        for frame in 0..<600 {
            let t = Double(frame) / 60, step = turn.date(clock, at: t + 1.0 / 60) - turn.date(clock, at: t)
            #expect(step >= 0 && step / year <= 0.25 / 60 + 1e-6)
        }
    }
}

@Test func pausingAHeldPlanetTurnsItSmoothlyToItsTrueFace() {
    let fast = running(100)
    var turn = SteadyTurn(days: jupiterDay), paused = fast
    let before = turn.date(fast, at: 2.7)
    paused.set(playing: false, at: 2.7)
    turn.change(from: fast, to: paused)
    #expect(abs(apart(before, turn.date(paused, at: 2.7), jupiterDay)) < 1e-6) // no jump
    for frame in 0..<120 {
        let t = 2.7 + Double(frame) / 60
        #expect(abs(apart(turn.date(paused, at: t), turn.date(paused, at: t + 1.0 / 60), jupiterDay)) < 0.02)
    }
    #expect(abs(turn.date(paused, at: 4.8) - paused.jd) < 1e-6) // true, and still
}

@Test func draggingTheSpeedSliderNeverMakesAPlanetJump() {
    var clock = running(100), turn = SteadyTurn(days: jupiterDay)
    for step in 1...40 {
        let t = Double(step) / 30, before = turn.date(clock, at: t)
        var next = clock
        next.set(speed: Clock.speed(daysPerSecond: 100 + 7.3 * Double(step)), at: t)
        turn.change(from: clock, to: next)
        clock = next
        #expect(abs(apart(before, turn.date(clock, at: t), jupiterDay)) < 1e-6)
    }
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
