import Foundation

/// Which way an eye faces: yaw turns it about the galaxy's y axis, pitch tilts it up or down, and roll turns the
/// picture about the middle of the screen, anticlockwise.
public struct Heading: Sendable, Equatable {
    public var yaw, pitch, roll: Double

    public init(yaw: Double, pitch: Double, roll: Double) { self.yaw = yaw; self.pitch = pitch; self.roll = roll }

    /// The galaxy directions that show as screen right, screen up and straight ahead.
    var axes: (right: SIMD3<Double>, up: SIMD3<Double>, forward: SIMD3<Double>) {
        let right = SIMD3(cos(yaw), 0, -sin(yaw))
        let up = SIMD3(-sin(pitch) * sin(yaw), cos(pitch), -sin(pitch) * cos(yaw))
        let forward = SIMD3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
        return (right * cos(roll) - up * sin(roll), right * sin(roll) + up * cos(roll), forward)
    }

    /// Turned `a` toward the screen's right and then `b` toward its top, with no limit either way: going over the
    /// top comes out upside down, which is yaw and roll half a turn round.
    public func swung(right a: Double, up b: Double) -> Heading {
        var (right, up, forward) = axes
        (forward, right) = (forward * cos(a) + right * sin(a), right * cos(a) - forward * sin(a))
        (forward, up) = (forward * cos(b) + up * sin(b), up * cos(b) - forward * sin(b))
        return Heading(right: right, up: up, forward: forward)
    }

    private init(right: SIMD3<Double>, up: SIMD3<Double>, forward: SIMD3<Double>) {
        let pitch = asin(max(-1, min(1, forward.y)))
        guard hypot(forward.x, forward.z) > 1e-9 else { // straight up or down: yaw and roll are one turn, kept as yaw
            let sign: Double = forward.y > 0 ? -1 : 1
            self.init(yaw: atan2(sign * up.x, sign * up.z), pitch: pitch, roll: 0)
            return
        }
        let yaw = atan2(forward.x, forward.z), level = Heading(yaw: yaw, pitch: pitch, roll: 0).axes
        self.init(yaw: yaw, pitch: pitch, roll: atan2(-(right * level.up).sum(), (right * level.right).sum()))
    }
}

/// An eye in the galaxy at true scale: where it is, in galaxy units, and which way it faces. Free roam is a pose and
/// nothing else. It is kept as an offset from an origin, a star nearby, since a place measured from the Sun is only good
/// to metres at the nearest stars and kilometres far off.
public struct Pose: Sendable, Equatable {
    public let origin: SIMD3<Double>
    public var offset: SIMD3<Double>
    /// To move the eye, change `offset`: this is rounded.
    public var position: SIMD3<Double> {
        get { origin + offset }
        set { offset = newValue - origin }
    }
    public var yaw, pitch, roll: Double

    /// Free roam draws nothing nearer than this: about a hundredth of an AU, the locked view's closest zoom.
    public static let near = 1e-9

    public init(position: SIMD3<Double>, yaw: Double, pitch: Double, roll: Double = 0) {
        self.init(origin: .zero, offset: position, yaw: yaw, pitch: pitch, roll: roll)
    }

    public init(origin: SIMD3<Double>, offset: SIMD3<Double>, yaw: Double, pitch: Double, roll: Double = 0) {
        self.origin = origin; self.offset = offset; self.yaw = yaw; self.pitch = pitch; self.roll = roll
    }

    /// From the eye to a point.
    public func off(to point: SIMD3<Double>) -> SIMD3<Double> { (point - origin) - offset }

    /// Every part of it a real number. One that is not would trap the cockpit's tapes.
    public var isFinite: Bool { [position.x, position.y, position.z, yaw, pitch, roll].allSatisfy(\.isFinite) }

    /// The way it faces, one unit long: what lies along it is drawn in the middle of the screen.
    public var forward: SIMD3<Double> { SIMD3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) }

    /// Screen x and y in points, and depth, or nil when the point is nearer than `near` or behind the eye.
    public func project(_ point: SIMD3<Double>, width: Double, height: Double, near: Double) -> SIMD3<Double>? {
        let p = off(to: point)
        let cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch)
        let x1 = p.x * cy - p.z * sy, z1 = p.x * sy + p.z * cy
        let y1 = p.y * cp - z1 * sp, depth = p.y * sp + z1 * cp
        if depth < near { return nil }
        let f = min(width, height) * 0.95 / depth
        let cr = cos(roll), sr = sin(roll)
        return SIMD3(width / 2 + (x1 * cr - y1 * sr) * f, height / 2 - (x1 * sr + y1 * cr) * f, depth)
    }

    /// Turned by a drag of dx, dy points on a screen whose shorter side is `side`, so the sky in the middle of the screen
    /// moves with the finger. It turns about the screen's own axes, over the top and all: about the galaxy's vertical, a
    /// sideways drag while looking steeply down would spin the sky.
    public func turned(dx: Double, dy: Double, side: Double) -> Pose {
        let focal = side * 0.95, to = Heading(yaw: yaw, pitch: pitch, roll: roll).swung(right: -dx / focal, up: dy / focal)
        return Pose(origin: origin, offset: offset, yaw: to.yaw, pitch: to.pitch, roll: to.roll)
    }

    /// "x,y,z,yaw,pitch" and optionally ",roll": parsecs from the Sun and degrees, as the `-pose` launch argument takes it.
    public init?(argument: String) {
        let parts = argument.split(separator: ",", omittingEmptySubsequences: false)
        let n = parts.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard (5...6).contains(parts.count), n.count == parts.count else { return nil }
        self.init(position: SIMD3(n[0], n[1], n[2]) / Scale.parsecs, yaw: n[3] * .pi / 180, pitch: n[4] * .pi / 180,
                  roll: n.count == 6 ? n[5] * .pi / 180 : 0)
    }

    public var argument: String {
        let p = position * Scale.parsecs, deg = 180 / Double.pi
        let five = String(format: "%.15g,%.15g,%.15g,%.10g,%.10g", p.x, p.y, p.z, yaw * deg, pitch * deg)
        return roll == 0 ? five : five + String(format: ",%.10g", roll * deg)
    }
}

/// The galaxy camera of index.html, which the locked view uses: it circles `target` at `dist`, turned by yaw and tilted
/// by pitch. `target` is a place in the galaxy laid out at `scale`.
public struct Camera: Sendable, Equatable {
    public var yaw, pitch, roll, dist: Double
    public var target: SIMD3<Double>
    public var scale: Scale
    /// Which way the eye faces after looking around, away from the target. nil while it faces the target.
    public var gaze: Heading?

    public init(yaw: Double, pitch: Double, dist: Double, target: SIMD3<Double>, scale: Scale, roll: Double = 0) {
        self.yaw = yaw; self.pitch = pitch; self.roll = roll; self.dist = dist; self.target = target; self.scale = scale
    }

    /// Where free roam starts: outside the star cloud, looking at the Sun.
    public static let overview = Camera(yaw: 0.6, pitch: 0.35, dist: 70, target: .zero, scale: .real)

    /// The true-scale camera that sees what `pose` sees, circling the point `dist` ahead of the eye.
    public init(_ pose: Pose, dist: Double) {
        self.init(yaw: pose.yaw, pitch: pose.pitch, dist: dist, target: pose.position + pose.forward * dist, scale: .real,
                  roll: pose.roll)
    }

    /// Where the camera's eye is: `dist` back from its target, facing it unless it has looked away.
    public var pose: Pose {
        var eye = Pose(origin: target, offset: .zero, yaw: yaw, pitch: pitch, roll: roll)
        eye.offset -= eye.forward * dist
        if let gaze { eye.yaw = gaze.yaw; eye.pitch = gaze.pitch; eye.roll = gaze.roll }
        return eye
    }

    /// Circled round its target by a drag of dx, dy points, as far as you like in any direction.
    public func orbited(dx: Double, dy: Double) -> Camera {
        let h = Heading(yaw: yaw, pitch: pitch, roll: roll).swung(right: dx * 0.005, up: dy * 0.005)
        var moved = self
        moved.yaw = h.yaw; moved.pitch = h.pitch; moved.roll = h.roll; moved.gaze = nil
        return moved
    }

    /// The head turned by a drag, the eye staying put: the sky in the middle of the screen moves with the finger.
    public func looked(dx: Double, dy: Double, side: Double) -> Camera {
        let focal = side * 0.95
        var moved = self
        moved.gaze = (gaze ?? Heading(yaw: yaw, pitch: pitch, roll: roll)).swung(right: -dx / focal, up: dy / focal)
        return moved
    }

    /// The picture turned about the middle of the screen, anticlockwise.
    public func rolled(by angle: Double) -> Camera {
        var moved = self
        if gaze != nil { moved.gaze?.roll += angle } else { moved.roll += angle }
        return moved
    }

    /// Screen x and y in points, and depth, or nil when the point is behind the near limit.
    public func project(_ point: SIMD3<Double>, width: Double, height: Double) -> SIMD3<Double>? {
        pose.project(point, width: width, height: height, near: scale.near(dist))
    }
}
