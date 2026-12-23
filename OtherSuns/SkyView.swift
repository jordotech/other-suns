import OrreryKit
import QuartzCore
import SwiftUI

/// The whole screen: the sky, three round buttons over it, and at most one sheet.
struct SkyView: View {
    static let factsHeight = 85.0
    /// The facts sheet pulled all the way down: its handle alone, to drag back up.
    static let closedFactsHeight = 30.0
    /// `-debug` shows where the eye is, in the form `-pose` takes.
    static let debug = ProcessInfo.processInfo.arguments.contains("-debug")

    @Bindable var sky: Sky
    /// The Realism preference (#20), set in Preferences.swift; read here so toggling it redraws the sky at once.
    @AppStorage("realism") private var realism = false
    var meter: FrameMeter?
    /// The sky options, set in Preferences.swift and kept on the device; read here so changing them redraws the sky
    /// at once, and handed to Sky for the snapshots the renderer and the tap handler read.
    @AppStorage("show") private var show = StarsToShow.all
    @AppStorage("tint") private var tint = false
    @AppStorage("cross") private var cross = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastDrag = CGSize.zero
    @State private var moved = 0.0
    @State private var pinching = false
    /// Where the facts sheet starts, in window points.
    @State private var sheetTop = Double.infinity
    @State private var detent = PresentationDetent.height(Self.factsHeight)
    /// The Navigate panel is open. Free roam only, and open again each time free roam is entered.
    @State private var navigating = true
    /// Planet-view label sides from the last frame, so moon names do not jump
    /// sides or flicker while the clock runs.
    @State private var labelMemory = LabelHistoryMemory()

    var body: some View {
        GeometryReader { geo in
            let viewport = Viewport(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                                    height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom,
                                    top: geo.safeAreaInsets.top, bottom: sky.sheet == .facts ? Self.factsHeight : 0)
            ZStack(alignment: .top) {
                TimelineView(.animation) { timeline in
                    let snap = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate)
                    Canvas { ctx, _ in
                        let start = CACurrentMediaTime()
                        let drawn = Renderer(galaxy: sky.galaxy, snap: snap, viewport: viewport, realism: realism, labelMemory: labelMemory).draw(&ctx)
                        meter?.record(work: CACurrentMediaTime() - start, drawn: drawn)
                    }
                }
                .ignoresSafeArea()
                .gesture(drag(viewport).simultaneously(with: pinch))
                .accessibilityLabel("Star map")
                .accessibilityValue(systemPlanetNames)
                .accessibilityHint(hint)
                // The buttons and bars over the sky stop growing at xxxLarge text: larger, the panel, its lever and the
                // round buttons outgrow a phone's screen and run into each other. The sky's own labels still grow.
                Group {
                    // Under the buttons and bars, so they never take their taps.
                    // In landscape the open Navigate panel stops short of the center cross, and the cross's star tag
                    // moves to the free side of it, so the panel covers neither.
                    let wide = geo.size.width > geo.size.height
                    let side = navigating && roaming && wide
                    let panelWidth = side ? min(460, (geo.size.width + geo.safeAreaInsets.trailing - geo.safeAreaInsets.leading) / 2 - 38) : 460
                    // In landscape the menu rail reaches the cross's height, so the tag keeps out of the rail's column.
                    let rail = wide ? geo.safeAreaInsets.trailing + 16 + MenuBar.width + 8 : 0
                    if roaming {
                        CenterCross(sky: sky, viewport: viewport, drawn: cross, realism: realism,
                                    clear: side ? geo.safeAreaInsets.leading + 16 + panelWidth + 8 : rail, trailing: rail)
                    }
                    if case .locked = sky.place { OpenButton(sky: sky, viewport: viewport) }
                    // Over the open button, so a tap on the heart by the star's name saves the star
                    // and never also opens its system (#55).
                    if case .locked = sky.place { LockedStarName(sky: sky, viewport: viewport) }
                    // The bars keep to the foot of the sky, riding just above the facts sheet through its medium height
                    // (a little over half the screen), after which the large sheet covers them: Navigate in free roam,
                    // the zoom bar in the locked view, and the time bar in a system, so the clock never scrolls away with
                    // the facts sheet (#31). Taller than the screen (Navigate in landscape at large text sizes), they
                    // scroll. They stop short of the menu rail's column on the right, so they never run under it.
                    let lift = sky.sheet == .facts ? max(0, geo.safeAreaInsets.top + geo.size.height - max(sheetTop, viewport.height / 3) + 8) : 0
                    ViewThatFits(in: .vertical) {
                        bars(viewport, panelWidth: panelWidth)
                        ScrollView { bars(viewport, panelWidth: panelWidth) }.defaultScrollAnchor(.bottom)
                    }
                    .padding(.bottom, lift)
                    .padding(.trailing, MenuBar.width + 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    // Over the bars, so Search, About, Roam and the menu rail keep their taps when the bars fill the
                    // screen and scroll. The rail hangs under Search and About (and the locked view's banner), its own
                    // column, so no bar, panel or sheet below can push it off the screen.
                    VStack(alignment: .leading, spacing: 8) {
                        Chrome(sky: sky)
                        HStack(alignment: .top, spacing: 0) {
                            if Self.debug { PoseReadout(sky: sky) }
                            Spacer(minLength: 0)
                            MenuBar(sky: sky, navigating: roaming ? $navigating : nil).padding(.trailing, 16)
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .background(Theme.void)
        .onChange(of: reduceMotion, initial: true) { sky.reduceMotion = reduceMotion }
        .onChange(of: show, initial: true) { sky.show = show }
        .onChange(of: tint, initial: true) { sky.tint = tint }
        .onChange(of: roaming) { navigating = roaming } // entering free roam opens Navigate; leaving closes it
        .sheet(item: Binding(get: { sky.sheet }, set: { if $0 == nil { sky.overlay = nil } })) { sheet in
            switch sheet {
            case .facts:
                FactsSheet(sky: sky)
                    .onGeometryChange(for: Double.self) { $0.frame(in: .global).minY } action: { sheetTop = $0 }
                    .onAppear { detent = .height(Self.factsHeight) }
                    .presentationDetents([.height(Self.closedFactsHeight), .height(Self.factsHeight), .medium, .large],
                                         selection: $detent)
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .interactiveDismissDisabled()
                    // Sideways, a phone would otherwise give the sheet the whole screen.
                    .presentationCompactAdaptation(.none)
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

    /// The bars at the foot of the sky: the zoom bar, Navigate or the trip bar, or the time bar.
    private func bars(_ viewport: Viewport, panelWidth: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if case .locked = sky.place { ZoomBar(sky: sky, viewport: viewport) }
            if navigating && roaming { NavigatePanel(sky: sky, navigating: $navigating, width: panelWidth) }
            if roaming && !navigating { TripBar(sky: sky, navigating: $navigating).padding(.horizontal, 16) }
            // Nothing to animate around a star with no planets.
            if case .system(let id, _, _) = sky.place, sky.galaxy.star(id)?.planets.isEmpty == false {
                TimeBar(sky: sky).padding(.horizontal, 16)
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

/// Free roam's center cross, where the eye looks, and under it the one star `Galaxy.tagged` names: the star the cross
/// points at, or else one within a light year, with its distance counting down as the eye nears it. The tag stays put
/// under the cross, so nothing pops up or moves. With the cross off in Preferences, the tag still shows.
private struct CenterCross: View {
    let sky: Sky
    let viewport: Viewport
    let drawn: Bool
    let realism: Bool
    /// Window x left of which the tag must not reach (the Navigate panel's edge in landscape); 0 for none.
    var clear = 0.0
    /// How far in from the right edge the tag must stay (the menu rail's column in landscape); 0 for none.
    var trailing = 0.0

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let tag = sky.galaxy.tagged(sky.snapshot(at: t), realism: realism)
            ZStack(alignment: .top) {
                if drawn {
                    // Four arms around an open middle about as wide as `Galaxy.aim`, so the star pointed at shows.
                    Path { path in
                        for (x, y) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                            path.move(to: CGPoint(x: 11 + x * 5, y: 11 + y * 5))
                            path.addLine(to: CGPoint(x: 11 + x * 11, y: 11 + y * 11))
                        }
                    }
                    .stroke(Theme.ink.opacity(0.6), lineWidth: 1.5)
                    .frame(width: 22, height: 22)
                    .position(x: viewport.width / 2, y: viewport.height / 2)
                    .accessibilityHidden(true)
                }
                if let tag {
                    Text(starTagText(tag.star, parsecs: tag.distance * Scale.parsecs, speed: abs(sky.trip(at: t).speed) * Scale.parsecs))
                        .font(.caption.weight(.medium))
                        .monospacedDigit() // the countdown's digits hold their width as it counts
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.surface.opacity(0.85), in: Capsule())
                        .frame(maxWidth: viewport.width - 32 - clear - trailing)
                        .accessibilityIdentifier("star-tag")
                        .padding(.leading, clear) // centered in the room between `clear` and `trailing`
                        .padding(.trailing, trailing)
                        .padding(.top, viewport.height / 2 + 20) // its top just under the cross, whatever its size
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
                    PlaceSwitch(backTitle: back.title, currentTitle: back.currentTitle,
                                backSymbol: "chevron.backward", backAccessibilityLabel: back.accessibilityLabel,
                                backKeepsWhole: false) { sky.back(at: Date.timeIntervalSinceReferenceDate) }
                }
                Spacer()
                RoundButton(symbol: "magnifyingglass", label: "Search") { sky.overlay = .search }
                    .fixedSize()
                RoundButton(symbol: "info", label: "About") { sky.overlay = .about }
                    .fixedSize()
            }
            if case .locked(let id, _) = sky.place {
                // ( Roam | <star> ): the star segment filled, because that is where you are (#57).
                // Roam never truncates; a long star name does, and VoiceOver still hears it whole.
                HStack(spacing: 0) {
                    PlaceSwitch(backTitle: "Roam", currentTitle: id,
                                backSymbol: "arrow.up.and.down.and.arrow.left.and.right",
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

/// The rail down the right edge, under Search and About: Saved locations, the way home, Preferences behind the gear,
/// and in free roam, Navigate.
private struct MenuBar: View {
    static let width = 44.0
    let sky: Sky
    /// Whether the Navigate panel is open; nil outside free roam, where there is no Navigate.
    let navigating: Binding<Bool>?

    var body: some View {
        VStack(spacing: 0) {
            Button { sky.overlay = .saved } label: { icon("heart") }
                .accessibilityLabel("Saved locations")
            Button { sky.visit(Sky.home, at: Date.timeIntervalSinceReferenceDate) } label: { icon("house") }
                .accessibilityLabel("Home")
            Button { sky.overlay = .preferences } label: { icon("gearshape") }
                .accessibilityLabel("Preferences")
            if let navigating {
                Button { navigating.wrappedValue.toggle() } label: { icon("gauge.with.dots.needle.67percent") }
                    .foregroundStyle(navigating.wrappedValue ? Theme.pink : Theme.ink)
                    .accessibilityLabel("Navigate")
                    .accessibilityAddTraits(navigating.wrappedValue ? .isSelected : [])
            }
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.surface.opacity(0.85), in: Capsule())
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: Self.width, height: 52).contentShape(Rectangle())
    }
}

/// The system view's time bar, as the web's #time panel: Play/Pause, Today, the simulated date, a log-scale speed
/// slider and the rate in words, pinned at the foot of the sky where the facts sheet cannot scroll it away (#31). The
/// rate is still a menu of the old presets, now with a chevron so it looks tappable; the slider is the point.
private struct TimeBar: View {
    let sky: Sky

    private static let speeds: [(String, Double)] = [
        ("An hour a second", 1 / 24), ("A day a second", 1), ("A week a second", 7),
        ("A month a second", 30.44), ("A year a second", 365.25), ("Ten years a second", 3652.5),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                playPause
                if positionsKnown { today }
                Spacer(minLength: 0)
                rate
            }
            // The date on its own line: beside the rate, with the menu rail taking
            // the bar's right end (#47), it was squeezed to a sliver on a phone.
            date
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

    private var rate: some View {
        Menu {
            ForEach(Self.speeds, id: \.0) { name, days in
                Button(name) { sky.setSpeed(Clock.speed(daysPerSecond: days), at: Date.timeIntervalSinceReferenceDate) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(rateText(speed: sky.clock.speed))
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .foregroundStyle(Theme.pink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .fixedSize()
        .accessibilityIdentifier("rate")
        .accessibilityLabel(rateText(speed: sky.clock.speed))
        .accessibilityHint("Choose a preset speed")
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
    let backTitle: String
    let currentTitle: String
    let backSymbol: String
    let backAccessibilityLabel: String
    var currentIdentifier: String?
    let backKeepsWhole: Bool
    let back: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: back) {
                Label(backTitle, systemImage: backSymbol)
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
    /// One segment of the place switch: filled pink where you are, plain pink text one step back.
    func segment(selected: Bool) -> some View {
        font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.middle)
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

    var body: some View {
        let saves = sky.favorites.found(in: sky.galaxy)
        let stopped = switch sky.trip {
        case .stopped(.some, _), .halting(.some, _, _, _): true
        default: false
        }
        VStack(alignment: .leading, spacing: 8) {
            // Stop here, Resume and Cancel take the trailing end of the destination row, which is 44 points tall
            // whatever it holds, so they cost the panel no height of their own and the panel never changes height as
            // a trip starts or stops. At accessibility text sizes the row has no room, so they go below it.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                if saves.isEmpty && sky.trip.destination == nil {
                    Text("Save a star with the heart to travel to it.").font(.footnote).foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                } else {
                    destination(saves)
                }
                // Resume and Cancel take the whole row on a phone, so the clock steps aside for them.
                if !stopped {
                    Button { sky.overlay = .recents } label: {
                        Image(systemName: "clock").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                            .background(Theme.button, in: Circle())
                    }
                    .accessibilityLabel("Recent locations")
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                TripBar(sky: sky, navigating: $navigating, short: true).layoutPriority(1) // the destination's name gives way first
            }
            readout
            lever
        }
        .font(.subheadline)
        .foregroundStyle(Theme.ink)
        .padding(12)
        .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("navigate-panel")
        .frame(maxWidth: width)
        .padding(.horizontal, 16)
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

    /// The saved locations, with how far each is from here, as the saved list shows them.
    private func destination(_ saves: [SavedLocation]) -> some View {
        let eye = sky.snapshot(at: Date.timeIntervalSinceReferenceDate).place.eye?.pose, chosen = sky.trip.destination?.saved
        return Menu {
            ForEach(saves, id: \.object) { save in
                Button { sky.head(to: save, at: Date.timeIntervalSinceReferenceDate) } label: {
                    Text(save.name)
                    if let eye, let there = Destination(save, in: sky.galaxy) {
                        Text("\(lengthText(parsecs: there.left(from: eye) * Scale.parsecs)) from here")
                    }
                }
            }
            if chosen != nil {
                Button("No destination", systemImage: "xmark") { sky.head(to: nil, at: Date.timeIntervalSinceReferenceDate) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(Theme.pink)
                Text(chosen?.name ?? "Where to?").lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Theme.dim)
            }
            .font(.subheadline.weight(.semibold))
            .pill(Theme.button)
        }
        .accessibilityLabel("Destination")
        .accessibilityValue(chosen?.name ?? "None")
    }

    /// The lever's speed in words, and while there is a destination, how far there is still to go.
    private var readout: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let eye = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate).place.eye?.pose
            let left = eye.flatMap { sky.trip.destination?.left(from: $0) } ?? 0
            let speed = sky.trip(at: timeline.date.timeIntervalSinceReferenceDate).speed
            // Far from the stars nothing on screen seems to move, even at full speed; this always does.
            let home = eye.map { pose in
                let off = pose.position - sky.homePlace
                return (off * off).sum().squareRoot() * Scale.parsecs
            } ?? 0
            VStack(alignment: .leading, spacing: 2) {
            Text("\(Text(speedText(speed)).font(.headline))\(left > 0 ? Text(" · \(countdownText(parsecs: left * Scale.parsecs, speed: speed * Scale.parsecs)) to go").foregroundStyle(Theme.dim) : Text(""))\(heightClass == .compact ? Text(" · \(countdownText(parsecs: home, speed: speed * Scale.parsecs)) from home").foregroundStyle(Theme.dim) : Text(""))")
                .monospacedDigit() // the countdown's digits hold their width as it counts
                // On a phone the countdown wraps; held open, the panel keeps its height. Without a destination there is
                // no countdown, so one line, unless accessibility text sizes wrap the speed alone. In landscape, one
                // line that shrinks to fit, so the panel stays short.
                .lineLimit(heightClass == .compact || (sky.trip.destination == nil && !typeSize.isAccessibilitySize) ? 1 : 2,
                           reservesSpace: true)
                .minimumScaleFactor(heightClass == .compact ? 0.7 : 1)
                .accessibilityIdentifier("trip")
            if heightClass != .compact {
            Text("\(countdownText(parsecs: home, speed: speed * Scale.parsecs)) from home")
                .font(.footnote).foregroundStyle(Theme.dim).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityIdentifier("from-home")
            }
            }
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

/// For `-debug`: the eye's place and facing, as `-pose` takes them, so a screenshot says where it was taken.
private struct PoseReadout: View {
    let sky: Sky

    var body: some View {
        TimelineView(.animation) { timeline in
            let place = sky.snapshot(at: timeline.date.timeIntervalSinceReferenceDate).place
            Text(place.eye.map { "-pose \($0.pose.argument)" } ?? "")
                .font(.system(size: 11, design: .monospaced)) // a fixed size: a debugging aid, not part of the HUD
                .foregroundStyle(Theme.dim)
                .accessibilityIdentifier("pose")
                .padding(.horizontal, 16)
        }
        .allowsHitTesting(false) // drawn over the bars, and only read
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
                                .accessibilityIdentifier("ruler")
                            if !ruler.note.isEmpty { Text(ruler.note).font(.caption).foregroundStyle(Theme.dim) }
                        }
                        Spacer()
                        // A galaxy has no compressed view.
                        if sky.galaxy.star(id)?.kind != "galaxy" { scaleButton(on: camera.scale == .real) }
                    }
                    HStack(spacing: 0) { // one inch, capped at both ends
                        Rectangle().frame(width: 2, height: 9)
                        Rectangle().frame(height: 2)
                        Rectangle().frame(width: 2, height: 9)
                    }
                    .frame(width: inch)
                    .foregroundStyle(Theme.pink)
                    .accessibilityHidden(true)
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
                .padding(.horizontal, 16)
            }
        }
    }

    private func scaleButton(on: Bool) -> some View {
        Button { sky.setScale(on ? .compressed : .real, at: Date.timeIntervalSinceReferenceDate) } label: {
            Text("True scale")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(on ? Theme.void : Theme.ink)
                .background(on ? Theme.pink : Theme.button, in: Capsule())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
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
