import Testing
@testable import OrreryKit

// The core loop: tap a star to fly to it, tap it again to open its system, tap a planet to read about it.

let far = Star(name: "Far", distance: 400, ra: 0, dec: 0, teff: 3000, radius: nil, mass: nil, spectral: nil, planets: [])
let host = Star(name: "Host", distance: 100, ra: 90, dec: 0, teff: 5000, radius: 1, mass: 1, spectral: nil,
                planets: [Planet(name: "Host b", period: 365, axis: 1, transitTime: 2461000)])
let small = Galaxy(Catalog(stars: [.sun, far, host]))
let phone = Viewport(width: 393, height: 852, top: 59, bottom: 150)
let overview = Camera(yaw: 0.6, pitch: 0.35, dist: 70, target: .zero)

func snap(_ place: Place, _ camera: Camera = overview, arrived: Double = 1) -> Snapshot {
    Snapshot(place: place, camera: camera, arrived: arrived, jd: 2461389.123, tilt: 0, zoom: 1)
}
func screen(_ star: Star, _ camera: Camera) -> SIMD2<Double> {
    let p = camera.project(star.place!, width: phone.width, height: phone.height)!
    return SIMD2(p.x, p.y)
}
let circling = Camera(yaw: 0.6, pitch: 0.35, dist: Galaxy.arrival, target: host.place!)

@Test func tappingAStarFliesToIt() {
    #expect(small.tap(at: screen(far, overview) + [8, -8], snap(.galaxy(focus: nil)), phone) == .fly("Far"))
}

@Test func tappingEmptySkyDoesNothing() {
    #expect(small.tap(at: [20, 820], snap(.galaxy(focus: nil)), phone) == .nothing)
}

@Test func tappingTheStarYouArrivedAtOpensItsSystem() {
    #expect(small.tap(at: screen(host, circling), snap(.galaxy(focus: "Host"), circling), phone) == .open("Host", planet: nil))
}

@Test func tappingTheStarFromFarAwayFliesInFirst() {
    var away = circling
    away.dist = 70
    #expect(small.tap(at: screen(host, away), snap(.galaxy(focus: "Host"), away), phone) == .fly("Host"))
}

@Test func tappingAPlanetOnArrivalOpensTheSystemOnIt() throws {
    let s = snap(.galaxy(focus: "Host"), circling)
    let planet = try #require(small.focus(s, phone)?.marks.first)
    #expect(small.tap(at: planet.at, s, phone) == .open("Host", planet: "Host b"))
}

@Test func orbitsFadeInOnlyAsAFlightArrives() {
    #expect(small.focus(snap(.galaxy(focus: "Host"), circling, arrived: 0), phone)?.marks.isEmpty == true)
    #expect(small.focus(snap(.galaxy(focus: "Host"), circling, arrived: 1), phone)?.alpha == 1)
}

@Test func insideASystemATapSelectsAPlanetOrClearsTheSelection() throws {
    let s = snap(.system("Host", planet: nil))
    let planet = try #require(small.system(s, phone)?.marks.first)
    #expect(small.tap(at: planet.at + [10, 10], s, phone) == .select("Host b"))
    #expect(small.tap(at: [10, 100], s, phone) == .select(nil))
}
