// Port of :domain plate/ObjectEdits.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// The object menu's commands that change the meshes of an object (split to
/// objects or parts, fix, convert units): OrcaSlicer changes the object and
/// writes the meshes of what came of it, which then take its place, or join
/// the end of the plate's list when the command loads them anew
/// (load_model_objects). The objects that came of it are selected, as the
/// desktop app selects them. The plate is busy meanwhile; a question waits on
/// the plate for [answer]; the message boxes it showed wait to be dismissed.
public final class EditPlateObjectUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let applicationScope: AppScope

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// [edit] of the object with the [mesh] file, or of its volume at [volume] (ObjectPartId.index).
    public func callAsFunction(_ mesh: ScenePath, _ edit: ObjectEdit, _ volume: Int? = nil) {
        start(PlateRequest.Edit(mesh: mesh, edit: edit, volume: volume))
    }

    /// GLGizmoCut3D::perform_cut(): the object with the [mesh] file cut by
    /// [cut]; the parts it keeps join the end of the plate's list, selected.
    public func cut(_ mesh: ScenePath, _ cut: ObjectCut) { start(PlateRequest.Edit(mesh: mesh, edit: .cut, cut: cut)) }

    /// The multi-selection menu's "Assemble" (ObjectList::merge(true)), "Fix
    /// model" (ObjectList::fix_through_cgal()) and conversions of units
    /// (Plater::convert_unit()) over the selected objects, as one change:
    /// the assembly, or the converted objects, join the end of the plate's
    /// list in place of them; the repaired objects keep their places.
    public func selected(_ edit: ObjectEdit) {
        let meshes = repository.state.value.selectedObjectMeshes()
        if meshes.isEmpty { return }
        start(PlateRequest.Edit(mesh: meshes[0], edit: edit, others: Array(meshes.dropFirst(1))))
    }

    /// The menu of several volumes of one object: "Fix model"
    /// (ObjectList::fix_through_cgal() of each volume) and the conversions of
    /// units (Plater::convert_unit() of the volumes) of the [volumes]
    /// (ObjectPartId.index) of the object with the [mesh] file, as one change.
    public func volumes(_ mesh: ScenePath, _ edit: ObjectEdit, _ volumes: [Int]) {
        if !volumes.isEmpty { start(PlateRequest.Edit(mesh: mesh, edit: edit, volumes: Array(Set(volumes)).sorted())) }
    }

    /// ObjectList::del_subobject_from_object() of the object's own mesh, which
    /// the engine takes out of the object with the [mesh] file (its other
    /// volumes stay, the first of them in its place; the last solid part
    /// stays). An object that is a part of a cut asks to invalidate the cut
    /// first, and keeps the mesh (del_from_cut_object()). [joined]: the
    /// deletion of several volumes took the step of Undo already.
    public func deleteOwnVolume(_ mesh: ScenePath, joined: Bool = false) {
        var asked = false
        repository.update { state in
            guard let target = state.objects.withMesh(mesh), !state.busy else { return }
            guard let question = target.cutVolumeQuestion(.part) else { return }
            asked = true
            state.plateQuestion = question
        }
        if !asked { start(PlateRequest.Edit(mesh: mesh, edit: .deleteVolume, volume: 0, joined: joined)) }
    }

    private func start(_ request: PlateRequest.Edit) {
        // ObjectList::fix_through_cgal(): check_gizmos_closed_except(Undefined).
        if request.edit == .fix && !repository.gizmosClosed() { return }
        var started = false
        repository.update { state in
            started = !state.busy && state.profiles != nil && request.meshes.allSatisfy { state.objects.withMesh($0) != nil }
            if started {
                state.editing = true
                state.problem = nil
            }
        }
        if !started { return }
        applicationScope.launch { [self] in await run(request, [:], []) }
    }

    /// The answer to the question the command asked: it runs again with every answer so far.
    public func answer(_ yes: Bool) {
        var pending: PendingPlateQuestion?
        repository.update { state in
            pending = state.plateQuestion.flatMap { if case .edit = $0.request { $0 } else { nil } }
            if pending != nil { state.plateQuestion = nil }
        }
        guard let question = pending, case .edit(let request) = question.request else { return }
        applicationScope.launch { [self] in await run(request, question.answers.merging([question.question.id: yes]), question.shown) }
    }

    private func run(_ request: PlateRequest.Edit, _ answers: LinkedHashMap<String, Bool>, _ shown: [SettingsDialog]) async {
        let state = repository.state.value
        let indexes = request.meshes.map { mesh in state.objects.firstIndex { $0.mesh == mesh } ?? -1 }
        let profiles = state.profiles
        guard !indexes.contains(where: { $0 < 0 }), let profiles else {
            return finish(request, .failure(ModelLoadOutcome.Failure(message: "The object is not on the plate")), answers, shown)
        }
        let prefix = sceneFiles.newImportPrefix()
        let plate = state.objects.map { $0.placed() }
        let outcome = if request.others.isEmpty && request.volumes.isEmpty {
            await inspector.edit(
                plate: plate,
                index: indexes[0],
                edit: request.edit,
                volume: request.volume,
                profiles: profiles,
                prefix: prefix,
                answers: answers,
                cut: request.cut
            )
        } else {
            await inspector.editObjects(
                plate: plate,
                indexes: indexes,
                edit: request.edit,
                profiles: profiles,
                prefix: prefix,
                answers: answers,
                volumes: request.volumes
            )
        }
        // Kotlin's CancellationException deletes the meshes and leaves the plate editing.
        if Task.isCancelled {
            sceneFiles.deleteImport(prefix: prefix)
            return
        }
        let written = if case .success(let success) = outcome { !success.objects.isEmpty } else { false }
        if !written { sceneFiles.deleteImport(prefix: prefix) }
        finish(request, outcome, answers, shown)
    }

    private func finish(_ request: PlateRequest.Edit, _ outcome: ModelLoadOutcome, _ answers: LinkedHashMap<String, Bool>, _ shown: [SettingsDialog]) {
        repository.update { state in
            let notices = outcome.notices.filter { !shown.contains($0) }
            var informed = state
            informed.plateNotices = state.plateNotices + notices
            switch outcome {
            case .question(let question):
                informed.plateQuestion = PendingPlateQuestion(request: .edit(request), question: question.question, answers: answers, shown: shown + notices)
                state = informed
            case .failure(let failure):
                informed.editing = false
                informed.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                state = informed
            // An edit reads no STEP file, and shows no progress dialog.
            case .stepMesh, .objColors, .cancelled:
                informed.editing = false
                state = informed
            case .success(let success):
                let olds = request.meshes.compactMap { state.objects.withMesh($0) }
                if olds.count != request.meshes.count || success.objects.isEmpty {
                    informed.editing = false
                    state = informed
                    return
                }
                // A converted object is written of its own; an assembly of the first.
                let edited = success.objects.enumerated().map { index, loaded in loaded.toPlateObjectOf(olds.getOrNull(index) ?? olds[0]) }
                let placed: [PlateObject]
                if success.appended {
                    placed = state.objects.filter { !request.meshes.contains($0.mesh) } + edited
                } else {
                    // Each repaired object, or the one edited, in its place.
                    let replacements = LinkedHashMap(zip(request.meshes, edited))
                    placed = state.objects.map { replacements[$0.mesh] ?? $0 }
                }
                // perform_cut() ends with synchronize_model_after_cut().
                let cutId = request.edit == .cut ? edited.lazy.compactMap(\.cutId).first : nil
                let objects = if let cutId { placed.synchronizedAfterCut(cutId) } else { placed }
                // The old object's meshes stay with the snapshot taken before the edit.
                state = request.joined ? informed : informed.recorded()
                state.editing = false
                state.objects = objects
                // Plater::priv::split_object() selects the new objects.
                state.selectedInstances = edited.allCopies()
                state.selectedPart = nil
                state.selectedRange = nil
                state.result = nil
            }
        }
    }
}

/// The question of a load or of an edit of the plate answered, which goes on with it.
public final class AnswerPlateQuestionUseCase: Sendable {
    private let repository: PlateRepository
    private let addModelToPlate: AddModelToPlateUseCase
    private let editPlateObject: EditPlateObjectUseCase
    private let settingsTabs: PresetSettingsTabs
    private let deletePlateObject: DeletePlateObjectUseCase
    private let copyToClipboard: CopyToClipboardUseCase
    private let invalidateCutInfo: InvalidateCutInfoUseCase
    private let cutConnectors: CutConnectorsUseCase

    public init(
        repository: PlateRepository,
        addModelToPlate: AddModelToPlateUseCase,
        editPlateObject: EditPlateObjectUseCase,
        settingsTabs: PresetSettingsTabs,
        deletePlateObject: DeletePlateObjectUseCase,
        copyToClipboard: CopyToClipboardUseCase,
        invalidateCutInfo: InvalidateCutInfoUseCase,
        cutConnectors: CutConnectorsUseCase
    ) {
        self.repository = repository
        self.addModelToPlate = addModelToPlate
        self.editPlateObject = editPlateObject
        self.settingsTabs = settingsTabs
        self.deletePlateObject = deletePlateObject
        self.copyToClipboard = copyToClipboard
        self.invalidateCutInfo = invalidateCutInfo
        self.cutConnectors = cutConnectors
    }

    /// [checked] is the state of the question's check box, when it has one.
    public func callAsFunction(_ yes: Bool, _ checked: Bool = false) {
        switch repository.state.value.plateQuestion?.request {
        case .import: addModelToPlate.answer(yes: yes, checked: checked)
        case .edit: editPlateObject.answer(yes)
        case .topSurfaceSuggestion: suggestion(yes)
        case .deleteCutObject: deletePlateObject.answer(yes)
        case .eraseCutObjects: copyToClipboard.answer(yes)
        case .invalidateCut: invalidateCutInfo.answer(yes)
        case .deleteCutConnectors: cutConnectors.answer(yes)
        case nil: break
        }
    }

    /// The question's third button (wxCANCEL): nothing happens.
    public func cancel() {
        repository.update { state in
            if state.plateQuestion == nil { return }
            state.plateQuestion = nil
        }
    }

    /// Yes: min_width_top_surface of the edited process preset becomes 0, as the desktop dialog sets it.
    private func suggestion(_ yes: Bool) {
        repository.update { $0.plateQuestion = nil }
        if yes { settingsTabs.request(.print, .change(SettingsRequest.Change(id: AddModelToPlateUseCase.minWidthTopSurface, text: "0"))) }
    }
}

/// The first message box of a change of the plate was dismissed, with its
/// "Don't show again" [checked] when it has one: the warnings about a
/// project's modified G-code then set no_warn_when_modified_gcodes. The
/// notices the 3D view shows as notifications are no message boxes.
public final class DismissPlateNoticeUseCase: Sendable {
    private let repository: PlateRepository
    private let preferences: AppPreferences
    private let applicationScope: AppScope

    public init(repository: PlateRepository, preferences: AppPreferences, applicationScope: AppScope) {
        self.repository = repository
        self.preferences = preferences
        self.applicationScope = applicationScope
    }

    public func callAsFunction(checked: Bool = false) {
        var dismissed: SettingsDialog?
        repository.update { state in
            let box = state.plateNotices.first { $0.notificationLevel == nil }
            dismissed = box
            // List.minus(element): its first occurrence.
            if let box, let index = state.plateNotices.firstIndex(of: box) { state.plateNotices.remove(at: index) }
        }
        guard let notice = dismissed else { return }
        if checked && notice.checkbox != nil && Self.modifiedGcodeWarnings.contains(where: { notice.id.hasPrefix($0) }) {
            applicationScope.launch { [preferences] in _ = await preferences.set(AppConfigKeys.noWarnWhenModifiedGcodes, "true") }
        }
        // The MessageDialog of a STEP file's names with "Remember my choice." ticked.
        if checked && notice.checkbox != nil && notice.id.hasPrefix(Self.stepNotUtf8) {
            applicationScope.launch { [preferences] in _ = await preferences.set(AppConfigKeys.stepNotUtf8NoWarn, "true") }
        }
        // TipsDialog's OK with "Don't show again": set_bool(app_key, true).
        if checked && Self.tipsKeys.contains(notice.id) {
            applicationScope.launch { [preferences] in _ = await preferences.set(notice.id, "true") }
        }
    }

    private static let modifiedGcodeWarnings = ["modified_gcodes", "customized_presets"]
    private static let stepNotUtf8 = "step_not_utf8"

    /// The TipsDialogs, by their app_key, which their dialogs go by.
    private static let tipsKeys: Set<String> = [AppConfigKeys.doNotShowModifierTips, AppConfigKeys.doNotShowObjectProcessTips]
}

extension PlateRepository {
    /// GLGizmosManager::check_gizmos_closed_except(Undefined): no tool of the
    /// canvas is open; else OrcaSlicer's notification asks to close them first.
    func gizmosClosed() -> Bool {
        if !state.value.gizmoOpen { return true }
        update { $0.plateNotices = $0.plateNotices + [closeToolsFirst] }
        return false
    }
}

/// GLGizmosManager::check_gizmos_closed_except()'s notification.
private let closeToolsFirst = SettingsDialog(
    id: "close_gizmos",
    icon: .info,
    title: [],
    text: [OrcaText(msgid: "Error: Please close all toolbar menus first")],
    question: false,
    yes: nil,
    no: nil
)

extension LoadedObject {
    /// An object that came of a model file or of an edit, as the plate keeps it.
    func toPlateObject(_ inputName: String) -> PlateObject {
        .importedModel(
            PlateObject.ImportedModel(
                file: ImportedModelFile(path: source, displayName: name),
                instances: instances,
                settings: settings,
                parts: parts,
                layerRanges: layerRanges,
                layerHeightProfile: layerHeightProfile,
                brimPoints: brimPoints,
                painted: painted,
                frame: frame,
                volume: volume,
                inputName: inputName,
                cutId: cutId,
                originTranslation: originTranslation
            )
        )
    }

    /// An object the engine wrote anew from [source]: named after the document
    /// [source] came from, and still without a name of its own when [source] was
    /// the calibration cube the app names, which the engine calls by its own name.
    func toPlateObjectOf(_ source: PlateObject) -> PlateObject {
        let written = toPlateObject(source.inputFile())
        if case .calibrationCube(let cube) = source, cube.name == nil, name == calibrationCube { return written.withName("") }
        return written
    }
}

/// What the engine names the calibration cube (ModelObject::name) and the G-code printed from it.
let calibrationCube = "calibration-cube-20mm"

extension PlateObject {
    /// ModelObject::input_file: the document the object came from, which names its
    /// G-code; an object made of the calibration cube is named as the cube.
    func inputFile() -> String {
        if case .importedModel(let model) = self { return model.inputName }
        // Qualified: within PlateObject the name is its case.
        return Domain.calibrationCube
    }
}

extension [PlateObject] {
    /// Every copy of the objects, as Selection::add_object() selects an object whole.
    func allCopies() -> LinkedHashSet<PlateInstanceId> {
        LinkedHashSet(flatMap { plateObject in plateObject.instances.indices.map { PlateInstanceId(mesh: plateObject.mesh, instance: $0) } })
    }
}
