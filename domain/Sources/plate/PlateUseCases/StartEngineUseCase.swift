// Port of :domain PlateUseCases.kt of the Android version: StartEngineUseCase.

import CoreModel
import SlicingAPI
import StorageAPI

/// Prepares the engine and the plate once per process; later calls return at
/// once. Object meshes and toolpaths left by an earlier process are deleted,
/// since its plate is gone. The engine reports the Preferences and the presets
/// its app configuration remembers and describes the plate of the selected
/// printer, unless the Setup Wizard has yet to install one.
public final class StartEngineUseCase: Sendable {
    private let getEngineStatus: GetEngineStatusUseCase
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets
    private let sceneFiles: any SceneFiles
    private let plateCache: any PlateCache
    private let repository: any PlateRepository
    private let preferences: AppPreferences
    /// What follows the start: GUI_App::on_init_inner()'s preset_updater->sync().
    private let onStarted: @Sendable () -> Void

    public init(
        getEngineStatus: GetEngineStatusUseCase,
        presetManager: any PresetManager,
        platePresets: PlatePresets,
        sceneFiles: any SceneFiles,
        plateCache: any PlateCache,
        repository: any PlateRepository,
        preferences: AppPreferences,
        onStarted: @escaping @Sendable () -> Void = {}
    ) {
        self.getEngineStatus = getEngineStatus
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.sceneFiles = sceneFiles
        self.plateCache = plateCache
        self.repository = repository
        self.preferences = preferences
        self.onStarted = onStarted
    }

    public func callAsFunction() async {
        let state = repository.state.value
        if state.engine.availability == .ready && state.presets != nil { return }
        if state.objects.isEmpty {
            sceneFiles.deleteAllObjectMeshes()
            sceneFiles.deleteToolpathsExcept(keep: [ScenePath]())
        }
        // The engine loads OrcaSlicer's profiles for seconds before it can
        // describe the plate; until then the 3D view shows the plate of the
        // last run, which the engine's answer replaces.
        if state.plate == nil {
            if let cached = plateCache.read() {
                repository.update { state in
                    if state.plate == nil {
                        state.plate = cached.description
                        state.plateFromCache = true
                    }
                }
            }
        }
        let status = await getEngineStatus()
        repository.update { state in
            state.engine = EngineState(
                availability: status.ready ? .ready : .unavailable,
                version: status.version
            )
            state.problem = status.ready ? state.problem : PlateProblem(kind: .engineUnavailable, detail: status.message)
        }
        if !status.ready { return }
        _ = await preferences.load()
        // GUI_App::on_init_inner(): a configuration that could not be parsed was
        // made anew, which the app says once.
        if await presetManager.takeConfigCorrupted() {
            repository.update { $0.plateNotices = $0.plateNotices + [Self.configCorrupted] }
        }
        await platePresets.apply(before: nil, outcome: presetManager.presets())
        onStarted()
    }

    private static let configCorrupted = SettingsDialog(
        id: "config_corrupted",
        icon: .error,
        title: [],
        text: [
            OrcaText(
                msgid: "The OrcaSlicer configuration file may be corrupted and cannot be parsed.\nOrcaSlicer has attempted to recreate the " +
                    "configuration file.\nPlease note, application settings will be lost, but printer profiles will not be affected."
            ),
        ],
        question: false,
        yes: nil,
        no: nil
    )
}
