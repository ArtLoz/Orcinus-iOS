// Port of :storage:android AndroidSystemFonts.kt of the Android version.

import CoreText
import Foundation
import StorageAPI

/// Core Text's fonts: the files of the fonts the system has, as
/// android.graphics.fonts.SystemFonts gives them. iOS lists the fonts of every
/// family, and a font's descriptor names its file (kCTFontURLAttribute); a font
/// without a file is left out. The Mac lists the files themselves.
///
/// SystemFonts is a function: [port] is fontFiles().
public final class AppleSystemFonts: Sendable {
    public init() {}

    public func fontFiles() async -> [String] {
        var seen = Set<String>()
        return Self.fontURLs()
            .map { $0.path(percentEncoded: false) }
            .filter { seen.insert($0).inserted }
            .stableSorted { $0.precedesInUTF16($1) }
    }

    /// The port.
    public var port: SystemFonts {
        { await self.fontFiles() }
    }

    private static func fontURLs() -> [URL] {
        #if os(macOS)
        return (CTFontManagerCopyAvailableFontURLs() as? [URL]) ?? []
        #else
        let families = (CTFontManagerCopyAvailableFontFamilyNames() as? [String]) ?? []
        return families.flatMap { family -> [URL] in
            let attributes = [kCTFontFamilyNameAttribute: family] as CFDictionary
            let descriptor = CTFontDescriptorCreateWithAttributes(attributes)
            let faces = (CTFontDescriptorCreateMatchingFontDescriptors(descriptor, nil) as? [CTFontDescriptor]) ?? []
            return faces.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontURLAttribute) as? URL }
        }
        #endif
    }
}
