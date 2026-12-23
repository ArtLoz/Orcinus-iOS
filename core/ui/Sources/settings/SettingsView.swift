// Port of :core:ui settings/SettingsView.kt of the Android version.

import CoreModel

/// The label colours of GUI_App: which one a setting's label takes (Tab::decorate).
public enum SettingLabelColor: Hashable, Sendable, CaseIterable { case system, modified, `default` }

/// How a setting's field edits its value (OptionsGroup::build_field).
public enum SettingFieldKind: Hashable, Sendable, CaseIterable {
    /// CheckBox
    case checkBox

    /// Choice of the enum's values.
    case choice

    /// Choice that also takes a typed value.
    case openChoice

    /// TextCtrl or SpinCtrl for a number.
    case number

    /// TextCtrl for text, on one line or several.
    case text

    /// ColourPicker
    case color

    /// PointCtrl: the x and y of a point.
    case point

    /// A label that only shows the value (LEGEND).
    case legend

    /// A control the app does not offer yet.
    case unsupported
}

/// The tab's visible content for the edited preset, as ParamsPanel shows it.
public final class SettingsView: Sendable {
    public let tab: SettingsTab
    public let settings: PresetSettings

    private let states: LinkedHashMap<String, SettingState>

    public init(_ tab: SettingsTab, _ settings: PresetSettings) {
        self.tab = tab
        self.settings = settings
        states = LinkedHashMap(settings.settings.map { ($0.id, $0) })
    }

    public func state(_ option: SettingsLineOption) -> SettingState? {
        states[option.id]
    }

    public func definition(_ option: SettingsLineOption) -> SettingDefinition? {
        tab.definitions[option.key]
    }

    /// OG_CustomCtrl::CtrlLine::update_visibility(): the line's first option is
    /// in the mode, and ConfigManipulation did not hide the line.
    public func isVisible(_ line: SettingsLine) -> Bool {
        if line.separator { return true }
        // TabPrinter's "Pre-slice warnings" line, whose placeholder option is comAdvanced.
        if line.widget == .imexPreSliceWarnings { return settings.mode.ordinal >= SettingsMode.advanced.ordinal }
        if line.widget != SettingWidget.none && line.options.isEmpty { return true }
        guard let first = line.options.first.flatMap(definition) else { return false }
        return first.mode.ordinal <= settings.mode.ordinal && line.options.allSatisfy { states[$0.id]?.visible == true }
    }

    /// OG_CustomCtrl::update_visibility(): a group shows when a line other than a separator does.
    public func isVisible(_ group: SettingsGroup) -> Bool {
        group.lines.contains { !$0.separator && isVisible($0) }
    }

    /// Page::update_visibility(): a page shows when one of its groups does.
    public func isVisible(_ page: SettingsPage) -> Bool {
        page.groups.contains { isVisible($0) }
    }

    /// The pages of the tab for this preset, without the ones every line of which is hidden.
    public var visiblePages: [SettingsPage] {
        settings.pages.filter { isVisible($0) }
    }

    /// Tab::decorate()
    public func labelColor(_ state: SettingState) -> SettingLabelColor {
        if !state.system {
            state.modified ? .modified : .default
        } else if settings.isDefault {
            .default
        } else {
            .system
        }
    }

    /// The entries of a combo box: the ones the tab sets, or the definition's.
    public func choices(_ definition: SettingDefinition, _ state: SettingState) -> [SettingChoice] {
        state.choices ?? definition.enumValues.enumerated().map { index, value in
            SettingChoice(value: value, label: definition.enumLabels.getOrNull(index) ?? value)
        }
    }

    /// The label of an option: the one its line gave it, or the definition's.
    public func label(_ definition: SettingDefinition, _ option: SettingsLineOption) -> String {
        option.label.ifEmpty(definition.label)
    }

    /// OptionsGroup::build_field()
    public static func fieldKind(_ definition: SettingDefinition, _ state: SettingState) -> SettingFieldKind {
        if state.choices != nil { return .choice }
        if definition.control == SettingControl.intEnumOpen || definition.control == SettingControl.floatEnumOpen ||
            definition.control == SettingControl.selectOpen {
            return .openChoice
        }
        if definition.control == SettingControl.oneString { return .text }
        if definition.control == SettingControl.color { return .color }
        if definition.control == SettingControl.legend { return .legend }
        if definition.control != SettingControl.default { return .unsupported }
        switch definition.type {
        case .bool, .bools: return .checkBox
        case .enum, .enums: return .choice
        case .float, .floats, .percent, .percents, .floatOrPercent, .floatsOrPercents, .int, .ints: return .number
        case .string, .strings: return .text
        case .point, .points, .point3: return .point
        default: return .unsupported
        }
    }

    /// A text field spans several lines: its definition or the tab's layout says so.
    public static func isMultiline(_ definition: SettingDefinition, _ option: SettingsLineOption) -> Bool {
        option.multiline || definition.multiline
    }

    public static func isCode(_ definition: SettingDefinition, _ option: SettingsLineOption) -> Bool {
        option.isCode || definition.isCode
    }

    /// A field spans the width under its label: its definition, the tab's layout, or the text's height says so.
    public static func isFullWidth(_ definition: SettingDefinition, _ option: SettingsLineOption, _ kind: SettingFieldKind) -> Bool {
        option.fullWidth || definition.fullWidth || (kind == SettingFieldKind.text && isMultiline(definition, option)) ||
            // A list of points is a long text.
            (kind == SettingFieldKind.point && definition.type != SettingType.point)
    }
}

extension SettingsMode {
    /// The label of a mode switch position (ModeSwitchButton): simple, advanced, expert.
    public var switchPosition: Int {
        switch self {
        case .simple: 0
        case .advanced: 1
        case .expert, .develop: 2
        }
    }
}

public func settingsModeAt(_ position: Int) -> SettingsMode {
    switch position {
    case 0: .simple
    case 1: .advanced
    default: .expert
    }
}
