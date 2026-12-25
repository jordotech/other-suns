import Foundation

// How bright and how big a star looks from where the eye is floating, from its real data (#20), when Realism is on.
// Apparent magnitude m = M + 5 log10(d/10), with M the star's absolute magnitude (worked out once at load, see Star)
// and d the eye's distance in parsecs, so flying toward a star brightens it and flying away fades it. Far away a star
// is a point whose size comes from its brightness; very close, its real disk (angular size 2R/d) takes over.

/// A star as drawn in the galaxy: how opaque its dot is, how wide in points, and the apparent magnitude both came
/// from (the renderer glows only the brightest few, by magnitude).
public struct StarDot: Sendable {
    public let opacity, diameter, magnitude: Double
    @inlinable public init(opacity: Double, diameter: Double, magnitude: Double) {
        self.opacity = opacity; self.diameter = diameter; self.magnitude = magnitude
    }
}

/// The dot a galaxy star is drawn as. Realism off, or at compressed scale where distances are squeezed, it is the
/// classic dot main always drew: sized by depth and planet count, fully opaque. Realism on at true scale it is the
/// real starlight from the eye's distance: `depth` along the facing, stretched by `offset`, the squared sideways
/// offset on screen over the focal length.
@inlinable
public func galaxyDot(_ star: Star, depth: Double, offset: Double, focal: Double, scale: Scale, realism: Bool) -> StarDot {
    guard realism, scale == .real else {
        return StarDot(opacity: 1, diameter: galaxyDotDiameter(depth: depth, planets: star.planets.count, scale: scale),
                       magnitude: .infinity)
    }
    return starDot(star, distance: depth * (1 + offset).squareRoot() * Scale.parsecs, focal: focal)
}

/// The real dot for `star` seen from `distance` parsecs away, on a screen whose focal length is `focal` points (the
/// shorter side times 0.95, as Pose.project has it). True flux ratios with no floor: opacity is the flux against a
/// magnitude-2.75 star (so a magnitude-6 star, the naked eye's limit, is 5% opaque) and the point's diameter follows
/// the square root of the flux, as a disk spreading the same light would. The real disk wins when it is the larger,
/// capped at 400 points so flying through a star cannot hand the canvas an unbounded ellipse.
public func starDot(_ star: Star, distance: Double, focal: Double) -> StarDot {
    let d = max(distance, 1e-9) // the eye can sit on a star; log10 and the disk both need a distance
    let m = star.absoluteMagnitude + 5 * log10(d / 10)
    let opacity = min(1, pow(10, -0.4 * (m - 2.75)))
    let point = min(StarDot.widestPoint, 2.5 * pow(10, -0.2 * (m - 2.75)))
    // The Sun's radius is 2.2546e-8 parsecs; the disk's angular size is 2R/d radians, focal points each.
    let disk = focal * 2 * star.diskRadius * 2.2546e-8 / d
    return StarDot(opacity: opacity, diameter: min(400, max(point, disk)), magnitude: m)
}

extension StarDot {
    /// No point of light is wider than this, so a wider dot is the star's real disk.
    @usableFromInline static let widestPoint = 16.0
    @inlinable public var isDisk: Bool { diameter > Self.widestPoint }

    /// The party look's flare: how far it reaches in points, further the brighter the star looks from here, and how
    /// strong it is, fading as the real disk grows until there is only the disk. The Sun from 96 AU reaches 110.
    public var flare: (reach: Double, strength: Double) {
        let grown = max(0, min(1, (diameter - Self.widestPoint) / 64))
        return (max(45, min(180, 110 - 7 * (magnitude + 16.9))), 1 - grown * grown * (3 - 2 * grown))
    }
}
