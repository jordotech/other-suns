import Foundation

/// Two fingers twisting, read as the turn since the last reading. The first few degrees are ignored, so a pinch
/// stays level.
public struct Twist {
    private var last: Double?

    public init() {}

    /// The radians turned since the last reading, or nil while there is nothing to turn. Fingers that meet have no
    /// angle: the gesture then gives NaN, which would blank the sky for good.
    public mutating func turn(to angle: Double) -> Double? {
        guard angle.isFinite else { return nil }
        if last == nil, abs(angle) < 8 * .pi / 180 { return nil }
        defer { last = angle }
        return angle - (last ?? angle)
    }
}
