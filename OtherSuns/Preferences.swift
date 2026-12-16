import OrreryKit
import SwiftUI

/// The Preferences sheet, from the gear in the menu bar: the web app's sky options. Each setting is an @AppStorage
/// key, so it persists on the device and applies at once, with no restart. SkyView reads the same keys and hands
/// them to Sky for every snapshot. Realism (#20) joins this sheet rather than opening a second one.
struct PreferencesSheet: View {
    let sky: Sky
    @AppStorage("show") private var show = StarsToShow.all
    @AppStorage("tint") private var tint = false

    var body: some View {
        NavigationStack {
            List {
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
