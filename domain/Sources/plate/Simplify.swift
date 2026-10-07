import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// The object menu's "Simplify Model" (ObjectList::simplify): the Simplify
/// gizmo opens on one volume, the only selection it works on
/// (GLGizmoSimplify's get_model_volume()); over an object of several volumes,
/// or of several copies selected together, OrcaSlicer says so instead.
public final class OpenSimplifyUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    /// The object of [copy], selected as the canvas selects a copy, or whole ([wholeObject]) as the object list does.
    public func ofObject(_ copy: PlateInstanceId, wholeObject: Bool) {
        repository.update { state in
            guard let target = state.objects.withMesh(copy.mesh) else { return }
            if !othersClosed(state) {
                state.plateNotices = state.plateNotices + [Self.toolsOpen]
                return
            }
            if !target.parts.isEmpty || (wholeObject && target.instances.count > 1) {
                state.plateNotices = state.plateNotices + [Self.singlePartOnly]
                return
            }
            state.simplifyTarget = ObjectPartId(mesh: copy.mesh, index: 0)
            state.selectedInstances = wholeObject ? [target].allCopies() : [copy]
            state.selectedPart = nil
            state.selectedRange = nil
            // GLGizmoSimplify::on_render_input_window(): remove_simplify_suggestion_with_id().
            if let first = state.simplifySuggestions.firstIndex(of: copy.mesh) { state.simplifySuggestions.remove(at: first) }
        }
    }

    /// A volume of an object, selected over the copy [instance] it is picked on:
    /// the first, as its row of the object list selects it, or the canvas's.
    public func ofVolume(_ id: ObjectPartId, _ instance: Int = 0) {
        repository.update { state in
            let target = state.objects.withMesh(id.mesh)
            guard let target, target.volumeAt(id.index) != nil else { return }
            if !othersClosed(state) {
                state.plateNotices = state.plateNotices + [Self.toolsOpen]
                return
            }
            state.simplifyTarget = id
            state.selectedInstances = [PlateInstanceId(mesh: id.mesh, instance: target.instances.indices.contains(instance) ? instance : 0)]
            state.selectedPart = id
            state.selectedPartGroup = []
            state.selectedRange = nil
            if let first = state.simplifySuggestions.firstIndex(of: id.mesh) { state.simplifySuggestions.remove(at: first) }
        }
    }

    /// "Simplify model" of the advice to simplify an object: the selection
    /// becomes the object (Selection::add_object()) and the gizmo opens on it.
    public func suggested(_ mesh: ScenePath) {
        ofObject(PlateInstanceId(mesh: mesh), wholeObject: true)
    }

    /// ObjectList::simplify(): check_gizmos_closed_except(Simplify), so no tool
    /// but the gizmo itself is open; the gizmo open already closes first and
    /// opens again on the selection.
    private func othersClosed(_ state: PlateState) -> Bool {
        !state.gizmoOpen || state.simplifyTarget != nil
    }

    /// GLGizmoSimplify::close(): Cancel, or the volume is gone.
    public func close() {
        repository.update { state in
            if state.simplifyTarget != nil { state.simplifyTarget = nil }
        }
    }

    /// GLGizmosManager::check_gizmos_closed_except(): another tool of the
    /// canvas is open, so the gizmo does not open, and OrcaSlicer says why.
    public func refuse() {
        repository.update { state in
            if state.simplifyTarget == nil { return }
            state.simplifyTarget = nil
            state.plateNotices = state.plateNotices + [Self.toolsOpen]
        }
    }

    /// The notification of check_gizmos_closed_except().
    private static let toolsOpen = SettingsDialog(
        id: "gizmos_open",
        icon: .info,
        title: [],
        text: [OrcaText(msgid: "Error: Please close all toolbar menus first")],
        question: false,
        yes: nil,
        no: nil
    )

    /// GLGizmoSimplify::on_render_input_window() when the selection is not a single volume.
    private static let singlePartOnly = SettingsDialog(
        id: "simplify_single_part",
        icon: .info,
        title: [OrcaText(msgid: "Error")],
        text: [OrcaText(msgid: "Simplification is currently only allowed when a single part is selected")],
        question: false,
        yes: nil,
        no: nil
    )
}

/// A decimated mesh the Simplify gizmo draws in place of its volume, in a file of its own.
public struct SimplifyPreview: Hashable, Sendable {
    public var mesh: ScenePath
    /// The triangles of the decimated mesh, and of the volume.
    public var triangles: Int64
    public var original: Int64
    var prefix: ScenePath

    public init(mesh: ScenePath, triangles: Int64, original: Int64, prefix: ScenePath) {
        self.mesh = mesh
        self.triangles = triangles
        self.original = original
        self.prefix = prefix
    }
}

/// GLGizmoSimplify::process(): the volume's mesh decimated for the gizmo's
/// preview. The file the engine writes stays until [discard] drops it.
public final class PreviewSimplifyUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    public func callAsFunction(_ volume: ObjectPartId, _ config: SimplifyConfig) async -> SimplifyPreview? {
        let state = repository.state.value
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        let profiles = state.profiles
        guard index >= 0, let profiles else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let mesh = ScenePath("\(prefix.value)-simplified.mesh")
        // The inspector does not throw: what Kotlin caught as a failure is its outcome.
        let outcome = await inspector.simplifyVolume(
            plate: state.objects.map { $0.placed() },
            index: index,
            volume: volume.index,
            config: config,
            profiles: profiles,
            path: mesh
        )
        if Task.isCancelled {
            sceneFiles.deleteImport(prefix: prefix)
            return nil
        }
        guard case .success(let success) = outcome else {
            sceneFiles.deleteImport(prefix: prefix)
            return nil
        }
        return SimplifyPreview(mesh: mesh, triangles: success.triangles, original: success.original, prefix: prefix)
    }

    public func discard(_ preview: SimplifyPreview) {
        sceneFiles.deleteImport(prefix: preview.prefix)
    }
}

/// GLGizmoSimplify::apply_simplify(): the volume takes its decimated mesh, as
/// one step of Undo ("Simplify"), the object rests on the plate, and the gizmo
/// closes. The selection stays on the object; the engine's notices say what
/// happened to its painting.
public final class ApplySimplifyUseCase: Sendable {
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

    public func callAsFunction(_ volume: ObjectPartId, _ config: SimplifyConfig) {
        var profiles: SlicingProfileSelection?
        repository.update { state in
            profiles = nil
            let target = state.objects.withMesh(volume.mesh)
            guard !state.busy, state.profiles != nil, let target, !target.placing, state.simplifyTarget == volume else { return }
            profiles = state.profiles
            state.editing = true
            state.problem = nil
        }
        guard let selection = profiles else { return }
        applicationScope.launch {
            let plate = self.repository.state.value.objects
            let index = plate.firstIndex { $0.mesh == volume.mesh } ?? -1
            let old = plate.getOrNull(index)
            let prefix = self.sceneFiles.newImportPrefix()
            let outcome: ModelLoadOutcome
            if old == nil {
                outcome = .failure(ModelLoadOutcome.Failure(message: "The object is not on the plate"))
            } else {
                // The inspector does not throw: what Kotlin caught as a failure is its outcome.
                outcome = await self.inspector.applySimplify(
                    plate: plate.map { $0.placed() },
                    index: index,
                    volume: volume.index,
                    config: config,
                    profiles: selection,
                    prefix: prefix
                )
                if Task.isCancelled {
                    self.sceneFiles.deleteImport(prefix: prefix)
                    self.repository.update { $0.editing = false }
                    return
                }
            }
            let simplified: PlateObject? = if let old, case .success(let success) = outcome, success.objects.count == 1 {
                success.objects[0].toPlateObjectOf(old)
            } else {
                nil
            }
            if simplified == nil { self.sceneFiles.deleteImport(prefix: prefix) }
            self.repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + outcome.notices
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if let simplified, state.objects.withMesh(volume.mesh) != nil {
                    let mesh = simplified.mesh
                    var recorded = done.recorded()
                    recorded.objects = state.objects.map { $0.mesh == volume.mesh ? simplified : $0 }
                    // The selection follows the object to its new files.
                    recorded.selectedInstances = LinkedHashSet(
                        state.selectedInstances.map { $0.mesh == volume.mesh ? PlateInstanceId(mesh: mesh, instance: $0.instance) : $0 }
                    )
                    recorded.selectedPart = state.selectedPart.map { $0.mesh == volume.mesh ? ObjectPartId(mesh: mesh, index: $0.index) : $0 }
                    recorded.simplifyTarget = nil
                    recorded.result = nil
                    state = recorded
                } else {
                    state = done
                }
            }
        }
    }
}

extension LoadedObject {
    /// add_simplify_suggestion_notification()'s is_big_object(): an object of a
    /// single volume with a million triangles or more.
    func suggestsSimplify() -> Bool {
        parts.isEmpty && (instances.first?.inspection.facetCount ?? 0) >= simplifySuggestionTriangles
    }
}

/// add_simplify_suggestion_notification()'s triangles_to_suggest_simplify.
private let simplifySuggestionTriangles: Int64 = 1_000_000
