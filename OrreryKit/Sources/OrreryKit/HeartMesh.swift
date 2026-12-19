import Foundation

// The floating save heart as a soft, inflated solid (#29), replacing the flat-shaded slab. The shape is the heart
// outline lifted toward the viewer by a smooth function of each point's distance to the edge, so it is thickest in
// the middle and curves into a thin rim with no side wall, and the notch and the point stay clear in silhouette.
// The mesh and the shading live here, with no UI types, so they can be tested; OtherSuns/Heart.swift turns the mesh
// with the sway and draws it.

/// An inflated heart: front and back surfaces meeting at the outline, one unit wide and centred, with a smooth
/// normal at every vertex. `indices` are triangles, three vertex numbers each, wound so the normals face out.
public struct HeartMesh: Sendable {
    public let positions: [SIMD3<Double>]
    public let normals: [SIMD3<Double>]
    public let indices: [Int]

    /// Built once and shared: the one heart on screen reuses it every frame.
    public static let shared = HeartMesh()

    /// The classic heart curve, clockwise from the notch, one unit wide and centred.
    public static let outline: [SIMD2<Double>] = (0..<128).map { i in
        let t = Double(i) / 128 * 2 * .pi
        // Split with explicit types: the one-expression form times out the Linux
        // Swift type-checker (pow overloads), though Darwin accepts it.
        let s = sin(t)
        let x: Double = 16 * s * s * s
        let y: Double = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t) + 2.5
        return SIMD2(x, y) / 32
    }

    /// Half the heart's depth, reached in the middle: a puffy 0.36 deep against its one unit of width.
    public static let thickness = 0.18
    /// How far from the edge the lift takes to reach that full thickness. The deepest point of the heart is about
    /// 0.25 from its edge, so only a small plateau in the middle is at full height.
    public static let liftDistance = 0.24

    /// The lift at `distance` inside the edge: a half-ellipse, zero at the rim and flattening into the plateau, so
    /// the surface meets the rim curving over like a pillow rather than ending in a wall.
    public static func height(distance: Double) -> Double {
        guard distance > 0 else { return 0 }
        let u = min(distance / liftDistance, 1)
        return thickness * (2 * u - u * u).squareRoot()
    }

    /// How steeply the lift rises at `distance` inside the edge, capped where the half-ellipse turns vertical at
    /// the rim. With the inward direction this gives the surface normal.
    static func slope(distance: Double) -> Double {
        guard distance > 0 else { return 4 }
        let u = distance / liftDistance
        guard u < 1 else { return 0 }
        return min(4, thickness * (1 - u) / (liftDistance * (2 * u - u * u).squareRoot()))
    }

    /// The signed distance to the outline, positive inside, and the direction it grows in: away from the nearest
    /// edge, into the heart. On the edge itself that is the outline's inward normal.
    static func signedDistance(to point: SIMD2<Double>) -> (distance: Double, inward: SIMD2<Double>) {
        var nearest = SIMD2<Double>.zero, segment = SIMD2<Double>.zero, best = Double.greatestFiniteMagnitude
        for i in outline.indices {
            let a = outline[i], b = outline[(i + 1) % outline.count], edge = b - a
            let t = min(1, max(0, ((point - a) * edge).sum() / (edge * edge).sum()))
            let q = a + edge * t, d = ((point - q) * (point - q)).sum().squareRoot()
            if d < best { best = d; nearest = q; segment = edge }
        }
        var inside = false
        for i in outline.indices {
            let a = outline[i], b = outline[(i + 1) % outline.count]
            if (a.y > point.y) != (b.y > point.y),
               point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
        }
        let inward: SIMD2<Double>
        if best < 1e-9 {
            // The outline runs clockwise, so its inward normal is the segment turned a quarter turn clockwise.
            inward = SIMD2(segment.y, -segment.x) / (segment * segment).sum().squareRoot()
        } else if inside {
            inward = (point - nearest) / best
        } else {
            inward = (nearest - point) / best
        }
        return (inside ? best : -best, inward)
    }

    /// A grid a thirtieth of the heart's width apart, clipped to the outline: each cell keeps the part of it inside
    /// the heart, with vertices where the outline crosses its edges, so the rim follows the outline and the
    /// triangles are under a point across at the heart's 44-point size. The back is the front mirrored.
    init() {
        let step = 1.0 / 30
        // Signed distances at the grid corners, x from -16 to 16 steps and y from -14 to 14, covering the outline.
        let distances = (-16...16).map { i in
            (-14...14).map { j in Self.signedDistance(to: SIMD2(Double(i), Double(j)) * step).distance }
        }
        var positions: [SIMD3<Double>] = [], normals: [SIMD3<Double>] = [], indices: [Int] = []
        var vertexByKey: [Int: Int] = [:]
        func vertex(key: Int, at point: SIMD2<Double>) -> Int {
            if let existing = vertexByKey[key] { return existing }
            let (distance, inward) = Self.signedDistance(to: point), rise = Self.slope(distance: distance)
            let normal = SIMD3(-rise * inward.x, -rise * inward.y, 1)
            vertexByKey[key] = positions.count
            positions.append(SIMD3(point.x, point.y, Self.height(distance: distance)))
            normals.append(normal / (normal * normal).sum().squareRoot())
            return positions.count - 1
        }
        func cornerKey(_ i: Int, _ j: Int) -> Int { (i + 16) * 32 + (j + 14) }
        for i in -16..<16 {
            for j in -14..<14 {
                let corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                var polygon: [Int] = []
                for k in corners.indices {
                    let a = corners[k], b = corners[(k + 1) % corners.count]
                    let da = distances[a.0 + 16][a.1 + 14], db = distances[b.0 + 16][b.1 + 14]
                    if da >= 0 {
                        polygon.append(vertex(key: cornerKey(a.0, a.1),
                                              at: SIMD2(Double(a.0), Double(a.1)) * step))
                    }
                    if (da >= 0) != (db >= 0) {
                        let t = da / (da - db)
                        let at = SIMD2(Double(a.0) + Double(b.0 - a.0) * t,
                                       Double(a.1) + Double(b.1 - a.1) * t) * step
                        let key = 100_000 + min(cornerKey(a.0, a.1), cornerKey(b.0, b.1)) * 2048
                            + max(cornerKey(a.0, a.1), cornerKey(b.0, b.1))
                        polygon.append(vertex(key: key, at: at))
                    }
                }
                polygon = polygon.enumerated().filter { $0.offset == 0 || $0.element != polygon[$0.offset - 1] }
                    .map(\.element)
                if polygon.count > 1, polygon.first == polygon.last { polygon.removeLast() }
                guard polygon.count >= 3 else { continue }
                for k in 1..<(polygon.count - 1) {
                    indices += [polygon[0], polygon[k], polygon[k + 1]]
                }
            }
        }
        let front = positions.count, frontIndices = indices
        positions += positions.map { SIMD3($0.x, $0.y, -$0.z) }
        normals += normals.map { SIMD3($0.x, $0.y, -$0.z) }
        for k in stride(from: 0, to: frontIndices.count, by: 3) {
            indices += [frontIndices[k] + front, frontIndices[k + 2] + front, frontIndices[k + 1] + front]
        }
        self.positions = positions
        self.normals = normals
        self.indices = indices
    }
}

/// One lit colour of the heart, in sRGB components.
public struct HeartShade: Sendable {
    public let red: Double, green: Double, blue: Double, alpha: Double
}

/// The heart's colour where its surface, turned with the sway, has this `normal` in view space (the viewer on +z).
/// Saved, it is Midnight Neon pink varied only by the light: a wrapped diffuse so the shading rolls softly into
/// the lower edge instead of ending at a terminator, and a broad specular highlight near the upper lobe. Empty, it
/// is the same shape in dim translucent lavender, brighter where the surface turns away at the rim, so it reads as
/// glassy and not filled in against the stars.
public func heartShade(normal: SIMD3<Double>, filled: Bool) -> HeartShade {
    let towardLight = SIMD3(-0.45, 0.6, 0.66)
    let light = towardLight / (towardLight * towardLight).sum().squareRoot()
    let bisector = light + SIMD3(0, 0, 1)
    let half = bisector / (bisector * bisector).sum().squareRoot()
    let diffuse = pow(min(1, max(0, ((normal * light).sum() + 0.4) / 1.4)), 1.3)
    let specular = pow(max(0, (normal * half).sum()), 20) * 0.5
    let rim = pow(1 - max(0, normal.z), 3)
    if filled {
        let k = 0.36 + 0.7 * diffuse
        return HeartShade(red: min(1, k + specular), green: min(1, 0x2E / 255 * k + specular),
                          blue: min(1, 0x93 / 255 * k + specular), alpha: 1)
    }
    let k = 0.5 + 0.5 * diffuse
    return HeartShade(red: min(1, 0xA7 / 255 * k + specular * 0.8 + rim * 0.18),
                      green: min(1, 0x9D / 255 * k + specular * 0.8 + rim * 0.18),
                      blue: min(1, 0xCC / 255 * k + specular * 0.8 + rim * 0.18),
                      alpha: min(0.88, 0.32 + 0.4 * rim + 0.5 * specular))
}
