import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// OrcaSlicer's project backup (_BBS_Backup_Manager with MainFrame's backup
/// callback, "Auto backup" of the Preferences) and its restore at start
/// (EVT_RESTORE_PROJECT).
///
/// Once the plate can load a project, a backup an earlier run left asks
/// "Previous unsaved project detected, do you want to restore it?": Yes opens
/// it under the name of the document it came from, unsaved; No deletes it.
/// From then on, every backup_interval seconds while backup_switch is on, a
/// project that changed since it was opened, saved or last backed up is written
/// as the backup (export_3mf() with SaveStrategy::Backup, without pictures). A
/// project that is saved or started afresh leaves no backup (remove_backup()).
///
/// The desktop app backs up its engine's model object by object; the app's
/// plate lives in the app, so it writes the whole project, as the backup
/// callback does, through the engine that saves projects.
public final class ProjectBackupUseCase: Sendable {
    private let inspector: any PlateInspector
    private let files: any ProjectBackupFiles
    private let preferences: AppPreferences
    private let repository: any PlateRepository
    private let restore: @Sendable (ProjectBackup) async -> Void
    private let applicationScope: AppScope

    public init(
        inspector: any PlateInspector,
        files: any ProjectBackupFiles,
        preferences: AppPreferences,
        repository: any PlateRepository,
        restore: @escaping @Sendable (ProjectBackup) async -> Void,
        applicationScope: AppScope
    ) {
        self.inspector = inspector
        self.files = files
        self.preferences = preferences
        self.repository = repository
        self.restore = restore
        self.applicationScope = applicationScope
    }

    private let answer = PromptSlot<Bool>()

    /// What the last backup holds (m_backup_timestamp); null until one was written.
    private let backedUp = Mutex<ProjectContent?>(nil)

    public func start() {
        applicationScope.launch { [self] in
            // EVT_RESTORE_PROJECT, once: the plate can load a project.
            do {
                _ = try await repository.state.first { $0.engine.availability == .ready && $0.profiles != nil && !$0.busy }
            } catch {
                return
            }
            await offerRestore()
            // Kotlin's question would have thrown CancellationException: nothing more starts.
            if Task.isCancelled { return }
            applicationScope.launch { await self.removeWhenSaved() }
            // set_backup_interval(): a change of the Preferences takes effect at once.
            // collectLatest: a new interval cancels the backups of the one before, and waits for them.
            var latest: Task<Void, Never>?
            for await seconds in preferences.values.changes(of: {
                AppConfigKeys.backupInterval(switch: $0[AppConfigKeys.backupSwitch], interval: $0[AppConfigKeys.backupInterval])
            }) {
                if let latest {
                    latest.cancel()
                    await latest.value
                }
                latest = Task { [self] in
                    if seconds <= 0 { return }
                    while true {
                        do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                        await backUp()
                    }
                }
            }
            latest?.cancel()
        }
    }

    /// The answer to "Previous unsaved project detected, do you want to restore it?"
    public func answerRestore(_ yes: Bool) {
        answer.answer(yes)
    }

    private func offerRestore() async {
        guard let backup = files.read() else { return }
        repository.update { $0.projectPrompt = .restoreBackup }
        let reply = await answer.ask()
        repository.update { if $0.projectPrompt == .restoreBackup { $0.projectPrompt = nil } }
        // No answer: the task was cancelled, where Kotlin's await() throws.
        guard let yes = reply else { return }
        if yes {
            await restore(backup)
            // Slic3r::backup_soon(): the restored project is the backup now.
            let content = repository.state.value.projectContent()
            backedUp.withLock { $0 = content }
        } else {
            files.removeAll()
        }
    }

    /// Plater::save_project() and new_project(): what is saved, or nothing at all, needs no backup.
    private func removeWhenSaved() async {
        // up_to_date(): nothing on the plate, or nothing changed since it was opened, saved or started.
        for await saved in repository.state.changes(of: { Saved(baseline: $0.project.baseline, upToDate: $0.projectUpToDate) }) {
            if saved.upToDate {
                files.removeProject()
                backedUp.withLock { $0 = nil }
            }
        }
    }

    // Kotlin's Pair of the baseline and up_to_date(), which the plate's changes are told apart by.
    private struct Saved: Equatable, Sendable {
        let baseline: ProjectContent
        let upToDate: Bool
    }

    /// MainFrame's backup callback: up_to_date(false, true), nothing changed
    /// since the project was opened or saved, or since its last backup, then
    /// export_3mf() of the backup.
    private func backUp() async {
        let state = repository.state.value
        if state.busy || state.objects.isEmpty { return }
        let content = state.projectContent()
        if content == (backedUp.withLock { $0 } ?? state.project.baseline) && !state.project.otherChangesBackup { return }
        guard let profiles = state.profiles else { return }
        let file = files.pendingFile()
        let plates = state.partPlates().map { plate in
            ProjectPlate(
                name: plate.name,
                locked: plate.locked,
                settings: plate.settings.withFlushVolumesOf(state.plateSettings),
                layerGcodes: plate.layerGcodes,
                // SaveStrategy::Backup renders no pictures.
                thumbnail: nil
            )
        }
        // Kotlin turns an exception of saveProject() into a Failure; the Swift port throws none.
        let outcome = await inspector.saveProject(
            path: file, plate: state.objects.map { $0.placed() }, profiles: profiles, plates: plates, projectInfo: state.project.info
        )
        // A new interval cancelled these backups meanwhile, where Kotlin's saveProject() throws.
        if Task.isCancelled { return }
        guard case .success = outcome else { return }
        // origin.txt: the document the project was opened from or saved to.
        let origin = BackupOrigin(document: state.project.document, name: state.project.document != nil ? state.project.name : nil)
        if files.commit(origin: origin) {
            backedUp.withLock { $0 = content }
            // up_to_date(true, true)
            repository.update { $0.project.otherChangesBackup = false }
        }
    }
}
