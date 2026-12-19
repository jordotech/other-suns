import Foundation
import Testing
@testable import OrreryKit

// Saved locations: the heart keeps the picked star or planet with where the viewer was, and Fly to puts them back there.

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

@Test func withNothingPickedThereIsNothingToSave() {
    #expect(saved(.roam(overview(.real).pose)) == nil)
    #expect(saved(.system("Host", planet: nil, camera: overview(.real))) == nil)
}

@Test func aSaveComesBackTheSameFromItsFile() throws {
    for save in [saved(.locked("Host", lockedOnHost)), saved(.system("Host", planet: "Host b", camera: overview(.compressed)), tilt: -1.1, zoom: 0.31)] {
        let back = try JSONDecoder().decode(SavedLocation.self, from: JSONEncoder().encode(try #require(save)))
        #expect(back == save)
    }
}

// The heart sits beside what is picked: the star the locked view circles, or the planet picked in a system.

@Test(arguments: scales) func theLockedViewsStarIsPickedWhereItIsDrawn(_ scale: Scale) throws {
    let pick = try #require(small.selection(snap(.locked("Host", circling(scale))), phone))
    #expect(pick.object == .star("Host") && gap(pick.at, screen(host, circling(scale))) < 1e-9)
}

@Test func aPickedPlanetIsPickedWhereItsDotIs() throws {
    let s = snap(.system("Host", planet: "Host b", camera: overview(.real)))
    let pick = try #require(small.selection(s, phone)), dot = try #require(small.system(s, phone)?.marks.first)
    #expect(pick.object == .planet("Host b", star: "Host") && pick.at == dot.at)
}

@Test func nothingIsPickedInFreeRoamOrInASystemWithNoPlanetPicked() {
    #expect(small.selection(snap(.roam(overview(.real).pose)), phone) == nil)
    #expect(small.selection(snap(.system("Host", planet: nil, camera: overview(.real))), phone) == nil)
}

// The heart is for the star you are close to: it shows only where a tap on the star opens it, and fades as you back away.

func lockedOnHost(_ scale: Scale, arrivals: Double) -> Snapshot {
    var camera = circling(scale)
    camera.dist = scale.arrival(at: host)! * arrivals
    return snap(.locked("Host", camera))
}

@Test(arguments: scales) func fromFarAwayTheLockedStarHasNoHeart(_ scale: Scale) {
    var away = circling(scale)
    away.dist = 70
    #expect(small.heartAlpha(snap(.locked("Host", away))) == 0)
}

@Test(arguments: scales) func onArrivalTheHeartShowsInFull(_ scale: Scale) {
    #expect(small.heartAlpha(lockedOnHost(scale, arrivals: 1)) == 1)
}

@Test(arguments: scales) func backingAwayTheHeartFadesOutAndIsGoneBeforeATapStopsOpeningTheStar(_ scale: Scale) {
    let steps = stride(from: 1.0, through: 4, by: 0.125).map { lockedOnHost(scale, arrivals: $0) }
    let alphas = steps.map(small.heartAlpha)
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
        #expect(small.heartAlpha(snap(.locked("Far", Camera(yaw: 0.6, pitch: 0.35, dist: dist, target: far.place(.real)!, scale: .real)))) == 1)
    }
}

@Test(arguments: scales) func aPickedPlanetInASystemAlwaysHasItsHeart(_ scale: Scale) {
    #expect(small.heartAlpha(snap(.system("Host", planet: "Host b", camera: overview(scale)))) == 1)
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
// reopens the planet view with the moon picked. A saved planet with moons opens its planet view too.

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

@Test func theHeartSitsBesideThePickedMoonAndShowsItsSavedState() throws {
    let place = Place.system("Sun", planet: "Jupiter", camera: overview(.real))
    let withMoon = Snapshot(place: place, arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1,
                            selectedMoon: 502, planetView: "Jupiter")
    let pick = try #require(moonGalaxy.selection(withMoon, phone))
    let mark = try #require(moonGalaxy.planetView(withMoon, phone)?.marks.first { $0.moon.code == 502 })
    #expect(pick.object == .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun") && pick.at == mark.at)
    // No moon picked: the heart is beside the centred planet, for the planet.
    let noMoon = Snapshot(place: place, arrived: 1, jd: 2461389.123, tilt: 0, zoom: 1, planetView: "Jupiter")
    let planetPick = try #require(moonGalaxy.selection(noMoon, phone))
    #expect(planetPick.object == .planet("Jupiter", star: "Sun") && planetPick.at == phone.systemCenter)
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

@Test func aSavedPlanetWithMoonsLandsInItsPlanetViewAndOneWithoutInItsSystem() throws {
    let jupiter = try #require(saved(.system("Sun", planet: "Jupiter", camera: overview(.real)),
                                     tilt: 0.8, zoom: 2.5, spin: 1.2))
    let landing = try #require(jupiter.landing(in: moonGalaxy))
    #expect(landing.planetView == "Jupiter" && landing.selectedMoon == nil)
    #expect(landing.tilt == 0.8 && landing.spin == 1.2 && landing.zoom == 2.5)
    let mercury = try #require(saved(.system("Sun", planet: "Mercury", camera: overview(.real))))
    let plain = try #require(mercury.landing(in: moonGalaxy))
    guard case .system("Sun", planet: "Mercury", _) = plain.place else {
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
