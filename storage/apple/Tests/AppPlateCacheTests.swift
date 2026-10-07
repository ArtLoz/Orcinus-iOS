import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppPlateCacheTests {
    private func plate(_ sandbox: Sandbox) throws -> PlateDescription {
        let bed = try sandbox.file(sandbox.directories.noBackup, "scene/plate/bed.mesh", "mesh")
        let texture = try sandbox.file(sandbox.directories.noBackup, "scene/plate/bed.png", "png")
        return PlateDescription(
            geometry: PlateGeometry(
                printableArea: [Point2(x: 0, y: 0), Point2(x: 256, y: 0), Point2(x: 256, y: 256), Point2(x: 0, y: 256)],
                printableHeight: 250.5,
                plateTriangles: [Point2(x: 0, y: 0), Point2(x: 256, y: 0), Point2(x: 256, y: 256)],
                excludeTriangles: [],
                thinGridLines: [Point2(x: 10, y: 0), Point2(x: 10, y: 256)],
                boldGridLines: [Point2(x: 50, y: 0), Point2(x: -0.25, y: .greatestFiniteMagnitude)],
                bedModel: ScenePath(bed.path(percentEncoded: false)),
                bedTexture: ScenePath(texture.path(percentEncoded: false))
            ),
            filamentColor: ColorRgba(red: 0.1, green: 0.25, blue: 1, alpha: 0.5)
        )
    }

    private func cacheFile(_ sandbox: Sandbox) -> URL {
        sandbox.directories.noBackup.appending(path: "scene/plate.cache")
    }

    @Test func thePlateComesBackAsItWasWritten() throws {
        let sandbox = try Sandbox()
        let cache = AppPlateCache(directories: sandbox.directories)
        let description = try plate(sandbox)
        #expect(cache.read() == nil)

        cache.write(printer: "Bambu Lab X1 Carbon 0.4 nozzle", description: description)

        #expect(cache.read() == CachedPlate(printer: "Bambu Lab X1 Carbon 0.4 nozzle", description: description))
        #expect(exists(cacheFile(sandbox)))
    }

    @Test func theFileIsWhatAndroidsDataOutputStreamWrites() throws {
        let sandbox = try Sandbox()
        let cache = AppPlateCache(directories: sandbox.directories)
        var description = try plate(sandbox)
        description.geometry = PlateGeometry(
            printableArea: [Point2(x: 1, y: -2)],
            printableHeight: 0.5,
            plateTriangles: [],
            excludeTriangles: [],
            thinGridLines: [],
            boldGridLines: [],
            bedModel: nil,
            bedTexture: nil
        )
        description.filamentColor = ColorRgba(red: 1, green: 0, blue: 0.5, alpha: 1)

        // Modified UTF-8: U+0000 in two bytes, U+1F600 as its two UTF-16 halves of three bytes each.
        cache.write(printer: "A\u{0}😀", description: description)

        var expected: [UInt8] = [0x4F, 0x52, 0x50, 0x4C, 0, 0, 0, 1]
        // The printer.
        expected += [0, 9, 0x41, 0xC0, 0x80, 0xED, 0xA0, 0xBD, 0xED, 0xB8, 0x80]
        // The printable area, then its height.
        expected += [0, 0, 0, 1, 0x3F, 0xF0, 0, 0, 0, 0, 0, 0, 0xC0, 0, 0, 0, 0, 0, 0, 0]
        expected += [0x3F, 0xE0, 0, 0, 0, 0, 0, 0]
        // No triangles, no lines, no bed model or texture.
        expected += [UInt8](repeating: 0, count: 16 + 4)
        // The filament's colour.
        expected += [0x3F, 0x80, 0, 0, 0, 0, 0, 0, 0x3F, 0, 0, 0, 0x3F, 0x80, 0, 0]
        #expect(Array(try Data(contentsOf: cacheFile(sandbox))) == expected)
        #expect(cache.read()?.printer == "A\u{0}😀")
    }

    @Test func aPlateWhoseBedFilesAreGoneIsIgnored() throws {
        let sandbox = try Sandbox()
        let cache = AppPlateCache(directories: sandbox.directories)
        let description = try plate(sandbox)
        cache.write(printer: "Printer", description: description)

        try FileManager.default.removeItem(atPath: try #require(description.geometry.bedTexture).value)

        #expect(cache.read() == nil)
    }

    @Test func aFileOfAnotherVersionOrCutShortIsIgnored() throws {
        let sandbox = try Sandbox()
        let cache = AppPlateCache(directories: sandbox.directories)
        cache.write(printer: "Printer", description: try plate(sandbox))
        let written = try Data(contentsOf: cacheFile(sandbox))

        var otherVersion = written
        otherVersion[7] = 2
        try otherVersion.write(to: cacheFile(sandbox))
        #expect(cache.read() == nil)

        try written.prefix(written.count - 3).write(to: cacheFile(sandbox))
        #expect(cache.read() == nil)

        var tooManyPoints = written
        tooManyPoints.replaceSubrange(17..<21, with: [0x7F, 0, 0, 0])
        try tooManyPoints.write(to: cacheFile(sandbox))
        #expect(cache.read() == nil)
    }

    @Test func clearingRemovesThePlate() throws {
        let sandbox = try Sandbox()
        let cache = AppPlateCache(directories: sandbox.directories)
        cache.write(printer: "Printer", description: try plate(sandbox))

        cache.clear()

        #expect(!exists(cacheFile(sandbox)))
        #expect(cache.read() == nil)
    }

    @Test func whatTheFileHasNoRoomForComesBackAsItsDefault() throws {
        let sandbox = try Sandbox()
        let cache = AppPlateCache(directories: sandbox.directories)
        var description = try plate(sandbox)
        let written = description
        description.hotendModel = ScenePath("/hotend.mesh")
        description.geometry.buildVolumeShape = .circle
        description.geometry.circle = PlateCircle(center: Point2(x: 100, y: 100), radius: 100)
        description.geometry.defaultBed = true

        cache.write(printer: "Printer", description: description)

        // As Android's: the engine's next description replaces this one.
        #expect(cache.read() == CachedPlate(printer: "Printer", description: written))
    }
}
