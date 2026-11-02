// Port of :storage:android AndroidSystemFonts.kt of the Android version.

import CoreText
import Foundation
import StorageAPI

/// Core Text's fonts: the files of the fonts the system has, as
/// android.graphics.fonts.SystemFonts gives them. iOS lists the fonts of every
/// family, and a font's descriptor names its file (kCTFontURLAttribute); a font
/// without a file is left out. The Mac lists the files themselves.
///
/// iOS: the system's own families, whose names begin with "." (the fonts of its
/// interface, such as ".Al Nile PUA" or ".Apple Color Emoji UI"), are left out,
/// as Apple's font panels leave them out; Android's system fonts have none such.
/// They came first in the text tool's list by their names, and the first of
/// them, which has no Latin letters, became its first font. The Mac's list of
/// files has none of them.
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
        let families = ((CTFontManagerCopyAvailableFontFamilyNames() as? [String]) ?? []).filter { !isHidden($0) }
        return families.flatMap { family -> [URL] in
            let attributes = [kCTFontFamilyNameAttribute: family] as CFDictionary
            let descriptor = CTFontDescriptorCreateWithAttributes(attributes)
            let faces = (CTFontDescriptorCreateMatchingFontDescriptors(descriptor, nil) as? [CTFontDescriptor]) ?? []
            return faces.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontURLAttribute) as? URL }
        }
        #endif
    }

    /// A family of the system's own, which its font panels do not show.
    static func isHidden(_ family: String) -> Bool {
        family.hasPrefix(".")
    }
}
