import CoreModel
import SlicingAPI

/// ColorPickerDialog's state in OrcaSlicer.conf, as ColorPickerDialog.cpp
/// keeps it: the favorites in the "color_picker" section (its "version" "1"
/// and "favorites", a JSON array of {"colors", "type"}), taken once from the
/// custom colours of the older dialog ("custom_color_list"), and the palette
/// sidebar in "color_picker_ui" ("sidebar_open" "1" or "0", and "palette").
public final class ColorPickerPreferences: ColorPickerStore {
    private let store: any AppConfigStore

    public init(store: any AppConfigStore) {
        self.store = store
    }

    public func load() async -> ColorPickerSaved {
        let ui = await values(Self.uiSection, [Self.sidebarOpen, Self.palette])
        let (favorites, writable) = await loadFavorites()
        let palette = ui?[Self.palette] ?? ""
        return ColorPickerSaved(
            favorites: favorites,
            favoritesWritable: writable,
            sidebarOpen: ui?[Self.sidebarOpen] == "1",
            palette: Self.validPaletteId(palette) ? palette : ""
        )
    }

    /// handle_web_command("update_favorites"): save_color_picker_favorites(),
    /// then the favorites as the page gets them back.
    public func saveFavorites(_ favorites: [ColorSelection]) async -> [ColorSelection]? {
        guard let section = await values(Self.section, [Self.version, Self.favorites]) else { return nil }
        if hasSection(section) && section[Self.version] != "1" { return nil }
        guard let canonical = ColorPickerFavorites.validate(favorites) else { return nil }
        return await save(canonical) ? canonical : nil
    }

    /// handle_web_command("update_ui"): a palette id the page could not have sent is not kept.
    public func saveUi(sidebarOpen: Bool, palette: String) async {
        if !Self.validPaletteId(palette) { return }
        // Written whole even when the dialog closes meanwhile.
        // withContext(NonCancellable)
        await Task { [store] in
            _ = await store.setAppConfigValue(key: Self.sidebarOpen, value: sidebarOpen ? "1" : "0", section: Self.uiSection)
            _ = await store.setAppConfigValue(key: Self.palette, value: palette, section: Self.uiSection)
        }.value
    }

    /// load_color_picker_favorites(): the favorites of a section of this
    /// version, which a section of another one keeps from being written; with
    /// no section yet, the older dialog's custom colours, saved at once (an
    /// empty import too, so that clearing them never imports them again).
    private func loadFavorites() async -> ([ColorSelection], Bool) {
        guard let section = await values(Self.section, [Self.version, Self.favorites]) else { return ([], false) }
        if hasSection(section) {
            if section[Self.version] != "1" { return ([], false) }
            return (ColorPickerFavorites.fromJson(section[Self.favorites] ?? "") ?? [], true)
        }
        let legacy = await values(Self.legacySection, Self.legacyKeys) ?? [:]
        var imported: [ColorSelection] = []
        for value in Self.legacyKeys.compactMap({ legacy[$0] }) where !value.isEmpty {
            guard let selection = ColorPickerFavorites.legacyColor(value) else { continue }
            if !imported.contains(selection) { imported.append(selection) }
            if imported.count == ColorPickerModel.maxStoredFavorites { break }
        }
        _ = await save(imported)
        return (imported, true)
    }

    /// The section replaced by this version and the favorites; false when it could not be written.
    private func save(_ favorites: [ColorSelection]) async -> Bool {
        // withContext(NonCancellable)
        await Task { [store] in
            guard case .success = await store.setAppConfigValue(key: Self.version, value: "1", section: Self.section) else { return false }
            let json = ColorPickerFavorites.toJson(favorites)
            guard case .success = await store.setAppConfigValue(key: Self.favorites, value: json, section: Self.section) else { return false }
            return true
        }.value
    }

    private func values(_ section: String, _ keys: [String]) async -> LinkedHashMap<String, String>? {
        if case .success(let success) = await store.appConfigValues(keys: keys, section: section) { success.values } else { nil }
    }

    /// AppConfig::has_section("color_picker"): AppConfig::get() reads an empty value for a key it lacks.
    private func hasSection(_ section: LinkedHashMap<String, String>) -> Bool { section.values.contains { !$0.isEmpty } }

    // The companion object.

    public static let section = "color_picker"
    public static let version = "version"
    public static let favorites = "favorites"

    /// COLOR_PICKER_UI_SECTION: apart from "color_picker", which saving the favorites replaces whole.
    public static let uiSection = "color_picker_ui"
    public static let sidebarOpen = "sidebar_open"
    public static let palette = "palette"

    /// AppConfig::get_custom_color_from_config()'s section, whose keys
    /// save_custom_color_to_config() numbers from 10, one for each of the
    /// 16 custom colours of wxColourData.
    public static let legacySection = "custom_color_list"
    private static let legacyKeys = (10..<26).map { String($0) }

    /// valid_palette_id(): a short lowercase word the page defines (basic, orca, ral, gradient ...).
    public static func validPaletteId(_ palette: String) -> Bool {
        !palette.isEmpty && palette.utf16.count <= 32 &&
            palette.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "-" }
    }
}

/// The favorites' JSON of ColorPickerDialog.cpp.
public enum ColorPickerFavorites {
    /// color_favorites_from_json() of a list: at most 24, each a colour or a
    /// gradient of up to 7 with alpha, and each once; null when one is none.
    public static func validate(_ values: [ColorSelection]) -> [ColorSelection]? {
        if values.count > ColorPickerModel.maxStoredFavorites { return nil }
        var normalized = LinkedHashSet<ColorSelection>()
        for value in values {
            guard let selection = ColorPickerModel.normalize(value, ColorPickerModel.fullOptions) else { return nil }
            normalized.insert(selection)
        }
        return Array(normalized)
    }

    /// nlohmann::json::parse() without exceptions and color_favorites_from_json():
    /// null for text that is no JSON, or an array that is no list of favorites.
    public static func fromJson(_ text: String) -> [ColorSelection]? {
        guard let array = JsonElement.parse(text)?.array else { return nil }
        if array.count > ColorPickerModel.maxStoredFavorites { return nil }
        var favorites = LinkedHashSet<ColorSelection>()
        for value in array {
            guard let selection = value.object.flatMap(selectionOf) else { return nil }
            favorites.insert(selection)
        }
        return Array(favorites)
    }

    /// color_selection_to_json() of each, dumped as nlohmann::json does: keys in order, no spaces.
    public static func toJson(_ favorites: [ColorSelection]) -> String {
        JsonElement.array(
            favorites.map { selection in
                .object(["colors": .array(selection.colors.map { .string($0) }), "type": .string(selection.type.value)])
            }
        ).text
    }

    /// legacy_color(): a custom colour of the older dialog, "#RRGGBB" or
    /// "#RRGGBBAA", or color_to_string()'s "r,g,b,a" read strictly (bytes of
    /// digits alone, none above 255).
    public static func legacyColor(_ value: String) -> ColorSelection? {
        if value.hasPrefix("#") { return ColorPickerModel.normalize(ColorSelection.solid(value), legacyOptions) }
        let parts = value.split(separator: ",", omittingEmptySubsequences: false)
        if parts.count != 4 { return nil }
        var bytes: [Int] = []
        for part in parts {
            // toIntOrNull(), which reads a 32-bit Int, of digits alone.
            guard part.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }), let byte = Int32(part), byte <= 255 else { return nil }
            bytes.append(Int(byte))
        }
        return ColorSelection.solid(ColorPickerModel.toHex(ColorBytes(red: bytes[0], green: bytes[1], blue: bytes[2], alpha: bytes[3])))
    }

    /// color_selection_from_json() with every capability: "solid" of one colour, "gradient" of 2 to 7.
    private static func selectionOf(_ value: LinkedHashMap<String, JsonElement>) -> ColorSelection? {
        guard let type = value["type"]?.string else { return nil }
        guard let colors = value["colors"]?.array else { return nil }
        let selectionType: ColorSelectionType
        if type == ColorSelectionType.solid.value && colors.count == 1 {
            selectionType = .solid
        } else if type == ColorSelectionType.gradient.value && ColorPickerModel.fullOptions.supportsGradient(colors.count) {
            selectionType = .gradient
        } else {
            return nil
        }
        let hexes = colors.compactMap(\.string)
        if hexes.count != colors.count { return nil }
        return ColorPickerModel.normalize(ColorSelection(type: selectionType, colors: hexes), ColorPickerModel.fullOptions)
    }

    /// legacy_color()'s options: one colour, which keeps its alpha.
    private static let legacyOptions = ColorPickerOptions(allowGradient: false, allowAlpha: true)
}
