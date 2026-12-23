// Port of :domain plate/FilamentRenumberingTest.kt of the Android version.

import CoreModel
@testable import Domain
import Testing

@Suite struct FilamentRenumberingTests {
    @Test func deletingTheSecondOfThreeFilamentsRenumbersTheObjectsPartsRangesOrdersAndFilamentChanges() throws {
        let state = plate().withFilamentDeleted(filament: 1, replace: -1)
        let cube = try #require(single(state.objects))

        // The object on filament 3 comes to 2; its support on filament 2 goes.
        #expect(cube.settings.values == ["extruder": "2", "support_interface_filament": "1"])
        // Parts: on filament 2 the first filament takes it, on 3 it comes to 2, without one it stays so.
        #expect(cube.parts.map(\.settings.values) == [["extruder": "1"], ["extruder": "2"], [:]])
        // A range on filament 2 takes its object's, one on 3 comes to 2.
        #expect(cube.layerRanges.map { $0.settings.values["extruder"] } == ["0", "2"])
        #expect(state.plateSettings.values["first_layer_print_sequence"] == "2,1")
        #expect(state.plateSettings.values["other_layers_print_sequence"] == "2,5,2,1")
        // The change to filament 2 goes, the one to 3 comes to 2, a colour change stays.
        #expect(
            state.layerGcodes == [
                LayerGcode(printZ: 1.0, type: .toolChange, extruder: 1),
                LayerGcode(printZ: 3.0, type: .toolChange, extruder: 2),
                LayerGcode(printZ: 4.0, type: .colorChange, extruder: 2),
            ]
        )
        #expect(state.plates.last?.settings.values["first_layer_print_sequence"] == "2,1")
    }

    @Test func aPhysicalFilamentPutBeforeTheMixedOnesMovesTheObjectsAndPartsFromItOnUpOne() throws {
        // Sidebar::add_custom_filament(): the new filament went in as the second, before a mixed third.
        let cube = try #require(single(plate().withFilamentInserted(2).objects))

        #expect(cube.settings.values["extruder"] == "4")
        // Supports are left as they are, as the desktop app leaves them.
        #expect(cube.settings.values["support_filament"] == "2")
        #expect(cube.parts.map(\.settings.values) == [["extruder": "3"], ["extruder": "4"], [:]])
        // Height ranges are not moved either.
        #expect(cube.layerRanges.map { $0.settings.values["extruder"] } == ["2", "3"])
    }

    @Test func mergingTheSecondFilamentIntoTheThirdGivesItsObjectsAndChangesTheThirdRenumbered() throws {
        // Sidebar::delete_filament() passes the third filament's index among those left.
        let state = plate().withFilamentDeleted(filament: 1, replace: 1)
        let cube = try #require(single(state.objects))

        #expect(cube.settings.values["extruder"] == "2")
        #expect(cube.parts.map(\.settings.values) == [["extruder": "2"], ["extruder": "2"], [:]])
        #expect(cube.layerRanges.map { $0.settings.values["extruder"] } == ["2", "2"])
        #expect(state.layerGcodes.map(\.extruder) == [1, 2, 2, 2])
    }

    @Test func fewerFilamentsTakeAwayThoseBeyondThemAndMoreLengthenTheOrders() throws {
        let fewer = plate().withFilamentCount(2)
        let cube = try #require(single(fewer.objects))
        // The object beyond them takes the first one.
        #expect(cube.settings.values == ["extruder": "1", "support_filament": "2", "support_interface_filament": "1"])
        #expect(cube.parts.map(\.settings.values) == [["extruder": "2"], [:], [:]])
        #expect(fewer.plateSettings.values["first_layer_print_sequence"] == "2,1")

        let more = plate().withFilamentCount(4)
        #expect(more.plateSettings.values["first_layer_print_sequence"] == "2,3,1,4")
        #expect(more.plateSettings.values["other_layers_print_sequence"] == "2,5,3,2,1,4")
    }

    private func plate() -> PlateState {
        let cube = cube()
            .withSettings(ModelSettings(["extruder": "3", "support_filament": "2", "support_interface_filament": "1"]))
            .withParts([
                part(ModelSettings(["extruder": "2"])),
                part(ModelSettings(["extruder": "3"])),
                part(ModelSettings()),
            ])
            .withLayerRanges([
                LayerRange(bottom: 1.0, top: 2.0, settings: ModelSettings(["extruder": "2"])),
                LayerRange(bottom: 2.0, top: 3.0, settings: ModelSettings(["extruder": "3"])),
            ])
        let sequences = ModelSettings([
            "first_layer_print_sequence": "2,3,1",
            "other_layers_print_sequence": "2,5,3,2,1",
            "other_layers_print_sequence_nums": "1",
        ])
        let changes = [
            LayerGcode(printZ: 1.0, type: .toolChange, extruder: 1),
            LayerGcode(printZ: 2.0, type: .toolChange, extruder: 2),
            LayerGcode(printZ: 3.0, type: .toolChange, extruder: 3),
            LayerGcode(printZ: 4.0, type: .colorChange, extruder: 2),
        ]
        return PlateState(
            objects: [cube],
            plates: [PartPlate(), PartPlate(settings: sequences)],
            plateSettings: sequences,
            layerGcodes: changes
        )
    }

    private func part(_ settings: ModelSettings) -> ObjectPart {
        ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/part.mesh"), placement: Self.identity, settings: settings)
    }

    private func cube() -> PlateObject {
        .calibrationCube(
            PlateObject.CalibrationCube(
                instances: [
                    PlateInstance(
                        inspection: ModelInspection(
                            facetCount: 12,
                            dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
                            boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
                            mesh: ScenePath("/scene/objects/cube.mesh"),
                            placement: Self.identity,
                            fit: .inside,
                            boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
                            rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
                            unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
                        )
                    ),
                ]
            )
        )
    }

    /// Kotlin's single(): the only element; nil, which `try #require` fails on, for none or several.
    private func single<Element>(_ elements: [Element]) -> Element? { elements.count == 1 ? elements[0] : nil }

    // The companion object.

    private static let identity = Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })
}
