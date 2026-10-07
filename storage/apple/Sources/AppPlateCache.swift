// Port of :storage:android AppPlateCache.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// The last plate in one file next to the bed model and texture it points at, so
/// the 3D view shows the bed at once while the engine loads the profiles. The
/// file is written whenever the engine describes the plate, and read only until
/// that answer arrives; a file of another format version, or one that points at
/// files that are gone, is ignored.
///
/// The file is Android's: java.io.DataOutputStream's big-endian numbers and modified UTF-8.
public final class AppPlateCache: PlateCache {
    private let file: File

    public init(directories: AppDirectories) {
        file = File(File(directories.noBackup, "scene"), "plate.cache")
    }

    public func read() -> CachedPlate? {
        do {
            guard file.exists() else { return nil }
            var stream = DataInputStream(try Data(contentsOf: file.url))
            return try readPlate(&stream)
        } catch {
            logWarning(Self.tag, "Unreadable plate cache", error)
            return nil
        }
    }

    public func write(printer: String, description: PlateDescription) {
        var stream = DataOutputStream()
        var failure: Error?
        do {
            try writePlate(&stream, printer, description)
        } catch {
            failure = error
        }
        do {
            file.parentFile?.mkdirs()
            // DataOutputStream.use {}: what was written reaches the file, also when the writing stopped.
            try stream.data.write(to: file.url)
        } catch {
            failure = failure ?? error
        }
        if let failure { logWarning(Self.tag, "Cannot keep the plate", failure) }
    }

    public func clear() {
        file.delete()
    }

    private func readPlate(_ stream: inout DataInputStream) throws -> CachedPlate? {
        if try stream.readInt() != Self.magic || stream.readInt() != Self.version { return nil }
        let printer = try stream.readUTF()
        let printableArea = try readPoints(&stream)
        let printableHeight = try stream.readDouble()
        let plateTriangles = try readPoints(&stream)
        let excludeTriangles = try readPoints(&stream)
        let thinGridLines = try readPoints(&stream)
        let boldGridLines = try readPoints(&stream)
        let bedModel = try readPath(&stream)
        let bedTexture = try readPath(&stream)
        let geometry = PlateGeometry(
            printableArea: printableArea,
            printableHeight: printableHeight,
            plateTriangles: plateTriangles,
            excludeTriangles: excludeTriangles,
            thinGridLines: thinGridLines,
            boldGridLines: boldGridLines,
            bedModel: bedModel,
            bedTexture: bedTexture
        )
        let description = PlateDescription(
            geometry: geometry,
            filamentColor: ColorRgba(red: try stream.readFloat(), green: try stream.readFloat(), blue: try stream.readFloat(), alpha: try stream.readFloat())
        )
        // The bed model and texture are files of their own; without them the
        // view would draw a plate with holes in it.
        if geometry.bedModel.map(exists) == false || geometry.bedTexture.map(exists) == false { return nil }
        return CachedPlate(printer: printer, description: description)
    }

    private func writePlate(_ stream: inout DataOutputStream, _ printer: String, _ description: PlateDescription) throws {
        stream.writeInt(Self.magic)
        stream.writeInt(Self.version)
        try stream.writeUTF(printer)
        let geometry = description.geometry
        writePoints(&stream, geometry.printableArea)
        stream.writeDouble(geometry.printableHeight)
        writePoints(&stream, geometry.plateTriangles)
        writePoints(&stream, geometry.excludeTriangles)
        writePoints(&stream, geometry.thinGridLines)
        writePoints(&stream, geometry.boldGridLines)
        try writePath(&stream, geometry.bedModel)
        try writePath(&stream, geometry.bedTexture)
        let color = description.filamentColor
        stream.writeFloat(color.red)
        stream.writeFloat(color.green)
        stream.writeFloat(color.blue)
        stream.writeFloat(color.alpha)
    }

    private func readPoints(_ stream: inout DataInputStream) throws -> [Point2] {
        let count = try stream.readInt()
        if count < 0 || count > Self.maxPoints { throw IOException("Unexpected point count \(count)") }
        return try (0..<count).map { _ in Point2(x: try stream.readDouble(), y: try stream.readDouble()) }
    }

    private func writePoints(_ stream: inout DataOutputStream, _ points: [Point2]) {
        stream.writeInt(Int32(points.count))
        for point in points {
            stream.writeDouble(point.x)
            stream.writeDouble(point.y)
        }
    }

    private func readPath(_ stream: inout DataInputStream) throws -> ScenePath? {
        let path = try stream.readUTF()
        return path.isEmpty ? nil : ScenePath(path)
    }

    private func writePath(_ stream: inout DataOutputStream, _ path: ScenePath?) throws {
        try stream.writeUTF(path?.value ?? "")
    }

    private func exists(_ path: ScenePath) -> Bool { File(path.value).exists() }

    private static let tag = "AppPlateCache"

    // "ORPL"
    private static let magic: Int32 = 0x4F52_504C
    private static let version: Int32 = 1
    private static let maxPoints: Int32 = 4_000_000
}

/// java.io.DataOutputStream into memory.
struct DataOutputStream {
    var data = Data()

    mutating func writeInt(_ value: Int32) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func writeDouble(_ value: Double) {
        withUnsafeBytes(of: value.bitPattern.bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func writeFloat(_ value: Float) {
        withUnsafeBytes(of: value.bitPattern.bigEndian) { data.append(contentsOf: $0) }
    }

    /// Modified UTF-8 of the UTF-16 units, after their byte count; at most 65535 bytes.
    mutating func writeUTF(_ value: String) throws {
        var bytes: [UInt8] = []
        for unit in value.utf16 {
            switch unit {
            case 0x0001...0x007F:
                bytes.append(UInt8(unit))
            case 0x0800...:
                bytes.append(UInt8(0xE0 | (unit >> 12) & 0x0F))
                bytes.append(UInt8(0x80 | (unit >> 6) & 0x3F))
                bytes.append(UInt8(0x80 | unit & 0x3F))
            default:
                bytes.append(UInt8(0xC0 | (unit >> 6) & 0x1F))
                bytes.append(UInt8(0x80 | unit & 0x3F))
            }
        }
        if bytes.count > 65535 { throw IOException("encoded string too long: \(bytes.count) bytes") }
        withUnsafeBytes(of: UInt16(bytes.count).bigEndian) { data.append(contentsOf: $0) }
        data.append(contentsOf: bytes)
    }
}

/// java.io.DataInputStream over the bytes of a file.
struct DataInputStream {
    private let bytes: [UInt8]
    private var position = 0

    init(_ data: Data) {
        bytes = Array(data)
    }

    mutating func readInt() throws -> Int32 {
        Int32(bitPattern: UInt32(try readBigEndian(4)))
    }

    mutating func readDouble() throws -> Double {
        Double(bitPattern: try readBigEndian(8))
    }

    mutating func readFloat() throws -> Float {
        Float(bitPattern: UInt32(try readBigEndian(4)))
    }

    mutating func readUTF() throws -> String {
        let length = Int(try readBigEndian(2))
        let encoded = Array(try read(length))
        var units: [UInt16] = []
        var index = 0
        while index < encoded.count {
            let byte = UInt16(encoded[index])
            switch byte >> 4 {
            case 0...7:
                units.append(byte)
                index += 1
            case 12, 13:
                guard index + 1 < encoded.count else { throw IOException("malformed input: partial character at end") }
                let second = UInt16(encoded[index + 1])
                guard second & 0xC0 == 0x80 else { throw IOException("malformed input around byte \(index + 1)") }
                units.append((byte & 0x1F) << 6 | second & 0x3F)
                index += 2
            case 14:
                guard index + 2 < encoded.count else { throw IOException("malformed input: partial character at end") }
                let second = UInt16(encoded[index + 1])
                let third = UInt16(encoded[index + 2])
                guard second & 0xC0 == 0x80, third & 0xC0 == 0x80 else { throw IOException("malformed input around byte \(index + 2)") }
                units.append((byte & 0x0F) << 12 | (second & 0x3F) << 6 | third & 0x3F)
                index += 3
            default:
                throw IOException("malformed input around byte \(index)")
            }
        }
        return String(decoding: units, as: UTF16.self)
    }

    private mutating func read(_ count: Int) throws -> ArraySlice<UInt8> {
        guard count <= bytes.count - position else { throw IOException("end of file") }
        defer { position += count }
        return bytes[position..<position + count]
    }

    private mutating func readBigEndian(_ count: Int) throws -> UInt64 {
        try read(count).reduce(0) { $0 << 8 | UInt64($1) }
    }
}
