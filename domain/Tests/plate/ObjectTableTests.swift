// Port of :domain plate/ObjectTableTest.kt of the Android version.

import CoreModel
@testable import Domain
import Testing

@Suite struct ObjectTableTests {
    @Test func anObjectsRowShowsItsOverridesOverTheProcessPresetsAndAVolumesRowItsOwnOverTheObjects() throws {
        let modifier = part(.modifier, ModelSettings(["wall_loops": "5", "extruder": "2"]))
        let negative = part(.negative, ModelSettings(["extruder": "3"]))
        let cube = cube("cube", ModelSettings(["wall_loops": "3", "sparse_infill_density": "15%", "extruder": "2"]), modifier, negative)

        var plate = Self.process
        plate.objects = [cube]
        let rows = plate.objectTableRows()

        // The object, then its own mesh and its two parts.
        try #require(rows.map(\.volume) == [nil, 0, 1, 2])
        let (objectRow, own, modifierRow, negativeRow) = (rows[0], rows[1], rows[2], rows[3])
        #expect(objectRow.values[.wallLoops] == "3")
        #expect(objectRow.originals[.wallLoops] == "2")
        #expect(objectRow.modified(.wallLoops))
        // "15%" of the object and "15" of the process tab are the same density.
        #expect(!objectRow.modified(.fillDensity))
        #expect(objectRow.filament == 2)
        // A volume takes the object's values, which its reset brings back.
        #expect(own.values[.wallLoops] == "3")
        #expect(!own.modified(.wallLoops))
        #expect(modifierRow.values[.wallLoops] == "5")
        #expect(modifierRow.originals[.wallLoops] == "3")
        #expect(modifierRow.modified(.wallLoops))
        // The object's filament is no filament of a volume's own.
        #expect(modifierRow.filament == 2)
        #expect(!modifierRow.ownFilament)
        #expect(negativeRow.ownFilament)
        // A volume's row has no cell of an object's settings, and a negative volume no filament editor.
        #expect(!modifierRow.shows(.layerHeight))
        #expect(!modifierRow.modified(.layerHeight))
        #expect(modifierRow.editable(.filament))
        #expect(!negativeRow.editable(.filament))
        #expect(!objectRow.editable(.plate))
    }

    @Test func theDefaultOrderIsByPlateOutsideLastThenByNameAndASecondSortByAColumnTurnsItDescending() {
        let rows = [
            row("b", plate: 0),
            row("outside", plate: nil),
            row("a", plate: 1),
            row("c", plate: 0),
            row("c", volume: 1),
        ]
        let name = { (row: ObjectTableRow) in row.mesh.value }

        let sorted = ObjectTableOrder().byDefault(rows, name)

        #expect(sorted.objects.map(\.value) == ["b", "c", "a", "outside"])
        // The volumes follow their object.
        #expect(sorted.arrange(rows).map(\.volume) == [nil, nil, 1, nil, nil])
        // m_sort_col is the printable column after the default sort, so the
        // plate sorts ascending first.
        let byPlate = sorted.by(.plate, rows, name)
        #expect(byPlate.sortColumn == .plate)
        #expect(byPlate.objects == sorted.objects)
        let descending = byPlate.by(.plate, rows, name)
        #expect(descending.objects.map(\.value) == ["outside", "a", "c", "b"])
        #expect(descending.sortColumn == nil)
        // The other columns do not sort.
        #expect(descending.by(.wallLoops, rows, name) == descending)
    }

    @Test func filamentsSortAsTextAndTiesKeepTheOrderTheyStoodIn() {
        let rows = [row("x", filament: 2), row("y", filament: 10), row("z", filament: 2)]

        let sorted = ObjectTableOrder().by(.filament, rows) { $0.mesh.value }

        // std::to_string(10) sorts before "2".
        #expect(sorted.objects.map(\.value) == ["y", "x", "z"])
    }

    private func row(_ name: String, plate: Int? = 0, volume: Int? = nil, filament: Int = 1) -> ObjectTableRow {
        ObjectTableRow(mesh: ScenePath(name), volume: volume, plate: plate, filament: filament)
    }

    private func part(_ type: VolumeType, _ settings: ModelSettings) -> ObjectPart {
        ObjectPart(shape: "Cube", type: type, mesh: ScenePath("/scene/objects/\(type.name).mesh"), placement: Transform3.identity, settings: settings)
    }

    private func cube(_ name: String, _ settings: ModelSettings, _ parts: ObjectPart...) -> PlateObject {
        .calibrationCube(
            PlateObject.CalibrationCube(
                instances: [
                    PlateInstance(
                        inspection: ModelInspection(
                            facetCount: 12,
                            dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
                            boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
                            mesh: ScenePath("/scene/objects/\(name).mesh"),
                            placement: Transform3.identity,
                            fit: .inside,
                            boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
                            rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
                            unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
                        )
                    ),
                ],
                settings: settings,
                parts: parts
            )
        )
    }

    // The companion object.

    /// The process tab as the engine describes its fields.
    private static let process: PlateState = {
        let state = PlateState()
        let values: LinkedHashMap<String, String> = [
            "layer_height": "0.2",
            "wall_loops": "2",
            "sparse_infill_density": "15",
            "enable_support": "0",
            "brim_type": "auto_brim",
            "outer_wall_speed": "200",
        ]
        let settings = PresetSettings(
            kind: .print,
            preset: "process",
            label: "process",
            dirty: false,
            isDefault: false,
            isSystem: true,
            hasParent: false,
            canDelete: false,
            mode: .expert,
            pages: [],
            activePage: "",
            settings: values.map { key, value in
                SettingState(id: key, key: key, value: value, modified: false, system: true, enabled: true, visible: true)
            },
            saveName: "process",
            saveNameCopySuffix: false
        )
        var copy = state
        copy.settingsTabs[.print] = SettingsTabState(kind: .print, settings: settings)
        return copy
    }()
}
