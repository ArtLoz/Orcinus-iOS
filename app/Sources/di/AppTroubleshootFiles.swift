// Port of :app di/AppTroubleshootFiles.kt of the Android version.

import CoreModel
import Domain
import Foundation
import OSLog
import StorageAPI
import StorageApple
import zlib

/// The Troubleshoot Center's files: the documents it writes, and the log of
/// the session. The desktop app keeps its log in files; here OrcaSlicer logs to
/// logcat, of which an app reads only its own lines, those of the :slicer
/// process included.
///
/// iOS: OrcaSlicer logs to the unified log (os_log_sink.cpp of the engine's
/// adapter), of which the app reads its own process's entries since it
/// started; the engine runs in that process. The pack carries the reports
/// MetricKit kept of earlier runs too (DiagnosticReports), since a crash of
/// the engine ends the app here. A document is written from a file of the
/// cache the content is made in first, through AppDocumentExport, which keeps
/// the app's access to it, and the project is read through AppDocumentAccess.
final class AppTroubleshootFiles: TroubleshootFiles {
    private let documents: AppDocumentAccess
    private let exports: AppDocumentExport
    private let cache: URL

    init(directories: AppDirectories) {
        documents = AppDocumentAccess(directories: directories)
        exports = AppDocumentExport(directories: directories)
        cache = directories.cache
    }

    func writeText(text: String, document: ExternalDocumentReference) async -> Bool {
        await write(document) { file in try Data(text.utf8).write(to: file) }
    }

    func pack(document: ExternalDocumentReference, project: ExternalDocumentReference?) async -> Bool {
        await write(document) { file in
            let zip = try ZipWriter(file)
            defer { zip.close() }
            try zip.add(Self.logName, deflating: copyLog())
            // A report MetricKit's next delivery removed meanwhile is left out.
            for report in DiagnosticReports.shared.reports {
                guard let data = try? Data(contentsOf: report) else { continue }
                try zip.add(Self.diagnosticsFolder + report.lastPathComponent, deflating: data)
            }
            if let project {
                guard let input = documents.open(document: project) else { throw CocoaError(.fileReadNoSuchFile) }
                defer { input.close() }
                try zip.add(nameOf(project), storing: input)
            }
            try zip.finish()
        }
    }

    /// Writes [document]; SaveAsZip() and ExportAsJson() remove what a failed
    /// write left, and so does this.
    private func write(_ document: ExternalDocumentReference, _ content: (URL) throws -> Void) async -> Bool {
        let file = cache.appending(path: "troubleshoot-\(UUID().uuidString.lowercased())")
        defer { try? FileManager.default.removeItem(at: file) }
        let written: Bool
        do {
            try content(file)
            written = await exports.copyTo(path: file.path(percentEncoded: false), document: document)
        } catch {
            written = false
        }
        if !written {
            exports.delete(document: document)
        }
        return written
    }

    /// What the unified log keeps of the app's process, as `logcat -d` prints it.
    private func copyLog() throws -> Data {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        var log = ""
        for case let entry as OSLogEntryLog in try store.getEntries() {
            log += "\(formatter.string(from: entry.date)) \(entry.processIdentifier) \(entry.threadIdentifier) "
            log += "\(Self.levelName(entry.level)) \(entry.subsystem)/\(entry.category): \(entry.composedMessage)\n"
        }
        return Data(log.utf8)
    }

    private func nameOf(_ document: ExternalDocumentReference) -> String {
        let name = documents.describe(document: document)?.name ?? ""
        return name.isBlank ? Self.projectName : name
    }

    private static func levelName(_ level: OSLogEntryLog.Level) -> String {
        switch level {
        case .debug: "Debug"
        case .info: "Info"
        case .notice: "Notice"
        case .error: "Error"
        case .fault: "Fault"
        default: "Default"
        }
    }

    // The companion object.

    private static let logName = "oslog.txt"
    private static let projectName = "project.3mf"
    /// iOS: where the pack keeps MetricKit's reports.
    private static let diagnosticsFolder = "diagnostics/"
}

/// java.util.zip.ZipOutputStream, as far as the pack needs it: an entry of
/// bytes in memory, deflated, or one copied from a stream as it is stored, its
/// checksum and size written into its header once it is copied; every name in
/// UTF-8, without ZIP64.
private final class ZipWriter {
    private struct Entry {
        let name: Data
        let method: UInt16
        let crc: UInt32
        let compressedSize: UInt32
        let size: UInt32
        let offset: UInt32
    }

    private let output: FileHandle
    private var entries: [Entry] = []
    private let time: UInt16
    private let date: UInt16

    init(_ file: URL) throws {
        guard FileManager.default.createFile(atPath: file.path(percentEncoded: false), contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        output = try FileHandle(forWritingTo: file)
        // ZipEntry's time: now, in MS-DOS's local date and time.
        let now = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        let hour: Int = now.hour ?? 0
        let minute: Int = now.minute ?? 0
        let second: Int = now.second ?? 0
        let year: Int = max((now.year ?? 1980) - 1980, 0)
        let month: Int = now.month ?? 1
        let day: Int = now.day ?? 1
        time = UInt16(truncatingIfNeeded: (hour << 11) | (minute << 5) | (second / 2))
        date = UInt16(truncatingIfNeeded: (year << 9) | (month << 5) | day)
    }

    /// An entry of [data], deflated; an empty one is stored, as Compression makes no stream of nothing.
    func add(_ name: String, deflating data: Data) throws {
        // NSData's zlib is raw DEFLATE, the stream of method 8.
        let method = data.isEmpty ? Self.stored : Self.deflated
        let compressed = data.isEmpty ? data : try (data as NSData).compressed(using: .zlib) as Data
        let crc = Self.crc32(data, 0)
        let offset = try position()
        try writeHeader(name, method: method, crc: crc, compressedSize: compressed.count, size: data.count)
        try output.write(contentsOf: compressed)
        let entry = Entry(name: Data(name.utf8), method: method, crc: crc, compressedSize: try Self.size(compressed.count), size: try Self.size(data.count), offset: offset)
        entries.append(entry)
    }

    /// An entry of what [input] reads, stored as it is.
    func add(_ name: String, storing input: InputStream) throws {
        let offset = try position()
        try writeHeader(name, method: Self.stored, crc: 0, compressedSize: 0, size: 0)
        var crc: UInt32 = 0
        var size = 0
        var buffer = [UInt8](repeating: 0, count: Self.bufferSize)
        if input.streamStatus == .notOpen { input.open() }
        while true {
            let read = input.read(&buffer, maxLength: buffer.count)
            if read < 0 { throw input.streamError ?? CocoaError(.fileReadUnknown) }
            if read == 0 { break }
            let chunk = Data(buffer[0..<read])
            crc = Self.crc32(chunk, crc)
            size += read
            try output.write(contentsOf: chunk)
        }
        // The local header's checksum and sizes, 14 bytes into it.
        let end = try position()
        try output.seek(toOffset: UInt64(offset) + 14)
        var fields = Data()
        fields.append(le: crc)
        fields.append(le: try Self.size(size))
        fields.append(le: try Self.size(size))
        try output.write(contentsOf: fields)
        try output.seek(toOffset: UInt64(end))
        let entry = Entry(name: Data(name.utf8), method: Self.stored, crc: crc, compressedSize: try Self.size(size), size: try Self.size(size), offset: offset)
        entries.append(entry)
    }

    /// The central directory and its end, after the entries.
    func finish() throws {
        let start = try position()
        var directory = Data()
        for entry in entries {
            directory.append(le: UInt32(0x0201_4b50))
            directory.append(le: Self.version)
            directory.append(le: Self.version)
            directory.append(le: Self.utf8Names)
            directory.append(le: entry.method)
            directory.append(le: time)
            directory.append(le: date)
            directory.append(le: entry.crc)
            directory.append(le: entry.compressedSize)
            directory.append(le: entry.size)
            directory.append(le: UInt16(entry.name.count))
            // The extra field, the comment, the disk, the internal and external attributes.
            directory.append(le: UInt16(0))
            directory.append(le: UInt16(0))
            directory.append(le: UInt16(0))
            directory.append(le: UInt16(0))
            directory.append(le: UInt32(0))
            directory.append(le: entry.offset)
            directory.append(entry.name)
        }
        try output.write(contentsOf: directory)
        var end = Data()
        end.append(le: UInt32(0x0605_4b50))
        end.append(le: UInt16(0))
        end.append(le: UInt16(0))
        end.append(le: UInt16(entries.count))
        end.append(le: UInt16(entries.count))
        end.append(le: try Self.size(directory.count))
        end.append(le: start)
        end.append(le: UInt16(0))
        try output.write(contentsOf: end)
    }

    func close() {
        try? output.close()
    }

    private func writeHeader(_ name: String, method: UInt16, crc: UInt32, compressedSize: Int, size: Int) throws {
        let nameBytes = Data(name.utf8)
        var header = Data()
        header.append(le: UInt32(0x0403_4b50))
        header.append(le: Self.version)
        header.append(le: Self.utf8Names)
        header.append(le: method)
        header.append(le: time)
        header.append(le: date)
        header.append(le: crc)
        header.append(le: try Self.size(compressedSize))
        header.append(le: try Self.size(size))
        header.append(le: UInt16(nameBytes.count))
        header.append(le: UInt16(0))
        header.append(nameBytes)
        try output.write(contentsOf: header)
    }

    private func position() throws -> UInt32 {
        try Self.size(Int(output.offset()))
    }

    /// A size or an offset the archive keeps in 32 bits, as it does without ZIP64.
    private static func size(_ value: Int) throws -> UInt32 {
        guard let size = UInt32(exactly: value) else { throw CocoaError(.fileWriteUnknown) }
        return size
    }

    /// zlib's crc32(), which CRC32 of java.util.zip is, of [data] after [crc].
    private static func crc32(_ data: Data, _ crc: UInt32) -> UInt32 {
        if data.isEmpty { return crc }
        return data.withUnsafeBytes { bytes in
            UInt32(truncatingIfNeeded: zlib.crc32(uLong(crc), bytes.bindMemory(to: Bytef.self).baseAddress, uInt(bytes.count)))
        }
    }

    private static let version: UInt16 = 20
    /// General purpose bit 11: the names are UTF-8.
    private static let utf8Names: UInt16 = 0x0800
    private static let stored: UInt16 = 0
    private static let deflated: UInt16 = 8
    private static let bufferSize = 1 << 16
}

private extension Data {
    mutating func append(le value: UInt16) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    mutating func append(le value: UInt32) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
