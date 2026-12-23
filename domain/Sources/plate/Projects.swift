import CoreConcurrency
import CoreModel
import Foundation
import SlicingAPI
import StorageAPI

/// Plater::save_project(): the plates written as an OrcaSlicer project, into
/// the document the user picked ("Save Project as") or, for "Save Project",
/// into the one the project was opened from or last saved to. The project then
/// goes by the name of that document (set_project_filename) and is no longer
/// dirty; a document that cannot be written gets OrcaSlicer's message box.
public final class SaveProjectUseCase: Sendable {
    private let inspector: any PlateInspector
    private let thumbnails: PlateThumbnailRenderer
    private let sceneFiles: any SceneFiles
    private let documents: any DocumentExport
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// set_project_filename() adds the project to the recent files.
    private let recentProjects: RecentProjects?
    /// update_saved_preset_from_current_preset() once the project is saved.
    private let presetManager: (any PresetManager)?
    private let files: FileShare

    public init(
        inspector: any PlateInspector,
        thumbnails: @escaping PlateThumbnailRenderer,
        sceneFiles: any SceneFiles,
        documents: any DocumentExport,
        repository: any PlateRepository,
        applicationScope: AppScope,
        recentProjects: RecentProjects? = nil,
        presetManager: (any PresetManager)? = nil,
        files: @escaping FileShare
    ) {
        self.inspector = inspector
        self.thumbnails = thumbnails
        self.sceneFiles = sceneFiles
        self.documents = documents
        self.repository = repository
        self.applicationScope = applicationScope
        self.recentProjects = recentProjects
        self.presetManager = presetManager
        self.files = files
    }

    /// "Save Project" has no document to write again and asks for one, as "Save Project as" does.
    public var needsDocument: Bool { repository.state.value.project.document == nil }

    public func callAsFunction(_ document: ExternalDocumentReference? = nil) {
        guard let target = document ?? repository.state.value.project.document else { return }
        applicationScope.launch { [self] in _ = await save(target) }
    }

    /// Writes the project into [document]; false when it could not, after the message box says so.
    public func save(_ document: ExternalDocumentReference) async -> Bool {
        let state = repository.state.value
        if state.profiles == nil { return false }
        let prefix = sceneFiles.newImportPrefix()
        let file = ScenePath("\(prefix.value)-project.3mf")
        defer { sceneFiles.deleteImport(prefix: prefix) }
        var saved = await write(state, file, prefix)
        if saved { saved = await documents.copyTo(path: file.value, document: document) }
        let savedName = saved ? await documents.displayName(document: document).map { projectNameOf($0) } : nil
        if saved { await presetManager?.updateSavedPresets() }
        repository.update { current in
            if saved {
                // Plater::reset_project_dirty_after_save(): what was saved is the project now.
                var project = state.projectBaseline()
                project.name = savedName ?? current.project.name
                project.document = document
                var clean = current.withPresetsSaved()
                clean.project = project
                current = clean
            } else {
                current.plateNotices = current.plateNotices + [Self.saveFailed]
            }
        }
        if saved { recentProjects?([document]) }
        return saved
    }

    /// Android's share sheet for the project: the plates written as a project
    /// as "Save Project as" writes them, offered as [name].3mf; the project
    /// keeps its name, its document and its unsaved changes. Null when it
    /// could not be written, after the message box says so.
    public func share(_ name: String) async -> ExternalDocumentReference? {
        let state = repository.state.value
        let prefix = sceneFiles.newImportPrefix()
        let file = ScenePath("\(prefix.value)-project.3mf")
        defer { sceneFiles.deleteImport(prefix: prefix) }
        let shared = await write(state, file, prefix) ? await files(file.value, "\(name).3mf") : nil
        if shared == nil { repository.update { $0.plateNotices = $0.plateNotices + [Self.saveFailed] } }
        return shared
    }

    /// Plater::export_gcode_3mf(): the plates written as a project with the
    /// G-code and slice info of the current plate, or of every sliced plate
    /// when [all], into [document]. The project keeps its name, its document
    /// and its unsaved changes (Silence). False when there is no G-code to
    /// export, or after the message box says it could not be written.
    public func exportSliced(_ document: ExternalDocumentReference, all: Bool) async -> Bool {
        let state = repository.state.value
        // MainFrame::can_export_gcode() and can_export_all_gcode()
        let ready = all ? state.allSliceResultsReady() : state.result != nil
        if state.objects.isEmpty || !ready { return false }
        let prefix = sceneFiles.newImportPrefix()
        let file = ScenePath("\(prefix.value)-sliced.gcode.3mf")
        defer { sceneFiles.deleteImport(prefix: prefix) }
        var exported = await write(state, file, prefix, all ? .all : .current)
        if exported { exported = await documents.copyTo(path: file.value, document: document) }
        if !exported {
            repository.update { $0.plateNotices = $0.plateNotices + [Self.saveFailed] }
        } else {
            // push_exporting_finished_notification() of the file written.
            let name = await documents.displayName(document: document) ?? slicedName() ?? ""
            repository.update { $0.exportFinished = name }
        }
        return exported
    }

    /// Plater::export_core_3mf(): the plates written as a project without some
    /// of the 3MF extensions into [document]; the project keeps its name, its
    /// document and its unsaved changes (Silence). False when there is nothing
    /// to export (MainFrame::can_export_model()), or after the message box
    /// says it could not be written.
    public func exportGeneric(_ document: ExternalDocumentReference) async -> Bool {
        let state = repository.state.value
        if state.objects.isEmpty { return false }
        let prefix = sceneFiles.newImportPrefix()
        let file = ScenePath("\(prefix.value)-generic.3mf")
        defer { sceneFiles.deleteImport(prefix: prefix) }
        var exported = await write(state, file, prefix, .generic)
        if exported { exported = await documents.copyTo(path: file.value, document: document) }
        if !exported { repository.update { $0.plateNotices = $0.plateNotices + [Self.saveFailed] } }
        return exported
    }

    /// Plater::send_gcode() for a printer that takes a .gcode.3mf (use_3mf):
    /// the current plate's G-code into [file], or every sliced plate's when
    /// [all] (PLATE_ALL_IDX), without the model and the auxiliary files; false
    /// when it could not be written.
    public func writeForUpload(_ file: ScenePath, all: Bool = false) async -> Bool {
        let state = repository.state.value
        if all ? !state.allSliceResultsReady() : state.result == nil { return false }
        let prefix = sceneFiles.newImportPrefix()
        defer { sceneFiles.deleteImport(prefix: prefix) }
        return await write(state, file, prefix, all ? .uploadAll : .upload)
    }

    /// The name a sliced plate's file is offered under: the G-code's, as
    /// output_filepath_for_project() names it, with ".gcode.3mf".
    ///
    /// export_gcode_3mf()'s default name: the G-code's name filename_format made
    /// (output_filepath_for_project()) with ".gcode.3mf" for its extension.
    public func slicedName() -> String? {
        guard let result = repository.state.value.result else { return nil }
        // java.io.File's name: the path after its last separator.
        let name = result.outputName.ifEmpty((result.gcode.value as NSString).lastPathComponent)
        return (name.range(of: ".", options: [.literal, .backwards]).map { String(name[..<$0.lowerBound]) } ?? name) + ".gcode.3mf"
    }

    /// get_export_file(FT_3MF): the name "Save Project as" and the 3MF exports offer; [untitled] for none.
    public func projectFileName(_ untitled: String) -> String { (repository.state.value.exportFileBase() ?? untitled) + ".3mf" }

    /// The PlaceholderParserError that stops "Export plate sliced file"; null when the template named the G-code.
    public func slicedNameError() -> String? { repository.state.value.result.flatMap { $0.outputNameError.isEmpty ? nil : $0.outputNameError } }

    /// Plater::export_3mf() of [state] into [file], with the G-code of the
    /// [sliced] plates; false when the engine could not write it.
    private func write(_ state: PlateState, _ file: ScenePath, _ prefix: ScenePath, _ sliced: SlicedPlates = SlicedPlates.none) async -> Bool {
        guard let profiles = state.profiles else { return false }
        // Plater::export_3mf(): every plate with its pictures, every part of
        // the objects on it whether it prints or not (THUMBNAIL_SIZE_3MF), and
        // its slice result while it is valid.
        let origins = state.plateOrigins()
        var plates: [ProjectPlate] = []
        for (index, plate) in state.partPlates().enumerated() {
            func pictureOf(_ kind: PlatePicture, _ name: String) async -> ThumbnailImage? {
                await picture(state, origins[index], kind, ScenePath("\(prefix.value)-plate-\(index + 1)-\(name).rgba"))
            }
            plates.append(
                ProjectPlate(
                    name: plate.name,
                    locked: plate.locked,
                    // The flushing volumes are the project's, which the current plate holds.
                    settings: plate.settings.withFlushVolumesOf(state.plateSettings),
                    layerGcodes: plate.layerGcodes,
                    thumbnail: await pictureOf(.plate, "picture"),
                    noLightThumbnail: await pictureOf(.noLight, "no-light"),
                    topThumbnail: await pictureOf(.top, "top"),
                    pickThumbnail: await pictureOf(.pick, "pick"),
                    sliceInfo: plate.result?.sliceInfo,
                    gcode: plate.result?.gcode
                )
            )
        }
        // Kotlin's cancellation of a picture ends the save before the engine writes it.
        if Task.isCancelled { return false }
        // Kotlin turns an exception of saveProject() into a Failure; the Swift port throws none.
        let outcome = await inspector.saveProject(
            path: file, plate: state.objects.map { $0.placed() }, profiles: profiles, plates: plates, projectInfo: state.project.info,
            currentPlate: state.currentPlate, sliced: sliced
        )
        return outcome == .success
    }

    /// The [kind] of picture of the plate at [origin] in [state], written to [file]; null when it cannot be rendered.
    private func picture(_ state: PlateState, _ origin: Point2, _ kind: PlatePicture, _ file: ScenePath) async -> ThumbnailImage? {
        guard let plate = state.plate else { return nil }
        // A picture that cannot be rendered is left out; write() checks for a
        // cancellation, which Kotlin rethrows.
        return (try? await thumbnails(state.objects, plate, origin, state.presets?.filamentColors ?? [], [Self.pictureSize], kind) { _ in file })?
            .first
    }

    private static let pictureSize = ThumbnailSize(width: 512, height: 512)

    /// Plater::save_project()'s message box when export_3mf() fails.
    private static let saveFailed = SettingsDialog(
        id: "save_project_failed",
        icon: .warning,
        title: [OrcaText(msgid: "Save project")],
        text: [
            OrcaText(msgid: "Failed to save the project.\nPlease check whether the folder exists online or if other programs have the project file open."),
        ],
        question: false,
        yes: nil,
        no: nil
    )
}

/// What GUI_App::check_and_keep_current_preset_changes() leaves for the presets
/// selected next: whether they take the unsaved changes ([keep], the Transfer,
/// whose apply is postponed to them), but for the ones left unticked,
/// [unticked] by preset kind.
public struct KeptPresetChanges: Hashable, Sendable {
    public var keep: Bool
    public var unticked: LinkedHashMap<PresetKind, [String]>

    public init(keep: Bool, unticked: LinkedHashMap<PresetKind, [String]> = [:]) {
        self.keep = keep
        self.unticked = unticked
    }

    // The companion object.

    /// Nothing kept: the changes were saved, discarded, or there were none.
    // Where a `KeptPresetChanges?` is expected, write `KeptPresetChanges.none`:
    // `.none` alone is the optional's, a Cancel.
    public static let none = KeptPresetChanges(keep: false)
}

/// What a project that is to be left behind asks first, before another one takes the plate.
///
/// `confirm`: True once the user agreed to go on: to a new project when [newProject], to a project that loads otherwise.
public typealias ProjectCloseConfirmation = @Sendable (_ newProject: Bool) async -> Bool

/// The desktop app's New Project and what Open Project asks before it loads
/// (Plater::new_project and load_project): a project with unsaved changes is
/// saved when the user wants it (close_with_confirm), and the presets with
/// unsaved changes are kept for the new project, saved or discarded
/// (check_and_keep_current_preset_changes, check_and_save_current_preset_changes).
/// Each question waits on the plate for its answer, as the desktop app's modal
/// boxes wait.
public final class ProjectLifecycleUseCase: Sendable {
    // Kotlin's class implements ProjectCloseConfirmation, a closure here:
    // `{ await lifecycle.confirm(newProject: $0) }`.
    private let repository: any PlateRepository
    private let saveProject: SaveProjectUseCase
    private let presetManager: any PresetManager
    private let settingsEditor: any PresetSettingsEditor
    private let platePresets: PresetsApplier
    private let applicationScope: AppScope
    private let preferences: AppPreferences
    private let saveChanges = PromptSlot<Reply<Bool>>()
    private let saveAs = PromptSlot<ExternalDocumentReference>()
    private let presetChanges = PromptSlot<Reply<PresetChangesAnswer>>()

    public init(
        repository: any PlateRepository,
        saveProject: SaveProjectUseCase,
        presetManager: any PresetManager,
        settingsEditor: any PresetSettingsEditor,
        platePresets: @escaping PresetsApplier,
        applicationScope: AppScope,
        preferences: AppPreferences
    ) {
        self.repository = repository
        self.saveProject = saveProject
        self.presetManager = presetManager
        self.settingsEditor = settingsEditor
        self.platePresets = platePresets
        self.applicationScope = applicationScope
        self.preferences = preferences
    }

    /// An answer, and whether "Remember my choice." was ticked.
    private struct Reply<T: Hashable & Sendable>: Hashable, Sendable {
        var answer: T
        var remember: Bool
    }

    /// "The current project has unsaved changes, save it before continue?": Yes,
    /// No, or null for Cancel; [remember] keeps Yes or No for the next time
    /// (save_project_choise).
    public func answerSaveChanges(_ save: Bool?, remember: Bool = false) {
        saveChanges.answer(save.map { Reply(answer: $0, remember: remember) })
    }

    /// The document Save Project writes; null cancels.
    public func saveTo(_ document: ExternalDocumentReference?) {
        saveAs.answer(document)
    }

    /// Plater::save_project() of a project with no file: the name get_export_file(FT_3MF) offers.
    public func saveAsName(_ untitled: String) -> String { saveProject.projectFileName(untitled) }

    /// UnsavedChangesDialog's answer, null for Cancel; [remember] keeps the action (save_preset_choise).
    public func answerPresetChanges(_ answer: PresetChangesAnswer?, remember: Bool = false) {
        presetChanges.answer(answer.map { Reply(answer: $0, remember: remember) })
    }

    /// Plater::new_project(): the plate starts afresh as "Untitled" once the
    /// user agreed, with Undo cleared and the presets the project before
    /// brought gone; the presets themselves stay selected.
    public func newProject() {
        applicationScope.launch { [self] in _ = await startNewProject() }
    }

    /// Plater::new_project() with the project's [name], or "Untitled" for none;
    /// true once the new project stands, false when the user stayed. It leaves
    /// the preview-only modes (m_only_gcode, m_exported_file), unless
    /// Plater::load_gcode() starts it for [previewOnly].
    public func startNewProject(name: String? = nil, previewOnly: PreviewOnly? = nil) async -> Bool {
        let state = repository.state.value
        if state.busy || state.projectPrompt != nil || state.profiles == nil { return false }
        guard let kept = await closeWithConfirm(newProject: true) else { return false }
        let before = repository.state.value.profiles
        // Plater::priv::reset(transfer_preset_changes)
        let presets = await presetManager.resetProjectPresets(kept: kept.keep ? kept.unticked : nil)
        await presetManager.updateSavedPresets()
        repository.update { current in
            let kept = current.projectConfigSettings()
            let selected = if case .success(let success) = presets { success.presets } else { current.presets }
            var started = current.withPresetsSaved()
            started.presets = selected
            started.objects = []
            started.selectedInstances = []
            started.selectedPart = nil
            started.selectedRange = nil
            started.simplifyTarget = nil
            // PartPlateList::reinit(): one plate again.
            started.plates = [PartPlate(settings: kept)]
            started.currentPlate = 0
            started.plateSettings = kept
            started.layerGcodes = []
            started.paPattern = nil
            // "New Project" is a ProjectSeparator, which clears Undo.
            started.history = PlateHistory()
            // Plater::priv::reset()
            started.projectResets = current.projectResets + 1
            started.result = nil
            started.problem = nil
            started.previewOnly = previewOnly
            started.project = PlateProject(
                name: name,
                baseline: ProjectContent(plates: [PartPlate(settings: kept)]),
                presets: selected.flatMap { $0.setupRequired ? nil : $0.selection },
                filamentColors: selected?.filamentColors ?? [],
                bedType: selected?.bedType ?? ""
            )
            current = started
        }
        await platePresets(before, presets)
        return true
    }

    public func confirm(newProject: Bool) async -> Bool { await closeWithConfirm(newProject: newProject) != nil }

    /// Plater::close_with_confirm() with its second check, the presets: null
    /// when the user stayed, otherwise what a new project's presets keep of
    /// their unsaved changes.
    private func closeWithConfirm(newProject: Bool) async -> KeptPresetChanges? {
        let state = repository.state.value
        var saved = false
        if !state.projectUpToDate {
            // The choice "Remember my choice." kept answers without asking.
            let remembered = preferences[AppConfigKeys.saveProjectChoise]
            let reply: Reply<Bool>
            if remembered.isEmpty {
                guard let asked = await ask(.saveChanges, saveChanges) else { return nil }
                reply = asked
            } else {
                reply = Reply(answer: remembered == "yes", remember: false)
            }
            if reply.remember { _ = await preferences.set(AppConfigKeys.saveProjectChoise, reply.answer ? "yes" : "no") }
            if reply.answer {
                var document = state.project.document
                if document == nil { document = await ask(.saveAs, saveAs) }
                if let document { saved = await saveProject.save(document) }
                // A save that did not happen stays here; with a remembered Yes the project goes on unsaved, as with No.
                if !saved && remembered.isEmpty { return nil }
            }
        }
        // Its second check: the presets.
        if newProject { return await keepPresetChanges(saved) }
        if saved { return KeptPresetChanges.none }
        return await savePresetChanges() ? KeptPresetChanges.none : nil
    }

    /// UnsavedChangesDialog::ShowModal(): the remembered action (save_preset_choise)
    /// answers without the dialog when the dialog offers it — the desktop app's
    /// check tests the action's bit against the buttons, and Save always passes.
    private func rememberedPresetAction(_ buttons: Int) -> Int? {
        guard let action = Int(preferences[AppConfigKeys.savePresetChoise]) else { return nil }
        return (0...30).contains(action) && ((1 << action) & (buttons | Self.dontSave)) != 0 ? action : nil
    }

    /// UnsavedChangesDialog with "Remember my choice.": the action is kept once the dialog was answered.
    private func askPresetChanges(_ prompt: ProjectPrompt.PresetChanges) async -> PresetChangesAnswer? {
        guard let reply = await ask(.presetChanges(prompt), presetChanges) else { return nil }
        if reply.remember { _ = await preferences.set(AppConfigKeys.savePresetChoise, String(Self.actionOf(reply.answer))) }
        return reply.answer
    }

    /// GUI_App::check_and_keep_current_preset_changes() of Plater::new_project()
    /// (KEEP, SAVE when the project was not just saved, REMEMBER_CHOISE): the
    /// ticked changes move to the new project (Transfer), or the changes are
    /// discarded, or saved as presets but for the unticked ones, after which
    /// whatever is left is discarded. Null for Cancel.
    private func keepPresetChanges(_ saved: Bool) async -> KeptPresetChanges? {
        guard let dirty = await dirtyPresets() else { return KeptPresetChanges.none }
        // no_need_change: a dialog that lists nothing is not shown, and the changes go.
        if dirty.allSatisfy({ $0.changes.isEmpty }) {
            await resetModifications()
            return KeptPresetChanges.none
        }
        let prompt = ProjectPrompt.PresetChanges(caption: OrcaText(msgid: "Creating a new project"), presets: dirty, transfer: true, save: !saved)
        // A remembered action answers alone. The desktop app collects the
        // presets (get_names_and_types()) only when a button is clicked, so a
        // remembered Transfer moves nothing of its own: the presets keep their
        // changes as they are. A remembered Save saves nothing and, as
        // Discard, loses the changes.
        switch rememberedPresetAction(Self.keep | (saved ? 0 : Self.save)) {
        case Self.actionTransfer?:
            return KeptPresetChanges.none
        case Self.actionDiscard?, Self.actionSave?:
            await resetModifications()
            return KeptPresetChanges.none
        default:
            break
        }
        guard let answer = await askPresetChanges(prompt) else { return nil }
        return await keptBy(answer, dirty)
    }

    /// GUI_App::check_and_keep_current_preset_changes() of GuideFrame::apply_config()
    /// (KEEP and SAVE, without REMEMBER_CHOISE): the Setup Wizard that changes
    /// the installed printers or filaments asks what happens to the presets'
    /// unsaved changes, which the presets it leaves selected keep when told
    /// to. Null for Cancel, which applies nothing.
    public func keepPresetChangesForSetup() async -> KeptPresetChanges? {
        guard let dirty = await dirtyPresets() else { return KeptPresetChanges.none }
        if dirty.allSatisfy({ $0.changes.isEmpty }) {
            await resetModifications()
            return KeptPresetChanges.none
        }
        let prompt = ProjectPrompt.PresetChanges(
            caption: OrcaText(msgid: "Configuration package changed"), presets: dirty, transfer: true, save: true, remember: false
        )
        guard let answer = await askPresetChanges(prompt) else { return nil }
        return await keptBy(answer, dirty)
    }

    /// What check_and_keep_current_preset_changes() does with the dialog's
    /// answer: Transfer keeps the ticked changes for the presets selected next
    /// (cache_config_diff() of get_selected_options(type), applied with them);
    /// Discard drops them (reset_modifications()); Save saves them but for the
    /// unticked ones, which are then dropped with the rest.
    private func keptBy(_ answer: PresetChangesAnswer, _ dirty: [DirtyPreset]) async -> KeptPresetChanges {
        switch answer {
        case .transfer(let answer):
            return KeptPresetChanges(keep: true, unticked: answer.unticked)
        case .discard:
            await resetModifications()
            return KeptPresetChanges.none
        case .save(let answer):
            await savePresets(dirty, answer)
            await resetModifications()
            return KeptPresetChanges.none
        }
    }

    /// GUI_App::check_and_save_current_preset_changes() of
    /// reload_configs_update_gui(): before the configuration updates load, the
    /// changes are saved as presets but for the unticked ones, or discarded,
    /// which the presets loaded anew do; it offers no "Remember my choice.".
    /// False for Cancel.
    public func savePresetChangesForUpdate() async -> Bool {
        guard let dirty = await dirtyPresets() else { return true }
        // no_need_change: a dialog that lists nothing is not shown.
        if dirty.allSatisfy({ $0.changes.isEmpty }) { return true }
        let prompt = ProjectPrompt.PresetChanges(
            caption: OrcaText(msgid: "Configuration updates"), presets: dirty, transfer: false, save: true, remember: false
        )
        guard let reply = await ask(.presetChanges(prompt), presetChanges) else { return false }
        if case .save(let save) = reply.answer { await savePresets(dirty, save) }
        return true
    }

    /// GUI_App::check_and_save_current_preset_changes() before a project
    /// loads (SAVE, REMEMBER_CHOISE): the changes are saved as presets but for
    /// the unticked ones, or left to the project's own.
    private func savePresetChanges() async -> Bool {
        guard let dirty = await dirtyPresets() else { return true }
        if dirty.allSatisfy({ $0.changes.isEmpty }) { return true }
        let prompt = ProjectPrompt.PresetChanges(caption: OrcaText(msgid: "Load project"), presets: dirty, transfer: false, save: true)
        // A remembered action answers alone and, as a remembered Save names no
        // preset, saves nothing: the project brings its own.
        if rememberedPresetAction(Self.save) != nil { return true }
        switch await askPresetChanges(prompt) {
        case nil:
            return false
        case .transfer, .discard:
            return true
        case .save(let answer):
            await savePresets(dirty, answer)
            return true
        }
    }

    private func dirtyPresets() async -> [DirtyPreset]? {
        guard case .success(let success) = await presetManager.dirtyPresets(), !success.presets.isEmpty else { return nil }
        return success.presets
    }

    /// UnsavedChangesDialog::save() and PresetBundle::save_changes_for_preset()
    /// for every modified preset, whose unticked changes go back to the saved
    /// values first (get_unselected_options(type)).
    private func savePresets(_ dirty: [DirtyPreset], _ answer: PresetChangesAnswer.Save) async {
        let before = repository.state.value.profiles
        for preset in dirty {
            // A preset of its own name stays where it is; SavePresetDialog says where a new one goes.
            guard let save = preset.canOverwrite ? PresetSave(name: preset.name) : answer.names[preset.kind] else { continue }
            _ = await settingsEditor.savePreset(
                kind: preset.kind, name: save.name, saveToProject: save.toProject, unticked: answer.unticked[preset.kind] ?? []
            )
        }
        await platePresets(before, presetManager.presets())
    }

    /// reset_modifications(): every tab's preset loses its unsaved changes.
    private func resetModifications() async {
        let before = repository.state.value.profiles
        await platePresets(before, presetManager.discardPresetChanges())
    }

    /// Shows [prompt] and waits for the answer [slot] takes.
    private func ask<T: Sendable>(_ prompt: ProjectPrompt, _ slot: PromptSlot<T>) async -> T? {
        let answer = await slot.ask { repository.update { $0.projectPrompt = prompt } }
        repository.update { if $0.projectPrompt == prompt { $0.projectPrompt = nil } }
        return answer
    }

    // UnsavedChangesDialog's ActionButtons and Action, as save_preset_choise keeps an action.
    private static let keep = 2
    private static let save = 4
    private static let dontSave = 8
    private static let actionTransfer = 1
    private static let actionDiscard = 2
    private static let actionSave = 3

    private static func actionOf(_ answer: PresetChangesAnswer) -> Int {
        switch answer {
        case .transfer: actionTransfer
        case .discard: actionDiscard
        case .save: actionSave
        }
    }
}

extension PlateState {
    /// Plater::priv::set_project_filename(): a project goes by its file's name without the extension.
    ///
    /// PartPlateList::reinit() of Plater::priv::reset(): the plate loses its own
    /// settings; the flushing volumes are the project config's, which stays.
    func projectConfigSettings() -> ModelSettings { ModelSettings(plateSettings.values.filter { projectConfigKeys.contains($0.key) }) }
}

/// The project config's own values the plate keeps, which a reset plate keeps.
private let projectConfigKeys: Set<String> = ["flush_volumes_matrix", "flush_multiplier"]

func projectNameOf(_ displayName: String) -> String {
    (displayName.range(of: ".", options: [.literal, .backwards]).map { String(displayName[..<$0.lowerBound]) } ?? displayName).ifEmpty(displayName)
}

extension PlateState {
    /// update_saved_preset_from_current_preset(): no tab's preset counts as changed since the project.
    func withPresetsSaved() -> PlateState {
        var saved = self
        saved.settingsTabs = settingsTabs.mapValues { tab in
            var tab = tab
            tab.settings?.savedDirty = false
            return tab
        }
        return saved
    }

    /// The project with what [this] plate holds now and the presets it has, as the project's saved state.
    func projectBaseline() -> PlateProject {
        var baseline = project
        baseline.baseline = projectContent()
        baseline.presets = profiles
        baseline.filamentColors = presets?.filamentColors ?? []
        baseline.bedType = presets?.bedType ?? ""
        // up_to_date(true, false) and up_to_date(true, true)
        baseline.otherChanges = false
        baseline.otherChangesBackup = false
        return baseline
    }

    /// Plater::priv::update_project_dirty_from_presets()'s Slic3r::put_other_changes():
    /// the project, and its backup, are no longer up to date.
    func withOtherChanges() -> PlateState {
        var changed = self
        changed.project.otherChanges = true
        changed.project.otherChangesBackup = true
        return changed
    }
}
