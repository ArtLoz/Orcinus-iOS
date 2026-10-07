// Port of :render:scene ViewNavigatorTest.kt of the Android version.

import CoreModel
import Testing
@testable import RenderScene

@Suite struct ViewNavigatorTests {
    private let size: Float = 128

    @Test func aTapOnTheTopFaceTurnsTheCameraToTheTopView() throws { try assertTapTurnsTo(box: 10, view: .top) }

    @Test func aTapOnTheFrontFaceTurnsTheCameraToTheFrontView() throws { try assertTapTurnsTo(box: 22, view: .front) }

    @Test func theNavigatorsViewMapsBackToTheCamerasRotation() {
        let camera = OrcaCamera()
        let rows = camera.viewRotationRows()

        let back = ViewNavigator.rotationOf(ViewNavigator.viewOf(rows))

        for index in rows.indices { assertVec(rows[index], back[index], 1e-6) }
    }

    /// GLCanvas3D::_render_3d_navigator() for a tap on the middle of [box]'s face, from the default view.
    private func assertTapTurnsTo(box: Int, view: CameraView, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let camera = OrcaCamera()
        let navigator = ViewNavigator()
        let start = ViewNavigator.viewOf(camera.viewRotationRows())
        let panel = try #require(navigator.draw(start, size, box).panels.first { $0.pressed }, sourceLocation: sourceLocation)
        // List<Float>.average(), in double precision.
        let x = Float(panel.corners.map { Double($0.x) }.reduce(0.0, +) / Double(panel.corners.count))
        let y = Float(panel.corners.map { Double($0.y) }.reduce(0.0, +) / Double(panel.corners.count))

        _ = navigator.press(start, x, y, size)
        #expect(box == navigator.release(), sourceLocation: sourceLocation)
        while navigator.turning {
            guard let next = navigator.step(ViewNavigator.viewOf(camera.viewRotationRows()), 8) else { break }
            camera.setRotation(ViewNavigator.rotationOf(next))
        }

        let expected = OrcaCamera()
        expected.selectView(view)
        assertVec(expected.dirForward(), camera.dirForward(), 1e-3, sourceLocation: sourceLocation)
        assertVec(expected.dirUp(), camera.dirUp(), 1e-3, sourceLocation: sourceLocation)
        assertVec(expected.target, camera.target, sourceLocation: sourceLocation)
    }

    private func assertVec(_ expected: Vec3, _ actual: Vec3, _ tolerance: Double = 1e-6, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.x - actual.x) <= tolerance, "x of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.y - actual.y) <= tolerance, "y of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.z - actual.z) <= tolerance, "z of \(actual)", sourceLocation: sourceLocation)
    }
}
