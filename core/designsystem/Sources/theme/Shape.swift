import SwiftUI

/// Corner radii of OrcaSlicer's widgets (Widgets/Button.cpp, ImGuiWrapper).
/// The corners are circular arcs, as Compose's RoundedCornerShape draws them;
/// SwiftUI's own default is the continuous curve.
public struct OrcaShapes: Sendable {
    /// Choice, parameter, icon, and expanded buttons; inputs and combo boxes.
    public var control = RoundedRectangle(cornerRadius: 4, style: .circular)
    /// Compact buttons.
    public var compact = RoundedRectangle(cornerRadius: 8, style: .circular)
    /// Window buttons: the rounded dialog and action buttons.
    public var window = RoundedRectangle(cornerRadius: 12, style: .circular)
    /// ImGui windows over the 3D canvas.
    public var canvasPanel = RoundedRectangle(cornerRadius: 3, style: .circular)

    public init() {}
}

/// Spacing and sizes, in Orca's device-independent pixels, which are points.
public struct OrcaDimensions: Hashable, Sendable {
    public var spacingTiny: CGFloat = 4
    public var spacingSmall: CGFloat = 8
    public var spacingMedium: CGFloat = 12
    public var spacingLarge: CGFloat = 16
    public var tabBarHeight: CGFloat = 48
    /// The docked sidebar, and on a large window (from 1200 points) a little more than
    /// OrcaSlicer's least 39 em (Sidebar::msw_rescale()), for touch-sized controls.
    public var sidebarWidth: CGFloat = 360
    public var sidebarWidthLarge: CGFloat = 400
    public var sidebarTitleHeight: CGFloat = 40
    public var controlHeight: CGFloat = 32
    public var parameterControlHeight: CGFloat = 28
    public var iconSmall: CGFloat = 16
    public var icon: CGFloat = 20
    public var iconLarge: CGFloat = 24
    public var checkBox: CGFloat = 18
    /// Touch target of every interactive control.
    public var minimumTouchTarget: CGFloat = 48

    public init() {}
}

extension Shape {
    /// The shape filled with `color` over the shadow a surface of that shape
    /// casts at a material elevation of `elevation` points: Compose's
    /// `shadow(elevation, shape)` with `background(color)`.
    public func orcaFill(_ color: Color, elevation: CGFloat) -> some View {
        fill(color)
            .shadow(color: .black.opacity(elevation > 0 ? 0.24 : 0), radius: elevation * 0.75, y: elevation * 0.5)
    }
}

extension View {
    /// Compose's `shadow(elevation, shape).clip(shape).background(color)`:
    /// the view clipped to `shape` over `color`, and under it the shadow a
    /// surface of that shape casts. The shadow is the shape's alone, whatever
    /// the view draws.
    public func orcaSurface<S: Shape>(_ color: Color, in shape: S, elevation: CGFloat = 0) -> some View {
        clipShape(shape)
            .background { shape.orcaFill(color, elevation: elevation) }
    }
}
