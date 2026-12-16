import Testing
@testable import OrreryKit

// The core loop: tap a star to fly to it, tap it again to open its system, tap a planet to read about it.

let far = Star(name: "Far", distance: 400, ra: 0, dec: 0, teff: 3000, radius: nil, mass: nil, spectral: nil, planets: [])
let host = Star(name: "Host", distance: 100, ra: 90, dec: 0, teff: 5000, radius: 1, mass: 1, spectral: nil,
                planets: [Planet(name: "Host b", period: 365, axis: 1, transitTime: 2461000)])
let small = Galaxy(Catalog(stars: [.sun, far, host]))
let phone = Viewport(width: 393, height: 852, top: 59, bottom: 150)
let scales = [Scale.real, .compressed]

func overview(_ scale: Scale) -> Camera { Camera(yaw: 0.6, pitch: 0.35, dist: 70, target: .zero, scale: scale) }
func circling(_ scale: Scale) -> Camera {
    Camera(yaw: 0.6, pitch: 0.35, dist: scale.arrival(at: host)!, target: host.place(scale)!, scale: scale)
}
func snap(_ place: Place, arrived: Double = 1, show: StarsToShow = .all, destination: Star.ID? = nil) -> Snapshot {
    Snapshot(place: place, arrived: arrived, jd: 2461389.123, tilt: 0, zoom: 1, show: show, destination: destination)
}
func screen(_ star: Star, _ camera: Camera) -> SIMD2<Double> {
    let p = camera.project(star.place(camera.scale)!, width: phone.width, height: phone.height)!
    return SIMD2(p.x, p.y)
}

@Test(arguments: scales) func tappingAStarFliesToIt(_ scale: Scale) {
    #expect(small.tap(at: screen(far, overview(scale)) + [8, -8], snap(.locked("Sun", overview(scale))), phone) == .fly("Far"))
}

@Test(arguments: scales) func tappingEmptySkyDoesNothing(_ scale: Scale) {
    #expect(small.tap(at: [20, 820], snap(.locked("Sun", overview(scale))), phone) == .nothing)
}

@Test(arguments: scales) func tappingTheStarYouArrivedAtOpensItsSystem(_ scale: Scale) {
    let at = circling(scale)
    #expect(small.tap(at: screen(host, at), snap(.locked("Host", at)), phone) == .open("Host", planet: nil))
}

@Test(arguments: scales) func tappingTheStarFromFarAwayFliesInFirst(_ scale: Scale) {
    var away = circling(scale)
    away.dist = 70
    #expect(small.tap(at: screen(host, away), snap(.locked("Host", away)), phone) == .fly("Host"))
}

@Test(arguments: scales) func tappingAPlanetOnArrivalOpensTheSystemOnIt(_ scale: Scale) throws {
    let s = snap(.locked("Host", circling(scale)))
    let planet = try #require(small.focus(s, phone)?.marks.first)
    #expect(small.tap(at: planet.at, s, phone) == .open("Host", planet: "Host b"))
}

@Test(arguments: scales) func orbitsFadeInOnlyAsAFlightArrives(_ scale: Scale) {
    #expect(small.focus(snap(.locked("Host", circling(scale)), arrived: 0), phone)?.marks.isEmpty == true)
    #expect(small.focus(snap(.locked("Host", circling(scale)), arrived: 1), phone)?.alpha == 1)
}

@Test func insideASystemATapSelectsAPlanetOrClearsTheSelection() throws {
    let s = snap(.system("Host", planet: nil, camera: overview(.real)))
    let planet = try #require(small.system(s, phone)?.marks.first)
    #expect(small.tap(at: planet.at + [10, 10], s, phone) == .select("Host b"))
    #expect(small.tap(at: [10, 100], s, phone) == .select(nil))
}

// Fit on arrival: a tight system, an eccentric one that ran off a phone's edge on the web, and two wide ones.

let fitted = ["TRAPPIST-1", "K2-12", "HR 8799", "HD 106906"]
let screens = [Viewport(width: 393, height: 852, top: 59, bottom: 0), Viewport(width: 852, height: 393, top: 0, bottom: 0)]

/// Every point of every orbit lies inside the middle of the sky: `margin` of the width clear on each side, and below `top`.
func fits(_ marks: [PlanetMark], _ vp: Viewport, margin: Double) -> Bool {
    let points = marks.flatMap(\.path)
    return !points.isEmpty && points.allSatisfy { p in
        p.x >= vp.width * margin && p.x <= vp.width * (1 - margin) && p.y >= vp.top && p.y <= vp.height - vp.bottom
    }
}

@Test(arguments: fitted, scales)
func arrivingAtAStarFitsItsWidestOrbitAcrossTheScreen(_ name: String, _ scale: Scale) throws {
    let target = try #require(galaxy.place(of: name, scale)), dist = try #require(scale.arrival(at: star(name)))
    for vp in screens {
        for (yaw, pitch) in [(0.6, 0.35), (-2.4, -1.2), (2.0, 1.5)] {
            let camera = Camera(yaw: yaw, pitch: pitch, dist: dist, target: target, scale: scale)
            let layout = try #require(galaxy.focus(snap(.locked(name, camera)), vp))
            #expect(fits(layout.marks, vp, margin: 0.15), "\(name) at \(vp.width) wide, yaw \(yaw)")
        }
    }
}

@Test(arguments: fitted, scales)
func openingASystemFitsItsWidestOrbitAboveTheFactsSheet(_ name: String, _ scale: Scale) throws {
    let vp = Viewport(width: 393, height: 852, top: 59, bottom: 170)
    let system = try #require(galaxy.system(snap(.system(name, planet: nil, camera: overview(scale))), vp))
    #expect(fits(system.marks, vp, margin: 0.1))
}

@Test func aStarWithNoKnownOrbitHasNothingToFitAtTrueScale() {
    #expect(Scale.real.arrival(at: far) == nil)
    #expect(Scale.compressed.arrival(at: far) == 8) // compressed arrives at every star alike, as before
}

@Test func aCircledStarWithNothingToFitOpensOnTheNextTapFromAnyDistance() {
    let camera = Camera(yaw: 0.6, pitch: 0.35, dist: 70, target: far.place(.real)!, scale: .real)
    #expect(small.tap(at: screen(far, camera), snap(.locked("Far", camera)), phone) == .open("Far", planet: nil))
}
