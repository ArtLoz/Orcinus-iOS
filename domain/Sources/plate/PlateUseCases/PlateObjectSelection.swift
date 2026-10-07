// Port of :domain PlateUseCases.kt of the Android version, from
// SetPlateObjectAutoDropUseCase to OBJECT_PROCESS_TIP: the object's switches,
// what the list selects, its filaments, the open tool and the settings' scope.

import CoreModel

/// ObjectList::toggle_auto_drop() for the object with the [mesh] file: with auto
/// drop off, manipulations leave the object where the user puts it, above the
/// plate included; turning it on again rests the object on the plate.
public final class SetPlateObjectAutoDropUseCase: Sendable {
    private let repository: any PlateRepository
    private let placePlateObject: PlacePlateObjectUseCase

    public init(repository: any PlateRepository, placePlateObject: PlacePlateObjectUseCase) {
        self.repository = repository
        self.placePlateObject = placePlateObject
    }

    public func callAsFunction(_ id: PlateInstanceId, _ autoDrop: Bool) {
        var changed: PlateInstance?
        repository.update { state in
            changed = nil
            let target = state.objects.withMesh(id.mesh)
            let copy = target?.instances.getOrNull(id.instance)
            guard let target, let copy, !state.busy, copy.autoDrop != autoDrop else { return }
            var updated = copy
            updated.autoDrop = autoDrop
            changed = updated
            state = state.recorded()
            state.objects = state.objects.replaced(target.withInstance(id.instance, updated))
        }
        guard let updated = changed else { return }
        if autoDrop { placePlateObject(id, updated.inspection.placement, .ensureOnBed, record: false) }
    }

    /// ObjectList::toggle_auto_drop() of the object's row: every copy takes it,
    /// and turned on, the object rests on the plate (ModelObject::ensure_on_bed(),
    /// which the app does copy by copy).
    public func wholeObject(_ mesh: ScenePath, _ autoDrop: Bool) {
        var changed: PlateObject?
        repository.update { state in
            changed = nil
            let target = state.objects.withMesh(mesh)
            guard let target, !state.busy, !target.instances.allSatisfy({ $0.autoDrop == autoDrop }) else { return }
            let updated = target.withInstances(
                target.instances.map { copy in
                    var copy = copy
                    copy.autoDrop = autoDrop
                    return copy
                }
            )
            changed = updated
            state = state.recorded()
            state.objects = state.objects.replaced(updated)
        }
        guard let updated = changed else { return }
        if autoDrop {
            for (index, copy) in updated.instances.enumerated() {
                placePlateObject(PlateInstanceId(mesh: mesh, instance: index), copy.inspection.placement, .ensureOnBed, record: false)
            }
        }
    }
}

/// ObjectList::toggle_printable_state() for one copy of an object: a copy that
/// is not printable stays on the plate and is left out of the print, so the
/// G-code sliced before it no longer applies.
public final class SetPlateObjectPrintableUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ id: PlateInstanceId, _ printable: Bool) {
        repository.update { state in
            let target = state.objects.withMesh(id.mesh)
            let copy = target?.instances.getOrNull(id.instance)
            guard let target, let copy, !state.busy, copy.printable != printable else { return }
            var updated = copy
            updated.printable = printable
            state = state.recorded()
            state.objects = state.objects.replaced(target.withInstance(id.instance, updated))
            state.result = nil
        }
    }

    /// The object's own row: every copy of it, as one step of Undo.
    public func all(_ mesh: ScenePath, _ printable: Bool) {
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard let target, !state.busy, !target.instances.allSatisfy({ $0.printable == printable }) else { return }
            state = state.recorded()
            state.objects = state.objects.replaced(
                target.withInstances(
                    target.instances.map { copy in
                        var copy = copy
                        copy.printable = printable
                        return copy
                    }
                )
            )
            state.result = nil
        }
    }
}

/// GLCanvas3D's Selection: the object the user picked on the plate, which the
/// object's settings follow, as the parameter panel follows the object list.
/// With no object picked the settings are the plate's, whose row OrcaSlicer's
/// object list shows above the objects.
public final class SelectPlateObjectUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    /// Picks the copy [id] alone, or nothing when it is null. With [add] the
    /// copy joins the selection or leaves it, as a Ctrl-click of the desktop
    /// app does.
    public func callAsFunction(_ id: PlateInstanceId?, add: Bool = false) {
        repository.update { state in
            let target = id.flatMap { id in (state.objects.withMesh(id.mesh)?.instances.count ?? 0) > id.instance ? id : nil }
            let selected: LinkedHashSet<PlateInstanceId> = switch target {
            case nil: []
            case let target? where !add: [target]
            case let target? where state.selectedInstances.contains(target): state.selectedInstances.subtracting([target])
            case let target?: state.selectedInstances.union([target])
            }
            if selected == state.selectedInstances && state.selectedPart == nil && state.selectedRange == nil && state.selectedConnectors == nil {
                return
            }
            // The desktop list has one selection: picking an object drops the
            // part, the height range and the connectors under it.
            state.selectedInstances = selected
            state.selectedPart = nil
            state.selectedRange = nil
            state.selectedConnectors = nil
        }
    }

    /// GLCanvas3D::_update_selection_from_hover() of a rectangle let go with
    /// Ctrl held: the copies [ids] join the selection, which keeps what it held.
    public func add(_ ids: LinkedHashSet<PlateInstanceId>) {
        repository.update { state in
            let added = ids.filter { id in (state.objects.withMesh(id.mesh)?.instances.count ?? 0) > id.instance }
            let selected = state.selectedInstances.union(added)
            if selected == state.selectedInstances && state.selectedPart == nil { return }
            state.selectedInstances = selected
            state.selectedPart = nil
            state.selectedRange = nil
            state.selectedConnectors = nil
        }
    }

    /// ObjectList::select_items() of the items of the objects with the [meshes]
    /// files, as a slicing error's "Jump to" selects them: those still on the
    /// plate alone, each by its first copy.
    public func objects(_ meshes: [ScenePath]) {
        repository.update { state in
            let selected = LinkedHashSet(
                meshes.filter { state.objects.withMesh($0)?.instances.isEmpty == false }.map { PlateInstanceId(mesh: $0, instance: 0) }
            )
            if selected.isEmpty { return }
            state.selectedInstances = selected
            state.selectedPart = nil
            state.selectedRange = nil
            state.selectedConnectors = nil
        }
    }

    /// ObjectList::fix_cut_selection() while the scale gizmo is open: the first
    /// copy of a part of a cut in the selection takes the same copy of every
    /// part of that cut (CutObjectBase::has_same_id()) in place of the rest.
    public func withCutParts() {
        repository.update { state in
            if state.selectedPart != nil { return }
            for id in state.selectedInstances {
                guard let cut = state.objects.withMesh(id.mesh)?.cutId else { continue }
                let parts = LinkedHashSet(
                    state.objects
                        .filter { $0.cutId?.hasSameId(cut) == true && id.instance < $0.instances.count }
                        .map { PlateInstanceId(mesh: $0.mesh, instance: id.instance) }
                )
                if parts != state.selectedInstances {
                    state.selectedInstances = parts
                    state.selectedRange = nil
                    state.selectedConnectors = nil
                }
                return
            }
        }
    }
}

/// ObjectList::set_extruder_for_selected_items(): which filament of the plate
/// prints an object, one of its parts or one of its height ranges. The desktop
/// app only lets a part of the model or a modifier take one, refuses a filament
/// the plate does not have, and gives an object that takes a filament the last
/// word: the parts under it lose theirs. G-code sliced before no longer applies.
public final class SetExtruderUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    /// The object itself, which its volumes of the model then follow, its own mesh included.
    public func callAsFunction(_ mesh: ScenePath, _ extruder: Int) {
        write(mesh, extruder) { target in objectWith(target, extruder) }
    }

    /// One volume of an object (an itVolume row): its own mesh or one of its parts.
    public func callAsFunction(_ id: ObjectPartId, _ extruder: Int) {
        write(id.mesh, extruder) { target in volumeWith(target, id.index, extruder) }
    }

    /// The selected items at once, as the assembly view's filament buttons give
    /// them one (Plater::fill_color()): the selected part, or every selected
    /// object, after one "Change Filaments" snapshot.
    public func selected(_ extruder: Int) {
        repository.update { state in
            let filaments = state.profiles?.allFilaments.count ?? 0
            let parts = state.selectedParts()
            let meshes = if !parts.isEmpty { [parts[0].mesh] } else { Array(LinkedHashSet(state.selectedInstances.map { $0.mesh })) }
            if state.busy || extruder > filaments || extruder < 0 || meshes.isEmpty { return }
            let edited = meshes.compactMap { mesh -> PlateObject? in
                guard let target = state.objects.withMesh(mesh) else { return nil }
                // Of several volumes, those that take no filament are left alone.
                if !parts.isEmpty {
                    return parts.reduce(target) { done, part in volumeWith(done, part.index, extruder) ?? done }
                }
                return objectWith(target, extruder)
            }
            state = state.recorded()
            if edited.isEmpty { return }
            state.objects = edited.reduce(state.objects) { objects, updated in objects.replaced(updated) }
            state.result = nil
        }
    }

    private func objectWith(_ target: PlateObject, _ extruder: Int) -> PlateObject {
        // "default" on an object is filament 1, as the desktop app writes it.
        var volume = target.volume
        volume.settings = withExtruder(target.volume.settings, 0)
        return target.withSettings(withExtruder(target.settings, extruder == 0 ? 1 : extruder))
            .withVolume(volume)
            .withParts(
                target.parts.map { part in
                    guard part.type == .part else { return part }
                    var part = part
                    part.settings = withExtruder(part.settings, 0)
                    return part
                }
            )
    }

    private func volumeWith(_ target: PlateObject, _ index: Int, _ extruder: Int) -> PlateObject? {
        guard var part = target.volumeAt(index) else { return nil }
        if part.type != .part && part.type != .modifier { return nil }
        // "default" on a part of the model is the filament of its object; a
        // modifier keeps the default it was given.
        let number = extruder == 0 && part.type == .part ? target.extruderNumber : extruder
        part.settings = withExtruder(part.settings, number)
        return target.withVolumeAt(index, part)
    }

    /// The "Cut connectors" item of a part of a cut (set_extruder_for_selected_items()):
    /// every connector of the object takes the filament as it is.
    public func connectors(_ mesh: ScenePath, _ extruder: Int) {
        write(mesh, extruder) { target in
            if !target.parts.contains(where: { $0.cutInfo.connector }) { return nil }
            return target.withParts(
                target.parts.map { part in
                    guard part.cutInfo.connector else { return part }
                    var part = part
                    part.settings = withExtruder(part.settings, extruder)
                    return part
                }
            )
        }
    }

    /// One height range of an object (an itLayer row).
    public func callAsFunction(_ id: LayerRangeId, _ extruder: Int) {
        write(id.mesh, extruder) { target in
            guard var range = target.layerRanges.getOrNull(id.index) else { return nil }
            range.settings = withExtruder(range.settings, extruder)
            return target.withLayerRangeAt(id.index, range)
        }
    }

    private func write(_ mesh: ScenePath, _ extruder: Int, _ edit: (PlateObject) -> PlateObject?) {
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            let filaments = state.profiles?.allFilaments.count ?? 0
            guard let target, !state.busy, extruder <= filaments, extruder >= 0 else { return }
            guard let updated = edit(target) else { return }
            // ObjectList::update_extruder_in_config(): "Change Filaments".
            state = state.recorded()
            state.objects = state.objects.replaced(updated)
            state.result = nil
        }
    }

    // Kotlin's private member extension ModelSettings.withExtruder(): a method
    // here, since PaintObjectUseCase.kt has an internal one of the same name.
    private func withExtruder(_ settings: ModelSettings, _ extruder: Int) -> ModelSettings {
        var values = settings.values
        if extruder <= 0 {
            values.removeValue(forKey: Self.extruderKey)
        } else {
            values[Self.extruderKey] = String(extruder)
        }
        return ModelSettings(values)
    }

    private static let extruderKey = "extruder"
}

/// The object list selects one part of an object (its itVolume row), whose own
/// settings the parameter panel then edits; the object it belongs to is selected
/// with it, as ObjectList::part_selection_changed() selects both.
public final class SelectObjectPartUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    /// The part [id], with the copy [instance] it is picked on (the object list's, the first).
    public func callAsFunction(_ id: ObjectPartId?, _ instance: Int = 0) {
        repository.update { state in
            let target = id.flatMap { id in state.objects.withMesh(id.mesh)?.volumeAt(id.index) != nil ? id : nil }
            guard let target else {
                if state.selectedPart != nil {
                    state.selectedPart = nil
                    state.selectedPartGroup = []
                }
                return
            }
            state.selectedInstances = [PlateInstanceId(mesh: target.mesh, instance: instance)]
            state.selectedPart = target
            state.selectedPartGroup = []
            state.selectedRange = nil
        }
    }

    /// A Ctrl-click on the row of the volume [id]: it joins the volumes of its
    /// object the list holds selected, or leaves them. A volume of another
    /// object, or with no volume selected, is selected alone, as
    /// ObjectList::fix_multiselection_conflicts() keeps the volumes of one
    /// object only.
    public func toggle(_ id: ObjectPartId) {
        repository.update { state in
            if state.objects.withMesh(id.mesh)?.volumeAt(id.index) == nil { return }
            let selected = state.selectedParts()
            let current = state.selectedPart
            guard let current, current.mesh == id.mesh else {
                let instance = state.selectedInstances.first(where: { $0.mesh == id.mesh })?.instance ?? 0
                state.selectedInstances = [PlateInstanceId(mesh: id.mesh, instance: instance)]
                state.selectedPart = id
                state.selectedPartGroup = []
                state.selectedRange = nil
                return
            }
            var group = selected
            if let index = group.firstIndex(of: id) { group.remove(at: index) } else { group.append(id) }
            if group.isEmpty {
                state.selectedPart = nil
                state.selectedPartGroup = []
            } else if group.count == 1 {
                state.selectedPart = group[0]
                state.selectedPartGroup = []
            } else {
                state.selectedPart = group.contains(current) ? current : group[0]
                state.selectedPartGroup = Set(group)
                state.selectedRange = nil
            }
        }
    }
}

/// The tools of the 3D view as the plate knows them: whether one is open,
/// which some commands of the plate wait for, and the mesh boolean tool's
/// state, which the snapshots of the undo stack keep.
public final class SetGizmoOpenUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ open: Bool) {
        repository.update { state in if state.gizmoOpen != open { state.gizmoOpen = open } }
    }

    public func meshBoolean(_ picks: MeshBooleanPicks?) {
        repository.update { state in if state.meshBooleanTool != picks { state.meshBooleanTool = picks } }
    }
}

/// The switch over the settings (ParamsPanel::m_mode_region): the presets, or
/// the settings of the plate and of the selected object.
public final class SetSettingsScopeUseCase: Sendable {
    private let repository: any PlateRepository
    /// do_not_show_object_process_tips: the "Edit Process Settings" tip was turned off.
    private let objectProcessTipsOff: @Sendable () -> Bool

    public init(repository: any PlateRepository, objectProcessTipsOff: @escaping @Sendable () -> Bool = { true }) {
        self.repository = repository
        self.objectProcessTipsOff = objectProcessTipsOff
    }

    public func callAsFunction(_ scope: SettingsScope) {
        repository.update { state in if state.settingsScope != scope { state.settingsScope = scope } }
    }

    /// ObjectList::switch_to_object_process() of the menus' "Edit Process
    /// Settings": the settings of the selection are shown, the switch's arrow
    /// blinks (ParamsPanel::switch_to_object(true)), and the TipsDialog tells
    /// of it until "Don't show again" turns it off.
    public func objectProcess() {
        repository.update { state in
            state.settingsScope = .object
            state.objectProcessHints += 1
            if !objectProcessTipsOff() { state.plateNotices.append(objectProcessTip) }
        }
    }
}

/// ObjectList::switch_to_object_process()'s TipsDialog.
internal let objectProcessTip = SettingsDialog(
    id: AppConfigKeys.doNotShowObjectProcessTips,
    icon: .info,
    title: [OrcaText(msgid: "Edit Process Settings")],
    text: [OrcaText(msgid: "Switch to per-object setting mode to edit process settings of selected objects.")],
    question: false,
    yes: OrcaText(msgid: "OK"),
    no: nil,
    checkbox: OrcaText(msgid: "Don't show again")
)
