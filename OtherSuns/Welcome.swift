import OrreryKit
import SwiftUI

/// The guide: a few cards over the live sky, each lighting up the control it is about.
struct Guide {
    enum Control { case sky, navigate, search, time, tools, saved }
    let title, text: String
    let about: Control
    /// What each of the control's unnamed icons does.
    var key: [(symbol: String, does: String)] = []

    static let cards = [
        Guide(title: "Look around", text: "Drag anywhere on the sky to turn your view. Twist two fingers to tilt it.", about: .sky),
        Guide(title: "Fly", text: "Push the lever to set off. Or spread two fingers to move closer, and pinch to back away. Tap HUD for cockpit gauges.", about: .navigate),
        Guide(title: "Go somewhere", text: "Search for any star, planet or moon, then tap Warp to jump straight there.", about: .search),
        Guide(title: "Speed up time", text: "Inside a system, slide toward the hare and watch the planets go round.", about: .time),
        Guide(title: "Change your view", text: "Four buttons sit beside the clock. Try them.", about: .tools,
              key: [("scope", "Reset the view"), ("sparkles", "Stars on or off"),
                    (ToolIcon.orbit, "Orbit it"), (ToolIcon.around, "Look around")]),
        Guide(title: "Keep your favorites", text: "Tap the heart by a name to save it. Find it again in the menu, or send it to a friend.", about: .saved),
    ]
}

/// The first thing a new person sees: the whole sky, in either look, as they switch between the two.
struct LookChoice: View {
    let sky: Sky
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSize
    @AppStorage("look") private var look = Look.calm
    @AppStorage("mix") private var mix = -1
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
                // Side by side where the screen is short.
                let layout = verticalSize == .compact ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
                layout { switches(trying) }
                Button {
                    look = trying
                    mix = -1
                    sky.trying = nil
                    if look == .party { tint = false } // which would paint over the confetti
                    sky.openGuide(at: Date.timeIntervalSinceReferenceDate)
                } label: {
                    Text("Use this sky").font(.headline).foregroundStyle(Theme.void)
                        .frame(maxWidth: .infinity, minHeight: 50).background(Theme.pink, in: Capsule())
                }
            }
            .frame(maxWidth: 420)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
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
        .onAppear { if sky.trying == nil { sky.trying = reduceMotion ? .calm : .party } }
    }

    /// The sky, kept once it is used, and the controls, which change at once.
    @ViewBuilder private func switches(_ trying: Look) -> some View {
        choice("Sky", Look.allCases, picked: trying, label: \.label) { sky.trying = $0 }
        choice("Buttons and menus", Controls.allCases, picked: Theme.choice.controls, label: \.label) { Theme.choice.controls = $0 }
    }

    private func choice<Option: Hashable>(_ title: String, _ options: [Option], picked: Option,
                                          label: @escaping (Option) -> String, pick: @escaping (Option) -> Void) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(Theme.dim)
            HStack(spacing: 0) {
                ForEach(options, id: \.self) { option in
                    Button { pick(option) } label: {
                        Text(label(option)).frame(maxWidth: .infinity).segment(selected: picked == option)
                    }
                    .accessibilityAddTraits(picked == option ? .isSelected : [])
                }
            }
            .background(Theme.surface.opacity(0.85), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.pink, lineWidth: 1.5))
        }
    }
}

/// One card of the guide, at the foot of the sky.
struct GuideCard: View {
    let sky: Sky
    let index: Int
    @AccessibilityFocusState private var reading: Bool

    var body: some View {
        let card = Guide.cards[index], last = index == Guide.cards.count - 1
        let first = index == 0 && !sky.firstGuide // before the first launch's first card is the choice of sky
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                Text(card.title).font(.title2.bold()).foregroundStyle(Theme.ink)
                    .padding(.trailing, last ? 0 : 84) // clear of Skip this
                Text(card.text).font(.body).foregroundStyle(Theme.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                if !card.key.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), alignment: .leading)], alignment: .leading, spacing: 10) {
                        ForEach(card.key, id: \.symbol) { item in
                            HStack(spacing: 8) {
                                ToolIcon(symbol: item.symbol).foregroundStyle(Theme.pink).frame(width: 26)
                                Text(item.does).foregroundStyle(Theme.ink)
                            }
                            .font(.subheadline.weight(.semibold))
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(card.title). \(card.text) \(card.key.map { $0.does + ". " }.joined())Card \(index + 1) of \(Guide.cards.count).")
            .accessibilityIdentifier("guide-card")
            .accessibilityFocused($reading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                if !last {
                    Button { sky.closeGuide(skipped: true) } label: {
                        Text("Skip this").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.dim)
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .padding(.top, -8) // level with the title
                }
            }
            HStack {
                Button { sky.turnGuideBack(from: index, at: Date.timeIntervalSinceReferenceDate) } label: {
                    Text("Back").font(.body.weight(.semibold)).foregroundStyle(Theme.dim)
                        .frame(minWidth: 60, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .opacity(first ? 0 : 1).disabled(first).accessibilityHidden(first)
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

/// A view button's icon, the same on the button and in the guide.
struct ToolIcon: View {
    nonisolated static let orbit = "arrow.triangle.2.circlepath", around = "arrow.up.and.down.and.arrow.left.and.right"
    let symbol: String
    /// Struck through, for something switched off: sparkles has no slashed symbol of its own.
    var off = false

    var body: some View {
        Image(systemName: symbol)
            .overlay { if symbol == Self.orbit { Circle().frame(width: 3, height: 3) } }
            .overlay {
                if off {
                    ZStack {
                        Capsule().frame(width: 5, height: 26).blendMode(.destinationOut) // a gap either side of the line
                        Capsule().frame(width: 2, height: 26)
                    }
                    .rotationEffect(.degrees(45)) // between the stars, not through the big one
                }
            }
            .compositingGroup()
    }
}

/// A finger's drag, then two fingers' twist, over and over, for the guide's first card.
struct TouchHint: View {
    private enum Step: CaseIterable {
        case drag, dragged, dragBack, twist, twisted, twistBack
        var twisting: Bool { [.twist, .twisted, .twistBack].contains(self) }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let finger = Circle().fill(.white.opacity(0.25)).strokeBorder(.white, lineWidth: 2.5).frame(width: 46, height: 46)
        Group {
            if reduceMotion { finger } else {
                Color.clear.phaseAnimator(Step.allCases) { clear, step in
                    clear.overlay {
                        finger.offset(x: step == .dragged ? 70 : -70).opacity(step.twisting ? 0 : 1)
                        ZStack { finger.offset(x: -62); finger.offset(x: 62) }
                            .rotationEffect(.degrees(step == .twisted ? 45 : -45)).opacity(step.twisting ? 1 : 0)
                    }
                } animation: { step in
                    // Between the two gestures one fades into the other, with no finger moving.
                    step == .drag || step == .twist ? .easeInOut(duration: 0.5) : .easeInOut(duration: 1.6)
                }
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
