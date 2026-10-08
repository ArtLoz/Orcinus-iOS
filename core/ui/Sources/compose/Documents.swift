// What ActivityResultContracts.OpenDocument gives the Android version's views:
// the system's document picker, and the reference of the document it hands the
// app. Android's views take the URI as it comes (ExternalDocumentReference(
// uri.toString())), with the grant to read it that lasts while the app runs.

import CoreModel
import SwiftUI
import UniformTypeIdentifiers

extension EnvironmentValues {
    /// The reference the ports take for a document the system's picker handed
    /// a view. iOS grants the access to a picked document with the URL the
    /// picker gives, and only while that URL lasts, so the app's root sets
    /// this to AppDocumentAccess's reference(to:), which keeps the access for
    /// the rest of the run, as Android's grant lasts; without it, the URL as a
    /// string.
    @Entry public var documentReference: @MainActor (URL) -> ExternalDocumentReference = { ExternalDocumentReference($0.absoluteString) }
}

extension View {
    /// rememberLauncherForActivityResult(OpenDocument()) launched with
    /// "*/*": while `isPresented`, iOS's document picker for a document of any
    /// type, which gives `onPick` the reference of the one picked; nothing for
    /// a cancelled pick, as the launcher's null URI.
    func documentPicker(isPresented: Binding<Bool>, onPick: @escaping (ExternalDocumentReference) -> Void) -> some View {
        modifier(DocumentPicker(isPresented: isPresented, onPick: onPick))
    }
}

private struct DocumentPicker: ViewModifier {
    let isPresented: Binding<Bool>
    let onPick: (ExternalDocumentReference) -> Void
    @Environment(\.documentReference) private var documentReference

    func body(content: Content) -> some View {
        content.fileImporter(isPresented: isPresented, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { onPick(documentReference(url)) }
        }
    }
}
