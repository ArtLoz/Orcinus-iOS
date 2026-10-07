import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// What the brim ears tool is open on: the copy, and the plate as the engine
/// loads it, without the objects' ears, which do not change the first layer.
public struct BrimEarsTarget: Hashable, Sendable {
    public var copy: PlateInstanceId
    public var plate: [PlacedModel]
    public var profiles: SlicingProfileSelection

    public init(copy: PlateInstanceId, plate: [PlacedModel], profiles: SlicingProfileSelection) {
        self.copy = copy
        self.plate = plate
        self.profiles = profiles
    }
}

/// OrcaSlicer's brim ears tool (GLGizmoBrimEars): while it is open the engine
/// keeps the first layer and the model parts of the selected copy; the ears
/// are the object's (ModelObject::brim_points), which every change the tool
/// makes replaces with the desktop app's snapshot.
public final class EditBrimEarsUseCase: Sendable {
    private let editor: BrimEarsEditor
    private let repository: PlateRepository

    public init(editor: BrimEarsEditor, repository: PlateRepository) {
        self.editor = editor
        self.repository = repository
    }

    /// What the engine's session is open on; null while none is.
    private let opened = Mutex<BrimEarsTarget?>(nil)

    /// GLGizmoBrimEars::on_is_activable(): the copy the tool works on, the one
    /// selected whole; null without one.
    public func copyOf(_ state: PlateState) -> PlateInstanceId? {
        guard state.selectedInstances.count == 1, let copy = state.selectedInstances.first else { return nil }
        return state.selectedPart == nil && state.objects.withMesh(copy.mesh) != nil ? copy : nil
    }

    /// What the tool opens on in [state] for [copy]; null while the plate can change.
    public func targetOf(_ state: PlateState, _ copy: PlateInstanceId) -> BrimEarsTarget? {
        if state.busy { return nil }
        guard let profiles = state.profiles else { return nil }
        if state.objects.withMesh(copy.mesh)?.instances.getOrNull(copy.instance) == nil { return nil }
        return BrimEarsTarget(
            copy: copy,
            plate: state.objects.map { plateObject in
                var placed = plateObject.placed()
                placed.brimPoints = []
                return placed
            },
            profiles: profiles
        )
    }

    /// on_set_state() turning the tool on, and data_changed(): the engine
    /// slices the copy's first layer unless it is open on it already, or
    /// [again] for a caller that has not seen it open. Null when nothing
    /// changed.
    public func open(_ target: BrimEarsTarget, again: Bool = false) async -> BrimEarsOutcome? {
        if opened.withLock({ $0 }) == target && !again { return nil }
        opened.withLock { $0 = nil }
        let index = target.plate.firstIndex { $0.mesh == target.copy.mesh } ?? -1
        if index < 0 { return .failure(BrimEarsOutcome.Failure(message: "The object is not on the plate")) }
        let outcome = await editor.beginBrimEars(plate: target.plate, index: index, instance: target.copy.instance, profiles: target.profiles)
        if case .success = outcome { opened.withLock { $0 = target } }
        return outcome
    }

    /// unproject_on_mesh2(): where a ray hits the copy past the section's plane ([clipping]), and the ear a press there places.
    public func hit(_ origin: Vector3, _ direction: Vector3, _ clipping: ClippingPlane?) async -> BrimEarHit? {
        await editor.hitBrimEars(origin: origin, direction: direction, clipping: clipping)
    }

    /// auto_generate(): [points] with the ears along the first layer's corners added.
    public func generate(_ points: [BrimPoint], _ maxAngle: Double, _ detectionRadius: Double, _ headDiameter: Double) async -> [BrimPoint] {
        await editor.generateBrimEars(points: points, maxAngle: maxAngle, detectionRadius: detectionRadius, headDiameter: headDiameter)
    }

    /// find_single(): the ears that touch neither the first layer nor an ear that does.
    public func invalid(_ points: [BrimPoint]) async -> [Int] {
        await editor.checkBrimEars(points: points)
    }

    /// update_model_object() after the snapshot the change takes ("Add brim
    /// ear", "Delete brim ear", "Move support point", "Change point head
    /// diameter", "Auto generate brim ear"): the object's ears replaced.
    public func commit(_ mesh: ScenePath, _ points: [BrimPoint]) {
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let target, target.brimPoints != points else { return }
            var recorded = state.recorded()
            recorded.objects = state.objects.replaced(target.withBrimPoints(points))
            recorded.result = nil
            state = recorded
        }
    }

    /// The tool closes, and the engine lets the copy go.
    public func end() async {
        if opened.withLock({ $0 }) == nil { return }
        opened.withLock { $0 = nil }
        await editor.endBrimEars()
    }

    /// on_set_state() turning the tool on (Plater::enter_gizmos_stack()): its
    /// snapshots go to a stack of its own, which Undo and Redo work on while
    /// it is open.
    public func enter() {
        repository.update { $0 = $0.enteredGizmosStack() }
    }

    /// on_set_state() turning it off (leave_gizmos_stack()): the main stack is
    /// the active one again, with the ears edited as one step ("Leaving Brim Ears").
    public func leave() {
        repository.update { $0 = $0.leftGizmosStack() }
    }
}

/// "Set the brim type of this object to "painted"" of the brim ears tool's
/// warning: the object's brim becomes "painted", so its ears take effect. The
/// desktop app sets the object's config without a step of Undo; the settings
/// shown follow.
public final class EnablePaintedBrimUseCase: Sendable {
    private let repository: PlateRepository
    private let settingsTabs: PresetSettingsTabs
    private let applicationScope: AppScope

    public init(repository: PlateRepository, settingsTabs: PresetSettingsTabs, applicationScope: AppScope) {
        self.repository = repository
        self.settingsTabs = settingsTabs
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ mesh: ScenePath) {
        var changed = false
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let target else { return }
            changed = true
            state.objects = state.objects.replaced(target.withSettings(ModelSettings(target.settings.values.merging([brimType: brimTypePainted]))))
            state.result = nil
        }
        if changed { applicationScope.launch { await self.settingsTabs.refresh() } }
    }
}

/// The brim_type option, and btPainted as OrcaSlicer writes it into a project.
private let brimType = "brim_type"
private let brimTypePainted = "painted"
