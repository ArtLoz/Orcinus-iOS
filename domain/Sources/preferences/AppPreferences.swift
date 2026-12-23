import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// OrcaSlicer's app configuration as its GUI reads it (GUI_App::app_config):
/// the values of the keys the app uses, read once the engine has started and
/// kept as the Preferences change them. The engine saves them with the presets,
/// in OrcaSlicer.conf; until it has answered, [values] is empty and [canvas]
/// holds the defaults.
public final class AppPreferences: Sendable {
    private let store: any AppConfigStore

    public init(store: any AppConfigStore) {
        self.store = store
    }

    private let state = StateFlow<LinkedHashMap<String, String>>([:])
    public var values: StateFlow<LinkedHashMap<String, String>> { state }

    private let canvasState = StateFlow(CanvasPreferences())
    public var canvas: StateFlow<CanvasPreferences> { canvasState }

    /// OpenGLManager::create_wxglcanvas() reads the samples as the canvas is
    /// created, so a new value waits for the next start ("Requires application
    /// restart"): the canvas keeps the value the app started with.
    private let startSamples = Mutex<Int?>(nil)

    /// Reads every key the app uses; false when the engine could not answer.
    @discardableResult
    public func load() async -> Bool {
        switch await store.appConfigValues(keys: AppConfigKeys.all) {
        case .success(let outcome):
            publish(outcome.values)
            return true
        case .failure:
            return false
        }
    }

    public subscript(key: String) -> String { state.value[key] ?? "" }

    /// AppConfig::get_bool()
    public func bool(_ key: String) -> Bool { AppConfigKeys.bool(value: self[key]) }

    /// AppConfig::set() and save(): null once written, why not otherwise.
    @discardableResult
    public func set(_ key: String, _ value: String) async -> String? {
        switch await store.setAppConfigValue(key: key, value: value) {
        case .success(let outcome):
            publish(state.value.merging(outcome.values))
            return nil
        case .failure(let outcome):
            return outcome.message
        }
    }

    private func publish(_ values: LinkedHashMap<String, String>) {
        state.update { $0 = values }
        let samples = startSamples.withLock { startSamples in
            if let startSamples { return startSamples }
            let samples = AppConfigKeys.antialiasingSamples(value: values[AppConfigKeys.openglAntialiasingSamples])
            startSamples = samples
            return samples
        }
        canvasState.update {
            $0 = CanvasPreferences(
                orbitSpeed: AppConfigKeys.orbitSpeed(value: values[AppConfigKeys.cameraOrbitMult]),
                antialiasingSamples: samples,
                // CloneDialog compares with "true" alone.
                autoArrange: values[AppConfigKeys.autoArrange] == "true",
                imperialUnits: AppConfigKeys.imperialUnits(value: values[AppConfigKeys.useInches]),
                freeCamera: AppConfigKeys.bool(value: values[AppConfigKeys.useFreeCamera]),
                // GLCanvas3D::on_mouse_wheel() compares with "true" alone.
                zoomToMouse: values[AppConfigKeys.zoomToMouse] == "true",
                fxaa: AppConfigKeys.bool(value: values[AppConfigKeys.openglFxaaEnabled]),
                fpsCap: AppConfigKeys.fpsCap(value: values[AppConfigKeys.openglFpsCap]),
                fpsOverlay: AppConfigKeys.bool(value: values[AppConfigKeys.openglShowFpsOverlay]),
                // Plater::priv::apply_free_camera_correction() compares with "true" alone, as the canvas does "show_axes".
                perspective: values[AppConfigKeys.usePerspectiveCamera].map { $0 == "true" } ?? true,
                autoPerspective: AppConfigKeys.bool(value: values[AppConfigKeys.autoPerspective]),
                navigator: values[AppConfigKeys.show3dNavigator].map { AppConfigKeys.bool(value: $0) } ?? true,
                zoomButton: values[AppConfigKeys.showCanvasZoomButton].map { AppConfigKeys.bool(value: $0) } ?? true,
                overhang: AppConfigKeys.bool(value: values[AppConfigKeys.showOverhang]),
                outline: AppConfigKeys.bool(value: values[AppConfigKeys.showOutline]),
                labels: AppConfigKeys.bool(value: values[AppConfigKeys.showLabels]),
                realistic: AppConfigKeys.bool(value: values[AppConfigKeys.openglRealisticMode]),
                // DailyTipsPanel compares with "true" alone.
                showHints: values[AppConfigKeys.showHints] == "true",
                phong: values[AppConfigKeys.openglRealisticPhong].map { AppConfigKeys.bool(value: $0) } ?? true,
                ssao: AppConfigKeys.bool(value: values[AppConfigKeys.openglPhongSsao]),
                smoothNormals: AppConfigKeys.bool(value: values[AppConfigKeys.openglPhongSmoothNormals]),
                shadows: ShadowMode.of(values[AppConfigKeys.openglRealisticShadows]),
                realisticPreview: AppConfigKeys.bool(value: values[AppConfigKeys.openglRealisticPreview]),
                realisticGloss: values[AppConfigKeys.openglRealisticGloss].map { AppConfigKeys.bool(value: $0) } ?? true,
                axes: values[AppConfigKeys.showAxes].map { $0 == "true" } ?? true,
                gridlines: values[AppConfigKeys.showPlateGridlines].map { AppConfigKeys.bool(value: $0) } ?? true,
                gcodeWindow: values[AppConfigKeys.showGcodeWindow].map { AppConfigKeys.bool(value: $0) } ?? true,
                previewDefaultViewType: (values[AppConfigKeys.previewDefaultViewType] ?? "").ifEmpty("auto"),
                previewLastViewType: values[AppConfigKeys.previewLastViewType] ?? "",
                dimPreviousLayers: AppConfigKeys.bool(value: values[AppConfigKeys.previewDimPreviousLayers]),
                // AppConfig::set_defaults(): 40, a stored value kept within 0..99; toIntOrNull() reads a 32-bit Int.
                dimPreviousLayersBrightness: min(max(values[AppConfigKeys.previewDimPreviousLayersBrightness].flatMap { Int32($0) }.map { Int($0) } ?? 40, 0), 99),
                translucentFilaments: values[AppConfigKeys.previewTranslucentFilaments].map { AppConfigKeys.bool(value: $0) } ?? true,
                // GCodeViewer::render_markers() and MainFrame's View menu compare with "false" alone.
                imexToolheadBoxes: values[AppConfigKeys.showImexToolheadBoxes] != "false",
                collisionVolumes: AppConfigKeys.bool(value: values[AppConfigKeys.showCollisionVolumes]),
                centerOfMass: AppConfigKeys.bool(value: values[AppConfigKeys.showCenterOfMass])
            )
        }
    }
}

/// An item of PreferencesDialog: the value is written at once, as the dialog's
/// controls write it, with what their handlers do besides
/// (create_item_checkbox, create_item_combobox): Developer mode switches the
/// settings mode (GUI_App::update_mode()), so the preset tabs are described
/// again; the grouping of user filaments and the unsupported presets change the
/// sidebar's lists (Sidebar::update_presets()).
public final class SetPreferenceUseCase: Sendable {
    private let preferences: AppPreferences
    private let settingsTabs: PresetSettingsTabs
    private let presetManager: any PresetManager
    private let platePresets: PresetsApplier
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(
        preferences: AppPreferences,
        settingsTabs: PresetSettingsTabs,
        presetManager: any PresetManager,
        platePresets: @escaping PresetsApplier,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        self.preferences = preferences
        self.settingsTabs = settingsTabs
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// Writes [value] in the application's scope, which outlives the page; [onFailure] hears why it was not written.
    public func callAsFunction(_ key: String, _ value: String, onFailure: @escaping @Sendable (String) -> Void = { _ in }) {
        applicationScope.launch {
            if let message = await self.preferences.set(key, value) {
                onFailure(message)
                return
            }
            switch key {
            case AppConfigKeys.developerMode:
                await self.settingsTabs.refresh()
            case AppConfigKeys.groupFilamentPresets, AppConfigKeys.showUnsupportedPresets:
                await self.platePresets(self.repository.state.value.profiles, await self.presetManager.presets())
            default:
                break
            }
        }
    }
}
