import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// What the measuring tool is open on: the plate as the engine loads it, the
/// selected volumes on it, the presets, and whether it measures in the
/// assembly view.
public struct MeasureTarget: Hashable, Sendable {
    public var plate: [PlacedModel]
    public var volumes: [MeasuredVolume]
    public var profiles: SlicingProfileSelection
    public var assemblyView: Bool

    public init(plate: [PlacedModel], volumes: [MeasuredVolume], profiles: SlicingProfileSelection, assemblyView: Bool = false) {
        self.plate = plate
        self.volumes = volumes
        self.profiles = profiles
        self.assemblyView = assemblyView
    }
}

/// OrcaSlicer's measuring tool (GLGizmoMeasure): while it is open the engine
/// keeps the features of the selected volumes and the tool's two selections.
/// The tool opens anew whenever the selection or the plate changes, as
/// data_changed() registers the volumes again and resets the selections.
public final class MeasureUseCase: Sendable {
    private let measurer: PlateMeasurer
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository

    public init(measurer: PlateMeasurer, sceneFiles: SceneFiles, repository: PlateRepository) {
        self.measurer = measurer
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    /// What the engine's session is open on; null while none is.
    private let opened = Mutex<MeasureTarget?>(nil)

    /// GLGizmoMeasure::on_is_activable(): what the tool measures in [state],
    /// the selected volumes; null while nothing is selected or the plate can
    /// change.
    // state nil stands for Kotlin's default, repository.state.value, which a Swift default cannot refer to.
    public func targetOf(_ state: PlateState? = nil, _ assemblyView: Bool = false) -> MeasureTarget? {
        let state = state ?? repository.state.value
        if state.busy { return nil }
        guard let profiles = state.profiles else { return nil }
        let volumes = state.measuredVolumes()
        if volumes.isEmpty { return nil }
        return MeasureTarget(plate: state.objects.map { $0.placed() }, volumes: volumes, profiles: profiles, assemblyView: assemblyView)
    }

    /// register_single_mesh_pick() and reset_all_feature(): the engine opens on
    /// [target] unless it is open on it already, or [again] for a caller that
    /// has not seen it open. Null when nothing changed.
    public func open(_ target: MeasureTarget, again: Bool = false) async -> MeasureOutcome? {
        if opened.withLock({ $0 }) == target && !again { return nil }
        opened.withLock { $0 = nil }
        let outcome = await measurer.beginMeasure(
            plate: target.plate,
            volumes: target.volumes,
            profiles: target.profiles,
            assemblyView: target.assemblyView
        )
        if case .success = outcome { opened.withLock { $0 = target } }
        return outcome
    }

    /// on_render(): what is under the finger along [ray].
    public func hover(_ ray: MeasureRay) async -> MeasureHoverOutcome {
        await measurer.hoverMeasure(ray: ray)
    }

    /// on_mouse(): a tap along [ray] selects or deselects what is there.
    public func select(_ ray: MeasureRay) async -> MeasureOutcome {
        await measurer.selectMeasure(ray: ray)
    }

    /// The window's reset buttons and Delete: reset_feature1(), reset_feature2() or reset_all_feature().
    public func reset(_ reset: MeasureReset) async -> MeasureOutcome {
        await measurer.resetMeasure(reset: reset)
    }

    /// The dimensioning's "Edit to scale" (perform_scale()): the selection
    /// scaled by [ratio] after the snapshot "Scale", and the tool's selections
    /// following it; the tool is not opened anew for the change it made itself
    /// (m_pending_scale). Null when nothing was scaled.
    public func scale(_ ratio: Double) async -> MeasureOutcome? {
        await edit { target, prefix in
            await self.measurer.scaleMeasure(plate: target.plate, ratio: ratio, profiles: target.profiles, prefix: prefix)
        }
    }

    /// The assembly tool's [action] with its [values] ("MoveInMeasure",
    /// "RotateInMeasure" and the other snapshots of GLGizmoMeasure's
    /// set_distance() and kin), the selections following the volumes. Null
    /// when nothing changed.
    public func assemble(_ action: AssemblyAction, _ values: [Double] = []) async -> MeasureOutcome? {
        await edit { target, prefix in
            await self.measurer.assembleMeasure(plate: target.plate, action: action, values: values, profiles: target.profiles, prefix: prefix)
        }
    }

    /// An edit the engine makes to the volumes the tool is open on: the objects
    /// that changed take their places after a snapshot, the selection follows
    /// their new mesh files, and the engine's session, which follows the
    /// change already, is not opened anew for it.
    private func edit(_ call: (MeasureTarget, ScenePath) async -> MeasureEditOutcome) async -> MeasureOutcome? {
        let state = repository.state.value
        guard let target = opened.withLock({ $0 }), target == targetOf(state, target.assemblyView) else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        // The measurer does not throw: what Kotlin caught as a failure is its outcome.
        let outcome = await call(target, prefix)
        if Task.isCancelled {
            sceneFiles.deleteImport(prefix: prefix)
            return nil
        }
        let edited: MeasureEdit? = if case .success(let success) = outcome { success.edit } else { nil }
        let written: ModelLoadOutcome.Success? = if case .success(let success)? = edited?.objects { success } else { nil }
        guard let edited, let written, written.objects.count == edited.objectIndexes.count else {
            sceneFiles.deleteImport(prefix: prefix)
            let message: String? = if case .failure(let failure) = outcome {
                failure.message
            } else if case .failure(let failure)? = edited?.objects {
                failure.message
            } else {
                nil
            }
            repository.update { $0.problem = PlateProblem(kind: .placementFailed, detail: message) }
            return nil
        }
        if written.objects.isEmpty {
            sceneFiles.deleteImport(prefix: prefix)
            return .success(MeasureOutcome.Success(measurement: edited.measurement))
        }
        let sources = edited.objectIndexes.map { state.objects[$0] }
        var applied = false
        repository.update { current in
            applied = false
            if sources.contains(where: { current.objects.withMesh($0.mesh) == nil }) { return }
            let made = written.objects.enumerated().map { index, loaded in loaded.toPlateObjectOf(sources[index]) }
            let meshes = LinkedHashMap(zip(sources.map { $0.mesh }, made.map { $0.mesh }))
            let objects = sources.indices.reduce(current.objects) { objects, index in objects.replaced(sources[index].mesh, made[index]) }
            // take_snapshot("MoveInMeasure", ...) and the tool's others: GizmoAction.
            var changed = current.recorded(gizmoAction: true)
            changed.objects = objects
            changed.selectedInstances = LinkedHashSet(
                current.selectedInstances.map { id in meshes[id.mesh].map { PlateInstanceId(mesh: $0, instance: id.instance) } ?? id }
            )
            changed.selectedPart = current.selectedPart.map { part in meshes[part.mesh].map { ObjectPartId(mesh: $0, index: part.index) } ?? part }
            changed.result = nil
            // The engine's session already measures the changed volumes.
            let target = targetOf(changed)
            opened.withLock { $0 = target }
            applied = true
            current = changed
        }
        if !applied {
            sceneFiles.deleteImport(prefix: prefix)
            return nil
        }
        return .success(MeasureOutcome.Success(measurement: edited.measurement))
    }

    /// The tool closes, and the engine lets the volumes go.
    public func end() async {
        if opened.withLock({ $0 }) == nil { return }
        opened.withLock { $0 = nil }
        await measurer.endMeasure()
    }

    /// The top of the undo stack when the tool opened, null for an empty one; [entered] whether it is open.
    private let enteredTop = Mutex<PlateSnapshot?>(nil)
    private let entered = Mutex(false)

    /// GLGizmosManager::activate_gizmo() turning the tool on: "Entering Measure gizmo" or "Entering Assembly gizmo".
    public func enter() {
        let top = repository.state.value.history.undo.last
        enteredTop.withLock { $0 = top }
        entered.withLock { $0 = true }
    }

    /// activate_gizmo() turning it off: the leaving snapshot, after which the
    /// steps the tool took in a row are one (reduce_noisy_snapshots()).
    public func leave() {
        if !entered.withLock({ $0 }) { return }
        entered.withLock { $0 = false }
        let top = enteredTop.withLock { $0 }
        enteredTop.withLock { $0 = nil }
        repository.update { $0.history = $0.history.reducedNoisySnapshots(top) }
    }
}

extension PlateState {
    /// Selection::get_volume_idxs() as the measuring tool takes it: the selected
    /// part of each selected copy, or all of each copy's volumes, by their indexes
    /// on the plate.
    public func measuredVolumes() -> [MeasuredVolume] {
        selectedInstances.compactMap { copy -> MeasuredVolume? in
            let objectIndex = objects.firstIndex { $0.mesh == copy.mesh } ?? -1
            if objectIndex < 0 || !objects[objectIndex].instances.indices.contains(copy.instance) { return nil }
            return MeasuredVolume(
                objectIndex: objectIndex,
                instanceIndex: copy.instance,
                volumeIndex: selectedPart.flatMap { $0.mesh == copy.mesh ? $0.index : nil }
            )
        }.stableSorted { ($0.objectIndex, $0.instanceIndex) < ($1.objectIndex, $1.instanceIndex) }
    }
}
