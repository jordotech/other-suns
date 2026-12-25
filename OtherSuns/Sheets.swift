import OrreryKit
import SwiftUI

/// The facts panel: the chosen moon's, planet's or star's facts, or a circled non-star's. The clock
/// lives in the time bar at the foot of the sky (#31), so the date is not shown twice and the controls
/// do not scroll away with this sheet.
struct FactsSheet: View {
    let sky: Sky
    /// Opens the drawer further; nil once it is open.
    var expand: (() -> Void)?
    /// Docked beside the sky, the card folds down to its title; nil in the drawer.
    var folded: Binding<Bool>?
    private let year = Calendar.current.component(.year, from: .now)

    var body: some View {
        // A system, or a circled non-star, whose facts are all there is to show (#49).
        let picked: (Star, Planet.ID?)? = switch sky.place {
        case .system(let id, let planetID, _): sky.galaxy.star(id).map { ($0, planetID) }
        case .locked(let id, _): sky.galaxy.star(id).flatMap { $0.kind == "star" ? nil : ($0, nil) }
        case .roam: nil
        }
        if let (star, planetID) = picked {
            let planet = star.planets.first { $0.id == planetID }
            // What the title names, and so what the heart left of it acts on (#55): the picked moon, the
            // picked planet, or the star itself — a non-star circled in the locked view included.
            let title = sky.galaxy.titleObject(sky.snapshot(at: Date.timeIntervalSinceReferenceDate),
                                               moon: sky.selectedMoon)
            let moon: Moon? = if case .moon = title { sky.selectedMoon } else { nil }
            let planetMoons = planet.map { systemMoons(sky.galaxy.moons, star: star.name, parent: $0.name) } ?? []
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // The heart's 44-point target starts at the margin and reaches under the title's
                    // first letters, so the small glyph itself sits at the margin, immediately left
                    // of the name, as the mockup has it. The title takes no tap of its own.
                    HStack {
                        ZStack(alignment: .leading) {
                            if let title { SaveHeartButton(sky: sky, object: title, glyphAlignment: .leading) }
                            Text(title?.name ?? star.name).font(.title2.bold()).foregroundStyle(Theme.ink)
                                .padding(.leading, title == nil ? 0 : 28)
                                .allowsHitTesting(false)
                        }
                        Spacer()
                        Link(destination: (title ?? .star(star.id)).wikipedia) {
                            Label("Wikipedia", systemImage: "arrow.up.right")
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 44)
                        }
                        .foregroundStyle(Theme.pink)
                        if let folded {
                            Button { folded.wrappedValue.toggle() } label: {
                                Image(systemName: folded.wrappedValue ? "chevron.down" : "chevron.up")
                                    .font(.footnote.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .foregroundStyle(Theme.pink)
                            .accessibilityLabel(folded.wrappedValue ? "Show more" : "Show less")
                        }
                    }
                    if folded?.wrappedValue != true {
                    if let moon {
                        lines(moonFacts(moon))
                        if let planet {
                            Text(planet.name).font(.headline).foregroundStyle(Theme.pink).padding(.top, 8)
                        }
                    }
                    if let planet {
                        lines(Facts.of(planet, around: star))
                        if moon == nil, !planetMoons.isEmpty {
                            Text("\(planetMoons.count) known moon\(planetMoons.count == 1 ? "" : "s") "
                                + "orbit\(planetMoons.count == 1 ? "s" : "") \(planet.name). "
                                + (sky.planetView == planet.id
                                    ? "They are drawn enlarged around it. Tap one for its facts."
                                    : "Tap \(planet.name) to see them enlarged around it."))
                                .font(.body).foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(star.name).font(.headline).foregroundStyle(Theme.pink).padding(.top, 8)
                    }
                    lines(Facts.of(star, year: year))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, folded?.wrappedValue == true ? 14 : 20)
            }
            // A short drawer fades its last line out rather than slicing it in half.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: expand == nil ? 0 : 28)
                }
                .ignoresSafeArea()
            }
            // A hint that there is more above: the drawer can be pulled up, or tapped open here.
            .overlay(alignment: .bottomTrailing) {
                if let expand {
                    Button(action: expand) {
                        Image(systemName: "chevron.up")
                            .font(.footnote.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(Theme.pink, in: Circle())
                            .foregroundStyle(Theme.void)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .padding(.trailing, 10)
                    .accessibilityLabel("Show more")
                }
            }
        }
    }

    private func lines(_ lines: [String]) -> some View {
        ForEach(lines, id: \.self) { Text($0).font(.body).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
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
                                Text(star.kind != "star" ? star.kind
                                     : star.planets.isEmpty ? "no known planets" : "\(star.planets.count) planet\(star.planets.count == 1 ? "" : "s")")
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

/// The places kept with the heart and the pin, or the places visited, newest first.
struct PlacesSheet: View {
    let sky: Sky
    let recent: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var renaming: SavedLocation?
    @State private var newName = ""
    @State private var removing: SavedLocation?

    var body: some View {
        let places = recent ? sky.recents.found(in: sky.galaxy) : sky.saved
        NavigationStack {
            List(places, id: \.object) { save in
                // Buttons beside the name; at accessibility text sizes there is no room, so under it.
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    name(save).frame(maxWidth: .infinity, alignment: .leading)
                    buttons(save)
                }
                .padding(.vertical, 4)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if places.isEmpty {
                    Text(recent ? "Stars and planets you visit are listed here."
                                : "Tap the heart beside a star, a planet or a moon to keep it here. In free roam, tap Save to pin where you are.")
                        .foregroundStyle(Theme.dim).multilineTextAlignment(.center).padding(32)
                }
            }
            .navigationTitle(recent ? "Recent locations" : "Saved locations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { sky.overlay = nil } }
            .alert("Rename position", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { save in
                TextField("Name", text: $newName)
                Button("Save") { sky.rename(save.object, to: newName) }
                Button("Cancel", role: .cancel) {}
            }
            // The exact spot cannot be found again, so a pin asks where a heart does not.
            .alert("Remove this position?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { save in
                Button("Remove", role: .destructive) { sky.unpin(save.object) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("“\($0.name)” can’t be brought back.") }
        }
    }

    @ViewBuilder private func icon(_ save: SavedLocation) -> some View {
        if case .position = save.view {
            PinIcon().fill(Theme.pink, style: FillStyle(eoFill: true)).frame(width: 17, height: 23)
                .frame(width: 44, height: 44, alignment: .leading)
                .accessibilityElement().accessibilityLabel("Position")
        } else {
            SaveHeartButton(sky: sky, object: save.object, glyphAlignment: .leading, keeping: save)
        }
    }

    /// What can be done to a pin besides going there.
    private func menu(_ save: SavedLocation, _ view: Viewpoint) -> some View {
        Menu {
            ShareLink(item: SharedPin(name: save.name, view: view).link, subject: Text(save.name), preview: SharePreview(save.name)) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Button("Rename", systemImage: "pencil") { newName = save.name; renaming = save }
            Button("Remove", systemImage: "trash", role: .destructive) { removing = save }
        } label: {
            Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                .frame(width: 36, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("More for \(save.name)")
    }

    private func name(_ save: SavedLocation) -> some View {
        HStack(spacing: 4) {
            icon(save)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(save)).foregroundStyle(Theme.ink)
                Text(kind(save)).font(.footnote).foregroundStyle(Theme.dim)
                // One fact a line, so the buttons beside them always fit.
                Text(distance(save).replacingOccurrences(of: " · ", with: "\n")).font(.footnote).foregroundStyle(Theme.dim)
            }
        }
    }

    private func buttons(_ save: SavedLocation) -> some View {
        HStack(spacing: 8) {
            if case .position(let view) = save.view { menu(save, view) }
            pill("Warp", "Warp \(save.name)", filled: true) { sky.go(to: save, at: Date.timeIntervalSinceReferenceDate) }
            pill("Fly", "Fly to \(save.name)", filled: false) { sky.fly(toward: save, at: Date.timeIntervalSinceReferenceDate) }
                // A place with no measured distance has nowhere to fly to.
                .disabled(sky.galaxy.place(of: save.star, .real) == nil)
        }
    }

    /// A pin has the name it was given; an object, its own.
    private func title(_ save: SavedLocation) -> String {
        if case .position = save.view { save.name } else { save.object.name }
    }

    /// What the named thing is, which its name alone does not say.
    private func kind(_ save: SavedLocation) -> String {
        switch save.object {
        case .position:
            guard case .position(let view) = save.view else { return "" }
            return Date(timeIntervalSince1970: (view.jd - 2440587.5) * 86400).formatted(.dateTime.day().month(.abbreviated).year())
        case .moon(_, _, let planet, _): return "Moon of \(planet)"
        case .planet(_, let star): return "Planet of \(star)"
        case .star(let id):
            guard let star = sky.galaxy.star(id) else { return "" }
            if star.kind != "star" { return star.kind.prefix(1).uppercased() + star.kind.dropFirst() }
            let count = star.planets.count
            return count == 0 ? "Star" : "Star · \(count) planet\(count == 1 ? "" : "s")"
        }
    }

    /// Worked out as the sheet opens; you cannot move with it open, so it needs no live count.
    private func distance(_ save: SavedLocation) -> String {
        guard let place = sky.galaxy.place(of: save.star, .real) else { return "Distance not measured" }
        // A pin's star says where it is; its own name may say anything.
        if case .position(let view) = save.view, let pose = sky.galaxy.pose(view) {
            let off = pose.off(to: place)
            return lengthText(parsecs: (off * off).sum().squareRoot() * Scale.parsecs).replacingOccurrences(of: " light years", with: " ly") + " from \(save.star)"
        }
        return savedDistanceText(place: place, you: sky.you(at: Date.timeIntervalSinceReferenceDate), home: sky.homePlace)
    }

    /// Both buttons stay in sight, so neither hides behind a swipe. Borderless, so a tap on the row presses neither.
    private func pill(_ title: String, _ label: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .foregroundStyle(filled ? Theme.void : Theme.ink)
                .background(filled ? Theme.pink : Theme.button, in: Capsule())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

struct AboutSheet: View {
    let sky: Sky

    private static let astropyLicense = "Copyright (c) 2011-2016, Astropy Developers. All rights reserved.\n\nRedistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:\n\n• Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.\n\n• Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.\n\n• Neither the name of the Astropy Team nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.\n\nTHIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS \"AS IS\" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE."

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("A map of the stars known to have planets, with their orbits in motion, among the bright stars of our sky.")
                    heading("Where the data comes from")
                    Text("Other stars and their planets: the Planetary Systems Composite Parameters table of the [NASA Exoplanet Archive](https://exoplanetarchive.ipac.caltech.edu), as of December 2026.")
                    Text("Stars without known planets: the Yale Bright Star Catalog, through [frostoven/BSC5P-JSON-XYZ](https://github.com/frostoven/BSC5P-JSON-XYZ), licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and reduced here to name, position, distance, spectral type and visual magnitude.")
                    Text("The Solar System: [NASA JPL's approximate orbital elements](https://ssd.jpl.nasa.gov/planets/approx_pos.html), good from 3000 BC to AD 3000.")
                    Text("Our Moon: the ELP2000-82 lunar theory, as shortened by Jean Meeus, with coefficients from [Astropy](https://www.astropy.org). Astropy's license is at the end.")
                    Text("Moons: NASA/JPL Solar System Dynamics. Data retrieved on 2026-12-17. [Planetary Satellite Mean Elements](https://ssd.jpl.nasa.gov/sats/elem/), Planetary Satellite Physical Parameters, and Planetary Satellite Discovery Circumstances. The larger moons' orbits are fitted to JPL Horizons positions for 2000-2050. https://ssd.jpl.nasa.gov — public domain, columns selected and joined. There are no confirmed exomoons.")
                    Text("The Andromeda Galaxy: images from WISE and GALEX, through [NASA SkyView](https://skyview.gsfc.nasa.gov). This publication makes use of data products from the Wide-field Infrared Survey Explorer, which is a joint project of the University of California, Los Angeles, and the Jet Propulsion Laboratory/California Institute of Technology, funded by NASA. Based on observations made with the NASA Galaxy Evolution Explorer, operated for NASA by the California Institute of Technology under contract NAS5-98034.")
                    heading("What is real")
                    Text("The direction of each star from the Sun, and each planet's year, orbit size and orbit shape where they have been measured.")
                    heading("What is not")
                    Text("Stars and planets are drawn as dots, far bigger than they are. Distances and orbit sizes are true to scale until you switch True scale off; then distances between stars are squeezed and orbits hugely enlarged.")
                    Text("The dots that draw the Andromeda Galaxy are not stars. They are placed where infrared and ultraviolet light was seen, on a flat tilted disc. Its depth, thickness and central bulge are invented.")
                    Text("Orbits around other stars are drawn flat. How they tilt is mostly unmeasured.")
                    Text("A dashed orbit means the planet's place along it is a guess.")
                    Text("The green band is a rough habitable zone, where water could be liquid. It does not mean a planet could support life.")
                    Text("This research has made use of the NASA Exoplanet Archive, which is operated by the California Institute of Technology, under contract with the National Aeronautics and Space Administration under the Exoplanet Exploration Program.")
                        .font(.footnote).foregroundStyle(Theme.dim).padding(.top, 8)
                    Text(verbatim: Self.astropyLicense)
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
