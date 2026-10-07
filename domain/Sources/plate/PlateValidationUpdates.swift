import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// Plater::priv::update_background_process(): after every change of the plate,
/// its presets or its settings the desktop app applies the plate to its print
/// and validates it, shows the error and the warning, keeps the error from
/// slicing, and numbers the copies in their print order. The app asks the
/// engine on the same changes, and again in a new [language], whose messages
/// call the calibration cube by the name the app shows; the plate keeps the
/// answer.
public final class PlateValidationUpdates: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository
    private let preferences: AppPreferences
    private let language: StateFlow<EngineLanguage?>
    private let applicationScope: AppScope

    public init(
        inspector: any PlateInspector,
        repository: any PlateRepository,
        preferences: AppPreferences,
        language: StateFlow<EngineLanguage?>,
        applicationScope: AppScope
    ) {
        self.inspector = inspector
        self.repository = repository
        self.preferences = preferences
        self.language = language
        self.applicationScope = applicationScope
    }

    private struct Input: Hashable, Sendable {
        var objects: [PlacedModel]
        var profiles: SlicingProfileSelection?
        var plateSettings: ModelSettings
        var presetValues: [[String]?]
        /// The plate the engine knows as the current one is the one validated.
        var plate: EnginePlate
        /// Plater::priv::update(): the Preferences' "Remove mixed temperature restriction".
        var mixedTemperatures: String?
        /// The language the engine writes its messages in.
        var catalog: String?

        /// What Plater::on_config_change() follows: the presets, their values and the plate's own settings.
        var config: (SlicingProfileSelection?, ModelSettings, [[String]?]) { (profiles, plateSettings, presetValues) }
    }

    /// The input of the last validation.
    private let validated = Mutex<Input?>(nil)

    public func start() {
        applicationScope.launch {
            // combine(): the plate, the preferences or the language changed, and
            // the input is made of the newest of the three.
            let (changes, changed) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
            await withDiscardingTaskGroup { group in
                group.addTask { for await _ in self.repository.state.values() { changed.yield() } }
                group.addTask { for await _ in self.preferences.values.values() { changed.yield() } }
                group.addTask { for await _ in self.language.values() { changed.yield() } }
                // distinctUntilChanged(), and mapLatest { }: the validation of an
                // input is cancelled by the next one, which waits for it to end
                // (transformLatest's cancel and join).
                var last: Input?
                var latest: Task<Void, Never>?
                for await _ in changes {
                    let state = self.repository.state.value
                    let values = self.preferences.values.value
                    let language = self.language.value
                    let input = Input(
                        objects: state.objects.map { $0.placedAs(language) },
                        profiles: state.profiles,
                        plateSettings: state.plateSettings,
                        presetValues: state.presetValues(),
                        plate: state.enginePlate,
                        mixedTemperatures: values[AppConfigKeys.enableHighLowTempMixedPrinting],
                        catalog: language?.catalog
                    )
                    if input == last { continue }
                    last = input
                    latest?.cancel()
                    await latest?.value
                    latest = self.applicationScope.launch {
                        let profiles = input.profiles
                        // background_process.empty(): nothing to validate.
                        let validation: PlateValidation? = if let profiles, !input.objects.isEmpty {
                            await self.inspector.validatePlate(plate: input.objects, profiles: profiles, plateSettings: input.plateSettings)
                        } else {
                            nil
                        }
                        if Task.isCancelled { return }
                        // Plater::config_change_notification() of print_sequence after a change
                        // of the settings (on_config_change() and PlateSettingsDialog), not of
                        // another plate: printing by object shows its advice again, though it
                        // was closed, and printing by layer closes it. The app judges the
                        // plate's print sequence, which its own settings may choose.
                        let configChanged = self.validated.withLock { validated in
                            defer { validated = input }
                            return (validated.map { input.config != $0.config } ?? true) && input.plate == validated?.plate
                        }
                        self.repository.update { state in
                            let seqPrintInfo = if configChanged, let validation { !validation.sequence.isEmpty } else { state.seqPrintInfo }
                            if state.validation == validation && state.seqPrintInfo == seqPrintInfo { return }
                            state.validation = validation
                            state.seqPrintInfo = seqPrintInfo
                        }
                    }
                }
                latest?.cancel()
                group.cancelAll()
            }
        }
    }
}

private extension PlateObject {
    /// The object as the engine validates it: the calibration cube without a name
    /// of its own, and an object written anew from it (a part of its cut), go by
    /// the one the app shows (displayName()).
    func placedAs(_ language: EngineLanguage?) -> PlacedModel {
        let placed = self.placed()
        let unnamedCube = switch self {
        case .calibrationCube(let cube): cube.name == nil
        case .importedModel: placed.name.isEmpty
        }
        guard unnamedCube, let language else { return placed }
        var named = placed
        named.name = language.calibrationCubeName
        return named
    }
}
