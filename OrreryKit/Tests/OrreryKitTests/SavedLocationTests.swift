import Foundation
import Testing
@testable import OrreryKit

// Saved locations: the heart keeps the picked star or planet with where the viewer was, and Warp puts them back there.

let monday = Date(timeIntervalSinceReferenceDate: 787_000_000), tuesday = monday + 86400
let lockedOnHost = Camera(yaw: 2.7, pitch: -0.4, dist: 3e-6, target: host.place(.real)!, scale: .real)

func saved(_ place: Place, tilt: Double = 0, zoom: Double = 1, spin: Double = 0,
           planetView: Planet.ID? = nil, selectedMoon: Int? = nil, moon: Moon? = nil,
           on day: Date = monday) -> SavedLocation? {
    SavedLocation(Snapshot(place: place, arrived: 1, jd: 2461389.123, tilt: tilt, zoom: zoom,
                           selectedMoon: selectedMoon, spin: spin, planetView: planetView),
                  moon: moon, created: day)
}

func temporaryFile() -> URL { FileManager.default.temporaryDirectory.appending(path: "saved-\(UUID().uuidString).json") }

@Test func theHeartSavesTheLockedStarWithItsCamera() throws {
    let save = try #require(saved(.locked("Host", lockedOnHost)))
    #expect(save.view == .star(name: "Host", yaw: 2.7, pitch: -0.4, dist: 3e-6))
    #expect(save.scale == .real && save.name == "Host" && save.created == monday)
    #expect(save.object == .star("Host"))
}

@Test func theHeartSavesThePickedPlanetWithTheSystemsTiltAndZoom() throws {
    let save = try #require(saved(.system("Host", planet: "Host b", camera: overview(.compressed)), tilt: 0.8, zoom: 2.5))
    #expect(save.view == .planet(name: "Host b", star: "Host", tilt: 0.8, zoom: 2.5))
    #expect(save.scale == .compressed && save.name == "Host b" && save.object == .planet("Host b", star: "Host"))
}

@Test func inFreeRoamThereIsNothingToSave() {
    #expect(saved(.roam(overview(.real).pose)) == nil)
}

@Test func aSaveComesBackTheSameFromItsFile() throws {
    for save in [saved(.locked("Host", lockedOnHost)), saved(.system("Host", planet: "Host b", camera: overview(.compressed)), tilt: -1.1, zoom: 0.31)] {
        let back = try JSONDecoder().decode(SavedLocation.self, from: JSONEncoder().encode(try #require(save)))
        #expect(back == save)
    }
}

// The heart sits left of the name it acts on (#55): the panel title's object is tested at the foot of
// this file; the circled star's sky heart shows only close to it, below.

// The sky heart is for the star you are close to: it shows only where a tap on the star opens it, and fades as you back away.

func lockedOnHost(_ scale: Scale, arrivals: Double) -> Snapshot {
    var camera = circling(scale)
    camera.dist = scale.arrival(at: host)! * arrivals
    return snap(.locked("Host", camera))
}

@Test(arguments: scales) func fromFarAwayTheLockedStarHasNoHeart(_ scale: Scale) {
    var away = circling(scale)
    away.dist = 70
    #expect(small.skyHeartAlpha(snap(.locked("Host", away))) == 0)
}

@Test(arguments: scales) func onArrivalTheHeartShowsInFull(_ scale: Scale) {
    #expect(small.skyHeartAlpha(lockedOnHost(scale, arrivals: 1)) == 1)
}

@Test(arguments: scales) func backingAwayTheHeartFadesOutAndIsGoneBeforeATapStopsOpeningTheStar(_ scale: Scale) {
    let steps = stride(from: 1.0, through: 4, by: 0.125).map { lockedOnHost(scale, arrivals: $0) }
    let alphas = steps.map(small.skyHeartAlpha)
    #expect(zip(alphas, alphas.dropFirst()).allSatisfy { $0 >= $1 }, "\(alphas)")
    #expect(alphas.contains { $0 > 0 && $0 < 1 }, "\(alphas)") // a fade, not a pop
    #expect(alphas.last == 0)
    for (s, alpha) in zip(steps, alphas) where alpha > 0 {
        guard case .locked(_, let camera) = s.place else { continue }
        #expect(small.tap(at: screen(host, camera), s, phone) == .open("Host", planet: nil), "\(camera.dist)")
    }
}

@Test func aStarWithNothingToFitKeepsItsHeartFromAnyDistanceAtTrueScale() {
    for dist in [70.0, 2000] {
        #expect(small.skyHeartAlpha(snap(.locked("Far", Camera(yaw: 0.6, pitch: 0.35, dist: dist, target: far.place(.real)!, scale: .real)))) == 1)
    }
}

@Test(arguments: scales) func inASystemThereIsNoSkyHeartThePanelTitleHasIt(_ scale: Scale) {
    #expect(small.skyHeartAlpha(snap(.system("Host", planet: "Host b", camera: overview(scale)))) == 0)
    #expect(small.skyHeartAlpha(snap(.system("Host", planet: nil, camera: overview(scale)))) == 0)
}

// Resolving: a saved view becomes a place in today's catalog again, or nothing if the catalog has lost it.

@Test(arguments: scales) func aSavedStarResolvesToTheLockedViewItWasSavedFrom(_ scale: Scale) throws {
    let camera = Camera(yaw: -5.2, pitch: 1.1, dist: 0.4, target: try #require(galaxy.place(of: "TRAPPIST-1", scale)), scale: scale)
    #expect(try #require(saved(.locked("TRAPPIST-1", camera))).place(in: galaxy) == .locked("TRAPPIST-1", camera))
}

@Test(arguments: scales) func aSavedPlanetResolvesToItsSystemWithThePlanetPicked(_ scale: Scale) throws {
    let save = try #require(saved(.system("TRAPPIST-1", planet: "TRAPPIST-1 e", camera: overview(scale)), tilt: 0.5, zoom: 3))
    guard case .system("TRAPPIST-1", planet: "TRAPPIST-1 e", let camera)? = save.place(in: galaxy) else {
        Issue.record("\(String(describing: save.place(in: galaxy)))")
        return
    }
    // Back from the system lands on its star at the saved scale.
    #expect(camera.scale == scale && camera.target == galaxy.place(of: "TRAPPIST-1", scale))
}

@Test func aSavedObjectANewerCatalogLacksResolvesToNothing() throws {
    let star = try #require(saved(.locked("Host", lockedOnHost))), planet = try #require(saved(.system("Host", planet: "Host b", camera: overview(.real))))
    #expect(star.place(in: small) != nil && planet.place(in: small) != nil)
    let renamed = Galaxy(Catalog(stars: [.sun, Star(name: "Host", distance: 100, ra: 90, dec: 0, teff: 5000, radius: 1, mass: 1,
                                                    spectral: nil, planets: [Planet(name: "Host c", period: 365, axis: 1)])]))
    #expect(star.place(in: renamed) != nil && planet.place(in: renamed) == nil)
    #expect(star.place(in: pair) == nil && planet.place(in: pair) == nil)
}

// The store: one save per object, newest first, kept in a file on the device.

@Test func savesComeBackNewestFirstAfterARelaunch() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    #expect(store.all.isEmpty)
    let older = try #require(saved(.locked("Host", lockedOnHost))), newer = try #require(saved(.system("Host", planet: "Host b", camera: overview(.real)), on: tuesday))
    store.toggle(older)
    store.toggle(newer)
    #expect(store.all == [newer, older])
    #expect(Favorites(file: file).all == [newer, older])
}

@Test func aFileOutOfOrderIsReadNewestFirst() throws {
    let file = temporaryFile()
    let older = try #require(saved(.locked("Host", lockedOnHost))), newer = try #require(saved(.locked("Far", overview(.real)), on: tuesday))
    try JSONEncoder().encode([older, newer]).write(to: file)
    #expect(Favorites(file: file).all == [newer, older])
}

@Test func theHeartAgainForgetsTheObjectWhereverTheViewerIsNow() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    store.toggle(try #require(saved(.locked("Host", lockedOnHost))))
    #expect(store.contains(.star("Host")) && !store.contains(.star("Far")))
    var elsewhere = lockedOnHost
    elsewhere.yaw += 1
    elsewhere.dist *= 40
    store.toggle(try #require(saved(.locked("Host", elsewhere), on: tuesday)))
    #expect(store.all.isEmpty && Favorites(file: file).all.isEmpty)
}

@Test func removeForgetsJustThatObject() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    let star = try #require(saved(.locked("Host", lockedOnHost))), planet = try #require(saved(.system("Host", planet: "Host b", camera: overview(.real))))
    store.toggle(star)
    store.toggle(planet)
    store.remove(.star("Host"))
    #expect(store.all == [planet] && Favorites(file: file).all == [planet])
}

@Test func aMissingOrUnreadableFileStartsEmptyAndTheNextSaveReplacesIt() throws {
    #expect(Favorites(file: temporaryFile()).all.isEmpty)
    let file = temporaryFile()
    try Data("{\"not\": \"saved locations\"".utf8).write(to: file)
    var store = Favorites(file: file)
    #expect(store.all.isEmpty)
    let save = try #require(saved(.locked("Host", lockedOnHost)))
    store.toggle(save)
    #expect(Favorites(file: file).all == [save])
}

@Test func theFileGoesInAFolderThatDoesNotExistYet() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "saved-\(UUID().uuidString)/Application Support/saved.json")
    var store = Favorites(file: file)
    let save = try #require(saved(.locked("Host", lockedOnHost)))
    store.toggle(save)
    #expect(Favorites(file: file).all == [save])
}

@Test func withNoFileSavesLiveInMemoryOnly() throws {
    var store = Favorites(file: nil)
    store.toggle(try #require(saved(.locked("Host", lockedOnHost))))
    #expect(store.contains(.star("Host")))
}

@Test func theListSkipsWhatTheCatalogLacksButTheFileKeepsIt() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    let gone = try #require(saved(.locked("Host", lockedOnHost))), here = try #require(saved(.locked("Sun", overview(.real)), on: tuesday))
    store.toggle(gone)
    store.toggle(here)
    #expect(store.found(in: pair) == [here])
    #expect(Favorites(file: file).all == [here, gone])
}

// Moons (#52): with a moon picked in a planet view the heart keeps that moon, not its planet, and going back to it
// reopens the planet view with the moon picked. A saved planet of the Sun opens its planet view too.

let moonGalaxy = Galaxy(Catalog(stars: [.sun, host]), moons: moons)
let europa = moons.first { $0.code == 502 }!

func savedEuropa(on day: Date = monday) -> SavedLocation? {
    saved(.system("Sun", planet: "Jupiter", camera: overview(.real)), tilt: 0.8, zoom: 2.5, spin: 1.2,
          planetView: "Jupiter", selectedMoon: 502, moon: europa, on: day)
}

@Test func theHeartSavesThePickedMoonNotItsPlanet() throws {
    let save = try #require(savedEuropa())
    #expect(save.view == .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun", tilt: 0.8, zoom: 2.5))
    #expect(save.name == "Europa, moon of Jupiter")
    #expect(save.object == .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun"))
    #expect(save.star == "Sun" && save.spin == 1.2)
    // With no moon picked in the same planet view, the heart keeps the planet, spin and all.
    let planet = try #require(saved(.system("Sun", planet: "Jupiter", camera: overview(.real)),
                                    tilt: 0.8, zoom: 2.5, spin: 1.2, planetView: "Jupiter"))
    #expect(planet.view == .planet(name: "Jupiter", star: "Sun", tilt: 0.8, zoom: 2.5))
    #expect(planet.name == "Jupiter" && planet.spin == 1.2)
}

@Test func thePanelTitleNamesThePickedMoonAndWithoutOneThePlanet() throws {
    let place = Place.system("Sun", planet: "Jupiter", camera: overview(.real))
    let withMoon = Snapshot(place: place, arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1,
                            selectedMoon: 502, planetView: "Jupiter")
    #expect(moonGalaxy.titleObject(withMoon, moon: europa)
            == .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun"))
    // No moon picked: the title, and its heart, are the centred planet's.
    let noMoon = Snapshot(place: place, arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1, planetView: "Jupiter")
    #expect(moonGalaxy.titleObject(noMoon, moon: nil) == .planet("Jupiter", star: "Sun"))
}

@Test func aSavedMoonRoundTripsThroughItsFileAndLandsInThePlanetViewWithTheMoonPicked() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    let save = try #require(savedEuropa())
    store.toggle(save)
    let back = try #require(Favorites(file: file).all.first)
    #expect(back == save)
    let landing = try #require(back.landing(in: moonGalaxy))
    guard case .system("Sun", planet: "Jupiter", _) = landing.place else {
        Issue.record("\(landing.place)")
        return
    }
    #expect(landing.planetView == "Jupiter" && landing.selectedMoon == 502)
    #expect(landing.tilt == 0.8 && landing.spin == 1.2 && landing.zoom == 2.5)
}

@Test func aSavedPlanetOfTheSunLandsInItsPlanetViewAndAnExoplanetInItsSystem() throws {
    let jupiter = try #require(saved(.system("Sun", planet: "Jupiter", camera: overview(.real)),
                                     tilt: 0.8, zoom: 2.5, spin: 1.2))
    let landing = try #require(jupiter.landing(in: moonGalaxy))
    #expect(landing.planetView == "Jupiter" && landing.selectedMoon == nil)
    #expect(landing.tilt == 0.8 && landing.spin == 1.2 && landing.zoom == 2.5)
    let hostB = try #require(saved(.system("Host", planet: "Host b", camera: overview(.real))))
    let plain = try #require(hostB.landing(in: moonGalaxy))
    guard case .system("Host", planet: "Host b", _) = plain.place else {
        Issue.record("\(plain.place)")
        return
    }
    #expect(plain.planetView == nil && plain.selectedMoon == nil)
}

@Test func aFileWrittenByTheCurrentVersionStillLoadsWithBothEntries() throws {
    // Written by the app before #52 (one planet, one star): no moon case, no spin.
    let file = temporaryFile()
    try Data(#"[{"created":787086400,"name":"Jupiter","scale":"real","view":{"planet":{"name":"Jupiter","star":"Sun","tilt":0.8,"zoom":2.5}}},{"created":787000000,"name":"Sun","scale":"real","view":{"star":{"dist":70,"name":"Sun","pitch":0.35,"yaw":0.6}}}]"#.utf8)
        .write(to: file)
    let store = Favorites(file: file)
    #expect(store.all.count == 2)
    #expect(store.all.first?.view == .planet(name: "Jupiter", star: "Sun", tilt: 0.8, zoom: 2.5))
    #expect(store.all.last?.view == .star(name: "Sun", yaw: 0.6, pitch: 0.35, dist: 70))
    #expect(store.all.allSatisfy { $0.spin == nil })
    #expect(store.found(in: moonGalaxy).count == 2)
    // And saving a moon into that file keeps the old entries readable.
    var grown = store
    grown.toggle(try #require(savedEuropa(on: tuesday)))
    #expect(Favorites(file: file).all.count == 3)
}

@Test func savingAMoonAndSavingItsPlanetAreSeparateEntries() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    let moon = try #require(savedEuropa())
    let planet = try #require(saved(.system("Sun", planet: "Jupiter", camera: overview(.real)),
                                    tilt: 0.8, zoom: 2.5, spin: 1.2, planetView: "Jupiter", on: tuesday))
    store.toggle(moon)
    store.toggle(planet)
    #expect(store.all == [planet, moon])
    #expect(store.contains(moon.object) && store.contains(planet.object))
    // The heart again on the moon forgets just the moon.
    store.toggle(moon)
    #expect(store.all == [planet] && Favorites(file: file).all == [planet])
}

@Test func aMoonMissingFromTheDataIsLeftOutOfTheListButKeptInTheFile() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    let moon = try #require(savedEuropa())
    store.toggle(moon)
    let withoutMoons = Galaxy(Catalog(stars: [.sun]))
    #expect(store.found(in: withoutMoons).isEmpty)
    #expect(moon.place(in: withoutMoons) == nil && moon.landing(in: withoutMoons) == nil)
    #expect(Favorites(file: file).all == [moon])
    #expect(store.found(in: moonGalaxy) == [moon])
}

// #55: the heart sits left of the panel title and acts on whatever the title names. A star as the title
// (its system, no planet picked) can be saved there, and going to that save comes back to its system.

@Test func theHeartSavesTheStarWhoseSystemIsOpenWithNoPlanetPicked() throws {
    let save = try #require(saved(.system("Host", planet: nil, camera: overview(.compressed)),
                                  tilt: 0.8, zoom: 2.5, spin: 1.2))
    #expect(save.view == .system(name: "Host", tilt: 0.8, zoom: 2.5))
    #expect(save.scale == .compressed && save.name == "Host" && save.spin == 1.2)
    #expect(save.object == .star("Host") && save.star == "Host")
    let landing = try #require(save.landing(in: small))
    guard case .system("Host", planet: nil, let camera) = landing.place else {
        Issue.record("\(landing.place)")
        return
    }
    #expect(camera.scale == .compressed && camera.target == small.place(of: "Host", .compressed))
    #expect(landing.planetView == nil && landing.selectedMoon == nil)
    #expect(landing.tilt == 0.8 && landing.spin == 1.2 && landing.zoom == 2.5)
}

@Test func aStarSavedFromItsSystemComesBackFromItsFileAndIsTheSameSaveAsTheLockedStar() throws {
    let file = temporaryFile()
    var store = Favorites(file: file)
    let save = try #require(saved(.system("Host", planet: nil, camera: overview(.real)), tilt: -0.4, zoom: 0.5))
    store.toggle(save)
    #expect(store.contains(.star("Host")))
    #expect(Favorites(file: file).all == [save])
    #expect(store.found(in: small) == [save])
    // The locked view's heart for the same star is the same save: tapping it there forgets it.
    store.toggle(try #require(saved(.locked("Host", lockedOnHost), on: tuesday)))
    #expect(store.all.isEmpty && Favorites(file: file).all.isEmpty)
}

@Test func aStarWithNoPlaceInTheGalaxySavedFromItsSystemStillComesBack() throws {
    // Search opens such a star's system straight away; its save must still show in the list and land there.
    let nowhere = Star(name: "Nowhere", distance: nil, ra: nil, dec: nil, teff: 5000, radius: 1, mass: 1,
                       spectral: nil, planets: [Planet(name: "Nowhere b", period: 365, axis: 1)])
    let g = Galaxy(Catalog(stars: [.sun, nowhere]))
    let save = try #require(saved(.system("Nowhere", planet: nil, camera: overview(.real))))
    #expect(save.place(in: g) != nil)
    var store = Favorites(file: nil)
    store.toggle(save)
    #expect(store.found(in: g) == [save])
    let landing = try #require(save.landing(in: g))
    guard case .system("Nowhere", planet: nil, _) = landing.place else {
        Issue.record("\(landing.place)")
        return
    }
}

@Test func thePanelTitlesHeartActsOnWhatTheTitleNames() throws {
    // A moon picked in its planet's view.
    let moonSnap = Snapshot(place: .system("Sun", planet: "Jupiter", camera: overview(.real)),
                            arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1,
                            selectedMoon: 502, planetView: "Jupiter")
    #expect(moonGalaxy.titleObject(moonSnap, moon: europa)
            == .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun"))
    #expect(moonGalaxy.titleObject(moonSnap, moon: europa) == savedEuropa()?.object)
    // The planet itself, in its view with no moon picked and picked in the plain system alike.
    let planetViewSnap = Snapshot(place: .system("Sun", planet: "Jupiter", camera: overview(.real)),
                                  arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1, planetView: "Jupiter")
    #expect(moonGalaxy.titleObject(planetViewSnap, moon: nil) == .planet("Jupiter", star: "Sun"))
    let planetSnap = snap(.system("Host", planet: "Host b", camera: overview(.real)))
    #expect(small.titleObject(planetSnap, moon: nil) == .planet("Host b", star: "Host"))
    #expect(small.titleObject(planetSnap, moon: nil)
            == saved(.system("Host", planet: "Host b", camera: overview(.real)))?.object)
    // The star, with no planet picked.
    let starSnap = snap(.system("Host", planet: nil, camera: overview(.real)))
    #expect(small.titleObject(starSnap, moon: nil) == .star("Host"))
    #expect(small.titleObject(starSnap, moon: nil)
            == saved(.system("Host", planet: nil, camera: overview(.real)))?.object)
    // A non-star circled in the locked view: its panel title is the cluster, saved as that object.
    let cluster = Star(name: "NGC 2808", distance: 8928.57, ra: 138.01292, dec: -64.8635, teff: nil,
                       radius: nil, mass: nil, spectral: "~", vmag: 6.2, constellation: "Car",
                       kind: "globular cluster", planets: [])
    let clusterGalaxy = Galaxy(Catalog(stars: [.sun, cluster]))
    let clusterCamera = Camera(yaw: 0.6, pitch: 0.35, dist: 8, target: cluster.place(.compressed)!,
                               scale: .compressed)
    let clusterSnap = snap(.locked("NGC 2808", clusterCamera))
    #expect(clusterGalaxy.titleObject(clusterSnap, moon: nil) == .star("NGC 2808"))
    #expect(clusterGalaxy.titleObject(clusterSnap, moon: nil)
            == saved(.locked("NGC 2808", clusterCamera))?.object)
    // No panel, no title heart: a circled star (its heart is on the sky, by its name) and free roam.
    #expect(small.titleObject(snap(.locked("Host", circling(.real))), moon: nil) == nil)
    #expect(small.titleObject(snap(.roam(overview(.real).pose)), moon: nil) == nil)
    // A moon code with no moon handed in, or the wrong one, is not the title's object:
    // the title falls back to the planet rather than saving the wrong thing.
    #expect(moonGalaxy.titleObject(moonSnap, moon: nil) == .planet("Jupiter", star: "Sun"))
}

@Test func theSkyHeartShowsOnlyBesideACircledStarYouAreCloseTo() {
    #expect(small.skyHeartAlpha(lockedOnHost(.real, arrivals: 1)) == 1)
    var away = circling(.real)
    away.dist = 70
    #expect(small.skyHeartAlpha(snap(.locked("Host", away))) == 0)
    // In a system the heart is in the panel, by the title; on the sky there is none.
    #expect(small.skyHeartAlpha(snap(.system("Host", planet: nil, camera: overview(.real)))) == 0)
    #expect(small.skyHeartAlpha(snap(.system("Host", planet: "Host b", camera: overview(.real)))) == 0)
    #expect(small.skyHeartAlpha(snap(.roam(overview(.real).pose))) == 0)
    // Circling a non-star, the heart is in its panel, not on the sky by its name.
    let cluster = Star(name: "NGC 2808", distance: 8928.57, ra: 138.01292, dec: -64.8635, teff: nil,
                       radius: nil, mass: nil, spectral: "~", vmag: 6.2, constellation: "Car",
                       kind: "globular cluster", planets: [])
    let clusterGalaxy = Galaxy(Catalog(stars: [.sun, cluster]))
    let clusterCamera = Camera(yaw: 0.6, pitch: 0.35, dist: 8, target: cluster.place(.compressed)!,
                               scale: .compressed)
    #expect(clusterGalaxy.skyHeartAlpha(snap(.locked("NGC 2808", clusterCamera))) == 0)
}

// A galaxy is the one non-star with a sky heart: it is a place you arrive at and look at, like a star.
@Test func arrivingAtAGalaxyShowsItsSkyHeartAndItFadesAsYouBackAway() {
    let galaxy = Star(name: "Andromeda", distance: 765_000, ra: 10.6847, dec: 41.269, teff: nil, radius: nil,
                      mass: nil, spectral: "~", vmag: 3.4, constellation: "And", kind: "galaxy", planets: [])
    let sky = Galaxy(Catalog(stars: [.sun, galaxy]))
    func alpha(arrivals: Double) -> Double {
        let camera = Camera(yaw: 0.6, pitch: 0.35, dist: Scale.real.arrival(at: galaxy)! * arrivals,
                            target: galaxy.place(.real)!, scale: .real)
        return sky.skyHeartAlpha(snap(.locked("Andromeda", camera)))
    }
    #expect(alpha(arrivals: 1) == 1)
    #expect(alpha(arrivals: 3) == 0)
}

// A galaxy has a shape only at true scale; compressed, it is one dot. So a view saved compressed lands at true scale,
// standing where its whole disc shows.
@Test func aGalaxySavedAtCompressedScaleLandsAtTrueScale() {
    let galaxy = Star(name: "Andromeda", distance: 765_000, ra: 10.6847, dec: 41.269, teff: nil, radius: nil,
                      mass: nil, spectral: "~", vmag: 3.4, constellation: "And", kind: "galaxy", planets: [])
    let sky = Galaxy(Catalog(stars: [.sun, galaxy]))
    let saved = SavedLocation(view: .star(name: "Andromeda", yaw: 1, pitch: 0.2, dist: 8), scale: .compressed,
                              name: "Andromeda", created: Date(timeIntervalSince1970: 0))
    guard case .locked(_, let camera) = saved.place(in: sky) else { Issue.record("not locked"); return }
    #expect(camera.scale == .real)
    #expect(camera.dist == Andromeda.standoff)
    #expect(camera.target == sky.place(of: "Andromeda", .real))
}

@Test func everyTitledObjectHasAWikipediaSearchThatNamesIt() {
    func query(_ object: SavedLocation.Object) -> String? {
        URLComponents(url: object.wikipedia, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "search" }?.value
    }
    #expect(query(.star("55 Cnc")) == "55 Cnc")
    #expect(query(.star("Andromeda")) == "Andromeda Galaxy") // "Andromeda" alone is the myth
    #expect(query(.planet("Mercury", star: "Sun")) == "Mercury (planet)")
    #expect(query(.planet("TRAPPIST-1e", star: "TRAPPIST-1")) == "TRAPPIST-1e")
    #expect(query(.moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun")) == "Europa (moon)")
    #expect(query(.moon(name: "Moon", code: 301, planet: "Earth", star: "Sun")) == "Moon")
    #expect(SavedLocation.Object.star("BD+20 2457").wikipedia.absoluteString.contains("BD%2B20"))
}

@Test func aPlanetFromSearchLandsCloseUpAndAMoonFromSearchWithTheMoonInSight() throws {
    let zoom = { (object: SavedLocation.Object) in try #require(moonGalaxy.arriving(at: object)?.landing(in: moonGalaxy)).zoom }
    #expect(try zoom(.planet("Earth", star: "Sun")) == openingZoom(of: "Earth"))
    #expect(try zoom(.moon(name: "Io", code: 501, planet: "Jupiter", star: "Sun")) == 1)
    // An exoplanet lands in its system, which must not open zoomed in.
    #expect(try zoom(.planet("Host b", star: "Host")) == 1)
}

@Test func aPlanetInTheRecentsListLandsCloseUp() throws {
    let recent = { (star: String, planet: String) in
        try #require(SavedLocation(visit: .system(star, planet: planet, camera: overview(.real)), in: moonGalaxy, created: monday)?
            .landing(in: moonGalaxy)).zoom
    }
    #expect(try recent("Sun", "Saturn") == openingZoom(of: "Saturn"))
    #expect(try recent("Host", "Host b") == 1)
}

@Test func aPlanetSavedBeforeCloseUpsKeepsItsZoom() throws {
    let save = SavedLocation(view: .planet(name: "Jupiter", star: "Sun", tilt: 0.8, zoom: 1), scale: .real, name: "Jupiter", created: monday, spin: 0.2)
    let landing = try #require(save.landing(in: moonGalaxy))
    #expect(landing.zoom == 1 && landing.tilt == 0.8 && landing.spin == 0.2)
}

@Test func aSavedPlanetWithNoMoonsNeverOpensSmallInAnEmptySky() throws {
    // Saved from the system, or before Mercury had a view of its own.
    let save = SavedLocation(view: .planet(name: "Mercury", star: "Sun", tilt: 0, zoom: 1), scale: .real, name: "Mercury", created: monday)
    #expect(try #require(save.landing(in: moonGalaxy)).zoom == openingZoom(of: "Mercury"))
    let near = SavedLocation(view: .planet(name: "Mercury", star: "Sun", tilt: 0, zoom: 15), scale: .real, name: "Mercury", created: monday)
    #expect(try #require(near.landing(in: moonGalaxy)).zoom == 15)
}

@Test func aPlanetSavedOnItsDaySideIsSavedToOpenThere() throws {
    // The day side is elsewhere by the time the viewer comes back, so its angles are not kept.
    var snap = Snapshot(place: .system("Sun", planet: "Earth", camera: overview(.real)), arrived: 1, jd: 2461389,
                        tilt: 1.27, zoom: 5, spin: 2, planetView: "Earth", roll: 0.1)
    #expect(SavedLocation(snap, created: monday)?.spin == 2)
    snap.onDaySide = true
    let save = try #require(SavedLocation(snap, created: monday)), landing = try #require(save.landing(in: moonGalaxy))
    #expect(save.view == .planet(name: "Earth", star: "Sun", tilt: 0, zoom: 5) && save.spin == nil && save.roll == nil)
    #expect(landing.showsDaySide && landing.zoom == 5)
}
