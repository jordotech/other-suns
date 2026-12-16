import Testing
@testable import OrreryKit

// A finger is blunter than a mouse: taps reach 22 points, a dot wins over an orbit line, the line counts between its points.

let ring: [SIMD2<Double>] = [[0, 0], [100, 0], [100, 100], [0, 100], [0, 0]]
func mark(_ name: String, at: SIMD2<Double>, path: [SIMD2<Double>] = ring) -> PlanetMark {
    PlanetMark(planet: Planet(name: name), path: path, at: at, depth: 0, radius: 4, color: 0, dashed: false)
}

@Test func aTapNearAPlanetSelectsIt() {
    #expect(hit([mark("b", at: [50, 50])], star: nil, at: [60, 65]) == .planet("b"))
}

@Test func aDotWinsOverAnOrbitLineThatIsCloser() {
    let marks = [mark("b", at: [100, 40]), mark("c", at: [300, 300], path: [[0, 30], [200, 30]])]
    #expect(hit(marks, star: nil, at: [85, 32]) == .planet("b"))
}

@Test func aTapOnAnOrbitLineSelectsItsPlanet() {
    #expect(hit([mark("b", at: [0, 0])], star: nil, at: [50, 115]) == .planet("b"))
}

@Test func theNearestDotWinsAndTheStarIsOne() {
    #expect(hit([mark("b", at: [20, 0], path: [])], star: [0, 0], at: [6, 0]) == .star)
    #expect(hit([mark("b", at: [20, 0], path: [])], star: [0, 0], at: [14, 0]) == .planet("b"))
}

@Test func aTapFarFromEverythingSelectsNothing() {
    #expect(hit([mark("b", at: [50, 50])], star: [50, 50], at: [50, -30]) == nil)
}

@Test func marksFollowTheWarpAndTheDate() throws {
    let trappist = star("TRAPPIST-1")
    let warp = Warp(star: trappist, center: [200, 300], radius: 150, squash: 1, lift: 0, spin: 0, power: 0.45)
    let marks = warp.marks(for: trappist, at: web.jd)
    #expect(marks.map(\.planet.name) == trappist.orbits.map(\.planet.name))
    let h = try #require(marks.last)
    let orbit = try #require(Orbit(trappist.planets.last!, starMass: trappist.mass))
    #expect(gap(h.at, warp(orbit.position(at: web.jd))) < 1e-9)
    // The outermost point of the outermost orbit lands on the warp's radius.
    #expect(abs(h.path.map { gap($0, warp.center) }.max()! - 150) < 0.5)
}

@Test func farStarsAreSmallerDotsAndPlanetHostsBigger() {
    #expect(galaxyDotDiameter(depth: 70, planets: 0, scale: .compressed) < galaxyDotDiameter(depth: 10, planets: 0, scale: .compressed))
    #expect(galaxyDotDiameter(depth: 70, planets: 7, scale: .compressed) > galaxyDotDiameter(depth: 70, planets: 0, scale: .compressed))
    // Close up the web draws a glow sprite whose solid core is 12/64 of its size; the dot is that core.
    #expect(galaxyDotDiameter(depth: 0.3, planets: 9, scale: .compressed) == 40.0 * 12 / 64)
    #expect(galaxyDotDiameter(depth: 20, planets: 0, scale: .compressed) == 14.0 / 3) // a sprite never shrinks below the largest square
}
