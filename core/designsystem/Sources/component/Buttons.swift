import SwiftUI

/// Colour sets of OrcaSlicer's buttons (btn_regular, btn_confirm, btn_alert in Widgets/Button.cpp).
public enum OrcaButtonStyle: Hashable, Sendable, CaseIterable {
    /// Neutral grey button.
    case regular

    /// Accent button for the main action, such as "Slice plate".
    case confirm

    /// Grey button that turns red while pressed, for destructive actions.
    case alert
}

/// Sizes of OrcaSlicer's button types.
public enum OrcaButtonSize: Hashable, Sendable, CaseIterable {
    case compact
    case window
    case choice
    case parameter
    case expanded
}

private struct ButtonColors {
    let background: Color
    let content: Color
}

private extension OrcaColors {
    func buttonColors(_ style: OrcaButtonStyle, enabled: Bool, pressed: Bool) -> ButtonColors {
        if !enabled { return ButtonColors(background: buttonBackground, content: textDimmed) }
        if style == .confirm { return ButtonColors(background: pressed ? accentPressed : accent, content: onAccent) }
        if style == .alert && pressed { return ButtonColors(background: alert, content: onAccent) }
        return ButtonColors(background: pressed ? buttonBackgroundPressed : buttonBackground, content: text)
    }
}

private struct ButtonMetrics {
    let minHeight: CGFloat
    let minWidth: CGFloat
    let padding: EdgeInsets
    let cornerRadius: CGFloat
}

private extension OrcaButtonSize {
    var metrics: ButtonMetrics {
        switch self {
        case .compact: ButtonMetrics(minHeight: 24, minWidth: 0, padding: EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8), cornerRadius: 8)
        case .window: ButtonMetrics(minHeight: 32, minWidth: 58, padding: EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16), cornerRadius: 16)
        case .choice: ButtonMetrics(minHeight: 32, minWidth: 100, padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12), cornerRadius: 4)
        case .parameter: ButtonMetrics(minHeight: 28, minWidth: 120, padding: EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12), cornerRadius: 4)
        case .expanded: ButtonMetrics(minHeight: 32, minWidth: 0, padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12), cornerRadius: 4)
        }
    }

    func textStyle(_ typography: OrcaTypography) -> Font {
        switch self {
        case .compact: typography.body10
        case .window: typography.body14
        default: typography.body14
        }
    }
}

/// OrcaSlicer's text button. The drawn size follows the desktop widget; the
/// touch target grows to the minimum around it.
public struct OrcaButton: View {
    private let text: String
    private let onClick: () -> Void
    private let style: OrcaButtonStyle
    private let size: OrcaButtonSize
    private let enabled: Bool
    private let icon: OrcaIconName?

    public init(
        _ text: String,
        onClick: @escaping () -> Void,
        style: OrcaButtonStyle = .confirm,
        size: OrcaButtonSize = .window,
        enabled: Bool = true,
        icon: OrcaIconName? = nil
    ) {
        self.text = text
        self.onClick = onClick
        self.style = style
        self.size = size
        self.enabled = enabled
        self.icon = icon
    }

    public var body: some View {
        Button(action: onClick) {
            HStack(spacing: 6) {
                if let icon { OrcaButtonIcon(icon: icon) }
                Text(text).lineLimit(1)
            }
        }
        .buttonStyle(OrcaButtonBody(style: style, size: size))
        .disabled(!enabled)
    }
}

/// The icon of an OrcaButton, in the colour of its text.
private struct OrcaButtonIcon: View {
    let icon: OrcaIconName

    var body: some View {
        OrcaIcon.image(icon)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }
}

private struct OrcaButtonBody: ButtonStyle {
    let style: OrcaButtonStyle
    let size: OrcaButtonSize
    @Environment(\.isEnabled) private var enabled
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors.buttonColors(style, enabled: enabled, pressed: configuration.isPressed)
        let metrics = size.metrics
        configuration.label
            .font(size.textStyle(theme.typography))
            .foregroundStyle(colors.content)
            .padding(metrics.padding)
            .frame(minWidth: metrics.minWidth, minHeight: metrics.minHeight)
            .background(colors.background, in: RoundedRectangle(cornerRadius: metrics.cornerRadius))
            .orcaMinimumTouchTarget()
    }
}

/// OrcaSlicer's 26 px icon button, used next to presets and in panels.
public struct OrcaIconButton: View {
    private let icon: OrcaIconName
    private let contentDescription: String
    private let onClick: () -> Void
    private let enabled: Bool
    private let tint: Color?

    /// `tint` nil is the theme's textSide.
    public init(
        _ icon: OrcaIconName,
        contentDescription: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true,
        tint: Color? = nil
    ) {
        self.icon = icon
        self.contentDescription = contentDescription
        self.onClick = onClick
        self.enabled = enabled
        self.tint = tint
    }

    public var body: some View {
        Button(action: onClick) {
            OrcaIcon.image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
        }
        .buttonStyle(OrcaIconButtonBody(tint: tint))
        .disabled(!enabled)
        .accessibilityLabel(contentDescription)
    }
}

private struct OrcaIconButtonBody: ButtonStyle {
    let tint: Color?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors
        configuration.label
            .foregroundStyle(enabled ? tint ?? colors.textSide : colors.textDisabledOnBox)
            .frame(width: theme.dimensions.icon, height: theme.dimensions.icon)
            .frame(width: 26, height: 26)
            .background(configuration.isPressed ? colors.buttonBackground : Color.clear, in: theme.shapes.control)
            .orcaMinimumTouchTarget()
    }
}

/// Outlined variant of a choice button: a bordered box with centred text, as preset choices.
public struct OrcaOutlinedButton: View {
    private let text: String
    private let onClick: () -> Void
    private let enabled: Bool

    public init(_ text: String, onClick: @escaping () -> Void, enabled: Bool = true) {
        self.text = text
        self.onClick = onClick
        self.enabled = enabled
    }

    public var body: some View {
        Button(action: onClick) {
            Text(text).lineLimit(1)
        }
        .buttonStyle(OrcaOutlinedButtonBody())
        .disabled(!enabled)
    }
}

private struct OrcaOutlinedButtonBody: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors
        configuration.label
            .font(theme.typography.body14)
            .foregroundStyle(enabled ? colors.text : colors.textDisabled)
            .padding(.horizontal, 12)
            .frame(height: theme.dimensions.controlHeight)
            .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            .orcaMinimumTouchTarget()
    }
}
