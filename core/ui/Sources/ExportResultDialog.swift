// Port of :core:ui ExportResultDialog.kt of the Android version.

import SwiftUI

/// Whether a file reached the document or folder the user picked: `title` tells which export, `success` its success.
///
/// iOS's alert, shown while `written` is set; it writes the failure in the
/// alert's own colour, where the Android version writes it in the error colour.
public struct ExportResultDialog: ViewModifier {
    let title: String
    let written: Bool?
    let success: String
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(title: String, written: Bool?, success: String, onDismiss: @escaping () -> Void) {
        self.title = title
        self.written = written
        self.success = success
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogAlert(title, value: written) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { written in
            Text(written ? success : CoreUIStrings.gcodeSaveFailed)
        }
    }
}

extension View {
    /// ExportResultDialog while `written` is set.
    public func exportResultDialog(title: String, written: Bool?, success: String, onDismiss: @escaping () -> Void) -> some View {
        modifier(ExportResultDialog(title: title, written: written, success: success, onDismiss: onDismiss))
    }
}
