import Foundation
import Testing
@testable import OrreryKit

// Jordan's planet view (#46 follow-up): tapping a planet that has moons opens a
// view one level below its star's system — the planet centred, its moons enlarged
// around it, no other planets' orbits. Planets without moons are just selected,
// as before. A sideways drag yaws both the system and planet views.

private let pvGalaxy = Galaxy(Catalog(stars: [.sun, host]), moons: moons)

private func pvSnap(_ place: Place, jd: Double = 2461389.123, tilt: Double = 0, spin: Double = 0,
                    planetView: Planet.ID? = nil, selectedMoon: Int? = nil) -> Snapshot {
    Snapshot(place: place, arrived: 1, jd: jd, tilt: tilt, zoom: 1,
             selectedMoon: selectedMoon, spin: spin, planetView: planetView)
}

private func pvSystem(_ planet: Planet.ID? = nil, jd: Double = 2461389.123, spin: Double = 0,
                      planetView: Planet.ID? = nil, selectedMoon: Int? = nil) -> Snapshot {
    pvSnap(.system("Sun", planet: planet, camera: overview(.real)), jd: jd, spin: spin,
           planetView: planetView, selectedMoon: selectedMoon)
}

@Test func onlyPlanetsWithMoonsOpenAPlanetView() {
    for name in ["Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"] {
        #expect(pvGalaxy.opensPlanetView(star: "Sun", planet: name), "\(name) has moons")
    }
    // No moons, no view: Mercury and Venus stay plain selections.
    #expect(!pvGalaxy.opensPlanetView(star: "Sun", planet: "Mercury"))
    #expect(!pvGalaxy.opensPlanetView(star: "Sun", planet: "Venus"))
    // No confirmed exomoons, whatever the planet is called.
    #expect(!pvGalaxy.opensPlanetView(star: "Host", planet: "Host b"))
    #expect(!pvGalaxy.opensPlanetView(star: "TRAPPIST-1", planet: "Earth"))
}

@Test func tappingAPlanetWithMoonsOpensItsViewAndOthersJustSelect() throws {
    let s = pvSystem()
    let marks = try #require(pvGalaxy.system(s, phone)?.marks)
    let earth = try #require(marks.first { $0.planet.name == "Earth" })
    let jupiter = try #require(marks.first { $0.planet.name == "Jupiter" })
    let mercury = try #require(marks.first { $0.planet.name == "Mercury" })
    #expect(pvGalaxy.tap(at: earth.at, s, phone) == .openPlanet("Earth"))
    #expect(pvGalaxy.tap(at: jupiter.at, s, phone) == .openPlanet("Jupiter"))
    #expect(pvGalaxy.tap(at: mercury.at, s, phone) == .select("Mercury"))
    // An exoplanet in its own system is selected, never opened.
    let hostSnap = pvSnap(.system("Host", planet: nil, camera: overview(.real)))
    let hostB = try #require(pvGalaxy.system(hostSnap, phone)?.marks.first)
    #expect(pvGalaxy.tap(at: hostB.at, hostSnap, phone) == .select("Host b"))
    // Empty sky in the system still clears the selection.
    #expect(pvGalaxy.tap(at: [10, 100], s, phone) == .select(nil))
}

@Test func planetViewCentresThePlanetAndShowsOnlyItsMoons() throws {
    let s = pvSystem("Jupiter", planetView: "Jupiter")
    let view = try #require(pvGalaxy.planetView(s, phone))
    #expect(view.planet.name == "Jupiter")
    #expect(view.center == phone.systemCenter)
    #expect(view.marks.count == 115)
    #expect(view.marks.allSatisfy { $0.moon.parent == "Jupiter" })
    // Enlarged to fill the view like a system does, outermost moon at the radius.
    let distances = view.marks.map { hypot($0.at.x - view.center.x, $0.at.y - view.center.y) }
    #expect(distances.allSatisfy { $0 <= view.radius + 1e-9 })
    let orbitSizes = view.marks.map { mark in
        mark.path.map { hypot($0.x - view.center.x, $0.y - view.center.y) }.max() ?? 0
    }
    #expect(abs((orbitSizes.max() ?? 0) - view.radius) < 1)
    // No other planets' orbits: the system layout is not drawn under a planet view,
    // and the moons come from the planet view alone.
    #expect(pvGalaxy.system(s, phone) == nil)
    #expect(pvGalaxy.moonMarks(s, phone).count == 115)
    // In the plain system view the moons are no longer drawn around the dot.
    let plain = pvSystem("Jupiter")
    #expect(pvGalaxy.moonMarks(plain, phone).isEmpty)
    #expect(pvGalaxy.planetView(plain, phone) == nil)
    #expect(pvGalaxy.system(plain, phone)?.marks.count == 8)
}

@Test func planetViewFollowsThePlanetAsTheClockRuns() throws {
    let now = try #require(pvGalaxy.planetView(pvSystem("Jupiter", planetView: "Jupiter"), phone))
    let later = try #require(pvGalaxy.planetView(
        pvSystem("Jupiter", jd: 2461389.123 + 100, planetView: "Jupiter"), phone))
    // The planet stays centred; its moons move around it.
    #expect(later.center == now.center)
    let ioNow = try #require(now.marks.first { $0.moon.name == "Io" })
    let ioLater = try #require(later.marks.first { $0.moon.name == "Io" })
    #expect(hypot(ioLater.at.x - ioNow.at.x, ioLater.at.y - ioNow.at.y) > 1)
}

@Test func planetViewNeedsAMoonPlanetActuallyPicked() {
    // Mercury has no moons to centre on, and a view of a planet that is not the
    // picked one is not a place the viewer can be.
    #expect(pvGalaxy.planetView(pvSystem("Mercury", planetView: "Mercury"), phone) == nil)
    #expect(pvGalaxy.planetView(pvSystem("Earth", planetView: "Jupiter"), phone) == nil)
    #expect(pvGalaxy.planetView(pvSystem(nil, planetView: "Earth"), phone) == nil)
}

@Test func tappingAMoonInThePlanetViewSelectsItAndStays() throws {
    let s = pvSystem("Jupiter", planetView: "Jupiter")
    let view = try #require(pvGalaxy.planetView(s, phone))
    let io = try #require(view.marks.first { $0.moon.name == "Io" })
    #expect(pvGalaxy.tap(at: io.at, s, phone) == .selectMoon(io.moon.code))
    // The centred planet itself is already open: tapping it goes nowhere new.
    #expect(pvGalaxy.tap(at: view.center, s, phone) == .nothing)
    // Empty sky puts a picked moon down but never leaves the planet view.
    #expect(pvGalaxy.tap(at: [10, 100], s, phone) == .nothing)
    let picked = pvSystem("Jupiter", planetView: "Jupiter", selectedMoon: io.moon.code)
    #expect(pvGalaxy.tap(at: [10, 100], picked, phone) == .selectMoon(nil))
    #expect(pvGalaxy.tap(at: view.center, picked, phone) == .selectMoon(nil))
}

@Test func backFromAPlanetViewReturnsToTheSystemThenTheGalaxy() {
    #expect(pvGalaxy.backStep(pvSystem("Jupiter", planetView: "Jupiter")) == .planetViewToSystem("Jupiter"))
    #expect(pvGalaxy.backStep(pvSystem("Jupiter")) == .systemToGalaxy)
    #expect(pvGalaxy.backStep(pvSystem()) == .systemToGalaxy)
    #expect(pvGalaxy.backStep(pvSnap(.locked("Sun", overview(.real)))) == .none)
    #expect(pvGalaxy.backStep(pvSnap(.roam(Camera.overview.pose))) == .none)
}

@Test func sidewaysDragYawsAndVerticalDragTilts() {
    let start = SystemAngles(tilt: 0.2, spin: 0)
    let yawed = start.turned(dx: 100, dy: 0)
    #expect(abs(yawed.spin - 0.8) < 1e-12)
    #expect(yawed.tilt == 0.2)
    let tilted = start.turned(dx: 0, dy: 50)
    #expect(abs(tilted.tilt - 0.6) < 1e-12)
    #expect(tilted.spin == 0)
    let both = start.turned(dx: -25, dy: 50)
    #expect(abs(both.spin + 0.2) < 1e-12 && abs(both.tilt - 0.6) < 1e-12)
    // A long drag wraps round instead of winding up without bound.
    let wrapped = start.turned(dx: 10000, dy: 0)
    #expect(wrapped.spin > -2 * .pi && wrapped.spin < 2 * .pi)
}

@Test func spinTurnsBothTheSystemAndPlanetViews() throws {
    // System view: the warp carries the spin, so a planet swings round the star
    // at the same distance from the centre.
    let flat = try #require(pvGalaxy.system(pvSystem(), phone))
    let turned = try #require(pvGalaxy.system(pvSystem(spin: .pi / 2), phone))
    #expect(turned.warp.spin == .pi / 2)
    let earthFlat = try #require(flat.marks.first { $0.planet.name == "Earth" })
    let earthTurned = try #require(turned.marks.first { $0.planet.name == "Earth" })
    let centre = phone.systemCenter
    let dFlat = hypot(earthFlat.at.x - centre.x, earthFlat.at.y - centre.y)
    let dTurned = hypot(earthTurned.at.x - centre.x, earthTurned.at.y - centre.y)
    #expect(abs(dFlat - dTurned) < 1e-9)
    #expect(hypot(earthTurned.at.x - earthFlat.at.x, earthTurned.at.y - earthFlat.at.y) > 1)
    // Planet view: the moons swing round the centred planet the same way.
    let viewFlat = try #require(pvGalaxy.planetView(pvSystem("Earth", planetView: "Earth"), phone))
    let viewTurned = try #require(pvGalaxy.planetView(
        pvSystem("Earth", spin: .pi / 2, planetView: "Earth"), phone))
    let moonFlat = try #require(viewFlat.marks.first)
    let moonTurned = try #require(viewTurned.marks.first)
    let mFlat = hypot(moonFlat.at.x - centre.x, moonFlat.at.y - centre.y)
    let mTurned = hypot(moonTurned.at.x - centre.x, moonTurned.at.y - centre.y)
    #expect(abs(mFlat - mTurned) < 1e-9)
    #expect(hypot(moonTurned.at.x - moonFlat.at.x, moonTurned.at.y - moonFlat.at.y) > 1)
}

@Test func thePanelTitleInAPlanetViewWithNoMoonPickedIsTheCentredPlanet() throws {
    let s = pvSystem("Jupiter", planetView: "Jupiter")
    #expect(pvGalaxy.titleObject(s, moon: nil) == .planet("Jupiter", star: "Sun"))
    #expect(pvGalaxy.skyHeartAlpha(s) == 0) // the heart is in the panel, by the title (#55)
}

@Test func backButtonNamesWhereItActuallyGoes() {
    // In Jupiter's planet view the button returns to the Sun's system, so it
    // reads "Sun", not "Galaxy" (Jordan's phone testing).
    let planetView = pvGalaxy.backLabel(place: .system("Sun", planet: "Jupiter", camera: overview(.real)),
                                        planetView: "Jupiter")
    #expect(planetView?.title == "Sun")
    #expect(planetView?.currentTitle == "Jupiter") // the switch reads ( Sun | Jupiter ), Jupiter filled
    #expect(planetView?.accessibilityLabel == "Back to the Sun system")
    // In the system itself, picked planet or not, it still leaves for the galaxy.
    for planet in ["Jupiter", nil] as [Planet.ID?] {
        let system = pvGalaxy.backLabel(place: .system("Sun", planet: planet, camera: overview(.real)),
                                        planetView: nil)
        #expect(system?.title == "Galaxy")
        #expect(system?.currentTitle == "Sun") // the switch reads ( Galaxy | Sun ), Sun filled
        #expect(system?.accessibilityLabel == "Back to the galaxy")
    }
    // A planet view that is not the picked planet is not a place the viewer can
    // be; the label follows backStep and says Galaxy, as the button would do.
    let mismatched = pvGalaxy.backLabel(place: .system("Sun", planet: "Earth", camera: overview(.real)),
                                        planetView: "Jupiter")
    #expect(mismatched?.title == "Galaxy")
    #expect(mismatched?.currentTitle == "Sun")
    // No back button outside a system.
    #expect(pvGalaxy.backLabel(place: .locked("Sun", overview(.real)), planetView: nil) == nil)
    #expect(pvGalaxy.backLabel(place: .roam(Camera.overview.pose), planetView: nil) == nil)
}

@Test func tappingAMoonsOrbitLinePicksThatMoon() throws {
    let s = pvSystem("Jupiter", planetView: "Jupiter")
    let view = try #require(pvGalaxy.planetView(s, phone))
    let drawn = view.marks.filter(\.showsOrbit)
    let gap = { (p: SIMD2<Double>, q: SIMD2<Double>) in hypot(p.x - q.x, p.y - q.y) }
    // Callisto's line, well away from every moon dot and every other line.
    let callisto = try #require(drawn.first { $0.moon.name == "Callisto" })
    let point = try #require(callisto.path.first { p in
        view.marks.allSatisfy { gap($0.at, p) > 22 }
            && drawn.allSatisfy { $0.moon.code == callisto.moon.code || $0.path.allSatisfy { gap($0, p) > 8 } }
    })
    #expect(pvGalaxy.tap(at: point, s, phone) == .selectMoon(callisto.moon.code))
    // Between two points of the path is still on the line.
    let i = try #require(callisto.path.firstIndex(of: point))
    let next = callisto.path[(i + 1) % (callisto.path.count - 1)]
    #expect(pvGalaxy.tap(at: (point + next) / 2, s, phone) == .selectMoon(callisto.moon.code))
    // Sky far from every line and dot still picks nothing.
    #expect(pvGalaxy.tap(at: [2, 2], s, phone) == .nothing)
}
