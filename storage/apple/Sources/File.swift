// iOS: java.io.File and the Kotlin extensions on it that the Android
// version's adapters use, so that their ports read as their Kotlin does.

import Foundation

/// java.io.File: a path, normalized as Java normalizes it (no repeated
/// separator, none at the end), with Java's operations on it. What Java
/// reports with a Boolean or a 0 is reported alike: a directory that could not
/// be made gives false, a file that is gone has the length 0.
struct File: Hashable, Sendable {
    let path: String

    init(_ path: String) {
        self.path = Self.normalize(path)
    }

    init(_ url: URL) {
        self.init(url.path(percentEncoded: false))
    }

    /// File(parent, child): UnixFileSystem.resolve().
    init(_ parent: File, _ child: String) {
        let child = Self.normalize(child)
        let parentPath = parent.path.isEmpty ? "/" : parent.path
        if child.isEmpty {
            path = parentPath
        } else if child.hasPrefix("/") {
            path = parentPath == "/" ? child : parentPath + child
        } else {
            path = parentPath == "/" ? parentPath + child : parentPath + "/" + child
        }
    }

    init(_ parent: URL, _ child: String) {
        self.init(File(parent), child)
    }

    /// The last name of the path.
    var name: String {
        guard let separator = path.lastIndex(of: "/") else { return path }
        return String(path[path.index(after: separator)...])
    }

    /// getParent(): the path without its last name; nil for the root or a single name.
    var parent: String? {
        guard let separator = path.lastIndex(of: "/") else { return nil }
        if separator == path.startIndex { return path.count > 1 ? "/" : nil }
        return String(path[..<separator])
    }

    var parentFile: File? { parent.map(File.init) }

    var absolutePath: String {
        path.hasPrefix("/") ? path : File(File(FileManager.default.currentDirectoryPath), path).path
    }

    var url: URL { URL(filePath: absolutePath) }

    func exists() -> Bool { status() != nil }

    var isFile: Bool { status().map { $0.st_mode & S_IFMT == S_IFREG } ?? false }

    var isDirectory: Bool { status().map { $0.st_mode & S_IFMT == S_IFDIR } ?? false }

    /// The size in bytes; 0 for a file that is gone.
    func length() -> Int64 { status().map { Int64($0.st_size) } ?? 0 }

    /// A file, or an empty directory, goes.
    @discardableResult
    func delete() -> Bool { remove(path) == 0 }

    /// Kotlin's deleteRecursively(): the file, or the directory with all it holds.
    @discardableResult
    func deleteRecursively() -> Bool {
        (try? FileManager.default.removeItem(atPath: path)) != nil || !exists()
    }

    /// The directory and the ones it lies in; false when it was there already or could not be made.
    @discardableResult
    func mkdirs() -> Bool {
        if exists() { return false }
        return (try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)) != nil
    }

    /// The files of the directory; nil for no directory.
    func listFiles() -> [File]? {
        guard isDirectory, let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { return nil }
        return names.map { File(self, $0) }
    }

    /// rename(2), which replaces a file at [destination].
    func renameTo(_ destination: File) -> Bool { rename(path, destination.path) == 0 }

    /// FileInputStream.
    func inputStream() throws -> FileHandle {
        try FileHandle(forReadingFrom: url)
    }

    /// FileOutputStream: the file made, or emptied when it is there.
    func outputStream() throws -> FileHandle {
        try Self.openForWriting(path, flags: O_WRONLY | O_CREAT | O_TRUNC)
    }

    /// Kotlin's readText(): UTF-8, a malformed byte read as U+FFFD.
    func readText() throws -> String {
        String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }

    /// Kotlin's writeText(): the file made or emptied, then the text in UTF-8.
    func writeText(_ text: String) throws {
        let output = try outputStream()
        defer { try? output.close() }
        try output.write(contentsOf: Data(text.utf8))
    }

    /// Kotlin's readLines(): the lines BufferedReader.readLine() reads, ended by "\n", "\r" or "\r\n".
    func readLines() throws -> [String] {
        var lines: [String] = []
        var line = ""
        var afterReturn = false
        for character in try readText().unicodeScalars {
            if afterReturn {
                afterReturn = false
                if character == "\n" { continue }
            }
            switch character {
            case "\n":
                lines.append(line)
                line = ""
            case "\r":
                lines.append(line)
                line = ""
                afterReturn = true
            default:
                line.unicodeScalars.append(character)
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    /// Kotlin's copyTo(): the file copied to [target], whose directory is made; with [overwrite]
    /// a file at [target] goes first, without it the copy fails.
    @discardableResult
    func copyTo(_ target: File, overwrite: Bool = false) throws -> File {
        if !exists() { throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: path]) }
        if target.exists() {
            if !overwrite || !target.delete() { throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: target.path]) }
        }
        if isDirectory {
            if !target.mkdirs() { throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: target.path]) }
        } else {
            target.parentFile?.mkdirs()
            let input = try inputStream()
            defer { try? input.close() }
            let output = try target.outputStream()
            defer { try? output.close() }
            try copyStream(from: input, to: output)
        }
        return target
    }

    /// open(2) for writing, as a FileHandle that closes it.
    static func openForWriting(_ path: String, flags: Int32) throws -> FileHandle {
        let descriptor = open(path, flags, 0o666)
        if descriptor < 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    /// UnixFileSystem.normalize(): no repeated separator, and none at the end but the root's.
    private static func normalize(_ path: String) -> String {
        var normalized = ""
        var previous: Character?
        for character in path {
            if character == "/" && previous == "/" { continue }
            normalized.append(character)
            previous = character
        }
        if normalized.count > 1 && normalized.hasSuffix("/") { normalized.removeLast() }
        return normalized
    }

    private func status() -> stat? {
        var information = stat()
        return stat(path, &information) == 0 ? information : nil
    }
}

/// java.io.IOException: what went wrong with a file or a stream.
struct IOException: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// InputStream.copyTo(): what is left of [input] into [output]; the bytes copied.
@discardableResult
func copyStream(from input: FileHandle, to output: FileHandle) throws -> Int64 {
    var copied: Int64 = 0
    while let chunk = try input.read(upToCount: copyBufferSize), !chunk.isEmpty {
        try output.write(contentsOf: chunk)
        copied += Int64(chunk.count)
    }
    return copied
}

/// The bytes a copy moves at once.
let copyBufferSize = 64 * 1024

/// UUID.randomUUID().toString(): Java writes it in lower case.
func randomUUID() -> String { UUID().uuidString.lowercased() }

/// System.currentTimeMillis().
func currentTimeMillis() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) }

extension String {
    /// Kotlin's substringAfterLast(delimiter, missing): what follows the last [delimiter], or [missing] without one.
    func substringAfterLast(_ delimiter: Character, _ missing: String? = nil) -> String {
        guard let index = lastIndex(of: delimiter) else { return missing ?? self }
        return String(self[self.index(after: index)...])
    }

    /// Kotlin's substringAfter(delimiter): what follows the first [delimiter], or the whole string without one.
    func substringAfter(_ delimiter: Character) -> String {
        guard let index = firstIndex(of: delimiter) else { return self }
        return String(self[self.index(after: index)...])
    }

    /// Kotlin's substringBefore(delimiter): what precedes the first [delimiter], or the whole string without one.
    func substringBefore(_ delimiter: Character) -> String {
        guard let index = firstIndex(of: delimiter) else { return self }
        return String(self[..<index])
    }

    /// Kotlin's removeSuffix().
    func removingSuffix(_ suffix: String) -> String {
        !suffix.isEmpty && hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }

    /// Kotlin's String.compareTo(): by UTF-16 code units.
    func precedesInUTF16(_ other: String) -> Bool {
        utf16.lexicographicallyPrecedes(other.utf16)
    }
}

/// Log.w(): a warning in the system's log.
func logWarning(_ tag: String, _ message: String, _ error: Error) {
    NSLog("%@: %@: %@", tag, message, String(describing: error))
}
