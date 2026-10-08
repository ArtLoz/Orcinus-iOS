// Port of :core:ui plate/LoadProgressDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The ProgressDialog of Plater::priv::load_files() (wxPD_APP_MODAL |
/// wxPD_CAN_ABORT): the file being read and how far the load got. Only its
/// Cancel closes it, which stays disabled once pressed (DisableAbort()) while
/// the load stops.
///
/// A sheet, shown while `progress` is set, that a swipe does not close; its
/// Cancel stands at the start of its bar.
public struct LoadProgressDialog: ViewModifier {
    let progress: LoadProgress?
    let onCancel: () -> Void

    public init(progress: LoadProgress?, onCancel: @escaping () -> Void) {
        self.progress = progress
        self.onCancel = onCancel
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: progress, onDismissRequest: {}) { progress in
            LoadProgressContent(progress: progress, onCancel: onCancel)
        }
    }
}

extension View {
    /// LoadProgressDialog while `progress` is set.
    public func loadProgressDialog(progress: LoadProgress?, onCancel: @escaping () -> Void) -> some View {
        modifier(LoadProgressDialog(progress: progress, onCancel: onCancel))
    }
}

private struct LoadProgressContent: View {
    let progress: LoadProgress
    let onCancel: () -> Void
    @State private var cancelled = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        DialogSheet(
            catalog.translate("Loading") + "...",
            dismiss: DialogButton(catalog.translate("Cancel"), enabled: !cancelled) {
                cancelled = true
                onCancel()
            },
            confirm: nil
        ) {
            Text(catalog.format(OrcaText(msgid: "Loading file: %s", args: [progress.file])))
                .font(theme.typography.body14)
            OrcaLinearProgress(progress: Float(progress.percent) / 100, color: colors.accent, trackColor: colors.accentSubtle)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
        }
        .interactiveDismissDisabled()
    }
}
