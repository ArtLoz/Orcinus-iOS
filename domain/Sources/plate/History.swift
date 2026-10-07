// Port of :domain plate/History.kt of the Android version.

import CoreConcurrency
import CoreModel
import StorageAPI

extension PlateState {
    /// The plate as the undo/redo stack keeps it: settled, as a snapshot is taken between actions.
    func snapshot() -> PlateSnapshot {
        PlateSnapshot(
            objects: objects.map { plateObject in
                plateObject.withInstances(
                    plateObject.instances.map { instance in
                        var settled = instance
                        settled.placing = false
                        return settled
                    }
                )
            },
            selectedInstances: selectedInstances,
            selectedPart: selectedPart,
            selectedRange: selectedRange,
            plates: partPlates().map { PartPlate(name: $0.name, locked: $0.locked, settings: $0.settings) },
            currentPlate: currentPlate,
            layerEditing: layerEditing,
            meshBoolean: meshBooleanTool,
            selectedPartGroup: selectedPartGroup
        )
    }

    /// Plater::TakeSnapshot before an action changes the plate: [before], the plate
    /// as it is unless an open tool kept an earlier state, joins the undo stack, and
    /// the states Undo left are gone (UndoRedo::Stack::take_snapshot drops the
    /// snapshots after the active one). [gizmoAction] is the snapshot's type
    /// (UndoRedo::SnapshotType::GizmoAction, else Action).
    // `before` nil stands for Kotlin's default, snapshot(), which a Swift default cannot refer to.
    func recorded(_ before: PlateSnapshot? = nil, gizmoAction: Bool = false) -> PlateState {
        var taken = before ?? snapshot()
        taken.gizmoAction = gizmoAction
        var state = self
        state.history.undo = history.undo + [taken]
        state.history.redo = []
        return state
    }

    /// Plater::priv::enter_gizmos_stack() after the tool's EnteringGizmo snapshot:
    /// the main stack waits aside with the state the tool was entered from, and
    /// Undo and Redo work on the tool's own stack, empty at first ("Gizmos-Initial").
    func enteredGizmosStack() -> PlateState {
        if history.main != nil { return self }
        var main = history
        main.beforeTool = snapshot()
        var state = self
        state.history = PlateHistory(main: main)
        return state
    }

    /// leave_gizmos_stack() and the LeavingGizmoWithAction snapshot that
    /// GLGizmosManager::activate_gizmo() takes after it: the tool's stack is
    /// dropped, and the main one, active again, has the tool's work as one step
    /// back to the state it was entered from, when the plate changed meanwhile.
    func leftGizmosStack() -> PlateState {
        guard let main = history.main else { return self }
        let before = main.beforeTool
        var restored = main
        restored.beforeTool = nil
        let now = snapshot()
        let changed = before.map { now.objects != $0.objects || now.plates != $0.plates } ?? false
        var state = self
        if !changed {
            state.history = restored
            return state
        }
        var step = before!
        step.gizmoAction = true
        restored.undo = restored.undo + [step]
        restored.redo = []
        state.history = restored
        return state
    }
}

extension PlateHistory {
    /// StackImpl::reduce_noisy_snapshots() once a tool that takes its entering and
    /// leaving snapshots closes: of each run of GizmoAction snapshots its actions
    /// took since [entered] (the top of the undo stack when it opened, null for an
    /// empty one), the first alone stays, so Undo goes back over the run at once;
    /// the leaving snapshot drops what Undo left. A stack the tool undid past
    /// where it was entered keeps what it has.
    func reducedNoisySnapshots(_ entered: PlateSnapshot?) -> PlateHistory {
        // Kotlin finds [entered] by identity (===): a snapshot is a value here, found by equality.
        let start = if let entered { (undo.lastIndex(where: { $0 == entered }) ?? -1) + 1 } else { 0 }
        if start == 0 && entered != nil { return self }
        if start >= undo.count { return self }
        var kept = Array(undo.prefix(start))
        for snapshot in undo.dropFirst(start) {
            if snapshot.gizmoAction && kept.count > start && kept.last!.gizmoAction { continue }
            kept.append(snapshot)
        }
        var history = self
        history.undo = kept
        history.redo = []
        return history
    }
}

/// Plater::undo() and redo(): the plate goes back to the state before the last
/// action, or forward to the one Undo left, with the selection it had then.
/// Snapshots of a mere selection change are not kept, since OrcaSlicer skips
/// them anyway (undo-redo until a modifying snapshot). The objects are then
/// judged against the build volume of the printer selected now, and the
/// settings tabs describe what the plate holds again. Each state keeps the
/// type of the action between it and the state it was left for, so Redo gives
/// Undo the snapshot back as it was taken.
public final class UndoRedoPlateUseCase: Sendable {
    private let repository: PlateRepository
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let settingsTabs: PresetSettingsTabs
    private let applicationScope: AppScope

    public init(
        repository: PlateRepository,
        placePlateObjects: PlacePlateObjectsUseCase,
        settingsTabs: PresetSettingsTabs,
        applicationScope: AppScope
    ) {
        self.repository = repository
        self.placePlateObjects = placePlateObjects
        self.settingsTabs = settingsTabs
        self.applicationScope = applicationScope
    }

    /// Plater::priv::undo(): from the assembly view ([assemblyView]) only an
    /// action of a tool (UndoRedo::SnapshotType::GizmoAction) is undone; any
    /// other leaves the plate as it is.
    public func undo(assemblyView: Bool = false) {
        move(undo: true) { history, current in
            guard let target = history.undo.last, !assemblyView || target.gizmoAction else { return nil }
            var left = current
            left.gizmoAction = target.gizmoAction
            var moved = history
            moved.undo = Array(history.undo.dropLast(1))
            moved.redo = [left] + history.redo
            return (target, moved)
        }
    }

    public func redo() {
        move(undo: false) { history, current in
            guard let target = history.redo.first else { return nil }
            var left = current
            left.gizmoAction = target.gizmoAction
            var moved = history
            moved.undo = history.undo + [left]
            moved.redo = Array(history.redo.dropFirst(1))
            return (target, moved)
        }
    }

    private func move(undo: Bool, _ step: (PlateHistory, PlateSnapshot) -> (PlateSnapshot, PlateHistory)?) {
        var moved = false
        repository.update { state in
            moved = false
            let possible = undo ? state.canUndo : state.canRedo
            if !possible { return }
            guard let (target, history) = step(state.history, state.snapshot()) else { return }
            moved = true
            state = state.restored(target, history)
        }
        if !moved { return }
        // Plater::priv::undo_redo_to() reloads the scene, which judges every copy against the build volume.
        if !repository.state.value.objects.isEmpty { placePlateObjects(.updatePrintVolume) }
        applicationScope.launch { [settingsTabs] in await settingsTabs.refresh() }
    }
}

// UndoRedoPlateUseCase's private member extension.
private extension PlateState {
    func restored(_ target: PlateSnapshot, _ history: PlateHistory) -> PlateState {
        let copies = Set(target.objects.flatMap { plateObject in plateObject.instances.indices.map { PlateInstanceId(mesh: plateObject.mesh, instance: $0) } })
        let now = platesLeft()
        let plates = target.plates.enumerated().map { index, kept -> PartPlate in
            let plate = now.getOrNull(index)
            let settings = kept.settings.withFlushVolumesOf(plateSettings)
            // G-code sliced before applies only while the plate prints the same.
            let result: PlateSliceResult? =
                if let plate, let result = plate.result, objects == target.objects && plate.settings == settings { result } else { nil }
            return PartPlate(
                name: kept.name,
                locked: kept.locked,
                settings: settings,
                // The codes on the layers are the model's, by plate index, which the stack leaves alone.
                layerGcodes: plate?.layerGcodes ?? [],
                result: result,
                basis: plate?.basis
            )
        }
        var restored = self
        restored.objects = target.objects
        restored.selectedInstances = target.selectedInstances.filter { copies.contains($0) }
        restored.selectedPart = target.selectedPart
        restored.selectedPartGroup = target.selectedPartGroup
        restored.selectedRange = target.selectedRange
        restored.selectedRangeGroup = []
        restored.history = history
        // Plater::priv::undo_redo_to(): the variable layer height is on after
        // the jump as it was when the snapshot was taken, where it is allowed.
        restored.layerEditing = target.layerEditing
        // GLGizmosManager::load(): the mesh boolean tool as it was then.
        restored.meshBooleanTool = target.meshBoolean
        restored.gizmoRestores = gizmoRestores + 1
        restored = restored.withPlates(plates, Swift.min(Swift.max(target.currentPlate, 0), plates.count - 1))
        if restored.layerEditing && restored.layerEditingObject() == nil { restored.layerEditing = false }
        return restored
    }
}

/// The meshes of objects stay on disk while the plate, its undo/redo stack or
/// the clipboard refers to them, as the desktop app keeps a volume's mesh while
/// a snapshot holds it; a mesh nothing refers to any more is deleted. Files an
/// import or an edit is still writing are nobody's yet and are left alone.
public final class ObjectMeshRetention: Sendable {
    private let repository: PlateRepository
    private let sceneFiles: SceneFiles

    public init(repository: PlateRepository, sceneFiles: SceneFiles) {
        self.repository = repository
        self.sceneFiles = sceneFiles
    }

    public func run() async {
        var kept = LinkedHashSet<ScenePath>()
        for await referenced in repository.state.changes(of: { $0.referencedMeshes() }) {
            // Kotlin's collect() throws CancellationException before a value comes after the cancellation.
            if Task.isCancelled { return }
            kept.subtracting(referenced).forEach { sceneFiles.deleteObjectMesh(mesh: $0) }
            kept = referenced
        }
    }
}

/// UndoRedo::Stack::release_least_recently_used(), which runs once a snapshot is
/// taken and once the plate moved through the stack: while the stack holds more
/// than its limit — a tenth of the device's memory, at most 1 GiB
/// (StackImpl::m_memory_limit) — its oldest snapshot goes; the snapshot just
/// before the active state stays, as the desktop does not release the last one
/// to undo. The app keeps the stack's meshes as files, and their size is what
/// the stack holds.
public final class UndoStackMemoryLimit: Sendable {
    private let repository: PlateRepository
    private let sceneFiles: SceneFiles
    private let limitBytes: Int64

    public init(repository: PlateRepository, sceneFiles: SceneFiles, limitBytes: Int64) {
        self.repository = repository
        self.sceneFiles = sceneFiles
        self.limitBytes = limitBytes
    }

    public func run() async {
        for await history in repository.state.changes(of: { $0.history }) {
            // Kotlin's collect() throws CancellationException before a value comes after the cancellation.
            if Task.isCancelled { return }
            release(history)
        }
    }

    private func release(_ history: PlateHistory) {
        let others = history.redo + [history.beforeTool].compactMap { $0 } + history.main.snapshots()
        var undo = history.undo
        // m_snapshots: the undo snapshots, the active state and the redo ones.
        while memsize(undo + others) > limitBytes && undo.count + 1 + history.redo.count >= 3 && undo.count > 1 {
            undo = Array(undo.dropFirst(1))
        }
        let released = history.undo.count - undo.count
        if released == 0 { return }
        repository.update { state in
            // The stack moved on meanwhile: the next change of it is judged again.
            // Kotlin compares the first snapshots by identity (!==): a snapshot is a value here, compared by equality.
            if state.history.undo.first != history.undo.first { return }
            state.history.undo = Array(state.history.undo.dropFirst(released))
        }
    }

    /// StackImpl::memsize(): every mesh the snapshots hold, once.
    private func memsize(_ snapshots: [PlateSnapshot]) -> Int64 {
        Set(snapshots.flatMap { snapshot in snapshot.objects.flatMap { $0.files() } }).reduce(0) { $0 + sceneFiles.sizeOf(path: $1) }
    }

    /// StackImpl(): min(total_physical_memory() / 10, 1 GiB).
    public static func limitFor(_ totalMemoryBytes: Int64) -> Int64 { Swift.min(totalMemoryBytes / 10, 1 * 16384 * 65536) }
}

extension PlateState {
    /// Every mesh file the plate, its history and its clipboard refer to.
    func referencedMeshes() -> LinkedHashSet<ScenePath> {
        var meshes = LinkedHashSet<ScenePath>()
        objects.forEach { meshes.formUnion($0.files()) }
        (history.undo + history.redo + [history.beforeTool].compactMap { $0 } + history.main.snapshots()).forEach { snapshot in
            snapshot.objects.forEach { meshes.formUnion($0.files()) }
        }
        switch clipboard {
        case .objects(let kept): kept.objects.forEach { meshes.formUnion($0.files()) }
        case .volumes(let kept): meshes.formUnion(kept.source.files())
        case nil: break
        }
        return meshes
    }
}

extension PlateHistory? {
    /// Every snapshot of the main stack while a tool's own stack is active (Plater::priv::m_undo_redo_stack_main).
    fileprivate func snapshots() -> [PlateSnapshot] {
        guard let history = self else { return [] }
        return history.undo + history.redo + [history.beforeTool].compactMap { $0 } + history.main.snapshots()
    }
}

extension PlateObject {
    /// The files an object is drawn and loaded from, its painted facets among them.
    func files() -> LinkedHashSet<ScenePath> {
        var files = LinkedHashSet<ScenePath>()
        instances.forEach { files.insert($0.inspection.mesh) }
        parts.forEach { part in
            files.insert(part.mesh)
            if let source = part.source { files.insert(ScenePath(source.value)) }
            if let file = part.painted.file { files.insert(file) }
            if let emboss = part.emboss { files.insert(emboss.file) }
        }
        paintedMeshes.forEach { files.insert($0.mesh) }
        if let file = painted.file { files.insert(file) }
        if let emboss = volume.emboss { files.insert(emboss.file) }
        if case .importedModel(let model) = self { files.insert(ScenePath(model.file.path.value)) }
        return files
    }
}
