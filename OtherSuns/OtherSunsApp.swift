import OrreryKit
import SentrySwift
import SwiftUI

/// The cockpit HUD is drawn for an upright phone, so a phone stays upright in free roam while it is on. An iPad has room
/// either way, and iOS would not hold a multitasking one still anyway.
final class Orientations: NSObject, UIApplicationDelegate {
    /// Free roam with the cockpit HUD on. SkyView writes it.
    static var upright = false

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom != .phone { return .all }
        return Self.upright ? .portrait : .allButUpsideDown
    }
}

@main
struct OtherSunsApp: App {
    @UIApplicationDelegateAdaptor private var orientations: Orientations
    @State private var sky: Sky?
    /// A link that came while the catalogs were still loading.
    @State private var link: URL?
    private let meter = UserDefaults.standard.object(forKey: "bench") == nil ? nil : FrameMeter(seconds: UserDefaults.standard.double(forKey: "bench"))

    init() { Self.startSentry() }

    /// Crashes, errors and app hangs, with no personal data. UI tests and development all run in the simulator, so
    /// nothing is sent from there unless `-sentry` asks for it.
    private static func startSentry() {
        #if targetEnvironment(simulator)
        guard ProcessInfo.processInfo.arguments.contains("-sentry") else { return }
        #endif
        SentrySDK.start { options in
            // The DSN identifies the project and only grants event ingestion.
            options.dsn = "https://0d14fc8ae65a589490bedad7aea4c383@o133994.ingest.us.sentry.io/4512654111014912"
            #if DEBUG
            options.environment = "development"
            #else
            options.environment = "production"
            #endif
            options.sendDefaultPii = false
            options.maxBreadcrumbs = 0
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Theme.void.ignoresSafeArea()
                if let sky { SkyView(sky: sky, meter: meter) }
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mono ? Theme.pink : nil) // links, checkmarks and the text cursor; AccentColor is pink already
            .task {
                sky = await Self.load(benching: meter != nil)
                if let link { sky?.open(link: link, at: Date.timeIntervalSinceReferenceDate) }
            }
            .onOpenURL { url in
                if let sky { sky.open(link: url, at: Date.timeIntervalSinceReferenceDate) } else { link = url }
            }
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
        // -star NAME [-planet NAME] opens a system, and -close with them that planet's own view; -focus NAME flies to a star and locks the view on it; -dist N sets
        // the locked camera's distance, or how far from the Sun free roam starts; -scale compressed squeezes a locked
        // view once its flight is over.
        // -pose x,y,z,yaw,pitch starts free roam there: parsecs from the Sun and degrees, as `-debug` shows them.
        var start = Camera.overview
        if dist > 0 { start.dist = dist }
        // Read from the raw arguments: UserDefaults drops a value that starts with a minus sign.
        let raw = ProcessInfo.processInfo.arguments, pose = raw.firstIndex(of: "-pose").flatMap { raw.dropFirst($0 + 1).first }
        // -forget keeps saved locations in memory, so a UI test starts with none and leaves none behind.
        let favorites = Favorites(file: raw.contains("-forget") ? nil : .applicationSupportDirectory.appending(path: "saved-locations.json"))
        let pins = Favorites(file: raw.contains("-forget") ? nil : .applicationSupportDirectory.appending(path: "saved-positions.json"))
        let recents = Favorites(file: raw.contains("-forget") ? nil : .applicationSupportDirectory.appending(path: "recent-locations.json"))
        let sky = Sky(galaxy: galaxy, favorites: favorites, pins: pins, recents: recents, from: pose.flatMap(Pose.init(argument:)) ?? start.pose, now: now)
        // -viewpoint JSON opens free roam as that viewpoint has it, as `-debug` shows them.
        let view = raw.firstIndex(of: "-viewpoint").flatMap { raw.dropFirst($0 + 1).first }.flatMap(Viewpoint.init(json:))
        if let view, sky.go(to: view, at: now) {
        } else if let name = args.string(forKey: "star"), galaxy.star(name) != nil {
            sky.open(name, planet: args.string(forKey: "planet"), at: now)
            if raw.contains("-close"), let planet = args.string(forKey: "planet") { sky.openPlanetView(planet, at: now) }
        } else if let name = args.string(forKey: "focus"), galaxy.star(name) != nil {
            sky.fly(to: name, at: now)
        } else if !["-star", "-focus", "-pose", "-dist", "-lever", "-bench"].contains(where: raw.contains) {
            sky.start(at: now) // free roam's own starting view is nearly empty
            // -welcome shows the first launch again; -forget alone never does, so UI tests start in the system.
            if raw.contains("-welcome") || (!raw.contains("-forget") && isNew(sky)) { sky.greet(at: now) }
        }
        if dist > 0 { sky.zoom(to: dist, at: now) }
        if let scale = Scale(rawValue: args.string(forKey: "scale") ?? "") { sky.setScale(scale, at: now + Sky.Flight.duration) }
        // -roam leaves the locked view for free roam once the flight is over: free roam beside that star.
        if raw.contains("-roam") { sky.roam(at: now + Sky.Flight.duration) }
        // -guide 1 to -guide 6 opens the guide at that card.
        if args.object(forKey: "guide") != nil { sky.openGuide(at: now); sky.turnGuide(to: args.integer(forKey: "guide") - 1, at: now) }
        // -sheet search, -sheet about, -sheet saved or -sheet preferences opens that sheet over the sky.
        if let sheet = Sky.Sheet(rawValue: args.string(forKey: "sheet") ?? ""), sheet != .facts { sky.overlay = sheet }
        // -head NAME chooses that star as free roam's destination and turns to it, leaving the lever be; with -lever the
        // trip sets off. For screenshots of a trip under way.
        if let name = args.string(forKey: "head"), galaxy.star(name) != nil {
            sky.head(to: SavedLocation(view: .system(name: name, tilt: 0, zoom: 1), scale: .real, name: name,
                                       created: Date(timeIntervalSinceReferenceDate: now)), at: now)
        }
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

    /// Nobody has chosen a sky, saved or visited anything, or changed a setting on this device. The controls do not count:
    /// they are kept as soon as they are tried on, and quitting before the sky is chosen asks again.
    private static func isNew(_ sky: Sky) -> Bool {
        let settings = ["look", "mix", "show", "tint", "realism", "cross", "trueScale", "cockpit", "backgroundStars", "menuOpen", "confetti", "twinkle", "flare"]
        return settings.allSatisfy { UserDefaults.standard.object(forKey: $0) == nil }
            && [sky.favorites, sky.pins, sky.recents].allSatisfy(\.all.isEmpty)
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
