import CoreModel
import SlicingAPI

/// What the Speed Dial keeps in OrcaSlicer.conf: the pins in their order, each action's run history, and the footer's state.
public struct SpeedDialSaved: Hashable, Sendable {
    public var favourites: [String]
    public var stats: LinkedHashMap<String, SpeedDialStats>
    public var tooltipExpanded: Bool

    public init(favourites: [String] = [], stats: LinkedHashMap<String, SpeedDialStats> = [:], tooltipExpanded: Bool = true) {
        self.favourites = favourites
        self.stats = stats
        self.tooltipExpanded = tooltipExpanded
    }
}

/// The Speed Dial's state in OrcaSlicer.conf, as ActionRegistry.cpp keeps it:
/// the "speed_dial" section's "favourite_actions" (a JSON array of ids),
/// "stats" (a JSON object of {"count", "last"} by id) and "tooltip_expanded"
/// (a JSON boolean), each dumped as nlohmann::json writes it. ActionRegistry
/// is the only one writing them, and each write reads the value again first.
public final class SpeedDialPreferences: Sendable {
    private let store: any AppConfigStore

    public init(store: any AppConfigStore) {
        self.store = store
    }

    /// seed_state() and snapshot()'s reads: the capped pins, the stats and the footer's state.
    public func load() async -> SpeedDialSaved {
        guard let values = await values([Self.favourites, Self.stats, Self.tooltipExpanded]) else { return SpeedDialSaved() }
        return SpeedDialSaved(
            favourites: SpeedDialModel.capFavourites(Self.stringArray(values[Self.favourites])),
            stats: Self.statsOf(Self.statsObject(values[Self.stats])),
            tooltipExpanded: Self.parse(values[Self.tooltipExpanded])?.booleanOrNull ?? true
        )
    }

    /// set_favourite(): false, and nothing written, when pinning would pass the quick-launch slots.
    @discardableResult
    public func setFavourite(_ id: String, _ on: Bool) async -> Bool {
        let current = Self.stringArray(await values([Self.favourites])?[Self.favourites])
        guard let next = SpeedDialModel.setFavourite(current, id, on) else { return false }
        await write(Self.favourites, Self.idsJson(next))
        return true
    }

    /// reorder_favourites(): the bar's new order, keeping the pins the page left out.
    public func reorderFavourites(_ ids: [String]) async {
        let current = Self.stringArray(await values([Self.favourites])?[Self.favourites])
        await write(Self.favourites, Self.idsJson(SpeedDialModel.reorderFavourites(current, ids)))
    }

    /// snapshot(): the pins without a live action are dropped from what is kept.
    public func saveFavourites(_ ids: [String]) async { await write(Self.favourites, Self.idsJson(ids)) }

    /// run()'s write-through: the action's count goes up and its last run is
    /// [now] (epoch seconds), the other entries and fields kept as they are.
    public func recordRun(_ id: String, _ now: Int64) async {
        let stats = Self.statsObject(await values([Self.stats])?[Self.stats])
        let entry = stats[id]?.object ?? [:]
        let count = entry["count"]?.intOrNull ?? 0
        // Kotlin's Int wraps.
        let updated = entry.merging(["count": .number(Int32(count) &+ 1), "last": .number(now)])
        await write(Self.stats, Self.dump(.object(stats.merging([id: .object(updated)]))))
    }

    /// set_tooltip_expanded(): the footer's expanded state, for every action.
    public func setTooltipExpanded(_ expanded: Bool) async { await write(Self.tooltipExpanded, String(expanded)) }

    private func values(_ keys: [String]) async -> LinkedHashMap<String, String>? {
        if case .success(let success) = await store.appConfigValues(keys: keys, section: Self.section) { success.values } else { nil }
    }

    // Written whole even when the dial closes meanwhile.
    private func write(_ key: String, _ value: String) async {
        // withContext(NonCancellable)
        await Task { [store] in _ = await store.setAppConfigValue(key: key, value: value, section: Self.section) }.value
    }

    // The companion object.

    /// kConfigSection
    public static let section = "speed_dial"
    public static let favourites = "favourite_actions"
    public static let stats = "stats"
    public static let tooltipExpanded = "tooltip_expanded"

    /// parse_config_json(): null for a value that is no JSON.
    private static func parse(_ value: String?) -> JsonElement? { value.flatMap(JsonElement.parse) }

    /// read_string_array(): the strings of the array, anything else left out.
    public static func stringArray(_ value: String?) -> [String] { (parse(value)?.array ?? []).compactMap(\.string) }

    /// read_section("stats", object): a corrupt or non-object value reads as an empty object.
    private static func statsObject(_ value: String?) -> LinkedHashMap<String, JsonElement> { parse(value)?.object ?? [:] }

    /// seed_from(): each object entry's "count" and "last", 0 where missing.
    static func statsOf(_ stats: LinkedHashMap<String, JsonElement>) -> LinkedHashMap<String, SpeedDialStats> {
        LinkedHashMap(
            stats.compactMap { id, entry in
                guard let fields = entry.object else { return nil }
                return (id, SpeedDialStats(count: fields["count"]?.intOrNull ?? 0, last: fields["last"]?.longOrNull ?? 0))
            }
        )
    }

    /// nlohmann::json(ids).dump().
    public static func idsJson(_ ids: [String]) -> String { JsonElement.array(ids.map { .string($0) }).text }

    /// nlohmann::json::dump() of an object: its keys in std::map's order, no spaces.
    static func dump(_ element: JsonElement) -> String {
        switch element {
        case .object(let members):
            // Kotlin's sorted() compares the keys' UTF-16 units.
            "{" + members.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
                .map { JsonElement.printQuoted($0) + ":" + dump(members[$0]!) }.joined(separator: ",") + "}"
        case .array(let elements): "[" + elements.map(dump).joined(separator: ",") + "]"
        default: element.text
        }
    }
}
