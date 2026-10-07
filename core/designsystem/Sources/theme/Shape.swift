import SwiftUI

/// Corner radii of OrcaSlicer's widgets (Widgets/Button.cpp, ImGuiWrapper).
public struct OrcaShapes: Sendable {
    /// Choice, parameter, icon, and expanded buttons; inputs and combo boxes.
    public var control = RoundedRectangle(cornerRadius: 4)
    /// Compact buttons.
    public var compact = RoundedRectangle(cornerRadius: 8)
    /// Window buttons: the rounded dialog and action buttons.
    public var window = RoundedRectangle(cornerRadius: 12)
    /// ImGui windows over the 3D canvas.
    public var canvasPanel = RoundedRectangle(cornerRadius: 3)

    public init() {}
}

/// Spacing and sizes, in Orca's device-independent pixels, which are points.
public struct OrcaDimensions: Hashable, Sendable {
    public var spacingTiny: CGFloat = 4
    public var spacingSmall: CGFloat = 8
    public var spacingMedium: CGFloat = 12
    public var spacingLarge: CGFloat = 16
    public var tabBarHeight: CGFloat = 48
    public var sidebarWidth: CGFloat = 320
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
