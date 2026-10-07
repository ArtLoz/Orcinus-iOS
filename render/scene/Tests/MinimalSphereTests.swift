// Port of :render:scene MinimalSphereTest.kt of the Android version.

import Foundation
import Testing
@testable import RenderScene

@Suite struct MinimalSphereTests {
    @Test func theCornersOfACubeLieOnItsSphere() throws {
        let corners = [0.0, 20.0].flatMap { x in [0.0, 20.0].flatMap { y in [0.0, 20.0].map { z in Vec3(x: x + 100.0, y: y, z: z) } } }

        let (center, radius) = try #require(MinimalSphere.of(corners))

        assertEquals(110.0, center.x, 1e-9)
        assertEquals(10.0, center.y, 1e-9)
        assertEquals(10.0, center.z, 1e-9)
        assertEquals(10.0 * sqrt(3.0), radius, 1e-9)
    }

    @Test func twoCubesApartAreHeldByTheSphereOfTheirFarCorners() throws {
        let cube = [0.0, 20.0].flatMap { x in [0.0, 20.0].flatMap { y in [0.0, 20.0].map { z in Vec3(x: x, y: y, z: z) } } }
        let points = cube + cube.map { $0 + Vec3(x: 60.0, y: 0.0, z: 0.0) }

        let (center, radius) = try #require(MinimalSphere.of(points))

        // The diagonal from (0, 0, 0) to (80, 20, 20) is its diameter.
        assertEquals(40.0, center.x, 1e-9)
        assertEquals(10.0, center.y, 1e-9)
        assertEquals(0.5 * sqrt(80.0 * 80.0 + 20.0 * 20.0 + 20.0 * 20.0), radius, 1e-9)
    }

    @Test func aCloudOfPointsLiesInsideItsSphereWithSomeOnItsSurface() throws {
        let random = KotlinRandom(7)
        let points = (0..<2000).map { _ in
            // Arguments are evaluated in order, as Kotlin's are.
            let x = random.nextDouble(-50.0, 50.0)
            let y = random.nextDouble(-30.0, 30.0)
            let z = random.nextDouble(0.0, 40.0)
            return Vec3(x: x, y: y, z: z)
        }

        let (center, radius) = try #require(MinimalSphere.of(points))

        let distances = points.map { ($0 - center).norm() }
        #expect(distances.allSatisfy { $0 <= radius + 1e-6 })
        // At least two points touch the surface of the smallest sphere.
        #expect(distances.count { $0 > radius - 1e-6 } >= 2)
    }

    /// kotlin.test's assertEquals(expected, actual, absoluteTolerance).
    private func assertEquals(_ expected: Double, _ actual: Double, _ tolerance: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected - actual) <= tolerance, "expected \(expected), actual \(actual)", sourceLocation: sourceLocation)
    }
}
