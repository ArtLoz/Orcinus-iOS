// Port of :core:ui plate/SelectionMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Foundation

/// What MenuFactory::multi_selection_menu() offers for several objects, whole or by some copies.
public struct SelectionMenuState: Hashable, Sendable {
    public var enabled: Bool
    /// ObjectList::can_merge_to_multipart_object(): no part of a cut is selected, or "Assemble" is not offered.
    public var canAssemble: Bool
    /// append_menu_item_center(): the selection's box is not centred on the plate.
    public var canCenter: Bool
    /// append_menu_item_drop(): the selection's box does not stand on the plate.
    public var canDrop: Bool
    public var canPaste: Bool
    /// append_menu_item_set_printable(): every picked copy prints, an object's row standing for its first copy.
    public var printable: Bool
    /// Selection::get_auto_drop(): every copy of the selection drops automatically.
    public var autoDrop: Bool
    public var canPasteSettings: Bool
    /// append_menu_item_per_object_process(): "Edit Process Settings" takes no mixed selection (Selection::is_mixed()).
    public var canEditProcess: Bool
    /// append_menu_items_convert_unit(): the conversions every selected volume allows.
    public var conversions: [ObjectEdit]
    /// Plater::priv::can_replace_all_with_stl(): no part of a cut is selected.
    public var canReplaceAll: Bool
    public var filaments: [MenuFilament]

    public init(
        enabled: Bool,
        canAssemble: Bool,
        canCenter: Bool,
        canDrop: Bool,
        canPaste: Bool,
        printable: Bool,
        autoDrop: Bool,
        canPasteSettings: Bool,
        canEditProcess: Bool,
        conversions: [ObjectEdit],
        canReplaceAll: Bool,
        filaments: [MenuFilament]
    ) {
        self.enabled = enabled
        self.canAssemble = canAssemble
        self.canCenter = canCenter
        self.canDrop = canDrop
        self.canPaste = canPaste
        self.printable = printable
        self.autoDrop = autoDrop
        self.canPasteSettings = canPasteSettings
        self.canEditProcess = canEditProcess
        self.conversions = conversions
        self.canReplaceAll = canReplaceAll
        self.filaments = filaments
    }
}

extension PlateState {
    /// The selection holds several objects, whole or by some copies, which the multi-selection menu is for.
    public func selectsSeveralObjects() -> Bool { selectedObjectMeshes().count > 1 }
}

public func selectionMenuState(
    _ state: PlateState,
    _ enabled: Bool,
    _ clipboard: PlateClipboard?,
    _ settingsClipboard: SettingsClipboard?,
    _ filaments: [MenuFilament]
) -> SelectionMenuState {
    let box = state.selectionBox()
    let center = state.plateCenter()
    let meshes = Set(state.selectedObjectMeshes())
    let objects = state.objects.filter { meshes.contains($0.mesh) }
    let picked = state.selectedInstances.compactMap { id in state.objects.first { $0.mesh == id.mesh }?.instances.getOrNull(id.instance) }
    let cut = objects.contains { $0.isCut }
    return SelectionMenuState(
        enabled: enabled,
        canAssemble: !cut,
        canCenter: enabled && box != nil && center != nil && (box!.centerX != center!.x || box!.centerY != center!.y),
        // SINKING_Z_THRESHOLD
        canDrop: enabled && box != nil && abs(box!.minZ) > sinkingZThreshold,
        canPaste: enabled && clipboard != nil,
        printable: picked.allSatisfy { $0.printable },
        // Selection::get_auto_drop(): every copy of every selected object.
        autoDrop: objects.allSatisfy { plateObject in plateObject.instances.allSatisfy { $0.autoDrop } },
        // ObjectList::can_paste_settings_into_list(): settings of objects for the objects.
        canPasteSettings: enabled && settingsClipboard?.kind == .object,
        canEditProcess: enabled && !state.selectsMixed(),
        conversions: conversionsOf(objects.flatMap { plateObject -> [ObjectPart] in
            let volumes = (0...plateObject.parts.count).compactMap { plateObject.volumeAt($0) }
            return volumes.isEmpty ? [plateObject.ownVolume()] : volumes
        }),
        canReplaceAll: enabled && !cut,
        filaments: filaments.count > 1 ? filaments : []
    )
}

/// What the items of the multi-selection menu do to the selected objects.
public final class SelectionMenuActions: @unchecked Sendable {
    public let cut: () -> Void
    public let copy: () -> Void
    public let paste: () -> Void
    /// "Assemble", "Fix model" and the conversions of units, which change the meshes of the selected objects.
    public let edit: (ObjectEdit) -> Void
    public let center: () -> Void
    public let drop: () -> Void
    public let delete: () -> Void
    public let setPrintable: (Bool) -> Void
    public let setAutoDrop: (Bool) -> Void
    /// ObjectList::switch_to_object_process(): the settings of the selected objects are shown.
    public let editProcessSettings: () -> Void
    public let pasteProcessSettings: () -> Void
    /// The filament of every selected object, 1-based.
    public let setFilament: (Int) -> Void
    /// Opens the folder "Replace all with 3D files" takes the files of the selected objects from.
    public let replaceAll: () -> Void
    /// Opens where the selection is exported to: one file, or a file each with `multi`.
    public let export: (_ format: MeshFormat, _ multi: Bool) -> Void

    public init(
        cut: @escaping () -> Void,
        copy: @escaping () -> Void,
        paste: @escaping () -> Void,
        edit: @escaping (ObjectEdit) -> Void,
        center: @escaping () -> Void,
        drop: @escaping () -> Void,
        delete: @escaping () -> Void,
        setPrintable: @escaping (Bool) -> Void,
        setAutoDrop: @escaping (Bool) -> Void,
        editProcessSettings: @escaping () -> Void,
        pasteProcessSettings: @escaping () -> Void,
        setFilament: @escaping (Int) -> Void,
        replaceAll: @escaping () -> Void,
        export: @escaping (_ format: MeshFormat, _ multi: Bool) -> Void
    ) {
        self.cut = cut
        self.copy = copy
        self.paste = paste
        self.edit = edit
        self.center = center
        self.drop = drop
        self.delete = delete
        self.setPrintable = setPrintable
        self.setAutoDrop = setAutoDrop
        self.editProcessSettings = editProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.setFilament = setFilament
        self.replaceAll = replaceAll
        self.export = export
    }
}

/// MenuFactory::multi_selection_menu() for objects, in its order, after the
/// Edit menu's Cut, Copy and Paste as the object menu offers them.
public struct SelectionMenuItems: OrcaMenuComponent {
    private let state: SelectionMenuState
    private let actions: SelectionMenuActions
    private let onClone: (() -> Void)?
    private let catalog: OrcaCatalog

    public init(
        state: SelectionMenuState,
        actions: SelectionMenuActions,
        /// The Edit menu's "Clone selected", which a phone offers with Cut, Copy and Paste; nil where the menu opens no clone dialog.
        onClone: (() -> Void)? = nil,
        catalog: OrcaCatalog
    ) {
        self.state = state
        self.actions = actions
        self.onClone = onClone
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        ClipboardItems(enabled: state.enabled, canPaste: state.canPaste, cut: actions.cut, copy: actions.copy, paste: actions.paste, catalog: catalog)
        if let onClone { OrcaMenuItem(catalog.translate("Clone Selected"), onClick: onClone, enabled: state.enabled) }
        OrcaMenuSeparator()
        // append_menu_item_merge_to_multipart_object() only while it can merge.
        if state.canAssemble { OrcaMenuItem(catalog.translate("Assemble"), onClick: { actions.edit(.assemble) }, enabled: state.enabled) }
        OrcaMenuItem(catalog.translate("Center"), onClick: actions.center, enabled: state.canCenter)
        OrcaMenuItem(catalog.translate("Drop"), onClick: actions.drop, enabled: state.canDrop)
        // append_menu_item_fix_through_cgal(): FIX_THROUGH_CGAL_ALWAYS.
        OrcaMenuItem(catalog.translate("Fix Model"), onClick: { actions.edit(.fix) }, enabled: state.enabled)
        OrcaMenuItem(CoreUIStrings.objectMenuDelete, onClick: actions.delete, enabled: state.enabled)
        OrcaMenuSeparator()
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
        // append_menu_item_per_object_process(): Copy takes a single item, so it waits here.
        OrcaMenuItem(catalog.translate("Edit Process Settings"), onClick: actions.editProcessSettings, enabled: state.canEditProcess)
        OrcaMenuItem(catalog.translate("Copy Process Settings"), onClick: {}, enabled: false)
        OrcaMenuItem(catalog.translate("Paste Process Settings"), onClick: actions.pasteProcessSettings, enabled: state.canPasteSettings)
        OrcaMenuSeparator()
        for conversion in state.conversions {
            OrcaMenuItem(catalog.translate(conversionName(conversion)), onClick: { actions.edit(conversion) }, enabled: state.enabled)
        }
        OrcaMenuItem(catalog.translate("Replace all with 3D files") + dots, onClick: actions.replaceAll, enabled: state.canReplaceAll)
        ChangeFilamentItem(filaments: state.filaments, withDefault: false, enabled: state.enabled, onPick: { filament in actions.setFilament(filament) }, catalog: catalog)
        OrcaMenuSeparator()
        // append_menu_item_export_stl(menu, true) and append_menu_item_export_drc(menu, true)
        OrcaMenuItem(catalog.translate("Export as one STL") + dots, onClick: { actions.export(.stl, false) }, enabled: state.enabled)
        OrcaMenuItem(catalog.translate("Export as STLs") + dots, onClick: { actions.export(.stl, true) }, enabled: state.enabled)
        OrcaMenuItem(catalog.translate("Export as one DRC") + dots, onClick: { actions.export(.drc, false) }, enabled: state.enabled)
        OrcaMenuItem(catalog.translate("Export as DRCs") + dots, onClick: { actions.export(.drc, true) }, enabled: state.enabled)
    }
}

private let sinkingZThreshold = 0.001
