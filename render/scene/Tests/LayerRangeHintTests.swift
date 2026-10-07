// Port of :render:scene LayerRangeHintTest.kt of the Android version.

import CoreModel
import Testing
@testable import RenderScene

@Suite struct LayerRangeHintTests {
    @Test func theRangesPlanesRun10MmAroundTheCopiesTheFocusedOneSolidAndTheFarOneFirst() {
        let box = Box3(min: Vec3(x: 10.0, y: 20.0, z: 0.0), max: Vec3(x: 30.0, y: 40.0, z: 20.0))
        let hint = LayerRangeHint(bottom: 2.0, top: 5.0, field: .minZ, indexes: [0])
        let fromAbove = layerRangePlanes(hint, box, lookingDownward: true)
        // The bottom plane first, from x 0 to 40 and y 10 to 50, solid green.
        #expect([0, 10, 2, 40, 10, 2, 40, 50, 2] == Array(fromAbove[0].triangles.prefix(9)))
        #expect(1 == fromAbove[0].color.alpha)
        #expect(Float(174) / Float(255) == fromAbove[0].color.green)
        #expect(5 == fromAbove[1].triangles[2])
        #expect(0.5 == fromAbove[1].color.alpha)
        // From below the top plane comes first; with no field focused both are see-through.
        var unfocused = hint
        unfocused.field = .layerHeight
        let fromBelow = layerRangePlanes(unfocused, box, lookingDownward: false)
        #expect([5, 2] == fromBelow.map { $0.triangles[2] })
        #expect([0.5, 0.5] == fromBelow.map { $0.color.alpha })
    }
}
