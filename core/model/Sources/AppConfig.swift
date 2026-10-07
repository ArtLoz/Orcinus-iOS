// Port of :core:model AppConfig.kt of the Android version.

import Foundation
import OrderedCollections

/// Values of OrcaSlicer's app configuration ("app" section) by key, or why they could not be read or written.
public enum AppConfigOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var values: OrderedDictionary<String, String>

        public init(values: OrderedDictionary<String, String>) {
            self.values = values
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What OrcaSlicer's Preferences change on the 3D canvas and the dialogs over it.
public struct CanvasPreferences: Hashable, Sendable {
    /// camera_orbit_mult: how far a finger's motion turns the camera.
    public var orbitSpeed: Double
    /// opengl_antialiasing_samples, as the canvas was created with them.
    public var antialiasingSamples: Int
    /// auto_arrange: CloneDialog's "Auto arrange plate after cloning" when it opens.
    public var autoArrange: Bool
    /// use_inches: the canvas's panels (the object manipulation, the object's
    /// info, the cut and the G-code legend) show lengths in inches and weights
    /// in ounces.
    public var imperialUnits: Bool
    /// use_free_camera: the view turns freely, not about the vertical.
    public var freeCamera: Bool
    /// zoom_to_mouse: a pinch zooms towards the fingers rather than the view's centre.
    public var zoomToMouse: Bool
    /// opengl_fxaa_enabled: the frame goes through FXAA.
    public var fxaa: Bool
    /// opengl_fps_cap: at most this many frames a second; 0 for no limit.
    public var fpsCap: Int
    /// opengl_show_fps_overlay: the frames per second in a corner of the view.
    public var fpsOverlay: Bool
    /// use_perspective_camera: the perspective projection; the orthographic one otherwise.
    public var perspective: Bool
    /// auto_perspective: the side views look orthographically, the others in perspective (Camera::auto_type()).
    public var autoPerspective: Bool
    /// show_3d_navigator: the cube of the camera's views in the view's corner (GLCanvas3D::_render_3d_navigator()).
    public var navigator: Bool
    /// show_canvas_zoom_button: the button that fits the plate or the selection to the view.
    public var zoomButton: Bool
    /// show_overhang: the 3D view of the Prepare page tints the overhangs its supports would hold up.
    public var overhang: Bool
    /// show_outline: the selected objects are drawn with their silhouettes outlined.
    public var outline: Bool
    /// show_labels: the Prepare page's 3D view labels every object on the plate with its name.
    public var labels: Bool
    /// opengl_realistic_mode: the canvas's "Realistic View".
    public var realistic: Bool
    /// show_hints: DailyTipsPanel is expanded.
    public var showHints: Bool
    /// opengl_realistic_phong: the realistic view shades the objects with Phong's model.
    public var phong: Bool
    /// opengl_phong_ssao: the realistic view darkens the frame's hollows (screen-space ambient occlusion).
    public var ssao: Bool
    /// opengl_phong_smooth_normals: the realistic view shades the meshes with smooth normals.
    public var smoothNormals: Bool
    /// opengl_phong_basic_plate_shadows: the realistic view casts the objects' shadows on the plate.
    public var shadows: Bool
    /// show_axes: the coordinate axes at the origin of the plates (Bed3D::render_axes()).
    public var axes: Bool
    /// show_plate_gridlines: the plates' grids.
    public var gridlines: Bool
    /// show_gcode_window: the preview's G-code window, which the legend's button toggles.
    public var gcodeWindow: Bool

    public init(
        orbitSpeed: Double = 1.0,
        antialiasingSamples: Int = 4,
        autoArrange: Bool = true,
        imperialUnits: Bool = false,
        freeCamera: Bool = false,
        zoomToMouse: Bool = false,
        fxaa: Bool = false,
        fpsCap: Int = 0,
        fpsOverlay: Bool = false,
        perspective: Bool = true,
        autoPerspective: Bool = false,
        navigator: Bool = true,
        zoomButton: Bool = true,
        overhang: Bool = false,
        outline: Bool = false,
        labels: Bool = false,
        realistic: Bool = false,
        showHints: Bool = false,
        phong: Bool = true,
        ssao: Bool = false,
        smoothNormals: Bool = false,
        shadows: Bool = false,
        axes: Bool = true,
        gridlines: Bool = true,
        gcodeWindow: Bool = true
    ) {
        self.orbitSpeed = orbitSpeed
        self.antialiasingSamples = antialiasingSamples
        self.autoArrange = autoArrange
        self.imperialUnits = imperialUnits
        self.freeCamera = freeCamera
        self.zoomToMouse = zoomToMouse
        self.fxaa = fxaa
        self.fpsCap = fpsCap
        self.fpsOverlay = fpsOverlay
        self.perspective = perspective
        self.autoPerspective = autoPerspective
        self.navigator = navigator
        self.zoomButton = zoomButton
        self.overhang = overhang
        self.outline = outline
        self.labels = labels
        self.realistic = realistic
        self.showHints = showHints
        self.phong = phong
        self.ssao = ssao
        self.smoothNormals = smoothNormals
        self.shadows = shadows
        self.axes = axes
        self.gridlines = gridlines
        self.gcodeWindow = gcodeWindow
    }
}

/// GizmoObjectManipulation's conversions, with which the canvas shows imperial units.
public enum ImperialUnits {
    public static let inToMm = 25.4
    public static let mmToIn = 0.0393700787
    public static let ozToG = 28.34952
}

/// The keys of the app configuration's "app" section that OrcaSlicer's
/// Preferences dialog edits and the app reads; AppConfig::set_defaults() gives
/// their defaults.
public enum AppConfigKeys {
    /// wxLanguageInfo::CanonicalName of the app's language, which the Language combo box writes.
    public static let language = "language"

    /// "Default page": the page opened on startup, "0" Home and "1" Prepare (AppConfig's default "0").
    public static let defaultPage = "default_page"

    /// "Maximum recent files" (AppConfig's default "18").
    public static let maxRecentCount = "max_recent_count"

    /// "Add STL/STEP files to recent files list": the models added join the recent files while it is "true".
    public static let recentModels = "recent_models"
    public static let useInches = "use_inches"
    public static let noWarnWhenModifiedGcodes = "no_warn_when_modified_gcodes"
    public static let drcBits = "drc_bits"
    public static let exportSourcesFullPathnames = "export_sources_full_pathnames"
    public static let rememberPrinterConfig = "remember_printer_config"
    public static let autoCalculateFlush = "auto_calculate_flush"
    public static let autoArrange = "auto_arrange"
    public static let enableHighLowTempMixedPrinting = "enable_high_low_temp_mixed_printing"
    public static let autoSliceAfterChange = "auto_slice_after_change"
    public static let autoSliceChangeDelaySeconds = "auto_slice_change_delay_seconds"
    public static let cameraOrbitMult = "camera_orbit_mult"
    public static let zoomToMouse = "zoom_to_mouse"
    public static let usePerspectiveCamera = "use_perspective_camera"
    public static let autoPerspective = "auto_perspective"
    public static let show3dNavigator = "show_3d_navigator"
    public static let showCanvasZoomButton = "show_canvas_zoom_button"
    public static let showOverhang = "show_overhang"
    public static let showOutline = "show_outline"
    public static let showLabels = "show_labels"
    public static let showAxes = "show_axes"
    public static let showPlateGridlines = "show_plate_gridlines"
    public static let showGcodeWindow = "show_gcode_window"

    /// DailyTipsPanel's expanded state (AppConfig::set_defaults(): false).
    public static let showHints = "show_hints"

    /// PrintHostSendDialog's "Switch to Device tab after upload.", which the send dialog keeps.
    public static let openDeviceTabPostUpload = "open_device_tab_post_upload"
    public static let useFreeCamera = "use_free_camera"
    public static let openglAntialiasingSamples = "opengl_antialiasing_samples"
    public static let openglFxaaEnabled = "opengl_fxaa_enabled"
    public static let openglFpsCap = "opengl_fps_cap"
    public static let openglShowFpsOverlay = "opengl_show_fps_overlay"
    public static let openglRealisticMode = "opengl_realistic_mode"
    public static let openglRealisticPhong = "opengl_realistic_phong"
    public static let openglPhongBasicPlateShadows = "opengl_phong_basic_plate_shadows"
    public static let openglPhongSsao = "opengl_phong_ssao"
    public static let openglPhongSmoothNormals = "opengl_phong_smooth_normals"
    public static let developerMode = "developer_mode"
    public static let keepPainting = "keep_painting"
    public static let logSeverityLevel = "log_severity_level"

    /// get_string_logging_level() of libslic3r, in its order: the values of [LOG_SEVERITY_LEVEL].
    public static let logSeverityLevels = ["fatal", "error", "warning", "info", "debug", "trace"]
    public static let projectLoadBehaviour = "project_load_behaviour"
    public static let groupFilamentPresets = "group_filament_presets"
    public static let showUnsupportedPresets = "show_unsupported_presets"
    public static let saveProjectChoise = "save_project_choise"
    public static let savePresetChoise = "save_preset_choise"
    public static let enableStepMeshSetting = "enable_step_mesh_setting"
    public static let backupSwitch = "backup_switch"
    public static let backupInterval = "backup_interval"

    /// The "Add Modifier" tip turned off ("Don't show again"); empty while it shows.
    public static let doNotShowModifierTips = "do_not_show_modifer_tips"

    /// The "Edit Process Settings" tip of ObjectList::switch_to_object_process() turned off; empty while it shows.
    public static let doNotShowObjectProcessTips = "do_not_show_object_process_tips"

    /// "Optimize filaments area height for...": the filament count up to which
    /// the sidebar's filament list leaves out its counter (AppConfig's default "10").
    public static let filamentsAreaPreferredCount = "filaments_area_preferred_count"

    /// The warning about a STEP file whose names are not UTF-8, with "Remember my choice." ticked.
    public static let stepNotUtf8NoWarn = "step_not_utf8_no_warn"

    /// "Stealth mode": no online request at all (AppConfig's default "false").
    public static let stealthMode = "stealth_mode"

    /// "Show splash screen": the splash screen shows while the app starts (AppConfig's default "true").
    public static let showSplashScreen = "show_splash_screen"

    /// "Update built-in presets automatically.": the system profiles' updates are checked (AppConfig's default "true").
    public static let syncSystemPreset = "sync_system_preset"

    /// StepMeshDialog's values, which its OK writes (the desktop app's spelling).
    public static let isSplitCompound = "is_split_compound"
    public static let linearDefletion = "linear_defletion"
    public static let angleDefletion = "angle_defletion"

    /// SETTING_PROJECT_LOAD_BEHAVIOUR's values (AppConfig.hpp).
    public static let loadAll = "load_all"
    public static let askWhenRelevant = "ask_when_relevant"
    public static let alwaysAsk = "always_ask"
    public static let loadGeometryOnly = "load_geometry_only"

    /// Every key the app reads once the engine has started.
    public static let all = [
        useInches,
        openDeviceTabPostUpload,
        showHints,
        noWarnWhenModifiedGcodes,
        drcBits,
        exportSourcesFullPathnames,
        rememberPrinterConfig,
        autoCalculateFlush,
        autoArrange,
        enableHighLowTempMixedPrinting,
        autoSliceAfterChange,
        autoSliceChangeDelaySeconds,
        cameraOrbitMult,
        zoomToMouse,
        usePerspectiveCamera,
        autoPerspective,
        show3dNavigator,
        showCanvasZoomButton,
        showOverhang,
        showOutline,
        showLabels,
        showAxes,
        showPlateGridlines,
        showGcodeWindow,
        useFreeCamera,
        openglAntialiasingSamples,
        openglFxaaEnabled,
        openglFpsCap,
        openglShowFpsOverlay,
        openglRealisticMode,
        openglRealisticPhong,
        openglPhongBasicPlateShadows,
        openglPhongSsao,
        openglPhongSmoothNormals,
        developerMode,
        keepPainting,
        logSeverityLevel,
        projectLoadBehaviour,
        groupFilamentPresets,
        showUnsupportedPresets,
        saveProjectChoise,
        savePresetChoise,
        enableStepMeshSetting,
        backupSwitch,
        backupInterval,
        stealthMode,
        showSplashScreen,
        syncSystemPreset,
        doNotShowModifierTips,
        doNotShowObjectProcessTips,
        filamentsAreaPreferredCount,
        defaultPage,
        maxRecentCount,
        recentModels,
    ]

    /// MainFrame's max_recent_count: the number the value reads (ToLong()), 18
    /// when it reads none, kept between 0 and 999 (set_max_recent_count()).
    public static func maxRecentCount(value: String?) -> Int {
        let count = value.flatMap { Int64($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 18
        return Int(min(max(count, 0), 999))
    }

    /// Sidebar::update_filaments_counter()'s std::stoi() of [FILAMENTS_AREA_PREFERRED_COUNT], whose default is 10.
    public static func filamentsAreaPreferredCount(value: String?) -> Int {
        value.flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.map { Int($0) } ?? 10
    }

    /// MainFrame's set_backup_interval(): the seconds between backups while
    /// backup_switch is "true"; 0, no backups, otherwise or for a value that is
    /// not a number.
    public static func backupInterval(switch: String?, interval: String?) -> Int64 {
        if `switch` == "true" {
            interval.flatMap { Int64($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.map { max($0, 0) } ?? 0
        } else {
            0
        }
    }

    /// GLCanvas3D::_get_effective_fps_cap(): std::stoi() of the value within 0 and 240, 0 for none.
    public static func fpsCap(value: String?) -> Int {
        let cap = (value ?? "").firstMatch(of: stol).flatMap { Int32($0.output.1) }.map { Int($0) } ?? 0
        return min(max(cap, 0), maxFpsCap)
    }

    public static let maxFpsCap = 240

    /// get("use_inches") == "1", as the canvas asks; the Units combo box writes its index.
    public static func imperialUnits(value: String?) -> Bool { value == "1" }

    /// AppConfig::get_bool(): "true" or "1".
    public static func bool(value: String?) -> Bool { value == "true" || value == "1" }

    /// GLCanvas3D::on_mouse(): the orbit speed multiplier, 1 while none is set.
    public static func orbitSpeed(value: String?) -> Double {
        value.flatMap { $0.isEmpty ? nil : Double($0) } ?? 1.0
    }

    /// OpenGLManager::create_wxglcanvas(): 0, 2, 4, 8 or 16 samples, 4 for anything else.
    public static func antialiasingSamples(value: String?) -> Int {
        value.flatMap { Set(["0", "2", "4", "8", "16"]).contains($0) ? Int($0) : nil } ?? 4
    }

    /// Plater::priv::auto_slice_delay_seconds(): std::stol() of the value (leading
    /// blanks, a sign and the digits after them), 0 for none or one out of range,
    /// kept within 0 and the seconds a timer of int milliseconds can wait.
    public static func autoSliceDelaySeconds(value: String?) -> Int {
        let seconds = (value ?? "").firstMatch(of: stol).flatMap { Int64($0.output.1) } ?? 0
        return Int(min(max(seconds, 0), Int64(Int32.max) / 1000))
    }

    // Computed rather than stored as in Kotlin: Regex is not Sendable. ASCII
    // classes, as \s and \d of Java's patterns.
    private static var stol: Regex<(Substring, Substring)> { #/^\s*([+-]?\d+)/#.asciiOnlyCharacterClasses() }
}
