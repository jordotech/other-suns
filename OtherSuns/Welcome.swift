import OrreryKit
import SwiftUI

/// The guide: a few cards over the live sky, each lighting up the control it is about.
struct Guide {
    enum Control { case sky, navigate, search, time, saved }
    let title, text: String
    let about: Control
    /// The card is about the time bar or the hearts, which are in a system and not in free roam.
    var inSystem = false

    static let cards = [
        Guide(title: "Look around", text: "Drag anywhere on the sky to turn your view.", about: .sky),
        Guide(title: "Fly", text: "Push the lever to set off. Or spread two fingers to move closer, and pinch to back away.", about: .navigate),
        Guide(title: "Go somewhere", text: "Search for any star or planet, then tap Warp to jump straight there.", about: .search),
        Guide(title: "Speed up time", text: "Inside a system, slide toward the hare and watch the planets go round.", about: .time, inSystem: true),
        Guide(title: "Keep your favorites", text: "Tap a heart to save a place. Find it again here, or send it to a friend.", about: .saved, inSystem: true),
    ]
}

/// The first thing a new person sees: the whole sky, in either look, as they switch between the two.
struct LookChoice: View {
    let sky: Sky
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("look") private var look = Look.calm
    @AppStorage("tint") private var tint = false

    var body: some View {
        let trying = sky.trying ?? look
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("Pick your sky").font(.largeTitle.bold()).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Change it any time in Preferences.").foregroundStyle(Theme.dim)
            }
            .padding(.top, 32)
            Spacer(minLength: 16)
            VStack(spacing: 16) {
                Text(trying.blurb).font(.title3).foregroundStyle(Theme.ink)
                HStack(spacing: 0) {
                    ForEach(Look.allCases, id: \.self) { choice in
                        Button { sky.trying = choice } label: {
                            Text(choice.label).frame(maxWidth: .infinity).segment(selected: trying == choice)
                        }
                        .accessibilityAddTraits(trying == choice ? .isSelected : [])
                    }
                }
                .background(Theme.surface.opacity(0.85), in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.pink, lineWidth: 1.5))
                Button {
                    look = trying
                    sky.trying = nil
                    if look == .party { tint = false } // which would paint over the confetti
                    sky.openGuide(at: Date.timeIntervalSinceReferenceDate)
                } label: {
                    Text("Use this sky").font(.headline).foregroundStyle(Theme.void)
                        .frame(maxWidth: .infinity, minHeight: 50).background(Theme.pink, in: Capsule())
                }
            }
            .frame(maxWidth: 420)
        }
        .multilineTextAlignment(.center)
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(stops: [.init(color: Theme.void.opacity(0.7), location: 0), .init(color: .clear, location: 0.28),
                                   .init(color: .clear, location: 0.55), .init(color: Theme.void.opacity(0.9), location: 0.85)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
        }
        .onAppear { sky.trying = reduceMotion ? .calm : .party }
    }
}

/// One card of the guide, at the foot of the sky.
struct GuideCard: View {
    let sky: Sky
    let index: Int
    @AccessibilityFocusState private var reading: Bool

    var body: some View {
        let card = Guide.cards[index], last = index == Guide.cards.count - 1
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                Text(card.title).font(.title2.bold()).foregroundStyle(Theme.ink)
                Text(card.text).font(.body).foregroundStyle(Theme.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(card.title). \(card.text) Card \(index + 1) of \(Guide.cards.count).")
            .accessibilityIdentifier("guide-card")
            .accessibilityFocused($reading)
            HStack {
                Button { sky.closeGuide(skipped: true) } label: {
                    Text("Skip this").font(.body.weight(.semibold)).foregroundStyle(Theme.dim)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .opacity(last ? 0 : 1).disabled(last).accessibilityHidden(last)
                Spacer()
                HStack(spacing: 7) {
                    ForEach(Guide.cards.indices, id: \.self) { dot in
                        Capsule().fill(dot == index ? Theme.pink : Theme.orbit).frame(width: dot == index ? 20 : 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
                Spacer()
                Button { sky.turnGuide(to: index + 1, at: Date.timeIntervalSinceReferenceDate) } label: {
                    Text(last ? "Explore" : "Next").font(.body.weight(.bold)).foregroundStyle(Theme.void)
                        .padding(.horizontal, 22).frame(minHeight: 44).background(Theme.pink, in: Capsule())
                }
            }
        }
        .buttonStyle(.plain)
        .padding(18)
        .background(Theme.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.orbit))
        .frame(maxWidth: 480)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .onAppear { reading = true }
        .onChange(of: index) { reading = true }
    }
}

/// A finger's drag, for the guide's first card.
struct DragHint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let finger = Circle().fill(.white.opacity(0.25)).strokeBorder(.white, lineWidth: 2.5).frame(width: 46, height: 46)
        Group {
            if reduceMotion { finger } else {
                finger.phaseAnimator([-70.0, 70]) { finger, x in finger.offset(x: x) } animation: { _ in .easeInOut(duration: 1.8) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// News over the bars, that stays until it is put away: a title, a line under it, perhaps a button, and a close button.
struct NoteBar<Action: View>: View {
    let title: String
    let text: Text
    let close: () -> Void
    @ViewBuilder var action: Action

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.ink).lineLimit(2)
                text.font(.footnote).foregroundStyle(Theme.dim)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            action
            Button(action: close) {
                Image(systemName: "xmark").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.dim)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Dismiss")
        }
        .buttonStyle(.plain)
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 8)
        .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
        .onAppear { AccessibilityNotification.Announcement(title).post() }
    }
}

extension NoteBar where Action == EmptyView {
    init(title: String, text: Text, close: @escaping () -> Void) {
        self.init(title: title, text: text, close: close) { EmptyView() }
    }
}

extension View {
    /// The guide's light on the control it is about.
    func lit(_ on: Bool, radius: Double) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.pink, lineWidth: 3)
                    .shadow(color: Theme.pink, radius: 10).allowsHitTesting(false)
            }
        }
    }
}
