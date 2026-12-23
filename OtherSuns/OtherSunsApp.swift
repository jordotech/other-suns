import OrreryKit
import SwiftUI

@main
struct OtherSunsApp: App {
    @State private var sky: Sky?
    private let meter = UserDefaults.standard.object(forKey: "bench") == nil ? nil : FrameMeter(seconds: UserDefaults.standard.double(forKey: "bench"))

    var body: some Scene {
        WindowGroup {
            ZStack {
                Theme.void.ignoresSafeArea()
                if let sky { SkyView(sky: sky, meter: meter) }
            }
            .preferredColorScheme(.dark)
            .task { sky = await Self.load(benching: meter != nil) }
        }
    }

    /// Parses the bundled catalogs off the main thread, then applies any launch arguments.
    private static func load(benching: Bool) async -> Sky {
        let galaxy = await Task.detached(priority: .userInitiated) {
            // The CSVs are part of the app bundle; without them there is nothing to show.
            let text = { (name: String) in try! String(contentsOf: Bundle.main.url(forResource: name, withExtension: "csv")!, encoding: .utf8) }
            return Galaxy(Catalog(planets: text("planets"), brightStars: text("stars")), moons: Moon.parse(csv: text("moons")),
                          andromeda: try! Data(contentsOf: Bundle.main.url(forResource: "andromeda", withExtension: "bin")!))
        }.value
        let now = Date.timeIntervalSinceReferenceDate, args = UserDefaults.standard, dist = args.double(forKey: "dist")
        // -star NAME [-planet NAME] opens a system; -focus NAME flies to a star and locks the view on it; -dist N sets
        // the locked camera's distance, or how far from the Sun free roam starts; -scale compressed squeezes a locked
        // view once its flight is over.
        // -pose x,y,z,yaw,pitch starts free roam there: parsecs from the Sun and degrees, as `-debug` shows them.
        var start = Camera.overview
        if dist > 0 { start.dist = dist }
        // Read from the raw arguments: UserDefaults drops a value that starts with a minus sign.
        let raw = ProcessInfo.processInfo.arguments, pose = raw.firstIndex(of: "-pose").flatMap { raw.dropFirst($0 + 1).first }
        // -forget keeps saved locations in memory, so a UI test starts with none and leaves none behind.
        let favorites = Favorites(file: raw.contains("-forget") ? nil : .applicationSupportDirectory.appending(path: "saved-locations.json"))
        let recents = Favorites(file: raw.contains("-forget") ? nil : .applicationSupportDirectory.appending(path: "recent-locations.json"))
        let sky = Sky(galaxy: galaxy, favorites: favorites, recents: recents, from: pose.flatMap(Pose.init(argument:)) ?? start.pose, now: now)
        if let name = args.string(forKey: "star"), galaxy.star(name) != nil {
            sky.open(name, planet: args.string(forKey: "planet"), at: now)
        } else if let name = args.string(forKey: "focus"), galaxy.star(name) != nil {
            sky.fly(to: name, at: now)
        }
        if dist > 0 { sky.zoom(to: dist, at: now) }
        if let scale = Scale(rawValue: args.string(forKey: "scale") ?? "") { sky.setScale(scale, at: now + Sky.Flight.duration) }
        // -roam leaves the locked view for free roam once the flight is over: free roam beside that star.
        if raw.contains("-roam") { sky.roam(at: now + Sky.Flight.duration) }
        // -sheet search, -sheet about, -sheet saved or -sheet preferences opens that sheet over the sky.
        if let sheet = Sky.Sheet(rawValue: args.string(forKey: "sheet") ?? ""), sheet != .facts { sky.overlay = sheet }
        // -lever 0.5 sets the speed lever in free roam, from -1, full backwards, through 0 at the center, to 1, so
        // the eye moves the way it faces or backs up. Read raw, as -pose is: UserDefaults drops a minus value.
        if let lever = raw.firstIndex(of: "-lever").flatMap({ raw.dropFirst($0 + 1).first }).flatMap(Double.init) {
            sky.setLever(lever, at: now)
        }
        if benching { // keep turning, for the frame-time measurement
            sky.driftRate = 0.5
            sky.driftDelay = 0
            if case .roam = sky.place { // free roam never drifts: look half a radian side to side, 125 drags a second
                Task {
                    for tick in 0... {
                        try? await Task.sleep(for: .milliseconds(8))
                        sky.drag(dx: tick / 94 % 2 == 0 ? 2 : -2, dy: 0, side: 393, at: Date.timeIntervalSinceReferenceDate)
                    }
                }
                if sky.trip.speed != 0 { Task { await measureSpeed(sky, seconds: args.double(forKey: "bench")) } }
            }
        }
        return sky
    }

    /// For `-bench` with `-lever`: how far the eye goes each second, along its path, against what the lever says.
    private static func measureSpeed(_ sky: Sky, seconds: Double) async {
        let eye = { sky.snapshot(at: Date.timeIntervalSinceReferenceDate).place.eye?.pose.position ?? .zero }
        try? await Task.sleep(for: .seconds(1)) // as the frame meter, after a second's warm-up
        let start = Date.timeIntervalSinceReferenceDate
        var path = 0.0, last = eye()
        while Date.timeIntervalSinceReferenceDate - start < seconds {
            try? await Task.sleep(for: .milliseconds(8))
            let next = eye()
            path += ((next - last) * (next - last)).sum().squareRoot()
            last = next
        }
        let measured = path / (Date.timeIntervalSinceReferenceDate - start) * (sky.trip.speed < 0 ? -1 : 1)
        FileHandle.standardOutput.write(Data(String(format: "BENCH speed: lever says %@, the eye went %@ (%.6f of the lever)\n",
                                                    speedText(sky.trip.speed), speedText(measured), measured / sky.trip.speed).utf8))
    }
}
