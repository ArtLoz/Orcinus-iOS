// Port of :render:scene MoveGizmoTest.kt of the Android version.

import CoreModel
import Foundation
import Testing
@testable import RenderScene

@Suite struct MoveGizmoTests {
    // The 20 mm cube on the K2 Plus plate, one desktop pixel = 0.5 mm.
    private let cube = Box3(min: Vec3(x: 165.0, y: 165.0, z: 0.0), max: Vec3(x: 185.0, y: 185.0, z: 20.0))
    private let gizmo: MoveGizmo

    init() {
        gizmo = MoveGizmo(cube, pixel: 0.5)
    }

    @Test func grabbersStandTwentyPixelsBeyondTheBoxOnEachAxis() {
        assertVec(Vec3(x: 185.0 + 10.0, y: 175.0, z: 10.0), gizmo.grabberCenter(0))
        assertVec(Vec3(x: 175.0, y: 185.0 + 10.0, z: 10.0), gizmo.grabberCenter(1))
        assertVec(Vec3(x: 175.0, y: 175.0, z: 20.0 + 10.0), gizmo.grabberCenter(2))
    }

    @Test func conesPointAlongTheirAxes() {
        // Extension 0.75 * 16 px, the cone twice as long: 12 mm at half a millimetre per pixel.
        assertVec(gizmo.grabberCenter(0) + Vec3(x: 12.0, y: 0.0, z: 0.0), gizmo.grabberTip(0))
        assertVec(gizmo.grabberCenter(1) + Vec3(x: 0.0, y: 12.0, z: 0.0), gizmo.grabberTip(1))
        assertVec(gizmo.grabberCenter(2) + Vec3(x: 0.0, y: 0.0, z: 12.0), gizmo.grabberTip(2))
    }

    @Test func assembleRotatesAboutZThenYThenX() {
        // Geometry::assemble_transform(): Rz * Ry * Rx; a quarter turn about Y then Z sends X up... to Y.
        let transform = Affine3.assemble(Vec3(x: 1.0, y: 2.0, z: 3.0), Vec3(x: 0.0, y: 0.5 * Double.pi, z: 0.5 * Double.pi), Vec3(x: 2.0, y: 2.0, z: 2.0))

        assertVec(Vec3(x: 1.0, y: 2.0, z: 1.0), transform.transformPoint(Vec3.unitX))
        assertVec(Vec3(x: -1.0, y: 2.0, z: 3.0), transform.transformPoint(Vec3.unitY))
    }

    @Test func objectCoordinatesTurnTheBoxAndTheArrowsWithTheCopy() {
        // The cube turned a quarter about Z: its X axis is the world's Y.
        let placement = Affine3.assemble(Vec3(x: 175.0, y: 175.0, z: 10.0), Vec3(x: 0.0, y: 0.0, z: 0.5 * Double.pi), Vec3(x: 1.0, y: 1.0, z: 1.0))
        let rotation = Affine3(AssemblyTransforms.rotation(Transform3(columns: placement.elements())).columns)
        let local = Box3(min: Vec3(x: -10.0, y: -10.0, z: -10.0), max: Vec3(x: 10.0, y: 10.0, z: 10.0)).transformed(rotation.inverse() * placement)
        let turned = MoveGizmo(local, pixel: 0.5, frame: rotation, crossMark: placement)

        assertVec(Vec3(x: 175.0, y: 175.0, z: 10.0), turned.center)
        // GLGizmoMove3D's X arrow stands beyond the box along the copy's X, the world's Y.
        assertVec(Vec3(x: 175.0, y: 175.0 + 10.0 + 10.0, z: 10.0), turned.grabberCenter(0))
        assertVec(turned.grabberCenter(0) + Vec3(x: 0.0, y: 12.0, z: 0.0), turned.grabberTip(0))
        // render_cross_mark(): three more lines from the copy's origin.
        #expect(turned.frame(dragged: nil, pixelScale: 1).lines.count == 6)
    }

    @Test func draggingFollowsTheAxisNotTheFinger() {
        let start = gizmo.grabberCenter(0)
        // A ray from above passing 30 mm further along X and 40 mm off the axis in Y.
        let ray = Line3(a: Vec3(x: start.x + 30.0, y: start.y + 40.0, z: 500.0), b: Vec3(x: start.x + 30.0, y: start.y + 40.0, z: -500.0))

        #expect(abs(30.0 - MoveGizmo.projection(start, gizmo.center, ray)) <= 1e-9)
    }

    @Test func theLinesAreDashedTwelvePixelsOnFourOff() {
        let frame = gizmo.frame(dragged: nil, pixelScale: 2)
        let xLine = frame.lines[0]

        // 20 px from the box centre to its side and 20 px beyond: 20 mm, dashes of 6 mm with 2 mm gaps.
        #expect(xLine.segments.count / 6 == 3)
        #expect(abs(181.0 - xLine.segments[3]) <= 1e-4)
        #expect(xLine.width == 3)
        #expect(frame.grabbers[0].color == GizmoColors.axes[0])
        #expect(gizmo.frame(dragged: 2, pixelScale: 2).grabbers[2].color == GizmoColors.axesHover[2])
    }

    @Test func theGrabberConeIsOrcaSlicersCone() {
        // its_make_cone(1, 1, PI / 18): the angle summed in steps of PI / 18 stays below 2 PI
        // after 36 steps, so the loop makes 37 rim vertices and 74 triangles, as in OrcaSlicer.
        #expect(GrabberMeshes.cone.cornerCount == 74 * 3)
        #expect(abs(1.0 - GrabberMeshes.cone.bounds.max.z) <= 1e-9)
    }

    private func assertVec(_ expected: Vec3, _ actual: Vec3, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.x - actual.x) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.y - actual.y) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.z - actual.z) <= 1e-9, sourceLocation: sourceLocation)
    }
}
