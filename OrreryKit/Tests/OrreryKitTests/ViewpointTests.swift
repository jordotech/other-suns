import Foundation
import Testing
@testable import OrreryKit

private let world = Galaxy(Catalog(stars: [.sun, host, far]), moons: moons)
private let paused = Clock(jd: 2461265.24, since: 0, playing: false, speed: 2)

@Test func aViewpointSentAsJSONPutsAFriendBehindTheSameEyeAtTheSameTime() throws {
    let eye = world.anchored(Pose(position: host.place(.real)! + [1e-7, 2e-7, -3e-7], yaw: 1.1, pitch: -0.4, roll: 0.2))
    let sent = try #require(world.viewpoint(eye, paused, at: 50))
    #expect(sent.anchor == .init(star: "Host"))
    let got = try #require(Viewpoint(json: sent.json))
    #expect(got == sent && got.json == sent.json)
    let pose = try #require(world.pose(got))
    #expect(length(pose.off(to: eye.position)) < 1e-16)
    #expect(length(pose.offset - eye.offset) < 1e-21) // under a millimetre
    #expect(pose.yaw == eye.yaw && pose.pitch == eye.pitch && pose.roll == eye.roll)
    let clock = got.clock(at: 900)
    #expect(clock.jd(at: 950) == 2461265.24 && !clock.playing && abs(clock.speed - 2) < 1e-12)
}

@Test func aRunningClockIsWrittenAtTheMomentAndRunsOn() throws {
    let running = Clock(jd: 2461265, since: 100, speed: 0) // a day a second
    let view = try #require(world.viewpoint(Camera.overview.pose, running, at: 103))
    #expect(view.jd == 2461268 && view.playing && view.daysPerSecond == 1)
    #expect(view.clock(at: 500).jd(at: 502) == 2461270)
}

@Test func theFormatStaysReadable() throws {
    // A viewpoint sent today must open in every later version: change this text only along with `version`.
    let text = #"{"anchor":{"moon":301,"planet":"Earth","star":"Sun"},"daysPerSecond":0.25,"jd":2461265.24,"offsetKm":[1738,0,0],"pitch":0.5,"playing":true,"roll":0,"version":1,"yaw":-1}"#
    let view = try #require(Viewpoint(json: text))
    #expect(view.json == text)
    // Beside the Moon, where the Moon is at that date.
    let pose = try #require(world.pose(view))
    let moon = try #require(world.offsetKm(of: .moon(name: "Moon", code: 301, planet: "Earth", star: "Sun"), at: dynamicalDate(view.jd)))
    #expect(abs(length(pose.offset / Scale.km - moon) - 1738) < 1e-3)
    // Written down again from the Moon, it is the same viewpoint.
    let again = try #require(world.viewpoint(pose, view.clock(at: 0), from: view.anchor, at: 0))
    #expect(length(again.offsetKm - view.offsetKm) < 1e-3)
}

@Test(arguments: [
    "", "[]", #"{"version":1}"#,
    #"{"anchor":{"star":"Sun"},"daysPerSecond":1,"jd":2461265,"offsetKm":[1,0,0],"pitch":0,"playing":true,"roll":0,"version":2,"yaw":0}"#, // newer
    #"{"anchor":{"star":"Sun"},"daysPerSecond":0,"jd":2461265,"offsetKm":[1,0,0],"pitch":0,"playing":true,"roll":0,"version":1,"yaw":0}"#,
    #"{"anchor":{"star":"Sun"},"daysPerSecond":1e9,"jd":2461265,"offsetKm":[1,0,0],"pitch":0,"playing":true,"roll":0,"version":1,"yaw":0}"#,
    #"{"anchor":{"star":"Sun"},"daysPerSecond":1,"jd":1e300,"offsetKm":[1,0,0],"pitch":0,"playing":true,"roll":0,"version":1,"yaw":0}"#,
]) func whatIsNoSoundViewpointIsRefused(_ text: String) { #expect(Viewpoint(json: text) == nil) }

@Test(arguments: [#"{"star":"Nowhere"}"#, #"{"star":"Sun","planet":"Vulcan"}"#, #"{"star":"Sun","moon":301}"#, #"{"star":"Sun","planet":"Mars","moon":301}"#])
func aViewpointFromAnObjectNotInTheCatalogOpensNowhere(_ anchor: String) throws {
    let view = try #require(Viewpoint(json: #"{"anchor":\#(anchor),"daysPerSecond":1,"jd":2461265,"offsetKm":[1,0,0],"pitch":0,"playing":true,"roll":0,"version":1,"yaw":0}"#))
    #expect(world.pose(view) == nil)
}

@Test func aViewpointPastTheEdgeOfFreeRoamOpensNowhere() throws {
    let view = try #require(Viewpoint(json: #"{"anchor":{"star":"Sun"},"daysPerSecond":1,"jd":2461265,"offsetKm":[1e300,0,0],"pitch":0,"playing":true,"roll":0,"version":1,"yaw":0}"#))
    #expect(world.pose(view) == nil)
}

@Test func smallStepsAreKeptFarFromTheSun() throws {
    // A thousand steps of 100 metres beside a star 900 light years off, where the Sun's own grid is over a kilometre.
    let star = Star(name: "Remote", distance: 280, ra: 40, dec: 30, teff: nil, radius: nil, mass: nil, spectral: nil, planets: [])
    let there = Galaxy(Catalog(stars: [.sun, star]))
    var eye = there.anchored(Pose(position: star.place(.real)!, yaw: 0, pitch: 0))
    for _ in 0..<1000 { eye = there.anchored(Trip.cruising(speed: 0.1 * Scale.km).advance(eye, by: 1).pose) }
    #expect(abs(length(eye.off(to: star.place(.real)!)) / Scale.km - 100) < 1e-6)
}

@Test func aPinIsKeptInItsFileRenamedAndFoundAgain() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "pins-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let eye = Pose(position: host.place(.real)! + [1e-7, 0, 0], yaw: 1, pitch: 0)
    let view = try #require(world.viewpoint(eye, paused, at: 0))
    var pins = Favorites(file: file)
    for second in [1.0, 2] { pins.toggle(SavedLocation(position: view, created: Date(timeIntervalSinceReferenceDate: second))) }
    #expect(pins.all.map(\.name) == ["Near Host", "Near Host"]) // the same spot twice is two pins
    pins.rename(pins.all[0].object, to: "  Dusk ")
    pins.rename(pins.all[1].object, to: "   ")
    let read = Favorites(file: file)
    #expect(read.all.map(\.name) == ["Dusk", "Near Host"] && read.found(in: world).count == 2)
    guard case .roam(let pose)? = read.all[0].place(in: world) else { Issue.record("a pin is in free roam"); return }
    #expect(length(pose.off(to: eye.position)) < 1e-15)
}

@Test func aTripToAPinArrivesBesideIt() throws {
    let view = try #require(world.viewpoint(Pose(position: host.place(.real)! + [1e-7, 0, 0], yaw: 1, pitch: 0), paused, at: 0))
    let there = try #require(Destination(SavedLocation(position: view, created: .now), in: world))
    let start = Pose(position: .zero, yaw: 0, pitch: 0)
    let trip = Trip.idle.heading(to: there).lever(Lever.comfortable(over: there.left(from: start)))
    let wait = try #require(trip.untilChange(from: start))
    #expect(wait < 40)
    let end = trip.advance(start, by: wait + 0.01)
    #expect(end.trip == .arrived(there) && there.gap(from: end.pose) <= there.standoff * 1.001)
    // Setting off from the pin itself arrives at once.
    let pose = try #require(world.pose(view))
    #expect(trip.advance(pose, by: 0.01).trip == .arrived(there))
}

@Test func aPinSharedAsALinkComesBackWhole() throws {
    let view = try #require(Viewpoint(json: #"{"anchor":{"star":"TRAPPIST-1"},"daysPerSecond":0.5,"jd":2461265.25,"offsetKm":[0,0,-3000000000],"pitch":0.25,"playing":false,"roll":0.5,"version":1,"yaw":-0.25}"#))
    let pin = SavedLocation(position: view, name: "Café at dusk 🌒", created: .distantPast)
    // orbit.test.js reads the same link, as the web page does.
    let text = "eyJuYW1lIjoiQ2Fmw6kgYXQgZHVzayDwn4ySIiwidmlldyI6eyJhbmNob3IiOnsic3RhciI6IlRSQVBQSVNULTEifSwiZGF5c1BlclNlY29uZCI6MC41LCJqZCI6MjQ2MTI2NS4yNSwib2Zmc2V0S20iOlswLDAsLTMwMDAwMDAwMDBdLCJwaXRjaCI6MC4yNSwicGxheWluZyI6ZmFsc2UsInJvbGwiOjAuNSwidmVyc2lvbiI6MSwieWF3IjotMC4yNX19"
    #expect(pin.link.absoluteString == "https://jordotech.github.io/other-suns/open.html#" + text)
    #expect(SavedLocation(link: pin.link, created: .distantPast) == pin)
    #expect(SavedLocation(link: try #require(URL(string: "othersuns://open#" + text)), created: .distantPast) == pin)
}

@Test func aLinkFromAnyoneIsReadWithCare() throws {
    let view = #"{"anchor":{"star":"TRAPPIST-1"},"daysPerSecond":0.5,"jd":2461265.25,"offsetKm":[0,0,-3000000000],"pitch":0.25,"playing":false,"roll":0.5,"version":1,"yaw":-0.25}"#
    let read = { (json: String) in
        SavedLocation(link: URL(string: "othersuns://open#" + Data(json.utf8).base64EncodedString().replacingOccurrences(of: "=", with: ""))!, created: .distantPast)
    }
    #expect(read(#"{"name":"a\nb   c","view":"# + view + "}")?.name == "a b c")
    #expect(read(#"{"name":""# + String(repeating: "x", count: 500) + #"","view":"# + view + "}")?.name.count == 60)
    #expect(read(#"{"name":"a","view":"# + view.replacingOccurrences(of: #""version":1"#, with: #""version":2"#) + "}") == nil)
    #expect(read(#"{"name":"a"}"#) == nil && read("") == nil)
    #expect(read(#"{"name":""# + String(repeating: "x", count: 5000) + #"","view":"# + view + "}") == nil)
    #expect(SavedLocation(link: try #require(URL(string: "othersuns://open")), created: .distantPast) == nil)
    #expect(SavedLocation(link: try #require(URL(string: "othersuns://open#not*a*pin")), created: .distantPast) == nil)
}

@Test func aHeartSharedAsALinkComesBackWhole() throws {
    let saves = [
        SavedLocation(view: .planet(name: "Saturn", star: "Sun", tilt: 0.5, zoom: 1), scale: .real, name: "Saturn", created: .distantPast, spin: 0.25),
        SavedLocation(view: .star(name: "Host", yaw: 1, pitch: -0.5, dist: 0.002), scale: .compressed, name: "Host", created: .distantPast, roll: 0.1),
        SavedLocation(view: .system(name: "Host", tilt: 0.5, zoom: 2), scale: .real, name: "Host", created: .distantPast),
        SavedLocation(view: .moon(name: "Europa", code: 502, planet: "Jupiter", star: "Sun", tilt: 0, zoom: 3), scale: .real, name: "Europa, moon of Jupiter", created: .distantPast),
    ]
    for save in saves { #expect(SavedLocation(link: save.link, created: .distantPast) == save) }
    // orbit.test.js reads the same link, as the web page does.
    #expect(saves[0].link.fragment == "eyJoZWFydCI6eyJwbGFuZXQiOnsibmFtZSI6IlNhdHVybiIsInN0YXIiOiJTdW4iLCJ0aWx0IjowLjUsInpvb20iOjF9fSwibmFtZSI6IlNhdHVybiIsInNjYWxlIjoicmVhbCIsInNwaW4iOjAuMjV9")
    let wild = [SavedLocation.View.star(name: "Host", yaw: 0, pitch: 0, dist: 0), .star(name: "Host", yaw: 1e300, pitch: 0, dist: 1),
                .system(name: "Host", tilt: 0, zoom: 0), .planet(name: "Saturn", star: "Sun", tilt: 0, zoom: 1e9)]
    for view in wild {
        #expect(SavedLocation(link: SavedLocation(view: view, scale: .real, name: "x", created: .now).link, created: .now) == nil)
    }
}
