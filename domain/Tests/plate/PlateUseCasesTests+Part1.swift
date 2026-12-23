// Port of :domain PlateUseCasesTest.kt of the Android version: its first 61
// tests, from "slicing the cube sends a built-in model…" to "an edited object
// takes the place of the one it was…".

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import StorageAPI
import Synchronization
import Testing

extension PlateUseCasesTests {
    @Test func slicingTheCubeSendsABuiltInModelWithThePlateProfilesAndStoresTheResult() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let engine = FakeEngine()

        slicePlate(engine, repository)()

        let request = try #require(engine.request)
        #expect(try single(request.objects).model == .builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm)))
        #expect(request.output == OutputPath("/gcode/calibration-cube-20mm.gcode"))
        #expect(request.processProfile == Self.profiles.process)
        let state = repository.state.value
        #expect(state.slicing == nil)
        #expect(state.result?.objects == [Self.cube])
        #expect(state.result?.statistics == Self.statistics)
    }

    @Test func sliceAllSlicesThePlatesWithSomethingToPrintInTurnPassingOverAnEmptyOne() async throws {
        let third = PlateObject.calibrationCube(
            PlateObject.CalibrationCube(instances: [PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/third.mesh") })])
        )
        let onPlate: LinkedHashMap<ScenePath, Int> = [Self.cube.mesh: 0, third.mesh: 2]
        let repository = FakeRepository(
            copy(readyState(Self.cube, third)) {
                $0.plates = (0..<3).map { _ in PartPlate() }
                $0.enginePlate = EnginePlate(index: 0, count: 3)
            }.judgedOn(0, onPlate)
        )
        // The engine learns every plate that becomes current and judges the copies against it (EnginePlateSync).
        let engineSync = scope.launch {
            for await state in repository.state.values() {
                let plate = EnginePlate(index: state.currentPlate, count: state.plates.count)
                if state.enginePlate != plate {
                    repository.update { state in
                        state.enginePlate = plate
                        state = state.judgedOn(plate.index, onPlate)
                    }
                }
            }
        }

        SliceAllPlatesUseCase(slicePlate: slicePlate(FakeEngine(), repository), repository: repository, applicationScope: scope)()
        // The plates are sliced in turn as the engine learns them, which Kotlin's Unconfined does at once.
        _ = try await repository.state.first { !$0.slicingAll }
        engineSync.cancel()

        let state = repository.state.value
        #expect(!state.slicingAll)
        #expect(state.currentPlate == 2)
        #expect(state.partPlates().map { $0.result != nil } == [true, false, true])
    }

    /// iOS only: Android keeps the plate's old G-code (Android bug 13).
    @Test func aLayerCommandChangedSinceTheSliceSlicesThePlateAgain() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        slicePlate(FakeEngine(), repository)()
        #expect(repository.state.value.result != nil)
        #expect(!repository.state.value.sliceEnabled)

        let pause = LayerGcode(printZ: 2.0, type: .pausePrint, extruder: 1)
        repository.update { $0.layerGcodes = [pause] }
        #expect(repository.state.value.sliceEnabled)
        let engine = FakeEngine()
        SliceAllPlatesUseCase(slicePlate: slicePlate(engine, repository), repository: repository, applicationScope: scope)()
        _ = try await repository.state.first { !$0.slicingAll }

        #expect(engine.request?.layerGcodes == [pause])
        #expect(repository.state.value.result?.layerGcodes == [pause])
        #expect(!repository.state.value.sliceEnabled)
    }

    @Test func aCalibrationStartsAProjectOfItsOwnAndThePlateSlicesWithTheTestUntilAFileIsLoaded() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        let params = CalibrationParams(mode: .tempTower, start: 230.0, end: 190.0)
        inspector.calibration = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [])) }
        let lifecycle = ProjectLifecycleUseCase(
            repository: repository,
            saveProject: SaveProjectUseCase(
                inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(),
                repository: repository, applicationScope: scope
            ) { _, _ in nil },
            presetManager: FakePresetManager(),
            settingsEditor: NoSettingsEditor(),
            platePresets: { _, _ in },
            applicationScope: scope,
            preferences: preferences()
        )

        CalibrateUseCase(
            projectLifecycle: lifecycle, inspector: inspector, presetManager: FakePresetManager(), platePresets: { _, _ in },
            sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope
        )(params)

        let state = repository.state.value
        #expect(state.project.name == "Nozzle temperature test")
        #expect(state.objects.count == 1)
        #expect(try single(state.plates).calibration == params)
        // Print::set_calib_params(): the slice of the plate carries the test.
        let engine = FakeEngine()
        slicePlate(engine, repository)()
        #expect(engine.request?.calibration == params)

        // Plater::priv::load_files() leaves the calibration behind.
        inspector.load = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [])) }
        addModel(
            repository, .success(ModelImportOutcome.Success(model: ImportedModelFile(path: ModelPath("/imports/b.stl"), displayName: "b.stl"))), inspector,
            FakeSceneFiles()
        )(Self.reference)
        #expect(try single(repository.state.value.plates).calibration == nil)
    }

    @Test func theCorneringTestTakesTheModelItsDialogChoseAndThePlatePrintsTheTest() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        let params = CalibrationParams(mode: .cornering, start: 1.0, end: 15.0, testModel: 2)
        inspector.calibration = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [])) }
        let lifecycle = ProjectLifecycleUseCase(
            repository: repository,
            saveProject: SaveProjectUseCase(
                inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(),
                repository: repository, applicationScope: scope
            ) { _, _ in nil },
            presetManager: FakePresetManager(),
            settingsEditor: NoSettingsEditor(),
            platePresets: { _, _ in },
            applicationScope: scope,
            preferences: preferences()
        )

        CalibrateUseCase(
            projectLifecycle: lifecycle, inspector: inspector, presetManager: FakePresetManager(), platePresets: { _, _ in },
            sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope
        )(params)

        let state = repository.state.value
        #expect(state.project.name == "Cornering test")
        #expect(try asImportedModel(single(state.objects)).inputName == "SCV-V2.drc")
        #expect(try single(state.plates).calibration == params)
    }

    @Test func theFlowRatioTestStartsAProjectNamedAfterItAndTellsThePlatesPrintNoCalibration() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        let test = FlowRateCalibration(linear: true, pass: 2, topSurfacePattern: "monotonic")
        nonisolated(unsafe) var asked: FlowRateCalibration?
        inspector.flowRate = {
            asked = $0
            return .success(ModelLoadOutcome.Success(objects: [Self.copy(Self.loaded) { $0.name = "flowrate_0" }], notices: []))
        }
        let lifecycle = ProjectLifecycleUseCase(
            repository: repository,
            saveProject: SaveProjectUseCase(
                inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(),
                repository: repository, applicationScope: scope
            ) { _, _ in nil },
            presetManager: FakePresetManager(),
            settingsEditor: NoSettingsEditor(),
            platePresets: { _, _ in },
            applicationScope: scope,
            preferences: preferences()
        )

        CalibrateUseCase(
            projectLifecycle: lifecycle, inspector: inspector, presetManager: FakePresetManager(), platePresets: { _, _ in },
            sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope
        )(test)

        let state = repository.state.value
        #expect(asked == test)
        #expect(state.project.name == "Orca YOLO Flow Calibration - Perfectionist version")
        #expect(try asImportedModel(single(state.objects)).inputName == "Orca-LinearFlow_fine.3mf")
        #expect(try single(state.plates).calibration == nil)
        #expect(state.paPattern == nil)
    }

    @Test func thePAPatternFillsThePlatesItsHandlesNeedAndEveryPlateSlicesItsPatternUntilANewProject() async throws {
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        let params = CalibrationParams(mode: .paPattern, start: 0.0, end: 0.08, step: 0.005, speeds: [100.0, 200.0])
        inspector.calibration = { _ in
            .success(ModelLoadOutcome.Success(objects: [Self.copy(Self.loaded) { $0.name = "pa_pattern_100_5000" }], notices: [], plateCount: 2))
        }
        let lifecycle = ProjectLifecycleUseCase(
            repository: repository,
            saveProject: SaveProjectUseCase(
                inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(),
                repository: repository, applicationScope: scope
            ) { _, _ in nil },
            presetManager: FakePresetManager(),
            settingsEditor: NoSettingsEditor(),
            platePresets: { _, _ in },
            applicationScope: scope,
            preferences: preferences()
        )

        CalibrateUseCase(
            projectLifecycle: lifecycle, inspector: inspector, presetManager: FakePresetManager(), platePresets: { _, _ in },
            sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope
        )(params)

        let state = repository.state.value
        #expect(state.project.name == "Pressure Advance Test")
        // PartPlateList::create_plate(); the print of the current plate alone is told the test.
        #expect(state.plates.map(\.calibration) == [params, nil])
        #expect(state.paPattern == params)
        // An object of no file names its G-code after itself.
        #expect(try asImportedModel(single(state.objects)).inputName == "pa_pattern_100_5000")
        // The engine learns of the second plate (EnginePlateSync).
        repository.update { $0.enginePlate = EnginePlate(index: $0.currentPlate, count: $0.plates.count) }
        let engine = FakeEngine()
        slicePlate(engine, repository)()
        #expect(engine.request?.paPattern == params)

        // Plater::new_project() resets Model::calib_pa_pattern.
        lifecycle.newProject()
        lifecycle.answerSaveChanges(false)
        await scope.idle()
        #expect(repository.state.value.paPattern == nil)
    }

    @Test func theGCodeCarriesTheThumbnailsThePrinterAsksForRenderedFromThePlate() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.plate = Self.plate })
        let sizes = [ThumbnailSize(width: 300, height: 300), ThumbnailSize(width: 96, height: 96)]
        let engine = FakeEngine(thumbnails: .success(ThumbnailSizesOutcome.Success(sizes: sizes)))
        nonisolated(unsafe) var rendered: Triple<[PlateObject], [String], [ThumbnailSize]>?
        let renderer: PlateThumbnailRenderer = { objects, _, _, colors, asked, _, fileFor in
            rendered = Triple(objects, colors, asked)
            return asked.map { ThumbnailImage(size: $0, path: fileFor($0)) }
        }

        slicePlate(engine, repository, thumbnails: renderer)()

        #expect(rendered == Triple([Self.cube], Self.presets.filamentColors, sizes))
        #expect(
            engine.request?.thumbnails == [
                ThumbnailImage(size: ThumbnailSize(width: 300, height: 300), path: ScenePath("/scene/toolpaths/0.toolpaths.300x300.rgba")),
                ThumbnailImage(size: ThumbnailSize(width: 96, height: 96), path: ScenePath("/scene/toolpaths/0.toolpaths.96x96.rgba")),
            ]
        )
    }

    @Test func aPlateWhoseThumbnailsCannotBeRenderedIsSlicedWithoutThem() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.plate = Self.plate })
        let engine = FakeEngine(thumbnails: .success(ThumbnailSizesOutcome.Success(sizes: [ThumbnailSize(width: 300, height: 300)])))

        slicePlate(engine, repository, thumbnails: { _, _, _, _, _, _, _ in throw IllegalStateException("no GL context") })()

        #expect(engine.request?.thumbnails == [])
        #expect(repository.state.value.result?.statistics == Self.statistics)
    }

    @Test func anImportedModelIsSlicedFromItsStoredFileIntoAGCodeNamedAfterTheDocument() async throws {
        let model = PlateObject.importedModel(
            PlateObject.ImportedModel(
                file: ImportedModelFile(path: ModelPath("/imports/benchy.stl"), displayName: "benchy.stl"),
                instances: [PlateInstance(inspection: Self.inspection)]
            )
        )
        let repository = FakeRepository(readyState(model))
        let engine = FakeEngine()

        slicePlate(engine, repository)()

        #expect(try single(#require(engine.request?.objects)).model == .localFile(ModelSource.LocalFile(path: ModelPath("/imports/benchy.stl"))))
        #expect(engine.request?.output == OutputPath("/gcode/benchy.gcode"))
    }

    @Test func everyObjectOnThePlateIsSlicedWhereItStandsAndTheGCodeIsNamedAfterTheFirstOneThePlatePrints() async throws {
        let benchy = PlateObject.importedModel(
            PlateObject.ImportedModel(
                file: ImportedModelFile(path: ModelPath("/imports/benchy.stl"), displayName: "benchy.stl"),
                instances: [
                    PlateInstance(
                        inspection: copy(Self.inspection) {
                            $0.mesh = ScenePath("/scene/objects/benchy.mesh")
                            $0.placement = translated(-100.0, 175.0, 10.0)
                            $0.fit = .outside
                        },
                        autoDrop: false
                    ),
                ]
            )
        )
        let cube = Self.cube.withInspection(copy(Self.inspection) { $0.placement = translated(100.0, 120.0, 10.0) })
        let repository = FakeRepository(readyState(benchy, cube))
        let engine = FakeEngine()

        slicePlate(engine, repository)()

        let objects = try #require(engine.request).objects
        #expect(
            objects == [
                PlacedModel(
                    model: .localFile(ModelSource.LocalFile(path: ModelPath("/imports/benchy.stl"))),
                    mesh: benchy.inspection.mesh,
                    instances: [PlacedInstance(placement: translated(-100.0, 175.0, 10.0), autoDrop: false)],
                    name: "benchy.stl"
                ),
                PlacedModel(
                    model: .builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm)),
                    mesh: cube.inspection.mesh,
                    instances: [PlacedInstance(placement: translated(100.0, 120.0, 10.0))]
                ),
            ]
        )
        #expect(engine.request?.output == OutputPath("/gcode/calibration-cube-20mm.gcode"))
        #expect(repository.state.value.result?.objects == [benchy, cube])
    }

    @Test func aPlateIsSlicedWhenAnObjectIsOnItEvenWithAnotherEntirelyOffIt() {
        let off = Self.cube.withInspection(copy(Self.inspection) {
            $0.mesh = ScenePath("/scene/objects/off.mesh")
            $0.fit = .outside
        })

        #expect(readyState(Self.cube, off).canSlice)
        #expect(!readyState(off).canSlice)
        #expect(!readyState().canSlice)
    }

    @Test func aMovedObjectIsPlacedByOrcaSlicerSlicedWhereItStandsAndItsOldGCodeIsDropped() async throws {
        let moved = translated(100.0, 120.0, 30.0)
        let dropped = translated(100.0, 120.0, 10.0)
        let inspector = FakeInspector(placed: { _ in
            Self.copy(Self.inspection) {
                $0.placement = dropped
                $0.dimensions = ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
            }
        })
        let repository = FakeRepository(copy(readyState(Self.cube)) {
            $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        })
        let engine = FakeEngine()

        placePlateObject(inspector, repository)(Self.inspection.mesh, moved)
        slicePlate(engine, repository)()

        #expect(try single(inspector.placements) == moved)
        #expect(inspector.previous == Self.inspection.placement)
        #expect(inspector.manipulation == .move)
        #expect(try single(inspector.inspected) == .builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm)))
        #expect(try single(single(#require(engine.request?.objects)).instances).placement == dropped)
        #expect(try single(repository.state.value.objects).inspection.placement == dropped)
        #expect(try !single(repository.state.value.objects).placing)
    }

    @Test func aManipulationOfOneObjectLeavesTheOthersAsTheyAre() async throws {
        let other = Self.cube.withInspection(copy(Self.inspection) {
            $0.mesh = ScenePath("/scene/objects/other.mesh")
            $0.placement = translated(250.0, 175.0, 10.0)
        })
        let inspector = FakeInspector()
        let repository = FakeRepository(readyState(Self.cube, other))

        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(100.0, 120.0, 10.0))

        #expect(try #require(repository.state.value.objects.first).inspection.placement == translated(100.0, 120.0, 10.0))
        #expect(repository.state.value.objects.last == other)
    }

    @Test func withAutoDropOffALiftedObjectIsPlacedAsIsAndTurningItOnRestsItOnThePlate() async throws {
        let lifted = translated(175.0, 175.0, 40.0)
        let inspector = FakeInspector(placed: { placement in Self.copy(Self.inspection) { $0.placement = placement } })
        let repository = FakeRepository(readyState(Self.cube))
        let place = placePlateObject(inspector, repository)
        let setAutoDrop = SetPlateObjectAutoDropUseCase(repository: repository, placePlateObject: place)

        setAutoDrop(Self.inspection.mesh, false)
        place(Self.inspection.mesh, lifted)

        #expect(inspector.autoDrop == false)
        #expect(try !single(repository.state.value.objects).autoDrop)

        setAutoDrop(Self.inspection.mesh, true)

        #expect(inspector.manipulation == .ensureOnBed)
        #expect(inspector.autoDrop == true)
        #expect(try single(repository.state.value.objects).autoDrop)
    }

    @Test func aPlacementThatSettlesWhereTheObjectStoodKeepsItsGCode() async {
        let result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        let inspector = FakeInspector(placed: { _ in Self.inspection })
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.result = result })

        placePlateObject(inspector, repository)(Self.inspection.mesh, Self.inspection.placement, .resetRotation)

        #expect(repository.state.value.result == result)
    }

    @Test func aMoveThatEndsWhereItBeganChangesNothing() async {
        let inspector = FakeInspector()
        let repository = FakeRepository(readyState(Self.cube))

        placePlateObject(inspector, repository)(Self.inspection.mesh, Self.inspection.placement, .rotate)

        #expect(inspector.placements.isEmpty)
    }

    @Test func thePlateIsNotSlicedUntilOrcaSlicerConfirmsTheNewPlacement() async throws {
        let inspector = FakeInspector(placed: nil)
        let repository = FakeRepository(copy(readyState(Self.cube)) {
            $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        })

        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(100.0, 120.0, 10.0))

        let state = repository.state.value
        #expect(try single(state.objects).placing)
        #expect(try single(state.objects).inspection.placement == translated(100.0, 120.0, 10.0))
        #expect(state.result == nil)
        #expect(!state.canSlice)
        // The placement never ends, as Kotlin leaves its coroutine suspended.
        scope.cancelAll()
    }

    @Test func anObjectAcrossThePlateBoundaryCannotBeSliced() async throws {
        let inspector = FakeInspector(placed: { placement in
            Self.copy(Self.inspection) {
                $0.placement = placement
                $0.fit = .partlyOutside
            }
        })
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let repository = FakeRepository(readyState(Self.cube, other))
        let engine = FakeEngine()

        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(0.0, 175.0, 10.0))
        slicePlate(engine, repository)()

        #expect(try #require(repository.state.value.objects.first).inspection.fit == .partlyOutside)
        #expect(!repository.state.value.canSlice)
        #expect(engine.request == nil)
    }

    @Test func aPlacementOrcaSlicerRejectsIsReportedAndTheObjectCanBePlacedAgain() async throws {
        let inspector = FakeInspector(placed: { _ in throw IllegalStateException("engine gone") })
        let repository = FakeRepository(readyState(Self.cube))

        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(100.0, 120.0, 10.0))

        let state = repository.state.value
        #expect(state.problem?.kind == .placementFailed)
        #expect(try !single(state.objects).placing)
    }

    @Test func nothingMovesWhileSlicing() async {
        let inspector = FakeInspector()
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.slicing = PlateSlicing(jobId: SliceJobId("job")) })

        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(100.0, 120.0, 10.0))

        #expect(repository.state.value.objects == [Self.cube])
        #expect(inspector.placements.isEmpty)
    }

    @Test func aPlacementForAnObjectNoLongerOnThePlateChangesNothing() async {
        let inspector = FakeInspector()
        let repository = FakeRepository(readyState(Self.cube))

        placePlateObject(inspector, repository)(ScenePath("/scene/objects/deleted.mesh"), translated(100.0, 120.0, 10.0))

        #expect(repository.state.value.objects == [Self.cube])
        #expect(inspector.placements.isEmpty)
    }

    @Test func arrangingPlacesEveryObjectAsOrcaSlicerAnswersAndDropsTheOldGCode() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let settings = ArrangeSettings(distance: 6.0)
        let inspector = FakeInspector(
            placedObjects: { [self] plate in
                plate.enumerated().map { index, placed in
                    [Self.copy(Self.inspection) {
                        $0.mesh = placed.mesh
                        $0.placement = translated(150.0 + 50.0 * Double(index), 175.0, 10.0)
                    }]
                }
            }
        )
        let repository = FakeRepository(copy(readyState(Self.cube, other)) {
            $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube, other], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        })

        placePlateObjects(inspector, repository)(.arrange(PlateManipulation.Arrange(settings: settings)))

        #expect(inspector.plateManipulation == .arrange(PlateManipulation.Arrange(settings: settings, plateSettings: Self.onePlate)))
        #expect(inspector.plate.map(\.mesh) == [Self.cube.inspection.mesh, other.inspection.mesh])
        let state = repository.state.value
        #expect(state.objects.map { $0.inspection.placement } == [translated(150.0, 175.0, 10.0), translated(200.0, 175.0, 10.0)])
        #expect(!state.objects.contains { $0.placing })
        #expect(state.result == nil)
    }

    @Test func arrangingSortsTheObjectsByTheirFirstCopysArrangeOrder() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let inspector = FakeInspector(
            placedObjects: nil,
            arranged: CompletableDeferred(
                .success(PlateInspectionOutcome.Success(inspections: [[Self.inspection], [other.inspection]], objectOrder: [1, 0]))
            )
        )
        let repository = FakeRepository(readyState(Self.cube, other))

        placePlateObjects(inspector, repository)(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))

        #expect(repository.state.value.objects.map(\.mesh) == [other.mesh, Self.cube.mesh])
    }

    @Test func autoOrientWithASelectedObjectPlacesOnlyThatObject() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let inspector = FakeInspector(placedObjects: nil)
        let repository = FakeRepository(readyState(Self.cube, other))

        placePlateObjects(inspector, repository)(.autoOrient(PlateManipulation.AutoOrient(selected: [other.inspection.mesh])))

        #expect(repository.state.value.objects.map(\.placing) == [false, true])
        #expect(inspector.plate.count == 2)
        // The job never ends, as Kotlin leaves its coroutine suspended.
        scope.cancelAll()
    }

    @Test func autoOrientWithNothingSelectedPlacesEveryObject() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let inspector = FakeInspector(placedObjects: nil)
        let repository = FakeRepository(readyState(Self.cube, other))

        placePlateObjects(inspector, repository)(.autoOrient(PlateManipulation.AutoOrient()))

        #expect(repository.state.value.objects.map(\.placing) == [true, true])
        // The job never ends, as Kotlin leaves its coroutine suspended.
        scope.cancelAll()
    }

    @Test func anObjectMovedWhileThePlateIsArrangedKeepsThePlacementTheUserGaveIt() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let answer = CompletableDeferred<PlateInspectionOutcome>()
        let inspector = FakeInspector(arranged: answer)
        let repository = FakeRepository(readyState(Self.cube, other))

        placePlateObjects(inspector, repository)(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))
        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(60.0, 60.0, 10.0))
        answer.complete(
            .success(
                PlateInspectionOutcome.Success(
                    inspections: [
                        [copy(Self.inspection) { $0.placement = translated(150.0, 175.0, 10.0) }],
                        [copy(other.inspection) { $0.placement = translated(200.0, 175.0, 10.0) }],
                    ]
                )
            )
        )
        // The job goes on with the answer, where Kotlin's Unconfined resumes it within complete().
        await scope.idle()

        let state = repository.state.value
        #expect(state.objects.map { $0.inspection.placement } == [translated(60.0, 60.0, 10.0), translated(200.0, 175.0, 10.0)])
        #expect(!state.objects.contains { $0.placing })
    }

    @Test func noJobPlacesThePlateWhileAPlacementIsUnsettled() async {
        let inspector = FakeInspector(placed: nil)
        let repository = FakeRepository(readyState(Self.cube))

        placePlateObject(inspector, repository)(Self.inspection.mesh, translated(100.0, 120.0, 10.0))
        placePlateObjects(inspector, repository)(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))

        #expect(inspector.plateManipulation == nil)
        // The placement never ends, as Kotlin leaves its coroutine suspended.
        scope.cancelAll()
    }

    @Test func aJobOrcaSlicerRejectsIsReportedAndLeavesTheObjectsWhereTheyWere() async {
        let inspector = FakeInspector(arranged: CompletableDeferred(.failure(PlateInspectionOutcome.Failure(message: "no room"))))
        let repository = FakeRepository(readyState(Self.cube))

        placePlateObjects(inspector, repository)(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))

        let state = repository.state.value
        #expect(state.objects == [Self.cube])
        #expect(state.problem?.kind == .placementFailed)
        #expect(state.problem?.detail == "no room")
    }

    @Test func deletingAnObjectTakesItOffThePlateKeepsItForUndoAndDropsTheGCode() async throws {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let repository = FakeRepository(copy(readyState(Self.cube, other)) {
            $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube, other], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        })

        DeletePlateObjectUseCase(repository: repository)(Self.cube.inspection.mesh)

        #expect(repository.state.value.objects == [other])
        #expect(repository.state.value.result == nil)
        #expect(try single(repository.state.value.history.undo).objects == [Self.cube, other])
    }

    @Test func anObjectTheListMarksAsNotPrintableStaysOnThePlateIsNotSlicedAndDropsTheGCode() async throws {
        let repository = FakeRepository(copy(readyState(Self.cube)) {
            $0.result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        })

        SetPlateObjectPrintableUseCase(repository: repository)(PlateInstanceId(mesh: Self.cube.inspection.mesh), false)

        let state = repository.state.value
        #expect(state.objects.count == 1)
        #expect(try !single(state.objects).printable)
        #expect(state.result == nil)
        // GLCanvas3D::reload_scene(): nothing printable is nothing to slice.
        #expect(!state.canSlice)
    }

    @Test func deletingTheSelectedObjectLeavesThePlateSelected() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.inspection.mesh)] })

        DeletePlateObjectUseCase(repository: repository)(Self.cube.inspection.mesh)

        #expect(repository.state.value.selectedInstances.isEmpty)
    }

    @Test func nothingIsDeletedWhileSlicing() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.slicing = PlateSlicing(jobId: SliceJobId("job")) })

        DeletePlateObjectUseCase(repository: repository)(Self.cube.inspection.mesh)

        #expect(repository.state.value.objects == [Self.cube])
        #expect(repository.state.value.history.undo.isEmpty)
    }

    @Test func progressReachesThePlateWhileTheJobRuns() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        var seen: [SliceProgress?] = []
        let engine = FakeEngine(onSlice: { request, listener in
            listener(SliceProgress(jobId: request.jobId, fraction: 0.5, stage: .slicing, detail: "Generating walls"))
            seen.append(repository.state.value.slicing?.progress)
        })

        slicePlate(engine, repository)()

        #expect(try single(seen)?.detail == "Generating walls")
    }

    @Test func nothingIsSlicedBeforeTheEngineIsReady() async {
        let repository = FakeRepository(PlateState(presets: Self.presets, objects: [Self.cube]))
        let engine = FakeEngine()

        slicePlate(engine, repository)()

        #expect(engine.request == nil)
        #expect(repository.state.value.slicing == nil)
    }

    @Test func anEngineCrashIsReportedAsItsOwnProblem() async {
        let repository = FakeRepository(readyState(Self.cube))
        let engine = FakeEngine(outcome: {
            .failure(SliceOutcome.Failure(jobId: $0.jobId, code: .engineCrashed, message: "died", recoverable: true))
        })
        let files = FakeSceneFiles()

        slicePlate(engine, repository, files)()

        #expect(repository.state.value.problem?.kind == .engineCrashed)
        #expect(repository.state.value.result == nil)
        #expect(files.keptToolpaths == nil)
    }

    @Test func aSlicingErrorNamesItsObjectsACriticalErrorIsAMessageBoxAndACancelIsCounted() async throws {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let repository = FakeRepository(readyState(Self.cube, other))
        var outcome: (SliceRequest) -> SliceOutcome = {
            .failure(SliceOutcome.Failure(jobId: $0.jobId, code: .slicingError, message: "empty first layer", recoverable: true, objectIndices: [1]))
        }
        let engine = FakeEngine(outcome: { outcome($0) })

        slicePlate(engine, repository)()
        #expect(repository.state.value.problem == PlateProblem(kind: .slicingError, detail: "empty first layer", objects: [other.mesh]))

        outcome = { .failure(SliceOutcome.Failure(jobId: $0.jobId, code: .slicingFailed, message: "bad config", recoverable: false)) }
        slicePlate(engine, repository)()
        #expect(repository.state.value.problem == nil)
        #expect(try single(single(single(repository.state.value.plateNotices).text).args) == "bad config")

        outcome = { .cancelled(SliceOutcome.Cancelled(jobId: $0.jobId)) }
        slicePlate(engine, repository)()
        #expect(repository.state.value.slicesCancelled == 1)
        #expect(repository.state.value.problem == nil)
    }

    @Test func aSliceKeepsItsToolpathsForThePreviewAndDeletesThoseOfEarlierResults() async throws {
        let old = PlateSliceResult(
            jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics,
            toolpaths: ScenePath("/scene/toolpaths/old.toolpaths")
        )
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.result = old })
        let engine = FakeEngine()
        let files = FakeSceneFiles()

        slicePlate(engine, repository, files)()

        let toolpaths = try single(files.toolpaths)
        #expect(engine.request?.toolpaths == toolpaths)
        #expect(repository.state.value.result?.toolpaths == toolpaths)
        #expect(files.keptToolpaths == toolpaths)
    }

    @Test func cancellingMarksTheRunningJob() async {
        let job = SliceJobId("job-1")
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.slicing = PlateSlicing(jobId: job) })
        let engine = FakeEngine()

        CancelPlateSlicingUseCase(cancelSlice: CancelSliceUseCase(engine: engine), repository: repository, applicationScope: scope)()

        #expect(engine.cancelled == job)
        #expect(repository.state.value.slicing?.cancelling == true)
    }

    @Test func aChangeOfTheSettingsSlicesThePlateAgainWhilePreviewIsShownAndTheItemIsOn() async {
        let repository = FakeRepository(readyState(Self.cube))
        let engine = FakeEngine()
        let autoSlice = autoSlice(engine, repository, delay: "0")

        // Prepare is shown.
        autoSlice.onConfigChange()
        #expect(engine.request == nil)

        // set_current_panel()'s do_reslice(): showing Preview slices the plate.
        autoSlice.setPreviewShown(true)
        #expect(repository.state.value.result != nil)

        // Plater::reslice() restarts nothing whose G-code still applies.
        engine.request = nil
        autoSlice.onConfigChange()
        #expect(engine.request == nil)

        // A change that leaves no G-code slices again.
        repository.update { $0.result = nil }
        autoSlice.onConfigChange()
        #expect(engine.request != nil)

        let off = FakeRepository(readyState(Self.cube))
        let offEngine = FakeEngine()
        let offSlice = AutoSliceUseCase(
            preferences: preferences(),
            slicePlate: slicePlate(offEngine, off),
            cancelSlicing: CancelPlateSlicingUseCase(cancelSlice: CancelSliceUseCase(engine: offEngine), repository: off, applicationScope: scope),
            repository: off,
            applicationScope: scope
        )
        offSlice.setPreviewShown(true)
        offEngine.request = nil
        off.update { $0.result = nil }
        offSlice.onConfigChange()
        #expect(offEngine.request == nil)
    }

    @Test func aRunningSliceIsCancelledForAChangeAndThePlateSlicedAgainOnceItStopped() async {
        let job = SliceJobId("job-1")
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.slicing = PlateSlicing(jobId: job) })
        let engine = FakeEngine()
        let autoSlice = autoSlice(engine, repository, delay: "0")
        autoSlice.setPreviewShown(true)

        autoSlice.onConfigChange()
        #expect(engine.cancelled == job)
        #expect(engine.request == nil)

        // on_process_completed() of the cancelled slice.
        repository.update { $0.slicing = nil }
        // The wait for the end of the slice goes on, where Kotlin's Unconfined resumes it within update().
        await scope.idle()
        #expect(engine.request != nil)
    }

    @Test func theDelayStartsAgainWithEveryChange() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let engine = FakeEngine()
        let autoSlice = autoSlice(engine, repository, delay: "1")
        autoSlice.setPreviewShown(true)
        // Leave the slice showing Preview made.
        engine.request = nil
        repository.update { $0.result = nil }

        autoSlice.onConfigChange()
        try await Task.sleep(for: .milliseconds(700))
        autoSlice.onConfigChange()
        try await Task.sleep(for: .milliseconds(700))
        #expect(engine.request == nil)
        try await Task.sleep(for: .milliseconds(700))
        #expect(engine.request != nil)
    }

    @Test func aBackupAnEarlierRunLeftIsOfferedRestoredOrDeletedAndAChangedProjectIsBackedUpUntilItIsSaved() async throws {
        let backup = ProjectBackup(
            file: ModelPath("/backup/.3mf"),
            origin: BackupOrigin(document: ExternalDocumentReference("content://projects/benchy.3mf"), name: "benchy")
        )

        // No: the backup goes.
        let declined = FakeBackupFiles(backup)
        let repository = FakeRepository(readyState())
        // The restore runs on another task than the test's, once the answer resumed it.
        let restored = Mutex<[ProjectBackup]>([])
        do {
            let backups = ProjectBackupUseCase(
                inspector: FakeInspector(), files: declined, preferences: preferences((AppConfigKeys.backupSwitch, "false")), repository: repository,
                restore: { backup in restored.withLock { $0.append(backup) } }, applicationScope: scope
            )
            backups.start()
            #expect(repository.state.value.projectPrompt == .restoreBackup)
            backups.answerRestore(false)
        }
        // The question goes on with the answer, where Kotlin's Unconfined resumes it within
        // answerRestore(); the backups that follow never end, so idle() would not return.
        await waitUntil { declined.removedAll }
        #expect(repository.state.value.projectPrompt == nil)
        #expect(declined.removedAll)
        #expect(restored.withLock { $0 }.isEmpty)

        // Yes: the backup opens with its origin.
        let accepted = FakeBackupFiles(backup)
        let restoring = ProjectBackupUseCase(
            inspector: FakeInspector(), files: accepted, preferences: preferences((AppConfigKeys.backupSwitch, "false")), repository: FakeRepository(readyState()),
            restore: { backup in restored.withLock { $0.append(backup) } }, applicationScope: scope
        )
        restoring.start()
        restoring.answerRestore(true)
        await waitUntil { !restored.withLock { $0 }.isEmpty }
        #expect(restored.withLock { $0 } == [backup])
        #expect(!accepted.removedAll)

        // Every second a changed project is written as the backup, with its document; saved, it leaves none.
        let files = FakeBackupFiles(nil)
        let document = ExternalDocumentReference("content://projects/cube.3mf")
        let changed = FakeRepository(copy(readyState(Self.cube)) { $0.project = PlateProject(name: "cube", document: document) })
        ProjectBackupUseCase(
            inspector: FakeInspector(), files: files,
            preferences: preferences((AppConfigKeys.backupSwitch, "true"), (AppConfigKeys.backupInterval, "1")), repository: changed,
            restore: { _ in }, applicationScope: scope
        ).start()
        #expect(files.commits.isEmpty)
        try await Task.sleep(for: .milliseconds(1_500))
        #expect(files.commits == [BackupOrigin(document: document, name: "cube")])
        // Nothing changed since: no second backup.
        try await Task.sleep(for: .milliseconds(1_100))
        #expect(files.commits.count == 1)
        changed.update { $0.project = $0.projectBaseline() }
        await waitUntil { files.removedProject }
        #expect(files.removedProject)
        scope.cancelAll()
    }

    @Test func anImportedDocumentJoinsTheObjectsOnThePlatePlacedAmongThemByOrcaSlicer() async throws {
        let result = PlateSliceResult(jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/old.gcode"), statistics: Self.statistics)
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.result = result })
        let file = ImportedModelFile(path: ModelPath("/imports/a.step"), displayName: "a.step")
        let inspector = FakeInspector()
        let files = FakeSceneFiles()

        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, files)(Self.reference)

        let state = repository.state.value
        #expect(!state.importing)
        #expect(state.objects.count == 2)
        #expect(state.objects.first == Self.cube)
        let placed = try asImportedModel(state.objects.last)
        // The object is loaded from the mesh the engine wrote, not from the document.
        #expect(placed.file == ImportedModelFile(path: Self.loaded.source, displayName: Self.loaded.name))
        #expect(placed.frame == Self.loaded.frame)
        #expect(placed.parts == Self.loaded.parts)
        #expect(placed.volume == Self.loaded.volume)
        #expect(placed.instances == Self.loaded.instances)
        #expect(try single(inspector.loads).source == file.path)
        #expect(try single(inspector.loads).prefix == single(files.importPrefixes))
        #expect(inspector.profiles == Self.profiles)
        #expect(
            inspector.plate == [
                PlacedModel(
                    model: .builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm)),
                    mesh: Self.cube.inspection.mesh,
                    instances: [PlacedInstance(placement: Self.cube.inspection.placement)]
                ),
            ]
        )
        #expect(files.deletedImports.isEmpty)
        #expect(state.result == nil)
    }

    @Test func anOpenedProjectIsNotDirtyOnceItsPresetsSettledThePlateAndAPartThatLeavesAnObjectResettlesIt() async throws {
        let repository = FakeRepository(readyState())
        let file = ImportedModelFile(path: ModelPath("/imports/p.3mf"), displayName: "p.3mf")
        let inspector = FakeInspector()
        let project = LoadedProject(plates: [ProjectPlate(settings: ModelSettings(["curr_bed_type": "Textured PEI Plate"]))])
        inspector.load = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], project: project, presetsChanged: true)) }
        // PartPlateList::check_all_plate_local_bed_type(): the project's printer takes no such plate type.
        let dropsPlateType: PresetsApplier = { _, _ in
            repository.update { state in
                state.plates = state.plates.map { Self.copy($0) { $0.settings = ModelSettings() } }
                state.plateSettings = ModelSettings()
            }
        }

        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(), platePresets: dropsPlateType)(Self.reference)

        // Plater::load_project() ends with up_to_date(true, ...).
        #expect(repository.state.value.plateSettings.values.isEmpty)
        #expect(!repository.state.value.projectDirty)

        // Plater::changed_object() after a part left the object: the engine places every copy anew.
        let withPart = Self.cube.withParts([Self.part])
        let partRepository = FakeRepository(readyState(withPart))
        let placing = FakeInspector()
        RemoveObjectPartUseCase(repository: partRepository, placePlateObject: placePlateObject(placing, partRepository))(ObjectPartId(mesh: withPart.mesh, index: 1))
        #expect(placing.manipulation == .objectChanged)
        #expect(try single(partRepository.state.value.objects).parts.isEmpty)
        #expect(partRepository.state.value.history.undo.count == 1)
    }

    @Test func a3MFFileAsksHowItOpensOnAPlateWithObjectsAndAProjectTakesThePlatesPlace() async throws {
        let ready = readyState(Self.cube)
        let repository = FakeRepository(copy(ready) { $0.history = PlateHistory(undo: [ready.snapshot()]) })
        let file = ImportedModelFile(path: ModelPath("/imports/p.3mf"), displayName: "p.3mf")
        let inspector = FakeInspector()
        let first = ProjectPlate(
            settings: ModelSettings(["curr_bed_type": "Textured PEI Plate"]), layerGcodes: [LayerGcode(printZ: 2.0, type: .pausePrint)]
        )
        let second = ProjectPlate(name: "Brackets", locked: true, layerGcodes: [LayerGcode(printZ: 3.0, type: .pausePrint)])
        let project = LoadedProject(plates: [first, second])
        inspector.load = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], project: project, presetsChanged: true)) }
        let addModel = self.addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles())

        addModel(Self.reference)
        // ProjectDropDialog waits, and the file is not loaded yet.
        #expect(repository.state.value.projectDrop == file.path)
        #expect(inspector.loads.isEmpty)

        addModel.openAs(.project)

        let load = try single(inspector.loads)
        #expect(load.load == .project)
        #expect(load.chosen)
        // Plater::load_project() resets the plate first.
        #expect(inspector.plate.isEmpty)
        let state = repository.state.value
        #expect(state.projectDrop == nil)
        #expect(!state.importing)
        #expect(state.objects.count == 1)
        // Its plates, the first one current.
        #expect(state.plates.map(\.name) == ["", "Brackets"])
        #expect(state.plates.map(\.locked) == [false, true])
        #expect(state.currentPlate == 0)
        #expect(state.plateSettings == first.settings)
        #expect(state.layerGcodes == first.layerGcodes)
        #expect(state.plates[1].layerGcodes == second.layerGcodes)
        #expect(state.history.undo.isEmpty)

        // On an empty plate the project opens without the question; Cancel loads nothing.
        let empty = FakeRepository(readyState())
        let emptyInspector = FakeInspector()
        self.addModel(empty, .success(ModelImportOutcome.Success(model: file)), emptyInspector, FakeSceneFiles())(Self.reference)
        #expect(try single(emptyInspector.loads).load == .project)
        #expect(try !single(emptyInspector.loads).chosen)

        let cancelled = FakeRepository(readyState(Self.cube))
        let cancelledInspector = FakeInspector()
        let cancelling = self.addModel(cancelled, .success(ModelImportOutcome.Success(model: file)), cancelledInspector, FakeSceneFiles())
        cancelling(Self.reference)
        cancelling.openAs(nil)
        #expect(cancelledInspector.loads.isEmpty)
        #expect(!cancelled.state.value.importing)
        #expect(cancelled.state.value.objects == [Self.cube])
    }

    @Test func cancelOfTheLoadsProgressDialogAddsNothingEndsTheBatchAndTellsOfNoErrorAsLoadFilesDoes() async {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let file = ImportedModelFile(path: ModelPath("/imports/first.3mf"), displayName: "first.3mf")
        let adding = addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles())
        inspector.loadProgress = [LoadProgress(percent: 0, file: "first.3mf"), LoadProgress(percent: 35, file: "first.3mf")]
        var shown: LoadProgress?
        inspector.whileLoading = {
            shown = repository.state.value.loadProgress
            adding.cancelLoad()
        }

        adding.loadUnzipped([ModelPath("/imports/first.3mf"), ModelPath("/imports/second.3mf")], [])

        // The dialog showed how far the load got, and its Cancel reached the engine.
        #expect(shown == LoadProgress(percent: 35, file: "first.3mf"))
        #expect(inspector.loadCancelled)
        // The second file of the batch never loads, and the plate keeps what it had.
        #expect(inspector.loads.count == 1)
        let state = repository.state.value
        #expect(state.objects == [Self.cube])
        #expect(!state.importing)
        #expect(state.loadProgress == nil)
        #expect(state.problem == nil)
    }

    @Test func aModelFileOfTheRecentFilesTakesThePlatesPlaceAsLoadProjectOpensIt() async throws {
        let file = ImportedModelFile(path: ModelPath("/imports/part.stl"), displayName: "part.stl")
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        nonisolated(unsafe) var recent: [[ExternalDocumentReference]] = []
        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(), recentProjects: { recent.append($0) })
            .openRecent(Self.reference)

        let load = try single(inspector.loads)
        #expect(load.load == .project)
        // Not ProjectDropDialog's choice, which the engine would remember.
        #expect(!load.chosen)
        let state = repository.state.value
        #expect(!state.importing)
        // The plate was reset: the cube is gone, Undo starts afresh, and Prepare shows.
        #expect(state.objects.count == 1)
        #expect(try !isCalibrationCube(single(state.objects)))
        #expect(state.history.undo.isEmpty)
        #expect(state.projectResets == 1)
        // The project goes by the file's name, unsaved into the model's document, and is not dirty.
        #expect(state.project.name == "part")
        #expect(state.project.document == nil)
        #expect(state.projectUpToDate)
        // set_project_filename() puts the file on top of the recent files.
        #expect(recent == [[Self.reference]])
    }

    @Test func thePreferencesLoadBehaviourDecidesHowA3MFFileOpens() async throws {
        let file = ImportedModelFile(path: ModelPath("/imports/p.3mf"), displayName: "p.3mf")
        func opened(_ plate: PlateState, _ behaviour: String) -> (FakeRepository, FakeInspector) {
            let repository = FakeRepository(plate)
            let inspector = FakeInspector()
            inspector.load = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], project: LoadedProject(plates: [ProjectPlate()]))) }
            addModel(
                repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(),
                preferences((AppConfigKeys.projectLoadBehaviour, behaviour))
            )(Self.reference)
            return (repository, inspector)
        }

        // Load Geometry Only: the objects join the plate, nothing is asked.
        let (_, geometry) = opened(readyState(Self.cube), AppConfigKeys.loadGeometryOnly)
        #expect(try single(geometry.loads).load == .geometry)
        #expect(try !single(geometry.loads).chosen)

        // Always Ask: ProjectDropDialog even over an empty plate.
        let (asked, askedInspector) = opened(readyState(), AppConfigKeys.alwaysAsk)
        #expect(asked.state.value.projectDrop == file.path)
        #expect(askedInspector.loads.isEmpty)

        // Load All: the project takes the place of a plate with objects without asking.
        let (all, allInspector) = opened(readyState(Self.cube), AppConfigKeys.loadAll)
        #expect(try single(allInspector.loads).load == .project)
        #expect(all.state.value.projectDrop == nil)
    }

    @Test func openProjectGoesByTheLoadBehaviourAndTheFileTakesThePlatesPlaceHoweverItLoads() async throws {
        let file = ImportedModelFile(path: ModelPath("/imports/p.3mf"), displayName: "p.3mf")
        func opening(_ behaviour: String) -> (FakeRepository, FakeInspector, AddModelToPlateUseCase) {
            let repository = FakeRepository(readyState(Self.cube))
            let inspector = FakeInspector()
            let addModel = self.addModel(
                repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(),
                preferences((AppConfigKeys.projectLoadBehaviour, behaviour))
            )
            addModel.openProject(Self.reference)
            return (repository, inspector, addModel)
        }

        // Ask When Relevant: load_project() opens a project without asking, over a plate with objects too.
        let (relevant, relevantInspector, _) = opening(AppConfigKeys.askWhenRelevant)
        #expect(try single(relevantInspector.loads).load == .project)
        #expect(relevant.state.value.projectDrop == nil)

        // Load Geometry Only: the geometry alone takes the plate's place, and the project goes by the file, saved into it.
        let (geometry, geometryInspector, _) = opening(AppConfigKeys.loadGeometryOnly)
        #expect(try single(geometryInspector.loads).load == .geometry)
        let state = geometry.state.value
        #expect(!state.importing)
        #expect(try !isCalibrationCube(single(state.objects)))
        #expect(state.projectResets == 1)
        #expect(state.project.name == "p")
        #expect(state.project.document == Self.reference)

        // Always Ask: ProjectDropDialog, whose "Import geometry only" takes the plate's place too.
        let (asked, askedInspector, askedAddModel) = opening(AppConfigKeys.alwaysAsk)
        #expect(asked.state.value.projectDrop == file.path)
        #expect(askedInspector.loads.isEmpty)
        askedAddModel.openAs(.geometry)
        #expect(try single(askedInspector.loads).load == .geometry)
        #expect(try single(askedInspector.loads).chosen)
        #expect(try !isCalibrationCube(single(asked.state.value.objects)))
        #expect(asked.state.value.projectResets == 1)
    }

    @Test func aProjectWhoseObjectsOverrideSettingsOpensOnTheObjectsSettingsAndItsGCodeWarningCanStayAway() async throws {
        let strength = SettingDefinition(
            key: "sparse_infill_density",
            type: .percent,
            label: "Sparse infill density",
            sidetext: "%",
            category: "Strength",
            mode: .simple,
            control: .default,
            enumValues: [],
            enumLabels: [],
            multiline: false,
            fullWidth: false,
            isCode: false,
            height: -1
        )
        let warning = SettingsDialog(
            id: "modified_gcodes", icon: .warning, title: [OrcaText(msgid: "Modified G-code")], text: [OrcaText(msgid: "modified")], question: false,
            yes: nil, no: nil, checkbox: OrcaText(msgid: "Don't show again")
        )
        func opened(_ settings: ModelSettings) -> FakeRepository {
            let ready = readyState()
            let repository = FakeRepository(
                copy(ready) {
                    $0.settingsTabs = ready.settingsTabs.merging(
                        [.print: SettingsTabState(kind: .print, tab: SettingsTab(kind: .print, definitions: [strength.key: strength]))]
                    )
                }
            )
            let inspector = FakeInspector()
            inspector.load = { _ in
                .success(
                    ModelLoadOutcome.Success(
                        objects: [Self.copy(Self.loaded) { $0.settings = settings }], notices: [warning], project: LoadedProject(plates: [ProjectPlate()])
                    )
                )
            }
            addModel(
                repository, .success(ModelImportOutcome.Success(model: ImportedModelFile(path: ModelPath("/imports/p.3mf"), displayName: "p.3mf"))),
                inspector, FakeSceneFiles()
            )
            .openProject(Self.reference)
            return repository
        }

        // ParamsPanel::switch_to_object_if_has_object_configs(): the filament a volume prints with does not count.
        #expect(opened(ModelSettings()).state.value.settingsScope == .global)
        let repository = opened(ModelSettings([strength.key: "20%"]))
        #expect(repository.state.value.settingsScope == .object)

        // "Don't show again" left checked sets no_warn_when_modified_gcodes.
        #expect(repository.state.value.plateNotices == [warning])
        let preferences = self.preferences()
        DismissPlateNoticeUseCase(repository: repository, preferences: preferences, applicationScope: scope)(checked: true)
        #expect(repository.state.value.plateNotices.isEmpty)
        #expect(preferences[AppConfigKeys.noWarnWhenModifiedGcodes] == "true")
    }

    @Test func aSTEPFileWaitsForStepMeshDialogLoadsWithItsValuesAndKeepsThemAndCancelLoadsNothing() async throws {
        let file = ImportedModelFile(path: ModelPath("/imports/part.step"), displayName: "part.step")
        let asked = StepMeshOptions(linearDeflection: 0.003, angleDeflection: 0.5, splitCompound: false)
        let chosen = StepMeshOptions(linearDeflection: 0.01, angleDeflection: 0.25, splitCompound: true)

        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        inspector.stepMeshAsked = asked
        let preferences = self.preferences()
        let prompt = StepMeshPrompt(inspector: inspector, preferences: preferences, repository: repository)
        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(), preferences, prompt)(Self.reference)
        // The dialog waits with the values the engine gave, and counts the file's triangles.
        #expect(repository.state.value.stepMesh == StepMeshQuestion(source: file.path, options: asked))
        #expect(await prompt.triangleCount(0.01, 0.25) == 1234)

        prompt.answer(StepMeshChoice(options: chosen, dontShowAgain: true))
        // The load goes on with the answer, where Kotlin's Unconfined resumes it within answer().
        await scope.idle()
        #expect(repository.state.value.stepMesh == nil)
        #expect(inspector.stepMeshes == [nil, chosen])
        #expect(repository.state.value.objects.count == 1)
        // The dialog's OK keeps its values, and "Don't show again" turns it off.
        #expect(preferences[AppConfigKeys.enableStepMeshSetting] == "false")

        let cancelled = FakeRepository(readyState())
        let cancelledInspector = FakeInspector()
        cancelledInspector.stepMeshAsked = asked
        let cancelling = StepMeshPrompt(inspector: cancelledInspector, preferences: self.preferences(), repository: cancelled)
        addModel(cancelled, .success(ModelImportOutcome.Success(model: file)), cancelledInspector, FakeSceneFiles(), self.preferences(), cancelling)(Self.reference)
        cancelling.answer(nil)
        await scope.idle()
        #expect(cancelled.state.value.objects.isEmpty)
        #expect(!cancelled.state.value.importing)
        #expect(cancelledInspector.stepFileReleased)
    }

    @Test func aRememberedChoiceAnswersTheQuestionAboutAnUnsavedProjectAndTickingTheBoxRemembersOne() async {
        let ready = readyState(Self.cube)
        let changed = copy(ready) { $0.history = PlateHistory(undo: [ready.snapshot()]) }
        func lifecycle(_ repository: FakeRepository, _ preferences: AppPreferences) -> ProjectLifecycleUseCase {
            ProjectLifecycleUseCase(
                repository: repository,
                saveProject: SaveProjectUseCase(
                    inspector: FakeInspector(), thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(),
                    repository: repository, applicationScope: scope
                ) { _, _ in nil },
                presetManager: FakePresetManager(),
                settingsEditor: NoSettingsEditor(),
                platePresets: { _, _ in },
                applicationScope: scope,
                preferences: preferences
            )
        }

        // "no" remembered: the new project starts without the question.
        let remembered = FakeRepository(changed)
        lifecycle(remembered, preferences((AppConfigKeys.saveProjectChoise, "no"))).newProject()
        #expect(remembered.state.value.projectPrompt == nil)
        #expect(remembered.state.value.objects.isEmpty)

        // No with "Remember my choice." ticked keeps "no" for the next time.
        let asking = FakeRepository(changed)
        let preferences = self.preferences()
        do {
            let lifecycle = lifecycle(asking, preferences)
            lifecycle.newProject()
            lifecycle.answerSaveChanges(false, remember: true)
        }
        // The new project goes on with the answer, where Kotlin's Unconfined resumes it within answerSaveChanges().
        await scope.idle()
        #expect(preferences[AppConfigKeys.saveProjectChoise] == "no")
        #expect(asking.state.value.objects.isEmpty)
    }

    @Test func aNewProjectKeepsOnlyTheTickedPresetChangesAndAProjectThatLoadsSavesThePresetsWithoutTheUntickedOnes() async throws {
        let ready = readyState(Self.cube)
        let changed = copy(ready) { $0.history = PlateHistory(undo: [ready.snapshot()]) }
        func change(_ id: String) -> PresetChange {
            PresetChange(
                id: id,
                category: [OrcaText(msgid: "Quality")],
                group: [OrcaText(msgid: "Layer height")],
                label: [OrcaText(msgid: id)],
                oldValue: [],
                newValue: []
            )
        }
        let dirty = DirtyPreset(
            kind: .print, name: "My process", canOverwrite: true, saveName: "", saveNameCopySuffix: false,
            changes: [change("layer_height"), change("wall_loops")]
        )
        let unticked: LinkedHashMap<PresetKind, [String]> = [.print: ["wall_loops"]]
        // Kotlin's `object : PresetManager by FakePresetManager()`, which keeps what it was asked with.
        final class Keeping: PresetManagerBy, @unchecked Sendable {
            private let dirty: DirtyPreset
            var keptChanges: LinkedHashMap<PresetKind, [String]>?

            init(_ base: any PresetManager, _ dirty: DirtyPreset) {
                self.dirty = dirty
                super.init(base)
            }

            override func dirtyPresets() async -> DirtyPresetsOutcome { .success(DirtyPresetsOutcome.Success(presets: [dirty])) }

            override func resetProjectPresets(kept: LinkedHashMap<PresetKind, [String]>?) async -> PresetsOutcome {
                keptChanges = kept
                return .success(PresetsOutcome.Success(presets: PlateUseCasesTests.presets))
            }
        }
        // Kotlin's `object : PresetSettingsEditor by NoSettingsEditor`.
        final class Saving: NoSettingsEditor, @unchecked Sendable {
            var saved: [Pair<String, [String]>] = []

            override func savePreset(kind: PresetKind, name: String, detach: Bool, saveToProject: Bool, unticked: [String]) async -> PresetSettingsOutcome {
                saved.append(Pair(name, unticked))
                return .failure(PresetSettingsOutcome.Failure(message: "not used"))
            }
        }
        let presetManager = Keeping(FakePresetManager(), dirty)
        let editor = Saving()
        func lifecycle(_ repository: FakeRepository) -> ProjectLifecycleUseCase {
            ProjectLifecycleUseCase(
                repository: repository,
                saveProject: SaveProjectUseCase(
                    inspector: FakeInspector(), thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(),
                    repository: repository, applicationScope: scope
                ) { _, _ in nil },
                presetManager: presetManager,
                settingsEditor: editor,
                platePresets: { _, _ in },
                applicationScope: scope,
                preferences: preferences((AppConfigKeys.saveProjectChoise, "no"))
            )
        }
        func prompt(_ repository: FakeRepository) throws -> ProjectPrompt.PresetChanges {
            guard case .presetChanges(let prompt) = repository.state.value.projectPrompt else {
                return try #require(nil as ProjectPrompt.PresetChanges?)
            }
            return prompt
        }

        // check_and_keep_current_preset_changes(): Transfer keeps the ticked changes for the new project.
        let creating = FakeRepository(changed)
        do {
            let lifecycle = lifecycle(creating)
            lifecycle.newProject()
            let prompt = try prompt(creating)
            #expect(prompt.caption == OrcaText(msgid: "Creating a new project"))
            #expect(prompt.transfer)
            lifecycle.answerPresetChanges(.transfer(PresetChangesAnswer.Transfer(unticked: unticked)))
        }
        // The new project goes on with the answer, where Kotlin's Unconfined resumes it within answerPresetChanges().
        await scope.idle()
        #expect(presetManager.keptChanges == unticked)
        #expect(creating.state.value.objects.isEmpty)

        // check_and_save_current_preset_changes(): Save reverts the unticked changes, then saves.
        let loading = FakeRepository(changed)
        nonisolated(unsafe) var confirmed: Bool?
        do {
            let lifecycle = lifecycle(loading)
            scope.launch { confirmed = await lifecycle.confirm(newProject: false) }
            let prompt = try prompt(loading)
            #expect(prompt.caption == OrcaText(msgid: "Load project"))
            #expect(!prompt.transfer)
            lifecycle.answerPresetChanges(.save(PresetChangesAnswer.Save(names: [:], unticked: unticked)))
        }
        await scope.idle()
        #expect(confirmed == true)
        #expect(editor.saved == [Pair("My process", ["wall_loops"])])
    }

    @Test func otherPresetsStarAProjectOnlyOnceItHasAFileAndAChangeOfThemAsksForASave() throws {
        let ready = readyState(Self.cube)
        let untitled = copy(ready) { $0.project = ready.projectBaseline() }
        let presets = try #require(untitled.presets)
        let other = copy(untitled) { $0.presets = Self.copy(presets) { $0.selection.process = ProfileId("other process") } }

        // ProjectDirtyStateManager::update_from_presets() compares the presets only of a project with a file.
        #expect(!other.projectDirty)
        #expect(copy(other) { $0.project.document = ExternalDocumentReference("content://box") }.projectDirty)
        // The colours are the project config's, which counts for any project.
        #expect(copy(untitled) { $0.presets = Self.copy(presets) { $0.filamentColors = ["#123456"] } }.projectDirty)

        // put_other_changes(): the plate with objects is no longer up to date, nor is its backup.
        #expect(untitled.projectUpToDate)
        let changed = other.withOtherChanges()
        #expect(!changed.projectUpToDate)
        #expect(changed.project.otherChangesBackup)
        // Saving takes both back (up_to_date(true, false) and up_to_date(true, true)).
        #expect(copy(changed) { $0.project = changed.projectBaseline() }.projectUpToDate)
    }

    @Test func aSavedProjectGoesByItsDocumentsNameAndSaveWritesThatDocumentAgain() async throws {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.layerGcodes = [LayerGcode(printZ: 2.0, type: .pausePrint)] })
        let inspector = FakeInspector()
        var saved: [LayerGcode]?
        inspector.saveProject = { _, _, plates in
            // Kotlin's single() throws for another number of plates, which leaves nothing saved here.
            saved = plates.count == 1 ? plates[0].layerGcodes : nil
            return .success
        }
        let documents = FakeDocuments(name: "Box.3mf")
        let save = SaveProjectUseCase(
            inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: documents, repository: repository,
            applicationScope: scope
        ) { _, _ in nil }
        let document = ExternalDocumentReference("content://documents/box")

        #expect(save.needsDocument)
        #expect(repository.state.value.projectDirty)
        save(document)

        #expect(repository.state.value.project.name == "Box")
        #expect(repository.state.value.project.document == document)
        // What was saved is the project now.
        #expect(!repository.state.value.projectDirty)
        #expect(saved == [LayerGcode(printZ: 2.0, type: .pausePrint)])
        #expect(!save.needsDocument)
        save()
        #expect(documents.copied.map(\.second) == [document, document])

        // A document that cannot be written gets OrcaSlicer's message box, and the project keeps its name.
        let failing = SaveProjectUseCase(
            inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: FakeDocuments(succeeds: false),
            repository: repository, applicationScope: scope
        ) { _, _ in nil }
        failing(ExternalDocumentReference("content://documents/other"))
        #expect(try single(repository.state.value.plateNotices).id == "save_project_failed")
        #expect(repository.state.value.project.name == "Box")
        #expect(repository.state.value.project.document == document)
    }

    @Test func aPresetChangedSinceTheProjectWasSavedStarsTheProjectUntilItIsSavedAgain() async throws {
        let process = PresetSettings(
            kind: .print,
            preset: "process",
            label: "* process",
            dirty: true,
            savedDirty: true,
            isDefault: false,
            isSystem: true,
            hasParent: true,
            canDelete: false,
            mode: .simple,
            pages: [],
            activePage: "",
            settings: [],
            saveName: "process",
            saveNameCopySuffix: true
        )
        let ready = readyState()
        let repository = FakeRepository(copy(ready) { $0.project = ready.projectBaseline() })
        #expect(!repository.state.value.projectDirty)
        repository.update { $0.settingsTabs = $0.settingsTabs.merging([.print: SettingsTabState(kind: .print, settings: process)]) }
        // GUI_App::has_unsaved_preset_changes()
        #expect(repository.state.value.projectDirty)

        // Kotlin's `object : PresetManager by FakePresetManager()`, which counts the saves.
        final class SavingPresetManager: PresetManagerBy, @unchecked Sendable {
            var savedPresets = 0

            override func updateSavedPresets() async {
                savedPresets += 1
            }
        }
        let presetManager = SavingPresetManager(FakePresetManager())
        let save = SaveProjectUseCase(
            inspector: FakeInspector(),
            thumbnails: { _, _, _, _, _, _, _ in [] },
            sceneFiles: FakeSceneFiles(),
            documents: FakeDocuments(name: "Box.3mf"),
            repository: repository,
            applicationScope: scope,
            presetManager: presetManager
        ) { _, _ in nil }
        save(ExternalDocumentReference("content://documents/box"))

        #expect(presetManager.savedPresets == 1)
        #expect(!repository.state.value.projectDirty)
        // The preset keeps its changes; only the project has them now.
        #expect(try #require(repository.state.value.settingsTabs[.print]?.settings).dirty)
    }

    @Test func aSlicedPlatesFileCarriesThePlatesGCodeAndSliceInfoAndTheProjectKeepsItsName() async throws {
        let result = PlateSliceResult(
            jobId: SliceJobId("old"), objects: [Self.cube], gcode: OutputPath("/gcode/box.gcode"), statistics: Self.statistics,
            sliceInfo: ScenePath("/scene/box.slice.json")
        )
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        var plate: ProjectPlate?
        inspector.saveProject = { _, _, plates in
            // Kotlin's single() throws for another number of plates, which leaves nothing saved here.
            plate = plates.count == 1 ? plates[0] : nil
            return .success
        }
        let documents = FakeDocuments()
        let save = SaveProjectUseCase(
            inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: documents, repository: repository,
            applicationScope: scope
        ) { _, _ in nil }
        let document = ExternalDocumentReference("content://documents/box")

        nonisolated(unsafe) var exported: [Bool] = []
        // MainFrame::can_export_gcode(): nothing to export before the plate is sliced.
        scope.launch { exported.append(await save.exportSliced(document, all: false)) }
        repository.update { $0.result = result }
        #expect(save.slicedName() == "box.gcode.3mf")
        scope.launch { exported.append(await save.exportSliced(document, all: false)) }

        #expect(exported == [false, true])

        #expect(inspector.savedSlices == [.current])
        #expect(plate?.gcode == OutputPath("/gcode/box.gcode"))
        #expect(plate?.sliceInfo == ScenePath("/scene/box.slice.json"))
        #expect(try single(documents.copied).second == document)
        // Silence: the project is not saved by it.
        #expect(repository.state.value.project.document == nil)
        #expect(repository.state.value.projectDirty)
    }

    @Test func aNewProjectAsksToSaveAChangedPlateFirstAndStartsAfreshUnlessCancelled() async throws {
        func lifecycle(_ repository: FakeRepository, _ inspector: FakeInspector, _ documents: FakeDocuments) -> ProjectLifecycleUseCase {
            ProjectLifecycleUseCase(
                repository: repository,
                saveProject: SaveProjectUseCase(
                    inspector: inspector, thumbnails: { _, _, _, _, _, _, _ in [] }, sceneFiles: FakeSceneFiles(), documents: documents,
                    repository: repository, applicationScope: scope
                ) { _, _ in nil },
                presetManager: FakePresetManager(),
                settingsEditor: NoSettingsEditor(),
                platePresets: { _, _ in },
                applicationScope: scope,
                preferences: preferences()
            )
        }
        let ready = readyState(Self.cube)
        let changed = copy(ready) { $0.history = PlateHistory(undo: [ready.snapshot()]) }

        // Cancel: the plate stays.
        let cancelled = FakeRepository(changed)
        let cancelling = lifecycle(cancelled, FakeInspector(), FakeDocuments())
        #expect(cancelled.state.value.projectDirty)
        cancelling.newProject()
        #expect(cancelled.state.value.projectPrompt == .saveChanges)
        cancelling.answerSaveChanges(nil)
        // The new project goes on with the answer, where Kotlin's Unconfined resumes it within answerSaveChanges().
        await scope.idle()
        #expect(cancelled.state.value.objects == [Self.cube])
        #expect(cancelled.state.value.projectPrompt == nil)

        // No: a new, untitled project.
        let dropped = FakeRepository(changed)
        do {
            let lifecycle = lifecycle(dropped, FakeInspector(), FakeDocuments())
            lifecycle.newProject()
            lifecycle.answerSaveChanges(false)
        }
        await scope.idle()
        let fresh = dropped.state.value
        #expect(fresh.objects.isEmpty)
        #expect(fresh.history == PlateHistory())
        #expect(fresh.project.name == nil)
        #expect(!fresh.projectDirty)

        // Yes: Save Project asks for a document, saves, and the new project follows.
        let saving = FakeRepository(changed)
        let inspector = FakeInspector()
        var saved = false
        inspector.saveProject = { _, _, _ in
            saved = true
            return .success
        }
        let documents = FakeDocuments(name: "Box.3mf")
        do {
            let lifecycle = lifecycle(saving, inspector, documents)
            lifecycle.newProject()
            lifecycle.answerSaveChanges(true)
            // The answer goes on to the next question on another task, where Kotlin's Unconfined asks it within answerSaveChanges().
            _ = try await saving.state.first { $0.projectPrompt == .saveAs }
            #expect(saving.state.value.projectPrompt == .saveAs)
            lifecycle.saveTo(ExternalDocumentReference("content://documents/box"))
        }
        await scope.idle()
        #expect(saved)
        #expect(documents.copied.count == 1)
        #expect(saving.state.value.objects.isEmpty)
    }

    @Test func aQuestionOfTheLoadWaitsOnThePlateAndTheLoadGoesOnWithTheAnswer() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let file = ImportedModelFile(path: ModelPath("/imports/stacked.amf"), displayName: "stacked.amf")
        let inspector = FakeInspector()
        inspector.load = { answers in
            if answers.keys.contains("multipart_object") {
                .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [Self.notice]))
            } else {
                .question(ModelLoadOutcome.Question(question: Self.question, notices: [Self.notice]))
            }
        }
        let files = FakeSceneFiles()
        let addModel = self.addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, files)

        addModel(Self.reference)

        let asked = repository.state.value
        #expect(asked.importing)
        #expect(asked.plateQuestion?.question == Self.question)
        #expect(
            asked.plateQuestion?.request
                == .import(
                    PlateRequest.Import(
                        files: ImportFiles(file: file.path),
                        batch: ImportBatch(document: Self.reference, displayName: "stacked.amf", namesProject: true)
                    )
                )
        )
        #expect(asked.plateNotices == [Self.notice])
        #expect(asked.objects == [Self.cube])
        // Nothing the load wrote before it asked stays.
        #expect(files.deletedImports == files.importPrefixes)

        DismissPlateNoticeUseCase(repository: repository, preferences: preferences(), applicationScope: scope)()
        addModel.answer(true)

        let loaded = repository.state.value
        #expect(inspector.loads.last?.answers == ["multipart_object": true])
        #expect(inspector.loads.last?.source == file.path)
        #expect(!loaded.importing)
        #expect(loaded.plateQuestion == nil)
        #expect(loaded.objects.count == 2)
        // The message box the first load showed does not show again.
        #expect(loaded.plateNotices.isEmpty)
    }

    @Test func modelFilesPickedAtOnceLoadTogetherAndObjectsThatKeepTheirPlacesAreSplitAfter() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let body = ImportedModelFile(path: ModelPath("/imports/body.stl"), displayName: "body.stl")
        let lid = ImportedModelFile(path: ModelPath("/imports/lid.stl"), displayName: "lid.stl")
        let references = [ExternalDocumentReference("content://body"), ExternalDocumentReference("content://lid")]
        let question = copy(Self.question) {
            $0.id = "multiple_files_parts"
            $0.checkbox = OrcaText(msgid: "Auto-Drop")
            $0.checked = true
        }
        let inspector = FakeInspector()
        inspector.load = { answers in
            if answers.keys.contains("multiple_files_parts") {
                .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], splitToObjects: true))
            } else {
                .question(ModelLoadOutcome.Question(question: question, notices: []))
            }
        }
        let addModel = self.addModel(
            repository, .success(ModelImportOutcome.Success(model: body)), inspector, FakeSceneFiles(),
            importedBy: { .success(ModelImportOutcome.Success(model: $0 == references.first ? body : lid)) }
        )

        addModel(references)

        // add_file(): one load_files() of both, which asks whether they make one object.
        let asked = try single(inspector.loads)
        #expect(asked.sources == [body.path, lid.path])
        #expect(asked.askMulti)
        #expect(repository.state.value.plateQuestion?.question == question)

        addModel.answer(false, false)

        #expect(inspector.loads.last?.answers == ["multiple_files_parts": false, "multiple_files_parts#checked": false])
        // The one object they loaded as is split into objects that keep their places.
        #expect(try single(inspector.edits).edit == .splitToObjectsKeepingZ)
        // A plate without a name takes the first file's.
        #expect(repository.state.value.project.name == "body")
    }

    @Test func a3MFFileAmongTheFilesPickedOpensFirstAndTheOtherFilesLoadAfterItAsGeometry() async {
        let repository = FakeRepository(readyState(Self.cube))
        let project = ImportedModelFile(path: ModelPath("/imports/box.3mf"), displayName: "box.3mf")
        let lid = ImportedModelFile(path: ModelPath("/imports/lid.stl"), displayName: "lid.stl")
        let references = [ExternalDocumentReference("content://lid"), ExternalDocumentReference("content://box")]
        let inspector = FakeInspector()
        let preferences = self.preferences((AppConfigKeys.projectLoadBehaviour, AppConfigKeys.loadGeometryOnly))
        let addModel = self.addModel(
            repository, .success(ModelImportOutcome.Success(model: lid)), inspector, FakeSceneFiles(), preferences,
            importedBy: { .success(ModelImportOutcome.Success(model: $0 == references.first ? lid : project)) }
        )

        addModel(references)

        #expect(inspector.loads.map(\.sources) == [[project.path], [lid.path]])
        #expect(!inspector.loads.contains { $0.askMulti })
        #expect(!repository.state.value.importing)
        #expect(repository.state.value.objects.count == 3)
    }

    @Test func anEditedObjectTakesThePlaceOfTheOneItWasAndItsOldMeshesGo() async throws {
        let other = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })])
        let repository = FakeRepository(readyState(Self.cube, other))
        let inspector = FakeInspector()
        let files = FakeSceneFiles()

        EditPlateObjectUseCase(inspector: inspector, sceneFiles: files, repository: repository, applicationScope: scope)(Self.cube.mesh, .splitToParts)

        let state = repository.state.value
        #expect(!state.editing)
        #expect(try single(inspector.edits) == FakeInspector.Edit(index: 0, edit: .splitToParts, volume: nil, answers: [:]))
        #expect(state.objects.map(\.mesh) == [try single(Self.loaded.instances).inspection.mesh, other.mesh])
        #expect(state.selectedInstances == [PlateInstanceId(mesh: try single(Self.loaded.instances).inspection.mesh)])
        // The object before the edit waits for Undo.
        #expect(try single(state.history.undo).objects == [Self.cube, other])
    }
}
