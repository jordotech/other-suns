import OrreryKit
import QuartzCore
import SwiftUI

/// A heart beside the picked star or planet, swaying gently so it reads as solid: filled pink once that object is saved,
/// a dim outline before. Beside a star it shows only once you are close. A tap keeps the object with where the viewer is
/// now, or forgets it.
struct HeartButton: View {
    let sky: Sky
    let viewport: Viewport
    let meter: FrameMeter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate, snap = sky.snapshot(at: t), alpha = sky.galaxy.heartAlpha(snap)
            // Not drawn at all when hidden, so it never takes a tap meant for the sky.
            if alpha > 0, let pick = sky.galaxy.selection(snap, viewport) {
                let saved = sky.favorites.contains(pick.object)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    sky.toggleSaved(at: Date.timeIntervalSinceReferenceDate)
                } label: {
                    Canvas { ctx, size in
                        let start = CACurrentMediaTime()
                        Heart.draw(&ctx, in: size, turn: reduceMotion ? 0.45 : 0.6 * sin(t * 2 * .pi / 4), filled: saved)
                        meter?.record(heart: CACurrentMediaTime() - start)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: { switch pick.object { case .star(let name), .planet(let name, _): "Save \(name)" } }()))
                .accessibilityValue(saved ? "saved" : "not saved")
                .accessibilityIdentifier("heart")
                .opacity(alpha)
                .position(beside(pick.at))
            }
        }
        .ignoresSafeArea()
    }

    /// Up and to the right of the object, clear of its 22-point tap reach, and turned back from the screen's edges.
    private func beside(_ at: SIMD2<Double>) -> CGPoint {
        let gap = 44.0
        return CGPoint(x: at.x + gap + 22 > viewport.width ? at.x - gap : at.x + gap,
                       y: at.y - gap - 22 < viewport.top ? at.y + gap : at.y - gap)
    }
}

/// A heart extruded into a thick slab, turned about its upright axis and tipped a little toward the viewer. Its faces are
/// flat-shaded and drawn far ones first, and those turned away are skipped.
enum Heart {
    /// The classic heart curve, clockwise from the notch, one unit wide and centred.
    static let outline: [SIMD2<Double>] = (0..<48).map { i in
        let t = Double(i) / 48 * 2 * .pi
        return SIMD2(16 * pow(sin(t), 3), 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t) + 2.5) / 32
    }
    static let thickness = 0.11, tip = 0.25, light = SIMD3(-0.45, 0.6, 0.66)

    static func draw(_ ctx: inout GraphicsContext, in size: CGSize, turn: Double, filled: Bool) {
        let cy = cos(turn), sy = sin(turn), ct = cos(tip), st = sin(tip)
        // Turn about y, then tip about x. The viewer is on +z, three units out.
        let view = { (p: SIMD3<Double>) -> SIMD3<Double> in
            let x = p.x * cy + p.z * sy, z = p.z * cy - p.x * sy
            return SIMD3(x, p.y * ct - z * st, p.y * st + z * ct)
        }
        let unit = min(size.width, size.height) * 0.62, eye = 3.0
        let screen = { (p: SIMD3<Double>) in
            CGPoint(x: size.width / 2 + p.x * unit * eye / (eye - p.z), y: size.height / 2 - p.y * unit * eye / (eye - p.z))
        }
        let front = outline.map { view(SIMD3($0.x, $0.y, thickness)) }, back = outline.map { view(SIMD3($0.x, $0.y, -thickness)) }
        let lit = { (normal: SIMD3<Double>) in max(0, (normal * light).sum() / (normal * normal).sum().squareRoot()) }

        var sides: [(depth: Double, path: Path, light: Double)] = []
        for i in outline.indices {
            let j = (i + 1) % outline.count, d = outline[j] - outline[i], normal = view(SIMD3(-d.y, d.x, 0))
            guard normal.z > 0 else { continue }
            var path = Path()
            path.addLines([front[i], front[j], back[j], back[i]].map(screen))
            path.closeSubpath()
            sides.append(((front[i].z + front[j].z + back[i].z + back[j].z) / 4, path, lit(normal)))
        }
        let faceNormal = view(SIMD3(0, 0, cy > 0 ? 1 : -1))
        var face = Path()
        face.addLines((cy > 0 ? front : back).map(screen))
        face.closeSubpath()

        for side in sides.sorted(by: { $0.depth < $1.depth }) {
            ctx.fill(side.path, with: .color(filled ? pink(side.light) : Theme.dim.opacity(0.1 + 0.3 * side.light)))
        }
        if filled {
            ctx.fill(face, with: .color(pink(lit(faceNormal))))
        } else {
            ctx.fill(face, with: .color(Theme.void.opacity(0.5)))
            ctx.stroke(face, with: .color(Theme.dim), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
    }

    /// Midnight Neon's pink, darker where the light falls less.
    private static func pink(_ light: Double) -> Color {
        let k = 0.4 + 0.6 * light
        return Color(.sRGB, red: k, green: 0x2E / 255 * k, blue: 0x93 / 255 * k)
    }
}
