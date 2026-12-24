import Foundation
import Testing
@testable import OrreryKit

// The major moons beside the Sun's planet dots in the system view and in the locked and flyby orbits.

private let dotGalaxy = Galaxy(Catalog(stars: [.sun, host]), moons: moons)
private let jd = 2461389.123

private func warp(_ star: Star, radius: Double) -> Warp {
    Warp(star: star, center: phone.systemCenter, radius: radius, squash: 1, lift: 0, spin: 0, power: 0.45)
}

@Test func theMajorMoonsSitBesideTheirPlanetInTheirTrueDirection() throws {
    let view = warp(.sun, radius: 180), marks = view.marks(for: .sun, at: jd)
    let dots = dotGalaxy.moonDots(.sun, view, marks, at: jd)
    #expect(Set(dots.map(\.moon.code)) == Set(MoonFit.byCode.keys))
    for dot in dots {
        let planet = try #require(marks.first { $0.planet.name == dot.moon.parent })
        let off = dot.at - planet.at, true3 = dot.moon.positionKm(at: jd)
        let turn = atan2(-off.y, off.x) - atan2(true3.y, true3.x)
        #expect(abs(atan2(sin(turn), cos(turn))) < 1e-6, "\(dot.moon.name) points the wrong way")
        // Outside the planet's dot's centre, and close enough to read as that planet's.
        #expect(hypot(true3.x, true3.y) == 0 || hypot(off.x, off.y) <= planet.radius + 12 + 1e-9)
    }
}

@Test func onlyTheSunHasMoonDotsAndOnlyWhenItsOrbitsAreBigEnoughToRead() {
    let small = warp(.sun, radius: 30), other = warp(host, radius: 180)
    #expect(dotGalaxy.moonDots(.sun, small, small.marks(for: .sun, at: jd), at: jd).isEmpty)
    #expect(dotGalaxy.moonDots(host, other, other.marks(for: host, at: jd), at: jd).isEmpty)
}

@Test func aPlanetStillHuddledAgainstTheSunKeepsItsMoonsBackUntilZoomedIn() {
    // True scale: Earth is 6 points from the Sun here, Jupiter 31.
    let at = { (radius: Double) -> Set<String> in
        let view = Warp(star: .sun, center: phone.systemCenter, radius: radius, squash: 1, lift: 0, spin: 0, power: 1)
        return Set(dotGalaxy.moonDots(.sun, view, view.marks(for: .sun, at: jd), at: jd).map(\.moon.parent))
    }
    #expect(at(180) == ["Jupiter", "Saturn", "Uranus", "Neptune"])
    #expect(at(900) == ["Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"])
}
