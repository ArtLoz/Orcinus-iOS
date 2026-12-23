// Port of :core:ui plate/ObjFolderDialog.kt of the Android version.

import CoreModel
import SwiftUI

/// The question of an OBJ file whose MTL files or textures the app could not
/// read, which iOS's document picker leaves out: the folder they are in
/// is picked with the system's folder picker (`onChoose`), or the model loads
/// without them as the desktop app loads an OBJ file whose files are missing
/// (`onSkip`).
///
/// iOS's alert, shown while `question` is set, which only its buttons close.
public struct ObjFolderDialog: ViewModifier {
    let question: ObjFolderQuestion?
    let onChoose: () -> Void
    let onSkip: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(question: ObjFolderQuestion?, onChoose: @escaping () -> Void, onSkip: @escaping () -> Void) {
        self.question = question
        self.onChoose = onChoose
        self.onSkip = onSkip
    }

    public func body(content: Content) -> some View {
        content.dialogAlert(CoreUIStrings.objFolderTitle, value: question) { _ in
            Button(CoreUIStrings.objFolderChoose, action: onChoose)
            Button(catalog.translate("Skip"), role: .cancel, action: onSkip)
        } message: { question in
            Text(CoreUIStrings.objFolderMessage(question.name, question.missing.joined(separator: ", ")))
        }
    }
}

extension View {
    /// ObjFolderDialog while `question` is set.
    public func objFolderDialog(question: ObjFolderQuestion?, onChoose: @escaping () -> Void, onSkip: @escaping () -> Void) -> some View {
        modifier(ObjFolderDialog(question: question, onChoose: onChoose, onSkip: onSkip))
    }
}
