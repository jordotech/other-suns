import OrreryKit
import QuartzCore
import SwiftUI

/// A heart beside the picked star, planet or moon, swaying gently so it reads as solid: filled pink once that object is saved,
/// a dim glassy heart before. Beside a star it shows only once you are close. A tap keeps the object with where the viewer is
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
                .accessibilityLabel(Text(verbatim: { switch pick.object {
                    case .star(let name), .planet(let name, _), .moon(let name, _, _, _): "Save \(name)"
                } }()))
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

/// The inflated heart mesh from OrreryKit, turned about its upright axis and tipped a little toward the viewer,
/// shaded per vertex and drawn as small triangles of one colour each. Triangles turned away are skipped, and the
/// rest are batched into paths by colour, far half first, as the sky batches its stars: a few dozen fills for the
/// whole heart, each triangle under a point across, so the shading reads as one smooth glossy surface.
enum Heart {
    static let tip = 0.25

    static func draw(_ ctx: inout GraphicsContext, in size: CGSize, turn: Double, filled: Bool) {
        let mesh = HeartMesh.shared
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
        let turned = mesh.positions.map(view)
        let points = turned.map(screen)
        let lit = mesh.normals.map { normal -> (shade: HeartShade, facing: Double) in
            let turnedNormal = view(normal)
            return (heartShade(normal: turnedNormal, filled: filled), turnedNormal.z)
        }

        // The outline filled first, in a middling shade, so no hairline of sky shows between triangles.
        var rim = Path()
        rim.addLines(HeartMesh.outline.map { screen(view(SIMD3($0.x, $0.y, 0))) })
        rim.closeSubpath()
        ctx.fill(rim, with: .color(filled ? Color(.sRGB, red: 0.55, green: 0x2E / 255 * 0.55, blue: 0x93 / 255 * 0.55)
                                          : Theme.void.opacity(0.45)))

        // One path per colour: red, green and blue in sixteenths, alpha in eighths, the far half of the heart
        // (depth under zero) in the lower keys so it is filled first where the lobes overlap at the notch.
        var paths: [Int: Path] = [:]
        let level = { (sum: Double, levels: Double) in min(Int(levels) - 1, Int(sum / 3 * levels)) }
        for k in stride(from: 0, to: mesh.indices.count, by: 3) {
            let a = mesh.indices[k], b = mesh.indices[k + 1], c = mesh.indices[k + 2]
            guard (lit[a].facing + lit[b].facing + lit[c].facing) / 3 > 0.02 else { continue }
            let key = (((((turned[a].z + turned[b].z + turned[c].z) < 0 ? 0 : 1) * 16
                        + level(lit[a].shade.red + lit[b].shade.red + lit[c].shade.red, 16)) * 16
                        + level(lit[a].shade.green + lit[b].shade.green + lit[c].shade.green, 16)) * 16
                        + level(lit[a].shade.blue + lit[b].shade.blue + lit[c].shade.blue, 16)) * 8
                        + level(lit[a].shade.alpha + lit[b].shade.alpha + lit[c].shade.alpha, 8)
            var triangle = [points[a], points[b], points[c]]
            if filled {
                // Grown a hair about its centre, so neighbouring triangles overlap instead of leaving seams.
                let centre = CGPoint(x: (triangle[0].x + triangle[1].x + triangle[2].x) / 3,
                                     y: (triangle[0].y + triangle[1].y + triangle[2].y) / 3)
                triangle = triangle.map { point in
                    let dx = point.x - centre.x, dy = point.y - centre.y, length = (dx * dx + dy * dy).squareRoot()
                    return length > 0 ? CGPoint(x: point.x + dx / length * 0.3, y: point.y + dy / length * 0.3) : point
                }
            }
            paths[key, default: Path()].addLines(triangle)
            paths[key]?.closeSubpath()
        }
        for key in paths.keys.sorted() {
            let alpha = Double(key % 8), blue = Double(key / 8 % 16), green = Double(key / 128 % 16)
            let red = Double(key / 2048 % 16)
            ctx.fill(paths[key]!, with: .color(Color(.sRGB, red: (red + 0.5) / 16, green: (green + 0.5) / 16,
                                                     blue: (blue + 0.5) / 16, opacity: (alpha + 0.5) / 8)))
        }
        if !filled {
            // A faint rim light, so the glassy heart still reads at a glance against a bright star field.
            ctx.stroke(rim, with: .color(Theme.dim.opacity(0.85)), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
    }
}
