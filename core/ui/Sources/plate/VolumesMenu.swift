// Port of :core:ui plate/VolumesMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel

/// What MenuFactory::multi_selection_menu() offers while the selection is
/// several volumes of one object (its multi_volume branch), with the
/// conditions it enables its items by.
public struct VolumesMenuState: Hashable, Sendable {
    public var enabled: Bool
    /// append_menu_item_change_type(): a type is checked while a selected volume has it.
    public var types: Set<VolumeType>
    /// A text or an SVG is selected, which is no support blocker or enforcer, nor a Precise Seam modifier.
    public var embossed: Bool
    /// ObjectList::can_paste_settings_into_list(): the process settings copied are a volume's.
    public var canPasteSettings: Bool
    /// append_menu_items_convert_unit(): the conversions every selected volume allows.
    public var conversions: [ObjectEdit]
    /// Plater::priv::can_replace_all_with_stl(): the object is no part of a cut.
    public var canReplaceAll: Bool
    /// append_menu_item_change_filament(): "Default" while a modifier is selected.
    public var withDefaultFilament: Bool
    public var filaments: [MenuFilament]

    public init(
        enabled: Bool,
        types: Set<VolumeType>,
        embossed: Bool,
        canPasteSettings: Bool,
        conversions: [ObjectEdit] = [],
        canReplaceAll: Bool = false,
        withDefaultFilament: Bool,
        filaments: [MenuFilament]
    ) {
        self.enabled = enabled
        self.types = types
        self.embossed = embossed
        self.canPasteSettings = canPasteSettings
        self.conversions = conversions
        self.canReplaceAll = canReplaceAll
        self.withDefaultFilament = withDefaultFilament
        self.filaments = filaments
    }
}

/// The menu's state for the volumes `volumes` (ObjectPartId.index) of `plateObject`.
public func volumesMenuState(
    _ plateObject: PlateObject,
    _ volumes: [Int],
    _ enabled: Bool,
    filaments: [MenuFilament] = [],
    settingsClipboard: SettingsClipboard? = nil
) -> VolumesMenuState {
    let parts = volumes.compactMap { plateObject.volumeAt($0) }
    return VolumesMenuState(
        enabled: enabled,
        types: Set(parts.map { $0.type }),
        embossed: parts.contains { $0.emboss != nil },
        canPasteSettings: enabled && settingsClipboard?.kind == .volume,
        conversions: conversionsOf(parts),
        canReplaceAll: enabled && !plateObject.isCut,
        withDefaultFilament: parts.contains { $0.type == .modifier },
        filaments: filaments
    )
}

/// What the items of the menu do to the selected volumes.
public final class VolumesMenuActions: @unchecked Sendable {
    /// Selection::center() and drop() of the volumes' box, over the copy the list picks them on.
    public let center: () -> Void
    public let drop: () -> Void
    /// Selection::erase() of the volumes (Plater::remove_selected()).
    public let delete: () -> Void
    /// "Fix model" and the conversions of units of the volumes.
    public let edit: (ObjectEdit) -> Void
    /// Opens the folder "Replace all with 3D files" takes the files of the volumes from.
    public let replaceAll: () -> Void
    /// ObjectList::switch_to_object_process(): the settings of the volumes are shown.
    public let editProcessSettings: () -> Void
    public let pasteProcessSettings: () -> Void
    /// ObjectList::set_volume_type() of the volumes: the Precise Seam modifiers keep their subtypes for "Precise Seam".
    public let changeType: (VolumeType) -> Void
    /// ObjectList::set_volume_type(type, false) of the "Precise Seam Type" submenu: the subtype as picked, for every volume.
    public let setPreciseSeamType: (VolumeType) -> Void
    /// ObjectList::set_extruder_for_selected_items(): the filament, 1-based; 0 for "Default".
    public let setFilament: (Int) -> Void

    public init(
        center: @escaping () -> Void = {},
        drop: @escaping () -> Void = {},
        delete: @escaping () -> Void,
        edit: @escaping (ObjectEdit) -> Void = { _ in },
        replaceAll: @escaping () -> Void = {},
        editProcessSettings: @escaping () -> Void,
        pasteProcessSettings: @escaping () -> Void,
        changeType: @escaping (VolumeType) -> Void,
        setPreciseSeamType: @escaping (VolumeType) -> Void,
        setFilament: @escaping (Int) -> Void
    ) {
        self.center = center
        self.drop = drop
        self.delete = delete
        self.edit = edit
        self.replaceAll = replaceAll
        self.editProcessSettings = editProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.changeType = changeType
        self.setPreciseSeamType = setPreciseSeamType
        self.setFilament = setFilament
    }
}

/// MenuFactory::multi_selection_menu() of several volumes of one object, in
/// its order, with the items the app has for them.
public struct VolumesMenuItems: OrcaMenuComponent {
    private let state: VolumesMenuState
    private let actions: VolumesMenuActions
    private let catalog: OrcaCatalog

    public init(state: VolumesMenuState, actions: VolumesMenuActions, catalog: OrcaCatalog) {
        self.state = state
        self.actions = actions
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        let enabled = state.enabled
        // append_menu_item_center() and append_menu_item_drop(), which the 3D view's selection enables.
        OrcaMenuItem(catalog.translate("Center"), onClick: actions.center, enabled: enabled)
        OrcaMenuItem(catalog.translate("Drop"), onClick: actions.drop, enabled: enabled)
        // append_menu_item_fix_through_cgal(): FIX_THROUGH_CGAL_ALWAYS.
        OrcaMenuItem(catalog.translate("Fix Model"), onClick: { actions.edit(.fix) }, enabled: enabled)
        OrcaMenuItem(CoreUIStrings.objectMenuDelete, onClick: actions.delete, enabled: enabled)
        for conversion in state.conversions {
            OrcaMenuItem(catalog.translate(conversionName(conversion)), onClick: { actions.edit(conversion) }, enabled: enabled)
        }
        OrcaMenuItem(catalog.translate("Replace all with 3D files") + dots, onClick: actions.replaceAll, enabled: state.canReplaceAll)
        // can_split(): ObjectList::is_splittable() takes a single item, so both are off.
        OrcaSubmenu(catalog.translate("Split"), enabled: false) {
            OrcaMenuItem(catalog.translate("To Objects"), onClick: {}, enabled: false)
            OrcaMenuItem(catalog.translate("To Parts"), onClick: {}, enabled: false)
        }
        // append_menu_item_per_object_process(): Edit takes is_multiple_volume(), Copy a single item.
        OrcaMenuItem(catalog.translate("Edit Process Settings"), onClick: actions.editProcessSettings, enabled: enabled)
        OrcaMenuItem(catalog.translate("Copy Process Settings"), onClick: {}, enabled: false)
        OrcaMenuItem(catalog.translate("Paste Process Settings"), onClick: actions.pasteProcessSettings, enabled: state.canPasteSettings)
        OrcaMenuSeparator()
        OrcaSubmenu(catalog.translate("Change Type"), enabled: enabled) {
            for (type, label) in volumeTypes {
                OrcaMenuCheckItem(
                    catalog.translate(label),
                    checked: changeTypeChecked(type, state.types),
                    onClick: { actions.changeType(type) },
                    enabled: enabled && !(refusedByEmboss(type) && state.embossed)
                )
            }
        }
        // append_menu_item_precise_seam_submenu() right after "Change Type", when
        // every selected volume is a Precise Seam modifier.
        if !state.types.isEmpty && state.types.allSatisfy({ $0.isPreciseSeam }) {
            PreciseSeamTypeSubmenu(types: state.types, enabled: enabled, onPick: { type in actions.setPreciseSeamType(type) }, catalog: catalog)
        }
        // multi_selection_menu() appends "Change Filament" twice; the second call
        // takes away the first one's item, so it stands once, here at the end.
        ChangeFilamentItem(
            filaments: state.filaments,
            withDefault: state.withDefaultFilament,
            enabled: enabled,
            onPick: { filament in actions.setFilament(filament) },
            catalog: catalog
        )
    }
}

