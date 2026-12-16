import OrreryKit
import SwiftUI

/// The system view's sheet: the star's or the chosen planet's facts, with the clock in its header.
struct FactsSheet: View {
    let sky: Sky
    private let year = Calendar.current.component(.year, from: .now)

    var body: some View {
        if case .system(let id, let planetID, _) = sky.place, let star = sky.galaxy.star(id) {
            let planet = star.planets.first { $0.id == planetID }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(planet?.name ?? star.name).font(.title2.bold()).foregroundStyle(Theme.ink)
                            clock
                        }
                        Spacer()
                        Button { sky.togglePlay(at: Date.timeIntervalSinceReferenceDate) } label: {
                            Image(systemName: sky.clock.playing ? "pause.fill" : "play.fill")
                                .frame(width: 44, height: 44)
                                .background(Theme.button, in: Circle())
                        }
                        .accessibilityLabel(sky.clock.playing ? "Pause" : "Play")
                    }
                    if let planet {
                        lines(Facts.of(planet, around: star))
                        Text(star.name).font(.headline).foregroundStyle(Theme.pink).padding(.top, 8)
                    }
                    lines(Facts.of(star, year: year))
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
        }
    }

    /// The simulated date, and how fast it runs; tap the speed to change it.
    private var clock: some View {
        HStack(spacing: 6) {
            TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                let jd = sky.clock.jd(at: timeline.date.timeIntervalSinceReferenceDate)
                Text(Date(timeIntervalSince1970: (jd - 2440587.5) * 86400), format: .dateTime.day().month(.abbreviated).year())
                    .monospacedDigit()
            }
            Text("·")
            Menu {
                ForEach(Self.speeds, id: \.0) { name, days in
                    Button(name) { sky.setSpeed(log10(days), at: Date.timeIntervalSinceReferenceDate) }
                }
            } label: {
                Text(Self.rate(sky.clock.speed)).foregroundStyle(Theme.pink)
            }
        }
        .font(.subheadline)
        .foregroundStyle(Theme.dim)
    }

    private func lines(_ lines: [String]) -> some View {
        ForEach(lines, id: \.self) { Text($0).font(.body).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
    }

    private static let speeds: [(String, Double)] = [
        ("An hour a second", 1 / 24), ("A day a second", 1), ("A week a second", 7),
        ("A month a second", 30.44), ("A year a second", 365.25), ("Ten years a second", 3652.5),
    ]

    private static func rate(_ speed: Double) -> String {
        let days = pow(10, speed)
        if days < 1 { return "\(max(1, Int((days * 24).rounded()))) hours a second" }
        if days < 365 { return "\(days.formatted(.number.precision(.significantDigits(2)))) days a second" }
        return "\((days / 365.25).formatted(.number.precision(.fractionLength(1)))) years a second"
    }
}

struct SearchSheet: View {
    let sky: Sky
    @State private var query = ""
    @FocusState private var focused: Bool

    /// The web app's shortcuts, for someone who knows no star names yet.
    private static let suggestions = ["Sun", "TRAPPIST-1", "Proxima Cen", "Kepler-90", "HD 80606", "55 Cnc"]

    var body: some View {
        let results = query.isEmpty ? Self.suggestions.compactMap(sky.galaxy.star) : Array(sky.galaxy.catalog.search(query).prefix(50))
        NavigationStack {
            List {
                Section(query.isEmpty ? "Worth a visit" : "") {
                    ForEach(results) { star in
                        Button { sky.visit(star.id, at: Date.timeIntervalSinceReferenceDate) } label: {
                            HStack {
                                Text(star.name).foregroundStyle(Theme.ink)
                                Spacer()
                                Text(star.planets.isEmpty ? "no known planets" : "\(star.planets.count) planet\(star.planets.count == 1 ? "" : "s")")
                                    .foregroundStyle(Theme.dim)
                            }
                        }
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay { if !query.isEmpty, results.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "A star or a planet")
            .searchFocused($focused)
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { sky.overlay = nil } }
            .onAppear { focused = true }
        }
    }
}

/// The places kept with the heart, newest first.
struct SavedSheet: View {
    let sky: Sky

    var body: some View {
        let saves = sky.favorites.found(in: sky.galaxy)
        NavigationStack {
            List(saves, id: \.object) { save in
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(save.name).foregroundStyle(Theme.ink)
                        Text(detail(save)).font(.subheadline).foregroundStyle(Theme.dim)
                    }
                    HStack(spacing: 10) {
                        pill("Fly to", for: save, filled: true) { sky.go(to: save, at: Date.timeIntervalSinceReferenceDate) }
                        pill("Remove", for: save, filled: false) { sky.forget(save.object) }
                    }
                }
                .padding(.vertical, 6)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if saves.isEmpty {
                    Text("Tap the heart beside a star or a planet to keep it here.")
                        .foregroundStyle(Theme.dim).multilineTextAlignment(.center).padding(32)
                }
            }
            .navigationTitle("Saved locations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { sky.overlay = nil } }
        }
    }

    /// How far it is from you and from home, and for a planet, which star it circles (it measures from that star).
    /// Worked out as the sheet opens; you cannot move with it open, so it needs no live count.
    private func detail(_ save: SavedLocation) -> String {
        guard let star = sky.galaxy.star(save.star) else { return "" }
        let prefix = if case .planet = save.view { "\(star.name) · " } else { "" }
        guard let place = sky.galaxy.place(of: save.star, .real) else { return prefix + "Distance not measured" }
        return prefix + savedDistanceText(place: place, you: sky.you(at: Date.timeIntervalSinceReferenceDate),
                                          home: sky.homePlace)
    }

    /// Both buttons stay in sight, so neither hides behind a swipe. Borderless, so a tap on the row presses neither.
    private func pill(_ title: String, for save: SavedLocation, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .foregroundStyle(filled ? Theme.void : Theme.ink)
                .background(filled ? Theme.pink : Theme.button, in: Capsule())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(title) \(save.name)")
    }
}

struct AboutSheet: View {
    let sky: Sky

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("A map of the stars known to have planets, with their orbits in motion, among the bright stars of our sky.")
                    heading("Where the data comes from")
                    Text("Other stars and their planets: the Planetary Systems Composite Parameters table of the [NASA Exoplanet Archive](https://exoplanetarchive.ipac.caltech.edu), as of December 2026.")
                    Text("Stars without known planets: the Yale Bright Star Catalog, through [frostoven/BSC5P-JSON-XYZ](https://github.com/frostoven/BSC5P-JSON-XYZ), licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and reduced here to name, position, distance, spectral type and visual magnitude.")
                    Text("The Solar System: [NASA JPL's approximate orbital elements](https://ssd.jpl.nasa.gov/planets/approx_pos.html).")
                    heading("What is real")
                    Text("The direction of each star from the Sun, and each planet's year, orbit size and orbit shape where they have been measured.")
                    heading("What is not")
                    Text("Stars and planets are drawn as dots, far bigger than they are. Distances and orbit sizes are true to scale until you switch True scale off; then distances between stars are squeezed and orbits hugely enlarged.")
                    Text("Orbits around other stars are drawn flat. How they tilt is mostly unmeasured.")
                    Text("A dashed orbit means the planet's place along it is a guess.")
                    Text("The green band is a rough habitable zone, where water could be liquid. It does not mean a planet could support life.")
                    Text("This research has made use of the NASA Exoplanet Archive, which is operated by the California Institute of Technology, under contract with the National Aeronautics and Space Administration under the Exoplanet Exploration Program.")
                        .font(.footnote).foregroundStyle(Theme.dim).padding(.top, 8)
                }
                .foregroundStyle(Theme.ink)
                .padding(20)
            }
            .navigationTitle("About Other Suns")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { sky.overlay = nil } }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.headline).foregroundStyle(Theme.pink).padding(.top, 8)
    }
}
