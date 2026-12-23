// Port of :domain PlateUseCasesTest.kt of the Android version: its tests 100
// to 123, from "painting is one step of Undo once the tool closes…" to "a
// transfer the engine refuses is reported…". Tests 62 to 99 are in
// PlateUseCasesTests+Part2a.swift.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import StorageAPI
import Testing

extension PlateUseCasesTests {
    @Test func paintingIsOneStepOfUndoOnceTheToolClosesWithTheObjectPaintedOtherwise() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let paint = PaintObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository)

        _ = await paint.begin(Self.cube.mesh)
        #expect(!repository.state.value.canUndo)
        _ = await paint.stroke(PaintStroke(origin: Vector3(x: 0.0, y: 0.0, z: 50.0), direction: Vector3(x: 0.0, y: 0.0, z: -1.0), state: 2))
        _ = await paint.end()

        let state = repository.state.value
        #expect(state.history.beforeTool == nil)
        let before = try single(single(state.history.undo).objects)
        #expect(before.painted == Self.cube.painted)
        #expect(try single(state.objects).painted == PaintedFacets("painted"))
    }

    @Test func remappingFilamentsMovesTheModelPartsOwnFilamentsTooAStepOfUndoOnceTheToolCloses() async throws {
        let part = ObjectPart(
            shape: "Cube",
            type: .part,
            mesh: ScenePath("/scene/objects/part.mesh"),
            placement: Self.inspection.placement,
            settings: ModelSettings(["extruder": "2"])
        )
        let cube = Self.cube.withParts([part])
        let repository = FakeRepository(readyState(cube))
        let inspector = FakeInspector()
        inspector.ended = PaintedSurface(facets: cube.painted, partFacets: [part.painted])
        let paint = PaintObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository)

        _ = await paint.begin(cube.mesh)
        // Filament 1 becomes 3, filament 2 becomes 1.
        _ = await paint.remap([2, 0])

        #expect(inspector.remaps == [[2, 0]])
        let remapped = try single(repository.state.value.objects)
        // The cube's own mesh follows the object (no filament counts as 1), which takes 3; the part's own 2 becomes 1.
        #expect(remapped.settings.extruderNumber == 3)
        #expect(remapped.volume.settings.extruderNumber == 0)
        #expect(try single(remapped.parts).settings.extruderNumber == 1)
        _ = await paint.end()
        #expect(try repository.state.value.history.undo.map { try single($0.objects) } == [cube])
    }

    @Test func aPaintedPartKeepsItsFacetsAndItsPaintIsDrawnOnIt() async throws {
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: Self.inspection.placement)
        let cube = Self.cube.withParts([part])
        let repository = FakeRepository(readyState(cube))
        let inspector = FakeInspector()
        inspector.paintedVolume = 1
        inspector.ended = PaintedSurface(facets: cube.painted, partFacets: [PaintedFacets("part painted")])
        let paint = PaintObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository)

        _ = await paint.begin(cube.mesh)
        _ = await paint.stroke(PaintStroke(origin: Vector3(x: 0.0, y: 0.0, z: 50.0), direction: Vector3(x: 0.0, y: 0.0, z: -1.0), state: 2))
        #expect(try single(repository.state.value.objects).paintedMeshes.map(\.volume) == [1])
        _ = await paint.end()

        let painted = try single(repository.state.value.objects)
        #expect(painted.painted == cube.painted)
        #expect(try single(painted.parts).painted == PaintedFacets("part painted"))
        #expect(try repository.state.value.history.undo.map { try single($0.objects) } == [cube])
    }

    @Test func supportPaintingShowsItsPaintWhileItIsOpenAndLeavesTheColoursShownOnceItCloses() async throws {
        let colours = [PaintedMesh(state: 2, mesh: ScenePath("/scene/objects/colour-2.mesh"))]
        let repository = FakeRepository(readyState(Self.cube.withPainted(PaintedFacets("colour"), colours)))
        let inspector = FakeInspector()
        let paint = PaintObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository)

        _ = await paint.begin(Self.cube.mesh, .supports)
        #expect(inspector.paintKind == .supports)
        // The engine takes the paint of every kind and paints the supports' own.
        #expect(inspector.paintedFacets == PaintedFacets("colour"))
        _ = await paint.stroke(PaintStroke(origin: Vector3(x: 0.0, y: 0.0, z: -50.0), direction: Vector3(x: 0.0, y: 0.0, z: 1.0), state: PaintState.blocker))
        #expect(inspector.stroke?.state == PaintState.blocker)
        #expect(try single(repository.state.value.objects).paintedMeshes.map(\.kind) == [.supports])
        _ = await paint.end()

        let painted = try single(repository.state.value.objects)
        #expect(painted.painted == PaintedFacets("painted"))
        #expect(painted.paintedMeshes == colours)
        #expect(repository.state.value.history.beforeTool == nil)
    }

    @Test func thePaintingToolUndoesAStrokeWithItsOwnStackAndShowsWhatIsLeft() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let paint = PaintObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository)

        _ = await paint.begin(Self.cube.mesh)
        _ = await paint.stroke(
            PaintStroke(origin: Vector3(x: 0.0, y: 0.0, z: 50.0), direction: Vector3(x: 0.0, y: 0.0, z: -1.0), state: 2, startsStroke: true)
        )
        #expect(inspector.stroke?.startsStroke == true)
        let undone = await paint.undo()

        #expect(inspector.undone == 1)
        #expect(try asSuccess(undone).surface.canRedo)
        #expect(try single(repository.state.value.objects).paintedMeshes.isEmpty)
    }

    @Test func aHandyModelOfTwoFilesLoadsBothAsOneStepOfUndoSelectsBothAndArrangesThePlate() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        inspector.load = { [unowned inspector] _ in
            let mesh = ScenePath("/scene/objects/handy-\(inspector.loads.count).mesh")
            return .success(
                ModelLoadOutcome.Success(
                    objects: [Self.copy(Self.loaded) { loaded in loaded.instances = [PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = mesh })] }],
                    notices: []
                )
            )
        }

        addModel(repository, .failure(ModelImportOutcome.Failure(code: .emptyFile, message: "")), inspector, FakeSceneFiles()).handy(.orcaCube)

        let state = repository.state.value
        #expect(
            inspector.loads.map(\.source) == [ModelPath("/resources/handy_models/OrcaCube_v2.drc"), ModelPath("/resources/handy_models/OrcaPlug_v2.drc")]
        )
        #expect(state.objects.count == 2)
        #expect(state.selectedInstances == state.objects.allCopies())
        // "Import Object" once, then "Arrange".
        #expect(state.history.undo.map(\.objects.count) == [0, 2])
        #expect(!state.importing)
        #expect(inspector.plateManipulation == .arrangePlate(PlateManipulation.ArrangePlate(settings: state.arrangeSettings, plateSettings: Self.onePlate)))
        #expect(try asImportedModel(state.objects.first).inputName == "OrcaCube_v2.drc")
    }

    @Test func aHandyModels3MFFileLoadsItsGeometryAloneAsLoadFilesWithLoadModelDoes() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()

        addModel(repository, .failure(ModelImportOutcome.Failure(code: .emptyFile, message: "")), inspector, FakeSceneFiles()).handy(.orcaslicedCombo)

        #expect(try #require(inspector.loads.first).source == ModelPath("/resources/handy_models/OrcaSliced.3mf"))
        #expect(inspector.loads.allSatisfy { $0.load == .geometry && !$0.chosen })
        #expect(inspector.loads.count == 3)
        #expect(!repository.state.value.importing)
    }

    @Test func orcaStringHellSuggestsTheTopSurfaceThresholdAndYesSetsItTo0() async throws {
        let process = PresetSettings(
            kind: .print,
            preset: "process",
            label: "process",
            dirty: false,
            isDefault: false,
            isSystem: true,
            hasParent: true,
            canDelete: false,
            mode: .simple,
            pages: [],
            activePage: "",
            settings: [
                SettingState(id: "only_one_wall_top", key: "only_one_wall_top", value: "1", modified: false, system: true, enabled: true, visible: true),
                SettingState(id: "min_width_top_surface", key: "min_width_top_surface", value: "300%", modified: false, system: true, enabled: true, visible: true),
            ],
            saveName: "process",
            saveNameCopySuffix: true
        )
        let ready = readyState()
        let repository = FakeRepository(
            copy(ready) {
                $0.settingsTabs = ready.settingsTabs.merging(
                    [.print: SettingsTabState(kind: .print, tab: SettingsTab(kind: .print, definitions: [:]), settings: process)]
                )
            }
        )
        let inspector = FakeInspector()
        let editor = ChangeRecordingEditor()
        let add = addModel(repository, .failure(ModelImportOutcome.Failure(code: .emptyFile, message: "")), inspector, FakeSceneFiles())

        add.handy(.orcaStringHell)

        #expect(repository.state.value.plateQuestion?.request == .topSurfaceSuggestion)
        #expect(try single(#require(repository.state.value.plateQuestion).question.title).msgid == "Suggestion")

        let tabs = PresetSettingsTabs(editor: editor, presetManager: FakePresetManager(), flushVolumes: Self.noFlushUpdates, repository: repository, applicationScope: scope)
        AnswerPlateQuestionUseCase(
            repository: repository,
            addModelToPlate: add,
            editPlateObject: EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
            settingsTabs: tabs,
            deletePlateObject: DeletePlateObjectUseCase(repository: repository),
            copyToClipboard: CopyToClipboardUseCase(
                inspector: inspector,
                sceneFiles: FakeSceneFiles(),
                repository: repository,
                removeObjectPart: RemoveObjectPartUseCase(repository: repository),
                editPlateObject: EditPlateObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
                applicationScope: scope
            ),
            invalidateCutInfo: InvalidateCutInfoUseCase(repository: repository),
            cutConnectors: CutConnectorsUseCase(repository: repository, invalidateCutInfo: InvalidateCutInfoUseCase(repository: repository))
        )(true)

        #expect(repository.state.value.plateQuestion == nil)
        #expect(editor.changes == [Triple(PresetKind.print, "min_width_top_surface", "0")])
    }

    @Test func aPrimitiveJoinsThePlateAsAnObjectNamedAsTheShapeSelectedOneStepOfUndo() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()

        AddPrimitiveUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)("Cylinder", "Цилиндр")

        #expect(inspector.primitives == [Pair("Cylinder", "Цилиндр")])
        let state = repository.state.value
        #expect(state.objects.count == 2)
        #expect(try asImportedModel(state.objects.last).inputName == "Цилиндр")
        #expect(try state.selectedInstances == [#require(state.objects.last)].allCopies())
        #expect(state.history.undo.map(\.objects) == [[Self.cube]])
        #expect(!state.importing)
    }

    @Test func aPrimitiveAndAPartTakeTheSizeChosenForThemWhichThePartKeeps() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        inspector.addedPart = .success(ModelInspectionOutcome.Success(inspection: Self.inspection))

        AddPrimitiveUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
            "Cube", "Cube", [10.0, 20.0, 30.0]
        )
        AddObjectPartUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(
            Self.inspection.mesh, "Torus", .modifier, "", [15.0, 5.0]
        )

        #expect(inspector.primitiveSizes == [[10.0, 20.0, 30.0]])
        #expect(inspector.partSizes == [[15.0, 5.0]])
        #expect(try single(#require(repository.state.value.objects.first).parts).shapeSize == [15.0, 5.0])
    }

    @Test func theCalibrationCubeIsLoadedByTheEngine() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()

        AddCalibrationCubeToPlateUseCase(
            inspectModel: InspectModelUseCase(inspector: inspector),
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            applicationScope: scope
        )()

        #expect(try single(inspector.inspected) == .builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm)))
        #expect(inspector.plate.isEmpty)
        try assertIsCube(single(repository.state.value.objects))
    }

    @Test func aFailedImportKeepsThePlateAndReportsTheProblem() async {
        let repository = FakeRepository(readyState(Self.cube))
        let files = FakeSceneFiles()

        addModel(repository, .failure(ModelImportOutcome.Failure(code: .emptyFile, message: "empty")), FakeInspector(), files)(Self.reference)

        let state = repository.state.value
        #expect(!state.importing)
        #expect(state.objects == [Self.cube])
        #expect(state.problem?.kind == .importFailed)
        #expect(state.problem?.detail == "empty")
        #expect(files.importPrefixes.isEmpty)
    }

    @Test func aModelOrcaCannotLoadKeepsThePlateAndLeavesNoMeshBehind() async {
        let repository = FakeRepository(readyState(Self.cube))
        let file = ImportedModelFile(path: ModelPath("/imports/broken.stl"), displayName: "broken.stl")
        let files = FakeSceneFiles()
        let inspector = FakeInspector()
        inspector.load = { _ in .failure(ModelLoadOutcome.Failure(message: "no facets")) }

        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, files)(Self.reference)

        let state = repository.state.value
        #expect(!state.importing)
        #expect(state.objects == [Self.cube])
        #expect(state.problem?.detail == "no facets")
        #expect(files.deletedImports == files.importPrefixes)
    }

    @Test func nothingIsLoadedWhileThePlateIsBusy() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.slicing = PlateSlicing(jobId: SliceJobId("job")) })
        let inspector = FakeInspector()

        AddCalibrationCubeToPlateUseCase(
            inspectModel: InspectModelUseCase(inspector: inspector),
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            applicationScope: scope
        )()

        #expect(inspector.inspected.isEmpty)
    }

    @Test func aStartedEngineReportsThePresetsItRemembersAndDescribesThePlateOfTheirPrinter() async {
        let repository = FakeRepository(PlateState())
        let files = FakeSceneFiles()
        let inspector = FakeInspector()

        await startEngine(FakeEngine(), FakePresetManager(), inspector, repository, files)()

        let state = repository.state.value
        #expect(state.engine.availability == .ready)
        #expect(state.presets == Self.presets)
        #expect(state.profiles == Self.profiles)
        #expect(state.plate == Self.plate)
        #expect(inspector.described == [Self.profiles])
        #expect(files.clearedObjects)
    }

    @Test func thePlateOfTheLastRunIsShownWhileTheEngineStartsAndDescribedAgainWhenItIsReady() async {
        let repository = FakeRepository(PlateState())
        let inspector = FakeInspector()
        let cache = FakePlateCache(CachedPlate(printer: Self.profiles.printer.value, description: Self.plate))

        await startEngine(
            FakeEngine(),
            FakePresetManager(),
            inspector,
            repository,
            cache: cache,
            onStarting: {
                // The engine has not answered yet: the view already has a plate.
                let starting = repository.state.value
                #expect(starting.plate == Self.plate)
                #expect(starting.plateFromCache)
                #expect(inspector.described.isEmpty)
            }
        )()

        let state = repository.state.value
        #expect(state.plate == Self.plate)
        #expect(!state.plateFromCache)
        // The engine describes the plate of its own presets, and it is kept for the next run.
        #expect(inspector.described == [Self.profiles])
        #expect(cache.written == Pair(Self.profiles.printer.value, Self.plate))
    }

    @Test func aStartedEngineWithoutAPrinterSetUpLeavesThePlateForTheSetupWizard() async {
        let repository = FakeRepository(PlateState())
        let inspector = FakeInspector()
        let presets = FakePresetManager(presets: .success(PresetsOutcome.Success(presets: copy(Self.presets) { $0.setupRequired = true })))

        await startEngine(FakeEngine(), presets, inspector, repository)()

        let state = repository.state.value
        #expect(state.presets?.setupRequired == true)
        #expect(state.profiles == nil)
        #expect(state.plate == nil)
        #expect(inspector.described.isEmpty)
        #expect(!state.canSlice)
    }

    @Test func anEngineThatCannotStartIsReportedAsUnavailable() async {
        let repository = FakeRepository(PlateState())
        let engine = FakeEngine(status: EngineStatus(version: EngineVersion("orca"), ready: false, message: "no profiles"))

        await startEngine(engine, FakePresetManager(), FakeInspector(), repository)()

        let state = repository.state.value
        #expect(state.engine.availability == .unavailable)
        #expect(state.problem?.kind == .engineUnavailable)
        #expect(state.problem?.detail == "no profiles")
        #expect(state.presets == nil)
        #expect(state.plate == nil)
    }

    @Test func theQuestionsOfAPresetChoiceAreAnsweredInTurnAndCancelGoesOnForADependentPresetTheNewOneKeeps() async {
        let repository = FakeRepository(readyState(Self.cube))
        // Kotlin's `object : PresetManager by FakePresetManager()`, which keeps what it was asked with.
        final class Asking: PresetManagerBy, @unchecked Sendable {
            var asked: [[PresetChangeAnswer]] = []

            override func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome {
                asked.append(answers)
                // Tab::select_preset(): the process left behind, then the filament that depends on it.
                return switch answers.count {
                case 0:
                    .unsavedChanges(
                        PresetsOutcome.UnsavedChanges(
                            presets: PlateUseCasesTests.presets,
                            kind: .print,
                            changes: [],
                            canTransfer: true,
                            saveName: "process",
                            saveNameCopySuffix: false
                        )
                    )
                case 1:
                    .unsavedChanges(
                        PresetsOutcome.UnsavedChanges(
                            presets: PlateUseCasesTests.presets,
                            kind: .filament,
                            changes: [],
                            canTransfer: true,
                            saveName: "filament",
                            saveNameCopySuffix: false,
                            presetName: "filament",
                            cancelSelects: true
                        )
                    )
                default: .success(PresetsOutcome.Success(presets: PlateUseCasesTests.presets))
                }
            }
        }
        let presets = Asking(FakePresetManager())
        let select = SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(FakeInspector(), repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )

        select(.process(PresetChoice.Process(preset: ProfileId("other process"))))
        #expect(repository.state.value.presetChange?.kind == .print)
        // UnsavedChangesDialog's Transfer with a change left unticked: only the ticked ones move.
        select.resolve(.transfer, ["initial_layer_print_height"])
        let transfer = PresetChangeAnswer(action: .transfer, unticked: ["initial_layer_print_height"])
        let dependent = repository.state.value.presetChange
        #expect(dependent?.kind == .filament)
        #expect(dependent?.answers == [transfer])
        #expect(dependent?.presetName == "filament")
        select.cancelPresetChange()

        #expect(repository.state.value.presetChange == nil)
        #expect(presets.asked == [[], [transfer], [transfer, PresetChangeAnswer(action: .cancel)]])
    }

    @Test func cancelOfThePresetThatIsLeftBehindSelectsNothing() async {
        let repository = FakeRepository(readyState(Self.cube))
        // Kotlin's `object : PresetManager by FakePresetManager()`, which keeps what it was asked with.
        final class Asking: PresetManagerBy, @unchecked Sendable {
            var asked: [[PresetChangeAnswer]] = []

            override func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome {
                asked.append(answers)
                return .unsavedChanges(
                    PresetsOutcome.UnsavedChanges(
                        presets: PlateUseCasesTests.presets,
                        kind: .print,
                        changes: [],
                        canTransfer: true,
                        saveName: "process",
                        saveNameCopySuffix: false
                    )
                )
            }
        }
        let presets = Asking(FakePresetManager())
        let select = SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(FakeInspector(), repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )

        select(.process(PresetChoice.Process(preset: ProfileId("other process"))))
        select.cancelPresetChange()

        #expect(repository.state.value.presetChange == nil)
        #expect(presets.asked == [[]])
    }

    @Test func anotherPrinterDescribesItsPlateJudgesWhetherTheObjectsFitAndDropsTheGCode() async throws {
        let result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.result = result })
        let inspector = FakeInspector(
            placedObjects: { plate in
                plate.map { placed in
                    placed.instances.map { instance in
                        Self.copy(Self.inspection) {
                            $0.mesh = placed.mesh
                            $0.placement = instance.placement
                            $0.fit = .outside
                        }
                    }
                }
            }
        )
        let presets = FakePresetManager(selected: { _ in .success(PresetsOutcome.Success(presets: Self.otherPrinter)) })
        let choice = PresetChoice.printerModel(PresetChoice.PrinterModel(model: "Other Printer"))

        SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(inspector, repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )(choice)

        let state = repository.state.value
        #expect(presets.choices == [choice])
        #expect(state.profiles == Self.otherPrinter.selection)
        #expect(!state.changingPresets)
        #expect(state.result == nil)
        #expect(inspector.described == [Self.otherPrinter.selection])
        #expect(inspector.plateManipulation == .updatePrintVolume)
        #expect(try single(state.objects).inspection.fit == .outside)
        #expect(try !single(state.objects).placing)
    }

    /// iOS alone (docs/android-bugs.md, 42).
    @Test func aProjectOfAnotherPrinterKeepsItsTowersWhereAnotherPrinterResetsThem() async {
        let placed = ModelSettings(["wipe_tower_x": "31.444", "wipe_tower_y": "183.057"])
        let opened = copy(readyState(Self.cube)) {
            $0.plateSettings = placed
            $0.plates = [PartPlate(settings: placed)]
        }
        let before = opened.profiles
        let outcome = PresetsOutcome.success(PresetsOutcome.Success(presets: Self.otherPrinter))

        let project = FakeRepository(opened)
        await platePresets(FakeInspector(), project).projectPort(before, outcome)
        #expect(project.state.value.profiles == Self.otherPrinter.selection)
        #expect(project.state.value.plateSettings == placed)
        #expect(project.state.value.plates[0].settings == placed)

        let selected = FakeRepository(opened)
        await platePresets(FakeInspector(), selected).port(before, outcome)
        #expect(selected.state.value.plateSettings.values.isEmpty)
        #expect(selected.state.value.plates[0].settings.values.isEmpty)
    }

    @Test func anotherPlateTypeDropsTheGCodeOfThePlatesOnTheProjectsAndAPrinterWithoutAPlatesOwnTypeDropsIt() async {
        let result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        let types = [BedTypeChoice(value: "Cool Plate", label: "Smooth Cool Plate"), BedTypeChoice(value: "Textured PEI Plate", label: "Textured PEI Plate")]
        let pei = copy(Self.presets) {
            $0.bedTypes = types
            $0.bedType = "Textured PEI Plate"
            $0.bedTypeSelectable = true
        }
        let ownType = PartPlate(settings: ModelSettings(["curr_bed_type": "Cool Plate"]), result: result)
        let repository = FakeRepository(
            copy(readyState(Self.cube)) {
                $0.plate = Self.plate
                $0.presets = pei
                $0.result = result
                $0.plates = [PartPlate(), ownType]
                $0.enginePlate = EnginePlate(index: 0, count: 2)
            }
        )
        // Kotlin's `object : PresetManager by FakePresetManager()`, whose plate type selects [pei] on it.
        final class BedTypes: PresetManagerBy, @unchecked Sendable {
            private let pei: Presets

            init(_ pei: Presets) {
                self.pei = pei
                super.init(FakePresetManager())
            }

            override func selectBedType(value: String) async -> PresetsOutcome {
                .success(PresetsOutcome.Success(presets: PlateUseCasesTests.copy(pei) { $0.bedType = value }))
            }
        }
        let presets = BedTypes(pei)

        // Plater::priv::on_select_bed_type(): the current plate prints on the
        // project's plate type, the second one on its own.
        SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(FakeInspector(), repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )
        .selectBedType("Cool Plate")

        #expect(repository.state.value.presets?.bedType == "Cool Plate")
        #expect(repository.state.value.result == nil)
        #expect(repository.state.value.plates[1].result == result)

        // PartPlateList::check_all_plate_local_bed_type(): a printer that lacks the second plate's own type.
        let other = copy(Self.otherPrinter) {
            $0.bedTypes = Array(types.dropFirst(1))
            $0.bedType = "Textured PEI Plate"
        }
        let printers = FakePresetManager(selected: { _ in .success(PresetsOutcome.Success(presets: other)) })
        SelectPresetUseCase(
            presetManager: printers,
            platePresets: platePresets(FakeInspector(), repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )(.printer(PresetChoice.Printer(preset: ProfileId("other printer"))))

        #expect(repository.state.value.plates[1].settings.values["curr_bed_type"] == nil)
    }

    @Test func anotherProcessKeepsThePlateAsItIs() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.plate = Self.plate })
        let inspector = FakeInspector()
        let otherProcess = copy(Self.presets) { $0.selection = Self.copy(Self.profiles) { $0.process = ProfileId("other process") } }
        let presets = FakePresetManager(selected: { _ in .success(PresetsOutcome.Success(presets: otherProcess)) })

        SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(inspector, repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )(.process(PresetChoice.Process(preset: ProfileId("other process"))))

        #expect(repository.state.value.presets == otherProcess)
        #expect(inspector.described.isEmpty)
        #expect(inspector.plateManipulation == nil)
    }

    @Test func theDiffDialogMovesTheChosenValuesIntoTheRightPresetsAndTheGCodeGoes() async {
        let result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        let repository = FakeRepository(
            copy(readyState(Self.cube)) {
                $0.plate = Self.plate
                $0.result = result
            }
        )
        let otherProcess = copy(Self.presets) { $0.selection = Self.copy(Self.profiles) { $0.process = ProfileId("other process") } }
        let presets = FakePresetManager(selected: { _ in .success(PresetsOutcome.Success(presets: otherProcess)) })

        SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(FakeInspector(), repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )
        .transfer([
            PresetTransfer(kind: .printer, from: "a printer", to: "a printer", options: []),
            PresetTransfer(kind: .print, from: "other process", to: "a process", options: ["layer_height#0"]),
        ])

        // A kind with nothing chosen moves nothing (Tab::transfer_options).
        #expect(presets.transfers == [PresetTransfer(kind: .print, from: "other process", to: "a process", options: ["layer_height#0"])])
        let state = repository.state.value
        #expect(state.presets == otherProcess)
        #expect(!state.changingPresets)
        #expect(state.result == nil)
    }

    @Test func aTransferTheEngineRefusesIsReportedAndThePresetsStay() async {
        let repository = FakeRepository(readyState(Self.cube))
        let presets = FakePresetManager(
            selected: { _ in .failure(PresetsOutcome.Failure(message: "You can only transfer to current active profile because it has been modified.")) }
        )

        SelectPresetUseCase(
            presetManager: presets,
            platePresets: platePresets(FakeInspector(), repository),
            flushVolumes: Self.noFlushUpdates,
            settingsTabs: settingsTabs(repository),
            repository: repository,
            applicationScope: scope
        )
        .transfer([PresetTransfer(kind: .print, from: "a process", to: "other process", options: ["layer_height"])])

        let state = repository.state.value
        #expect(state.presets == Self.presets)
        #expect(!state.changingPresets)
        #expect(state.problem?.kind == .presetsFailed)
    }
}

// Kotlin's casts of the tests above, which the support has no stand-in for.
private extension PlateUseCasesTests {
    /// `x as PaintingOutcome.Success`: the painted surface, or a failed test.
    func asSuccess(_ outcome: PaintingOutcome, sourceLocation: SourceLocation = #_sourceLocation) throws -> PaintingOutcome.Success {
        let success: PaintingOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        return try #require(success, "Expected a painted surface, got \(outcome)", sourceLocation: sourceLocation)
    }
}
