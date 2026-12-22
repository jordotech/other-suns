import Foundation
import Testing
@testable import OrreryKit

// The Andromeda Galaxy drawn as a cloud of dots: points stored flat in its own disc, stood up in the sky here.

/// The file's records: x, y, z in thousandths of a kiloparsec (little-endian Int16), then the kind of light.
private func file(_ points: [(Double, Double, Double, UInt8)]) -> Data {
    var data = Data()
    for (u, v, z, kind) in points {
        for value in [u, v, z] { withUnsafeBytes(of: Int16(value * 1000).littleEndian) { data.append(contentsOf: $0) } }
        data.append(kind)
    }
    return data
}

/// Where a point of the cloud is on the sky, in degrees, and how far from the Sun in kiloparsecs.
private func sky(_ p: SIMD3<Double>) -> (ra: Double, dec: Double, kpc: Double) {
    let r = (p * p).sum().squareRoot()
    return (atan2(p.z, p.x) * 180 / .pi, asin(p.y / r) * 180 / .pi, r * Scale.parsecs / 1000)
}

private let center = star("Andromeda").place(.real)!

@Test func theDiscsLongAxisRunsNorthEastOnTheSkyAsAndromedasDoes() {
    let cloud = Andromeda(file([(10, 0, 0, 0)]), center: center)!
    let at = sky(cloud.points[0].place), middle = sky(center)
    let east = (at.ra - middle.ra) * cos(middle.dec * .pi / 180), north = at.dec - middle.dec
    #expect(abs(atan2(east, north) * 180 / .pi - 38) < 1)
    #expect(abs(hypot(east, north) - 10 / 765 * 180 / .pi) < 0.02)
}

@Test func theDiscIsTiltedWithItsSouthEastSideFarther() {
    let cloud = Andromeda(file([(0, 10, 0, 1)]), center: center)!
    let at = sky(cloud.points[0].place), middle = sky(center)
    #expect(at.ra > middle.ra && at.dec < middle.dec)
    #expect(abs(at.kpc - middle.kpc - 10 * sin(77 * .pi / 180)) < 0.1)
    #expect(cloud.points[0].kind == .young)
}

@Test func aCutOffFileIsRefused() {
    #expect(Andromeda(Data([1, 2, 3]), center: center) == nil)
}

@Test func moreDotsAreDrawnTheNearerTheGalaxyAndNeverMoreThanTheFileHolds() {
    #expect(Andromeda.dotCount(screenRadius: 12, total: 60_000) == 300)
    #expect(Andromeda.dotCount(screenRadius: 100, total: 60_000) == 15_000)
    #expect(Andromeda.dotCount(screenRadius: 2000, total: 60_000) == 60_000)
}

@Test func bothWaysOfArrivingAtAndromedaStandFarEnoughOffToSeeIt() {
    let andromeda = star("Andromeda")
    #expect(Scale.real.arrival(at: andromeda) == 1600)
    #expect(Scale.real.zoomRange.contains(1600))
}

@Test func freeRoamReachesAndromeda() {
    let pose = Pose(position: center * 0.5, yaw: atan2(center.x, center.z), pitch: asin(center.y / (center * center).sum().squareRoot()))
    let moved = Trip.cruising(speed: Lever.fastest).advance(pose, by: 1).pose.position
    #expect((moved * moved).sum() > (pose.position * pose.position).sum())
}

@Test func theCardSaysThePictureIsAnIllustration() {
    #expect(Facts.of(star("Andromeda"), year: 2026).joined(separator: " ").contains("illustration"))
}
