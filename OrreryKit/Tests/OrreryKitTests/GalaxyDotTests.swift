import Testing
@testable import OrreryKit

// Realism off draws the classic dot, exactly as main did before #20: sized by depth and planet count, fully opaque.
// The expected diameters were computed by running galaxyDotDiameter on origin/main at 7e651e3, not by this code.
let mainDiameters: [(scale: Scale, depth: Double, planets: Int, diameter: Double)] = [
    (.real, 0.5, 0, 1.0), (.real, 0.5, 1, 1.3333333333333333), (.real, 0.5, 3, 2.0),
    (.real, 0.5, 8, 3.6666666666666665), (.real, 0.5, 12, 3.6666666666666665),
    (.real, 1000.0, 0, 1.0), (.real, 1000.0, 3, 2.0), (.real, 1000.0, 12, 3.6666666666666665),
    (.compressed, 0.5, 0, 7.5), (.compressed, 0.5, 12, 7.5),
    (.compressed, 15.7, 0, 4.666666666666667), (.compressed, 15.7, 8, 4.877388535031848),
    (.compressed, 15.7, 12, 5.627388535031848),
    (.compressed, 55.0, 0, 2.6666666666666665), (.compressed, 55.0, 1, 3.0), (.compressed, 55.0, 3, 3.6666666666666665),
    (.compressed, 220.0, 0, 1.6666666666666667), (.compressed, 220.0, 8, 4.333333333333333),
    (.compressed, 1000.0, 0, 1.4066666666666665), (.compressed, 1000.0, 1, 1.74),
    (.compressed, 1000.0, 3, 2.4066666666666667), (.compressed, 1000.0, 8, 4.073333333333333),
    (.compressed, 1000.0, 12, 4.666666666666667),
]

func host(planets: Int) -> Star {
    var star = bareStar(distance: 100, teff: 5772, radius: 1)
    star.planets = (0..<planets).map { Planet(name: "p\($0)") }
    return star
}

@Test func realismOffDrawsMainsClassicDotAtEveryDepthPlanetCountAndScale() {
    for row in mainDiameters {
        let dot = galaxyDot(host(planets: row.planets), depth: row.depth, offset: 0.3, focal: focal, scale: row.scale, realism: false)
        #expect(dot.diameter == row.diameter && dot.opacity == 1, "\(row)")
    }
}

@Test func compressedScaleKeepsTheClassicDotEvenWithRealismOn() {
    for row in mainDiameters where row.scale == .compressed {
        let dot = galaxyDot(host(planets: row.planets), depth: row.depth, offset: 0.3, focal: focal, scale: .compressed, realism: true)
        #expect(dot.diameter == row.diameter && dot.opacity == 1, "\(row)")
    }
}

@Test func realismOnAtTrueScaleIsTheRealStarlightFromTheEyesDistance() {
    // The eye's distance is the depth along the facing, stretched by the sideways offset: depth * sqrt(1 + offset),
    // in parsecs. Depth 2 units at offset 0.21 is 2 * 1.1 * 30 = 66 parsecs.
    let star = host(planets: 3)
    let dot = galaxyDot(star, depth: 2, offset: 0.21, focal: focal, scale: .real, realism: true)
    let expected = starDot(star, distance: 66, focal: focal)
    #expect(close(dot.opacity, expected.opacity, 1e-12) && close(dot.diameter, expected.diameter, 1e-12))
    #expect(dot.diameter != galaxyDotDiameter(depth: 2, planets: 3, scale: .real)) // not the classic dot
}
