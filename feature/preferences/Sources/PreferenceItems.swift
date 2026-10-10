// Port of :feature:preferences PreferenceItems.kt of the Android version.

import CoreModel
import CoreUI

/// An item of PreferencesDialog::create_items(), with OrcaSlicer's msgids: its
/// [title] and the [tooltip] its label shows, the title again when it has none,
/// and the page of OrcaSlicer's wiki its label links to (create_item_label()'s
/// wiki_url), empty for none.
enum PreferenceItem: Hashable, Sendable {
    case check(Check)
    case choice(Choice)
    case spin(Spin)
    case checkSeconds(CheckSeconds)
    case language(Language)
    case clear(Clear)
    case open(Open)
    case digits(Digits)
    case decimal(Decimal)

    var key: String {
        switch self {
        case .check(let item): item.key
        case .choice(let item): item.key
        case .spin(let item): item.key
        case .checkSeconds(let item): item.key
        case .language(let item): item.key
        case .clear(let item): item.key
        case .open(let item): item.key
        case .digits(let item): item.key
        case .decimal(let item): item.key
        }
    }

    var title: String {
        switch self {
        case .check(let item): item.title
        case .choice(let item): item.title
        case .spin(let item): item.title
        case .checkSeconds(let item): item.title
        case .language(let item): item.title
        case .clear(let item): item.title
        case .open(let item): item.title
        case .digits(let item): item.title
        case .decimal(let item): item.title
        }
    }

    var tooltip: String {
        switch self {
        case .check(let item): item.tooltip
        case .choice(let item): item.tooltip
        case .spin(let item): item.tooltip
        case .checkSeconds(let item): item.tooltip
        case .language(let item): item.tooltip
        case .clear(let item): item.tooltip
        case .open(let item): item.tooltip
        case .digits(let item): item.tooltip
        case .decimal(let item): item.tooltip
        }
    }

    var wiki: String {
        switch self {
        case .check(let item): item.wiki
        case .spin(let item): item.wiki
        default: ""
        }
    }

    /// create_item_checkbox(): AppConfig::set_bool(), "true" or "false".
    struct Check: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String
        var wiki: String

        init(key: String, title: String, tooltip: String = "", wiki: String = "") {
            self.key = key
            self.title = title
            self.tooltip = tooltip
            self.wiki = wiki
        }
    }

    /// create_item_combobox(): the entry's index, or with [values] the value at
    /// that index; [labels] are msgids, each followed by its untranslated
    /// suffix in [suffixes] when there are any.
    struct Choice: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String
        var labels: [String]
        var values: [String]?
        var suffixes: [String]?

        init(key: String, title: String, tooltip: String, labels: [String], values: [String]? = nil, suffixes: [String]? = nil) {
            self.key = key
            self.title = title
            self.tooltip = tooltip
            self.labels = labels
            self.values = values
            self.suffixes = suffixes
        }

        /// The entry the stored [value] selects: atoi() of it, or its position among [values]; the first otherwise.
        func selected(_ value: String) -> Int {
            // Kotlin's indexOf() is -1 for a value [values] does not hold.
            let index = values.map { $0.firstIndex(of: value) ?? -1 } ?? value.toIntOrNull() ?? 0
            return labels.indices.contains(index) ? index : 0
        }

        func valueOf(_ index: Int) -> String { values?[index] ?? String(index) }
    }

    /// create_item_spinctrl(): a whole number kept within [range] (SpinInput
    /// clamps what it shows too), with [unit] beside it and its second title
    /// [note], which the row writes under the title.
    struct Spin: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String
        var range: ClosedRange<Int>
        var unit: String
        var note: String
        var wiki: String

        init(key: String, title: String, tooltip: String, range: ClosedRange<Int>, unit: String, note: String = "", wiki: String = "") {
            self.key = key
            self.title = title
            self.tooltip = tooltip
            self.range = range
            self.unit = unit
            self.note = note
            self.wiki = wiki
        }
    }

    /// create_item_auto_reslice() and create_item_backup(): the checkbox of
    /// [key] and beside it the seconds of [secondsKey], a whole number the
    /// field takes only while the box is ticked; [secondsTooltip] is the
    /// field's own tooltip.
    struct CheckSeconds: Hashable, Sendable {
        var key: String
        var secondsKey: String
        var title: String
        var tooltip: String
        var secondsTooltip: String

        init(key: String, secondsKey: String, title: String, tooltip: String, secondsTooltip: String) {
            self.key = key
            self.secondsKey = secondsKey
            self.title = title
            self.tooltip = tooltip
            self.secondsTooltip = secondsTooltip
        }
    }

    /// create_item_language_combobox(): the languages of OrcaSlicer's catalogues
    /// (ORCA_LANGUAGES), the app's own selected.
    struct Language: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String

        init(key: String, title: String, tooltip: String = "") {
            self.key = key
            self.title = title
            self.tooltip = tooltip
        }
    }

    /// create_item_button() of "Clear my choice on...": the button empties the remembered choice.
    struct Clear: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String

        init(key: String, title: String, tooltip: String) {
            self.key = key
            self.title = title
            self.tooltip = tooltip
        }
    }

    /// create_item_button() that opens a dialog of its own, [key] naming it, with [button] and dots on its button.
    struct Open: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String
        var button: String

        init(key: String, title: String, tooltip: String, button: String) {
            self.key = key
            self.title = title
            self.tooltip = tooltip
            self.button = button
        }
    }

    /// create_item_input(): digits only (wxFILTER_DIGITS), written as they are typed.
    struct Digits: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String

        init(key: String, title: String, tooltip: String) {
            self.key = key
            self.title = title
            self.tooltip = tooltip
        }
    }

    /// create_camera_orbit_mult_input(): a number kept within [min]..[max], written with two decimals.
    struct Decimal: Hashable, Sendable {
        var key: String
        var title: String
        var tooltip: String
        var min: Double
        var max: Double

        init(key: String, title: String, tooltip: String, min: Double, max: Double) {
            self.key = key
            self.title = title
            self.tooltip = tooltip
            self.min = min
            self.max = max
        }
    }
}

/// get_string_logging_level() of libslic3r, in its order; declared before the pages, which use it.
private let logLevels = AppConfigKeys.logSeverityLevels

/// A group of items under create_item_title().
struct PreferenceSection: Hashable, Sendable {
    var title: String
    var items: [PreferenceItem]

    init(title: String, items: [PreferenceItem]) {
        self.title = title
        self.items = items
    }
}

/// A tab of the dialog (m_pref_tabs).
struct PreferencePage: Hashable, Sendable {
    var title: String
    var sections: [PreferenceSection]

    init(title: String, sections: [PreferenceSection]) {
        self.title = title
        self.sections = sections
    }
}

/// The dialog's tabs in its order, with the items whose features the app has.
/// Left out: what belongs to a desktop window, a mouse or Windows (single
/// instance, window buttons, the downloads folder, camera style, mouse drag and
/// wheel, file associations), BambuLab's network plug-in and devices, and
/// Orca's cloud (logins, the user presets' sync, shared profiles, multi-device
/// management), and the items whose features are not ported yet — see
/// docs/work-plan.md.
let preferencePages: [PreferencePage] = [
    PreferencePage(
        title: "General",
        sections: [
            PreferenceSection(
                title: "Settings",
                items: [
                    .language(PreferenceItem.Language(key: AppConfigKeys.language, title: "Language")),
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.useInches,
                            title: "Units",
                            tooltip: "",
                            labels: ["Metric", "Imperial"],
                            suffixes: [" (mm, g)", " (in, oz)"]
                        )
                    ),
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.defaultPage,
                            title: "Default page",
                            tooltip: "Set the page opened on startup.",
                            labels: ["Home", "Prepare"]
                        )
                    ),
                    .check(PreferenceItem.Check(key: AppConfigKeys.showSplashScreen, title: "Show splash screen", tooltip: "Show the splash screen during startup.")),
                ]
            ),
            PreferenceSection(
                title: "Project",
                items: [
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.projectLoadBehaviour,
                            title: "Load behaviour",
                            tooltip: "Should printer/filament/process settings be loaded when opening a 3MF file?",
                            labels: ["Load All", "Ask When Relevant", "Always Ask", "Load Geometry Only"],
                            values: [
                                AppConfigKeys.loadAll,
                                AppConfigKeys.askWhenRelevant,
                                AppConfigKeys.alwaysAsk,
                                AppConfigKeys.loadGeometryOnly,
                            ]
                        )
                    ),
                    .checkSeconds(
                        PreferenceItem.CheckSeconds(
                            key: AppConfigKeys.backupSwitch,
                            secondsKey: AppConfigKeys.backupInterval,
                            title: "Auto backup",
                            tooltip: "Backup your project periodically to help with restoring from an occasional crash.",
                            secondsTooltip: "The period of backup in seconds."
                        )
                    ),
                    .digits(PreferenceItem.Digits(key: AppConfigKeys.maxRecentCount, title: "Maximum recent files", tooltip: "Maximum count of recent files")),
                    .check(PreferenceItem.Check(key: AppConfigKeys.recentModels, title: "Add STL/STEP files to recent files list")),
                    .check(PreferenceItem.Check(key: AppConfigKeys.noWarnWhenModifiedGcodes, title: "Don't warn when loading 3MF with modified G-code")),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.enableStepMeshSetting,
                            title: "Show options when importing STEP file",
                            tooltip: "If enabled, a parameter settings dialog will appear during STEP file import.",
                            wiki: "import_export#dont-show-again"
                        )
                    ),
                    .spin(
                        PreferenceItem.Spin(
                            key: AppConfigKeys.drcBits,
                            title: "Quality level for Draco export",
                            tooltip: "Controls the quantization bit depth used when compressing the mesh to Draco format.\n" +
                                "0 = lossless compression (geometry is preserved at full precision). Valid lossy values range from 8 to 30.\n" +
                                "Lower values produce smaller files but lose more geometric detail; higher values preserve more detail at the cost of larger files.",
                            range: drcBitsMin...drcBitsMax,
                            unit: "bits",
                            wiki: "import_export#drc"
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.exportSourcesFullPathnames,
                            title: "Store full source file paths in projects",
                            tooltip: "If enabled, saved projects store the absolute path to imported source files (STEP/STL/...), so " +
                                "\"Reload from disk\" still works when the source file is kept in a different folder than the project. " +
                                "If disabled, only the filename is stored, which keeps projects portable and avoids embedding absolute paths."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "Preset",
                items: [
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.rememberPrinterConfig,
                            title: "Remember printer configuration",
                            tooltip: "If enabled, Orca will remember and switch filament/process configuration for each printer automatically."
                        )
                    ),
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.groupFilamentPresets,
                            title: "Group user filament presets",
                            tooltip: "Group user filament presets based on selection",
                            labels: ["All", "None", "By type", "By vendor"]
                        )
                    ),
                ]
            ),
        ]
    ),
    PreferencePage(
        title: "Control",
        sections: [
            PreferenceSection(
                title: "Behaviour",
                items: [
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.autoCalculateFlush,
                            title: "Auto flush after changing...",
                            tooltip: "Auto calculate flushing volumes when selected values changed",
                            labels: ["All", "Color", "None"],
                            values: ["all", "color change", "disabled"]
                        )
                    ),
                    .check(PreferenceItem.Check(key: AppConfigKeys.autoArrange, title: "Auto arrange plate after cloning")),
                ]
            ),
            PreferenceSection(
                title: "Slicing",
                items: [
                    .checkSeconds(
                        PreferenceItem.CheckSeconds(
                            key: AppConfigKeys.autoSliceAfterChange,
                            secondsKey: AppConfigKeys.autoSliceChangeDelaySeconds,
                            title: "Auto slice after changes",
                            tooltip: "If enabled, OrcaSlicer will re-slice automatically whenever slicing-related settings change.",
                            secondsTooltip: "Delay in seconds before auto slicing starts, allowing multiple edits to be grouped. Use 0 to slice immediately."
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.enableHighLowTempMixedPrinting,
                            title: "Remove mixed temperature restriction",
                            tooltip: "With this option enabled, you can print materials with a large temperature difference together."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "Camera",
                items: [
                    .decimal(
                        PreferenceItem.Decimal(
                            key: AppConfigKeys.cameraOrbitMult,
                            title: "Orbit speed multiplier",
                            tooltip: "Multiplies the orbit speed for finer or coarser camera movement.",
                            min: 0.05,
                            max: 2.0
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.zoomToMouse,
                            title: "Zoom to mouse position",
                            tooltip: "Zoom in towards the mouse pointer's position in the 3D view, rather than the 2D window center."
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.useFreeCamera,
                            title: "Use free camera",
                            tooltip: "If enabled, use free camera. If not enabled, use constrained camera."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "Clear my choice on...",
                items: [
                    .clear(PreferenceItem.Clear(key: AppConfigKeys.saveProjectChoise, title: "Unsaved projects", tooltip: "Clear my choice on the unsaved projects.")),
                    .clear(PreferenceItem.Clear(key: AppConfigKeys.savePresetChoise, title: "Unsaved presets", tooltip: "Clear my choice on the unsaved presets.")),
                ]
            ),
        ]
    ),
    PreferencePage(
        title: "Graphics",
        sections: [
            PreferenceSection(
                title: "Realistic View",
                items: [
                    .check(PreferenceItem.Check(key: AppConfigKeys.openglRealisticPhong, title: "Phong shading", tooltip: "Uses Phong shading inside realistic view.")),
                    .check(PreferenceItem.Check(key: AppConfigKeys.openglPhongSsao, title: "SSAO ambient occlusion", tooltip: "Applies SSAO in realistic view.")),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.openglPhongBasicPlateShadows,
                            title: "Shadows",
                            tooltip: "Renders cast shadows on the plate in realistic view."
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.openglPhongSmoothNormals,
                            title: "Smooth normals",
                            tooltip: "Applies smooth normals to the realistic view.\n\nRequires manual scene reload to take effect " +
                                "(right-click on 3D view → \"Reload All\")."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "Anti-aliasing",
                items: [
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.openglAntialiasingSamples,
                            title: "MSAA Multiplier",
                            tooltip: "Set the Multi-Sample Anti-Aliasing level.\n" +
                                "Higher values result in smoother edges, but the impact on performance is exponential.\n" +
                                "Lower values improve performance, at the cost of jagged edges.\n" +
                                "If disabled, its recommended to enable FXAA to reduce jagged edges with minimal performance impact.\n\n" +
                                "Requires application restart.",
                            labels: ["Disabled", "2x", "4x", "8x", "16x"],
                            values: ["0", "2", "4", "8", "16"]
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.openglFxaaEnabled,
                            title: "FXAA post-processing",
                            tooltip: "Applies Fast Approximate Anti-Aliasing as a screen-space pass.\n" +
                                "Useful for disabling or reducing the MSAA setting to improve performance.\n\n" +
                                "Takes effect immediately."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "FPS",
                items: [
                    .spin(
                        PreferenceItem.Spin(
                            key: AppConfigKeys.openglFpsCap,
                            title: "FPS cap",
                            tooltip: "Limits viewport frame rate to reduce GPU load and power usage.\n" +
                                "Set to 0 for unlimited frame rate.",
                            range: 0...AppConfigKeys.maxFpsCap,
                            unit: "FPS",
                            note: "(0 = unlimited)"
                        )
                    ),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.openglShowFpsOverlay,
                            title: "Show FPS overlay",
                            tooltip: "Displays current viewport FPS in the top-right corner."
                        )
                    ),
                ]
            ),
        ]
    ),
    PreferencePage(
        title: "Online",
        sections: [
            PreferenceSection(
                title: "Connection",
                items: [
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.stealthMode,
                            title: "Stealth mode",
                            tooltip: "This disables all cloud features, including Orca Cloud profile syncing. Users who prefer to work entirely offline " +
                                "can enable this option.\nNote: When Stealth Mode is enabled, your user profiles will not be backed up to Orca Cloud."
                        )
                    ),
                    .open(PreferenceItem.Open(key: networkTest, title: "Network test", tooltip: "", button: "Test")),
                ]
            ),
            PreferenceSection(
                title: "Update & sync",
                items: [.check(PreferenceItem.Check(key: AppConfigKeys.syncSystemPreset, title: "Update built-in presets automatically."))]
            ),
        ]
    ),
    PreferencePage(
        title: "Developer",
        sections: [
            PreferenceSection(
                title: "Settings",
                items: [
                    .check(PreferenceItem.Check(key: AppConfigKeys.developerMode, title: "Developer mode", wiki: "option_mode#developer+mode")),
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.showUnsupportedPresets,
                            title: "Show unsupported presets",
                            tooltip: "Show incompatible/unsupported presets in the printer and filament dropdown lists. These presets cannot be selected."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "Experimental Features",
                items: [
                    .check(
                        PreferenceItem.Check(
                            key: AppConfigKeys.keepPainting,
                            title: "Keep painted feature after mesh change",
                            tooltip: "Attempt to keep painted features (color/seam/support/fuzzy etc.) after changing the object mesh " +
                                "(such as cut/reload from disk/simplify/fix etc.)\nHighly experimental! Slow and may create artifact."
                        )
                    ),
                ]
            ),
            PreferenceSection(
                title: "Log Level",
                items: [
                    // create_item_loglevel_combobox(): the level's name is the value.
                    .choice(
                        PreferenceItem.Choice(
                            key: AppConfigKeys.logSeverityLevel,
                            title: "Log Level",
                            tooltip: "Log Level",
                            labels: logLevels,
                            values: logLevels
                        )
                    ),
                ]
            ),
        ]
    ),
]

// DRC.hpp
private let drcBitsMin = 8
private let drcBitsMax = 30

/// The "Network test" item, which opens NetworkTestDialog.
let networkTest = "network_test"
