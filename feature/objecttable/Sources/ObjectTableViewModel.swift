// Port of :feature:objecttable ObjectTableViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Observation

/// What the Parameter Table shows.
public struct ObjectTableUiState: Hashable, Sendable {
    /// The rows in the plate's order (ObjectGridTable::construct_object_configs()).
    public var rows: [ObjectTableRow]
    /// The objects of the plate, which name the rows.
    public var objects: [PlateObject]
    /// ObjectTablePanel::init_filaments_and_colors(): every filament of the plate.
    public var filaments: [ObjectTableFilament]
    /// The table edits: the presets are known and the plate is not busy.
    public var enabled: Bool
    /// The tabs of an object and of a volume, which the side panel shows for
    /// the selected row and whose message boxes the table's edits raise.
    public var objectTab: SettingsTabState
    public var partTab: SettingsTabState

    public init(
        rows: [ObjectTableRow] = [],
        objects: [PlateObject] = [],
        filaments: [ObjectTableFilament] = [],
        enabled: Bool = false,
        objectTab: SettingsTabState = SettingsTabState(kind: .object),
        partTab: SettingsTabState = SettingsTabState(kind: .part)
    ) {
        self.rows = rows
        self.objects = objects
        self.filaments = filaments
        self.enabled = enabled
        self.objectTab = objectTab
        self.partTab = partTab
    }
}

/// A filament of the plate as the filament column offers it: "N: preset" and its colour, none when it cannot be read.
public struct ObjectTableFilament: Hashable, Sendable {
    public var name: String
    public var color: ColorRgba?

    public init(name: String, color: ColorRgba?) {
        self.name = name
        self.color = color
    }
}

@MainActor
@Observable
public final class ObjectTableViewModel {
    private let table: ObjectTableUseCase
    private let settingsTabs: PresetSettingsTabs
    @ObservationIgnored private let viewModelScope = AppScope()

    /// iOS: Kotlin's `observePlate().map(PlateState::toObjectTableUiState).stateIn(…)`,
    /// which the screen collects, kept current here for the view model's life.
    public private(set) var state: ObjectTableUiState

    public init(
        observePlate: ObservePlateUseCase,
        table: ObjectTableUseCase,
        settingsTabs: PresetSettingsTabs
    ) {
        self.table = table
        self.settingsTabs = settingsTabs
        let plate = observePlate()
        state = plate.value.toObjectTableUiState()
        viewModelScope.launch { @MainActor [weak self] in
            for await next in plate.changes(of: { $0.toObjectTableUiState() }) { self?.state = next }
        }
        // A row takes what its object does not override from the process
        // preset, which the process tab describes.
        if plate.value.settingsTabs[.print]?.settings == nil {
            settingsTabs.request(.print, .describe)
        }
    }

    // iOS: the cancellation of viewModelScope when the view model goes.
    deinit {
        viewModelScope.cancelAll()
    }

    public func select(_ row: ObjectTableRow) { table.select(row.item) }

    public func change(_ row: ObjectTableRow, _ column: ObjectTableColumn, _ text: String) { table.change(row.item, column, text) }

    public func reset(_ row: ObjectTableRow, _ column: ObjectTableColumn) { table.reset(row.item, column) }

    public func setPrintable(_ mesh: ScenePath, _ printable: Bool) { table.setPrintable(mesh, printable) }

    public func setFilament(_ row: ObjectTableRow, _ filament: Int) { table.setFilament(row.item, filament) }

    public func rename(_ row: ObjectTableRow, _ name: String) { table.rename(row.item, name) }

    /// The side panel's requests, which stay on the row's item (ObjectTableSettings edits the row's config).
    public func requestSettings(_ item: SettingsItem, _ request: SettingsRequest) { settingsTabs.request(item, request) }

    public func answerSettingsQuestion(_ kind: PresetKind, _ yes: Bool) { settingsTabs.answer(kind, yes: yes) }

    public func dismissSettingsNotice(_ kind: PresetKind) { settingsTabs.dismissNotice(kind) }

    public func settingTooltip(_ kind: PresetKind, _ id: String) async -> [OrcaText] { await settingsTabs.tooltip(kind, id) }

    public func checkPresetName(_ kind: PresetKind, _ name: String) async -> PresetNameOutcome { await settingsTabs.checkPresetName(kind, name) }

    public func compatiblePresetChoices(_ kind: PresetKind, _ key: String) async -> PresetNamesOutcome {
        await settingsTabs.compatiblePresetChoices(kind, key)
    }

    public func bedShape() async -> BedShapeOutcome { await settingsTabs.bedShape() }

    public func gcodePlaceholders(_ kind: PresetKind, _ key: String) async -> GcodePlaceholdersOutcome {
        await settingsTabs.gcodePlaceholders(kind, key)
    }

    public func gcodePlaceholder(_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo { await settingsTabs.gcodePlaceholder(key, presets) }

    // STOP_TIMEOUT_MILLIS kept Kotlin's state through configuration changes
    // (WhileSubscribed); the state here is collected for the view model's life.
}

extension PlateState {
    fileprivate func toObjectTableUiState() -> ObjectTableUiState {
        ObjectTableUiState(
            rows: objectTableRows(),
            objects: objects,
            // m_filaments_name: "N: " and the preset of the filament; m_filaments_colors: filament_colour.
            filaments: (profiles?.allFilaments ?? []).enumerated().map { index, preset in
                ObjectTableFilament(name: "\(index + 1): \(preset.value)", color: presets?.filamentColors.getOrNull(index).flatMap(parseFilamentColor))
            },
            enabled: profiles != nil && !busy,
            objectTab: settingsTabs[.object] ?? SettingsTabState(kind: .object),
            partTab: settingsTabs[.part] ?? SettingsTabState(kind: .part)
        )
    }
}
