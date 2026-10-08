// Port of :domain PlateUseCasesTest.kt of the Android version: the suite and
// its helpers. Its tests are in PlateUseCasesTests+<Part>.swift, its fakes and
// constants in PlateUseCasesTestFakes.swift.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import StorageAPI
import Testing

@Suite struct PlateUseCasesTests {
    // Unconfined runs launched work immediately, so each test reads the final state.
    let scope = AppScope(immediate: true)

    func startEngine(
        _ engine: FakeEngine,
        _ presets: FakePresetManager,
        _ inspector: FakeInspector,
        _ repository: FakeRepository,
        _ files: FakeSceneFiles = FakeSceneFiles(),
        cache: any PlateCache = NoPlateCache(),
        onStarting: @escaping () -> Void = {}
    ) -> StartEngineUseCase {
        // Kotlin's `object : PresetManager by presets`, which tells onStarting before the presets.
        final class Starting: PresetManagerBy, @unchecked Sendable {
            private let onStarting: () -> Void

            init(_ presets: FakePresetManager, _ onStarting: @escaping () -> Void) {
                self.onStarting = onStarting
                super.init(presets)
            }

            override func presets() async -> PresetsOutcome {
                onStarting()
                return await base.presets()
            }
        }
        return StartEngineUseCase(
            getEngineStatus: GetEngineStatusUseCase(engine: engine),
            presetManager: Starting(presets, onStarting),
            platePresets: platePresets(inspector, repository, files, cache),
            sceneFiles: files,
            plateCache: cache,
            repository: repository,
            preferences: preferences()
        )
    }

    /// The Preferences as the engine reports them once it has started.
    func preferences(_ values: (String, String)...) -> AppPreferences {
        let preferences = AppPreferences(store: FakeAppConfig(LinkedHashMap(values)))
        // Kotlin's runBlocking: the fake configuration answers at once, so the
        // immediate scope has loaded the values when launch returns.
        scope.launch { await preferences.load() }
        precondition(!preferences.values.value.isEmpty, "The preferences did not load at once")
        return preferences
    }

    func settingsTabs(_ repository: any PlateRepository) -> PresetSettingsTabs {
        PresetSettingsTabs(editor: NoSettingsEditor(), presetManager: FakePresetManager(), flushVolumes: Self.noFlushUpdates, repository: repository, applicationScope: scope)
    }

    func platePresets(
        _ inspector: FakeInspector,
        _ repository: FakeRepository,
        _ files: FakeSceneFiles = FakeSceneFiles(),
        _ cache: any PlateCache = NoPlateCache()
    ) -> PlatePresets {
        PlatePresets(
            inspector: inspector,
            sceneFiles: files,
            plateCache: cache,
            repository: repository,
            placePlateObjects: placePlateObjects(inspector, repository),
            settingsTabs: PresetSettingsTabs(
                editor: NoSettingsEditor(),
                presetManager: FakePresetManager(),
                flushVolumes: Self.noFlushUpdates,
                repository: repository,
                applicationScope: scope
            )
        )
    }

    /// "Auto slice after changes" on, with [delay] seconds.
    func autoSlice(_ engine: FakeEngine, _ repository: any PlateRepository, delay: String) -> AutoSliceUseCase {
        AutoSliceUseCase(
            preferences: preferences((AppConfigKeys.autoSliceAfterChange, "true"), (AppConfigKeys.autoSliceChangeDelaySeconds, delay)),
            slicePlate: slicePlate(engine, repository),
            cancelSlicing: CancelPlateSlicingUseCase(cancelSlice: CancelSliceUseCase(engine: engine), repository: repository, applicationScope: scope),
            repository: repository,
            applicationScope: scope
        )
    }

    func slicePlate(
        _ engine: FakeEngine,
        _ repository: any PlateRepository,
        _ files: FakeSceneFiles = FakeSceneFiles(),
        thumbnails: @escaping PlateThumbnailRenderer = { _, _, _, _, _, _, _ in [] }
    ) -> SlicePlateUseCase {
        SlicePlateUseCase(
            sliceModel: SliceModelUseCase(engine: engine),
            renderThumbnails: RenderThumbnailsUseCase(engine: engine, renderer: thumbnails, sceneFiles: files),
            outputs: { OutputPath("/gcode/\($0).gcode") },
            sceneFiles: files,
            repository: repository,
            applicationScope: scope
        )
    }

    // preferences and stepMeshPrompt nil stand for Kotlin's defaults,
    // preferences() and StepMeshPrompt(inspector, preferences, repository),
    // which a Swift default cannot call.
    func addModel(
        _ repository: any PlateRepository,
        _ imported: ModelImportOutcome,
        _ inspector: FakeInspector,
        _ files: FakeSceneFiles,
        _ preferences: AppPreferences? = nil,
        _ stepMeshPrompt: StepMeshPrompt? = nil,
        recentProjects: RecentProjects? = nil,
        platePresets: @escaping PresetsApplier = { _, _ in },
        /// The file of every document picked; [imported] for all by default.
        importedBy: ((ExternalDocumentReference) -> ModelImportOutcome)? = nil
    ) -> AddModelToPlateUseCase {
        let preferences = preferences ?? self.preferences()
        let stepMeshPrompt = stepMeshPrompt ?? StepMeshPrompt(inspector: inspector, preferences: preferences, repository: repository)
        return AddModelToPlateUseCase(
            importModel: ImportModelUseCase(importer: ModelFileImporterOf { reference in importedBy?(reference) ?? imported }),
            inspector: inspector,
            sceneFiles: files,
            repository: repository,
            placePlateObjects: PlacePlateObjectsUseCase(placeModels: PlaceModelsUseCase(inspector: inspector), repository: repository, applicationScope: scope),
            presetManager: FakePresetManager(),
            platePresets: platePresets,
            confirmClose: { _ in true },
            applicationScope: scope,
            preferences: preferences,
            stepMeshPrompt: stepMeshPrompt,
            editPlateObject: EditPlateObjectUseCase(inspector: inspector, sceneFiles: files, repository: repository, applicationScope: scope),
            recentProjects: recentProjects
        )
    }

    func assertIsCube(_ plateObject: PlateObject?, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(isCalibrationCube(plateObject), "Expected the calibration cube, got \(String(describing: plateObject))", sourceLocation: sourceLocation)
    }

    func placePlateObject(_ inspector: FakeInspector, _ repository: FakeRepository) -> PlacePlateObjectUseCase {
        PlacePlateObjectUseCase(placeModel: PlaceModelUseCase(inspector: inspector), repository: repository, applicationScope: scope)
    }

    func placePlateObjects(_ inspector: FakeInspector, _ repository: FakeRepository) -> PlacePlateObjectsUseCase {
        PlacePlateObjectsUseCase(placeModels: PlaceModelsUseCase(inspector: inspector), repository: repository, applicationScope: scope)
    }

    func translated(_ x: Double, _ y: Double, _ z: Double) -> Transform3 {
        var columns = Self.inspection.placement.columns
        columns[12] = x
        columns[13] = y
        columns[14] = z
        return Transform3(columns: columns)
    }

    /// [placement] shifted along X.
    func moved(_ placement: Transform3, _ x: Double) -> Transform3 {
        Transform3(columns: placement.columns.enumerated().map { index, value in index == 12 ? value + x : value })
    }

    func readyState(_ objects: PlateObject...) -> PlateState {
        PlateState(
            engine: EngineState(availability: .ready, version: EngineVersion("orca")),
            presets: Self.presets,
            objects: objects
        )
    }

    /// A plate whose printer prints with two filaments.
    func twoFilaments(_ objects: PlateObject...) -> PlateState {
        // Swift cannot pass the variadic objects on: readyState(*objects).
        copy(readyState()) {
            $0.objects = objects
            $0.presets = Self.twoFilaments
        }
    }
}

// Kotlin's member extension of the test class.
extension PlateState {
    /// The copies judged against the plate at [index]: inside it when [onPlate] puts their object there.
    func judgedOn(_ index: Int, _ onPlate: LinkedHashMap<ScenePath, Int>) -> PlateState {
        var state = self
        state.objects = objects.map { plateObject in
            let fit: BuildVolumeFit = onPlate[plateObject.mesh] == index ? .inside : .outside
            return plateObject.withInstances(
                plateObject.instances.map { instance in
                    var judged = instance
                    judged.inspection.fit = fit
                    return judged
                }
            )
        }
        return state
    }
}
