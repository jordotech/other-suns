import Foundation
import Testing
@testable import OrreryKit

// Navigate: the speed lever (the train) and a trip to a saved location, with Stop here, Resume and Cancel.

let au = 1 / 206265 / 30.0, lightYear = 1 / 3.26156 / 30
let top = 40 * lightYear

// The lever: a dead zone at the center for stopped, then 1 AU a second to 40 light years a second each way, logarithmic.

@Test func theLeverRunsFromMinusFortyToPlusFortyLightYearsASecond() {
    #expect(Lever.speed(at: Lever.deadZone) == au)
    #expect(Lever.speed(at: -Lever.deadZone) == -au)
    #expect(Lever.speed(at: 1) == top)
    #expect(Lever.speed(at: -1) == -top)
    #expect(speedText(Lever.speed(at: Lever.deadZone)) == "1 AU per second")
    #expect(speedText(Lever.speed(at: -Lever.deadZone)) == "1 AU per second, backwards")
    #expect(speedText(Lever.speed(at: 1)) == "40 light years per second")
    #expect(speedText(Lever.speed(at: -1)) == "40 light years per second, backwards")
}

@Test func theDeadZoneAtTheCenterIsStopped() {
    for position in [0, Lever.deadZone / 2, -Lever.deadZone / 2, Lever.deadZone.nextDown, -Lever.deadZone.nextDown] {
        #expect(Lever.speed(at: position) == 0, "\(position)")
    }
    #expect(Lever.position(of: 0) == 0)
    #expect(speedText(0) == "Stopped")
}

@Test func theLeverIsLogarithmicAndSymmetric() {
    let middle = Lever.speed(at: (Lever.deadZone + 1) / 2)
    #expect(close(middle, (au * top).squareRoot(), 1e-12))
    // Every equal step along the lever multiplies the speed by the same ratio, on either side of zero.
    let steps = stride(from: Lever.deadZone, through: 1, by: (1 - Lever.deadZone) / 10).map(Lever.speed(at:))
    let ratios = zip(steps.dropFirst(), steps).map { $0 / $1 }
    #expect(ratios.allSatisfy { close($0, ratios[0], 1e-9) }, "\(ratios)")
    for position in stride(from: -1, through: 1, by: 0.05) {
        #expect(Lever.speed(at: -position) == -Lever.speed(at: position), "\(position)")
    }
}

@Test func theLeverSpeedsUpAllTheWayToEachEnd() {
    let speeds = (0...400).map { Lever.speed(at: Double($0) / 200 - 1) }
    #expect(zip(speeds, speeds.dropFirst()).allSatisfy { $0 <= $1 })
    #expect(Lever.speed(at: 2) == top)
    #expect(Lever.speed(at: -2) == -top)
}

@Test func theLeverSitsWhereItsSpeedIs() {
    for position in stride(from: Lever.deadZone, through: 1, by: 0.05) {
        #expect(close(Lever.position(of: Lever.speed(at: position)), position, 1e-12), "\(position)")
        #expect(close(Lever.position(of: Lever.speed(at: -position)), -position, 1e-12), "\(-position)")
    }
    // Slower than 1 AU a second, as in a halt's last moments, the thumb is inside the dead zone, on its way to center.
    #expect(Lever.position(of: au / 2) == Lever.deadZone / 2)
    #expect(Lever.position(of: -au / 2) == -Lever.deadZone / 2)
}

@Test func theSpeedReadsInPlainWords() {
    #expect(speedText(3 * lightYear) == "3 light years per second")
    #expect(speedText(lightYear) == "1 light year per second")
    #expect(speedText(500 * au) == "500 AU per second")
    #expect(speedText(-3 * lightYear) == "3 light years per second, backwards")
    #expect(speedText(-lightYear) == "1 light year per second, backwards")
}

// A trip: the Sun's system saved in the locked view, and an eye 40 light years off, looking away from it.

let sunView = SavedLocation(view: .star(name: "Sun", yaw: 0.6, pitch: 0.35, dist: 100 * au), scale: .real, name: "Sun", created: monday)
let toSun = Destination(sunView, in: pair)!
let farOff = Pose(position: [0, 0, -2 * top], yaw: .pi / 2, pitch: 0.3)

func distance(_ pose: Pose, _ d: Destination = toSun) -> Double { gap(pose.position, d.goal) }

/// Steps a trip frame by frame until it changes phase or `seconds` pass, with each frame's eye.
func ride(_ trip: Trip, from pose: Pose, for seconds: Double, fps: Double = 60) -> (pose: Pose, trip: Trip, eyes: [Pose]) {
    var now = (pose: pose, trip: trip), eyes = [pose]
    for _ in 0..<Int(seconds * fps) {
        now = now.trip.advance(now.pose, by: 1 / fps)
        eyes.append(now.pose)
        if case .arrived = now.trip { break }
    }
    return (now.pose, now.trip, eyes)
}

@Test func aTripEndsWhereTheSavedViewIs() throws {
    #expect(toSun.goal == .zero && toSun.standoff == 100 * au)
    guard case .locked("Sun", let camera)? = sunView.place(in: pair) else { Issue.record("not a locked view"); return }
    #expect(close(gap(camera.pose.position, toSun.goal), toSun.standoff, 1e-12))
}

@Test func aSavedPlanetOrASqueezedViewEndsWhereAFlightToItsStarWould() throws {
    let planet = SavedLocation(view: .planet(name: "Host b", star: "Host", tilt: 0, zoom: 1), scale: .real, name: "Host b", created: monday)
    let squeezed = SavedLocation(view: .star(name: "Host", yaw: 0, pitch: 0, dist: 8), scale: .compressed, name: "Host", created: monday)
    for save in [planet, squeezed] {
        let d = try #require(Destination(save, in: small))
        #expect(d.goal == host.place(.real)! && d.standoff == Scale.real.arrival(at: host)!)
    }
    #expect(Destination(planet, in: pair) == nil) // a catalog without the star
}

@Test func choosingADestinationThenMovingTheLeverStartsTheTrip() {
    let chosen = Trip.idle.heading(to: toSun)
    #expect(chosen == .traveling(toSun, speed: 0) && chosen.speed == 0)
    #expect(chosen.advance(farOff, by: 5).pose == farOff) // the lever is still at center zero
    let going = chosen.lever(top)
    #expect(going == .traveling(toSun, speed: top) && going.destination == toSun)
    #expect(distance(going.advance(farOff, by: 1).pose) < distance(farOff))
}

@Test func travelingMovesStraightForTheDestinationAtTheLeverSpeedWhereverTheEyeLooks() {
    for speed in [au, Lever.speed(at: 0.5), top] {
        let next = Trip.traveling(toSun, speed: speed).advance(farOff, by: 1).pose
        #expect(close(distance(farOff) - distance(next), speed, 1e-9), "\(speed)")
        #expect(gap(next.position / distance(next), farOff.position / distance(farOff)) < 1e-12) // on the line to it
        #expect(next.yaw == farOff.yaw && next.pitch == farOff.pitch) // the look is the viewer's own
    }
}

@Test func withNoDestinationTheLeverMovesTheEyeTheWayItFaces() {
    let next = Trip.cruising(speed: top).advance(farOff, by: 2).pose
    #expect(gap(next.position, farOff.position + farOff.forward * 2 * top) < 1e-15)
    #expect(Trip.idle.advance(farOff, by: 2).pose == farOff)
}

@Test func belowCenterTheLeverMovesTheEyeBackwards() {
    let next = Trip.cruising(speed: -top).advance(farOff, by: 2).pose
    #expect(gap(next.position, farOff.position - farOff.forward * 2 * top) < 1e-15)
    #expect(next.yaw == farOff.yaw && next.pitch == farOff.pitch) // looking around still works
    // Backwards is clamped within the locked view's zoom range of the Sun, as forwards is.
    let edge = Pose(position: [0, 0, -1999], yaw: 0, pitch: 0)
    let clamped = Trip.cruising(speed: -top).advance(edge, by: 1e6).pose
    #expect(abs(gap(clamped.position, .zero) - 2000) < 1e-9, "\(clamped.position)")
}

@Test func theApproachSlowsDownAndNeverOvershoots() {
    for speed in [au, au * 1000, Lever.speed(at: 0.6), top] {
        let start = Pose(position: [0, 0, -(toSun.standoff + 20 * speed)], yaw: 1, pitch: 0) // 20 s off at full speed
        let leg = ride(.traveling(toSun, speed: speed), from: start, for: 60)
        #expect(leg.trip == .arrived(toSun), "\(speed)")
        let gaps = leg.eyes.map { distance($0) }
        #expect(gaps.allSatisfy { $0 >= toSun.standoff * (1 - 1e-12) }, "\(speed)")
        #expect(zip(gaps, gaps.dropFirst()).allSatisfy { $0 > $1 }, "\(speed)")
        #expect(close(gaps.last!, toSun.standoff, 1e-9))
        // It arrives slowly: the last frame moves a small share of the distance left.
        let lastStep = gaps[gaps.count - 2] - gaps.last!
        #expect(lastStep < toSun.standoff * 0.01, "\(lastStep / toSun.standoff)")
    }
}

@Test func evenAtTheTopSpeedTheTripEndsInFiniteTime() throws {
    let trip = Trip.traveling(toSun, speed: top)
    let due = try #require(trip.untilChange(from: farOff))
    #expect(due > 40 * lightYear / top - 1 && due < 40 * lightYear / top + 10, "\(due) s") // 1 s at full speed, then slowing
    #expect(trip.advance(farOff, by: due).trip == .arrived(toSun))
    #expect(trip.advance(farOff, by: due - 0.01).trip == trip)
    #expect(close(distance(trip.advance(farOff, by: due + 100).pose), toSun.standoff, 1e-12))
}

@Test func whereTheEyeIsDoesNotDependOnTheFrameRate() {
    for trip in [Trip.traveling(toSun, speed: top), .traveling(toSun, speed: au * 1e5), .cruising(speed: top), .cruising(speed: -top)] {
        for seconds in [0.5, 2.5, 4.0] {
            let once = trip.advance(farOff, by: seconds).pose, framed = ride(trip, from: farOff, for: seconds, fps: 120).pose
            #expect(gap(once.position, framed.position) < 1e-12 * max(1, gap(farOff.position, once.position)), "\(trip) \(seconds)")
        }
    }
}

// Stop here, Resume and Cancel.

@Test func stopHereHaltsInHalfASecondAndCoversAQuarterOfTheSpeed() throws {
    for speed in [au * 1000, top] {
        let halting = Trip.traveling(toSun, speed: speed).stopHere(at: farOff)
        #expect(halting.speed == speed) // the lever starts its slide to center from where it was
        #expect(close(halting.advance(farOff, by: 0.25).trip.speed, speed / 2, 1e-12)) // slowing evenly
        #expect(Lever.position(of: halting.advance(farOff, by: 0.25).trip.speed) < Lever.position(of: speed))
        #expect(halting.untilChange(from: farOff) == 0.5)
        #expect(halting.advance(farOff, by: 0.5).trip == .stopped(toSun, remembered: speed))
        let leg = ride(halting, from: farOff, for: 0.5 + 1 / 60) // thirty 60ths add up to a hair under 0.5
        #expect(leg.trip == .stopped(toSun, remembered: speed))
        #expect(close(distance(farOff) - distance(leg.pose), speed / 4, 1e-9), "\(speed)")
        #expect(halting.advance(farOff, by: 0.25).trip != leg.trip) // still slowing at a quarter of a second
        #expect(leg.trip.advance(leg.pose, by: 10).pose == leg.pose) // and then still
    }
}

@Test func stopHereWhileCruisingHaltsInHalfASecondEitherWay() {
    for speed in [top, -top, au * 1000, -au * 1000] {
        let halting = Trip.cruising(speed: speed).stopHere(at: farOff)
        #expect(halting.destination == nil && halting.speed == speed, "\(speed)")
        #expect(halting.untilChange(from: farOff) == 0.5)
        #expect(close(halting.advance(farOff, by: 0.25).trip.speed, speed / 2, 1e-12), "\(speed)")
        #expect(halting.advance(farOff, by: 0.5).trip == .idle) // stopped, in free roam, nothing to resume
        #expect(halting.resumed.destination == nil)
        let leg = ride(halting, from: farOff, for: 0.5 + 1 / 60)
        #expect(leg.trip == .idle && leg.trip.speed == 0)
        #expect(close(gap(leg.pose.position, farOff.position), abs(speed) / 4, 1e-9), "\(speed)")
        #expect((leg.pose.position.x - farOff.position.x) * speed > 0, "\(speed)") // it kept going its way while slowing
        #expect(leg.trip.advance(leg.pose, by: 10).pose == leg.pose) // and then still
    }
    #expect(Trip.idle.stopHere(at: farOff) == .idle) // already stopped: nothing to stop
}

@Test func stopHereDuringTheApproachStopsShortOfTheDestination() throws {
    let trip = Trip.traveling(toSun, speed: top), due = try #require(trip.untilChange(from: farOff))
    for before in [0.05, 0.5, 2] {
        let near = trip.advance(farOff, by: due - before).pose
        let leg = ride(trip.stopHere(at: near), from: near, for: 1)
        guard case .stopped = leg.trip else { Issue.record("\(leg.trip)"); continue }
        #expect(leg.eyes.allSatisfy { distance($0) >= toSun.standoff * (1 - 1e-12) })
        let steps = zip(leg.eyes, leg.eyes.dropFirst()).map { distance($0) - distance($1) }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 >= $1 - 1e-18 }, "\(before)") // it only ever slows
    }
}

@Test func resumeJumpsBackToTheRememberedSpeedAndHeadsForTheDestination() {
    let stopped = Trip.stopped(toSun, remembered: top)
    for trip in [stopped, Trip.traveling(toSun, speed: top).stopHere(at: farOff)] {
        #expect(trip.resumed == .traveling(toSun, speed: top))
    }
    var lookingBack = farOff
    lookingBack.yaw += .pi // facing away from the destination
    #expect(close(distance(lookingBack) - distance(stopped.resumed.advance(lookingBack, by: 1).pose), top, 1e-9))
}

@Test func resumeTurnsTheEyeBackTowardTheDestination() throws {
    for eye in eyes.dropFirst() + [farOff] { // the first sits on the Sun
        let turned = eye.facing(toSun.goal)
        #expect(turned.position == eye.position)
        #expect(gap(try #require(onScreen(toSun.goal, turned)), middle) < 1e-6, "\(eye.argument)")
    }
}

@Test func movingTheLeverAfterStoppingCancelsTheTrip() {
    for trip in [Trip.stopped(toSun, remembered: top), Trip.traveling(toSun, speed: top).stopHere(at: farOff)] {
        for speed in [au, -au] {
            let cancelled = trip.lever(speed)
            #expect(cancelled == .cruising(speed: speed) && cancelled.destination == nil)
        }
    }
    #expect(Trip.stopped(toSun, remembered: top).lever(0) == .stopped(toSun, remembered: top)) // center zero changes nothing
    // Centering the lever during the halt ends the halt there and then, with Resume still on offer.
    #expect(Trip.traveling(toSun, speed: top).stopHere(at: farOff).lever(0) == .stopped(toSun, remembered: top))
    #expect(Trip.cruising(speed: -top).stopHere(at: farOff).lever(0) == .idle)
}

@Test func pullingTheLeverBackWithADestinationCancelsItAndCruisesBackwards() {
    #expect(Trip.traveling(toSun, speed: top).lever(-au) == .cruising(speed: -au))
    #expect(Trip.traveling(toSun, speed: 0).lever(-top) == .cruising(speed: -top))
    #expect(Trip.traveling(toSun, speed: top).lever(0) == .traveling(toSun, speed: 0)) // center zero waits, destination kept
    // Choosing a destination while cruising backwards stops the lever at center zero, ready to push forward.
    #expect(Trip.cruising(speed: -top).heading(to: toSun) == .traveling(toSun, speed: 0))
}

@Test func cancellingLeavesTheEyeWhereItIs() {
    let leg = ride(Trip.traveling(toSun, speed: top).stopHere(at: farOff), from: farOff, for: 1)
    #expect(Trip.idle.advance(leg.pose, by: 30).pose == leg.pose)
}

@Test func changingTheDestinationKeepsTheLever() throws {
    let toHost = try #require(Destination(SavedLocation(view: .star(name: "Host", yaw: 0, pitch: 0, dist: 1e-6), scale: .real, name: "Host",
                                                         created: monday), in: small))
    #expect(Trip.traveling(toSun, speed: top).heading(to: toHost) == .traveling(toHost, speed: top))
    #expect(Trip.cruising(speed: au).heading(to: toHost) == .traveling(toHost, speed: au))
    #expect(Trip.traveling(toSun, speed: top).heading(to: nil) == .cruising(speed: top))
    #expect(Trip.stopped(toSun, remembered: top).heading(to: toHost) == .traveling(toHost, speed: 0))
    #expect(Trip.cruising(speed: -au).heading(to: nil) == .cruising(speed: -au))
}

@Test func startingAtTheDestinationArrivesAtOnce() {
    let there = Pose(position: [0, 0, -50 * au], yaw: 0, pitch: 0)
    #expect(Trip.traveling(toSun, speed: au).advance(there, by: 1 / 60).trip == .arrived(toSun))
    #expect(Trip.traveling(toSun, speed: au).untilChange(from: there) == 0)
}


// The lever's notches: a tick a power of ten apart from 1 AU a second, then 1 and 10 light years, and the end.

@Test func theNotchesRunFromOneAUToFortyLightYearsASecond() {
    let decades: [Double] = [1, 10, 100, 1000, 10000].map { $0 * au }
    #expect(Lever.notches == decades + [lightYear, 10 * lightYear, top])
    #expect(Lever.ladder.count == 17 && Lever.ladder[8] == 0 && Lever.ladder.first == -top && Lever.ladder.last == top)
    #expect(zip(Lever.ladder, Lever.ladder.dropFirst()).allSatisfy { $0 < $1 })
}

@Test func theArrowsStepToTheNextNotch() {
    #expect(Lever.notch(after: 0, forward: true) == au)
    #expect(Lever.notch(after: au, forward: true) == 10 * au)
    #expect(Lever.notch(after: 10000 * au, forward: true) == lightYear)
    #expect(Lever.notch(after: top, forward: true) == top) // held at the end
    #expect(Lever.notch(after: -top, forward: false) == -top)
    // Going back down passes through stopped, then on backwards the same steps.
    #expect(Lever.notch(after: 10 * au, forward: false) == au)
    #expect(Lever.notch(after: au, forward: false) == 0)
    #expect(Lever.notch(after: 0, forward: false) == -au)
    #expect(Lever.notch(after: -au, forward: false) == -10 * au)
    #expect(Lever.notch(after: -au, forward: true) == 0)
    // Between notches, as the slider leaves it or a halt slows through, the next one beyond.
    #expect(Lever.notch(after: 5 * au, forward: true) == 10 * au)
    #expect(Lever.notch(after: 5 * au, forward: false) == au)
    #expect(Lever.notch(after: au / 2, forward: true) == au)
    #expect(Lever.notch(after: au / 2, forward: false) == 0)
    #expect(Lever.notch(after: -au / 2, forward: false) == -au)
}

@Test func aNotchReachedThroughTheLeverStillStepsOn() {
    // The arrows set the lever by its position, so the speed comes back through `speed(at:)` with rounding.
    for notch in Lever.ladder.dropFirst().dropLast() {
        let set = Lever.speed(at: Lever.position(of: notch))
        let up = Lever.ladder[Lever.ladder.firstIndex(of: notch)! + 1], down = Lever.ladder[Lever.ladder.firstIndex(of: notch)! - 1]
        #expect(Lever.notch(after: set, forward: true) == up, "\(notch)")
        #expect(Lever.notch(after: set, forward: false) == down, "\(notch)")
    }
}

@Test func tappingTheScaleGoesToTheNearestNotch() {
    #expect(Lever.notch(nearest: 0) == 0)
    #expect(Lever.notch(nearest: 0.02) == 0)
    #expect(Lever.notch(nearest: Lever.deadZone - 0.01) == au)
    #expect(Lever.notch(nearest: Lever.position(of: 100 * au) + 0.01) == 100 * au)
    #expect(Lever.notch(nearest: -Lever.position(of: lightYear) - 0.01) == -lightYear)
    #expect(Lever.notch(nearest: 1) == top)
    #expect(Lever.notch(nearest: -1) == -top)
}

@Test func onlyAFewNotchesAreNamedSoTheNamesNeverMeet() {
    let named = Lever.ladder.compactMap { notch in Lever.label(of: notch).map { (notch, $0) } }
    #expect(named.map(\.1) == ["1 AU", "1 ly"])
    #expect(named.map(\.0) == [au, lightYear])
}
