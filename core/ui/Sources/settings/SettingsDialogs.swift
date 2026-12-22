// Port of :core:ui settings/SettingsDialogs.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// A message box OrcaSlicer showed while it applied a change: OK dismisses it.
///
/// A message box with MsgDialog::show_dsa_button()'s check box under it when it
/// has one (SettingsDialog.checkbox): however it is dismissed, the box's
/// state comes along.
///
/// iOS's alert, shown while `dialog` is set, with OK. A box with a check box
/// is a sheet, as an alert has no room for one: OK in its bar, the check box
/// under the message; a swipe down dismisses it too, with the box's state.
public struct SettingsNoticeDialog: ViewModifier {
    let dialog: SettingsDialog?
    let onDismissChecked: (_ checked: Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(dialog: SettingsDialog?, onDismiss: @escaping () -> Void) {
        self.init(dialog: dialog, onDismissChecked: { _ in onDismiss() })
    }

    public init(dialog: SettingsDialog?, onDismissChecked: @escaping (_ checked: Bool) -> Void) {
        self.dialog = dialog
        self.onDismissChecked = onDismissChecked
    }

    public func body(content: Content) -> some View {
        content.modifier(
            SettingsAlert(
                dialog: dialog,
                onDismissRequest: onDismissChecked,
                confirm: AlertButton(catalog.translate("OK"), action: onDismissChecked)
            )
        )
    }
}

extension View {
    /// SettingsNoticeDialog while `dialog` is set.
    public func settingsNoticeDialog(dialog: SettingsDialog?, onDismiss: @escaping () -> Void) -> some View {
        modifier(SettingsNoticeDialog(dialog: dialog, onDismiss: onDismiss))
    }

    /// SettingsNoticeDialog with its check box's state while `dialog` is set.
    public func settingsNoticeDialog(dialog: SettingsDialog?, onDismissChecked: @escaping (_ checked: Bool) -> Void) -> some View {
        modifier(SettingsNoticeDialog(dialog: dialog, onDismissChecked: onDismissChecked))
    }
}

/// Tab::validate_filament_temperature_pairs()'s "Temperature Safety Check":
/// Continue or Back (`onAnswer`'s proceed), with "Don't warn again for this
/// preset" (`onAnswer`'s dontWarn).
///
/// SettingsQuestionDialog's sheet, shown while `warning` is set, as the
/// question has a check box.
public struct TemperatureSafetyDialog: ViewModifier {
    let warning: FilamentTemperatureWarning?
    let onAnswer: (_ proceed: Bool, _ dontWarn: Bool) -> Void

    public init(warning: FilamentTemperatureWarning?, onAnswer: @escaping (_ proceed: Bool, _ dontWarn: Bool) -> Void) {
        self.warning = warning
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        let dialog = warning.map { warning in
            SettingsDialog(
                id: "filament_temperature_pairs",
                icon: .warning,
                title: [OrcaText(msgid: "Temperature Safety Check")],
                // The engine wrote the message in the app's language.
                text: [OrcaText(msgid: warning.text)],
                question: true,
                yes: OrcaText(msgid: "Continue"),
                no: OrcaText(msgid: "Back"),
                checkbox: OrcaText(msgid: "Don't warn again for this preset")
            )
        }
        content.settingsQuestionDialog(dialog: dialog, onAnswerChecked: onAnswer)
    }
}

extension View {
    /// TemperatureSafetyDialog while `warning` is set.
    public func temperatureSafetyDialog(
        warning: FilamentTemperatureWarning?,
        onAnswer: @escaping (_ proceed: Bool, _ dontWarn: Bool) -> Void
    ) -> some View {
        modifier(TemperatureSafetyDialog(warning: warning, onAnswer: onAnswer))
    }
}

/// A question OrcaSlicer asks before it applies a change. It must be answered,
/// as the desktop app's modal box must: the change waits for the answer.
///
/// A question with RichMessageDialog's check box under it when it has one
/// (SettingsDialog.checkbox): the answer comes with the box's state. A
/// question with a third button (SettingsDialog.cancel), which answers
/// nothing (`onCancel`), stacks its buttons in the desktop's order, Yes, No,
/// then that one, as the long labels of such a question do not fit in a row.
///
/// iOS's alert, shown while `dialog` is set: Yes, and No as its cancel button;
/// with a third button, Yes and No, and the third as the cancel button, which
/// iOS puts last. A question with a check box is a sheet that a swipe does not
/// close, No (or the third button) at the start of its bar and Yes at its end,
/// the check box under the message and, with a third button, No under it.
public struct SettingsQuestionDialog: ViewModifier {
    let dialog: SettingsDialog?
    let onAnswerChecked: (_ yes: Bool, _ checked: Bool) -> Void
    let onCancel: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(dialog: SettingsDialog?, onAnswer: @escaping (Bool) -> Void) {
        self.init(dialog: dialog, onAnswerChecked: { yes, _ in onAnswer(yes) })
    }

    public init(dialog: SettingsDialog?, onAnswerChecked: @escaping (_ yes: Bool, _ checked: Bool) -> Void, onCancel: @escaping () -> Void = {}) {
        self.dialog = dialog
        self.onAnswerChecked = onAnswerChecked
        self.onCancel = onCancel
    }

    public func body(content: Content) -> some View {
        let yes = AlertButton(dialog?.yes.map { catalog.format($0) } ?? catalog.translate("Yes")) { checked in onAnswerChecked(true, checked) }
        let no = AlertButton(dialog?.no.map { catalog.format($0) } ?? catalog.translate("No")) { checked in onAnswerChecked(false, checked) }
        let cancel = dialog?.cancel.map { cancel in AlertButton(catalog.format(cancel)) { _ in onCancel() } }
        content.modifier(
            SettingsAlert(
                dialog: dialog,
                onDismissRequest: nil,
                confirm: yes,
                // With a third button the column holds Yes, No, then that one.
                below: cancel == nil ? nil : no,
                dismiss: cancel ?? no
            )
        )
    }
}

extension View {
    /// SettingsQuestionDialog while `dialog` is set.
    public func settingsQuestionDialog(dialog: SettingsDialog?, onAnswer: @escaping (Bool) -> Void) -> some View {
        modifier(SettingsQuestionDialog(dialog: dialog, onAnswer: onAnswer))
    }

    /// SettingsQuestionDialog with its check box's state while `dialog` is set.
    public func settingsQuestionDialog(
        dialog: SettingsDialog?,
        onAnswerChecked: @escaping (_ yes: Bool, _ checked: Bool) -> Void,
        onCancel: @escaping () -> Void = {}
    ) -> some View {
        modifier(SettingsQuestionDialog(dialog: dialog, onAnswerChecked: onAnswerChecked, onCancel: onCancel))
    }
}

/// The check box under a message box, with its label.
private struct DialogCheckBox: View {
    let label: OrcaText
    let checked: Bool
    let onChecked: (Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChecked($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(catalog.format(label))
                    .font(theme.typography.body14)
                    .padding(.leading, 8)
            }
        }
        .toggleStyle(RowToggleStyle())
        .padding(.top, 12)
    }
}

/// A button of a message box: its text, and what it does with the state of
/// the box's check box.
private struct AlertButton {
    let text: String
    let action: (_ checked: Bool) -> Void

    init(_ text: String, action: @escaping (_ checked: Bool) -> Void) {
        self.text = text
        self.action = action
    }
}

/// The message box of `dialog`: its title when it has one, its text, and
/// under it what `dialog.checkbox` adds. Compose's AlertDialog of the
/// confirm button, the dismiss button and what stands under the message,
/// which `onDismissRequest` (nil for a box that must be answered) dismisses
/// with the check box's state.
///
/// iOS's alert, which holds a title, a text and buttons; a box with a check
/// box is a sheet with `dismiss` at the start of its bar, `confirm` at its end
/// and `below` under the check box.
private struct SettingsAlert: ViewModifier {
    let dialog: SettingsDialog?
    let onDismissRequest: ((_ checked: Bool) -> Void)?
    let confirm: AlertButton
    /// The button between confirm and dismiss in the column of a question with a third button.
    var below: AlertButton?
    var dismiss: AlertButton?
    /// rememberSaveable(dialog) { mutableStateOf(dialog.checked) }: the box's
    /// state, for the dialog it was set for.
    @State private var toggled: Toggled?
    @Environment(\.orcaCatalog) private var catalog

    private struct Toggled {
        let dialog: SettingsDialog
        let checked: Bool
    }

    private var checked: Bool {
        if let toggled, toggled.dialog == dialog { toggled.checked } else { dialog?.checked ?? false }
    }

    func body(content: Content) -> some View {
        let alerted = dialog?.checkbox == nil ? dialog : nil
        let sheeted = dialog?.checkbox != nil ? dialog : nil
        content
            .dialogAlert(alerted.map { catalog.format($0.title) } ?? "", value: alerted) { _ in
                Button(confirm.text) { confirm.action(checked) }
                if let below {
                    Button(below.text) { below.action(checked) }
                }
                if let dismiss {
                    Button(dismiss.text, role: .cancel) { dismiss.action(checked) }
                }
            } message: { dialog in
                Text(catalog.format(dialog.text).trim())
            }
            .dialogSheet(value: sheeted, onDismissRequest: { onDismissRequest?(checked) }) { dialog in
                SettingsAlertSheet(
                    dialog: dialog,
                    confirm: confirm,
                    below: below,
                    dismiss: dismiss,
                    checked: checked,
                    onChecked: { toggled = Toggled(dialog: dialog, checked: $0) }
                )
                .interactiveDismissDisabled(onDismissRequest == nil)
            }
    }
}

private struct SettingsAlertSheet: View {
    let dialog: SettingsDialog
    let confirm: AlertButton
    let below: AlertButton?
    let dismiss: AlertButton?
    let checked: Bool
    let onChecked: (Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        DialogSheet(
            catalog.format(dialog.title),
            dismiss: dismiss.map { button in DialogButton(button.text) { button.action(checked) } },
            confirm: DialogButton(confirm.text) { confirm.action(checked) }
        ) {
            Text(catalog.format(dialog.text).trim())
                .font(theme.typography.body14)
            if let label = dialog.checkbox {
                DialogCheckBox(label: label, checked: checked, onChecked: onChecked)
            }
            if let below {
                OrcaButton(below.text, onClick: { below.action(checked) }, style: .regular)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 8)
            }
        }
    }
}

/// The tooltip of a setting's field (get_formatted_tooltip_text), shown when its
/// label is tapped; nil while it loads. A line with a page of OrcaSlicer's wiki
/// (`wikiUrl`, OptionsGroup::get_url()) begins it with the link, which opens the
/// page, as the desktop label does when it is clicked (OG_CustomCtrl::OnMotion).
///
/// A sheet, shown while `label` is set, as an alert can show neither the link
/// nor the spinner while the tooltip loads: the label in its bar with OK at
/// the end; a swipe down dismisses it too.
public struct SettingTooltipDialog: ViewModifier {
    let label: String?
    let tooltip: [OrcaText]?
    let onDismiss: () -> Void
    let wikiUrl: String?
    let note: String?

    public init(label: String?, tooltip: [OrcaText]?, onDismiss: @escaping () -> Void, wikiUrl: String? = nil, note: String? = nil) {
        self.label = label
        self.tooltip = tooltip
        self.onDismiss = onDismiss
        self.wikiUrl = wikiUrl
        self.note = note
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: label, onDismissRequest: onDismiss) { label in
            SettingTooltipContent(label: label, tooltip: tooltip, onDismiss: onDismiss, wikiUrl: wikiUrl, note: note)
        }
    }
}

extension View {
    /// SettingTooltipDialog while `label` is set.
    public func settingTooltipDialog(
        label: String?,
        tooltip: [OrcaText]?,
        onDismiss: @escaping () -> Void,
        wikiUrl: String? = nil,
        note: String? = nil
    ) -> some View {
        modifier(SettingTooltipDialog(label: label, tooltip: tooltip, onDismiss: onDismiss, wikiUrl: wikiUrl, note: note))
    }
}

private struct SettingTooltipContent: View {
    let label: String
    let tooltip: [OrcaText]?
    let onDismiss: () -> Void
    let wikiUrl: String?
    let note: String?
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        DialogSheet(label, dismiss: nil, confirm: DialogButton(catalog.translate("OK"), action: onDismiss)) {
            if let url = wikiUrl {
                Button {
                    if let page = URL(string: url) { openURL(page) }
                } label: {
                    Text(url)
                        .foregroundStyle(colors.accent)
                        .font(theme.typography.body14)
                        .underline()
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.orcaPlain)
                .padding(.bottom, 12)
            }
            if let tooltip {
                Text(catalog.format(tooltip))
                    .font(theme.typography.body14)
            } else {
                ProgressView()
                    .tint(colors.accent)
            }
            // Why the field is disabled, after its tooltip as the desktop app adds it.
            if let note {
                Text(note)
                    .font(theme.typography.body14)
                    .padding(.top, 12)
            }
        }
    }
}

/// SavePresetDialog: the name, checked as it is typed, with why it cannot be
/// used or what saving it overwrites. OK saves a name that is not invalid.
///
/// A sheet, shown while `isPresented`, with Cancel and OK in its bar; a swipe
/// down is Cancel. Its state stays while it is shown, whatever `kind` and
/// `suggestedName` become meanwhile, as the composable's remembered state does.
public struct SavePresetDialog: ViewModifier {
    let isPresented: Bool
    let kind: PresetKind
    let suggestedName: String
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onSave: (PresetSave) -> Void
    let onDismiss: () -> Void
    let developer: Bool

    public init(
        isPresented: Bool,
        kind: PresetKind,
        suggestedName: String,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onSave: @escaping (PresetSave) -> Void,
        onDismiss: @escaping () -> Void,
        /// The tab's mode is the developer mode (comDevelop): "Detach from parent" is offered.
        developer: Bool = false
    ) {
        self.isPresented = isPresented
        self.kind = kind
        self.suggestedName = suggestedName
        self.checkName = checkName
        self.onSave = onSave
        self.onDismiss = onDismiss
        self.developer = developer
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: onDismiss) {
            SavePresetContent(
                kind: kind,
                suggestedName: suggestedName,
                checkName: checkName,
                onSave: onSave,
                onDismiss: onDismiss,
                developer: developer
            )
        }
    }
}

extension View {
    /// SavePresetDialog while `isPresented`.
    public func savePresetDialog(
        isPresented: Bool,
        kind: PresetKind,
        suggestedName: String,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onSave: @escaping (PresetSave) -> Void,
        onDismiss: @escaping () -> Void,
        developer: Bool = false
    ) -> some View {
        modifier(
            SavePresetDialog(
                isPresented: isPresented,
                kind: kind,
                suggestedName: suggestedName,
                checkName: checkName,
                onSave: onSave,
                onDismiss: onDismiss,
                developer: developer
            )
        )
    }
}

private struct SavePresetContent: View {
    let kind: PresetKind
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onSave: (PresetSave) -> Void
    let onDismiss: () -> Void
    let developer: Bool
    @State private var name: String
    @State private var validation: PresetNameValidation?
    @State private var checkedName: String?
    // m_save_to_project, which opens on where the edited preset is, and m_detach.
    @State private var toProject: Bool?
    @State private var detach = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        kind: PresetKind,
        suggestedName: String,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onSave: @escaping (PresetSave) -> Void,
        onDismiss: @escaping () -> Void,
        developer: Bool
    ) {
        self.kind = kind
        self.checkName = checkName
        self.onSave = onSave
        self.onDismiss = onDismiss
        self.developer = developer
        _name = State(initialValue: suggestedName)
    }

    var body: some View {
        let colors = theme.colors
        let current = checkedName == name ? validation : nil
        let canSave = current != nil && current?.check != .invalid
        let save = { onSave(PresetSave(name: name, toProject: toProject == true, detach: detach)) }
        DialogSheet(
            catalog.translate("Save preset"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: canSave, action: save)
        ) {
            Text(catalog.format(OrcaText(msgid: "Save %s as", args: [kind.tabTitle], translateArgs: true)))
                .font(theme.typography.body14)
            OrcaTextField(name, onValueChange: { name = $0 })
                .submitLabel(.done)
                .onSubmit { if canSave { save() } }
                .padding(.top, 8)
            if let info = current?.info, !info.isEmpty {
                ScrollingColumn(maxHeight: 160) {
                    Text(catalog.format(info))
                        // SavePresetDialog's info label colour.
                        .foregroundStyle(colors.secondary)
                        .font(theme.typography.body13)
                }
                .padding(.top, 8)
            }
            // ORCA RadioGroup: where the preset is saved.
            let radioEnabled = current?.existing != true
            SaveRadio(text: catalog.translate("User Preset"), selected: toProject != true, enabled: radioEnabled) { toProject = false }
            SaveRadio(text: catalog.translate("Preset Inside Project"), selected: toProject == true, enabled: radioEnabled) { toProject = true }
            if developer {
                Toggle(isOn: $detach) {
                    HStack(alignment: .center, spacing: 0) {
                        OrcaCheckBox(checked: detach, onCheckedChange: nil)
                        Text(catalog.translate("Detach from parent"))
                            .font(theme.typography.body14)
                            .padding(.leading, 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                .toggleStyle(RowToggleStyle())
            }
        }
        .task(id: name) {
            let name = name
            // SavePresetDialog::Item::update() runs on every change of the text.
            do { try await Task.sleep(for: .milliseconds(checkDelayMillis)) } catch { return }
            let checked = switch await checkName(name) {
            case .success(let outcome): outcome.validation
            case .failure(let outcome): PresetNameValidation(check: .invalid, info: [OrcaText(msgid: outcome.message)])
            }
            if Task.isCancelled { return }
            if toProject == nil { toProject = checked.editedInProject }
            // A preset of that name decides where the preset goes, and keeps it so.
            if checked.existing { toProject = checked.existingInProject }
            validation = checked
            checkedName = name
        }
    }
}

/// A choice of SavePresetDialog's RadioGroup.
private struct SaveRadio: View {
    let text: String
    let selected: Bool
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                OrcaRadioButton(selected: selected, onClick: nil, enabled: enabled)
                Text(text)
                    .foregroundStyle(enabled ? theme.colors.text : theme.colors.textDisabled)
                    .font(theme.typography.body14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.clickable)
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .padding(.top, 4)
    }
}

/// The presets a preset is compatible with (Tab::create_compatible_widget):
/// every one of them, or the chosen ones. The choices come from the engine while
/// the dialog is open.
///
/// A sheet, shown while `title` is set, with Cancel and OK in its bar; a swipe
/// down is Cancel.
public struct CompatiblePresetsDialog: ViewModifier {
    let title: String?
    let selected: [String]
    let loadChoices: @MainActor () async -> PresetNamesOutcome
    let onApply: ([String]) -> Void
    let onDismiss: () -> Void

    public init(
        title: String?,
        selected: [String],
        loadChoices: @escaping @MainActor () async -> PresetNamesOutcome,
        onApply: @escaping ([String]) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.selected = selected
        self.loadChoices = loadChoices
        self.onApply = onApply
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: title, onDismissRequest: onDismiss) { title in
            CompatiblePresetsContent(title: title, selected: selected, loadChoices: loadChoices, onApply: onApply, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// CompatiblePresetsDialog while `title` is set.
    public func compatiblePresetsDialog(
        title: String?,
        selected: [String],
        loadChoices: @escaping @MainActor () async -> PresetNamesOutcome,
        onApply: @escaping ([String]) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(CompatiblePresetsDialog(title: title, selected: selected, loadChoices: loadChoices, onApply: onApply, onDismiss: onDismiss))
    }
}

private struct CompatiblePresetsContent: View {
    let title: String
    let loadChoices: @MainActor () async -> PresetNamesOutcome
    let onApply: ([String]) -> Void
    let onDismiss: () -> Void
    @State private var choices: [String]?
    @State private var problem: String?
    @State private var chosen: LinkedHashSet<String>
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        title: String,
        selected: [String],
        loadChoices: @escaping @MainActor () async -> PresetNamesOutcome,
        onApply: @escaping ([String]) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.loadChoices = loadChoices
        self.onApply = onApply
        self.onDismiss = onDismiss
        _chosen = State(initialValue: LinkedHashSet(selected))
    }

    var body: some View {
        let colors = theme.colors
        DialogSheet(
            catalog.translate(title),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK")) { onApply(Array(chosen)) }
        ) {
            // "All presets are compatible": no preset is chosen.
            PresetChoiceRow(
                label: catalog.translate("All"),
                checked: chosen.isEmpty,
                onCheckedChange: { if $0 { chosen = [] } }
            )
            if let problem {
                Text(problem)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
            } else if let choices {
                ScrollingColumn(maxHeight: 320) {
                    ForEach(choices.indices, id: \.self) { index in
                        let preset = choices[index]
                        PresetChoiceRow(
                            label: preset,
                            checked: chosen.contains(preset),
                            onCheckedChange: { chosen = $0 ? chosen.union([preset]) : chosen.subtracting([preset]) }
                        )
                    }
                }
            } else {
                ProgressView()
                    .tint(colors.accent)
                    .padding(8)
            }
        }
        .task {
            switch await loadChoices() {
            case .success(let outcome): choices = outcome.names
            case .failure(let outcome): problem = outcome.message
            }
        }
    }
}

private struct PresetChoiceRow: View {
    let label: String
    let checked: Bool
    let onCheckedChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onCheckedChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(label)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
                    .padding(.leading, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // orcaClickable: the row shows no ripple.
        .toggleStyle(RowToggleStyle(nil))
    }
}

/// The colour of a setting (ColourPicker): the filament colours OrcaSlicer
/// offers, and any other colour as "#RRGGBB".
///
/// A sheet, shown while `value` is set, with Cancel and OK in its bar; a swipe
/// down is Cancel.
public struct SettingColorDialog: ViewModifier {
    let value: String?
    let onPick: (String) -> Void
    let onDismiss: () -> Void

    public init(value: String?, onPick: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        self.value = value
        self.onPick = onPick
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: value, onDismissRequest: onDismiss) { value in
            SettingColorContent(value: value, onPick: onPick, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// SettingColorDialog while `value` is set.
    public func settingColorDialog(value: String?, onPick: @escaping (String) -> Void, onDismiss: @escaping () -> Void) -> some View {
        modifier(SettingColorDialog(value: value, onPick: onPick, onDismiss: onDismiss))
    }
}

private struct SettingColorContent: View {
    let onPick: (String) -> Void
    let onDismiss: () -> Void
    @State private var text: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(value: String, onPick: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        self.onPick = onPick
        self.onDismiss = onDismiss
        _text = State(initialValue: value)
    }

    var body: some View {
        let colors = theme.colors
        let picked = parseColor(text)
        DialogSheet(
            catalog.translate("Color"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: picked != nil) { onPick(text) }
        ) {
            // FILAMENT_COLORS.chunked(6)
            let rows = stride(from: 0, to: filamentColors.count, by: 6).map { Array(filamentColors[$0..<min($0 + 6, filamentColors.count)]) }
            ForEach(rows.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(rows[index], id: \.self) { color in
                        let chosen = parseColor(color) == picked
                        Button { text = color } label: {
                            theme.shapes.control
                                .fill(parseColor(color) ?? colors.window)
                                .overlay(
                                    theme.shapes.control.strokeBorder(chosen ? colors.accent : colors.border, lineWidth: chosen ? 2 : 1)
                                )
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.orcaPlain)
                        .accessibilityLabel(color)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
            }
            OrcaTextField(text, onValueChange: { text = $0 })
                .submitLabel(.done)
            if picked == nil {
                Text(verbatim: "#RRGGBB")
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(.top, 4)
            }
        }
    }
}

extension PresetKind {
    /// Tab::title(): the name the save dialog and the settings page show.
    public var tabTitle: String {
        switch self {
        case .print: "Process"
        case .filament: "Filament"
        case .printer: "Machine"
        // The titles of the object list, which names the settings of an object
        // and of the plate (ObjectDataViewModel).
        case .object: "Object"
        case .plate: "Plate"
        case .part: "Part"
        case .layer: "Layer"
        }
    }
}

/// The filament colours of OrcaSlicer's colour picker (PresetComboBox's custom colours).
private let filamentColors = [
    "#FFFFFF", "#D3D3D3", "#808080", "#404040", "#000000", "#8B4513",
    "#FF0000", "#FF6600", "#FFFF00", "#00FF00", "#008000", "#00FFFF",
    "#0000FF", "#000080", "#800080", "#FF00FF", "#FFC0CB", "#C0C0C0",
]

private let checkDelayMillis = 150
