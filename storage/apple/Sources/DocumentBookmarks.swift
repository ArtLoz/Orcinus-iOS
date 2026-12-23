// iOS: the documents the system hands the app and the app's access to them,
// which every adapter that reads or writes a document goes through. Android
// keeps that access with the URI permissions it persists; iOS with bookmarks.

import CoreModel
import Foundation

/// The documents of the system (the document picker, the share sheet, "Open
/// in"), by their reference: the URL the system gave, as a string. It keeps
/// the lists that hold each document, with the bookmark that keeps the app's
/// access to it across starts, in document_holders.json of noBackup
/// (AppDocumentAccess's store, Android's "document_holders" preferences), and
/// the bookmarks of this run, which keep the access the system granted while
/// the app runs, as an Android activity keeps the grant of a document it was
/// handed.
///
/// A document is reached by its own bookmark, of this run or kept, else
/// through a folder with a bookmark that it lies in (the documents
/// DocumentFolders finds and makes in a picked folder, which the folder's
/// access covers), else by its URL, as a file of the app's own is. The access
/// is started for as long as the work lasts (a plain file has none to start,
/// and says so), and the work is coordinated with the other processes that
/// read and write the document, such as iCloud Drive's.
final class DocumentBookmarks: @unchecked Sendable {
    /// The holders of a document and the bookmark that keeps its access.
    private struct Entry: Codable {
        var holders: [String]
        var bookmark: Data?
    }

    /// The store of every instance's directories, which they share.
    private final class Registry: @unchecked Sendable {
        private let lock = NSLock()
        private var stores: [String: DocumentBookmarks] = [:]

        func store(of file: File) -> DocumentBookmarks {
            lock.withLock {
                if let store = stores[file.path] { return store }
                let store = DocumentBookmarks(file: file)
                stores[file.path] = store
                return store
            }
        }
    }

    private static let registry = Registry()
    private static let storeFile = "document_holders.json"

    private let file: File
    private let lock = NSLock()
    /// The kept entries by reference, read from [file] once.
    private var kept: [String: Entry]?
    /// The bookmarks of this run by reference.
    private var session: [String: Data] = [:]
    /// The accesses started and not stopped yet.
    private var accesses = 0

    private init(file: File) {
        self.file = file
    }

    /// The store of [directories], one for every adapter.
    static func shared(in directories: AppDirectories) -> DocumentBookmarks {
        registry.store(of: File(directories.noBackup, storeFile))
    }

    // MARK: The holders and the kept bookmarks

    /// The lists that hold the document.
    func holders(of document: ExternalDocumentReference) -> [String] {
        lock.withLock { loaded()[document.value]?.holders ?? [] }
    }

    /// Whether a bookmark keeps the document's access across starts.
    func keepsBookmark(of document: ExternalDocumentReference) -> Bool {
        lock.withLock { loaded()[document.value]?.bookmark != nil }
    }

    func addHolder(_ holder: String, to document: ExternalDocumentReference) {
        lock.withLock {
            var entries = loaded()
            var entry = entries[document.value] ?? Entry(holders: [], bookmark: nil)
            if !entry.holders.contains(holder) { entry.holders.append(holder) }
            entries[document.value] = entry
            save(entries)
        }
    }

    /// The bookmark the document is kept by, made anew while the app can reach
    /// it; without that the one before stays, and a document the app cannot
    /// reach has none.
    func keepBookmark(of document: ExternalDocumentReference) {
        guard let bookmark = try? accessing(document, { url in try url.bookmarkData() }) else { return }
        lock.withLock {
            var entries = loaded()
            // Released meanwhile.
            guard entries[document.value] != nil else { return }
            entries[document.value]?.bookmark = bookmark
            save(entries)
        }
    }

    /// [holder] lets the document go; with its last holder go the document and
    /// its bookmark. The holders left.
    @discardableResult
    func removeHolder(_ holder: String, from document: ExternalDocumentReference) -> [String] {
        lock.withLock {
            var entries = loaded()
            guard var entry = entries[document.value] else { return [] }
            entry.holders.removeAll { $0 == holder }
            if entry.holders.isEmpty {
                entries.removeValue(forKey: document.value)
            } else {
                entries[document.value] = entry
            }
            save(entries)
            return entry.holders
        }
    }

    // MARK: This run's bookmarks

    /// [url] as the system gave it, whose access lasts as long as the URL: a
    /// bookmark of it keeps the access for the rest of the run.
    func remember(_ url: URL) {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData() else { return }
        lock.withLock { session[url.absoluteString] = bookmark }
    }

    // MARK: The access

    /// The accesses started and not stopped yet.
    var activeAccesses: Int {
        lock.withLock { accesses }
    }

    /// The document's URL with the access to it started; nil for a reference that is no file URL.
    func start(_ document: ExternalDocumentReference) -> DocumentScope? {
        guard let url = URL(string: document.value), url.isFileURL else { return nil }
        if let resolved = resolve(document.value) {
            return DocumentScope(url: resolved, scoped: resolved, owner: self)
        }
        if let folder = foldersHolding(url).first, let resolved = resolve(folder.folder.value) {
            return DocumentScope(url: resolved.appending(path: folder.relative), scoped: resolved, owner: self)
        }
        return DocumentScope(url: url, scoped: url, owner: self)
    }

    /// [body] with the document's URL while the access to it lasts.
    func accessing<T>(_ document: ExternalDocumentReference, _ body: (URL) throws -> T) throws -> T {
        guard let scope = start(document) else { throw CocoaError(.fileReadInvalidFileName) }
        defer { scope.stop() }
        return try body(scope.url)
    }

    /// [body] with the document's URL while the access to it lasts, coordinated for reading.
    func reading<T>(
        _ document: ExternalDocumentReference,
        options: NSFileCoordinator.ReadingOptions = [],
        _ body: (URL) throws -> T
    ) throws -> T {
        try accessing(document) { url in try Self.coordinateReading(url, options: options, body) }
    }

    /// [body] with the document's URL while the access to it lasts, coordinated for writing.
    func writing<T>(
        _ document: ExternalDocumentReference,
        options: NSFileCoordinator.WritingOptions = .forReplacing,
        _ body: (URL) throws -> T
    ) throws -> T {
        try accessing(document) { url in try Self.coordinateWriting(url, options: options, body) }
    }

    static func coordinateReading<T>(
        _ url: URL,
        options: NSFileCoordinator.ReadingOptions = [],
        _ body: (URL) throws -> T
    ) throws -> T {
        var failure: NSError?
        var outcome: Result<T, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: options, error: &failure) { url in
            outcome = Result { try body(url) }
        }
        if let outcome { return try outcome.get() }
        throw failure ?? CocoaError(.fileReadUnknown)
    }

    static func coordinateWriting<T>(
        _ url: URL,
        options: NSFileCoordinator.WritingOptions = .forReplacing,
        _ body: (URL) throws -> T
    ) throws -> T {
        var failure: NSError?
        var outcome: Result<T, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: options, error: &failure) { url in
            outcome = Result { try body(url) }
        }
        if let outcome { return try outcome.get() }
        throw failure ?? CocoaError(.fileWriteUnknown)
    }

    fileprivate func accessStarted() {
        lock.withLock { accesses += 1 }
    }

    fileprivate func accessStopped() {
        lock.withLock { accesses -= 1 }
    }

    /// The URL of the bookmark of [key], of this run first, then the kept one;
    /// a stale bookmark is made anew.
    private func resolve(_ key: String) -> URL? {
        let (fresh, keptBookmark) = lock.withLock { (session[key], loaded()[key]?.bookmark) }
        if let fresh, let url = resolveBookmark(fresh, of: key, kept: false) { return url }
        if let keptBookmark, let url = resolveBookmark(keptBookmark, of: key, kept: true) { return url }
        return nil
    }

    private func resolveBookmark(_ bookmark: Data, of key: String, kept: Bool) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale { refresh(url, of: key, kept: kept) }
        return url
    }

    private func refresh(_ url: URL, of key: String, kept: Bool) {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData() else { return }
        lock.withLock {
            if !kept {
                session[key] = bookmark
                return
            }
            var entries = loaded()
            guard entries[key] != nil else { return }
            entries[key]?.bookmark = bookmark
            save(entries)
        }
    }

    /// The folders with a bookmark that [url] lies in, the deepest first, and the path of [url] from each.
    func foldersHolding(_ url: URL) -> [(folder: ExternalDocumentReference, relative: String)] {
        let keys = lock.withLock { Set(session.keys).union(loaded().compactMap { $0.value.bookmark == nil ? nil : $0.key }) }
        // The deeper the folder, the shorter the path from it.
        return keys
            .compactMap { key in
                let folder = ExternalDocumentReference(key)
                return path(of: url, from: folder).map { (folder, $0) }
            }
            .sorted { $0.relative.utf8.count < $1.relative.utf8.count }
    }

    /// The path of [url] from [folder]; nil when it does not lie in it.
    func path(of url: URL, from folder: ExternalDocumentReference) -> String? {
        guard let folder = URL(string: folder.value), folder.isFileURL else { return nil }
        let path = Array(Self.comparablePath(url).utf8)
        let prefix = Array((Self.comparablePath(folder) + "/").utf8)
        guard path.count > prefix.count, path.starts(with: prefix) else { return nil }
        return String(decoding: path[prefix.count...], as: UTF8.self)
    }

    private static func comparablePath(_ url: URL) -> String {
        File(url.standardized).path
    }

    /// The kept entries; read with the lock held.
    private func loaded() -> [String: Entry] {
        if let kept { return kept }
        let entries = (try? JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: file.url))) ?? [:]
        kept = entries
        return entries
    }

    /// Written with the lock held.
    private func save(_ entries: [String: Entry]) {
        kept = entries
        do {
            file.parentFile?.mkdirs()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(entries).write(to: file.url, options: .atomic)
        } catch {
            logWarning("AppDocumentAccess", "Cannot keep the documents' holders", error)
        }
    }
}

/// A document's URL while the access to it lasts: [url] is the document's,
/// and the access started is its own or its folder's. It stops once, at
/// stop() or when the scope goes.
final class DocumentScope: @unchecked Sendable {
    let url: URL
    private let scoped: URL
    private let started: Bool
    private let owner: DocumentBookmarks
    private let lock = NSLock()
    private var stopped = false

    fileprivate init(url: URL, scoped: URL, owner: DocumentBookmarks) {
        self.url = url
        self.scoped = scoped
        self.owner = owner
        // A file of the app's own has no access to start, and says false: the work goes on.
        started = scoped.startAccessingSecurityScopedResource()
        owner.accessStarted()
    }

    func stop() {
        let first = lock.withLock {
            defer { stopped = true }
            return !stopped
        }
        guard first else { return }
        if started { scoped.stopAccessingSecurityScopedResource() }
        owner.accessStopped()
    }

    deinit {
        stop()
    }
}
