import SwiftUI

/// OrcaSlicer's colours by role. Light values and their dark counterparts come
/// from OrcaSlicer's GUI: the dark-mode table in Widgets/StateColor.cpp, the
/// widget styles (Button, SwitchButton, ComboBox, TextInput), the main window
/// (MainFrame, BBLTopbar), and the 3D canvas (GLCanvas3D, 3DBed, ImGuiWrapper).
public struct OrcaColors: Hashable, Sendable {
    // Brand
    /// ORCA colour: primary buttons, selected tab, checked controls.
    public var accent: Color
    /// Hovered or pressed primary button.
    public var accentPressed: Color
    /// Background of a focused combo box or input, the accent at 10 %.
    public var accentSubtle: Color
    /// Background of a checked list item, the accent at 25 %.
    public var accentSelected: Color
    public var onAccent: Color
    public var secondary: Color
    public var info: Color
    public var error: Color
    /// Alert button when pressed.
    public var alert: Color
    /// ColorRGB::WARNING: the text of a warning in a gizmo's window.
    public var warning: Color

    // Window chrome
    public var titleBar: Color
    public var tabBar: Color
    public var onTabBar: Color
    public var onTabBarInactive: Color

    // Surfaces
    public var window: Color
    /// Strip behind the sidebar panels.
    public var sidebarBackground: Color
    public var sidebarTitleTop: Color
    public var sidebarTitleBottom: Color
    /// Side tab bar and similar low panels.
    public var sideTabBar: Color
    public var buttonBackground: Color
    public var buttonBackgroundPressed: Color
    public var controlDisabledBackground: Color
    public var border: Color
    public var separator: Color
    public var switchTrack: Color
    public var switchThumb: Color

    // Text
    /// Button and input text.
    public var text: Color
    /// Parameter labels and sidebar titles.
    public var textLabel: Color
    public var textSoft: Color
    public var textDimmed: Color
    /// Units and hints next to inputs.
    public var textSide: Color
    public var textDisabled: Color
    public var textDisabledOnBox: Color
    /// A setting's label (GUI_App's label colours): its value differs from the saved preset.
    public var labelModified: Color
    /// The value equals the preset the edited one inherits from.
    public var labelSystem: Color
    /// The value is saved but differs from the parent preset, or the preset is the default one.
    public var labelDefault: Color

    // 3D canvas
    public var canvas: Color
    public var plate: Color
    public var plateGrid: Color
    /// ImGui windows over the canvas: toolbars and notifications.
    public var canvasPanel: Color
    public var canvasPanelSeparator: Color
    public var onCanvasPanel: Color
    /// The G-code legend: ImGui's window over the canvas at 80 %.
    public var legend: Color
    public var onLegend: Color
    public var isDark: Bool
}

/// Converts an Orca float RGBA component quadruple into a SwiftUI colour.
private func rgba(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> Color {
    Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
}

// Internal: the components write Compose's colour literals the same way.
extension Color {
    /// Compose's Color(0xAARRGGBB).
    init(_ argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double(argb >> 24) / 255
        )
    }

    /// Compose's Color(red, green, blue) of 0–255 components.
    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.init(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: 1)
    }
}

public let OrcaLightColors = OrcaColors(
    accent: Color(0xFF00_9688),
    accentPressed: Color(0xFF26_A69A),
    accentSubtle: Color(0xFFE5_F0EE),
    accentSelected: Color(0xFFBF_E1DE),
    onAccent: Color(0xFFFE_FEFE),
    secondary: Color(0xFFFF_6F00),
    info: Color(0xFF1F_8EEA),
    error: Color(0xFFD0_1B1B),
    alert: Color(0xFFE1_4747),
    warning: Color(0xFFF1_754E),

    titleBar: Color(0xFF26_2E30),
    tabBar: Color(0xFF3B_4446),
    onTabBar: Color(0xFFFE_FEFE),
    onTabBarInactive: Color(0xFFFE_FEFE),

    window: Color(0xFFFF_FFFF),
    sidebarBackground: Color(0xFFCE_CECE),
    sidebarTitleTop: Color(0xFFF8_F8F8),
    sidebarTitleBottom: Color(0xFFF1_F1F1),
    sideTabBar: Color(0xFFFE_FFFF),
    buttonBackground: Color(0xFFDF_DFDF),
    buttonBackgroundPressed: Color(0xFFD4_D4D4),
    controlDisabledBackground: Color(0xFFF0_F0F1),
    border: Color(0xFFDB_DBDB),
    separator: Color(0xFFEE_EEEE),
    switchTrack: Color(0xFFD9_D9D9),
    switchThumb: Color(0xFFFF_FEFE),

    text: Color(0xFF26_2E30),
    textLabel: Color(0xFF36_3636),
    textSoft: Color(0xFF32_3A3D),
    textDimmed: Color(0xFF6B_6A6A),
    textSide: Color(0xFF6B_6B6A),
    textDisabled: Color(0xFF6B_6B6B),
    textDisabledOnBox: Color(0xFFAC_ACAC),
    labelModified: Color(0xFFF1_754E),
    labelSystem: Color(0xFF36_3636),
    labelDefault: Color(0xFF36_3636),

    canvas: rgba(0.906, 0.906, 0.906),
    plate: rgba(0.3255, 0.337, 0.337),
    plateGrid: rgba(0.9, 0.9, 0.9, 0.6),
    canvasPanel: rgba(1, 1, 1),
    canvasPanelSeparator: rgba(0.93, 0.93, 0.93),
    onCanvasPanel: Color(0xFF26_2E30),
    // ImGuiWrapper's light window colours, which render_legend() draws at 80 %.
    legend: rgba(1, 1, 1, 0.8),
    onLegend: Color(50, 58, 61),
    isDark: false
)

public let OrcaDarkColors = OrcaColors(
    accent: Color(0xFF00_675B),
    accentPressed: Color(0xFF00_8172),
    accentSubtle: Color(0xFF28_3232),
    accentSelected: Color(0xFF22_3C3C),
    onAccent: Color(0xFFFE_FEFE),
    secondary: Color(0xFFD1_5B00),
    info: Color(0xFF27_78D2),
    error: Color(0xFFBB_2A3A),
    alert: Color(0xFFE1_4747),
    warning: Color(0xFFF1_754E),

    titleBar: Color(0xFF26_2E30),
    tabBar: Color(0xFF2D_2D30),
    onTabBar: Color(0xFFFE_FEFE),
    onTabBarInactive: Color(0xFFFE_FEFE),

    window: Color(0xFF2D_2D31),
    sidebarBackground: Color(0xFF54_545B),
    sidebarTitleTop: Color(0xFF36_363C),
    sidebarTitleBottom: Color(0xFF36_363B),
    sideTabBar: Color(0xFF24_2428),
    buttonBackground: Color(0xFF3E_3E45),
    buttonBackgroundPressed: Color(0xFF4D_4D54),
    controlDisabledBackground: Color(0xFF33_3337),
    border: Color(0xFF4A_4A51),
    separator: Color(0xFF4C_4C55),
    switchTrack: Color(0xFF27_272A),
    switchThumb: Color(0xFFD9_D9D9),

    text: Color(0xFFEF_EFF0),
    textLabel: Color(0xFFB2_B3B5),
    textSoft: Color(0xFFE5_E5E4),
    textDimmed: Color(0xFF90_9090),
    textSide: Color(0xFFB3_B3B5),
    textDisabled: Color(0xFF81_8183),
    textDisabledOnBox: Color(0xFF65_656A),
    labelModified: Color(0xFFF1_754E),
    labelSystem: Color(0xFFB2_B3B5),
    labelDefault: Color(250, 250, 250),

    canvas: rgba(0.329, 0.329, 0.353),
    plate: rgba(0.255, 0.255, 0.283),
    plateGrid: rgba(0.9, 0.9, 0.9, 0.6),
    canvasPanel: Color(0xFF2D_2D31),
    canvasPanelSeparator: rgba(0.24, 0.24, 0.27),
    onCanvasPanel: Color(0xFFEF_EFF0),
    // ImGuiWrapper::COL_WINDOW_BG_DARK at 80 % and its text colour.
    legend: rgba(45 / 255.0, 45 / 255.0, 49 / 255.0, 0.8),
    onLegend: rgba(1, 1, 1, 0.88),
    isDark: true
)
