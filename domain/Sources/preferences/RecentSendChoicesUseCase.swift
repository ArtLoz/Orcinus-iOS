import CoreModel
import SlicingAPI

/// The last choices of the send dialogs (FlashforgePrintHostSendDialog,
/// ElegooPrintHostSendDialog), which OrcaSlicer.conf keeps in its "recent"
/// section: the dialogs open with them and write them when they upload.
public final class RecentSendChoicesUseCase: Sendable {
    private let store: any AppConfigStore

    public init(store: any AppConfigStore) {
        self.store = store
    }

    /// AppConfig::get("recent", key) of every key; empty for a key never set.
    public func get(_ keys: [String]) async -> LinkedHashMap<String, String> {
        guard case .success(let outcome) = await store.appConfigValues(keys: keys, section: AppConfigStoreCompanion.recentSection) else {
            return [:]
        }
        return outcome.values
    }

    /// AppConfig::set("recent", key, value) of every one.
    public func set(_ values: LinkedHashMap<String, String>) async {
        for (key, value) in values {
            _ = await store.setAppConfigValue(key: key, value: value, section: AppConfigStoreCompanion.recentSection)
        }
    }
}
