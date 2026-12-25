import Foundation
import Testing
@testable import OrreryKit

// Free roam: an eye anywhere among the stars. One finger turns it, a spread walks it the way it faces, and Roam leaves
// a locked view without moving anything on screen.

let middle = SIMD2(phone.width / 2, phone.height / 2)
// Looped over inside each test rather than passed as test arguments: a parametrized test over a struct holding a SIMD3
// crashes the Swift Testing runner ("freed pointer was not the last allocation").
let eyes = [Pose(position: .zero, yaw: 0, pitch: 0), Pose(position: [3, -1, 2], yaw: 2.4, pitch: -0.7), overview(.real).pose]

func onScreen(_ point: SIMD3<Double>, _ pose: Pose) -> SIMD2<Double>? {
    Place.roam(pose).project(point, phone).map { SIMD2($0.x, $0.y) }
}

@Test func aStarDeadAheadIsInTheMiddleOfTheScreen() throws {
    for eye in eyes {
        for distance in [1e-8, 1, 500.0] {
            // Off by rounding alone: a galaxy unit of position against a hundred-millionth of one ahead.
            let at = try #require(onScreen(eye.position + eye.forward * distance, eye))
            #expect(gap(at, middle) < 1e-3, "\(distance) ahead of \(eye): \(at - middle)")
        }
        #expect(onScreen(eye.position - eye.forward, eye) == nil) // behind the eye
    }
}

@Test func draggingRightTurnsTheSkyRightWithTheFinger() throws {
    let eye = Pose(position: [1, 2, 3], yaw: 0.6, pitch: 0), star = eye.position + eye.forward * 2
    let after = try #require(onScreen(star, eye.turned(dx: 10, dy: 0, side: phone.width)))
    #expect(abs(after.x - (middle.x + 10)) < 0.01 && abs(after.y - middle.y) < 1e-9, "\(after)")
}

@Test func draggingDownTurnsTheSkyDownWithTheFinger() throws {
    for eye in eyes {
        let after = try #require(onScreen(eye.position + eye.forward * 2, eye.turned(dx: 0, dy: 10, side: phone.width)))
        #expect(abs(after.y - (middle.y + 10)) < 0.01 && abs(after.x - middle.x) < 1e-9, "\(after)")
    }
}

// Looking steeply down, a sideways drag must slide the sky, not spin it: about the galaxy's vertical it would.
@Test(arguments: [-1.4, -0.9, 0, 1.2]) func aSidewaysDragSlidesTheSkyWithoutSpinningIt(_ pitch: Double) throws {
    var eye = Pose(position: [1, 2, 3], yaw: 0.6, pitch: pitch)
    let (_, up, forward) = Heading(yaw: 0.6, pitch: pitch, roll: 0).axes
    let low = eye.position + forward * 2, high = low + up * 0.02
    for _ in 0..<10 { eye = eye.turned(dx: 10, dy: 0, side: phone.width) }
    let a = try #require(onScreen(low, eye)), b = try #require(onScreen(high, eye))
    #expect(a.x > middle.x + 95 && abs(a.y - middle.y) < 1e-6, "\(a)")
    #expect(abs(atan2(b.x - a.x, a.y - b.y)) < 1e-6, "still upright")
}

@Test func lookingUpGoesOverTheTop() {
    var eye = Pose(position: .zero, yaw: 0, pitch: 0)
    let step = Double.pi / 100 * phone.width * 0.95 // a hundred drags make half a turn
    for _ in 0..<100 { eye = eye.turned(dx: 0, dy: step, side: phone.width) }
    #expect((eye.forward * SIMD3(0, 0, 1)).sum() < -0.999_999 && abs(abs(eye.roll) - .pi) < 1e-6 && eye.isFinite)
}

// Roam and back: the eye stays exactly where the locked view's camera was.

@Test(arguments: fitted) func roamingFromALockedViewMovesNothingOnScreen(_ name: String) throws {
    let target = try #require(galaxy.place(of: name, .real)), arrival = try #require(Scale.real.arrival(at: star(name)))
    for dist in [arrival, 0.01, 70] {
        for (yaw, pitch) in [(0.6, 0.35), (-2.4, -1.2), (2.0, 1.5)] {
            let camera = Camera(yaw: yaw, pitch: pitch, dist: dist, target: target, scale: .real)
            let roam = Place.roam(camera.pose)
            var drawn = 0
            galaxy.forEachDot(snap(.locked(name, camera)), phone, skipping: nil) { i, p in
                drawn += 1
                let same = roam.project(galaxy.catalog.stars[i].place(.real)!, phone)
                #expect(same.map { gap($0, p) < 1e-6 * max(1, gap(p, .zero)) } == true, "\(galaxy.catalog.stars[i].name)")
            }
            #expect(drawn > 0)
            // Its star stays in the middle, to well under a pixel at the closest zoom.
            let centre = try #require(roam.project(target, phone))
            #expect(gap(SIMD2(centre.x, centre.y), middle) < 1e-3 && close(centre.z, dist, 1e-6))
        }
    }
}

@Test func aFlightFromFreeRoamStartsWhereTheEyeIs() {
    for eye in eyes {
        for dist in [1e-7, 1, 300.0] {
            let camera = Camera(eye, dist: dist)
            #expect(camera.scale == .real)
            #expect(gap(camera.pose.position, eye.position) < 1e-12 * max(1, dist) && camera.pose.yaw == eye.yaw && camera.pose.pitch == eye.pitch)
        }
    }
}

// Walking: a spread moves the eye the way it faces, by a share of the distance to the nearest star.

/// The Sun, and one star a third of a galaxy unit beyond it along +z.
let pair = Galaxy(Catalog(stars: [.sun, Star(name: "Beyond", distance: 10, ra: 90, dec: 0, teff: 5000, radius: nil, mass: nil,
                                             spectral: nil, planets: [])]))
let facingTheSun = Pose(position: [0, 0, -1], yaw: 0, pitch: 0)

/// One gesture of magnification `ratio`, as 30 touch events.
func spread(_ eye: Pose, _ ratio: Double, in galaxy: Galaxy = pair) -> Pose {
    (0..<30).reduce(eye) { pose, _ in galaxy.walked(pose, by: pow(ratio, 1.0 / 30)) }
}

@Test func spreadingTowardTheNearestStarBringsItTwoToTheSixTimesNearer() {
    let after = spread(facingTheSun, 2)
    #expect(close(-after.position.z, 1.0 / 64, 1e-12) && after.position.x == 0 && after.position.y == 0)
}

@Test func pinchingWalksBackward() {
    #expect(close(-spread(facingTheSun, 0.5).position.z, 64, 1e-12))
}

@Test func aStepIsShortBesideAStarAndLongInTheVoid() {
    let east = Pose(position: .zero, yaw: .pi / 2, pitch: 0) // facing +x, so the Sun is beside or behind
    var beside = east, void = east
    beside.position = [0, 1e-3, 0]
    void.position = [0, 10, 0]
    let near = gap(pair.walked(beside, by: 1.1).position, beside.position), far = gap(pair.walked(void, by: 1.1).position, void.position)
    #expect(close(near, 1e-3 * (1 - pow(1.1, -6)), 1e-12))
    #expect(close(far / near, gap(void.position, pair.place(of: "Sun", .real)!) / 1e-3, 1e-9))
}

@Test func sittingOnAStarASpreadStillMovesButStaysAmongItsPlanets() {
    let on = Pose(position: .zero, yaw: 1, pitch: 0.2), moved = gap(spread(on, 2).position, on.position)
    #expect(moved > 0 && moved < 5 * Scale.au, "\(moved / Scale.au) AU")
}

@Test func theWalkEndsWhereTheLockedViewStopsZoomingOut() {
    let edge = Scale.roamEdge, out = Pose(position: [0, 0, 1 - edge], yaw: 0, pitch: 0)
    let back = spread(out, 0.5)
    #expect(close(gap(back.position, .zero), edge, 1e-12))
    #expect(gap(spread(back, 2).position, .zero) < edge) // and a spread walks back in
}

// Tapping in free roam flies to the star under the finger.

@Test func inFreeRoamTappingAStarFliesToItAndNothingShowsItsOrbits() throws {
    let eye = overview(.real).pose, s = snap(.roam(eye), arrived: 1)
    #expect(small.tap(at: try #require(onScreen(far.place(.real)!, eye)) + [8, -8], s, phone) == .fly("Far"))
    #expect(small.tap(at: [20, 820], s, phone) == .nothing)
    #expect(small.focus(s, phone) == nil)
}
// The -pose launch argument and the debug readout share one form, so a screenshot's readout reopens that view.

@Test func aPoseReadOutParsesBackToTheSameView() throws {
    for eye in eyes + [Camera(yaw: 0.6, pitch: 0.35, dist: Scale.real.arrival(at: star("TRAPPIST-1"))!,
                              target: galaxy.place(of: "TRAPPIST-1", .real)!, scale: .real).pose] {
        let back = try #require(Pose(argument: eye.argument), "\(eye.argument)")
        let star = eye.position + eye.forward * 1e-7 + [1e-8, 0, 0] // a planet's distance off, a little to the side
        #expect(gap(try #require(onScreen(star, back)), try #require(onScreen(star, eye))) < 0.5, "\(eye.argument)")
    }
}

@Test func aPoseIsParsecsFromTheSunAndDegrees() throws {
    let pose = try #require(Pose(argument: "-30,60,90,180,-45"))
    #expect(gap(pose.position, [-1, 2, 3]) < 1e-12 && close(pose.yaw, .pi) && close(pose.pitch, -.pi / 4))
    #expect(Pose(argument: "1,2,3") == nil && Pose(argument: "1,2,x,4,5,6") == nil)
}

// The Sun wears a labelled ring wherever it is on screen, and the overview has hundreds of stars within a pixel of it.

@Test func tappingTheSunsRingFliesToTheSunThoughOtherStarsAreNearer() throws {
    for eye in [overview(.real).pose, facingTheSun] {
        let sun = try #require(onScreen(.zero, eye))
        for off in [SIMD2(6.0, 0), [-6, 0], [0, 6], [0, -6], [0, 0]] {
            #expect(galaxy.tap(at: sun + off, snap(.roam(eye)), phone) == .fly("Sun"), "\(eye.argument) \(off)")
        }
    }
}
