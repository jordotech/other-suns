import Foundation

// The one galaxy with a shape. tools/build-andromeda.py places dots where telescopes saw its light and lays them flat
// in its own disc; here the disc is stood up in the sky. See docs/andromeda.md for what is real and what is not.

public struct Andromeda: Sendable {
    public enum Kind: UInt8, Sendable, CaseIterable { case old, young, bulge }

    /// Each dot's place at true scale, in the file's order, which is shuffled so that any prefix is a fair sample.
    public let points: [(place: SIMD3<Double>, kind: Kind)]
    public let center: SIMD3<Double>
    /// How far the disc reaches from its center, in galaxy units: 24 kiloparsecs.
    public static let radius = 24_000 / Scale.parsecs
    /// Where a flight or a trip to it stops, so the whole disc is on screen.
    public static let standoff = 2 * radius

    private static let record = 7

    /// nil when the file is cut off or holds a kind this build does not know.
    public init?(_ data: Data, center: SIMD3<Double>) {
        guard data.count % Self.record == 0 else { return nil }
        let bytes = [UInt8](data)
        let sight = center / (center * center).sum().squareRoot()
        let dec = asin(sight.y), ra = atan2(sight.z, sight.x)
        let east = SIMD3(-sin(ra), 0, cos(ra)), north = SIMD3(-sin(dec) * cos(ra), cos(dec), -sin(dec) * sin(ra))
        // The long axis lies 38 degrees east of north, and the disc is tipped 77 degrees from face on.
        let angle = 38 * Double.pi / 180, tip = 77 * Double.pi / 180
        let along = east * sin(angle) + north * cos(angle), across = east * cos(angle) - north * sin(angle)
        let inPlane = across * cos(tip) + sight * sin(tip), out = across * sin(tip) - sight * cos(tip)
        var points: [(place: SIMD3<Double>, kind: Kind)] = []
        points.reserveCapacity(bytes.count / Self.record)
        for start in stride(from: 0, to: bytes.count, by: Self.record) {
            // Thousandths of a kiloparsec are parsecs.
            let at = { (i: Int) in Double(Int16(bitPattern: UInt16(bytes[start + i]) | UInt16(bytes[start + i + 1]) << 8)) / Scale.parsecs }
            guard let kind = Kind(rawValue: bytes[start + 6]) else { return nil }
            points.append((center + along * at(0) + inPlane * at(2) + out * at(4), kind))
        }
        self.points = points
        self.center = center
    }

    /// A few hundred dots while it is a smudge, rising with the area it covers on screen.
    public static func dotCount(screenRadius: Double, total: Int) -> Int {
        Int(max(300, min(Double(total), 1.5 * screenRadius * screenRadius)))
    }
}
