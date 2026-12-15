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
            return Galaxy(Catalog(planets: text("planets"), brightStars: text("stars")))
        }.value
        let now = Date.timeIntervalSinceReferenceDate, sky = Sky(galaxy: galaxy, now: now), args = UserDefaults.standard
        // -scale compressed starts squeezed; -star NAME [-planet NAME] opens a system; -focus NAME flies to a star;
        // -dist N sets the galaxy camera distance.
        if let scale = Scale(rawValue: args.string(forKey: "scale") ?? "") { sky.setScale(scale, at: now) }
        if let name = args.string(forKey: "star"), galaxy.star(name) != nil {
            sky.open(name, planet: args.string(forKey: "planet"), at: now)
        } else if let name = args.string(forKey: "focus"), galaxy.star(name) != nil {
            sky.fly(to: name, at: now)
        }
        if args.double(forKey: "dist") > 0 { sky.zoom(to: args.double(forKey: "dist"), at: now) }
        // -sheet search or -sheet about opens that sheet over the sky.
        if let sheet = Sky.Sheet(rawValue: args.string(forKey: "sheet") ?? ""), sheet != .facts { sky.overlay = sheet }
        if benching { sky.driftRate = 0.5; sky.driftDelay = 0 } // keep turning, for the frame-time measurement
        return sky
    }
}
