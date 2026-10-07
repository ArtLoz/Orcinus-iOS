// Port of :domain plate/ObjectTable.kt of the Android version.

import CoreModel
import Foundation

/// ObjectGridTable::GridColType: the columns of OrcaSlicer's Parameter Table
/// (GUI_ObjectTable.cpp) in their order, with the key of the setting their
/// cells show (ObjectGridCol::key) and whether only an object's row has them
/// (ObjectGridCol::b_for_object).
public enum ObjectTableColumn: Hashable, Sendable, CaseIterable {
    case printable
    case plate
    case name
    case filament
    case layerHeight
    case wallLoops
    case fillDensity
    case support
    case brim
    case outerWallSpeed

    public var key: String {
        switch self {
        case .printable: "printable"
        case .plate: "plate_index"
        case .name: "name"
        case .filament: "extruder"
        case .layerHeight: "layer_height"
        case .wallLoops: "wall_loops"
        case .fillDensity: "sparse_infill_density"
        case .support: "enable_support"
        case .brim: "brim_type"
        case .outerWallSpeed: "outer_wall_speed"
        }
    }

    public var forObject: Bool {
        switch self {
        case .printable: true
        case .plate: true
        case .name: false
        case .filament: false
        case .layerHeight: true
        case .wallLoops: false
        case .fillDensity: false
        case .support: true
        case .brim: true
        case .outerWallSpeed: false
        }
    }

    /// A setting of the process the row's ModelConfig overrides (b_from_config),
    /// with its reset column after it; ObjectTablePanel::load_data() hides the
    /// reset columns of the printable state and of the filament.
    public var isSetting: Bool { ordinal >= ObjectTableColumn.layerHeight.ordinal }

    /// ObjectGridTable::sort_by_col() sorts by the plate, the name and the filament alone.
    public var sortable: Bool { self == .plate || self == .name || self == .filament }

    /// ConfigOption::operator==() of two values of the column, as the settings write them ("0.2", "3", "15%", "1", "auto_brim").
    public func sameValue(_ a: String?, _ b: String?) -> Bool { isNumber ? a?.toSettingNumber() == b?.toSettingNumber() : a == b }

    private var isNumber: Bool { self == .layerHeight || self == .wallLoops || self == .fillDensity || self == .outerWallSpeed }
}

extension String {
    /// A value of a number setting as the settings write it ("0.2", "15%"), or as
    /// a field takes it, with a decimal comma (TextCtrl::get_value()); null for no number.
    public func toSettingNumber() -> Double? {
        let trimmed = trim()
        let number = (trimmed.hasSuffix("%") ? String(trimmed.dropLast()) : trimmed).trim().replacingOccurrences(of: ",", with: ".")
        // Double() stands for Kotlin's toDoubleOrNull(), which also takes an f or d suffix
        // and spells infinity and NaN only "Infinity" and "NaN".
        return Double(number)
    }
}

/// ObjectGridTable::ObjectGridRow: a row of the table, of an object or of one
/// of its volumes. [values] are what the cells of the settings show and
/// [originals] what their reset icons bring back (ori_layer_height and the
/// others): an object's the edited process preset's, a volume's its object's.
public struct ObjectTableRow: Hashable, Sendable {
    public var mesh: ScenePath
    /// The volume's place in ModelObject::volumes (volume_id); null for the object's own row.
    public var volume: Int?
    /// ModelVolume::type() of a volume's row; null for an object's.
    public var volumeType: VolumeType?
    /// PartPlateList::find_instance_belongs() of the object's first copy; null for "Outside".
    public var plate: Int?
    /// ModelInstance::printable of the object's first copy.
    public var printable: Bool
    /// The filament the row prints with, from 1: a volume's own, or its object's.
    public var filament: Int
    /// A volume with a filament of its own, other than its object's.
    public var ownFilament: Bool
    public var values: LinkedHashMap<ObjectTableColumn, String>
    public var originals: LinkedHashMap<ObjectTableColumn, String>

    public init(
        mesh: ScenePath,
        volume: Int? = nil,
        volumeType: VolumeType? = nil,
        plate: Int? = nil,
        printable: Bool = true,
        filament: Int = 1,
        ownFilament: Bool = false,
        values: LinkedHashMap<ObjectTableColumn, String> = [:],
        originals: LinkedHashMap<ObjectTableColumn, String> = [:]
    ) {
        self.mesh = mesh
        self.volume = volume
        self.volumeType = volumeType
        self.plate = plate
        self.printable = printable
        self.filament = filament
        self.ownFilament = ownFilament
        self.values = values
        self.originals = originals
    }

    /// The item of the object list whose ModelConfig the row edits.
    public var item: SettingsItem {
        if let volume { return .volume(SettingsItem.Volume(id: ObjectPartId(mesh: mesh, index: volume))) }
        return .object(SettingsItem.Object(mesh: mesh))
    }

    /// ObjectGridTable::IsEmptyCell(): a volume's row has no cell in the columns of an object.
    public func shows(_ column: ObjectTableColumn) -> Bool { volume == nil || !column.forObject }

    /// GridCellIconRenderer: the reset icon of a setting whose value is not the one it takes.
    public func modified(_ column: ObjectTableColumn) -> Bool {
        column.isSetting && shows(column) && !column.sameValue(values[column], originals[column])
    }

    /// ObjectTablePanel::load_data(): the cells that edit, which are all but the
    /// plate's; a volume that takes no filament (a negative volume or a support
    /// blocker or enforcer) has no filament editor.
    public func editable(_ column: ObjectTableColumn) -> Bool {
        guard shows(column) else { return false }
        return switch column {
        case .plate: false
        case .filament: volumeType == nil || volumeType == .part || volumeType == .modifier
        default: true
        }
    }
}

extension PlateState {
    /// ObjectGridTable::construct_object_configs(): a row for every object of the
    /// plate in its order and, once an object has several volumes, a row for each
    /// of them after it. A setting the row's item does not override shows what it
    /// takes: a volume its object's, and an object the edited process preset's,
    /// as the process tab shows it.
    public func objectTableRows() -> [ObjectTableRow] {
        let process = LinkedHashMap(settings.map { ($0, presetValue(.print, $0.key) ?? "") })
        return objects.flatMap { plateObject -> [ObjectTableRow] in
            let first = plateObject.instances[0]
            let plate = plateOf(first)
            let values = LinkedHashMap(settings.map { ($0, plateObject.settings.values[$0.key] ?? process[$0]!) })
            let objectRow = ObjectTableRow(
                mesh: plateObject.mesh,
                plate: plate,
                printable: first.printable,
                // An object without a filament prints with the first one.
                filament: plateObject.extruderNumber,
                values: values,
                originals: process
            )
            let volumes: [ObjectTableRow] = plateObject.parts.isEmpty ? [] : (0...plateObject.parts.count).compactMap { at in
                guard let volume = plateObject.volumeAt(at) else { return nil }
                // A volume's filament 0, or its object's, is no filament of its own.
                let own = volume.settings.extruderNumber
                return ObjectTableRow(
                    mesh: plateObject.mesh,
                    volume: at,
                    volumeType: volume.type,
                    plate: plate,
                    printable: first.printable,
                    filament: own > 0 ? own : objectRow.filament,
                    ownFilament: own > 0 && own != objectRow.filament,
                    values: LinkedHashMap(settings.map { ($0, volume.settings.values[$0.key] ?? values[$0]!) }),
                    originals: values
                )
            }
            return [objectRow] + volumes
        }
    }
}

/// The columns of the settings, whose values the rows hold.
private let settings = ObjectTableColumn.allCases.filter(\.isSetting)

/// The order the table shows its objects in, which each sort starts from, as
/// sort_row_data() sorts the rows as they stand; and ObjectGridTable's
/// m_sort_col: the column last sorted ascending, which a second sort by it
/// turns descending and forgets, PRINTABLE after sort_by_default().
public struct ObjectTableOrder: Hashable, Sendable {
    public var objects: [ScenePath]
    public var sortColumn: ObjectTableColumn?

    public init(objects: [ScenePath] = [], sortColumn: ObjectTableColumn? = nil) {
        self.objects = objects
        self.sortColumn = sortColumn
    }

    /// The rows in this order, each object's volumes after it; objects the order has yet to know follow in the plate's.
    public func arrange(_ rows: [ObjectTableRow]) -> [ObjectTableRow] {
        let position = LinkedHashMap(objects.enumerated().map { index, mesh in (mesh, index) })
        return rows.sortedObjects { (position[$0.mesh] ?? Int.max) < (position[$1.mesh] ?? Int.max) }
    }

    /// ObjectGridTable::sort_by_default(): by plate, "Outside" last, then by name.
    public func byDefault(_ rows: [ObjectTableRow], _ name: (ObjectTableRow) -> String) -> ObjectTableOrder {
        ObjectTableOrder(
            objects: arrange(rows).sortedObjects { $0.plateNumber != $1.plateNumber ? $0.plateNumber < $1.plateNumber : kotlinLess(name($0), name($1)) }
                .objectMeshes(),
            sortColumn: .printable
        )
    }

    /// ObjectGridTable::sort_by_col(): ascending by [column], or descending
    /// when it was the last one sorted ascending. The plate's ties go by name;
    /// the filaments compare as text (std::to_string), as the desktop app does.
    public func by(_ column: ObjectTableColumn, _ rows: [ObjectTableRow], _ name: @escaping (ObjectTableRow) -> String) -> ObjectTableOrder {
        let ascending: (ObjectTableRow, ObjectTableRow) -> Bool
        switch column {
        case .name: ascending = { kotlinLess(name($0), name($1)) }
        case .filament: ascending = { kotlinLess(String($0.filament), String($1.filament)) }
        case .plate: ascending = { $0.plateNumber != $1.plateNumber ? $0.plateNumber < $1.plateNumber : kotlinLess(name($0), name($1)) }
        default: return self
        }
        let descending = column == sortColumn
        let sorted = arrange(rows).sortedObjects(descending ? { ascending($1, $0) } : ascending)
        return ObjectTableOrder(objects: sorted.objectMeshes(), sortColumn: descending ? nil : column)
    }

    // The companion object.

    /// ObjectGridTable::plate_outside sorts as plate 100.
    fileprivate static let outside = 100
}

// ObjectTableOrder's private member extensions.
private extension [ObjectTableRow] {
    func objectMeshes() -> [ScenePath] { filter { $0.volume == nil }.map(\.mesh) }
}

private extension ObjectTableRow {
    var plateNumber: Int { plate.map { $0 + 1 } ?? ObjectTableOrder.outside }
}

private extension [ObjectTableRow] {
    /// ObjectGridTable::sort_row_data(): the object rows sorted, each followed by its volumes as they stood.
    func sortedObjects(_ comparator: (ObjectTableRow, ObjectTableRow) -> Bool) -> [ObjectTableRow] {
        let volumes = LinkedHashMap(grouping: filter { $0.volume != nil }, by: \.mesh)
        return filter { $0.volume == nil }.stableSorted(by: comparator).flatMap { [$0] + (volumes[$0.mesh] ?? []) }
    }
}

/// Kotlin's String.compareTo(), which compareBy() and thenBy() compare text with: by UTF-16 units.
private func kotlinLess(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }

/// What OrcaSlicer's Parameter Table does to the plate (ObjectGridTable): a
/// selected cell selects its row's object or volume in the object list
/// (OnSelectCell()), and an edit writes into the row's ModelConfig. A setting
/// goes through the settings tab of the row's item, which checks the value and
/// corrects the others as the table's side panel does with its ConfigManipulation
/// (ObjectTableSettings::update_config_values()); every edit is one step of
/// Undo, as the side panel's "Change Option" is.
public final class ObjectTableUseCase: Sendable {
    private let repository: PlateRepository
    private let settingsTabs: PresetSettingsTabs
    private let selectPlateObject: SelectPlateObjectUseCase
    private let selectObjectPart: SelectObjectPartUseCase
    private let setPlateObjectPrintable: SetPlateObjectPrintableUseCase
    private let renamePlateItem: RenamePlateItemUseCase

    public init(
        repository: PlateRepository,
        settingsTabs: PresetSettingsTabs,
        selectPlateObject: SelectPlateObjectUseCase,
        selectObjectPart: SelectObjectPartUseCase,
        setPlateObjectPrintable: SetPlateObjectPrintableUseCase,
        renamePlateItem: RenamePlateItemUseCase
    ) {
        self.repository = repository
        self.settingsTabs = settingsTabs
        self.selectPlateObject = selectPlateObject
        self.selectObjectPart = selectObjectPart
        self.setPlateObjectPrintable = setPlateObjectPrintable
        self.renamePlateItem = renamePlateItem
    }

    /// OnSelectCell(): ObjectList::select_items() of the row's object, over its first copy as the list picks it, or of its volume.
    public func select(_ item: SettingsItem) {
        switch item {
        case .object(let object): selectPlateObject(PlateInstanceId(mesh: object.mesh))
        case .volume(let volume): selectObjectPart(volume.id)
        case .layer: break
        }
    }

    /// SetValue() of a setting's cell: a value the row takes anyway is no
    /// override of its own (update_value_to_config() erases the key), any other
    /// is written; a density outside 0 to 100 % is refused. The tab reads
    /// [text] as its field does, and says when it is no value.
    public func change(_ item: SettingsItem, _ column: ObjectTableColumn, _ text: String) {
        if !column.isSetting { return }
        guard let row = repository.state.value.objectTableRows().first(where: { $0.item == item }), row.shows(column) else { return }
        let value = text.trim()
        if column == .fillDensity && value.toSettingNumber().map({ $0 < 0 || $0 > 100 }) == true { return }
        if column.sameValue(value, row.values[column]) { return }
        let request: SettingsRequest = column.sameValue(value, row.originals[column])
            ? .reset(SettingsRequest.Reset(ids: [column.key]))
            : .change(SettingsRequest.Change(id: column.key, text: value))
        settingsTabs.request(item, request)
    }

    /// OnCellLeftClick() of a reset icon: the setting goes back to the one the row takes, its override erased.
    public func reset(_ item: SettingsItem, _ column: ObjectTableColumn) {
        guard let row = repository.state.value.objectTableRows().first(where: { $0.item == item }) else { return }
        if row.modified(column) { settingsTabs.request(item, .reset(SettingsRequest.Reset(ids: [column.key]))) }
    }

    /// update_value_to_object() of the printable column: the object's first copy (instances[0]).
    public func setPrintable(_ mesh: ScenePath, _ printable: Bool) { setPlateObjectPrintable(PlateInstanceId(mesh: mesh), printable) }

    /// update_value_to_object() of the name column; a volume's name loses the spaces it is indented by.
    public func rename(_ item: SettingsItem, _ name: String) {
        switch item {
        case .object(let object): renamePlateItem(object.mesh, name)
        // trimStart(' ')
        case .volume(let volume): renamePlateItem(volume.id, String(name.unicodeScalars.drop(while: { $0 == " " })))
        case .layer: break
        }
    }

    /// SetValue() of the filament column, one step of Undo: an object always
    /// takes the filament into its config (update_filament_to_config()), and
    /// a volume of it whose own filament is that one loses it
    /// (update_volume_values_from_object()); a part or a modifier takes it as
    /// its own. The filaments offered are the plate's.
    public func setFilament(_ item: SettingsItem, _ filament: Int) {
        repository.update { state in
            let filaments = state.profiles?.allFilaments.count ?? 0
            guard let owner = state.objects.withMesh(item.mesh), !state.busy, filament >= 1, filament <= filaments else { return }
            let updated: PlateObject?
            switch item {
            case .object:
                updated = (0...owner.parts.count).reduce(owner.withSettings(owner.settings.withExtruder(filament))) { done, at in
                    guard let volume = done.volumeAt(at), volume.settings.extruderNumber == filament else { return done }
                    var own = volume
                    own.settings = volume.settings.withExtruder(0)
                    return done.withVolumeAt(at, own)
                }
            case .volume(let volume):
                updated = owner.volumeAt(volume.id.index)
                    .flatMap { $0.type == .part || $0.type == .modifier ? $0 : nil }
                    .map { part in
                        var own = part
                        own.settings = part.settings.withExtruder(filament)
                        return owner.withVolumeAt(volume.id.index, own)
                    }
            case .layer:
                updated = nil
            }
            guard let updated, updated != owner else { return }
            let objects = state.objects.replaced(updated)
            state = state.recorded()
            state.objects = objects
            state.result = nil
        }
    }
}
