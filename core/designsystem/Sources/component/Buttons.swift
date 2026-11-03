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
                Text(text).orcaFirstLine()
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
    @Environment(\.orcaButtonFillsWidth) private var fillsWidth
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors.buttonColors(style, enabled: enabled, pressed: configuration.isPressed)
        let metrics = size.metrics
        configuration.label
            .font(size.textStyle(theme.typography))
            .foregroundStyle(colors.content)
            .padding(metrics.padding)
            .frame(minWidth: metrics.minWidth, maxWidth: fillsWidth ? .infinity : nil, minHeight: metrics.minHeight)
            .background(colors.background, in: RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .circular))
            .orcaHoverEffect(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .circular))
            .orcaMinimumTouchTarget()
    }
}

extension EnvironmentValues {
    /// The OrcaButtons inside are as wide as they are offered.
    @Entry fileprivate var orcaButtonFillsWidth = false
}

extension View {
    /// The Android version's OrcaButton with `Modifier.fillMaxWidth()` or
    /// `weight(1f)`: the OrcaButtons inside are as wide as the width they are
    /// offered, their text in the middle, where an OrcaButton is otherwise as
    /// wide as its text.
    public func orcaButtonFillsWidth() -> some View {
        environment(\.orcaButtonFillsWidth, true)
    }
}

/// OrcaSlicer's button with the drop-down beside it (MainFrame's slice button
/// and its option button): the button does what its `text` says, and the
/// arrow, which stays enabled, opens the `menu` that chooses what it does.
///
/// The menu is iOS's own, SwiftUI's Menu of the items in Menus.swift
/// (OrcaMenuCheckItem, OrcaMenuItem, ...): it closes itself when an item is
/// chosen, so the items need no dismiss.
public struct OrcaSplitButton: View {
    private let text: String
    private let onClick: () -> Void
    private let menuDescription: String
    private let menu: [OrcaMenuElement]
    private let enabled: Bool
    @Environment(\.orcaTheme) private var theme

    public init(
        _ text: String,
        onClick: @escaping () -> Void,
        menuDescription: String,
        @OrcaMenuBuilder menu: () -> [OrcaMenuElement],
        enabled: Bool = true
    ) {
        self.text = text
        self.onClick = onClick
        self.menuDescription = menuDescription
        self.menu = menu()
        self.enabled = enabled
    }

    public var body: some View {
        let metrics = OrcaButtonSize.window.metrics
        HStack(spacing: 0) {
            Button(action: onClick) {
                Text(text).orcaFirstLine()
            }
            .buttonStyle(SplitButtonPart(padding: EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 12), minWidth: metrics.minWidth))
            .disabled(!enabled)
            // Compose's Row measures the button before the arrow.
            .layoutPriority(1)
            // The arrow's content colour, which stays the enabled one.
            Rectangle()
                .fill(theme.colors.onAccent.opacity(0.4))
                .frame(width: 1)
            Menu {
                OrcaMenuContent(menu)
            } label: {
                OrcaIcon.image(.sidebuttonDropdown)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            }
            .menuStyle(.button)
            .buttonStyle(SplitButtonPart(padding: EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 12), minWidth: 0))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(menuDescription)
        }
        .frame(minHeight: metrics.minHeight)
        // Height(IntrinsicSize.Min): both parts and the line between them as tall as the taller.
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .circular))
        .orcaMinimumTouchTarget()
    }
}

/// A part of OrcaSplitButton: the confirm colours of the part as it is pressed.
private struct SplitButtonPart: ButtonStyle {
    let padding: EdgeInsets
    let minWidth: CGFloat
    @Environment(\.isEnabled) private var enabled
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors.buttonColors(.confirm, enabled: enabled, pressed: configuration.isPressed)
        configuration.label
            .font(OrcaButtonSize.window.textStyle(theme.typography))
            .foregroundStyle(colors.content)
            .padding(padding)
            .frame(minWidth: minWidth)
            .frame(maxHeight: .infinity)
            .background(colors.background)
            .contentShape(Rectangle())
            .orcaHoverEffect(Rectangle())
    }
}

/// OrcaSlicer's 26 px icon button, used next to presets and in panels.
public struct OrcaIconButton: View {
    private let image: Image
    private let contentDescription: String
    private let onClick: () -> Void
    private let enabled: Bool
    private let tint: IconTint
    @Environment(\.isEnabled) private var enabledAbove

    /// The icon in the theme's textSide, the Android version's default tint.
    public init(
        _ icon: OrcaIconName,
        contentDescription: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true
    ) {
        self.image = OrcaIcon.image(icon)
        self.contentDescription = contentDescription
        self.onClick = onClick
        self.enabled = enabled
        self.tint = .textSide
    }

    /// An icon the app does not take from OrcaSlicer, in the theme's textSide:
    /// iOS's share glyph where the Android version draws Android's
    /// (R.drawable.app_share, which OrcaSlicer has no command for).
    public init(
        image: Image,
        contentDescription: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true
    ) {
        self.image = image
        self.contentDescription = contentDescription
        self.onClick = onClick
        self.enabled = enabled
        self.tint = .textSide
    }

    /// The icon in `tint`; nil draws it in its own colours, as Compose's
    /// Color.Unspecified does.
    public init(
        _ icon: OrcaIconName,
        contentDescription: String,
        onClick: @escaping () -> Void,
        enabled: Bool = true,
        tint: Color?
    ) {
        self.image = OrcaIcon.image(icon)
        self.contentDescription = contentDescription
        self.onClick = onClick
        self.enabled = enabled
        self.tint = tint.map(IconTint.color) ?? .unspecified
    }

    public var body: some View {
        // A disabled button tints even an icon in its own colours.
        let ownColours = tint == .unspecified && enabled && enabledAbove
        Button(action: onClick) {
            image
                .renderingMode(ownColours ? .original : .template)
                .resizable()
                .scaledToFit()
        }
        .buttonStyle(OrcaIconButtonBody(tint: tint))
        .disabled(!enabled)
        .accessibilityLabel(contentDescription)
    }
}

/// The tint of an OrcaIconButton: Compose's default, a colour, or Color.Unspecified.
private enum IconTint: Equatable {
    case textSide
    case color(Color)
    case unspecified
}

private struct OrcaIconButtonBody: ButtonStyle {
    let tint: IconTint
    @Environment(\.isEnabled) private var enabled
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors
        let color: Color = switch tint {
        case .color(let color): color
        default: colors.textSide
        }
        configuration.label
            .foregroundStyle(enabled ? color : colors.textDisabledOnBox)
            .frame(width: theme.dimensions.icon, height: theme.dimensions.icon)
            .frame(width: 26, height: 26)
            .background(configuration.isPressed ? colors.buttonBackground : Color.clear, in: theme.shapes.control)
            .orcaHoverEffect(theme.shapes.control)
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
            Text(text).orcaFirstLine()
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
            .indication(in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            .orcaHoverEffect(theme.shapes.control)
            .orcaMinimumTouchTarget()
            .environment(\.orcaPressed, configuration.isPressed)
    }
}
