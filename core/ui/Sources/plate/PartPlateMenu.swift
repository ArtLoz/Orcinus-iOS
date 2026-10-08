// Port of :core:ui plate/PartPlateMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel

/// What the menu of a plate shows: the plate at `index`, whether it is the
/// current plate the items act on (`current`, false while the plate cannot be
/// changed), whether a copy stands on it (`occupied`, PartPlate::get_objects),
/// and whether it is `locked`; `deletable` for Plater::can_delete_plate(),
/// `anyObjects` for "Select All Plates", and `enabled` while the plate can be
/// changed.
public struct PartPlateMenuState: Hashable, Sendable {
    public var index: Int
    public var current: Bool
    public var occupied: Bool
    public var locked: Bool
    public var deletable: Bool
    public var anyObjects: Bool
    public var enabled: Bool

    public init(index: Int, current: Bool, occupied: Bool, locked: Bool, deletable: Bool, anyObjects: Bool, enabled: Bool) {
        self.index = index
        self.current = current
        self.occupied = occupied
        self.locked = locked
        self.deletable = deletable
        self.anyObjects = anyObjects
        self.enabled = enabled
    }
}

/// What the items of a plate's menu do; the plate's items act on the current plate.
public final class PartPlateMenuActions: @unchecked Sendable {
    public let selectPlateObjects: () -> Void
    public let selectAllPlates: () -> Void
    public let deletePlateObjects: () -> Void
    public let arrangePlate: (Int) -> Void
    public let reloadAll: () -> Void
    public let orientPlate: (Int) -> Void
    public let deletePlate: (Int) -> Void
    public let addPrimitive: (_ shape: String, _ name: String) -> Void
    public let addHandyModel: (HandyModel) -> Void
    public let addModels: () -> Void
    public let replaceAllOnPlate: (Int) -> Void
    public let lockPlate: (Int) -> Void
    /// "Edit Plate Name": the caller asks for the name.
    public let rename: (Int) -> Void
    /// The text and SVG of "Add Primitive" (append_submenu_add_generic()); nil where none is placed.
    public let addText: (() -> Void)?
    public let addSvg: (() -> Void)?

    public init(
        selectPlateObjects: @escaping () -> Void,
        selectAllPlates: @escaping () -> Void,
        deletePlateObjects: @escaping () -> Void,
        arrangePlate: @escaping (Int) -> Void,
        reloadAll: @escaping () -> Void,
        orientPlate: @escaping (Int) -> Void,
        deletePlate: @escaping (Int) -> Void,
        addPrimitive: @escaping (_ shape: String, _ name: String) -> Void,
        addHandyModel: @escaping (HandyModel) -> Void,
        addModels: @escaping () -> Void,
        replaceAllOnPlate: @escaping (Int) -> Void,
        lockPlate: @escaping (Int) -> Void,
        rename: @escaping (Int) -> Void,
        addText: (() -> Void)? = nil,
        addSvg: (() -> Void)? = nil
    ) {
        self.selectPlateObjects = selectPlateObjects
        self.selectAllPlates = selectAllPlates
        self.deletePlateObjects = deletePlateObjects
        self.arrangePlate = arrangePlate
        self.reloadAll = reloadAll
        self.orientPlate = orientPlate
        self.deletePlate = deletePlate
        self.addPrimitive = addPrimitive
        self.addHandyModel = addHandyModel
        self.addModels = addModels
        self.replaceAllOnPlate = replaceAllOnPlate
        self.lockPlate = lockPlate
        self.rename = rename
        self.addText = addText
        self.addSvg = addSvg
    }
}

/// The menu of a plate, which the object list's plate item and a finger held on
/// a plate in the 3D view open (MenuFactory::create_plate_menu() and the lock
/// and name items plate_menu() adds). Its items act on the current plate, which
/// the plate is while the menu is open; the ones that need objects need a copy
/// on the plate. Arranging and orienting a locked plate only tells the desktop
/// user that it is locked, so here they are not offered.
public struct PartPlateMenuItems: OrcaMenuComponent {
    private let state: PartPlateMenuState
    private let actions: PartPlateMenuActions
    private let catalog: OrcaCatalog

    public init(state: PartPlateMenuState, actions: PartPlateMenuActions, catalog: OrcaCatalog) {
        self.state = state
        self.actions = actions
        self.catalog = catalog
    }

    private func item(_ text: String, _ isEnabled: Bool, _ action: @escaping () -> Void) -> OrcaMenuItem {
        OrcaMenuItem(text, onClick: action, enabled: isEnabled)
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        let index = state.index
        let current = state.current
        item(catalog.translate("Select All"), current && state.occupied, actions.selectPlateObjects)
        item(catalog.translate("Select All Plates"), state.enabled && state.anyObjects, actions.selectAllPlates)
        item(catalog.translate("Delete All"), current && state.occupied, actions.deletePlateObjects)
        item(catalog.translate("Arrange"), current && state.occupied && !state.locked) { actions.arrangePlate(index) }
        item(catalog.translate("Reload All"), current && state.occupied, actions.reloadAll)
        item(catalog.translate("Auto Rotate"), current && state.occupied && !state.locked) { actions.orientPlate(index) }
        item(catalog.translate("Delete Plate"), current && state.deletable) { actions.deletePlate(index) }
        OrcaMenuSeparator()
        AddObjectItems(
            enabled: state.enabled,
            addPrimitive: actions.addPrimitive,
            addHandyModel: actions.addHandyModel,
            addModels: actions.addModels,
            addText: actions.addText,
            addSvg: actions.addSvg,
            catalog: catalog
        )
        item(catalog.translate("Replace all with 3D files") + "...", current) { actions.replaceAllOnPlate(index) }
        item(catalog.translate(state.locked ? "Unlock" : "Lock"), current) { actions.lockPlate(index) }
        item(catalog.translate("Edit Plate Name"), current) { actions.rename(index) }
    }
}
