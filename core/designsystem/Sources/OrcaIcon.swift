import SwiftUI

/// OrcaSlicer's icons, by the names OrcaSlicer gives them, light and dark as
/// it draws them (core/designsystem/Resources/OrcaIcons.xcassets, from
/// scripts/generate-orca-icons.py).
public enum OrcaIcon {
    private static let shipped = Set(names)

    /// The icon named `name` in OrcaSlicer, for icons OrcaSlicer's data names:
    /// the Android version's orcaIcon(name); nil for one the app does not ship.
    public static func image(_ name: String) -> Image? {
        shipped.contains(name) ? Image("orca/\(name)", bundle: .module) : nil
    }

    /// The icon, as R.drawable.orca_<name>.
    public static func image(_ icon: OrcaIconName) -> Image {
        Image("orca/\(icon.rawValue)", bundle: .module)
    }

    /// A PNG picture of OrcaSlicer, as R.drawable.orca_<name>.
    public static func picture(_ picture: OrcaPictureName) -> Image {
        Image("orca/\(picture.rawValue)", bundle: .module)
    }
}

/// An OrcaSlicer icon in a square: in its own colours as Compose's Image of it,
/// or in one colour as Compose's Icon with a tint. It is decorative; the
/// control around it names it.
public struct OrcaIconView: View {
    private let image: Image
    private let tint: Color?
    private let size: CGFloat

    public init(_ icon: OrcaIconName, tint: Color? = nil, size: CGFloat = 20) {
        self.init(image: OrcaIcon.image(icon), tint: tint, size: size)
    }

    public init(image: Image, tint: Color? = nil, size: CGFloat = 20) {
        self.image = image
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        image
            .renderingMode(tint == nil ? .original : .template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(tint ?? .primary)
            .accessibilityHidden(true)
    }
}
