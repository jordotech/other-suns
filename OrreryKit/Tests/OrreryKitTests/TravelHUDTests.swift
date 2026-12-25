import Foundation
import Testing
@testable import OrreryKit

// The travel HUD: free roam's corner readout of target, range and ETA, and what marks the middle of the screen.

@Test func theETAReadsInTiersRoundedToTheirLastUnit() {
    let hour = 3600.0, day = 86400.0, year = 365.25 * day
    let cases: [(Double, String)] = [
        (0, "0s"), (14, "14s"), (59.4, "59s"),
        (59.6, "1m 00s"), (60, "1m 00s"), (200, "3m 20s"), (3599.4, "59m 59s"),
        (3599.6, "1h 00m"), (hour, "1h 00m"), (3 * hour + 29, "3h 00m"), (3 * hour + 31, "3h 01m"), (day - 31, "23h 59m"),
        (day - 29, "1d 00h"), (day, "1d 00h"), (3.5 * day, "3d 12h"), (365 * day, "365d 00h"), (year - 1801, "365d 05h"),
        (year - 1799, "1y 0d 00h"), (year, "1y 0d 00h"), (100 * year + 3.5 * day, "100y 3d 12h"),
    ]
    for (seconds, text) in cases {
        #expect(etaText(seconds: seconds) == text, "\(seconds)")
    }
}

/// An eye `top` from home, which is not the destination, so the two distances read apart.
let homeForReadout: SIMD3<Double> = [0, 0, -top]

@Test func aPoseWithAnyPartNotANumberIsNotFinite() {
    var pose = farOff
    #expect(pose.isFinite)
    pose.yaw = .nan
    #expect(!pose.isFinite)
    pose = farOff
    pose.position.z = .infinity
    #expect(!pose.isFinite)
}

@Test func floatingIdleShowsNoReadout() {
    #expect(TravelReadout(.idle, eye: farOff, home: homeForReadout) == nil)
    #expect(TravelReadout(.stopped(nil, remembered: 0), eye: farOff, home: homeForReadout) == nil)
}

@Test func theCockpitGetsAReadoutWhileFloatingIdle() throws {
    let readout = try #require(TravelReadout(.idle, eye: farOff, home: homeForReadout, idle: true))
    #expect(readout.target == nil && readout.speed == 0 && readout.eta == nil)
    #expect(close(readout.distance, top, 1e-12))
}

@Test func cruisingEitherWayReadsTheDistanceFromHomeWithNoETA() throws {
    for speed in [lightYear, -lightYear] {
        let readout = try #require(TravelReadout(.cruising(speed: speed), eye: farOff, home: homeForReadout))
        #expect(readout.target == nil)
        #expect(close(readout.distance, top, 1e-12))
        #expect(readout.speed == speed)
        #expect(readout.eta == nil)
    }
}

@Test func aDestinationChosenWithTheLeverAtZeroShowsWithNoETA() throws {
    let readout = try #require(TravelReadout(Trip.idle.heading(to: toSun), eye: farOff, home: homeForReadout))
    #expect(readout.target == "Sun")
    #expect(readout.distance == toSun.left(from: farOff))
    #expect(readout.speed == 0)
    #expect(readout.eta == nil)
}

@Test func travelingTheETAIsWhenTheTripArrivesSlowdownIncluded() throws {
    let trip = Trip.traveling(toSun, speed: lightYear)
    let readout = try #require(TravelReadout(trip, eye: farOff, home: homeForReadout))
    #expect(readout.target == "Sun")
    #expect(readout.distance == toSun.left(from: farOff))
    #expect(readout.speed == lightYear)
    let eta = try #require(readout.eta)
    #expect(eta > toSun.left(from: farOff) / lightYear) // longer than at full speed all the way
    guard case .traveling = trip.advance(farOff, by: eta * 0.999).trip else { Issue.record("arrived before the ETA"); return }
    guard case .arrived = trip.advance(farOff, by: eta * 1.001).trip else { Issue.record("not arrived at the ETA"); return }
}

@Test func haltingOrStoppedOnATripShowsTheTargetWithNoETA() throws {
    let halting = Trip.traveling(toSun, speed: lightYear).stopHere(at: farOff).advance(farOff, by: Trip.halt / 2)
    let slowing = try #require(TravelReadout(halting.trip, eye: halting.pose, home: homeForReadout))
    #expect(slowing.target == "Sun")
    #expect(slowing.speed > 0)
    #expect(slowing.eta == nil) // the trip's next change is the halt, not the arrival
    let stopped = try #require(TravelReadout(.stopped(toSun, remembered: lightYear), eye: farOff, home: homeForReadout))
    #expect(stopped.target == "Sun")
    #expect(stopped.distance == toSun.left(from: farOff))
    #expect(stopped.speed == 0)
    #expect(stopped.eta == nil)
}

@Test func aHaltWithNoDestinationShowsUntilItStops() throws {
    let halting = Trip.cruising(speed: lightYear).stopHere(at: farOff)
    let slowing = try #require(TravelReadout(halting, eye: farOff, home: homeForReadout))
    #expect(slowing.target == nil)
    #expect(slowing.speed == lightYear)
    #expect(slowing.eta == nil)
    let halted = halting.advance(farOff, by: Trip.halt)
    #expect(TravelReadout(halted.trip, eye: halted.pose, home: homeForReadout) == nil)
}

@Test func theCenterCrossSettingDecidesTheMarkAndTheCockpitSwapsIt() {
    #expect(CenterMark(cross: true, cockpit: false) == .cross)
    #expect(CenterMark(cross: false, cockpit: false) == .none)
    #expect(CenterMark(cross: true, cockpit: true) == .flightPath)
    #expect(CenterMark(cross: false, cockpit: true) == .none)
}

@Test func theTapesSwitchBetweenAUAndLightYearsWhereTheRulerDoes() {
    let parsecsPerYear = 1 / 3.26156
    for years in [0.01, 0.0999, 0.1, 0.5, 3, 41, 2_000_000] {
        let reading = tapeReading(parsecs: years * parsecsPerYear)
        #expect((reading.unit == "AU") == lengthText(parsecs: years * parsecsPerYear).hasSuffix(" AU"), "\(years)")
        #expect(close(reading.value, reading.unit == "AU" ? years * parsecsPerYear * 206265 : years, 1e-9), "\(years)")
    }
}
