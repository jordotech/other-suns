import Foundation

/// The galaxy camera of index.html: it circles `target` at `dist`, turned by yaw and tilted by pitch.
public struct Camera: Sendable, Equatable {
    public var yaw, pitch, dist: Double
    public var target: SIMD3<Double>

    public init(yaw: Double, pitch: Double, dist: Double, target: SIMD3<Double>) {
        self.yaw = yaw; self.pitch = pitch; self.dist = dist; self.target = target
    }

    /// Screen x and y in points, and depth, or nil when the point is behind the near limit.
    public func project(_ point: SIMD3<Double>, width: Double, height: Double) -> SIMD3<Double>? {
        let p = point - target
        let cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch)
        let x1 = p.x * cy - p.z * sy, z1 = p.x * sy + p.z * cy
        let y1 = p.y * cp - z1 * sp, depth = p.y * sp + z1 * cp + dist
        if depth < 0.2 { return nil }
        let f = min(width, height) * 0.95 / depth
        return SIMD3(width / 2 + x1 * f, height / 2 - y1 * f, depth)
    }
}
