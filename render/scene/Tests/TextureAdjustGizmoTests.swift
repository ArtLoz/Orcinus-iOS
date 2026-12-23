// Port of :render:scene TextureAdjustGizmoTest.kt of the Android version.

import CoreModel
import Foundation
import Testing
@testable import RenderScene

@Suite struct TextureAdjustGizmoTests {
    // The top of a 20 mm cube centred on its own origin, lifted as adjust_plane_point() lifts it; an
    // upward face's box axes are +x and -y, the copy standing at (100, 100, 10).
    private let view = TextureAdjustView(
        world: Transform3(columns: [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 100.0, 100.0, 10.0, 1.0]),
        plane: Vector3(x: 0.0, y: 0.0, z: 10.5),
        u: Vector3(x: 1.0, y: 0.0, z: 0.0),
        v: Vector3(x: 0.0, y: -1.0, z: 0.0),
        normal: Vector3(x: 0.0, y: 0.0, z: 1.0),
        handleHalf: 2.4,
        tileSize: 10.0,
        rotation: 30.0,
        offsetU: 0.1,
        offsetV: -0.2,
        aspect: 2.0
    )

    /// A ray straight down onto the copy's local point (x, y).
    private func down(_ x: Double, _ y: Double) -> Line3 {
        Line3(a: Vec3(x: 100.0 + x, y: 100.0 + y, z: 100.0), b: Vec3(x: 100.0 + x, y: 100.0 + y, z: -100.0))
    }

    private func drag(_ handle: TextureAdjustHandle, _ planar: (first: Double, second: Double)) -> TextureAdjustDrag {
        TextureAdjustDrag(
            handle: handle,
            startOffsetU: view.offsetU,
            startOffsetV: view.offsetV,
            startPlanar: planar,
            touch: TextureAdjustTouch(offsetU: view.offsetU, offsetV: view.offsetV, tileSize: view.tileSize, rotation: view.rotation, finished: false)
        )
    }

    @Test func theHandleFollowsTheFingerOneToOne() throws {
        let start = down(1.0, 2.0)
        let planar = try #require(TextureAdjustGizmo.planarAt(view, start))
        let drag = drag(.pan, planar)
        let before = TextureAdjustGizmo.handleCenter(view)
        let (u, v) = TextureAdjustGizmo.offsetFor(view, drag, try #require(TextureAdjustGizmo.planarAt(view, down(4.0, -1.5))))
        let after = TextureAdjustGizmo.handleCenter(view, u, v)
        // adjust_handle_center() inverts on_mouse_adjust_texture()'s offset: the handle moves with the finger.
        assertClose(3.0, after.x - before.x)
        assertClose(-3.5, after.y - before.y)
        assertClose(0.0, after.z - before.z)
    }

    @Test func anArrowKeepsTheDragToItsAxis() throws {
        let planar = try #require(TextureAdjustGizmo.planarAt(view, down(0.0, 0.0)))
        let drag = drag(.axisU, planar)
        let (u, v) = TextureAdjustGizmo.offsetFor(view, drag, try #require(TextureAdjustGizmo.planarAt(view, down(2.0, 5.0))))
        let moved = TextureAdjustGizmo.handleCenter(view, u, v) - TextureAdjustGizmo.handleCenter(view)
        assertClose(2.0, moved.x)
        assertClose(0.0, moved.y)
    }

    @Test func withNoOffsetTheHandleSitsOnTheAnchor() {
        let centre = TextureAdjustGizmo.handleCenter(view, 0.0, 0.0)
        assertClose(0.0, centre.x)
        assertClose(0.0, centre.y)
        assertClose(10.5, centre.z)
    }

    @Test func aPinchScalesTheTileAndATwistTurnsItWithinTheSlidersRanges() {
        let touch = TextureAdjustTouch(offsetU: 0.0, offsetV: 0.0, tileSize: 10.0, rotation: 30.0, finished: false)
        let pinched = TextureAdjustGizmo.pinched(touch, 2.0, 40.0 * Double.pi / 180.0)
        assertClose(20.0, pinched.tileSize)
        assertClose(350.0, pinched.rotation)
        #expect(TextureAdjustGizmo.pinched(touch, 100.0, 0.0).tileSize == 200.0)
        #expect(TextureAdjustGizmo.pinched(touch, 0.001, 0.0).tileSize == 0.2)
    }

    private func assertClose(_ expected: Double, _ actual: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected - actual) < 1e-9, "expected \(expected), was \(actual)", sourceLocation: sourceLocation)
    }
}
