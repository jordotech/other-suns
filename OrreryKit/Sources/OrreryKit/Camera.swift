import Foundation

/// An eye in the galaxy at true scale: where it is, in galaxy units, and which way it faces. Yaw turns it about the
/// galaxy's y axis and pitch tilts it up or down; there is no roll. Free roam is a pose and nothing else.
public struct Pose: Sendable, Equatable {
    public var position: SIMD3<Double>
    public var yaw, pitch: Double

    /// Free roam draws nothing nearer than this: about a hundredth of an AU, the locked view's closest zoom.
    public static let near = 1e-9

    public init(position: SIMD3<Double>, yaw: Double, pitch: Double) {
        self.position = position; self.yaw = yaw; self.pitch = pitch
    }

    /// The way it faces, one unit long: what lies along it is drawn in the middle of the screen.
    public var forward: SIMD3<Double> { SIMD3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) }

    /// Screen x and y in points, and depth, or nil when the point is nearer than `near` or behind the eye.
    public func project(_ point: SIMD3<Double>, width: Double, height: Double, near: Double) -> SIMD3<Double>? {
        let p = point - position
        let cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch)
        let x1 = p.x * cy - p.z * sy, z1 = p.x * sy + p.z * cy
        let y1 = p.y * cp - z1 * sp, depth = p.y * sp + z1 * cp
        if depth < near { return nil }
        let f = min(width, height) * 0.95 / depth
        return SIMD3(width / 2 + x1 * f, height / 2 - y1 * f, depth)
    }

    /// Turned by a drag of dx, dy points on a screen whose shorter side is `side`, so the sky in the middle of the screen
    /// moves with the finger. It stops short of looking straight up or down.
    public func turned(dx: Double, dy: Double, side: Double) -> Pose {
        let focal = side * 0.95
        return Pose(position: position, yaw: yaw - dx / focal, pitch: max(-1.5, min(1.5, pitch + dy / focal)))
    }

    /// "x,y,z,yaw,pitch": parsecs from the Sun and degrees, as the `-pose` launch argument takes it.
    public init?(argument: String) {
        let parts = argument.split(separator: ",", omittingEmptySubsequences: false)
        let n = parts.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 5, n.count == 5 else { return nil }
        self.init(position: SIMD3(n[0], n[1], n[2]) / Scale.parsecs, yaw: n[3] * .pi / 180, pitch: n[4] * .pi / 180)
    }

    public var argument: String {
        let p = position * Scale.parsecs, deg = 180 / Double.pi
        return String(format: "%.15g,%.15g,%.15g,%.10g,%.10g", p.x, p.y, p.z, yaw * deg, pitch * deg)
    }
}

/// The galaxy camera of index.html, which the locked view uses: it circles `target` at `dist`, turned by yaw and tilted
/// by pitch. `target` is a place in the galaxy laid out at `scale`.
public struct Camera: Sendable, Equatable {
    public var yaw, pitch, dist: Double
    public var target: SIMD3<Double>
    public var scale: Scale

    public init(yaw: Double, pitch: Double, dist: Double, target: SIMD3<Double>, scale: Scale) {
        self.yaw = yaw; self.pitch = pitch; self.dist = dist; self.target = target; self.scale = scale
    }

    /// Where free roam starts: outside the star cloud, looking at the Sun.
    public static let overview = Camera(yaw: 0.6, pitch: 0.35, dist: 70, target: .zero, scale: .real)

    /// The true-scale camera that sees what `pose` sees, circling the point `dist` ahead of the eye.
    public init(_ pose: Pose, dist: Double) {
        self.init(yaw: pose.yaw, pitch: pose.pitch, dist: dist, target: pose.position + pose.forward * dist, scale: .real)
    }

    /// Where the camera's eye is: `dist` back from its target, facing it.
    public var pose: Pose {
        var eye = Pose(position: target, yaw: yaw, pitch: pitch)
        eye.position -= eye.forward * dist
        return eye
    }

    /// Screen x and y in points, and depth, or nil when the point is behind the near limit.
    public func project(_ point: SIMD3<Double>, width: Double, height: Double) -> SIMD3<Double>? {
        pose.project(point, width: width, height: height, near: scale.near(dist))
    }
}
