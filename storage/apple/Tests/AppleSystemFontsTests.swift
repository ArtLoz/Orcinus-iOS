import CoreText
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

    /// The system's own families, whose names begin with ".", are left out:
    /// every file listed has a font of a family the font panels show.
    @Test func theSystemsHiddenFamiliesAreLeftOut() async throws {
        let files = await AppleSystemFonts().fontFiles()

        let hidden = files.filter { file in
            let faces = (CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: file) as CFURL) as? [CTFontDescriptor]) ?? []
            let families = faces.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }
            return !families.isEmpty && families.allSatisfy { $0.hasPrefix(".") }
        }
        #expect(hidden.isEmpty, "Files of hidden families only: \(hidden)")
        #expect(AppleSystemFonts.isHidden(".Al Nile PUA"))
        #expect(!AppleSystemFonts.isHidden("Helvetica"))
    }
}
