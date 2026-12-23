// Port of :domain PlateUseCases.kt of the Android version, from
// AddObjectPartUseCase to PlateObject.withoutPart(): the parts an object gains
// and loses.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// ObjectList::load_generic_subobject(): one of OrcaSlicer's shapes joins the
/// object as a part, a negative volume, a modifier, or a support blocker or
/// enforcer. The engine places it beside the object and writes its mesh for the
/// 3D view; every copy of the object gets it, and G-code sliced before no
/// longer applies. Nothing is added while the plate is busy. Its size is the
/// one PrimitiveSizeDialog asks for, in primitive_size_fields() order; empty
/// for the default size.
public final class AddObjectPartUseCase: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// do_not_show_modifer_tips: the "Add Modifier" tip was turned off.
    private let modifierTipsOff: @Sendable () -> Bool
    /// The object measured anew with its new part, where it stands (the
    /// desktop app's sidebar measures the object as it shows it), and judged
    /// against the build volume again.
    private let placePlateObjects: PlacePlateObjectsUseCase?

    public init(
        inspector: any PlateInspector,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope,
        modifierTipsOff: @escaping @Sendable () -> Bool = { true },
        placePlateObjects: PlacePlateObjectsUseCase? = nil
    ) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
        self.modifierTipsOff = modifierTipsOff
        self.placePlateObjects = placePlateObjects
    }

    public func callAsFunction(_ mesh: ScenePath, _ shape: String, _ type: VolumeType, _ name: String = "", _ size: [Double] = []) {
        var request: (PlateObject, SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let target = state.objects.withMesh(mesh)
            let profiles = state.profiles
            guard let target, let profiles, !state.busy else { return }
            request = (target, profiles)
        }
        guard let request else { return }
        let (target, profiles) = request
        applicationScope.launch { [self] in
            let partMesh = sceneFiles.newObjectMesh()
            let outcome = await inspector.addPart(
                plateObject: target.placed(), shape: shape, type: type, profiles: profiles, mesh: partMesh, size: size
            )
            // Kotlin's catch of CancellationException: the mesh goes, and nothing joins the plate.
            if Task.isCancelled {
                sceneFiles.deleteObjectMesh(mesh: partMesh)
                return
            }
            repository.update { state in
                guard let current = state.objects.withMesh(mesh) else { return }
                switch outcome {
                case .success(let success):
                    let part = ObjectPart(
                        shape: shape,
                        type: type,
                        mesh: partMesh,
                        placement: success.inspection.placement,
                        settings: newVolumeSettings(current, type),
                        name: name,
                        shapeSize: size
                    )
                    // reorder_volumes_and_get_selection(): ModelObject::sort_volumes(true)
                    // orders the volumes by type (parts, negative volumes,
                    // modifiers, blockers, enforcers, then the strong and the
                    // weak Precise Seam modifiers), keeping the order of each,
                    // and the list selects the new volume.
                    let sorted = (current.parts + [part]).stableSorted(by: { $0.type.sortRank })
                    let instance = state.selectedInstances.first(where: { $0.mesh == mesh })?.instance ?? 0
                    state = state.recorded()
                    state.objects = state.objects.replaced(current.withParts(sorted))
                    state.selectedInstances = [PlateInstanceId(mesh: mesh, instance: instance)]
                    state.selectedPart = ObjectPartId(mesh: mesh, index: (sorted.firstIndex(of: part) ?? -1) + 1)
                    state.selectedPartGroup = []
                    state.selectedRange = nil
                    state.result = nil
                    // TipsDialog "Add Modifier", until "Don't show again" turns it off.
                    if !modifierTipsOff() { state.plateNotices.append(addModifierTip) }
                case .failure(let failure):
                    state.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                }
            }
            let succeeded = if case .success = outcome { true } else { false }
            if !succeeded || repository.state.value.objects.withMesh(mesh) == nil {
                sceneFiles.deleteObjectMesh(mesh: partMesh)
            } else {
                placePlateObjects?.callAsFunction(.updatePrintVolume)
            }
        }
    }
}

/// ObjectList::load_generic_subobject()'s TipsDialog.
internal let addModifierTip = SettingsDialog(
    id: AppConfigKeys.doNotShowModifierTips,
    icon: .info,
    title: [OrcaText(msgid: "Add Modifier")],
    text: [OrcaText(msgid: "Switch to per-object setting mode to edit modifier settings.")],
    question: false,
    yes: OrcaText(msgid: "OK"),
    no: nil,
    checkbox: OrcaText(msgid: "Don't show again")
)

/// load_generic_subobject() and load_modifier(): a new part prints with the
/// object's filament ("extruder" of the object), any other volume with none of
/// its own (0, which the app keeps as no value).
internal func newVolumeSettings(_ target: PlateObject, _ type: VolumeType) -> ModelSettings {
    ModelSettings(
        LinkedHashMap(
            [target.settings.values[extruderSetting].flatMap { type == .part ? $0 : nil }.map { (extruderSetting, $0) }].compactMap { $0 }
        )
    )
}

internal let extruderSetting = "extruder"

/// ObjectList::del_subobject_item(): the part leaves the object ("Delete part"),
/// and G-code sliced with it no longer applies; its mesh stays while Undo can
/// bring the part back. Once the object is its own mesh alone, the settings of
/// that mesh become the object's (ObjectList::del_subobject_from_object).
public final class RemoveObjectPartUseCase: Sendable {
    private let repository: any PlateRepository
    /// Plater::changed_object() of the object a part left.
    private let placePlateObject: PlacePlateObjectUseCase?

    public init(repository: any PlateRepository, placePlateObject: PlacePlateObjectUseCase? = nil) {
        self.repository = repository
        self.placePlateObject = placePlateObject
    }

    /// Selection::erase() of several volumes of one object
    /// (ObjectList::delete_from_model_and_list()): from the last on, each part
    /// leaves the object as del_subobject_from_object() lets it, as one step of
    /// Undo (Plater::remove_selected()); a solid part or a negative volume of a
    /// part of a cut stops the rest with its question. Returns whether the
    /// object's own mesh is still to go, which the engine takes out
    /// (EditPlateObjectUseCase.deleteOwnVolume()), and whether the step of
    /// Undo was taken already, which that deletion joins.
    public func all(_ ids: [ObjectPartId]) -> RemovedParts {
        var ownVolume = false
        var recorded = false
        var settled: ScenePath?
        repository.update { state in
            ownVolume = false
            recorded = false
            settled = nil
            guard let mesh = ids.first?.mesh else { return }
            let target = state.objects.withMesh(mesh)
            guard let target, !state.busy, !ids.contains(where: { $0.mesh != mesh }) else { return }
            var updated = target
            var question: PendingPlateQuestion?
            for index in Set(ids.map { $0.index }.filter { $0 > 0 }).sorted(by: >) {
                guard let part = updated.parts.getOrNull(index - 1) else { continue }
                question = updated.cutVolumeQuestion(part.type)
                if question != nil { break }
                updated = updated.withoutPart(index)
            }
            ownVolume = question == nil && ids.contains(where: { $0.index == 0 })
            if let question { state.plateQuestion = question }
            if updated == target { return }
            recorded = true
            settled = mesh
            state = state.recorded()
            state.selectedPart = nil
            state.selectedPartGroup = []
            state.objects = state.objects.replaced(updated)
            state.result = nil
        }
        if let settled { changed(settled) }
        return RemovedParts(ownVolume: ownVolume, recorded: recorded)
    }

    /// What RemoveObjectPartUseCase.all() leaves to the engine: the object's own mesh, and whether Undo has the step.
    public struct RemovedParts: Hashable, Sendable {
        public var ownVolume: Bool
        public var recorded: Bool

        public init(ownVolume: Bool, recorded: Bool) {
            self.ownVolume = ownVolume
            self.recorded = recorded
        }
    }

    public func callAsFunction(_ id: ObjectPartId) {
        var removed = false
        repository.update { state in
            removed = false
            let target = state.objects.withMesh(id.mesh)
            // The object's own mesh goes through the engine (EditPlateObjectUseCase.deleteOwnVolume()).
            let part = target?.parts.getOrNull(id.index - 1)
            guard let target, let part, !state.busy else { return }
            // A solid part or a negative volume of a part of a cut stays; the user is asked to invalidate the cut first.
            if let question = target.cutVolumeQuestion(part.type) {
                state.plateQuestion = question
                return
            }
            let updated = target.withoutPart(id.index)
            removed = true
            state = state.recorded()
            // The volumes after it move up, and none is listed once the object is its own mesh alone.
            state.selectedPart = state.selectedPart.flatMap { selected in
                selected.mesh == id.mesh && (selected.index >= id.index || updated.parts.isEmpty) ? nil : selected
            }
            state.selectedPartGroup = []
            state.objects = state.objects.replaced(updated)
            state.result = nil
        }
        if removed { changed(id.mesh) }
    }

    /// Plater::changed_object() of the object with the [mesh] file in the same
    /// step of Undo: every copy rests on the plate again unless it is sunk, and
    /// the engine measures it anew.
    private func changed(_ mesh: ScenePath) {
        guard let target = repository.state.value.objects.withMesh(mesh) else { return }
        for (index, copy) in target.instances.enumerated() {
            placePlateObject?.callAsFunction(PlateInstanceId(mesh: mesh, instance: index), copy.inspection.placement, .objectChanged, record: false)
        }
    }
}

extension PlateObject {
    /// The part at [index] (ObjectPartId.index) gone from the object; once the
    /// object is its own mesh alone, the settings of that mesh become the object's
    /// (ObjectList::del_subobject_from_object).
    internal func withoutPart(_ index: Int) -> PlateObject {
        let kept = parts.enumerated().filter { $0.offset != index - 1 }.map { $0.element }
        if kept.isEmpty {
            var volume = self.volume
            volume.settings = ModelSettings()
            return withParts(kept)
                .withSettings(ModelSettings(settings.values.merging(self.volume.settings.values)))
                .withVolume(volume)
        } else {
            return withParts(kept)
        }
    }
}
