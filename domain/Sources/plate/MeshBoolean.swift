import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// GLGizmoMeshBoolean's "Union", "Difference" and "Intersection": the volumes
/// source and tool (ModelObject::volumes) of the object of the copy are
/// joined, subtracted or intersected by the engine, and the result takes the
/// source's place ("Mesh Boolean"); a union takes the tool away, the others
/// when asked to, a step of Undo of its own ("Delete part"), but not from a
/// part of a cut, which asks to invalidate the cut info instead
/// (del_from_cut_object()). The object list then selects the new volume. An
/// empty result changes nothing and warns "Unable to perform boolean operation
/// on selected parts". Answers true once the volumes changed.
public final class MeshBooleanUseCase: Sendable {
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

    public func callAsFunction(
        _ copy: PlateInstanceId,
        _ source: Int,
        _ tool: Int,
        _ operation: MeshBooleanOperation,
        deleteInput: Bool
    ) -> Task<Bool, Never> {
        var request: (first: [PlateObject], second: SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let target = state.objects.withMesh(copy.mesh)
            guard !state.busy, let profiles, let target, !target.placing else { return }
            request = (state.objects, profiles)
            state.editing = true
            state.problem = nil
        }
        guard let request else { return Task { false } }
        let (plate, profiles) = request
        // applicationScope.async: the scope runs the work, and the task returned answers what it gave.
        let answer = Answer()
        let work = applicationScope.launch {
            let index = plate.firstIndex { $0.mesh == copy.mesh } ?? -1
            let target = plate[index]
            let prefix = self.sceneFiles.newImportPrefix()
            // The inspector does not throw: what Kotlin caught as a failure is its outcome.
            let outcome = await self.inspector.meshBoolean(
                plate: plate.map { $0.placed() },
                index: index,
                source: source,
                tool: tool,
                operation: operation,
                deleteInput: deleteInput,
                profiles: profiles,
                prefix: prefix
            )
            if Task.isCancelled {
                self.sceneFiles.deleteImport(prefix: prefix)
                self.repository.update { $0.editing = false }
                return
            }
            let success: ModelLoadOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
            let written = (success?.objects ?? []).map { $0.toPlateObjectOf(target) }
            // del_subobject_from_object() refuses the last solid part with its message, before it asks about a cut.
            let refused = outcome.notices.contains { $0.id == Self.lastSolidPart }
            let askCut = (operation == .union || deleteInput) && written.count == 1 && !refused
            let toolType = target.volumeAt(tool)?.type ?? .part
            var changed = false
            self.repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + outcome.notices
                let at = state.objects.firstIndex { $0.mesh == copy.mesh } ?? -1
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if written.isEmpty {
                    done.problem = PlateProblem(kind: .meshBooleanFailed, detail: nil)
                    state = done
                } else if at < 0 {
                    state = done
                } else {
                    changed = true
                    let last = written.last!
                    // "Mesh Boolean", then "Delete part" when the tool went. The
                    // result takes the source's place in the object, so the tool,
                    // open until the end, keeps its picks for the object written
                    // anew (GLGizmoMeshBoolean::on_save() of "Delete part").
                    let steps = written.reduce(done) { step, result in
                        var next = step.recorded()
                        next.objects = step.objects.enumerated().map { position, plateObject in position == at ? result : plateObject }
                        next.meshBooleanTool?.copy = PlateInstanceId(mesh: result.mesh, instance: copy.instance)
                        return next
                    }
                    let question = askCut ? target.cutVolumeQuestion(toolType) : nil
                    var asked = question
                    asked?.request = .invalidateCut(PlateRequest.InvalidateCut(mesh: last.mesh))
                    var selected = steps
                    selected.selectedInstances = [PlateInstanceId(mesh: last.mesh, instance: copy.instance)]
                    selected.selectedPart = success?.selectedVolume.map { ObjectPartId(mesh: last.mesh, index: $0) }
                    selected.selectedRange = nil
                    selected.result = nil
                    selected.plateQuestion = asked ?? steps.plateQuestion
                    state = selected
                }
            }
            if !changed && !written.isEmpty { self.sceneFiles.deleteImport(prefix: prefix) }
            if written.isEmpty { self.sceneFiles.deleteImport(prefix: prefix) }
            answer.changed.withLock { $0 = changed }
        }
        return Task {
            await work.value
            return answer.changed.withLock { $0 }
        }
    }

    /// The engine's message of ObjectList::del_subobject_from_object() for the last solid part.
    private static let lastSolidPart = "delete_last_solid_part"

    /// What the work the scope ran answered, for the task that waits for it; false until then.
    private final class Answer: Sendable {
        let changed = Mutex(false)
    }
}
