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
            Text(catalog.translate("The current project has unsaved changes, save it before continue?"))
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
            Text(catalog.translate("Previous unsaved project detected, do you want to restore it?"))
        }
    }
}

extension View {
    /// ProjectRestoreDialog while `isPresented`.
    public func projectRestoreDialog(isPresented: Bool, onAnswer: @escaping (_ restore: Bool) -> Void) -> some View {
        modifier(ProjectRestoreDialog(isPresented: isPresented, onAnswer: onAnswer))
    }
}

// Left for the stage of settings/: ProjectPresetChangesDialog, UnsavedChangesDialog
// for a project, with its kindLabel(). It lists the changes with settings'
// PresetChangeRow (UnsavedChangesDialog.kt), which opens FullCompareDialog, and
// asks the names with settings' SavePresetDialog (SettingsDialogs.kt), none of
// which are SwiftUI views yet.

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
