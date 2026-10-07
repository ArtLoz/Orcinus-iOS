// Port of :render:scene TextSurfaceDragTest.kt of the Android version.

import Foundation
import Testing
@testable import RenderScene

@Suite struct TextSurfaceDragTests {
    @Test func theShortestRotationTurnsOneVectorIntoTheOther() {
        assertClose(Vec3.unitX, quaternionFromTwoVectors(Vec3.unitZ, Vec3.unitX).rotate(Vec3.unitZ))
        // Opposite vectors turn half round about an axis across them.
        assertClose(-Vec3.unitZ, quaternionFromTwoVectors(Vec3.unitZ, -Vec3.unitZ).rotate(Vec3.unitZ))
    }

    @Test func aTextDraggedOntoASideFacesOutOfItWithItsUpUpwards() {
        let volume = volumeTransformation(Affine3(), Vec3.unitX, Vec3(x: 10.0, y: 0.0, z: 5.0), nil, Affine3(), nil, upLimit)
        assertClose(Vec3(x: 10.0, y: 0.0, z: 5.0), volume.translation())
        assertClose(Vec3.unitX, Vec3(x: volume[0, 2], y: volume[1, 2], z: volume[2, 2]))
        // suggest_up() of a side: the up is the world's Z.
        assertClose(Vec3.unitZ, Vec3(x: volume[0, 1], y: volume[1, 1], z: volume[2, 1]))
        #expect(calcUp(volume, upLimit) == nil)
    }

    @Test func theAngleTheDragKeepsIsTheAngleCalcUpMeasures() throws {
        let volume = volumeTransformation(Affine3(), Vec3.unitX, Vec3(x: 10.0, y: 0.0, z: 5.0), nil, Affine3(), 0.5, upLimit)
        let angle = try #require(calcUp(volume, upLimit))
        #expect(abs(0.5 - angle) <= 1e-9)
    }

    @Test func theCopysTransformationIsTakenOut() {
        let instance = Affine3.assemble(Vec3(x: 100.0, y: 50.0, z: 0.0), Vec3.zero, Vec3(x: 1.0, y: 1.0, z: 1.0))
        let volume = volumeTransformation(instance, Vec3.unitX, Vec3(x: 110.0, y: 50.0, z: 5.0), nil, instance.inverse(), nil, upLimit)
        assertClose(Vec3(x: 10.0, y: 0.0, z: 5.0), volume.translation())
    }

    private func assertClose(_ expected: Vec3, _ actual: Vec3, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(expected.x - actual.x) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.y - actual.y) <= 1e-9, sourceLocation: sourceLocation)
        #expect(abs(expected.z - actual.z) <= 1e-9, sourceLocation: sourceLocation)
    }
}
