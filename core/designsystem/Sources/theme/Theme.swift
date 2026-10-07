import SwiftUI

/// The current Orca theme values, as the Android version's OrcaTheme: a view
/// reads them with `@Environment(\.orcaTheme) private var theme` and uses
/// `theme.colors`, `theme.typography`, `theme.shapes`, and `theme.dimensions`.
public struct OrcaTheme: Sendable {
    public var colors: OrcaColors
    public var typography: OrcaTypography
    public var shapes: OrcaShapes
    public var dimensions: OrcaDimensions

    public init(
        colors: OrcaColors = OrcaLightColors,
        typography: OrcaTypography = OrcaTheme.defaultTypography,
        shapes: OrcaShapes = OrcaShapes(),
        dimensions: OrcaDimensions = OrcaDimensions()
    ) {
        self.colors = colors
        self.typography = typography
        self.shapes = shapes
        self.dimensions = dimensions
    }

    public static let defaultTypography = DefaultOrcaTypography
}

extension EnvironmentValues {
    @Entry public var orcaTheme = OrcaTheme()
}

/// The app theme: OrcaSlicer's colours, type, and shapes, light or dark with
/// the system. System controls inside (alerts, menus, sheets, navigation bars)
/// keep iOS's look and take the accent as their tint.
private struct OrcinusTheme: ViewModifier {
    let darkTheme: Bool?
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let dark = darkTheme ?? (colorScheme == .dark)
        let colors = dark ? OrcaDarkColors : OrcaLightColors
        content
            .environment(\.orcaTheme, OrcaTheme(colors: colors))
            .environment(\.colorScheme, dark ? .dark : .light)
            .tint(colors.accent)
    }
}

extension View {
    /// OrcinusTheme(darkTheme): the theme of the system's appearance, or the one
    /// `darkTheme` forces, as the galleries show both.
    public func orcinusTheme(darkTheme: Bool? = nil) -> some View {
        modifier(OrcinusTheme(darkTheme: darkTheme))
    }
}
