import Foundation

// Planet labels in the system view (#37): colored from the theme palette so overlapping names can be told
// apart, and dimmed behind the nearest label where they collide. The decisions are pure functions here so
// they can be tested without a canvas; Renderer measures the text and draws what these return.

/// The theme's accent colors (OtherSuns/Theme.swift), as hex so the contrast can be tested here.
/// The purple is a lighter tint of Theme.purple (#8B5CF6): the pure purple is only about 4.6:1 on the
/// void, on the edge of readable at caption size. Every color here is at least 4.5:1 on #0E0A1F.
let planetLabelPalette: [UInt32] = [0xFF2E93, 0x19E3D0, 0xA78BFA, 0xF4F0FF, 0xA79DCC]

/// FNV-1a over the UTF-8 bytes: a fixed hash, so a planet's label color is the same every frame, every
/// launch and in every system. Swift's `hashValue` is seeded per launch and would recolor on relaunch.
func labelHash(_ name: String) -> UInt32 {
    name.utf8.reduce(0x811C_9DC5) { hash, byte in (hash ^ UInt32(byte)) &* 0x0100_0193 }
}

/// One label color per planet name, in the order given (the system's order). Each planet prefers the
/// palette slot its name hashes to; if that is the color its neighbor just took, it steps to the next
/// slot, so neighboring planets never share a color and the colors spread through the palette.
public func planetLabelColors(_ names: [String]) -> [UInt32] {
    var colors: [UInt32] = []
    for name in names {
        var slot = Int(labelHash(name) % UInt32(planetLabelPalette.count))
        if colors.last == planetLabelPalette[slot] { slot = (slot + 1) % planetLabelPalette.count }
        colors.append(planetLabelPalette[slot])
    }
    return colors
}

/// WCAG contrast ratio between two sRGB hex colors, 1 (same) to 21 (black on white).
func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    let luminance = { (hex: UInt32) in
        [16, 8, 0].map { shift -> Double in
            let channel = Double(hex >> shift & 0xFF) / 255
            return channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }.enumerated().reduce(0) { $0 + [0.2126, 0.7152, 0.0722][$1.offset] * $1.element }
    }
    let (lighter, darker) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
    return (lighter + 0.05) / (darker + 0.05)
}

/// A label's rectangle on screen, in points.
public struct LabelRect: Equatable, Sendable {
    public let x, y, width, height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
    func overlaps(_ other: LabelRect) -> Bool {
        x < other.x + other.width && other.x < x + width && y < other.y + other.height && other.y < y + height
    }
}

/// How faint a label behind a nearer one is drawn.
public let dimmedPlanetLabelOpacity = 0.25

/// Label indices nearest first: the selected planet counts as nearest, so the planet you picked can
/// always be read, then by depth toward the viewer, larger first. Equal depths keep system order,
/// a fixed tie-break so labels do not flicker between frames.
public func planetLabelOrder(depths: [Double], selected: Int?) -> [Int] {
    depths.indices.sorted { a, b in
        if a == b { return false }
        if a == selected { return true }
        if b == selected { return false }
        return depths[a] != depths[b] ? depths[a] > depths[b] : a < b
    }
}

/// One opacity per label: full unless its rectangle overlaps a nearer label's, in which case dimmed.
/// Overlap is checked against nearer labels dimmed or not, so in a chain where A overlaps B and B
/// overlaps C, C dims behind B even though it clears A — only the nearest of a pile reads clearly.
public func planetLabelOpacities(rects: [LabelRect], depths: [Double], selected: Int?) -> [Double] {
    var opacities = [Double](repeating: 1, count: rects.count)
    let order = planetLabelOrder(depths: depths, selected: selected)
    for (place, index) in order.enumerated() where order[..<place].contains(where: { rects[$0].overlaps(rects[index]) }) {
        opacities[index] = dimmedPlanetLabelOpacity
    }
    return opacities
}

/// Which side of its dot a label sits on.
public enum LabelSide: Equatable, Sendable {
    case right, left, above, below

    /// Sides to try, best first: the preferred side, then the opposite side (the
    /// flip planet labels already make at the screen's edge), then the rest.
    var order: [LabelSide] {
        switch self {
        case .right: [.right, .left, .below, .above]
        case .left: [.left, .right, .below, .above]
        case .above: [.above, .below, .right, .left]
        case .below: [.below, .above, .right, .left]
        }
    }
}

/// A body's dot on screen, which no label may cover: labelled or not, every
/// moon's dot and the planet's own are obstacles to every name.
public struct LabelDot: Equatable, Sendable {
    public let center: SIMD2<Double>
    public let radius: Double
    public init(center: SIMD2<Double>, radius: Double) {
        self.center = center; self.radius = radius
    }
}

/// One name asking for a place beside its dot. `priority` orders the asking —
/// larger first, so the planet's name (infinite) and then larger moons win the
/// free sides — and `mustShow` names (the planet, the picked moon) are drawn
/// on the least-bad side rather than hidden when every side is blocked.
public struct LabelRequest: Sendable {
    public let dot: LabelDot
    public let size: SIMD2<Double>
    public let priority: Double
    public let preferred: LabelSide
    public let gap: Double
    public let mustShow: Bool
    /// A body this one is in front of, which its name may cover.
    public let over: LabelDot?

    public init(dot: LabelDot, size: SIMD2<Double>, priority: Double,
                preferred: LabelSide = .right, gap: Double = 3, mustShow: Bool = false, over: LabelDot? = nil) {
        self.over = over
        self.dot = dot; self.size = size; self.priority = priority
        self.preferred = preferred; self.gap = gap; self.mustShow = mustShow
    }

    func rect(on side: LabelSide) -> LabelRect {
        let (cx, cy) = (dot.center.x, dot.center.y), reach = dot.radius + gap
        return switch side {
        case .right: LabelRect(x: cx + reach, y: cy - size.y / 2, width: size.x, height: size.y)
        case .left: LabelRect(x: cx - reach - size.x, y: cy - size.y / 2, width: size.x, height: size.y)
        case .above: LabelRect(x: cx - size.x / 2, y: cy - reach - size.y, width: size.x, height: size.y)
        case .below: LabelRect(x: cx - size.x / 2, y: cy + reach, width: size.x, height: size.y)
        }
    }
}

/// Where a label was last frame, for hysteresis: a label keeps its side while
/// that side stays free instead of jumping back the moment its preferred side
/// frees up, and a hidden label needs clear room before it reappears, so names
/// do not flicker as bodies drift past each other while the clock runs.
public enum LabelHistory: Equatable, Sendable {
    case unseen, hidden, side(LabelSide)
}

/// A label's place this frame; nil rect and side when it hides.
public struct PlacedLabel: Equatable, Sendable {
    public let rect: LabelRect?
    public let side: LabelSide?
    public var history: LabelHistory { side.map(LabelHistory.side) ?? .hidden }
}

extension LabelRect {
    var maxX: Double { x + width }
    var maxY: Double { y + height }
    func expanded(by amount: Double) -> LabelRect {
        LabelRect(x: x - amount, y: y - amount, width: width + 2 * amount, height: height + 2 * amount)
    }
    /// How far a dot's centre is from this rectangle, 0 when inside it.
    func distance(to point: SIMD2<Double>) -> Double {
        hypot(point.x - min(max(point.x, x), maxX), point.y - min(max(point.y, y), maxY))
    }
}

/// Place planet-view labels (#46 follow-up): unlike the system view, where a
/// colliding planet label only dims, a moon's name here moves to another side
/// of its dot or hides rather than printing over another name or a dot — with
/// up to nine names around one planet, dimming left them unreadable. The
/// picked body is placed first, then by priority (the planet's name, then
/// larger moons); equal priorities keep list order, as planet labels do.
/// `previous` is last frame's history per request, for hysteresis.
public func placeLabels(_ requests: [LabelRequest], selected: Int? = nil,
                        dots: [LabelDot] = [], bounds: LabelRect,
                        previous: [LabelHistory] = []) -> [PlacedLabel] {
    let order = requests.indices.sorted { a, b in
        if a == b { return false }
        if a == selected { return true }
        if b == selected { return false }
        return requests[a].priority != requests[b].priority
            ? requests[a].priority > requests[b].priority : a < b
    }
    var placed = [PlacedLabel](repeating: PlacedLabel(rect: nil, side: nil), count: requests.count)
    var taken: [LabelRect] = []
    for index in order {
        let request = requests[index]
        let history = previous.indices.contains(index) ? previous[index] : .unseen
        // A hidden label must clear everything by a margin to come back; one
        // already showing only has to keep clear, so it does not blink out.
        let clearance = history == .hidden && !request.mustShow ? 4.0 : 0.0
        func isFree(_ rect: LabelRect) -> Bool {
            rect.x >= bounds.x + clearance && rect.y >= bounds.y + clearance
                && rect.maxX <= bounds.maxX - clearance && rect.maxY <= bounds.maxY - clearance
                && !taken.contains { rect.expanded(by: 2 + clearance).overlaps($0) }
                // Not for its own dot, which is only `gap` away: the label could never come back.
                && !dots.contains { $0 != request.over && rect.distance(to: $0.center) < $0.radius + 1 + ($0 == request.dot ? 0 : clearance) }
        }
        var sides = request.preferred.order
        if case .side(let last) = history {
            sides = [last] + sides.filter { $0 != last }
        }
        if let side = sides.first(where: { isFree(request.rect(on: $0)) }) {
            placed[index] = PlacedLabel(rect: request.rect(on: side), side: side)
        } else if request.mustShow, let side = sides.min(by: { badness(request.rect(on: $0)) < badness(request.rect(on: $1)) }) {
            placed[index] = PlacedLabel(rect: request.rect(on: side), side: side)
        }
        if let rect = placed[index].rect { taken.append(rect) }

        // How much a must-show name would cover on a side, least first: other
        // names and dots it overlaps, and how far it runs off the sky.
        func badness(_ rect: LabelRect) -> Double {
            var score = max(0, bounds.x - rect.x) + max(0, bounds.y - rect.y)
                + max(0, rect.maxX - bounds.maxX) + max(0, rect.maxY - bounds.maxY)
            for other in taken {
                score += max(0, min(rect.maxX, other.maxX) - max(rect.x, other.x))
                    * max(0, min(rect.maxY, other.maxY) - max(rect.y, other.y))
            }
            for dot in dots where rect.distance(to: dot.center) < dot.radius {
                score += (dot.radius - rect.distance(to: dot.center)) * rect.height
            }
            return score
        }
    }
    return placed
}
