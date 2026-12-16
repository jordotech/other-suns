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
