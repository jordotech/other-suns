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
