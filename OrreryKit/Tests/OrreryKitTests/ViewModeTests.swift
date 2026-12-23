import Foundation
import Testing
@testable import OrreryKit

// Roll (#61) and the two ways of dragging a circled object: orbit it, or look around from where you are.

private let mid = SIMD2(196.5, 426.0)

private func at(_ pose: Pose, _ point: SIMD3<Double>) -> SIMD2<Double> {
    let p = pose.project(point, width: phone.width, height: phone.height, near: 1e-6)!
    return SIMD2(p.x, p.y)
}

private func close(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Bool { abs(a.x - b.x) < 0.01 && abs(a.y - b.y) < 0.01 }

private let camera = Camera(yaw: 0.6, pitch: 0.35, dist: 10, target: SIMD3(1, 2, 3), scale: .real)

@Test func rollTurnsTheSkyAboutTheMiddleOfTheScreen() {
    var pose = Pose(position: .zero, yaw: 0, pitch: 0)
    let ahead = SIMD3(0.0, 0, 5), right = SIMD3(1.0, 0, 5)
    pose.roll = .pi / 2
    #expect(close(at(pose, ahead), mid))
    let p = at(pose, right)
    #expect(abs(p.x - mid.x) < 0.01 && p.y < mid.y - 10, "a quarter turn anticlockwise puts the right side on top")
}

@Test(arguments: [0.0, 1.0, .pi / 2, 3.0])
func draggingRightMovesTheMiddleOfTheSkyRightAtAnyRoll(roll: Double) {
    let pose = Pose(position: .zero, yaw: 0.4, pitch: 0.2, roll: roll)
    let ahead = pose.forward * 5
    let moved = at(pose.turned(dx: 6, dy: 0, side: 393), ahead)
    #expect(moved.x > mid.x + 4 && abs(moved.y - mid.y) < 1)
}

@Test func orbitingKeepsTheObjectCentredAndGoesAllTheWayRound() {
    var c = camera
    let step = 2 * Double.pi / 100 / 0.005 // a hundred drags make one full turn
    var upsideDown = false
    for _ in 0..<100 {
        c = c.orbited(dx: 0, dy: step)
        #expect(close(at(c.pose, c.target), mid))
        upsideDown = upsideDown || abs(c.roll) > 3
    }
    #expect(upsideDown, "never went over the top")
    let marker = camera.target + SIMD3(1, 1, 0)
    #expect(close(at(c.pose, marker), at(camera.pose, marker)), "a full turn does not come back to the start")
}

@Test func lookingAroundTurnsTheHeadAndLeavesTheEyeWhereItIs() {
    let looked = camera.looked(dx: 80, dy: 40, side: 393)
    let eye = camera.pose.position, after = looked.pose.position
    #expect(((eye - after) * (eye - after)).sum() < 1e-18)
    let object = at(looked.pose, looked.target)
    #expect(object.x > mid.x + 50 && object.y > mid.y + 20, "the object moves with the finger")
    let back = looked.orbited(dx: 0, dy: 0)
    #expect(back.gaze == nil && close(at(back.pose, back.target), mid))
}

@Test func rollIsKeptBySavingFacingAndTheLaunchArgument() throws {
    let target = try #require(star("Sirius").place(.real))
    var c = Camera(yaw: 0.2, pitch: 0.1, dist: 5, target: target, scale: .real)
    c = c.rolled(by: 0.7)
    let saved = try #require(SavedLocation(snap(.locked("Sirius", c)), created: Date(timeIntervalSince1970: 0)))
    let reread = try JSONDecoder().decode(SavedLocation.self, from: JSONEncoder().encode(saved))
    guard case .locked(_, let landed) = reread.place(in: galaxy) else { Issue.record("not locked"); return }
    #expect(abs(landed.roll - 0.7) < 1e-9)

    let pose = Pose(position: SIMD3(1, 2, 3), yaw: 0.1, pitch: 0.2, roll: 0.5)
    #expect(pose.facing(.zero).roll == 0.5)
    #expect(abs((Pose(argument: pose.argument)?.roll ?? 0) - 0.5) < 1e-6)
    #expect(Pose(argument: "1,2,3,4,5")?.roll == 0)
}

@Test func aPannedSystemViewMovesWholly() {
    let system = Place.system("Sun", planet: nil, camera: camera)
    var moved = snap(system)
    moved.pan = SIMD2(40, -30)
    let a = galaxy.system(snap(system), phone)!.warp, b = galaxy.system(moved, phone)!.warp
    #expect(close(b.center - a.center, SIMD2(40, -30)))
}

/// The circled star's orbits are a diagram of a level plane (orbit x, y along the galaxy's x, z). It has to turn with
/// the sky all the way round: the far side from above, the underside from below, a line edge-on.
@Test(arguments: [1.2, 0.6, 0.05, -0.05, -0.6, -1.2])
func circledOrbitsTurnWithTheSky(pitch: Double) throws {
    let trappist = try #require(star("TRAPPIST-1"))
    let target = try #require(trappist.place(.real)), reach = try #require(trappist.reach)
    let c = Camera(yaw: 0.4, pitch: pitch, dist: reach * Scale.au * 8, target: target, scale: .real)
    let layout = try #require(galaxy.focus(snap(.locked("TRAPPIST-1", c)), phone))
    for (x, y) in [(reach, 0.0), (0.0, reach), (-reach, -reach / 2)] {
        let drawn = layout.warp(SIMD3(x, y, 0)) - layout.center
        let seen = c.project(target + SIMD3(x, 0, y) * Scale.au, width: phone.width, height: phone.height)!
        let real = SIMD2(seen.x, seen.y) - layout.center
        // Perspective makes the sizes differ a little, never the side of the star a point is on.
        let error = remainder(atan2(drawn.y, drawn.x) - atan2(real.y, real.x), 2 * .pi)
        #expect(abs(error) < 0.2, "pitch \(pitch), point \(x), \(y)")
    }
}
