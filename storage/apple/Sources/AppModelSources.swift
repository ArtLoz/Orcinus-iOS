// Port of :storage:android AppModelSources.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The documents of the latest [maxSources] model copies, kept across starts
/// with the app's access to them; a document leaves with the last copy of it.
///
/// iOS: the store is model_sources.json in noBackup (Android's "model_sources"
/// preferences), "<milliseconds>\n<document>" by the copy's path, as Android
/// writes it. Like the bookmarks it relies on, it holds for this device only.
public final class AppModelSources: ModelSources {
    private let store: File
    private let documents: DocumentAccess
    private let now: @Sendable () -> Int64
    private let lock = NSLock()

    /// Where AppModelFileImporter copies documents.
    private let imports: File

    public convenience init(directories: AppDirectories, documents: DocumentAccess) {
        self.init(directories: directories, documents: documents, now: currentTimeMillis)
    }

    init(directories: AppDirectories, documents: DocumentAccess, now: @escaping @Sendable () -> Int64) {
        store = File(directories.noBackup, Self.storeFile)
        self.documents = documents
        self.now = now
        imports = File(directories.files, "imports")
    }

    public func documentOf(file: String) -> ExternalDocumentReference? {
        lock.withLock {
            read()[file].map { ExternalDocumentReference($0.substringAfter(Self.separator)) }
        }
    }

    public func record(file: String, document: ExternalDocumentReference) {
        lock.withLock {
            documents.keep(document: document, holder: Self.holder)
            // Android's preferences give their entries in no order; these come by path.
            var entries = LinkedHashMap(read().sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
            entries[file] = "\(now())\(Self.separator)\(document.value)"
            let gone = entries.stableSorted { Self.time(of: $0.value) > Self.time(of: $1.value) }.dropFirst(Self.maxSources)
            var written = entries
            for entry in gone { written.removeValue(forKey: entry.key) }
            write(written)
            let goneFiles = Set(gone.map(\.key))
            let kept = entries.map(\.key).filter { !goneFiles.contains($0) }
            var seen = Set<String>()
            for uri in gone.map({ $0.value.substringAfter(Self.separator) }) where seen.insert(uri).inserted {
                if !kept.contains(where: { entries[$0]?.substringAfter(Self.separator) == uri }) {
                    documents.release(document: ExternalDocumentReference(uri), holder: Self.holder)
                }
            }
        }
    }

    /// A copy the app made is no file of the device: its document is, or nothing once the app forgot it.
    public func isFile(file: String) -> Bool {
        file.hasPrefix("/") && !File(file).absolutePath.hasPrefix(imports.absolutePath + "/") && File(file).isFile
    }

    /// When an entry was recorded; 0 for one that does not say.
    private static func time(of entry: String) -> Int64 {
        Int64(entry.substringBefore(separator)) ?? 0
    }

    /// The entries; none for a store that is not there or cannot be read.
    private func read() -> [String: String] {
        guard let data = try? Data(contentsOf: store.url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func write(_ entries: LinkedHashMap<String, String>) {
        do {
            store.parentFile?.mkdirs()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let values = Dictionary(entries.map { ($0.key, $0.value) }) { _, last in last }
            try encoder.encode(values).write(to: store.url, options: .atomic)
        } catch {
            logWarning("AppModelSources", "Cannot keep the model sources", error)
        }
    }

    private static let storeFile = "model_sources.json"
    private static let separator: Character = "\n"
    private static let holder = "model_sources"
    private static let maxSources = 100
}
