// Port of :core:ui plate/ProfileUpdateDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// MsgUpdateConfig: the configuration packages the profile updater offers,
/// each vendor with its version, and their changelogs under them. OK installs
/// them (`onAnswer` true); Cancel, or Back, leaves them. The desktop app's
/// "Description:" row shows nothing for an update of the cache, whose
/// description it does not pass, and is left out.
///
/// A sheet, shown while `updates` is set, with Cancel and OK in its bar; as
/// the Android dialog takes no tap outside it, a swipe does not close it.
public struct ProfileUpdateDialog: ViewModifier {
    let updates: [ProfileUpdate]?
    let onAnswer: (_ install: Bool) -> Void

    public init(updates: [ProfileUpdate]?, onAnswer: @escaping (_ install: Bool) -> Void) {
        self.updates = updates
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: updates, onDismissRequest: { onAnswer(false) }) { updates in
            ProfileUpdateContent(updates: updates, onAnswer: onAnswer)
        }
    }
}

extension View {
    /// ProfileUpdateDialog while `updates` is set.
    public func profileUpdateDialog(updates: [ProfileUpdate]?, onAnswer: @escaping (_ install: Bool) -> Void) -> some View {
        modifier(ProfileUpdateDialog(updates: updates, onAnswer: onAnswer))
    }
}

private struct ProfileUpdateContent: View {
    let updates: [ProfileUpdate]
    let onAnswer: (_ install: Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        DialogSheet(
            catalog.translate("Configuration update"),
            dismiss: DialogButton(catalog.translate("Cancel")) { onAnswer(false) },
            confirm: DialogButton(catalog.translate("OK")) { onAnswer(true) }
        ) {
            Text(catalog.translate("A new configuration package is available. Do you want to install it?"))
                .font(theme.typography.head14)
            ScrollingColumn(maxHeight: 360) {
                ForEach(updates.indices, id: \.self) { index in
                    HStack(spacing: 15) {
                        Text(updates[index].vendor)
                            .font(theme.typography.body13)
                        Text(updates[index].version)
                            .font(theme.typography.body13)
                    }
                    .padding(.vertical, 2)
                }
                // The changelog of every update, one after another, below the versions.
                let changelog = updates.map { $0.changelog + "\n" }.joined().trimEnd()
                if !changelog.isEmpty {
                    Text(changelog)
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                        .padding(.top, 16)
                }
            }
            .padding(.top, 12)
        }
        .interactiveDismissDisabled()
    }
}
