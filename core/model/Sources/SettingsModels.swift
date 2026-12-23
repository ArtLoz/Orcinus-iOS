// Port of :core:model SettingsModels.kt of the Android version.

import Foundation

/// What OrcaSlicer's settings tabs edit: its presets, and the settings an object
/// or the plate overrides the process preset with.
public enum PresetKind: Hashable, Sendable, CaseIterable {
    case print
    case filament
    case printer

    /// TabPrintObject: the process settings of one object on the plate.
    case object

    /// TabPrintPlate: the settings of the plate.
    case plate

    /// TabPrintPart: the settings of one part of an object.
    case part

    /// TabPrintLayer: the settings of one height range of an object.
    case layer

    /// Whether the tab edits an object, a part or range of it, or the plate instead of a preset.
    public var isModel: Bool { self != .print && self != .filament && self != .printer }
}

/// The settings an object or the plate overrides the process preset with, as
/// OrcaSlicer keeps them in a ModelConfig: the keys the user set, with their
/// values the way OrcaSlicer writes them into a project.
public struct ModelSettings: Hashable, Sendable {
    public var values: LinkedHashMap<String, String>

    public init(_ values: LinkedHashMap<String, String> = [:]) {
        self.values = values
    }

    public var isEmpty: Bool { values.isEmpty }

    /// ObjectDataViewModel::GetExtruderNumber(): the filament the item prints
    /// with, where 0 is the "default" the desktop list shows for an item that
    /// follows what it belongs to.
    public var extruderNumber: Int { values["extruder"].flatMap { Int($0) } ?? 0 }
}

public enum ModelSettingsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var settings: ModelSettings

        public init(settings: ModelSettings) {
            self.settings = settings
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What a request of an object's or the plate's settings carries, since the
/// engine keeps no plate of its own: the overrides of the object or plate the
/// tab edits, the ones of the plate, which an object's settings follow, and, for
/// a part, the ones of the object it belongs to, which its own sit on.
public struct ModelSettingsRequest: Hashable, Sendable {
    /// One per object the list has selected, in the plate's order; the plate's settings are a single entry.
    public var settings: [ModelSettings]
    public var plate: ModelSettings
    public var parent: ModelSettings

    public init(settings: [ModelSettings] = [], plate: ModelSettings = ModelSettings(), parent: ModelSettings = ModelSettings()) {
        self.settings = settings
        self.plate = plate
        self.parent = parent
    }
}

/// One setting the search can find (Search::Option): the tab it is on, the page
/// and the group it sits in, and its label. The texts are OrcaSlicer's, so the
/// app translates them before it matches a query against them.
public struct SearchOption: Hashable, Sendable {
    public var kind: PresetKind
    public var key: String
    /// The id of its field, which the tab shows the setting under.
    public var id: String
    public var page: [OrcaText]
    public var group: [OrcaText]
    public var label: [OrcaText]
    public var mode: SettingsMode
    /// Search::Option::tooltip: ConfigOptionDef::tooltip, which the Speed Dial's footer shows.
    public var tooltip: [OrcaText]
    /// Search::Option::wiki_path: the label_path of the setting's line, "" for none.
    public var labelPath: String

    public init(
        kind: PresetKind,
        key: String,
        id: String,
        page: [OrcaText],
        group: [OrcaText],
        label: [OrcaText],
        mode: SettingsMode,
        tooltip: [OrcaText] = [],
        labelPath: String = ""
    ) {
        self.kind = kind
        self.key = key
        self.id = id
        self.page = page
        self.group = group
        self.label = label
        self.mode = mode
        self.tooltip = tooltip
        self.labelPath = labelPath
    }

    /// OptionsGroup::get_url() of `labelPath`; nil without one.
    public var wikiUrl: String? { labelPath.isEmpty ? nil : "https://www.orcaslicer.com/wiki/\(labelPath)" }
}

/// ParamType of OrcaSlicer's EditGCodeDialog: how a placeholder is written into G-code.
public enum GcodePlaceholderType: Hashable, Sendable, CaseIterable {
    /// A group of placeholders.
    case group

    /// "key"
    case scalar

    /// "key[]", with the index to fill in.
    case vector

    /// "key[current_extruder]"
    case filamentVector
}

/// A node of EditGCodeDialog's list of placeholders: a group, a subgroup, or a
/// placeholder, in the order the dialog lists them.
public struct GcodePlaceholder: Hashable, Sendable {
    /// The group the node is in, as an index of the list; -1 for a group.
    public var parent: Int
    public var type: GcodePlaceholderType
    /// The name of a group or subgroup.
    public var label: [OrcaText]
    /// The setting a placeholder stands for.
    public var key: String
    /// What the list shows for a placeholder, which the dialog writes into the G-code.
    public var text: String
    /// An icon name of OrcaSlicer's resources/images.
    public var icon: String
    /// The dialog opens with the group expanded.
    public var expanded: Bool

    public init(
        parent: Int,
        type: GcodePlaceholderType,
        label: [OrcaText],
        key: String,
        text: String,
        icon: String,
        expanded: Bool
    ) {
        self.parent = parent
        self.type = type
        self.label = label
        self.key = key
        self.text = text
        self.icon = icon
        self.expanded = expanded
    }
}

/// What EditGCodeDialog opens with: the tab's G-code, and the placeholders it lists.
public struct GcodePlaceholders: Hashable, Sendable {
    public var value: String
    public var placeholders: [GcodePlaceholder]

    public init(value: String, placeholders: [GcodePlaceholder]) {
        self.value = value
        self.placeholders = placeholders
    }
}

public enum GcodePlaceholdersOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var placeholders: GcodePlaceholders

        public init(placeholders: GcodePlaceholders) {
            self.placeholders = placeholders
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What EditGCodeDialog says about the placeholder it has selected.
public struct GcodePlaceholderInfo: Hashable, Sendable {
    /// The label of its definition; empty when it has none, and the key stands for it.
    public var label: [OrcaText]
    /// The type of its value ("float", "integer[]"), which the dialog does not translate.
    public var type: String
    public var description: [OrcaText]
    /// No definition was found.
    public var undefined: Bool

    public init(label: [OrcaText], type: String, description: [OrcaText], undefined: Bool) {
        self.label = label
        self.type = type
        self.description = description
        self.undefined = undefined
    }
}

public enum SearchCatalogOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var options: [SearchOption]

        public init(options: [SearchOption]) {
            self.options = options
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// One line of the search results (Search::FoundOption): the setting, the text
/// the list shows ("Page : Group : Label" as OptionsSearcher builds it), and
/// where the query matched it, which the list marks.
public struct SearchResult: Hashable, Sendable {
    public var option: SearchOption
    public var text: String
    public var matches: [Int]
    public var score: Int

    public init(option: SearchOption, text: String, matches: [Int], score: Int) {
        self.option = option
        self.text = text
        self.matches = matches
        self.score = score
    }
}

/// BedShape::PageType: the shape the printable area of a printer has.
public enum BedShapeKind: Hashable, Sendable, CaseIterable { case rectangle, circle, custom }

/// The printable area of the edited printer as OrcaSlicer's BedShapeDialog shows
/// it. Every shape but a circle is described by the bounding box of the area and
/// the distance of the G-code origin from its front left corner.
public struct BedShape: Hashable, Sendable {
    public var kind: BedShapeKind
    public var sizeX: Double
    public var sizeY: Double
    public var originX: Double
    public var originY: Double
    public var diameter: Double
    /// bed_custom_texture and bed_custom_model of the printer preset.
    public var texture: String
    public var model: String
    /// The points of the area, which a custom shape is drawn from.
    public var points: [Point2]

    public init(
        kind: BedShapeKind = BedShapeKind.rectangle,
        sizeX: Double = 0.0,
        sizeY: Double = 0.0,
        originX: Double = 0.0,
        originY: Double = 0.0,
        diameter: Double = 0.0,
        texture: String = "",
        model: String = "",
        points: [Point2] = []
    ) {
        self.kind = kind
        self.sizeX = sizeX
        self.sizeY = sizeY
        self.originX = originX
        self.originY = originY
        self.diameter = diameter
        self.texture = texture
        self.model = model
        self.points = points
    }
}

/// Bed_2D::repaint()'s grid over a shape, in millimetres: its step, and its
/// thin and bold polylines, clipped to the shape.
public struct BedPreview: Hashable, Sendable {
    public var step: Int
    public var thin: [[Point2]]
    public var bold: [[Point2]]

    public init(step: Int = 0, thin: [[Point2]] = [], bold: [[Point2]] = []) {
        self.step = step
        self.thin = thin
        self.bold = bold
    }
}

/// bed_preview_grid()'s numbers: the step, then the thin and bold polylines, each a count, then every polyline's count of points and their x and y.
public func bedPreviewOf(numbers: [Double]) -> BedPreview {
    if numbers.isEmpty { return BedPreview() }
    var next = 1
    func polylines() -> [[Point2]] {
        let count = Int(next < numbers.count ? numbers[next] : 0.0)
        next += 1
        return (0..<count).map { _ in
            let size = Int(numbers[next])
            next += 1
            return (0..<size).map { _ in
                let point = Point2(x: numbers[next], y: numbers[next + 1])
                next += 2
                return point
            }
        }
    }
    let thin = polylines()
    let bold = polylines()
    return BedPreview(step: Int(numbers[0]), thin: thin, bold: bold)
}

extension BedPreview {
    /// The numbers bedPreviewOf() reads.
    public func numbers() -> [Double] {
        if step == 0 { return [] }
        var numbers = [Double(step)]
        for lines in [thin, bold] {
            numbers.append(Double(lines.count))
            for line in lines {
                numbers.append(Double(line.count))
                for point in line {
                    numbers.append(point.x)
                    numbers.append(point.y)
                }
            }
        }
        return numbers
    }
}

/// A texture or model BedShapeDialog loaded: its kept path, or Orca's message.
public enum BedFileOutcome: Hashable, Sendable {
    case kept(Kept)
    case failure(Failure)
    case tooLarge(TooLarge)

    public struct Kept: Hashable, Sendable {
        public var path: String

        public init(path: String) {
            self.path = path
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }

    /// CreatePrinterPresetDialog takes no file over `limitMb` megabytes
    /// (Utils::is_file_too_large()); it says so where the file's name would be.
    public struct TooLarge: Hashable, Sendable {
        public var limitMb: Int

        public init(limitMb: Int) {
            self.limitMb = limitMb
        }
    }
}

public enum BedShapeOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var shape: BedShape

        public init(shape: BedShape) {
            self.shape = shape
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A value of the table UnsavedChangesDialog::update_list(SyncExtruderParams)
/// shows: an option in the column of an extruder (or of a nozzle variant).
public struct ExtruderSyncCell: Hashable, Sendable {
    /// The position of the option's value in the column, -1 for a column without one.
    public var index: Int
    /// A target whose value differs from the source's: its box, ticked at first, copies the source's value.
    public var copies: Bool
    /// The value there; empty for a column without one.
    public var value: [OrcaText]

    public init(index: Int, copies: Bool, value: [OrcaText]) {
        self.index = index
        self.copies = copies
        self.value = value
    }
}

/// A row of that table: an option, where it sits in the tab, and one cell per column.
public struct ExtruderSyncRow: Hashable, Sendable {
    public var key: String
    public var category: [OrcaText]
    public var group: [OrcaText]
    public var label: [OrcaText]
    public var cells: [ExtruderSyncCell]

    public init(key: String, category: [OrcaText], group: [OrcaText], label: [OrcaText], cells: [ExtruderSyncCell]) {
        self.key = key
        self.category = category
        self.group = group
        self.label = label
        self.cells = cells
    }
}

/// Tab::sync_excluder() up to its dialog: the modified values of the switch's
/// selection on the page the tab shows, which the other extruders (or a
/// filament's other nozzle variants) can take.
public struct ExtruderSync: Hashable, Sendable {
    /// The source and targets as the switch names them; fewer than two: nothing to copy between.
    public var columns: [String]
    /// The source's column.
    public var source: Int
    /// The dialog's caption and question.
    public var title: [OrcaText]
    public var header: [OrcaText]
    /// In the order of the tab; none: "No modifications need to be copied."
    public var rows: [ExtruderSyncRow]

    public init(columns: [String], source: Int, title: [OrcaText], header: [OrcaText], rows: [ExtruderSyncRow]) {
        self.columns = columns
        self.source = source
        self.title = title
        self.header = header
        self.rows = rows
    }
}

public enum ExtruderSyncOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var sync: ExtruderSync

        public init(sync: ExtruderSync) {
            self.sync = sync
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

/// A ticked box of that dialog (get_sync_selection()): the option, and the position of its value in the target's column.
public struct ExtruderCopy: Hashable, Sendable {
    public var key: String
    public var index: Int

    public init(key: String, index: Int) {
        self.key = key
        self.index = index
    }
}

/// Which settings OrcaSlicer's tabs show (ConfigOptionMode), from the fewest to the most.
public enum SettingsMode: Hashable, Sendable, CaseIterable {
    case simple
    case advanced
    case expert
    case develop
}

/// A text of OrcaSlicer, translated with its catalogue as its _() does: `msgid`
/// with `context`, or for `count` its plural `msgidPlural`; then its placeholders
/// (%s, %d, %.3f, %1%) are filled with `args`, translated first when
/// `translateArgs` is set. A text OrcaSlicer shows untranslated is not in the catalogue.
public struct OrcaText: Hashable, Sendable {
    public var msgid: String
    public var args: [String]
    public var translateArgs: Bool
    public var context: String
    public var msgidPlural: String
    public var count: Int64

    public init(
        msgid: String,
        args: [String] = [],
        translateArgs: Bool = false,
        context: String = "",
        msgidPlural: String = "",
        count: Int64 = 0
    ) {
        self.msgid = msgid
        self.args = args
        self.translateArgs = translateArgs
        self.context = context
        self.msgidPlural = msgidPlural
        self.count = count
    }
}

/// The value types of OrcaSlicer's settings (ConfigOptionType).
public enum SettingType: Hashable, Sendable, CaseIterable {
    case none
    case float
    case floats
    case int
    case ints
    case string
    case strings
    case percent
    case percents
    case floatOrPercent
    case floatsOrPercents
    case point
    case points
    case point3
    case bool
    case bools
    case `enum`
    case enums
    case other
}

/// The control a setting's field uses in place of its type's (ConfigOptionDef::GUIType).
public enum SettingControl: Hashable, Sendable, CaseIterable {
    case `default`

    /// A combo box of integers that accepts other integers.
    case intEnumOpen

    /// A combo box of numbers that accepts other numbers.
    case floatEnumOpen
    case color
    case selectOpen
    case slider
    case legend
    case oneString
}

/// A setting as OrcaSlicer defines it (ConfigOptionDef), with what its field
/// needs to draw it. Texts are OrcaSlicer's msgids. The rest of the definition
/// stays in the engine, which checks values, tells the field what to show, and
/// writes the tooltip (settingTooltip): a tab's settings cross two processes, so
/// what the app never reads is not sent.
public struct SettingDefinition: Hashable, Sendable {
    public var key: String
    public var type: SettingType
    public var label: String
    /// A unit, usually.
    public var sidetext: String
    /// The page of the tab the setting belongs to, which the object list names its settings by.
    public var category: String
    public var mode: SettingsMode
    public var control: SettingControl
    public var enumValues: [String]
    public var enumLabels: [String]
    public var multiline: Bool
    public var fullWidth: Bool
    public var isCode: Bool
    /// In lines of text; -1 for the default.
    public var height: Int

    public init(
        key: String,
        type: SettingType,
        label: String,
        sidetext: String,
        category: String,
        mode: SettingsMode,
        control: SettingControl,
        enumValues: [String],
        enumLabels: [String],
        multiline: Bool,
        fullWidth: Bool,
        isCode: Bool,
        height: Int
    ) {
        self.key = key
        self.type = type
        self.label = label
        self.sidetext = sidetext
        self.category = category
        self.mode = mode
        self.control = control
        self.enumValues = enumValues
        self.enumLabels = enumLabels
        self.multiline = multiline
        self.fullWidth = fullWidth
        self.isCode = isCode
        self.height = height
    }
}

/// What a line of a settings tab shows in place of the fields of its options.
public enum SettingWidget: Hashable, Sendable, CaseIterable {
    case none

    /// The shape of the printable area (BedShapeDialog).
    case bedShape

    /// The printers the preset is for.
    case compatiblePrinters

    /// The processes the preset is for.
    case compatiblePrints

    /// The ramming parameters of a filament (RammingDialog).
    case ramming

    /// The printer tab's "Pre-slice warnings" check box, the app configuration's imex_pre_slice_warnings.
    case imexPreSliceWarnings

    /// The printer tab's "Modes" (IMEXModesCtrl): the IDEX/IQEX mode table, whose
    /// rows the line's options hold (imex_mode_names, imex_mode_active_tools,
    /// imex_mode_gcodes, their `SettingState.listValues`).
    case imexModes
}

/// An option of a line of a settings tab, as the tab lays it out.
public struct SettingsLineOption: Hashable, Sendable {
    /// The option's id: its key, and for one value of a vector setting its index ("retraction_length#0").
    public var id: String
    public var key: String
    /// -1 for a setting the line shows whole.
    public var index: Int
    /// The definition's label, or the one the tab gave the option.
    public var label: String
    public var fullWidth: Bool
    public var isCode: Bool
    public var multiline: Bool
    /// In lines of text; -1 for the default.
    public var height: Int
    /// The field offers the custom G-code editor (EditGCodeDialog).
    public var editCustomGcode: Bool

    public init(
        id: String,
        key: String,
        index: Int = -1,
        label: String = "",
        fullWidth: Bool = false,
        isCode: Bool = false,
        multiline: Bool = false,
        height: Int = -1,
        editCustomGcode: Bool = false
    ) {
        self.id = id
        self.key = key
        self.index = index
        self.label = label
        self.fullWidth = fullWidth
        self.isCode = isCode
        self.multiline = multiline
        self.height = height
        self.editCustomGcode = editCustomGcode
    }
}

/// A line of an option group, as OrcaSlicer's Tab appends it.
public struct SettingsLine: Hashable, Sendable {
    /// The line's label; for a line of one option its label.
    public var label: String
    public var tooltip: String
    /// append_separator(): a line without options.
    public var separator: Bool
    public var widget: SettingWidget
    /// A filament override: the check box before the label switches it on.
    public var hasOverride: Bool
    public var options: [SettingsLineOption]
    /// Line::label_path: the page of OrcaSlicer's wiki the label links to, "" for none.
    public var labelPath: String

    public init(
        label: String = "",
        tooltip: String = "",
        separator: Bool = false,
        widget: SettingWidget = SettingWidget.none,
        hasOverride: Bool = false,
        options: [SettingsLineOption] = [],
        labelPath: String = ""
    ) {
        self.label = label
        self.tooltip = tooltip
        self.separator = separator
        self.widget = widget
        self.hasOverride = hasOverride
        self.options = options
        self.labelPath = labelPath
    }

    /// OptionsGroup::get_url(): the wiki page of the line, null without one.
    public var wikiUrl: String? {
        labelPath.isEmpty ? nil : "https://www.orcaslicer.com/wiki/\(labelPath)"
    }
}

public struct SettingsGroup: Hashable, Sendable {
    public var title: String
    /// An icon name of OrcaSlicer's resources/images.
    public var icon: String
    public var lines: [SettingsLine]

    public init(title: String, icon: String, lines: [SettingsLine]) {
        self.title = title
        self.icon = icon
        self.lines = lines
    }
}

public struct SettingsPage: Hashable, Sendable {
    /// The page's name, which requests name it by.
    public var title: String
    /// What the tab shows for it (Tab::translate_category).
    public var label: [OrcaText]
    public var icon: String
    public var groups: [SettingsGroup]
    /// Tab::update_changed_tree_ui(): the page's name has the colour of a
    /// modified value, as a setting on it differs from the saved preset, or on
    /// the tab of an object, a part, a height range or the plate, as the page
    /// overrides one.
    public var modified: Bool

    public init(title: String, label: [OrcaText], icon: String, groups: [SettingsGroup], modified: Bool = false) {
        self.title = title
        self.label = label
        self.icon = icon
        self.groups = groups
        self.modified = modified
    }
}

/// A settings tab: the definitions of the settings it can show, by key.
public struct SettingsTab: Hashable, Sendable {
    public var kind: PresetKind
    public var definitions: LinkedHashMap<String, SettingDefinition>

    public init(kind: PresetKind, definitions: LinkedHashMap<String, SettingDefinition>) {
        self.kind = kind
        self.definitions = definitions
    }
}

public enum SettingsTabOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var tab: SettingsTab

        public init(tab: SettingsTab) {
            self.tab = tab
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// How a message box of OrcaSlicer looks.
public enum DialogIcon: Hashable, Sendable, CaseIterable {
    case info
    case warning
    case error
    case question
}

/// A message box OrcaSlicer shows while it applies a change.
public struct SettingsDialog: Hashable, Sendable {
    /// The check that shows it; an answer to a question names it.
    public var id: String
    public var icon: DialogIcon
    /// The caption's parts; none for the app's own caption.
    public var title: [OrcaText]
    public var text: [OrcaText]
    /// Asks Yes or No; otherwise it only informs.
    public var question: Bool
    /// Labels of the buttons, when the box has its own.
    public var yes: OrcaText?
    public var no: OrcaText?
    /// RichMessageDialog::ShowCheckBox(), or MsgDialog::show_dsa_button() of a
    /// box that only informs: the check box under the message, none without
    /// one, and whether it starts checked. A question's answer carries its
    /// state under `checkboxAnswer`; a box that informs is dismissed with it.
    public var checkbox: OrcaText?
    public var checked: Bool
    /// A third button beside Yes and No (wxCANCEL), which answers nothing; none without one.
    public var cancel: OrcaText?

    public init(
        id: String,
        icon: DialogIcon,
        title: [OrcaText],
        text: [OrcaText],
        question: Bool,
        yes: OrcaText?,
        no: OrcaText?,
        checkbox: OrcaText? = nil,
        checked: Bool = false,
        cancel: OrcaText? = nil
    ) {
        self.id = id
        self.icon = icon
        self.title = title
        self.text = text
        self.question = question
        self.yes = yes
        self.no = no
        self.checkbox = checkbox
        self.checked = checked
        self.cancel = cancel
    }

    /// The answer id the check box's state goes by.
    public var checkboxAnswer: String { id + SettingsDialog.checkboxAnswer }

    /// What follows the question's id in the answer of its check box (CHECKBOX_ANSWER of the engine).
    public static let checkboxAnswer = "#checked"
}

/// An entry of a combo box whose entries the tab sets.
public struct SettingChoice: Hashable, Sendable {
    public var value: String
    public var label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// A setting of the edited preset as its field shows it.
public struct SettingState: Hashable, Sendable {
    /// The option's id, as the lines of the pages name it.
    public var id: String
    public var key: String
    /// The field's text: "0.2", "15%", "1" or "0" for a check box, the enum key ("grid") for a combo box.
    public var value: String
    /// Differs from the saved preset: the field offers to undo the change.
    public var modified: Bool
    /// Equals the preset the edited one inherits from.
    public var system: Bool
    public var enabled: Bool
    public var visible: Bool
    /// The entries the tab gives the combo box in place of the definition's; null for the definition's.
    public var choices: [SettingChoice]?
    /// A filament override: the value may be left to the printer or the process.
    public var nullable: Bool
    /// The override is not set: `value` is the value of the preset it would override.
    public var isNil: Bool
    /// The selected objects disagree on the value, so the field shows none; a change applies to all of them.
    public var mixed: Bool
    /// Whether the override can be switched on at all.
    public var overrideEnabled: Bool
    /// The presets of compatible_printers and compatible_prints, empty for every
    /// preset; the rows of the IDEX/IQEX modes table's setting.
    public var listValues: [String]
    /// The rows of the modes table's setting in the selected preset as it was saved, which a row's reset goes back to.
    public var savedListValues: [String]
    /// Why the field is disabled or its line hidden, which OrcaSlicer's tooltip
    /// tells (OptionStateRegistry); nil when the tab gave no reason.
    public var disabledReason: OrcaText?

    public init(
        id: String,
        key: String,
        value: String,
        modified: Bool,
        system: Bool,
        enabled: Bool,
        visible: Bool,
        choices: [SettingChoice]? = nil,
        nullable: Bool = false,
        isNil: Bool = false,
        mixed: Bool = false,
        overrideEnabled: Bool = true,
        listValues: [String] = [],
        savedListValues: [String] = [],
        disabledReason: OrcaText? = nil
    ) {
        self.id = id
        self.key = key
        self.value = value
        self.modified = modified
        self.system = system
        self.enabled = enabled
        self.visible = visible
        self.choices = choices
        self.nullable = nullable
        self.isNil = isNil
        self.mixed = mixed
        self.overrideEnabled = overrideEnabled
        self.listValues = listValues
        self.savedListValues = savedListValues
        self.disabledReason = disabledReason
    }
}

/// The edited preset of a kind as OrcaSlicer's settings tab shows it.
public struct PresetSettings: Hashable, Sendable {
    public var kind: PresetKind
    public var preset: String
    /// What the preset combo box shows: the name, after "* " when modified.
    public var label: String
    public var dirty: Bool
    /// The preset changed since the project was last saved or started (Tab::saved_preset_is_dirty()).
    public var savedDirty: Bool
    public var isDefault: Bool
    public var isSystem: Bool
    /// The preset inherits from another one, whose values count as system values.
    public var hasParent: Bool
    /// A user preset, which can be deleted.
    public var canDelete: Bool
    public var mode: SettingsMode
    /// The pages the tab lays out for this preset.
    public var pages: [SettingsPage]
    /// The page whose fields the tab toggled.
    public var activePage: String
    /// Tab::m_variant_combo: the extruder variants the filament tab can show
    /// ("drive: nozzle") and the one it shows. The desktop switch appears only
    /// with more than one variant, so a shorter list means no switch.
    public var variants: [String]
    public var variant: Int
    /// Tab::m_extruder_sync, the copy button beside the switch, which shows
    /// with it: whether it is enabled (Tab::extruder_sync_enabled()).
    public var extruderSync: Bool
    public var settings: [SettingState]
    /// The name the save dialog suggests: `saveName`, followed by " - " and the
    /// translation of "Copy" (context "PresetName") when `saveNameCopySuffix` is set.
    public var saveName: String
    public var saveNameCopySuffix: Bool
    /// The settings of the objects or of the plate the tab edits, after the
    /// request, in the order the request carried them; null for a preset tab.
    public var modelSettings: [ModelSettings]?

    public init(
        kind: PresetKind,
        preset: String,
        label: String,
        dirty: Bool,
        savedDirty: Bool = false,
        isDefault: Bool,
        isSystem: Bool,
        hasParent: Bool,
        canDelete: Bool,
        mode: SettingsMode,
        pages: [SettingsPage],
        activePage: String,
        variants: [String] = [],
        variant: Int = 0,
        extruderSync: Bool = false,
        settings: [SettingState],
        saveName: String,
        saveNameCopySuffix: Bool,
        modelSettings: [ModelSettings]? = nil
    ) {
        self.kind = kind
        self.preset = preset
        self.label = label
        self.dirty = dirty
        self.savedDirty = savedDirty
        self.isDefault = isDefault
        self.isSystem = isSystem
        self.hasParent = hasParent
        self.canDelete = canDelete
        self.mode = mode
        self.pages = pages
        self.activePage = activePage
        self.variants = variants
        self.variant = variant
        self.extruderSync = extruderSync
        self.settings = settings
        self.saveName = saveName
        self.saveNameCopySuffix = saveNameCopySuffix
        self.modelSettings = modelSettings
    }
}

public enum PresetSettingsOutcome: Hashable, Sendable {
    case success(Success)
    case question(Question)
    case failure(Failure)

    /// Applied; the message boxes the change showed only informed.
    public struct Success: Hashable, Sendable {
        public var settings: PresetSettings
        public var notices: [SettingsDialog]

        public init(settings: PresetSettings, notices: [SettingsDialog]) {
            self.settings = settings
            self.notices = notices
        }
    }

    /// Nothing was applied: the change is requested again with the answer to
    /// `question`. With `loadsSelection`, loading the selected preset asked it,
    /// and the settings are described again with the answer instead.
    public struct Question: Hashable, Sendable {
        public var question: SettingsDialog
        public var loadsSelection: Bool

        public init(question: SettingsDialog, loadsSelection: Bool) {
            self.question = question
            self.loadsSelection = loadsSelection
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// Whether a preset can be saved under a name (SavePresetDialog).
public enum PresetNameCheck: Hashable, Sendable, CaseIterable {
    case valid

    /// A preset of that name exists and would be overwritten.
    case warning
    case invalid
}

public struct PresetNameValidation: Hashable, Sendable {
    public var check: PresetNameCheck
    /// Why, when the name is not simply valid.
    public var info: [OrcaText]
    /// SavePresetDialog's "User Preset" / "Preset Inside Project": a preset of
    /// that name decides it (`existingInProject`) and the choice is disabled;
    /// otherwise it opens on where the edited preset is.
    public var existing: Bool
    public var existingInProject: Bool
    public var editedInProject: Bool

    public init(
        check: PresetNameCheck,
        info: [OrcaText],
        existing: Bool = false,
        existingInProject: Bool = false,
        editedInProject: Bool = false
    ) {
        self.check = check
        self.info = info
        self.existing = existing
        self.existingInProject = existingInProject
        self.editedInProject = editedInProject
    }
}

/// SavePresetDialog's OK: the name, and where the preset goes.
public struct PresetSave: Hashable, Sendable {
    public var name: String
    /// "Preset Inside Project" rather than "User Preset".
    public var toProject: Bool
    /// "Detach from parent", which the developer mode offers.
    public var detach: Bool

    public init(name: String, toProject: Bool = false, detach: Bool = false) {
        self.name = name
        self.toProject = toProject
        self.detach = detach
    }
}

public enum PresetNameOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var validation: PresetNameValidation

        public init(validation: PresetNameValidation) {
            self.validation = validation
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum PresetNamesOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var names: [String]

        public init(names: [String]) {
            self.names = names
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A value the edited preset changed, as OrcaSlicer's UnsavedChangesDialog lists
/// it: where its setting sits in the tab, and the value before and after.
public struct PresetChange: Hashable, Sendable {
    /// The option's id, as the tab's lines name it ("retraction_length#0").
    public var id: String
    /// The page of the tab, and the option group.
    public var category: [OrcaText]
    public var group: [OrcaText]
    public var label: [OrcaText]
    public var oldValue: [OrcaText]
    public var newValue: [OrcaText]

    public init(
        id: String,
        category: [OrcaText],
        group: [OrcaText],
        label: [OrcaText],
        oldValue: [OrcaText],
        newValue: [OrcaText]
    ) {
        self.id = id
        self.category = category
        self.group = group
        self.label = label
        self.oldValue = oldValue
        self.newValue = newValue
    }
}

/// PrintHostType: the kind of a printer's host, as OrcaSlicer's host_type names
/// them, in the order and with the names PhysicalPrinterDialog lists them by.
public enum PrintHostType: Hashable, Sendable, CaseIterable {
    /// Prusa's own host, which takes a key or a user and password (digest).
    case prusaLink

    /// Prusa's cloud, which takes PrusaLink's requests at connect.prusa3d.com.
    case prusaConnect
    case octoprint
    case duet
    case flashair
    case astrobox
    case repetier

    /// MKS boards: the file over http, the G-code over a TCP console on port 8080.
    case mks
    case esp3d

    /// Creality's own firmware (CrealityPrint): the K2 family prints from its CFS material boxes.
    case crealityPrint
    case obico
    case flashforge
    case simplyprint
    case elegooLink
    case printer3dOs
    case moonraker

    public var key: String {
        switch self {
        case .prusaLink: "prusalink"
        case .prusaConnect: "prusaconnect"
        case .octoprint: "octoprint"
        case .duet: "duet"
        case .flashair: "flashair"
        case .astrobox: "astrobox"
        case .repetier: "repetier"
        case .mks: "mks"
        case .esp3d: "esp3d"
        case .crealityPrint: "crealityprint"
        case .obico: "obico"
        case .flashforge: "flashforge"
        case .simplyprint: "simplyprint"
        case .elegooLink: "elegoolink"
        case .printer3dOs: "3dprinteros"
        case .moonraker: "moonraker"
        }
    }

    public var label: String {
        switch self {
        case .prusaLink: "PrusaLink"
        case .prusaConnect: "PrusaConnect"
        case .octoprint: "Octo/Klipper"
        case .duet: "Duet"
        case .flashair: "FlashAir"
        case .astrobox: "AstroBox"
        case .repetier: "Repetier"
        case .mks: "MKS"
        case .esp3d: "ESP3D"
        case .crealityPrint: "CrealityPrint"
        case .obico: "Obico"
        case .flashforge: "Flashforge"
        case .simplyprint: "SimplyPrint"
        case .elegooLink: "Elegoo Link"
        case .printer3dOs: "3DPrinterOS"
        case .moonraker: "Moonraker (Klipper)"
        }
    }

    /// PrintHost::is_cloud(): a host reached through an account, whose Test button logs in.
    public var isCloud: Bool { self == .obico || self == .simplyprint || self == .printer3dOs }

    /// The cloud hosts that log in outside the app and keep their login in a
    /// file of their own (is_logged_in(), log_out()), which the dialog's
    /// Log Out button forgets.
    public var logsInOutside: Bool { self == .simplyprint || self == .printer3dOs }

    /// Whether the host takes a user and a password instead of a key (AuthorizationType).
    public var takesUserPassword: Bool { self == .prusaLink }

    /// PhysicalPrinterDialog::update(): the hosts that print on one of several
    /// printers of the server (printhost_port), which its Refresh button lists.
    public var supportsMultiplePrinters: Bool { self == .repetier || self == .obico }

    /// PhysicalPrinterDialog::update(): Flashforge's local API also takes the printer's serial number.
    public var takesSerialNumber: Bool { self == .flashforge }

    /// PhysicalPrinterDialog::update(): the cloud hosts that keep their key and page themselves.
    public var showsApiKey: Bool { self != .simplyprint && self != .printer3dOs }

    public var showsWebUi: Bool { self != .simplyprint && self != .printer3dOs }

    /// PhysicalPrinterDialog::update(): SimplyPrint's address is its own.
    public var hostEditable: Bool { self != .simplyprint }

    /// get_post_upload_actions() has StartPrint: whether the send dialog offers
    /// "Upload and Print". FlashAir only stores, SimplyPrint only queues.
    public var startsPrint: Bool { self != .flashair && self != .simplyprint }

    /// PrintHost::has_auto_discovery(): whether PhysicalPrinterDialog offers its
    /// Browse button. OctoPrint and the hosts built on it (PrusaLink,
    /// PrusaConnect, AstroBox) look for OctoPrint's service; Creality's
    /// firmware for its K-series printers, Flashforge for its own.
    public var hasAutoDiscovery: Bool {
        self == .octoprint || self == .prusaLink || self == .prusaConnect || self == .astrobox || self == .crealityPrint ||
            self == .flashforge
    }

    /// get_test_ok_msg(): what the Test button says when the host answered, as OrcaSlicer's msgid.
    public var testOkMessage: String {
        switch self {
        case .prusaLink: "Connection to PrusaLink is working correctly."
        case .prusaConnect: "Connection to Prusa Connect is working correctly."
        case .octoprint: "Connection to OctoPrint is working correctly."
        case .duet: "Connection to Duet is working correctly."
        case .flashair: "Connection to FlashAir is working correctly and upload is enabled."
        case .astrobox: "Connection to AstroBox is working correctly."
        case .repetier: "Connection to Repetier is working correctly."
        case .mks: "Connection to MKS is working correctly."
        case .esp3d: "Connection to ESP3D is working correctly."
        case .crealityPrint: "Connected to CrealityPrint successfully!"
        case .obico: "Connected to Obico successfully!"
        case .flashforge: "Serial connection to Flashforge is working correctly."
        case .simplyprint: "Connected to SimplyPrint successfully!"
        case .elegooLink: "Connection to ElegooLink is working correctly."
        case .printer3dOs: "Connection to 3DPrinterOS cloud works correctly."
        case .moonraker: "Connection to Moonraker is working correctly."
        }
    }

    /// get_test_failed_msg(): "<this>: <why>", as OrcaSlicer's msgid, and the
    /// note some hosts add below.
    public var testFailedMessage: String {
        switch self {
        case .prusaLink: "Could not connect to PrusaLink"
        case .prusaConnect: "Could not connect to Prusa Connect"
        case .octoprint: "Could not connect to OctoPrint"
        case .duet: "Could not connect to Duet"
        case .flashair: "Could not connect to FlashAir"
        case .astrobox: "Could not connect to AstroBox"
        case .repetier: "Could not connect to Repetier"
        case .mks: "Could not connect to MKS"
        case .esp3d: "Could not connect to ESP3D"
        case .crealityPrint: "Could not connect to CrealityPrint"
        case .obico: "Could not connect to Obico"
        case .flashforge: "Could not connect to Flashforge via serial"
        case .simplyprint: "Could not connect to SimplyPrint"
        case .elegooLink: "Could not connect to ElegooLink"
        case .printer3dOs: "Error session check"
        case .moonraker: "Could not connect to Moonraker"
        }
    }

    public var testFailedNote: String? {
        switch self {
        case .octoprint: "Note: OctoPrint version 1.1.0 or higher is required."
        case .flashair: "Note: FlashAir with firmware 2.00.02 or newer and activated upload function is required."
        case .astrobox: "Note: AstroBox version 1.1.0 or higher is required."
        case .repetier: "Note: Repetier version 0.90.0 or higher is required."
        default: nil
        }
    }

    public static func of(key: String) -> PrintHostType? { allCases.first { $0.key == key } }
}

/// A printer the app sends G-code to: the name the send dialog shows it by, and
/// the settings of its host as the printer preset holds them (host_type,
/// print_host, printhost_apikey and the rest, which PhysicalPrinterDialog edits).
public struct PhysicalPrinter: Hashable, Sendable {
    public var name: String
    public var settings: ModelSettings

    public init(name: String, settings: ModelSettings = ModelSettings()) {
        self.name = name
        self.settings = settings
    }

    /// host_type of the printer; null when it is one the app cannot send to.
    public var hostType: PrintHostType? { PrintHostType.of(key: settings.values["host_type"] ?? "") }

    /// print_host: where the printer answers.
    public var host: String { settings.values["print_host"] ?? "" }

    /// printhost_apikey: what the host authorises the upload with.
    public var apiKey: String { settings.values["printhost_apikey"] ?? "" }

    /// printhost_user / printhost_password: what a host that asks for a login takes.
    public var user: String { settings.values["printhost_user"] ?? "" }

    public var password: String { settings.values["printhost_password"] ?? "" }

    /// printhost_cafile: the HTTPS CA file the host's requests trust.
    public var caFile: String { settings.values["printhost_cafile"] ?? "" }

    /// printhost_authorization_type: whether the host is given the key or the
    /// user and password (atKeyPassword / atUserPassword).
    public var usesUserPassword: Bool { settings.values["printhost_authorization_type"] == "user" }

    /// printhost_port: the printer of a server that serves several (Repetier).
    public var port: String { settings.values["printhost_port"] ?? "" }

    /// flashforge_serial_number: what Flashforge's local API knows the printer by.
    public var serialNumber: String { settings.values["flashforge_serial_number"] ?? "" }

    /// The printer's gcode_flavor, which comes with the host's settings because
    /// Flashforge's serial console tells a Klipper firmware from the older one.
    public var gcodeFlavor: String { settings.values["gcode_flavor"] ?? "" }

    /// Flashforge's local API instead of its serial console: the printer has a
    /// serial number and a check code (printhost_apikey), as Flashforge::test()
    /// and Plater::send_gcode_legacy() decide.
    public var usesFlashforgeLocalApi: Bool {
        hostType == PrintHostType.flashforge && !serialNumber.isEmpty && !apiKey.isEmpty
    }

    /// printer_model of the printer, which comes with the host's settings for ElegooLink and 3DPrinterOS.
    public var printerModel: String { settings.values["printer_model"] ?? "" }

    /// ElegooLink's classify_printer_model(): which of Elegoo's protocols the printer speaks.
    public var elegooKind: ElegooKind { ElegooKind.of(printerModel: printerModel) }

    /// get_post_upload_actions() has StartPrint: whether the send dialog offers
    /// "Upload and Print". A Centauri Carbon 2 only stores the file.
    public var canStartPrint: Bool {
        hostType?.startsPrint == true && !(hostType == PrintHostType.elegooLink && elegooKind == ElegooKind.cc2)
    }

    /// get_test_ok_msg(): as OrcaSlicer's msgid; Flashforge says which of its two ways answered.
    public var testOkMessage: String? {
        usesFlashforgeLocalApi ? "Connected to Flashforge local API successfully." : hostType?.testOkMessage
    }

    /// get_test_failed_msg()'s first part, as OrcaSlicer's msgid.
    public var testFailedMessage: String? {
        usesFlashforgeLocalApi ? "Could not connect to Flashforge local API" : hostType?.testFailedMessage
    }

    /// Whether the app knows how to send G-code to it.
    public var canSend: Bool { hostType != nil && !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// ElegooLink's ElegooPrinterType: a Centauri Carbon 2 (a Centauri whose model
/// name ends in 2) has an API of its own, the other Centauri printers take the
/// file in pieces and start it over a WebSocket, and any other Elegoo printer
/// speaks OctoPrint's API.
public enum ElegooKind: Hashable, Sendable, CaseIterable {
    case other
    case cc
    case cc2

    public static func of(printerModel: String) -> ElegooKind {
        if !printerModel.hasPrefix("Elegoo Centauri") { return .other }
        var trimmed = printerModel
        while let last = trimmed.unicodeScalars.last, last == " " || last == "\t" || last == "\r" || last == "\n" {
            trimmed.unicodeScalars.removeLast()
        }
        return trimmed.hasSuffix("2") ? .cc2 : .cc
    }
}

/// What ElegooPrintHostSendDialog adds to "Upload and Print" for a Centauri
/// (printer types Elegoo-CC and Elegoo-C): record a time-lapse, level the
/// heated bed first, and the side of the build plate, a BedType value.
public struct ElegooOptions: Hashable, Sendable {
    public var timeLapse: Bool
    public var heatedBedLeveling: Bool
    public var bedType: Int

    public init(timeLapse: Bool = false, heatedBedLeveling: Bool = false, bedType: Int = ElegooOptions.bedTypePte) {
        self.timeLapse = timeLapse
        self.heatedBedLeveling = heatedBedLeveling
        self.bedType = bedType
    }

    /// BedType::btPC, the smooth side B.
    public static let bedTypePc = 1

    /// BedType::btPTE, the textured side A the dialog starts with.
    public static let bedTypePte = 4

    /// The printer types ElegooPrintHostSendDialog::init() offers the options to.
    public static let printerTypes: Set<String> = ["Elegoo-CC", "Elegoo-C"]

    /// ElegooPrintHostSendDialog's CONFIG_KEY_*: the choices OrcaSlicer.conf keeps in "recent".
    public static let uploadAndPrintKey = "elegoolink_upload_and_print"
    public static let timelapseKey = "elegoolink_timelapse"
    public static let heatedBedLevelingKey = "elegoolink_heated_bed_leveling"
    public static let bedTypeKey = "elegoolink_bed_type"

    /// s_keys_map_BedType: the BedType value of a curr_bed_type key.
    public static func bedTypeOf(key: String) -> Int? {
        switch key {
        case "Default Plate": 0
        case "Cool Plate": 1
        case "Engineering Plate": 2
        case "High Temp Plate": 3
        case "Textured PEI Plate": 4
        case "Textured Cool Plate": 5
        case "Supertack Plate": 6
        default: nil
        }
    }
}

/// FlashforgeDiscoveredPrinter: a Flashforge printer that answered the broadcast of the local network.
public struct FlashforgeDiscoveredPrinter: Hashable, Sendable {
    public var name: String
    public var serialNumber: String
    public var ipAddress: String

    public init(name: String, serialNumber: String, ipAddress: String) {
        self.name = name
        self.serialNumber = serialNumber
        self.ipAddress = ipAddress
    }
}

public enum FlashforgeDiscoveryOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var printers: [FlashforgeDiscoveredPrinter]

        public init(printers: [FlashforgeDiscoveredPrinter]) {
            self.printers = printers
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// FlashforgeMaterialSlot: a slot of the printer's material station (IFS), as
/// its local API reports it; slots are numbered from 1.
public struct FlashforgeMaterialSlot: Hashable, Sendable {
    public var slotId: Int
    public var hasFilament: Bool
    public var materialName: String
    public var materialColor: String

    public init(slotId: Int, hasFilament: Bool, materialName: String, materialColor: String) {
        self.slotId = slotId
        self.hasFilament = hasFilament
        self.materialName = materialName
        self.materialColor = materialColor
    }
}

/// Flashforge::fetch_material_slots(): the station's slots, and whether the printer reports a station at all.
public enum FlashforgeSlotsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var slots: [FlashforgeMaterialSlot]
        public var supportsMaterialStation: Bool

        public init(slots: [FlashforgeMaterialSlot], supportsMaterialStation: Bool) {
            self.slots = slots
            self.supportsMaterialStation = supportsMaterialStation
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A filament of the print fed from a slot of the material station (FlashforgePrintHostSendDialog::extendedInfo()).
public struct FlashforgeMapping: Hashable, Sendable {
    /// The filament's index, the G-code's tool.
    public var toolId: Int
    public var slotId: Int
    public var materialName: String
    public var toolMaterialColor: String
    public var slotMaterialColor: String

    public init(toolId: Int, slotId: Int, materialName: String, toolMaterialColor: String, slotMaterialColor: String) {
        self.toolId = toolId
        self.slotId = slotId
        self.materialName = materialName
        self.toolMaterialColor = toolMaterialColor
        self.slotMaterialColor = slotMaterialColor
    }
}

/// What FlashforgePrintHostSendDialog adds for the local API: level the bed
/// first, record a time-lapse, print from the material station (IFS) with the
/// slot every filament is fed from, and calibrate the flow first (a Creator 5
/// only, `flowCalibrationModels`).
public struct FlashforgeOptions: Hashable, Sendable {
    public var levelingBeforePrint: Bool
    public var timeLapseVideo: Bool
    public var useMaterialStation: Bool
    public var mappings: [FlashforgeMapping]
    /// m_flow_calibration: off whenever the dialog opens; OrcaSlicer.conf does not keep it.
    public var flowCalibration: Bool

    public init(
        levelingBeforePrint: Bool = false,
        timeLapseVideo: Bool = false,
        useMaterialStation: Bool = false,
        mappings: [FlashforgeMapping] = [],
        flowCalibration: Bool = false
    ) {
        self.levelingBeforePrint = levelingBeforePrint
        self.timeLapseVideo = timeLapseVideo
        self.useMaterialStation = useMaterialStation
        self.mappings = mappings
        self.flowCalibration = flowCalibration
    }

    /// FlashforgePrintHostSendDialog's CONFIG_KEY_*: the switches OrcaSlicer.conf keeps in "recent".
    public static let levelingKey = "flashforge_leveling_before_print"
    public static let timelapseKey = "flashforge_timelapse_video"
    public static let ifsKey = "flashforge_use_material_station"

    /// FlashforgePrintHostSendDialog::init(): the printer_model values the "Flow calibration" check box shows for.
    public static let flowCalibrationModels: LinkedHashSet<String> = ["Flashforge Creator 5", "Flashforge Creator 5 Pro"]
}

extension ModelSettings {
    /// PhysicalPrinterDialog::update(), which runs when the dialog opens and when
    /// the kind of host or of its login changes: the address a cloud host fills in by itself is cleared once
    /// another kind of host is chosen, and PrusaConnect, Obico, SimplyPrint and
    /// 3DPrinterOS fill in their own when the field is empty (SimplyPrint always).
    public func withHostDefaults() -> ModelSettings {
        guard let type = PrintHostType.of(key: values["host_type"] ?? "") else { return self }
        var host = values["print_host"] ?? ""
        var webUi = values["print_host_webui"] ?? ""
        if cloudHostAddresses.contains(host) { host = "" }
        switch type {
        case .prusaConnect: if host.isEmpty { host = prusaConnectAddress }
        case .obico: if host.isEmpty { host = obicoAddress }
        case .simplyprint:
            host = simplyprintPanel
            if !webUi.isEmpty { webUi = simplyprintPanel }
        case .printer3dOs: if host.isEmpty { host = printer3dOsAddress }
        default: break
        }
        if host == (values["print_host"] ?? "") && webUi == (values["print_host_webui"] ?? "") { return self }
        var updated = values
        updated["print_host"] = host
        updated["print_host_webui"] = webUi
        return ModelSettings(updated)
    }
}

private let prusaConnectAddress = "https://connect.prusa3d.com"
private let obicoAddress = "https://app.obico.io"
private let simplyprintPanel = "https://simplyprint.io/panel"

/// C3DPrinterOS::default_host().
private let printer3dOsAddress = "https://cloud.3dprinteros.com"

private let cloudHostAddresses: Set<String> =
    [prusaConnectAddress, obicoAddress, "https://simplyprint.io", simplyprintPanel, printer3dOsAddress]

/// PrintHost::get_printers(): the printers a server that serves several prints
/// on (their printhost_port), which the dialog's Refresh button lists.
public enum HostPrintersOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var printers: [String]

        public init(printers: [String]) {
            self.printers = printers
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A slot the printer can feed filament from, as a Creality printer reports its
/// material boxes (CrealityPrint::query_boxes_info): a slot of a CFS box, or the
/// spool holder at the back, which is box 0.
public struct PrinterSlot: Hashable, Sendable {
    /// "T1A": the box and the slot, as the printer names them.
    public var toolId: String
    /// The filament's type, "PLA", "PETG" ...
    public var type: String
    /// "#RRGGBB".
    public var color: String
    public var boxId: Int
    public var materialId: Int

    public init(toolId: String, type: String, color: String, boxId: Int, materialId: Int) {
        self.toolId = toolId
        self.type = type
        self.color = color
        self.boxId = boxId
        self.materialId = materialId
    }

    /// The spool holder, which prints one filament only.
    public var isSpoolHolder: Bool { boxId == 0 }

    /// How the desktop dialog lists it: "1A - PLA", or "Ext - PLA" for the spool holder.
    public var label: String { isSpoolHolder ? "Ext - \(type)" : "\(toolId.dropFirst()) - \(type)" }
}

/// CrealityPrintHostSendDialog: the slot a filament of the plate is fed from
/// unless the user picks another. The desktop dialog looks for a CFS slot with
/// the filament's type and colour, then one with its type, then the spool holder
/// with both, then with the type, and otherwise takes the slot in the filament's
/// place.
public func defaultSlotFor(index: Int, color: String, type: String, slots: [PrinterSlot]) -> Int {
    let passes: [(PrinterSlot) -> Bool] = [
        { !$0.isSpoolHolder && $0.type == type && sameColor(first: $0.color, second: color) },
        { !$0.isSpoolHolder && $0.type == type },
        { $0.isSpoolHolder && $0.type == type && sameColor(first: $0.color, second: color) },
        { $0.isSpoolHolder && $0.type == type },
    ]
    for pass in passes {
        if let found = slots.firstIndex(where: pass) { return found }
    }
    return index < slots.count ? index : 0
}

/// wxColour's comparison: the same red, green and blue, whatever the case.
private func sameColor(first: String, second: String) -> Bool {
    (first.hasPrefix("#") ? first.dropFirst() : first[...]).prefix(6).lowercased()
        == (second.hasPrefix("#") ? second.dropFirst() : second[...]).prefix(6).lowercased()
}

public enum PrinterSlotsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    /// The printer's `model` as its info names it (CrealityPrint::m_model,
    /// "F008"; empty when it did not answer) and the slots of its material boxes.
    public struct Success: Hashable, Sendable {
        public var slots: [PrinterSlot]
        public var model: String

        public init(slots: [PrinterSlot], model: String = "") {
            self.slots = slots
            self.model = model
        }

        /// CrealityPrint::supports_multi_color_print(): a printer of the K2 platform, with material boxes.
        public var multiColor: Bool { crealityMultiColorModels[model] != nil }

        /// CrealityPrint::model_name().
        public var modelName: String { model.isEmpty ? "unreachable" : crealityMultiColorModels[model] ?? "unknown (\(model))" }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// The printers of CrealityPrint::supports_multi_color_print() by their model, as model_name() names them.
public let crealityMultiColorModels: LinkedHashMap<String, String> =
    ["F008": "K2 Plus", "F012": "K2 Pro", "F021": "K2", "F022": "SPARKX i7"]

/// What the send dialog adds for a printer with material boxes
/// (CrealityPrintHostSendDialog::extendedInfo): whether it calibrates before it
/// prints, and the slot every filament of the plate is fed from, in the
/// filaments' order.
public struct PrintOptions: Hashable, Sendable {
    public var selfTest: Bool
    public var slots: [PrinterSlot]
    /// FlashforgePrintHostSendDialog's choices, for a Flashforge printer on its local API.
    public var flashforge: FlashforgeOptions?
    /// ElegooPrintHostSendDialog's choices, for a Centauri that starts the print.
    public var elegoo: ElegooOptions?
    /// UploadOptionsDialog's choices, which a 3DPrinterOS upload needs.
    public var printer3dOs: Printer3dOsChoice?
    /// PrintHostSendDialog's filename(): the upload path, a folder in front
    /// when the user wrote one ("parts/plate.gcode"); empty for the G-code's
    /// own name.
    public var uploadPath: String
    /// PrintHostSendDialog's group of a Repetier server ("#" its default group); empty for none.
    public var group: String
    /// PrintHostSendDialog's storage (PrusaLink's path, Moonraker's root); empty for the host's own.
    public var storage: String
    /// PrintHostJob::switch_to_device_tab: the Device tab shows once the upload went through.
    public var switchToDeviceTab: Bool
    /// use_3mf: the plate goes as a .gcode.3mf (Plater::send_gcode()), which `plateIndex` (1-based) names the plate of.
    public var use3mf: Bool
    public var plateIndex: Int
    /// "Print all" (send_gcode_legacy(PLATE_ALL_IDX)): the .gcode.3mf carries every sliced plate.
    public var allPlates: Bool

    public init(
        selfTest: Bool = false,
        slots: [PrinterSlot] = [],
        flashforge: FlashforgeOptions? = nil,
        elegoo: ElegooOptions? = nil,
        printer3dOs: Printer3dOsChoice? = nil,
        uploadPath: String = "",
        group: String = "",
        storage: String = "",
        switchToDeviceTab: Bool = false,
        use3mf: Bool = false,
        plateIndex: Int = 0,
        allPlates: Bool = false
    ) {
        self.selfTest = selfTest
        self.slots = slots
        self.flashforge = flashforge
        self.elegoo = elegoo
        self.printer3dOs = printer3dOs
        self.uploadPath = uploadPath
        self.group = group
        self.storage = storage
        self.switchToDeviceTab = switchToDeviceTab
        self.use3mf = use3mf
        self.plateIndex = plateIndex
        self.allPlates = allPlates
    }
}

/// The storages PrintHostSendDialog offers (PrintHost::get_storage()): their paths and their names.
public enum HostStorageOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var paths: [String]
        public var names: [String]

        public init(paths: [String], names: [String]) {
            self.paths = paths
            self.names = names
        }
    }

    /// The IOError get_storage() throws: Orca shows it and sends nothing.
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// The printer's host as the edited printer preset holds it, which the
/// sidebar's Connection button edits (PhysicalPrinterDialog), sending G-code
/// goes to (Plater::send_gcode_legacy()) and the Device tab shows the page of.
public struct PrinterConnection: Hashable, Sendable {
    /// host_type, print_host, print_host_webui, printhost_apikey and the rest.
    public var settings: ModelSettings
    /// The name the dialog saves the preset under: the user preset's own,
    /// "Untitled" for the default one, or a system preset's with the
    /// translated " - Copy" after it when `saveNameCopySuffix`.
    public var saveName: String
    public var saveNameCopySuffix: Bool
    /// Sidebar::update_all_preset_comboboxes(): the page the Device tab loads —
    /// the host's page (PrintHost::get_print_host_webui()) or OrcaSlicer's page
    /// that asks for a connection — and the API key its requests carry.
    public var webUi: String
    public var apiKey: String
    /// PresetBundle::use_bbl_device_tab(): a BambuLab printer, whose Device tab is BambuLab's own monitor.
    public var bambuDeviceTab: Bool
    /// Preset::get_printer_type(): the model_id of the printer's vendor model, "Elegoo-CC".
    public var printerType: String
    /// use_3mf: the printer takes the sliced plate as a .gcode.3mf.
    public var use3mf: Bool

    public init(
        settings: ModelSettings,
        saveName: String,
        saveNameCopySuffix: Bool,
        webUi: String,
        apiKey: String,
        bambuDeviceTab: Bool,
        printerType: String = "",
        use3mf: Bool = false
    ) {
        self.settings = settings
        self.saveName = saveName
        self.saveNameCopySuffix = saveNameCopySuffix
        self.webUi = webUi
        self.apiKey = apiKey
        self.bambuDeviceTab = bambuDeviceTab
        self.printerType = printerType
        self.use3mf = use3mf
    }

    /// The host as sending G-code takes it, named after `presetName`.
    public func printer(presetName: String) -> PhysicalPrinter { PhysicalPrinter(name: presetName, settings: settings) }
}

public enum PrinterConnectionOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var connection: PrinterConnection

        public init(connection: PrinterConnection) {
            self.connection = connection
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// PhysicalPrinterDialog's Test button: whether the host at the printer's
/// address answers and is the kind of host the printer says it is
/// (PrintHost::test).
public enum PrintHostTestOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    /// The host answered; `description` is what it said it is, when it said so.
    public struct Success: Hashable, Sendable {
        public var description: String

        public init(description: String) {
            self.description = description
        }
    }

    /// `message` in English; `text` the same as OrcaSlicer's texts, for the catalogue, when it is one.
    public struct Failure: Hashable, Sendable {
        public var message: String
        public var text: [OrcaText]

        public init(message: String, text: [OrcaText] = []) {
            self.message = message
            self.text = text
        }
    }
}

/// BonjourReply: a service of the local network that answered a lookup — the
/// address it answered from, the port it listens on, its name and host, and the
/// TXT values the lookup asked for.
public struct BonjourReply: Hashable, Sendable {
    public var ip: String
    public var port: Int
    public var serviceName: String
    public var hostname: String
    public var txtData: LinkedHashMap<String, String>

    public init(ip: String, port: Int, serviceName: String, hostname: String, txtData: LinkedHashMap<String, String>) {
        self.ip = ip
        self.port = port
        self.serviceName = serviceName
        self.hostname = hostname
        self.txtData = txtData
    }

    /// BonjourReply::path(): the TXT "path", starting with a slash, or "/" without it.
    public var path: String {
        var path = txtData["path"] ?? ""
        if path.isEmpty { path = "/" }
        return path.hasPrefix("/") ? path : "/\(path)"
    }

    /// The address BonjourDialog lists and the host field takes: https for port
    /// 443, the port unless it is 80 or 443, and the path unless it is "/".
    public var fullAddress: String {
        let proto = port == 443 ? "https://" : ""
        let portSuffix = port != 443 && port != 80 ? ":\(port)" : ""
        return proto + ip + portSuffix + (path != "/" ? path : "")
    }
}

/// CrealityHost: a Creality K-series printer the scan of the local network found.
public struct CrealityHost: Hashable, Sendable {
    /// The IPv4 address it answered from.
    public var ip: String
    /// The service type it announces itself by, "_Creality-543324280CDB19._udp.local.".
    public var serviceName: String
    /// "K2-DB19": the last four digits of the service type's suffix.
    public var hostname: String
    /// What http://<ip>/info says the model is, "F008"; empty when it did not answer.
    public var modelCode: String
    /// "K2 Plus", "K2 Pro" or "K2" for a model of the K2 family; empty otherwise.
    public var modelName: String
    public var mac: String
    /// Whether the model is of the K2 family, which prints from CFS boxes.
    public var cfsCapable: Bool

    public init(
        ip: String,
        serviceName: String,
        hostname: String,
        modelCode: String = "",
        modelName: String = "",
        mac: String = "",
        cfsCapable: Bool = false
    ) {
        self.ip = ip
        self.serviceName = serviceName
        self.hostname = hostname
        self.modelCode = modelCode
        self.modelName = modelName
        self.mac = mac
        self.cfsCapable = cfsCapable
    }
}

/// What sending G-code to a printer did (PrintHost::upload).
public enum PrintHostUploadOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    /// The file arrived; `path` is what the host called it, and `openUrl` a
    /// page the host opens after it (SimplyPrint's import, 3DPrinterOS's quick
    /// print), which the desktop opens in the browser.
    public struct Success: Hashable, Sendable {
        public var path: String
        public var openUrl: String?

        public init(path: String, openUrl: String? = nil) {
            self.path = path
            self.openUrl = openUrl
        }
    }

    /// `message` in English; `text` the same as OrcaSlicer's texts, for the catalogue, when it is one.
    public struct Failure: Hashable, Sendable {
        public var message: String
        public var text: [OrcaText]

        public init(message: String, text: [OrcaText] = []) {
            self.message = message
            self.text = text
        }
    }
}

/// The presets a configuration file brought in, or the files an export wrote
/// (OrcaSlicer's Import Configs and Export Preset Bundle).
public enum ConfigTransferOutcome: Hashable, Sendable {
    case success(Success)
    case overwrite(Overwrite)
    case failure(Failure)

    /// The files that were written, or the presets that were imported.
    public struct Success: Hashable, Sendable {
        public var names: [String]

        public init(names: [String]) {
            self.names = names
        }
    }

    /// ConfigsOverwriteConfirmDialog: a preset of this name is already there, and
    /// the import runs again once the user has said what to do with it.
    public struct Overwrite: Hashable, Sendable {
        public var preset: String
        public var names: [String]

        public init(preset: String, names: [String]) {
            self.preset = preset
            self.names = names
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// BundleType of PresetBundle.hpp: how a preset bundle came, as PresetBundleDialog names it.
public enum PresetBundleType: Hashable, Sendable, CaseIterable {
    case `default`
    case local
    case subscribed

    public var label: String {
        switch self {
        case .default: "Default"
        case .local: "Local"
        case .subscribed: "Subscribed"
        }
    }
}

/// A row of PresetBundleDialog's top list (BundleMetadata): the bundle's `name`,
/// `type` and `version`, whether OrcaCloud has an update of it or refuses it,
/// and the names of its presets, which its bottom list shows.
public struct PresetBundleInfo: Hashable, Sendable {
    public var id: String
    public var name: String
    public var type: PresetBundleType
    public var version: String
    public var printers: [String]
    public var filaments: [String]
    public var processes: [String]
    public var updateAvailable: Bool
    public var unauthorized: Bool

    public init(
        id: String,
        name: String,
        type: PresetBundleType,
        version: String,
        printers: [String],
        filaments: [String],
        processes: [String],
        updateAvailable: Bool = false,
        unauthorized: Bool = false
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.version = version
        self.printers = printers
        self.filaments = filaments
        self.processes = processes
        self.updateAvailable = updateAvailable
        self.unauthorized = unauthorized
    }
}

/// The preset bundles the user has (PresetBundleDialog::ListBundles()).
public enum PresetBundlesOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var bundles: [PresetBundleInfo]

        public init(bundles: [PresetBundleInfo]) {
            self.bundles = bundles
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What the user answers about a preset the import would replace, as the dialog's buttons read.
public enum ConfigOverwriteAnswer: Hashable, Sendable, CaseIterable {
    case no
    case yes
    case noToAll
    case yesToAll
}

/// DiffPresetDialog: what two presets of the same kind differ in, each setting
/// with the value both of them hold. Empty changes mean the presets are the same.

/// CreateFilamentPresetDialog: a preset it offers, with the printer it would be made for.
public struct FilamentPresetChoice: Hashable, Sendable {
    public var printer: String
    public var preset: String

    public init(printer: String, preset: String) {
        self.printer = printer
        self.preset = preset
    }
}

/// What the dialog offers: the vendors, the types, and the presets to copy.
public enum CreateFilamentOptionsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var vendors: [String]
        public var types: [String]
        /// "Create Based on Current Filament": the filaments of the chosen type.
        public var baseFilaments: [String]
        /// The presets of the chosen filament.
        public var presets: [FilamentPresetChoice]
        /// "Copy Current Filament Preset": every preset of the chosen type.
        public var copyPresets: [FilamentPresetChoice]

        public init(
            vendors: [String],
            types: [String],
            baseFilaments: [String],
            presets: [FilamentPresetChoice],
            copyPresets: [FilamentPresetChoice]
        ) {
            self.vendors = vendors
            self.types = types
            self.baseFilaments = baseFilaments
            self.presets = presets
            self.copyPresets = copyPresets
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// CreatePrinterPresetDialog: what its two pages offer.
public enum CreatePrinterOptionsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        /// The first page: the vendors and models the dialog knows, and the nozzles.
        public var vendors: [String]
        public var models: [String]
        public var nozzleDiameters: [String]
        /// The installed printers a nozzle is made for, by printer_model.
        public var existingPrinters: [String]
        /// The second page: the vendors whose profiles the app has, and their
        /// printer presets ("<model> @ <nozzle> nozzle"), the nearest the chosen
        /// nozzle first.
        public var presetVendors: [String]
        public var printerPresets: [String]
        /// The presets that come with the chosen printer preset.
        public var filamentPresets: [String]
        public var processPresets: [String]
        /// Whether "Create from Template" can be chosen: not for a printer of several nozzles.
        public var templateAllowed: Bool
        /// The dialog's message when the chosen printer preset cannot be read.
        public var message: String

        public init(
            vendors: [String],
            models: [String],
            nozzleDiameters: [String],
            existingPrinters: [String] = [],
            presetVendors: [String],
            printerPresets: [String],
            filamentPresets: [String],
            processPresets: [String],
            templateAllowed: Bool = true,
            message: String = ""
        ) {
            self.vendors = vendors
            self.models = models
            self.nozzleDiameters = nozzleDiameters
            self.existingPrinters = existingPrinters
            self.presetVendors = presetVendors
            self.printerPresets = printerPresets
            self.filamentPresets = filamentPresets
            self.processPresets = processPresets
            self.templateAllowed = templateAllowed
            self.message = message
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What CreatePrinterPresetDialog's two pages are filled in with.
public struct CreatePrinterRequest: Hashable, Sendable {
    /// Create Type: "Create Nozzle for Existing Printer" rather than "Create Printer".
    public var createNozzle: Bool
    /// "Can't find my printer model": `vendor` and `model` are typed rather than chosen.
    public var customPrinter: Bool
    public var vendor: String
    public var model: String
    /// The printer_model of the installed printer a nozzle is made for.
    public var existingPrinter: String
    /// The nozzle chosen from the list ("0.4").
    public var nozzle: String
    /// "Can't find my nozzle diameter": the nozzle is `customNozzleDiameter` as typed.
    public var customNozzle: Bool
    public var customNozzleDiameter: String
    /// The printable space, its origin, and the height; 0 for a field that holds no number.
    public var sizeX: Double
    public var sizeY: Double
    public var originX: Double
    public var originY: Double
    public var maxPrintHeight: Double
    /// The bed's texture and model files ("Hot Bed SVG", "Hot Bed STL").
    public var customTexture: String
    public var customModel: String
    /// The second page: the vendor and printer preset it is made from.
    public var presetVendor: String
    public var printerPreset: String
    /// Presets: "Create from Template" rather than "Create Based on Current Printer".
    public var fromTemplate: Bool
    public var filamentPresets: [String]
    public var processPresets: [String]

    public init(
        createNozzle: Bool = false,
        customPrinter: Bool = false,
        vendor: String = "",
        model: String = "",
        existingPrinter: String = "",
        nozzle: String = "",
        customNozzle: Bool = false,
        customNozzleDiameter: String = "",
        sizeX: Double = 0.0,
        sizeY: Double = 0.0,
        originX: Double = 0.0,
        originY: Double = 0.0,
        maxPrintHeight: Double = 0.0,
        customTexture: String = "",
        customModel: String = "",
        presetVendor: String = "",
        printerPreset: String = "",
        fromTemplate: Bool = true,
        filamentPresets: [String] = [],
        processPresets: [String] = []
    ) {
        self.createNozzle = createNozzle
        self.customPrinter = customPrinter
        self.vendor = vendor
        self.model = model
        self.existingPrinter = existingPrinter
        self.nozzle = nozzle
        self.customNozzle = customNozzle
        self.customNozzleDiameter = customNozzleDiameter
        self.sizeX = sizeX
        self.sizeY = sizeY
        self.originX = originX
        self.originY = originY
        self.maxPrintHeight = maxPrintHeight
        self.customTexture = customTexture
        self.customModel = customModel
        self.presetVendor = presetVendor
        self.printerPreset = printerPreset
        self.fromTemplate = fromTemplate
        self.filamentPresets = filamentPresets
        self.processPresets = processPresets
    }
}

/// What its Create button was filled in with.
public struct CreateFilamentRequest: Hashable, Sendable {
    public var vendor: String
    /// The vendor the user wrote, which the dialog checks differently.
    public var customVendor: Bool
    public var type: String
    public var serial: String
    public var presets: [FilamentPresetChoice]

    public init(vendor: String, customVendor: Bool, type: String, serial: String, presets: [FilamentPresetChoice]) {
        self.vendor = vendor
        self.customVendor = customVendor
        self.type = type
        self.serial = serial
        self.presets = presets
    }
}

/// What came of creating a filament, or of deleting one of its presets.
public enum PresetCreationOutcome: Hashable, Sendable {
    case success(Success)
    case question(Question)
    case failure(Failure)

    /// The name of the filament ("<vendor> <type> <serial>"), or of the deleted preset.
    public struct Success: Hashable, Sendable {
        public var name: String

        public init(name: String) {
            self.name = name
        }
    }

    /// OrcaSlicer asks before it goes on; the app answers and asks again.
    public struct Question: Hashable, Sendable {
        public var question: SettingsDialog

        public init(question: SettingsDialog) {
            self.question = question
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A filament of the user's own, as the app lists them to edit.
public struct CustomFilament: Hashable, Sendable {
    /// The filament id its presets share.
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum CustomFilamentsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var filaments: [CustomFilament]

        public init(filaments: [CustomFilament]) {
            self.filaments = filaments
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// EditFilamentPresetDialog: what it shows for a filament of the user's own.
public struct FilamentPresetList: Hashable, Sendable {
    public var name: String
    public var vendor: String
    public var type: String
    public var serial: String
    /// Its presets, by the printer each of them is for.
    public var presets: [FilamentPresetChoice]

    public init(name: String, vendor: String, type: String, serial: String, presets: [FilamentPresetChoice]) {
        self.name = name
        self.vendor = vendor
        self.type = type
        self.serial = serial
        self.presets = presets
    }
}

public enum FilamentPresetsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var filament: FilamentPresetList

        public init(filament: FilamentPresetList) {
            self.filament = filament
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// ExportConfigsDialog: what the dialog writes (the radio buttons it opens with).
public enum ConfigExportKind: Hashable, Sendable, CaseIterable {
    /// "Printer config bundle(.orca_printer)": a printer with the presets it prints with.
    case printerBundle

    /// "Filament bundle(.orca_filament)": every preset of one filament.
    case filamentBundle

    /// "Printer presets(.zip)"
    case printerPresets

    /// "Filament presets(.zip)"
    case filamentPresets

    /// "Process presets(.zip)"
    case processPresets
}

/// A check box of the dialog: a printer, or the name a filament's presets share.
public struct ConfigExportEntry: Hashable, Sendable {
    public var name: String
    /// How many presets it carries.
    public var count: Int

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

/// What the dialog offers for an export kind.
public enum ConfigExportOptionsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var entries: [ConfigExportEntry]
        /// The line under the list (m_serial_text), untranslated.
        public var note: String

        public init(entries: [ConfigExportEntry], note: String) {
            self.entries = entries
            self.note = note
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// The presets one side of DiffPresetDialog selects in its combo boxes. An empty
/// name is the preset the app has selected, which the dialog opens with.
public struct ComparedPresets: Hashable, Sendable {
    public var printer: String
    public var print: String
    public var filament: String

    public init(printer: String = "", print: String = "", filament: String = "") {
        self.printer = printer
        self.print = print
        self.filament = filament
    }
}

/// A row of DiffPresetDialog: the combo boxes of one preset kind, and what the
/// presets they select differ in.
public struct PresetKindComparison: Hashable, Sendable {
    public var kind: PresetKind
    /// PresetComboBox::update() of either side, and the preset it selects.
    public var leftPresets: [PresetListItem]
    public var rightPresets: [PresetListItem]
    public var left: String
    public var right: String
    /// Why they were not compared ("One of the presets does not exist"); empty when they were.
    public var problem: String
    /// The settings they differ in; none means they hold the same values.
    public var changes: [PresetChange]
    /// The preset the app edits of this kind, and whether it has unsaved changes.
    public var edited: String
    public var editedDirty: Bool

    public init(
        kind: PresetKind,
        leftPresets: [PresetListItem],
        rightPresets: [PresetListItem],
        left: String,
        right: String,
        problem: String,
        changes: [PresetChange],
        edited: String,
        editedDirty: Bool
    ) {
        self.kind = kind
        self.leftPresets = leftPresets
        self.rightPresets = rightPresets
        self.left = left
        self.right = right
        self.problem = problem
        self.changes = changes
        self.edited = edited
        self.editedDirty = editedDirty
    }
}

/// DiffPresetDialog's Transfer: the values `options` hold in `from` move into `to`.
public struct PresetTransfer: Hashable, Sendable {
    public var kind: PresetKind
    public var from: String
    public var to: String
    /// The ids of the settings the tree has selected ("retraction_length#0").
    public var options: [String]

    public init(kind: PresetKind, from: String, to: String, options: [String]) {
        self.kind = kind
        self.from = from
        self.to = to
        self.options = options
    }
}

public enum PresetComparisonOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var kinds: [PresetKindComparison]

        public init(kinds: [PresetKindComparison]) {
            self.kinds = kinds
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What happens to the unsaved changes of a preset when another one is selected.
public enum PresetChangeAction: Hashable, Sendable, CaseIterable {
    /// A dirty preset selects nothing; the app asks what to do with its changes.
    case ask

    /// The changed values move to the preset that is selected.
    case transfer

    /// The changes are lost with the preset they were made in.
    case discard

    /// The dialog was closed: the selection stops, unless the question was
    /// about a preset that depends on the selected one and suits the new one.
    case cancel
}

/// An answer of UnsavedChangesDialog: its button, and the changes whose box was
/// left unticked (m_option_checks), by the ids of `PresetChange`. A Transfer
/// moves only the ticked ones (get_selected_options()); none unticked moves
/// every change.
public struct PresetChangeAnswer: Hashable, Sendable {
    public var action: PresetChangeAction
    public var unticked: [String]

    public init(action: PresetChangeAction, unticked: [String] = []) {
        self.action = action
        self.unticked = unticked
    }
}

/// The unsaved changes a preset selection stopped at (UnsavedChangesDialog).
public struct PendingPresetChange: Hashable, Sendable {
    /// The choice the app makes once the changes are dealt with.
    public var choice: PresetChoice
    public var kind: PresetKind
    public var changes: [PresetChange]
    /// The changes can be moved to the preset that is selected.
    public var canTransfer: Bool
    /// The name the dialog's Save button suggests.
    public var saveName: String
    public var saveNameCopySuffix: Bool
    /// UnsavedChangesDialog::save(): a preset that can be overwritten is saved
    /// under its own name, `saveName`, without SavePresetDialog.
    public var saveCanOverwrite: Bool
    /// What the user answered the questions before this one (Tab::select_preset() asks one per changed preset).
    public var answers: [PresetChangeAnswer]
    /// The preset with the changes ("You have changed some settings of preset ...").
    public var presetName: String
    /// The changes Transfer leaves behind, the values of other extruder
    /// variants: with one of them ticked it warns "Use Modified Value" first.
    public var transferDropped: [String]
    /// Cancel goes on with the selection, as the changed preset depends on the selected one and suits the new one.
    public var cancelSelects: Bool

    public init(
        choice: PresetChoice,
        kind: PresetKind,
        changes: [PresetChange],
        canTransfer: Bool,
        saveName: String,
        saveNameCopySuffix: Bool,
        saveCanOverwrite: Bool = false,
        answers: [PresetChangeAnswer] = [],
        presetName: String = "",
        transferDropped: [String] = [],
        cancelSelects: Bool = false
    ) {
        self.choice = choice
        self.kind = kind
        self.changes = changes
        self.canTransfer = canTransfer
        self.saveName = saveName
        self.saveNameCopySuffix = saveNameCopySuffix
        self.saveCanOverwrite = saveCanOverwrite
        self.answers = answers
        self.presetName = presetName
        self.transferDropped = transferDropped
        self.cancelSelects = cancelSelects
    }
}

/// A request to a settings tab, which runs again with the answers to its questions.
public enum SettingsRequest: Hashable, Sendable {
    /// The tab for the selected presets.
    case describe
    case selectPage(SelectPage)
    case change(Change)
    case reset(Reset)
    case setOverride(SetOverride)
    case setCompatible(SetCompatible)
    case setMode(SetMode)
    case setVariant(SetVariant)
    case syncExtruders(SyncExtruders)
    case setRammingParameters(SetRammingParameters)
    case setImexModes(SetImexModes)
    case editCustomGcode(EditCustomGcode)
    case save(Save)
    case saveConnection(SaveConnection)
    case delete

    /// The page the tab shows, whose fields it toggles.
    public struct SelectPage: Hashable, Sendable {
        public var page: String

        public init(page: String) {
            self.page = page
        }
    }

    /// The field of the setting `id` changed to `text`.
    public struct Change: Hashable, Sendable {
        public var id: String
        public var text: String

        public init(id: String, text: String) {
            self.id = id
            self.text = text
        }
    }

    /// The undo buttons: `ids`, or every modified setting when empty, back to the saved preset.
    public struct Reset: Hashable, Sendable {
        public var ids: [String]

        public init(ids: [String]) {
            self.ids = ids
        }
    }

    /// The check box of a filament override.
    public struct SetOverride: Hashable, Sendable {
        public var id: String
        public var enabled: Bool

        public init(id: String, enabled: Bool) {
            self.id = id
            self.enabled = enabled
        }
    }

    /// The presets the preset is compatible with; empty for every preset.
    public struct SetCompatible: Hashable, Sendable {
        public var key: String
        public var presets: [String]

        public init(key: String, presets: [String]) {
            self.key = key
            self.presets = presets
        }
    }

    public struct SetMode: Hashable, Sendable {
        public var mode: SettingsMode

        public init(mode: SettingsMode) {
            self.mode = mode
        }
    }

    /// Tab::m_variant_combo: the tab shows the values of another extruder variant.
    public struct SetVariant: Hashable, Sendable {
        public var variant: Int

        public init(variant: Int) {
            self.variant = variant
        }
    }

    /// The Yes of the copy button's dialog (Tab::sync_excluder()): the ticked values take the source's.
    public struct SyncExtruders: Hashable, Sendable {
        public var copies: [ExtruderCopy]

        public init(copies: [ExtruderCopy]) {
            self.copies = copies
        }
    }

    /// RammingDialog's OK: the filament's ramming parameters, as the dialog writes them.
    public struct SetRammingParameters: Hashable, Sendable {
        public var parameters: String

        public init(parameters: String) {
            self.parameters = parameters
        }
    }

    /// IMEXModesCtrl::on_change: the printer's IDEX/IQEX mode table as the editor
    /// holds it (`names`, `tools`, `gcodes`, one entry per row); `removed` the
    /// names of a row it deleted (on_mode_removed), whose plates go back to Primary.
    public struct SetImexModes: Hashable, Sendable {
        public var names: [String]
        public var tools: [String]
        public var gcodes: [String]
        public var removed: [String]

        public init(names: [String], tools: [String], gcodes: [String], removed: [String] = []) {
            self.names = names
            self.tools = tools
            self.gcodes = gcodes
            self.removed = removed
        }
    }

    /// EditGCodeDialog's OK: the custom G-code `key` edited to `gcode`.
    public struct EditCustomGcode: Hashable, Sendable {
        public var key: String
        public var gcode: String

        public init(key: String, gcode: String) {
            self.key = key
            self.gcode = gcode
        }
    }

    /// SavePresetDialog's OK. The Save of UnsavedChangesDialog first reverts
    /// the changes left unticked there, `unticked` (get_unselected_options()).
    public struct Save: Hashable, Sendable {
        public var save: PresetSave
        public var unticked: [String]

        public init(save: PresetSave, unticked: [String] = []) {
            self.save = save
            self.unticked = unticked
        }
    }

    /// PhysicalPrinterDialog's OK, of the printer tab: the host's `settings` on
    /// the edited printer preset, which is saved as `name`.
    public struct SaveConnection: Hashable, Sendable {
        public var settings: ModelSettings
        public var name: String

        public init(settings: ModelSettings, name: String) {
            self.settings = settings
            self.name = name
        }
    }
}

/// Tab::validate_filament_temperature_pairs(): the edited filament `preset` has
/// first-layer and other-layer temperatures further apart than Orca allows, as
/// its "Temperature Safety Check" says in `text`.
public struct FilamentTemperatureWarning: Hashable, Sendable {
    public var preset: String
    public var text: String

    public init(preset: String, text: String) {
        self.preset = preset
        self.text = text
    }
}

/// A question a request asked: it runs again with `answers` and the answer to `dialog`.
public struct PendingSettingsQuestion: Hashable, Sendable {
    public var dialog: SettingsDialog
    public var request: SettingsRequest
    public var answers: LinkedHashMap<String, Bool>
    /// The item the request edits whatever is selected (a row of the Parameter Table); null for the selection.
    public var target: SettingsItem?

    public init(
        dialog: SettingsDialog,
        request: SettingsRequest,
        answers: LinkedHashMap<String, Bool>,
        target: SettingsItem? = nil
    ) {
        self.dialog = dialog
        self.request = request
        self.answers = answers
        self.target = target
    }
}

/// One of OrcaSlicer's settings tabs as the app shows it.
public struct SettingsTabState: Hashable, Sendable {
    public var kind: PresetKind
    /// The definitions of the settings; null until the engine described them.
    public var tab: SettingsTab?
    /// The edited preset with the pages of its tab; null until the engine described it.
    public var settings: PresetSettings?
    /// The page the app shows.
    public var page: String
    /// A request is running.
    public var changing: Bool
    /// Message boxes the requests showed, in order, until they are dismissed.
    public var notices: [SettingsDialog]
    /// A question a request waits for.
    public var question: PendingSettingsQuestion?
    /// Why the last request failed.
    public var problem: String?

    public init(
        kind: PresetKind,
        tab: SettingsTab? = nil,
        settings: PresetSettings? = nil,
        page: String = "",
        changing: Bool = false,
        notices: [SettingsDialog] = [],
        question: PendingSettingsQuestion? = nil,
        problem: String? = nil
    ) {
        self.kind = kind
        self.tab = tab
        self.settings = settings
        self.page = page
        self.changing = changing
        self.notices = notices
        self.question = question
        self.problem = problem
    }
}
