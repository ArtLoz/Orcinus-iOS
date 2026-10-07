// Port of :domain plate/Clipboard.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// Plater::copy_selection_to_clipboard() and cut_selection_to_clipboard():
/// Selection::copy_to_clipboard() keeps copies of objects, or volumes of one
/// copy of an object, as objects of their own whose meshes outlive what they
/// were copied from, in place of what the clipboard held; Cut then erases what
/// it copied (Selection::erase).
public final class CopyToClipboardUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let removeObjectPart: RemoveObjectPartUseCase
    private let editPlateObject: EditPlateObjectUseCase
    private let applicationScope: AppScope

    public init(
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        repository: PlateRepository,
        removeObjectPart: RemoveObjectPartUseCase,
        editPlateObject: EditPlateObjectUseCase,
        applicationScope: AppScope
    ) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.removeObjectPart = removeObjectPart
        self.editPlateObject = editPlateObject
        self.applicationScope = applicationScope
    }

    /// Copy, or Cut when [cut], of the [copies] of objects (Selection::Instance mode).
    public func objects(_ copies: LinkedHashSet<PlateInstanceId>, cut: Bool = false) {
        // Selection::copy_to_clipboard() makes new objects, which are no part of a cut.
        guard let copy = begin({ state in state.objects.copiesOf(copies).map { $0.withCutId(nil) } }) else { return }
        applicationScope.launch { [self] in
            let kept = await keep(copy) { added in .objects(PlateClipboard.Objects(objects: added)) }
            if kept && cut { erase(copies) }
        }
    }

    /// Copy, or Cut when [cut], of the [volumes] (ObjectPartId.index) of the
    /// object over its copy [id] (Selection::Volume mode). Cut erases them as
    /// the object list deletes volumes (ObjectList::del_subobject_from_object()):
    /// the parts, then the object's own mesh, which the engine takes out of it.
    public func volumes(_ id: PlateInstanceId, _ volumes: Set<Int>, cut: Bool = false) {
        let copy = begin { state -> [PlateObject] in
            let target = state.objects.withMesh(id.mesh)
            let instance = target?.instances.getOrNull(id.instance)
            guard let target, let instance, !volumes.isEmpty, !volumes.contains(where: { !(0...target.parts.count).contains($0) }) else { return [] }
            return [target.withInstances([instance]).withCutId(nil)]
        }
        guard let copy else { return }
        applicationScope.launch { [self] in
            let kept = await keep(copy) { added in
                precondition(added.count == 1, "List has more than one element.")
                return .volumes(PlateClipboard.Volumes(source: added[0], volumes: volumes.sorted()))
            }
            if !kept || !cut { return }
            volumes.filter { $0 > 0 }.sorted(by: >).forEach { removeObjectPart(ObjectPartId(mesh: id.mesh, index: $0)) }
            if volumes.contains(0) { editPlateObject.deleteOwnVolume(id.mesh) }
        }
    }

    /// The plate starts copying [sources] of it, unless it is busy or they are none.
    private func begin(_ sources: (PlateState) -> [PlateObject]) -> CopyRequest? {
        var request: CopyRequest?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let taken = state.busy || profiles == nil || state.objects.contains(where: \.placing) ? [] : sources(state)
            guard let profiles, !taken.isEmpty else { return }
            request = CopyRequest(plate: state.objects, sources: taken, profiles: profiles)
            // ObjectList::copy_to_clipboard() of no settings or ranges resets its clipboard.
            state.editing = true
            state.problem = nil
            state.listClipboard = nil
            state.settingsClipboard = nil
        }
        return request
    }

    /// The copies written anew become the clipboard; its former meshes go once
    /// nothing refers to them (ObjectMeshRetention). Returns whether they did.
    private func keep(_ request: CopyRequest, _ clipboard: ([PlateObject]) -> PlateClipboard) async -> Bool {
        let added = await copyObjects(inspector, sceneFiles, repository, request, 1, .keep) { state, added in
            var kept = state
            kept.clipboard = clipboard(added)
            return kept
        }
        return !added.isEmpty
    }

    /// Selection::erase() of the copies, as one action ("Cut Selected Objects"):
    /// an object whose every copy goes leaves the plate.
    /// The warning about parts of a cut answered: Delete erases the copies, Cancel keeps them.
    public func answer(_ yes: Bool) {
        guard case .eraseCutObjects(let request) = repository.state.value.plateQuestion?.request else { return }
        repository.update { $0.plateQuestion = nil }
        if yes { erase(request.copies, confirmed: true) }
    }

    private func erase(_ copies: LinkedHashSet<PlateInstanceId>, confirmed: Bool = false) {
        repository.update { state in
            if state.busy { return }
            let taken = LinkedHashMap(grouping: copies, by: \.mesh).mapValues { ids in Set(ids.map(\.instance)) }
            // Plater::priv::delete_object_from_model() for every object whose last
            // copies go: a part of a cut warns first, and the rest of its cut loses it.
            let gone = state.objects.filter { plateObject in taken[plateObject.mesh]?.count == plateObject.instances.count }
            let cuts = gone.compactMap(\.cutId)
            if !cuts.isEmpty && !confirmed {
                state.plateQuestion = deleteCutObjectQuestion(.eraseCutObjects(PlateRequest.EraseCutObjects(copies: copies)))
                return
            }
            let uncut = cuts.reduce(state.objects) { objects, cutId in objects.withoutCut(cutId) }
            let objects = uncut.compactMap { plateObject -> PlateObject? in
                guard let gone = taken[plateObject.mesh] else { return plateObject }
                let kept = plateObject.instances.enumerated().filter { !gone.contains($0.offset) }.map(\.element)
                return kept.isEmpty ? nil : plateObject.withInstances(kept)
            }
            if objects == state.objects { return }
            state = state.recorded()
            state.objects = objects
            state.selectedInstances = []
            state.selectedPart = nil
            state.selectedRange = nil
            state.result = nil
        }
    }
}

/// Plater::paste_from_clipboard(): height ranges the object list copied join
/// the object of the [target] copy, or of the selected one
/// (ObjectList::paste_layers_into_list); otherwise objects the clipboard holds
/// join the plate, each in the empty cell nearest to where it was copied from,
/// and are selected (Selection::paste_objects_from_clipboard), and volumes it
/// holds join the object of the [target] copy (paste_volumes_from_clipboard),
/// which then needs one.
public final class PasteFromClipboardUseCase: Sendable {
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

    public func callAsFunction(_ target: PlateInstanceId? = nil) {
        let state = repository.state.value
        if let list = state.listClipboard, list.holdsRanges {
            pasteRanges(list.ranges, target?.mesh ?? state.selectedInstances.first?.mesh)
            return
        }
        switch state.clipboard {
        case .objects(let clipboard): pasteObjects(clipboard)
        case .volumes(let clipboard): if let target { pasteVolumes(clipboard, target) }
        case nil: break
        }
    }

    /// ObjectList::paste_layers_into_list(): the copied ranges join the ranges
    /// of the object with the [mesh] file, which keeps a range of the same
    /// heights as it is; the object is selected with its "Layers" row. One
    /// step of Undo ("Paste From Clipboard").
    private func pasteRanges(_ ranges: [LayerRange], _ mesh: ScenePath?) {
        repository.update { state in
            guard let target = mesh.flatMap({ state.objects.withMesh($0) }), !state.busy else { return }
            let added = ranges.filter { range in !target.layerRanges.contains { $0.bottom == range.bottom && $0.top == range.top } }
            let pasted = target.withLayerRanges((target.layerRanges + added).stableSorted(by: rangeOrder))
            let result = added.isEmpty ? state.result : nil
            state = state.recorded()
            state.objects = state.objects.replaced(pasted)
            state.selectedInstances = [PlateInstanceId(mesh: target.mesh)]
            state.selectedPart = nil
            state.selectedRange = nil
            state.result = result
        }
    }

    private func pasteObjects(_ clipboard: PlateClipboard.Objects) {
        // Plater::paste_from_clipboard() takes "Paste From Clipboard" first.
        var request: CopyRequest?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            guard !state.busy, let profiles, !state.objects.contains(where: \.placing) else { return }
            request = CopyRequest(plate: state.objects, sources: clipboard.objects, profiles: profiles)
            state.editing = true
            state.problem = nil
        }
        guard let copy = request else { return }
        applicationScope.launch { [self] in
            _ = await copyObjects(inspector, sceneFiles, repository, copy, 1, .paste) { state, added in
                // ObjectList::paste_objects_into_list() selects them.
                var pasted = state.recorded()
                pasted.objects = state.objects + added
                pasted.selectedInstances = added.allCopies()
                pasted.selectedPart = nil
                pasted.selectedRange = nil
                pasted.result = nil
                return pasted.joiningPlates(added)
            }
        }
    }

    private func pasteVolumes(_ clipboard: PlateClipboard.Volumes, _ target: PlateInstanceId) {
        var request: ([PlateObject], SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let into = state.objects.withMesh(target.mesh)
            guard !state.busy, let profiles, let into, !into.placing, into.instances.indices.contains(target.instance) else { return }
            request = (state.objects, profiles)
            state.editing = true
            state.problem = nil
        }
        guard let (plate, profiles) = request else { return }
        applicationScope.launch { [self] in
            let index = plate.firstIndex { $0.mesh == target.mesh } ?? -1
            let into = plate[index]
            let prefix = sceneFiles.newImportPrefix()
            let outcome = await inspector.pasteVolumes(
                plate: plate.map { $0.placed() },
                index: index,
                instance: target.instance,
                source: clipboard.source.placed(),
                volumes: clipboard.volumes,
                sameInputFile: clipboard.source.inputFile() == into.inputFile(),
                profiles: profiles,
                prefix: prefix
            )
            if Task.isCancelled {
                sceneFiles.deleteImport(prefix: prefix)
                repository.update { $0.editing = false }
                return
            }
            let pasted: PlateObject? =
                if case .success(let success) = outcome, success.objects.count == 1 { success.objects[0].toPlateObjectOf(into) } else { nil }
            if pasted == nil { sceneFiles.deleteImport(prefix: prefix) }
            repository.update { state in
                var done = state
                done.editing = false
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if let pasted, case .success(let success) = outcome, state.objects.withMesh(into.mesh) != nil {
                    let selected = success.selectedVolume
                    state = done.recorded()
                    state.objects = done.objects.map { $0.mesh == into.mesh ? pasted : $0 }
                    // ObjectList::paste_volumes_into_list() selects the pasted volumes.
                    state.selectedInstances = [PlateInstanceId(mesh: pasted.mesh, instance: target.instance)]
                    state.selectedPart = selected.map { ObjectPartId(mesh: pasted.mesh, index: $0) }
                    state.selectedRange = nil
                    state.result = nil
                } else {
                    state = done
                }
            }
        }
    }
}
