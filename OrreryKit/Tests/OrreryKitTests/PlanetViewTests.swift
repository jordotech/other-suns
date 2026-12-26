import Foundation
import Testing
@testable import OrreryKit

// Jordan's planet view (#46 follow-up): tapping a planet that has moons opens a
// view one level below its star's system — the planet centred, its moons enlarged
// around it, no other planets' orbits. Mercury and Venus open one too, for the
// close-up; exoplanets are just selected. A sideways drag yaws both the system and planet views.

let pvGalaxy = Galaxy(Catalog(stars: [.sun, host]), moons: moons)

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

@Test func onlyTheSunsPlanetsOpenAPlanetView() {
    for name in ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"] {
        #expect(pvGalaxy.opensPlanetView(star: "Sun", planet: name), "\(name)")
    }
    #expect(!pvGalaxy.opensPlanetView(star: "Sun", planet: "Pluto"))
    // No exoplanet, whatever it is called.
    #expect(!pvGalaxy.opensPlanetView(star: "Host", planet: "Host b"))
    #expect(!pvGalaxy.opensPlanetView(star: "TRAPPIST-1", planet: "Earth"))
}

@Test func tappingOneOfTheSunsPlanetsOpensItsViewAndOthersJustSelect() throws {
    let s = pvSystem()
    let marks = try #require(pvGalaxy.system(s, phone)?.marks)
    let earth = try #require(marks.first { $0.planet.name == "Earth" })
    let jupiter = try #require(marks.first { $0.planet.name == "Jupiter" })
    let mercury = try #require(marks.first { $0.planet.name == "Mercury" })
    #expect(pvGalaxy.tap(at: earth.at, s, phone) == .openPlanet("Earth"))
    #expect(pvGalaxy.tap(at: jupiter.at, s, phone) == .openPlanet("Jupiter"))
    #expect(pvGalaxy.tap(at: mercury.at, s, phone) == .openPlanet("Mercury"))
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
    // The plain system view has no tappable moons; its small dots are `moonDots`.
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

@Test func planetViewNeedsItsPlanetActuallyPicked() {
    // A view of a planet that is not the picked one is not a place the viewer can be.
    #expect(pvGalaxy.planetView(pvSystem("Mercury", planetView: "Mercury"), phone)?.marks.isEmpty == true)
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

private func near(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Bool { ((a - b) * (a - b)).sum() < 1e-18 }
private let axes: [SIMD3<Double>] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]

@Test func aDragTurnsEverythingAboutTheScreensOwnAxesHoweverItIsAlreadyTurned() {
    for start in [SystemAngles(tilt: 0, spin: 0), SystemAngles(tilt: 0.7, spin: 1.9, roll: -0.4),
                  SystemAngles(tilt: .pi, spin: 0.3), SystemAngles(tilt: -2.5, spin: -3, roll: 2)] {
        for (dx, dy) in [(40.0, 0.0), (0, 40), (-25, 60)] {
            let turned = start.turned(dx: dx, dy: dy), a = dy * 0.008, b = dx * 0.008
            for axis in axes {
                let p = start.apply(axis)
                let y = p.y * cos(a) + p.z * sin(a), z = -p.y * sin(a) + p.z * cos(a)
                let want = SIMD3(p.x * cos(b) + z * sin(b), y, -p.x * sin(b) + z * cos(b))
                #expect(near(turned.apply(axis), want), "\(start) by \(dx), \(dy)")
            }
        }
    }
}

@Test func fromFaceOnASidewaysDragMovesEarthSidewaysAndAVerticalDragOnlyTilts() {
    let start = SystemAngles(tilt: 0, spin: 0)
    let sideways = start.turned(dx: 100, dy: 0).apply([0, 0, 1])
    #expect(sideways.x > 0.7 && abs(sideways.y) < 1e-12)
    let tilted = start.turned(dx: 0, dy: 50)
    #expect(abs(tilted.tilt - 0.4) < 1e-12 && abs(tilted.roll) < 1e-12)
}

@Test func aVerticalDragGoesAllTheWayRound() {
    var angles = SystemAngles(tilt: 0, spin: 0)
    var lowest = 1.0
    for _ in 0..<100 {
        angles = angles.turned(dx: 0, dy: 2 * .pi / 0.008 / 100)
        lowest = min(lowest, angles.apply([0, 0, 1]).z)
    }
    #expect(lowest < -0.99) // Earth went right round the back
    for axis in axes { #expect(near(angles.apply(axis), axis)) }
}

@Test func theSkyBehindAnOpenSystemTurnsWithIt() throws {
    let galaxy = Galaxy(Catalog(stars: [.sun, host]), moons: moons)
    let sun = try #require(galaxy.index(of: "Sun"))
    func sunDot(_ tilt: Double, spin: Double = 0) -> SIMD2<Double>? {
        galaxy.backdrop(pvSnap(.system(host.id, planet: nil, camera: overview(.real)), tilt: tilt, spin: spin), phone)
            .first { $0.index == sun }?.at
    }
    #expect(sunDot(0) == nil) // Earth is behind you at first
    let ahead = try #require(sunDot(.pi)) // turned right over, the Sun is straight beyond the star
    #expect(abs(ahead.x - phone.systemCenter.x) < 1e-6 && abs(ahead.y - phone.systemCenter.y) < 1e-6)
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

@Test func thePlanetViewSaysHowFarOffTheEyeWouldBeToSeeItsOuterOrbit() throws {
    let s = pvSystem("Earth", planetView: "Earth")
    let view = try #require(pvGalaxy.planetView(s, phone))
    // One moon: its orbit is drawn at 0.7 of the view's radius.
    let au = try #require(view.marks.first).moon.aKm / 149_597_870.7
    let parsecs = min(phone.width, phone.height) * 0.95 * au / (view.radius * 0.7) / 206265
    #expect(pvGalaxy.awayText(s, phone) == lengthText(parsecs: parsecs))
    #expect(pvGalaxy.awayText(pvSystem("Jupiter", planetView: "Jupiter"), phone) != nil)
}

@Test func thePickedMoonOrPlanetIsTheOneMeasuredTo() throws {
    // A picked moon is farther off than the planet it circles, seen face on.
    let whole = pvSystem("Earth", planetView: "Earth")
    let moon = try #require(pvGalaxy.planetView(whole, phone)?.marks.first).moon
    let picked = pvSystem("Earth", planetView: "Earth", selectedMoon: moon.code)
    #expect(pvGalaxy.awayText(picked, phone) != pvGalaxy.awayText(whole, phone))
    // Zoomed close on the Sun's system, a picked planet is farther than the star by its own distance off centre.
    func zoomed(_ planet: Planet.ID?) -> Snapshot {
        Snapshot(place: .system("Sun", planet: planet, camera: overview(.real)), arrived: 1, jd: 2461389.123,
                 tilt: 0, zoom: 100)
    }
    let view = try #require(pvGalaxy.system(zoomed("Earth"), phone))
    let earth = try #require(view.marks.first { $0.planet.name == "Earth" })
    let perPoint = view.warp.reach / view.warp.radius
    let across = hypot(earth.at.x - view.warp.center.x, earth.at.y - view.warp.center.y) * perPoint
    let off = hypot(across, min(phone.width, phone.height) * 0.95 * perPoint - earth.depth)
    #expect(pvGalaxy.awayText(zoomed("Earth"), phone) == lengthText(parsecs: off / 206265))
    #expect(pvGalaxy.awayText(zoomed("Earth"), phone) != pvGalaxy.awayText(zoomed(nil), phone))
}

@Test func aMoonCrossingThePlanetsFaceIsTappedAndOneBehindItIsNot() throws {
    // Seen from near the orbits' plane, Io crosses Jupiter's face and then passes behind it.
    var crossed = false, hidden = false
    for hour in 0..<96 {
        let s = pvSnap(.system("Sun", planet: "Jupiter", camera: overview(.real)), jd: 2461389.123 + Double(hour) / 24,
                       tilt: 1.4, planetView: "Jupiter")
        let view = try #require(pvGalaxy.planetView(s, phone))
        let io = try #require(view.marks.first { $0.moon.name == "Io" })
        let gap = { (mark: MoonMark) in hypot(mark.at.x - io.at.x, mark.at.y - io.at.y) }
        guard hypot(io.at.x - view.center.x, io.at.y - view.center.y) < view.planetRadius,
              // Only when no other near moon is under the finger.
              !view.marks.contains(where: { $0.moon.code != io.moon.code && $0.depth >= 0 && gap($0) <= $0.radius + 4 })
        else { continue }
        if io.depth >= 0 { crossed = true } else { hidden = true }
        #expect(view.hides(io) == (io.depth < 0))
        #expect(pvGalaxy.tap(at: io.at, s, phone) == (io.depth >= 0 ? .selectMoon(io.moon.code) : .nothing))
    }
    #expect(crossed && hidden)
}

/// How far out a moon is drawn before the view foreshortens it, for a view that is face-on and unturned.
private func shownDistance(_ mark: MoonMark, from center: SIMD2<Double>, at jd: Double) -> Double {
    let km = mark.moon.positionKm(at: jd), length = (km * km).sum().squareRoot()
    return hypot(mark.at.x - center.x, mark.at.y - center.y) * length / hypot(km.x, km.y)
}

@Test(arguments: ["Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"])
func aPlanetStaysWellInsideItsNearestMoonsOrbitAtEveryZoom(_ name: String) throws {
    for zoom in [0.29, 0.5, 1, 4, 20] { // as far as a pinch goes
        let s = Snapshot(place: .system("Sun", planet: name, camera: overview(.real)), arrived: 1, jd: 2461389.123,
                         tilt: 0, zoom: zoom, selectedMoon: nil, spin: 0, planetView: name)
        let view = try #require(pvGalaxy.planetView(s, phone))
        for moon in view.marks {
            let out = shownDistance(moon, from: view.center, at: s.jd)
            #expect(view.planetRadius <= planetShare(of: name) * out + 1e-9, "\(moon.moon.name) at zoom \(zoom)")
            #expect(view.planetRadius + moon.radius < out, "\(moon.moon.name) touches \(name) at zoom \(zoom)")
            #expect(moon.radius < view.planetRadius, "\(moon.moon.name) is drawn bigger than \(name)")
        }
    }
}

/// A planet's own view at a zoom, or as it opens.
private func opened(_ name: String, zoom: Double? = nil, jd: Double = 2461389.123, tilt: Double = 0) -> Snapshot {
    Snapshot(place: .system("Sun", planet: name, camera: overview(.real)), arrived: 1, jd: jd,
             tilt: tilt, zoom: zoom ?? openingZoom(of: name), planetView: name)
}

@Test(arguments: [phone, Viewport(width: 1024, height: 1366, top: 24, bottom: 150),
                  Viewport(width: 844, height: 390, top: 0, bottom: 21)])
func aPlanetOpensFillingTheView(_ vp: Viewport) throws {
    for name in ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Uranus", "Neptune"] {
        let view = try #require(pvGalaxy.planetView(opened(name), vp))
        #expect(abs(view.planetRadius - vp.systemRadius) < 0.5, "\(name)")
    }
    // Saturn is smaller, so that its rings fit.
    let saturn = try #require(pvGalaxy.planetView(opened("Saturn"), vp))
    #expect(abs(saturn.planetRadius * saturnRings.upperBound - 1.2 * vp.systemRadius) < 0.5)
    #expect(saturn.planetRadius * saturnRings.upperBound < min(vp.width, vp.height) / 2)
}

@Test func zoomedOutAPlanetIsAsBigAsItsOrbitAllows() throws {
    let view = try #require(pvGalaxy.planetView(opened("Earth", zoom: 1), phone))
    #expect(abs(view.planetRadius - 0.6 * 0.18 * phone.systemRadius) < 1e-9)
}

@Test func moonDotsDoNotGrowWithTheCloseUp() throws {
    let far = try #require(pvGalaxy.planetView(opened("Jupiter", zoom: 2), phone))
    let near = try #require(pvGalaxy.planetView(opened("Jupiter"), phone))
    for (a, b) in zip(far.marks, near.marks) { #expect(b.radius <= a.radius) }
}

@Test func aTapBesideAPlanetDoesNotPickAMoonBehindIt() throws {
    // Seen from near the orbit's plane, the Moon passes behind Earth.
    var tried = false
    for hour in 0..<720 {
        let s = opened("Earth", zoom: 1, jd: 2461389.123 + Double(hour) / 24, tilt: 1.5)
        let view = try #require(pvGalaxy.planetView(s, phone)), mark = try #require(view.marks.first)
        guard view.hides(mark) else { continue }
        for beside in [mark.at + [0, 18], mark.at - [0, 18]] {
            // Clear of the planet, and of the orbit line, which may still be tapped.
            guard hypot(beside.x - view.center.x, beside.y - view.center.y) > view.planetRadius + 4,
                  mark.path.allSatisfy({ hypot($0.x - beside.x, $0.y - beside.y) > 12 }) else { continue }
            tried = true
            #expect(pvGalaxy.tap(at: beside, s, phone) == .nothing)
        }
    }
    #expect(tried)
}

@Test func aPlanetWithNoMoonsStillSaysHowFarOffTheEyeWouldBe() throws {
    let view = try #require(pvGalaxy.planetView(opened("Mercury"), phone)), radius = try #require(view.planet.radius)
    let au = radius * 6371 / 149_597_870.7
    let parsecs = min(phone.width, phone.height) * 0.95 * au / view.planetRadius / 206265
    #expect(pvGalaxy.awayText(opened("Mercury"), phone) == lengthText(parsecs: parsecs))
}

@Test(arguments: ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"])
func aPlanetOpensOnItsDaySideNorthUp(_ name: String) throws {
    for day in stride(from: 0.0, to: 400, by: 40) {
        let jd = 2461401 + day, angles = try #require(pvGalaxy.daySide(of: name, at: jd))
        let sun = angles.apply(try #require(pvGalaxy.sunward(from: name, at: jd)))
        #expect(sun.z > 0.7 && sun.z < 0.95) // lit, with some night showing
        #expect(angles.apply([0, 0, 1]).y > 0.9) // ecliptic north is up
    }
}

@Test func onlyTheSunsPlanetsHaveADaySide() {
    #expect(pvGalaxy.daySide(of: "Host b", at: 2461401) == nil)
}

@Test func theNearHalfOfAnOrbitPassesInFrontOfThePlanetAndTheFarHalfBehind() throws {
    let s = opened("Jupiter", tilt: 1.3), view = try #require(pvGalaxy.planetView(s, phone))
    let angles = SystemAngles(tilt: s.tilt, spin: s.spin, roll: s.roll)
    for mark in view.marks where mark.showsOrbit {
        let near = mark.orbit(near: true), far = mark.orbit(near: false)
        // Between them they are the whole line, and nothing twice.
        #expect((near + far).map { $0.count - 1 }.reduce(0, +) == mark.path.count - 1, "\(mark.moon.name)")
        // Each point is on its own side, but for the ends, where the line crosses over.
        let km = mark.moon.orbitPathKm(at: s.jd)
        let depth = Dictionary(zip(mark.path, km).map { ($0, angles.apply($1).z) }, uniquingKeysWith: { a, _ in a })
        #expect(near.allSatisfy { $0.dropFirst().dropLast().allSatisfy { depth[$0]! >= 0 } }, "\(mark.moon.name)")
        #expect(far.allSatisfy { $0.dropFirst().dropLast().allSatisfy { depth[$0]! <= 0 } }, "\(mark.moon.name)")
    }
}

@Test func anOrbitLineCrossingThePlanetsFaceCanBeTappedAndOneBehindItCannot() throws {
    let s = opened("Earth", zoom: 4, tilt: .pi / 2), view = try #require(pvGalaxy.planetView(s, phone))
    let mark = try #require(view.marks.first)
    let gap = { (p: SIMD2<Double>, q: SIMD2<Double>) in hypot(p.x - q.x, p.y - q.y) }
    let overFace = { (near: Bool) in
        mark.orbit(near: near).joined().filter { gap($0, view.center) < view.planetRadius * 0.9 && gap($0, mark.at) > 30 }
    }
    let front = overFace(true), back = overFace(false)
    #expect(!front.isEmpty && !back.isEmpty)
    for p in front { #expect(pvGalaxy.tap(at: p, s, phone) == .selectMoon(mark.moon.code)) }
    for p in back where front.allSatisfy({ gap($0, p) > 12 }) { #expect(pvGalaxy.tap(at: p, s, phone) == .nothing) }
}
