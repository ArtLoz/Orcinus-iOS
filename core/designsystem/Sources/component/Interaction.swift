import SwiftUI

/// A tap without the system's highlight, which OrcaSlicer's controls never show:
/// they answer with their own colours, the same way its buttons and fields do.
/// The Android version's Modifier.orcaClickable.
///
/// The press still reaches the label: a part of it that ripples, as Compose's
/// Modifier.indication(interactionSource, ripple()) under a clickable whose
/// indication is null, takes indication(_:in:).
public struct OrcaPlainButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .orcaHoverEffect(Rectangle())
            .environment(\.orcaPressed, configuration.isPressed)
    }
}

extension ButtonStyle where Self == OrcaPlainButtonStyle {
    public static var orcaPlain: OrcaPlainButtonStyle { OrcaPlainButtonStyle() }
}

/// Compose's Modifier.clickable() with its indication, Material's ripple in the
/// theme's ripple colour: the label ripples in `shape`, as
/// `Modifier.clip(shape).clickable()` does, the label's bounds by default. An
/// unbounded ripple, such as iconClickable's, is a circle of its radius about
/// the label's centre instead. A nil ripple is Compose's `indication = null`,
/// as orcaPlain, for a label that draws the ripple on a part of it.
///
/// Not for a Menu: a menu hands its button style to its items too, whose
/// picks this style loses. A menu's label ripples with indication(_:in:)
/// under orcaPlain.
public struct OrcaClickableButtonStyle: ButtonStyle {
    private let ripple: OrcaRipple?
    private let shape: AnyShape

    public init(_ ripple: OrcaRipple? = OrcaRipple(), in shape: some Shape = Rectangle()) {
        self.ripple = ripple
        self.shape = AnyShape(shape)
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .modifier(RippleIndication(ripple: ripple, shape: shape))
            .orcaHoverEffect(ripple?.bounded == false ? AnyShape(Circle()) : shape)
            .environment(\.orcaPressed, configuration.isPressed)
    }
}

extension ButtonStyle where Self == OrcaClickableButtonStyle {
    /// Compose's Modifier.clickable(): the label ripples over its bounds.
    public static var clickable: OrcaClickableButtonStyle { OrcaClickableButtonStyle() }

    /// Compose's Modifier.clip(shape).clickable(): the label ripples in `shape`.
    public static func clickable(in shape: some Shape) -> OrcaClickableButtonStyle {
        OrcaClickableButtonStyle(in: shape)
    }

    /// A tap on an icon with no button drawn around it: it ripples in a circle about
    /// the icon, as Material's icon buttons do, not over the rectangle that takes the tap.
    /// The Android version's Modifier.iconClickable.
    public static var iconClickable: OrcaClickableButtonStyle { OrcaClickableButtonStyle(iconRipple) }
}

private let iconRipple = OrcaRipple(bounded: false, radius: 16)

/// Compose's ripple(bounded, radius): Material 3's pressed state layer, the
/// ripple colour at 10 %, which spreads from the middle of what is pressed,
/// fades in as the finger lands and out once it lifts. A bounded ripple fills
/// the shape it is drawn in; an unbounded one is a circle of `radius` about
/// the middle, past the bounds. Without a radius it reaches the corners.
///
/// Compose spreads a bounded ripple from the finger. A button style learns that
/// the button is pressed, not where, and a gesture that tracked the finger
/// would take the touches a list or a sheet scrolls with: the ripple spreads
/// from the middle, as it does in Compose for a finger there and for an
/// unbounded ripple wherever the finger is.
public struct OrcaRipple: Hashable, Sendable {
    public var bounded: Bool
    public var radius: CGFloat?

    public init(bounded: Bool = true, radius: CGFloat? = nil) {
        self.bounded = bounded
        self.radius = radius
    }
}

extension View {
    /// Compose's Modifier.indication(interactionSource, ripple): the ripple of
    /// the press of the button whose label this view is in (orcaPlain,
    /// OrcaClickableButtonStyle without a ripple, a toggle of the design
    /// system), drawn over this view in `shape`.
    public func indication(_ ripple: OrcaRipple = OrcaRipple(), in shape: some Shape = Rectangle()) -> some View {
        modifier(RippleIndication(ripple: ripple, shape: AnyShape(shape)))
    }

    /// The same for a view whose own gesture, not a button, knows the press:
    /// `pressed` while the finger is down, as a long press's onPressingChanged
    /// or a gesture's updating say.
    public func indication(_ ripple: OrcaRipple = OrcaRipple(), in shape: some Shape = Rectangle(), pressed: Bool) -> some View {
        modifier(RippleIndication(ripple: ripple, shape: AnyShape(shape)))
            .environment(\.orcaPressed, pressed)
    }
}

extension EnvironmentValues {
    /// Whether the button whose label this is is pressed.
    @Entry var orcaPressed = false

    /// Whether every ripple shows as a finger held down shows it, spread and
    /// faded in: for previews and tests, which cannot hold a finger on a button.
    @Entry public var orcaPressPreview = false
}

/// What a ripple draws for the press of the button around it.
private struct RippleIndication: ViewModifier {
    let ripple: OrcaRipple?
    let shape: AnyShape
    @Environment(\.orcaPressed) private var pressed
    @Environment(\.orcaPressPreview) private var preview
    @Environment(\.orcaTheme) private var theme
    @State private var press: RipplePress?
    /// The held press whose ripple has spread: nothing moves until it lifts.
    @State private var settled: RipplePress?

    func body(content: Content) -> some View {
        if let ripple {
            content
                .overlay {
                    // OrcinusTheme's RippleConfiguration: the text colour shows on
                    // both themes, as Material's own onSurface ripple does.
                    if preview {
                        RippleLayer(ripple: ripple, shape: shape, color: theme.colors.text, alpha: 1, spread: 1)
                    } else if let press {
                        TimelineView(.animation(paused: press == settled)) { context in
                            RippleLayer(
                                ripple: ripple,
                                shape: shape,
                                color: theme.colors.text,
                                alpha: press.alpha(at: context.date),
                                spread: press.spread(at: context.date)
                            )
                        }
                    }
                }
                .onChange(of: pressed) { _, pressed in
                    if pressed {
                        let held = RipplePress(pressedAt: .now)
                        press = held
                        // Spread, it stays as it is while the finger is down.
                        Task {
                            try? await Task.sleep(for: .seconds(RipplePress.spreadDuration))
                            if press == held { settled = held }
                        }
                    } else if var lifted = press, lifted.releasedAt == nil {
                        lifted.releasedAt = .now
                        press = lifted
                        Task {
                            try? await Task.sleep(for: .seconds(max(lifted.end.timeIntervalSinceNow, 0)))
                            if press == lifted { press = nil }
                        }
                    }
                }
        } else {
            content
        }
    }
}

/// One press's ripple, timed as Compose's RippleAnimation: it fades in over
/// 75 ms and spreads over 225 ms from the touch; once the finger has lifted and
/// the fade in has ended, it fades out over 150 ms.
private struct RipplePress: Equatable {
    static let fadeInDuration: TimeInterval = 0.075
    static let spreadDuration: TimeInterval = 0.225
    static let fadeOutDuration: TimeInterval = 0.15

    var pressedAt: Date
    var releasedAt: Date?

    /// When the fade out starts, once the press has lifted.
    private var fadeOutStart: Date? {
        releasedAt.map { max($0, pressedAt.addingTimeInterval(Self.fadeInDuration)) }
    }

    /// When the ripple is gone, once the press has lifted.
    var end: Date {
        (fadeOutStart ?? .distantFuture).addingTimeInterval(Self.fadeOutDuration)
    }

    func alpha(at date: Date) -> Double {
        if let fadeOutStart, date >= fadeOutStart {
            return 1 - min(date.timeIntervalSince(fadeOutStart) / Self.fadeOutDuration, 1)
        }
        return min(max(date.timeIntervalSince(pressedAt) / Self.fadeInDuration, 0), 1)
    }

    /// How far the radius has gone from its start to its end: FastOutSlowInEasing.
    func spread(at date: Date) -> Double {
        let progress = min(max(date.timeIntervalSince(pressedAt) / Self.spreadDuration, 0), 1)
        return fastOutSlowIn.value(at: progress)
    }
}

/// Compose's FastOutSlowInEasing, CubicBezierEasing(0.4, 0, 0.2, 1).
private let fastOutSlowIn = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.4, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1))

/// The ripple's circle at `spread` of its way, in `color` at Material's pressed
/// alpha times `alpha`: Compose's RippleAnimation.draw(). It starts at 30 % of
/// the larger side and ends at `radius`, or a bounded one 10 points past the
/// corners.
private struct RippleLayer: View {
    let ripple: OrcaRipple
    let shape: AnyShape
    let color: Color
    let alpha: Double
    let spread: Double

    var body: some View {
        let layer = GeometryReader { geometry in
            let size = geometry.size
            let start = max(size.width, size.height) * 0.3
            let end = ripple.radius ?? ((size.width * size.width + size.height * size.height).squareRoot() / 2 + (ripple.bounded ? 10 : 0))
            let radius = start + (end - start) * spread
            Circle()
                .fill(color.opacity(pressedAlpha * alpha))
                .frame(width: radius * 2, height: radius * 2)
                .position(x: size.width / 2, y: size.height / 2)
        }
        Group {
            if ripple.bounded {
                layer.clipShape(shape)
            } else {
                layer
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Material 3's RippleDefaults.RippleAlpha: the pressed state layer's opacity.
private let pressedAlpha = 0.1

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
/// reads as mixed too (Toggle(sources:isOn:)). The label ripples as `ripple` in
/// `shape` says, the indication of toggleable; nil is `indication = null`.
struct OrcaToggle<Label: View>: View {
    let isOn: Bool?
    let ripple: OrcaRipple?
    let shape: AnyShape
    let onToggle: () -> Void
    let label: Label

    init(
        isOn: Bool?,
        ripple: OrcaRipple? = OrcaRipple(),
        in shape: some Shape = Rectangle(),
        onToggle: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.isOn = isOn
        self.ripple = ripple
        self.shape = AnyShape(shape)
        self.onToggle = onToggle
        self.label = label()
    }

    var body: some View {
        Toggle(sources: sources, isOn: \.self) { label }
            .toggleStyle(OrcaToggleStyle(ripple: ripple, shape: shape))
    }

    private var sources: [Binding<Bool>] {
        let state = Binding(get: { isOn ?? true }, set: { _ in onToggle() })
        // A second source that stays off makes the toggle mixed.
        return isOn == nil ? [state, .constant(false)] : [state]
    }
}

/// A toggle drawn by its label alone, without the system's switch or highlight:
/// a button, whose press ripples.
private struct OrcaToggleStyle: ToggleStyle {
    let ripple: OrcaRipple?
    let shape: AnyShape

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(OrcaClickableButtonStyle(ripple, in: shape))
    }
}

extension Animation {
    /// Compose's spring(), which animate*AsState uses by default: no bounce,
    /// stiffness Spring.StiffnessMedium.
    static let composeSpring = Animation.interpolatingSpring(mass: 1, stiffness: 1500, damping: 2 * 1500.0.squareRoot())
}
