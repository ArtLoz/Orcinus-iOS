// Port of :render:scene SceneSelectionTest.kt of the Android version.

import CoreModel
import Foundation
import Testing
@testable import RenderScene

@Suite struct SceneSelectionTests {
    private let plate = Box3(min: Vec3(x: 0.0, y: 0.0, z: 0.0), max: Vec3(x: 350.0, y: 350.0, z: 0.0))

    @Test func theRayUnderTheViewportCentrePassesThroughTheTarget() throws {
        let camera = OrcaCamera()
        camera.setViewport(1000, 2000)
        camera.selectPlateView()
        camera.zoomToBox(plate, 1.25)
        camera.applyProjection(plate)

        let ray = try #require(camera.mouseRay(500.0, 1000.0))

        // The target lies on the ray, which runs along the view direction.
        let direction = (ray.b - ray.a).normalized()
        let toTarget = camera.target - ray.a
        assertEquals(0.0, (toTarget - direction * toTarget.dot(direction)).norm(), 1e-6)
        assertEquals(1.0, direction.dot(camera.dirForward()), 1e-9)
        // A point to the right on the screen is to the right on the plate.
        let right = try #require(camera.mouseRay(900.0, 1000.0)).intersectPlane(0.0)
        assertEquals(400.0 / camera.zoom, (right - camera.target).dot(camera.dirRight()), 1e-6)
    }

    @Test func aTouchHitsTheTopOfAMovedCube() throws {
        let cube = try cubeAt(Vec3(x: 100.0, y: 120.0, z: 10.0))

        let hit = try #require(cube.raycast(Line3(a: Vec3(x: 105.0, y: 115.0, z: 100.0), b: Vec3(x: 105.0, y: 115.0, z: -100.0))))

        assertEquals(105.0, hit.x, 1e-9)
        assertEquals(115.0, hit.y, 1e-9)
        assertEquals(20.0, hit.z, 1e-9)
        #expect(cube.raycast(Line3(a: Vec3(x: 175.0, y: 175.0, z: 100.0), b: Vec3(x: 175.0, y: 175.0, z: -100.0))) == nil)
    }

    @Test func aPaintingTouchPassesByWhatTheSectionClipsAndWhatSinks() throws {
        let cube = try cubeAt(Vec3(x: 100.0, y: 120.0, z: 10.0))
        let upperHalf = { (point: Vec3) in point.z > 10.0 }
        let fromAbove = Line3(a: Vec3(x: 105.0, y: 115.0, z: 100.0), b: Vec3(x: 105.0, y: 115.0, z: -100.0))

        // The top is clipped: the bottom is left, met from inside the cube.
        #expect(cube.unproject(fromAbove, sinkingLimit: true, clipped: upperHalf) == nil)
        assertEquals(20.0, try #require(cube.unproject(fromAbove, sinkingLimit: true) { _ in false }).z, 1e-9)
        // Along X under the plane both sides are there, and the near one is met.
        let alongX = Line3(a: Vec3(x: 200.0, y: 115.0, z: 5.0), b: Vec3(x: 0.0, y: 115.0, z: 5.0))
        assertEquals(110.0, try #require(cube.unproject(alongX, sinkingLimit: true, clipped: upperHalf)).x, 1e-9)

        // A cube sunk half into the plate: from below, its bottom is passed by but in the assembly view.
        let sunk = try cubeAt(Vec3(x: 100.0, y: 120.0, z: 0.0))
        let fromBelow = Line3(a: Vec3(x: 105.0, y: 115.0, z: -100.0), b: Vec3(x: 105.0, y: 115.0, z: 100.0))
        #expect(sunk.unproject(fromBelow, sinkingLimit: true) { _ in false } == nil)
        assertEquals(-10.0, try #require(sunk.unproject(fromBelow, sinkingLimit: false) { _ in false }).z, 1e-9)
    }

    @Test func theLowestPointFollowsThePlacement() throws {
        assertEquals(0.0, try cubeAt(Vec3(x: 100.0, y: 120.0, z: 10.0)).minZ(), 1e-9)
        assertEquals(15.0, try cubeAt(Vec3(x: 0.0, y: 0.0, z: 25.0)).minZ(), 1e-9)
    }

    @Test func aSelectedVolumeIsBrightenedInHsl() {
        // GLVolume::brighten_color(): lightness 0.5 becomes 0.75 at the same hue.
        assertColor(ColorRgba(red: 1, green: 0.5, blue: 0.5), VolumeColors.render(ColorRgba(red: 1, green: 0, blue: 0), selected: true))
        assertColor(ColorRgba(red: 0.75, green: 0.75, blue: 0.75), VolumeColors.render(ColorRgba(red: 0.5, green: 0.5, blue: 0.5), selected: true))
        // Black is lifted to dark grey first, selected or not.
        assertColor(ColorRgba(red: 0.2, green: 0.2, blue: 0.2), VolumeColors.render(ColorRgba(red: 0, green: 0, blue: 0), selected: false))
        assertColor(ColorRgba(red: 0.45, green: 0.45, blue: 0.45), VolumeColors.render(ColorRgba(red: 0, green: 0, blue: 0), selected: true))
    }

    private func assertColor(_ expected: ColorRgba, _ actual: ColorRgba, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.red - actual.red) <= 1e-5, "red of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.green - actual.green) <= 1e-5, "green of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.blue - actual.blue) <= 1e-5, "blue of \(actual)", sourceLocation: sourceLocation)
        #expect(abs(expected.alpha - actual.alpha) <= 1e-5, "alpha of \(actual)", sourceLocation: sourceLocation)
    }

    /// The 20 mm calibration cube in object coordinates, centred on the origin, placed at [offset].
    private func cubeAt(_ offset: Vec3) throws -> SceneObject {
        let vertices: [Float] = [
            -10, -10, -10, 10, -10, -10, 10, 10, -10, -10, 10, -10,
            -10, -10, 10, 10, -10, 10, 10, 10, 10, -10, 10, 10,
        ]
        let indices: [Int32] = [
            0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7,
            0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5,
            2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7,
        ]
        var file = Data()
        file.append(contentsOf: Array("OMSH".utf8))
        func putInt(_ value: Int32) { withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) } }
        func putFloat(_ value: Float) { withUnsafeBytes(of: value.bitPattern.littleEndian) { file.append(contentsOf: $0) } }
        putInt(1)
        putInt(Int32(vertices.count / 3))
        putInt(Int32(indices.count / 3))
        vertices.forEach(putFloat)
        indices.forEach(putInt)
        return SceneObject(
            index: 0,
            key: "cube.mesh",
            mesh: try MeshFiles.read(file),
            world: Affine3().translated(offset),
            color: ColorRgba(red: 1, green: 0, blue: 0),
            sphereCenter: Vec3.zero,
            sphereRadius: 10.0 * sqrt(3.0)
        )
    }

    /// kotlin.test's assertEquals(expected, actual, absoluteTolerance).
    private func assertEquals(_ expected: Double, _ actual: Double, _ tolerance: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected - actual) <= tolerance, "expected \(expected), actual \(actual)", sourceLocation: sourceLocation)
    }
}
