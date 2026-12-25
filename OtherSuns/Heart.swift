import OrreryKit
import SwiftUI

/// The map pin that keeps a position, as the heart keeps an object. Fill it even-odd, for the hole.
struct PinIcon: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width / 2, rect.height * 0.37), c = CGPoint(x: rect.midX, y: rect.minY + r), tip = CGPoint(x: rect.midX, y: rect.maxY)
        var path = Path()
        path.addArc(center: c, radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addQuadCurve(to: tip, control: CGPoint(x: c.x + r, y: c.y + r * 0.9))
        path.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - r, y: c.y + r * 0.9))
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: c.x - r * 0.38, y: c.y - r * 0.38, width: r * 0.76, height: r * 0.76))
        return path
    }
}

/// The flat save heart immediately left of an object's name (#55): an outline while the object is not
/// saved, filled pink once it is. It sits by the facts panel's title — a moon, a planet, a star, or a
/// non-star — and by a circled star's name on the sky. A tap keeps the object with where the viewer is
/// now, or forgets it. The glyph is small, as the approved mockup has it; the tap target around it is
/// 44 points each way, and the glyph grows with the text size.
struct SaveHeartButton: View {
    let sky: Sky
    let object: SavedLocation.Object
    /// The glyph's text style, sized to the name beside it: the panel title's, or the sky label's.
    var glyph: Font = .title3
    /// Where the glyph sits in its 44-point target: at the panel's margin, or centred on the sky.
    var glyphAlignment: Alignment = .center
    /// A list row's place. nil keeps the object where the viewer is now.
    var keeping: SavedLocation?

    var body: some View {
        let saved = sky.favorites.contains(object)
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if let keeping { sky.toggle(keeping) } else { sky.toggleSaved(at: Date.timeIntervalSinceReferenceDate) }
        } label: {
            Image(systemName: saved ? "heart.fill" : "heart")
                .font(glyph.weight(.semibold))
                .foregroundStyle(saved ? Theme.pink : Theme.dim)
                .frame(width: 44, height: 44, alignment: glyphAlignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Save \(object.name)"))
        .accessibilityValue(saved ? "saved" : "not saved")
        .accessibilityIdentifier("heart")
    }
}
