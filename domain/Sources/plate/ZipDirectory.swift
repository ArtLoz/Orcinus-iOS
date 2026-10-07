import Compression
import Foundation

/// The entries of a ZIP archive found through its central directory, as miniz's
/// mz_zip_reader reads a 3MF file. OrcaSlicer's 3MF files store their pictures
/// uncompressed with a data descriptor after them (general purpose bit 3), which
/// java.util.zip.ZipInputStream refuses to read; the central directory gives
/// every entry's size and place. An archive of a file is read where it lies; any
/// other stream is read into memory first.
final class ZipDirectory {
    private let source: any Source
    private let entries: [String: Entry]

    private init(_ source: any Source, _ entries: [String: Entry]) {
        self.source = source
        self.entries = entries
    }

    /// The bytes of the entry [name]; null when the archive has none or its data is unreadable.
    func entry(_ name: String) -> Data? {
        guard let entry = entries[name] else { return nil }
        guard let local = source.read(entry.localHeader, Self.localHeaderSize) else { return nil }
        if local.int(0) != Self.localHeaderSignature { return nil }
        let start = entry.localHeader + Int64(Self.localHeaderSize) + Int64(local.short(26)) + Int64(local.short(28))
        guard let data = source.read(start, entry.compressedSize) else { return nil }
        return switch entry.method {
        case Self.stored: Data(data)
        case Self.deflated: Self.inflate(data, entry.size)
        default: nil
        }
    }

    private struct Entry {
        let method: Int
        let compressedSize: Int
        let size: Int
        let localHeader: Int64
    }

    /// Where the archive's bytes are read from.
    private protocol Source {
        var size: Int64 { get }

        /// [length] bytes at [position]; null where the archive ends before them.
        func read(_ position: Int64, _ length: Int) -> [UInt8]?
    }

    // Kotlin's FileChannel of a FileInputStream: a file's stream, which
    // Foundation moves to any position (fileCurrentOffsetKey) but which tells
    // no size, and which a read at its end ends for good.
    private final class ChannelSource: Source {
        private let stream: InputStream
        let size: Int64

        // Null for a stream of no file, or one that cannot move.
        init?(_ stream: InputStream) {
            guard stream.property(forKey: .fileCurrentOffsetKey) != nil else { return nil }
            self.stream = stream
            // FileChannel.size(): the file is read through once, keeping none of
            // it. Every read but the first starts a byte before the end found so
            // far, so it returns that byte at least and never starts at the end;
            // the size is found once a read returns nothing beyond it.
            var size: Int64 = 0
            var buffer = [UInt8](repeating: 0, count: Self.sizeReadLength)
            while true {
                let start = max(size - 1, 0)
                guard Self.seek(stream, start) else { return nil }
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read < 0 { return nil }
                let end = start + Int64(read)
                if end <= size { break }
                size = end
            }
            self.size = size
        }

        func read(_ position: Int64, _ length: Int) -> [UInt8]? {
            if position < 0 || length < 0 || position + Int64(length) > size { return nil }
            guard Self.seek(stream, position) else { return nil }
            var buffer = [UInt8](repeating: 0, count: length)
            var at = 0
            while at < length {
                let read = buffer.withUnsafeMutableBufferPointer { stream.read($0.baseAddress! + at, maxLength: length - at) }
                // FileChannel's -1: the stream ended, which a Foundation stream reports as 0.
                if read <= 0 { return nil }
                at += read
            }
            return buffer
        }

        private static func seek(_ stream: InputStream, _ position: Int64) -> Bool {
            stream.setProperty(NSNumber(value: position), forKey: .fileCurrentOffsetKey)
        }

        private static let sizeReadLength = 1 << 20
    }

    private final class BytesSource: Source {
        private let bytes: [UInt8]
        let size: Int64

        init(_ bytes: [UInt8]) {
            self.bytes = bytes
            size = Int64(bytes.count)
        }

        func read(_ position: Int64, _ length: Int) -> [UInt8]? {
            if position < 0 || length < 0 || position + Int64(length) > size { return nil }
            return Array(bytes[Int(position)..<Int(position) + length])
        }
    }

    /// The archive [stream] holds, which stays open while its entries are read; null for none.
    static func of(_ stream: InputStream) -> ZipDirectory? {
        // A Java stream reads once it is made, a Foundation stream once it is opened.
        if stream.streamStatus == .notOpen { stream.open() }
        let channel = ChannelSource(stream).flatMap { $0.size > 0 ? $0 : nil }
        let source: any Source
        if let channel {
            source = channel
        } else {
            guard let bytes = readBytes(stream) else { return nil }
            source = BytesSource(bytes)
        }
        return read(source)
    }

    // InputStream.readBytes(): the rest of the stream; null where Java's would throw.
    private static func readBytes(_ stream: InputStream) -> [UInt8]? {
        var bytes: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 1 << 16)
        while true {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read < 0 { return nil }
            if read == 0 { return bytes }
            bytes.append(contentsOf: buffer[0..<read])
        }
    }

    private static func read(_ source: any Source) -> ZipDirectory? {
        // The end of central directory record, before a comment of up to 64 KiB.
        let tailLength = Int(min(source.size, Int64(endRecordSize + maxComment)))
        let tailStart = source.size - Int64(tailLength)
        guard let tail = source.read(tailStart, tailLength) else { return nil }
        guard let end = stride(from: tailLength - endRecordSize, through: 0, by: -1).first(where: { tail.int($0) == endRecordSignature }) else { return nil }
        let directorySize = tail.uint(end + 12)
        let directoryOffset = tail.uint(end + 16)
        if directorySize > Int64(Int32.max) { return nil }
        guard let directory = source.read(directoryOffset, Int(directorySize)) else { return nil }
        var entries: [String: Entry] = [:]
        var at = 0
        while at + centralHeaderSize <= directory.count && directory.int(at) == centralHeaderSignature {
            let nameLength = directory.short(at + 28)
            let extraLength = directory.short(at + 30)
            let commentLength = directory.short(at + 32)
            if at + centralHeaderSize + nameLength > directory.count { break }
            let name = String(decoding: directory[(at + centralHeaderSize)..<(at + centralHeaderSize + nameLength)], as: UTF8.self)
            let compressed = directory.uint(at + 20)
            let size = directory.uint(at + 24)
            // ZIP64 sizes stand in an extra field this reader does not follow.
            if compressed <= Int64(Int32.max) && size <= Int64(Int32.max) {
                entries[name] = Entry(method: directory.short(at + 10), compressedSize: Int(compressed), size: Int(size), localHeader: directory.uint(at + 42))
            }
            at += centralHeaderSize + nameLength + extraLength + commentLength
        }
        return ZipDirectory(source, entries)
    }

    // Inflater(true): raw DEFLATE, which is Compression's COMPRESSION_ZLIB.
    private static func inflate(_ data: [UInt8], _ size: Int) -> Data? {
        if size == 0 { return Data() }
        if data.isEmpty { return nil }
        var out = Data(count: size)
        let filled = out.withUnsafeMutableBytes { output in
            data.withUnsafeBufferPointer { input in
                compression_decode_buffer(
                    output.bindMemory(to: UInt8.self).baseAddress!, size, input.baseAddress!, data.count, nil, COMPRESSION_ZLIB
                )
            }
        }
        return filled == size ? out : nil
    }

    private static let stored = 0
    private static let deflated = 8
    private static let localHeaderSignature: Int32 = 0x0403_4b50
    private static let centralHeaderSignature: Int32 = 0x0201_4b50
    private static let endRecordSignature: Int32 = 0x0605_4b50
    private static let localHeaderSize = 30
    private static let centralHeaderSize = 46
    private static let endRecordSize = 22
    private static let maxComment = 0xFFFF
}

// Kotlin keeps these in ZipDirectory's companion object, which a Swift extension cannot be declared in.
private extension Array where Element == UInt8 {
    func int(_ at: Int) -> Int32 { Int32(bitPattern: UInt32(self[at]) | UInt32(self[at + 1]) << 8 | UInt32(self[at + 2]) << 16 | UInt32(self[at + 3]) << 24) }

    func uint(_ at: Int) -> Int64 { Int64(UInt32(bitPattern: int(at))) }

    func short(_ at: Int) -> Int { Int(self[at]) | Int(self[at + 1]) << 8 }
}
