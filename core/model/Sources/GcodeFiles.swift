// Port of :core:model GcodeFiles.kt of the Android version.

/// GCodeProcessorResult::SettingsIds: the presets the G-code's own
/// configuration names, which the legend's "Settings" lists for a G-code file
/// the preview shows on its own; empty for what the G-code does not name.
public struct GcodeSettingsIds: Hashable, Sendable {
    public var printer: String
    public var print: String
    /// By the G-code's filament, from the first.
    public var filaments: [String]

    public init(
        printer: String = "",
        print: String = "",
        filaments: [String] = []
    ) {
        self.printer = printer
        self.print = print
        self.filaments = filaments
    }
}

/// Plater::load_gcode() and Print::export_gcode_from_previous_file(): what the
/// engine read of a G-code file for the preview.
public enum GcodeLoadOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var statistics: SliceStatistics
        /// The toolpaths file, or null when none was written (no valid G-code).
        public var toolpaths: ScenePath?
        /// The requested slice info, or null when none was written.
        public var sliceInfo: ScenePath?
        public var settingsIds: GcodeSettingsIds
        /// get_gcode_layers_zs() is not empty: the file holds G-code the preview shows.
        public var valid: Bool
        /// The G-code's plate type became the project's (curr_bed_type), which the presets then show.
        public var bedTypeChanged: Bool

        public init(
            statistics: SliceStatistics,
            toolpaths: ScenePath?,
            sliceInfo: ScenePath? = nil,
            settingsIds: GcodeSettingsIds,
            valid: Bool,
            bedTypeChanged: Bool = false
        ) {
            self.statistics = statistics
            self.toolpaths = toolpaths
            self.sliceInfo = sliceInfo
            self.settingsIds = settingsIds
            self.valid = valid
            self.bedTypeChanged = bedTypeChanged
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

/// Plater's preview-only modes: a G-code file opened on its own (m_only_gcode,
/// Plater::load_gcode()), or a project of no objects whose plates carry their
/// G-code (m_exported_file, the .gcode.3mf of "Export plate sliced file").
public enum PreviewOnlyKind: Hashable, Sendable, CaseIterable { case gcode, exportedFile }

/// The file the preview-only mode shows, and the name the questions about it
/// use (m_preview_only_filename: the project's name with ".gcode" or ".3mf").
public struct PreviewOnly: Hashable, Sendable {
    public var kind: PreviewOnlyKind
    public var fileName: String
    /// The document it was opened from, which the same file opened again is told by (m_last_loaded_gcode).
    public var document: ExternalDocumentReference?
    /// m_valid_plates_count: the plates whose G-code the file carries.
    public var slicedPlates: Int

    public init(
        kind: PreviewOnlyKind,
        fileName: String,
        document: ExternalDocumentReference? = nil,
        slicedPlates: Int = 1
    ) {
        self.kind = kind
        self.fileName = fileName
        self.document = document
        self.slicedPlates = slicedPlates
    }
}
