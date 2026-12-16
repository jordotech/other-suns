import Foundation
import Testing
@testable import OrreryKit

// #29: the floating save heart is a soft, puffy, glossy 3D heart instead of a flat-shaded slab. The shape is the
// heart outline lifted by a smooth function of the distance to its edge, and the shading is a wrapped diffuse with a
// soft specular highlight, so both can be tested here without the UI.

// The outline is the classic heart curve, one unit wide and centred, with the notch and the point on the axis.

@Test func theHeartOutlineIsOneUnitWideWithItsNotchAndPointOnTheAxis() {
    let outline = HeartMesh.outline
    #expect(abs(outline.map(\.x).max()! - 0.5) < 1e-9)
    #expect(abs(outline.map(\.x).min()! + 0.5) < 1e-9)
    #expect(abs(outline[0].x) < 1e-9 && abs(outline[0].y - 0.234375) < 1e-9) // the notch
    #expect(abs(outline.map(\.y).min()! + 0.453125) < 1e-9) // the point
    for point in outline { // symmetric about the vertical axis
        #expect(outline.contains { abs($0.x + point.x) < 1e-9 && abs($0.y - point.y) < 1e-9 })
    }
}

// The lift: nothing at the rim, the full half-thickness once far enough from the edge, and a half-ellipse between,
// so the surface curves smoothly into a thin rim with no side wall.

@Test func theLiftIsZeroAtTheRimAndFullestInTheMiddle() {
    #expect(HeartMesh.height(distance: 0) == 0)
    #expect(HeartMesh.height(distance: -0.1) == 0)
    #expect(abs(HeartMesh.height(distance: HeartMesh.liftDistance) - HeartMesh.thickness) < 1e-12)
    #expect(abs(HeartMesh.height(distance: 1) - HeartMesh.thickness) < 1e-12) // a plateau, never taller
    // Halfway in, a half-ellipse is at sqrt(3)/2 of its height.
    #expect(abs(HeartMesh.height(distance: HeartMesh.liftDistance / 2)
                - HeartMesh.thickness * sqrt(3) / 2) < 1e-12)
    let heights = stride(from: 0.0, through: HeartMesh.liftDistance, by: 0.01).map(HeartMesh.height(distance:))
    #expect(zip(heights, heights.dropFirst()).allSatisfy { $0.0 <= $0.1 })
}

// The signed distance that drives the lift: positive inside, negative in the notch's gap and outside, and its
// inward direction points away from the nearest edge.

@Test func theSignedDistanceKnowsInsideFromTheNotchGap() {
    #expect(HeartMesh.signedDistance(to: SIMD2(0, 0)).distance > 0.2) // deep inside, below the notch
    #expect(HeartMesh.signedDistance(to: SIMD2(0, 0.35)).distance < 0) // the gap between the lobes
    #expect(HeartMesh.signedDistance(to: SIMD2(-0.6, 0)).distance < 0) // outside, to the left
    #expect(HeartMesh.signedDistance(to: SIMD2(0.25, 0.3)).distance > 0) // inside the right lobe
    let left = HeartMesh.signedDistance(to: SIMD2(-0.6, 0))
    #expect(left.inward.x > 0) // inward from the left edge points right, into the heart
}

// The mesh itself: a closed, symmetric, inflated solid. Front and back meet at a rim of zero height, the middle
// reaches the full thickness both ways, and every normal is a unit vector.

@Test func theMeshIsAClosedSymmetricInflatedHeart() {
    let mesh = HeartMesh.shared
    #expect(mesh.positions.count == mesh.normals.count)
    #expect(mesh.indices.count % 3 == 0)
    #expect(mesh.indices.allSatisfy { mesh.positions.indices.contains($0) })
    #expect(abs(mesh.positions.map(\.z).max()! - HeartMesh.thickness) < 1e-9)
    #expect(abs(mesh.positions.map(\.z).min()! + HeartMesh.thickness) < 1e-9)
    #expect(mesh.positions.contains { $0.z == 0 }) // the rim, where front and back meet
    for normal in mesh.normals {
        #expect(abs((normal * normal).sum().squareRoot() - 1) < 1e-9)
    }
    func key(_ p: SIMD3<Double>) -> [Int] {
        [p.x, p.y, p.z].map { Int(($0 * 1_000_000).rounded()) }
    }
    let keys = Set(mesh.positions.map(key))
    for p in mesh.positions { // every vertex has its mirror across the vertical axis
        #expect(keys.contains(key(SIMD3(-p.x, p.y, p.z))))
    }
}

// The shading: Midnight Neon pink varied only by the light when saved, with a soft highlight where the surface
// turns toward the light and the viewer, and darker toward the lower edge. Empty is the same shape in dim,
// translucent lavender, brightest at the rim.

@Test func theSavedHeartIsPinkWithASoftHighlightAndADarkerLowerEdge() {
    let facing = heartShade(normal: SIMD3(0, 0, 1), filled: true)
    #expect(facing.alpha == 1)
    #expect(facing.red > facing.blue && facing.blue > facing.green) // the pink hue, lit
    #expect(abs(facing.red - 0.926) < 0.01 && abs(facing.green - 0.231) < 0.01)
    let lowerEdge = heartShade(normal: SIMD3(0, -1, 0), filled: true)
    #expect(lowerEdge.red < facing.red / 2) // turned away from the light, much darker
    // The highlight sits where the normal bisects the light and the view, up and to the left.
    let light = SIMD3(-0.45, 0.6, 0.66), half = light + SIMD3(0, 0, 1)
    let highlight = heartShade(normal: half / (half * half).sum().squareRoot(), filled: true)
    #expect(highlight.green > facing.green + 0.2) // pale pink, not a hard white dot: red stays capped at 1
    #expect(highlight.red <= 1)
}

@Test func theEmptyHeartIsDimAndTranslucentWithABrighterRim() {
    let centre = heartShade(normal: SIMD3(0, 0, 1), filled: false)
    let rim = heartShade(normal: SIMD3(1, 0, 0), filled: false)
    #expect(centre.alpha < 0.5) // glassy: the stars show through
    #expect(rim.alpha > centre.alpha) // a faint rim light where the surface turns away
    #expect(centre.red < heartShade(normal: SIMD3(0, 0, 1), filled: true).red) // dimmer than the saved heart
}
