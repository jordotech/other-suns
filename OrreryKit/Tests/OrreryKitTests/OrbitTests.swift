import Foundation
import Testing
@testable import OrreryKit

// Cases ported from Orrery/orbit.test.js, with its rows copied verbatim from the NASA Exoplanet Archive.

let header = "pl_name,hostname,pl_orbper,pl_orbsmax,pl_orbeccen,pl_orbincl,pl_orblper,pl_orbtper,pl_tranmid,pl_rade,pl_eqt,sy_dist,ra,dec,st_teff,st_rad,st_mass,disc_year,discoverymethod"
let hd80606 = #""HD 80606 b","HD 80606",111.43676500000,0.4603000000,0.931830,89.24000,-58.8870,2458882.34400000,2458888.07466000,11.56766808,405.00,66.47110000,140.6569501,50.6037764,5565.00,1.050000,1.050000,2001,"Radial Velocity""#
let wasp12 = #""WASP-12 b","WASP-12",1.09141890100,0.0234000000,0.044700,81.80000,272.7000,,2457607.51930500,22.02564708,2601.00,427.24600000,97.6366450,29.6722662,6265.00,1.690000,1.325000,2008,"Transit""#

func load(_ rows: String...) -> [Star] { Catalog.hosts(csv: ([header] + rows).joined(separator: "\n") + "\n") }
func orbitOf(_ row: String) -> Orbit? { let s = load(row)[0]; return Orbit(s.planets[0], starMass: s.mass) }
func radius(_ o: Orbit, _ jd: Double) -> Double { let p = o.position(at: jd); return (p * p).sum().squareRoot() }

@Test func parsesQuotedAndEmptyFields() {
    let s = load(wasp12)[0]
    #expect(s.name == "WASP-12")
    #expect(s.distance == 427.246)
    #expect(s.planets[0].periastronTime == nil)
    #expect(s.planets[0].method == "Transit")
}

@Test func groupsPlanetsByHost() {
    let stars = load(hd80606, wasp12, wasp12.replacingOccurrences(of: "WASP-12 b", with: "WASP-12 c"))
    #expect(stars.map(\.name) == ["HD 80606", "WASP-12"])
    #expect(stars.map(\.planets.count) == [1, 2])
}

@Test func eccentricOrbitRunsFromPeriastronToApastron() throws {
    let o = try #require(orbitOf(hd80606))
    #expect(abs(radius(o, 2458882.344) - 0.4603 * (1 - 0.93183)) < 1e-6)
    #expect(abs(radius(o, 2458882.344 + 111.436765 / 2) - 0.4603 * (1 + 0.93183)) < 1e-6)
}

@Test func transitEpochAloneRecoversThePublishedPeriastronTime() throws {
    let o = try #require(orbitOf(hd80606.replacingOccurrences(of: "2458882.34400000", with: "")))
    #expect(o.phaseKnown)
    #expect(abs(o.periastronTime - 2458882.344) < 0.05)
}

@Test func keplerSolverConvergesAtExtremeEccentricity() {
    for e in [0, 0.5, 0.97, 0.999] {
        for m in stride(from: -6.0, through: 6, by: 0.37) {
            let E = Orbit.eccentricAnomaly(mean: m, e: e)
            #expect(abs(sin(E - e * sin(E) - m)) < 1e-9, "e=\(e) m=\(m)")
        }
    }
}

@Test func missingAxisComesFromKeplersThirdLaw() throws {
    #expect(abs(try #require(orbitOf(hd80606.replacingOccurrences(of: "0.4603000000", with: ""))).axis - 0.4603) < 0.01)
}

@Test func noPeriodAndNoAxisMeansNoOrbit() {
    #expect(orbitOf(hd80606.replacingOccurrences(of: "111.43676500000,0.4603000000", with: ",")) == nil)
}

@Test func koi351IsShownAsKepler90() {
    let koi351b = #""KOI-351 b","KOI-351",7.00815100000,,,89.40000,,,2454965.64000000,1.31000000,,848.25300000,284.4335008,49.3051611,6015.00,1.200000,1.130000,2013,"Transit""#
    let s = load(koi351b, koi351b.replacingOccurrences(of: #""KOI-351 b""#, with: #""Kepler-90 i""#))[0]
    #expect(s.name == "Kepler-90")
    #expect(s.planets.map(\.name) == ["Kepler-90 b", "Kepler-90 i"])
}

@Test func planetLabelsAreTheLetterOrTheFullName() {
    #expect(Planet.shortName("HD 145675 c") == "c")
    #expect(Planet.shortName("TOI-1233.01") == "TOI-1233.01")
}

@Test func earthIsWhereItWasOnFirstJanuary2000() throws {
    let sun = Star.sun
    #expect(sun.planets.count == 8)
    #expect(sun.planets[2].name == "Earth")
    let p = try #require(Orbit(sun.planets[2], starMass: sun.mass)).position(at: 2451545)
    #expect(abs(atan2(p.y, p.x) * 180 / .pi - 100.4) < 0.3) // heliocentric longitude
}

@Test func mercuryLeavesEarthsOrbitalPlaneBySevenDegrees() throws {
    let o = try #require(Orbit(Star.sun.planets[0], starMass: 1))
    let steepest = stride(from: 0.0, to: 2 * .pi, by: 0.01).map { E in
        let p = o.point(at: E)
        return asin(abs(p.z) / (p * p).sum().squareRoot()) * 180 / .pi
    }.max()!
    #expect(abs(steepest - 7.0) < 0.05)
}

@Test func otherStarsOrbitsStayFlat() throws {
    #expect(try #require(orbitOf(hd80606)).point(at: 1).z == 0)
}

@Test func aFlightStartsSlowlyPeaksMidwayAndBrakes() {
    #expect(glide(-1) == 0 && glide(0) == 0 && glide(0.5) == 0.5 && glide(1) == 1 && glide(2) == 1)
    let step = { (p: Double) in glide(p + 0.1) - glide(p) }
    #expect(step(0) < step(0.2) && step(0.2) < step(0.4))
    #expect(step(0.5) > step(0.7) && step(0.7) > step(0.9))
}

@Test func aFlightMovesAndZoomsTogether() {
    let pose = flightPose(from: .zero, to: SIMD3(10, 0, 0), fromDist: 70, toDist: 8, done: 0.5, scale: .compressed)
    #expect(pose.target == SIMD3(5, 0, 0) && pose.dist == 39)
}

@Test func catalogStarsAreAddedWithoutPlanetsUnlessTheyHostSome() {
    let csv = """
        name,ra,dec,distance,spectral
        Sirius,101.28716,-16.71612,2.64,A1V+DA
        Host twin,10.001,20.001,30,G5III
        HD 9,200,-5,,K0III
        HD 31996,74.90145,-14.80625,456.33,"C7,6e"
        """
    let host = Star(name: "Host", distance: 30, ra: 10, dec: 20, teff: nil, radius: nil, mass: nil, spectral: nil, planets: [])
    let added = Catalog.otherStars(near: [host], csv: csv)
    #expect(added.map(\.name) == ["Sirius", "HD 9", "HD 31996"])
    #expect(added[0].distance == 2.64 && added[1].distance == nil)
    #expect(added[0].teff! > added[1].teff!) // hot A is bluer than cool K
    #expect(added[2].spectral == "C7,6e" && added[2].teff == nil) // no O to M class letter, so no temperature invented (#49)
}

@Test func aTapIsMeasuredToTheOrbitLineBetweenItsPointsToo() {
    let square: [SIMD2<Double>] = [[0, 0], [10, 0], [10, 10], [0, 10], [0, 0]]
    #expect(pathDistance(square, to: [5, -3]) == 3)
    #expect(pathDistance(square, to: [13, 14]) == 5)
    #expect(pathDistance(square, to: [5, 5]) == 5)
    #expect(pathDistance([[2, 2], [2, 2]], to: [5, 6]) == 5)
}

@Test func habitableZoneNeedsTheStarsSizeAndHeat() {
    #expect(Star.sun.zone.map { abs($0.lowerBound - 0.95) < 1e-12 && abs($0.upperBound - 1.67) < 1e-12 } == true)
    #expect(load(hd80606.replacingOccurrences(of: "1.050000,1.050000", with: ",1.050000"))[0].zone == nil)
}
