import OrreryKit
import QuartzCore
import SwiftUI

/// The whole screen: the sky, three round buttons over it, and at most one sheet.
struct SkyView: View {
    /// Sideways, a phone has no height to spare: a taller drawer there dims the sky and crowds the top bar.
    private var factsHeight: Double { verticalSize == .compact ? 110 : 150 }
    /// The facts sheet pulled all the way down: its handle alone, to drag back up.
    static let closedFactsHeight = 30.0
    /// `-debug` shows where the eye is, in the form `-pose` takes.
    static let debug = ProcessInfo.processInfo.arguments.contains("-debug")

    @Bindable var sky: Sky
    /// The Realism preference (#20), set in Preferences.swift; read here so toggling it redraws the sky at once.
    @AppStorage("realism") private var realism = false
    @AppStorage("look") private var look = Look.calm
    @AppStorage("mix") private var mix = -1
    var meter: FrameMeter?
    /// The sky options, set in Preferences.swift and kept on the device; read here so changing them redraws the sky
    /// at once, and handed to Sky for the snapshots the renderer and the tap handler read.
    @AppStorage("show") private var show = StarsToShow.all
    @AppStorage("tint") private var tint = false
    @AppStorage("cross") private var cross = true
    @AppStorage("cockpit") private var cockpit = false
    @AppStorage("backgroundStars") private var backgroundStars = true
    @AppStorage("trueScale") private var trueScale = true
    /// A window wider than it is tall (Mac, iPad sideways), where the panels can stand down the left side.
    @State private var wideWindow = false
    @State private var factsFolded = false
    /// Where the bars at the foot of the sky start, which the menu stops short of.
    @State private var barsTop = Double.infinity
    private static let dockWidth = 360.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var turning = Twist()
    @State private var lastDrag = CGSize.zero
    @State private var moved = 0.0
    @State private var pinching = false
    /// Where the facts sheet starts, in window points.
    @State private var sheetTop = Double.infinity
    /// The facts drawer's width, which the panel above it matches on every screen.
    @State private var sheetWidth: Double?
    @State private var detent = PresentationDetent.height(150)
    /// The Navigate panel is open. Free roam only, and open again each time free roam is entered.
    @State private var navigating = true
    /// The foot of the readouts at the top left, in window points, which the cockpit's heading tape keeps below.
    @State private var readoutBottom = 0.0
    /// Planet-view label sides from the last frame, so moon names do not jump
    /// sides or flicker while the clock runs.
    @State private var labelMemory = LabelHistoryMemory()

    var body: some View {
        GeometryReader { geo in
            let viewport = Viewport(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                                    height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom,
                                    top: geo.safeAreaInsets.top, bottom: !docked && sky.sheet == .facts ? factsHeight : 0,
                                    left: docked ? geo.safeAreaInsets.leading + Self.dockWidth : 0)
            ZStack(alignment: .top) {
                TimelineView(.animation) { timeline in
                    let snap = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate)
                    Canvas { ctx, _ in
                        let start = CACurrentMediaTime()
                        let drawn = Renderer(galaxy: sky.galaxy, snap: snap, viewport: viewport, realism: realism,
                                             party: sky.effects.isEmpty ? nil : Party(sky.effects, still: reduceMotion, t: timeline.date.timeIntervalSinceReferenceDate),
                                             labelMemory: labelMemory).draw(&ctx)
                        meter?.record(work: CACurrentMediaTime() - start, drawn: drawn)
                    }
                }
                .ignoresSafeArea()
                .gesture(drag(viewport).simultaneously(with: pinch).simultaneously(with: twist))
                .gesture(ScrollZoom { sky.pinch($0, at: Date.timeIntervalSinceReferenceDate) } ended: { sky.pinchEnded() })
                .accessibilityLabel("Star map")
                .accessibilityValue(systemPlanetNames)
                .accessibilityHint(hint)
                // The buttons and bars over the sky stop growing at xxxLarge text: larger, the panel, its lever and the
                // round buttons outgrow a phone's screen and run into each other. The sky's own labels still grow.
                if sky.welcome == .look { LookChoice(sky: sky) } else { Group {
                    // Under the buttons and bars, so they never take their taps.
                    let wide = geo.size.width > geo.size.height
                    // In landscape the menu rail reaches the cross's height, so the tag keeps out of the rail's column.
                    let rail = wide ? geo.safeAreaInsets.trailing + 16 + MenuBar.width + 8 : 0
                    // Under the cross, so the star tag reads over the tapes. The largest text sizes leave the tapes and
                    // ladder no room clear of the controls.
                    if roaming && cockpit {
                        CockpitHUD(sky: sky, viewport: viewport, tapes: !textSize.isAccessibilitySize,
                                   below: readoutBottom)
                    }
                    if roaming {
                        CenterCross(sky: sky, viewport: viewport, cross: cross, cockpit: cockpit, realism: realism,
                                    above: navigating && wide && geo.size.height < 500, trailing: rail)
                    }
                    if case .locked = sky.place { OpenButton(sky: sky, viewport: viewport) }
                    // Over the open button, so a tap on the heart by the star's name saves the star
                    // and never also opens its system (#55).
                    if case .locked = sky.place { LockedStarName(sky: sky, viewport: viewport) }
                    // The bars keep to the foot of the sky, riding just above the facts sheet through its medium height
                    // (a little over half the screen), after which the large sheet covers them: Navigate in free roam,
                    // the zoom bar in the locked view, and the time bar in a system, so the clock never scrolls away with
                    // the facts sheet (#31). Taller than the screen (Navigate in landscape at large text sizes), they
                    // scroll. The zoom and time bars are as wide as the sheet.
                    let lift = !docked && sky.sheet == .facts ? max(0, geo.safeAreaInsets.top + geo.size.height - max(sheetTop, viewport.height / 3) + 8) : 0
                    if docked {
                        VStack(spacing: 8) {
                            if sky.sheet == .facts {
                                FactsSheet(sky: sky, folded: $factsFolded)
                                    .fixedSize(horizontal: false, vertical: factsFolded)
                                    .padding(.bottom, factsFolded ? 14 : 0)
                                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
                                    .clipShape(RoundedRectangle(cornerRadius: 18))
                                    .padding(.horizontal, 16)
                            }
                            Spacer(minLength: 0)
                            bars(viewport)
                        }
                        .frame(width: Self.dockWidth)
                        // Below the breadcrumb, and the locked view's banner.
                        .padding(.top, 108)
                        .padding(.bottom, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    } else {
                        ViewThatFits(in: .vertical) {
                            bars(viewport)
                            ScrollView { bars(viewport) }.defaultScrollAnchor(.bottom)
                        }
                        .onGeometryChange(for: Double.self) { $0.frame(in: .global).minY } action: { barsTop = $0 }
                        .padding(.bottom, lift)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    }
                    // Over the bars, so Search, About, Roam and the menu rail keep their taps when the bars fill the
                    // screen and scroll. The rail hangs under Search and About (and the locked view's banner), its own
                    // column, so no bar, panel or sheet below can push it off the screen.
                    HStack(alignment: .top, spacing: 0) {
                        VStack(alignment: .leading, spacing: 8) {
                            Chrome(sky: sky)
                            VStack(alignment: .leading, spacing: 4) {
                                if Self.debug { PoseReadout(sky: sky) }
                                if roaming { TravelReadoutView(sky: sky, cockpit: cockpit) }
                            }
                            .onGeometryChange(for: Double.self) { $0.frame(in: .global).maxY } action: { readoutBottom = $0 }
                        }
                        Spacer(minLength: 0)
                        // An expanded drawer lifts the full-width panel into the menu's column on a phone,
                        // which leaves room for Search alone.
                        let lifted = !docked && sky.sheet == .facts && horizontalSize == .compact && (detent == .medium || detent == .large)
                        if verticalSize != .compact {
                            VStack(spacing: 8) {
                                if lifted {
                                    RoundButton(symbol: "magnifyingglass", label: "Search") { sky.overlay = .search }
                                } else {
                                    let rail = horizontalSize == .compact ? 60.0 : 160
                                    // What is left above the bars, less the chevron, the zoom control and the gaps.
                                    let foot = docked ? viewport.height : min(barsTop, viewport.height)
                                    menu(roaming, room: foot - viewport.top - 44 - (rail + 72) - 20)
                                    ZoomRail(sky: sky, length: rail)
                                }
                            }
                            .padding(.top, 4)
                            .padding(.trailing, 16)
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
                if sky.welcome == .guide(0) { TouchHint().ignoresSafeArea() }
                // Flat along the top of a sideways phone.
                if verticalSize == .compact, sky.welcome != .look {
                    menu(roaming, room: viewport.width)
                        .padding(.top, 4)
                        .padding(.trailing, 16)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            }
        }
        .background(Theme.void)
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { wideWindow = $0 }
        .onChange(of: backgroundStars, initial: true) { sky.background = backgroundStars }
        .onChange(of: trueScale, initial: true) { sky.prefer(trueScale: trueScale, at: Date.timeIntervalSinceReferenceDate) }
        .onChange(of: reduceMotion, initial: true) { sky.reduceMotion = reduceMotion }
        .onChange(of: show, initial: true) { sky.show = show }
        .onChange(of: tint, initial: true) { sky.tint = tint }
        .onChange(of: sky.trying.map { Effects($0, mix: -1) } ?? Effects(look, mix: mix), initial: true) { _, effects in sky.effects = effects }
        .onChange(of: roaming && cockpit, initial: true) { _, upright in
            Orientations.upright = upright // then ask again which way up the screen may be, so it turns at once
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                for window in scene.windows { window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
            }
        }
        .onChange(of: roaming) { navigating = roaming } // entering free roam opens Navigate; leaving closes it
        .sheet(item: Binding(get: { docked && sky.sheet == .facts ? nil : sky.sheet }, set: { if $0 == nil { sky.overlay = nil } })) { sheet in
            switch sheet {
            case .facts:
                FactsSheet(sky: sky, expand: detent == .height(factsHeight) ? { detent = verticalSize == .compact ? .large : .medium } : nil)
                    .onGeometryChange(for: Double.self) { $0.frame(in: .global).minY } action: { sheetTop = $0 }
                    .onGeometryChange(for: Double.self) { $0.frame(in: .global).width } action: { if sky.sheet == .facts { sheetWidth = $0 } } // a closing sheet shrinks
                    .onAppear { detent = .height(factsHeight) }
                    .onChange(of: verticalSize) { detent = .height(factsHeight) }
                    .presentationDetents([.height(Self.closedFactsHeight), .height(factsHeight), .medium, .large],
                                         selection: $detent)
                    // A sideways phone has no medium height, so the sky stays live up to the short one there.
                    .presentationBackgroundInteraction(.enabled(upThrough: verticalSize == .compact ? .height(factsHeight) : .medium))
                    .interactiveDismissDisabled()
                    // Sideways, a phone would otherwise give the sheet the whole screen.
                    .background(EdgeAttachedSheet())
                    .presentationBackground(Theme.surface)
            case .search: SearchSheet(sky: sky).presentationBackground(Theme.surface)
            case .about: AboutSheet(sky: sky).presentationBackground(Theme.surface)
            case .saved: PlacesSheet(sky: sky, recent: false).presentationBackground(Theme.surface)
            case .recents:
                PlacesSheet(sky: sky, recent: true).presentationDetents([.medium, .large])
                    .presentationBackground(Theme.surface)
            case .preferences: PreferencesSheet(sky: sky).presentationBackground(Theme.surface)
            }
        }
    }

    /// Every row where there is room; otherwise as many whole rows as fit above the "more" arrow.
    private func menu(_ roaming: Bool, room: Double) -> some View {
        let count = roaming ? 8 : 7
        return MenuBar(sky: sky, navigating: roaming ? $navigating : nil,
                       visible: room >= Double(count) * 52 ? count : max(2, Int((room - 44) / 52)))
    }

    /// Without a drawer on screen there is nothing to match, and the panel spans the screen.
    private var drawerWidth: Double? { !docked && sky.sheet == .facts ? sheetWidth : nil }

    private var docked: Bool { wideWindow && horizontalSize == .regular && verticalSize == .regular && !roaming }

    /// The bars at the foot of the sky: the zoom bar, Navigate or the trip bar, or the time bar.
    private func bars(_ viewport: Viewport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if case .guide(let card) = sky.welcome {
                switch Guide.cards[card].about {
                case .navigate: NavigatePanel(sky: sky, navigating: .constant(true)).overlay { Color.clear.lit(true, radius: 18).frame(maxWidth: 560).padding(.horizontal, 16) } // as wide as the panel
                case .time: TimeBar(sky: sky, viewport: viewport).lit(true, radius: 18).padding(.horizontal, 16)
                case .tools: TimeBar(sky: sky, viewport: viewport).padding(.horizontal, 16) // which lights the four itself
                default: EmptyView()
                }
                GuideCard(sky: sky, index: card)
            } else { controls(viewport) }
        }
    }

    @ViewBuilder private func controls(_ viewport: Viewport) -> some View {
        Group {
            if sky.welcome == .note {
                NoteBar(title: "No problem!", text: Text("The guide is always here. Tap \(Image(systemName: "questionmark.circle")) in the menu.")) { sky.putAwayNote() }
                    .padding(.horizontal, 16)
            }
            if let far = sky.asking { AskBar(sky: sky, star: far.star, parsecs: far.parsecs).padding(.horizontal, 16) }
            if sky.badLink || sky.shared != nil { LinkBar(sky: sky).padding(.horizontal, 16) }
            if case .locked = sky.place { ZoomBar(sky: sky, viewport: viewport).drawerWide(drawerWidth) }
            if navigating && roaming { NavigatePanel(sky: sky, navigating: $navigating) }
            if roaming && !navigating { TripBar(sky: sky, navigating: $navigating).padding(.horizontal, 16) }
            // Nothing to animate around a star with no planets.
            if case .system(let id, _, _) = sky.place {
                if sky.galaxy.star(id)?.planets.isEmpty == false {
                    TimeBar(sky: sky, viewport: viewport).drawerWide(drawerWidth)
                } else {
                    HStack(spacing: 4) { ViewTools(sky: sky); ViewModeSwitch(sky: sky) }.drawerWide(drawerWidth)
                }
            }
        }
    }

    private var roaming: Bool {
        if case .roam = sky.place { return true }
        return false
    }

    /// The planet names drawn beside their dots in a system, for VoiceOver: the canvas text itself
    /// is not an accessibility element. Empty outside a system.
    private var systemPlanetNames: String {
        guard case .system(let id, _, _) = sky.place, let star = sky.galaxy.star(id) else { return "" }
        return star.planets.map(\.shortName).joined(separator: ", ")
    }

    private var hint: String {
        if case .roam = sky.place { return "Drag to look around, spread to move forward, pinch to move back, tap a star to warp to it." }
        return "Drag to turn, pinch to zoom, tap a star to warp to it."
    }

    /// One finger turns the view or tilts a system; a touch that barely moves is a tap.
    private func drag(_ viewport: Viewport) -> some Gesture {
        // Window space, like the full-screen canvas; local space starts below the top safe area.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                let dx = value.translation.width - lastDrag.width, dy = value.translation.height - lastDrag.height
                lastDrag = value.translation
                moved += abs(dx) + abs(dy)
                if !pinching { sky.drag(dx: dx, dy: dy, side: min(viewport.width, viewport.height), at: Date.timeIntervalSinceReferenceDate) }
            }
            .onEnded { value in
                if moved < 12 { sky.tap(at: SIMD2(value.location.x, value.location.y), in: viewport, at: Date.timeIntervalSinceReferenceDate) }
                lastDrag = .zero
                moved = 0
            }
    }

    /// Two fingers twisting roll the view (#61). The first few degrees are ignored, so a pinch stays level.
    private var twist: some Gesture {
        // Not minimumAngleDelta: a pinch that never turned that far left every gesture on the sky dead.
        RotateGesture(minimumAngleDelta: .zero)
            .onChanged { value in
                guard let radians = turning.turn(to: value.rotation.radians) else { return }
                pinching = true
                moved = .infinity
                sky.twist(radians, at: Date.timeIntervalSinceReferenceDate)
            }
            .onEnded { _ in
                turning = Twist()
                pinching = false
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                pinching = true
                moved = .infinity // a pinch is never a tap
                sky.pinch(value.magnification, at: Date.timeIntervalSinceReferenceDate)
            }
            .onEnded { _ in
                pinching = false
                sky.pinchEnded()
            }
    }
}

/// What a friend's link opened, with Save to keep it; or that it could not be opened.
private struct LinkBar: View {
    let sky: Sky

    var body: some View {
        NoteBar(title: sky.shared?.title ?? "This link can’t be opened",
                text: Text(sky.shared == nil ? "It may be cut short, or need a newer Other Suns." : "Shared with you"),
                close: { sky.putAwayLink() }) {
            if let shared = sky.shared, !sky.favorites.contains(shared.object) {
                Button { sky.keepShared() } label: { Text("Save").barButton() }.accessibilityLabel("Save shared location")
            }
        }
    }
}

/// Asks before a tap on a far star leaves for it.
private struct AskBar: View {
    let sky: Sky
    let star: Star.ID
    let parsecs: Double

    var body: some View {
        NoteBar(title: "Go to \(star)?", text: Text("\(countdownText(parsecs: parsecs, speed: 0)) away"),
                close: { sky.answer(go: false, at: Date.timeIntervalSinceReferenceDate) }) {
            Button { sky.answer(go: true, at: Date.timeIntervalSinceReferenceDate) } label: { Text("Go").barButton() }
        }
    }
}

private extension View {
    func barButton() -> some View {
        font(.subheadline.weight(.semibold)).foregroundStyle(Theme.void)
            .padding(.horizontal, 14).frame(minHeight: 44).background(Theme.pink, in: Capsule())
    }
}

/// "Tap to open" under the circled star, as a real button: a pink-outlined pill filling the
/// bottom of the layout's open box. The star's name and its heart sit in the box's top (LockedStarName, over
/// this button), so the whole box — name and pill, at least 44 points each way — is the tap target, and it
/// always opens the system.
private struct OpenButton: View {
    let sky: Sky
    let viewport: Viewport

    var body: some View {
        TimelineView(.animation) { timeline in
            let snap = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate)
            // Not drawn at all when there is no button, so it never takes a tap meant for the sky.
            if let label = sky.galaxy.openLabel(snap, viewport) {
                Button { sky.open(label.star.id, at: Date.timeIntervalSinceReferenceDate) } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0) // the name's line, drawn over this by LockedStarName
                        HStack(spacing: 4) {
                            Text("Tap to open")
                            Image(systemName: "chevron.right").font(.caption.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.surface.opacity(0.85), in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.pink, lineWidth: 1.5))
                    }
                    .frame(width: label.box.size.x, height: label.box.size.y)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.pink)
                .accessibilityLabel("Open \(label.star.name)")
                .accessibilityIdentifier("open-system")
                .position(x: label.box.center.x, y: label.box.center.y)
            }
        }
        .ignoresSafeArea()
    }
}

/// The circled object's name on the sky, with the flat save heart immediately left of it (#55) while
/// you are close to a star or a galaxy — the same conditions the floating heart showed under, fading as
/// you back away. A cluster's heart is in its facts panel instead, so its name stands alone here, as does
/// a star's from far away. The name and heart together stay centred where the name alone was: the
/// heart's slot grows with its fade, so the name slides over as the heart comes in rather than jumping.
/// The name itself takes no tap — the open button under it and the sky keep theirs — and the heart,
/// drawn over that button, takes only its own.
private struct LockedStarName: View {
    let sky: Sky
    let viewport: Viewport

    var body: some View {
        TimelineView(.animation) { timeline in
            let snap = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate)
            if let layout = sky.galaxy.focus(snap, viewport) {
                let alpha = sky.galaxy.skyHeartAlpha(snap)
                HStack(spacing: 0) {
                    if alpha > 0 {
                        SaveHeartButton(sky: sky, object: .star(layout.star.id), glyph: .body)
                            .lit(sky.lit == .saved, radius: 22)
                            .frame(width: 44 * alpha)
                            .opacity(alpha)
                    }
                    Text(layout.star.name)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true) // the switch already names the star
                }
                // nameAt is the top centre of the name's line; the row is centred on that line.
                .position(x: layout.nameAt.x, y: layout.nameAt.y + 9)
            }
        }
        .ignoresSafeArea()
    }
}

/// Free roam's center cross, where the eye looks, and under it the planet the cross is on, or else the one star `Galaxy.tagged` names: the star the cross
/// points at, or else one within a light year, with its distance counting down as the eye nears it. The tag stays put
/// under the cross, so nothing pops up or moves. With the cross off in Preferences, the tag still shows. While the
/// cockpit HUD shows, its flight path marker takes the cross's place (`CenterMark`).
private struct CenterCross: View {
    let sky: Sky
    let viewport: Viewport
    /// The Center cross and Cockpit HUD settings.
    let cross: Bool
    let cockpit: Bool
    let realism: Bool
    /// The tag goes over the cross rather than under it: sideways, the open Navigate panel is where it would be.
    var above = false
    /// How far in from the right edge the tag must stay (the menu rail's column in landscape); 0 for none.
    var trailing = 0.0

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let snap = sky.snapshot(at: t), speed = abs(sky.trip(at: t).speed) * Scale.parsecs
            let tag = sky.galaxy.taggedPlanet(snap, viewport).map { planetTagText($0.planet, parsecs: $0.distance * Scale.parsecs, speed: speed) }
                ?? sky.galaxy.tagged(snap, realism: realism).map { starTagText($0.star, parsecs: $0.distance * Scale.parsecs, speed: speed) }
            let mark = CenterMark(cross: cross, cockpit: cockpit)
            ZStack(alignment: .top) {
                if mark != .none {
                    Path { path in
                        let c = 26.0
                        if mark == .cross {
                            // Four arms around an open middle about as wide as `Galaxy.aim`, so the star pointed at shows.
                            for (x, y) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                                path.move(to: CGPoint(x: c + x * 5, y: c + y * 5))
                                path.addLine(to: CGPoint(x: c + x * 11, y: c + y * 11))
                            }
                        } else {
                            // The flight path marker: a ring with wings and a fin, as the mock draws it.
                            path.addEllipse(in: CGRect(x: c - 9, y: c - 9, width: 18, height: 18))
                            for (from, to) in [((c - 9, c), (c - 26, c)), ((c + 9, c), (c + 26, c)), ((c, c - 9), (c, c - 19))] {
                                path.move(to: CGPoint(x: from.0, y: from.1))
                                path.addLine(to: CGPoint(x: to.0, y: to.1))
                            }
                        }
                    }
                    .stroke(mark == .cross ? Theme.ink.opacity(0.6) : Theme.turquoise, lineWidth: 1.5)
                    .frame(width: 52, height: 52)
                    .position(x: viewport.width / 2, y: viewport.height / 2)
                    // Decorative, so VoiceOver skips it; `-debug` shows it to the UI tests.
                    .accessibilityElement()
                    .accessibilityLabel(mark == .cross ? "cross" : "flight path")
                    .accessibilityIdentifier("center-mark")
                    .accessibilityHidden(!SkyView.debug)
                }
                if let tag {
                    Text(tag)
                        .font(.caption.weight(.medium))
                        .monospacedDigit() // the countdown's digits hold their width as it counts
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.surface.opacity(0.85), in: Capsule())
                        .frame(maxWidth: viewport.width - 32 - trailing)
                        .accessibilityIdentifier("star-tag")
                        .padding(.trailing, trailing)
                        // Just under the cross, or just over it, whatever its size.
                        .frame(height: above ? viewport.height / 2 - 20 : nil, alignment: .bottom)
                        .padding(.top, above ? 0 : viewport.height / 2 + 20)
                }
            }
            // Flexible, not the viewport's size: a fixed full-screen height made the ZStack taller than the safe area
            // and pushed the bottom bars below the screen's edge.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct Chrome: View {
    let sky: Sky

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                if let back = sky.galaxy.backLabel(place: sky.place, planetView: sky.planetView) {
                    // The breadcrumb switch (#57): ( Galaxy | Sun ) in a system, ( Sun | Jupiter ) in a
                    // planet view. The filled segment is where you are; the plain one is one step back,
                    // labeled with where it goes (#30). A long star name truncates instead of pushing
                    // Search and About off screen; where you are never does.
                    let deep = sky.planetView != nil
                    PlaceSwitch(rootTitle: deep ? "Galaxy" : nil, root: {
                        sky.back(at: Date.timeIntervalSinceReferenceDate)
                        sky.back(at: Date.timeIntervalSinceReferenceDate)
                    }, backTitle: back.title, currentTitle: back.currentTitle,
                                backSymbol: deep ? nil : "chevron.backward", backAccessibilityLabel: back.accessibilityLabel,
                                backKeepsWhole: false) { sky.back(at: Date.timeIntervalSinceReferenceDate) }
                }
                Spacer(minLength: 0)
            }
            if case .locked(let id, _) = sky.place {
                // ( Roam | <star> ): the star segment filled, because that is where you are (#57).
                // Roam never truncates; a long star name does, and VoiceOver still hears it whole.
                HStack(spacing: 0) {
                    PlaceSwitch(backTitle: "Roam", currentTitle: id,
                                backSymbol: nil,
                                backAccessibilityLabel: "Roam", currentIdentifier: "viewing",
                                backKeepsWhole: true) { sky.roam(at: Date.timeIntervalSinceReferenceDate) }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}

/// The menu down the right edge, most used first: Search, Navigate in free roam, the way home, Saved and Recent
/// locations, Preferences and About. It folds away to its chevron, and scrolls where the screen is too short for all.
private struct MenuBar: View {
    static let width = 44.0
    private static let height = 52.0
    @Environment(\.verticalSizeClass) private var verticalSize
    let sky: Sky
    /// Whether the Navigate panel is open; nil outside free roam, where there is no Navigate.
    let navigating: Binding<Bool>?
    /// How many whole rows show before it scrolls.
    let visible: Int
    @AppStorage("menuOpen") private var unfolded = true
    private var open: Bool { unfolded || lit != nil }
    /// The row the guide, or the note after it, is pointing at.
    private var lit: String? {
        switch sky.welcome {
        case .note: "Guide"
        case .guide(let card):
            switch Guide.cards[card].about {
            case .search: "Search"
            case .saved: "Saved locations"
            default: nil
            }
        case .look, nil: nil
        }
    }
    /// The first row showing.
    @State private var top: String?

    var body: some View {
        // Flat along the top on a sideways phone, where a column would run into the full-width panels.
        let flat = verticalSize == .compact
        let row = flat ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        let ids = ["Search"] + (navigating == nil ? [] : ["Navigate"]) + ["Home", "Saved locations", "Recent locations", "Preferences", "Guide", "About"]
        let shown = min(visible, ids.count)
        let first = top.flatMap(ids.firstIndex) ?? 0
        let atEnd = first >= ids.count - shown
        let shape = RoundedRectangle(cornerRadius: 22)
        row {
            cap(flat ? (open ? "chevron.right" : "chevron.left") : (open ? "chevron.up" : "chevron.down"),
                open ? "Hide menu" : "Show menu", flat: flat) { unfolded = !open }
            if open {
                ScrollView(flat ? .horizontal : .vertical) {
                    row { items }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned) // rests on whole rows, so none is ever cut off
                .scrollPosition(id: $top, anchor: flat ? .leading : .top)
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
                .frame(width: flat ? Double(shown) * Self.width : Self.width, height: flat ? Self.height : Double(shown) * Self.height)
                .accessibilityIdentifier("menu")
                if shown < ids.count {
                    // One row further, and from the last one back to the first.
                    cap(atEnd ? (flat ? "chevron.left.2" : "chevron.up.2") : (flat ? "chevron.right.2" : "chevron.down"),
                        atEnd ? "Back to the first menu item" : "More menu items", flat: flat) {
                        withAnimation { top = ids[atEnd ? 0 : first + 1] }
                    }
                }
            }
        }
        .onChange(of: lit, initial: true) { if let lit { top = lit } } // scrolls to it where the menu is cut short
        .foregroundStyle(Theme.ink)
        .background(Theme.surface.opacity(0.85), in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [Theme.pink, Theme.purple, Theme.turquoise],
                                                   startPoint: flat ? .leading : .top,
                                                   endPoint: flat ? .trailing : .bottom), lineWidth: 1.5))
    }

    private func cap(_ symbol: String, _ label: String, flat: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold))
                .frame(width: Self.width, height: flat ? Self.height : Self.width)
                .background { Rectangle().fill(Theme.button) }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder private var items: some View {
        item("magnifyingglass", "Search") { sky.overlay = .search }
        if let navigating {
            Button { navigating.wrappedValue.toggle() } label: {
                RocketIcon(size: 22).frame(width: Self.width, height: Self.height).contentShape(Rectangle())
            }
            .background { Rectangle().fill(navigating.wrappedValue ? Theme.purple.opacity(0.45) : .clear) }
            .accessibilityLabel("Navigate")
            .accessibilityAddTraits(navigating.wrappedValue ? .isSelected : [])
            .id("Navigate")
        }
        item("house", "Home") { sky.visit(Sky.home, at: Date.timeIntervalSinceReferenceDate) }
        item("heart", "Saved locations") { sky.overlay = .saved }
        item("clock", "Recent locations") { sky.overlay = .recents }
        item("gearshape", "Preferences") { sky.overlay = .preferences }
        item("questionmark", "Guide") { sky.openGuide(at: Date.timeIntervalSinceReferenceDate) }
        item("info", "About") { sky.overlay = .about }
    }

    private func item(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold))
                .frame(width: Self.width, height: Self.height)
                .foregroundStyle(lit == label ? Theme.void : Theme.ink)
                .background { if lit == label { Circle().fill(Theme.pink).padding(3).shadow(color: Theme.pink, radius: 8) } }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .id(label)
    }
}

/// The system view's time bar, as the web's #time panel: Play/Pause, Today, the simulated date, a log-scale speed
/// slider and the rate in words, pinned at the foot of the sky where the facts sheet cannot scroll it away (#31).
private struct TimeBar: View {
    let sky: Sky
    let viewport: Viewport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                playPause
                if positionsKnown { today }
                Spacer(minLength: 0)
                TimelineView(.periodic(from: .now, by: 0.1)) { timeline in // zoom has no change to watch for
                    AwayReadout(sky: sky, viewport: viewport, t: timeline.date.timeIntervalSinceReferenceDate)
                }
                Spacer(minLength: 0)
                ViewTools(sky: sky).lit(sky.lit == .tools, radius: 22)
            }
            // The date on its own line: beside the rate, with the menu rail taking
            // the bar's right end (#47), it was squeezed to a sliver on a phone.
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rateText(speed: sky.clock.speed))
                        .foregroundStyle(Theme.pink)
                        .accessibilityIdentifier("rate")
                    date
                }
                Spacer(minLength: 8)
                ViewModeSwitch(sky: sky).lit(sky.lit == .tools, radius: 22)
            }
            speedRow
        }
        .font(.subheadline)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
    }

    private var playPause: some View {
        Button { sky.togglePlay(at: Date.timeIntervalSinceReferenceDate) } label: {
            Image(systemName: sky.clock.playing ? "pause.fill" : "play.fill")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Theme.button, in: Circle())
        }
        .accessibilityLabel(sky.clock.playing ? "Pause" : "Play")
    }

    /// Today means nothing where a planet's real place is unknown, so it is not offered there.
    private var positionsKnown: Bool {
        guard case .system(let id, _, _) = sky.place, let star = sky.galaxy.star(id) else { return true }
        return star.positionsKnown
    }

    private var today: some View {
        Button { sky.today(at: Date.timeIntervalSinceReferenceDate) } label: {
            Text("Today").font(.subheadline.weight(.semibold)).pill(Theme.button)
        }
        .fixedSize()
    }

    /// The simulated date, ten times a second as it was in the facts sheet; no per-frame redraw.
    private var date: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let jd = sky.clock.jd(at: timeline.date.timeIntervalSinceReferenceDate)
            Text(Date(timeIntervalSince1970: (jd - 2440587.5) * 86400), format: .dateTime.day().month(.abbreviated).year())
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("date")
        }
    }

    /// The slider between its buttons, as the Navigate lever's row: turtle and hare step the pace a little, the ones
    /// outside them jump to the ends.
    private var speedRow: some View {
        HStack(spacing: 0) {
            speedButton("backward.end.fill", "Slowest") { Clock.speedRange.lowerBound }
            speedButton("tortoise.fill", "A little slower") { sky.clock.speed - Self.nudge }
            slider
            speedButton("hare.fill", "A little faster") { sky.clock.speed + Self.nudge }
            speedButton("forward.end.fill", "Fastest") { Clock.speedRange.upperBound }
        }
    }

    /// One tap of the turtle or hare, in log10 of days a second: about a quarter faster or slower.
    private static let nudge = 0.1

    private func speedButton(_ symbol: String, _ label: String, speed: @escaping () -> Double) -> some View {
        Button { sky.setSpeed(clamped(speed()), at: Date.timeIntervalSinceReferenceDate) } label: {
            Image(systemName: symbol)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 36, height: 44) // narrower than 44: four share the row with the slider
                .contentShape(Rectangle())
        }
        .foregroundStyle(Theme.dim)
        .accessibilityLabel(label)
    }

    private func clamped(_ speed: Double) -> Double {
        min(Clock.speedRange.upperBound, max(Clock.speedRange.lowerBound, speed))
    }

    /// Log scale, -3 to 4, as the web's slider: every part of its length speeds time up by the same ratio. The
    /// slider's value is the speed itself, log10 of days a second, clamped to its ends for a pace outside them.
    /// No `step:`: iOS 26 draws a tick for each, and 700 of them ran together into a faint line under the track.
    private var slider: some View {
        Slider(value: Binding(get: { clamped(sky.clock.speed) },
                              set: { sky.setSpeed($0, at: Date.timeIntervalSinceReferenceDate) }),
               in: Clock.speedRange) { Text("Speed of time") }
            .tint(Theme.pink)
            .accessibilityValue(rateText(speed: sky.clock.speed))
    }
}

/// The two-segment switch that says where you are and the one step back (#57): ( Roam | Kepler-272 )
/// in the locked view, ( Galaxy | Sun ) in a system, ( Sun | Jupiter ) in a planet view. The right
/// segment, where you are, is filled pink and tapping it does nothing; the plain left segment goes
/// one step back. A pink-outlined pill alone read as switched on, which is the confusion this fixes:
/// filled means here, plain means tap to go there. Both segments are 44-point targets; the segment
/// that must stay whole (`backKeepsWhole`: Roam in the locked view, where you are in the back
/// switch) never truncates, the other gives way first at large text sizes and in landscape.
private struct PlaceSwitch: View {
    /// The level above the one-step-back segment, in a planet view.
    var rootTitle: String?
    var root: () -> Void = {}
    let backTitle: String
    let currentTitle: String
    /// nil draws the rocket that stands for free roam.
    let backSymbol: String?
    let backAccessibilityLabel: String
    var currentIdentifier: String?
    let backKeepsWhole: Bool
    let back: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let rootTitle {
                Button(action: root) {
                    Label(rootTitle, systemImage: "chevron.backward").segment(selected: false)
                }
                .accessibilityLabel("Back to the galaxy")
            }
            Button(action: back) {
                Group {
                    if let backSymbol { Label(backTitle, systemImage: backSymbol) }
                    else if rootTitle != nil { Text(backTitle) }
                    else { Label { Text(backTitle) } icon: { RocketIcon() } }
                }
                .segment(selected: false)
            }
            .layoutPriority(backKeepsWhole ? 1 : 0)
            .accessibilityLabel(backAccessibilityLabel)
            Button {} label: {
                Text(currentTitle).segment(selected: true)
            }
            .layoutPriority(backKeepsWhole ? 0 : 1)
            .accessibilityLabel(currentTitle)
            .accessibilityIdentifier(currentIdentifier ?? "")
            .accessibilityAddTraits(.isSelected)
        }
        .buttonStyle(.plain)
        .background(Theme.surface.opacity(0.85), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.pink, lineWidth: 1.5))
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// As wide as the facts drawer and centred like it; inset from the edges until the drawer has been measured.
    fileprivate func drawerWide(_ width: Double?) -> some View {
        frame(maxWidth: width ?? .infinity).padding(.horizontal, width == nil ? 16 : 0).frame(maxWidth: .infinity)
    }

    /// One segment of the place switch: filled pink where you are, plain pink text one step back.
    func segment(selected: Bool) -> some View {
        font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 14)
            .frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(selected ? Theme.void : Theme.pink)
            .background(selected ? Theme.pink : Color.clear, in: Capsule())
            .contentShape(Capsule())
    }
}

/// Free roam's Navigate panel: where to, from the saved locations, and the two-way speed lever, with a dead zone at
/// its center zero. Choose a destination, push the lever forward, and the trip starts; pull it back to back up.
private struct NavigatePanel: View {
    let sky: Sky
    @Binding var navigating: Bool
    /// At most this wide: in landscape, narrower, so the panel stops short of the center cross.
    var width = 460.0
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Compact in landscape on a phone, where the panel must stay short.
    @Environment(\.verticalSizeClass) private var heightClass
    @AppStorage("cockpit") private var cockpit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Stop here, Resume and Cancel sit beside the readout, which is as tall as they are, so a trip starting or
            // stopping does not change the panel's height. At accessibility text sizes there is no room beside it.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                readout
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                TripBar(sky: sky, navigating: $navigating, short: true).layoutPriority(1) // the readout shrinks first
            }
            lever // with the two empty corners beside its scale filled
                .overlay(alignment: .bottomLeading) { pinButton }
                .overlay(alignment: .bottomTrailing) { hudSwitch }
        }
        .font(.subheadline)
        .foregroundStyle(Theme.ink)
        .padding(12)
        .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("navigate-panel")
        // The whole width of an upright phone; no wider than is comfortable elsewhere, and centred.
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }

    /// When a pin was last dropped, for the button to say so a moment.
    @State private var pinned: Date?

    /// Keeps where you are, which way you face, the date and the speed of time in the saved locations.
    private var pinButton: some View {
        Button {
            let kept = sky.pin(at: Date.timeIntervalSinceReferenceDate)
            UINotificationFeedbackGenerator().notificationOccurred(kept ? .success : .error)
            if kept { pinned = .now }
        } label: {
            HStack(spacing: 4) {
                PinIcon().fill(style: FillStyle(eoFill: true)).frame(width: 9, height: 12)
                Text(pinned == nil ? "Save" : "Saved")
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(pinned == nil ? Theme.dim : Theme.void)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(pinned == nil ? .clear : Theme.turquoise, in: Capsule())
            .overlay(Capsule().strokeBorder(pinned == nil ? Theme.dim.opacity(0.4) : Theme.turquoise))
            .frame(width: 72, height: heightClass == .compact ? 24 : 44) // as the HUD switch across from it
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Save this position")
        .accessibilityValue(pinned == nil ? "" : "saved")
        .accessibilityIdentifier("pin")
        .task(id: pinned) {
            guard pinned != nil, (try? await Task.sleep(for: .seconds(1.5))) != nil else { return }
            pinned = nil
        }
    }

    /// The cockpit HUD, on or off.
    private var hudSwitch: some View {
        Button { cockpit.toggle() } label: {
            Text("HUD")
                .font(.caption.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(cockpit ? Theme.void : Theme.dim)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(cockpit ? Theme.turquoise : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(cockpit ? Theme.turquoise : Theme.dim.opacity(0.4)))
                .frame(width: 72, height: heightClass == .compact ? 24 : 44) // the two arrows' width, the scale's height
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cockpit HUD")
        .accessibilityAddTraits(cockpit ? .isSelected : [])
        .accessibilityIdentifier("cockpit-hud")
    }

    /// The lever, -1 to 1 with the center zero ticked. Read from the trip at each frame, so during a halt the thumb
    /// slides to the center in step with the slowing. Logarithmic each way, so every part of its length speeds up by
    /// the same ratio; inside the dead zone it reads 0, so the thumb drops into the center. The arrows each side step
    /// it to the next notch, and the scale under it jumps to the notch tapped.
    private var lever: some View {
        // Frames only while a halt is sliding the thumb; otherwise the stored trip is the whole story.
        let halting = if case .halting = sky.trip { true } else { false }
        return TimelineView(.animation(paused: !halting)) { timeline in
            let speed = sky.trip(at: timeline.date.timeIntervalSinceReferenceDate).speed
            HStack(alignment: .top, spacing: 0) {
                end(forward: false)
                step(forward: false)
                VStack(spacing: 0) {
                    Slider(value: Binding(get: { Lever.position(of: speed) }, set: set), in: -1...1) { Text("Speed") }
                        .tint(Theme.pink)
                        .frame(minHeight: 44)
                        .overlay { // the center zero marker, under the thumb's travel
                            Rectangle().fill(Theme.ink).frame(width: 2, height: 14).allowsHitTesting(false)
                        }
                        .accessibilityValue(speedText(speed))
                    scale
                }
                step(forward: true)
                end(forward: true)
            }
            .sensoryFeedback(.selection, trigger: speed == 0) // a click into the dead zone and out of it
        }
    }

    /// How far in from each end of the slider the thumb's center stops, so a notch sits where the thumb would. Measured
    /// on the iOS 26 slider at rest: half its thumb's width.
    private static let thumbInset = 19.0
    @State private var scaleWidth = 0.0

    /// Every notch ticked, a few named, and the whole row a tap target for the nearest notch.
    private var scale: some View {
        let track = max(1, scaleWidth - 2 * Self.thumbInset)
        let x = { (speed: Double) in Self.thumbInset + (Lever.position(of: speed) + 1) / 2 * track }
        return ZStack(alignment: .top) {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 0) // the full width, so the center is the slider's
            ForEach(Lever.ladder, id: \.self) { notch in
                VStack(spacing: 2) {
                    Rectangle().fill(notch == 0 ? Theme.ink : Theme.dim).frame(width: 1.5, height: notch == 0 ? 8 : 5)
                    if let label = Lever.label(of: notch) { Text(label) }
                }
                .fixedSize()
                .alignmentGuide(HorizontalAlignment.center) { $0.width / 2 - (x(notch) - scaleWidth / 2) }
            }
        }
        .font(.caption2)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // larger, "1 AU" runs into "1 ly"; the readout above says it in full
        .foregroundStyle(Theme.dim)
        .frame(maxWidth: .infinity, minHeight: heightClass == .compact ? 24 : 44, alignment: .top) // a tap target for the notches; shorter in landscape, where the arrows step them too
        .contentShape(Rectangle())
        .onGeometryChange(for: Double.self) { $0.size.width } action: { scaleWidth = $0 }
        .onTapGesture { at in set(Lever.position(of: Lever.notch(nearest: (at.x - Self.thumbInset) / track * 2 - 1))) }
        .accessibilityHidden(true) // the slider and the arrows say and do the same
    }

    /// An arrow beside the lever: one notch faster forwards, or one toward backwards, through stopped.
    private func step(forward: Bool) -> some View {
        Button {
            let speed = sky.trip(at: Date.timeIntervalSinceReferenceDate).speed
            set(Lever.position(of: Lever.notch(after: speed, forward: forward)))
        } label: {
            Image(systemName: forward ? "forward.fill" : "backward.fill")
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // larger, the glyph outgrows its 44 points and squeezes the lever
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(Theme.dim)
        .accessibilityLabel(forward ? "Next notch forward" : "Next notch back")
    }

    /// Outside each arrow: straight to that end of the lever, its fastest that way.
    private func end(forward: Bool) -> some View {
        Button { set(forward ? 1 : -1) } label: {
            Image(systemName: forward ? "forward.end.fill" : "backward.end.fill")
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(Theme.dim)
        .accessibilityLabel(forward ? "Full speed forward" : "Full speed back")
    }

    private func set(_ position: Double) { sky.setLever(position, at: Date.timeIntervalSinceReferenceDate) }

    /// The lever's speed in words, and under it, floating idle, how far from home. Once the eye moves or a trip is set,
    /// the travel readout in the corner says how far instead (TravelReadoutView).
    private var readout: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            VStack(alignment: .leading, spacing: 2) {
                Text(speedText(sky.trip(at: t).speed)).font(.headline)
                    .accessibilityIdentifier("trip")
                if sky.readout(at: t) == nil, let eye = sky.snapshot(at: t).place.eye?.pose {
                    let off = eye.position - sky.homePlace
                    Text("\(countdownText(parsecs: (off * off).sum().squareRoot() * Scale.parsecs, speed: 0)) from home")
                        .font(.footnote).foregroundStyle(Theme.dim)
                        .accessibilityIdentifier("from-home")
                }
            }
            .monospacedDigit() // the countdown's digits hold their width as it counts
            .lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

/// Stop here whenever the eye is moving, with or without a destination; once stopped on a trip, Resume trip and
/// Cancel trip. Beside the Navigate panel's destination, and at the foot of the sky while the panel is closed, so a trip
/// can still be stopped in one tap. An invisible copy of the tallest row always holds the bar's height, so it never
/// changes as a trip starts or stops and nothing above it moves; it holds no width, so the destination beside it keeps
/// its room until a button shows.
private struct TripBar: View {
    let sky: Sky
    /// Reopened on Cancel trip: cancelling is coming back to plain free roam, where the controls are there.
    @Binding var navigating: Bool
    /// "Resume" and "Cancel" beside the panel's destination, which says what trip they mean; "Resume trip" and
    /// "Cancel trip" alone at the foot of the sky. VoiceOver hears the long names either way.
    var short = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let now = { Date.timeIntervalSinceReferenceDate }
        // Moving under the lever, either way, with or without a destination: one tap stops here. A halt with no
        // destination shows nothing: it is already stopping, and there is nothing to resume or cancel.
        let moving = switch sky.trip {
        case .traveling(_, let speed): speed > 0
        case .cruising(let speed): speed != 0
        case .halting, .stopped, .arrived: false
        }
        let stoppedOnTrip = switch sky.trip {
        case .halting(.some, _, _, _), .stopped(.some, _): true
        case .cruising, .traveling, .halting, .stopped, .arrived: false
        }
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        ZStack(alignment: .topLeading) {
            layout { pill("Resume trip", filled: true); pill("Cancel trip", filled: false) }
                .fixedSize().frame(width: 0, alignment: .leading).hidden().accessibilityHidden(true)
            if moving {
                button("Stop here", filled: true) { sky.stopHere(at: now()) }
            } else if stoppedOnTrip {
                layout {
                    button(short ? "Resume" : "Resume trip", filled: true) { sky.resume(at: now()) }
                        .accessibilityLabel("Resume trip")
                    button(short ? "Cancel" : "Cancel trip", filled: false) { sky.cancelTrip(at: now()); navigating = true }
                        .accessibilityLabel("Cancel trip")
                }
            }
        }
    }

    /// Filled pink for the way on, as Warp is; a quiet tint for the way out, as Remove is.
    private func button(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { pill(title, filled: filled) }.foregroundStyle(filled ? Theme.void : Theme.ink)
    }

    private func pill(_ title: String, filled: Bool) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize().padding(.horizontal, 2).pill(filled ? Theme.pink : Theme.surface.opacity(0.85))
    }
}

extension View {
    /// The capsule the buttons over the sky wear, at least 44 points tall.
    func pill(_ fill: Color) -> some View {
        padding(.horizontal, 14).frame(minHeight: 44).background(fill, in: Capsule())
    }
}

/// For `-debug`: the eye's place and facing, as `-pose` takes them, and the whole viewpoint, as `-viewpoint` does, so a screenshot says where it was taken.
private struct PoseReadout: View {
    let sky: Sky

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate, place = sky.snapshot(at: t).place
            VStack {
                Text(place.eye.map { "-pose \($0.pose.argument)" } ?? "")
                    .accessibilityIdentifier("pose")
                Text(sky.viewpoint(at: t)?.json ?? "")
                    .lineLimit(1)
                    .accessibilityIdentifier("viewpoint")
            }
            .font(.system(size: 11, design: .monospaced)) // a fixed size: a debugging aid, not part of the HUD
            .foregroundStyle(Theme.dim)
            .padding(.horizontal, 16)
        }
        .allowsHitTesting(false) // drawn over the bars, and only read
    }
}

/// How far you are from what you are looking at, in the gap each control bar has, where no sky label can reach it.
private struct AwayReadout: View {
    let sky: Sky
    let viewport: Viewport
    let t: TimeInterval

    var body: some View {
        if let away = sky.galaxy.awayText(sky.snapshot(at: t), viewport) {
            VStack(spacing: 0) {
                Text(away).font(.headline).monospacedDigit().foregroundStyle(Theme.ink)
                Text("away").font(.caption).foregroundStyle(Theme.dim)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("away")
        }
    }
}

/// The galaxy's foot: what an inch of screen spans, a slider across the whole zoom range, and the switch between scales.
private struct ZoomBar: View {
    let sky: Sky
    let viewport: Viewport
    // shortcut: no API gives a screen's pixels per inch. 153 points is an inch on 460 ppi iPhones and 132 on 264 ppi
    // iPads; an iPad mini's inch is 163. Measure per model if the ruler must be exact.
    private let inch = UIDevice.current.userInterfaceIdiom == .pad ? 132.0 : 153.0

    var body: some View {
        TimelineView(.animation) { timeline in
            let snap = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate)
            if case .locked(let id, let camera) = snap.place {
                let orbits = camera.scale == .compressed && sky.galaxy.focus(snap, viewport)?.marks.isEmpty == false
                let ruler = camera.scale.ruler(bar: inch, dist: camera.dist, side: min(viewport.width, viewport.height), orbitsShown: orbits)
                let range = camera.scale.zoomRange
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Text(ruler.from).foregroundStyle(Theme.dim))\n\(Text(ruler.length).font(.headline))")
                                .fixedSize(horizontal: false, vertical: true) // or the length is cut to "…"
                                .accessibilityIdentifier("ruler")
                            if !ruler.note.isEmpty { Text(ruler.note).font(.caption).foregroundStyle(Theme.dim) }
                        }
                        Spacer(minLength: 0)
                        AwayReadout(sky: sky, viewport: viewport, t: timeline.date.timeIntervalSinceReferenceDate)
                        Spacer(minLength: 0)
                        ViewTools(sky: sky)
                    }
                    HStack {
                        HStack(spacing: 0) { // one inch, capped at both ends
                            Rectangle().frame(width: 2, height: 9)
                            Rectangle().frame(height: 2)
                            Rectangle().frame(width: 2, height: 9)
                        }
                        .frame(width: inch)
                        .foregroundStyle(Theme.pink)
                        .accessibilityHidden(true)
                        Spacer(minLength: 0)
                        ViewModeSwitch(sky: sky)
                    }
                    // Logarithmic, so every part of its length zooms by the same ratio. Right is nearer.
                    Slider(value: Binding(get: { -log10(camera.dist) }, set: { sky.zoom(to: pow(10, -$0), at: Date.timeIntervalSinceReferenceDate) }),
                           in: -log10(range.upperBound)...(-log10(range.lowerBound))) {
                        Text("Zoom")
                    } minimumValueLabel: {
                        Image(systemName: "minus").foregroundStyle(Theme.dim)
                    } maximumValueLabel: {
                        Image(systemName: "plus").foregroundStyle(Theme.dim)
                    }
                    .tint(Theme.pink)
                    .accessibilityValue("\(ruler.from) \(ruler.length)")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .padding(14)
                .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }
}

private struct RoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Theme.surface.opacity(0.85), in: Circle())
        }
        .foregroundStyle(Theme.ink)
        .accessibilityLabel(label)
    }
}

/// For `-bench <seconds>`: how long each frame's drawing takes and how often frames come, printed once at the end.
@MainActor
final class FrameMeter {
    private let seconds: Double
    private var start: CFTimeInterval?, last: CFTimeInterval?
    private var intervals: [Double] = [], work: [Double] = [], drawn: [Int] = []

    init(seconds: Double) { self.seconds = seconds }

    func record(work w: Double, drawn d: Int) {
        let now = CACurrentMediaTime()
        defer { last = now }
        guard let start else { start = now + 1; return } // first second is warm-up
        guard now >= start else { return }
        if let last { intervals.append(now - last) }
        work.append(w)
        drawn.append(d)
        if now - start >= seconds {
            self.start = .infinity
            let ms = { (xs: [Double]) in
                let s = xs.sorted()
                return String(format: "median %.2f ms, p95 %.2f ms, max %.2f ms", s[s.count / 2] * 1000, s[s.count * 95 / 100] * 1000, s.last! * 1000)
            }
            // Unbuffered, so `simctl launch --stdout` sees it while the app keeps running.
            FileHandle.standardOutput.write(Data("""
                BENCH frames \(intervals.count) over \(seconds) s, stars drawn per frame median \(drawn.sorted()[drawn.count / 2])
                BENCH frame interval: \(ms(intervals)), late (>25 ms) \(intervals.filter { $0 > 0.025 }.count)
                BENCH draw call work: \(ms(work))

                """.utf8))
        }
    }
}

/// Free roam's mark: a rocket with three trails.
struct RocketIcon: View {
    var size = 20.0

    var body: some View {
        Rocket().stroke(style: StrokeStyle(lineWidth: size * 1.9 / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }

    private struct Rocket: Shape {
        func path(in rect: CGRect) -> Path {
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x * rect.width / 24, y: rect.minY + y * rect.height / 24) }
            var path = Path()
            path.move(to: at(12, 2))
            path.addCurve(to: at(15.5, 15), control1: at(16, 5), control2: at(17, 10))
            path.addLine(to: at(8.5, 15))
            path.addCurve(to: at(12, 2), control1: at(7, 10), control2: at(8, 5))
            path.closeSubpath()
            path.addEllipse(in: CGRect(origin: at(10.2, 6.7), size: CGSize(width: rect.width * 0.15, height: rect.height * 0.15)))
            for line in [[(8.5, 11.0), (5, 16), (5, 18), (8.8, 16)], [(15.5, 11), (19, 16), (19, 18), (15.2, 16)],
                         [(10, 18), (10, 20.5)], [(14, 18), (14, 20.5)], [(12, 18), (12, 22)]] {
                path.move(to: at(line[0].0, line[0].1))
                for point in line.dropFirst() { path.addLine(to: at(point.0, point.1)) }
            }
            return path
        }
    }
}

/// Orbit what you are looking at, or look around from where you are (#61). The filled one is what a drag does.
private struct ViewModeSwitch: View {
    let sky: Sky

    var body: some View {
        HStack(spacing: 0) {
            button(around: false, "Orbit view", ToolIcon.orbit)
            button(around: true, "Look around", ToolIcon.around)
        }
        .buttonStyle(.plain)
        .background { Capsule().fill(Theme.button).padding(.vertical, 8) }
        .padding(.vertical, -8) // drawn small, but each half keeps a 44-point tap height
        .accessibilityElement(children: .contain)
    }

    private func button(around: Bool, _ label: String, _ symbol: String) -> some View {
        let selected = sky.looking == around
        return Button { sky.look(around: around, at: Date.timeIntervalSinceReferenceDate) } label: {
            ToolIcon(symbol: symbol)
                .font(.caption.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 34, height: 28)
                .foregroundStyle(selected ? Theme.void : Theme.pink)
                .background(selected ? Theme.pink : Color.clear, in: Capsule())
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Holds a sideways phone's sheet along the bottom edge, as wide as the screen and no taller than its detent.
/// SwiftUI has no modifier for it.
private struct EdgeAttachedSheet: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ controller: Probe, context: Context) {}

    final class Probe: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            sheetPresentationController?.prefersEdgeAttachedInCompactHeight = true
            sheetPresentationController?.widthFollowsPreferredContentSizeWhenEdgeAttached = false
        }
    }
}

/// Reset the view, and show or hide the stars behind it.
private struct ViewTools: View {
    let sky: Sky
    @AppStorage("backgroundStars") private var stars = true

    var body: some View {
        HStack(spacing: 0) {
            button("scope", "Reset view") { sky.resetView(at: Date.timeIntervalSinceReferenceDate) }
            button("sparkles", off: !stars, "Background stars") { stars.toggle() }
                .accessibilityAddTraits(stars ? .isSelected : [])
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.pink)
    }

    private func button(_ symbol: String, off: Bool = false, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ToolIcon(symbol: symbol, off: off)
                .font(.body.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// Zoom without a pinch: drag the thumb up or down and it springs back, or tap an end. It works in every view,
/// because it is a pinch by another hand.
private struct ZoomRail: View {
    let sky: Sky
    let length: Double
    @State private var pull = 0.0

    var body: some View {
        VStack(spacing: 0) {
            step("plus", "Zoom in", 1.5)
            ZStack {
                Capsule().fill(Theme.dim.opacity(0.4)).frame(width: 3)
                Circle().fill(Theme.ink).frame(width: 16, height: 16).offset(y: pull)
            }
            .frame(width: MenuBar.width, height: length)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dy = value.translation.height
                    pull = max(-length / 2, min(length / 2, dy))
                    sky.pinch(exp(-dy / 50), at: Date.timeIntervalSinceReferenceDate)
                }
                .onEnded { _ in
                    withAnimation { pull = 0 }
                    sky.pinchEnded()
                })
            .accessibilityHidden(true) // the two ends say and do the same
            step("minus", "Zoom out", 1 / 1.5)
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.surface.opacity(0.85), in: Capsule())
    }

    private func step(_ symbol: String, _ label: String, _ scale: Double) -> some View {
        Button {
            sky.pinch(scale, at: Date.timeIntervalSinceReferenceDate)
            sky.pinchEnded()
        } label: {
            Image(systemName: symbol).font(.body.weight(.semibold))
                .frame(width: MenuBar.width, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// A mouse wheel or two-finger scroll over the sky zooms it (#69). Touches are left to the SwiftUI gestures.
private struct ScrollZoom: UIGestureRecognizerRepresentable {
    let changed: (Double) -> Void
    let ended: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.allowedScrollTypesMask = .all
        pan.allowedTouchTypes = []
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .changed: changed(exp(pan.translation(in: pan.view).y * 0.005))
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}
