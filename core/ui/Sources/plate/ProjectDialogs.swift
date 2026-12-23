// Port of :core:ui plate/ProjectDialogs.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// Plater::close_with_confirm()'s message box before a new project or another
/// one: Yes saves the project first, No goes on without it, Cancel stays; with
/// "Remember my choice." (show_dsa_button) Yes or No is kept for the next time.
///
/// A sheet, shown while `isPresented`, as an alert has no room for the check
/// box: Cancel and Yes in its bar, No under the check box; as the Android
/// dialog takes no tap outside it, a swipe does not close it.
public struct ProjectSaveChangesDialog: ViewModifier {
    let isPresented: Bool
    let onAnswer: (_ save: Bool?, _ remember: Bool) -> Void

    public init(isPresented: Bool, onAnswer: @escaping (_ save: Bool?, _ remember: Bool) -> Void) {
        self.isPresented = isPresented
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: { onAnswer(nil, false) }) {
            ProjectSaveChangesContent(onAnswer: onAnswer)
        }
    }
}

extension View {
    /// ProjectSaveChangesDialog while `isPresented`.
    public func projectSaveChangesDialog(isPresented: Bool, onAnswer: @escaping (_ save: Bool?, _ remember: Bool) -> Void) -> some View {
        modifier(ProjectSaveChangesDialog(isPresented: isPresented, onAnswer: onAnswer))
    }
}

private struct ProjectSaveChangesContent: View {
    let onAnswer: (_ save: Bool?, _ remember: Bool) -> Void
    @State private var remember = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        DialogSheet(
            catalog.translate("Save"),
            dismiss: DialogButton(catalog.translate("Cancel")) { onAnswer(nil, false) },
            confirm: DialogButton(catalog.translate("Yes")) { onAnswer(true, remember) }
        ) {
            Text(catalog.translate("The current project has unsaved changes. Would you like to save before continuing?"))
                .font(theme.typography.body14)
            RememberChoice(checked: remember) { remember = $0 }
            OrcaButton(catalog.translate("No"), onClick: { onAnswer(false, remember) }, style: .regular)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 8)
        }
        .interactiveDismissDisabled()
    }
}

/// EVT_RESTORE_PROJECT's message box (wxYES_NO | wxYES_DEFAULT): Yes restores
/// the backup an earlier run left; No, or closing the box, deletes it.
///
/// iOS's alert, shown while `isPresented`: Yes, and No as its cancel button.
public struct ProjectRestoreDialog: ViewModifier {
    let isPresented: Bool
    let onAnswer: (_ restore: Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(isPresented: Bool, onAnswer: @escaping (_ restore: Bool) -> Void) {
        self.isPresented = isPresented
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate("Restore"), isPresented: isPresented) {
            Button(catalog.translate("Yes")) { onAnswer(true) }
            Button(catalog.translate("No"), role: .cancel) { onAnswer(false) }
        } message: {
            Text(catalog.translate("Previously unsaved items have been detected. Do you want to restore them?"))
        }
    }
}

extension View {
    /// ProjectRestoreDialog while `isPresented`.
    public func projectRestoreDialog(isPresented: Bool, onAnswer: @escaping (_ restore: Bool) -> Void) -> some View {
        modifier(ProjectRestoreDialog(isPresented: isPresented, onAnswer: onAnswer))
    }
}

/// UnsavedChangesDialog for a project (no dependent presets), titled "caption:
/// unsaved changes": the changes of every preset with unsaved changes, each
/// with a box (m_option_checks) under the boxes of its type, page and group.
/// Transfer keeps the ticked changes for what comes next, Save saves the
/// presets but for the unticked changes (SavePresetDialog asks the names of the
/// presets that cannot be overwritten, one after another on a phone), Discard
/// lets them go. A project asks it with REMEMBER_CHOISE: "Remember my choice."
/// keeps the action; the Setup Wizard and the configuration updates ask it
/// without.
///
/// A sheet, shown while `prompt` is set, that a swipe does not close, as the
/// Android dialog takes no tap outside it: Cancel at the start of its bar,
/// Discard at its end, Transfer and Save under the changes. SavePresetDialog
/// is a sheet over it.
public struct ProjectPresetChangesDialog: ViewModifier {
    let prompt: ProjectPrompt.PresetChanges?
    let checkName: @MainActor (PresetKind, String) async -> PresetNameOutcome
    let onAnswer: (_ answer: PresetChangesAnswer?, _ remember: Bool) -> Void

    public init(
        prompt: ProjectPrompt.PresetChanges?,
        checkName: @escaping @MainActor (PresetKind, String) async -> PresetNameOutcome,
        onAnswer: @escaping (_ answer: PresetChangesAnswer?, _ remember: Bool) -> Void
    ) {
        self.prompt = prompt
        self.checkName = checkName
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: prompt, onDismissRequest: { onAnswer(nil, false) }) { prompt in
            ProjectPresetChangesContent(prompt: prompt, checkName: checkName, onAnswer: onAnswer)
        }
    }
}

extension View {
    /// ProjectPresetChangesDialog while `prompt` is set.
    public func projectPresetChangesDialog(
        prompt: ProjectPrompt.PresetChanges?,
        checkName: @escaping @MainActor (PresetKind, String) async -> PresetNameOutcome,
        onAnswer: @escaping (_ answer: PresetChangesAnswer?, _ remember: Bool) -> Void
    ) -> some View {
        modifier(ProjectPresetChangesDialog(prompt: prompt, checkName: checkName, onAnswer: onAnswer))
    }
}

private struct ProjectPresetChangesContent: View {
    let prompt: ProjectPrompt.PresetChanges
    let checkName: @MainActor (PresetKind, String) async -> PresetNameOutcome
    let onAnswer: (_ answer: PresetChangesAnswer?, _ remember: Bool) -> Void
    @State private var saving = false
    @State private var names = LinkedHashMap<PresetKind, String>()
    @State private var toProject = LinkedHashMap<PresetKind, Bool>()
    @State private var remember = false
    /// The boxes left unticked, as "kind:id"; every box starts ticked (check->SetValue(true)).
    @State private var unticked: [String] = []
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    /// get_unselected_options(type) of every type.
    private func untickedByKind() -> LinkedHashMap<PresetKind, [String]> {
        var byKind = LinkedHashMap<PresetKind, [String]>()
        for preset in prompt.presets {
            let ids = preset.changes.map(\.id).filter { unticked.contains(boxId(preset.kind, $0)) }
            if !ids.isEmpty { byKind[preset.kind] = ids }
        }
        return byKind
    }

    var body: some View {
        // SavePresetDialog for the presets that need a name, in their order.
        let naming = prompt.presets.filter { !$0.canOverwrite }
        let next = naming.first { names[$0.kind] == nil }
        let copy = catalog.translate("Copy", context: "PresetName")
        DialogSheet(
            catalog.format(prompt.caption) + ": " + catalog.translate("unsaved changes"),
            dismiss: DialogButton(catalog.translate("Cancel")) { onAnswer(nil, false) },
            confirm: DialogButton(catalog.translate("Discard")) { onAnswer(.discard, remember) }
        ) {
            Text(
                catalog.translate("You have previously modified your settings.") + catalog.translate(
                    prompt.transfer
                        ? "\nYou can discard the preset values you have modified, or choose to transfer the modified values to the new project"
                        : "\nYou can save or discard the preset values you have modified."
                )
            )
            .font(theme.typography.body14)
            .padding(.bottom, 8)
            ScrollingColumn(maxHeight: 320) {
                presetChangeItems(
                    prompt.presets.map { ($0.kind, $0.changes) },
                    unticked: unticked,
                    onUntick: { unticked = $0 },
                    box: { kind, change in boxId(kind, change.id) }
                )
            }
            if prompt.remember {
                RememberChoice(checked: remember) { remember = $0 }
            }
            VStack(alignment: .trailing, spacing: 8) {
                if prompt.transfer {
                    OrcaButton(catalog.translate("Transfer"), onClick: { onAnswer(.transfer(PresetChangesAnswer.Transfer(unticked: untickedByKind())), remember) }, style: .regular)
                }
                if prompt.save {
                    OrcaButton(
                        catalog.translate("Save"),
                        onClick: {
                            if naming.isEmpty {
                                onAnswer(.save(PresetChangesAnswer.Save(names: [:], unticked: untickedByKind())), remember)
                            } else {
                                saving = true
                            }
                        },
                        style: .regular
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 8)
        }
        .interactiveDismissDisabled()
        .onChange(of: prompt.presets) { unticked = [] }
        .savePresetDialog(
            isPresented: saving && next != nil,
            kind: next?.kind ?? .print,
            suggestedName: next.map { $0.saveNameCopySuffix ? "\($0.saveName) - \(copy)" : $0.saveName } ?? "",
            checkName: { name in await checkName(next?.kind ?? .print, name) },
            onSave: { save in
                guard let next else { return }
                var chosen = names
                chosen[next.kind] = save.name
                var inProject = toProject
                inProject[next.kind] = save.toProject
                names = chosen
                toProject = inProject
                if naming.allSatisfy({ chosen[$0.kind] != nil }) {
                    saving = false
                    let saves = chosen.elements.map { ($0.key, PresetSave(name: $0.value, toProject: inProject[$0.key] == true)) }
                    onAnswer(.save(PresetChangesAnswer.Save(names: LinkedHashMap(saves), unticked: untickedByKind())), remember)
                }
            },
            onDismiss: {
                // SavePresetDialog's Cancel: nothing is saved, the dialog stays.
                saving = false
                names = [:]
                toProject = [:]
            }
        )
    }
}

/// "Remember my choice." under a question (MessageDialog's DSA check box).
private struct RememberChoice: View {
    let checked: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(catalog.translate("Remember my choice."))
                    .foregroundStyle(theme.colors.textSide)
                    .font(theme.typography.body13)
                    .padding(.leading, 8)
            }
        }
        .toggleStyle(RowToggleStyle())
        .padding(.top, 8)
    }
}

/// The box of the change `id` of the preset of `kind`: options_by_selection() tells the presets' changes apart by their type.
private func boxId(_ kind: PresetKind, _ id: String) -> String {
    "\(kind):\(id)"
}
