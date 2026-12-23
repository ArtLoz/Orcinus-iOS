// Port of :core:ui settings/SettingsPages.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The row of the tab's pages; the engine toggles the fields of the chosen one.
/// A page with a modified value, or an override on the tab of an object, is
/// named in the colour of a modified value (Tab::update_changed_tree_ui()).
public struct SettingsPageTabs: View {
    private let view: SettingsView
    private let page: SettingsPage
    private let onRequest: (SettingsRequest) -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(view: SettingsView, page: SettingsPage, onRequest: @escaping (SettingsRequest) -> Void) {
        self.view = view
        self.page = page
        self.onRequest = onRequest
    }

    public var body: some View {
        let pages = view.visiblePages
        OrcaUnderlineTabs(
            pages.map { catalog.format($0.label) },
            selectedIndex: max(pages.firstIndex(of: page) ?? -1, 0),
            onSelect: { onRequest(.selectPage(SettingsRequest.SelectPage(page: pages[$0].title))) },
            modified: pages.map(\.modified)
        )
    }
}

/// The tab's pages down the side of a large window, as Tab::m_tabctrl lists
/// them beside the page, with the icon each page is added with
/// (Tab::add_options_page()) and the colour of a modified one
/// (Tab::update_changed_tree_ui()). It stands for `settingsTabItems`' row of
/// page tabs, which the list then leaves out.
public struct SettingsPageList: View {
    private let ui: SettingsTabUi
    @Environment(\.orcaCatalog) private var catalog

    public init(ui: SettingsTabUi) {
        self.ui = ui
    }

    public var body: some View {
        if let view = ui.view, let page = ui.page {
            let pages = view.visiblePages
            OrcaPageList(
                titles: pages.map { catalog.format($0.label) },
                selectedIndex: max(pages.firstIndex(of: page) ?? -1, 0),
                onSelect: { ui.request(.selectPage(SettingsRequest.SelectPage(page: pages[$0].title))) },
                modified: pages.map(\.modified),
                icons: pages.map { OrcaIconName(rawValue: $0.icon) }
            )
            // As the row of tabs: the engine is asked for the page it shows when that
            // page is not among the visible ones.
            .onChange(of: [view.settings.activePage, page.title], initial: true) {
                if view.settings.activePage != page.title { ui.request(.selectPage(SettingsRequest.SelectPage(page: page.title))) }
            }
        }
    }
}

/// The option groups of one page as rows of the screen's list: every group's
/// header and the lines it shows, as ConfigManipulation toggles them. A label
/// tells whether its value is the parent preset's, saved, or modified, and shows
/// the setting's tooltip when tapped; a modified value can be undone. The engine
/// applies every change, as the desktop app does.
///
/// LazyListScope.settingsPageItems(): the rows, each with Kotlin's key as its
/// id, for the screen's List or LazyVStack, which builds only the ones in view.
@MainActor
func settingsPageItems(ui: SettingsTabUi, view: SettingsView, page: SettingsPage) -> some View {
    SettingsPageItems(ui: ui, view: view, page: page)
}

/// A row of a page: a group's header or a line, under Kotlin's key.
private enum PageRow: Identifiable {
    case group(key: String, SettingsGroup)
    case line(key: String, SettingsLine)

    var id: String {
        switch self {
        case .group(let key, _), .line(let key, _): key
        }
    }
}

private struct SettingsPageItems: View {
    let ui: SettingsTabUi
    let view: SettingsView
    let page: SettingsPage
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let rows = page.groups.filter { view.isVisible($0) }.flatMap { group -> [PageRow] in
            let header: [PageRow] = group.title.isEmpty ? [] : [.group(key: "group:\(page.title):\(group.title)", group)]
            let lines = group.lines.filter { view.isVisible($0) }
            return header + lines.enumerated().map { index, line in
                .line(key: "line:\(page.title):\(group.title):\(index):\(line.options.first?.id ?? "")", line)
            }
        }
        ForEach(rows) { row in
            switch row {
            case .group(_, let group):
                OrcaParameterGroupHeader(catalog.translate(group.title), icon: OrcaIconName(rawValue: group.icon) ?? .paramAdvanced)
                    .padding(.top, 8)
            case .line(_, let line):
                // The setting the search jumped to, while its mark is blinking.
                let marked = ui.highlightShown && line.options.contains { $0.id == ui.highlighted }
                SettingsLineRow(
                    view: view,
                    line: line,
                    enabled: ui.enabled,
                    changing: ui.state.changing,
                    onRequest: ui.request,
                    onTooltip: ui.showTooltip,
                    onCompatible: ui.chooseCompatible,
                    onBedShape: ui.openBedShape,
                    onEditGcode: ui.editCustomGcode,
                    onRamming: ui.editRamming,
                    imexPreSliceWarnings: ui.actions.imexPreSliceWarnings,
                    setImexPreSliceWarnings: ui.actions.setImexPreSliceWarnings,
                    loadPlaceholders: { key in await ui.actions.gcodePlaceholders(ui.state.kind, key) },
                    describePlaceholder: { key, presets in await ui.actions.gcodePlaceholder(key, presets) }
                )
                .background(marked ? theme.colors.accentSelected : Color.clear)
            }
        }
    }
}

private struct SettingsLineRow: View {
    let view: SettingsView
    let line: SettingsLine
    let enabled: Bool
    let changing: Bool
    let onRequest: (SettingsRequest) -> Void
    let onTooltip: (_ id: String, _ label: String, _ wikiUrl: String?, _ note: String?) -> Void
    let onCompatible: (_ key: String, _ selected: [String]) -> Void
    let onBedShape: () -> Void
    let onEditGcode: (_ key: String) -> Void
    let onRamming: (_ parameters: String) -> Void
    let imexPreSliceWarnings: () -> Bool
    let setImexPreSliceWarnings: (Bool) -> Void
    let loadPlaceholders: @MainActor (String) async -> GcodePlaceholdersOutcome
    let describePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        if line.separator {
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
                .padding(EdgeInsets(top: 4, leading: 24, bottom: 4, trailing: 12))
        } else if line.widget == .bedShape {
            // OptionsGroup::append_line(): a line with a widget shows the widget
            // and none of its options, so the printable area is the dialog's
            // button alone (TabPrinter::create_bed_shape_widget).
            WidgetLine(label: line.label.ifEmpty(line.options.first?.label ?? ""), enabled: enabled, onClick: onBedShape)
        } else if line.widget == .imexPreSliceWarnings {
            ImexPreSliceWarningsLine(line: line, enabled: enabled, imexPreSliceWarnings: imexPreSliceWarnings, setImexPreSliceWarnings: setImexPreSliceWarnings)
        } else if line.widget == .imexModes {
            // TabPrinter's "Modes" (IMEXModesCtrl), which edits the three settings of the line together.
            ImexModesLine(
                view: view,
                line: line,
                enabled: enabled && !changing,
                onRequest: onRequest,
                loadPlaceholders: loadPlaceholders,
                describePlaceholder: describePlaceholder
            )
        } else if line.widget == .ramming {
            // TabFilament::build(): the "Set ..." button of RammingDialog, which
            // opens with the first value of filament_ramming_parameters.
            let option = line.options.first
            let parameters = option.flatMap { view.state($0) }?.value ?? ""
            let label = line.label.ifEmpty(option.flatMap { view.definition($0) }?.label ?? option?.label ?? "")
            WidgetLine(label: label, enabled: enabled) { onRamming(parameters) }
        } else {
            let lineLabel: String? = !line.label.isEmpty && line.options.count > 1 ? line.label : nil
            VStack(alignment: .leading, spacing: 0) {
                if let lineLabel {
                    // A line of several options: its label, then each option under it with its own label.
                    Text(catalog.translate(lineLabel))
                        .foregroundStyle(colors.textLabel)
                        .font(theme.typography.body14)
                        .padding(EdgeInsets(top: 8, leading: 24, bottom: 0, trailing: 12))
                }
                ForEach(line.options.indices, id: \.self) { index in
                    let option = line.options[index]
                    if let definition = view.definition(option), let state = view.state(option) {
                        SettingOptionRow(
                            view: view,
                            line: line,
                            definition: definition,
                            option: option,
                            state: state,
                            label: line.options.count == 1 ? line.label.ifEmpty(view.label(definition, option)) : view.label(definition, option),
                            indent: lineLabel != nil ? 36 : 24,
                            enabled: enabled,
                            changing: changing,
                            onRequest: onRequest,
                            onTooltip: onTooltip,
                            onCompatible: onCompatible,
                            onEditGcode: onEditGcode
                        )
                    }
                }
            }
        }
    }
}

/// TabPrinter's "Pre-slice warnings" check box, which reads the app configuration as
/// the line is built and writes it when toggled; its tooltip shows under the label.
private struct ImexPreSliceWarningsLine: View {
    let line: SettingsLine
    let enabled: Bool
    let setImexPreSliceWarnings: (Bool) -> Void
    @State private var checked: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(line: SettingsLine, enabled: Bool, imexPreSliceWarnings: () -> Bool, setImexPreSliceWarnings: @escaping (Bool) -> Void) {
        self.line = line
        self.enabled = enabled
        self.setImexPreSliceWarnings = setImexPreSliceWarnings
        _checked = State(initialValue: imexPreSliceWarnings())
    }

    var body: some View {
        let colors = theme.colors
        Toggle(
            isOn: Binding(
                get: { checked },
                set: {
                    checked = $0
                    setImexPreSliceWarnings($0)
                }
            )
        ) {
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(catalog.translate(line.label))
                        .foregroundStyle(colors.labelDefault)
                        .font(theme.typography.body14)
                    Text(catalog.translate(line.tooltip))
                        .foregroundStyle(colors.textDimmed)
                        .font(theme.typography.body12)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                OrcaCheckBox(checked: checked, onCheckedChange: nil, enabled: enabled)
            }
            .padding(.leading, 24)
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .toggleStyle(RowToggleStyle())
        .disabled(!enabled)
    }
}

private struct SettingOptionRow: View {
    let view: SettingsView
    let line: SettingsLine
    let definition: SettingDefinition
    let option: SettingsLineOption
    let state: SettingState
    let label: String
    let indent: CGFloat
    let enabled: Bool
    let changing: Bool
    let onRequest: (SettingsRequest) -> Void
    let onTooltip: (_ id: String, _ label: String, _ wikiUrl: String?, _ note: String?) -> Void
    let onCompatible: (_ key: String, _ selected: [String]) -> Void
    let onEditGcode: (_ key: String) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let text = catalog.translate(label)
        // OptionStateRegistry::description(): the tooltip of a disabled field tells why.
        let disabledNote = state.disabledReason.flatMap { reason in
            state.enabled ? nil : catalog.format(OrcaText(msgid: "Disabled: %1%", args: [catalog.format(reason)]))
        }
        let labelColor = switch view.labelColor(state) {
        case .modified: colors.labelModified
        case .system: colors.labelSystem
        case .default: colors.labelDefault
        }
        let kind = SettingsView.fieldKind(definition, state)
        // A filament override is edited once its check box is on; the field
        // otherwise shows the value it would override.
        let fieldEnabled = enabled && state.enabled && !(line.hasOverride && state.isNil)
        let commit: (String) -> Void = { value in onRequest(.change(SettingsRequest.Change(id: state.id, text: value))) }
        let fullWidth = SettingsView.isFullWidth(definition, option, kind)

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                if line.hasOverride {
                    // The check box before the label switches the override on (Tab::create_near_label_widget).
                    OrcaCheckBox(
                        checked: !state.isNil,
                        onCheckedChange: { onRequest(.setOverride(SettingsRequest.SetOverride(id: state.id, enabled: $0))) },
                        enabled: enabled && state.overrideEnabled
                    )
                    .accessibilityLabel(CoreUIStrings.settingOverride(text))
                    .padding(.trailing, 6)
                }
                Button { onTooltip(state.id, text, line.wikiUrl, disabledNote) } label: {
                    Text(text)
                        .foregroundStyle(labelColor)
                        .font(theme.typography.body14)
                        .multilineTextAlignment(.leading)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.orcaPlain)
                .accessibilityHint(CoreUIStrings.settingTooltip)
                if !fullWidth {
                    SettingField(
                        view: view,
                        definition: definition,
                        option: option,
                        state: state,
                        line: line,
                        kind: kind,
                        enabled: fieldEnabled,
                        changing: changing,
                        onCommit: commit,
                        onCompatible: onCompatible
                    )
                    .frame(width: 140, alignment: .trailing)
                }
                // The undo button of a modified value (OG_CustomCtrl draws a blank bullet otherwise).
                ZStack {
                    if state.modified {
                        OrcaIconButton(
                            .undo,
                            contentDescription: CoreUIStrings.settingUndo(text),
                            onClick: { onRequest(.reset(SettingsRequest.Reset(ids: [state.id]))) },
                            enabled: enabled
                        )
                    }
                }
                .frame(width: 40, height: 40)
                // The edit button OG_CustomCtrl draws after the undo buttons of a
                // custom G-code (Field::has_edit_ui): it opens EditGCodeDialog.
                if option.editCustomGcode {
                    OrcaIconButton(
                        .edit,
                        contentDescription: catalog.translate("Edit Custom G-code"),
                        onClick: { onEditGcode(state.key) },
                        enabled: enabled
                    )
                }
            }
            .padding(.leading, indent)
            .padding(.trailing, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            if fullWidth {
                SettingField(
                    view: view,
                    definition: definition,
                    option: option,
                    state: state,
                    line: line,
                    kind: kind,
                    enabled: fieldEnabled,
                    changing: changing,
                    onCommit: commit,
                    onCompatible: onCompatible
                )
                .padding(EdgeInsets(top: 0, leading: indent, bottom: 6, trailing: 12))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SettingField: View {
    let view: SettingsView
    let definition: SettingDefinition
    let option: SettingsLineOption
    let state: SettingState
    let line: SettingsLine
    let kind: SettingFieldKind
    let enabled: Bool
    let changing: Bool
    let onCommit: (String) -> Void
    let onCompatible: (_ key: String, _ selected: [String]) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if line.widget == .compatiblePrinters || line.widget == .compatiblePrints {
            CompatiblePresetsField(state: state, enabled: enabled) { onCompatible(state.key, state.listValues) }
        } else {
            let unit = catalog.translate(definition.sidetext)
            switch kind {
            // TabPrintModel: a value the selected objects disagree on is half checked.
            case .checkBox:
                OrcaSwitch(
                    checked: state.value == "1",
                    onCheckedChange: { onCommit($0 ? "1" : "0") },
                    enabled: enabled,
                    mixed: state.mixed
                )
            case .choice:
                ChoiceField(choices: view.choices(definition, state), value: state.value, enabled: enabled, onCommit: onCommit)
            case .openChoice:
                CommitTextField(
                    value: state.value,
                    onCommit: onCommit,
                    enabled: enabled,
                    changing: changing,
                    unit: unit.isEmpty ? nil : unit,
                    keyboardType: .decimal,
                    choices: view.choices(definition, state)
                )
            case .number:
                // A value that may be a percentage needs the % sign.
                let keyboardType: KeyboardType = switch definition.type {
                case .floatOrPercent, .floatsOrPercents: .ascii
                case .int, .ints: .number
                default: .decimal
                }
                CommitTextField(
                    value: state.value,
                    onCommit: onCommit,
                    enabled: enabled,
                    changing: changing,
                    unit: unit.isEmpty ? nil : unit,
                    keyboardType: keyboardType
                )
            case .text:
                if SettingsView.isMultiline(definition, option) {
                    let height = option.height > 0 ? option.height : definition.height
                    MultilineTextField(
                        value: state.value,
                        onCommit: onCommit,
                        enabled: enabled,
                        changing: changing,
                        code: SettingsView.isCode(definition, option),
                        lines: height > 0 ? height : nil
                    )
                } else {
                    CommitTextField(value: state.value, onCommit: onCommit, enabled: enabled, changing: changing, unit: nil, keyboardType: .text)
                }
            // PointCtrl edits one point, as of each extruder ("extruder_offset#0");
            // a list of them is edited as the text the desktop app shows for it
            // ("0x0, 350x0, ...").
            case .point:
                if definition.type == .point || state.id.utf16.contains(UInt16(UInt8(ascii: "#"))) {
                    PointField(value: state.value, enabled: enabled, changing: changing, onCommit: onCommit)
                } else {
                    CommitTextField(value: state.value, onCommit: onCommit, enabled: enabled, changing: changing, unit: nil, keyboardType: .ascii)
                }
            case .color:
                ColorField(value: state.value, enabled: enabled, onCommit: onCommit)
            case .legend:
                Text(state.value)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body13)
            case .unsupported:
                Text(state.value)
                    .foregroundStyle(theme.colors.textDisabled)
                    .font(theme.typography.body13)
            }
        }
    }
}

/// A combo box of fixed entries (Choice).
///
/// Its list is iOS's menu of the entries, which marks the selected one with
/// its check mark where the Android list fills it with the selection colour.
private struct ChoiceField: View {
    let choices: [SettingChoice]
    let value: String
    let enabled: Bool
    let onCommit: (String) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let selected = choices.first { $0.value == value }
        Menu {
            OrcaMenuContent(ChoiceMenu(choices: choices, value: value, onCommit: onCommit, catalog: catalog).elements)
        } label: {
            HStack(alignment: .center, spacing: 0) {
                Text(selected.map { catalog.translate($0.label) } ?? value)
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .font(theme.typography.body13)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaIconView(.dropDown, tint: colors.textSide, size: theme.dimensions.iconSmall)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.parameterControlHeight)
            .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
    }
}

/// The entries of a combo box's list, the selected one checked.
private struct ChoiceMenu: OrcaMenuComponent {
    let choices: [SettingChoice]
    let value: String
    let onCommit: (String) -> Void
    let catalog: OrcaCatalog

    @OrcaMenuBuilder
    var elements: [OrcaMenuElement] {
        for choice in choices {
            OrcaMenuCheckItem(
                catalog.translate(choice.label),
                checked: choice.value == value,
                onClick: {
                    if choice.value != value { onCommit(choice.value) }
                }
            )
        }
    }
}

/// Compose's KeyboardType of a field.
private enum KeyboardType {
    case text
    case ascii
    case number
    case decimal
}

extension View {
    /// KeyboardOptions(keyboardType): iOS's keyboard for it. iOS's number and
    /// decimal pads have no return key, which the fields' Done (ImeAction.Done)
    /// needs, so a number takes the keyboard of numbers and punctuation. Text
    /// is not capitalized, as Compose's KeyboardCapitalization.None; only text
    /// is corrected.
    fileprivate func keyboard(_ type: KeyboardType) -> some View {
        #if os(iOS)
        let keyboard: UIKeyboardType = switch type {
        case .text: .default
        case .ascii: .asciiCapable
        case .number, .decimal: .numbersAndPunctuation
        }
        return keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(type != .text)
        #else
        return self
        #endif
    }
}

/// What a field's text follows: the setting's value while the field is not
/// edited and no change is on its way, and a value the setting takes from
/// elsewhere while it is.
private struct FieldSync: Equatable {
    let value: String
    let changing: Bool
    let focused: Bool
}

/// A text field that gives its text to the engine when editing ends: the IME
/// action, or the focus moving away. Until then it keeps what the user typed,
/// but for a value the setting takes from elsewhere meanwhile; otherwise it
/// shows the setting's value. With `choices`, the arrow at the end
/// of the field opens the values of an open combo box.
private struct CommitTextField: View {
    let value: String
    let onCommit: (String) -> Void
    let enabled: Bool
    let changing: Bool
    let unit: String?
    let keyboardType: KeyboardType
    let choices: [SettingChoice]
    @State private var text: String
    /// The setting's value the field last took.
    @State private var shown: String
    @FocusState private var focused: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        value: String,
        onCommit: @escaping (String) -> Void,
        enabled: Bool,
        changing: Bool,
        unit: String?,
        keyboardType: KeyboardType,
        choices: [SettingChoice] = []
    ) {
        self.value = value
        self.onCommit = onCommit
        self.enabled = enabled
        self.changing = changing
        self.unit = unit
        self.keyboardType = keyboardType
        self.choices = choices
        _text = State(initialValue: value)
        _shown = State(initialValue: value)
    }

    var body: some View {
        let colors = theme.colors
        Group {
            if choices.isEmpty {
                OrcaTextField(text, onValueChange: { text = $0 }, unit: unit, enabled: enabled)
            } else {
                OrcaTextField(text, onValueChange: { text = $0 }, unit: unit, enabled: enabled) {
                    Menu {
                        // A value picked from the list is the field's text too, so the focus
                        // leaving the field does not send back what it showed before.
                        OrcaMenuContent(
                            ChoiceMenu(choices: choices, value: value, onCommit: { picked in
                                text = picked
                                onCommit(picked)
                            }, catalog: catalog).elements
                        )
                    } label: {
                        OrcaIconView(.dropDown, tint: enabled ? colors.textSide : colors.textDisabledOnBox, size: theme.dimensions.iconSmall)
                            .padding(.horizontal, 4)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.button)
                    .buttonStyle(.orcaPlain)
                    .disabled(!enabled)
                    .accessibilityLabel(CoreUIStrings.settingValues)
                }
            }
        }
        .keyboard(keyboardType)
        .submitLabel(.done)
        .onSubmit { focused = false }
        .focused($focused)
        // A keyboard's Esc drops the edit, as a wxTextCtrl's does: the field shows the
        // setting's value again and lets the focus go with nothing to commit. Enter is the
        // IME action, and Tab moves on to the next field, both committing as the focus leaves.
        .onKeyPress(.escape) {
            if !focused { return .ignored }
            text = value
            focused = false
            return .handled
        }
        // iOS: SwiftUI may tell in one update that the focus left and that the setting took
        // another value; the value still replaces the edit then, so nothing is committed.
        .onChange(of: focused) { wasFocused, isFocused in
            if wasFocused && !isFocused && value == shown && text != value { onCommit(text) }
        }
        .onChange(of: FieldSync(value: value, changing: changing, focused: focused), initial: true) {
            // Field::set_value(): a value the setting takes from elsewhere while the field has the focus
            // (its undo button, the preset's reset) replaces the edit, so the focus leaving the field
            // does not send the old text back.
            if focused && value != shown { text = value }
            if !focused && !changing { text = value }
            shown = value
        }
    }
}

/// A text field of several lines, for G-code and notes; the text goes to the engine when the focus leaves.
private struct MultilineTextField: View {
    let value: String
    let onCommit: (String) -> Void
    let enabled: Bool
    let changing: Bool
    let code: Bool
    let lines: Int?
    @State private var text: String
    /// The setting's value the field last took.
    @State private var shown: String
    @FocusState private var focused: Bool
    // Body13's size, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 13
    @Environment(\.orcaTheme) private var theme

    init(value: String, onCommit: @escaping (String) -> Void, enabled: Bool, changing: Bool, code: Bool, lines: Int?) {
        self.value = value
        self.onCommit = onCommit
        self.enabled = enabled
        self.changing = changing
        self.code = code
        self.lines = lines
        _text = State(initialValue: value)
        _shown = State(initialValue: value)
    }

    var body: some View {
        let colors = theme.colors
        // body13 in FontFamily.Monospace for code, else in FontFamily.Default:
        // the system's fonts, not the theme's.
        TextField(text: $text, axis: .vertical) { EmptyView() }
            .lineLimit(min(max((lines ?? 5) / 3, 2), 8)...)
            .font(.system(size: fontSize, design: code ? .monospaced : .default))
            .foregroundStyle(enabled ? colors.text : colors.textDisabled)
            .tint(colors.accent)
            .keyboard(.text)
            .disabled(!enabled)
            .focused($focused)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(focused ? colors.accent : colors.border, lineWidth: 1))
            // iOS: the focus that leaves as another value arrives commits nothing, as CommitTextField's.
            .onChange(of: focused) { wasFocused, isFocused in
                if wasFocused && !isFocused && value == shown && text != value { onCommit(text) }
            }
            .onChange(of: FieldSync(value: value, changing: changing, focused: focused), initial: true) {
                // Field::set_value() of a value from elsewhere while the field has the focus, as CommitTextField takes it.
                if focused && value != shown { text = value }
                if !focused && !changing { text = value }
                shown = value
            }
    }
}

/// PointCtrl: the x and y of a point, which the engine reads as "XxY".
private struct PointField: View {
    let value: String
    let enabled: Bool
    let changing: Bool
    let onCommit: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        // value.split('x', limit = 2)
        let at = value.indexOf("x")
        let x = (at < 0 ? value : value.substring(0, at)).trim()
        let y = (at < 0 ? "" : value.substring(at + 1)).trim()
        HStack(alignment: .center, spacing: 4) {
            Text(CoreUIStrings.settingPointX)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
            CommitTextField(
                value: x,
                onCommit: { onCommit("\($0)x\(y)") },
                enabled: enabled,
                changing: changing,
                unit: nil,
                keyboardType: .decimal
            )
            .frame(maxWidth: .infinity)
            Text(CoreUIStrings.settingPointY)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
            CommitTextField(
                value: y,
                onCommit: { onCommit("\(x)x\($0)") },
                enabled: enabled,
                changing: changing,
                unit: nil,
                keyboardType: .decimal
            )
            .frame(maxWidth: .infinity)
        }
    }
}

/// ColourPicker: the colour of the setting, which the engine reads as "#RRGGBB".
private struct ColorField: View {
    let value: String
    let enabled: Bool
    let onCommit: (String) -> Void
    @State private var picking = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        // ColourPicker::on_button_click(): the picker opens at the colour, opaque, black for none,
        // and with neither alpha nor a gradient; get_value() is encode_color()'s "#RRGGBB", empty
        // for none, and a colour that changes it is committed (apply_user_color()).
        let current = ColorPickerModel.parseHex(value)
        let previous = current.map { ColorPickerModel.toHex($0).take(7) } ?? ""
        Button { picking = true } label: {
            theme.shapes.control
                .fill(parseColor(value) ?? colors.window)
                .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
                .frame(maxWidth: .infinity, minHeight: theme.dimensions.parameterControlHeight)
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityHint(CoreUIStrings.settingColor)
        .colorPickerDialog(
            initial: picking ? ColorSelection.solid(ColorPickerModel.toHex(opaque(current ?? ColorBytes(red: 0, green: 0, blue: 0)))) : nil,
            onConfirm: { selection in
                picking = false
                let picked = selection.colors[0].take(7)
                if picked != previous { onCommit(picked) }
            },
            onDismiss: { picking = false }
        )
    }
}

/// The colour with its alpha full: ColorBytes.copy(alpha = 255).
private func opaque(_ color: ColorBytes) -> ColorBytes {
    var color = color
    color.alpha = 255
    return color
}

/// A line the tab shows a widget in (Tab::create_line_with_widget): its label
/// and the "Set ..." button of its dialog, as the printable area
/// (TabPrinter::create_bed_shape_widget) and the ramming parameters have.
private struct WidgetLine: View {
    let label: String
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(catalog.translate(label))
                .foregroundStyle(theme.colors.labelDefault)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaButton(catalog.translate("Set") + " ...", onClick: onClick, enabled: enabled)
        }
        .padding(.leading, 24)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}

/// The presets the edited preset is compatible with; every preset when the list is empty.
private struct CompatiblePresetsField: View {
    let state: SettingState
    let enabled: Bool
    let onChoose: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onChoose) {
            HStack(alignment: .center, spacing: 0) {
                Text(state.listValues.isEmpty ? CoreUIStrings.settingCompatibleAll : CoreUIStrings.settingCompatibleCount(state.listValues.count))
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .font(theme.typography.body13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaIconView(.dropDown, tint: colors.textSide, size: theme.dimensions.iconSmall)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.parameterControlHeight)
            .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityHint(CoreUIStrings.settingCompatibleChoose)
    }
}

/// "#RRGGBB" as OrcaSlicer writes a colour; nil when the value is not one.
func parseColor(_ value: String) -> Color? {
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    if hex.utf16.count < 6 { return nil }
    guard let rgb = Int64(hex.take(6), radix: 16) else { return nil }
    return Color(
        .sRGB,
        red: Double((rgb >> 16) & 0xFF) / 255,
        green: Double((rgb >> 8) & 0xFF) / 255,
        blue: Double(rgb & 0xFF) / 255,
        opacity: 1
    )
}
