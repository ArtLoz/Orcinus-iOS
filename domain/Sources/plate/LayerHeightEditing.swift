import CoreModel
import SlicingAPI
import Synchronization

/// What the variable layer height bar is open on: the object with the [mesh]
/// file as the engine loads it, without its profile, the presets and the
/// plate's settings it is sliced with, and the object's own [profile].
public struct LayerEditingTarget: Hashable, Sendable {
    public var mesh: ScenePath
    public var placed: PlacedModel
    public var profiles: SlicingProfileSelection
    public var plateSettings: ModelSettings
    public var profile: [Double]

    public init(mesh: ScenePath, placed: PlacedModel, profiles: SlicingProfileSelection, plateSettings: ModelSettings, profile: [Double]) {
        self.mesh = mesh
        self.placed = placed
        self.profiles = profiles
        self.plateSettings = plateSettings
        self.profile = profile
    }
}

/// OrcaSlicer's variable layer height (GLCanvas3D::LayersEditing): while it is
/// on, the engine keeps the selected object and the profile being edited. A
/// press on the bar changes the profile there; the object takes it once the
/// finger lets go (accept_changes()), and at once from Adaptive, Smooth and
/// Reset, each with the desktop app's snapshot ([commit]).
public final class EditLayerHeightsUseCase: Sendable {
    private let editor: LayerHeightEditor
    private let repository: PlateRepository

    public init(editor: LayerHeightEditor, repository: PlateRepository) {
        self.editor = editor
        self.repository = repository
    }

    /// What the engine's session is open on, with the profile the object has from it; null while none is.
    private let opened = Mutex<LayerEditingTarget?>(nil)

    /// The toolbar's "Variable layer height" (Plater::priv::on_action_layersediting()):
    /// the bar opens on the selected object, or closes. It opens only where
    /// layers_height_allowed() lets it.
    public func enable(_ on: Bool) {
        repository.update { state in
            if state.layerEditing == on { return }
            if on && state.layerEditingObject() == nil { return }
            state.layerEditing = on
        }
    }

    /// ObjectList::enable_layers_editing(): a tap on the variable layer height
    /// mark of an object's row selects the object, as the row does, and opens
    /// the bar on it.
    public func enableFor(_ mesh: ScenePath) {
        repository.update { state in
            guard let target = state.objects.withMesh(mesh) else { return }
            var selected = state
            selected.selectedInstances = [target].allCopies()
            selected.selectedPart = nil
            selected.selectedRange = nil
            if selected.layerEditingObject() == nil { return }
            selected.layerEditing = true
            state = selected
        }
    }

    /// What the bar edits in [state]: the selected object while the bar is on and the plate can change; null otherwise.
    public func targetOf(_ state: PlateState) -> LayerEditingTarget? {
        if !state.layerEditing || state.busy { return nil }
        guard let profiles = state.profiles else { return nil }
        guard let target = state.layerEditingObject() else { return nil }
        var placed = target.placed()
        placed.layerHeightProfile = []
        return LayerEditingTarget(mesh: target.mesh, placed: placed, profiles: profiles, plateSettings: state.plateSettings, profile: target.layerHeightProfile)
    }

    /// LayersEditing::select_object() and set_config(): the engine opens on
    /// [target] unless it is open on it already, as the desktop bar starts
    /// anew on another object, another height or other presets, or [again]
    /// for a caller that has not seen it open. Null when nothing changed.
    public func open(_ target: LayerEditingTarget, again: Bool = false) async -> LayerEditingOutcome? {
        if opened.withLock({ $0 }) == target && !again { return nil }
        opened.withLock { $0 = nil }
        let state = repository.state.value
        let index = state.objects.firstIndex { $0.mesh == target.mesh } ?? -1
        if index < 0 { return .failure(LayerEditingOutcome.Failure(message: "The object is not on the plate")) }
        let outcome = await editor.begin(plate: state.objects.map { $0.placed() }, index: index, profiles: target.profiles, plateSettings: target.plateSettings)
        if case .success = outcome { opened.withLock { $0 = target } }
        return outcome
    }

    /// adjust_layer_height_profile(): a press of [action] on the bar at [z].
    public func edit(_ action: LayerHeightEdit, _ z: Double, _ strength: Double, _ bandWidth: Double) async -> LayerEditingOutcome {
        await editor.edit(action: action, z: z, strength: strength, bandWidth: bandWidth)
    }

    /// LayersEditing::accept_changes(): the finger let go; the object takes the profile from [commit].
    public func accept() async -> LayerEditingOutcome {
        await editor.accept()
    }

    /// LayersEditing::adaptive_layer_height_profile() at [quality].
    public func adaptive(_ quality: Double) async -> LayerEditingOutcome {
        await editor.adaptive(quality: quality)
    }

    /// LayersEditing::smooth_layer_height_profile()
    public func smooth(_ radius: Int, _ keepMin: Bool) async -> LayerEditingOutcome {
        await editor.smooth(radius: radius, keepMin: keepMin)
    }

    /// LayersEditing::reset_layer_height_profile(): the object has no profile of its own any more ([commit] an empty one).
    public func reset() async -> LayerEditingOutcome {
        await editor.reset()
    }

    /// The bar closes, and the engine lets the object go.
    public func end() async {
        if opened.withLock({ $0 }) == nil { return }
        opened.withLock { $0 = nil }
        await editor.end()
    }

    /// Plater::take_snapshot() of "Variable layer height - Manual edit",
    /// "- Adaptive", "- Smooth all" or "- Reset", and the object with
    /// [profile]; a profile the object already has changes nothing. The
    /// session knows the profile first, so the bar does not open anew for it.
    public func commit(_ mesh: ScenePath, _ profile: [Double]) {
        opened.withLock { opened in
            if var target = opened, target.mesh == mesh {
                target.profile = profile
                opened = target
            } else {
                opened = nil
            }
        }
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard let target, target.layerHeightProfile != profile else { return }
            var recorded = state.recorded()
            recorded.objects = state.objects.replaced(target.withLayerHeightProfile(profile))
            recorded.result = nil
            state = recorded
        }
    }
}

extension PlateState {
    /// Plater::priv::layers_height_allowed(): the selection is one object, whose
    /// copies stand above the bed somewhere (ModelObject::max_z() over
    /// SINKING_Z_THRESHOLD); null while the bar cannot edit any.
    public func layerEditingObject() -> PlateObject? {
        let meshes = LinkedHashSet(selectedInstances.map { $0.mesh })
        guard meshes.count == 1, let mesh = meshes.first else { return nil }
        guard let target = objects.withMesh(mesh) else { return nil }
        guard let top = target.instances.map({ $0.inspection.boxCenter.z + $0.inspection.dimensions.heightMillimeters / 2 }).max() else { return nil }
        return top > sinkingZThreshold ? target : nil
    }
}

/// SINKING_Z_THRESHOLD of Model.hpp
private let sinkingZThreshold = -0.001
