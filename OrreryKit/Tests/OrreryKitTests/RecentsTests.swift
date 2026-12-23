import Foundation
import Testing
@testable import OrreryKit

private let recentsHost = Star(name: "Host", distance: 10, ra: 90, dec: 0, teff: nil, radius: nil, mass: nil, spectral: "G",
                        vmag: 5, constellation: "Ori", kind: "star", planets: [])
private let recentsSky = Galaxy(Catalog(stars: [.sun, recentsHost]))
private func visited(_ id: String, _ seconds: Double) -> SavedLocation {
    var camera = Camera.overview
    camera.scale = .real
    return SavedLocation(visit: .locked(id, camera), in: recentsSky, created: Date(timeIntervalSince1970: seconds))!
}

@Test func aVisitIsKeptAsAViewThatCanBeWarpedTo() {
    let kept = visited("Host", 0)
    #expect(kept.object == .star("Host"))
    #expect(kept.place(in: recentsSky) != nil)
}

@Test func freeRoamIsNoVisit() {
    #expect(SavedLocation(visit: .roam(Camera.overview.pose), in: recentsSky, created: Date()) == nil)
}

@Test func theNewestVisitComesFirstAndAPlaceIsListedOnce() {
    var recents = Favorites(file: nil)
    recents.visit(visited("Host", 1))
    recents.visit(visited("Sun", 2))
    recents.visit(visited("Host", 3))
    #expect(recents.all.map(\.object) == [.star("Host"), .star("Sun")])
}

@Test func onlyTheLastThirtyVisitsAreKept() {
    var recents = Favorites(file: nil)
    for n in 0..<40 {
        recents.visit(SavedLocation(view: .star(name: "S\(n)", yaw: 0, pitch: 0, dist: 1), scale: .real, name: "S\(n)",
                                    created: Date(timeIntervalSince1970: Double(n))))
    }
    #expect(recents.all.count == 30)
    #expect(recents.all.first?.name == "S39")
}

@Test func aComfortableSpeedCrossesTheGapInAboutTwentySecondsWithinTheLeversEnds() {
    #expect(abs(Lever.comfortable(over: 100 * Scale.lightYear) / Scale.lightYear - 5) < 1e-9)
    #expect(Lever.comfortable(over: 1e9 * Scale.lightYear) == Lever.fastest)
    #expect(Lever.comfortable(over: 0) == Lever.slowest)
}
