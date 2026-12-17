import Foundation
import Testing
@testable import OrreryKit

// Checked against JPL's published tables (docs/moon-data-sources.md), read
// 2026-12-17 — not against the CSV's own values copied back.

let moonRepo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let moons = Moon.parse(csv: try! String(contentsOf: moonRepo.appending(path: "Orrery/moons.csv"), encoding: .utf8))

@Test func moonCountsByParent() {
    #expect(moons.count == 460)
    let counts = Dictionary(grouping: moons, by: \.parent).mapValues(\.count)
    #expect(counts == ["Earth": 1, "Mars": 2, "Jupiter": 115, "Saturn": 292,
                       "Uranus": 29, "Neptune": 16, "Pluto": 5])
    // Puck is listed twice by JPL, under two ephemerides; it appears once here,
    // with the 2025 row.
    let puck = moons.filter { $0.name == "Puck" }
    #expect(puck.count == 1)
    #expect(puck.first?.epoch == "2025-01-01.0")
    // Codes are the join key, so they must be unique.
    #expect(Set(moons.map(\.code)).count == moons.count)
}

@Test func publishedAxesAndPeriods() {
    // name, semi-major axis km, period days — JPL Planetary Satellite Mean Elements.
    let published: [(String, Double, Double)] = [
        ("Io", 421800, 1.762732), ("Europa", 671100, 3.525463),
        ("Ganymede", 1070400, 7.155588), ("Callisto", 1882700, 16.690440),
        ("Titan", 1221900, 15.945448), ("Moon", 384400, 27.322),
        ("Phobos", 9375, 0.3187), ("Triton", 354800, 5.8792),
    ]
    for (name, axis, period) in published {
        let moon = moons.first { $0.name == name }
        #expect(moon != nil, "\(name) missing")
        guard let moon else { continue }
        #expect(abs(moon.aKm - axis) / axis < 0.01, "\(name) axis \(moon.aKm)")
        #expect(abs(moon.periodDays - period) / period < 0.01, "\(name) period \(moon.periodDays)")
    }
}

@Test func tritonIsRetrograde() {
    let triton = moons.first { $0.name == "Triton" }
    #expect(triton?.iDeg == 157.3)
    #expect(triton?.isRetrograde == true)
    #expect(triton?.frame == "equatorial")
    // Periods stay positive even for retrograde orbits; direction is inclination's.
    #expect(moons.allSatisfy { $0.periodDays > 0 })
}

@Test func periodFromAxisMatchesTable() {
    // Kepler's third law from the axis and the parent's GM. JPL rounds axes to
    // ~100 km (and Pluto's small moons' axes coarsely), so 5% is the honest
    // bound; the median moon is far tighter. This catches a column or unit mix-up.
    for moon in moons {
        guard let predicted = moon.periodFromAxisDays else {
            Issue.record("\(moon.parent) has no GM")
            continue
        }
        let deviation = abs(predicted - moon.periodDays) / moon.periodDays
        #expect(deviation < 0.05, "\(moon.parent) \(moon.name): \(predicted) vs \(moon.periodDays) days")
    }
}

@Test func radiusAndDiscoveryGaps() {
    // JPL lists a radius only for the largest moons.
    #expect(moons.filter { $0.radiusKm != nil }.count == 46)
    #expect(moons.first { $0.name == "Titan" }?.radiusKm == 2574.76)
    #expect(moons.first { $0.name == "Io" }?.discoverer == "Galileo")
    #expect(moons.first { $0.name == "Io" }?.yearDiscovered == "1610")
    // Earth's Moon: no discoverer, no year.
    let moon = moons.first { $0.parent == "Earth" }
    #expect(moon?.discoverer == nil)
    #expect(moon?.yearDiscovered == nil)
    // Seen, lost, recovered: the year stays text, commas and all.
    #expect(moons.first { $0.name == "Themisto" }?.yearDiscovered == "1975, 2000")
}
