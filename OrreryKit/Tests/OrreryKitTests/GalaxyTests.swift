import Foundation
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

// Tapping the object you are locked on must open it, never fly to a background star that happens to be under the
// finger (#34): the "Tap to open" box and the orbits' footprint are protected, and only outside them does a tap on
// a background star still fly there.

/// A background star that lands exactly at a screen point from `camera`, so a test can put one under the finger.
/// The point is unprojected to a depth behind the circled star, then turned back into the distance and sky
/// coordinates a `Star` is placed by at that scale.
func behind(_ point: SIMD2<Double>, _ camera: Camera) -> Star {
    let depth = camera.scale == .real ? 2.0 : 20.0, focal = min(phone.width, phone.height) * 0.95
    let x1 = (point.x - phone.width / 2) * depth / focal, y1 = (phone.height / 2 - point.y) * depth / focal
    let y = y1 * cos(camera.pitch) + depth * sin(camera.pitch)
    let z1 = -y1 * sin(camera.pitch) + depth * cos(camera.pitch)
    let at = camera.pose.position + SIMD3(x1 * cos(camera.yaw) + z1 * sin(camera.yaw), y,
                                          -x1 * sin(camera.yaw) + z1 * cos(camera.yaw))
    let r = (at * at).sum().squareRoot()
    return Star(name: "Behind", distance: camera.scale == .real ? r * Scale.parsecs : r * r,
                ra: atan2(at.z, at.x) * 180 / .pi, dec: asin(at.y / r) * 180 / .pi,
                teff: 4000, radius: nil, mass: nil, spectral: nil, planets: [])
}

/// `star` circled, with one background star at a screen point.
func crowded(_ star: Star = host, at point: SIMD2<Double>, _ camera: Camera) -> Galaxy {
    Galaxy(Catalog(stars: [star, behind(point, camera)]))
}

@Test(arguments: scales) func tappingTapToOpenOpensEvenWithABackgroundStarBesideIt(_ scale: Scale) throws {
    let camera = circling(scale), s = snap(.locked("Host", camera))
    let label = try #require(small.openLabel(s, phone))
    #expect(label.box.size.x >= 44 && label.box.size.y >= 44) // a real tap target, not the drawn text
    #expect(label.box.contains(label.nameAt)) // the star's name above the pill is inside the same box
    #expect(small.openLabel(snap(.locked("Host", camera), arrived: 0.5), phone) == nil) // not while still flying in
    let withBackground = crowded(at: label.box.center + [5, 0], camera) // a background star 5 points from the tap
    #expect(withBackground.tap(at: label.box.center, s, phone) == .open("Host", planet: nil))
    // The name itself opens too: the system, or the planet whose orbit line runs under the name.
    let nameTap = withBackground.tap(at: label.nameAt, s, phone)
    #expect(nameTap == .open("Host", planet: nil) || nameTap == .open("Host", planet: "Host b"))
}

@Test(arguments: scales) func tapToOpenSits16PointsUnderTheNameAndTheGapStillOpens(_ scale: Scale) throws {
    // #57: 16 pt between the star's name and the "Tap to open" pill (about 6 before), and the
    // protected box moves with the pill, so a tap in the new gap opens instead of falling
    // through to a background star behind it.
    let camera = circling(scale), s = snap(.locked("Host", camera))
    let label = try #require(small.openLabel(s, phone))
    #expect(FocusLayout.openGap == 16)
    #expect(label.box.size.y == FocusLayout.openNameHeight + FocusLayout.openGap + FocusLayout.openPillHeight)
    #expect(label.box.pillTop == label.nameAt.y + FocusLayout.openNameHeight + FocusLayout.openGap)
    let inGap = SIMD2(label.nameAt.x, label.nameAt.y + FocusLayout.openNameHeight + FocusLayout.openGap / 2)
    #expect(label.box.contains(inGap))
    #expect(crowded(at: inGap, camera).tap(at: inGap, s, phone) == .open("Host", planet: nil))
}

@Test func theDistanceIsReadInTheLockedAndSystemViewsAtTrueScaleOnly() throws {
    var camera = circling(.real)
    camera.dist = 0.12 * Scale.au
    #expect(small.awayText(snap(.locked("Host", camera)), phone) == "0.12 AU")
    #expect(small.awayText(snap(.locked("Host", circling(.compressed))), phone) == nil)
    #expect(small.awayText(snap(.roam(camera.pose)), phone) == nil)
    // In a system: the distance at which the locked view would draw the orbits the same size.
    let system = snap(.system("Host", planet: nil, camera: overview(.real)))
    let warp = try #require(small.system(system, phone)).warp
    var same = circling(.real)
    same.dist = phone.width * 0.95 * warp.reach / warp.radius * Scale.au
    #expect(small.awayText(system, phone) == small.awayText(snap(.locked("Host", same)), phone))
    #expect(small.awayText(snap(.system("Host", planet: nil, camera: overview(.compressed))), phone) == nil)
}

@Test func tappingTapToOpenOn61VirAtTrueScaleOpensIt() throws {
    // The reported case: 61 Vir at true scale, its orbits fitted to the phone, over a field of background stars.
    let target = try #require(galaxy.place(of: "61 Vir", .real))
    let dist = try #require(Scale.real.arrival(at: star("61 Vir")))
    let camera = Camera(yaw: 0.6, pitch: 0.35, dist: dist, target: target, scale: .real)
    let s = snap(.locked("61 Vir", camera)), label = try #require(galaxy.openLabel(s, phone))
    #expect(galaxy.tap(at: label.box.center, s, phone) == .open("61 Vir", planet: nil))
}

@Test(arguments: scales) func tappingInsideTheOrbitsFootprintOpensInsteadOfFlyingToABackgroundStar(_ scale: Scale) throws {
    let camera = circling(scale), s = snap(.locked("Host", camera))
    let layout = try #require(small.focus(s, phone))
    // A point inside the orbits' bounding circle, clear of every planet dot and orbit line, so only the
    // footprint can be what opens the system.
    var point: SIMD2<Double>?
    for dx in stride(from: -layout.radius, through: layout.radius, by: 8) {
        for dy in stride(from: -layout.radius, through: layout.radius, by: 8) {
            let p = layout.center + [dx, dy]
            if hypot(dx, dy) <= layout.radius - 8, !layout.openBox.contains(p),
               layout.marks.allSatisfy({ hypot($0.at.x - p.x, $0.at.y - p.y) > 30 && pathDistance($0.path, to: p) > 30 }) {
                point = p
            }
        }
    }
    let inside = try #require(point)
    #expect(layout.covers(inside))
    #expect(crowded(at: inside, camera).tap(at: inside, s, phone) == .open("Host", planet: nil))
}

@Test(arguments: scales) func tappingABackgroundStarOutsideTheFootprintStillFliesThere(_ scale: Scale) throws {
    let camera = circling(scale), s = snap(.locked("Host", camera))
    let layout = try #require(small.focus(s, phone)), outside = layout.center + [0, -layout.radius - 80]
    #expect(!layout.covers(outside))
    #expect(crowded(at: outside, camera).tap(at: outside, s, phone) == .fly("Behind"))
}

@Test(arguments: scales) func tappingAPlanetDotStillOpensThatPlanetWithABackgroundStarBesideIt(_ scale: Scale) throws {
    let camera = circling(scale), s = snap(.locked("Host", camera))
    let planet = try #require(small.focus(s, phone)?.marks.first)
    #expect(crowded(at: planet.at + [5, 0], camera).tap(at: planet.at, s, phone) == .open("Host", planet: "Host b"))
}

@Test(arguments: scales) func whenNotCloseThereIsNoTapToOpenAndABackgroundStarStillFlies(_ scale: Scale) throws {
    var away = circling(scale)
    away.dist = 70
    let s = snap(.locked("Host", away)), layout = try #require(small.focus(s, phone))
    #expect(small.openLabel(s, phone) == nil)
    // Where the label box would be, a background star is still just a star to fly to.
    #expect(crowded(at: layout.openBox.center, away).tap(at: layout.openBox.center, s, phone) == .fly("Behind"))
}

@Test(arguments: scales) func aStarWithNoPlanetsHasNoTapToOpenAndNothingChanges(_ scale: Scale) throws {
    let camera = Camera(yaw: 0.6, pitch: 0.35, dist: scale == .real ? 0.001 : 8, target: far.place(scale)!, scale: scale)
    let s = snap(.locked("Far", camera)), layout = try #require(small.focus(s, phone))
    #expect(small.openLabel(s, phone) == nil)
    // The corner of where its label box would be: a background star there still flies, at either scale.
    let corner = layout.center + [80, 62]
    #expect(layout.openBox.contains(corner) && !layout.covers(corner))
    #expect(crowded(far, at: corner, camera).tap(at: corner, s, phone) == .fly("Behind"))
}
