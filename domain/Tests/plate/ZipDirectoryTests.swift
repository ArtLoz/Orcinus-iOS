// Port of :domain plate/ZipDirectoryTest.kt of the Android version.

import Compression
@testable import Domain
import Foundation
import Testing

@Suite struct ZipDirectoryTests {
    private let picture = Data((0..<300).map { UInt8(truncatingIfNeeded: $0 * 7) })
    private let relationships = Data(
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
         <Relationship Target="/3D/3dmodel.model" Id="rel-1" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/>
         <Relationship Target="/Metadata/plate_1.png" Id="rel-2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/thumbnail"/>
         <Relationship Target="/Metadata/cover.png" Id="rel-4" Type="http://schemas.bambulab.com/package/2021/cover-thumbnail-middle"/>
        </Relationships>
        """.utf8
    )

    // As OrcaSlicer's 3MF writer lays out the package: the pictures stored, the
    // texts deflated, each entry followed by its data descriptor.
    private let archive: Data

    init() {
        archive = Self.minizArchive([
            ("[Content_Types].xml", Data("<Types/>".utf8), true),
            ("Metadata/plate_1.png", Data(repeating: 1, count: 40), false),
            ("Metadata/cover.png", picture, false),
            ("_rels/.rels", relationships, true),
        ])
    }

    @Test func zipInputStreamCannotReadAStoredEntryWithADataDescriptorWhichTheCentralDirectoryGives() throws {
        // Kotlin first shows java.util.zip.ZipInputStream failing on the archive
        // (assertFailsWith<ZipException>); Foundation has no reader of a ZIP
        // stream to show it of, so the central directory's reading alone is ported.
        let directory = try #require(ZipDirectory.of(InputStream(data: archive)))
        #expect(directory.entry("Metadata/cover.png") == picture)
        #expect(directory.entry("_rels/.rels") == relationships)
        #expect(directory.entry("3D/3dmodel.model") == nil)
    }

    @Test func theHomePageTakesTheCoverTheRelationshipsNameFromAFileReadWhereItLies() throws {
        #expect(ThreeMfThumbnail.read { InputStream(data: archive) } == picture)
        // File.createTempFile("recent", ".3mf")
        let file = URL.temporaryDirectory.appending(path: "recent\(UUID().uuidString).3mf")
        defer { try? FileManager.default.removeItem(at: file) }
        try archive.write(to: file)
        #expect(ThreeMfThumbnail.read { InputStream(url: file) } == picture)
    }

    private static func minizArchive(_ entries: [(String, Data, Bool)]) -> Data {
        var out = Data()
        var central = Data()
        for (name, data, deflate) in entries {
            let offset = out.count
            let crc = crc32(data)
            let stored = deflate ? deflated(data) : data
            let method = deflate ? 8 : 0
            let nameBytes = Data(name.utf8)
            out.append(le((0x0403_4b50, 4), (20, 2), (0x0808, 2), (method, 2), (0, 4), (0, 4), (0, 4), (0, 4), (nameBytes.count, 2), (0, 2)))
            out.append(nameBytes)
            out.append(stored)
            out.append(le((0x0807_4b50, 4), (crc, 4), (stored.count, 4), (data.count, 4)))
            central.append(
                le(
                    (0x0201_4b50, 4), (20, 2), (20, 2), (0x0808, 2), (method, 2), (0, 4), (crc, 4), (stored.count, 4),
                    (data.count, 4), (nameBytes.count, 2), (0, 2), (0, 2), (0, 2), (0, 2), (0, 4), (offset, 4)
                )
            )
            central.append(nameBytes)
        }
        let directoryOffset = out.count
        out.append(central)
        out.append(le((0x0605_4b50, 4), (0, 2), (0, 2), (entries.count, 2), (entries.count, 2), (central.count, 4), (directoryOffset, 4), (0, 2)))
        return out
    }

    /// Deflater(Deflater.DEFAULT_COMPRESSION, true): raw DEFLATE, which is Compression's COMPRESSION_ZLIB.
    private static func deflated(_ data: Data) -> Data {
        let capacity = data.count + 1024
        var out = [UInt8](repeating: 0, count: capacity)
        let written = data.withUnsafeBytes { input in
            compression_encode_buffer(&out, capacity, input.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
        }
        return Data(out.prefix(written))
    }

    /// CRC32().apply { update(data) }.value.toInt()
    private static func crc32(_ data: Data) -> Int {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = crc & 1 != 0 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
            }
        }
        return Int(Int32(bitPattern: crc ^ 0xFFFF_FFFF))
    }

    /// Kotlin's le(value, bytes) of each field, joined: the value's first bytes, little-endian.
    private static func le(_ fields: (value: Int, bytes: Int)...) -> Data {
        var data = Data()
        for (value, bytes) in fields {
            for byte in 0..<bytes {
                data.append(UInt8(truncatingIfNeeded: value >> (8 * byte)))
            }
        }
        return data
    }
}
