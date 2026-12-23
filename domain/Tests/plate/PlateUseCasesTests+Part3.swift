// Port of :domain PlateUseCasesTest.kt of the Android version: its tests from
// the 124th, "a preset the engine cannot select is reported…", to the last,
// "a slice keeps the PA pattern's codes…". The helpers Kotlin keeps between
// them are in PlateUseCasesTests.swift.

import CoreConcurrency
import CoreModel
@testable import Domain
import Foundation
import SlicingAPI
import StorageAPI
import Testing

extension PlateUseCasesTests {
    @Test func aPresetTheEngineCannotSelectIsReportedAndTheSelectionStays() async {
        let repository = FakeRepository(readyState(Self.cube))
        let presets = FakePresetManager(selected: { _ in .failure(PresetsOutcome.Failure(message: "Configuration incompatible")) })

        SelectPresetUseCase(
            presetManager: presets, platePresets: platePresets(FakeInspector(), repository), flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository), repository: repository, applicationScope: scope
        )(.nozzleDiameter(PresetChoice.NozzleDiameter(diameter: "0.6")))

        let state = repository.state.value
        #expect(state.presets == Self.presets)
        #expect(!state.changingPresets)
        #expect(state.problem?.kind == .presetsFailed)
        #expect(state.problem?.detail == "Configuration incompatible")
    }

    @Test func noPresetIsSelectedWhileThePlateIsBusy() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.importing = true })
        let presets = FakePresetManager()

        SelectPresetUseCase(
            presetManager: presets, platePresets: platePresets(FakeInspector(), repository), flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository), repository: repository, applicationScope: scope
        )(.filament(PresetChoice.Filament(preset: ProfileId("PLA"))))

        #expect(presets.choices.isEmpty)
        #expect(!repository.state.value.changingPresets)
    }

    @Test func finishingTheSetupWizardInstallsTheChosenPrintersAndDescribesThePlateOfTheOneSelected() async {
        let repository = FakeRepository(copy(readyState()) { $0.presets = Self.copy(Self.presets) { $0.setupRequired = true } })
        let inspector = FakeInspector()
        let presets = FakePresetManager()
        let applySetup = ApplySetupUseCase(
            presetManager: presets, platePresets: platePresets(inspector, repository), repository: repository, applicationScope: scope
        )

        let outcome = await applySetup(["Creality K2 Plus"], ["Generic PLA @K2 Plus-all"])

        #expect(outcome == .success(PresetsOutcome.Success(presets: Self.presets)))
        #expect(presets.appliedSetup == Pair(["Creality K2 Plus"], ["Generic PLA @K2 Plus-all"]))
        #expect(repository.state.value.profiles == Self.profiles)
        #expect(repository.state.value.plate == Self.plate)
        #expect(inspector.described == [Self.profiles])
    }

    @Test func closingTheSetupWizardInstallsOrcaSlicersDefaultPrinter() async {
        let repository = FakeRepository(copy(readyState()) { $0.presets = Self.copy(Self.presets) { $0.setupRequired = true } })
        let presets = FakePresetManager()

        _ = await ApplySetupUseCase(presetManager: presets, platePresets: platePresets(FakeInspector(), repository), repository: repository, applicationScope: scope)
            .defaults()

        #expect(presets.appliedDefaults)
        #expect(repository.state.value.profiles == Self.profiles)
    }

    @Test func theHeightRangesOfAnObjectAreAddedWhereTheDesktopAppAddsThem() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let add = AddLayerRangeUseCase(repository: repository, editor: RangeDefaultsEditor())

        // ObjectList::layers_editing(): the first range is 0 to 2 mm, with get_default_layer_config().
        let first = await add(Self.cube.mesh)

        #expect(first == LayerRangeId(mesh: Self.cube.mesh, index: 0))
        #expect(try single(repository.state.value.objects).layerRanges.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0)])
        #expect(try single(single(repository.state.value.objects).layerRanges).settings == RangeDefaultsEditor.defaults)

        // add_layer_range_after_current(): after the last one, 2 mm high.
        _ = await add(Self.cube.mesh, first)

        #expect(try single(repository.state.value.objects).layerRanges.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0), Pair(2.0, 4.0)])

        // A range that touches the next one splits it in half.
        _ = await add(Self.cube.mesh, LayerRangeId(mesh: Self.cube.mesh, index: 0))

        #expect(
            try single(repository.state.value.objects).layerRanges.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0), Pair(2.0, 3.0), Pair(3.0, 4.0)]
        )
    }

    @Test func aNewRangeFillsTheGapUpToTheNextOne() async throws {
        let cube = Self.cube.withLayerRanges([LayerRange(bottom: 0.0, top: 2.0), LayerRange(bottom: 5.0, top: 7.0)])
        let repository = FakeRepository(readyState(cube))

        _ = await AddLayerRangeUseCase(repository: repository, editor: RangeDefaultsEditor())(cube.mesh, LayerRangeId(mesh: cube.mesh, index: 0))

        #expect(
            try single(repository.state.value.objects).layerRanges.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0), Pair(2.0, 5.0), Pair(5.0, 7.0)]
        )
    }

    @Test func aRangeSpansOtherHeightsAsTheTwoFieldsTakeThemAndKeepsItsSettings() async throws {
        let settings = ModelSettings(["layer_height": "0.1"])
        let cube = Self.cube.withLayerRanges([LayerRange(bottom: 0.0, top: 2.0, settings: settings), LayerRange(bottom: 4.0, top: 6.0)])
        let repository = FakeRepository(copy(readyState(cube)) { $0.selectedRange = LayerRangeId(mesh: cube.mesh, index: 0) })
        let edit = EditLayerRangeUseCase(repository: repository)

        edit(LayerRangeId(mesh: cube.mesh, index: 0), 1.0, 3.0)

        let moved = try #require(single(repository.state.value.objects).layerRanges.first)
        #expect(Pair(moved.bottom, moved.top) == Pair(1.0, 3.0))
        #expect(moved.settings == settings)

        // A top below the bottom is refused.
        edit(LayerRangeId(mesh: cube.mesh, index: 0), 1.0, 0.5)
        let refused = try #require(single(repository.state.value.objects).layerRanges.first)
        #expect(Pair(refused.bottom, refused.top) == Pair(1.0, 3.0))

        // A bottom past the top lifts the top 0.5 mm above it; the ranges may overlap.
        edit(LayerRangeId(mesh: cube.mesh, index: 0), 4.5, 3.0)
        #expect(try single(repository.state.value.objects).layerRanges.map { Pair($0.bottom, $0.top) } == [Pair(4.0, 6.0), Pair(4.5, 5.0)])
    }

    @Test func copiedRangesJoinAnotherObjectWhichKeepsItsOwnRangeOfTheSameHeightsAndCopyingObjectsForgetsThem() async throws {
        let settings = ModelSettings(["layer_height": "0.1"])
        let cube = Self.cube.withLayerRanges([LayerRange(bottom: 0.0, top: 2.0), LayerRange(bottom: 2.0, top: 4.0), LayerRange(bottom: 6.0, top: 8.0)])
        let other = Self.cube
            .withInstances([PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })])
            .withLayerRanges([LayerRange(bottom: 0.0, top: 2.0, settings: settings)])
        let repository = FakeRepository(readyState(cube, other))
        let copy = CopyLayerRangesUseCase(repository: repository)

        // copy_layers_to_clipboard(): single ranges add up; the "Layers" row takes them all.
        copy(LayerRangeId(mesh: cube.mesh, index: 2))
        copy(LayerRangeId(mesh: cube.mesh, index: 0))
        #expect(repository.state.value.listClipboard?.ranges.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0), Pair(6.0, 8.0)])
        copy.all(cube.mesh)
        #expect(repository.state.value.listClipboard?.ranges.count == 3)

        PasteFromClipboardUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
            PlateInstanceId(mesh: other.mesh)
        )

        let state = repository.state.value
        let pasted = try #require(state.objects.last).layerRanges
        #expect(pasted.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0), Pair(2.0, 4.0), Pair(6.0, 8.0)])
        #expect(try #require(pasted.first).settings == settings)
        #expect(state.selectedInstances == [PlateInstanceId(mesh: other.mesh)])
        #expect(state.canUndo)

        // ObjectList::copy_to_clipboard() of objects resets the list's clipboard.
        CopyToClipboardUseCase(
            inspector: FakeInspector(),
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            removeObjectPart: RemoveObjectPartUseCase(repository: repository),
            editPlateObject: EditPlateObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
            applicationScope: scope
        )
        .objects([PlateInstanceId(mesh: cube.mesh)])
        #expect(repository.state.value.listClipboard == nil)
    }

    @Test func aRowDroppedOnAnotherOfItsPlateOrOfItsKindTakesItsPlace() async throws {
        func cubeWith(_ mesh: String) -> PlateObject {
            Self.cube.withInstances([PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/\(mesh).mesh") })])
        }
        let other = cubeWith("other")
        let third = cubeWith("third")
        let repository = FakeRepository(readyState(Self.cube, other, third))
        let order = ObjectOrderUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)

        // ObjectList::OnDrop() of an object: the objects between move by one.
        order.moveObject(third.mesh, Self.cube.mesh)
        #expect(repository.state.value.objects.map(\.mesh) == [third.mesh, Self.cube.mesh, other.mesh])
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: third.mesh)])
        #expect(repository.state.value.canUndo)

        // can_drop() of volumes: model parts among model parts, modifiers among modifiers.
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/a.mesh"), placement: .identity)
        let modifier = copy(part) {
            $0.type = .modifier
            $0.mesh = ScenePath("/scene/objects/m.mesh")
        }
        let parts = [part, modifier, copy(part) { $0.mesh = ScenePath("/scene/objects/b.mesh") }, copy(modifier) { $0.mesh = ScenePath("/scene/objects/n.mesh") }]
        let built = Self.cube.withParts(parts)
        #expect(built.canMoveVolume(3, 1))
        #expect(built.canMoveVolume(4, 2))
        #expect(!built.canMoveVolume(2, 3))
        #expect(!Self.cube.withParts([modifier]).canMoveVolume(0, 1))

        let volumes = FakeRepository(readyState(built))
        ObjectOrderUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: volumes, applicationScope: scope).moveVolume(built.mesh, 3, 1)
        // Kotlin's substringAfterLast('/').substringBefore('.').
        func name(_ part: ObjectPart) -> String {
            let file = part.mesh.value.split(separator: "/", omittingEmptySubsequences: false).last ?? ""
            return String(file.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        }
        #expect(try single(volumes.state.value.objects).parts.map(name) == ["b", "a", "m", "n"])
        #expect(volumes.state.value.selectedPart == ObjectPartId(mesh: built.mesh, index: 1))
    }

    @Test func arrangingAndOrientingWarnWhenEveryCopyLeftIsOnALockedPlate() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.plates = [PartPlate(locked: true)] })
        let inspector = FakeInspector()
        let place = PlacePlateObjectsUseCase(placeModels: PlaceModelsUseCase(inspector: inspector), repository: repository, applicationScope: scope)

        // ArrangeJob::prepare_all() and OrientJob::prepare_selection(): nothing runs, a warning shows.
        place(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))
        #expect(repository.state.value.problem?.kind == .selectionLockedArrange)
        place(.autoOrient(PlateManipulation.AutoOrient(selected: [Self.cube.mesh])))
        #expect(repository.state.value.problem?.kind == .selectionLockedOrient)
        #expect(!repository.state.value.objects.contains { $0.placing })
    }

    @Test func aRemovedRangeTakesTheSelectionWithItAndTheGCodeNoLongerApplies() async throws {
        let cube = Self.cube.withLayerRanges([LayerRange(bottom: 0.0, top: 2.0), LayerRange(bottom: 2.0, top: 4.0)])
        let repository = FakeRepository(
            copy(readyState(cube)) {
                $0.selectedRange = LayerRangeId(mesh: cube.mesh, index: 1)
                $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
            }
        )

        RemoveLayerRangeUseCase(repository: repository)(LayerRangeId(mesh: cube.mesh, index: 1))

        #expect(try single(repository.state.value.objects).layerRanges.map { Pair($0.bottom, $0.top) } == [Pair(0.0, 2.0)])
        #expect(repository.state.value.selectedRange == nil)
        #expect(repository.state.value.result == nil)
    }

    @Test func theHeightRangesOfAnObjectReachTheSlicerWithIt() async throws {
        let cube = Self.cube.withLayerRanges([LayerRange(bottom: 0.0, top: 2.0, settings: ModelSettings(["layer_height": "0.1"]))])
        let repository = FakeRepository(readyState(cube))
        let engine = FakeEngine()

        slicePlate(engine, repository)()

        #expect(try single(#require(engine.request?.objects)).layerRanges == cube.layerRanges)
    }

    @Test func anObjectPrintsWithTheFilamentItIsGivenAndItsPartsFollowIt() async throws {
        let cube = Self.cube
            .withSettings(ModelSettings(["extruder": "2"]))
            .withParts([
                Self.part,
                copy(Self.part) {
                    $0.type = .modifier
                    $0.settings = ModelSettings(["extruder": "2"])
                },
            ])
        let repository = FakeRepository(copy(twoFilaments(cube)) {
            $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        })

        SetExtruderUseCase(repository: repository)(cube.mesh, 1)

        let printed = try single(repository.state.value.objects)
        #expect(printed.settings.values["extruder"] == "1")
        // set_extruder_for_selected_items(): the parts of the model lose the
        // filament of their own, and a modifier keeps the one it was given.
        #expect(try #require(printed.parts.first).settings.extruderNumber == 0)
        #expect(try #require(printed.parts.last).settings.extruderNumber == 2)
        #expect(repository.state.value.result == nil)
    }

    @Test func aPartPrintsWithItsOwnFilamentAndItsDefaultIsTheOneOfItsObject() async throws {
        let cube = Self.cube.withSettings(ModelSettings(["extruder": "2"])).withParts([Self.part])
        let repository = FakeRepository(twoFilaments(cube))
        let set = SetExtruderUseCase(repository: repository)
        let part = ObjectPartId(mesh: cube.mesh, index: 1)

        set(part, 1)

        #expect(try single(single(repository.state.value.objects).parts).settings.extruderNumber == 1)

        // "default" on a part of the model is the filament of its object.
        set(part, 0)

        #expect(try single(single(repository.state.value.objects).parts).settings.extruderNumber == 2)
    }

    @Test func theObjectsOwnMeshHasARowOfItsOwnOnceTheObjectHasParts() async throws {
        let cube = Self.cube.withSettings(ModelSettings(["extruder": "2"])).withParts([Self.part])
        let repository = FakeRepository(twoFilaments(cube))
        let own = ObjectPartId(mesh: cube.mesh, index: 0)

        SelectObjectPartUseCase(repository: repository)(own)

        #expect(repository.state.value.selectedPart == own)
        #expect(repository.state.value.selectedObjectPart?.mesh == cube.mesh)

        SetExtruderUseCase(repository: repository)(own, 1)

        #expect(try single(repository.state.value.objects).volume.settings.extruderNumber == 1)

        // set_extruder_for_selected_items(): the object's filament takes the
        // one of its own mesh away, as it does the parts'.
        SetExtruderUseCase(repository: repository)(cube.mesh, 2)

        #expect(try single(repository.state.value.objects).volume.settings.extruderNumber == 0)
    }

    @Test func anObjectThatIsItsOwnMeshAloneListsNoVolume() async {
        let repository = FakeRepository(twoFilaments(Self.cube))

        SelectObjectPartUseCase(repository: repository)(ObjectPartId(mesh: Self.cube.mesh, index: 0))

        #expect(repository.state.value.selectedPart == nil)
    }

    @Test func onceItsLastPartGoesTheSettingsOfTheObjectsOwnMeshBecomeTheObjects() async throws {
        let cube = Self.cube
            .withParts([Self.part])
            .withVolume(ObjectVolume(settings: ModelSettings(["extruder": "2", "wall_loops": "5"])))
        let repository = FakeRepository(copy(twoFilaments(cube)) { $0.selectedPart = ObjectPartId(mesh: cube.mesh, index: 0) })
        // Kotlin's files, which the test does not use, are left out.

        RemoveObjectPartUseCase(repository: repository)(ObjectPartId(mesh: cube.mesh, index: 1))

        let removed = try single(repository.state.value.objects)
        #expect(removed.parts.isEmpty)
        // ObjectList::del_subobject_from_object()
        #expect(removed.settings.values == ["extruder": "2", "wall_loops": "5"])
        #expect(removed.volume.settings.values.isEmpty)
        // The row it had is gone with the parts.
        #expect(repository.state.value.selectedPart == nil)
        // Undo can bring the part back, so its mesh stays.
        #expect(repository.state.value.referencedMeshes().contains(Self.part.mesh))
    }

    @Test func theObjectsOwnMeshStaysInTheObject() async throws {
        let cube = Self.cube.withParts([Self.part])
        let repository = FakeRepository(twoFilaments(cube))

        RemoveObjectPartUseCase(repository: repository)(ObjectPartId(mesh: cube.mesh, index: 0))

        #expect(try single(repository.state.value.objects).parts == [Self.part])
    }

    @Test func moreCopiesAreOffsetFromTheLastOneAndTheLastNewCopyIsSelected() async throws {
        let second = PlateInstance(inspection: copy(Self.inspection) { $0.placement = moved(Self.inspection.placement, 17.5) })
        let cube = Self.cube.withInstances(Self.cube.instances + [second])
        let repository = FakeRepository(copy(readyState(cube)) { $0.plate = Self.plate })
        let inspector = FakeInspector()
        let place = placePlateObject(inspector, repository)

        AddPlateInstanceUseCase(repository: repository, placePlateObject: place, selectPlateObject: SelectPlateObjectUseCase(repository: repository))(cube.mesh, 2)

        let copies = try single(repository.state.value.objects).instances
        #expect(copies.count == 4)
        // Plater::increase_instances(): 5% of the 350 mm bed, from the last copy.
        let lastX = second.inspection.placement.columns[12]
        #expect(copies.dropFirst(2).map { $0.inspection.placement.columns[12] } == [lastX + 17.5, lastX + 35.0])
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: cube.mesh, instance: 3)])
    }

    @Test func aCopyLeftOutOfThePrintKeepsTheObjectFromGettingMore() async throws {
        let cube = Self.cube.withInstances([copy(try single(Self.cube.instances)) { $0.printable = false }])
        let repository = FakeRepository(copy(readyState(cube)) { $0.plate = Self.plate })

        AddPlateInstanceUseCase(
            repository: repository,
            placePlateObject: placePlateObject(FakeInspector(), repository),
            selectPlateObject: SelectPlateObjectUseCase(repository: repository)
        )(cube.mesh)

        #expect(try single(repository.state.value.objects).instances.count == 1)
    }

    @Test func removingACopyTakesTheLastOneAndTheNumberOfCopiesIsSetAsAsked() async throws {
        let copies = (0..<3).map { index in
            PlateInstance(inspection: copy(Self.inspection) { $0.placement = moved(Self.inspection.placement, 20.0 * Double(index)) })
        }
        let cube = Self.cube.withInstances(copies)
        let repository = FakeRepository(copy(readyState(cube)) { $0.plate = Self.plate })
        // Kotlin's files, which the test does not use, are left out.
        let delete = DeletePlateObjectUseCase(repository: repository)
        let removeLast = RemoveLastPlateInstancesUseCase(repository: repository, deletePlateObject: delete)
        let add = AddPlateInstanceUseCase(
            repository: repository,
            placePlateObject: placePlateObject(FakeInspector(), repository),
            selectPlateObject: SelectPlateObjectUseCase(repository: repository)
        )
        let setNumber = SetNumberOfInstancesUseCase(repository: repository, addPlateInstance: add, removeLastPlateInstances: removeLast, deletePlateObject: delete)

        // Plater::decrease_instances()
        removeLast(cube.mesh)

        #expect(try single(repository.state.value.objects).instances == Array(copies.prefix(2)))
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: cube.mesh, instance: 1)])

        setNumber(cube.mesh, 5)

        #expect(try single(repository.state.value.objects).instances.count == 5)

        setNumber(cube.mesh, 1)

        #expect(try single(repository.state.value.objects).instances == Array(copies.prefix(1)))

        // None keeps an object of one copy (decrease_instances() needs more than one).
        setNumber(cube.mesh, 0)

        #expect(try single(repository.state.value.objects).instances == Array(copies.prefix(1)))

        // Of several copies, none takes the object off the plate.
        setNumber(cube.mesh, 3)
        setNumber(cube.mesh, 0)

        #expect(repository.state.value.objects.isEmpty)
    }

    @Test func anObjectAndItsVolumesTakeTheNamesTheUserEntersButNotOneAFileNameCannotHold() async throws {
        let file = ImportedModelFile(path: ModelPath("/scene/objects/a-source.mesh"), displayName: "a.step")
        let imported = PlateObject.importedModel(
            PlateObject.ImportedModel(file: file, instances: [PlateInstance(inspection: Self.inspection)], parts: [Self.part], inputName: "a.step")
        )
        let repository = FakeRepository(readyState(imported))
        let rename = RenamePlateItemUseCase(repository: repository)

        rename(imported.mesh, "bracket")
        rename(imported.mesh, "bad/name")
        rename(ObjectPartId(mesh: imported.mesh, index: 0), "body")
        rename(ObjectPartId(mesh: imported.mesh, index: 1), "insert")

        let renamed = try asImportedModel(single(repository.state.value.objects))
        #expect(renamed.file.displayName == "bracket")
        // The G-code is still named after the file (input_filename_base).
        #expect(renamed.inputName == "a.step")
        #expect(renamed.volume.name == "body")
        #expect(try single(renamed.parts).name == "insert")
    }

    @Test func theObjectMenuManipulatesACopyWhereItStands() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()

        placePlateObject(inspector, repository)(PlateInstanceId(mesh: Self.cube.mesh), .mirror(Manipulation.Mirror(axis: .x)))

        #expect(inspector.manipulation == .mirror(Manipulation.Mirror(axis: .x)))
        #expect(try single(inspector.placements) == Self.cube.inspection.placement)
    }

    @Test func aHeightRangePrintsWithItsOwnFilamentAndASupportBlockerTakesNone() async throws {
        let blocker = copy(Self.part) { $0.type = .supportBlocker }
        let cube = Self.cube.withLayerRanges([LayerRange(bottom: 0.0, top: 2.0)]).withParts([blocker])
        let repository = FakeRepository(twoFilaments(cube))
        let set = SetExtruderUseCase(repository: repository)

        set(LayerRangeId(mesh: cube.mesh, index: 0), 2)

        #expect(try single(single(repository.state.value.objects).layerRanges).settings.extruderNumber == 2)

        // The range follows the object again.
        set(LayerRangeId(mesh: cube.mesh, index: 0), 0)

        #expect(try single(single(repository.state.value.objects).layerRanges).settings.extruderNumber == 0)

        // Only a part of the model and a modifier print with a filament of their own.
        set(ObjectPartId(mesh: cube.mesh, index: 1), 2)

        #expect(try single(single(repository.state.value.objects).parts).settings.extruderNumber == 0)
    }

    @Test func aFilamentThePlateDoesNotHaveIsRefused() async throws {
        let repository = FakeRepository(twoFilaments(Self.cube))

        SetExtruderUseCase(repository: repository)(Self.cube.mesh, 3)

        #expect(try single(repository.state.value.objects).settings.extruderNumber == 0)
    }

    @Test func theWipeTowerDraggedAcrossThePlateIsKeptAmongThePlatesSettings() async {
        let tower = WipeTower(shown: true, x: 165.0, y: 250.0, width: 24.0, depth: 24.0, height: 20.0)
        let repository = FakeRepository(
            copy(twoFilaments(Self.cube)) {
                $0.wipeTower = tower
                $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
            }
        )

        MoveWipeTowerUseCase(repository: repository)(40.5, 30.25)

        // apply_wipe_tower(): the corner is written into the project.
        #expect(repository.state.value.plateSettings.values["wipe_tower_x"] == "40.500")
        #expect(repository.state.value.plateSettings.values["wipe_tower_y"] == "30.250")
        // The tower is drawn where it was dropped until the engine answers.
        #expect(repository.state.value.wipeTower.map { Pair($0.x, $0.y) } == Pair(40.5, 30.25))
        // The print changes with the tower, so the G-code no longer applies.
        #expect(repository.state.value.result == nil)
    }

    @Test func aPlateWithoutAWipeTowerKeepsItsSettings() async {
        let repository = FakeRepository(twoFilaments(Self.cube))

        MoveWipeTowerUseCase(repository: repository)(40.0, 30.0)

        #expect(repository.state.value.plateSettings.isEmpty)
    }

    @Test func theFlushingVolumesTheDialogSubmitsAreKeptAmongThePlatesSettings() async {
        let repository = FakeRepository(
            copy(twoFilaments(Self.cube)) {
                $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
            }
        )

        SetFlushVolumesUseCase(repository: repository)([0.0, 280.0, 140.0, 0.0], [1.0])

        // The project keeps the matrix the way OrcaSlicer writes a vector.
        let settings = repository.state.value.plateSettings.values
        #expect(settings["flush_volumes_matrix"] == "0.00,280.00,140.00,0.00")
        #expect(settings["flush_multiplier"] == "1.00")
        // The print changes with them, so the G-code no longer applies.
        #expect(repository.state.value.result == nil)
    }

    @Test func theFlushingVolumesAreDescribedForThePlateAsItStands() async {
        let inspector = FakeInspector()
        let repository = FakeRepository(copy(twoFilaments(Self.cube)) { $0.plateSettings = ModelSettings(["flush_multiplier": "2"]) })

        let outcome = await DescribeFlushVolumesUseCase(inspector: inspector, repository: repository)()

        #expect({ if case .success = outcome { true } else { false } }())
        #expect(inspector.flushPlate == [Self.cube.placed()])
        #expect(inspector.flushSettings?.values["flush_multiplier"] == "2")
    }

    @Test func paintingAnObjectKeepsItsColoursAndDropsTheGCode() async throws {
        let inspector = FakeInspector()
        let sceneFiles = FakeSceneFiles()
        let repository = FakeRepository(
            copy(twoFilaments(Self.cube)) {
                $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
            }
        )
        let paint = PaintObjectUseCase(inspector: inspector, sceneFiles: sceneFiles, repository: repository)

        let opened = await paint.begin(Self.cube.mesh)

        #expect({ if case .success = opened { true } else { false } }())
        // The object is opened with the facets it already carries, and the
        // painted triangles are shown as meshes at once.
        #expect(inspector.paintedFacets == Self.cube.painted)
        #expect(try single(repository.state.value.objects).paintedMeshes == [PaintedMesh(state: 2, mesh: ScenePath("/scene/objects/painted-2.mesh"))])

        let stroke = PaintStroke(origin: Vector3(x: 0.0, y: 0.0, z: 50.0), direction: Vector3(x: 0.0, y: 0.0, z: -1.0), state: 2)
        _ = await paint.stroke(stroke)

        #expect(inspector.stroke == stroke)

        _ = await paint.end()

        // The painted facets stay with the object, so the slicer prints them.
        #expect(try single(repository.state.value.objects).painted == PaintedFacets("painted"))
        #expect(repository.state.value.result == nil)
    }

    @Test func aStrokeWithoutAnOpenPaintingToolIsRefused() async {
        let repository = FakeRepository(twoFilaments(Self.cube))
        let paint = PaintObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository)

        let outcome = await paint.stroke(PaintStroke(origin: Vector3(x: 0.0, y: 0.0, z: 0.0), direction: Vector3(x: 0.0, y: 0.0, z: -1.0), state: 1))

        #expect({ if case .failure = outcome { true } else { false } }())
    }

    @Test func aNewWipeTowerIsKeptWhereThePlateShowsItSoTheSlicerBuildsItThere() async {
        let tower = WipeTower(shown: true, x: 165.0, y: 250.0, width: 24.0, depth: 24.0, height: 20.0, filaments: [1, 2])
        let inspector = FakeInspector(tower: tower)
        let repository = FakeRepository(twoFilaments(Self.cube))

        WipeTowerUpdates(inspector: inspector, repository: repository, applicationScope: scope).start()
        // The collector never ends: Kotlin's Unconfined has run it within start().
        await waitUntil { repository.state.value.wipeTower == tower }

        // set_default_wipe_tower_pos_for_plate(): the position goes into the project.
        #expect(repository.state.value.wipeTower == tower)
        #expect(repository.state.value.plateSettings.values["wipe_tower_x"] == "165.000")
        #expect(repository.state.value.plateSettings.values["wipe_tower_y"] == "250.000")
        scope.cancelAll()
    }

    /// iOS alone: WIPE_TOWER_AUTO_MARGIN (docs/android-bugs.md, 33).
    @Test func aNewWipeTowerStandsAwayFromThePlatesEdge() async {
        let tower = WipeTower(shown: true, x: 4.0, y: 199.0, width: 50.0, depth: 50.0, height: 20.0, brimWidth: 3.0, filaments: [1, 2])
        var plate = Self.plate
        plate.geometry.printableArea = [Point2(x: 0.0, y: 0.0), Point2(x: 256.0, y: 0.0), Point2(x: 256.0, y: 256.0), Point2(x: 0.0, y: 256.0)]
        let described = plate
        let repository = FakeRepository(copy(twoFilaments(Self.cube)) { $0.plate = described })

        WipeTowerUpdates(inspector: FakeInspector(tower: tower), repository: repository, applicationScope: scope).start()
        await waitUntil { repository.state.value.plateSettings.values["wipe_tower_x"] != nil }

        #expect(repository.state.value.plateSettings.values["wipe_tower_x"] == "18.000")
        #expect(repository.state.value.plateSettings.values["wipe_tower_y"] == "188.000")
        scope.cancelAll()
    }

    @Test func aWipeTowerTheUserPlacedKeepsItsPlace() async {
        let tower = WipeTower(shown: true, x: 165.0, y: 250.0, width: 24.0, depth: 24.0, height: 20.0, filaments: [1, 2])
        let placed = ModelSettings(["wipe_tower_x": "40.000", "wipe_tower_y": "30.000"])
        let repository = FakeRepository(copy(twoFilaments(Self.cube)) { $0.plateSettings = placed })

        WipeTowerUpdates(inspector: FakeInspector(tower: tower), repository: repository, applicationScope: scope).start()
        // The collector never ends: Kotlin's Unconfined has run it within start().
        await waitUntil { repository.state.value.wipeTower == tower }

        #expect(repository.state.value.plateSettings == placed)
        scope.cancelAll()
    }

    @Test func anImportedConfigurationReachesTheEngineAndThePresetsFollowIt() async {
        let repository = FakeRepository(readyState())
        let presets = FakePresetManager()
        let files = FakeConfigFiles("/configs/process.json")
        let editor = RecordingSettingsEditor(imported: .success(ConfigTransferOutcome.Success(names: ["Orcinus process"])))

        let outcome = await ImportConfigUseCase(engine: editor, presetManager: presets, configFiles: files, platePresets: platePresets(FakeInspector(), repository))(
            [Self.reference]
        )

        #expect(outcome == .success(ConfigTransferOutcome.Success(names: ["Orcinus process"])))
        #expect(editor.importedPaths == ["/configs/process.json"])
        // The installed presets changed, so the plate was brought to them.
        #expect(repository.state.value.presets == Self.presets)
    }

    @Test func anImportThatMetAPresetOfTheSameNameComesBackWithItAndRunsAgainWithTheAnswer() async {
        let repository = FakeRepository(readyState())
        let files = FakeConfigFiles("/configs/process.json")
        let editor = RecordingSettingsEditor(imported: .overwrite(ConfigTransferOutcome.Overwrite(preset: "Orcinus process", names: [])))
        let importConfig = ImportConfigUseCase(
            engine: editor, presetManager: FakePresetManager(), configFiles: files, platePresets: platePresets(FakeInspector(), repository)
        )

        let asked = await importConfig([Self.reference])

        #expect(asked == .overwrite(ConfigTransferOutcome.Overwrite(preset: "Orcinus process", names: [])))

        let answers: LinkedHashMap<String, ConfigOverwriteAnswer> = ["Orcinus process": .yes]
        _ = await importConfig([Self.reference], answers)

        #expect(editor.importedAnswers == answers)
    }

    @Test func aDocumentThatCannotBeReadIsReportedAndNothingIsImported() async {
        let files = FakeConfigFiles(nil)
        let editor = RecordingSettingsEditor()

        let outcome = await ImportConfigUseCase(
            engine: editor, presetManager: FakePresetManager(), configFiles: files, platePresets: platePresets(FakeInspector(), FakeRepository(readyState()))
        )([Self.reference])

        #expect({ if case .failure = outcome { true } else { false } }())
        #expect(editor.importedPaths.isEmpty)
    }

    @Test func anExportWritesTheEnginesFilesIntoTheFolderTheUserPicked() async {
        let files = FakeConfigFiles(nil, written: 2)
        let editor = RecordingSettingsEditor(exported: .success(ConfigTransferOutcome.Success(names: ["/configs/a.json", "/configs/b.json"])))

        let outcome = await ExportConfigUseCase(engine: editor, configFiles: files)(.printerBundle, ["a printer"], Self.reference)

        #expect(outcome == .success(ConfigTransferOutcome.Success(names: ["/configs/a.json", "/configs/b.json"])))
        #expect(editor.exportedDirectory == "/configs")
        #expect(editor.exportedNames == Pair(ConfigExportKind.printerBundle, ["a printer"]))
        #expect(files.copiedOut == Pair(["/configs/a.json", "/configs/b.json"], Self.reference))
    }

    @Test func anExportThatCouldNotWriteEveryFileSaysSo() async {
        let files = FakeConfigFiles(nil, written: 1)
        let editor = RecordingSettingsEditor(exported: .success(ConfigTransferOutcome.Success(names: ["/configs/a.json", "/configs/b.json"])))

        let outcome = await ExportConfigUseCase(engine: editor, configFiles: files)(.printerBundle, ["a printer"], Self.reference)

        #expect({ if case .failure = outcome { true } else { false } }())
    }

    // Kotlin's helpers stand here, between the tests: see PlateUseCasesTests.swift.

    @Test func theFlushingVolumesTheEngineWorkedOutAgainAreKeptWithThePlateAndAnUnchangedProjectIsLeftAlone() async {
        let repository = FakeRepository(
            copy(twoFilaments(Self.cube)) {
                $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
            }
        )
        let inspector = FakeInspector()
        inspector.flushUpdateOutcome = .success(
            FlushVolumesOutcome.Success(volumes: FlushVolumes(filaments: 2, matrix: [0.0, 575.0, 352.0, 0.0], multipliers: [0.3]), updated: true)
        )

        await UpdateFlushVolumesUseCase(inspector: inspector, repository: repository).update(.colorChanged, 1)

        #expect(inspector.flushUpdate == Pair(FlushVolumesChange.colorChanged, 1))
        let settings = repository.state.value.plateSettings.values
        #expect(settings["flush_volumes_matrix"] == "0.00,575.00,352.00,0.00")
        #expect(settings["flush_multiplier"] == "0.30")
        // The print changes with them.
        #expect(repository.state.value.result == nil)

        inspector.flushUpdateOutcome = .success(FlushVolumesOutcome.Success(volumes: FlushVolumes(filaments: 2, matrix: [0.0, 1.0, 1.0, 0.0]), updated: false))
        await UpdateFlushVolumesUseCase(inspector: inspector, repository: repository).update(.filamentChanged, 0)

        #expect(repository.state.value.plateSettings.values["flush_volumes_matrix"] == "0.00,575.00,352.00,0.00")
    }

    @Test func anotherPrinterWorksEveryFilamentsFlushingVolumesOutAgain() async {
        let repository = FakeRepository(readyState(Self.cube))
        let presets = FakePresetManager(selected: { _ in
            .success(
                PresetsOutcome.Success(presets: Self.copy(Self.presets) { $0.selection = Self.copy(Self.profiles) { $0.printer = ProfileId("other printer") } })
            )
        })
        nonisolated(unsafe) var updated: Pair<FlushVolumesChange, Int>?
        let flush: FlushVolumesUpdater = { change, index in updated = Pair(change, index) }

        SelectPresetUseCase(
            presetManager: presets, platePresets: platePresets(FakeInspector(), repository), flushVolumes: flush,
            settingsTabs: settingsTabs(repository), repository: repository, applicationScope: scope
        )(.printer(PresetChoice.Printer(preset: ProfileId("other printer"))))

        #expect(updated == Pair(FlushVolumesChange.printerChanged, -1))
    }

    @Test func exportAsOneSTLWritesTheObjectIntoTheDocumentPickedThenDeletesWhatTheEngineWrote() async {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let files = FakeSceneFiles()
        let documents = FakeDocuments()

        let exported = await ExportObjectMeshUseCase(inspector: inspector, sceneFiles: files, documents: documents, repository: repository)(
            Self.cube.mesh, .stl, Self.reference
        )

        #expect(exported)
        let written = ScenePath("/scene/objects/import-0-export.stl")
        #expect(inspector.exports == [Triple(0, MeshFormat.stl, written)])
        #expect(documents.copied == [Pair(written.value, Self.reference)])
        #expect(files.importPrefixes == files.deletedImports)
        #expect(repository.state.value.problem == nil)
        // Nothing on the plate changes, so there is nothing to undo.
        #expect(repository.state.value.history.undo.isEmpty)
    }

    @Test func anExportOfThePositivePartsAloneSaysSoAndOneThatCannotBeWrittenFails() async {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        inspector.export = .success(MeshExportOutcome.Success(warning: "negative parts left in"))

        _ = await ExportObjectMeshUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(), repository: repository)(
            Self.cube.mesh, .drc, Self.reference
        )

        #expect(repository.state.value.problem?.kind == .exportWithoutNegativeVolumes)

        let failed = await ExportObjectMeshUseCase(
            inspector: inspector, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(succeeds: false), repository: repository
        )(Self.cube.mesh, .drc, Self.reference)

        #expect(!failed)
        #expect(repository.state.value.problem?.kind == .exportFailed)
    }

    @Test func replace3DFilePutsTheObjectTheEngineWroteInPlaceOfTheOldOneSelectedAsOneStepOfUndo() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let file = ImportedModelFile(path: ModelPath("/imports/new.stl"), displayName: "new.stl")
        let replace = ReplaceObjectVolumeUseCase(
            importModel: ImportModelUseCase(importer: ModelFileImporterOf { _ in .success(ModelImportOutcome.Success(model: file)) }),
            inspector: inspector,
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            applicationScope: scope,
            stepMeshPrompt: StepMeshPrompt(inspector: inspector, preferences: preferences(), repository: repository)
        )

        replace(PlateInstanceId(mesh: Self.cube.mesh), 0, Self.reference)

        #expect(inspector.replacements == [FakeInspector.Replacement(index: 0, volume: 0, source: file.path)])
        let state = repository.state.value
        #expect(!state.editing)
        #expect(state.objects.count == 1)
        let replaced = try single(state.objects)
        #expect(try replaced.mesh == single(Self.loaded.instances).inspection.mesh)
        #expect(state.selectedInstances == [PlateInstanceId(mesh: replaced.mesh)])
        #expect(state.history.undo.map(\.objects) == [[Self.cube]])
    }

    @Test func loadAddsAVolumePerFileIntoTheObjectTheEngineWroteBeforeKeepingThemWhenAFileFailsAsOneStepOfUndo() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        inspector.volumeLoads.append(.success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], selectedVolume: 1)))
        inspector.volumeLoads.append(.failure(ModelLoadOutcome.Failure(message: "broken")))
        let files = [
            ImportedModelFile(path: ModelPath("/imports/a.stl"), displayName: "a.stl"), ImportedModelFile(path: ModelPath("/imports/b.stl"), displayName: "b.stl"),
        ]
        let documents = [ExternalDocumentReference("content://a"), ExternalDocumentReference("content://b")]
        let load = LoadObjectVolumesUseCase(
            importModel: ImportModelUseCase(
                importer: ModelFileImporterOf { reference in .success(ModelImportOutcome.Success(model: files[documents.firstIndex(of: reference)!])) }
            ),
            inspector: inspector,
            sceneFiles: FakeSceneFiles(),
            stepMeshPrompt: StepMeshPrompt(inspector: inspector, preferences: preferences(), repository: repository),
            repository: repository,
            applicationScope: scope
        )

        load(Self.cube.mesh, .modifier, documents)

        // Each file named after itself, the second into the object the first made.
        #expect(inspector.loadedVolumes.map(\.name) == ["a.stl", "b.stl"])
        #expect(inspector.loadedVolumes.map(\.type) == [VolumeType.modifier, VolumeType.modifier])
        #expect(try single(#require(inspector.loadedVolumes.getOrNull(1)).plate).mesh == single(Self.loaded.instances).inspection.mesh)
        let state = repository.state.value
        #expect(!state.editing)
        let loaded = try single(state.objects)
        #expect(try loaded.mesh == single(Self.loaded.instances).inspection.mesh)
        // The new volume is selected; the file that failed says why.
        #expect(state.selectedPart == ObjectPartId(mesh: loaded.mesh, index: 1))
        #expect(state.problem?.kind == .importFailed)
        #expect(state.history.undo.map(\.objects) == [[Self.cube]])
    }

    @Test func reloadFromDiskReadsTheDocumentAVolumesCopyCameFromAgainOrTheFileTheUserPicksForIt() async throws {
        let copy = "/files/imports/a-0/part.stl"
        let model = PlateObject.importedModel(
            PlateObject.ImportedModel(
                file: ImportedModelFile(path: ModelPath(copy), displayName: "part.stl"),
                instances: [PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/part.mesh") })],
                volume: ObjectVolume(inputFile: copy)
            )
        )
        let document = ExternalDocumentReference("content://part")
        let reread = ImportedModelFile(path: ModelPath("/files/imports/b-0/part.stl"), displayName: "part.stl")
        // Kotlin's object : ModelSources and object : DocumentAccess; a local
        // class cannot capture the test's values, so they are given to it.
        final class Sources: ModelSources, @unchecked Sendable {
            private let document: ExternalDocumentReference
            private let copy: String

            init(_ document: ExternalDocumentReference, _ copy: String) {
                self.document = document
                self.copy = copy
            }

            func documentOf(file: String) -> ExternalDocumentReference? { file == copy ? document : nil }

            func record(file: String, document: ExternalDocumentReference) {}

            func isFile(file: String) -> Bool { false }
        }
        final class Documents: DocumentAccess, @unchecked Sendable {
            private let readable: Bool

            init(_ readable: Bool) {
                self.readable = readable
            }

            func keep(document: ExternalDocumentReference, holder: String) {}

            func release(document: ExternalDocumentReference, holder: String) {}

            func describe(document: ExternalDocumentReference) -> DocumentDescription? {
                readable || document.value == "content://picked" ? DocumentDescription(name: "part.stl", modified: 0) : nil
            }

            func open(document: ExternalDocumentReference) -> InputStream? { nil }
        }
        func reloading(readable: Bool) -> (FakeRepository, FakeInspector, ReloadFromDiskUseCase) {
            let repository = FakeRepository(readyState(model))
            let inspector = FakeInspector()
            inspector.reload = .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], failed: ["/files/imports/a-0/lid.stl"]))
            let reload = ReloadFromDiskUseCase(
                importModel: ImportModelUseCase(importer: ModelFileImporterOf { _ in .success(ModelImportOutcome.Success(model: reread)) }),
                sources: Sources(document, copy),
                documents: Documents(readable),
                inspector: inspector,
                sceneFiles: FakeSceneFiles(),
                repository: repository,
                applicationScope: scope
            )
            return (repository, inspector, reload)
        }

        // The document is there: its copy anew stands in for the volume's file.
        let (repository, inspector, reload) = reloading(readable: true)
        reload(model.mesh)
        #expect(inspector.reloads == [FakeInspector.Reload(index: 0, volumes: [0], source: reread.path)])
        let state = repository.state.value
        #expect(!state.editing)
        #expect(try single(state.objects).mesh == single(Self.loaded.instances).inspection.mesh)
        #expect(state.history.undo.map(\.objects) == [[model]])
        // "Error during reload" names the volumes the file had nothing for.
        let notice = try single(state.plateNotices)
        #expect(notice.id == "reload_failed")
        #expect(notice.text.contains { $0.args.joined(separator: ", ").contains("lid.stl") })

        // The app can no longer read it: the user picks the file, of the same name.
        let (asking, askedInspector, askingReload) = reloading(readable: false)
        askingReload(model.mesh)
        #expect(asking.state.value.reloadPrompt == .pickFile(ReloadPrompt.PickFile(name: "part.stl")))
        #expect(askedInspector.reloads.isEmpty)
        askingReload.pick(ExternalDocumentReference("content://picked"))
        // The pick resumes the reload, which Kotlin's Unconfined does within pick().
        await scope.idle()
        #expect(asking.state.value.reloadPrompt == nil)
        #expect(askedInspector.reloads.count == 1)

        // Cancel reloads nothing and leaves Undo alone.
        let (cancelled, cancelledInspector, cancelledReload) = reloading(readable: false)
        cancelledReload(model.mesh)
        cancelledReload.pick(nil)
        await scope.idle()
        #expect(cancelledInspector.reloads.isEmpty)
        #expect(!cancelled.state.value.editing)
        #expect(cancelled.state.value.history.undo.isEmpty)
    }

    @Test func meshBooleanPutsTheResultInTheObjectsPlaceAStepOfUndoEachForTheOperationAndTheDeletedTool() async throws {
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: Self.inspection.placement)
        let cube = Self.cube.withParts([part])
        let repository = FakeRepository(readyState(cube))
        let inspector = FakeInspector()
        let afterOperation = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/boolean-a.mesh") })]
        }
        let afterDelete = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/boolean-b.mesh") })]
            loaded.parts = []
        }
        inspector.booleans.append(.success(ModelLoadOutcome.Success(objects: [afterOperation, afterDelete], notices: [], selectedVolume: 0)))
        inspector.booleans.append(.success(ModelLoadOutcome.Success(objects: [], notices: [])))
        let boolean = MeshBooleanUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)

        #expect(await boolean(PlateInstanceId(mesh: cube.mesh), 0, 1, .union, deleteInput: false).value)
        #expect(inspector.booleanCalls == [FakeInspector.BooleanCall(index: 0, source: 0, tool: 1, operation: .union, deleteInput: false)])
        let state = repository.state.value
        #expect(!state.editing)
        let result = try single(state.objects)
        #expect(result.mesh == ScenePath("/scene/objects/boolean-b.mesh"))
        // "Mesh Boolean" keeps the cube, "Delete part" the object with the tool beside the result.
        #expect(try state.history.undo.map { try single($0.objects).mesh } == [cube.mesh, ScenePath("/scene/objects/boolean-a.mesh")])
        #expect(state.selectedPart == ObjectPartId(mesh: result.mesh, index: 0))

        // An empty result changes nothing and warns.
        #expect(await !boolean(PlateInstanceId(mesh: result.mesh), 0, 1, .difference, deleteInput: true).value)
        #expect(repository.state.value.problem?.kind == .meshBooleanFailed)
        #expect(try single(repository.state.value.objects) == result)
    }

    @Test func undoOfAMeshBooleanOpensTheToolAgainWithTheVolumesItHadPickedAndRedoClosesIt() async throws {
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: Self.inspection.placement)
        let cube = Self.cube.withParts([part])
        let picks = MeshBooleanPicks(
            copy: PlateInstanceId(mesh: cube.mesh),
            operation: .difference,
            selectingTool: true,
            source: 0,
            tool: 1,
            deleteDifference: false,
            deleteIntersection: true
        )
        let repository = FakeRepository(copy(readyState(cube)) { $0.meshBooleanTool = picks })
        let inspector = FakeInspector()
        let afterOperation = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/boolean-a.mesh") })]
        }
        let afterDelete = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/boolean-b.mesh") })]
            loaded.parts = []
        }
        inspector.booleans.append(.success(ModelLoadOutcome.Success(objects: [afterOperation, afterDelete], notices: [], selectedVolume: 0)))
        let history = UndoRedoPlateUseCase(
            repository: repository, placePlateObjects: placePlateObjects(inspector, repository), settingsTabs: settingsTabs(repository), applicationScope: scope
        )

        #expect(
            await MeshBooleanUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
                picks.copy, 0, 1, .difference, deleteInput: true
            ).value
        )
        // The tool closes once the volumes changed.
        SetGizmoOpenUseCase(repository: repository).meshBoolean(nil)

        // "Delete part": the result in the source's place, the tool still beside it, both picked.
        history.undo()
        #expect(repository.state.value.meshBooleanTool == copy(picks) { $0.copy = PlateInstanceId(mesh: ScenePath("/scene/objects/boolean-a.mesh")) })
        #expect(repository.state.value.gizmoRestores == 1)
        // "Mesh Boolean": the volumes as they were, as picked.
        history.undo()
        #expect(repository.state.value.meshBooleanTool == picks)

        history.redo()
        history.redo()
        #expect(repository.state.value.meshBooleanTool == nil)
        #expect(repository.state.value.gizmoRestores == 4)
    }

    @Test func inTheAssemblyViewAPartsMoveIsMeasuredAgainstTheCopysAssembleTransformationAndNothingDrops() async throws {
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: moved(Self.inspection.placement, 5.0))
        let cube = Self.cube.withParts([part])
        let repository = FakeRepository(copy(readyState(cube)) {
            $0.selectedInstances = [PlateInstanceId(mesh: cube.mesh)]
            $0.selectedPart = ObjectPartId(mesh: cube.mesh, index: 1)
        })
        let inspector = FakeInspector()
        let place = PlaceObjectVolumeUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)
        // In the assembly the copy stands turned a quarter about Z: the object's X points along the world's Y.
        let assemble = Transform3(columns: [0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 30.0, 40.0, 50.0, 1.0])

        place.changedInWorld(PlateInstanceId(mesh: cube.mesh), 1, translationTransform(Vector3(x: 0.0, y: 10.0, z: 0.0)), .move, assemble)

        let call = try single(inspector.placeCalls)
        #expect(call.inAssembly)
        #expect(abs(call.matrix.columns[12] - (part.placement.columns[12] + 10.0)) <= 1e-9)
        #expect(abs(call.matrix.columns[13] - part.placement.columns[13]) <= 1e-9)
    }

    @Test func aPartMovedInTheWorldTakesTheMoveInTheObjectsCoordinatesAndTheEnginesObjectKeepsItSelected() async throws {
        // The copy turned a quarter about Z: the object's X points along the world's Y.
        let turned = Transform3(columns: [0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 100.0, 120.0, 10.0, 1.0])
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: moved(Self.inspection.placement, 5.0))
        let cube = Self.cube.withInspection(copy(Self.inspection) { $0.placement = turned }).withParts([part])
        let repository = FakeRepository(copy(readyState(cube)) {
            $0.selectedInstances = [PlateInstanceId(mesh: cube.mesh)]
            $0.selectedPart = ObjectPartId(mesh: cube.mesh, index: 1)
        })
        let inspector = FakeInspector()
        let placed = copy(Self.loaded) { loaded in
            loaded.instances = [
                PlateInstance(
                    inspection: Self.copy(Self.inspection) {
                        $0.mesh = ScenePath("/scene/objects/placed.mesh")
                        $0.placement = turned
                    }
                ),
            ]
        }
        inspector.placedVolume = .success(ModelLoadOutcome.Success(objects: [placed], notices: [], selectedVolume: 1))
        let place = PlaceObjectVolumeUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)

        place.changedInWorld(PlateInstanceId(mesh: cube.mesh), 1, translationTransform(Vector3(x: 0.0, y: 10.0, z: 0.0)), .move)

        // 10 mm along the world's Y is 10 mm along the turned object's X.
        let call = try single(inspector.placeCalls)
        #expect(Pair(call.index, call.volume) == Pair(0, 1))
        #expect(call.manipulation == .move)
        #expect(abs(call.matrix.columns[12] - 15.0) <= 1e-9)
        #expect(abs(call.matrix.columns[13] - 0.0) <= 1e-9)
        #expect(abs(call.matrix.columns[14] - 0.0) <= 1e-9)
        let state = repository.state.value
        #expect(!state.editing)
        #expect(try single(state.objects).mesh == ScenePath("/scene/objects/placed.mesh"))
        #expect(state.selectedInstances == [PlateInstanceId(mesh: ScenePath("/scene/objects/placed.mesh"))])
        #expect(state.selectedPart == ObjectPartId(mesh: ScenePath("/scene/objects/placed.mesh"), index: 1))
        #expect(try state.history.undo.map { try single($0.objects).mesh } == [cube.mesh])

        // A transformation the volume has already asks the engine nothing.
        let placedPart = try #require(single(state.objects).volumeAt(1))
        place(PlateInstanceId(mesh: try single(placed.instances).inspection.mesh), 1, placedPart.placement, .move)
        #expect(inspector.placeCalls.count == 1)
    }

    @Test func copiedProcessSettingsOfAnObjectCarryItsOwnAndThoseOfAPartCarryTheObjectsUnderThem() async {
        let part = ObjectPart(
            shape: "Cube",
            type: .modifier,
            mesh: ScenePath("/scene/objects/part.mesh"),
            placement: Self.inspection.placement,
            settings: ModelSettings(["wall_loops": "5"])
        )
        let cube = Self.cube.withSettings(ModelSettings(["layer_height": "0.1", "wall_loops": "3"])).withParts([part])
        let repository = FakeRepository(readyState(cube))
        let copy = CopyProcessSettingsUseCase(repository: repository)

        copy(.object(SettingsItem.Object(mesh: cube.mesh)))

        #expect(
            repository.state.value.settingsClipboard == SettingsClipboard(kind: .object, settings: ModelSettings(["layer_height": "0.1", "wall_loops": "3"]))
        )

        copy(.volume(SettingsItem.Volume(id: ObjectPartId(mesh: cube.mesh, index: 1))))

        #expect(
            repository.state.value.settingsClipboard == SettingsClipboard(kind: .volume, settings: ModelSettings(["layer_height": "0.1", "wall_loops": "5"]))
        )
    }

    @Test func pastedProcessSettingsAreTheEnginesAsOneStepOfUndoAndOnlyIntoAnItemOfTheSameKind() async throws {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let clipboard = SettingsClipboard(kind: .object, settings: ModelSettings(["wall_loops": "4"]))
        let repository = FakeRepository(copy(readyState(Self.cube, other)) { $0.settingsClipboard = clipboard })
        let editor = PastingEditor(ModelSettings(["wall_loops": "4", "extruder": "1"]))
        let paste = PasteProcessSettingsUseCase(editor: editor, repository: repository, settingsTabs: settingsTabs(repository), applicationScope: scope)

        paste(.volume(SettingsItem.Volume(id: ObjectPartId(mesh: other.mesh, index: 0))))

        #expect(editor.pasted.isEmpty)

        paste(.object(SettingsItem.Object(mesh: other.mesh)))

        #expect(editor.pasted == [Triple<ModelSettings, ModelSettings, ModelSettings?>(clipboard.settings, ModelSettings(), nil)])
        let state = repository.state.value
        #expect(try #require(state.objects.last).settings == ModelSettings(["wall_loops": "4", "extruder": "1"]))
        #expect(try #require(state.objects.first).settings == ModelSettings())
        #expect(state.history.undo.count == 1)
    }

    @Test func aFlushOptionStartsFromTheProcessPresetsValueAndIsTheObjectsOwnOnceSwitchedWithThePrimeTower() async throws {
        let tower = WipeTower(filaments: [1, 2], primeTower: true, flushInto: [.support])
        let repository = FakeRepository(copy(twoFilaments(Self.cube)) { $0.flushing = tower })
        let flush = SetFlushOptionUseCase(repository: repository, settingsTabs: settingsTabs(repository), applicationScope: scope)

        flush(Self.cube.mesh, .support)
        flush(Self.cube.mesh, .infill)

        let settings = try single(repository.state.value.objects).settings
        #expect(settings.values == ["flush_into_support": "0", "flush_into_infill": "1"])
        #expect(try !single(repository.state.value.objects).flushesInto(.support, process: tower.flushInto))
        // The desktop app changes the object's config without a snapshot.
        #expect(repository.state.value.history.undo.isEmpty)

        let off = FakeRepository(copy(twoFilaments(Self.cube)) { $0.flushing = Self.copy(tower) { $0.primeTower = false } })
        SetFlushOptionUseCase(repository: off, settingsTabs: settingsTabs(off), applicationScope: scope)(Self.cube.mesh, .objects)

        #expect(try single(off.state.value.objects).settings == ModelSettings())
    }

    @Test func thePrintableCheckBoxOfAnObjectSwitchesEveryCopyAsOneStepOfUndo() async throws {
        let copies = Self.cube.withInstances([
            PlateInstance(inspection: Self.inspection), PlateInstance(inspection: copy(Self.inspection) { $0.placement = translated(60.0, 0.0, 10.0) }),
        ])
        let repository = FakeRepository(readyState(copies))

        SetPlateObjectPrintableUseCase(repository: repository).all(Self.cube.mesh, false)

        let state = repository.state.value
        #expect(try !single(state.objects).instances.contains { $0.printable })
        #expect(state.history.undo.count == 1)
    }

    @Test func simplifyOpensOnAnObjectOfOneVolumeAndOrcaSlicerRefusesAnObjectOfSeveral() async throws {
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: Self.inspection.placement)
        let parted = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/parted.mesh") }).withParts([part])
        let repository = FakeRepository(readyState(Self.cube, parted))
        let open = OpenSimplifyUseCase(repository: repository)

        open.ofObject(PlateInstanceId(mesh: parted.mesh), wholeObject: false)

        #expect(repository.state.value.simplifyTarget == nil)
        #expect(try single(repository.state.value.plateNotices).id == "simplify_single_part")

        open.ofObject(PlateInstanceId(mesh: Self.cube.mesh), wholeObject: false)

        #expect(repository.state.value.simplifyTarget == ObjectPartId(mesh: Self.cube.mesh, index: 0))
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: Self.cube.mesh)])

        // A part of the object list's own row.
        open.close()
        open.ofVolume(ObjectPartId(mesh: parted.mesh, index: 1))

        #expect(repository.state.value.simplifyTarget == ObjectPartId(mesh: parted.mesh, index: 1))
        #expect(repository.state.value.selectedPart == ObjectPartId(mesh: parted.mesh, index: 1))

        open.refuse()

        #expect(repository.state.value.simplifyTarget == nil)
        #expect(try #require(repository.state.value.plateNotices.last).id == "gizmos_open")
    }

    @Test func aSimplifyPreviewIsTheEnginesMeshInAFileOfItsOwnDroppedWhenItFails() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let files = FakeSceneFiles()
        let preview = PreviewSimplifyUseCase(inspector: inspector, sceneFiles: files, repository: repository)
        let config = SimplifyConfig(useCount: true, decimateRatio: 50)

        let shown = await preview(ObjectPartId(mesh: Self.cube.mesh, index: 0), config)

        #expect(
            shown == SimplifyPreview(
                mesh: ScenePath("/scene/objects/import-0-simplified.mesh"), triangles: 6, original: 12, prefix: ScenePath("/scene/objects/import-0")
            )
        )
        #expect(
            inspector.simplifications == [
                FakeInspector.Simplification(index: 0, volume: 0, config: config, path: ScenePath("/scene/objects/import-0-simplified.mesh")),
            ]
        )
        #expect(files.deletedImports.isEmpty)

        inspector.simplified = .failure(SimplifyOutcome.Failure(message: "no"))
        #expect(await preview(ObjectPartId(mesh: Self.cube.mesh, index: 0), config) == nil)
        #expect(files.deletedImports == [ScenePath("/scene/objects/import-1")])

        preview.discard(try #require(shown))
        #expect(try #require(files.deletedImports.last) == ScenePath("/scene/objects/import-0"))
    }

    @Test func appliedSimplificationReplacesTheObjectAsOneStepOfUndoKeepsItSelectedAndClosesTheGizmo() async throws {
        let repository = FakeRepository(copy(readyState(Self.cube)) {
            $0.simplifyTarget = ObjectPartId(mesh: Self.cube.mesh, index: 0)
            $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh)]
        })
        let inspector = FakeInspector()
        let config = SimplifyConfig(maxError: 0.1)

        ApplySimplifyUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
            ObjectPartId(mesh: Self.cube.mesh, index: 0),
            config
        )

        #expect(try single(inspector.appliedSimplifications).config == config)
        let state = repository.state.value
        #expect(!state.editing)
        #expect(state.simplifyTarget == nil)
        let simplified = try single(state.objects)
        #expect(state.selectedInstances == [PlateInstanceId(mesh: simplified.mesh)])
        #expect(state.history.undo.map(\.objects) == [[Self.cube]])
    }

    @Test func aCtrlClickAddsAVolumeOfTheSelectedOnesObjectAndSeveralGoAsOneStepOfUndo() async throws {
        let second = copy(Self.part) { $0.mesh = ScenePath("/scene/objects/second.mesh") }
        let cube = Self.cube.withParts([Self.part, second])
        let repository = FakeRepository(twoFilaments(cube))
        let select = SelectObjectPartUseCase(repository: repository)

        select(ObjectPartId(mesh: cube.mesh, index: 1))
        select.toggle(ObjectPartId(mesh: cube.mesh, index: 2))

        #expect(repository.state.value.selectedParts() == [ObjectPartId(mesh: cube.mesh, index: 1), ObjectPartId(mesh: cube.mesh, index: 2)])

        // A plain tap selects one volume alone again.
        select(ObjectPartId(mesh: cube.mesh, index: 2))
        #expect(repository.state.value.selectedParts() == [ObjectPartId(mesh: cube.mesh, index: 2)])

        select.toggle(ObjectPartId(mesh: cube.mesh, index: 1))
        let removed = RemoveObjectPartUseCase(repository: repository).all(repository.state.value.selectedParts())

        #expect(!removed.ownVolume)
        let state = repository.state.value
        #expect(try single(state.objects).parts.isEmpty)
        #expect(state.history.undo.count == 1)
        #expect(state.selectedParts().isEmpty)
    }

    @Test func severalVolumesKeepASolidPartOfTheirObjectAndChangeTypeTogetherOtherwise() async throws {
        let modifier = copy(Self.part) {
            $0.mesh = ScenePath("/scene/objects/modifier.mesh")
            $0.type = .modifier
        }
        let cube = Self.cube.withParts([Self.part, modifier])
        let repository = FakeRepository(readyState(cube))
        let inspector = FakeInspector()
        let change = ChangeVolumeTypeUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)

        // Volumes 0 and 1 are every solid part of the object.
        change.all([ObjectPartId(mesh: cube.mesh, index: 0), ObjectPartId(mesh: cube.mesh, index: 1)], .negative)

        #expect(inspector.typeChanges.isEmpty)
        #expect(try single(repository.state.value.plateNotices).id == "last_solid_part")

        change.all([ObjectPartId(mesh: cube.mesh, index: 1), ObjectPartId(mesh: cube.mesh, index: 2)], .negative)

        // The part goes before the modifier, which then sorts in after it.
        #expect(inspector.typeChanges == [Triple(0, 1, VolumeType.negative), Triple(0, 2, VolumeType.negative)])
        let state = repository.state.value
        #expect(state.history.undo.count == 1)
        #expect(!state.editing)
        // Both are selected where the sorting put them (the fake engine writes its own object).
        #expect(state.selectedPartGroup.count == 2)
    }

    @Test func preciseSeamKeepsTheSubtypeOfItsModifiersAndTheVolumesThatJoinItSortInAfterThem() async {
        func part(_ mesh: String, _ type: VolumeType) -> ObjectPart {
            copy(Self.part) {
                $0.mesh = ScenePath("/scene/objects/\(mesh).mesh")
                $0.type = type
            }
        }
        let modifier = part("modifier", .modifier)
        let left = part("left", .preciseSeamLeft)
        let enforced = part("enforced", .preciseSeamEnforced)
        let cube = Self.cube.withParts([Self.part, modifier, left, enforced])
        let inspector = FakeInspector()
        let change = ChangeVolumeTypeUseCase(
            inspector: inspector, sceneFiles: FakeSceneFiles(), repository: FakeRepository(readyState(cube)), applicationScope: scope
        )

        // "Change type" > "Precise Seam" of Precise Seam modifiers alone changes nothing.
        change.all([ObjectPartId(mesh: cube.mesh, index: 3), ObjectPartId(mesh: cube.mesh, index: 4)], .preciseSeamCenter)
        #expect(inspector.typeChanges.isEmpty)

        // The part and the modifier become Seam Centers, each moved to the end
        // of the strong group in turn; the Seam Left keeps its subtype.
        change.all((1...3).map { ObjectPartId(mesh: cube.mesh, index: $0) }, .preciseSeamCenter)
        #expect(inspector.typeChanges == [Triple(0, 1, VolumeType.preciseSeamCenter), Triple(0, 1, VolumeType.preciseSeamCenter)])

        // "Precise Seam Type" sets the subtype as picked: the Seam Left becomes a
        // Seam Center; the weak Seam Enforced moves to the end of the strong group.
        let subtypes = FakeInspector()
        ChangeVolumeTypeUseCase(
            inspector: subtypes, sceneFiles: FakeSceneFiles(), repository: FakeRepository(readyState(cube)), applicationScope: scope
        ).all([ObjectPartId(mesh: cube.mesh, index: 3), ObjectPartId(mesh: cube.mesh, index: 4)], .preciseSeamCenter, preserveSubtype: false)
        #expect(subtypes.typeChanges == [Triple(0, 3, VolumeType.preciseSeamCenter), Triple(0, 4, VolumeType.preciseSeamCenter)])

        // can_drop(): a Precise Seam modifier moves within its strong or weak group alone.
        #expect(cube.withParts([Self.part, left, copy(left) { $0.type = .preciseSeamRight }]).canMoveVolume(3, 2))
        #expect(!cube.canMoveVolume(4, 3))
        #expect(!cube.canMoveVolume(3, 2))
    }

    @Test func aVolumeChangesTypeAsOneStepOfUndoAndTheListSelectsItWhereTheSortingPutIt() async throws {
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: Self.inspection.placement)
        let parted = Self.cube.withParts([part])
        let repository = FakeRepository(readyState(parted))
        let inspector = FakeInspector()

        ChangeVolumeTypeUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
            ObjectPartId(mesh: parted.mesh, index: 1),
            .modifier
        )

        #expect(inspector.typeChanges == [Triple(0, 1, VolumeType.modifier)])
        let state = repository.state.value
        let changed = try single(state.objects)
        #expect(state.selectedPart == ObjectPartId(mesh: changed.mesh, index: 2))
        #expect(state.history.undo.count == 1)

        // A volume already of that type is left alone.
        ChangeVolumeTypeUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
            ObjectPartId(mesh: changed.mesh, index: 0),
            .part
        )
        #expect(inspector.typeChanges.count == 1)
    }

    @Test func replaceAllTakesTheFilesOfTheSameNamesFromTheFolderAStepOfUndoEachAndSaysWhatItDid() async throws {
        let wheel = ObjectPart(
            shape: "",
            type: .part,
            mesh: ScenePath("/scene/objects/wheel.mesh"),
            placement: Self.inspection.placement,
            name: "wheel",
            inputFile: "/imports/wheel.stl"
        )
        let body = Self.cube.withVolume(ObjectVolume(name: "body", inputFile: "/imports/body.stl")).withParts([wheel])
        let repository = FakeRepository(readyState(body))
        let inspector = FakeInspector()
        // Kotlin's object : DocumentFolders.
        final class Folders: DocumentFolders, @unchecked Sendable {
            func find(folder: ExternalDocumentReference, name: String) async -> ExternalDocumentReference? {
                name == "wheel.stl" ? ExternalDocumentReference("content://models/\(name)") : nil
            }

            func displayName(folder: ExternalDocumentReference) async -> String { "Models" }
        }
        let folders = Folders()
        let file = ImportedModelFile(path: ModelPath("/imports/wheel.stl"), displayName: "wheel.stl")
        let importModel = ImportModelUseCase(importer: ModelFileImporterOf { _ in .success(ModelImportOutcome.Success(model: file)) })

        ReplaceAllVolumesUseCase(
            importModel: importModel, folders: folders, inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope,
            stepMeshPrompt: StepMeshPrompt(inspector: inspector, preferences: preferences(), repository: repository)
        )(
            PlateInstanceId(mesh: body.mesh),
            ExternalDocumentReference("content://models")
        )

        #expect(inspector.replacements == [FakeInspector.Replacement(index: 0, volume: 1, source: file.path)])
        let state = repository.state.value
        #expect(!state.editing)
        #expect(state.history.undo.count == 1)
        let notice = try single(state.plateNotices)
        #expect(notice.id == "replaced_volumes")
        #expect(
            notice.text.map(\.msgid) == ["Replaced with 3D files from directory:\n", "%s", "✖ Skipped %s: file does not exist.\n", "✔ Replaced %s.\n"]
        )
        #expect(notice.text.getOrNull(2)?.args == ["body"])
        #expect(notice.text.getOrNull(3)?.args == ["wheel"])
    }

    @Test func theLayerSliderKeepsOneCodePerLayerAndGCodeOfTheUsersOwnTakesTheLayersPlace() async {
        let result = PlateSliceResult(
            jobId: SliceJobId("done"), objects: [Self.cube], gcode: OutputPath("/gcode/done.gcode"), statistics: Self.statistics,
            layerGcodeRules: LayerGcodeRules(hasTemplate: false)
        )
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.result = result })
        let edit = EditLayerGcodesUseCase(repository: repository)

        edit.add(2.0, .pausePrint)
        // IMSlider::add_code_as_tick(): a layer with a code takes no other one.
        edit.add(2.0, .pausePrint)
        // No template in the printer, no filament to change to.
        edit.add(4.0, .template)
        edit.add(4.0, .toolChange, 2)

        #expect(repository.state.value.layerGcodes == [LayerGcode(printZ: 2.0, type: .pausePrint)])

        edit.addCustom(2.0, "M117 hi")
        #expect(repository.state.value.layerGcodes == [LayerGcode(printZ: 2.0, type: .custom, extra: "M117 hi")])

        edit.delete(2.0)
        #expect(repository.state.value.layerGcodes.isEmpty)

        // A print by object offers no codes at all.
        let sequential = FakeRepository(copy(readyState(Self.cube)) { $0.result = Self.copy(result) { $0.layerGcodeRules = LayerGcodeRules(sequential: true) } })
        EditLayerGcodesUseCase(repository: sequential).add(2.0, .pausePrint)
        #expect(sequential.state.value.layerGcodes.isEmpty)
    }

    @Test func aSliceKeepsThePAPatternsCodesAndDropsTheOnesPastTheTopOrAcrossAVaseChange() async {
        let pause = LayerGcode(printZ: 2.0, type: .pausePrint)
        let high = LayerGcode(printZ: 30.0, type: .pausePrint)
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.layerGcodes = [pause, high] })
        var rules = LayerGcodeRules(topZ: 20.0)
        var pattern: [LayerGcode]?
        let engine = FakeEngine(outcome: {
            .success(
                SliceOutcome.Success(
                    jobId: $0.jobId, gcodePath: OutputPath("/gcode/out.gcode"), statistics: Self.statistics, layerGcodeRules: rules, patternGcodes: pattern
                )
            )
        })

        // Preview::check_layers_slider_values()
        slicePlate(engine, repository)()
        #expect(repository.state.value.layerGcodes == [pause])

        // IMSlider::SetTicksValues(): a print that became a spiral vase keeps no codes.
        rules = LayerGcodeRules(spiralVase: true, topZ: 20.0)
        slicePlate(engine, repository)()
        #expect(repository.state.value.layerGcodes.isEmpty)

        // Plater::_calib_pa_pattern_gen_gcode(): the pattern's codes stay with the plate, and the result matches them.
        let codes = [LayerGcode(printZ: 0.2, type: .custom, extra: "G1 X1"), LayerGcode(printZ: 0.4, type: .custom, extra: "G1 X2")]
        pattern = codes
        slicePlate(engine, repository)()
        #expect(repository.state.value.layerGcodes == codes)
        #expect(repository.state.value.result?.layerGcodes == codes)
    }
}
