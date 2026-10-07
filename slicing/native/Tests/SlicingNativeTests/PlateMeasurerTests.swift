import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// GLGizmoMeasure on the 20 mm cube standing at (100, 100): the finger over
    /// its top face finds the face, a press selects it, a press on a side face
    /// selects that as the second feature, a right angle apart; "Edit to
    /// scale" doubles the cube, the selections following it; a reset and the
    /// tool's end leave nothing selected.
    @Test func theMeasuringToolSelectsTwoFacesOfTheCube() async throws {
        let engine = Self.engine
        let presets = try #require(Self.presets(await engine.presets()))
        let cube = Self.cubeStandingAt(x: 100, y: 100)

        let begun = Self.measurementOf(await engine.beginMeasure(
            plate: [cube],
            volumes: [MeasuredVolume(objectIndex: 0, instanceIndex: 0)],
            profiles: presets.selection
        ))
        #expect(begun?.first == nil && begun?.second == nil)

        let fromAbove = MeasureRay(origin: Vector3(x: 100, y: 100, z: 50), direction: Vector3(x: 0, y: 0, z: -1))
        if case .success(let hovered) = await engine.hoverMeasure(ray: fromAbove) {
            #expect(hovered.hover.feature?.type == .plane)
            #expect(hovered.hover.feature?.planeMesh != nil)
        } else {
            Issue.record("Hovering the cube failed")
        }

        let top = Self.measurementOf(await engine.selectMeasure(ray: fromAbove))
        #expect(top?.first?.feature.type == .plane)
        // A plane's pt1 is its normal.
        #expect(abs((top?.first?.feature.pt1.z ?? 0) - 1) < 1e-6)
        #expect(top?.first?.objectIndex == 0 && top?.first?.volumeIndex == 0)
        #expect(top?.second == nil)

        let fromTheSide = MeasureRay(origin: Vector3(x: 150, y: 100, z: 10), direction: Vector3(x: -1, y: 0, z: 0))
        let both = Self.measurementOf(await engine.selectMeasure(ray: fromTheSide))
        #expect(both?.second?.feature.type == .plane)
        #expect(abs((both?.second?.feature.pt1.x ?? 0) - 1) < 1e-6)
        #expect(abs((both?.result.angle?.angle ?? 0) - Double.pi / 2) < 1e-6)
        #expect(both?.hitVolumes == 1)

        // "Edit to scale": the cube twice as large, written as an edit of objects writes it.
        let prefix = ScenePath(Self.work.appending(path: "measured").path(percentEncoded: false))
        if case .success(let scaled) = await engine.scaleMeasure(plate: [cube], ratio: 2, profiles: presets.selection, prefix: prefix) {
            #expect(scaled.edit.objectIndexes == [0])
            if case .success(let written) = scaled.edit.objects, let copy = written.objects.first?.instances.first {
                #expect(abs(copy.inspection.dimensions.widthMillimeters - 40) < 0.01)
                #expect(abs(copy.inspection.dimensions.heightMillimeters - 40) < 0.01)
            } else {
                Issue.record("The scaled cube was not written: \(scaled.edit.objects)")
            }
            #expect(scaled.edit.measurement.first != nil && scaled.edit.measurement.second != nil)
        } else {
            Issue.record("The cube was not scaled")
        }

        let reset = Self.measurementOf(await engine.resetMeasure(reset: .all))
        #expect(reset?.first == nil && reset?.second == nil)

        await engine.endMeasure()
        if case .success = await engine.selectMeasure(ray: fromAbove) {
            Issue.record("The measuring tool was still open after endMeasure()")
        }
    }

    /// The assembly tool on two cubes, 50 mm apart: with the top of each
    /// selected, set_distance() moves the second cube's copy.
    @Test func theAssemblyToolMovesTheSecondCube() async throws {
        let engine = Self.engine
        let presets = try #require(Self.presets(await engine.presets()))
        let plate = [Self.cubeStandingAt(x: 100, y: 100), Self.cubeStandingAt(x: 150, y: 100)]

        _ = await engine.beginMeasure(
            plate: plate,
            volumes: [MeasuredVolume(objectIndex: 0, instanceIndex: 0), MeasuredVolume(objectIndex: 1, instanceIndex: 0)],
            profiles: presets.selection
        )
        _ = await engine.selectMeasure(ray: MeasureRay(origin: Vector3(x: 100, y: 100, z: 50), direction: Vector3(x: 0, y: 0, z: -1)))
        let selected = Self.measurementOf(await engine.selectMeasure(ray: MeasureRay(origin: Vector3(x: 150, y: 100, z: 50), direction: Vector3(x: 0, y: 0, z: -1))))
        #expect(selected?.hitVolumes == 2)
        #expect(selected?.sameObject == false)
        #expect(selected?.second?.objectIndex == 1)

        let prefix = ScenePath(Self.work.appending(path: "assembled").path(percentEncoded: false))
        let moved = await engine.assembleMeasure(plate: plate, action: .distance, values: [-10, 0, 0], profiles: presets.selection, prefix: prefix)
        if case .success(let success) = moved, case .success(let written) = success.edit.objects {
            #expect(success.edit.objectIndexes == [1])
            #expect(written.objects.count == 1)
            // The copy's offset in its transformation.
            #expect(abs((written.objects.first?.instances.first?.inspection.placement.columns[12] ?? 0) - 140) < 1e-6)
        } else {
            Issue.record("The second cube was not moved: \(moved)")
        }
        await engine.endMeasure()
    }

    static func measurementOf(_ outcome: MeasureOutcome) -> CoreModel.Measurement? {
        if case .success(let success) = outcome {
            return success.measurement
        }
        Issue.record("Measuring failed: \(outcome)")
        return nil
    }

    /// The 20 mm cube with a copy standing on the plate around (x, y): the
    /// engine centres the cube's mesh around the origin, so it spans x ± 10,
    /// y ± 10 and 0 to 20 mm.
    static func cubeStandingAt(x: Double, y: Double) -> PlacedModel {
        var cube = Self.cube
        cube.instances = [PlacedInstance(placement: Transform3(columns: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, 10, 1]))]
        return cube
    }
}
