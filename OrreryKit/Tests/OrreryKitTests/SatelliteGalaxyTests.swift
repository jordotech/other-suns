import Foundation
import Testing
@testable import OrreryKit

// #60: M32 and M110 (NGC 205), Andromeda's satellite galaxies, are real objects like Andromeda,
// not only dots in its point cloud. Built from the real CSV rows (`catalog` and `galaxy` are the
// real files, loaded in WebParityTests); sources in docs/non-stellar-objects.md.

private func satellite(_ name: String) -> Star? { catalog.stars.first { $0.name == name } }

@Test func searchFindsEachSatelliteByEachOfItsNames() {
    for query in ["M32", "M 32", "Messier 32", "NGC 221"] {
        #expect(catalog.search(query).first?.name == "M32", "searching \(query) does not find M32 first")
    }
    for query in ["M110", "M 110", "Messier 110", "NGC 205"] {
        #expect(catalog.search(query).first?.name == "M110", "searching \(query) does not find M110 first")
    }
}

@Test func theSatellitesAreGalaxiesWithTheirSourcedDistanceAndMagnitude() {
    // Messier 32: 763 kpc away, apparent magnitude (V) 8.08, at RA 00h 42m 41.8s, Dec +40° 51′ 55″.
    // Messier 110: 825 kpc away, apparent magnitude (V) 8.5, at RA 00h 40m 22.05s, Dec +41° 41′ 07.5″.
    let expected: [(name: String, ra: Double, dec: Double, distance: Double, vmag: Double)] = [
        ("M32", 10.67417, 40.86528, 763_000, 8.08),
        ("M110", 10.09189, 41.68542, 825_000, 8.5),
    ]
    for row in expected {
        let s = satellite(row.name)
        #expect(s?.kind == "galaxy", "\(row.name) is not a galaxy row")
        #expect(s?.constellation == "And")
        #expect(s.map { abs(($0.ra ?? 0) - row.ra) } ?? 1 < 0.0001)
        #expect(s.map { abs(($0.dec ?? 0) - row.dec) } ?? 1 < 0.0001)
        #expect(s?.distance == row.distance, "\(row.name) distance is \(String(describing: s?.distance))")
        #expect(s?.vmag == row.vmag, "\(row.name) vmag is \(String(describing: s?.vmag))")
        #expect(s?.planets.isEmpty == true)
    }
}

/// Circling `name` at true scale, standing off as a flight to a galaxy ends, looking at it from
/// the Sun's side: the view search, Warp and Fly all arrive at.
private func circlingSatellite(_ name: String) -> (Star, Camera)? {
    guard let s = satellite(name), let target = s.place(.real), let dist = Scale.real.arrival(at: s)
    else { return nil }
    let r = (target * target).sum().squareRoot()
    let camera = Camera(yaw: atan2(target.x, target.z), pitch: asin(target.y / r), dist: dist,
                        target: target, scale: .real)
    return (s, camera)
}

@Test func eachSatelliteCanBePickedFromAndromedasViewAndCircledWithItsNameAndHeart() throws {
    let (andromeda, camera) = try #require(circlingSatellite("Andromeda"))
    let here = snap(.locked(andromeda.id, camera))
    for name in ["M32", "M110"] {
        let s = try #require(satellite(name))
        // Picked: a tap on its dot in Andromeda's view flies to it.
        #expect(galaxy.tap(at: screen(s, camera), here, phone) == .fly(name),
                "tapping \(name) from Andromeda's view does not fly to it")
        // Circled: the locked view lays out its name on the sky, with the heart beside it and
        // on its card, and no system to open.
        let (_, own) = try #require(circlingSatellite(name))
        let circled = snap(.locked(name, own))
        #expect(galaxy.focus(circled, phone)?.star.name == name)
        #expect(galaxy.skyHeartAlpha(circled) == 1)
        #expect(galaxy.titleObject(circled, moon: nil) == .star(name))
        #expect(galaxy.openLabel(circled, phone) == nil)
    }
}

@Test func savingAndVisitingEachSatelliteRoundTripsThroughSavedAndRecents() throws {
    for name in ["M32", "M110"] {
        let (s, camera) = try #require(circlingSatellite(name))
        let circled = snap(.locked(name, camera))

        // Saved with the heart, kept under its own name, and read back from the file's JSON.
        let saved = try #require(SavedLocation(circled, created: Date(timeIntervalSince1970: 0)))
        #expect(saved.name == name && saved.object == .star(name) && saved.star == name)
        let reread = try JSONDecoder().decode(SavedLocation.self, from: JSONEncoder().encode(saved))
        #expect(reread == saved)
        var favorites = Favorites(file: nil)
        favorites.toggle(saved)
        #expect(favorites.contains(.star(name)))
        #expect(favorites.found(in: galaxy).map(\.name) == [name])

        // Warp lands circled on it at true scale; Fly heads for the same place and stands off
        // the same way.
        guard case .locked(let id, let landed) = saved.place(in: galaxy) else {
            Issue.record("Warp to \(name) does not land in its locked view"); continue
        }
        #expect(id == name && landed.scale == .real && landed.target == s.place(.real))
        #expect(landed.dist == Scale.real.arrival(at: s))
        let destination = try #require(Destination(saved, in: galaxy))
        #expect(destination.goal == s.place(.real))
        #expect(destination.standoff == Scale.real.arrival(at: s))

        // A visit is kept in recents under its own name and can be warped back to.
        let visit = try #require(SavedLocation(visit: .locked(name, camera), in: galaxy,
                                               created: Date(timeIntervalSince1970: 1)))
        #expect(visit.name == name && visit.object == .star(name))
        var recents = Favorites(file: nil)
        recents.visit(visit)
        #expect(recents.found(in: galaxy).map(\.name) == [name])
        #expect(visit.place(in: galaxy) != nil)
    }
}

@Test func eachSatellitesCardHasFactsAndItsWikipediaLink() throws {
    let expected: [(name: String, size: String, article: String)] = [
        ("M32", "8,000 light years across", "Messier 32"),
        ("M110", "17,000 light years across", "Messier 110"),
    ]
    for row in expected {
        let s = try #require(satellite(row.name))
        let facts = Facts.of(s, year: 2026).joined(separator: " ")
        #expect(facts.contains("light years away"), "\(row.name) card does not say how far it is")
        #expect(facts.contains("dwarf elliptical"), "\(row.name) card does not say what it is")
        #expect(facts.contains("satellite of the Andromeda Galaxy"))
        #expect(facts.contains(row.size), "\(row.name) card does not say how big it is")
        #expect(!facts.lowercased().contains("planets"))
        let query = URLComponents(url: SavedLocation.Object.star(row.name).wikipedia,
                                  resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "search" }?.value
        #expect(query == row.article)
    }
}

@Test func andromedasShapeStillDrawsWithoutTheSatelliteDotsAndAndromedaIsUnchanged() throws {
    let data = try Data(contentsOf: repo.appending(path: "Orrery/andromeda.bin"))
    let sky = Galaxy(catalog, andromeda: data)
    // The file's 60,300 dots less the 300 that drew M32 and the 500 that drew NGC 205 (#60):
    // the satellites are catalog objects now, so the cloud must not draw them a second time.
    #expect(sky.andromeda?.points.count == 59_500)
    let (andromeda, camera) = try #require(circlingSatellite("Andromeda"))
    let here = snap(.locked(andromeda.id, camera))
    #expect(sky.showsAndromedaShape(here))
    var drawn = 0
    sky.forEachAndromedaDot(here, phone) { _, _ in drawn += 1 }
    #expect(drawn > 0)
    // Andromeda itself behaves as before.
    #expect(andromeda.kind == "galaxy" && andromeda.distance == 765_000 && andromeda.vmag == 3.44)
    #expect(Scale.real.arrival(at: andromeda) == 1600)
    #expect(catalog.search("Andromeda").first?.name == "Andromeda")
    #expect(Facts.of(andromeda, year: 2026).joined(separator: " ").contains("illustration"))
    #expect(sky.skyHeartAlpha(here) == 1)
    #expect(sky.titleObject(here, moon: nil) == .star("Andromeda"))
}

private func cloudSky() throws -> Galaxy {
    Galaxy(catalog, andromeda: try Data(contentsOf: repo.appending(path: "Orrery/andromeda.bin")))
}

/// Dots drawn within `reach` points of where `s` itself lands.
private func dots(_ sky: Galaxy, around s: Star, _ camera: Camera, reach: Double) -> Int {
    let at = screen(s, camera)
    var n = 0
    sky.forEachAndromedaDot(snap(.locked(s.id, camera)), phone) { _, p in
        if abs(p.x - at.x) < reach, abs(p.y - at.y) < reach { n += 1 }
    }
    return n
}

@Test func eachSatelliteIsDrawnAsACloudInPlaceOfItsOneDot() throws {
    let sky = try cloudSky()
    let (_, wide) = try #require(circlingSatellite("Andromeda"))
    for name in ["M32", "M110"] {
        let (s, own) = try #require(circlingSatellite(name))
        // Circled: a cloud that fills a good part of the screen, not a speck.
        let circled = snap(.locked(name, own))
        #expect(sky.drawsAsCloud(name, circled))
        #expect(dots(sky, around: s, own, reach: 120) > 200, "\(name) circled has no cloud")
        #expect(dots(sky, around: s, own, reach: 20) < dots(sky, around: s, own, reach: 120) / 2,
                "\(name) circled is still a speck")
        // Seen in Andromeda's view, its dots are there too.
        #expect(sky.drawsAsCloud(name, snap(.locked("Andromeda", wide))))
        #expect(dots(sky, around: s, wide, reach: 25) > 200, "\(name) is missing from Andromeda's view")
    }
    #expect(!sky.drawsAsCloud("Sirius", snap(.locked("Andromeda", wide))))
}
