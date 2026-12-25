import Foundation

// Navigate, from #12: pinching walks, and the speed lever is the train. The lever moves the free roam eye the way it
// faces, or with a destination chosen from the saved locations, straight there whichever way it looks.

/// The speed lever: a dead zone at the center for stopped, then logarithmic from 1 AU to 40 light years a second
/// each way, so every part of its length speeds up by the same ratio across the powers of ten between them. Push it
/// past center to move the way you face; pull it back to move backwards, away from where you face.
public enum Lever {
    /// Galaxy units a second just outside the dead zone, and at each end.
    public static let slowest = Scale.au
    public static let fastest = 40 * Scale.lightYear
    /// Positions nearer the center than this, from -1 to 1, are the dead zone. At the edge the speed is 1 AU a second.
    public static let deadZone = 0.08

    /// The speed Fly sets: the way there in about twenty seconds, held within the lever's ends. The farthest places
    /// take longer at the fastest.
    public static func comfortable(over distance: Double) -> Double { max(slowest, min(fastest, distance / 20)) }

    /// Signed galaxy units a second at a position from -1 to 1; 0 in the dead zone around the center.
    public static func speed(at position: Double) -> Double {
        let side = abs(position)
        if side < deadZone { return 0 }
        if side >= 1 { return position < 0 ? -fastest : fastest }
        let speed = slowest * pow(fastest / slowest, (side - deadZone) / (1 - deadZone))
        return position < 0 ? -speed : speed
    }

    /// Where the lever sits for a signed speed; 0, at the center, for stopped. A speed slower than 1 AU a second,
    /// as in a halt's last moments, sits inside the dead zone in proportion, so the thumb glides into the center
    /// instead of jumping to it.
    public static func position(of speed: Double) -> Double {
        let side = abs(speed)
        if side == 0 { return 0 }
        if side < slowest { return deadZone * speed / slowest }
        let position = min(1, deadZone + (1 - deadZone) * log(side / slowest) / log(fastest / slowest))
        return speed < 0 ? -position : position
    }

    /// The notches forward: a power of ten of AU a second up to 10,000 AU, then 1 and 10 light years, and the end.
    public static let notches = [1.0, 10, 100, 1000, 10000].map { $0 * slowest } + [Scale.lightYear, 10 * Scale.lightYear, fastest]
    /// Every notch, fastest backwards through stopped to fastest forwards.
    public static let ladder = notches.reversed().map { -$0 } + [0] + notches

    /// The arrows: the first notch past `speed` the way they point, held at the ends. Compared by lever position, so a
    /// notch that came back from the slider with rounding still counts as that notch.
    public static func notch(after speed: Double, forward: Bool) -> Double {
        let at = position(of: speed), tie = 1e-9
        return forward ? ladder.first { position(of: $0) > at + tie } ?? fastest
            : ladder.last { position(of: $0) < at - tie } ?? -fastest
    }

    /// The notch nearest a lever position, for a tap on the scale.
    public static func notch(nearest at: Double) -> Double {
        ladder.min { abs(position(of: $0) - at) < abs(position(of: $1) - at) }!
    }

    /// The name written under a notch: only 1 AU and 1 light year, which a phone's lever has room to keep apart even at
    /// the largest text sizes. A third, at 100 AU, ran into "1 AU" at the default size.
    public static func label(of notch: Double) -> String? {
        notch == slowest ? "1 AU" : notch == Scale.lightYear ? "1 ly" : nil
    }
}

/// A speed in words, as the ruler writes lengths: "3 light years per second", "3 light years per second, backwards",
/// or "Stopped".
public func speedText(_ speed: Double) -> String {
    guard speed != 0 else { return "Stopped" }
    let length = lengthText(parsecs: abs(speed) * Scale.parsecs)
    return (length == "1 light years" ? "1 light year" : length) + " per second" + (speed < 0 ? ", backwards" : "")
}

/// Where a trip goes: a saved location, its star at true scale, and how near the star the trip ends and the saved
/// view takes over.
public struct Destination: Equatable, Sendable {
    public let saved: SavedLocation
    public let goal: SIMD3<Double>
    /// The saved camera's distance for a star saved at true scale, so the trip ends as far off as the view it flies to.
    /// Otherwise where a flight to the star ends, or 100 AU for a star with nothing to fit.
    public let standoff: Double

    /// nil when the catalog has lost the star.
    public init?(_ saved: SavedLocation, in galaxy: Galaxy) {
        if case .position(let view) = saved.view {
            guard let pose = galaxy.pose(view) else { return nil }
            self.saved = saved
            goal = pose.position
            standoff = 0.001 * Scale.au // near enough that the last step, straight to the pin, does not show
            return
        }
        guard let goal = galaxy.place(of: saved.star, .real), let star = galaxy.star(saved.star) else { return nil }
        self.saved = saved
        self.goal = goal
        if case .star(_, _, _, let dist) = saved.view, saved.scale == .real { standoff = dist }
        else { standoff = Scale.real.arrival(at: star) ?? 100 * Scale.au }
    }

    /// How far the eye has still to go.
    public func left(from pose: Pose) -> Double { max(0, gap(from: pose) - standoff) }

    func gap(from pose: Pose) -> Double { (pose.off(to: goal) * pose.off(to: goal)).sum().squareRoot() }
}

/// The lever and the trip it drives. Pure: `advance` says where the eye is any time later, in one step or many alike.
public enum Trip: Equatable, Sendable {
    /// No destination: the lever moves the eye the way it faces, or backwards below center. At speed 0 it floats still.
    case cruising(speed: Double)
    /// Straight for the destination at the lever's speed, whichever way the eye looks. At speed 0 it waits at center.
    case traveling(Destination, speed: Double)
    /// Stop here: slowing from the signed `from` to a halt over `halt` seconds. With a destination, the lever's speed
    /// is remembered for Resume; without one, the halt just ends in free roam, with nothing to resume.
    case halting(Destination?, from: Double, remembered: Double, elapsed: Double)
    /// Off the train, still, until Resume.
    case stopped(Destination?, remembered: Double)
    /// At the destination, where the saved view takes over.
    case arrived(Destination)

    public static let idle = Trip.cruising(speed: 0)
    /// Stop here halts in this many seconds, slowing evenly, so it covers a quarter of the speed.
    public static let halt = 0.5
    /// Near the destination the speed is at most the distance left over this many seconds, so each second closes
    /// e^4 times nearer, as a flight zooms by ratio...
    static let approach = 0.25
    /// ...but measured to a point this share of the standoff past it, so it gets there in finite time.
    static let landing = 0.05

    /// How fast the eye is going now, signed. During a halt it slows evenly from `from` to 0, so a lever bound to it
    /// slides to the center zero in step with the slowing.
    public var speed: Double {
        switch self {
        case .cruising(let speed), .traveling(_, let speed): speed
        case .halting(_, let from, _, let elapsed): from * max(0, 1 - elapsed / Self.halt)
        case .stopped, .arrived: 0
        }
    }

    /// Where the lever itself sits, apart from a halt's slide: centered while halting, stopped or arrived.
    private var leverSpeed: Double {
        switch self {
        case .cruising(let speed), .traveling(_, let speed): speed
        case .halting, .stopped, .arrived: 0
        }
    }

    public var destination: Destination? {
        switch self {
        case .cruising: nil
        case .traveling(let d, _), .arrived(let d): d
        case .halting(let d, _, _, _), .stopped(let d, _): d
        }
    }

    /// The lever moved. Off center after getting off the train, it cancels the trip; pulled below center with a
    /// destination set, it cancels the destination and cruises backwards. Centering it during a halt ends the halt.
    public func lever(_ speed: Double) -> Trip {
        switch self {
        case .cruising: .cruising(speed: speed)
        case .traveling(let d, _): speed < 0 ? .cruising(speed: speed) : .traveling(d, speed: speed)
        case .halting(let d, _, let remembered, _):
            if speed != 0 { .cruising(speed: speed) } else if let d { .stopped(d, remembered: remembered) } else { .idle }
        case .stopped: speed != 0 ? .cruising(speed: speed) : self
        case .arrived: .cruising(speed: speed)
        }
    }

    /// A destination chosen, or cleared with nil. The lever stays where it is, except that a destination chosen while
    /// cruising backwards centers it: a trip only runs forward, so the eye waits for the lever to be pushed.
    public func heading(to destination: Destination?) -> Trip {
        destination.map { .traveling($0, speed: max(0, leverSpeed)) } ?? .cruising(speed: leverSpeed)
    }

    /// Stop here, from wherever the eye is: it slows from the speed it is going, which the approach may have lowered.
    /// Cruising either way halts too, with no destination and nothing to resume.
    public func stopHere(at pose: Pose) -> Trip {
        switch self {
        case .traveling(let d, let speed) where speed > 0:
            .halting(d, from: min(speed, (d.left(from: pose) + d.standoff * Self.landing) / Self.approach), remembered: speed, elapsed: 0)
        case .cruising(let speed) where speed != 0:
            .halting(nil, from: speed, remembered: speed, elapsed: 0)
        default: self
        }
    }

    /// Resume trip: back to the remembered speed. A halt with no destination has nothing to resume.
    public var resumed: Trip {
        switch self {
        case .halting(let d?, _, let speed, _), .stopped(let d?, let speed): .traveling(d, speed: speed)
        default: self
        }
    }

    /// The eye `dt` seconds on, and the trip then. The look never changes; only the eye's position does.
    public func advance(_ pose: Pose, by dt: Double) -> (pose: Pose, trip: Trip) {
        var moved = pose
        switch self {
        case .cruising(let speed):
            moved.offset += pose.forward * speed * dt
            // Within the roam edge, as the walk is.
            let edge = Scale.roamEdge, out = (moved.position * moved.position).sum().squareRoot()
            if out > edge { moved.position *= edge / out }
            return (moved, self)
        case .traveling(let d, let speed) where speed > 0:
            if d.gap(from: pose) <= d.standoff { return (pose, .arrived(d)) }
            let landing = d.standoff * Self.landing, knee = max(speed * Self.approach, landing)
            var rest = d.left(from: pose) + landing, t = dt
            // Full speed until the distance left is what the approach would cover...
            if rest > knee {
                let run = min(t, (rest - knee) / speed)
                rest -= speed * run
                t -= run
            }
            // ...then slowing with it, until the landing point is reached.
            if t >= Self.approach * log(rest / landing) { return (toward(d, pose, left: 0), .arrived(d)) }
            return (toward(d, pose, left: rest * exp(-t / Self.approach) - landing), self)
        case .halting(let d, let from, let remembered, let elapsed):
            let end = min(Self.halt, elapsed + dt), run = from * (end - elapsed - (end * end - elapsed * elapsed) / (2 * Self.halt))
            let next: Pose
            if let d {
                let left = d.left(from: pose)
                next = left > 0 ? toward(d, pose, left: max(0, left - run)) : pose
            } else {
                moved.offset += pose.forward * run // signed: a backwards halt keeps backing up while it slows
                let edge = Scale.roamEdge, out = (moved.position * moved.position).sum().squareRoot()
                if out > edge { moved.position *= edge / out }
                next = moved
            }
            if end < Self.halt { return (next, .halting(d, from: from, remembered: remembered, elapsed: end)) }
            return (next, d.map { .stopped($0, remembered: remembered) } ?? .idle)
        case .traveling, .stopped, .arrived:
            return (pose, self)
        }
    }

    /// Seconds until the trip changes by itself: it arrives, or Stop here comes to a halt. nil while nothing is due.
    public func untilChange(from pose: Pose) -> Double? {
        switch self {
        case .traveling(let d, let speed) where speed > 0:
            let landing = d.standoff * Self.landing, knee = max(speed * Self.approach, landing), rest = d.left(from: pose) + landing
            return max(0, (rest - knee) / speed) + Self.approach * log(min(rest, knee) / landing)
        case .halting(_, _, _, let elapsed): return Self.halt - elapsed
        default: return nil
        }
    }

    /// The eye moved along the straight line to the destination, to `left` short of the standoff.
    private func toward(_ d: Destination, _ pose: Pose, left: Double) -> Pose {
        let gap = d.gap(from: pose)
        guard gap > 0 else { return pose }
        return Pose(origin: d.goal, offset: -pose.off(to: d.goal) * ((d.standoff + left) / gap),
                    yaw: pose.yaw, pitch: pose.pitch, roll: pose.roll)
    }
}

extension Pose {
    /// The same eye turned so `point` is dead ahead.
    public func facing(_ point: SIMD3<Double>) -> Pose {
        let off = off(to: point), flat = (off.x * off.x + off.z * off.z).squareRoot()
        return Pose(origin: origin, offset: offset, yaw: atan2(off.x, off.z), pitch: atan2(off.y, flat), roll: roll)
    }
}
