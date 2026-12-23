// Port of :core:ui plate/PartMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel

/// What the part menu offers for a volume selected alone (Selection::Volume),
/// from its row of the object list or on the canvas, with the conditions
/// MenuFactory enables its items by.
public struct PartMenuState: Hashable, Sendable {
    public var enabled: Bool
    /// The volume's type, which "Change type" checks and which takes a filament as a part or a modifier.
    public var type: VolumeType
    /// text_part_menu() and svg_part_menu(): the volume is embossed from a text or an SVG; nil for neither.
    public var embossed: EmbossKind?
    /// Plater::can_paste_from_clipboard(): the clipboard holds volumes to join the object.
    public var canPaste: Bool
    /// Plater::can_simplify(): the Simplify gizmo is not open already.
    public var canSimplify: Bool
    /// Plater::can_smooth_mesh() goes by the object's meshes.
    public var canSmooth: Bool
    /// Plater::can_mirror(): no part of a cut.
    public var canMirror: Bool
    /// "To parts": the volume's mesh has several shells.
    public var canSplitToParts: Bool
    /// ObjectList::can_paste_settings_into_list(): the process settings copied are a volume's.
    public var canPasteSettings: Bool
    /// append_menu_item_reload_from_disk(): Plater::can_reload_from_disk() of the volume.
    public var canReloadFromDisk: Bool
    /// Plater::can_replace_with_stl(): the volume selected alone, of no cut.
    public var canReplace: Bool
    /// append_menu_items_convert_unit(): the conversions the volume allows.
    public var conversions: [ObjectEdit]
    /// append_menu_item_change_filament(): the filaments of the plate.
    public var filaments: [MenuFilament]

    public init(
        enabled: Bool,
        type: VolumeType,
        embossed: EmbossKind?,
        canPaste: Bool,
        canSimplify: Bool,
        canSmooth: Bool,
        canMirror: Bool,
        canSplitToParts: Bool,
        canPasteSettings: Bool,
        canReloadFromDisk: Bool,
        canReplace: Bool,
        conversions: [ObjectEdit],
        filaments: [MenuFilament]
    ) {
        self.enabled = enabled
        self.type = type
        self.embossed = embossed
        self.canPaste = canPaste
        self.canSimplify = canSimplify
        self.canSmooth = canSmooth
        self.canMirror = canMirror
        self.canSplitToParts = canSplitToParts
        self.canPasteSettings = canPasteSettings
        self.canReloadFromDisk = canReloadFromDisk
        self.canReplace = canReplace
        self.conversions = conversions
        self.filaments = filaments
    }
}

/// The state of the part menu of the volume `at` of `plateObject`, picked over its copy `instance`; nil when it has no such volume.
public func partMenuState(
    _ plateObject: PlateObject,
    _ at: Int,
    _ instance: PlateInstance,
    _ enabled: Bool,
    clipboard: PlateClipboard? = nil,
    /// The Simplify gizmo is open.
    simplifying: Bool = false,
    filaments: [MenuFilament] = [],
    settingsClipboard: SettingsClipboard? = nil
) -> PartMenuState? {
    guard let part = plateObject.volumeAt(at) else { return nil }
    let pastesVolumes = if case .volumes = clipboard { true } else { false }
    return PartMenuState(
        enabled: enabled,
        type: part.type,
        embossed: part.emboss?.kind,
        canPaste: enabled && pastesVolumes,
        canSimplify: enabled && !simplifying,
        canSmooth: enabled && instance.inspection.openEdges == 0,
        canMirror: enabled && !plateObject.isCut,
        canSplitToParts: enabled && part.splittable,
        canPasteSettings: enabled && settingsClipboard?.kind == .volume,
        canReloadFromDisk: enabled && !plateObject.isCut && plateObject.reloadableVolumes().contains(at),
        canReplace: enabled && !plateObject.isCut,
        conversions: conversionsOf([part]),
        filaments: filaments
    )
}

/// What the items of the part menu do, for the volume it was opened over.
public final class PartMenuActions: @unchecked Sendable {
    /// ObjectList::rename_item(): opens the name to ask for.
    public let rename: () -> Void
    /// The Edit menu's Cut, Copy and Paste of the volume, over the copy it is picked on.
    public let cut: () -> Void
    public let copy: () -> Void
    public let paste: () -> Void
    /// append_menu_item_edit_text() and append_menu_item_edit_svg(): the volume's tool opens.
    public let editText: () -> Void
    public let editSvg: () -> Void
    /// ObjectList::del_subobject_item()
    public let delete: () -> Void
    /// The commands that change the volume's mesh (fix, smooth, split, convert units).
    public let edit: (ObjectEdit) -> Void
    /// ObjectList::simplify(): the Simplify gizmo opens on the volume.
    public let simplify: () -> Void
    public let center: () -> Void
    public let drop: () -> Void
    public let mirror: (CoreModel.Axis) -> Void
    /// ObjectList::switch_to_object_process(): the volume's own process settings are shown.
    public let editProcessSettings: () -> Void
    public let copyProcessSettings: () -> Void
    public let pasteProcessSettings: () -> Void
    /// ObjectList::set_volume_type() of "Change type": a Precise Seam modifier keeps its subtype for "Precise Seam".
    public let changeType: (VolumeType) -> Void
    /// ObjectList::set_volume_type(type, false) of the "Precise Seam Type" submenu: the subtype as picked.
    public let setPreciseSeamType: (VolumeType) -> Void
    /// Plater::reload_from_disk() of the volume.
    public let reloadFromDisk: () -> Void
    /// Opens the file to replace the volume's mesh with (Plater::replace_with_stl).
    public let replace: () -> Void
    /// ObjectList::set_extruder_for_selected_items(): the filament, 1-based; 0 for the object's.
    public let setFilament: (Int) -> Void
    /// append_menu_item_per_object_settings(): the Parameter Table opens on the volume's row; nil for none.
    public let editInParameterTable: (() -> Void)?

    public init(
        rename: @escaping () -> Void,
        cut: @escaping () -> Void,
        copy: @escaping () -> Void,
        paste: @escaping () -> Void,
        editText: @escaping () -> Void,
        editSvg: @escaping () -> Void,
        delete: @escaping () -> Void,
        edit: @escaping (ObjectEdit) -> Void,
        simplify: @escaping () -> Void,
        center: @escaping () -> Void,
        drop: @escaping () -> Void,
        mirror: @escaping (CoreModel.Axis) -> Void,
        editProcessSettings: @escaping () -> Void,
        copyProcessSettings: @escaping () -> Void,
        pasteProcessSettings: @escaping () -> Void,
        changeType: @escaping (VolumeType) -> Void,
        setPreciseSeamType: @escaping (VolumeType) -> Void,
        reloadFromDisk: @escaping () -> Void,
        replace: @escaping () -> Void,
        setFilament: @escaping (Int) -> Void,
        editInParameterTable: (() -> Void)? = nil
    ) {
        self.rename = rename
        self.cut = cut
        self.copy = copy
        self.paste = paste
        self.editText = editText
        self.editSvg = editSvg
        self.delete = delete
        self.edit = edit
        self.simplify = simplify
        self.center = center
        self.drop = drop
        self.mirror = mirror
        self.editProcessSettings = editProcessSettings
        self.copyProcessSettings = copyProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.changeType = changeType
        self.setPreciseSeamType = setPreciseSeamType
        self.reloadFromDisk = reloadFromDisk
        self.replace = replace
        self.setFilament = setFilament
        self.editInParameterTable = editInParameterTable
    }
}

/// MenuFactory::create_bbl_part_menu() and part_menu() of a volume selected
/// alone, or text_part_menu() and svg_part_menu() of one embossed from a text
/// or an SVG, with the items the app has; the object list's row of a volume
/// and the canvas (Plater::priv::on_right_click) open it.
public struct PartMenuItems: OrcaMenuComponent {
    private let state: PartMenuState
    private let actions: PartMenuActions
    private let catalog: OrcaCatalog

    public init(state: PartMenuState, actions: PartMenuActions, catalog: OrcaCatalog) {
        self.state = state
        self.actions = actions
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        let enabled = state.enabled
        RenameItem(enabled: enabled, onClick: actions.rename, catalog: catalog)
        // MenuFactory::text_part_menu() and svg_part_menu() of a volume embossed
        // from a text or an SVG: its tool, and fewer edits of its mesh.
        let embossed = state.embossed
        // The Edit menu for the volume, over the copy it is picked on; the
        // object's own mesh cannot be cut out of it yet.
        ClipboardItems(enabled: enabled, canPaste: state.canPaste, cut: actions.cut, copy: actions.copy, paste: actions.paste, catalog: catalog)
        OrcaMenuSeparator()
        if let embossed {
            OrcaMenuItem(
                catalog.translate(embossed == .text ? "Edit text" : "Edit SVG"),
                onClick: embossed == .text ? actions.editText : actions.editSvg,
                enabled: enabled
            )
        }
        // ObjectList::del_subobject_item(), the object's own mesh too.
        OrcaMenuItem(CoreUIStrings.objectMenuDelete, onClick: actions.delete, enabled: enabled)
        // MenuFactory::create_bbl_part_menu(), with the items the app has.
        OrcaMenuItem(catalog.translate("Fix Model"), onClick: { actions.edit(.fix) }, enabled: enabled)
        OrcaMenuItem(catalog.translate("Simplify Model"), onClick: actions.simplify, enabled: state.canSimplify)
        // Plater::can_smooth_mesh() goes by the object's meshes.
        if embossed == nil { SmoothMeshItem(enabled: state.canSmooth, onClick: { actions.edit(.smoothMesh) }, catalog: catalog) }
        // append_menu_item_center(), append_menu_item_drop() and append_menu_items_mirror() of the volume;
        // text_part_menu() has no Drop, and svg_part_menu() neither Center nor Drop.
        if embossed != .svg { OrcaMenuItem(catalog.translate("Center"), onClick: actions.center, enabled: enabled) }
        if embossed == nil { OrcaMenuItem(catalog.translate("Drop"), onClick: actions.drop, enabled: enabled) }
        MirrorSubmenu(enabled: state.canMirror, onMirror: { axis in actions.mirror(axis) }, catalog: catalog)
        // can_split(true): ObjectList::is_splittable(true) refuses a volume, which turns the submenu off.
        if embossed == nil {
            OrcaSubmenu(catalog.translate("Split"), enabled: false) {
                // ObjectList::is_splittable(true) refuses a volume.
                OrcaMenuItem(catalog.translate("To Objects"), onClick: {}, enabled: false)
                OrcaMenuItem(catalog.translate("To Parts"), onClick: { actions.edit(.splitToParts) }, enabled: state.canSplitToParts)
            }
        }
        // MenuFactory::part_menu() appends the conversions of the volume.
        OrcaMenuSeparator()
        ProcessSettingsItems(
            enabled: enabled,
            canPaste: state.canPasteSettings,
            edit: actions.editProcessSettings,
            copy: actions.copyProcessSettings,
            paste: actions.pasteProcessSettings,
            catalog: catalog
        )
        // append_menu_item_change_type(): the kinds of volume, the volume's checked;
        // a text or an SVG is no support blocker or enforcer, nor a Precise Seam modifier.
        OrcaSubmenu(catalog.translate("Change Type"), enabled: enabled) {
            for (type, label) in volumeTypes {
                OrcaMenuCheckItem(
                    catalog.translate(label),
                    checked: changeTypeChecked(type, [state.type]),
                    onClick: { actions.changeType(type) },
                    enabled: enabled && !(refusedByEmboss(type) && embossed != nil)
                )
            }
        }
        // MenuFactory::part_menu() appends append_menu_item_precise_seam_submenu(),
        // which stands right after "Change Type" for a Precise Seam modifier.
        if state.type.isPreciseSeam {
            PreciseSeamTypeSubmenu(types: [state.type], enabled: enabled, onPick: { type in actions.setPreciseSeamType(type) }, catalog: catalog)
        }
        // append_menu_item_reload_from_disk(): Plater::can_reload_from_disk() of the volume, which
        // text_part_menu() and svg_part_menu() do not offer.
        if embossed == nil { OrcaMenuItem(catalog.translate("Reload from disk"), onClick: actions.reloadFromDisk, enabled: state.canReloadFromDisk) }
        // Plater::can_replace_with_stl(): the volume is selected alone, of no cut.
        if embossed == nil { OrcaMenuItem(catalog.translate("Replace 3D file") + dots, onClick: actions.replace, enabled: state.canReplace) }
        if embossed == nil {
            for conversion in state.conversions {
                OrcaMenuItem(catalog.translate(conversionName(conversion)), onClick: { actions.edit(conversion) }, enabled: enabled)
            }
        }
        // MenuFactory::part_menu(): a part of the model or a modifier takes a
        // filament; a modifier may follow its object's ("Default").
        if state.type == .part || state.type == .modifier {
            ChangeFilamentItem(
                filaments: state.filaments,
                withDefault: state.type == .modifier,
                enabled: enabled,
                onPick: { filament in actions.setFilament(filament) },
                catalog: catalog
            )
        }
        // part_menu(), text_part_menu() and svg_part_menu() append it last; it
        // takes Selection::is_single_volume(), a part of the model alone, as any
        // other volume selected alone is is_single_modifier().
        if let editInParameterTable = actions.editInParameterTable {
            ParameterTableItem(enabled: enabled && state.type == .part, onClick: editInParameterTable, catalog: catalog)
        }
    }
}

/// The types "Change type" offers, with their texts (MenuFactory::append_menu_item_change_type);
/// its single "Precise Seam" entry is a Seam Center, which a Precise Seam modifier
/// changed to it does not take (set_volume_type()'s preserve_ps_subtype).
internal let volumeTypes: [(VolumeType, String)] = [
    (.part, "Part"),
    (.negative, "Negative Part"),
    (.modifier, "Modifier"),
    (.supportBlocker, "Support Blocker"),
    (.supportEnforcer, "Support Enforcer"),
    (.preciseSeamCenter, "Precise Seam"),
]

/// append_menu_item_change_type()'s check mark: a type some selected volume has;
/// "Precise Seam" stands for all six subtypes, so any of them checks it.
internal func changeTypeChecked(_ type: VolumeType, _ selected: Set<VolumeType>) -> Bool {
    type == .preciseSeamCenter ? selected.contains { $0.isPreciseSeam } : selected.contains(type)
}

/// A type no text or SVG takes (append_menu_item_change_type() turns it off): a support blocker or enforcer, or a Precise Seam modifier.
internal func refusedByEmboss(_ type: VolumeType) -> Bool {
    type == .supportBlocker || type == .supportEnforcer || type.isPreciseSeam
}

/// The subtypes of append_menu_item_precise_seam_submenu() (PS_TYPES), in its
/// order, with their texts, which also name the modes in the slicing warnings.
internal let preciseSeamTypes: [(VolumeType, String)] = [
    (.preciseSeamCenter, "Seam Center"),
    (.preciseSeamLeft, "Seam Left"),
    (.preciseSeamRight, "Seam Right"),
    (.preciseSeamEnforced, "Seam Enforced"),
    (.preciseSeamBlocked, "Seam Blocked"),
    (.preciseSeamNeutral, "Seam Neutral"),
]

/// MenuFactory::append_menu_item_precise_seam_submenu(), which a selection of
/// Precise Seam modifiers alone has: every subtype, each checked while a
/// selected volume has it, and the one picked goes to all of them.
internal struct PreciseSeamTypeSubmenu: OrcaMenuComponent {
    let types: Set<VolumeType>
    let enabled: Bool
    let onPick: (VolumeType) -> Void
    let catalog: OrcaCatalog

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        OrcaSubmenu(catalog.translate("Precise Seam Type"), enabled: enabled) {
            for (type, label) in preciseSeamTypes {
                OrcaMenuCheckItem(catalog.translate(label), checked: types.contains(type), onClick: { onPick(type) }, enabled: enabled)
            }
        }
    }
}
