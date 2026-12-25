import OrreryKit
import SwiftUI

// SPIKE, throwaway: confetti colors, twinkling and light flares, to look at in the simulator.

struct Party {
    var confetti = false, twinkle = false, flare = false
    var t = 0.0

    static let palette: [UInt32] = [0xFF2E93, 0xFF93C6, 0xC4B5FD, 0x19E3D0, 0x8B5CF6]

    /// The same star is always the same: its number, scrambled.
    static func hash(_ i: Int) -> UInt64 {
        var x = UInt64(bitPattern: Int64(i)) &+ 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        return x ^ (x >> 31)
    }

    /// A few groups of stars, each breathing at its own pace, so the dots still batch into a few dozen paths.
    static let groups = 5
    func shine(_ group: Int) -> Double {
        guard twinkle else { return 1 }
        let g = Double(group), wave = sin(t * (1.3 + 0.23 * g) + g * 2.4) * 0.6 + sin(t * (2.9 + 0.31 * g) + g) * 0.4
        return 0.68 + 0.32 * wave
    }
}

extension GraphicsContext {
    /// A four-pointed sparkle.
    func sparkle(at p: CGPoint, reach r: Double, color: Color) {
        var path = Path()
        let waist = r * 0.09
        for k in 0..<4 {
            let a = Double(k) * .pi / 2, b = a + .pi / 4
            let tip = CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r), dip = CGPoint(x: p.x + cos(b) * waist, y: p.y + sin(b) * waist)
            if k == 0 { path.move(to: tip) } else { path.addLine(to: tip) }
            path.addLine(to: dip)
        }
        path.closeSubpath()
        var light = self
        light.blendMode = .plusLighter
        light.fill(path, with: .radialGradient(Gradient(colors: [.white, color, color.opacity(0)]), center: p, startRadius: 0, endRadius: r))
    }

    /// The light of a star seen up close: a bloom, slow rays, and a few lens ghosts through the middle of the screen.
    func sunburst(at p: CGPoint, size: Double, color: Color, t: Double, middle: CGPoint) {
        var light = self
        light.blendMode = .plusLighter
        let r = size * (1 + 0.04 * sin(t * 0.9))
        light.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.95), location: 0), .init(color: color.opacity(0.75), location: 0.07),
                                                          .init(color: Theme.pink.opacity(0.28), location: 0.2), .init(color: Theme.purple.opacity(0.12), location: 0.5),
                                                          .init(color: .clear, location: 1)]), center: p, startRadius: 0, endRadius: r))
        for k in 0..<12 {
            let a = Double(k) * .pi / 6 + t * 0.03, long = r * (k % 3 == 0 ? 1.0 : 0.5) * (0.85 + 0.15 * sin(t * 0.7 + Double(k) * 1.9))
            let tip = CGPoint(x: p.x + cos(a) * long, y: p.y + sin(a) * long), w = r * 0.011
            var ray = Path()
            ray.move(to: CGPoint(x: p.x - sin(a) * w, y: p.y + cos(a) * w))
            ray.addLine(to: tip)
            ray.addLine(to: CGPoint(x: p.x + sin(a) * w, y: p.y - cos(a) * w))
            light.fill(ray, with: .radialGradient(Gradient(colors: [.white.opacity(0.8), color.opacity(0.3), .clear]), center: p, startRadius: 0, endRadius: long))
        }
        let dx = middle.x - p.x, dy = middle.y - p.y
        guard hypot(dx, dy) > 30 else { return }
        for (far, wide, tint) in [(0.6, 9.0, Theme.turquoise), (1.35, 20, Theme.pink), (1.8, 12, Theme.purple), (2.3, 32, Theme.turquoise)] {
            let c = CGPoint(x: p.x + dx * far, y: p.y + dy * far)
            light.fill(Path(ellipseIn: CGRect(x: c.x - wide, y: c.y - wide, width: 2 * wide, height: 2 * wide)),
                       with: .radialGradient(Gradient(colors: [tint.opacity(0.05), tint.opacity(0.16)]), center: c, startRadius: 0, endRadius: wide))
        }
    }

    /// A planet lit from its star's side, with a faint glow.
    func globe(at p: CGPoint, radius r: Double, color: UInt32, from sun: CGPoint) {
        let hue = Color(hex: color), d = max(hypot(sun.x - p.x, sun.y - p.y), 1)
        fill(Path(ellipseIn: CGRect(x: p.x - r * 2.2, y: p.y - r * 2.2, width: r * 4.4, height: r * 4.4)),
             with: .radialGradient(Gradient(colors: [hue.opacity(0.4), .clear]), center: p, startRadius: r * 0.8, endRadius: r * 2.2))
        let lit = CGPoint(x: p.x + (sun.x - p.x) / d * r * 0.55, y: p.y + (sun.y - p.y) / d * r * 0.55)
        let disk = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        fill(disk, with: .color(Theme.void))
        fill(disk, with: .radialGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: hue, location: 0.35), .init(color: hue.opacity(0.35), location: 1)]),
                                         center: lit, startRadius: 0, endRadius: r * 1.6))
    }
}
