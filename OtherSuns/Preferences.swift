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
    /// The cross at the middle of free roam, for pointing at a star to name it and travel to it. SkyView reads it.
    @AppStorage("cross") private var cross = true
    /// Distances as they are, rather than squeezed so more fits on screen. SkyView reads it.
    @AppStorage("trueScale") private var trueScale = true

    var body: some View {
        NavigationStack {
            List {
                Section("Your sky") {
                    Picker("Your sky", selection: $look) {
                        ForEach(Look.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowBackground(Color.clear)
                    .onChange(of: look) { if look == .party { tint = false } } // which would paint over the confetti
                    Text(look.blurb.replacing("\n", with: " "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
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
                        .tint(Theme.pink)
                        .listRowBackground(Color.clear)
                    if tint { legend }
                }
                .foregroundStyle(Theme.ink)
                Section {
                    Toggle("Realism", isOn: $realism)
                        .tint(Theme.pink)
                        .listRowBackground(Color.clear)
                    Text("Real star brightness and size: most stars are very dim from home, and brighten as you fly close. Off keeps the classic dots.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
                Section {
                    Toggle("True scale", isOn: $trueScale)
                        .tint(Theme.pink)
                        .listRowBackground(Color.clear)
                    Text("Distances as they really are. Off squeezes them, so far and near fit on one screen.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
                Section {
                    Toggle("Center cross", isOn: $cross)
                        .tint(Theme.pink)
                        .listRowBackground(Color.clear)
                    Text("A small cross at the middle of free roam, to point at a star. The star it points at is named either way.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.dim)
                        .listRowBackground(Color.clear)
                }
                .foregroundStyle(Theme.ink)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle("Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { sky.overlay = nil } }
        }
    }

    /// The web app's legend, shown while the colouring is on.
    private var legend: some View {
        HStack(spacing: 6) {
            dot(Theme.turquoise)
            Text("has planets")
            dot(Theme.purple).padding(.leading, 8)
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
