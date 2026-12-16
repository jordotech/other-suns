import Foundation

// How bright and how big a star looks from where the eye is floating, from its real data (#20).
// Apparent magnitude m = M + 5 log10(d/10), with M the star's absolute magnitude (worked out once at
// load, see Star) and d the eye's distance in parsecs, so flying toward a star brightens it and flying
// away fades it. Far away a star is a point whose size comes from its brightness; very close, its real
// disk (angular size 2R/d) grows past the point and takes over.

/// A star as drawn in the galaxy: how opaque its dot is, how wide in points, and the apparent magnitude
/// both came from (the renderer glows only the brightest few, by magnitude).
public struct StarDot: Sendable {
    public let opacity, diameter, magnitude: Double
}

/// The dot for `star` seen from `distance` parsecs away, on a screen whose focal length is `focal`
/// points (the shorter side times 0.95, as Pose.project has it).
///
/// Realism off (the default) runs the magnitude through a tuned curve with a floor, so the sky stays
/// readable and nothing vanishes: opacity falls 0.04 and diameter 0.14 points per magnitude, from full
/// and 4.6 points at m = 1 down to a floor of 0.12 and 0.9 points. Realism on keeps true flux ratios
/// with no floor: opacity is the flux against a magnitude-2.75 star (so a magnitude-6 star, the naked
/// eye's limit, is 5% opaque) and the point's diameter follows the square root of the flux, as a disk
/// spreading the same light would. Either way the real disk wins when it is the larger, capped at
/// 400 points so flying through a star cannot hand the canvas an unbounded ellipse.
public func starDot(_ star: Star, distance: Double, focal: Double, realism: Bool) -> StarDot {
    let d = max(distance, 1e-9) // the eye can sit on a star; log10 and the disk both need a distance
    let m = star.absoluteMagnitude + 5 * log10(d / 10)
    let opacity, point: Double
    if realism {
        opacity = min(1, pow(10, -0.4 * (m - 2.75)))
        point = min(16, 2.5 * pow(10, -0.2 * (m - 2.75)))
    } else {
        opacity = max(0.12, min(1, 1.04 - 0.04 * m))
        point = max(0.9, min(7, 4.6 - 0.14 * m))
    }
    // The Sun's radius is 2.2546e-8 parsecs; the disk's angular size is 2R/d radians, focal points each.
    let disk = focal * 2 * star.diskRadius * 2.2546e-8 / d
    return StarDot(opacity: opacity, diameter: min(400, max(point, disk)), magnitude: m)
}
