import Foundation
import Testing
@testable import OrreryKit

// Everything here is checked against web.json, which ios/tools/fixtures.mjs dumps from the web app's own code.

let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let planetsCSV = try! String(contentsOf: repo.appending(path: "Orrery/planets.csv"), encoding: .utf8)
let starsCSV = try! String(contentsOf: repo.appending(path: "Orrery/stars.csv"), encoding: .utf8)
let catalog = Catalog(planets: planetsCSV, brightStars: starsCSV)
let web = try! JSONDecoder().decode(Web.self, from: Data(contentsOf: Bundle.module.url(forResource: "web", withExtension: "json")!))

struct Web: Decodable {
    struct Counts: Decodable { let hosts, planets, bare, stars: Int }
    struct Star: Decodable {
        let name: String
        let distance, ra, dec, teff, radius, mass: Double?
        let planets: Int
        let zone: [Double]?
        let spectral: String?
    }
    struct Orbit: Decodable {
        let period, axis, e, omega, periastronTime, tilt, node: Double
        let phaseKnown: Bool
    }
    struct Planet: Decodable {
        let star, name, short: String
        let orbit: Orbit?
        let position, later: [Double]?
    }
    struct Anomaly: Decodable { let m, e, E: Double }
    struct Camera: Decodable { let yaw, pitch, dist: Double; let at: [Double] }
    struct Point: Decodable { let star: String; let xyz: [Double]; let screen: [Double]? }
    struct Projection: Decodable { let camera: Camera; let size: [Double]; let points: [Point] }
    struct WarpPoint: Decodable { let p, screen: [Double] }
    struct Warp: Decodable {
        let star: String
        let center: [Double]
        let R, squash, lift, spin, power: Double
        let points: [WarpPoint]
    }
    struct Color: Decodable { let teff: Double?; let color: String }
    struct Pose: Decodable { let done: Double; let at: [Double]; let dist: Double }

    let jd, later: Double
    let counts: Counts
    let hidden: [String]
    let stars, bare: [Star]
    let planets: [Planet]
    let anomalies: [Anomaly]
    let projections: [Projection]
    let warps: [Warp]
    let colors: [Color]
    let poses: [Pose]
    let glide: [[Double]]
}

func star(_ name: String) -> Star { catalog.stars.first { $0.name == name }! }
func vector(_ a: [Double]) -> SIMD3<Double> { SIMD3(a[0], a[1], a[2]) }
func gap<V: SIMD>(_ a: V, _ b: V) -> Double where V.Scalar == Double { ((a - b) * (a - b)).sum().squareRoot() }
func close(_ a: Double?, _ b: Double?, _ tolerance: Double = 1e-9) -> Bool {
    guard let a, let b else { return a == nil && b == nil }
    return abs(a - b) <= tolerance * max(1, abs(b))
}

@Test func loadsTheSameStarsAndPlanetsAsTheWeb() {
    let hosts = catalog.stars.filter { !$0.planets.isEmpty && $0.name != "Sun" }
    #expect(catalog.stars.count == web.counts.stars)
    #expect(hosts.count == web.counts.hosts)
    #expect(hosts.reduce(0) { $0 + $1.planets.count } == web.counts.planets)
    #expect(catalog.stars.filter(\.planets.isEmpty).count == web.counts.bare)
}

@Test func hidesTheSameBrightStarsBehindPlanetHosts() {
    let shown = Set(catalog.stars.filter(\.planets.isEmpty).map(\.name))
    let rows = starsCSV.split(separator: "\n").dropFirst()
    let names = rows.map { line in line.hasPrefix("\"") ? String(line.dropFirst().prefix { $0 != "\"" }) : String(line.prefix { $0 != "," }) }
    #expect(names.filter { !shown.contains($0) } == web.hidden)
}

@Test(arguments: web.stars + web.bare)
func starMatchesTheWeb(_ expected: Web.Star) {
    let s = star(expected.name)
    #expect(close(s.distance, expected.distance))
    #expect(close(s.ra, expected.ra))
    #expect(close(s.dec, expected.dec))
    #expect(close(s.teff, expected.teff))
    #expect(close(s.radius, expected.radius))
    #expect(close(s.mass, expected.mass))
    #expect(s.planets.count == expected.planets)
    #expect(s.zone.map { [$0.lowerBound, $0.upperBound] } == expected.zone)
    if let spectral = expected.spectral { #expect(s.spectral == spectral) }
}

@Test(arguments: web.planets)
func orbitMatchesTheWeb(_ expected: Web.Planet) throws {
    let host = star(expected.star)
    let planet = try #require(host.planets.first { $0.name == expected.name })
    #expect(planet.shortName == expected.short)
    let orbit = Orbit(planet, starMass: host.mass)
    guard let want = expected.orbit else { return #expect(orbit == nil) }
    let o = try #require(orbit)
    #expect(close(o.period, want.period) && close(o.axis, want.axis) && close(o.e, want.e))
    #expect(close(o.omega, want.omega) && close(o.periastronTime, want.periastronTime))
    #expect(close(o.tilt, want.tilt) && close(o.node, want.node))
    #expect(o.phaseKnown == want.phaseKnown)
    // Absolute AU: a phase or angle slip would move a planet far more than this.
    #expect(gap(o.position(at: web.jd), vector(expected.position!)) < 1e-6)
    #expect(gap(o.position(at: web.later), vector(expected.later!)) < 1e-6)
}

@Test func keplerSolverMatchesTheWeb() {
    for a in web.anomalies {
        #expect(abs(Orbit.eccentricAnomaly(mean: a.m, e: a.e) - a.E) < 1e-12, "m=\(a.m) e=\(a.e)")
    }
}

@Test func galaxyProjectionMatchesTheWeb() throws {
    for projection in web.projections {
        let c = projection.camera
        let camera = Camera(yaw: c.yaw, pitch: c.pitch, dist: c.dist, target: vector(c.at))
        for point in projection.points {
            let xyz = try #require(star(point.star).place)
            #expect(gap(xyz, vector(point.xyz)) < 1e-12)
            let screen = camera.project(xyz, width: projection.size[0], height: projection.size[1])
            if let want = point.screen {
                #expect(gap(try #require(screen), vector(want)) < 1e-9, "\(point.star)")
            } else {
                #expect(screen == nil, "\(point.star) is behind the camera")
            }
        }
    }
}

@Test func orbitDrawingMatchesTheWeb() {
    for w in web.warps {
        let s = star(w.star)
        let warp = Warp(star: s, center: SIMD2(w.center[0], w.center[1]), radius: w.R,
                        squash: w.squash, lift: w.lift, spin: w.spin, power: w.power)
        for point in w.points {
            let screen = warp(vector(point.p))
            #expect(gap(screen, SIMD2(point.screen[0], point.screen[1])) < 1e-9, "\(w.star)")
        }
    }
}

@Test func starColorsMatchTheWeb() {
    for c in web.colors {
        #expect(String(format: "#%06X", starColor(teff: c.teff)) == c.color.uppercased(), "\(String(describing: c.teff))")
    }
}

@Test func flightMatchesTheWeb() {
    for g in web.glide { #expect(abs(glide(g[0]) - g[1]) < 1e-12) }
    for p in web.poses {
        let pose = flightPose(from: SIMD3(1, 2, 3), to: SIMD3(-4, 5, 6), fromDist: 70, toDist: 8, done: p.done)
        #expect(gap(pose.target, vector(p.at)) < 1e-12)
        #expect(abs(pose.dist - p.dist) < 1e-12)
    }
}
