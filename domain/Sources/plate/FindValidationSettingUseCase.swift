import CoreModel

/// "Jump to" of a validation message that names a setting (opt_key):
/// resolve_validation_option_type() takes the printer's tab when it has the
/// setting, then the filament's, and the process's otherwise, and
/// Sidebar::jump_to_option() opens that tab on it. OrcaSlicer asks the tabs'
/// config definition, which holds every setting, so it always takes the
/// printer's tab and finds nothing there for a process setting; the app takes
/// the tab that shows the setting, by the settings search's catalogue.
public final class FindValidationSettingUseCase: Sendable {
    private let settingsTabs: PresetSettingsTabs

    public init(settingsTabs: PresetSettingsTabs) {
        self.settingsTabs = settingsTabs
    }

    public func callAsFunction(_ key: String) async -> SearchOption? {
        guard case .success(let catalog) = await settingsTabs.searchCatalog() else { return nil }
        let options = catalog.options
        return Self.kindOrder.lazy.compactMap { kind in options.first { $0.kind == kind && $0.key == key } }.first
    }

    // The companion object.

    private static let kindOrder: [PresetKind] = [.printer, .filament, .print]
}
