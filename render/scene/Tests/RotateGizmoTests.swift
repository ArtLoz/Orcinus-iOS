// Port of :render:scene RotateGizmoTest.kt of the Android version.

import Foundation
import Testing
@testable import RenderScene

@Suite struct RotateGizmoTests {
    // The 20 mm cube at the plate centre: its sphere through the corners.
    private let center = Vec3(x: 175.0, y: 175.0, z: 10.0)
    private let gizmo: RotateGizmo

    init() {
        gizmo = RotateGizmo(center, 10.0 * sqrt(3.0), pixel: 0.5)
    }

    @Test func ringsLieAcrossTheirAxesAroundTheSphere() {
        #expect(abs(5.0 + 10.0 * sqrt(3.0) - gizmo.radius) <= 1e-9)
        for axis in 0..<3 {
            let ring = gizmo.ringMatrix(axis)
            assertVec(center, ring.transformPoint(Vec3.zero))
            // The ring's normal, its local Z, is the world axis.
            let normal = ring.transformVector(Vec3.unitZ)
            #expect(abs(1.0 - abs(normal.dot([Vec3.unitX, Vec3.unitY, Vec3.unitZ][axis]))) <= 1e-9)
        }
    }

    @Test func theAngleIsMeasuredInTheRingPlaneAndSnapsAtTheScale() {
        // A ray straight down through the Z ring at 30 degrees, between the snap regions.
        let distance = 0.8 * gizmo.radius
        let point = center + Vec3(x: cos(Double.pi / 6) * distance, y: sin(Double.pi / 6) * distance, z: 0.0)
        #expect(abs(Double.pi / 6 - gizmo.dragAngle(2, Line3(a: point + Vec3(x: 0.0, y: 0.0, z: 100.0), b: point - Vec3(x: 0.0, y: 0.0, z: 100.0)))) <= 1e-9)

        // At the rim the angle snaps to the 5 degree scale; near the centre to 45 degrees.
        let rim = center + Vec3(x: cos(0.3) * gizmo.radius * 1.05, y: sin(0.3) * gizmo.radius * 1.05, z: 0.0)
        #expect(abs(Double.pi / 36 * 3 - gizmo.dragAngle(2, Line3(a: rim + Vec3(x: 0.0, y: 0.0, z: 100.0), b: rim - Vec3(x: 0.0, y: 0.0, z: 100.0)))) <= 1e-9)
        let inner = center + Vec3(x: cos(0.9) * gizmo.radius * 0.5, y: sin(0.9) * gizmo.radius * 0.5, z: 0.0)
        #expect(abs(Double.pi / 4 - gizmo.dragAngle(2, Line3(a: inner + Vec3(x: 0.0, y: 0.0, z: 100.0), b: inner - Vec3(x: 0.0, y: 0.0, z: 100.0)))) <= 1e-9)
    }

    @Test func aTextRingLiesInTheTextsOwnPlane() throws {
        // A text standing on the cube's front face: its own Z is the world's -Y.
        let standing = Affine3.assemble(Vec3.zero, Vec3(x: 0.5 * Double.pi, y: 0.0, z: 0.0), Vec3(x: 1.0, y: 1.0, z: 1.0))
        let ring = RotateGizmo(center, 5.0, pixel: 0.5, orientation: standing)
        assertVec(Vec3(x: 0.0, y: -1.0, z: 0.0), ring.ringMatrix(RotateGizmo.z).transformVector(Vec3.unitZ))

        // A ray along the world's Y through the point up the text (its own Y, the world's Z) is at PI / 2.
        let up = center + Vec3(x: 0.0, y: 0.0, z: 0.8 * ring.radius)
        #expect(abs(0.5 * Double.pi - ring.dragAngle(RotateGizmo.z, Line3(a: up - Vec3(x: 0.0, y: 100.0, z: 0.0), b: up + Vec3(x: 0.0, y: 100.0, z: 0.0)))) <= 1e-9)

        let idle = ring.textFrame(dragging: false, angle: 0.5 * Double.pi, pixelScale: 1)
        let dragging = ring.textFrame(dragging: true, angle: 0.5 * Double.pi, pixelScale: 1)
        // The grabber's cube and cones, in the tools' grey at rest and the hover colour held.
        #expect(idle.grabbers.count == 3)
        #expect(try #require(idle.grabbers.first).color == GizmoColors.textRotate)
        #expect(try #require(dragging.grabbers.first).color == GizmoColors.grabberHover)
        #expect(dragging.lines.count > idle.lines.count)
    }

    @Test func anObjectTurnsAboutTheSphereCentre() {
        let start = Affine3().translated(Vec3(x: 175.0, y: 175.0, z: 10.0))

        let turned = RotateGizmo.rotated(start, axis: 0, angle: 0.5 * Double.pi, pivot: Vec3(x: 175.0, y: 175.0, z: 0.0))

        // The cube's centre, 10 mm above the pivot, swings towards -Y.
        assertVec(Vec3(x: 175.0, y: 165.0, z: 0.0), turned.translation())
        assertVec(Vec3(x: 0.0, y: 0.0, z: 1.0), turned.transformVector(Vec3.unitY))
    }

    @Test func theDraggedRingShowsItsScaleAndArc() {
        let idle = gizmo.frame(dragged: nil, angle: 0.0, pixelScale: 1)
        let dragging = gizmo.frame(dragged: 1, angle: 0.5, pixelScale: 1)

        #expect(idle.grabbers.count == 9)
        #expect(dragging.grabbers.count == 3)
        // Circle, scale with snap radii and reference, arc, grabber connection.
        #expect(dragging.lines.count == 4)
        #expect(dragging.grabbers[0].color == GizmoColors.axesHover[1])
        #expect(dragging.grabbers[0].shape == GrabberShape.cube)
    }

    private func assertVec(_ expected: Vec3, _ actual: Vec3, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.x - actual.x) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.y - actual.y) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.z - actual.z) <= 1e-9, sourceLocation: sourceLocation)
    }
}
