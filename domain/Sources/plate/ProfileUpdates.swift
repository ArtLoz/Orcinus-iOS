import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// The network OrcaSlicer's PresetUpdater asks: the check of a vendor's profiles, and the bundle it names.
public protocol ProfileUpdateSource: Sendable {
    /// Http::get() of the check at [url].
    func check(url: String) async -> ProfileCheckAnswer

    /// Http::get() of the bundle at [url], written to the file [target]; false when it was not.
    func download(url: String, target: String) async -> Bool
}

/// OrcaSlicer's PresetUpdater for the system profiles (sync_vendor_config()
/// and config_update()). At start-up and when another printer is selected, the
/// printer's vendor is asked about once while the app runs; a newer bundle the
/// server names is cached, then installed at once when it is forced, or
/// offered with "Configuration can update now." otherwise. Installing asks
/// about the presets' unsaved changes and loads the presets anew
/// (reload_configs_update_gui()).
///
/// The desktop app checks the vendor of a printer selected in stealth mode or
/// without "Update built-in presets automatically." too; here both settings
/// keep every check from being made, as they keep the one at start-up.
public final class ProfileUpdatesUseCase: Sendable {
    private let updater: any ProfileUpdater
    private let source: any ProfileUpdateSource
    private let repository: any PlateRepository
    private let platePresets: PresetsApplier
    /// GUI_App::check_and_save_current_preset_changes() of the configuration updates; false for Cancel.
    private let savePresetChanges: @Sendable () async -> Bool
    private let applicationScope: AppScope

    public init(
        updater: any ProfileUpdater,
        source: any ProfileUpdateSource,
        repository: any PlateRepository,
        platePresets: @escaping PresetsApplier,
        savePresetChanges: @escaping @Sendable () async -> Bool,
        applicationScope: AppScope
    ) {
        self.updater = updater
        self.source = source
        self.repository = repository
        self.platePresets = platePresets
        self.savePresetChanges = savePresetChanges
        self.applicationScope = applicationScope
    }

    private let started = Atomic(false)

    /// One update is checked or installed at a time, as the desktop app's main thread does it.
    private let updating = AsyncLock()

    /// GUI_App::on_init_inner()'s preset_updater->sync(): the vendor of the printer the app starts with.
    public func syncAtStartup() {
        if !started.compareExchange(expected: false, desired: true, ordering: .sequentiallyConsistent).exchanged { return }
        applicationScope.launch { await self.sync(startup: true) }
    }

    /// Tab::on_presets_changed() of the printer tab: check_vendor_update() of the printer's vendor.
    public func printerChanged() {
        applicationScope.launch { await self.sync(startup: false) }
    }

    /// MsgUpdateConfig's OK ([install]) or Cancel. OK installs the bundles
    /// (on_update_notification_confirm()) and loads the presets anew.
    public func answer(install: Bool) {
        if repository.state.value.profileUpdates == nil { return }
        repository.update { $0.profileUpdates = nil }
        if !install { return }
        applicationScope.launch {
            await self.updating.withLock {
                if await self.updater.performProfileUpdates() { _ = await self.reload() }
            }
        }
    }

    /// sync_vendor_config(): the check, the download, and the bundle cached.
    private func sync(startup: Bool) async {
        let request = await updater.profileUpdateRequest(startup: startup)
        if request.url.isEmpty { return }
        guard let download = await updater.profileUpdateAnswer(vendor: request.vendor, answer: await source.check(url: request.url)) else { return }
        if !(await source.download(url: download.url, target: download.path)) { return }
        if !(await updater.cacheProfileUpdate(vendor: request.vendor)) { return }
        // GUI_App::check_config_updates_from_updater(): check_updates(false).
        await updating.withLock { await self.configUpdate() }
    }

    /// PresetUpdater::config_update() with SHOW_NOTIFICATION.
    private func configUpdate() async {
        let updates = await updater.profileUpdates()
        if updates.isEmpty { return }
        if updates.contains(where: { $0.forced }) {
            // The desktop app closes when the question about unsaved changes is
            // cancelled (R_INCOMPAT_EXIT); here the bundles stay installed and
            // load with the presets the next time.
            if !(await updater.performProfileUpdates()) { return }
            if !(await reload()) { return }
            repository.update { $0.profileUpdatesInstalled = $0.profileUpdatesInstalled + updates }
            return
        }
        repository.update { $0.profileUpdates = ProfileUpdatesNotice(updates: updates) }
    }

    /// reload_configs_update_gui(): false when the question about unsaved changes was cancelled.
    private func reload() async -> Bool {
        // The question waits for any other question of the app to be answered first.
        // Cancelled, the wait ends the update, as Kotlin's CancellationException does.
        do { _ = try await repository.state.first { $0.projectPrompt == nil } } catch { return false }
        if !(await savePresetChanges()) { return false }
        // Plater::set_bed_shape(): the plate is described again, as at start-up.
        await platePresets(nil, await updater.reloadSystemPresets())
        return true
    }
}
