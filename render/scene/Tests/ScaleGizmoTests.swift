// Port of :render:scene ScaleGizmoTest.kt of the Android version.

import CoreModel
import Foundation
import Testing
@testable import RenderScene

@Suite struct ScaleGizmoTests {
    private let cube = Box3(min: Vec3(x: 165.0, y: 165.0, z: 0.0), max: Vec3(x: 185.0, y: 185.0, z: 20.0))
    private let gizmo: ScaleGizmo

    init() {
        gizmo = ScaleGizmo(cube, pixel: 0.5)
    }

    @Test func grabbersSitOnTheBottomSidesTheTopAndTheBottomCorners() {
        assertVec(Vec3(x: 185.0, y: 175.0, z: 0.0), gizmo.grabberCenter(1))
        assertVec(Vec3(x: 175.0, y: 165.0, z: 0.0), gizmo.grabberCenter(2))
        assertVec(Vec3(x: 175.0, y: 175.0, z: 20.0), gizmo.grabberCenter(5))
        assertVec(Vec3(x: 185.0, y: 185.0, z: 0.0), gizmo.grabberCenter(8))
        // The bottom centre is never drawn.
        #expect(gizmo.frame(dragged: nil, pixelScale: 1).grabbers.count == 9)
    }

    @Test func draggingTheXGrabberTwiceAsFarFromTheBottomCentreDoublesTheRatio() {
        let start = gizmo.grabberCenter(1)
        let bottom = gizmo.grabberCenter(4)
        // A ray from above hitting the plate plane 10 mm further along X.
        let ray = Line3(a: Vec3(x: 195.0, y: 175.0, z: 100.0), b: Vec3(x: 195.0, y: 175.0, z: -100.0))

        #expect(abs(2.0 - ScaleGizmo.ratio(1, start, bottom, ray)) <= 1e-9)
    }

    @Test func objectCoordinatesScaleACopyAlongItsOwnAxes() {
        // A copy turned a quarter about Z: its own X points along the world's Y.
        let turned = Transform3(columns: [0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 100.0, 100.0, 10.0, 1.0])

        let scaled = ObjectTransforms.scaledInObject(turned, Vector3(x: 2.0, y: 1.0, z: 1.0), Vector3(x: 100.0, y: 100.0, z: 10.0))

        // Its own X is twice as long, along the world's Y; its centre stays.
        let expected = [0.0, 2.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 100.0, 100.0, 10.0, 1.0]
        for (index, value) in expected.enumerated() { #expect(abs(value - scaled.columns[index]) <= 1e-9) }
    }

    @Test func theWindowScalesAboutTheBoxCentreRelativeToTheUnscaledSize() {
        let placement = Transform3(columns: Affine3().translated(Vec3(x: 175.0, y: 175.0, z: 10.0)).elements())

        let scaled = ObjectTransforms.scaled(
            placement: placement,
            factors: Vector3(x: 1.5, y: 1.5, z: 1.5),
            unscaledSize: Vector3(x: 20.0, y: 20.0, z: 20.0),
            size: Vector3(x: 20.0, y: 20.0, z: 20.0),
            center: Vector3(x: 175.0, y: 175.0, z: 10.0)
        )

        #expect(abs(1.5 - scaled.columns[0]) <= 1e-9)
        #expect(abs(175.0 - scaled.columns[12]) <= 1e-9)
        #expect(abs(10.0 - scaled.columns[14]) <= 1e-9)
    }

    @Test func aVolumeScaledAlongTheWorldsXInAQuarterTurnedCopyGrowsAlongTheObjectsYAboutItsOrigin() {
        // The copy turned a quarter about Z: the world's X is the object's -Y.
        let turned = Transform3(columns: [0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 100.0, 120.0, 10.0, 1.0])
        let volume = Transform3(columns: Affine3().translated(Vec3(x: 5.0, y: 0.0, z: 0.0)).elements())

        let scaled = ObjectTransforms.volumeScaled(volume, turned, Vector3(x: 2.0, y: 1.0, z: 1.0), CoordinateSystem.world)

        // Math.round() rounds half up, as rounded() does these positive values.
        #expect([scaled.columns[0], scaled.columns[5], scaled.columns[10]].map { ($0 * 1e9).rounded() / 1e9 } == [1.0, 2.0, 1.0])
        #expect(abs(5.0 - scaled.columns[12]) <= 1e-9)
        #expect(abs(0.0 - scaled.columns[13]) <= 1e-9)
        // Along its own axes, its own scale grows; shown back as Transformation::get_scaling_factor().
        let own = ObjectTransforms.volumeScaled(volume, turned, Vector3(x: 2.0, y: 3.0, z: 4.0), CoordinateSystem.local)
        let factors = AssemblyTransforms.scalingFactor(
            Transform3(columns: (Affine3(turned.columns).withTranslation(Vec3.zero) * Affine3(own.columns)).elements())
        )
        #expect(abs(2.0 - factors.x) <= 1e-9)
        #expect(abs(3.0 - factors.y) <= 1e-9)
        #expect(abs(4.0 - factors.z) <= 1e-9)
    }

    @Test func aMirroredVolumeKeepsItsScalingFactorsPositive() {
        let mirrored = Transform3(columns: Affine3.assemble(Vec3.zero, Vec3(x: 0.0, y: 0.0, z: 0.3), Vec3(x: -2.0, y: 3.0, z: 4.0)).elements())

        let factors = AssemblyTransforms.scalingFactor(mirrored)

        #expect(abs(2.0 - factors.x) <= 1e-9)
        #expect(abs(3.0 - factors.y) <= 1e-9)
        #expect(abs(4.0 - factors.z) <= 1e-9)
    }

    private func assertVec(_ expected: Vec3, _ actual: Vec3, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.x - actual.x) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.y - actual.y) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.z - actual.z) <= 1e-9, sourceLocation: sourceLocation)
    }
}
