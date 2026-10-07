import SwiftUI

/// A tap without the system's highlight, which OrcaSlicer's controls never show:
/// they answer with their own colours, the same way its buttons and fields do.
/// The Android version's Modifier.orcaClickable.
public struct OrcaPlainButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == OrcaPlainButtonStyle {
    public static var orcaPlain: OrcaPlainButtonStyle { OrcaPlainButtonStyle() }
}

extension View {
    /// Compose's minimumInteractiveComponentSize(): the touch target grows to
    /// the minimum around a control drawn smaller, which stays centred in it.
    public func orcaMinimumTouchTarget() -> some View {
        modifier(MinimumTouchTarget())
    }
}

private struct MinimumTouchTarget: ViewModifier {
    @Environment(\.orcaTheme) private var theme

    func body(content: Content) -> some View {
        content
            .frame(minWidth: theme.dimensions.minimumTouchTarget, minHeight: theme.dimensions.minimumTouchTarget)
            .contentShape(Rectangle())
    }
}
