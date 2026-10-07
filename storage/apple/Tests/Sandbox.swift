import CoreModel
import Foundation
@testable import StorageApple

/// A directory of a test's own, which goes with the test: the app's
/// directories in it, and a Documents folder beside them for the user's
/// documents, as the system's would be.
final class Sandbox {
    let root: URL
    let directories: AppDirectories
    let documents: URL

    init() throws {
        root = URL(filePath: NSTemporaryDirectory(), directoryHint: .isDirectory)
            .appending(path: "storage-apple-\(UUID().uuidString)", directoryHint: .isDirectory)
        directories = try AppDirectories.make(
            support: root.appending(path: "Application Support", directoryHint: .isDirectory),
            caches: root.appending(path: "Caches", directoryHint: .isDirectory)
        )
        documents = root.appending(path: "Documents", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// The store every adapter of the sandbox shares.
    var bookmarks: DocumentBookmarks { DocumentBookmarks.shared(in: directories) }

    /// A document of the user at [path] under Documents, with [contents].
    @discardableResult
    func document(_ path: String, _ contents: String) throws -> URL {
        try document(path, data: Data(contents.utf8))
    }

    @discardableResult
    func document(_ path: String, data: Data) throws -> URL {
        let url = documents.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    /// A file of the app at [path] under [directory], with [contents].
    @discardableResult
    func file(_ directory: URL, _ path: String, _ contents: String) throws -> URL {
        let url = directory.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: url)
        return url
    }
}

/// The reference the system's URL gives.
func reference(_ url: URL) -> ExternalDocumentReference {
    ExternalDocumentReference(url.absoluteString)
}

/// The URL of a reference.
func url(_ reference: ExternalDocumentReference) -> URL {
    URL(string: reference.value)!
}

func text(_ url: URL) throws -> String {
    String(decoding: try Data(contentsOf: url), as: UTF8.self)
}

func text(_ path: String) throws -> String {
    try text(URL(filePath: path))
}

/// The URL's path without the separator a directory's URL ends with.
func plainPath(_ url: URL) -> String {
    let path = url.path(percentEncoded: false)
    return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
}

func exists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
}

func exists(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: path)
}

/// The names in a directory, sorted; none for no directory.
func names(_ directory: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []).sorted()
}

/// Reads a stream to its end, as a reader of a Java stream does.
func readAll(_ stream: InputStream) -> Data {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 7)
    while true {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count <= 0 { break }
        data.append(buffer, count: count)
    }
    return data
}

#if os(macOS)
/// Whether /usr/bin/zip makes the fixtures: on the Mac, not in the iOS simulator, which runs no process.
let zipRuns = true

/// /usr/bin/zip run in [directory] with [arguments].
func runZip(_ arguments: [String], in directory: URL) throws {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/zip")
    process.arguments = ["-q"] + arguments
    process.currentDirectoryURL = directory
    try process.run()
    process.waitUntilExit()
    if process.terminationStatus != 0 { throw CocoaError(.executableLoad) }
}
#else
let zipRuns = false

func runZip(_ arguments: [String], in directory: URL) throws {
    throw CocoaError(.featureUnsupported)
}
#endif

/// A ZIP archive written byte by byte, for what /usr/bin/zip does not write:
/// names from the root or of no UTF-8, encrypted entries, other compressions,
/// damaged data. The CRCs are 0, which ZipFile does not check.
struct ZipBuilder {
    struct Item {
        var name: [UInt8]
        var data: [UInt8]
        var method: UInt16 = 0
        var flags: UInt16 = 0
        var size: UInt32?

        init(_ name: String, _ data: [UInt8], method: UInt16 = 0, flags: UInt16 = 0, size: UInt32? = nil) {
            self.init(bytes: Array(name.utf8), data, method: method, flags: flags, size: size)
        }

        init(bytes name: [UInt8], _ data: [UInt8], method: UInt16 = 0, flags: UInt16 = 0, size: UInt32? = nil) {
            self.name = name
            self.data = data
            self.method = method
            self.flags = flags
            self.size = size
        }
    }

    static func archive(_ items: [Item], prefix: [UInt8] = []) -> Data {
        var local: [UInt8] = []
        var central: [UInt8] = []
        for item in items {
            let offset = UInt32(local.count)
            let size = item.size ?? UInt32(item.data.count)
            local += le32(0x0403_4B50) + le16(20) + le16(item.flags) + le16(item.method) + le16(0) + le16(0)
            local += le32(0) + le32(UInt32(item.data.count)) + le32(size) + le16(UInt16(item.name.count)) + le16(0)
            local += item.name + item.data
            central += le32(0x0201_4B50) + le16(20) + le16(20) + le16(item.flags) + le16(item.method) + le16(0) + le16(0)
            central += le32(0) + le32(UInt32(item.data.count)) + le32(size) + le16(UInt16(item.name.count))
            central += le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(offset) + item.name
        }
        let end = le32(0x0605_4B50) + le16(0) + le16(0) + le16(UInt16(items.count)) + le16(UInt16(items.count))
            + le32(UInt32(central.count)) + le32(UInt32(local.count)) + le16(0)
        return Data(prefix + local + central + end)
    }

    private static func le16(_ value: UInt16) -> [UInt8] { [UInt8(value & 0xFF), UInt8(value >> 8)] }

    private static func le32(_ value: UInt32) -> [UInt8] { (0..<4).map { UInt8(value >> (8 * $0) & 0xFF) } }
}
