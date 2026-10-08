// Port of :core:ui plate/NameErrorDialog.kt of the Android version.

import SwiftUI

/// show_error() with a monospaced font, as Plater shows a PlaceholderParserError:
/// "Failed processing of the filename_format template." and the parser's message.
///
/// iOS's alert, shown while `message` is set, writes the message in the
/// alert's own font: it cannot show the monospaced one.
public struct NameErrorDialog: ViewModifier {
    let message: String?
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(message: String?, onDismiss: @escaping () -> Void) {
        self.message = message
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate("Error"), value: message) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { message in
            let first = message.substringBefore("\n")
            let rest = message.substringAfter("\n", missingDelimiterValue: "")
            Text(catalog.translate(first) + (rest.isEmpty ? "" : "\n" + rest))
        }
    }
}

extension View {
    /// NameErrorDialog while `message` is set.
    public func nameErrorDialog(message: String?, onDismiss: @escaping () -> Void) -> some View {
        modifier(NameErrorDialog(message: message, onDismiss: onDismiss))
    }
}
