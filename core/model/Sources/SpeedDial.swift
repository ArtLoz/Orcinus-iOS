// Port of :core:model SpeedDial.kt of the Android version.
//
// iOS: Kotlin's strings are UTF-16, and the ranges a match gives count UTF-16
// units of the text shown, as Kotlin's IntRange does. The search works on
// [UInt16], one element for each Char of Kotlin's.

import Foundation

/// MainFrame's CalibKind: the Calibration menu's wizards, which the Speed Dial runs too (MainFrame::run_calibration()).
public enum CalibrationKind: Hashable, Sendable, CaseIterable {
    case temperature
    case maxVolumetric
    case pressureAdvance
    case flowRatio
    case retraction
    case cornering
    case inputShapingFrequency
    case inputShapingDamping
    case vfa
}

/// AppAction::input: the second phase a command asks for before it runs ("percent", "tab"); null runs it at once.
public enum SpeedDialInput: Hashable, Sendable, CaseIterable { case percent, tab }

/// A built-in Speed Dial command (NativeCommand of NativeCommands.hpp): its
/// stable catalog [key], the untranslated English msgids of its [title] and
/// [group], the second phase it asks for, and the SVG base name of its tile
/// ([icon], "" for the placeholder).
public struct SpeedDialCommand: Hashable, Sendable {
    public var key: String
    public var title: String
    public var group: String
    public var input: SpeedDialInput?
    public var icon: String

    public init(key: String, title: String, group: String, input: SpeedDialInput? = nil, icon: String = "") {
        self.key = key
        self.title = title
        self.group = group
        self.input = input
        self.icon = icon
    }
}

/// NativeCommands::build_command_catalog() with the commands the app has, in
/// its order. Left out, as the desktop app leaves out what it cannot run:
/// reset_window_layout (a desktop window's panes), obj_fit_volume (the app has
/// no "Scale to Fit Print Volume"), add_handy_orca_badge (the app has no Orca
/// Badge), sync_ams (BambuLab's device manager), sync_presets (Orca's cloud),
/// help_open_config_folder, help_migrate_filament_presets,
/// help_benchmark_3d_scene and help_check_updates (desktop-only), and the
/// Plugins group (the app runs no plugins).
public enum SpeedDialCatalog {
    /// kOrcaSourceKey and kOrcaSourceName: every built-in action's source.
    public static let sourceKey = "orca"
    public static let sourceName = "OrcaSlicer"

    /// kCommandPrefix, kSettingPrefix, kPlateGotoPrefix and kRecentProjectPrefix.
    public static let commandPrefix = "orca_command"
    public static let settingPrefix = "orca_setting"
    public static let plateGotoPrefix = "orca_plate_goto"
    public static let recentProjectPrefix = "orca_recent_project"

    /// The group of the dynamic plate actions (PlateAction) and of the recent projects (RecentProjectAction).
    public static let plateGroup = "Plate"
    public static let recentProjectsGroup = "Recent Projects"

    /// materialize_plate_actions(): "Go to Plate" with the plate's number and name.
    public static let goToPlate = "Go to Plate"

    /// The handy models' keys (MenuFactory::handy_models()), which their command keys carry.
    public static func handyKey(_ model: HandyModel) -> String {
        switch model {
        case .orcaCube: "orca_cube"
        case .orcaslicedCombo: "orcasliced_combo"
        case .orcaToleranceTest: "orca_tolerance_test"
        case .benchy: "3dbenchy"
        case .caliCat: "cali_cat"
        case .autodeskFdmTest: "autodesk_fdm_test"
        case .voronCube: "voron_cube"
        case .stanfordBunny: "stanford_bunny"
        case .orcaStringHell: "orca_string_hell"
        }
    }

    /// CommandAction's id, keyed by the catalog key: AppAction::compose_id(kCommandPrefix, key, kOrcaSourceKey).
    public static func commandId(_ key: String) -> String { composeId(commandPrefix, key, sourceKey) }

    /// SettingAction::id_for(): the option key (with "#index" of a vector) and its Preset::Type.
    public static func settingId(_ optionKey: String, _ kind: PresetKind) -> String { "\(settingPrefix):\(optionKey):\(presetType(kind))" }

    /// PlateAction::id_for(): keyed by the plate's index.
    public static func plateId(_ index: Int) -> String { composeId(plateGotoPrefix, String(index), sourceKey) }

    /// RecentProjectAction::id_for(): keyed by the project's path.
    public static func recentProjectId(_ path: String) -> String { composeId(recentProjectPrefix, path, sourceKey) }

    /// AppAction::compose_id(): "<prefix>:<title>:<source_key>".
    public static func composeId(_ prefix: String, _ title: String, _ sourceKey: String) -> String { "\(prefix):\(title):\(sourceKey)" }

    /// Preset::Type of a tab: TYPE_PRINT 1, TYPE_FILAMENT 3, TYPE_PRINTER 5, TYPE_PLATE 8 and TYPE_MODEL 9.
    private static func presetType(_ kind: PresetKind) -> Int {
        switch kind {
        case .print: 1
        case .filament: 3
        case .printer: 5
        case .plate: 8
        case .object, .part, .layer: 9
        }
    }

    /// setting_type_context(): the tab a setting's breadcrumb starts with.
    public static func settingTypeContext(_ kind: PresetKind) -> String {
        switch kind {
        case .filament: "Filament"
        case .printer: "Printer"
        default: "Process"
        }
    }

    private static func command(_ key: String, _ title: String, _ group: String, icon: String = "", input: SpeedDialInput? = nil) -> SpeedDialCommand {
        SpeedDialCommand(key: key, title: title, group: group, input: input, icon: icon)
    }

    /// The Add Primitive submenu's shapes and their tiles.
    private static let primitives: [(String, String)] = [
        ("Cube", "menu_obj_cube"),
        ("Cylinder", "menu_obj_cylinder"),
        ("Sphere", "menu_obj_sphere"),
        ("Cone", "menu_obj_cone"),
        ("Disc", "menu_obj_disc"),
        ("Torus", "menu_obj_torus"),
    ]

    public static let commands: [SpeedDialCommand] = {
        var commands: [SpeedDialCommand] = []
        func add(_ command: SpeedDialCommand) { commands.append(command) }
        // ---- Slice & Export ----
        add(command("slice_and_preview", "Slice and Preview", "Slice & Export", icon: "media_play"))
        add(command("go_to_layer", "Go to layer (percent)", "Commands", icon: "height_range_layer", input: .percent))
        add(command("go_to_tab", "Go to tab...", "Commands", input: .tab))
        add(command("load_project", "Load Project", "Commands", icon: "menu_open"))
        add(command("save_project", "Save Project", "Commands", icon: "menu_save"))
        add(command("save_project_as", "Save Project As", "Commands", icon: "menu_save"))
        add(command("open_preferences", "Preferences", "Commands", icon: "cog"))
        // ---- Mode ----
        add(command("mode_simple", "Mode: Simple", "Mode", icon: "advanced"))
        add(command("mode_advanced", "Mode: Advanced", "Mode", icon: "advanced"))
        add(command("mode_expert", "Mode: Expert", "Mode", icon: "advanced"))
        add(command("toggle_developer_mode", "Toggle Developer Mode", "Mode", icon: "advanced"))
        // ---- Export pipeline ----
        add(command("export_gcode", "Export G-code", "Slice & Export", icon: "custom-gcode_gcode"))
        add(command("export_stl", "Export STL", "Slice & Export", icon: "save"))
        add(command("export_3mf", "Export 3MF", "Slice & Export", icon: "menu_save"))
        add(command("export_sliced_file", "Export Sliced File", "Slice & Export", icon: "save"))
        add(command("export_all_sliced_file", "Export All Sliced Files", "Slice & Export", icon: "save"))
        // ---- Calibration ----
        add(command("calib_temperature", "Temperature Calibration", "Calibration", icon: "param_temperature"))
        add(command("calib_max_volumetric", "Max Volumetric Speed Calibration", "Calibration", icon: "param_volumetric_speed"))
        add(command("calib_pressure_advance", "Pressure Advance Calibration", "Calibration", icon: "param_flow_ratio_and_pressure_advance"))
        add(command("calib_flow_ratio", "Flow Ratio Calibration", "Calibration", icon: "param_flow_ratio_and_pressure_advance"))
        add(command("calib_retraction", "Retraction Calibration", "Calibration", icon: "param_retraction"))
        add(command("calib_cornering", "Cornering Calibration", "Calibration", icon: "param_precision"))
        add(command("calib_input_shaping_freq", "Input Shaping Frequency Calibration", "Calibration", icon: "param_resonance_avoidance"))
        add(command("calib_input_shaping_damp", "Input Shaping Damping Calibration", "Calibration", icon: "param_resonance_avoidance"))
        add(command("calib_vfa", "VFA Calibration", "Calibration", icon: "param_speed"))
        // ---- View ----
        add(command("view_top", "View: Top", "View"))
        add(command("view_bottom", "View: Bottom", "View"))
        add(command("view_front", "View: Front", "View"))
        add(command("view_rear", "View: Rear", "View"))
        add(command("view_left", "View: Left", "View"))
        add(command("view_right", "View: Right", "View"))
        add(command("view_iso", "View: Isometric", "View"))
        add(command("view_default", "View: Default", "View"))
        add(command("view_fit_bed", "Fit Bed to View", "View"))
        add(command("view_toggle_perspective", "Toggle Perspective", "View"))
        // ---- Object ----
        add(command("obj_delete", "Delete Selected", "Object", icon: "delete"))
        add(command("obj_delete_all", "Delete All Objects", "Object", icon: "delete"))
        add(command("obj_mirror_x", "Mirror X", "Object", icon: "menu_mirror_x"))
        add(command("obj_mirror_y", "Mirror Y", "Object", icon: "menu_mirror_y"))
        add(command("obj_mirror_z", "Mirror Z", "Object", icon: "menu_mirror_z"))
        add(command("obj_split_objects", "Split to Objects", "Object", icon: "menu_split_objects"))
        add(command("obj_split_parts", "Split to Parts", "Object", icon: "menu_split_parts"))
        add(command("obj_center", "Center Selected on Plate", "Object"))
        add(command("obj_drop", "Drop to Bed", "Object", icon: "toolbar_flatten"))
        add(command("obj_instances_up", "Increase Instances", "Object", icon: "instance_add"))
        add(command("obj_instances_down", "Decrease Instances", "Object", icon: "instance_remove"))
        add(command("obj_arrange", "Auto-Arrange", "Object", icon: "toolbar_arrange"))
        add(command("obj_orient", "Auto-Orient", "Object", icon: "toolbar_orient"))
        // ---- Add Primitive ----
        for (shape, icon) in primitives { add(command("add_primitive_\(shape.lowercased())", shape, "Add Primitive", icon: icon)) }
        add(command("add_primitive_text", "Text", "Add Primitive", icon: "menu_obj_text"))
        add(command("add_primitive_svg", "SVG", "Add Primitive", icon: "menu_obj_svg"))
        // ---- Add Handy models ----
        for model in HandyModel.allCases { add(command("add_handy_\(handyKey(model))", model.label, "Add Handy models")) }
        // ---- Plate ----
        add(command("plate_add", "Add Plate", "Plate", icon: "toolbar_add_plate"))
        add(command("plate_duplicate", "Duplicate Plate", "Plate", icon: "menu_copy"))
        add(command("plate_delete", "Delete Plate", "Plate", icon: "delete"))
        add(command("plate_rename", "Rename Plate", "Plate", icon: "plate_name_edit"))
        add(command("plate_toggle_lock", "Toggle Plate Lock", "Plate", icon: "lock_normal"))
        add(command("plate_goto", goToPlate, "Plate", icon: "go_next_plate"))
        // ---- Presets ----
        add(command("preset_bundle", "Open Preset Bundle", "Presets", icon: "menu_edit_preset"))
        // ---- Import ----
        add(command("import_file", "Import 3MF/STL/STEP/SVG/OBJ/AMF", "Import", icon: "menu_open"))
        add(command("import_zip_archive", "Import ZIP Archive", "Import", icon: "menu_open"))
        add(command("import_configs", "Import Configs", "Import", icon: "menu_open"))
        // ---- Export extras ----
        add(command("export_stl_multi", "Export All Objects as STLs", "Export", icon: "save"))
        add(command("export_drc_single", "Export All Objects as DRC (one file)", "Export", icon: "save"))
        add(command("export_drc_multi", "Export All Objects as DRCs", "Export", icon: "save"))
        add(command("export_toolpaths_obj", "Export Toolpaths as OBJ", "Export", icon: "custom-gcode_gcode"))
        add(command("export_config", "Export Preset Bundle", "Export", icon: "save"))
        // ---- Help ----
        add(command("help_keyboard_shortcuts", "Keyboard Shortcuts", "Help"))
        add(command("help_setup_wizard", "Setup Wizard", "Help"))
        add(command("help_troubleshoot", "Troubleshoot Center", "Help"))
        add(command("help_network_test", "Open Network Test", "Help"))
        add(command("help_tip_of_the_day", "Show Tip of the Day", "Help", icon: "info"))
        add(command("help_about", "About OrcaSlicer", "Help"))
        add(command("open_wiki", "Open Wiki", "Help", icon: "link_wiki_img"))
        add(command("open_youtube", "Open YouTube Channel", "Help"))
        return commands
    }()

    /// The URLs of open_wiki and open_youtube.
    public static let wikiUrl = "https://www.orcaslicer.com/wiki/"
    public static let youtubeUrl = "https://www.youtube.com/@OfficialOrcaSlicer/videos"
}

/// An action of the Speed Dial's pool as the app has it, before its texts are
/// translated: a command of the catalog, or one of the families the registry
/// materialises at every snapshot (materialize_setting_actions(),
/// materialize_plate_actions() and materialize_recent_project_actions()).
public enum SpeedDialEntry: Hashable, Sendable {
    case command(Command)

    /// SettingAction: selecting it jumps to the setting on its tab.
    case setting(Setting)

    /// PlateAction: "Go to Plate N", with the plate's [name] when it has one.
    case plate(Plate)

    /// RecentProjectAction: a recent project by its [path], titled with its file [name].
    case recentProject(RecentProject)

    public var id: String {
        switch self {
        case .command(let entry): entry.id
        case .setting(let entry): entry.id
        case .plate(let entry): entry.id
        case .recentProject(let entry): entry.id
        }
    }

    public struct Command: Hashable, Sendable {
        public var command: SpeedDialCommand

        public init(command: SpeedDialCommand) {
            self.command = command
        }

        public var id: String { SpeedDialCatalog.commandId(command.key) }
    }

    public struct Setting: Hashable, Sendable {
        public var option: SearchOption

        public init(option: SearchOption) {
            self.option = option
        }

        public var id: String { SpeedDialCatalog.settingId(option.id, option.kind) }
    }

    public struct Plate: Hashable, Sendable {
        public var index: Int
        public var name: String

        public init(index: Int, name: String) {
            self.index = index
            self.name = name
        }

        public var id: String { SpeedDialCatalog.plateId(index) }
    }

    public struct RecentProject: Hashable, Sendable {
        public var path: String
        public var name: String

        public init(path: String, name: String) {
            self.path = path
            self.name = name
        }

        public var id: String { SpeedDialCatalog.recentProjectId(path) }
    }
}

/// One action as the Speed Dial page receives it (action_json()): its id, its
/// texts in the app's language, the English counterparts of the translated ones
/// (sent only when they differ, so an English UI searches exactly what it
/// shows), the second phase it asks for, the tile's icon, the settings mode it
/// needs, and the footer's description and wiki link ("" for none).
public struct SpeedDialAction: Hashable, Sendable {
    public var id: String
    public var title: String
    public var source: String
    public var group: String
    public var input: SpeedDialInput?
    public var icon: String
    public var mode: SettingsMode
    public var desc: String
    public var wiki: String
    public var fullLabel: String
    public var titleEn: String
    public var groupEn: String
    public var sourceEn: String
    public var fullLabelEn: String

    public init(
        id: String,
        title: String,
        source: String,
        group: String = "",
        input: SpeedDialInput? = nil,
        icon: String = "",
        mode: SettingsMode = .simple,
        desc: String = "",
        wiki: String = "",
        fullLabel: String = "",
        titleEn: String = "",
        groupEn: String = "",
        sourceEn: String = "",
        fullLabelEn: String = ""
    ) {
        self.id = id
        self.title = title
        self.source = source
        self.group = group
        self.input = input
        self.icon = icon
        self.mode = mode
        self.desc = desc
        self.wiki = wiki
        self.fullLabel = fullLabel
        self.titleEn = titleEn
        self.groupEn = groupEn
        self.sourceEn = sourceEn
        self.fullLabelEn = fullLabelEn
    }

    /// action_json()'s add_alias(): an English text only when it is there and differs from what is shown.
    public static func alias(_ english: String, _ local: String) -> String { !english.isEmpty && english != local ? english : "" }
}

/// A notebook page of the "Go to tab..." phase (ActionRegistry::tab_options()); [titleEn] only for a translated id-less name.
public struct SpeedDialTab: Hashable, Sendable {
    public var id: String
    public var title: String
    public var titleEn: String

    public init(id: String, title: String, titleEn: String = "") {
        self.id = id
        self.title = title
        self.titleEn = titleEn
    }
}

/// An action's run history in the "stats" blob: how often and when it last ran (epoch seconds).
public struct SpeedDialStats: Hashable, Sendable {
    public var count: Int
    public var last: Int64

    public init(count: Int, last: Int64) {
        self.count = count
        self.last = last
    }
}

/// ActionRegistry::snapshot(): the frecency-sorted pool, the live favourites in their order, and the recents.
public struct SpeedDialSnapshot: Hashable, Sendable {
    public var actions: [SpeedDialAction]
    public var favourites: [String]
    public var recent: [SpeedDialAction]
    /// The persisted favourites held ids with no live action, which snapshot() writes back pruned.
    public var favouritesPruned: Bool

    public init(
        actions: [SpeedDialAction],
        favourites: [String],
        recent: [SpeedDialAction],
        favouritesPruned: Bool
    ) {
        self.actions = actions
        self.favourites = favourites
        self.recent = recent
        self.favouritesPruned = favouritesPruned
    }
}

/// The fields a search match is highlighted in (matchIndex's range keys).
public enum SpeedDialField: Hashable, Sendable, CaseIterable { case title, group, source, titleEn, groupEn, sourceEn, fullLabelEn }

/// matchIndex[id]: whether the eyebrow shows the group, and the ranges matched in each highlighted field.
public struct SpeedDialMatch: Hashable, Sendable {
    public var useEyebrowGroup: Bool
    public var ranges: LinkedHashMap<SpeedDialField, [ClosedRange<Int>]>

    public init(useEyebrowGroup: Bool, ranges: LinkedHashMap<SpeedDialField, [ClosedRange<Int>]>) {
        self.useEyebrowGroup = useEyebrowGroup
        self.ranges = ranges
    }
}

/// The active list of the commands phase with the matches its rows highlight.
public struct SpeedDialList: Hashable, Sendable {
    public var actions: [SpeedDialAction]
    public var matches: LinkedHashMap<String, SpeedDialMatch>

    public init(actions: [SpeedDialAction], matches: LinkedHashMap<String, SpeedDialMatch> = [:]) {
        self.actions = actions
        self.matches = matches
    }
}

/// The muted English text a row shows beside a translated one, with its highlighted ranges.
public struct SpeedDialHint: Hashable, Sendable {
    public var text: String
    public var ranges: [ClosedRange<Int>]?

    public init(text: String, ranges: [ClosedRange<Int>]?) {
        self.text = text
        self.ranges = ranges
    }
}

/// The inline completion of the last word typed: what follows the typed part, the word, and the action it comes from.
public struct SpeedDialCompletion: Hashable, Sendable {
    public var suffix: String
    public var word: String
    public var id: String

    public init(suffix: String, word: String, id: String) {
        self.suffix = suffix
        self.word = word
        self.id = id
    }
}

/// The selection cursor {zone, i}: the favourites bar or the list.
public struct SpeedDialSelection: Hashable, Sendable {
    public var favourites: Bool
    public var index: Int

    public init(favourites: Bool = false, index: Int = 0) {
        self.favourites = favourites
        self.index = index
    }
}

/// The arrow keys the selection follows (nextSel()).
public enum SpeedDialArrow: Hashable, Sendable, CaseIterable { case up, down, left, right }

/// The Speed Dial's model: ActionRegistry's persistence and ordering
/// (ActionRegistry.cpp) and the page's DOM-free helpers (speeddial.js and the
/// shared fuzzy matcher, fuzzy-search.js), ported function by function.
public enum SpeedDialModel {
    /// ActionRegistry::kFavLimit and K_FAV_LIMIT: the numbered quick-launch slots (Alt+1..9, 0).
    public static let favLimit = 10

    /// SPEED_DIAL_RECENT_COUNT_MIN/_DEFAULT/_MAX of AppConfig.hpp.
    public static let recentCountMin = 0
    public static let recentCountDefault = 5
    public static let recentCountMax = 10

    // Search ranking weights: every contiguous match outranks every fuzzy one, and a whole-query
    // match in one field outranks any multi-token match spread over several (speeddial.js).
    private static let scoreContiguous = 100_000
    private static let scoreTitle = 2000
    private static let scoreGroup = 1000
    private static let scorePhrase = 10_000_000

    /// HALF_LIFE_DAYS of frecency_score().
    private static let halfLifeDays = 30.0

    // ---- ActionRegistry ---------------------------------------------------------

    /// cap_favourites(): at most [limit], each id once, in first-occurrence order.
    public static func capFavourites(_ ids: [String], _ limit: Int = favLimit) -> [String] {
        var out: [String] = []
        for id in ids {
            if out.count >= limit { break }
            if !out.contains(id) { out.append(id) }
        }
        return out
    }

    /// frecency_score(): frequency + recency, halving every 30 idle days.
    public static func frecencyScore(_ count: Int, _ last: Int64, _ now: Int64) -> Double {
        if count <= 0 { return 0.0 }
        let age = max(0.0, Double(now &- last) / 86_400.0)
        return Double(count) * pow(2.0, -age / halfLifeDays)
    }

    /// snapshot(): the pool sorted by frecency, then title, source and id; the
    /// favourites as stored, capped, with the pins that have no live action
    /// dropped; and the last [recentLimit] actions launched, newest first.
    public static func snapshot(
        _ actions: [SpeedDialAction],
        _ stats: LinkedHashMap<String, SpeedDialStats>,
        favourites: [String],
        recentLimit: Int,
        now: Int64
    ) -> SpeedDialSnapshot {
        func score(_ action: SpeedDialAction) -> Double { stats[action.id].map { frecencyScore($0.count, $0.last, now) } ?? 0.0 }
        let sorted = actions.stableSorted { a, b in
            let (first, second) = (score(a), score(b))
            return first != second ? first > second : precedes((a.title, b.title), (a.source, b.source), (a.id, b.id))
        }
        let ids = Set(actions.map(\.id))
        let capped = capFavourites(favourites)
        let live = capped.filter { ids.contains($0) }
        let recent = actions.filter { (stats[$0.id]?.last ?? 0) > 0 }
            .stableSorted { a, b in
                let (first, second) = (stats[a.id]?.last ?? 0, stats[b.id]?.last ?? 0)
                return first != second ? first > second : precedes((a.id, b.id))
            }
            .prefix(max(recentLimit, 0))
        return SpeedDialSnapshot(actions: sorted, favourites: live, recent: Array(recent), favouritesPruned: live.count != capped.count)
    }

    // iOS: compareBy and thenBy of strings, whose compareTo() goes by UTF-16
    // units in Kotlin; Swift's < compares normalized scalars.
    private static func precedes(_ keys: (String, String)...) -> Bool {
        for (a, b) in keys where !a.utf16.elementsEqual(b.utf16) {
            return a.utf16.lexicographicallyPrecedes(b.utf16)
        }
        return false
    }

    /// set_favourite(): the list with [id] pinned or unpinned; null when pinning would pass [FAV_LIMIT].
    public static func setFavourite(_ favourites: [String], _ id: String, _ on: Bool) -> [String]? {
        var favs = capFavourites(favourites)
        let present = favs.firstIndex(of: id)
        if on && present == nil {
            if favs.count >= favLimit { return nil }
            favs.append(id)
        }
        if !on, let present { favs.remove(at: present) }
        return favs
    }

    /// reorder_favourites(): the requested order of the ids that are pinned,
    /// then the pins the page left out, never more than [FAV_LIMIT].
    public static func reorderFavourites(_ current: [String], _ ids: [String]) -> [String] {
        var next: [String] = []
        for id in ids where current.contains(id) && !next.contains(id) { next.append(id) }
        for id in current where !next.contains(id) { next.append(id) }
        return capFavourites(next)
    }

    /// run()'s write-through: the count goes up and the last run is [now].
    public static func bumpStats(_ stats: LinkedHashMap<String, SpeedDialStats>, _ id: String, _ now: Int64) -> LinkedHashMap<String, SpeedDialStats> {
        var stats = stats
        stats[id] = SpeedDialStats(count: (stats[id]?.count ?? 0) &+ 1, last: now)
        return stats
    }

    /// AppConfig::get_speed_dial_recent_count(): the number stored, 5 without one, within 0..10.
    public static func recentCount(_ value: String?) -> Int {
        let text = value ?? ""
        if text.isEmpty { return recentCountDefault }
        guard let count = text.firstMatch(of: stoi).flatMap({ Int32($0.output.1) }) else { return recentCountDefault }
        return min(max(Int(count), recentCountMin), recentCountMax)
    }

    // Computed rather than stored as in Kotlin: Regex is not Sendable. ASCII
    // classes, as \s and \d of Java's patterns.
    private static var stoi: Regex<(Substring, Substring)> { #/^\s*([+-]?\d+)/#.asciiOnlyCharacterClasses() }

    /// requires_mode_switch() and needsModeSwitch(): the action needs a mode above the user's.
    public static func needsModeSwitch(_ mode: SettingsMode, _ userMode: SettingsMode) -> Bool { mode.ordinal > userMode.ordinal }

    // ---- fuzzy-search.js ----------------------------------------------------------

    /// FoldChar(): ASCII as it is; otherwise its NFD form without its diacritics.
    private static func foldChar(_ ch: UInt16) -> [UInt16] {
        // Half of a surrogate pair is a Char of its own in Kotlin, which NFD leaves as it is.
        guard ch >= 0x80, let scalar = Unicode.Scalar(ch) else { return [ch] }
        let normalized = String(scalar).decomposedStringWithCanonicalMapping.unicodeScalars
        return normalized.filter { !isDiacritic($0) }.flatMap { Array(UTF16.encode($0)!) }
    }

    /// Kotlin's DIACRITICS, "\\p{M}".
    private static func isDiacritic(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: true
        default: false
        }
    }

    /// Kotlin's lowercase() of what foldChar() gives.
    private static func lowercase(_ units: [UInt16]) -> [UInt16] {
        if units.count == 1 && UTF16.isSurrogate(units[0]) { return units }
        return Array(String(decoding: units, as: UTF16.self).lowercased().utf16)
    }

    /// NormStable(): the fold, lower-cased, kept to one code unit so offsets stay those of the original.
    private static func normStable(_ ch: UInt16) -> UInt16 {
        // iOS: ASCII without the arrays, which the settings' texts are made of.
        if ch < 0x80 { return (0x41...0x5A).contains(ch) ? ch + 0x20 : ch }
        let folded = foldChar(ch)
        let stable = folded.count == 1 ? folded : [ch]
        let lower = lowercase(stable)
        return (lower.count == 1 ? lower : stable)[0]
    }

    /// NormText(): every UTF-16 unit folded and lower-cased, one for one.
    public static func normText(_ text: String) -> String {
        String(decoding: normUnits(text), as: UTF16.self)
    }

    /// The units of normText().
    private static func normUnits(_ text: String) -> [UInt16] { text.utf16.map(normStable) }

    /// Norm() for FuzzyRanges(): the fold lower-cased, which may change the length.
    private static func norm(_ ch: UInt16) -> [UInt16] { lowercase(foldChar(ch)) }

    /// FuzzyRangesNorm(): the most contiguous run of [needle] as an ordered
    /// subsequence of [haystack], both normalized; ranges of the original text.
    public static func fuzzyRangesNorm(_ haystack: String, _ needle: String) -> [ClosedRange<Int>]? {
        fuzzyRangesNorm(Array(haystack.utf16), Array(needle.utf16))
    }

    private static func fuzzyRangesNorm(_ haystack: [UInt16], _ needle: [UInt16]) -> [ClosedRange<Int>]? {
        if needle.isEmpty { return nil }
        let n = haystack.count
        let nl = needle.count
        var best: [ClosedRange<Int>]?
        var bestSpan = 0
        var bestStart = 0
        for start in 0..<n {
            if haystack[start] != needle[0] { continue }
            var qi = 0
            var ranges: [(start: Int, end: Int)] = []
            var lastEnd = start
            var i = start
            while i < n && qi < nl {
                if haystack[i] == needle[qi] {
                    if ranges.last?.end == i { ranges[ranges.count - 1].end = i + 1 } else { ranges.append((i, i + 1)) }
                    lastEnd = i + 1
                    qi += 1
                }
                i += 1
            }
            if qi != nl { continue }
            let span = lastEnd - start
            if best == nil || span < bestSpan || (span == bestSpan && start < bestStart) {
                best = ranges.map(until)
                bestSpan = span
                bestStart = start
                if span == nl { return best }
            }
        }
        return best
    }

    /// Kotlin's `start until end`; no range here is empty.
    private static func until(_ start: Int, _ end: Int) -> ClosedRange<Int> { start...(end - 1) }

    /// FuzzyRanges(): [query] as an ordered subsequence of [text], leftmost-greedy.
    public static func fuzzyRanges(_ text: String, _ query: String) -> [ClosedRange<Int>]? {
        let needle = query.utf16.flatMap(norm)
        if needle.isEmpty { return nil }
        let text = Array(text.utf16)
        var ranges: [(start: Int, end: Int)] = []
        var qi = 0
        var i = 0
        while i < text.count && qi < needle.count {
            if norm(text[i]) == [needle[qi]] {
                if ranges.last?.end == i { ranges[ranges.count - 1].end = i + 1 } else { ranges.append((i, i + 1)) }
                qi += 1
            }
            i += 1
        }
        return qi == needle.count ? ranges.map(until) : nil
    }

    /// A word character of a JavaScript RegExp without the u flag: \w is [A-Za-z0-9_].
    private static func isWord(_ ch: UInt16) -> Bool {
        (0x61...0x7A).contains(ch) || (0x41...0x5A).contains(ch) || (0x30...0x39).contains(ch) || ch == 0x5F
    }

    /// \b at [at] of [text]: a word character on one side and none on the other.
    private static func isBoundary(_ text: [UInt16], _ at: Int) -> Bool {
        let before = at > 0 && isWord(text[at - 1])
        let after = at < text.count && isWord(text[at])
        return before != after
    }

    /// new RegExp("\\b" + EscapeRegExp(needle) + "\\b").exec(): the first whole-word occurrence, or -1.
    private static func wholeWordIndex(_ text: [UInt16], _ needle: [UInt16]) -> Int {
        var from = 0
        while true {
            let at = indexOf(text, needle, from)
            if at < 0 { return -1 }
            if isBoundary(text, at) && isBoundary(text, at + needle.count) { return at }
            from = at + 1
        }
    }

    /// Kotlin's text.indexOf(needle, from).
    private static func indexOf(_ text: [UInt16], _ needle: [UInt16], _ from: Int) -> Int {
        var at = from
        while at + needle.count <= text.count {
            if text[at..<at + needle.count].elementsEqual(needle) { return at }
            at += 1
        }
        return -1
    }

    // ---- speeddial.js: search ---------------------------------------------------

    private struct FieldMatch {
        let score: Int
        let ranges: [ClosedRange<Int>]
        let contiguous: Bool
    }

    /// fieldMatchScore(): a whole-word hit first, else the most contiguous fuzzy run; null when absent.
    private static func fieldMatchScore(_ norm: [UInt16], _ needle: [UInt16], wholeWord: Bool) -> FieldMatch? {
        if needle.isEmpty { return nil }
        if wholeWord {
            let at = wholeWordIndex(norm, needle)
            if at >= 0 { return FieldMatch(score: 1000 - at * 10, ranges: [until(at, at + needle.count)], contiguous: true) }
        }
        guard let ranges = fuzzyRangesNorm(norm, needle) else { return nil }
        var gaps = 0
        var length = 0
        for (i, range) in ranges.enumerated() {
            if i > 0 { gaps += range.lowerBound - (ranges[i - 1].upperBound + 1) }
            length += range.upperBound + 1 - range.lowerBound
        }
        return FieldMatch(score: 1000 - ranges[0].lowerBound * 10 - gaps * 10, ranges: ranges, contiguous: ranges.count == 1 && length == needle.count)
    }

    /// SEARCH_FIELDS: each searchable text with its weight and the field its ranges highlight (null: search only).
    private struct SearchField: Sendable {
        let text: @Sendable (SpeedDialAction) -> String
        let weight: Int
        let range: SpeedDialField?
    }

    private static let searchFields: [SearchField] = [
        SearchField(text: { $0.title }, weight: scoreTitle, range: .title),
        SearchField(text: { $0.group }, weight: scoreGroup, range: .group),
        SearchField(text: { $0.source }, weight: 0, range: .source),
        SearchField(text: { $0.fullLabel }, weight: 0, range: nil),
        SearchField(text: { $0.titleEn }, weight: scoreTitle, range: .titleEn),
        SearchField(text: { $0.groupEn }, weight: scoreGroup, range: .groupEn),
        SearchField(text: { $0.sourceEn }, weight: 0, range: .sourceEn),
        SearchField(text: { $0.fullLabelEn }, weight: 0, range: .fullLabelEn),
    ]

    private struct Haystack {
        let norm: [UInt16]
        let weight: Int
        let range: SpeedDialField?
    }

    /// searchFields(): an action's non-empty fields, normalized once for the pool.
    private static func haystacks(_ action: SpeedDialAction, _ cache: inout [String: [Haystack]]) -> [Haystack] {
        if let cached = cache[action.id] { return cached }
        let haystacks = searchFields.compactMap { field -> Haystack? in
            let norm = normUnits(field.text(action))
            return norm.isEmpty ? nil : Haystack(norm: norm, weight: field.weight, range: field.range)
        }
        cache[action.id] = haystacks
        return haystacks
    }

    private struct FieldsMatch {
        let score: Int
        let ranges: LinkedHashMap<SpeedDialField, [ClosedRange<Int>]>
    }

    /// matchFields(): one needle against every field: the best weighted score and each highlighted field's ranges.
    private static func matchFields(_ fields: [Haystack], _ needle: [UInt16]) -> FieldsMatch? {
        var best: Int?
        var ranges: LinkedHashMap<SpeedDialField, [ClosedRange<Int>]> = [:]
        for field in fields {
            guard let match = fieldMatchScore(field.norm, needle, wholeWord: true) else { continue }
            let value = (match.contiguous ? scoreContiguous : 0) + field.weight + match.score
            if best.map({ value > $0 }) ?? true { best = value }
            if let range = field.range { ranges[range] = match.ranges }
        }
        return best.map { FieldsMatch(score: $0, ranges: ranges) }
    }

    /// mergeRanges(): the ranges of several tokens in one field, sorted and coalesced.
    public static func mergeRanges(_ ranges: [[ClosedRange<Int>]]) -> [ClosedRange<Int>]? {
        let flat: [ClosedRange<Int>] = Array(ranges.joined()).stableSorted { a, b in
            if a.lowerBound != b.lowerBound { return a.lowerBound < b.lowerBound }
            return a.upperBound < b.upperBound
        }
        if flat.isEmpty { return nil }
        var out: [(start: Int, end: Int)] = []
        out.append((flat[0].lowerBound, flat[0].upperBound + 1))
        for range in flat.dropFirst() {
            let last = out.count - 1
            if range.lowerBound <= out[last].end {
                out[last].end = max(out[last].end, range.upperBound + 1)
            } else {
                out.append((range.lowerBound, range.upperBound + 1))
            }
        }
        return out.map(until)
    }

    /// queryTokens(): the query's whitespace-separated words, normalized.
    public static func queryTokens(_ query: String) -> [String] {
        let norm = normText(query.trim())
        return norm.isEmpty ? [] : split(norm, isWhitespace)
    }

    // iOS: split(Regex) and filter(String::isNotEmpty) in one, for the patterns
    // WHITESPACE ("\\s+"), NON_ALNUM ("[^a-z0-9]+") and COMPLETION_SPLIT ("[\\s:]+").
    private static func split(_ text: String, _ separates: (Unicode.Scalar) -> Bool) -> [String] {
        text.unicodeScalars.split(whereSeparator: separates).map { String($0) }
    }

    /// \s of Android's patterns, which is Unicode's white space.
    private static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isWhitespace
    }

    /// MODE_WORDS: the words that name a settings mode; Simple is left out so it never floods the list.
    private static let modeWords: LinkedHashMap<String, SettingsMode> = [
        "advanced": .advanced,
        "expert": .expert,
        "developer": .develop,
        "develop": .develop,
    ]

    /// modeFilterFromQuery(): the modes named as whole words in [query], once each.
    public static func modeFilterFromQuery(_ query: String) -> [SettingsMode] {
        var found: [SettingsMode] = []
        for word in split(normText(query.trim()), { !("a"..."z").contains($0) && !("0"..."9").contains($0) }) {
            if let mode = modeWords[word], !found.contains(mode) { found.append(mode) }
        }
        return found
    }

    /// searchActions(): every action matching [query], ranked by relevance. The
    /// whole query in one field (a phrase) outranks a match whose words lie in
    /// different fields; a mode keyword appends every setting needing that mode.
    public static func searchActions(_ actions: [SpeedDialAction], _ query: String) -> SpeedDialList {
        let q = query.trim()
        if q.isEmpty { return SpeedDialList(actions: actions) }
        let needle = normUnits(q)
        let tokens = queryTokens(q).map { Array($0.utf16) }
        let modes = modeFilterFromQuery(q)
        // A one-word query's only token is the needle itself: its token pass would repeat the phrase's.
        let tokenPass = tokens.count != 1 || tokens[0] != needle
        var cache: [String: [Haystack]] = [:]
        var scored: [(action: SpeedDialAction, score: Int)] = []
        var matches: LinkedHashMap<String, SpeedDialMatch> = [:]
        for action in actions {
            let fields = haystacks(action, &cache)
            let phrase = matchFields(fields, needle)
            let score: Int
            let ranges: LinkedHashMap<SpeedDialField, [ClosedRange<Int>]>
            if let phrase {
                score = phrase.score + scorePhrase
                ranges = phrase.ranges
            } else {
                if !tokenPass { continue }
                var sum = 0
                var perField: LinkedHashMap<SpeedDialField, [[ClosedRange<Int>]]> = [:]
                var all = true
                for token in tokens {
                    guard let match = matchFields(fields, token) else {
                        all = false
                        break
                    }
                    sum += match.score
                    for (field, fieldRanges) in match.ranges { perField[field, default: []].append(fieldRanges) }
                }
                if !all { continue }
                score = sum
                ranges = perField.compactMapValues(mergeRanges)
            }
            matches[action.id] = SpeedDialMatch(useEyebrowGroup: !action.group.isEmpty, ranges: ranges)
            scored.append((action, score))
        }
        let ranked = scored.stableSorted { a, b in
            a.score != b.score ? a.score > b.score : precedes((a.action.title, b.action.title), (a.action.id, b.action.id))
        }.map(\.action)
        if modes.isEmpty { return SpeedDialList(actions: ranked, matches: matches) }
        let seen = Set(ranked.map(\.id))
        let extras = actions.filter { !seen.contains($0.id) && modes.contains($0.mode) }
            .stableSorted { a, b in precedes((a.title, b.title), (a.id, b.id)) }
        return SpeedDialList(actions: ranked + extras, matches: matches)
    }

    /// completionWords(): the words of a text, split at blanks and the breadcrumb's colons.
    private static func completionWords(_ text: String) -> [String] { split(text) { isWhitespace($0) || $0 == ":" } }

    // iOS: Kotlin's LAST_TOKEN, "(\\S+)\\s*$": the last word, whatever blanks follow it.
    private static func lastToken(_ query: String) -> String? { split(query, isWhitespace).last }

    /// completionFor(): the first word of the ten best results (their name,
    /// then breadcrumb, then their English aliases) that the last word typed
    /// begins; null for none.
    public static func completionFor(_ query: String, _ list: [SpeedDialAction]) -> SpeedDialCompletion? {
        guard let token = lastToken(query) else { return nil }
        let prefix = normUnits(token)
        if prefix.isEmpty { return nil }
        for action in list.prefix(10) {
            let fields = [action.title, action.group, action.source, action.fullLabel, action.titleEn, action.groupEn, action.sourceEn, action.fullLabelEn]
            for field in fields {
                for word in completionWords(field) {
                    let norm = normUnits(word)
                    if norm.count > prefix.count && norm.starts(with: prefix) {
                        return SpeedDialCompletion(suffix: word.substring(prefix.count), word: word, id: action.id)
                    }
                }
            }
        }
        return nil
    }

    /// englishHint(): the English name a row found only through an English alias shows; null otherwise.
    public static func englishHint(_ action: SpeedDialAction, _ match: SpeedDialMatch?, _ visibleMatch: Bool) -> SpeedDialHint? {
        guard let match, !visibleMatch else { return nil }
        let fields: [(first: SpeedDialField, second: String)] = [
            (.titleEn, action.titleEn),
            (.groupEn, action.groupEn),
            (.sourceEn, action.sourceEn),
            (.fullLabelEn, action.fullLabelEn),
        ]
        guard let matched = fields.first(where: { match.ranges[$0.first] != nil }) else { return nil }
        if !action.titleEn.isEmpty { return SpeedDialHint(text: action.titleEn, ranges: match.ranges[.titleEn]) }
        return matched.second.isEmpty ? nil : SpeedDialHint(text: matched.second, ranges: match.ranges[matched.first])
    }

    /// englishBreadcrumb(): the English group or source path a row matched through; null when neither did.
    public static func englishBreadcrumb(_ action: SpeedDialAction, _ match: SpeedDialMatch?) -> SpeedDialHint? {
        guard let match else { return nil }
        if let ranges = match.ranges[.groupEn], !action.groupEn.isEmpty { return SpeedDialHint(text: action.groupEn, ranges: ranges) }
        if let ranges = match.ranges[.sourceEn], !action.sourceEn.isEmpty { return SpeedDialHint(text: action.sourceEn, ranges: ranges) }
        return nil
    }

    // ---- speeddial.js: lists ----------------------------------------------------

    /// actionCategory(): the group, or the first segment of the source breadcrumb, or [other].
    public static func actionCategory(_ action: SpeedDialAction, _ other: String) -> String {
        if !action.group.isEmpty { return action.group }
        let source = action.source
        let at = source.indexOf(" : ")
        let category = at == -1 ? source : source.substring(0, at)
        return category.ifEmpty(other)
    }

    /// actionEyebrow(): the group, else the source.
    public static func actionEyebrow(_ action: SpeedDialAction) -> String { action.group.ifEmpty(action.source) }

    /// groupActions(): stable buckets by category, the categories in case-insensitive order.
    public static func groupActions(_ list: [SpeedDialAction], _ other: String) -> [SpeedDialAction] {
        var buckets: LinkedHashMap<String, [SpeedDialAction]> = [:]
        for action in list { buckets[actionCategory(action, other), default: []].append(action) }
        return buckets.keys.stableSorted { precedes(($0.lowercased(), $1.lowercased())) }.flatMap { buckets[$0]! }
    }

    /// commandList(): a typed query ranks the whole pool; an empty one shows the
    /// recents, then every other action grouped under its category.
    public static func commandList(_ actions: [SpeedDialAction], recents: [SpeedDialAction], query: String, other: String) -> SpeedDialList {
        if !query.trim().isEmpty { return searchActions(actions, query) }
        let recentIds = Set(recents.map(\.id))
        return SpeedDialList(actions: recents + groupActions(actions.filter { !recentIds.contains($0.id) }, other))
    }

    /// commandSections(): the header above each list index of the empty-query list, "Recent" first.
    public static func commandSections(
        _ list: [SpeedDialAction],
        recentCount: Int,
        query: String,
        recent: String,
        other: String
    ) -> LinkedHashMap<Int, String> {
        if !query.trim().isEmpty || list.isEmpty { return [:] }
        var sections: LinkedHashMap<Int, String> = [:]
        if recentCount > 0 { sections[0] = recent }
        var previous: String?
        for i in stride(from: recentCount, to: list.count, by: 1) {
            let category = actionCategory(list[i], other)
            if i == recentCount || category != previous { sections[i] = category }
            previous = category
        }
        return sections
    }

    /// visibleFavourites(): the pins with a live action, each once, in their order.
    public static func visibleFavourites(_ favourites: [String], _ actions: [SpeedDialAction]) -> [String] {
        let live = Set(actions.map(\.id))
        return favourites.enumerated().filter { i, id in live.contains(id) && favourites.firstIndex(of: id) == i }.map(\.element)
    }

    /// favSlotForIndex(): the badge of a bar index, "1".."9" then "0" for the tenth.
    public static func favSlotForIndex(_ index: Int) -> String? {
        if index < 0 || index >= favLimit { return nil }
        return index < 9 ? String(index + 1) : "0"
    }

    /// favIndexForDigit(): 1..9 to 0..8, 0 to 9, -1 for anything else.
    public static func favIndexForDigit(_ digit: Int?) -> Int {
        switch digit {
        case nil: -1
        case 0?: 9
        case let digit? where (1...9).contains(digit): digit - 1
        default: -1
        }
    }

    /// nextSel(): Down from the bar to the list, wrapping at its end; Up wraps, or rises to the bar; Left and Right move in the bar.
    public static func nextSelection(_ selection: SpeedDialSelection, _ arrow: SpeedDialArrow, _ listSize: Int, _ favouriteCount: Int) -> SpeedDialSelection {
        let last = max(0, listSize - 1)
        let i = selection.index
        switch arrow {
        case .down:
            return selection.favourites ? SpeedDialSelection(favourites: false, index: 0) : SpeedDialSelection(favourites: false, index: i >= last ? 0 : i + 1)
        case .up:
            if selection.favourites { return selection }
            if i <= 0 { return favouriteCount > 0 ? SpeedDialSelection(favourites: true, index: 0) : SpeedDialSelection(favourites: false, index: last) }
            return SpeedDialSelection(favourites: false, index: i - 1)
        case .left:
            return selection.favourites ? SpeedDialSelection(favourites: true, index: max(0, i - 1)) : selection
        case .right:
            return selection.favourites ? SpeedDialSelection(favourites: true, index: min(favouriteCount - 1, i + 1)) : selection
        }
    }

    /// selectedActionId(): the id the cursor stands on in the bar or the active list.
    public static func selectedActionId(_ selection: SpeedDialSelection, _ list: [SpeedDialAction], _ favourites: [String]) -> String? {
        selection.favourites ? favourites.getOrNull(selection.index) : list.getOrNull(selection.index)?.id
    }

    /// actionHasDetail(): a description or a wiki page for the footer to show.
    public static func hasDetail(_ action: SpeedDialAction?) -> Bool { action.map { !$0.desc.isEmpty || !$0.wiki.isEmpty } ?? false }

    // ---- speeddial.js: tabs -----------------------------------------------------

    /// prettySource(): every word's first letter upper-cased, the rest lower.
    public static func prettySource(_ source: String) -> String {
        let lower = Array(source.lowercased().utf16)
        let out = lower.enumerated().map { i, ch in
            // Of the word characters only a to z have an upper case.
            (0x61...0x7A).contains(ch) && (i == 0 || !isWord(lower[i - 1])) ? ch - 0x20 : ch
        }
        return String(decoding: out, as: UTF16.self)
    }

    /// tabTitle(): the page's label, or for one added without a label its title-cased id ("home" is "Home").
    public static func tabTitle(_ tab: SpeedDialTab) -> String { tab.title.trim().ifEmpty(prettySource(tab.id)) }

    /// filterTabs(): the pages whose title, id or English title the query fuzzily matches.
    public static func filterTabs(_ tabs: [SpeedDialTab], _ query: String) -> [SpeedDialTab] {
        let q = query.trim()
        if q.isEmpty { return tabs }
        return tabs.filter { fuzzyRanges(tabTitle($0), q) != nil || fuzzyRanges($0.id, q) != nil || (!$0.titleEn.isEmpty && fuzzyRanges($0.titleEn, q) != nil) }
    }

    /// tabAliasHint(): the English title of a page matched only through it, with its ranges.
    public static func tabAliasHint(_ tab: SpeedDialTab, _ query: String) -> SpeedDialHint? {
        let q = query.trim()
        if q.isEmpty || tab.titleEn.isEmpty { return nil }
        if fuzzyRanges(tabTitle(tab), q) != nil || fuzzyRanges(tab.id, q) != nil { return nil }
        return fuzzyRanges(tab.titleEn, q).map { SpeedDialHint(text: tab.titleEn, ranges: $0) }
    }

    /// runJumpToLayer(): the percentage typed, 0 to 100; null for anything else.
    public static func layerPercent(_ text: String) -> Double? {
        let trimmed = text.trim()
        if trimmed.isEmpty { return nil }
        // parseFloat(): the longest number the text starts with.
        guard let value = trimmed.firstMatch(of: parseFloat).flatMap({ Double($0.output.0) }) else { return nil }
        return value.isFinite && (0.0...100.0).contains(value) ? value : nil
    }

    // Computed, as stoi.
    private static var parseFloat: Regex<(Substring, Substring, Substring?)> {
        #/^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?/#.asciiOnlyCharacterClasses()
    }
}
