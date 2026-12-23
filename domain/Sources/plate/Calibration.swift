import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// The tests of the Calibration menu (MainFrame's calibration items and
/// Plater::calib_*): a new project named after the test once the user agreed
/// to leave the one before (Plater::new_project), the test's model on the
/// plate with the values of the presets it prints with, and the plate's print
/// told the test (Print::set_calib_params) when the test tells it. What the
/// test added is selected, as load_files() selects what it added.
public final class CalibrateUseCase: Sendable {
    private let projectLifecycle: ProjectLifecycleUseCase
    private let inspector: any PlateInspector
    private let presetManager: any PresetManager
    private let platePresets: PresetsApplier
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(
        projectLifecycle: ProjectLifecycleUseCase,
        inspector: any PlateInspector,
        presetManager: any PresetManager,
        platePresets: @escaping PresetsApplier,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        self.projectLifecycle = projectLifecycle
        self.inspector = inspector
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ params: CalibrationParams) {
        guard let test = Self.testOf(params) else { return }
        start(test, params: params, refusal: { await self.refusalOf(params) }) { selection, prefix in
            await self.inspector.prepareCalibration(params: params, profiles: selection, prefix: prefix)
        }
    }

    /// ORCA-Belt: what Plater::calib_pa() and calib_temp() refuse on a belt
    /// printer before the current project is replaced, as a message box; null
    /// for a test the printer may print.
    private func refusalOf(_ params: CalibrationParams) async -> SettingsDialog? {
        if !Self.beltChecked.contains(params.mode) { return nil }
        guard let profiles = repository.state.value.profiles else { return nil }
        guard case .success(let success) = await inspector.describeCalibrationPrinter(profiles: profiles) else { return nil }
        let printer = success.printer
        switch params.mode {
        // PA Line / PA Pattern have the belt plumbing in place but are not validated yet.
        case .paLine, .paPattern:
            if !printer.beltTilted { return nil }
            return SettingsDialog(
                id: "belt_calib_pa",
                icon: .warning,
                title: [],
                text: [OrcaText(msgid: "PA Line and PA Pattern tests are not enabled yet on belt printers.\nPlease use the PA Tower method instead.")],
                question: false,
                yes: nil,
                no: nil
            )
        // A belt provini tower exists only for the ranges it was embossed for, and another
        // range's model would print numbers that do not match its temperatures.
        default:
            let start = params.start.roundToInt()
            let end = params.end.roundToInt()
            if params.testModel < 1 || !printer.beltPrinter || printer.beltTempTowers.contains(BeltTempTower(start: start, end: end)) { return nil }
            return SettingsDialog(
                id: "belt_temp_tower",
                icon: .error,
                title: [OrcaText(msgid: "Temperature tower")],
                text: [
                    OrcaText(
                        msgid: "No belt temperature tower is available for the range %1% to %2%℃. "
                            + "Use a range the tower models cover, for example 230 to 190.",
                        args: [String(start), String(end)]
                    ),
                ],
                question: false,
                yes: nil,
                no: nil
            )
        }
    }

    /// Plater::calib_flowrate(), which tells the plate's print no calibration.
    public func callAsFunction(_ flowRate: FlowRateCalibration) {
        let test = if flowRate.linear && flowRate.pass == 1 {
            Test(projectName: "Orca YOLO Flow Calibration", modelFile: "Orca-LinearFlow.3mf")
        } else if flowRate.linear {
            Test(projectName: "Orca YOLO Flow Calibration - Perfectionist version", modelFile: "Orca-LinearFlow_fine.3mf")
        } else {
            Test(projectName: "Flowrate Test - Pass\(flowRate.pass)", modelFile: "flowrate-test-pass\(flowRate.pass).3mf")
        }
        start(test, params: nil) { selection, prefix in
            await self.inspector.prepareFlowRateCalibration(test: flowRate, profiles: selection, prefix: prefix)
        }
    }

    private func start(
        _ test: Test,
        params: CalibrationParams?,
        refusal: @escaping @Sendable () async -> SettingsDialog? = { nil },
        _ prepare: @escaping @Sendable (SlicingProfileSelection, ScenePath) async -> ModelLoadOutcome
    ) {
        applicationScope.launch {
            if let box = await refusal() {
                self.repository.update { $0.plateNotices = $0.plateNotices + [box] }
                return
            }
            if Task.isCancelled { return }
            if !(await self.projectLifecycle.startNewProject(name: test.projectName)) { return }
            var profiles: SlicingProfileSelection?
            self.repository.update { state in
                profiles = state.busy ? nil : state.profiles
                if profiles != nil {
                    state.importing = true
                    state.problem = nil
                }
            }
            guard let selection = profiles else { return }
            let prefix = self.sceneFiles.newImportPrefix()
            // Kotlin turns what the engine throws into a failure; the Swift port
            // answers without throwing. A cancellation leaves the plate as it was.
            let outcome = await prepare(selection, prefix)
            if Task.isCancelled {
                self.sceneFiles.deleteImport(prefix: prefix)
                self.repository.update { $0.importing = false }
                return
            }
            if case .success = outcome {} else { self.sceneFiles.deleteImport(prefix: prefix) }
            // The test changed the presets it prints with (Tab::reload_config()).
            let presets: PresetsOutcome? = if case .success(let success) = outcome, success.presetsChanged {
                await self.presetManager.presets()
            } else {
                nil
            }
            if Task.isCancelled { return }
            self.repository.update { state in
                switch outcome {
                case .success(let outcome):
                    // An object of no file names its G-code after itself, as a primitive does.
                    let added = outcome.objects.map { loaded in loaded.toPlateObject(test.modelFile.ifEmpty(loaded.name)) }
                    // PartPlateList::create_plate(): the plates the PA pattern's
                    // handles fill beyond the ones there are.
                    let plates = state.plates + Array(repeating: PartPlate(), count: max(outcome.plateCount - state.plates.count, 0))
                    var loaded = state
                    loaded.importing = false
                    loaded.objects = state.objects + added
                    loaded.selectedInstances = added.allCopies()
                    loaded.selectedPart = nil
                    loaded.selectedRange = nil
                    loaded.plates = plates.enumerated().map { index, plate in
                        guard index == state.currentPlate else { return plate }
                        var calibrated = plate
                        calibrated.calibration = outcome.calibration ?? params
                        return calibrated
                    }
                    loaded.paPattern = params.flatMap { $0.mode == .paPattern ? $0 : nil }
                    // model().plates_custom_gcodes of the current plate the test set (the belt provini's M104s).
                    if !outcome.layerGcodes.isEmpty { loaded.layerGcodes = outcome.layerGcodes }
                    loaded.presets = if case .success(let success)? = presets { success.presets } else { state.presets }
                    loaded.plateNotices = state.plateNotices + outcome.notices
                    loaded.result = nil
                    state = loaded
                case .failure(let outcome):
                    state.importing = false
                    state.problem = PlateProblem(kind: .importFailed, detail: outcome.message)
                    state.plateNotices = state.plateNotices + outcome.notices
                // A calibration loads OrcaSlicer's own models, which ask nothing and show no progress dialog.
                case .question, .stepMesh, .texture, .cancelled:
                    state.importing = false
                }
            }
            if let presets { await self.platePresets(selection, presets) }
        }
    }

    /// A test of the menu: the project it starts and the file of its model under resources/calib.
    private final class Test: Sendable {
        let projectName: String
        let modelFile: String

        init(projectName: String, modelFile: String) {
            self.projectName = projectName
            self.modelFile = modelFile
        }
    }

    // The companion object.

    /// The tests a belt printer may refuse before the project is replaced.
    private static let beltChecked: Set<CalibrationMode> = [.paLine, .paPattern, .tempTower]

    /// A test of the menu, whose model the dialog's test model may choose.
    private static func testOf(_ params: CalibrationParams) -> Test? {
        // Plater::calib_input_shaping_freq(), calib_input_shaping_damp() and Calib_Cornering()
        let tower = params.testModel < 1 ? "ringing_tower.drc" : "fast_tower_test.drc"
        return switch params.mode {
        case .inputShapingFreq: Test(projectName: "Input shaping Frequency test", modelFile: tower)
        case .inputShapingDamp: Test(projectName: "Input shaping Damping test", modelFile: tower)
        case .cornering: Test(projectName: "Cornering test", modelFile: params.testModel == 2 ? "SCV-V2.drc" : tower)
        default: tests[params.mode]
        }
    }

    private static let tests: LinkedHashMap<CalibrationMode, Test> = [
        // Plater::calib_temp()
        .tempTower: Test(projectName: "Nozzle temperature test", modelFile: "temperature_tower.drc"),
        // calib_max_vol_speed(), calib_retraction() and calib_VFA()
        .volSpeedTower: Test(projectName: "Max volumetric speed test", modelFile: "SpeedTestStructure.drc"),
        .retractionTower: Test(projectName: "Retraction", modelFile: "retraction_tower.drc"),
        .vfaTower: Test(projectName: "VFA test", modelFile: "vfa.drc"),
        // Plater::calib_pa()
        .paTower: Test(projectName: "Pressure Advance Test", modelFile: "tower_with_seam.drc"),
        .paLine: Test(projectName: "Pressure Advance Test", modelFile: "pressure_advance_test.drc"),
        // The handles are cubes of create_mesh(), which name no file.
        .paPattern: Test(projectName: "Pressure Advance Test", modelFile: ""),
    ]
}

/// What the dialogs of Input Shaping and Cornering read of the printer when
/// they open. It is not part of the plate state, since nothing else needs it.
public final class DescribeCalibrationPrinterUseCase: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository

    public init(inspector: any PlateInspector, repository: any PlateRepository) {
        self.inspector = inspector
        self.repository = repository
    }

    public func callAsFunction() async -> CalibrationPrinterOutcome {
        guard let profiles = repository.state.value.profiles else {
            return .failure(CalibrationPrinterOutcome.Failure(message: "No printer is set up"))
        }
        return await inspector.describeCalibrationPrinter(profiles: profiles)
    }
}
