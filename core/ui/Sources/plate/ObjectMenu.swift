// Port of :core:ui plate/ObjectMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What the object menu offers for the copy it was opened over, with the
/// conditions MenuFactory enables its items by.
public struct ObjectMenuState: Hashable, Sendable {
    public var enabled: Bool
    /// Plater::can_increase_instances(): no copy of the object is left out of the print, and it is no part of a cut.
    public var canAddInstance: Bool
    /// Plater::can_decrease_instances(): the object has more than one copy, and it is no part of a cut.
    public var canRemoveInstance: Bool
    /// Plater::can_set_instance_to_object(): the object has more than one copy.
    public var canSetAsIndividual: Bool
    /// Plater::can_mirror(): no part of a cut.
    public var canMirror: Bool
    /// The menu is over the whole object, as the object list selects it, rather
    /// than over one copy, as the canvas selects it.
    public var wholeObject: Bool
    /// append_menu_item_center(): the copy is not over the centre of the plate already.
    public var canCenter: Bool
    /// append_menu_item_drop(): the copy does not touch the plate.
    public var canDrop: Bool
    public var autoDrop: Bool
    /// ObjectList::is_splittable(true): the object has parts, or its mesh several shells.
    public var canSplitToObjects: Bool
    /// ObjectList::is_splittable(false): the object is one mesh of several shells.
    public var canSplitToParts: Bool
    /// Plater::can_smooth_mesh(): the object's meshes have no open edges.
    public var canSmooth: Bool
    /// ObjectList::can_mesh_boolean(): the object has several volumes, or a mesh of several shells.
    public var canMeshBoolean: Bool
    /// Plater::can_simplify(): the Simplify gizmo is not open already.
    public var canSimplify: Bool
    /// append_menu_items_convert_unit(): the conversions the object's volumes allow.
    public var conversions: [ObjectEdit]
    /// Plater::can_paste_from_clipboard(): the clipboard holds objects, or volumes to join this one.
    public var canPaste: Bool
    /// append_menu_item_printable(): ModelInstance::printable of the copy, of the first copy for the whole object.
    public var printable: Bool
    /// append_menu_item_change_filament(): the filaments of the plate, when it has more than one.
    public var filaments: [MenuFilament]
    /// append_menu_items_flush_options(); nil where the desktop menu has none.
    public var flushOptions: FlushOptionsMenu?
    /// ObjectList::can_paste_settings_into_list(): the process settings copied are an object's.
    public var canPasteSettings: Bool
    /// Plater::can_reload_from_disk(): a volume came from a file, and the object is no part of a cut.
    public var canReloadFromDisk: Bool
    /// Plater::can_replace_with_stl(): the selection is one volume, the object's own mesh, of no cut.
    public var canReplace: Bool
    /// Plater::can_replace_all_with_stl(): the selection holds several volumes, of no cut.
    public var canReplaceAll: Bool
    /// "Export as one STL" and "Export as one DRC": the whole object, or its
    /// only copy. The desktop menu also offers them over one copy of several,
    /// for which Plater::export_stl() writes an empty mesh.
    public var canExport: Bool
    /// append_menu_item_invalidate_cut_info(): the object is a part of a cut.
    public var cut: Bool

    // canSetAsIndividual nil stands for Kotlin's default, canRemoveInstance, and
    // canMirror nil for enabled, which a Swift default cannot refer to.
    public init(
        enabled: Bool,
        canAddInstance: Bool,
        canRemoveInstance: Bool,
        canSetAsIndividual: Bool? = nil,
        canMirror: Bool? = nil,
        wholeObject: Bool = false,
        canCenter: Bool,
        canDrop: Bool,
        autoDrop: Bool,
        canSplitToObjects: Bool = false,
        canSplitToParts: Bool = false,
        canSmooth: Bool = false,
        canMeshBoolean: Bool = false,
        canSimplify: Bool = false,
        conversions: [ObjectEdit] = [],
        canPaste: Bool = false,
        printable: Bool = true,
        filaments: [MenuFilament] = [],
        flushOptions: FlushOptionsMenu? = nil,
        canPasteSettings: Bool = false,
        canReloadFromDisk: Bool = false,
        canReplace: Bool = false,
        canReplaceAll: Bool = false,
        canExport: Bool = false,
        cut: Bool = false
    ) {
        self.enabled = enabled
        self.canAddInstance = canAddInstance
        self.canRemoveInstance = canRemoveInstance
        self.canSetAsIndividual = canSetAsIndividual ?? canRemoveInstance
        self.canMirror = canMirror ?? enabled
        self.wholeObject = wholeObject
        self.canCenter = canCenter
        self.canDrop = canDrop
        self.autoDrop = autoDrop
        self.canSplitToObjects = canSplitToObjects
        self.canSplitToParts = canSplitToParts
        self.canSmooth = canSmooth
        self.canMeshBoolean = canMeshBoolean
        self.canSimplify = canSimplify
        self.conversions = conversions
        self.canPaste = canPaste
        self.printable = printable
        self.filaments = filaments
        self.flushOptions = flushOptions
        self.canPasteSettings = canPasteSettings
        self.canReloadFromDisk = canReloadFromDisk
        self.canReplace = canReplace
        self.canReplaceAll = canReplaceAll
        self.canExport = canExport
        self.cut = cut
    }
}

/// A filament of the plate as "Change Filament" lists it: its preset (Preset::label) and colour.
public struct MenuFilament: Hashable, Sendable {
    public var name: String
    public var color: Color

    public init(name: String, color: Color) {
        self.name = name
        self.color = color
    }
}

/// The submenu Flush Options: whether its items apply (enable_prime_tower of
/// the process preset) and the options the object flushes into.
public struct FlushOptionsMenu: Hashable, Sendable {
    public var enabled: Bool
    public var checked: Set<FlushOption>

    public init(enabled: Bool, checked: Set<FlushOption>) {
        self.enabled = enabled
        self.checked = checked
    }
}

/// The state of the menu of `plateObject` opened over its copy `instance`.
public func objectMenuState(
    _ plateObject: PlateObject,
    _ instance: PlateInstance,
    _ plate: PlateDescription?,
    _ enabled: Bool,
    wholeObject: Bool = false,
    clipboard: PlateClipboard? = nil,
    /// The Simplify gizmo is open.
    simplifying: Bool = false,
    filaments: [MenuFilament] = [],
    /// The wipe tower as the engine last described it, with the process preset's flush options.
    flushing: WipeTower? = nil,
    settingsClipboard: SettingsClipboard? = nil,
    /// The object list's clipboard: height ranges it holds go into the object.
    listClipboard: ListClipboard? = nil
) -> ObjectMenuState {
    let inspection = instance.inspection
    let area = plate?.geometry.printableArea ?? []
    let minX = area.map { $0.x }.min() ?? 0.0
    let maxX = area.map { $0.x }.max() ?? 0.0
    let minY = area.map { $0.y }.min() ?? 0.0
    let maxY = area.map { $0.y }.max() ?? 0.0
    // PartPlate::get_center_origin()
    let centerX = (minX + maxX) / 2
    let centerY = (minY + maxY) / 2
    let minZ = inspection.boxCenter.z - inspection.dimensions.heightMillimeters / 2
    // PartPlate::contains() of the selection's box: within the plate, give or
    // take BuildVolume::BedEpsilon, at any height below 1000 mm.
    let inside = plate != nil && (wholeObject ? plateObject.instances : [instance]).allSatisfy { copy in
        let box = copy.inspection
        let halfWidth = box.dimensions.widthMillimeters / 2
        let halfDepth = box.dimensions.depthMillimeters / 2
        return box.boxCenter.x - halfWidth >= minX - bedEpsilon && box.boxCenter.x + halfWidth <= maxX + bedEpsilon &&
            box.boxCenter.y - halfDepth >= minY - bedEpsilon && box.boxCenter.y + halfDepth <= maxY + bedEpsilon &&
            box.boxCenter.z + box.dimensions.heightMillimeters / 2 <= maxPlateHeight
    }
    let canPasteObjects: Bool = switch clipboard {
    case .objects: true
    case .volumes: !wholeObject || plateObject.instances.count == 1
    case nil: false
    }
    return ObjectMenuState(
        enabled: enabled,
        // ObjectList::has_selected_cut_object() turns off what would break the cut.
        canAddInstance: enabled && plateObject.instances.allSatisfy(\.printable) && !plateObject.isCut,
        canRemoveInstance: enabled && plateObject.instances.count > 1 && !plateObject.isCut,
        canSetAsIndividual: enabled && plateObject.instances.count > 1,
        canMirror: enabled && !plateObject.isCut,
        wholeObject: wholeObject,
        canCenter: enabled && plate != nil && (inspection.boxCenter.x != centerX || inspection.boxCenter.y != centerY),
        // SINKING_Z_THRESHOLD
        canDrop: enabled && abs(minZ) > sinkingZThreshold,
        // Selection::get_auto_drop(): off while any copy of the object has it off.
        autoDrop: wholeObject ? plateObject.instances.allSatisfy(\.autoDrop) : instance.autoDrop,
        canSplitToObjects: enabled && (!plateObject.parts.isEmpty || plateObject.volume.splittable),
        canSplitToParts: enabled && plateObject.parts.isEmpty && plateObject.volume.splittable,
        canSmooth: enabled && instance.inspection.openEdges == 0,
        canMeshBoolean: enabled && (!plateObject.parts.isEmpty || plateObject.volume.splittable),
        canSimplify: enabled && !simplifying,
        conversions: conversionsOf(ifEmpty((0...plateObject.parts.count).compactMap { plateObject.volumeAt($0) }, [plateObject.ownVolume()])),
        // Volumes join a single copy (Selection::is_from_single_instance);
        // the object list's height ranges come first.
        canPaste: enabled && listClipboard?.holdsRanges == true || enabled && canPasteObjects,
        printable: instance.printable,
        filaments: filaments.count > 1 ? filaments : [],
        // Shown once the plate prints more than one filament and the selection is on it.
        flushOptions: flushing.flatMap { inside && Set($0.filaments).count > 1 ? $0 : nil }.map { tower in
            FlushOptionsMenu(
                enabled: enabled && tower.primeTower,
                checked: Set(FlushOption.allCases.filter { plateObject.flushesInto($0, process: tower.flushInto) })
            )
        },
        canPasteSettings: enabled && settingsClipboard?.kind == .object,
        canReloadFromDisk: enabled && !plateObject.isCut && !plateObject.reloadableVolumes().isEmpty,
        canReplace: enabled && !plateObject.isCut && plateObject.parts.isEmpty && (!wholeObject || plateObject.instances.count == 1),
        canReplaceAll: enabled && !plateObject.isCut && (!plateObject.parts.isEmpty || (wholeObject && plateObject.instances.count > 1)),
        canExport: enabled && (wholeObject || plateObject.instances.count == 1),
        cut: plateObject.isCut
    )
}

/// Kotlin's ifEmpty { }: `defaultValue` for an empty list.
private func ifEmpty(_ list: [ObjectPart], _ defaultValue: @autoclosure () -> [ObjectPart]) -> [ObjectPart] {
    list.isEmpty ? defaultValue() : list
}

/// ModelObject::get_export_filename() with the format's extension, as
/// Plater::priv::get_export_file() suggests it: the object's name, its
/// extension replaced.
public func exportFileName(_ name: String, _ format: MeshFormat) -> String {
    "\(name.substringBeforeLast(".", missingDelimiterValue: name).ifEmpty(name)).\(format.extension)"
}

extension PlateObject {
    /// The object's own mesh as a volume, which volumeAt() lists only once the object has parts.
    func ownVolume() -> ObjectPart {
        ObjectPart(
            shape: "",
            type: .part,
            mesh: mesh,
            placement: Transform3.identity,
            splittable: volume.splittable,
            convertedFromInches: volume.convertedFromInches,
            convertedFromMeters: volume.convertedFromMeters
        )
    }
}

/// append_menu_items_convert_unit(): a conversion is offered unless one of the
/// volumes already stands in the units it would give.
public func conversionsOf(_ volumes: [ObjectPart]) -> [ObjectEdit] {
    let conversions: [(ObjectEdit, (ObjectPart) -> Bool)] = [
        (.convertFromInches, { part in part.convertedFromInches }),
        (.restoreToInches, { part in !part.convertedFromInches }),
        (.convertFromMeters, { part in part.convertedFromMeters }),
        (.restoreToMeters, { part in !part.convertedFromMeters }),
    ]
    return conversions.filter { _, respects in !volumes.contains(where: respects) }.map { $0.0 }
}

/// The text MenuFactory gives a conversion of units.
public func conversionName(_ edit: ObjectEdit) -> String {
    switch edit {
    case .convertFromInches: "Convert from Inches"
    case .restoreToInches: "Restore to Inch"
    case .convertFromMeters: "Convert from Meters"
    default: "Restore to Meter"
    }
}

/// What the items of the object menu do, for the copy it was opened over.
public final class ObjectMenuActions: @unchecked Sendable {
    /// Plater::cut_selection_to_clipboard(), copy_selection_to_clipboard() and paste_from_clipboard().
    public let cut: () -> Void
    public let copy: () -> Void
    public let paste: () -> Void
    public let addInstance: () -> Void
    public let removeInstance: () -> Void
    /// Opens the number of copies to ask for (Plater::set_number_of_copies).
    public let setNumberOfInstances: () -> Void
    public let fillBedWithInstances: () -> Void
    /// ObjectList::split_instances()
    public let setAsIndividual: () -> Void
    /// Opens the clone dialog (Plater::clone_selection).
    public let clone: () -> Void
    public let center: () -> Void
    public let drop: () -> Void
    public let mirror: (CoreModel.Axis) -> Void
    public let delete: () -> Void
    /// Opens the shapes of a part of that kind.
    public let addPart: (VolumeType) -> Void
    public let addHeightRange: () -> Void
    public let setAutoDrop: (Bool) -> Void
    /// The commands that change the object's meshes (split, fix, convert units).
    public let edit: (ObjectEdit) -> Void
    /// ObjectList::simplify(): the Simplify gizmo opens.
    public let simplify: () -> Void
    /// ObjectList::toggle_printable_state()
    public let setPrintable: (Bool) -> Void
    /// ObjectList::set_extruder_for_selected_items(): the filament, 1-based.
    public let setFilament: (Int) -> Void
    public let toggleFlushOption: (FlushOption) -> Void
    /// ObjectList::switch_to_object_process(): the object's own process settings are shown.
    public let editProcessSettings: () -> Void
    public let copyProcessSettings: () -> Void
    public let pasteProcessSettings: () -> Void
    /// Plater::reload_from_disk() of the object's volumes.
    public let reloadFromDisk: () -> Void
    /// Opens the file to replace the object's mesh with (Plater::replace_with_stl).
    public let replace: () -> Void
    /// Opens the folder whose files replace the object's volumes (Plater::replace_all_with_stl).
    public let replaceAll: () -> Void
    /// Opens where the object is exported to (Plater::export_stl).
    public let export: (MeshFormat) -> Void
    /// ObjectList::invalidate_cut_info_for_selection()
    public let invalidateCutInfo: () -> Void
    /// append_menu_item_edit_text(): the text tool opens on the object made of a text; nil for none.
    public let editText: (() -> Void)?
    /// append_menu_item_edit_svg(): the SVG tool opens on the object made of an SVG; nil for none.
    public let editSvg: (() -> Void)?
    /// append_menu_item_per_object_settings(): the Parameter Table opens (Plater::PopupObjectTableBySelection); nil for none.
    public let editInParameterTable: (() -> Void)?

    public init(
        cut: @escaping () -> Void,
        copy: @escaping () -> Void,
        paste: @escaping () -> Void,
        addInstance: @escaping () -> Void,
        removeInstance: @escaping () -> Void,
        setNumberOfInstances: @escaping () -> Void,
        fillBedWithInstances: @escaping () -> Void,
        setAsIndividual: @escaping () -> Void,
        clone: @escaping () -> Void,
        center: @escaping () -> Void,
        drop: @escaping () -> Void,
        mirror: @escaping (CoreModel.Axis) -> Void,
        delete: @escaping () -> Void,
        addPart: @escaping (VolumeType) -> Void,
        addHeightRange: @escaping () -> Void,
        setAutoDrop: @escaping (Bool) -> Void,
        edit: @escaping (ObjectEdit) -> Void,
        simplify: @escaping () -> Void,
        setPrintable: @escaping (Bool) -> Void,
        setFilament: @escaping (Int) -> Void,
        toggleFlushOption: @escaping (FlushOption) -> Void,
        editProcessSettings: @escaping () -> Void,
        copyProcessSettings: @escaping () -> Void,
        pasteProcessSettings: @escaping () -> Void,
        reloadFromDisk: @escaping () -> Void,
        replace: @escaping () -> Void,
        replaceAll: @escaping () -> Void,
        export: @escaping (MeshFormat) -> Void,
        invalidateCutInfo: @escaping () -> Void,
        editText: (() -> Void)? = nil,
        editSvg: (() -> Void)? = nil,
        editInParameterTable: (() -> Void)? = nil
    ) {
        self.cut = cut
        self.copy = copy
        self.paste = paste
        self.addInstance = addInstance
        self.removeInstance = removeInstance
        self.setNumberOfInstances = setNumberOfInstances
        self.fillBedWithInstances = fillBedWithInstances
        self.setAsIndividual = setAsIndividual
        self.clone = clone
        self.center = center
        self.drop = drop
        self.mirror = mirror
        self.delete = delete
        self.addPart = addPart
        self.addHeightRange = addHeightRange
        self.setAutoDrop = setAutoDrop
        self.edit = edit
        self.simplify = simplify
        self.setPrintable = setPrintable
        self.setFilament = setFilament
        self.toggleFlushOption = toggleFlushOption
        self.editProcessSettings = editProcessSettings
        self.copyProcessSettings = copyProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.reloadFromDisk = reloadFromDisk
        self.replace = replace
        self.replaceAll = replaceAll
        self.export = export
        self.invalidateCutInfo = invalidateCutInfo
        self.editText = editText
        self.editSvg = editSvg
        self.editInParameterTable = editInParameterTable
    }
}

/// MenuFactory::create_extra_object_menu(), the object menu of OrcaSlicer's
/// canvas and object list, with the items the app has, in its order.
public struct ObjectMenuItems: OrcaMenuComponent {
    private let state: ObjectMenuState
    private let actions: ObjectMenuActions
    private let catalog: OrcaCatalog

    public init(state: ObjectMenuState, actions: ObjectMenuActions, catalog: OrcaCatalog) {
        self.state = state
        self.actions = actions
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        // The Edit menu's Cut, Copy and Paste, which a phone offers where a finger
        // holds the object, as it offers them over text.
        ClipboardItems(enabled: state.enabled, canPaste: state.canPaste, cut: actions.cut, copy: actions.copy, paste: actions.paste, catalog: catalog)
        OrcaMenuSeparator()
        // append_menu_items_instance_manipulation()
        OrcaMenuItem(CoreUIStrings.objectMenuAddInstance, onClick: actions.addInstance, enabled: state.canAddInstance)
        OrcaMenuItem(CoreUIStrings.objectMenuRemoveInstance, onClick: actions.removeInstance, enabled: state.canRemoveInstance)
        OrcaMenuItem(
            catalog.translate("Set number of instances") + dots,
            onClick: actions.setNumberOfInstances,
            enabled: state.canAddInstance
        )
        OrcaMenuItem(
            catalog.translate("Fill bed with instances") + dots,
            onClick: actions.fillBedWithInstances,
            enabled: state.canAddInstance
        )
        OrcaMenuSeparator()
        // append_menu_item_instance_to_object(): Plater::can_set_instance_to_object().
        SetAsIndividualItem(wholeObject: state.wholeObject, enabled: state.canSetAsIndividual, onClick: actions.setAsIndividual, catalog: catalog)
        OrcaMenuSeparator()
        OrcaMenuItem(catalog.translate("Clone"), onClick: actions.clone, enabled: state.enabled)
        // append_menu_item_fix_through_cgal(): FIX_THROUGH_CGAL_ALWAYS.
        OrcaMenuItem(catalog.translate("Fix Model"), onClick: { actions.edit(.fix) }, enabled: state.enabled)
        OrcaMenuItem(catalog.translate("Simplify Model"), onClick: actions.simplify, enabled: state.canSimplify)
        SmoothMeshItem(enabled: state.canSmooth, onClick: { actions.edit(.smoothMesh) }, catalog: catalog)
        // append_menu_item_merge_parts_to_single_part()
        OrcaMenuSeparator()
        OrcaMenuItem(catalog.translate("Mesh boolean"), onClick: { actions.edit(.meshBoolean) }, enabled: state.canMeshBoolean)
        OrcaMenuItem(catalog.translate("Center"), onClick: actions.center, enabled: state.canCenter)
        OrcaMenuItem(catalog.translate("Drop"), onClick: actions.drop, enabled: state.canDrop)
        OrcaSubmenu(catalog.translate("Split"), enabled: state.canSplitToObjects || state.canSplitToParts) {
            OrcaMenuItem(
                catalog.translate("To Objects"),
                onClick: { actions.edit(.splitToObjects) },
                enabled: state.canSplitToObjects,
                leading: .icon(.menuSplitObjects)
            )
            OrcaMenuItem(
                catalog.translate("To Parts"),
                onClick: { actions.edit(.splitToParts) },
                enabled: state.canSplitToParts,
                leading: .icon(.menuSplitParts)
            )
        }
        MirrorSubmenu(enabled: state.canMirror, onMirror: { axis in actions.mirror(axis) }, catalog: catalog)
        OrcaMenuItem(CoreUIStrings.objectMenuDelete, onClick: actions.delete, enabled: state.enabled)
        OrcaMenuSeparator()
        // append_menu_items_add_volume(): every kind of part the desktop app adds,
        // whose submenu of shapes a phone shows as a sheet once the kind is picked;
        // "Add Precise Seam" adds a Seam Center, the other subtypes being for the
        // icons of the list alone.
        for type in VolumeType.allCases where !type.isPreciseSeam || type == .preciseSeamCenter {
            OrcaMenuItem(addPartName(type, catalog), onClick: { actions.addPart(type) }, enabled: state.enabled)
        }
        OrcaMenuItem(catalog.translate("Height Range Modifier"), onClick: actions.addHeightRange, enabled: state.enabled)
        OrcaMenuSeparator()
        // append_menu_item_printable(): the object list's check box.
        OrcaMenuCheckItem(
            catalog.translate("Printable"),
            checked: state.printable,
            onClick: { actions.setPrintable(!state.printable) },
            enabled: state.enabled
        )
        OrcaMenuSeparator()
        OrcaMenuCheckItem(
            CoreUIStrings.objectMenuAutoDrop,
            checked: state.autoDrop,
            onClick: { actions.setAutoDrop(!state.autoDrop) },
            enabled: state.enabled
        )
        OrcaMenuSeparator()
        ProcessSettingsItems(
            enabled: state.enabled,
            canPaste: state.canPasteSettings,
            edit: actions.editProcessSettings,
            copy: actions.copyProcessSettings,
            paste: actions.pasteProcessSettings,
            catalog: catalog
        )
        // append_menu_item_per_object_settings() after the process settings: the
        // selection is a single object or copy (is_single_full_object(), is_single_full_instance()).
        if let editInParameterTable = actions.editInParameterTable {
            ParameterTableItem(enabled: state.enabled, onClick: editInParameterTable, catalog: catalog)
        }
        // append_menu_items_flush_options() inserts Flush Options after "Edit in Parameter Table".
        if let flush = state.flushOptions {
            OrcaSubmenu(catalog.translate("Flush Options"), enabled: state.enabled) {
                for option in FlushOption.allCases {
                    OrcaMenuCheckItem(
                        catalog.translate(option.label),
                        checked: flush.checked.contains(option),
                        onClick: { actions.toggleFlushOption(option) },
                        enabled: flush.enabled
                    )
                }
            }
        }
        OrcaMenuSeparator()
        // append_menu_item_reload_from_disk()
        OrcaMenuItem(catalog.translate("Reload from disk"), onClick: actions.reloadFromDisk, enabled: state.canReloadFromDisk)
        OrcaMenuItem(catalog.translate("Replace 3D file") + dots, onClick: actions.replace, enabled: state.canReplace)
        OrcaMenuItem(catalog.translate("Replace all with 3D files") + dots, onClick: actions.replaceAll, enabled: state.canReplaceAll)
        // append_menu_item_export_stl() and append_menu_item_export_drc()
        OrcaMenuItem(catalog.translate("Export as one STL") + dots, onClick: { actions.export(.stl) }, enabled: state.canExport)
        OrcaMenuItem(catalog.translate("Export as one DRC") + dots, onClick: { actions.export(.drc) }, enabled: state.canExport)
        // MenuFactory::object_menu() appends the conversions it allows, then the
        // filaments to print with.
        if !state.conversions.isEmpty { OrcaMenuSeparator() }
        for conversion in state.conversions {
            OrcaMenuItem(catalog.translate(conversionName(conversion)), onClick: { actions.edit(conversion) }, enabled: state.enabled)
        }
        // MenuFactory::object_menu(): "Invalidate cut info" for a part of a cut.
        if state.cut { OrcaMenuItem(catalog.translate("Invalidate cut info"), onClick: actions.invalidateCutInfo, enabled: state.enabled) }
        if let edit = actions.editText { OrcaMenuItem(catalog.translate("Edit text"), onClick: edit, enabled: state.enabled) }
        if let edit = actions.editSvg { OrcaMenuItem(catalog.translate("Edit SVG"), onClick: edit, enabled: state.enabled) }
        ChangeFilamentItem(filaments: state.filaments, withDefault: false, enabled: state.enabled, onPick: { filament in actions.setFilament(filament) }, catalog: catalog)
    }
}

/// append_menu_item_smooth_mesh(): the mesh subdivided, its painting lost.
public struct SmoothMeshItem: OrcaMenuComponent {
    private let enabled: Bool
    private let onClick: () -> Void
    private let catalog: OrcaCatalog

    public init(enabled: Bool, onClick: @escaping () -> Void, catalog: OrcaCatalog) {
        self.enabled = enabled
        self.onClick = onClick
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Subdivision mesh (Lost color)"), onClick: onClick, enabled: enabled)
    }
}

/// append_menu_item_per_object_process(): the item's own process settings, and
/// copying them to another item of the same kind.
public struct ProcessSettingsItems: OrcaMenuComponent {
    private let enabled: Bool
    private let canPaste: Bool
    private let edit: () -> Void
    private let copy: () -> Void
    private let paste: () -> Void
    private let catalog: OrcaCatalog

    public init(
        enabled: Bool,
        canPaste: Bool,
        edit: @escaping () -> Void,
        copy: @escaping () -> Void,
        paste: @escaping () -> Void,
        catalog: OrcaCatalog
    ) {
        self.enabled = enabled
        self.canPaste = canPaste
        self.edit = edit
        self.copy = copy
        self.paste = paste
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Edit Process Settings"), onClick: edit, enabled: enabled)
        OrcaMenuItem(catalog.translate("Copy Process Settings"), onClick: copy, enabled: enabled)
        OrcaMenuItem(catalog.translate("Paste Process Settings"), onClick: paste, enabled: canPaste)
    }
}

/// MenuFactory::append_menu_item_per_object_settings(): "Edit in Parameter Table".
public struct ParameterTableItem: OrcaMenuComponent {
    private let enabled: Bool
    private let onClick: () -> Void
    private let catalog: OrcaCatalog

    public init(enabled: Bool, onClick: @escaping () -> Void, catalog: OrcaCatalog) {
        self.enabled = enabled
        self.onClick = onClick
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Edit in Parameter Table"), onClick: onClick, enabled: enabled)
    }
}

/// append_menu_item_change_filament(): a submenu of the plate's filaments, with
/// their presets and colours; "Default" leaves a modifier to the filament of
/// its object. Nothing while the plate has a single filament.
public struct ChangeFilamentItem: OrcaMenuComponent {
    private let filaments: [MenuFilament]
    private let withDefault: Bool
    private let enabled: Bool
    private let onPick: (Int) -> Void
    private let catalog: OrcaCatalog

    public init(filaments: [MenuFilament], withDefault: Bool, enabled: Bool, onPick: @escaping (Int) -> Void, catalog: OrcaCatalog) {
        self.filaments = filaments
        self.withDefault = withDefault
        self.enabled = enabled
        self.onPick = onPick
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        if filaments.count > 1 {
            OrcaSubmenu(catalog.translate("Change Filament"), enabled: enabled) {
                if withDefault { OrcaMenuItem(catalog.translate("Default"), onClick: { onPick(0) }, enabled: enabled) }
                for (index, filament) in filaments.enumerated() {
                    OrcaMenuItem(
                        filament.name,
                        onClick: { onPick(index + 1) },
                        enabled: enabled,
                        leading: .filamentSlot(index + 1, filament.color)
                    )
                }
            }
        }
    }
}

/// MainFrame's Edit menu: Cut, Copy and Paste, with its texts. `cut` is nil
/// where nothing can be cut.
public struct ClipboardItems: OrcaMenuComponent {
    private let enabled: Bool
    private let canPaste: Bool
    private let cut: (() -> Void)?
    private let copy: () -> Void
    private let paste: () -> Void
    private let catalog: OrcaCatalog

    public init(
        enabled: Bool,
        canPaste: Bool,
        cut: (() -> Void)?,
        copy: @escaping () -> Void,
        paste: @escaping () -> Void,
        catalog: OrcaCatalog
    ) {
        self.enabled = enabled
        self.canPaste = canPaste
        self.cut = cut
        self.copy = copy
        self.paste = paste
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Cut"), onClick: cut ?? {}, enabled: enabled && cut != nil)
        OrcaMenuItem(catalog.translate("Copy"), onClick: copy, enabled: enabled)
        OrcaMenuItem(catalog.translate("Paste"), onClick: paste, enabled: canPaste)
    }
}

/// append_menu_item_instance_to_object(): its text follows the selection, the
/// whole object or some of its copies.
public struct SetAsIndividualItem: OrcaMenuComponent {
    private let wholeObject: Bool
    private let enabled: Bool
    private let onClick: () -> Void
    private let catalog: OrcaCatalog

    public init(wholeObject: Bool, enabled: Bool, onClick: @escaping () -> Void, catalog: OrcaCatalog) {
        self.wholeObject = wholeObject
        self.enabled = enabled
        self.onClick = onClick
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaMenuItem(
            catalog.translate(wholeObject ? "Set as Individual Objects" : "Set as An Individual Object"),
            onClick: onClick,
            enabled: enabled
        )
    }
}

// MenuIcon(icon) is OrcaMenuLeading.icon(icon): iOS's menu draws the icon beside the item's text.

/// The shapes of the submenus that add a part (MenuFactory::append_submenu_add_generic), in their order.
public let partShapes = ["Cube", "Cylinder", "Sphere", "Cone", "Disc", "Torus"]

/// What the menu calls adding a part of that kind (ADD_VOLUME_MENU_ITEMS of GUI_Factories.cpp).
public func addPartName(_ type: VolumeType, _ catalog: OrcaCatalog) -> String {
    switch type {
    case .part: CoreUIStrings.objectMenuAddPart
    case .negative: CoreUIStrings.objectMenuAddNegative
    case .modifier: CoreUIStrings.objectMenuAddModifier
    case .supportBlocker: CoreUIStrings.objectMenuAddSupportBlocker
    case .supportEnforcer: CoreUIStrings.objectMenuAddSupportEnforcer
    case .preciseSeamCenter, .preciseSeamLeft, .preciseSeamRight, .preciseSeamEnforced, .preciseSeamBlocked, .preciseSeamNeutral:
        catalog.translate("Add Precise Seam")
    }
}

/// What the sheet of shapes calls one of them.
public func shapeName(_ shape: String) -> String {
    switch shape {
    case "Cube": CoreUIStrings.objectShapeCube
    case "Cylinder": CoreUIStrings.objectShapeCylinder
    case "Sphere": CoreUIStrings.objectShapeSphere
    case "Cone": CoreUIStrings.objectShapeCone
    case "Disc": CoreUIStrings.objectShapeDisc
    default: CoreUIStrings.objectShapeTorus
    }
}

/// The submenu of the desktop app's "Add part" items
/// (MenuFactory::append_submenu_add_generic): "Load..." (ObjectList::load_subobject),
/// then the shapes a part can have (create_mesh of GUI_ObjectList.cpp). It
/// opens once the menu has closed, so a larger window shows it as a small
/// dialog, the size of a menu, in place of the submenu beside the menu.
///
/// Shown while `type` is set: on a phone a bottom sheet at half the screen or
/// all of it, on a larger window a small dialog in its middle, as tall as its
/// lines; a swipe down, or a tap beside the dialog, is `onDismiss`.
public struct PartShapeSheet: ViewModifier {
    let type: VolumeType?
    let onDismiss: () -> Void
    let onChoose: (_ shape: String, _ name: String) -> Void
    let onText: (() -> Void)?
    let onSvg: (() -> Void)?
    let onLoad: (() -> Void)?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(
        type: VolumeType?,
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (_ shape: String, _ name: String) -> Void,
        onText: (() -> Void)? = nil,
        onSvg: (() -> Void)? = nil,
        onLoad: (() -> Void)? = nil
    ) {
        self.type = type
        self.onDismiss = onDismiss
        self.onChoose = onChoose
        self.onText = onText
        self.onSvg = onSvg
        self.onLoad = onLoad
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: type, onDismissRequest: onDismiss, dialogWidth: OrcaDialogWidth.small) { type in
            let colors = theme.colors
            VStack(alignment: .leading, spacing: 0) {
                Text(addPartName(type, catalog))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                if let onLoad {
                    SheetRow(catalog.translate("Load..."), onClick: onLoad)
                    Rectangle()
                        .fill(colors.separator)
                        .frame(height: 1)
                }
                ForEach(partShapes, id: \.self) { shape in
                    // ObjectList::load_generic_subobject() names the volume "Generic-<shape>", translated.
                    let name = catalog.translate("Generic") + "-" + catalog.translate(shape)
                    SheetRow(shapeName(shape), onClick: { onChoose(shape, name) })
                }
                // append_menu_item_add_text() and append_menu_item_add_svg(): a text or an
                // SVG of a part, a negative part or a modifier.
                if type == .part || type == .negative || type == .modifier {
                    let labels = [onText.map { ("Text", $0) }, onSvg.map { ("SVG", $0) }].compactMap { $0 }
                    ForEach(labels.indices, id: \.self) { index in
                        SheetRow(catalog.translate(labels[index].0), onClick: labels[index].1)
                    }
                }
            }
        }
    }
}

extension View {
    /// PartShapeSheet while `type` is set.
    public func partShapeSheet(
        type: VolumeType?,
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (_ shape: String, _ name: String) -> Void,
        onText: (() -> Void)? = nil,
        onSvg: (() -> Void)? = nil,
        onLoad: (() -> Void)? = nil
    ) -> some View {
        modifier(PartShapeSheet(type: type, onDismiss: onDismiss, onChoose: onChoose, onText: onText, onSvg: onSvg, onLoad: onLoad))
    }
}

/// A line of PartShapeSheet that does what it says.
private struct SheetRow: View {
    let text: String
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, onClick: @escaping () -> Void) {
        self.text = text
        self.onClick = onClick
    }

    var body: some View {
        Button(action: onClick) {
            Text(text)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
    }
}

/// Plater::set_number_of_copies(): GetNumberFromUser() asks for the number of
/// copies of the object, from 0 to 1000.
///
/// A sheet, shown while `current` is set, with Cancel and OK in its bar.
public struct NumberOfInstancesDialog: ViewModifier {
    let current: Int?
    let onDismiss: () -> Void
    let onConfirm: (Int) -> Void

    public init(current: Int?, onDismiss: @escaping () -> Void, onConfirm: @escaping (Int) -> Void) {
        self.current = current
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: current, onDismissRequest: onDismiss) { current in
            NumberOfInstancesContent(current: current, onDismiss: onDismiss, onConfirm: onConfirm)
        }
    }
}

extension View {
    /// NumberOfInstancesDialog while `current` is set.
    public func numberOfInstancesDialog(current: Int?, onDismiss: @escaping () -> Void, onConfirm: @escaping (Int) -> Void) -> some View {
        modifier(NumberOfInstancesDialog(current: current, onDismiss: onDismiss, onConfirm: onConfirm))
    }
}

private struct NumberOfInstancesContent: View {
    let onDismiss: () -> Void
    let onConfirm: (Int) -> Void
    @State private var text: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(current: Int, onDismiss: @escaping () -> Void, onConfirm: @escaping (Int) -> Void) {
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        _text = State(initialValue: String(current))
    }

    var body: some View {
        let number = text.toIntOrNull().flatMap { (0...maxCopies).contains($0) ? $0 : nil }
        DialogSheet(
            catalog.translate("Copies of the selected object"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: number != nil) { if let number { onConfirm(number) } }
        ) {
            Text(catalog.translate("Number of copies:"))
                .font(theme.typography.body14)
            OrcaTextField(text, onValueChange: { value in text = String(value.filter(\.isKotlinDigit)).take(4) })
                #if os(iOS)
                .orcaNumberKeyboard(.numberPad)
                #endif
                .submitLabel(.done)
                .onSubmit { if let number { onConfirm(number) } }
                .padding(.top, 8)
        }
    }
}

/// CloneDialog: the number of copies, from 1 to 1000, and whether the plate is
/// arranged after cloning, which the preference "Auto arrange plate after
/// cloning" sets at first. Fill fills the bed with instances of the object
/// instead (Plater::fill_bed_with_instances).
///
/// A sheet, shown while `isPresented`, with Cancel and OK in its bar and Fill
/// under the fields.
public struct CloneDialog: ViewModifier {
    let isPresented: Bool
    let autoArrange: Bool
    let onDismiss: () -> Void
    let onFill: () -> Void
    let onClone: (_ count: Int, _ arrange: Bool) -> Void

    public init(
        isPresented: Bool,
        autoArrange: Bool,
        onDismiss: @escaping () -> Void,
        onFill: @escaping () -> Void,
        onClone: @escaping (_ count: Int, _ arrange: Bool) -> Void
    ) {
        self.isPresented = isPresented
        self.autoArrange = autoArrange
        self.onDismiss = onDismiss
        self.onFill = onFill
        self.onClone = onClone
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: onDismiss) {
            CloneContent(autoArrange: autoArrange, onDismiss: onDismiss, onFill: onFill, onClone: onClone)
        }
    }
}

extension View {
    /// CloneDialog while `isPresented`.
    public func cloneDialog(
        isPresented: Bool,
        autoArrange: Bool,
        onDismiss: @escaping () -> Void,
        onFill: @escaping () -> Void,
        onClone: @escaping (_ count: Int, _ arrange: Bool) -> Void
    ) -> some View {
        modifier(CloneDialog(isPresented: isPresented, autoArrange: autoArrange, onDismiss: onDismiss, onFill: onFill, onClone: onClone))
    }
}

private struct CloneContent: View {
    let onDismiss: () -> Void
    let onFill: () -> Void
    let onClone: (_ count: Int, _ arrange: Bool) -> Void
    @State private var text = "1"
    @State private var arrange: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(autoArrange: Bool, onDismiss: @escaping () -> Void, onFill: @escaping () -> Void, onClone: @escaping (_ count: Int, _ arrange: Bool) -> Void) {
        self.onDismiss = onDismiss
        self.onFill = onFill
        self.onClone = onClone
        _arrange = State(initialValue: autoArrange)
    }

    var body: some View {
        let count = text.toIntOrNull().flatMap { (1...maxCopies).contains($0) ? $0 : nil }
        // DialogButtons {"Fill", "OK", "Cancel"}: Fill on the left, alone.
        DialogSheet(
            catalog.translate("Clone"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: count != nil) { if let count { onClone(count, arrange) } }
        ) {
            Text(catalog.translate("Number of copies:"))
                .font(theme.typography.body14)
            OrcaTextField(text, onValueChange: { value in text = String(value.filter(\.isKotlinDigit)).take(4) })
                #if os(iOS)
                .orcaNumberKeyboard(.numberPad)
                #endif
                .submitLabel(.done)
                .onSubmit { if let count { onClone(count, arrange) } }
                .padding(.top, 8)
            Toggle(isOn: $arrange) {
                HStack(alignment: .center, spacing: 0) {
                    Text(catalog.translate("Auto arrange plate after cloning") + ":")
                        .font(theme.typography.body14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrcaCheckBox(checked: arrange, onCheckedChange: nil)
                }
                .frame(minHeight: theme.dimensions.minimumTouchTarget)
            }
            .toggleStyle(RowToggleStyle())
            .padding(.top, 8)
            OrcaButton(catalog.translate("Fill"), onClick: onFill, style: .regular)
                .padding(.top, 8)
        }
    }
}

/// ObjectList::rename_item(), first in the menu of an item.
public struct RenameItem: OrcaMenuComponent {
    private let enabled: Bool
    private let onClick: () -> Void
    private let catalog: OrcaCatalog

    public init(enabled: Bool, onClick: @escaping () -> Void, catalog: OrcaCatalog) {
        self.enabled = enabled
        self.onClick = onClick
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Rename"), onClick: onClick, enabled: enabled)
        OrcaMenuSeparator()
    }
}

/// ObjectList::rename_item(): wxGetTextFromUser() asks for the new name. The
/// desktop app refuses a name with a character a file name cannot hold once OK
/// is pressed; here the field says so while it holds one.
///
/// A sheet, shown while `name` is set, with Cancel and OK in its bar.
public struct RenameDialog: ViewModifier {
    let name: String?
    let onDismiss: () -> Void
    let onRename: (String) -> Void

    public init(name: String?, onDismiss: @escaping () -> Void, onRename: @escaping (String) -> Void) {
        self.name = name
        self.onDismiss = onDismiss
        self.onRename = onRename
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: name, onDismissRequest: onDismiss) { name in
            RenameContent(name: name, onDismiss: onDismiss, onRename: onRename)
        }
    }
}

extension View {
    /// RenameDialog while `name` is set.
    public func renameDialog(name: String?, onDismiss: @escaping () -> Void, onRename: @escaping (String) -> Void) -> some View {
        modifier(RenameDialog(name: name, onDismiss: onDismiss, onRename: onRename))
    }
}

private struct RenameContent: View {
    let onDismiss: () -> Void
    let onRename: (String) -> Void
    @State private var text: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(name: String, onDismiss: @escaping () -> Void, onRename: @escaping (String) -> Void) {
        self.onDismiss = onDismiss
        self.onRename = onRename
        _text = State(initialValue: name)
    }

    var body: some View {
        let colors = theme.colors
        let illegal = text.utf16.contains { illegalCharacters.utf16.contains($0) }
        let canRename = !text.isEmpty && !illegal
        DialogSheet(
            catalog.translate("Renaming"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: canRename) { onRename(text) }
        ) {
            Text(catalog.translate("Enter new name") + ":")
                .font(theme.typography.body14)
            OrcaTextField(text, onValueChange: { text = $0 })
                .submitLabel(.done)
                .onSubmit { if canRename { onRename(text) } }
                .padding(.top, 8)
            if illegal {
                // Plater::show_illegal_characters_warning()
                Text(catalog.translate("Invalid name, the following characters are not allowed:") + " " + illegalCharacters)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(.top, 8)
            }
        }
    }
}

/// Plater::has_illegal_filename_characters()
private let illegalCharacters = "<>:/\\|?*\""

/// BuildVolume::BedEpsilon
private let bedEpsilon = 3e-4

/// The height PartPlate::contains() allows the selection.
private let maxPlateHeight = 1e3

/// GetNumberFromUser(..., 0, 1000, ...) of Plater::set_number_of_copies().
private let maxCopies = 1000

/// SINKING_Z_THRESHOLD of libslic3r, as a distance from the plate.
private let sinkingZThreshold = 0.001

/// GUI::dots
let dots = "..."

/// append_menu_items_mirror(): the submenu that mirrors along an axis of the world.
public struct MirrorSubmenu: OrcaMenuComponent {
    private let enabled: Bool
    private let onMirror: (CoreModel.Axis) -> Void
    private let catalog: OrcaCatalog

    public init(enabled: Bool, onMirror: @escaping (CoreModel.Axis) -> Void, catalog: OrcaCatalog) {
        self.enabled = enabled
        self.onMirror = onMirror
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaSubmenu(catalog.translate("Mirror"), enabled: enabled) {
            for (axis, text, icon) in mirrorItems {
                OrcaMenuItem(catalog.translate(text), onClick: { onMirror(axis) }, enabled: enabled, leading: .icon(icon))
            }
        }
    }
}

/// The submenu of append_menu_items_mirror(): the axis, its text and its icon.
private let mirrorItems: [(CoreModel.Axis, String, OrcaIconName)] = [
    (.x, "Along X Axis", .menuMirrorX),
    (.y, "Along Y Axis", .menuMirrorY),
    (.z, "Along Z Axis", .menuMirrorZ),
]
