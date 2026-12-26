import Foundation
import Testing
@testable import OrreryKit

// Planet labels (#37): a stable color per planet, and when labels collide the nearest one stays legible.

@Test func theLabelHashIsTheFixedFnv1aNotHashValue() {
    // Known FNV-1a 32-bit values over the UTF-8 bytes, so a change of hash is caught here rather than
    // recoloring every planet. Swift's hashValue is seeded per launch and must not be used.
    #expect(labelHash("") == 0x811C_9DC5)
    #expect(labelHash("Mercury") == 0x88E6_542E)
    #expect(labelHash("Earth") == 0xF7EE_9777)
    #expect(labelHash("Mercury") == labelHash("Mercury"))
}

@Test func aPlanetKeepsItsLabelColorAndNeighborsDiffer() {
    let solar = ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"]
    let colors = planetLabelColors(solar)
    #expect(colors == planetLabelColors(solar)) // same names, same colors, every call and every launch
    #expect(colors.count == solar.count)
    #expect(colors.allSatisfy { planetLabelPalette.contains($0) })
    // Spread through the palette: no two neighboring planets in a system share a label color.
    #expect(zip(colors, colors.dropFirst()).allSatisfy { $0 != $1 })
    // Mercury and Jupiter hash to the same palette slot; the later one steps to the next color.
    let pair = planetLabelColors(["Mercury", "Jupiter"])
    #expect(pair[0] != pair[1])
}

@Test func everyLabelColorIsLegibleOnTheVoid() {
    #expect(abs(contrastRatio(0x000000, 0xFFFFFF) - 21) < 0.01)
    for color in planetLabelPalette {
        #expect(contrastRatio(color, 0x0E0A1F) >= 4.5, "\(String(color, radix: 16)) on the void")
    }
}

private func box(_ x: Double, _ y: Double = 0) -> LabelRect { LabelRect(x: x, y: y, width: 50, height: 14) }

@Test func theNearerOfTwoCollidingLabelsStaysLegible() {
    #expect(planetLabelOpacities(rects: [box(0), box(20)], depths: [2, 1], selected: nil) == [1, dimmedPlanetLabelOpacity])
    #expect(planetLabelOpacities(rects: [box(0), box(20)], depths: [1, 2], selected: nil) == [dimmedPlanetLabelOpacity, 1])
}

@Test func labelsApartAreBothLegible() {
    #expect(planetLabelOpacities(rects: [box(0), box(100)], depths: [1, 2], selected: nil) == [1, 1])
    #expect(planetLabelOpacities(rects: [box(0), box(0, 20)], depths: [1, 2], selected: nil) == [1, 1])
}

@Test func aChainDimsAgainstNearerLabelsDimmedOrNot() {
    // A overlaps B and B overlaps C, but A does not overlap C. Overlap is checked against every nearer
    // label, dimmed or not, so C is dimmed too: only the nearest of the pile reads at full strength.
    let rects = [box(0), box(40), box(80)]
    #expect(planetLabelOpacities(rects: rects, depths: [3, 2, 1], selected: nil) == [1, dimmedPlanetLabelOpacity, dimmedPlanetLabelOpacity])
}

@Test func equalDepthsFallBackToSystemOrder() {
    // A fixed tie-break, so labels at the same depth do not flicker between frames.
    #expect(planetLabelOrder(depths: [1, 1, 1], selected: nil) == [0, 1, 2])
    #expect(planetLabelOpacities(rects: [box(0), box(20)], depths: [1, 1], selected: nil) == [1, dimmedPlanetLabelOpacity])
}

@Test func theSelectedPlanetsLabelIsNeverDimmed() {
    // The picked planet counts as nearest for legibility, even when it is the farthest of the pile,
    // and the label it collides with dims behind it.
    #expect(planetLabelOrder(depths: [2, 1], selected: 1) == [1, 0])
    #expect(planetLabelOpacities(rects: [box(0), box(20)], depths: [2, 1], selected: 1) == [dimmedPlanetLabelOpacity, 1])
    // Away from the pile it dims nobody.
    #expect(planetLabelOpacities(rects: [box(0), box(100)], depths: [2, 1], selected: 1) == [1, 1])
}

@Test func depthIsHowFarTowardTheViewerAPlanetIs() {
    // Face-on (tilt 0) the viewer looks along z; tilted, the near side of the orbit plane comes toward them.
    let faceOn = Warp(star: .sun, center: [0, 0], radius: 100, squash: 1, lift: 0, spin: 0, power: 1)
    #expect(faceOn.depth(of: [0, 0, 2]) == 2)
    #expect(faceOn.depth(of: [0, 5, 0]) == 0)
    let tilt = Double.pi / 3
    let tilted = Warp(star: .sun, center: [0, 0], radius: 100, squash: cos(tilt), lift: sin(tilt), spin: 0, power: 1)
    #expect(tilted.depth(of: [0, -1, 0]) > 0) // the near side of the plane
    #expect(tilted.depth(of: [0, 1, 0]) < 0)
    #expect(abs(tilted.depth(of: [0, -1, 0]) - sin(tilt)) < 1e-12)
}

@Test func aPlanetsDepthFlipsHalfAnOrbitLater() throws {
    let planet = Planet(name: "Test b", period: 365.25, axis: 1, ecc: 0, periastronTime: 0)
    let star = Star(name: "Test", distance: nil, ra: nil, dec: nil, teff: nil, radius: nil, mass: 1,
                    spectral: nil, planets: [planet])
    let tilt = Double.pi / 3
    let warp = Warp(star: star, center: [0, 0], radius: 100, squash: cos(tilt), lift: sin(tilt), spin: 0, power: 1)
    let near = try #require(warp.marks(for: star, at: 365.25 / 2).first)
    let far = try #require(warp.marks(for: star, at: 0).first)
    #expect(near.depth > 0)
    #expect(far.depth < 0)
    #expect(abs(near.depth + far.depth) < 1e-9) // opposite sides of the same orbit
}

// Planet-view label placement: a label moves to another side of its dot, or
// hides, rather than drawing over another label or another body's dot. The
// selected body and the planet's name are placed first, then larger moons.

private let labelBounds = LabelRect(x: 0, y: 0, width: 400, height: 400)

private func request(_ x: Double, _ y: Double, priority: Double = 1, width: Double = 40, height: Double = 6,
                     preferred: LabelSide = .right, mustShow: Bool = false) -> LabelRequest {
    LabelRequest(dot: LabelDot(center: [x, y], radius: 2), size: [width, height],
                 priority: priority, preferred: preferred, mustShow: mustShow)
}

@Test func aLabelMovesToTheOtherSideRatherThanCoverAnotherLabel() {
    // Two moons one above the other, Amalthea-and-Thebe style: both names on the
    // right would print over each other, so the second name flips to the left.
    let placed = placeLabels([request(100, 100, priority: 2), request(100, 104, priority: 1)],
                             bounds: labelBounds)
    #expect(placed.map(\.side) == [.right, .left])
    #expect(placed.allSatisfy { $0.rect != nil })
}

@Test func aLabelMovesRatherThanCoverAnotherBodysDot() {
    // An unlabelled moon's dot sits where the name would go on the right.
    let placed = placeLabels([request(100, 100)],
                             dots: [LabelDot(center: [100, 100], radius: 2),
                                    LabelDot(center: [130, 100], radius: 3)],
                             bounds: labelBounds)
    #expect(placed[0].side == .left)
}

@Test func aLabelFlipsAtTheEdgeOfTheSkyAsPlanetLabelsDo() {
    let placed = placeLabels([request(380, 100)], bounds: LabelRect(x: 4, y: 0, width: 385, height: 400))
    #expect(placed[0].side == .left)
    #expect((placed[0].rect?.x ?? 0) >= 4)
}

@Test func largerMoonsKeepTheirLabelsAndTheSmallestHides() {
    // Five names for one spot, smallest first in the list: priority, not list
    // order, decides who reads. Four sides, so the smallest name hides.
    let requests = (1...5).map { request(100, 100, priority: Double($0)) }
    let placed = placeLabels(requests, bounds: labelBounds)
    #expect(placed[4].side == .right) // largest
    #expect(placed[3].side == .left)
    #expect(placed[2].side == .below)
    #expect(placed[1].side == .above)
    #expect(placed[0].rect == nil && placed[0].side == nil) // smallest hides
    let rects = placed.compactMap(\.rect)
    for (i, a) in rects.enumerated() {
        for b in rects.dropFirst(i + 1) { #expect(!a.overlaps(b)) }
    }
}

@Test func theSelectedMoonAndThePlanetNameArePlacedFirst() {
    // Same spot, three claims: the picked moon (smallest) reads first, then the
    // planet's name above its dot, then the larger moon takes what is left.
    let requests = [request(100, 100, priority: .infinity, preferred: .above, mustShow: true),
                    request(100, 100, priority: 100),
                    request(100, 100, priority: 1, mustShow: true)]
    let placed = placeLabels(requests, selected: 2, bounds: labelBounds)
    #expect(placed[2].side == .right)
    #expect(placed[0].side == .above)
    #expect(placed[1].side == .left)
}

@Test func aMustShowLabelStillReadsWhenEverySideIsBlocked() {
    // Dots on all four sides: an ordinary label hides, but the picked moon's
    // (and the planet's) name is drawn on the least-bad side rather than lost.
    let blockers = [LabelDot(center: [130, 100], radius: 4), LabelDot(center: [70, 100], radius: 4),
                    LabelDot(center: [100, 85], radius: 4), LabelDot(center: [100, 115], radius: 4)]
    #expect(placeLabels([request(100, 100)], dots: blockers, bounds: labelBounds)[0].rect == nil)
    #expect(placeLabels([request(100, 100, mustShow: true)], dots: blockers, bounds: labelBounds)[0].rect != nil)
}

@Test func aLabelKeepsItsSideWhileThatSideStaysFree() {
    // Hysteresis: last frame the name was on the left, so it stays there even
    // though the right has freed up — no jumping sides as the clock runs.
    let kept = placeLabels([request(100, 100)], bounds: labelBounds, previous: [.side(.left)])
    #expect(kept[0].side == .left)
    // But a side that stops being free is given up at once.
    let moved = placeLabels([request(100, 100)],
                            dots: [LabelDot(center: [70, 100], radius: 4)],
                            bounds: labelBounds, previous: [.side(.left)])
    #expect(moved[0].side == .right)
}

@Test func aHiddenLabelNeedsClearRoomBeforeItReappears() {
    // Every side but the right is blocked, and the right only just clears a
    // passing dot. A label that was hidden stays hidden until there is clear
    // room, instead of blinking on and off as the dot drifts past.
    let dots = [LabelDot(center: [70, 100], radius: 4), LabelDot(center: [100, 85], radius: 4),
                LabelDot(center: [100, 115], radius: 4), LabelDot(center: [148, 100], radius: 2)]
    #expect(placeLabels([request(100, 100)], dots: dots, bounds: labelBounds)[0].side == .right)
    #expect(placeLabels([request(100, 100)], dots: dots, bounds: labelBounds, previous: [.hidden])[0].rect == nil)
}

@Test func aHiddenLabelComesBackWhenItsOnlyNeighbourIsItsOwnDot() {
    // The renderer's dot list includes the label's own body, which sits closer
    // than the reappearance margin and must not count against it.
    let own = request(100, 100)
    let placed = placeLabels([own], dots: [own.dot], bounds: labelBounds, previous: [.hidden])
    #expect(placed[0].side == .right)
}

@Test func jupitersLabelsDoNotCoverEachOtherOrAnyDot() throws {
    // The reported scene, with caption-sized names approximated: Jupiter centred
    // on a phone, Europa picked, every moon's dot an obstacle.
    let galaxy = Galaxy(Catalog(stars: [.sun]), moons: moons)
    let snap = Snapshot(place: .system("Sun", planet: "Jupiter", camera: overview(.real)),
                        arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1,
                        selectedMoon: moons.first { $0.name == "Europa" }?.code,
                        planetView: "Jupiter")
    let view = try #require(galaxy.planetView(snap, phone))
    let named = view.marks.filter(\.labelled)
    var requests = [LabelRequest(dot: LabelDot(center: view.center, radius: view.planetRadius),
                                 size: [Double(view.planet.name.count) * 7, 16],
                                 priority: .infinity, preferred: .above, gap: 6, mustShow: true)]
    requests += named.map { mark in
        LabelRequest(dot: LabelDot(center: mark.at, radius: mark.radius),
                     size: [Double(mark.moon.name.count) * 7, 16],
                     priority: mark.moon.radiusKm ?? 0,
                     mustShow: mark.moon.name == "Europa")
    }
    let selected = try #require(named.firstIndex { $0.moon.name == "Europa" }) + 1
    let dots = [LabelDot(center: view.center, radius: view.planetRadius)]
        + view.marks.map { LabelDot(center: $0.at, radius: $0.radius) }
    let bounds = LabelRect(x: 4, y: phone.top + 56, width: phone.width - 8,
                           height: phone.height - phone.bottom - 4 - (phone.top + 56))
    let placed = placeLabels(requests, selected: selected, dots: dots, bounds: bounds)
    #expect(placed[0].rect != nil, "the planet's name reads")
    #expect(placed[selected].rect != nil, "the picked moon's name reads")
    let rects = placed.compactMap(\.rect)
    #expect(rects.count >= 5, "most of the big moons keep their names: \(rects.count) of \(requests.count)")
    for (i, a) in rects.enumerated() {
        for b in rects.dropFirst(i + 1) { #expect(!a.overlaps(b), "labels overlap") }
        for dot in dots {
            let closestX = min(max(dot.center.x, a.x), a.x + a.width)
            let closestY = min(max(dot.center.y, a.y), a.y + a.height)
            let distance = hypot(dot.center.x - closestX, dot.center.y - closestY)
            #expect(distance >= dot.radius, "a label covers a dot at \(dot.center)")
        }
    }
}

@Test func aMoonCrossingAPlanetsFaceKeepsItsNameThere() {
    // The planet is so big that no side of the moon is clear of it.
    let planet = LabelDot(center: [200, 200], radius: 150), moon = LabelDot(center: [200, 200], radius: 4)
    let bounds = LabelRect(x: 0, y: 0, width: 400, height: 400)
    let behind = LabelRequest(dot: moon, size: [40, 14], priority: 1)
    let front = LabelRequest(dot: moon, size: [40, 14], priority: 1, over: planet)
    #expect(placeLabels([behind], dots: [planet, moon], bounds: bounds)[0].rect == nil)
    #expect(placeLabels([front], dots: [planet, moon], bounds: bounds)[0].side == .right)
    // It still keeps off another moon.
    let other = LabelDot(center: [220, 200], radius: 4)
    #expect(placeLabels([front], dots: [planet, moon, other], bounds: bounds)[0].side != .right)
}
