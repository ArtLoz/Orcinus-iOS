// Port of :render:scene OrcaCameraTest.kt of the Android version.

import CoreModel
import Foundation
import Testing
@testable import RenderScene

@Suite struct OrcaCameraTests {
    private let plate = Box3(min: Vec3(x: 0.0, y: 0.0, z: 0.0), max: Vec3(x: 350.0, y: 350.0, z: 0.0))

    @Test func defaultOrientationLooksAtTheTargetFromFrontLeftAbove() {
        let camera = OrcaCamera()

        // Camera::set_default_orientation(): zenit 45 degrees, azimuth 45 degrees.
        let half = sqrt(0.5)
        assertVec(Vec3(x: -0.5, y: -0.5, z: half) * 1000.0, camera.position())
        assertVec(Vec3(x: 0.5, y: 0.5, z: -half), camera.dirForward())
        assertEquals(45.0, camera.zenit, 1e-9)
    }

    @Test func plateViewFramesThePlateFromTheFront() {
        let camera = OrcaCamera()
        camera.setViewport(1000, 2000)

        camera.selectPlateView()
        camera.zoomToBox(plate, 1.25)

        assertVec(Vec3(x: 175.0, y: 175.0, z: 0.0), camera.target)
        assertVec(Vec3(x: 1.0, y: 0.0, z: 0.0), camera.dirRight())
        #expect(camera.dirForward().y > 0.0 && camera.dirForward().z < 0.0)
        assertEquals(45.0, camera.zenit, 1e-6)
        // The plate's 350 mm width with the margin fills the narrower side.
        assertEquals(1000.0 / (350.0 * 1.25), camera.zoom, 1e-9)
    }

    @Test func aPointWithoutAPlaceOnTheScreenProjectsToNothing() {
        let camera = OrcaCamera()
        camera.setViewport(1000, 2000)
        camera.selectPlateView()
        camera.zoomToBox(plate, 1.25)
        camera.applyProjection(plate)

        #expect(camera.project(Vec3(x: 175.0, y: 175.0, z: 0.0)) != nil)
        // A measurement with NaN coordinates, whose label crashed the layout (Crashlytics 18322af3).
        #expect(camera.project(Vec3(x: Double.nan, y: 175.0, z: 0.0)) == nil)
    }

    @Test func aFullTurnAroundTheTargetReturnsToTheSameView() {
        let camera = OrcaCamera()
        camera.selectPlateView()
        let before = camera.viewMatrix.elements()

        for _ in 0..<8 { camera.rotateOnSphereWithTarget(Double.pi / 4, 0.0, true, camera.target) }

        for (index, value) in camera.viewMatrix.elements().enumerated() { assertEquals(before[index], value, 1e-9) }
    }

    @Test func zenitStopsAtTheTop() {
        let camera = OrcaCamera()
        camera.selectPlateView()

        // Math.toRadians(80.0)
        camera.rotateOnSphereWithTarget(0.0, 80.0 * (Double.pi / 180), true, camera.target)

        assertEquals(90.0, camera.zenit, 1e-9)
        assertVec(Vec3(x: 0.0, y: 0.0, z: -1.0), camera.dirForward())
    }

    @Test func movingTheTargetKeepsTheOrientation() {
        let camera = OrcaCamera()
        camera.selectPlateView()
        let forward = camera.dirForward()

        camera.setTarget(Vec3(x: 10.0, y: 20.0, z: 0.0))

        assertVec(Vec3(x: 10.0, y: 20.0, z: 0.0), camera.target)
        assertVec(forward, camera.dirForward())
        // select_view("plate") places the camera with 0.707, so the distance is not exactly 1000.
        assertEquals(camera.distance, (camera.position() - camera.target).norm(), 1e-9)
    }

    @Test func theProjectionKeepsTheNearPlaneAwayFromTheCamera() {
        let camera = OrcaCamera()
        camera.setViewport(1000, 1000)
        camera.selectPlateView()
        camera.zoomToBox(plate, 1.25)

        camera.applyProjection(plate)

        #expect(camera.nearZ >= 100.0)
        #expect(camera.farZ > camera.nearZ)
        // A point at the target projects to the centre of the viewport.
        let eye = camera.viewMatrix.transformPoint(camera.target)
        let clipX = camera.projectionMatrix[0] * eye.x + camera.projectionMatrix[8] * eye.z
        assertEquals(0.0, clipX, 1e-6)
    }

    @Test func theFreeCameraRollsAboutItsTargetAndRecoveringLevelsItAgain() {
        let camera = OrcaCamera()
        camera.selectPlateView()
        let target = camera.target
        let distance = (camera.position() - target).norm()

        // A turn about the view's forward axis tilts the right vector off the plate.
        camera.rotateLocalAroundTarget(Vec3(x: 0.3, y: 0.2, z: 0.0))
        camera.rotateLocalAroundTarget(Vec3(x: 0.0, y: 0.0, z: 0.0))
        assertVec(target, camera.target)
        assertEquals(distance, (camera.position() - camera.target).norm(), 1e-9)
        #expect(abs(camera.dirRight().z) > 1e-3)

        // Camera::recover_from_free_camera(): same eye and target, right vector level again.
        let eye = camera.position()
        camera.recoverFromFreeCamera()
        assertEquals(0.0, camera.dirRight().z, 1e-9)
        assertVec(eye, camera.position())
        assertVec(target, camera.target)
    }

    @Test func theViewsLookAtTheTargetFromTheirSide() {
        let camera = OrcaCamera()
        camera.selectPlateView()
        let target = camera.target
        let distance = (camera.position() - target).norm()
        func check(_ view: CameraView, _ forward: Vec3, _ up: Vec3, sourceLocation: SourceLocation = #_sourceLocation) {
            camera.selectView(view)
            assertVec(forward, camera.dirForward(), sourceLocation: sourceLocation)
            assertVec(up, camera.dirUp(), sourceLocation: sourceLocation)
            assertVec(target, camera.target, sourceLocation: sourceLocation)
            assertEquals(distance, (camera.position() - target).norm(), 1e-9, sourceLocation: sourceLocation)
        }
        // Camera::select_view(): top looks down with Y up, bottom looks up with -Y up.
        check(.top, Vec3(x: 0.0, y: 0.0, z: -1.0), Vec3(x: 0.0, y: 1.0, z: 0.0))
        check(.bottom, Vec3(x: 0.0, y: 0.0, z: 1.0), Vec3(x: 0.0, y: -1.0, z: 0.0))
        check(.front, Vec3(x: 0.0, y: 1.0, z: 0.0), Vec3(x: 0.0, y: 0.0, z: 1.0))
        check(.rear, Vec3(x: 0.0, y: -1.0, z: 0.0), Vec3(x: 0.0, y: 0.0, z: 1.0))
        check(.left, Vec3(x: 1.0, y: 0.0, z: 0.0), Vec3(x: 0.0, y: 0.0, z: 1.0))
        check(.right, Vec3(x: -1.0, y: 0.0, z: 0.0), Vec3(x: 0.0, y: 0.0, z: 1.0))
    }

    @Test func zoomStaysWithinTheSceneLimits() {
        let camera = OrcaCamera()
        camera.setViewport(1000, 1000)
        camera.selectPlateView()
        camera.sceneBox = plate

        camera.setZoom(1e-6)
        #expect(camera.zoom > 0.0)
        assertEquals(camera.minZoom(), camera.zoom, 1e-12)

        camera.setZoom(1e6)
        #expect(OrcaCamera.maxZoom == camera.zoom)
    }

    @Test func quaternionsRoundTripThroughRotationMatrices() {
        let rotation = (Quaternion.angleAxis(0.7, Vec3.unitZ) * Quaternion.angleAxis(-0.3, Vec3.unitX)).normalized()

        let restored = Quaternion.fromRotationRows(rotation.toRotationRows())

        let sign = restored.w * rotation.w < 0 ? -1.0 : 1.0
        assertEquals(rotation.w, restored.w * sign, 1e-12)
        assertEquals(rotation.x, restored.x * sign, 1e-12)
        assertEquals(rotation.y, restored.y * sign, 1e-12)
        assertEquals(rotation.z, restored.z * sign, 1e-12)
    }

    private func assertVec(_ expected: Vec3, _ actual: Vec3, _ tolerance: Double = 1e-6, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.x - actual.x) <= tolerance, "x of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.y - actual.y) <= tolerance, "y of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.z - actual.z) <= tolerance, "z of \(actual)", sourceLocation: sourceLocation)
    }

    /// kotlin.test's assertEquals(expected, actual, absoluteTolerance).
    private func assertEquals(_ expected: Double, _ actual: Double, _ tolerance: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected - actual) <= tolerance, "expected \(expected), actual \(actual)", sourceLocation: sourceLocation)
    }
}
