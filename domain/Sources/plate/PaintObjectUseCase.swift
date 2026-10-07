import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// OrcaSlicer's painting gizmos (GLGizmoPainterBase: colour, supports, seam and
/// fuzzy skin) for a touch screen: the tool of a kind opens on the object the
/// user picked, every drag of a finger paints a stroke, and closing it keeps
/// the painted facets with the object, so the plate is sliced with them. The
/// engine holds the painted mesh while the tool is open, as the desktop gizmo
/// holds its selectors. The plate before the tool opened is kept (UndoRedo's
/// EnteringGizmo), and the painting is one step of Undo once the tool leaves
/// the object painted otherwise.
///
/// The object shows the paint of the open tool, as the gizmo renders its
/// selectors in place of the volume; colour painting stays shown once its tool
/// closes, and the paint of the other kinds goes with their tool.
public final class PaintObjectUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    /// Where the painted triangles are written while the tool is open.
    private let meshPrefix = Mutex<ScenePath?>(nil)
    private let painting = Mutex<ScenePath?>(nil)
    private let kind = Mutex(PaintKind.color)

    /// What the object showed before a tool of another kind than colour opened.
    private let shownBefore = Mutex<[PaintedMesh]>([])

    /// Opens the tool of [kind] on the object [mesh] names, every model part of it, on the copy of [placement].
    public func begin(_ mesh: ScenePath, _ kind: PaintKind = .color, placement: PaintPlacement = PaintPlacement()) async -> PaintingOutcome {
        let state = repository.state.value
        let target = state.objects.first { $0.mesh == mesh }
        let profiles = state.profiles
        guard let target, let profiles, !state.busy else {
            return .failure(PaintingOutcome.Failure(message: "The plate is not ready to be painted"))
        }
        let prefix = sceneFiles.newPaintedMeshes()
        let outcome = await inspector.beginPainting(plateObject: target.placed(), kind: kind, profiles: profiles, meshPrefix: prefix, placement: placement)
        if case .success(let success) = outcome {
            meshPrefix.withLock { $0 = prefix }
            painting.withLock { $0 = mesh }
            self.kind.withLock { $0 = kind }
            shownBefore.withLock { $0 = target.paintedMeshes }
            repository.update { $0.history.beforeTool = $0.snapshot() }
            show(mesh, success)
        }
        return outcome
    }

    /// One touch of a finger on the model; the painted triangles come back at once.
    public func stroke(_ stroke: PaintStroke) async -> PaintingOutcome {
        guard let prefix = meshPrefix.withLock({ $0 }) else { return .failure(PaintingOutcome.Failure(message: "The painting tool is not open")) }
        let outcome = await inspector.paint(stroke: stroke, meshPrefix: prefix)
        let mesh = painting.withLock { $0 }
        if case .success(let success) = outcome, let mesh {
            show(mesh, success)
        }
        return outcome
    }

    /// GLGizmoFuzzySkin's warning: fuzzy skin is disabled for the object [mesh]
    /// names, by its own settings or else by the process preset, so the fuzzy
    /// skin painted on it does not take effect.
    public func fuzzySkinDisabled(_ mesh: ScenePath) async -> Bool {
        let state = repository.state.value
        guard let target = state.objects.first(where: { $0.mesh == mesh }) else { return false }
        guard let profiles = state.profiles else { return false }
        return await inspector.fuzzySkinDisabled(plateObject: target.placed(), profiles: profiles)
    }

    /// The tool's own Undo and Redo of a stroke (the gizmo's undo/redo stack).
    public func undo() async -> PaintingOutcome {
        await step { prefix in await inspector.undoPainting(meshPrefix: prefix) }
    }

    public func redo() async -> PaintingOutcome {
        await step { prefix in await inspector.redoPainting(meshPrefix: prefix) }
    }

    /// "Erase all": the tool's kind of paint comes off the object, which the tool's Undo brings back.
    public func clear() async -> PaintingOutcome {
        await step { prefix in await inspector.clearPainting(meshPrefix: prefix) }
    }

    /// GLGizmoMmuSegmentation::remap_filament_assignments(): the facets painted
    /// with filament i + 1 take filament [remap] [i] + 1 on every model part,
    /// which the tool's Undo brings back, and the filament of each model part
    /// follows its own (ModelVolume::extruder_id()): its own setting where it
    /// has one, else the object's, the volumes in turn, each reading the
    /// object's as the ones before left it.
    public func remap(_ remap: [Int]) async -> PaintingOutcome {
        if remap.enumerated().allSatisfy({ source, target in source == target }) {
            return .failure(PaintingOutcome.Failure(message: "Nothing to remap"))
        }
        let outcome = await step { prefix in await inspector.remapPainting(remap: remap, meshPrefix: prefix) }
        guard let mesh = painting.withLock({ $0 }) else { return outcome }
        guard case .success = outcome else { return outcome }
        repository.update { state in
            guard let target = state.objects.first(where: { $0.mesh == mesh }) else { return }
            var objectSettings = target.settings
            // The filament a model part follows, and where it is set.
            func remapped(_ own: ModelSettings) -> (first: ModelSettings, second: Bool) {
                let extruder = own.extruderNumber > 0 ? own.extruderNumber : objectSettings.extruderNumber
                let current = extruder > 0 ? extruder - 1 : 0
                guard let destination = remap.getOrNull(current), destination != current else { return (own, false) }
                if own.extruderNumber != 0 { return (own.withExtruder(destination + 1), true) }
                objectSettings = objectSettings.withExtruder(destination + 1)
                return (own, false)
            }
            var volume = target.volume
            volume.settings = remapped(target.volume.settings).first
            let parts = target.parts.map { part in
                guard part.type == .part else { return part }
                var remappedPart = part
                remappedPart.settings = remapped(part.settings).first
                return remappedPart
            }
            let edited = target.withSettings(objectSettings).withVolume(volume).withParts(parts)
            if edited != target { state.objects = state.objects.map { $0.mesh == mesh ? edited : $0 } }
        }
        return outcome
    }

    /// The gap fill tool with its gap area, in square millimetres: the object
    /// shows its paint as the gap fill would leave it; null leaves the tool.
    public func setGapFill(_ gapArea: Double?) async -> PaintingOutcome {
        await step { prefix in await inspector.setGapFill(gapArea: gapArea, meshPrefix: prefix) }
    }

    /// "Perform" of the gap fill, which the tool's Undo brings back.
    public func fillGaps() async -> PaintingOutcome {
        await step { prefix in await inspector.fillGaps(meshPrefix: prefix) }
    }

    private func step(_ action: (ScenePath) async -> PaintingOutcome) async -> PaintingOutcome {
        guard let prefix = meshPrefix.withLock({ $0 }) else { return .failure(PaintingOutcome.Failure(message: "The painting tool is not open")) }
        let outcome = await action(prefix)
        let mesh = painting.withLock { $0 }
        if case .success(let success) = outcome, let mesh {
            show(mesh, success)
        }
        return outcome
    }

    /// Closes the tool: the painted facets are kept with the object, which the
    /// slicer then prints with, and G-code sliced before no longer applies.
    public func end() async -> PaintingOutcome {
        guard let mesh = painting.withLock({ $0 }) else { return .failure(PaintingOutcome.Failure(message: "The painting tool is not open")) }
        let outcome = await inspector.endPainting()
        meshPrefix.withLock { $0 = nil }
        painting.withLock { $0 = nil }
        // Colour painting stays shown; the paint of another kind goes with its tool.
        let shown = kind.withLock { $0 } == .color ? nil : shownBefore.withLock { $0 }
        shownBefore.withLock { $0 = [] }
        repository.update { state in
            let before = state.history.beforeTool
            let target = state.objects.first { $0.mesh == mesh }
            let objects = state.objects.map { plateObject in
                if plateObject.mesh == mesh, let shown { return plateObject.withPainted(plateObject.painted, shown) }
                return plateObject
            }
            var closed = state
            closed.history.beforeTool = nil
            closed.objects = objects
            // LeavingGizmoNoAction: nothing painted, and no filament remapped, nothing to undo.
            guard case .success(let success) = outcome, let target else {
                state = closed
                return
            }
            let partFacets = success.surface.partFacets
            let parts = target.parts.enumerated().map { index, part in
                guard let facets = partFacets.getOrNull(index) else { return part }
                var painted = part
                painted.painted = facets
                return painted
            }
            let unpainted = success.surface.facets == target.painted && parts == target.parts
            let remapped = before?.objects.first(where: { $0.mesh == mesh }).map { opened in
                opened.settings != target.settings || opened.volume.settings != target.volume.settings ||
                    opened.parts.map { $0.settings } != target.parts.map { $0.settings }
            } ?? false
            if unpainted && !remapped {
                state = closed
                return
            }
            let painted = target.withPainted(success.surface.facets, shown ?? target.paintedMeshes).withParts(parts)
            // reduce_noisy_snapshots(): the session stays one GizmoAction snapshot, from before its first stroke.
            var ended = if let before { closed.recorded(before, gizmoAction: true) } else { closed }
            ended.objects = state.objects.map { $0.mesh == mesh ? painted : $0 }
            ended.result = nil
            state = ended
        }
        return outcome
    }

    /// The painted triangles of the object, which the 3D view draws in the colours of their kind and state.
    private func show(_ mesh: ScenePath, _ outcome: PaintingOutcome.Success) {
        let kind = kind.withLock { $0 }
        let meshes = outcome.surface.meshes.enumerated().map { index, path in
            PaintedMesh(state: outcome.surface.states[index], mesh: path, kind: kind, volume: outcome.surface.volumes.getOrNull(index) ?? 0)
        }
        repository.update { state in
            guard let target = state.objects.first(where: { $0.mesh == mesh }) else { return }
            if target.paintedMeshes == meshes { return }
            let painted = target.withPainted(target.painted, meshes)
            state.objects = state.objects.map { $0.mesh == mesh ? painted : $0 }
        }
    }
}

extension PlateState {
    /// GLGizmoFdmSupports::get_selection_support_threshold_angle(): the support
    /// threshold angle of [target] while its supports are on and automatic
    /// (is_auto(): normal(auto) or tree(auto)), each setting the object's own over
    /// the process preset's; 0 without automatic supports.
    public func supportThresholdAngle(_ target: PlateObject) -> Int {
        func value(_ key: String) -> String? { target.settings.values[key] ?? presetValue(.print, key) }
        let enableSupport = value("enable_support") == "1"
        let autoSupport = value("support_type").map { $0 == "normal(auto)" || $0 == "tree(auto)" } ?? false
        // toIntOrNull(): a 32-bit Int.
        let angle = value("support_threshold_angle").flatMap { Int32($0) }.map { Int($0) } ?? 0
        return enableSupport && autoSupport ? angle : 0
    }
}

extension ModelSettings {
    /// The volume's or object's "extruder" setting; 0 takes it off.
    func withExtruder(_ extruder: Int) -> ModelSettings {
        var values = self.values
        if extruder <= 0 { values.removeValue(forKey: "extruder") } else { values["extruder"] = String(extruder) }
        return ModelSettings(values)
    }
}
