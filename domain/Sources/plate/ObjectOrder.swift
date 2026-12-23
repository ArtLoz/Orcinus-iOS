// Port of :domain plate/ObjectOrder.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// ObjectList::OnDrop(): a row of the object list dropped on another takes its
/// place, the rows between moving by one ("Object order changed"). An object
/// goes onto an object standing on the same plate; a volume onto a volume of
/// its object that may trade places with it ([canMoveVolume]). The parts move
/// in the plate's own list; the object's own mesh moves through the engine,
/// which writes the object anew. The moved row is selected.
public final class ObjectOrderUseCase: Sendable {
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

    public func moveObject(_ from: ScenePath, _ to: ScenePath) {
        repository.update { state in
            if state.busy || !state.canMoveObject(from, to) { return }
            let fromIndex = state.objects.firstIndex { $0.mesh == from } ?? -1
            let toIndex = state.objects.firstIndex { $0.mesh == to } ?? -1
            var objects = state.objects
            let dragged = objects.remove(at: fromIndex)
            objects.insert(dragged, at: toIndex)
            let moved = objects
            state = state.recorded()
            state.objects = moved
            state.selectedInstances = [PlateInstanceId(mesh: from)]
            state.selectedPart = nil
            state.selectedRange = nil
            state.result = nil
        }
    }

    /// The volume [from] (ObjectPartId.index) of the object with the [mesh] file dropped on its volume [to].
    public func moveVolume(_ mesh: ScenePath, _ from: Int, _ to: Int) {
        if from > 0 && to > 0 {
            moveParts(mesh, from, to)
        } else {
            moveOwnVolume(mesh, from, to)
        }
    }

    private func moveParts(_ mesh: ScenePath, _ from: Int, _ to: Int) {
        repository.update { state in
            guard !state.busy, let target = state.objects.withMesh(mesh), target.canMoveVolume(from, to) else { return }
            var parts = target.parts
            let part = parts.remove(at: from - 1)
            parts.insert(part, at: to - 1)
            // The volumes the painting lies on follow their parts.
            var order = Array(0...target.parts.count)
            let volume = order.remove(at: from)
            order.insert(volume, at: to)
            let meshes = target.paintedMeshes.map { painted in
                var moved = painted
                moved.volume = order.firstIndex(of: painted.volume) ?? painted.volume
                return moved
            }
            let objects = state.objects.replaced(target.withParts(parts).withPainted(target.painted, meshes))
            state = state.recorded()
            state.objects = objects
            state.selectedInstances = [PlateInstanceId(mesh: mesh)]
            state.selectedPart = ObjectPartId(mesh: mesh, index: to)
            state.selectedPartGroup = []
            state.selectedRange = nil
            state.result = nil
        }
    }

    private func moveOwnVolume(_ mesh: ScenePath, _ from: Int, _ to: Int) {
        var request: ([PlateObject], SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let profiles, let target, !target.placing, target.canMoveVolume(from, to) else { return }
            request = (state.objects, profiles)
            state.editing = true
            state.problem = nil
        }
        guard let (plate, profiles) = request else { return }
        applicationScope.launch { [self] in
            let index = plate.firstIndex { $0.mesh == mesh } ?? -1
            let target = plate[index]
            let prefix = sceneFiles.newImportPrefix()
            let outcome = await inspector.moveVolume(plate: plate.map { $0.placed() }, index: index, from: from, to: to, profiles: profiles, prefix: prefix)
            if Task.isCancelled {
                sceneFiles.deleteImport(prefix: prefix)
                repository.update { $0.editing = false }
                return
            }
            let loaded: [LoadedObject] = if case .success(let success) = outcome { success.objects } else { [] }
            let writtenObjects = loaded.map { $0.toPlateObjectOf(target) }
            let written = writtenObjects.count == 1 ? writtenObjects[0] : nil
            var changed = false
            repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + outcome.notices
                let at = state.objects.firstIndex { $0.mesh == mesh } ?? -1
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if let written, at >= 0 {
                    changed = true
                    let selectedVolume: Int? = if case .success(let success) = outcome { success.selectedVolume } else { nil }
                    state = done.recorded()
                    state.objects = done.objects.enumerated().map { position, plateObject in position == at ? written : plateObject }
                    state.selectedInstances = [PlateInstanceId(mesh: written.mesh)]
                    state.selectedPart = selectedVolume.map { ObjectPartId(mesh: written.mesh, index: $0) }
                    state.selectedRange = nil
                    state.result = nil
                } else {
                    state = done
                }
            }
            if !changed { sceneFiles.deleteImport(prefix: prefix) }
        }
    }
}

extension PlateState {
    /// ObjectList::can_drop() of an object: the object with the [to] file stands on
    /// the plate the object with the [from] file stands on, by their first copies.
    public func canMoveObject(_ from: ScenePath, _ to: ScenePath) -> Bool {
        if from == to { return false }
        guard let dragged = objects.withMesh(from)?.instances.first else { return false }
        guard let target = objects.withMesh(to)?.instances.first else { return false }
        guard let plate = plateOf(dragged) else { return false }
        return plateOf(target) == plate
    }
}

extension PlateObject {
    /// ObjectList::can_drop() of a volume of the object: the volume [from]
    /// (ObjectPartId.index) may take the place of the volume [to]. Volumes trade
    /// places with volumes of their kind alone; a model part moves while the
    /// object has another one, onto the first volume or with a model part first;
    /// negative parts, modifiers, blockers and enforcers move among their own, and
    /// a Precise Seam modifier among those of its group, strong or weak.
    public func canMoveVolume(_ from: Int, _ to: Int) -> Bool {
        if from == to { return false }
        guard let dragged = volumeAt(from)?.type else { return false }
        guard let target = volumeAt(to)?.type else { return false }
        if dragged == target && dragged != .part { return true }
        // Allow reordering only within the strong or weak modifier group.
        if dragged.isPreciseSeam && target.isPreciseSeam { return dragged.isPreciseSeamStrong == target.isPreciseSeamStrong }
        if dragged != target { return false }
        let solids = (0...parts.count).count { volumeAt($0)?.type == .part }
        if solids < 2 { return false }
        return to == 0 ||
            (from == 0 && volumeAt(1)?.type == .part) ||
            (from != 0 && volumeAt(0)?.type == .part)
    }
}
