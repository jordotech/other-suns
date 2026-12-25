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
