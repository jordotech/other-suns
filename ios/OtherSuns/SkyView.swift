import OrreryKit
import QuartzCore
import SwiftUI

/// The whole screen: the sky, three round buttons over it, and at most one sheet.
struct SkyView: View {
    static let factsHeight = 170.0

    @Bindable var sky: Sky
    var meter: FrameMeter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastDrag = CGSize.zero
    @State private var moved = 0.0
    @State private var pinching = false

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
                        let drawn = Renderer(galaxy: sky.galaxy, snap: snap, viewport: viewport).draw(&ctx)
                        meter?.record(work: CACurrentMediaTime() - start, drawn: drawn)
                    }
                }
                .ignoresSafeArea()
                .gesture(drag(viewport).simultaneously(with: pinch))
                .accessibilityLabel("Star map")
                .accessibilityHint("Drag to turn, pinch to zoom, tap a star to fly to it.")
                Chrome(sky: sky)
            }
        }
        .background(Theme.void)
        .onChange(of: reduceMotion, initial: true) { sky.reduceMotion = reduceMotion }
        .sheet(item: Binding(get: { sky.sheet }, set: { if $0 == nil { sky.overlay = nil } })) { sheet in
            switch sheet {
            case .facts:
                FactsSheet(sky: sky)
                    .presentationDetents([.height(Self.factsHeight), .medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .interactiveDismissDisabled()
                    .presentationBackground(Theme.surface)
            case .search: SearchSheet(sky: sky).presentationBackground(Theme.surface)
            case .about: AboutSheet(sky: sky).presentationBackground(Theme.surface)
            }
        }
    }

    /// One finger turns the galaxy or tilts a system; a touch that barely moves is a tap.
    private func drag(_ viewport: Viewport) -> some Gesture {
        // Window space, like the full-screen canvas; local space starts below the top safe area.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                let dx = value.translation.width - lastDrag.width, dy = value.translation.height - lastDrag.height
                lastDrag = value.translation
                moved += abs(dx) + abs(dy)
                if !pinching { sky.drag(dx: dx, dy: dy, at: Date.timeIntervalSinceReferenceDate) }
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

private struct Chrome: View {
    let sky: Sky

    var body: some View {
        HStack(spacing: 12) {
            if case .galaxy(focus: nil) = sky.place {} else {
                RoundButton(symbol: "chevron.backward", label: backLabel) { sky.back(at: Date.timeIntervalSinceReferenceDate) }
            }
            Spacer()
            RoundButton(symbol: "magnifyingglass", label: "Search") { sky.overlay = .search }
            RoundButton(symbol: "info", label: "About") { sky.overlay = .about }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var backLabel: String {
        if case .system = sky.place { return "Back to the galaxy" }
        return "Fly back to the Sun"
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
