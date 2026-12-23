// iOS: the document contracts of the Android version's
// rememberLauncherForActivityResult() that PlateSidebar and the app shell
// launch. Android
// gives each launcher an activity of its own and calls back the launcher it
// came from; SwiftUI shows one file importer and one file exporter on a view,
// so the launchers of a view share them: a launch waits in the view's state
// until its picker shows, and its result goes to the callback its launcher
// was made with.

import CoreModel
import SwiftUI
import UniformTypeIdentifiers

/// What a launcher asks the system's picker for.
public enum DocumentContract: Equatable, Sendable {
    /// OpenDocument() of "*/*": a document of any type.
    case openDocument
    /// OpenMultipleDocuments() of "*/*": documents of any type, several at once.
    case openMultipleDocuments
    /// OpenDocumentTree(): a folder.
    case openDocumentTree
    /// CreateDocument(mimeType): a new document, under the name the launch
    /// suggests, which the app then writes. iOS tells a document's type by
    /// its extension, which the suggested names have, so `mimeType` names the
    /// type only, as shareDocument's does.
    case createDocument(mimeType: String)

    /// The picker is the export that creates the document.
    public var creates: Bool {
        if case .createDocument = self { true } else { false }
    }
}

/// A launch that waits for its picker, or for the picker's result.
public struct DocumentLaunch {
    public let contract: DocumentContract
    /// CreateDocument's suggested name.
    public let name: String
    /// OpenDocumentTree's initial location (EXTRA_INITIAL_URI): the folder the picker opens at; null for the one it showed last.
    public let folder: ExternalDocumentReference?
    /// The documents picked or the one created; none for a pick the user cancelled.
    public let onResult: ([ExternalDocumentReference]) -> Void
}

/// An ActivityResultLauncher of the contract: `launch` shows the picker, whose
/// result `onResult` gets, as the launcher's callback does.
@MainActor
public struct DocumentLauncher {
    public let contract: DocumentContract
    public let launches: Binding<DocumentLaunch?>
    public let onResult: ([ExternalDocumentReference]) -> Void

    public init(contract: DocumentContract, launches: Binding<DocumentLaunch?>, onResult: @escaping ([ExternalDocumentReference]) -> Void) {
        self.contract = contract
        self.launches = launches
        self.onResult = onResult
    }

    /// ActivityResultLauncher.launch(): `name` is CreateDocument's suggested
    /// name; the other contracts take every type, or a folder, and no name.
    /// `folder` is where OpenDocumentTree's picker opens.
    public func launch(_ name: String = "", folder: ExternalDocumentReference? = nil) {
        launches.wrappedValue = DocumentLaunch(contract: contract, name: name, folder: folder, onResult: onResult)
    }
}

extension View {
    /// Shows the launches of DocumentLaunchers that `launch` holds: iOS's
    /// document picker for a document, several or a folder, and its export for
    /// a document the app creates, which writes it empty under the name the
    /// user gives, as Android's provider creates the document the app then
    /// writes. The picked documents are referenced as the app's root says
    /// (documentReference), so the access iOS grants lasts.
    public func documentLaunches(_ launch: Binding<DocumentLaunch?>) -> some View {
        modifier(DocumentLaunches(launch: launch))
    }
}

private struct DocumentLaunches: ViewModifier {
    @Binding var launch: DocumentLaunch?
    /// The launch whose picker closed, which its result comes to once the picker gives it.
    @State private var closed: DocumentLaunch?
    @Environment(\.documentReference) private var documentReference

    func body(content: Content) -> some View {
        let contract = launch?.contract
        content
            .fileImporter(
                isPresented: presented(creating: false),
                allowedContentTypes: contract == .openDocumentTree ? [.folder] : [.item],
                allowsMultipleSelection: contract == .openMultipleDocuments,
                onCompletion: { result in finish((try? result.get()) ?? []) },
                onCancellation: { finish([]) }
            )
            .fileDialogDefaultDirectory(launch?.folder.flatMap { URL(string: $0.value) })
            // A view shows one file presenter: the export stands on a view of its own.
            .background {
                Color.clear.fileExporter(
                    isPresented: presented(creating: true),
                    document: EmptyDocument(),
                    contentTypes: [.data],
                    defaultFilename: launch?.name,
                    onCompletion: { result in finish((try? result.get()).map { [$0] } ?? []) },
                    onCancellation: { finish([]) }
                )
            }
    }

    /// The picker of the launch shows while it waits; once the picker closes,
    /// the launch waits for the result, which may come before or after.
    private func presented(creating: Bool) -> Binding<Bool> {
        Binding(
            get: { launch.map { $0.contract.creates == creating } ?? false },
            set: { shown in
                if !shown, let current = launch, current.contract.creates == creating {
                    closed = current
                    launch = nil
                }
            }
        )
    }

    private func finish(_ urls: [URL]) {
        let current = launch ?? closed
        launch = nil
        closed = nil
        current?.onResult(urls.map { documentReference($0) })
    }
}

/// The document CreateDocument makes: empty, as the app writes it afterwards.
private struct EmptyDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.data]

    init() {}

    init(configuration: ReadConfiguration) throws {}

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data())
    }
}
