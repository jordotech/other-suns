import OrreryKit
import SwiftUI

// The travel HUD (docs/superpowers/specs/2026-12-23-travel-hud-design.md): free roam's corner readout, and the cockpit
// HUD when that setting is on. The readout hides while floating idle; the HUD stays.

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

/// The cockpit HUD: a heading tape over the middle, a pitch ladder that rolls with the view, speed and range tapes
/// down the sides, and lock brackets on the destination. Offsets are points from the middle of the screen, after the
/// mock. Decorative, so VoiceOver skips it: the corner readout says the same in words.
struct CockpitHUD: View {
    let sky: Sky
    let viewport: Viewport
    /// The tapes and the ladder have room; off where they would run into the controls. The brackets always show.
    let tapes: Bool
    /// The foot of the corner readout, which the heading tape keeps below on a short screen or at a large text size.
    let below: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let place = sky.snapshot(at: t).place
                guard let readout = sky.readout(at: t, idle: true), case .roam(let pose) = place else { return }
                let mid = CGPoint(x: size.width / 2, y: size.height / 2)
                if tapes {
                    headingTape(ctx, yaw: pose.yaw, mid: mid)
                    ladder(ctx, pose: pose, mid: mid)
                    // Below the lever's slowest, 1 AU a second, the tape rests there: a log scale has no zero.
                    let speed = tapeReading(parsecs: abs(readout.speed) * Scale.parsecs)
                    sideTape(ctx, x: 41, ticks: logTicks(speed.unit == "AU" ? max(speed.value, 1) : speed.value),
                             box: (readout.speed < 0 ? "−" : "") + boxText(speed.value), caption: "SPD \(speed.unit)/S", mid: mid)
                    let range = tapeReading(parsecs: readout.distance * Scale.parsecs)
                    sideTape(ctx, x: size.width - 41, ticks: linearTicks(range.value), box: boxText(range.value),
                             caption: "RNG \(range.unit)", mid: mid)
                }
                if let goal = sky.trip.destination?.goal, let p = place.project(goal, viewport),
                   (0...size.width).contains(p.x), (0...size.height).contains(p.y) {
                    var lock = Path()
                    for (x, y) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
                        lock.move(to: CGPoint(x: p.x + x * 29, y: p.y + y * 14))
                        lock.addLine(to: CGPoint(x: p.x + x * 29, y: p.y + y * 29))
                        lock.addLine(to: CGPoint(x: p.x + x * 14, y: p.y + y * 29))
                    }
                    var blink = ctx
                    blink.opacity = reduceMotion || Int(t * 2) % 2 == 0 ? 1 : 0.35
                    blink.stroke(lock, with: .color(Theme.pink), lineWidth: 2)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func label(_ text: String) -> Text {
        Text(text).font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.turquoise)
    }

    /// The app's own heading, 0 to 359 as yaw turns right, five points a degree.
    private func headingTape(_ ctx: GraphicsContext, yaw: Double, mid: CGPoint) {
        let heading = (yaw * 180 / .pi).truncatingRemainder(dividingBy: 360), base = max(mid.y - 230, below + 32)
        var path = Path()
        for degree in stride(from: (heading - 20).rounded(.up), through: heading + 20, by: 1) where Int(degree) % 2 == 0 {
            let x = mid.x + (degree - heading) * 5, major = Int(degree) % 10 == 0
            path.move(to: CGPoint(x: x, y: base))
            path.addLine(to: CGPoint(x: x, y: base - (major ? 9 : 5)))
            let shown = (Int(degree) % 360 + 360) % 360
            if major { ctx.draw(label(String(format: "%03d", shown)), at: CGPoint(x: x, y: base - 12), anchor: .bottom) }
        }
        // The caret under the middle, pointing up at the heading.
        path.addLines([CGPoint(x: mid.x, y: base + 4), CGPoint(x: mid.x - 6, y: base + 14), CGPoint(x: mid.x + 6, y: base + 14)])
        path.closeSubpath()
        ctx.stroke(path, with: .color(Theme.turquoise), lineWidth: 1.5)
    }

    /// A rung every ten degrees where the projection puts it, so the horizon rung lies on the galactic plane, turned
    /// with the view's roll. Rungs above the horizon are solid and below it dashed, their end ticks toward it.
    private func ladder(_ ctx: GraphicsContext, pose: Pose, mid: CGPoint) {
        var ctx = ctx
        ctx.clip(to: Path(CGRect(x: mid.x - 108, y: mid.y - 150, width: 216, height: 300))) // rolled, it keeps off the side tapes
        ctx.translateBy(x: mid.x, y: mid.y)
        ctx.rotate(by: .radians(-pose.roll))
        let focal = min(viewport.width, viewport.height) * 0.95 // `Pose.project`'s
        for degree in stride(from: -80.0, through: 80, by: 10) {
            let off = degree * .pi / 180 - pose.pitch
            guard abs(off) < 1.3 else { continue }
            let y = -focal * tan(off)
            guard abs(y) <= 110 else { continue } // clear of the heading tape, and of the side tapes' labels
            var rung = Path()
            for side in [-1.0, 1] {
                rung.move(to: CGPoint(x: side * 37, y: y))
                rung.addLine(to: CGPoint(x: side * (degree == 0 ? 110 : 80), y: y))
                if degree != 0 { rung.addLine(to: CGPoint(x: side * 80, y: y + (degree > 0 ? 8 : -8))) }
            }
            ctx.stroke(rung, with: .color(Theme.turquoise), style: StrokeStyle(lineWidth: 1.5, dash: degree < 0 ? [6, 4.5] : []))
            if degree != 0 {
                for side in [-1.0, 1] { ctx.draw(label("\(Int(degree))"), at: CGPoint(x: side * 94, y: y)) }
            }
        }
    }

    /// A vertical tape at x, its middle 76 points below the screen's: ticks outward from the edge, labels inward, the
    /// value boxed over its middle and the caption under it. Tick offsets are points up from the middle.
    private func sideTape(_ ctx: GraphicsContext, x: Double, ticks: [(offset: Double, label: String?)], box: String,
                          caption: String, mid: CGPoint) {
        let center = mid.y + 76, out = x < mid.x ? -1.0 : 1
        var path = Path()
        path.move(to: CGPoint(x: x, y: center - 107))
        path.addLine(to: CGPoint(x: x, y: center + 107))
        for tick in ticks where abs(tick.offset) <= 107 {
            path.move(to: CGPoint(x: x, y: center - tick.offset))
            path.addLine(to: CGPoint(x: x + out * (tick.label == nil ? 5 : 9), y: center - tick.offset))
            if let text = tick.label, abs(tick.offset) > 20 { // the boxed value covers the middle
                ctx.draw(label(text), at: CGPoint(x: x - out * 5, y: center - tick.offset), anchor: out < 0 ? .leading : .trailing)
            }
        }
        ctx.stroke(path, with: .color(Theme.turquoise), lineWidth: 1.5)
        let frame = CGRect(x: out < 0 ? x - 10 : x - 51, y: center - 12, width: 61, height: 24)
        ctx.fill(Path(frame), with: .color(Theme.void))
        ctx.stroke(Path(frame), with: .color(Theme.turquoise), lineWidth: 1.5)
        ctx.draw(Text(box).font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.ink),
                 at: CGPoint(x: frame.midX, y: frame.midY))
        ctx.draw(label(caption), at: CGPoint(x: x, y: center + 113), anchor: .top)
    }

    /// A log scale 120 points a decade: a tick at each whole multiple of a power of ten, labeled at 1, 2 and 5.
    private func logTicks(_ value: Double) -> [(offset: Double, label: String?)] {
        let at = log10(value)
        return (Int(floor(at)) - 1...Int(ceil(at)) + 1).flatMap { power in
            (1...9).map { m in
                let tick = Double(m) * pow(10, Double(power))
                return ((log10(tick) - at) * 120, [1, 2, 5].contains(m) ? tickText(tick) : nil)
            }
        }
    }

    /// A linear scale with a labeled tick every 1, 2 or 5 times a power of ten, about a twentieth of the value and 53
    /// points apart, and three unlabeled ones between.
    private func linearTicks(_ value: Double) -> [(offset: Double, label: String?)] {
        let rough = max(value, 1e-6) / 20, power = pow(10, floor(log10(rough))), f = rough / power
        let step = (f < 1.5 ? 1 : f < 3.5 ? 2 : f < 7.5 ? 5 : 10) * power, minor = step / 4
        let lowest = max(0, Int(((value - 2.1 * step) / minor).rounded(.down)))
        return (lowest...Int(((value + 2.1 * step) / minor).rounded(.up))).map { i in
            ((Double(i) * minor - value) / step * 53, i % 4 == 0 ? tickText(Double(i) * minor) : nil)
        }
    }

    private func tickText(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))
    }

    private func boxText(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 100 ? 1 : 0)).locale(Locale(identifier: "en_US")))
    }
}
