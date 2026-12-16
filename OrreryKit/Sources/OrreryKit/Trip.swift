import Foundation

// Navigate, from #12: pinching walks, and the speed lever is the train. The lever moves the free roam eye the way it
// faces, or with a destination chosen from the saved locations, straight there whichever way it looks.

/// The speed lever: a notch at the bottom for stopped, then logarithmic from 1 AU to 20 light years a second, so every
/// part of its length speeds up by the same ratio across the six powers of ten between them.
public enum Lever {
    /// Galaxy units a second just above the notch, and at the top.
    public static let slowest = Scale.au
    public static let fastest = 20 * Scale.lightYear
    /// Positions below this, from 0 at the bottom, are the notch.
    public static let notch = 0.08

    /// Galaxy units a second at a position from 0 to 1; 0 in the notch.
    public static func speed(at position: Double) -> Double {
        if position < notch { return 0 }
        if position >= 1 { return fastest }
        return slowest * pow(fastest / slowest, (position - notch) / (1 - notch))
    }

    /// Where the lever sits for a speed; 0, in the notch, for stopped.
    public static func position(of speed: Double) -> Double {
        speed > 0 ? notch + (1 - notch) * log(speed / slowest) / log(fastest / slowest) : 0
    }
}

/// A speed in words, as the ruler writes lengths: "3 light years per second", or "Stopped".
public func speedText(_ speed: Double) -> String {
    guard speed > 0 else { return "Stopped" }
    let length = lengthText(parsecs: speed * Scale.parsecs)
    return (length == "1 light years" ? "1 light year" : length) + " per second"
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
        guard let goal = galaxy.place(of: saved.star, .real), let star = galaxy.star(saved.star) else { return nil }
        self.saved = saved
        self.goal = goal
        if case .star(_, _, _, let dist) = saved.view, saved.scale == .real { standoff = dist }
        else { standoff = Scale.real.arrival(at: star) ?? 100 * Scale.au }
    }

    /// How far the eye has still to go.
    public func left(from pose: Pose) -> Double { max(0, gap(from: pose) - standoff) }

    func gap(from pose: Pose) -> Double { ((goal - pose.position) * (goal - pose.position)).sum().squareRoot() }
}

/// The lever and the trip it drives. Pure: `advance` says where the eye is any time later, in one step or many alike.
public enum Trip: Equatable, Sendable {
    /// No destination: the lever moves the eye the way it faces. At speed 0 the eye floats still.
    case cruising(speed: Double)
    /// Straight for the destination at the lever's speed, whichever way the eye looks. At speed 0 it waits in the notch.
    case traveling(Destination, speed: Double)
    /// Stop here: slowing from `from` to a halt over `halt` seconds, with the lever's speed remembered for Resume.
    case halting(Destination, from: Double, remembered: Double, elapsed: Double)
    /// Off the train, still, until Resume.
    case stopped(Destination, remembered: Double)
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

    /// What the lever reads. Stop here puts it in the notch.
    public var speed: Double {
        switch self {
        case .cruising(let speed), .traveling(_, let speed): speed
        case .halting, .stopped, .arrived: 0
        }
    }

    public var destination: Destination? {
        switch self {
        case .cruising: nil
        case .traveling(let d, _), .halting(let d, _, _, _), .stopped(let d, _), .arrived(let d): d
        }
    }

    /// The lever moved. Off the notch after getting off the train, it cancels the trip.
    public func lever(_ speed: Double) -> Trip {
        switch self {
        case .cruising: .cruising(speed: speed)
        case .traveling(let d, _): .traveling(d, speed: speed)
        case .halting, .stopped: speed > 0 ? .cruising(speed: speed) : self
        case .arrived: .cruising(speed: speed)
        }
    }

    /// A destination chosen, or cleared with nil. The lever stays where it is.
    public func heading(to destination: Destination?) -> Trip {
        destination.map { .traveling($0, speed: speed) } ?? .cruising(speed: speed)
    }

    /// Stop here, from wherever the eye is: it slows from the speed it is going, which the approach may have lowered.
    public func stopHere(at pose: Pose) -> Trip {
        guard case .traveling(let d, let speed) = self, speed > 0 else { return self }
        return .halting(d, from: min(speed, (d.left(from: pose) + d.standoff * Self.landing) / Self.approach), remembered: speed, elapsed: 0)
    }

    /// Resume trip: back to the remembered speed.
    public var resumed: Trip {
        switch self {
        case .halting(let d, _, let speed, _), .stopped(let d, let speed): .traveling(d, speed: speed)
        default: self
        }
    }

    /// The eye `dt` seconds on, and the trip then. The look never changes; only the eye's position does.
    public func advance(_ pose: Pose, by dt: Double) -> (pose: Pose, trip: Trip) {
        var moved = pose
        switch self {
        case .cruising(let speed):
            moved.position += pose.forward * speed * dt
            // Within the locked view's zoom range of the Sun, as the walk is.
            let edge = Scale.real.zoomRange.upperBound, out = (moved.position * moved.position).sum().squareRoot()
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
            let left = d.left(from: pose), next = left > 0 ? toward(d, pose, left: max(0, left - run)) : pose
            return (next, end >= Self.halt ? .stopped(d, remembered: remembered) : .halting(d, from: from, remembered: remembered, elapsed: end))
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
        var moved = pose
        moved.position = d.goal + (pose.position - d.goal) * ((d.standoff + left) / gap)
        return moved
    }
}

extension Pose {
    /// The same eye turned so `point` is dead ahead.
    public func facing(_ point: SIMD3<Double>) -> Pose {
        let off = point - position, flat = (off.x * off.x + off.z * off.z).squareRoot()
        return Pose(position: position, yaw: atan2(off.x, off.z), pitch: atan2(off.y, flat))
    }
}
