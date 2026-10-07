import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// GLGizmoBrimEars on the 20 mm cube standing at (100, 100): auto_generate()
    /// puts an ear on each corner of its first layer, all of which touch it; a
    /// ray from above hits its top unless the section view clips it; once the
    /// tool ends, nothing is generated.
    @Test func theBrimEarsToolPutsAnEarOnEachCornerOfTheCube() async throws {
        let engine = Self.engine
        let presets = try #require(Self.presets(await engine.presets()))
        let cube = Self.cubeStandingAt(x: 100, y: 100)

        guard case .success(let begun) = await engine.beginBrimEars(plate: [cube], index: 0, instance: 0, profiles: presets.selection) else {
            Issue.record("The brim ears did not open on the cube")
            return
        }
        // get_detection_radius_max() of a square.
        #expect(begun.setup.detectionRadiusMax > 0 && begun.setup.detectionRadiusMax <= 100)
        // get_brim_default_radius(): sixteen first layer lines, which the
        // presets before the Setup Wizard leave at none.
        #expect(begun.setup.defaultHeadDiameter >= 0)
        #expect(!begun.setup.painted)

        // The window's defaults: Max angle 125°, Detection radius 1 mm.
        let ears = await engine.generateBrimEars(points: [], maxAngle: 125, detectionRadius: 1, headDiameter: 4)
        #expect(ears.count == 4)
        // In the object's coordinates, on the plate under the corners of the
        // first layer, which the slicing of the tool grows by 0.05 mm.
        for ear in ears {
            #expect(abs(abs(ear.position.x) - 10) < 0.1 && abs(abs(ear.position.y) - 10) < 0.1)
            #expect(abs(ear.position.z + 10) < 0.01)
            #expect(ear.radius == 2)
        }
        // A point there already is is left out.
        #expect(await engine.generateBrimEars(points: ears, maxAngle: 125, detectionRadius: 1, headDiameter: 4) == ears)

        // find_single(): an ear away from the first layer and the other ears.
        let away = BrimPoint(position: Vector3(x: 60, y: 60, z: -10), radius: 2)
        #expect(await engine.checkBrimEars(points: ears + [away]) == [ears.count])

        // In the object's coordinates: the top of the cube, and the plate under it.
        let hit = await engine.hitBrimEars(origin: Vector3(x: 105, y: 103, z: 50), direction: Vector3(x: 0, y: 0, z: -1), clipping: nil)
        #expect(hit.map { abs($0.position.x - 5) < 1e-6 && abs($0.position.y - 3) < 1e-6 && abs($0.position.z - 10) < 1e-6 } == true)
        #expect(hit.map { abs($0.ear.x - 5) < 1e-6 && abs($0.ear.y - 3) < 1e-6 && abs($0.ear.z + 10) < 0.01 } == true)
        // The "Section view" at 15 mm lets the ray pass by the top it clips,
        // and the bottom is then hit from inside, which is no hit.
        let clipping = ClippingPlane(normal: Vector3(x: 0, y: 0, z: 1), offset: 15)
        #expect(await engine.hitBrimEars(origin: Vector3(x: 105, y: 103, z: 50), direction: Vector3(x: 0, y: 0, z: -1), clipping: clipping) == nil)
        #expect(await engine.hitBrimEars(origin: Vector3(x: 150, y: 150, z: 50), direction: Vector3(x: 0, y: 0, z: -1), clipping: nil) == nil)

        await engine.endBrimEars()
        #expect(await engine.generateBrimEars(points: [], maxAngle: 125, detectionRadius: 1, headDiameter: 4).isEmpty)
        #expect(await engine.checkBrimEars(points: [away]).isEmpty)
    }
}
