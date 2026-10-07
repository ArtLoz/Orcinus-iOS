// Port of :domain plate/VolumeTypes.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// The part menu's "Change type" (ObjectList::set_volume_type): the volume
/// takes another type, the object's volumes are sorted by type, and the list
/// selects the volume in its new place, as one step of Undo ("Change part
/// type"). OrcaSlicer refuses to change the object's last solid part; its
/// message box says so.
public final class ChangeVolumeTypeUseCase: Sendable {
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

    public func callAsFunction(_ id: ObjectPartId, _ type: VolumeType) {
        var profiles: SlicingProfileSelection?
        repository.update { state in
            profiles = nil
            let target = state.objects.withMesh(id.mesh)
            let volume = target?.volumeAt(id.index)
            guard !state.busy, state.profiles != nil, let volume, volume.type != type, let target, !target.placing else { return }
            profiles = state.profiles
            state.editing = true
            state.problem = nil
        }
        guard let selection = profiles else { return }
        applicationScope.launch { [self] in
            let plate = repository.state.value.objects
            let index = plate.firstIndex { $0.mesh == id.mesh } ?? -1
            let old = plate.getOrNull(index)
            let prefix = sceneFiles.newImportPrefix()
            let outcome: ModelLoadOutcome
            if old == nil {
                outcome = .failure(ModelLoadOutcome.Failure(message: "The object is not on the plate"))
            } else {
                outcome = await inspector.setVolumeType(
                    plate: plate.map { $0.placed() },
                    index: index,
                    volume: id.index,
                    type: type,
                    profiles: selection,
                    prefix: prefix
                )
                if Task.isCancelled {
                    sceneFiles.deleteImport(prefix: prefix)
                    repository.update { $0.editing = false }
                    return
                }
            }
            let success: ModelLoadOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
            let changed: PlateObject? =
                if let old, let success, success.objects.count == 1 { success.objects[0].toPlateObjectOf(old) } else { nil }
            if changed == nil { sceneFiles.deleteImport(prefix: prefix) }
            repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + outcome.notices
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if let changed, state.objects.withMesh(id.mesh) != nil {
                    state = done.recorded()
                    state.objects = done.objects.map { $0.mesh == id.mesh ? changed : $0 }
                    state.selectedInstances = [PlateInstanceId(mesh: changed.mesh)]
                    state.selectedPart = success?.selectedVolume.flatMap { $0 >= 0 ? ObjectPartId(mesh: changed.mesh, index: $0) : nil }
                    state.selectedRange = nil
                    state.result = nil
                } else {
                    state = done
                }
            }
        }
    }

    /// ObjectList::set_volume_type() of several volumes of one object: none
    /// of them a text or an SVG for a support blocker or enforcer, and not
    /// every solid part of the object, which OrcaSlicer refuses with its
    /// message; they take [type] as one step of Undo ("Change part type"), the
    /// volumes are sorted by type, and the list selects them in their new
    /// places. The engine changes one volume at a time: those of a lower type
    /// from the last on and those of a higher one from the first on, so that
    /// each sorting leaves them in the order OrcaSlicer's single sort does.
    public func all(_ ids: [ObjectPartId], _ type: VolumeType) {
        if ids.count < 2 {
            if let id = ids.first { callAsFunction(id, type) }
            return
        }
        let mesh = ids[0].mesh
        var request: (SlicingProfileSelection, [VolumeType])?
        repository.update { state in
            request = nil
            let target = state.objects.withMesh(mesh)
            let profiles = state.profiles
            guard !state.busy, let profiles, let target, !target.placing, !ids.contains(where: { $0.mesh != mesh }) else { return }
            let types = (0...target.parts.count).map { target.volumeAt($0)?.type ?? .part }
            let parts = ids.compactMap { target.volumeAt($0.index) }
            let support = type == .supportBlocker || type == .supportEnforcer
            if parts.count != ids.count || (support && parts.contains { $0.emboss != nil }) || !parts.contains(where: { $0.type != type }) { return }
            if type != .part && parts.count(where: { $0.type == .part }) == types.count(where: { $0 == .part }) {
                state.plateNotices = state.plateNotices + [lastSolidPart]
                return
            }
            request = (profiles, types)
            state.editing = true
            state.problem = nil
        }
        guard let (profiles, before) = request else { return }
        let targets = Array(LinkedHashSet(ids.map(\.index)))
        let lower = targets.filter { before[$0].ordinal < type.ordinal }.sorted(by: >)
        let higher = targets.filter { before[$0].ordinal > type.ordinal }.sorted()
        applicationScope.launch { [self] in
            // Where every volume is, by its place before the change; ModelObject::sort_volumes(true) is a stable sort by type.
            var types = before
            var order = Array(before.indices)
            var current = mesh
            var recorded = false
            defer { repository.update { $0.editing = false } }
            for volume in lower + higher {
                let plate = repository.state.value.objects
                let index = plate.firstIndex { $0.mesh == current } ?? -1
                guard let old = plate.getOrNull(index) else { break }
                let prefix = sceneFiles.newImportPrefix()
                let outcome = await inspector.setVolumeType(
                    plate: plate.map { $0.placed() },
                    index: index,
                    volume: order.firstIndex(of: volume) ?? -1,
                    type: type,
                    profiles: profiles,
                    prefix: prefix
                )
                // Kotlin's CancellationException deletes the meshes and leaves through the finally.
                if Task.isCancelled {
                    sceneFiles.deleteImport(prefix: prefix)
                    return
                }
                let changed: PlateObject? =
                    if case .success(let success) = outcome, success.objects.count == 1 { success.objects[0].toPlateObjectOf(old) } else { nil }
                guard let changed else {
                    sceneFiles.deleteImport(prefix: prefix)
                    repository.update { state in
                        state.plateNotices = state.plateNotices + outcome.notices
                        if case .failure(let failure) = outcome { state.problem = PlateProblem(kind: .placementFailed, detail: failure.message) }
                    }
                    break
                }
                types[volume] = type
                order = order.stableSorted(by: { types[$0].ordinal })
                let selected = targets.map { ObjectPartId(mesh: changed.mesh, index: order.firstIndex(of: $0) ?? -1) }
                let edited = current
                let first = !recorded
                repository.update { state in
                    if state.objects.withMesh(edited) == nil { return }
                    let objects = state.objects.map { $0.mesh == edited ? changed : $0 }
                    if first { state = state.recorded() }
                    state.objects = objects
                    state.plateNotices = state.plateNotices + outcome.notices
                    state.selectedInstances = [PlateInstanceId(mesh: changed.mesh)]
                    state.selectedPart = selected[0]
                    state.selectedPartGroup = Set(selected)
                    state.selectedRange = nil
                    state.result = nil
                }
                recorded = true
                current = changed.mesh
            }
        }
    }
}

/// set_volume_type()'s show_error() when every solid part of an object would change.
private let lastSolidPart = SettingsDialog(
    id: "last_solid_part",
    icon: .error,
    title: [],
    text: [OrcaText(msgid: "The type of the last solid object part is not to be changed.")],
    question: false,
    yes: nil,
    no: nil
)
