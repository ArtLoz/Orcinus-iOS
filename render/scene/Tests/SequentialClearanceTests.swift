// Port of :render:scene SequentialClearanceTest.kt of the Android version.

import CoreModel
import Testing
@testable import RenderScene

@Suite struct SequentialClearanceTests {
    private let plate = Box3(min: Vec3(x: 0.0, y: 0.0, z: 0.0), max: Vec3(x: 350.0, y: 350.0, z: 0.0))
    private let heights = ExtruderClearance(heightToLid: 120.0, heightToRod: 25.0)
    private let square = [Point2(x: -10.0, y: -10.0), Point2(x: 10.0, y: -10.0), Point2(x: 10.0, y: 10.0), Point2(x: -10.0, y: 10.0)]

    @Test func aDragOutlinesTheCopiesOnTheCurrentPlateWhereTheyStand() {
        let copies = (0..<3).map { _ in CopyClearance(outline: square, top: 10.0) }
        let offsets: LinkedHashMap<Int, Point2> = [0: Point2(x: 50.0, y: 50.0), 1: Point2(x: 150.0, y: 50.0), 2: Point2(x: 500.0, y: 50.0)]

        let clearance = SequentialClearances.of(copies, offsets, plate, heights, 250.0)

        // The third copy stands on another plate; the outlines go without their fill.
        #expect([Point2(x: 40.0, y: 40.0), Point2(x: 60.0, y: 40.0), Point2(x: 60.0, y: 60.0), Point2(x: 40.0, y: 60.0)] == clearance.outlines[0])
        #expect(2 == clearance.outlines.count)
        #expect(Point2(x: 140.0, y: 40.0) == clearance.outlines[1][0])
        #expect(clearance.fill.isEmpty)
        #expect(!clearance.renderFill)
        #expect(clearance.heightLimitFill.isEmpty)
    }

    @Test func aTallCopyBeforeAnotherInItsRowsReachesTheRodAndOneAloneTheLid() {
        // The left copy goes first in its row and the copy after it shares its rows: the rod limits it.
        let row = SequentialClearances.of(
            [CopyClearance(outline: square, top: 100.0), CopyClearance(outline: square, top: 100.0)],
            [0: Point2(x: 150.0, y: 50.0), 1: Point2(x: 50.0, y: 50.0)],
            plate,
            heights,
            250.0
        )
        #expect(6 == row.heightLimitFill.count)
        #expect(row.heightLimitFill.allSatisfy { $0.z == 25.0 })
        #expect(row.heightLimitFill.allSatisfy { $0.x >= 40.0 && $0.x <= 60.0 && $0.y >= 40.0 && $0.y <= 60.0 })

        // Copies in rows of their own: the first is limited to the lid, which it is lower than.
        let apart = SequentialClearances.of(
            [CopyClearance(outline: square, top: 100.0), CopyClearance(outline: square, top: 130.0)],
            [0: Point2(x: 50.0, y: 50.0), 1: Point2(x: 50.0, y: 200.0)],
            plate,
            heights,
            250.0
        )
        #expect(apart.heightLimitFill.isEmpty)
        let taller = SequentialClearances.of(
            [CopyClearance(outline: square, top: 130.0), CopyClearance(outline: square, top: 100.0)],
            [0: Point2(x: 50.0, y: 50.0), 1: Point2(x: 50.0, y: 200.0)],
            plate,
            heights,
            250.0
        )
        #expect(6 == taller.heightLimitFill.count)
        #expect(taller.heightLimitFill.allSatisfy { $0.z == 120.0 })
    }

    @Test func theHeightLimitsRiseFromThePlateToTheRodAndOnToTheLid() {
        let shape = [Point2(x: 0.0, y: 0.0), Point2(x: 10.0, y: 0.0), Point2(x: 10.0, y: 10.0), Point2(x: 0.0, y: 10.0)]

        let (lower, upper) = heightLimitLines(shape, heights)

        // Four corners up to the rod and the contour there; the contour at the lid and the corners up to it.
        #expect(8 * 6 == lower.count)
        #expect(8 * 6 == upper.count)
        #expect([0, 0, 0.02, 0, 0, 25] == Array(lower.prefix(6)))
        #expect([0, 0, 25, 10, 0, 25] == Array(lower[24..<30]))
        #expect([0, 0, 120, 10, 0, 120] == Array(upper.prefix(6)))
        #expect([0, 0, 25, 0, 0, 120] == Array(upper[24..<30]))
    }
}
