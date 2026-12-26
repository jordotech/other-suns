import OrreryKit
import SwiftUI

/// The Preferences sheet, from the gear in the menu rail: the web app's sky options. Each setting is an @AppStorage
/// key, so it persists on the device and applies at once, with no restart. SkyView reads the same keys and hands
/// them to Sky for every snapshot. Realism (#20) joins this sheet rather than opening a second one.
struct PreferencesSheet: View {
    let sky: Sky
    @AppStorage("show") private var show = StarsToShow.all
    @AppStorage("tint") private var tint = false
    /// Realism (#20): real star brightness and size at true scale. Off by default, which keeps the classic dots.
    /// SkyView reads the same key and hands it to the renderer every frame.
    @AppStorage("realism") private var realism = false
    /// The calm sky or the party one, first chosen on the first launch.
    @AppStorage("look") private var look = Look.calm
    /// The viewer's own mix of the party look's effects; -1 while they have a whole look. SkyView reads both.
    @AppStorage("mix") private var mix = -1
    /// The cross at the middle of free roam, for pointing at a star to name it and travel to it. SkyView reads it.
    @AppStorage("cross") private var cross = true
    /// Distances as they are, rather than squeezed so more fits on screen. SkyView reads it.
    @AppStorage("trueScale") private var trueScale = true

    var body: some View {
        NavigationStack {
            List {
                Section("Your sky") {
                    Picker("Your sky", selection: Binding(get: { effects.look }, set: { choose($0 == .party ? .all : []) })) {
                        ForEach(Look.allCases, id: \.self) { Text($0.label).tag(Look?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    Text(effects.look?.blurb.replacing("\n", with: " ") ?? "Your own mix.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                    effect("Confetti colors", .confetti)
                    effect("Twinkling stars", .twinkle)
                    effect("Flares and sparkles", .flares)
                    effect("Big, glowing planets", .planets)
                }
                .foregroundStyle(Theme.ink)
                Section("Controls") {
                    @Bindable var choice = Theme.choice
                    Picker("Controls", selection: $choice.controls) {
                        ForEach(Controls.allCases, id: \.self) { Text($0.label) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    Text(choice.controls.blurb)
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
                Section("Stars to show") {
                    Picker("Stars to show", selection: $show) {
                        ForEach(StarsToShow.allCases, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                }
                Section {
                    Toggle("Color by planets", isOn: $tint)
                        .onChange(of: tint) { if tint { choose(effects.subtracting(.confetti)) } } // one coloring at a time
                        .listRowBackground(Color.clear)
                    if tint { legend }
                }
                .foregroundStyle(Theme.ink)
                Section {
                    Toggle("Realism", isOn: $realism)
                        .listRowBackground(Color.clear)
                    Text("Real star brightness and size: most stars are very dim from home, and brighten as you fly close. Off keeps the classic dots.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
                Section {
                    Toggle("True scale", isOn: $trueScale)
                        .listRowBackground(Color.clear)
                    Text("Distances as they really are. Off squeezes them, so far and near fit on one screen.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
                Section {
                    Toggle("Center cross", isOn: $cross)
                        .listRowBackground(Color.clear)
                    Text("A small cross at the middle of free roam, to point at a star. The star it points at is named either way.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
            }
            .listStyle(.plain)
            .toggleStyle(ControlsToggle())
            .scrollContentBackground(.hidden)
            .navigationTitle("Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { sky.overlay = nil } }
        }
    }

    private var effects: Effects { Effects(look, mix: mix) }

    private func choose(_ new: Effects) {
        if let whole = new.look { (look, mix) = (whole, -1) } else { mix = new.rawValue }
        if new.contains(.confetti) { tint = false }
    }

    private func effect(_ label: String, _ effect: Effects) -> some View {
        Toggle(label, isOn: Binding(get: { effects.contains(effect) },
                                    set: { choose($0 ? effects.union(effect) : effects.subtracting(effect)) }))
            .listRowBackground(Color.clear)
    }

    /// The web app's legend, shown while the colouring is on.
    private var legend: some View {
        HStack(spacing: 6) {
            dot(World.turquoise)
            Text("has planets")
            dot(World.purple).padding(.leading, 8)
            Text("none known")
        }
        .font(.subheadline)
        .foregroundStyle(Theme.dim)
        .listRowBackground(Color.clear)
    }

    private func dot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 8, height: 8)
    }
}

extension StarsToShow {
    /// The web app's words for each choice.
    var label: String {
        switch self {
        case .all: "All stars"
        case .planets: "With planets"
        case .bare: "No known planets"
        }
    }
}
