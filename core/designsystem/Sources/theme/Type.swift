import CoreText
import SwiftUI

/// The UI font: Inter, cut down to Latin and Cyrillic by scripts/subset-fonts.sh.
/// It stands in for OrcaSlicer's HarmonyOS Sans SC, whose license does not allow
/// a subset or a free software release.
public enum OrcaSans {
    /// The PostScript names of the two cuts the package ships.
    public static let regular = "Inter-Regular"
    public static let bold = "Inter-Bold"

    /// Whether the package's fonts are registered with the process; the first
    /// read registers them, as Android's res/font makes them available.
    public static let isRegistered: Bool = {
        ["inter_regular", "inter_bold"].allSatisfy { name in
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf")
                ?? Bundle.module.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            else { return false }
            var error: Unmanaged<CFError>?
            if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) { return true }
            // Registered already, by an earlier copy of the package's bundle in tests.
            let code = error?.takeRetainedValue() as Error? as NSError?
            return code?.code == CTFontManagerError.alreadyRegistered.rawValue
        }
    }()
}

private func head(_ size: CGFloat) -> Font {
    _ = OrcaSans.isRegistered
    return .custom(OrcaSans.bold, size: size)
}

private func body(_ size: CGFloat) -> Font {
    _ = OrcaSans.isRegistered
    return .custom(OrcaSans.regular, size: size)
}

/// OrcaSlicer's text styles (Widgets/Label.cpp): Head is bold, Body is regular,
/// the number is the size. Orca's point sizes map to points one to one, and
/// they follow Dynamic Type as Android's sp follow the font scale.
public struct OrcaTypography: Hashable, Sendable {
    public var head24: Font = head(24)
    public var head20: Font = head(20)
    public var head18: Font = head(18)
    public var head16: Font = head(16)
    public var head15: Font = head(15)
    public var head14: Font = head(14)
    public var head13: Font = head(13)
    public var head12: Font = head(12)
    public var head10: Font = head(10)
    public var body16: Font = body(16)
    public var body15: Font = body(15)
    public var body14: Font = body(14)
    public var body13: Font = body(13)
    public var body12: Font = body(12)
    public var body11: Font = body(11)
    public var body10: Font = body(10)
    public var body9: Font = body(9)

    public init() {}
}

let DefaultOrcaTypography = OrcaTypography()
