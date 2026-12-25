import Foundation
import Testing
@testable import OrreryKit

// Moon positions (#46); the major moons' accuracy is in MoonAccuracyTests.swift. `moons` is the parsed
// CSV from MoonTests.swift. Expected values are worked from the elements by hand
// (distance a(1 - e cos E), period return, angular-momentum sign), not copied
// from the implementation's output.

private func moon(_ name: String) -> Moon { moons.first { $0.name == name }! }
private func vecLength(_ p: SIMD3<Double>) -> Double { (p * p).sum().squareRoot() }
/// z of p(t) x p(t + dt): positive when the moon moves prograde about the ecliptic pole.
private func sweepZ(_ m: Moon, at jd: Double) -> Double {
    let a = m.positionKm(at: jd), b = m.positionKm(at: jd + m.periodDays / 16)
    return a.x * b.y - a.y * b.x
}

@Test func epochStringsBecomeJulianDates() {
    // J2000 is 2000-01-01.5 TT = JD 2451545.0; 2025-01-01.0 is that midnight.
    #expect(moon("Moon").epochJD == 2451545.0)
    #expect(moon("Puck").epochJD == 2460676.5)
}

@Test func positionAtEpochMatchesElements() {
    // At epoch the mean anomaly is the table's, so the distance from the parent
    // is a(1 - e cos E) with E solving Kepler's equation for that anomaly.
    for name in ["Elara", "Carme", "Ananke", "Sycorax", "Puck"] {
        let m = moon(name)
        let eAnomaly = Orbit.eccentricAnomaly(mean: m.meanAnomalyDeg * .pi / 180, e: m.e)
        let expected = m.aKm * (1 - m.e * cos(eAnomaly))
        #expect(abs(vecLength(m.positionKm(at: m.epochJD)) - expected) < 1e-6 * m.aKm, "\(name)")
    }
}

@Test func onePeriodLaterIsBackWhereItStarted() {
    for name in ["Elara", "Carme", "Ananke", "Puck", "Sycorax"] {
        let m = moon(name)
        let start = m.positionKm(at: m.epochJD)
        let again = m.positionKm(at: m.epochJD + m.periodDays)
        #expect(vecLength(again - start) < 1e-6 * m.aKm, "\(name)")
    }
}

@Test func moonDistanceStaysBetweenPerigeeAndApogee() {
    let m = moon("Moon")
    for step in 0..<200 {
        let d = vecLength(m.positionKm(at: m.epochJD + Double(step) / 200 * 365.25))
        // The Sun's pull stretches the orbit past its plain ellipse; these are the extremes on record.
        #expect((356_300...406_800).contains(d), "step \(step): \(d)")
    }
}

@Test func tritonOrbitsOppositeNeptunesProgradeMoons() {
    let jd = 2460000.5
    #expect(sweepZ(moon("Proteus"), at: jd) > 0)
    #expect(sweepZ(moon("Triton"), at: jd) < 0)
    // The Galileans go the prograde way too, as does the Moon.
    #expect(sweepZ(moon("Io"), at: jd) > 0)
    #expect(sweepZ(moon("Moon"), at: jd) > 0)
}

@Test func uranusMoonsOrbitNearItsEquatorNotTheEcliptic() {
    // Uranus's spin pole lies almost in the ecliptic (obliquity 97.8 degrees), so
    // Titania's angular momentum points mostly sideways: small z share, and
    // negative, because the spin pole tips just past the ecliptic plane.
    let m = moon("Titania")
    let a = m.positionKm(at: m.epochJD), b = m.positionKm(at: m.epochJD + m.periodDays / 16)
    let cross = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    #expect(cross.z / vecLength(cross) < 0)
    #expect(abs(cross.z / vecLength(cross)) < 0.35)
}

@Test func onlyTheSunsSystemHasMoons() {
    #expect(systemMoons(moons, star: "Sun", parent: "Earth").map(\.name) == ["Moon"])
    #expect(systemMoons(moons, star: "Sun", parent: "Jupiter").count == 115)
    #expect(systemMoons(moons, star: "TRAPPIST-1", parent: "Earth").isEmpty)
    #expect(systemMoons(moons, star: "Proxima Cen", parent: "Jupiter").isEmpty)
    let marks = moonMarks(moons, star: "TRAPPIST-1", parent: "Earth", center: .zero,
                          maxRadius: 80, squash: 1, lift: 0, selectedCode: nil, at: 2460000.5)
    #expect(marks.isEmpty)
}

@Test func moonMarksAreEnlargedButKeepTheirOrder() {
    // Jupiter's 115 moons all draw, innermost nearest the planet, outermost at
    // maxRadius, even though their real distances span 128,000 to 24.2M km.
    let marks = moonMarks(moons, star: "Sun", parent: "Jupiter", center: SIMD2(200, 200),
                          maxRadius: 80, squash: 1, lift: 0, selectedCode: nil, at: 2460000.5)
    #expect(marks.count == 115)
    let distances = marks.map { hypot($0.at.x - 200, $0.at.y - 200) }
    #expect(distances.allSatisfy { $0 <= 80 + 1e-9 && $0 > 0 })
    // Sorted by semi-major axis; the innermost orbit hugs the planet and the
    // outermost reaches maxRadius (eccentric orbits can still overlap neighbours).
    #expect(zip(marks, marks.dropFirst()).allSatisfy { $0.moon.aKm <= $1.moon.aKm })
    let orbitSizes = marks.map { mark in mark.path.map { hypot($0.x - 200, $0.y - 200) }.max() ?? 0 }
    #expect((orbitSizes.first ?? 0) < 20)
    #expect(abs((orbitSizes.max() ?? 0) - 80) < 1)
    // Labels stay readable: only the largest few are named.
    #expect(marks.filter(\.labelled).count <= 8)
    #expect(marks.first { $0.moon.name == "Io" }?.labelled == true)
    // Saturn's swarm draws dots for all 292 but orbit lines only for the large ones.
    let saturn = moonMarks(moons, star: "Sun", parent: "Saturn", center: .zero,
                           maxRadius: 80, squash: 1, lift: 0, selectedCode: nil, at: 2460000.5)
    #expect(saturn.count == 292)
    #expect(saturn.filter(\.showsOrbit).count == saturn.filter { $0.moon.radiusKm != nil }.count)
    // A selected small moon is labelled and gets its orbit line.
    let phobos = moonMarks(moons, star: "Sun", parent: "Mars", center: .zero,
                           maxRadius: 80, squash: 1, lift: 0,
                           selectedCode: moon("Phobos").code, at: 2460000.5)
    #expect(phobos.allSatisfy { $0.labelled && $0.showsOrbit })
}

@Test func moonFactsNameParentPeriodAndDiscoverer() {
    let io = moonFacts(moon("Io")).joined(separator: " ")
    #expect(io.contains("Jupiter"))
    #expect(io.contains("Galileo"))
    #expect(io.contains("1610"))
    #expect(io.contains("enlarged"))
    let triton = moonFacts(moon("Triton")).joined(separator: " ")
    #expect(triton.contains("Neptune"))
    #expect(triton.contains("backwards"))
    // Earth's Moon has no discoverer; the facts say so instead of inventing one.
    #expect(moonFacts(moon("Moon")).joined(separator: " ").contains("antiquity"))
}
