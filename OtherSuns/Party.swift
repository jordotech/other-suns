import OrreryKit
import SwiftUI

/// The two skies to choose from, in the first launch and in Preferences.
enum Look: String, CaseIterable {
    case calm, party

    var label: String { self == .calm ? "Calm" : "Party" }
    var blurb: String {
        self == .calm ? "True star colors.\nNothing flashes." : "Confetti stars that twinkle,\nand a Sun that flares."
    }
}

/// What the party look is made of. Calm has none of it and Party all; Preferences switches each by itself.
struct Effects: OptionSet {
    let rawValue: Int
    static let confetti = Effects(rawValue: 1), twinkle = Effects(rawValue: 2), flares = Effects(rawValue: 4), planets = Effects(rawValue: 8)
    static let all: Effects = [.confetti, .twinkle, .flares, .planets]

    /// `mix` is the viewer's own, or below zero while they have a whole look.
    init(_ look: Look, mix: Int) { self = mix >= 0 ? Effects(rawValue: mix) : look == .party ? .all : [] }
    init(rawValue: Int) { self.rawValue = rawValue }

    /// The look this is, or nil for a mix.
    var look: Look? { isEmpty ? .calm : self == .all ? .party : nil }
}

/// The party look: every star a color of confetti, twinkling, and flares on the bright ones. It says nothing true about a
/// star, which is what the calm look is for. With Reduce Motion on, nothing twinkles or turns.
struct Party {
    let effects: Effects
    let still: Bool
    let t: Double

    init(_ effects: Effects, still: Bool, t: Double) { self.effects = effects; self.still = still; self.t = still ? 0 : t }

    private static let palette: [UInt32] = [0xFF2E93, 0xFF93C6, 0xC4B5FD, 0x19E3D0, 0x8B5CF6]
    /// Stars breathe in a few groups, each at its own pace, so the dots still batch into a few dozen paths. Sixteen groups
    /// took a frame from 17 to 26 ms.
    private static let groups: UInt64 = 5
    /// The group that does not twinkle.
    static let steady = 5

    /// A star's color and the group it twinkles with: scrambled from its number, so always the same.
    static func star(_ index: Int) -> (color: UInt32, group: Int) {
        var x = UInt64(index) &+ 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        x ^= x >> 31
        return (palette[Int(x % UInt64(palette.count))], Int((x >> 8) % groups))
    }

    /// How bright a group is now, up to 1.
    func shine(_ group: Int) -> Double {
        if still || !effects.contains(.twinkle) || group == Self.steady { return 1 }
        let g = Double(group)
        return 0.68 + 0.32 * (sin(t * (1.3 + 0.23 * g) + g * 2.4) * 0.6 + sin(t * (2.9 + 0.31 * g) + g) * 0.4)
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

    /// The light of a star seen up close: a bloom and slow rays.
    func sunburst(at p: CGPoint, size: Double, color: Color, t: Double) {
        var light = self
        light.blendMode = .plusLighter
        let r = size * (1 + 0.04 * sin(t * 0.9))
        light.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.95), location: 0), .init(color: color.opacity(0.75), location: 0.07),
                                                          .init(color: World.pink.opacity(0.28), location: 0.2), .init(color: World.purple.opacity(0.12), location: 0.5),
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
    }

    /// A planet lit from its star's side, with a faint glow.
    @MainActor func globe(at p: CGPoint, radius r: Double, color: UInt32, from sun: CGPoint) {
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
