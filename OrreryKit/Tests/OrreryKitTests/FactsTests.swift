import Testing
@testable import OrreryKit

// What the bottom sheet says, in plain words, for people who want to feel the distances rather than study them.

@Test func nearLightLeftInAYearYouCanName() {
    #expect(Facts.lightLeft(lightYears: 40.54, year: 2026) == "Its light left in 1985.")
    #expect(Facts.lightLeft(lightYears: 4.24, year: 2026) == "Its light left in 2022.")
}

@Test func fartherLightLeftAroundARoundedYear() {
    #expect(Facts.lightLeft(lightYears: 1500, year: 2026) == "Its light left around 530.")
    #expect(Facts.lightLeft(lightYears: 110, year: 2026) == "Its light left around 1920.")
}

@Test func lightOlderThanTheCalendarIsCountedInYears() {
    #expect(Facts.lightLeft(lightYears: 3_420, year: 2026) == "Its light left about 3,400 years ago.")
}

@Test func aStarReadsAsDistanceLightAgeKindAndPlanets() {
    let trappist = Star(name: "TRAPPIST-1", distance: 12.4299, ra: 346.6, dec: -5.0, teff: 2566, radius: 0.12, mass: 0.09,
                        spectral: nil, planets: [Planet(name: "TRAPPIST-1 e", period: 6.1, axis: 0.02925, ecc: 0, transitTime: 2457660.38, temp: 250)])
    #expect(Facts.of(trappist, year: 2026) == [
        "41 light years away. Its light left in 1985.",
        "A cool red star, 12% as wide as the Sun.",
        "1 known planet. 1 orbits where water could be liquid.",
    ])
}

@Test func aSavedPlaceSaysHowFarAwayItsStarIs() {
    #expect(Facts.away(star("TRAPPIST-1")) == "41 light years away")
    #expect(Facts.away(.sun) == "Home")
    #expect(Facts.away(Star(name: "Lost", distance: nil, ra: 0, dec: 0, teff: nil, radius: nil, mass: nil, spectral: nil, planets: []))
        == "Distance not measured")
}

@Test func aBrightStarWithoutPlanetsSaysNoneAreKnown() {
    let sirius = Star(name: "Sirius", distance: 2.64, ra: 101.3, dec: -16.7, teff: 8800, radius: nil, mass: nil, spectral: "A1V+DA", planets: [])
    #expect(Facts.of(sirius, year: 2026) == ["8.6 light years away. Its light left in 2017.", "A hot blue-white star.", "No planets are known here."])
}

@Test func theSunIsHome() {
    #expect(Facts.of(Star.sun, year: 2026).first == "This is home. Sunlight takes about eight minutes to reach Earth.")
}

@Test func aPlanetReadsAsYearDistanceSizeWarmthAndDiscovery() {
    let e = Planet(name: "TRAPPIST-1 e", period: 6.099, axis: 0.02925, ecc: 0, transitTime: 2457660.38, radius: 0.92, temp: 250,
                   year: 2017, method: "Transit")
    let trappist = Star(name: "TRAPPIST-1", distance: 12.43, ra: 0, dec: 0, teff: 2566, radius: 0.12, mass: 0.09, spectral: nil, planets: [e])
    #expect(Facts.of(e, around: trappist) == [
        "A year there lasts 6.1 days.",
        "It circles 34 times closer to its star than Earth does to the Sun.",
        "It's about the same size as Earth.",
        "Its star warms it to roughly −20 °C.",
        "Water could stay liquid at that distance.",
        "Found in 2017, as it dimmed its star's light.",
    ])
}

@Test func aFastPlanetsYearIsInHoursAndAGuessedPlaceIsSaid() {
    let b = Planet(name: "WASP-12 b", period: 1.0914, axis: 0.0234, radius: 22.0, temp: 2601, year: 2008, method: "Radial Velocity")
    let wasp = Star(name: "WASP-12", distance: 427, ra: 0, dec: 0, teff: 6265, radius: 1.69, mass: 1.3, spectral: nil, planets: [b])
    #expect(Facts.of(b, around: wasp) == [
        "A year there lasts 26 hours.",
        "It circles 43 times closer to its star than Earth does to the Sun.",
        "It's 22 times as wide as Earth.",
        "Its star warms it to roughly 2,330 °C.",
        "Found in 2008, by the wobble it gives its star.",
        "Where it is along its orbit is a guess.",
        "The shape of its orbit is unknown, so it is drawn as a circle.",
    ])
}

@Test func earthIsMeasuredInDaysAndOuterPlanetsInYears() {
    #expect(Facts.of(Star.sun.planets[4], around: Star.sun).first == "A year there lasts 12 Earth years.")
    #expect(Facts.of(Star.sun.planets[2], around: Star.sun) == [
        "A year there lasts 365 days.",
        "This is home.",
        "The Sun warms it to roughly −20 °C.",
        "Water could stay liquid at that distance.",
    ])
}

@Test func searchFindsStarsPlanetsAndMoonsExactNameThenPrefixFirst() {
    let star = { (name: String, planets: [String]) in
        Star(name: name, distance: 1, ra: 0, dec: 0, teff: nil, radius: nil, mass: nil, spectral: nil, planets: planets.map { Planet(name: $0) })
    }
    let g = Galaxy(Catalog(stars: [star("HD 1", ["HD 1 b"]), star("Alpha Cen", []), star("Proxima Cen", ["Proxima Cen b"]), star("Cen X", []), star("Cen", [])]))
    #expect(g.search("cen").map(\.name) == ["Cen", "Cen X", "Alpha Cen", "Proxima Cen", "Proxima Cen b"])
    #expect(g.search("proxima cen b").map(\.object) == [.planet("Proxima Cen b", star: "Proxima Cen")])
    #expect(g.search("  ").isEmpty)
    #expect(g.search("cen", limit: 2).count == 2)
}

@Test func searchFindsTheSolarSystemsOwnPlanetsAndMoonsAndOpensThem() throws {
    let earth = try #require(pvGalaxy.search("earth").first)
    #expect(earth.object == .planet("Earth", star: "Sun"))
    #expect(earth.landing(in: pvGalaxy)?.planetView == "Earth")
    let europa = try #require(pvGalaxy.search("Europa").first)
    #expect(europa.object == .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun"))
    #expect(europa.landing(in: pvGalaxy)?.selectedMoon == 502)
    #expect(pvGalaxy.search("sun").first?.object == .star("Sun"))
}

@Test func aStarWithNoMeasuredDistanceIsFoundAndOpensItsSystem() throws {
    let lost = try #require(galaxy.catalog.stars.first { $0.kind == "star" && galaxy.place(of: $0.id, .real) == nil })
    let found = try #require(galaxy.search(lost.name).first)
    #expect(found.place(in: galaxy) != nil)
    #expect(found.view == .system(name: lost.id, tilt: 0, zoom: 1))
}

@Test func cardsSayWhenTheOrbitsDrawnAreGuesses() {
    func host(_ planets: [Planet]) -> Star {
        Star(name: "K2-133", distance: 75, ra: 0, dec: 0, teff: nil, radius: nil, mass: 0.46, spectral: nil, planets: planets)
    }
    // As K2-133 in planets.csv: period and size measured, eccentricity blank.
    let b = Planet(name: "K2-133 b", period: 3.07, axis: 0.0319, transitTime: 2457821.3)
    let known = Planet(name: "K2-133 c", period: 4.87, axis: 0.0434, ecc: 0, transitTime: 2457823.8)
    let tipped = Planet(name: "K2-133 d", period: 11, ecc: 0.2, transitTime: 2457826.2)

    #expect(Facts.of(b, around: host([b])).last == "The shape of its orbit is unknown, so it is drawn as a circle.")
    #expect(Facts.of(host([b]), year: 2026).last == "Orbit shapes are unknown here, so they are drawn as circles.")
    #expect(Facts.of(host([b, known]), year: 2026).last == "Some orbit shapes are unknown, so those are drawn as circles.")
    #expect(!Facts.of(host([known]), year: 2026).joined().contains("unknown"))
    #expect(Facts.of(tipped, around: host([tipped])).suffix(2) == [
        "Which way its orbit points is a guess.", "The size of its orbit is an estimate."])
    #expect(Facts.of(host([tipped]), year: 2026).last == "Some orbit sizes or directions are estimates.")
}

@Test func aPlaceOnAGivenDateIsOnlyKnownWhenEveryPlanetsIs() {
    func host(_ planets: [Planet]) -> Star {
        Star(name: "Host", distance: 1, ra: 0, dec: 0, teff: nil, radius: nil, mass: 1, spectral: nil, planets: planets)
    }
    let timed = Planet(name: "Host b", period: 10, ecc: 0, transitTime: 2457000)
    let untimed = Planet(name: "Host c", period: 20, ecc: 0)

    #expect(host([timed]).positionsKnown)
    #expect(!host([timed, untimed]).positionsKnown)
    #expect(Facts.of(host([untimed]), year: 2026).last == "Where the planets are on any date is a guess.")
    #expect(Facts.of(host([timed, untimed]), year: 2026).last == "Where some planets are on any date is a guess.")
}

@Test func comparisonsFollowTheHomeWorld() {
    let mars = HomeWorld(name: "Mars", star: "Sun", year: 687, radius: 0.532, axis: 1.524)
    let jupiter = Facts.of(Star.sun.planets[4], around: Star.sun, home: mars)
    #expect(jupiter[0] == "A year there lasts 6.3 Mars years.")
    #expect(jupiter[1] == "It circles 3.4 times as far from the Sun as Mars does.")
    #expect(jupiter[2] == "It's 21 times as wide as Mars.")
}

@Test func backgroundStarsHideAroundAViewedObjectButNotInFreeRoam() {
    let trappist = star("TRAPPIST-1")
    let galaxy = Galaxy(Catalog(stars: [.sun, trappist]))
    var snap = Snapshot(place: .system("TRAPPIST-1", planet: nil, camera: overview(.real)), arrived: 1,
                        jd: 2461389, tilt: 0, zoom: 1)
    #expect(galaxy.shown(.sun, snap))
    snap.background = false
    #expect(!galaxy.shown(.sun, snap))
    #expect(galaxy.shown(trappist, snap))
    var roam = Snapshot(place: .roam(Camera.overview.pose), arrived: 1, jd: 2461389, tilt: 0, zoom: 1)
    roam.background = false
    #expect(galaxy.shown(.sun, roam))
}
