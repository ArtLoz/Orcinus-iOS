import SwiftUI

/// A tap without the system's highlight, which OrcaSlicer's controls never show:
/// they answer with their own colours, the same way its buttons and fields do.
/// The Android version's Modifier.orcaClickable.
public struct OrcaPlainButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .orcaHoverEffect(Rectangle())
    }
}

extension ButtonStyle where Self == OrcaPlainButtonStyle {
    public static var orcaPlain: OrcaPlainButtonStyle { OrcaPlainButtonStyle() }
}

extension View {
    /// iOS: iPadOS's highlight of the control the pointer is over, in `shape`,
    /// as the system's own buttons show it. OrcaSlicer's controls answer a
    /// mouse with their hovered colours on the desktop; the Android version's
    /// show no hover, as Compose's clickable without an indication shows none.
    public func orcaHoverEffect(_ shape: some Shape) -> some View {
        #if os(iOS)
        self.contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight)
        #else
        self
        #endif
    }
}

extension View {
    /// Compose's minimumInteractiveComponentSize(): the touch target grows to
    /// the minimum around a control drawn smaller, which stays centred in it.
    public func orcaMinimumTouchTarget() -> some View {
        modifier(MinimumTouchTarget())
    }
}

extension EnvironmentValues {
    /// Whether orcaMinimumTouchTarget() grows a control to the minimum touch
    /// target: false is Compose's LocalMinimumInteractiveComponentSize set to
    /// Dp.Unspecified, for a control in a row that takes the tap itself.
    @Entry public var orcaMinimumTouchTarget = true
}

private struct MinimumTouchTarget: ViewModifier {
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaMinimumTouchTarget) private var enforced

    func body(content: Content) -> some View {
        if enforced {
            content
                .frame(minWidth: theme.dimensions.minimumTouchTarget, minHeight: theme.dimensions.minimumTouchTarget)
                .contentShape(Rectangle())
        } else {
            content
        }
    }
}

/// Compose's toggleable and triStateToggleable for the controls drawn here (the
/// check box, the switch, a line of the legend): a SwiftUI Toggle, so VoiceOver
/// reads its state, around `label` as the control draws it. A tap, or
/// VoiceOver's activation, calls `onToggle`, which decides the new state as the
/// Android version's callbacks do. A nil `isOn` is the mixed state, which iOS
/// reads as mixed too (Toggle(sources:isOn:)).
struct OrcaToggle<Label: View>: View {
    let isOn: Bool?
    let onToggle: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Toggle(sources: sources, isOn: \.self) { label }
            .toggleStyle(OrcaToggleStyle())
    }

    private var sources: [Binding<Bool>] {
        let state = Binding(get: { isOn ?? true }, set: { _ in onToggle() })
        // A second source that stays off makes the toggle mixed.
        return isOn == nil ? [state, .constant(false)] : [state]
    }
}

/// A toggle drawn by its label alone, without the system's switch or highlight.
private struct OrcaToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .onTapGesture {
                if enabled { configuration.isOn.toggle() }
            }
    }
}

extension Animation {
    /// Compose's spring(), which animate*AsState uses by default: no bounce,
    /// stiffness Spring.StiffnessMedium.
    static let composeSpring = Animation.interpolatingSpring(mass: 1, stiffness: 1500, damping: 2 * 1500.0.squareRoot())
}
