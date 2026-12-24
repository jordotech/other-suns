import OrreryKit
import SwiftUI

// The travel HUD (docs/superpowers/specs/2026-12-23-travel-hud-design.md): free roam's corner readout, and the cockpit
// HUD drawn round it when that setting is on. Both show only while `Sky.readout` does.

/// Where to, how far and how soon, in plain text at the top left of free roam. It takes no touches and no room of its
/// own. The range line carries the identifiers and the words the Navigate panel's distance line had, so VoiceOver hears
/// "41 light years to TRAPPIST-1" rather than the abbreviations.
struct TravelReadoutView: View {
    let sky: Sky
    /// The cockpit HUD is on: turquoise labels, with a rule down their left.
    let cockpit: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            if let readout = sky.readout(at: timeline.date.timeIntervalSinceReferenceDate) {
                let range = countdownText(parsecs: readout.distance * Scale.parsecs, speed: readout.speed * Scale.parsecs)
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 2) {
                    GridRow {
                        label("TGT")
                        Text(readout.target ?? "none").accessibilityHidden(true) // the range line names it
                    }
                    GridRow {
                        label("RNG")
                        Text(range)
                            .accessibilityLabel(readout.target.map { "\(range) to \($0)" } ?? "\(range) from home")
                            .accessibilityIdentifier(readout.target == nil ? "from-home" : "destination")
                    }
                    GridRow {
                        label("ETA")
                        Text(readout.eta.map { etaText(seconds: $0) } ?? "—")
                            .accessibilityLabel(readout.eta.map { "Arrives in " + spoken($0) } ?? "")
                            .accessibilityHidden(readout.eta == nil)
                    }
                }
                .font(.caption.weight(.semibold))
                .monospacedDigit() // the countdowns' digits hold their width
                .lineLimit(1)
                .foregroundStyle(Theme.ink)
                .padding(.leading, cockpit ? 8 : 0)
                .overlay(alignment: .leading) { if cockpit { Rectangle().fill(Theme.turquoise).frame(width: 1.5) } }
                .padding(.horizontal, 16)
            }
        }
        .allowsHitTesting(false)
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(cockpit ? Theme.turquoise : Theme.dim).accessibilityHidden(true)
    }

    /// "3 minutes, 20 seconds": VoiceOver would read "3m" as metres.
    private func spoken(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.weeks, .days, .hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2))
    }
}
