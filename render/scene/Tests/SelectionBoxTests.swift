// Port of :render:scene SelectionBoxTest.kt of the Android version.

import CoreModel
import Foundation
import Testing
@testable import RenderScene

@Suite struct SelectionBoxTests {
    private let extents = MeshExtents()

    @Test func aTurnedCopyIsBoxedAlongTheWorldOrAlongItsOwnAxes() throws {
        let turned = Affine3.assemble(Vec3(x: 100.0, y: 50.0, z: 10.0), Vec3(x: 0.0, y: 0.0, z: Double.pi / 4.0), Vec3(x: 1.0, y: 1.0, z: 1.0))
        let cube = volume(try cubePositions(-10, 10), turned)

        // World coordinates: the box of its points, reaching its corners.
        let (world, worldTransform) = SelectionBoxes.inReference([cube], nil, extents)
        assertEquals(100.0 - 10.0 * sqrt(2.0), world.min.x, 1e-9)
        assertEquals(100.0 + 10.0 * sqrt(2.0), world.max.x, 1e-9)
        assertEquals(0.0, worldTransform.translation().norm(), 1e-12)

        // Object coordinates: along its own turned axes, its own size.
        let (own, ownTransform) = SelectionBoxes.inReference([cube], turned, extents)
        assertEquals(20.0, own.size().x, 1e-9)
        assertEquals(20.0, own.size().y, 1e-9)
        assertEquals(Vec3(x: 100.0, y: 50.0, z: 10.0).x, ownTransform.transformPoint(own.center()).x, 1e-9)
        assertEquals(Vec3(x: 100.0, y: 50.0, z: 10.0).y, ownTransform.transformPoint(own.center()).y, 1e-9)
    }

    @Test func aVolumeAloneInItsOwnCoordinatesIsBoxedAboutItsOrigin() throws {
        // A text aligned to the right: its points lie on one side of its origin.
        let placement = Affine3().translated(Vec3(x: 100.0, y: 0.0, z: 0.0))
        let text = volume(try cubePositions(0, 20), placement)

        let (box, _) = SelectionBoxes.inReference([text], placement, extents, centre: placement.translation())

        assertEquals(80.0, box.min.x, 1e-9)
        assertEquals(120.0, box.max.x, 1e-9)
        assertEquals(-20.0, box.min.z, 1e-9)
    }

    @Test func aMovedVolumeIsBoxedWhereItStandsNow() throws {
        let cube = try cubePositions(-10, 10)
        let first = extents.of(cube, Affine3().translated(Vec3(x: 10.0, y: 0.0, z: 0.0)))
        let moved = extents.of(cube, Affine3().translated(Vec3(x: 30.0, y: 5.0, z: 0.0)))

        assertEquals(0.0, first.min.x, 1e-9)
        assertEquals(20.0, moved.min.x, 1e-9)
        assertEquals(-5.0, moved.min.y, 1e-9)
    }

    private func volume(_ mesh: MeshData, _ world: Affine3) -> SceneObject {
        SceneObject(
            index: 0,
            key: "volume.mesh",
            mesh: mesh,
            world: world,
            color: ColorRgba(red: 1, green: 1, blue: 1),
            sphereCenter: Vec3.zero,
            sphereRadius: 1.0
        )
    }

    /// A cube from [from] to [to] on every axis.
    private func cubePositions(_ from: Float, _ to: Float) throws -> MeshData {
        try MeshFiles.fromIndexed(
            [
                from, from, from, to, from, from, to, to, from, from, to, from,
                from, from, to, to, from, to, to, to, to, from, to, to,
            ],
            [
                0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7,
                0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5,
                2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7,
            ]
        )
    }

    /// kotlin.test's assertEquals(expected, actual, absoluteTolerance).
    private func assertEquals(_ expected: Double, _ actual: Double, _ tolerance: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected - actual) <= tolerance, "expected \(expected), actual \(actual)", sourceLocation: sourceLocation)
    }
}
