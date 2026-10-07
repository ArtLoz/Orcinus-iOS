// Port of :render:scene PrintVolumeTest.kt of the Android version, which tests
// PrintVolume of PlateRenderer.kt.

import Testing
@testable import RenderScene

@Suite struct PrintVolumeTests {
    @Test func theShadowMaskIsThePlatesRectangleItsCircleAsAFanOf64TrianglesOrNone() throws {
        let rectangle = PrintVolume(type: 0, xyData: [-0.0001, -0.0001, 350.0001, 350.0001], zData: [0, 300])
        #expect(2 * 9 == rectangle.maskTriangles()?.count)
        #expect(abs(350 - (try #require(rectangle.maskTriangles()))[3]) <= 0.001)

        // _render_cast_shadows_on_plate(): the centre and two points of the rim per triangle.
        let circle = PrintVolume(type: 1, xyData: [0, 0, 100.0001, 0], zData: [0, 200])
        let fan = try #require(circle.maskTriangles())
        #expect(64 * 9 == fan.count)
        #expect(abs(100 - fan[3]) <= 0.001)
        #expect(abs(0 - fan[4]) <= 0.001)

        #expect(PrintVolume(type: 3, xyData: [0, 0, 0, 0], zData: [0, 0]).maskTriangles() == nil)
    }
}
