import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// ObjectList::load_subobject(): "Load..." of the submenus that add a part, a
/// negative volume, a modifier, a support blocker or a support enforcer. Each
/// file the user picked joins the object as one volume of its kind, in their
/// order (load_modifier()): named after the file, printed with the object's
/// filament when it is a part, where it stood in its file beside the object's
/// own mesh. A STEP file asks StepMeshDialog first; its Cancel, as a file that
/// cannot be read, stops the load at that file and keeps the volumes before
/// it. One Undo step takes them all ("Load Part" or "Load Modifier"), and the
/// object list selects the first new volume.
public final class LoadObjectVolumesUseCase: Sendable {
    private let importModel: ImportModelUseCase
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let stepMeshPrompt: StepMeshPrompt
    private let repository: PlateRepository
    private let applicationScope: AppScope

    public init(
        importModel: ImportModelUseCase,
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        stepMeshPrompt: StepMeshPrompt,
        repository: PlateRepository,
        applicationScope: AppScope
    ) {
        self.importModel = importModel
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.stepMeshPrompt = stepMeshPrompt
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ mesh: ScenePath, _ type: VolumeType, _ documents: [ExternalDocumentReference]) {
        if documents.isEmpty { return }
        var request: (first: [PlateObject], second: SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let profiles, let target, !target.placing else { return }
            request = (state.objects, profiles)
            state.editing = true
            state.problem = nil
        }
        guard let request else { return }
        let (plate, profiles) = request
        applicationScope.launch {
            var objects = plate
            var current = mesh
            var selected: Int?
            var written: ScenePath?
            var notices: [SettingsDialog] = []
            var problem: PlateProblem?
            // Kotlin's try: a cancelled load stops at the file it was at and, as
            // its finally, keeps the volumes loaded before.
            loading: for document in documents {
                let index = objects.firstIndex { $0.mesh == current } ?? -1
                let imported = await self.importModel(document)
                if Task.isCancelled { break }
                let source: ImportedModelFile
                switch imported {
                case .success(let success):
                    source = success.model
                case .failure(let failure):
                    problem = PlateProblem(kind: .importFailed, detail: failure.message)
                    break loading
                }
                let prefix = self.sceneFiles.newImportPrefix()
                // The inspector does not throw: what Kotlin caught as a failure is its outcome.
                let outcome = await self.loadVolume(objects.map { $0.placed() }, index, source.path, source.displayName, type, profiles, prefix)
                if Task.isCancelled {
                    self.sceneFiles.deleteImport(prefix: prefix)
                    break
                }
                notices += outcome.notices
                let success: ModelLoadOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
                let loaded = success.flatMap { $0.objects.count == 1 ? $0.objects[0].toPlateObjectOf(objects[index]) : nil }
                guard let loaded, let success else {
                    self.sceneFiles.deleteImport(prefix: prefix)
                    if case .failure(let failure) = outcome { problem = PlateProblem(kind: .importFailed, detail: failure.message) }
                    break
                }
                if selected == nil { selected = success.selectedVolume }
                // The object of the file before is no one's any more: its meshes go.
                if let written { self.sceneFiles.deleteImport(prefix: written) }
                written = prefix
                objects = objects.map { $0.mesh == current ? loaded : $0 }
                current = loaded.mesh
            }
            let loaded = current != mesh ? objects.withMesh(current) : nil
            self.repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + notices
                done.problem = problem ?? state.problem
                if let loaded, state.objects.withMesh(mesh) != nil {
                    let instance = state.selectedInstances.first { $0.mesh == mesh }?.instance ?? 0
                    var recorded = done.recorded()
                    recorded.objects = state.objects.map { $0.mesh == mesh ? loaded : $0 }
                    // ObjectList::load_subobject() selects the new volumes.
                    recorded.selectedInstances = [PlateInstanceId(mesh: loaded.mesh, instance: instance)]
                    recorded.selectedPart = selected.map { ObjectPartId(mesh: loaded.mesh, index: $0) }
                    recorded.selectedRange = nil
                    recorded.result = nil
                    state = recorded
                } else {
                    state = done
                }
            }
            // An object that did not join the plate after all.
            if let loaded, self.repository.state.value.objects.withMesh(loaded.mesh) == nil, let written {
                self.sceneFiles.deleteImport(prefix: written)
            }
        }
    }

    /// load_modifier() of one file: a STEP file asks StepMeshDialog, whose Cancel adds nothing.
    private func loadVolume(
        _ plate: [PlacedModel],
        _ index: Int,
        _ source: ModelPath,
        _ name: String,
        _ type: VolumeType,
        _ profiles: SlicingProfileSelection,
        _ prefix: ScenePath
    ) async -> ModelLoadOutcome {
        let outcome = await inspector.loadVolume(plate: plate, index: index, source: source, name: name, type: type, profiles: profiles, prefix: prefix)
        if Task.isCancelled { return outcome }
        guard case .stepMesh(let stepMesh) = outcome else { return outcome }
        guard let options = await stepMeshPrompt.ask(source, stepMesh.options) else {
            return .success(ModelLoadOutcome.Success(objects: [], notices: stepMesh.notices))
        }
        return await inspector.loadVolume(
            plate: plate,
            index: index,
            source: source,
            name: name,
            type: type,
            profiles: profiles,
            prefix: prefix,
            stepMesh: options
        )
    }
}
