// Port of :render:scene SinkingContoursTest.kt of the Android version.

import Foundation
import Testing
@testable import RenderScene

@Suite struct SinkingContoursTests {
    private let cube = GrabberMeshes.cube

    private func band(_ center: Vec3) -> [Float] {
        sinkingContourBand(cube.vertices, cube.cornerCount, Affine3.assemble(center, Vec3.zero, Vec3(x: 10.0, y: 10.0, z: 10.0)))
    }

    @Test func aSinkingCubeIsOutlinedByAMitredBandHalfAMillimetreWide() {
        let band = band(Vec3(x: 20.0, y: 30.0, z: 0.0))

        // The 10 mm square, 0.25 mm out and in: 10.5² - 9.5², every triangle facing up just above the plate.
        var area = 0.0
        for triangle in 0..<band.count / 9 {
            let at = triangle * 9
            let doubled = (band[at + 3] - band[at]) * (band[at + 7] - band[at + 1]) - (band[at + 4] - band[at + 1]) * (band[at + 6] - band[at])
            #expect(doubled > 0)
            area += Double(doubled) / 2.0
        }
        #expect(abs(20.0 - area) <= 1e-3, "area \(area)")
        #expect((0..<band.count / 3).allSatisfy { band[$0 * 3 + 2] == 0.015 })
        let xs = (0..<band.count / 3).map { band[$0 * 3] }
        #expect(abs(14.75 - xs.min()!) <= 1e-4, "min \(xs.min()!)")
        #expect(abs(25.25 - xs.max()!) <= 1e-4, "max \(xs.max()!)")
    }

    @Test func aCubeOnThePlateOrBelowItHasNoContour() {
        #expect(band(Vec3(x: 0.0, y: 0.0, z: 5.0)).count == 0)
        // Within SINKING_Z_THRESHOLD of the plate it is not sinking.
        #expect(band(Vec3(x: 0.0, y: 0.0, z: 4.9995)).count == 0)
        #expect(band(Vec3(x: 0.0, y: 0.0, z: -6.0)).count == 0)
    }
}
