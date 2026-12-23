import CoreConcurrency
import CoreModel
@testable import Domain
import Testing

@Suite struct PlatesTests {
    @Test func thePlatesStandInRowsOfTheColumnsOrcaSlicerCountsAFifthOfAPlateApart() {
        let grid = PlateGrid(printableArea: Self.area)
        #expect((1...10).map(PlateGrid.columns) == [1, 2, 2, 2, 3, 3, 3, 3, 3, 4])
        #expect(grid.originOf(1, 2) == Point2(x: 420.0, y: 0.0))
        #expect(grid.originOf(4, 5) == Point2(x: 420.0, y: -420.0))
        // compute_origin_for_unprintable(): a full square of plates puts it in a new column.
        #expect(grid.unprintableOrigin(4) == Point2(x: 840.0, y: -420.0))
        #expect(grid.unprintableOrigin(2) == Point2(x: 0.0, y: -420.0))
    }

    @Test func aCopySinkingBelowThePlateStandsOnItByItsPartAboveThePlate() throws {
        // PartPlate::check_outside(): 3 mm below the plate, inside it, or over its edge.
        let grid = PlateGrid(printableArea: Self.area)
        var sinking = try Self.cubeAt(175.0, 175.0).instances.single().inspection
        sinking.boxCenter = Vector3(x: 175.0, y: 175.0, z: 7.0)
        #expect(grid.contains(sinking, Point2(x: 0.0, y: 0.0), 300.0))
        var over = sinking
        over.boxCenter = Vector3(x: 345.0, y: 175.0, z: 7.0)
        #expect(!grid.contains(over, Point2(x: 0.0, y: 0.0), 300.0))
    }

    @Test func aPlateThatNeedsAnotherColumnMovesThePlatesAndWhatStandsOnThem() throws {
        // The fourth plate of four stands in the second row; a fifth one makes three columns.
        let cube = Self.cubeAt(420.0 + 175.0, -420.0 + 175.0)
        let repository = FakeRepository(Self.state([cube], plates: 4, current: 3))

        AddPlateUseCase(repository: repository)()

        let state = repository.state.value
        #expect(state.plates.count == 5)
        #expect(state.currentPlate == 4)
        #expect(try state.objects.single().instances.single().inspection.placement.columns[12] == 175.0)
        #expect(try state.objects.single().instances.single().inspection.placement.columns[13] == -245.0)
        #expect(state.history.undo.count == 1)
    }

    @Test func deletingAPlateSendsItsObjectsOffThePlatesAndTheNextPlateTakesItsPlace() throws {
        let kept = ModelSettings(["curr_bed_type": "High Temp Plate"])
        let cube = Self.cubeAt(175.0, 175.0)
        var initial = Self.state([cube], plates: 2, current: 0)
        initial.plates = [PartPlate(), PartPlate(settings: kept)]
        let repository = FakeRepository(initial)

        DeletePlateUseCase(repository: repository)(0)

        let state = repository.state.value
        #expect(state.plates.count == 1)
        #expect(state.currentPlate == 0)
        #expect(state.plateSettings == kept)
        // compute_origin_for_unprintable() of one plate: beside it.
        #expect(try state.objects.single().instances.single().inspection.placement.columns[12] == 595.0)
    }

    @Test func anotherPlateBringsItsOwnSettingsAndGCodeAndTheOneLeftKeepsItsOwn() {
        let own = ModelSettings(["curr_bed_type": "Textured PEI Plate"])
        let cube = Self.cubeAt(175.0, 175.0)
        let sliced = PlateSliceResult(
            jobId: SliceJobId("first"), objects: [cube], gcode: OutputPath("/gcode/first.gcode"),
            statistics: SliceStatistics(layerCount: 1, estimatedPrintTimeSeconds: 1, filamentMillimeters: 1.0)
        )
        var initial = Self.state([cube], plates: 2, current: 0)
        initial.plates = [PartPlate(), PartPlate(settings: own)]
        initial.result = sliced
        let repository = FakeRepository(initial)

        SelectPlateUseCase(repository: repository)(1)
        let second = repository.state.value
        #expect(second.plateSettings == own)
        #expect(second.result == nil)

        // Once the engine knows the second plate, the first one can be selected again.
        repository.update { $0.enginePlate = EnginePlate(index: 1, count: 2) }
        SelectPlateUseCase(repository: repository)(0)
        #expect(repository.state.value.result == sliced)
        #expect(repository.state.value.plateSettings == ModelSettings())
    }

    @Test func arrangingKeepsThePlatesItNeededAndRecyclesTheEmptyOnesAtTheEnd() {
        let first = Self.cubeAt(175.0, 175.0)
        let third = Self.cubeAt(175.0, -245.0)
        let arranged = Self.state([first, third], plates: 1, current: 0).withArrangedPlates(4)

        // The third plate holds a cube, so the fourth goes and the second stays.
        #expect(arranged.plates.count == 3)
        #expect(arranged.objects == [first, third])
        #expect(Self.state([first], plates: 1, current: 0).withArrangedPlates(3).plates.count == 1)
    }

    @Test func aPlateMovedToTheFrontTakesItsObjectsAndSettingsAndTheTowerPositionsStayWithThePlaces() throws {
        let tower = ModelSettings(["wipe_tower_x": "10.000", "wipe_tower_y": "20.000"])
        let named = PartPlate(name: "Brackets", settings: ModelSettings(["curr_bed_type": "High Temp Plate"]))
        let cube = Self.cubeAt(420.0 + 175.0, 175.0)
        var initial = Self.state([cube], plates: 2, current: 0)
        initial.plates = [PartPlate(settings: tower), named]
        initial.plateSettings = tower
        let repository = FakeRepository(initial)

        MovePlateToFrontUseCase(repository: repository)(1)

        let state = repository.state.value
        #expect(state.plates.map(\.name) == ["Brackets", ""])
        #expect(state.currentPlate == 0)
        #expect(state.plateSettings == ModelSettings(LinkedHashMap(["curr_bed_type": "High Temp Plate"]).merging(tower.values)))
        #expect(try state.objects.single().instances.single().inspection.placement.columns[12] == 175.0)
        #expect(state.history.undo.count == 1)
    }

    @Test func thePlateSettingsAreWrittenAsOrcaSlicersPlateConfigKeepsThemAndReadBack() {
        let choice = PlateSettingsChoice(
            printSequence: "by object",
            firstLayerSequence: [2, 1],
            otherLayersSequence: [
                LayerSequence(begin: 2, end: 10, filaments: [2, 1]), LayerSequence(begin: 11, end: LayerSequence.endLayer, filaments: [1, 2]),
            ]
        )
        let settings = ModelSettings(["wipe_tower_x": "10.000"]).withPlateSettingsChoice(choice)

        #expect(settings.values["first_layer_print_sequence"] == "2,1")
        #expect(settings.values["other_layers_print_sequence"] == "2,10,2,1,11,2147483646,1,2")
        #expect(settings.values["other_layers_print_sequence_nums"] == "2")
        #expect(settings.plateSettingsChoice() == choice)
        #expect(settings.withPlateSettingsChoice(PlateSettingsChoice()) == ModelSettings(["wipe_tower_x": "10.000"]))
    }

    @Test func spiralVaseModeNeedsTheUsersAgreementWhichTheObjectsOnThePlateFollow() {
        let repository = FakeRepository(Self.state([Self.cubeAt(175.0, 175.0), Self.cubeAt(595.0, 175.0).withName("Other")], plates: 2, current: 0))

        SetPlateSettingsUseCase(repository: repository)(PlateSettingsChoice(spiralMode: true), false)
        #expect(repository.state.value.plateSettings.plateSettingsChoice().spiralMode == nil)

        SetPlateSettingsUseCase(repository: repository)(PlateSettingsChoice(spiralMode: true), true)
        let state = repository.state.value
        #expect(state.plateSettings.plateSettingsChoice().spiralMode == true)
        #expect(state.objects[0].settings.values["wall_loops"] == "1")
        #expect(state.objects[0].settings.values["sparse_infill_density"] == "0%")
        #expect(state.objects[1].settings == ModelSettings())
    }

    @Test func thePlateMenuSelectsTheObjectsStandingOnThePlateWholeAndDeletesEveryOneTouchingIt() {
        let inside = Self.cubeAt(175.0, 175.0)
        let astride = Self.cubeAt(345.0, 175.0, "astride")
        let other = Self.cubeAt(595.0, 175.0, "other")
        let repository = FakeRepository(Self.state([inside, astride, other], plates: 2, current: 0))

        // The list shows the cube over the plate's edge under "Outside".
        let listed = repository.state.value
        #expect(listed.objects.map(listed.listPlateOf) == [0, nil, 1])

        PlateObjectsUseCase(repository: repository, deletePlateObject: DeletePlateObjectUseCase(repository: repository)).selectCurrentPlate()
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: inside.mesh, instance: 0)])

        PlateObjectsUseCase(repository: repository, deletePlateObject: DeletePlateObjectUseCase(repository: repository)).deleteCurrentPlate()
        #expect(repository.state.value.objects == [other])
        #expect(repository.state.value.selectedInstances == [])
    }

    @Test func selectingAnotherPlateLeavesTheProjectAsItWasSaved() {
        var saved = Self.state([Self.cubeAt(175.0, 175.0), Self.cubeAt(595.0, 175.0, "other")], plates: 2, current: 0)
        saved.project = saved.projectBaseline()
        let repository = FakeRepository(saved)

        SelectPlateUseCase(repository: repository)(1)
        // The engine judges the copies against the second plate.
        repository.update { state in
            state.objects = state.objects.map { plateObject in
                plateObject.withInstances(
                    plateObject.instances.map { copy in
                        let fit: BuildVolumeFit = copy.inspection.placement.columns[12] > 400.0 ? .inside : .outside
                        var judged = copy
                        judged.inspection.fit = fit
                        return judged
                    }
                )
            }
        }

        #expect(!repository.state.value.projectDirty)
    }

    @Test func thePlateBarShowsHowFarEachPlateIsSlicedAndTheAllPlatesItemCountsThePlatesThatMayBePrinted() throws {
        let first = Self.cubeAt(175.0, 175.0)
        let second = Self.cubeAt(595.0, 175.0, "second")
        func sliced(_ id: String, printReady: Bool = true) -> PlateSliceResult {
            PlateSliceResult(
                jobId: SliceJobId(id), objects: [], gcode: OutputPath("/gcode/\(id).gcode"),
                statistics: SliceStatistics(layerCount: 10, estimatedPrintTimeSeconds: 60, filamentMillimeters: 100.0), printReady: printReady
            )
        }
        var half = Self.state([first, second], plates: 2, current: 0)
        half.result = sliced("first")
        #expect(half.plateSlices().map(\.state) == [.sliced, .unsliced])
        #expect(half.allPlatesStats()?.state == .slicing)
        #expect(half.allPlatesStats()?.sliced == 1)

        var all = half
        all.plates = [PartPlate(), PartPlate(result: sliced("second"))]
        #expect(all.allPlatesStats()?.state == .sliced)
        #expect(all.allPlatesStats()?.statistics.count == 2)

        // G-code that may not be printed fails its plate and the item, which is then not selected.
        var unprintable = all
        unprintable.result = sliced("first", printReady: false)
        unprintable.allPlatesStats = true
        #expect(unprintable.plateSlices()[0].state == .failed)
        #expect(unprintable.allPlatesStats()?.state == .failed)
        #expect(!(try #require(unprintable.allPlatesStats()).selected))

        // A cube over the second plate's edge keeps it from being sliced while a printable cube stands inside it...
        let over = Self.state([first, second, Self.cubeAt(420.0 + 345.0, 175.0, "over")], plates: 2, current: 0)
        #expect(over.plateSlices()[1].state == .failed)
        #expect(over.allPlatesStats()?.state == .failed)
        // ...and a plate with nothing printable inside it has nothing to fail.
        let alone = Self.state([first, Self.cubeAt(420.0 + 345.0, 175.0, "over")], plates: 2, current: 0)
        #expect(alone.plateSlices()[1].state == .unsliced)

        // The current plate's slice rises with its progress.
        let job = SliceJobId("job")
        var slicing = Self.state([first, second], plates: 2, current: 1)
        slicing.slicing = PlateSlicing(jobId: job, progress: SliceProgress(jobId: job, fraction: 0.4, stage: .slicing))
        #expect(slicing.plateSlices()[1] == PlateSlice(state: .slicing, progress: 0.4))
        // With objects on one plate alone there is no item.
        #expect(Self.state([first], plates: 2, current: 0).allPlatesStats() == nil)
    }

    @Test func thePlatesIdexModeIsTheProcessPresetsOnPrimaryAndItsIconCyclesThePrintersModes() {
        // set_imex_mode(): Primary erases the key, so the process preset's mode reaches the slicer.
        let copy = ModelSettings(["wipe_tower_x": "10.000"]).withImexMode("copy")
        #expect(copy.values["imex_parallel_mode"] == "copy")
        #expect(copy.withImexMode(Imex.primary) == ModelSettings(["wipe_tower_x": "10.000"]))
        #expect(copy.effectiveImexMode("mirror") == "copy")
        #expect(ModelSettings().effectiveImexMode("mirror") == "mirror")
        #expect(ModelSettings().effectiveImexMode("") == Imex.primary)

        let modes = [
            ImexModeChoice(name: Imex.primary, kind: .primary), ImexModeChoice(name: "copy", kind: .copy), ImexModeChoice(name: "mirror", kind: .mirror),
        ]
        var presets = Self.presets
        presets.imexModes = modes
        var initial = Self.state([Self.cubeAt(175.0, 175.0)], plates: 2, current: 0)
        initial.presets = presets
        let repository = FakeRepository(initial)
        let useCase = SetPlateImexModeUseCase(repository: repository)

        // A plate that is not the current one is left alone.
        useCase.cycle(1)
        #expect(repository.state.value.plateSettings.imexMode() == Imex.primary)
        useCase.cycle(0)
        #expect(repository.state.value.plateSettings.imexMode() == "copy")
        #expect(repository.state.value.history.undo.count == 1)
        useCase.cycle(0)
        useCase.cycle(0)
        #expect(repository.state.value.plateSettings == ModelSettings())
        useCase("mirror")
        #expect(repository.state.value.plateSettings.imexMode() == "mirror")
        // A mode the table lost cycles to the first.
        #expect(modes.nextImexMode("gone") == Imex.primary)
    }

    @Test func theIdexModesEditorCyclesRolesNamesRowsAndReportsADeletedRowsNames() {
        // load_from_config(): the Primary row first; a legacy bare index is Primary (roles_for_mode()).
        let table = ImexModesTable.load(
            ["copy", Imex.primary, "copy"],
            ["0,1", "0:P"],
            ["COPY"],
            2,
            2,
            0
        )
        #expect(table.rows.map(\.name) == [Imex.primary, "copy", "copy"])
        #expect(table.rows[1].roles == [0: .primary, 1: .copy])
        // A row the tools array is too short for takes tool 1 as Primary.
        #expect(table.rows[2].roles == [0: .primary])
        #expect(table.modeData() == ([Imex.primary, "copy", "copy"], ["0:P", "0:P,1:C", "0:P"], ["", "COPY", ""]))

        // The tile cycle: Copy -> Mirror -> Span (a second gantry, the primary's row) -> Inactive.
        var cycled = table.cycleTile(1, 1)
        #expect(cycled.rows[1].roles[1] == .mirror)
        cycled = cycled.cycleTile(1, 1)
        #expect(cycled.rows[1].roles[1] == .span)
        cycled = cycled.cycleTile(1, 1)
        #expect(cycled.rows[1].roles[1] == nil)
        // Span is not offered off the primary's gantry, Primary not while a tile holds it.
        #expect(table.cycleTile(1, 2).rows[1].roles[2] == .copy)
        #expect(table.cycleTile(1, 2).cycleTile(1, 2).rows[1].roles[2] == .mirror)
        #expect(table.cycleTile(1, 2).cycleTile(1, 2).cycleTile(1, 2).rows[1].roles[2] == nil)
        // The Primary row and the tile that holds Primary take no tap.
        #expect(table.cycleTile(0, 1) == table)
        #expect(table.cycleTile(1, 0) == table)
        // Rows are laid out rear first, tool 1 at the front left.
        #expect(table.gridRows() == [[2, 3], [0, 1]])
        var turned = table
        turned.layout = 3
        #expect(turned.gridRows() == [[1, 0], [3, 2]])

        // fix_row_name(): a duplicate takes the next free number, the reserved name a generated one.
        #expect(table.fixedRowName(2) == "copy 2")
        #expect(table.fixedRowName(0) == nil)
        var renamed = table
        renamed.rows[2].name = "Primary"
        #expect(renamed.fixedRowName(2) == "Mode 2")
        // suggested_mode_names(): the four-tool grid's names that no other row takes.
        #expect(table.suggestedModeNames(2) == ["mirror", "iq-copy", "iq-mirror", "mc-copy", "mc-mirror"])
        #expect(table.withAddedRow().rows.last?.name == "Mode 2")

        // remove_row(): both names the row had, less one another row still carries.
        var edited = table
        edited.rows[1].name = "mc-copy"
        let (remaining, removed) = edited.withoutRow(1)
        #expect(remaining.rows.count == 2)
        #expect(removed == ["mc-copy"])
        #expect(table.withoutRow(0) == (table, []))

        // row_differs_from_parent() and reset_row_to_parent() against the saved table.
        let saved = ImexSavedModes(names: [Imex.primary, "copy"], tools: ["0:P", "0:P,1:C"], gcodes: ["", "COPY"])
        #expect(table.rowDiffersFromSaved(1, saved) == false)
        #expect(cycled.rowDiffersFromSaved(1, saved) == true)
        #expect(cycled.rowDiffersFromSaved(2, saved) == false)
        let reset = cycled.withRowReset(1, saved).rows[1]
        #expect(reset.roles == table.rows[1].roles)
        #expect(reset.gcode == "COPY")
        // The saved name yields to the row that carries it now (fix_row_name()).
        #expect(reset.name == "copy 2")
    }

    @Test func aGhostsFilamentPickerRoutesThePlatesHeadErasingThePrintersOwnRouting() {
        // parse_imex_head_filament_map() and resolve_filament_for_head(): an override outside the
        // nozzle map falls back to the printer's routing.
        #expect(parseImexHeadFilamentMap(" 1:3, x:2, 2:0") == [1: 3])
        let pem = [0, 1, 1]
        #expect(resolveFilamentForHead([:], pem, 1) == 1)
        #expect(resolveFilamentForHead([1: 3], pem, 1) == 2)
        #expect(resolveFilamentForHead([1: 9], pem, 1) == 1)
        #expect(resolveFilamentForHead([:], pem, 2) == -1)
        let tooltip = imexGhostTooltip(1, pem, [:], ["#FF0000", "#00FF00", "#0000FF"])
        #expect(tooltip.slot == 2)
        #expect(tooltip.lanes == [2, 3])
        #expect(tooltip.selected == 2)
        #expect(tooltip.picks == true)
        #expect(imexGhostTooltip(2, pem, [:], []).slot == -1)

        var presets = Self.presets
        presets.imexPhysicalExtruderMap = pem
        var initial = Self.state([Self.cubeAt(175.0, 175.0)], plates: 1, current: 0)
        initial.presets = presets
        let repository = FakeRepository(initial)
        let useCase = SetImexHeadFilamentUseCase(repository: repository)
        useCase(1, 3)
        #expect(repository.state.value.plateSettings.values[Imex.headFilamentMap] == "1:3")
        #expect(repository.state.value.history.undo.count == 1)
        // The printer's own lane for the head leaves no override behind.
        useCase(1, 2)
        #expect(repository.state.value.plateSettings == ModelSettings())
    }

    // The companion object.

    private static let presets = Presets(
        selection: SlicingProfileSelection(printer: ProfileId("printer"), filament: ProfileId("filament"), process: ProfileId("process")),
        setupRequired: false,
        printers: [],
        filaments: [],
        processes: [],
        nozzleDiameters: [],
        nozzleDiameter: ""
    )

    private static let area = [Point2(x: 0.0, y: 0.0), Point2(x: 350.0, y: 0.0), Point2(x: 350.0, y: 350.0), Point2(x: 0.0, y: 350.0)]

    private static func state(_ objects: [PlateObject], plates: Int, current: Int) -> PlateState {
        PlateState(
            plate: PlateDescription(
                geometry: PlateGeometry(
                    printableArea: area, printableHeight: 350.0, plateTriangles: [], excludeTriangles: [], thinGridLines: [], boldGridLines: [],
                    bedModel: nil, bedTexture: nil
                ),
                filamentColor: ColorRgba(red: 1, green: 1, blue: 1)
            ),
            objects: objects,
            plates: (0..<plates).map { _ in PartPlate() },
            currentPlate: current,
            enginePlate: EnginePlate(index: current, count: plates)
        )
    }

    private static func cubeAt(_ x: Double, _ y: Double, _ mesh: String = "cube") -> PlateObject {
        .calibrationCube(
            PlateObject.CalibrationCube(
                instances: [
                    PlateInstance(
                        inspection: ModelInspection(
                            facetCount: 12,
                            dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
                            boxCenter: Vector3(x: x, y: y, z: 10.0),
                            mesh: ScenePath("/scene/objects/\(mesh).mesh"),
                            placement: Transform3(
                                columns: (0..<16).map { index in
                                    switch index {
                                    case 12: x
                                    case 13: y
                                    default: index % 5 == 0 ? 1.0 : 0.0
                                    }
                                }
                            ),
                            fit: .inside,
                            boundingSphere: BoundingSphere(center: Vector3(x: x, y: y, z: 10.0), radius: 17.32),
                            rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
                            unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
                        )
                    ),
                ]
            )
        )
    }

    @Test func theWipeTowerDraggedOverTheEdgeIsPushedBackInsideThePlateByItsMargin() {
        let tower = WipeTower(shown: true, width: 30.0, depth: 20.0)
        let area = [Point2(x: 0.0, y: 0.0), Point2(x: 350.0, y: 0.0), Point2(x: 350.0, y: 350.0), Point2(x: 0.0, y: 350.0)]
        // Over the right and back edges: its far corner stops 2.5 mm inside.
        #expect(tower.movedInside(340.0, 345.0, area, 2.5) == (317.5, 327.5))
        // Over the left and front edges.
        #expect(tower.movedInside(-10.0, -5.0, area, 2.5) == (2.5, 2.5))
        // Inside, it stays.
        #expect(tower.movedInside(100.0, 100.0, area, 2.5) == (100.0, 100.0))
        // A tower wider than the plate stays where it was put.
        #expect(WipeTower(width: 400.0, depth: 20.0).movedInside(-10.0, 5.0, area, 2.5) == (-10.0, 5.0))
    }

    @Test func anotherPrinterWithASmallerPlateBringsEachPlatesObjectsToItsNewCentreAndItsTowerToTheDefault() throws {
        // Two cubes on the first plate of a 350 mm bed, one on the second; the plates carry tower positions.
        var before = Self.state([Self.cubeAt(100.0, 100.0), Self.cubeAt(140.0, 100.0, "b"), Self.cubeAt(420.0 + 175.0, 175.0, "c")], plates: 2, current: 0)
        before.plateSettings = ModelSettings(["wipe_tower_x": "15.000", "wipe_tower_y": "250.000"])
        let smaller = [Point2(x: 0.0, y: 0.0), Point2(x: 220.0, y: 0.0), Point2(x: 220.0, y: 220.0), Point2(x: 0.0, y: 220.0)]
        var after = before
        var plate = try #require(before.plate)
        plate.geometry.printableArea = smaller
        after.plate = plate

        let moved = after.withPrinterPlates(before.plate)

        // The first pair spans 90..150 x 90..110: its centre goes to (110, 110).
        #expect(try moved.objects.prefix(2).map { try $0.instances.single().inspection.boxCenter.x } == [90.0, 130.0])
        #expect(try moved.objects[0].instances.single().inspection.boxCenter.y == 110.0)
        // The second plate stands 264 mm to the right now: its cube goes to its centre.
        #expect(try moved.objects[2].instances.single().inspection.boxCenter.x == 264.0 + 110.0)
        #expect(try moved.objects[2].instances.single().inspection.placement.columns[12] == 264.0 + 110.0)
        #expect(moved.plateSettings.values.isEmpty)
        #expect(moved.history.undo.count == 1)
        // The same plate size moves nothing.
        #expect(before.withPrinterPlates(before.plate).objects == before.objects)
    }
}

private final class FakeRepository: PlateRepository, @unchecked Sendable {
    let state: StateFlow<PlateState>

    init(_ initial: PlateState) {
        state = StateFlow(initial)
    }

    func update(_ transform: (inout PlateState) -> Void) {
        state.update(transform)
    }
}

private extension Array {
    /// Kotlin's single(): the one element, or an error.
    func single() throws -> Element {
        try #require(count == 1 ? first : nil)
    }
}
