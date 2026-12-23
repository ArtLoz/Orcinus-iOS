// iOS: java.util.zip.ZipFile, which the Android version's AppArchiveFiles
// reads archives with.

import Compression
import Foundation
import StorageAPI

/// java.util.zip.ZipException: an archive that cannot be read, or an entry that cannot be unzipped.
struct ZipException: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// A ZIP archive as java.util.zip.ZipFile of Android 14 reads it: the entries
/// its central directory lists, with ZIP64's sizes and offsets, past a stub
/// before the archive, and the entries' data, stored or deflated. An archive
/// that ZipFile refuses to open is refused alike: one with an encrypted entry,
/// one with a compression other than those two, one whose names are no UTF-8,
/// and one with a name that leads out of the folder it is unzipped into, ".."
/// among its names or a path from the root (Android 14's ZipPathValidator).
final class ZipArchive: ZipFile {
    /// An entry of the central directory.
    struct Entry: ZipEntry {
        let name: String
        /// The unzipped size.
        let size: Int64
        let compressedSize: Int64
        let method: UInt16
        let localHeaderOffset: Int64

        var isDirectory: Bool { name.hasSuffix("/") }
    }

    let entries: [Entry]
    private let handle: FileHandle
    /// Where the archive begins in the file, after a stub (a self-extracting archive's program).
    private let start: Int64

    init(_ file: File) throws {
        handle = try FileHandle(forReadingFrom: file.url)
        do {
            (entries, start) = try Self.centralDirectory(of: handle)
        } catch {
            try? handle.close()
            throw error
        }
    }

    deinit {
        try? handle.close()
    }

    /// getInputStream(entry) copied into [output]: a stored entry's bytes, or a
    /// deflated entry inflated. A stored entry the file ends in the middle of
    /// ends there, as Java's does.
    func copy(_ entry: Entry, to output: FileHandle) throws {
        let header = try Self.read(handle, at: start + entry.localHeaderOffset, count: Self.localHeaderSize)
        if header.count != Self.localHeaderSize { throw ZipException("ZipFile error reading zip file") }
        if header.uint32(at: 0) != Self.localSignature { throw ZipException("ZipFile invalid LOC header (bad signature)") }
        let data = start + entry.localHeaderOffset + Int64(Self.localHeaderSize) + Int64(header.uint16(at: 26)) + Int64(header.uint16(at: 28))
        try handle.seek(toOffset: UInt64(data))
        switch entry.method {
        case Self.stored:
            var remaining = entry.compressedSize
            while remaining > 0, let chunk = try handle.read(upToCount: Int(min(Int64(copyBufferSize), remaining))), !chunk.isEmpty {
                try output.write(contentsOf: chunk)
                remaining -= Int64(chunk.count)
            }
        case Self.deflated:
            try inflate(entry.compressedSize, into: output)
        default:
            throw ZipException("invalid compression method")
        }
    }

    /// Raw DEFLATE (Compression's COMPRESSION_ZLIB) of [compressedSize] bytes from the handle's offset.
    private func inflate(_ compressedSize: Int64, into output: FileHandle) throws {
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw ZipException("Invalid ZLIB data format")
        }
        defer { compression_stream_destroy(stream) }
        let input = UnsafeMutablePointer<UInt8>.allocate(capacity: copyBufferSize)
        defer { input.deallocate() }
        let inflated = UnsafeMutablePointer<UInt8>.allocate(capacity: copyBufferSize)
        defer { inflated.deallocate() }

        var remaining = compressedSize
        var endOfInput = false
        var stalled = false
        stream.pointee.src_ptr = UnsafePointer(input)
        stream.pointee.src_size = 0
        stream.pointee.dst_ptr = inflated
        stream.pointee.dst_size = copyBufferSize
        while true {
            if stream.pointee.src_size == 0 && !endOfInput {
                let chunk = remaining > 0 ? try handle.read(upToCount: Int(min(Int64(copyBufferSize), remaining))) ?? Data() : Data()
                if chunk.isEmpty {
                    endOfInput = true
                } else {
                    chunk.copyBytes(to: input, count: chunk.count)
                    remaining -= Int64(chunk.count)
                    stream.pointee.src_ptr = UnsafePointer(input)
                    stream.pointee.src_size = chunk.count
                }
            }
            // The stream ends by itself with its last block, as Java's Inflater finishes. Only once
            // the entry's bytes are all in, and the stream stalls, is it told no more come: with
            // that, Compression reports a stream cut short as damaged, which Java tells apart.
            let finalize = stalled && endOfInput && stream.pointee.src_size == 0
            let status = compression_stream_process(stream, finalize ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0)
            if status == COMPRESSION_STATUS_ERROR {
                throw ZipException(finalize ? "Unexpected end of ZLIB input stream" : "Invalid ZLIB data format")
            }
            let produced = copyBufferSize - stream.pointee.dst_size
            if produced > 0 {
                try output.write(contentsOf: Data(bytes: inflated, count: produced))
                stream.pointee.dst_ptr = inflated
                stream.pointee.dst_size = copyBufferSize
            }
            if status == COMPRESSION_STATUS_END { return }
            // The entry's bytes end before its stream does.
            if endOfInput && stream.pointee.src_size == 0 && produced == 0 {
                if finalize { throw ZipException("Unexpected end of ZLIB input stream") }
                stalled = true
            } else {
                stalled = false
            }
        }
    }

    // MARK: The central directory

    /// The entries and where the archive begins: ZipFile.Source's findEND() and initCEN().
    private static func centralDirectory(of handle: FileHandle) throws -> ([Entry], Int64) {
        let end = try findEnd(handle)
        let centralPosition = end.position - end.centralSize
        let start = centralPosition - end.centralOffset
        if start < 0 { throw ZipException("invalid END header (bad central directory offset)") }
        let central = try read(handle, at: centralPosition, count: Int(end.centralSize))
        if central.count != Int(end.centralSize) { throw ZipException("read CEN tables failed") }

        var entries: [Entry] = []
        var position = 0
        while position + centralHeaderSize <= central.count {
            if central.uint32(at: position) != centralSignature { throw ZipException("invalid CEN header (bad signature)") }
            let flags = central.uint16(at: position + 8)
            let method = central.uint16(at: position + 10)
            if flags & 1 != 0 { throw ZipException("invalid CEN header (encrypted entry)") }
            if method != stored && method != deflated { throw ZipException("invalid CEN header (bad compression method: \(method))") }
            let nameLength = Int(central.uint16(at: position + 28))
            let extraLength = Int(central.uint16(at: position + 30))
            let commentLength = Int(central.uint16(at: position + 32))
            let namePosition = position + centralHeaderSize
            if namePosition + nameLength + extraLength + commentLength > central.count { throw ZipException("invalid CEN header (bad header size)") }
            guard let name = String(validating: central[namePosition..<namePosition + nameLength], as: UTF8.self) else {
                throw ZipException("invalid CEN header (bad entry name)")
            }
            try validatePath(name)

            var compressedSize = Int64(central.uint32(at: position + 20))
            var size = Int64(central.uint32(at: position + 24))
            var localHeaderOffset = Int64(central.uint32(at: position + 42))
            // ZIP64's extra field holds, in this order, the values the header has no room for.
            var extra = namePosition + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let tag = central.uint16(at: extra)
                let fieldSize = Int(central.uint16(at: extra + 2))
                extra += 4
                if extra + fieldSize > extraEnd { break }
                if tag == zip64ExtraTag {
                    var field = extra
                    let fieldEnd = extra + fieldSize
                    if size == zip64Magic, field + 8 <= fieldEnd {
                        size = Int64(bitPattern: central.uint64(at: field))
                        field += 8
                    }
                    if compressedSize == zip64Magic, field + 8 <= fieldEnd {
                        compressedSize = Int64(bitPattern: central.uint64(at: field))
                        field += 8
                    }
                    if localHeaderOffset == zip64Magic, field + 8 <= fieldEnd {
                        localHeaderOffset = Int64(bitPattern: central.uint64(at: field))
                    }
                    break
                }
                extra += fieldSize
            }
            entries.append(Entry(name: name, size: size, compressedSize: compressedSize, method: method, localHeaderOffset: localHeaderOffset))
            position = namePosition + nameLength + extraLength + commentLength
        }
        if position != central.count { throw ZipException("invalid CEN header (bad header size)") }
        return (entries, start)
    }

    /// The end of central directory record: where it is, and the size and offset of the central directory;
    /// ZIP64's when the archive has its records.
    private static func findEnd(_ handle: FileHandle) throws -> (position: Int64, centralSize: Int64, centralOffset: Int64) {
        let length = Int64(try handle.seekToEnd())
        let tailStart = max(0, length - Int64(endHeaderSize) - 0xFFFF)
        let tail = try read(handle, at: tailStart, count: Int(length - tailStart))
        var index = tail.count - endHeaderSize
        while index >= 0 {
            defer { index -= 1 }
            guard tail.uint32(at: index) == endSignature else { continue }
            let position = tailStart + Int64(index)
            var centralSize = Int64(tail.uint32(at: index + 12))
            var centralOffset = Int64(tail.uint32(at: index + 16))
            let total = Int64(tail.uint16(at: index + 10))
            let commentLength = Int64(tail.uint16(at: index + 20))
            if position + Int64(endHeaderSize) + commentLength != length {
                // A comment of another length, or bytes after the archive: the signature counts
                // only when the central directory and the first entry are where it says.
                let central = position - centralSize
                let first = central - centralOffset
                guard central >= 0, first >= 0,
                      (try? read(handle, at: central, count: 4))?.uint32OrNil(at: 0) == centralSignature,
                      (try? read(handle, at: first, count: 4))?.uint32OrNil(at: 0) == localSignature
                else { continue }
            }
            // A ZIP64 end record is always allowed.
            var endPosition = position
            if position >= Int64(zip64LocatorSize),
               let locator = try? read(handle, at: position - Int64(zip64LocatorSize), count: zip64LocatorSize),
               locator.uint32OrNil(at: 0) == zip64LocatorSignature {
                let end64Position = Int64(bitPattern: locator.uint64(at: 8))
                if end64Position >= 0, let end64 = try? read(handle, at: end64Position, count: zip64EndSize),
                   end64.count == zip64EndSize, end64.uint32(at: 0) == zip64EndSignature {
                    let total64 = Int64(bitPattern: end64.uint64(at: 32))
                    let centralSize64 = Int64(bitPattern: end64.uint64(at: 40))
                    let centralOffset64 = Int64(bitPattern: end64.uint64(at: 48))
                    let agrees = (centralSize64 == centralSize || centralSize == zip64Magic)
                        && (centralOffset64 == centralOffset || centralOffset == zip64Magic)
                        && (total64 == total || total == Int64(UInt16.max))
                    if agrees {
                        centralSize = centralSize64
                        centralOffset = centralOffset64
                        endPosition = end64Position
                    }
                }
            }
            return (endPosition, centralSize, centralOffset)
        }
        throw ZipException("zip END header not found")
    }

    /// Android 14's ZipPathValidator: no name from the root, and no ".." among the names of the path.
    private static func validatePath(_ name: String) throws {
        if name.hasPrefix("/") || name.split(separator: "/").contains("..") {
            throw ZipException("Invalid zip entry path: \(name)")
        }
    }

    private static func read(_ handle: FileHandle, at offset: Int64, count: Int) throws -> [UInt8] {
        if offset < 0 || count < 0 { throw ZipException("ZipFile error reading zip file") }
        try handle.seek(toOffset: UInt64(offset))
        return Array(try handle.read(upToCount: count) ?? Data())
    }

    private static let stored: UInt16 = 0
    private static let deflated: UInt16 = 8
    private static let localSignature: UInt32 = 0x0403_4B50
    private static let centralSignature: UInt32 = 0x0201_4B50
    private static let endSignature: UInt32 = 0x0605_4B50
    private static let zip64EndSignature: UInt32 = 0x0606_4B50
    private static let zip64LocatorSignature: UInt32 = 0x0706_4B50
    private static let zip64ExtraTag: UInt16 = 0x0001
    /// A size or offset of ZIP64's extra field.
    private static let zip64Magic = Int64(UInt32.max)
    private static let localHeaderSize = 30
    private static let centralHeaderSize = 46
    private static let endHeaderSize = 22
    private static let zip64LocatorSize = 20
    private static let zip64EndSize = 56
}

private extension Array where Element == UInt8 {
    func uint16(at index: Int) -> UInt16 {
        UInt16(self[index]) | UInt16(self[index + 1]) << 8
    }

    func uint32(at index: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(self[index + $1]) << (8 * $1) }
    }

    func uint32OrNil(at index: Int) -> UInt32? {
        index + 4 <= count ? uint32(at: index) : nil
    }

    func uint64(at index: Int) -> UInt64 {
        (0..<8).reduce(0) { $0 | UInt64(self[index + $1]) << (8 * $1) }
    }
}
