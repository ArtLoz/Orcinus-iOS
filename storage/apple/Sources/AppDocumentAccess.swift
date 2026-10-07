// Port of :storage:android AppDocumentAccess.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The documents of the system's document picker: the app keeps its access to
/// one by a bookmark of it while a list holds it, as Android keeps the
/// permission it persists for one; the name and the time of its last change
/// come from the file system.
///
/// iOS: a reference is the URL the system gave, as a string (reference(to:)).
public final class AppDocumentAccess: DocumentAccess {
    /// The lists that hold every document, by its URL, with the bookmarks that keep their access.
    private let holders: DocumentBookmarks

    public init(directories: AppDirectories) {
        holders = DocumentBookmarks.shared(in: directories)
    }

    public func keep(document: ExternalDocumentReference, holder: String) {
        guard let url = URL(string: document.value), url.isFileURL else { return }
        holders.addHolder(holder, to: document)
        // takePersistableUriPermission(): a bookmark made while the app can
        // reach the document; one the app cannot reach keeps none.
        holders.keepBookmark(of: document)
    }

    public func release(document: ExternalDocumentReference, holder: String) {
        // releasePersistableUriPermission(): the bookmark goes with the last holder.
        holders.removeHolder(holder, from: document)
    }

    public func describe(document: ExternalDocumentReference) -> DocumentDescription? {
        let fallback = URL(string: document.value)?.lastPathComponent ?? ""
        // A document that is gone, or that the app may no longer read, has no description.
        let description = try? holders.reading(document, options: .immediatelyAvailableMetadataOnly) { url -> DocumentDescription? in
            _ = try url.checkResourceIsReachable()
            let values = try url.resourceValues(forKeys: Self.describedKeys)
            if values.isReadable == false { return nil }
            // The name the system shows, unless it hides the extension the name is told apart by.
            let name = values.hasHiddenExtension == true ? values.name : values.localizedName ?? values.name
            return DocumentDescription(name: name ?? fallback, modified: values.contentModificationDate.map(milliseconds))
        }
        return description ?? nil
    }

    public func open(document: ExternalDocumentReference) -> InputStream? {
        guard let scope = holders.start(document) else { return nil }
        // The file is opened while its reading is coordinated, which brings a
        // document of iCloud Drive down first; its access lasts until the stream is closed.
        let opened = try? DocumentBookmarks.coordinateReading(scope.url) { url -> InputStream? in
            // FileInputStream refuses a directory, which open(2) would open.
            guard !File(url).isDirectory, let stream = InputStream(url: url) else { return nil }
            stream.open()
            if stream.streamStatus == .error {
                stream.close()
                return nil
            }
            return stream
        }
        guard let stream = opened ?? nil else {
            scope.stop()
            return nil
        }
        return AccessingInputStream(stream: stream, scope: scope)
    }

    /// iOS: the reference of a document or a folder the system handed the app
    /// (the document picker, the share sheet, "Open in"), which the ports take:
    /// [url] as the system gave it, as a string. The access the system granted
    /// with [url] lasts only as long as that URL, so a bookmark of it keeps the
    /// access for the rest of the run, as an Android activity keeps the grant
    /// of a document it was handed; keep(document:holder:) keeps it across starts.
    public func reference(to url: URL) -> ExternalDocumentReference {
        holders.remember(url)
        return ExternalDocumentReference(url.absoluteString)
    }

    private static let describedKeys: Set<URLResourceKey> = [
        .nameKey, .localizedNameKey, .hasHiddenExtensionKey, .contentModificationDateKey, .isReadableKey,
    ]
}

/// The milliseconds since the epoch of [date], as Android gives a document's last change.
func milliseconds(_ date: Date) -> Int64 {
    Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
}

/// A document's stream, which keeps the access to the document until it is
/// closed or goes. The file is open already, so reading works whether or not
/// open() is called, as a Java stream reads at once.
private final class AccessingInputStream: InputStream {
    private let stream: InputStream
    private let scope: DocumentScope
    private weak var streamDelegate: StreamDelegate?

    init(stream: InputStream, scope: DocumentScope) {
        self.stream = stream
        self.scope = scope
        super.init(data: Data())
    }

    override func open() {
        if stream.streamStatus == .notOpen { stream.open() }
    }

    override func close() {
        stream.close()
        scope.stop()
    }

    override func read(_ buffer: UnsafeMutablePointer<UInt8>, maxLength length: Int) -> Int {
        stream.read(buffer, maxLength: length)
    }

    override func getBuffer(_ buffer: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>, length: UnsafeMutablePointer<Int>) -> Bool {
        false
    }

    override var hasBytesAvailable: Bool { stream.hasBytesAvailable }

    override var streamStatus: Stream.Status { stream.streamStatus }

    override var streamError: Error? { stream.streamError }

    override var delegate: StreamDelegate? {
        get { streamDelegate }
        set { streamDelegate = newValue }
    }

    override func property(forKey key: Stream.PropertyKey) -> Any? {
        stream.property(forKey: key)
    }

    override func setProperty(_ property: Any?, forKey key: Stream.PropertyKey) -> Bool {
        stream.setProperty(property, forKey: key)
    }

    override func schedule(in runLoop: RunLoop, forMode mode: RunLoop.Mode) {
        stream.schedule(in: runLoop, forMode: mode)
    }

    override func remove(from runLoop: RunLoop, forMode mode: RunLoop.Mode) {
        stream.remove(from: runLoop, forMode: mode)
    }

    deinit {
        stream.close()
        scope.stop()
    }
}
