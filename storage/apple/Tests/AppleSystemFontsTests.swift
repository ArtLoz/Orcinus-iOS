import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppleSystemFontsTests {
    @Test func theSystemsFontFilesComeOnceEachInOrder() async throws {
        let fonts: SystemFonts = AppleSystemFonts().port

        let files = await fonts()

        #expect(!files.isEmpty)
        #expect(Set(files).count == files.count)
        #expect(files == files.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) })
        #expect(files.allSatisfy { $0.hasPrefix("/") && exists($0) })
    }
}
