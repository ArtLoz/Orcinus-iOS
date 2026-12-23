// Port of :feature:sidebar ObjectList.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// What the object list asks of the app, as OrcaSlicer's object list does of the plater.
final class ObjectListActions: @unchecked Sendable {
    /// The multi-selection menu's items, which the row of a selected object offers while several are selected.
    let selection: SelectionMenuActions?
    /// The multi-selection menu's items, which the row of a selected volume offers while several of its object are selected.
    let volumes: VolumesMenuActions?
    /// The row was picked: the plate, or a copy of one of its objects
    /// (GLCanvas3D's Selection). While several are being picked the copy joins
    /// the selection or leaves it.
    let select: (PlateInstanceId?, _ add: Bool) -> Void
    /// The row of a copy alone, which its menu and its settings row need.
    let selectAlone: (PlateInstanceId?) -> Void
    /// The settings row was picked: the item's settings are shown.
    let selectSettings: (PlateInstanceId?) -> Void
    /// ObjectList::toggle_printable_state().
    let setPrintable: (PlateInstanceId, Bool) -> Void
    /// ObjectList::toggle_auto_drop().
    let setAutoDrop: (PlateInstanceId, Bool) -> Void
    /// ObjectList::toggle_auto_drop() of an object's row: every copy.
    let setWholeObjectAutoDrop: (ScenePath, Bool) -> Void
    /// Plater::increase_instances(), decrease_instances() and set_number_of_copies().
    let addInstance: (ScenePath) -> Void
    let removeInstance: (ScenePath) -> Void
    let setNumberOfInstances: (ScenePath, Int) -> Void
    /// Selection::erase() of one copy of an object.
    let removeCopy: (PlateInstanceId) -> Void
    /// Plater::fill_bed_with_instances() of an object.
    let fillBed: (ScenePath) -> Void
    /// ObjectList::split_instances() of those copies of an object.
    let setAsIndividual: (ScenePath, Set<Int>) -> Void
    /// MenuFactory::instance_menu() over a copy: split_instances() of the selected copies of its object, or of the copy alone.
    let setAsIndividualOver: (PlateInstanceId) -> Void
    /// The clone dialog's OK for the whole object.
    let clone: (ScenePath, _ count: Int, _ arrange: Bool) -> Void
    /// Cut and Copy of copies of objects, or of volumes of an object over a copy; Paste over a copy.
    let copyObjects: (LinkedHashSet<PlateInstanceId>, _ cut: Bool) -> Void
    let copyVolumes: (PlateInstanceId, Set<Int>, _ cut: Bool) -> Void
    let paste: (PlateInstanceId) -> Void
    /// The object menu's Center, Drop and Mirror of a copy.
    let manipulate: (PlateInstanceId, Manipulation) -> Void
    /// ObjectList::rename_item() of an object and of a volume.
    let rename: (ScenePath, String) -> Void
    let renamePart: (ObjectPartId, String) -> Void
    /// The commands that change the meshes of an object, or of its volume at an index.
    let editObject: (ScenePath, ObjectEdit, Int?) -> Void
    /// ObjectList::load_generic_subobject(): a shape joins the object.
    let addPart: (ScenePath, _ shape: String, _ type: VolumeType, _ name: String) -> Void
    /// ObjectList::load_subobject(): opens the file picker for volumes of the kind.
    let loadPart: (ScenePath, VolumeType) -> Void
    /// ObjectList::del_subobject_item(): the part leaves the object.
    let removePart: (ObjectPartId) -> Void
    /// ObjectList::part_selection_changed(): the parameter panel edits the part.
    let selectPart: (ObjectPartId?) -> Void
    /// A row picked while several items are being picked, as a Ctrl-click
    /// (ObjectList::fix_multiselection_conflicts()): a copy's row (`copyRow`)
    /// or its object's, a volume's, a height range's.
    let pickCopy: (PlateInstanceId, _ copyRow: Bool) -> Void
    let pickPart: (ObjectPartId) -> Void
    let pickRange: (LayerRangeId) -> Void
    let selectPartSettings: (ObjectPartId) -> Void
    /// ObjectList::layers_editing() and add_layer_range_after_current().
    let addRange: (ScenePath, _ after: LayerRangeId?) -> Void
    let removeRange: (LayerRangeId) -> Void
    /// ObjectList::remove() of the selected ranges, and del_layers_from_object() of the "Layers" row.
    let removeSelectedRanges: () -> Void
    let removeAllRanges: (ScenePath) -> Void
    let selectRange: (LayerRangeId?) -> Void
    let selectRangeSettings: (LayerRangeId) -> Void
    /// The settings icon of a row (ObjectList's colEditing): the item's own
    /// settings are reset (TabPrintModel / TabPrintLayer / TabPrintPlate::reset_model_config())
    /// on the tab of [PresetKind] the row's item is opened in first.
    let resetSettings: (PresetKind) -> Void
    /// ObjectList::edit_layer_range(): the range spans other heights.
    let editRange: (LayerRangeId, _ bottom: Double, _ top: Double) -> Void
    /// The "Cut connectors" item: picked (its connectors selected), deleted, given a filament.
    let selectConnectors: (PlateInstanceId) -> Void
    let deleteConnectors: (ScenePath) -> Void
    let setConnectorsExtruder: (ScenePath, Int) -> Void
    /// ObjectList::set_extruder_for_selected_items(): the item prints with that filament.
    let setObjectExtruder: (ScenePath, Int) -> Void
    let setPartExtruder: (ObjectPartId, Int) -> Void
    let setRangeExtruder: (LayerRangeId, Int) -> Void
    /// Plater::remove_selected().
    let delete: (ScenePath) -> Void
    /// ObjectList::toggle_printable_state() of an object's row: every copy of it, as one step.
    let setObjectPrintable: (ScenePath, Bool) -> Void
    /// The object menu's Flush Options.
    let toggleFlushOption: (ScenePath, FlushOption) -> Void
    /// switch_to_object_process(), copy_settings_to_clipboard() and paste_settings_into_list() of an item.
    let editProcessSettings: (SettingsItem) -> Void
    let copyProcessSettings: (SettingsItem) -> Void
    /// "Edit in Parameter Table" of an item (Plater::PopupObjectTableBySelection): the table opens on its row.
    let editInParameterTable: (SettingsItem) -> Void
    /// ObjectList::can_drop() of an object onto another, and ObjectList::OnDrop() of an object and of a volume.
    let canMoveObject: (_ from: ScenePath, _ to: ScenePath) -> Bool
    let moveObject: (_ from: ScenePath, _ to: ScenePath) -> Void
    let moveVolume: (ScenePath, _ from: Int, _ to: Int) -> Void
    /// LayerRangeEditor's wxEVT_SET_FOCUS: a field of the selected range takes the focus.
    let focusRangeField: (LayerRangeEditor) -> Void
    /// ObjectList::copy_layers_to_clipboard() of a range row, of the selected ones, and of the "Layers" row.
    let copyRange: (LayerRangeId) -> Void
    let copySelectedRanges: () -> Void
    let copyRanges: (ScenePath) -> Void
    let pasteProcessSettings: (SettingsItem) -> Void
    /// Opens the document picker for the new mesh of a volume of an object (Plater::replace_with_stl).
    let replaceVolume: (PlateInstanceId, _ volume: Int) -> Void
    /// Opens the folder picker whose files replace the volumes of an object (Plater::replace_all_with_stl).
    let replaceAllVolumes: (PlateInstanceId) -> Void
    /// Plater::reload_from_disk() of the object's volumes, or of its volume at an index.
    let reloadFromDisk: (ScenePath, _ volume: Int?) -> Void
    /// The plate menu's "Reload All" (Plater::reload_all_from_disk()).
    let reloadAll: () -> Void
    /// Opens where an object is exported to (Plater::export_stl), suggesting a file named after it.
    let exportObject: (ScenePath, MeshFormat, _ name: String) -> Void
    /// ObjectList::simplify() of the whole object, or of one of its volumes.
    let simplifyObject: (ScenePath) -> Void
    let simplifyVolume: (ObjectPartId) -> Void
    /// create_bbl_part_menu()'s Center, Drop and Mirror of a volume, over the copy the list picks it on.
    let centerVolume: (ObjectPartId) -> Void
    let dropVolume: (ObjectPartId) -> Void
    let mirrorVolume: (ObjectPartId, CoreModel.Axis) -> Void
    /// ObjectList::set_volume_type(): the volume takes another type.
    let changeVolumeType: (ObjectPartId, VolumeType) -> Void
    /// ObjectList::set_volume_type(type, false) of the "Precise Seam Type" submenu: the subtype as picked.
    let setPreciseSeamType: (ObjectPartId, VolumeType) -> Void
    /// A plate item: the plate becomes current and nothing stays selected (ObjectList::selection_changed).
    let selectPlate: (Int) -> Void
    /// The settings row of a plate: the plate becomes current and the panel edits its settings.
    let selectPlateSettings: (Int) -> Void
    /// The plate menu (MenuFactory::create_plate_menu), whose items act on the current plate.
    let selectPlateObjects: () -> Void
    let selectAllPlates: () -> Void
    let deletePlateObjects: () -> Void
    let arrangePlate: (Int) -> Void
    let orientPlate: (Int) -> Void
    let deletePlate: (Int) -> Void
    let lockPlate: (Int) -> Void
    let renamePlate: (Int, String) -> Void
    let addPrimitive: (_ shape: String, _ name: String) -> Void
    let addHandyModel: (HandyModel) -> Void
    /// "Text" and "SVG" of the plate menu's "Add Primitive": the canvas makes an object of its own of them.
    let addTextObject: () -> Void
    let addSvgObject: () -> Void
    /// Opens the document picker of Add Models (Plater::add_file).
    let addModels: () -> Void
    /// Opens the folder picker whose files replace the volumes of the plate's objects (Plater::replace_all_with_stl).
    let replaceAllOnPlate: (Int) -> Void
    /// ObjectList::invalidate_cut_info_for_selection() of an object.
    let invalidateCutInfo: (ScenePath) -> Void
    /// ObjectList::enable_layers_editing(): the variable layer height opens on the object.
    let editLayers: (ScenePath) -> Void
    /// The paint columns' click (ObjectList::list_manipulation()): the painting tool of the kind opens on the object, or closes.
    let paint: (ScenePath, PaintKind) -> Void
    /// The sinking column's click: "Shift objects to bed" of the object.
    let shiftToBed: (ScenePath) -> Void
    /// wxEVT_DATAVIEW_ITEM_ACTIVATED of an object's, a volume's or a copy's row: the 3D view frames the selection.
    let zoomToSelection: () -> Void
    /// append_menu_item_edit_text(): the canvas's text tool opens on the volume.
    let editText: (ObjectPartId) -> Void
    /// "Text" of "Add part", "Add negative part" or "Add modifier": the canvas places a text on the object.
    let addText: (ScenePath, VolumeType) -> Void
    /// append_menu_item_edit_svg(): the canvas's SVG tool opens on the volume.
    let editSvg: (ObjectPartId) -> Void
    /// "SVG" of the same submenus: the canvas places an SVG on the object, once a file is picked.
    let addSvg: (ScenePath, VolumeType) -> Void

    init(
        selection: SelectionMenuActions? = nil,
        volumes: VolumesMenuActions? = nil,
        select: @escaping (PlateInstanceId?, _ add: Bool) -> Void,
        selectAlone: @escaping (PlateInstanceId?) -> Void,
        selectSettings: @escaping (PlateInstanceId?) -> Void,
        setPrintable: @escaping (PlateInstanceId, Bool) -> Void,
        setAutoDrop: @escaping (PlateInstanceId, Bool) -> Void,
        setWholeObjectAutoDrop: @escaping (ScenePath, Bool) -> Void = { _, _ in },
        addInstance: @escaping (ScenePath) -> Void,
        removeInstance: @escaping (ScenePath) -> Void,
        setNumberOfInstances: @escaping (ScenePath, Int) -> Void,
        removeCopy: @escaping (PlateInstanceId) -> Void,
        fillBed: @escaping (ScenePath) -> Void,
        setAsIndividual: @escaping (ScenePath, Set<Int>) -> Void,
        setAsIndividualOver: @escaping (PlateInstanceId) -> Void = { _ in },
        clone: @escaping (ScenePath, _ count: Int, _ arrange: Bool) -> Void,
        copyObjects: @escaping (LinkedHashSet<PlateInstanceId>, _ cut: Bool) -> Void,
        copyVolumes: @escaping (PlateInstanceId, Set<Int>, _ cut: Bool) -> Void,
        paste: @escaping (PlateInstanceId) -> Void,
        manipulate: @escaping (PlateInstanceId, Manipulation) -> Void,
        rename: @escaping (ScenePath, String) -> Void,
        renamePart: @escaping (ObjectPartId, String) -> Void,
        editObject: @escaping (ScenePath, ObjectEdit, Int?) -> Void,
        addPart: @escaping (ScenePath, _ shape: String, _ type: VolumeType, _ name: String) -> Void,
        loadPart: @escaping (ScenePath, VolumeType) -> Void = { _, _ in },
        removePart: @escaping (ObjectPartId) -> Void,
        selectPart: @escaping (ObjectPartId?) -> Void,
        pickCopy: @escaping (PlateInstanceId, _ copyRow: Bool) -> Void = { _, _ in },
        pickPart: @escaping (ObjectPartId) -> Void = { _ in },
        pickRange: @escaping (LayerRangeId) -> Void = { _ in },
        selectPartSettings: @escaping (ObjectPartId) -> Void,
        addRange: @escaping (ScenePath, _ after: LayerRangeId?) -> Void,
        removeRange: @escaping (LayerRangeId) -> Void,
        removeSelectedRanges: @escaping () -> Void = {},
        removeAllRanges: @escaping (ScenePath) -> Void = { _ in },
        selectRange: @escaping (LayerRangeId?) -> Void,
        selectRangeSettings: @escaping (LayerRangeId) -> Void,
        resetSettings: @escaping (PresetKind) -> Void = { _ in },
        editRange: @escaping (LayerRangeId, _ bottom: Double, _ top: Double) -> Void,
        selectConnectors: @escaping (PlateInstanceId) -> Void = { _ in },
        deleteConnectors: @escaping (ScenePath) -> Void = { _ in },
        setConnectorsExtruder: @escaping (ScenePath, Int) -> Void = { _, _ in },
        setObjectExtruder: @escaping (ScenePath, Int) -> Void,
        setPartExtruder: @escaping (ObjectPartId, Int) -> Void,
        setRangeExtruder: @escaping (LayerRangeId, Int) -> Void,
        delete: @escaping (ScenePath) -> Void,
        setObjectPrintable: @escaping (ScenePath, Bool) -> Void = { _, _ in },
        toggleFlushOption: @escaping (ScenePath, FlushOption) -> Void = { _, _ in },
        editProcessSettings: @escaping (SettingsItem) -> Void = { _ in },
        copyProcessSettings: @escaping (SettingsItem) -> Void = { _ in },
        editInParameterTable: @escaping (SettingsItem) -> Void = { _ in },
        canMoveObject: @escaping (_ from: ScenePath, _ to: ScenePath) -> Bool = { _, _ in false },
        moveObject: @escaping (_ from: ScenePath, _ to: ScenePath) -> Void = { _, _ in },
        moveVolume: @escaping (ScenePath, _ from: Int, _ to: Int) -> Void = { _, _, _ in },
        focusRangeField: @escaping (LayerRangeEditor) -> Void = { _ in },
        copyRange: @escaping (LayerRangeId) -> Void = { _ in },
        copySelectedRanges: @escaping () -> Void = {},
        copyRanges: @escaping (ScenePath) -> Void = { _ in },
        pasteProcessSettings: @escaping (SettingsItem) -> Void = { _ in },
        replaceVolume: @escaping (PlateInstanceId, _ volume: Int) -> Void = { _, _ in },
        replaceAllVolumes: @escaping (PlateInstanceId) -> Void = { _ in },
        reloadFromDisk: @escaping (ScenePath, _ volume: Int?) -> Void = { _, _ in },
        reloadAll: @escaping () -> Void = {},
        exportObject: @escaping (ScenePath, MeshFormat, _ name: String) -> Void = { _, _, _ in },
        simplifyObject: @escaping (ScenePath) -> Void = { _ in },
        simplifyVolume: @escaping (ObjectPartId) -> Void = { _ in },
        centerVolume: @escaping (ObjectPartId) -> Void = { _ in },
        dropVolume: @escaping (ObjectPartId) -> Void = { _ in },
        mirrorVolume: @escaping (ObjectPartId, CoreModel.Axis) -> Void = { _, _ in },
        changeVolumeType: @escaping (ObjectPartId, VolumeType) -> Void = { _, _ in },
        setPreciseSeamType: @escaping (ObjectPartId, VolumeType) -> Void = { _, _ in },
        selectPlate: @escaping (Int) -> Void = { _ in },
        selectPlateSettings: @escaping (Int) -> Void = { _ in },
        selectPlateObjects: @escaping () -> Void = {},
        selectAllPlates: @escaping () -> Void = {},
        deletePlateObjects: @escaping () -> Void = {},
        arrangePlate: @escaping (Int) -> Void = { _ in },
        orientPlate: @escaping (Int) -> Void = { _ in },
        deletePlate: @escaping (Int) -> Void = { _ in },
        lockPlate: @escaping (Int) -> Void = { _ in },
        renamePlate: @escaping (Int, String) -> Void = { _, _ in },
        addPrimitive: @escaping (_ shape: String, _ name: String) -> Void = { _, _ in },
        addHandyModel: @escaping (HandyModel) -> Void = { _ in },
        addTextObject: @escaping () -> Void = {},
        addSvgObject: @escaping () -> Void = {},
        addModels: @escaping () -> Void = {},
        replaceAllOnPlate: @escaping (Int) -> Void = { _ in },
        invalidateCutInfo: @escaping (ScenePath) -> Void = { _ in },
        editLayers: @escaping (ScenePath) -> Void = { _ in },
        paint: @escaping (ScenePath, PaintKind) -> Void = { _, _ in },
        shiftToBed: @escaping (ScenePath) -> Void = { _ in },
        zoomToSelection: @escaping () -> Void = {},
        editText: @escaping (ObjectPartId) -> Void = { _ in },
        addText: @escaping (ScenePath, VolumeType) -> Void = { _, _ in },
        editSvg: @escaping (ObjectPartId) -> Void = { _ in },
        addSvg: @escaping (ScenePath, VolumeType) -> Void = { _, _ in }
    ) {
        self.selection = selection
        self.volumes = volumes
        self.select = select
        self.selectAlone = selectAlone
        self.selectSettings = selectSettings
        self.setPrintable = setPrintable
        self.setAutoDrop = setAutoDrop
        self.setWholeObjectAutoDrop = setWholeObjectAutoDrop
        self.addInstance = addInstance
        self.removeInstance = removeInstance
        self.setNumberOfInstances = setNumberOfInstances
        self.removeCopy = removeCopy
        self.fillBed = fillBed
        self.setAsIndividual = setAsIndividual
        self.setAsIndividualOver = setAsIndividualOver
        self.clone = clone
        self.copyObjects = copyObjects
        self.copyVolumes = copyVolumes
        self.paste = paste
        self.manipulate = manipulate
        self.rename = rename
        self.renamePart = renamePart
        self.editObject = editObject
        self.addPart = addPart
        self.loadPart = loadPart
        self.removePart = removePart
        self.selectPart = selectPart
        self.pickCopy = pickCopy
        self.pickPart = pickPart
        self.pickRange = pickRange
        self.selectPartSettings = selectPartSettings
        self.addRange = addRange
        self.removeRange = removeRange
        self.removeSelectedRanges = removeSelectedRanges
        self.removeAllRanges = removeAllRanges
        self.selectRange = selectRange
        self.selectRangeSettings = selectRangeSettings
        self.resetSettings = resetSettings
        self.editRange = editRange
        self.selectConnectors = selectConnectors
        self.deleteConnectors = deleteConnectors
        self.setConnectorsExtruder = setConnectorsExtruder
        self.setObjectExtruder = setObjectExtruder
        self.setPartExtruder = setPartExtruder
        self.setRangeExtruder = setRangeExtruder
        self.delete = delete
        self.setObjectPrintable = setObjectPrintable
        self.toggleFlushOption = toggleFlushOption
        self.editProcessSettings = editProcessSettings
        self.copyProcessSettings = copyProcessSettings
        self.editInParameterTable = editInParameterTable
        self.canMoveObject = canMoveObject
        self.moveObject = moveObject
        self.moveVolume = moveVolume
        self.focusRangeField = focusRangeField
        self.copyRange = copyRange
        self.copySelectedRanges = copySelectedRanges
        self.copyRanges = copyRanges
        self.pasteProcessSettings = pasteProcessSettings
        self.replaceVolume = replaceVolume
        self.replaceAllVolumes = replaceAllVolumes
        self.reloadFromDisk = reloadFromDisk
        self.reloadAll = reloadAll
        self.exportObject = exportObject
        self.simplifyObject = simplifyObject
        self.simplifyVolume = simplifyVolume
        self.centerVolume = centerVolume
        self.dropVolume = dropVolume
        self.mirrorVolume = mirrorVolume
        self.changeVolumeType = changeVolumeType
        self.setPreciseSeamType = setPreciseSeamType
        self.selectPlate = selectPlate
        self.selectPlateSettings = selectPlateSettings
        self.selectPlateObjects = selectPlateObjects
        self.selectAllPlates = selectAllPlates
        self.deletePlateObjects = deletePlateObjects
        self.arrangePlate = arrangePlate
        self.orientPlate = orientPlate
        self.deletePlate = deletePlate
        self.lockPlate = lockPlate
        self.renamePlate = renamePlate
        self.addPrimitive = addPrimitive
        self.addHandyModel = addHandyModel
        self.addTextObject = addTextObject
        self.addSvgObject = addSvgObject
        self.addModels = addModels
        self.replaceAllOnPlate = replaceAllOnPlate
        self.invalidateCutInfo = invalidateCutInfo
        self.editLayers = editLayers
        self.paint = paint
        self.shiftToBed = shiftToBed
        self.zoomToSelection = zoomToSelection
        self.editText = editText
        self.addText = addText
        self.editSvg = editSvg
        self.addSvg = addSvg
    }
}

/// An item the user renames: an object or one of its volumes, with the name it has.
enum RenameRequest: Hashable, Sendable {
    case object(Object)
    case volume(Volume)
    /// "Edit Plate Name" of a plate, which PlateNameEditDialog asks for.
    case plate(Plate)

    var name: String {
        switch self {
        case .object(let object): object.name
        case .volume(let volume): volume.name
        case .plate(let plate): plate.name
        }
    }

    struct Object: Hashable, Sendable {
        var mesh: ScenePath
        var name: String

        init(mesh: ScenePath, name: String) {
            self.mesh = mesh
            self.name = name
        }
    }

    struct Volume: Hashable, Sendable {
        var id: ObjectPartId
        var name: String

        init(id: ObjectPartId, name: String) {
            self.id = id
            self.name = name
        }
    }

    struct Plate: Hashable, Sendable {
        var index: Int
        var name: String

        init(index: Int, name: String) {
            self.index = index
            self.name = name
        }
    }
}

/// The keys of the object list's rows, which its LazyColumn items go by and its
/// folded containers are known by.
///
/// iOS: the rows' ids in the sidebar's list, which ScrollViewReader scrolls by.
enum ObjectListKeys {
    static let outside = "objects:outside"

    static func plate(_ index: Int) -> String { "objects:plate:\(index)" }

    static func objectRow(_ mesh: ScenePath) -> String { "objects:\(mesh.value)" }

    static func connectors(_ mesh: ScenePath) -> String { "objects:\(mesh.value):cut-connectors" }

    static func part(_ id: ObjectPartId) -> String { "objects:\(id.mesh.value):part:\(id.index)" }

    static func layers(_ mesh: ScenePath) -> String { "objects:\(mesh.value):layers" }

    static func range(_ id: LayerRangeId) -> String { "objects:\(id.mesh.value):layer:\(id.index)" }

    static func instances(_ mesh: ScenePath) -> String { "objects:\(mesh.value):instances" }

    static func copy(_ id: PlateInstanceId) -> String { "objects:\(id.mesh.value):\(id.instance)" }
}

/// The tree of the object list (wxDataViewCtrl): which of its containers are
/// folded — a plate, "Outside", an object, its "Instances" and its "Layers" —
/// and where its rows stand in the sidebar's list as it was laid out last,
/// which ObjectList::ensure_current_item_visible() scrolls by. A container the
/// list shows anew is unfolded, as ObjectList expands the items it adds.
///
/// iOS: the sidebar keeps it in its state (`@State private var objectTree =
/// ObjectListTree()`), as rememberObjectListTree() remembers it; SwiftUI's
/// state lives as long as the view, where rememberSaveable's Saver also kept
/// the folds across Android's configuration changes. The rows stand in the
/// sidebar's list under their keys, which its ScrollViewReader scrolls to, so
/// the tree counts no items.
@MainActor
@Observable
final class ObjectListTree {
    private(set) var collapsed: Set<String>

    init(collapsed: Set<String> = []) {
        self.collapsed = collapsed
    }

    /// wxDataViewCtrl's expander of the container `key`.
    func toggle(_ key: String) {
        collapsed = collapsed.contains(key) ? collapsed.subtracting([key]) : collapsed.union([key])
    }

    /// wxDataViewCtrl::ExpandAncestors() of the selected rows: their containers unfold.
    func expand(_ keys: some Collection<String>) {
        if keys.contains(where: { collapsed.contains($0) }) { collapsed = collapsed.subtracting(keys) }
    }

    /// The sidebar's list, whose items are counted as they are given, so that the rows of the object list know their index.
    ///
    /// iOS: the rows are found by their keys, so the content is the list's as it is.
    func counted<Content: View>(@ViewBuilder _ content: () -> Content) -> Content {
        content()
    }

    /// ObjectList::ensure_current_item_visible(): the sidebar scrolls the least it takes for the row of `key` to show whole.
    ///
    /// iOS: `listState` is the sidebar's ScrollViewReader, whose scrollTo
    /// without an anchor scrolls the least it takes; a key the list does not
    /// show scrolls nothing, as Kotlin returns for a row it did not lay out.
    func reveal(_ listState: ScrollViewProxy, _ key: String) {
        listState.scrollTo(key)
    }
}

/// A row of the object list and the containers it hangs under, which the list
/// unfolds to show it (wxDataViewCtrl::Select() expands the ancestors of an
/// item it selects).
struct ObjectListRowPath: Hashable, Sendable {
    var key: String
    var ancestors: [String]

    init(key: String, ancestors: [String]) {
        self.key = key
        self.ancestors = ancestors
    }
}

extension SidebarUiState {
    /// The plate row the object with the `mesh` file hangs under, or "Outside".
    private func plateKeyOf(_ mesh: ScenePath) -> String {
        plates.first { plate in plate.objects.contains { $0.mesh == mesh } }.map { ObjectListKeys.plate($0.index) } ?? ObjectListKeys.outside
    }

    /// The row of `target` and its containers.
    func rowOf(_ target: ObjectListTarget) -> ObjectListRowPath {
        switch target {
        case .plate(let plate): ObjectListRowPath(key: ObjectListKeys.plate(plate.index), ancestors: [])
        case .outside: ObjectListRowPath(key: ObjectListKeys.outside, ancestors: [])
        case .object(let object): ObjectListRowPath(key: ObjectListKeys.objectRow(object.copy.mesh), ancestors: [plateKeyOf(object.copy.mesh)])
        case .connectors(let connectors): childRow(connectors.copy.mesh, ObjectListKeys.connectors(connectors.copy.mesh))
        case .part(let part): childRow(part.id.mesh, ObjectListKeys.part(part.id))
        case .layers(let layers): childRow(layers.mesh, ObjectListKeys.layers(layers.mesh))
        case .range(let range): childRow(range.id.mesh, ObjectListKeys.range(range.id), ObjectListKeys.layers(range.id.mesh))
        case .instances(let instances): childRow(instances.mesh, ObjectListKeys.instances(instances.mesh))
        case .copy(let copy): childRow(copy.id.mesh, ObjectListKeys.copy(copy.id), ObjectListKeys.instances(copy.id.mesh))
        }
    }

    private func childRow(_ mesh: ScenePath, _ key: String, _ containers: String...) -> ObjectListRowPath {
        ObjectListRowPath(key: key, ancestors: [plateKeyOf(mesh), ObjectListKeys.objectRow(mesh)] + containers)
    }

    /// ObjectList::update_selections(): the rows of what the plate has selected
    /// — a range, a volume, the connectors, or copies, each by its own row when its
    /// object has several and by the object's otherwise — the current one last,
    /// which the list then keeps in view (ensure_current_item_visible()); nothing
    /// while nothing is selected. The object's row picks its first copy, so that
    /// copy alone stands for the object's row.
    func selectionRows() -> [ObjectListRowPath] {
        if let current = selectedRange {
            return (Compose.minus(selectedRanges, current) + [current]).map { rowOf(.range(ObjectListTarget.Range(id: $0))) }
        }
        if let current = selectedPart {
            return (Compose.minus(selectedParts, current) + [current]).map { rowOf(.part(ObjectListTarget.Part(id: $0))) }
        }
        if let connectors = selectedConnectors {
            return [rowOf(.connectors(ObjectListTarget.Connectors(copy: connectors)))]
        }
        return selectedInstances.map { id in
            let copies = objects.first { $0.mesh == id.mesh }?.instances.count ?? 1
            let alone = id.instance == 0 && !selectedInstances.contains { $0.mesh == id.mesh && $0.instance != 0 }
            return rowOf(copies > 1 && !alone ? .copy(ObjectListTarget.Copy(id: id)) : .object(ObjectListTarget.Object(copy: id)))
        }
    }
}

/// OrcaSlicer's object list (GUI_ObjectList, ObjectDataViewModel) in the
/// sidebar: every plate, the objects under it, and "Outside" with the objects
/// that stand on no plate whole, as the desktop app lists them
/// (ObjectList::reload_all_plates), each container folding its rows away. An
/// item with settings of its own has the lock of its editing column
/// (ObjectDataViewModelNode::set_action_icon(), NEW_OBJECT_SETTING).
///
/// The desktop tree has a column per property; a row on a phone has room for
/// the name, the marks of what the object carries (its variable layer height,
/// its paint, its sinking), the filament, the lock, and the check box of
/// ModelInstance::printable, and its menu is the object menu of the 3D view
/// (MenuFactory). The sidebar's list counts its items ([ObjectListTree.counted]).
///
/// LazyListScope.objectListItems(): the rows, each with Kotlin's key as its
/// id, for the sidebar's List or LazyVStack, which builds only the ones in view.
@MainActor
func objectListItems(
    state: SidebarUiState,
    enabled: Bool,
    /// Plater::is_preview_shown(): show_context_menu() opens no menu, the sinking column takes no click, no row frames the selection.
    preview: Bool,
    tree: ObjectListTree,
    /// The drag of a row onto another, which the list's rows share.
    drag: ObjectListDrag,
    /// Several objects are being picked: a tap adds the object or takes it out.
    picking: Bool,
    /// The colour of every filament of the plate, which the filament column shows.
    filaments: [Color],
    /// Every filament of the plate with its preset, which "Change Filament" lists.
    menuFilaments: [MenuFilament],
    /// The kinds of paint on each object, by its mesh (ObjectList::update_info_items()).
    paintedKinds: LinkedHashMap<ScenePath, Set<PaintKind>>,
    actions: ObjectListActions,
    /// A part of that kind is being added to the object: the sidebar asks which shape.
    onChooseShape: @escaping (ScenePath, VolumeType) -> Void,
    /// The heights of that range are being edited: the sidebar asks for them.
    onEditRange: @escaping (LayerRangeId) -> Void,
    /// The object's number of copies is being set: the sidebar asks for it.
    onAskNumberOfInstances: @escaping (ScenePath) -> Void,
    /// The object is being cloned: the sidebar asks how.
    onAskClone: @escaping (ScenePath) -> Void,
    /// An item is being renamed: the sidebar asks for the name.
    onAskRename: @escaping (RenameRequest) -> Void
) -> some View {
    ObjectListItems(
        state: state,
        enabled: enabled,
        preview: preview,
        tree: tree,
        drag: drag,
        picking: picking,
        filaments: filaments,
        menuFilaments: menuFilaments,
        paintedKinds: paintedKinds,
        actions: actions,
        onChooseShape: onChooseShape,
        onEditRange: onEditRange,
        onAskNumberOfInstances: onAskNumberOfInstances,
        onAskClone: onAskClone,
        onAskRename: onAskRename
    )
}

/// The rows objectListItems() gives the sidebar's list: Kotlin's function body,
/// which reads the tree's folds, laid out into an ObjectListScope.
private struct ObjectListItems: View {
    let state: SidebarUiState
    let enabled: Bool
    let preview: Bool
    let tree: ObjectListTree
    let drag: ObjectListDrag
    let picking: Bool
    let filaments: [Color]
    let menuFilaments: [MenuFilament]
    let paintedKinds: LinkedHashMap<ScenePath, Set<PaintKind>>
    let actions: ObjectListActions
    let onChooseShape: (ScenePath, VolumeType) -> Void
    let onEditRange: (LayerRangeId) -> Void
    let onAskNumberOfInstances: (ScenePath) -> Void
    let onAskClone: (ScenePath) -> Void
    let onAskRename: (RenameRequest) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        ForEach(items()) { item in
            item.content()
        }
    }

    private func items() -> [ObjectListItem] {
        let state = state
        let actions = actions
        let tree = tree
        let enabled = enabled
        let preview = preview
        let catalog = catalog
        let onAskRename = onAskRename
        let textSide = theme.colors.textSide
        // ObjectList::OnBeginDrag() vetoes a multiple selection; can_drop() and OnDrop().
        drag.enabled = enabled && !picking && state.selectedInstances.count <= 1
        drag.canDrop = { row, target in
            switch (row, target) {
            case (.object(let row), .object(let target)):
                actions.canMoveObject(row.mesh, target.mesh)
            case (.volume(let row), .volume(let target)) where row.mesh == target.mesh:
                state.objects.first { $0.mesh == row.mesh }?.canMoveVolume(row.index, target.index) == true
            default:
                false
            }
        }
        drag.onDrop = { row, target in
            if case .object(let row) = row, case .object(let target) = target { actions.moveObject(row.mesh, target.mesh) }
            if case .volume(let row) = row, case .volume(let target) = target { actions.moveVolume(row.mesh, row.index, target.index) }
        }
        let list = ObjectListContext(
            state: state,
            enabled: enabled,
            preview: preview,
            tree: tree,
            picking: picking,
            filaments: filaments,
            menuFilaments: menuFilaments,
            paintedKinds: paintedKinds,
            // ObjectList::update_info_items(): a column shows while an object needs it.
            columns: ObjectColumns(
                height: state.objects.contains { $0.hasVariableLayerHeight },
                support: paintedKinds.values.contains { $0.contains(.supports) },
                color: paintedKinds.values.contains { $0.contains(.color) },
                sinking: state.objects.contains { $0.isSinking }
            ),
            actions: actions,
            drag: drag,
            onChooseShape: onChooseShape,
            onEditRange: onEditRange,
            onAskNumberOfInstances: onAskNumberOfInstances,
            onAskClone: onAskClone,
            onAskRename: onAskRename,
            catalog: catalog
        )
        let plateDefinitions = state.plateSettings.tab?.definitions ?? [:]
        let scope = ObjectListScope()

        for plate in state.plates {
            let index = plate.index
            let key = ObjectListKeys.plate(index)
            let expanded = !tree.collapsed.contains(key)
            scope.listRow(key) {
                let plateMenu: @MainActor () -> [OrcaMenuElement] = {
                    PlateItemMenu(plate: plate, state: state, enabled: enabled, actions: actions, onAskRename: onAskRename, catalog: catalog).elements
                }
                return ObjectListRow(
                    name: plate.itemName(catalog: catalog),
                    icons: [.plateSettings],
                    selected: index == state.currentPlate && state.selectedInstances.isEmpty,
                    hasSettings: !plate.overrides.categories(plateDefinitions).isEmpty,
                    depth: 0,
                    iconTint: textSide,
                    expanded: plate.objects.isEmpty ? nil : expanded,
                    onExpand: { tree.toggle(key) },
                    onResetSettings: {
                        actions.selectPlateSettings(plate.index)
                        actions.resetSettings(.plate)
                    },
                    enabled: enabled,
                    onClick: { actions.selectPlate(index) },
                    // The menu acts on the current plate, which the plate becomes first.
                    onLongClick: { actions.selectPlate(index) },
                    menu: preview ? nil : plateMenu
                )
            }
            if expanded { scope.objectRows(list, plate.objects) }
        }
        // The outside plate, which the list always has.
        let outsideExpanded = !tree.collapsed.contains(ObjectListKeys.outside)
        scope.listRow(ObjectListKeys.outside) {
            ObjectListRow(
                name: catalog.translate("Outside"),
                icons: [.plateSettings],
                selected: false,
                hasSettings: false,
                depth: 0,
                iconTint: textSide,
                expanded: state.outsideObjects.isEmpty ? nil : outsideExpanded,
                onExpand: { tree.toggle(ObjectListKeys.outside) },
                onClick: {}
            )
        }
        if outsideExpanded { scope.objectRows(list, state.outsideObjects) }
        return scope.items
    }
}

/// Compose's LazyListScope as the object list fills it: the rows, each under
/// its key, which SwiftUI's ForEach identifies it by and builds once it comes
/// into view.
@MainActor
private final class ObjectListScope {
    private(set) var items: [ObjectListItem] = []

    /// A row of the list, which the tree counts as it lays the rows out.
    ///
    /// iOS: the tree counts nothing (ObjectListTree.counted()); the row is the scope's item under its key.
    func listRow(_ key: String, _ content: @escaping @MainActor () -> ObjectListRow) {
        items.append(ObjectListItem(id: key, content: content))
    }
}

/// An item of the list: Kotlin's key, and the row LazyColumn builds when it shows it.
private struct ObjectListItem: Identifiable {
    let id: String
    let content: @MainActor () -> ObjectListRow
}

/// The columns of an object's row (colHeight, colSupportPaint, colColorPaint, colSinking) the list shows.
private struct ObjectColumns: Hashable, Sendable {
    var height: Bool
    var support: Bool
    var color: Bool
    var sinking: Bool
}

/// What the rows of the objects are laid out with.
@MainActor
private final class ObjectListContext {
    let state: SidebarUiState
    let enabled: Bool
    let preview: Bool
    let tree: ObjectListTree
    let picking: Bool
    let filaments: [Color]
    let menuFilaments: [MenuFilament]
    let paintedKinds: LinkedHashMap<ScenePath, Set<PaintKind>>
    let columns: ObjectColumns
    let actions: ObjectListActions
    let drag: ObjectListDrag
    let onChooseShape: (ScenePath, VolumeType) -> Void
    let onEditRange: (LayerRangeId) -> Void
    let onAskNumberOfInstances: (ScenePath) -> Void
    let onAskClone: (ScenePath) -> Void
    let onAskRename: (RenameRequest) -> Void
    /// iOS: OrcaSlicer's texts, which Kotlin's rows read from the composition (orcaString()).
    let catalog: OrcaCatalog

    let objectDefinitions: LinkedHashMap<String, SettingDefinition>
    let partDefinitions: LinkedHashMap<String, SettingDefinition>
    let rangeDefinitions: LinkedHashMap<String, SettingDefinition>

    /// The process preset's layer height, which a range's own equal to its object's leaves no lock for.
    let processLayerHeight: String?

    /// A row's double tap frames the selection, but in Preview and while rows are picked.
    let activate: (() -> Void)?

    init(
        state: SidebarUiState,
        enabled: Bool,
        preview: Bool,
        tree: ObjectListTree,
        picking: Bool,
        filaments: [Color],
        menuFilaments: [MenuFilament],
        paintedKinds: LinkedHashMap<ScenePath, Set<PaintKind>>,
        columns: ObjectColumns,
        actions: ObjectListActions,
        drag: ObjectListDrag,
        onChooseShape: @escaping (ScenePath, VolumeType) -> Void,
        onEditRange: @escaping (LayerRangeId) -> Void,
        onAskNumberOfInstances: @escaping (ScenePath) -> Void,
        onAskClone: @escaping (ScenePath) -> Void,
        onAskRename: @escaping (RenameRequest) -> Void,
        catalog: OrcaCatalog
    ) {
        self.state = state
        self.enabled = enabled
        self.preview = preview
        self.tree = tree
        self.picking = picking
        self.filaments = filaments
        self.menuFilaments = menuFilaments
        self.paintedKinds = paintedKinds
        self.columns = columns
        self.actions = actions
        self.drag = drag
        self.onChooseShape = onChooseShape
        self.onEditRange = onEditRange
        self.onAskNumberOfInstances = onAskNumberOfInstances
        self.onAskClone = onAskClone
        self.onAskRename = onAskRename
        self.catalog = catalog
        objectDefinitions = (state.objectSettings.tab ?? state.processSettings.tab)?.definitions ?? [:]
        partDefinitions = (state.partSettings.tab ?? state.processSettings.tab)?.definitions ?? [:]
        rangeDefinitions = (state.rangeSettings.tab ?? state.processSettings.tab)?.definitions ?? [:]
        processLayerHeight = state.processSettings.settings?.settings.first { $0.key == layerHeight }?.value
        activate = preview || picking ? nil : actions.zoomToSelection
    }
}

/// The menu of a plate item, which a finger held on the plate in the 3D view opens too.
private struct PlateItemMenu: OrcaMenuComponent {
    let plate: ObjectListPlate
    let state: SidebarUiState
    let enabled: Bool
    let actions: ObjectListActions
    let onAskRename: (RenameRequest) -> Void
    let catalog: OrcaCatalog

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        PartPlateMenuItems(
            state: PartPlateMenuState(
                index: plate.index,
                current: enabled && plate.index == state.currentPlate,
                occupied: plate.occupied,
                locked: plate.locked,
                deletable: state.canDeletePlate,
                anyObjects: !state.objects.isEmpty,
                enabled: enabled
            ),
            actions: PartPlateMenuActions(
                selectPlateObjects: actions.selectPlateObjects,
                selectAllPlates: actions.selectAllPlates,
                deletePlateObjects: actions.deletePlateObjects,
                arrangePlate: actions.arrangePlate,
                reloadAll: actions.reloadAll,
                orientPlate: actions.orientPlate,
                deletePlate: actions.deletePlate,
                addPrimitive: actions.addPrimitive,
                addHandyModel: actions.addHandyModel,
                addModels: actions.addModels,
                replaceAllOnPlate: actions.replaceAllOnPlate,
                lockPlate: actions.lockPlate,
                rename: { [plate, onAskRename] index in onAskRename(.plate(RenameRequest.Plate(index: index, name: plate.name))) },
                addText: actions.addTextObject,
                addSvg: actions.addSvgObject
            ),
            catalog: catalog
        )
    }
}

extension ObjectListScope {
    /// The rows of `objects`, each with the rows that hang under it while it is unfolded.
    fileprivate func objectRows(_ list: ObjectListContext, _ objects: [PlateObject]) {
        let state = list.state
        let actions = list.actions
        let enabled = list.enabled
        let tree = list.tree
        let picking = list.picking
        let catalog = list.catalog
        for plateObject in objects {
            let mesh = plateObject.mesh
            let copies = plateObject.instances.count > 1
            let ids = plateObject.instances.indices.map { PlateInstanceId(mesh: mesh, instance: $0) }
            let selectionMenu = state.selectionMenu
            let inSelection = ids.contains { state.selectedInstances.contains($0) }
            // A volume, a range or the connectors of the object take the highlight in its place.
            let itemsSelected = state.selectedPart != nil || state.selectedRange != nil || state.selectedConnectors != nil
            // ObjectList::update_info_items(): a part of a cut with connectors has their item.
            let connectors = plateObject.isCut && plateObject.hasConnectors && !plateObject.parts.isEmpty
            let volumes = plateObject.listsVolumes()
            let key = ObjectListKeys.objectRow(mesh)
            let expanded = !tree.collapsed.contains(key)
            listRow(key) {
                // ObjectList::update_item_error_icon() of the object's stats; a tap repairs it.
                var errors = plateObject.meshErrors
                errors.openEdges = plateObject.instances[0].inspection.openEdges
                let printables = Compose.distinct(plateObject.instances.map(\.printable))
                return ObjectListRow(
                    name: plateObject.displayName(),
                    // ObjectDataViewModel::AddObject(): a part of a cut has the lock.
                    icons: plateObject.isCut ? [.cut] : [],
                    selected: inSelection && !itemsSelected,
                    hasSettings: !plateObject.settings.categories(list.objectDefinitions).isEmpty,
                    depth: 1,
                    expanded: connectors || volumes || !plateObject.layerRanges.isEmpty || copies ? expanded : nil,
                    onExpand: { tree.toggle(key) },
                    onResetSettings: {
                        actions.selectSettings(ids[0])
                        actions.resetSettings(.object)
                    },
                    warning: meshWarning(errors, catalog) {
                        actions.selectAlone(ids[0])
                        actions.editObject(mesh, .fix, nil)
                    },
                    // The eye of an object switches every copy of it, and shows
                    // the middle state while they differ.
                    printable: printables.count == 1 ? printables[0] : nil,
                    showPrintable: true,
                    // The column is only there when the printer prints with
                    // several filaments (ObjectList::set_filament_column_hidden).
                    extruder: list.filaments.count > 1
                        ? ExtruderColumn(number: plateObject.extruderNumber, filaments: list.filaments, allowDefault: false) { actions.setObjectExtruder(mesh, $0) }
                        : nil,
                    columns: list.columnsOf(plateObject),
                    enabled: enabled,
                    onClick: { if picking { actions.pickCopy(ids[0], false) } else { actions.select(ids[0], false) } },
                    onDoubleClick: list.activate,
                    // ObjectList::show_context_menu(): a row of a selection of several objects keeps it.
                    onLongClick: { if selectionMenu == nil || !inSelection { actions.selectAlone(ids[0]) } },
                    onPrintable: { printable in actions.setObjectPrintable(mesh, printable) },
                    drag: RowDrag(row: .object(DragRow.Object(mesh: mesh)), drag: list.drag),
                    menu: list.menu {
                        if let selectionMenu, inSelection, let selectionActions = actions.selection {
                            SelectionMenuItems(
                                state: selectionMenu.withFilaments(list.menuFilaments.count > 1 ? list.menuFilaments : []),
                                actions: selectionActions,
                                catalog: catalog
                            )
                        } else {
                            let name = plateObject.displayName()
                            // ObjectList's in-place rename, which a phone offers from the row's menu.
                            RenameItem(enabled: enabled, onClick: { list.onAskRename(.object(RenameRequest.Object(mesh: mesh, name: name))) }, catalog: catalog)
                            // The row selects the whole object (Selection::add_object).
                            ObjectMenuItems(
                                state: objectMenuState(
                                    plateObject,
                                    plateObject.instances[0],
                                    state.plate,
                                    enabled,
                                    wholeObject: true,
                                    clipboard: state.clipboard,
                                    simplifying: state.simplifying,
                                    filaments: list.menuFilaments,
                                    flushing: state.flushing,
                                    settingsClipboard: state.settingsClipboard,
                                    listClipboard: state.listClipboard
                                ),
                                actions: actions.menuOf(
                                    id: ids[0],
                                    name: name,
                                    copies: Set(plateObject.instances.indices),
                                    delete: { actions.delete(mesh) },
                                    invalidateCutInfo: { actions.invalidateCutInfo(mesh) },
                                    // can_edit_text(): the row selects every copy, so one copy of an object of a text alone.
                                    editText: plateObject.instances.count == 1 && plateObject.parts.isEmpty && plateObject.volume.emboss?.kind == .text
                                        ? { actions.editText(ObjectPartId(mesh: mesh, index: 0)) }
                                        : nil,
                                    // can_edit_svg(), as can_edit_text().
                                    editSvg: plateObject.instances.count == 1 && plateObject.parts.isEmpty && plateObject.volume.emboss?.kind == .svg
                                        ? { actions.editSvg(ObjectPartId(mesh: mesh, index: 0)) }
                                        : nil,
                                    onChooseShape: list.onChooseShape,
                                    onAskNumberOfInstances: list.onAskNumberOfInstances,
                                    onAskClone: list.onAskClone
                                ),
                                catalog: catalog
                            )
                        }
                    }
                )
            }
            if !expanded { continue }
            // Selecting it selects the connectors; its menu deletes them
            // (del_info_item()) or gives them a filament, as the desktop's Delete
            // key and the selection's menu do.
            if connectors {
                listRow(ObjectListKeys.connectors(mesh)) {
                    ObjectListRow(
                        name: catalog.translate("Cut connectors"),
                        icons: [.cutConnectors],
                        selected: state.selectedConnectors?.mesh == mesh,
                        hasSettings: false,
                        depth: 2,
                        enabled: enabled,
                        onClick: { actions.selectConnectors(ids[0]) },
                        onLongClick: { actions.selectConnectors(ids[0]) },
                        menu: list.menu {
                            OrcaMenuItem(catalog.translate("Delete"), onClick: { actions.deleteConnectors(mesh) }, enabled: enabled)
                            ChangeFilamentItem(
                                filaments: list.menuFilaments,
                                withDefault: false,
                                enabled: enabled,
                                onPick: { filament in actions.setConnectorsExtruder(mesh, filament) },
                                catalog: catalog
                            )
                        }
                    )
                }
            }
            // ObjectList::add_volumes_to_object_in_list(): once the object has
            // parts, every volume has a row, its own mesh first, but for the
            // connectors of a cut.
            if volumes {
                for at in 0...plateObject.parts.count {
                    guard let part = plateObject.volumeAt(at) else { continue }
                    if plateObject.isCut && part.cutInfo.connector { continue }
                    volumeRow(list, plateObject, part, ObjectPartId(mesh: mesh, index: at))
                }
            }
            if !plateObject.layerRanges.isEmpty {
                // ObjectDataViewModel::AddLayersRoot(): the ranges hang under a row of their own.
                let layersKey = ObjectListKeys.layers(mesh)
                let layersExpanded = !tree.collapsed.contains(layersKey)
                listRow(layersKey) {
                    ObjectListRow(
                        name: catalog.translate("Layers"),
                        icons: [.heightRangeModifier],
                        selected: false,
                        hasSettings: false,
                        depth: 2,
                        expanded: layersExpanded,
                        onExpand: { tree.toggle(layersKey) },
                        enabled: enabled,
                        onClick: { if !picking { actions.addRange(mesh, nil) } },
                        // The desktop list copies its ranges and deletes them with the
                        // keyboard (copy_layers_to_clipboard(), del_layers_from_object()),
                        // which a phone offers from the row's menu.
                        menu: list.menu {
                            OrcaMenuItem(catalog.translate("Copy"), onClick: { actions.copyRanges(mesh) }, enabled: enabled)
                            OrcaMenuItem(CoreUIStrings.objectMenuDelete, onClick: { actions.removeAllRanges(mesh) }, enabled: enabled)
                        }
                    )
                }
                if layersExpanded {
                    for (at, range) in plateObject.layerRanges.enumerated() {
                        rangeRow(list, plateObject, range, LayerRangeId(mesh: mesh, index: at))
                    }
                }
            }
            // ObjectDataViewModel::AddInstanceChild(): the copies of an object hang
            // under "Instances"; one copy needs no row.
            if copies {
                let instancesKey = ObjectListKeys.instances(mesh)
                let instancesExpanded = !tree.collapsed.contains(instancesKey)
                listRow(instancesKey) {
                    ObjectListRow(
                        name: SidebarStrings.objectInstances,
                        icons: [],
                        selected: false,
                        hasSettings: false,
                        depth: 2,
                        expanded: instancesExpanded,
                        onExpand: { tree.toggle(instancesKey) },
                        enabled: enabled,
                        // update_selections_on_canvas() of the row: its object.
                        onClick: { if picking { actions.pickCopy(ids[0], false) } else { actions.select(ids[0], false) } }
                    )
                }
                if instancesExpanded {
                    for index in plateObject.instances.indices { copyRow(list, plateObject, ids[index]) }
                }
            }
        }
    }

    /// The row of a volume of `plateObject`: its own mesh, or a part.
    fileprivate func volumeRow(_ list: ObjectListContext, _ plateObject: PlateObject, _ part: ObjectPart, _ partId: ObjectPartId) {
        let state = list.state
        let actions = list.actions
        let enabled = list.enabled
        let catalog = list.catalog
        let mesh = partId.mesh
        let at = partId.index
        listRow(ObjectListKeys.part(partId)) {
            ObjectListRow(
                name: plateObject.volumeName(at: at, catalog: catalog),
                icons: volumeIcons(plateObject, part),
                selected: state.selectedParts.contains(partId),
                // ObjectList::add_settings_item(): a negative volume, a support blocker or enforcer and a Precise Seam modifier take no settings.
                hasSettings: (part.type == .part || part.type == .modifier) && !part.settings.categories(list.partDefinitions).isEmpty,
                depth: 2,
                onResetSettings: {
                    actions.selectPartSettings(partId)
                    actions.resetSettings(.part)
                },
                warning: meshWarning(part.meshErrors, catalog) {
                    actions.selectPart(partId)
                    actions.editObject(mesh, .fix, at)
                },
                extruder: list.filaments.count > 1 && (part.type == .part || part.type == .modifier)
                    ? volumeExtruder(list, plateObject, part, partId)
                    : nil,
                enabled: enabled,
                onClick: { if list.picking { actions.pickPart(partId) } else { actions.selectPart(partId) } },
                onDoubleClick: list.activate,
                drag: RowDrag(row: .volume(DragRow.Volume(mesh: mesh, index: at)), drag: list.drag),
                menu: list.menu {
                    // ObjectList::show_context_menu() of a row among several selected volumes: multi_selection_menu().
                    if state.selectedParts.count > 1 && state.selectedParts.contains(partId), let volumesActions = actions.volumes {
                        VolumesMenuItems(
                            state: volumesMenuState(
                                plateObject,
                                state.selectedParts.map(\.index),
                                enabled,
                                filaments: list.menuFilaments,
                                settingsClipboard: state.settingsClipboard
                            ),
                            actions: volumesActions,
                            catalog: catalog
                        )
                    } else if let partMenu = partMenuState(
                        plateObject,
                        at,
                        plateObject.instances[0],
                        enabled,
                        clipboard: state.clipboard,
                        simplifying: state.simplifying,
                        filaments: list.menuFilaments,
                        settingsClipboard: state.settingsClipboard
                    ) {
                        PartMenuItems(state: partMenu, actions: partMenuActions(list, plateObject, partId), catalog: catalog)
                    }
                }
            )
        }
    }

    /// The row of a height range of `plateObject`.
    fileprivate func rangeRow(_ list: ObjectListContext, _ plateObject: PlateObject, _ range: LayerRange, _ rangeId: LayerRangeId) {
        let state = list.state
        let actions = list.actions
        let enabled = list.enabled
        let catalog = list.catalog
        let mesh = rangeId.mesh
        let selected = state.selectedRanges.contains(rangeId)
        // Several ranges of the object selected together: Delete and Copy take them all, as the desktop's keys do.
        let together = selected && state.selectedRanges.count > 1
        listRow(ObjectListKeys.range(rangeId)) {
            ObjectListRow(
                name: SidebarStrings.objectLayerRange(range.bottom, range.top),
                icons: [.heightRangeLayer],
                selected: selected,
                hasSettings: !range.settingsCategories(plateObject, list.processLayerHeight, list.rangeDefinitions).isEmpty,
                depth: 3,
                onResetSettings: {
                    actions.selectRangeSettings(rangeId)
                    actions.resetSettings(.layer)
                },
                extruder: list.filaments.count > 1
                    ? ExtruderColumn(number: range.settings.extruderNumber, filaments: list.filaments, allowDefault: true) { actions.setRangeExtruder(rangeId, $0) }
                    : nil,
                enabled: enabled,
                onClick: { if list.picking { actions.pickRange(rangeId) } else { actions.selectRange(rangeId) } },
                // The menu acts on the row's range, or on the ranges selected with it.
                onLongClick: { if !selected { actions.selectRange(rangeId) } },
                menu: list.menu {
                    OrcaMenuItem(SidebarStrings.objectMenuEditRange, onClick: { list.onEditRange(rangeId) }, enabled: enabled)
                    // ObjectList::add_layer_range_after_current()
                    OrcaMenuItem(SidebarStrings.objectMenuAddRangeAfter, onClick: { actions.addRange(mesh, rangeId) }, enabled: enabled)
                    OrcaMenuItem(
                        CoreUIStrings.objectMenuDelete,
                        onClick: { if together { actions.removeSelectedRanges() } else { actions.removeRange(rangeId) } },
                        enabled: enabled
                    )
                    // ObjectList::copy_to_clipboard() of the range, by the keyboard on the desktop.
                    OrcaMenuItem(
                        catalog.translate("Copy"),
                        onClick: { if together { actions.copySelectedRanges() } else { actions.copyRange(rangeId) } },
                        enabled: enabled
                    )
                    // The desktop list copies a range's settings with the keyboard
                    // (ObjectList::copy_to_clipboard of its settings row), which a
                    // phone offers from the row's menu.
                    OrcaMenuSeparator()
                    let item = SettingsItem.layer(SettingsItem.Layer(id: rangeId))
                    ProcessSettingsItems(
                        enabled: enabled,
                        canPaste: enabled && state.settingsClipboard?.kind == .layer,
                        edit: { actions.editProcessSettings(item) },
                        copy: { actions.copyProcessSettings(item) },
                        paste: { actions.pasteProcessSettings(item) },
                        catalog: catalog
                    )
                }
            )
        }
    }

    /// The row of a copy of `plateObject`, under its "Instances".
    fileprivate func copyRow(_ list: ObjectListContext, _ plateObject: PlateObject, _ id: PlateInstanceId) {
        let state = list.state
        let actions = list.actions
        let enabled = list.enabled
        let catalog = list.catalog
        let selected = state.selectedInstances.contains(id)
        let selectionMenu = state.selectionMenu
        listRow(ObjectListKeys.copy(id)) {
            ObjectListRow(
                name: SidebarStrings.objectInstanceName(id.instance + 1),
                icons: [],
                selected: selected && state.selectedPart == nil && state.selectedRange == nil && state.selectedConnectors == nil,
                hasSettings: false,
                depth: 3,
                printable: plateObject.instances[id.instance].printable,
                showPrintable: true,
                enabled: enabled,
                onClick: { if list.picking { actions.pickCopy(id, true) } else { actions.select(id, false) } },
                onDoubleClick: list.activate,
                // ObjectList::show_context_menu() of a copy among others selected keeps them.
                onLongClick: { if !selected || state.selectedInstances.count <= 1 { actions.selectAlone(id) } },
                onPrintable: { actions.setPrintable(id, $0) },
                menu: list.menu {
                    // multi_selection_menu() of copies of several objects.
                    if let selectionMenu, selected, let selectionActions = actions.selection {
                        SelectionMenuItems(
                            state: selectionMenu.withFilaments(list.menuFilaments.count > 1 ? list.menuFilaments : []),
                            actions: selectionActions,
                            catalog: catalog
                        )
                    } else {
                        // MenuFactory::instance_menu(): "Set as an individual object", of the
                        // copies of the object selected with it (selected_instances_of_same_object());
                        // Delete stands in for the Delete key, which erases the copy (Selection::erase).
                        SetAsIndividualItem(wholeObject: false, enabled: enabled, onClick: { actions.setAsIndividualOver(id) }, catalog: catalog)
                        OrcaMenuSeparator()
                        OrcaMenuItem(CoreUIStrings.objectMenuDelete, onClick: { actions.removeCopy(id) }, enabled: enabled)
                    }
                }
            )
        }
    }
}

/// The filament column of a volume's row.
@MainActor
private func volumeExtruder(_ list: ObjectListContext, _ plateObject: PlateObject, _ part: ObjectPart, _ partId: ObjectPartId) -> ExtruderColumn {
    let actions = list.actions
    // UpdateExtruderAndColorIcon(): a part of the model without a
    // filament of its own shows its object's, and its combo box
    // offers no "default", which a modifier alone has
    // (set_has_default_extruder(), GetDefaultExtruderIdx()).
    let own = part.settings.extruderNumber
    let shown = own == 0 && part.type == .part ? plateObject.extruderNumber : own
    return ExtruderColumn(number: shown, filaments: list.filaments, allowDefault: part.type == .modifier) { actions.setPartExtruder(partId, $0) }
}

/// The part menu's actions of a volume's row: the list picks the volume over the object's first copy.
@MainActor
private func partMenuActions(_ list: ObjectListContext, _ plateObject: PlateObject, _ partId: ObjectPartId) -> PartMenuActions {
    let actions = list.actions
    let mesh = partId.mesh
    let at = partId.index
    let volumeName = plateObject.volumeName(at: at, catalog: list.catalog)
    // The list picks the volume over the object's first copy.
    let first = PlateInstanceId(mesh: mesh, instance: 0)
    let item = SettingsItem.volume(SettingsItem.Volume(id: partId))
    return PartMenuActions(
        rename: { list.onAskRename(.volume(RenameRequest.Volume(id: partId, name: volumeName))) },
        cut: { actions.copyVolumes(first, [at], true) },
        copy: { actions.copyVolumes(first, [at], false) },
        paste: { actions.paste(first) },
        editText: { actions.editText(partId) },
        editSvg: { actions.editSvg(partId) },
        delete: { actions.removePart(partId) },
        edit: { actions.editObject(mesh, $0, at) },
        simplify: { actions.simplifyVolume(partId) },
        center: { actions.centerVolume(partId) },
        drop: { actions.dropVolume(partId) },
        mirror: { actions.mirrorVolume(partId, $0) },
        editProcessSettings: { actions.editProcessSettings(item) },
        copyProcessSettings: { actions.copyProcessSettings(item) },
        pasteProcessSettings: { actions.pasteProcessSettings(item) },
        changeType: { actions.changeVolumeType(partId, $0) },
        setPreciseSeamType: { actions.setPreciseSeamType(partId, $0) },
        reloadFromDisk: { actions.reloadFromDisk(mesh, at) },
        replace: { actions.replaceVolume(first, at) },
        setFilament: { actions.setPartExtruder(partId, $0) },
        editInParameterTable: { actions.editInParameterTable(item) }
    )
}

extension SelectionMenuState {
    /// copy(filaments = …)
    fileprivate func withFilaments(_ filaments: [MenuFilament]) -> SelectionMenuState {
        var copy = self
        copy.filaments = filaments
        return copy
    }
}

/// A mark of an object's column with its tooltip and its click; null for the column's empty cell.
private final class RowIcon {
    let icon: OrcaIconName
    let description: String
    let onClick: (() -> Void)?

    init(_ icon: OrcaIconName, _ description: String, _ onClick: (() -> Void)?) {
        self.icon = icon
        self.description = description
        self.onClick = onClick
    }
}

extension ObjectListContext {
    /// The cells of an object's columns the list shows (update_info_items()): its
    /// variable layer height (colHeight), its support and colour painting
    /// (colSupportPaint, colColorPaint) and its sinking (colSinking), each with its
    /// click (ObjectList::list_manipulation()).
    fileprivate func columnsOf(_ plateObject: PlateObject) -> [RowIcon?] {
        let mesh = plateObject.mesh
        let kinds = paintedKinds[mesh] ?? []
        let actions = actions
        var cells: [RowIcon?] = []
        if columns.height {
            cells.append(
                plateObject.hasVariableLayerHeight
                    ? RowIcon(.objVariableLayerHeight, catalog.translate("Variable layer height")) { actions.editLayers(mesh) }
                    : nil
            )
        }
        if columns.support {
            cells.append(
                kinds.contains(.supports)
                    ? RowIcon(.objlistSupportPainting, catalog.translate("Click the icon to edit support painting of the object")) {
                        actions.paint(mesh, .supports)
                    }
                    : nil
            )
        }
        if columns.color {
            cells.append(
                kinds.contains(.color)
                    ? RowIcon(.objlistColorPainting, catalog.translate("Click the icon to edit color painting for the object")) {
                        actions.paint(mesh, .color)
                    }
                    : nil
            )
        }
        if columns.sinking {
            // The Preview's canvas reloads no scene, so the click does nothing there.
            let shift: (() -> Void)? = preview ? nil : { actions.shiftToBed(mesh) }
            cells.append(plateObject.isSinking ? RowIcon(.objlistSinking, catalog.translate("Click the icon to shift this object to the bed"), shift) : nil)
        }
        return cells
    }

    /// The menu of a row, which Preview does not open (ObjectList::show_context_menu()).
    fileprivate func menu(@OrcaMenuBuilder _ content: @escaping @MainActor () -> [OrcaMenuElement]) -> (@MainActor () -> [OrcaMenuElement])? {
        preview ? nil : content
    }
}

/// What the filament column of a row shows and sets: the filament the item
/// prints with, where 0 is the "default" the desktop list shows for an item that
/// follows what it belongs to.
struct ExtruderColumn {
    var number: Int
    var filaments: [Color]
    /// A modifier or a range may follow its object; an object or a part of the model always shows a filament.
    var allowDefault: Bool
    var onPick: (Int) -> Void

    init(number: Int, filaments: [Color], allowDefault: Bool, onPick: @escaping (Int) -> Void) {
        self.number = number
        self.filaments = filaments
        self.allowDefault = allowDefault
        self.onPick = onPick
    }
}

/// OrcaSlicer's filament column (colFilament): the desktop cell opens a combo
/// box of the plate's filaments over the row (ObjectList::extruder_editing).
/// Here the cell is a swatch in the colour of the filament, which opens that
/// list where a finger can reach it.
///
/// iOS: the list is iOS's menu, which a tap on the swatch opens (SwiftUI's Menu).
private struct FilamentColumn: View {
    let column: ExtruderColumn
    let enabled: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(_ column: ExtruderColumn, _ enabled: Bool) {
        self.column = column
        self.enabled = enabled
    }

    var body: some View {
        let colors = theme.colors
        let column = column
        let enabled = enabled
        Menu {
            OrcaMenuContent {
                if column.allowDefault {
                    OrcaMenuItem(catalog.translate("default"), onClick: { column.onPick(0) }, enabled: enabled)
                }
                for (index, color) in column.filaments.enumerated() {
                    OrcaMenuItem(String(index + 1), onClick: { column.onPick(index + 1) }, enabled: enabled, leading: .filamentSlot(index + 1, color))
                }
            }
        } label: {
            Group {
                if column.number == 0 {
                    // "default": the item takes the filament of what it belongs to.
                    Text("—")
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                        .frame(width: 22, height: 22)
                        .overlay(Rectangle().strokeBorder(colors.border, lineWidth: 1))
                } else {
                    OrcaFilamentSlot(column.number, color: column.filaments.getOrNull(column.number - 1) ?? colors.accent)
                }
            }
            // clickable(): the menu's label ripples itself, as a menu hands
            // its button style to its items too.
            .indication()
        }
        .menuStyle(.button)
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .padding(.trailing, 4)
    }
}

/// ObjectDataViewModel::UpdateBitmapForNode() of a volume: the lock of a part
/// of a cut on its model parts and negative volumes, then its type's bitmap,
/// a text's or an SVG's by its type (get_text_volume_bitmaps(),
/// get_svg_volume_bitmaps()) and any other's by its type (get_volume_bitmaps()).
private func volumeIcons(_ plateObject: PlateObject, _ part: ObjectPart) -> [OrcaIconName] {
    let lock: OrcaIconName? = plateObject.isCut && (part.type == .part || part.type == .negative) ? .cut : nil
    let type: OrcaIconName = switch part.emboss?.kind {
    case .text?:
        switch part.type {
        case .negative: .addTextNegative
        case .modifier: .addTextModifier
        default: .addTextPart
        }
    case .svg?:
        switch part.type {
        case .negative: .svgNegative
        case .modifier: .svgModifier
        default: .svgPart
        }
    case nil:
        switch part.type {
        case .part: .menuAddPart
        case .negative: .menuAddNegative
        case .modifier: .menuAddModifier
        case .supportBlocker: .menuSupportBlocker
        case .supportEnforcer: .menuSupportEnforcer
        // Every Precise Seam subtype has its own icon (ADD_VOLUME_MENU_ITEMS).
        case .preciseSeamCenter: .menuPreciseSeamCenter
        case .preciseSeamLeft: .menuPreciseSeamLeft
        case .preciseSeamRight: .menuPreciseSeamRight
        case .preciseSeamEnforced: .menuPreciseSeamEnforced
        case .preciseSeamBlocked: .menuPreciseSeamBlocked
        case .preciseSeamNeutral: .menuPreciseSeamNeutral
        }
    }
    return [lock, type].compactMap { $0 }
}

extension ObjectListActions {
    /// What the object menu does for the object of the copy `id`, selected with its `copies`, in the list.
    fileprivate func menuOf(
        id: PlateInstanceId,
        name: String,
        copies: Set<Int>,
        delete: @escaping () -> Void,
        invalidateCutInfo: @escaping () -> Void,
        editText: (() -> Void)?,
        editSvg: (() -> Void)?,
        onChooseShape: @escaping (ScenePath, VolumeType) -> Void,
        onAskNumberOfInstances: @escaping (ScenePath) -> Void,
        onAskClone: @escaping (ScenePath) -> Void
    ) -> ObjectMenuActions {
        // copies.mapTo(LinkedHashSet()): the copies in their order.
        let selected = LinkedHashSet(copies.sorted().map { PlateInstanceId(mesh: id.mesh, instance: $0) })
        return ObjectMenuActions(
            cut: { self.copyObjects(selected, true) },
            copy: { self.copyObjects(selected, false) },
            paste: { self.paste(id) },
            addInstance: { self.addInstance(id.mesh) },
            removeInstance: { self.removeInstance(id.mesh) },
            setNumberOfInstances: { onAskNumberOfInstances(id.mesh) },
            fillBedWithInstances: { self.fillBed(id.mesh) },
            setAsIndividual: { self.setAsIndividual(id.mesh, copies) },
            clone: { onAskClone(id.mesh) },
            center: { self.manipulate(id, .center) },
            drop: { self.manipulate(id, .drop) },
            mirror: { self.manipulate(id, .mirror(Manipulation.Mirror(axis: $0))) },
            delete: delete,
            addPart: { onChooseShape(id.mesh, $0) },
            addHeightRange: { self.addRange(id.mesh, nil) },
            setAutoDrop: { self.setWholeObjectAutoDrop(id.mesh, $0) },
            edit: { self.editObject(id.mesh, $0, nil) },
            simplify: { self.simplifyObject(id.mesh) },
            setPrintable: { self.setObjectPrintable(id.mesh, $0) },
            setFilament: { self.setObjectExtruder(id.mesh, $0) },
            toggleFlushOption: { self.toggleFlushOption(id.mesh, $0) },
            editProcessSettings: { self.editProcessSettings(.object(SettingsItem.Object(mesh: id.mesh))) },
            copyProcessSettings: { self.copyProcessSettings(.object(SettingsItem.Object(mesh: id.mesh))) },
            pasteProcessSettings: { self.pasteProcessSettings(.object(SettingsItem.Object(mesh: id.mesh))) },
            reloadFromDisk: { self.reloadFromDisk(id.mesh, nil) },
            replace: { self.replaceVolume(id, 0) },
            replaceAll: { self.replaceAllVolumes(id) },
            export: { self.exportObject(id.mesh, $0, name) },
            invalidateCutInfo: invalidateCutInfo,
            editText: editText,
            editSvg: editSvg,
            editInParameterTable: { self.editInParameterTable(.object(SettingsItem.Object(mesh: id.mesh))) }
        )
    }
}

extension PlateObject {
    /// can_add_volumes_to_object(): an object with parts lists its volumes; a part
    /// of a cut only while more than its own solid mesh is left besides the connectors.
    func listsVolumes() -> Bool {
        if parts.isEmpty { return false }
        if !isCut { return true }
        let listed = (0...parts.count).compactMap { volumeAt($0) }.filter { !$0.cutInfo.connector }
        return listed.contains { $0.type != .part } || listed.count > 1
    }
}

extension ObjectListPlate {
    /// ObjectDataViewModel::AddPlate(): "Plate N", and the plate's name after it.
    func itemName(catalog: OrcaCatalog) -> String {
        "\(catalog.translate("Plate")) \(index + 1)" + (name.isEmpty ? "" : " (\(name))")
    }
}

extension ModelSettings {
    /// SettingsFactory::get_bundle(): what an item's overrides are named after.
    /// Only the settings the tabs hold fall into a category, so an item that
    /// overrides nothing else — the filament it prints with, which has a column of
    /// its own — has no lock on its row.
    func categories(_ definitions: LinkedHashMap<String, SettingDefinition>) -> [String] {
        Compose.distinct(values.keys.compactMap { key in definitions[key].flatMap { $0.category.isEmpty ? nil : $0.category } })
    }
}

extension LayerRange {
    /// ObjectList::add_settings_item() of a height range: its layer_height counts
    /// only while it is not its object's own (TabPrintModel's config: the object's
    /// value, or the process preset's `processLayerHeight`).
    fileprivate func settingsCategories(_ owner: PlateObject, _ processLayerHeight: String?, _ definitions: LinkedHashMap<String, SettingDefinition>) -> [String] {
        let own = settings.values[layerHeight].flatMap { $0.toDoubleOrNull() }
        let objects = (owner.settings.values[layerHeight] ?? processLayerHeight).flatMap { $0.toDoubleOrNull() }
        var counted = settings
        if let own, own == objects { counted.values.removeValue(forKey: layerHeight) }
        return counted.categories(definitions)
    }
}

private let layerHeight = "layer_height"

/// ObjectList::get_mesh_errors_info() of an item: its tooltip, and the repair a
/// tap on its warning icon runs; null for a mesh that is manifold and was not
/// repaired.
private final class MeshWarning {
    let tooltip: String
    let onRepair: () -> Void

    init(_ tooltip: String, _ onRepair: @escaping () -> Void) {
        self.tooltip = tooltip
        self.onRepair = onRepair
    }
}

/// iOS: `catalog` stands in for the composition, which Kotlin's orcaString() and orcaText() read.
private func meshWarning(_ errors: MeshErrors, _ catalog: OrcaCatalog, _ onRepair: @escaping () -> Void) -> MeshWarning? {
    if errors.manifold && !errors.repaired { return nil }
    var tooltip = ""
    if errors.repaired {
        let count = errors.repairedCount
        tooltip += catalog.format(OrcaText(msgid: "%1$d error repaired", args: [String(count)], msgidPlural: "%1$d errors repaired", count: Int64(count)))
        tooltip += "\n"
    }
    if !errors.manifold {
        tooltip += catalog.translate("Remaining errors") + ":\n\t"
        let edges = errors.openEdges
        tooltip += catalog.format(OrcaText(msgid: "%1$d non-manifold edge", args: [String(edges)], msgidPlural: "%1$d non-manifold edges", count: edges))
        tooltip += "\n"
    }
    tooltip += "\n" + catalog.translate("Click the icon to repair model object")
    return MeshWarning(tooltip, onRepair)
}

/// A row of the object list: the expander of a container, the item's icons and
/// name, the marks of its columns, its filament, its settings lock, and its
/// printable check box.
///
/// iOS: a tap selects the row and a second one soon after activates it; a long
/// press opens the row's menu, iOS's own at the row's top left as
/// OrcaContextMenu opens at IntOffset.Zero, or, on a row that can be dragged,
/// starts the drag of the finger that held it, which goes onto the row it is
/// dropped on. UIKit's recognizers take the touches (RowTap, RowHold), so a
/// finger that moves before the press is long scrolls the list.
private struct ObjectListRow: View {
    let name: String
    /// The bitmaps before the name (ObjectDataViewModelNode's m_bmp), in their own colours but for `iconTint`.
    let icons: [OrcaIconName]
    let selected: Bool
    let hasSettings: Bool
    /// The level of the tree the row stands at: 0 for a plate.
    let depth: Int
    /// Compose's Color.Unspecified is nil: the icons in their own colours.
    let iconTint: Color?
    /// Whether the container is unfolded; null for a row with nothing under it.
    let expanded: Bool?
    let onExpand: () -> Void
    /// colEditing's click: the item's settings reset; null leaves the icon a mark.
    let onResetSettings: (() -> Void)?
    /// The mesh's errors (ObjectDataViewModel's warning icon); null for none.
    let warning: MeshWarning?
    /// Null on a row of several copies that differ; absent on a row without the check box.
    let printable: Bool?
    let showPrintable: Bool
    /// The filament column (colFilament), which only the rows that take one have.
    let extruder: ExtruderColumn?
    /// The cells of the object's columns the list shows; null for an empty one.
    let columns: [RowIcon?]
    let enabled: Bool
    let onClick: () -> Void
    /// wxEVT_DATAVIEW_ITEM_ACTIVATED: a second tap on the row; null for a row it does nothing on.
    let onDoubleClick: (() -> Void)?
    let onLongClick: () -> Void
    let onPrintable: (Bool) -> Void
    /// ObjectList::OnBeginDrag(): the row a finger may drag onto another; null for one that stays.
    let drag: RowDrag?
    /// The row's menu; null for none, as Preview opens none.
    let menu: (@MainActor () -> [OrcaMenuElement])?
    @State private var menuOpen = false
    /// What the gestures keep between their events, which no drawing reads.
    @State private var touch = RowTouch()
    /// LocalHapticFeedback's LongPress, once per drag a long press starts.
    @State private var holds = 0
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    // Compose's `modifier` goes: SwiftUI modifies the row from outside.
    init(
        name: String,
        icons: [OrcaIconName],
        selected: Bool,
        hasSettings: Bool,
        depth: Int,
        iconTint: Color? = nil,
        expanded: Bool? = nil,
        onExpand: @escaping () -> Void = {},
        onResetSettings: (() -> Void)? = nil,
        warning: MeshWarning? = nil,
        printable: Bool? = nil,
        showPrintable: Bool = false,
        extruder: ExtruderColumn? = nil,
        columns: [RowIcon?] = [],
        enabled: Bool = true,
        onClick: @escaping () -> Void,
        onDoubleClick: (() -> Void)? = nil,
        onLongClick: @escaping () -> Void = {},
        onPrintable: @escaping (Bool) -> Void = { _ in },
        drag: RowDrag? = nil,
        menu: (@MainActor () -> [OrcaMenuElement])? = nil
    ) {
        self.name = name
        self.icons = icons
        self.selected = selected
        self.hasSettings = hasSettings
        self.depth = depth
        self.iconTint = iconTint
        self.expanded = expanded
        self.onExpand = onExpand
        self.onResetSettings = onResetSettings
        self.warning = warning
        self.printable = printable
        self.showPrintable = showPrintable
        self.extruder = extruder
        self.columns = columns
        self.enabled = enabled
        self.onClick = onClick
        self.onDoubleClick = onDoubleClick
        self.onLongClick = onLongClick
        self.onPrintable = onPrintable
        self.drag = drag
        self.menu = menu
    }

    var body: some View {
        let colors = theme.colors
        let row = drag?.row
        let shared = drag?.drag
        let dropTarget = row != nil && shared?.target == row
        HStack(spacing: 0) {
            // The tree's expander, which folds the rows under a container away.
            if let expanded {
                Button(action: onExpand) {
                    OrcaIconView(.hmsArrow, tint: colors.textSide, size: 12)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .frame(width: 24)
                        .frame(minHeight: 40)
                }
                .buttonStyle(.iconClickable)
                .accessibilityLabel(expanded ? SidebarStrings.objectListCollapse : SidebarStrings.objectListExpand)
            } else {
                Color.clear.frame(width: 24, height: 40)
            }
            if let warning {
                // ObjectList::list_manipulation(): a click on the warning icon repairs the item.
                Button(action: warning.onRepair) {
                    OrcaIconView(.objWarning, size: theme.dimensions.iconSmall)
                }
                .buttonStyle(.iconClickable)
                .disabled(!enabled)
                .accessibilityLabel(warning.tooltip)
                .padding(.trailing, 8)
            }
            ForEach(icons.indices, id: \.self) { index in
                OrcaIconView(icons[index], tint: iconTint, size: theme.dimensions.iconSmall)
                    .padding(.trailing, 6)
            }
            Text(name)
                .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                .font(theme.typography.body14)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, 2)
                .padding(.trailing, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The row's semantics: role Button, its click; VoiceOver's double
                // tap and hold reaches the long press of the row.
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { onClick() }
            ForEach(columns.indices, id: \.self) { index in
                if let cell = columns[index] {
                    let icon = OrcaIconView(cell.icon, size: theme.dimensions.iconSmall)
                        .frame(width: columnWidth)
                        .frame(minHeight: 40)
                    if let onCellClick = cell.onClick {
                        Button(action: onCellClick) { icon }
                            .buttonStyle(.iconClickable)
                            .disabled(!enabled)
                            .accessibilityLabel(cell.description)
                    } else {
                        icon
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(cell.description)
                    }
                } else {
                    Color.clear.frame(width: columnWidth, height: 0)
                }
            }
            if let extruder {
                FilamentColumn(extruder, enabled)
            }
            if hasSettings {
                // ObjectDataViewModelNode::set_action_icon(): the item has settings of
                // its own, which a tap on its lock resets; a touch target of its own
                // keeps the filament column beside it from taking the tap.
                let lock = OrcaIconView(.lockNormal, size: theme.dimensions.iconSmall)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 8)
                let description = catalog.translate("Click the icon to reset all settings of the object")
                if let onResetSettings {
                    Button(action: onResetSettings) { lock }
                        .buttonStyle(.iconClickable)
                        .disabled(!enabled)
                        .accessibilityLabel(description)
                } else {
                    lock
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(description)
                }
            }
            if showPrintable {
                OrcaCheckBox(checked: printable, onCheckedChange: onPrintable, enabled: enabled)
            }
        }
        .padding(.leading, CGFloat(4 + depth * 16))
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .contentShape(Rectangle())
        // A tap selects the row, a second one soon after activates it, and a
        // long press opens its menu, which acts on the object it was opened
        // over; a row held and moved goes onto the row it is dropped on
        // (OnBeginDrag(), OnDropPossible(), OnDrop()).
        //
        // iOS: SwiftUI's LongPressGesture sequenced before a DragGesture, with an
        // exclusive TapGesture after it, got no touch of the row in the list's
        // scroll view, neither the tap nor the long press, and kept the list from
        // scrolling under the finger.
        #if canImport(UIKit)
        .gesture(RowTap(onTap: tapped))
        .gesture(RowHold(onBegan: held, onChanged: moved, onEnded: release))
        #endif
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { bounds in
            touch.top = bounds.minY
            if let row, let shared { shared.bounds[row] = bounds }
        }
        .onDisappear {
            if let row, let shared { shared.bounds.removeValue(forKey: row) }
        }
        .background(selected || dropTarget ? colors.accentSelected : Color.clear)
        .overlay {
            if dropTarget { Rectangle().strokeBorder(colors.accent, lineWidth: 2).allowsHitTesting(false) }
        }
        .opacity(row != nil && shared?.dragged == row ? 0.5 : 1)
        .sensoryFeedback(.impact(weight: .medium), trigger: holds)
        // The menu's items are made while it is open alone.
        .orcaContextMenu(expanded: menuOpen && menu != nil, position: .zero, onDismissRequest: { menuOpen = false }) {
            menuOpen ? menu?() ?? [] : []
        }
    }

    /// The press lifted before it was long: a click, and a second one soon after
    /// activates the row. `down` is when its finger went down (awaitFirstDown()),
    /// which a second tap counts from.
    private func tapped(down: TimeInterval) {
        // A press that was held is no tap: Kotlin's gesture ends with the long press.
        if touch.heldAt >= down { return }
        let now = ProcessInfo.processInfo.systemUptime
        onClick()
        if let activate = onDoubleClick, down - touch.lastTap <= doubleTapTimeout {
            touch.lastTap = 0
            activate()
        } else {
            touch.lastTap = now
        }
    }

    /// awaitLongPressOrCancellation() returned the held finger.
    private func held() {
        touch.heldAt = ProcessInfo.processInfo.systemUptime
        onLongClick()
        guard let dragging = drag, dragging.drag.enabled else {
            if menu != nil { menuOpen = true }
            return
        }
        holds &+= 1
        touch.moved = false
        touch.dragging = dragging
        if dragging.drag.dragged != dragging.row { dragging.drag.dragged = dragging.row }
    }

    /// drag(held.id) { change -> … }: the finger moved, past the touch slop once,
    /// onto the row under it; `start` is where it held the row, both in the row's space.
    private func moved(from start: CGPoint, to location: CGPoint) {
        guard let dragging = touch.dragging else { return }
        let distance = hypot(location.x - start.x, location.y - start.y)
        if !touch.moved && distance > touchSlop { touch.moved = true }
        if touch.moved {
            let under = dragging.drag.rowAt(touch.top + location.y)
            let target = under.flatMap { $0 != dragging.row && dragging.drag.canDrop(dragging.row, $0) ? $0 : nil }
            // mutableStateOf() tells its readers of a new value alone.
            if dragging.drag.target != target { dragging.drag.target = target }
        }
    }

    /// The finger lifted (`completed`), or the system took the touch: a row held
    /// without moving opens its menu, one dropped onto a row it may go on goes there.
    private func release(completed: Bool) {
        guard let dragging = touch.dragging else { return }
        touch.dragging = nil
        let target = dragging.drag.target
        if dragging.drag.dragged != nil { dragging.drag.dragged = nil }
        if dragging.drag.target != nil { dragging.drag.target = nil }
        if !touch.moved {
            if menu != nil { menuOpen = true }
        } else if completed, let target {
            dragging.drag.onDrop(dragging.row, target)
        }
    }
}

/// What a row's gestures keep between their events: Kotlin's `top` and the
/// locals of its pointerInput, which no drawing reads.
@MainActor
private final class RowTouch {
    /// The row's top in the window (boundsInWindow()), which the finger's height on it adds to.
    var top: CGFloat = 0
    /// When the last tap lifted, which a second one counts from.
    var lastTap: TimeInterval = 0
    /// When the last long press began, which ends the tap of its finger.
    var heldAt: TimeInterval = -1
    /// The drag a long press started, and whether the finger moved past the touch slop.
    var dragging: RowDrag?
    var moved = false
}

/// ViewConfiguration's doubleTapTimeoutMillis of Compose: 300 ms.
private let doubleTapTimeout: TimeInterval = 0.3

/// ViewConfiguration's touchSlop: 8 dp, past which a held finger moves the row
/// and a finger that has not held it yet scrolls the list.
private let touchSlop: CGFloat = 8

/// The long press: iOS's own (UILongPressGestureRecognizer's 0.5 s), as
/// Compose's ViewConfiguration takes Android's.
private let longPressTimeout: Double = 0.5

#if canImport(UIKit)
/// A tap of the row, the finger up before the press is long: UIKit's tap,
/// which fails once the finger moves; a press held long enough the row takes
/// for no tap (RowTouch.heldAt).
private struct RowTap: UIGestureRecognizerRepresentable {
    /// The tap, with the time its finger went down (the system's uptime).
    let onTap: (_ down: TimeInterval) -> Void

    func makeUIGestureRecognizer(context: Context) -> RowTapRecognizer {
        RowTapRecognizer()
    }

    func handleUIGestureRecognizerAction(_ recognizer: RowTapRecognizer, context: Context) {
        if recognizer.state == .ended { onTap(recognizer.down ?? ProcessInfo.processInfo.systemUptime) }
    }
}

private final class RowTapRecognizer: UITapGestureRecognizer {
    /// When the finger went down: a UIEvent's timestamp counts the system's uptime.
    private(set) var down: TimeInterval?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        down = event.timestamp
        super.touchesBegan(touches, with: event)
    }
}

/// awaitLongPressOrCancellation() and the drag of the finger that held the
/// row: UIKit's long press, which fails when the finger moves past the touch
/// slop before it is long (the list scrolls), and then reports the finger as
/// it moves until it lifts (`completed`) or the system takes the touch.
private struct RowHold: UIGestureRecognizerRepresentable {
    let onBegan: () -> Void
    /// Where the finger held the row and where it is, in the row's space.
    let onChanged: (_ start: CGPoint, _ location: CGPoint) -> Void
    let onEnded: (_ completed: Bool) -> Void

    final class Coordinator {
        var start = CGPoint.zero
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = longPressTimeout
        recognizer.allowableMovement = touchSlop
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let location = context.converter.localLocation
        switch recognizer.state {
        case .began:
            context.coordinator.start = location
            onBegan()
        case .changed: onChanged(context.coordinator.start, location)
        case .ended: onEnded(true)
        case .cancelled, .failed: onEnded(false)
        default: break
        }
    }
}
#endif

/// The width of a column's cell, a finger's reach.
private let columnWidth: CGFloat = 32

/// A row the list lets a finger drag (ObjectList::OnBeginDrag()): an object, or a volume of one.
enum DragRow: Hashable, Sendable {
    case object(Object)
    case volume(Volume)

    struct Object: Hashable, Sendable {
        var mesh: ScenePath

        init(mesh: ScenePath) {
            self.mesh = mesh
        }
    }

    struct Volume: Hashable, Sendable {
        var mesh: ScenePath
        var index: Int

        init(mesh: ScenePath, index: Int) {
            self.mesh = mesh
            self.index = index
        }
    }
}

/// The drag of a row of the object list: where the rows stand in the window,
/// the row a finger holds, and the row under it that it may drop on
/// (ObjectList::m_dragged_data). The list sets whether rows may be dragged and
/// the rules of `canDrop` and `onDrop`.
///
/// iOS: the sidebar keeps it in its state (`@State private var rowDrag =
/// ObjectListDrag()`); the rows' bounds are in the global coordinate space.
@MainActor
@Observable
final class ObjectListDrag {
    @ObservationIgnored var bounds: [DragRow: CGRect] = [:]
    var dragged: DragRow?
    var target: DragRow?
    @ObservationIgnored var enabled = true
    @ObservationIgnored var canDrop: (_ row: DragRow, _ target: DragRow) -> Bool = { _, _ in false }
    @ObservationIgnored var onDrop: (_ row: DragRow, _ target: DragRow) -> Void = { _, _ in }

    init() {}

    /// The row at the height `y` of the window.
    func rowAt(_ y: CGFloat) -> DragRow? {
        bounds.first { y >= $0.value.minY && y < $0.value.maxY }?.key
    }
}

/// A draggable row: which one it is, and the drag the list's rows share.
final class RowDrag {
    let row: DragRow
    let drag: ObjectListDrag

    init(row: DragRow, drag: ObjectListDrag) {
        self.row = row
        self.drag = drag
    }
}

/// Kotlin's list functions the object list uses.
private enum Compose {
    /// Kotlin's `list - element`: the list without the first occurrence of `element`.
    static func minus<T: Equatable>(_ list: [T], _ element: T) -> [T] {
        var result = list
        if let index = result.firstIndex(of: element) { result.remove(at: index) }
        return result
    }

    /// Kotlin's distinct(): the values in their order, each once.
    static func distinct<T: Hashable>(_ values: [T]) -> [T] {
        var seen = Set<T>()
        return values.filter { seen.insert($0).inserted }
    }
}
