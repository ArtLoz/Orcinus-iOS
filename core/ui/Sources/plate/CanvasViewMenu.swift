// Port of :core:ui plate/CanvasViewMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// GLCanvas3D::_render_canvas_toolbar(): the menu button and, while "Zoom
/// button" is on, the zoom button under it, which frames the selection or the
/// plate. A phone has no menu bar, so the menu also holds what the desktop
/// app's View menu does: the camera's views
/// (add_common_view_menu_items(), `onView` with nil for "Default View") and
/// the projection, above the canvas menu's items. What an item changes
/// OrcaSlicer.conf keeps (`onSet`). A phone opens the menu as a sheet; a larger
/// window drops it down from its button, as the desktop's ImGui menu opens at
/// the canvas toolbar.
public struct CanvasViewButtons: View {
    private let canvas: CanvasPreferences
    private let onView: (CameraView?) -> Void
    private let onSet: (_ key: String, _ value: String) -> Void
    private let onZoom: () -> Void
    private let preview: Bool
    private let assembly: Bool
    private let section: SectionView?
    private let sectionActions: SectionViewActions
    private let imex: Bool
    private let beltRawGcode: Bool?
    private let onToggleBeltRawGcode: () -> Void
    private let xray: Bool
    private let onToggleXray: () -> Void
    @State private var open = false
    /// SectionView::panel_open, which its button opens and closes; no Back
    /// gesture closes it, as no other panel of the canvas.
    @State private var sectionOpen = false
    @State private var anchor = rememberOrcaPickerAnchor()
    @Environment(\.orcaCatalog) private var catalog

    public init(
        canvas: CanvasPreferences,
        onView: @escaping (CameraView?) -> Void,
        onSet: @escaping (_ key: String, _ value: String) -> Void,
        onZoom: @escaping () -> Void,
        /// The preview's canvas, on which the items of the Prepare page's alone are disabled.
        preview: Bool = false,
        /// The assembly view's canvas, on which the items that do not work on assembly are disabled.
        assembly: Bool = false,
        /// The canvas section view, with its button on top; nil for none.
        section: SectionView? = nil,
        sectionActions: SectionViewActions = .none,
        /// The printer is an IDEX/IQEX one (is_imex), whose toolhead the preview's menu shows or hides.
        imex: Bool = false,
        /// The preview shows belt G-code (GCodeViewer::is_belt_view()): whether it
        /// shows the raw machine-frame G-code rather than the designed view; nil
        /// for any other G-code.
        beltRawGcode: Bool? = nil,
        /// GCodeViewer::toggle_belt_show_designed() and Preview::refresh_belt_view().
        onToggleBeltRawGcode: @escaping () -> Void = {},
        /// Plater::is_show_xray(): the canvas menu's "X-Ray", which the Prepare page's views draw with.
        xray: Bool = false,
        /// Plater::toggle_show_xray().
        onToggleXray: @escaping () -> Void = {}
    ) {
        self.canvas = canvas
        self.onView = onView
        self.onSet = onSet
        self.onZoom = onZoom
        self.preview = preview
        self.assembly = assembly
        self.section = section
        self.sectionActions = sectionActions
        self.imex = imex
        self.beltRawGcode = beltRawGcode
        self.onToggleBeltRawGcode = onToggleBeltRawGcode
        self.xray = xray
        self.onToggleXray = onToggleXray
    }

    public var body: some View {
        VStack(alignment: .center, spacing: 0) {
            if let section {
                // On top, so its window opens beside it clear of the other buttons. A long press
                // is the icon's right click (toggle_section_view()).
                OrcaCanvasRoundButton(
                    section.active ? .canvasSectionActive : .canvasSection,
                    contentDescription: catalog.translate("Section view"),
                    onClick: { sectionOpen.toggle() },
                    onLongClick: sectionActions.toggle
                )
                // Over the canvas and not a presentation: the canvas under it keeps turning, as the
                // desktop's panel lets it.
                .overlay(alignment: .topTrailing) {
                    if sectionOpen {
                        SectionViewPanel(section: section, actions: sectionActions)
                            // iOS: a Popup is moved into the window, over its own button in the preview,
                            // whose buttons stand at the left; Back closes it there. Without a Back
                            // gesture the button stays in reach: the panel stands at its other side.
                            .visualEffect { panel, proxy in
                                panel.offset(x: proxy.frame(in: .global).minX < 0 ? sectionPanelWidth + sectionButton + 4 : 0)
                            }
                            .offset(x: -(sectionButton + 8))
                            .accessibilityAction(.escape) { sectionOpen = false }
                    }
                }
                .zIndex(1)
            }
            OrcaCanvasRoundButton(.canvasMenu, contentDescription: catalog.translate("View"), onClick: { open = true })
                .orcaPickerAnchor(anchor)
            if canvas.zoomButton {
                OrcaCanvasRoundButton(.canvasZoom, contentDescription: catalog.translate("Fit camera to scene or selected object."), onClick: onZoom)
            }
        }
        // CanvasViewSheet's OrcaPickerSheet.
        .orcaPickerSheet(isPresented: open, anchor: anchor, onDismissRequest: { open = false }, title: catalog.translate("View"), minPopupWidth: menuWidth) {
            CanvasViewSheet(
                canvas: canvas,
                preview: preview,
                assembly: assembly,
                imex: imex,
                beltRawGcode: beltRawGcode,
                onToggleBeltRawGcode: onToggleBeltRawGcode,
                xray: xray,
                onToggleXray: onToggleXray,
                onView: { view in
                    open = false
                    onView(view)
                },
                onSet: onSet
            )
        }
    }
}

/// What the canvas section view's button and window do.
public final class SectionViewActions: @unchecked Sendable {
    /// set_section_view_ratio().
    public let setRatio: (Double) -> Void
    /// toggle_section_view().
    public let toggle: () -> Void
    /// align_section_view_to_camera().
    public let alignToCamera: () -> Void

    public init(setRatio: @escaping (Double) -> Void, toggle: @escaping () -> Void, alignToCamera: @escaping () -> Void) {
        self.setRatio = setRatio
        self.toggle = toggle
        self.alignToCamera = alignToCamera
    }

    public static let none = SectionViewActions(setRatio: { _ in }, toggle: {}, alignToCamera: {})
}

/// GLCanvas3D::_render_section_view_panel(): "Section view" with its slider
/// and value, "Set viewing angle", and the reset to off. The desktop's tips of
/// the mouse wheel and the icon's clicks have no touch counterpart but the long
/// press, which the button's description carries.
private struct SectionViewPanel: View {
    let section: SectionView
    let actions: SectionViewActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Section view"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(localizedFixed(section.ratio, 2, locale))
                OrcaIconButton(
                    .revertBtn,
                    contentDescription: catalog.translate("Reset"),
                    onClick: { actions.setRatio(0) },
                    enabled: section.active,
                    tint: nil
                )
            }
            .foregroundStyle(colors.onCanvasPanel)
            .font(theme.typography.body14)
            Slider(value: Binding(get: { section.ratio }, set: { actions.setRatio($0) }), in: 0...1)
                .tint(colors.accent)
                .accessibilityLabel(catalog.translate("Section view"))
            OrcaButton(catalog.translate("Set viewing angle"), onClick: actions.alignToCamera, style: .regular, size: .compact)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: sectionPanelWidth, alignment: .leading)
        .orcaSurface(colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
        .contentShape(Rectangle())
    }
}

private let sectionButton: CGFloat = 36
private let sectionPanelWidth: CGFloat = 260

/// ImGuizmo's FaceLabels as GLCanvas3D::_render_3d_navigator() names them, in
/// ImGuizmo::FACES order: back, top, right, front, bottom and left.
public func navigatorFaceLabels(catalog: OrcaCatalog) -> [String] {
    [
        catalog.translate("Back"),
        catalog.translate("Top"),
        catalog.translate("Right", context: "Camera"),
        catalog.translate("Front"),
        catalog.translate("Bottom"),
        catalog.translate("Left", context: "Camera"),
    ]
}

/// On a phone a bottom sheet at half the screen or all of it, under "View"; on
/// a larger window the drop-down of the menu button, 360 points wide, which
/// iOS's popover places beside the button where there is room. A swipe down,
/// or a tap beside the drop-down, closes it. CanvasViewButtons presents it
/// with the button's anchor.
private struct CanvasViewSheet: View {
    let canvas: CanvasPreferences
    let preview: Bool
    let assembly: Bool
    let imex: Bool
    let beltRawGcode: Bool?
    let onToggleBeltRawGcode: () -> Void
    let xray: Bool
    let onToggleXray: () -> Void
    let onView: (CameraView?) -> Void
    let onSet: (_ key: String, _ value: String) -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // add_common_view_menu_items(), in one row that scrolls sideways, as a phone's
                // chips do: wrapped, the rows stood the height of a finger apart.
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(views.indices, id: \.self) { index in
                            let (label, context, view) = views[index]
                            OrcaButton(
                                catalog.translate(label, context: context),
                                onClick: { onView(view) },
                                style: .regular,
                                size: .compact
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                Separator()
                // Use Perspective View, Use Orthogonal View and Auto Perspective.
                RadioRow(catalog.translate("Use Perspective View"), selected: canvas.perspective) {
                    onSet(AppConfigKeys.usePerspectiveCamera, "true")
                }
                RadioRow(catalog.translate("Use Orthogonal View"), selected: !canvas.perspective) {
                    onSet(AppConfigKeys.usePerspectiveCamera, "false")
                }
                SwitchRow(
                    catalog.translate("Auto Perspective"),
                    detail: catalog.translate("Automatically switch between orthographic and perspective when changing from top/bottom/side views."),
                    checked: canvas.autoPerspective
                ) { onSet(AppConfigKeys.autoPerspective, String($0)) }
                Separator()
                // The canvas menu (CanvasToolbarMenu), in its order.
                // "not work on assembly"
                SwitchRow(catalog.translate("3D Navigator"), detail: nil, checked: canvas.navigator, enabled: !assembly) {
                    onSet(AppConfigKeys.show3dNavigator, String($0))
                }
                SwitchRow(catalog.translate("Zoom button"), detail: nil, checked: canvas.zoomButton) {
                    onSet(AppConfigKeys.showCanvasZoomButton, String($0))
                }
                Separator()
                // Plater::priv::is_view3D_overhang_shown(): off while the preview or the assembly view is shown.
                SwitchRow(catalog.translate("Overhangs"), detail: nil, checked: canvas.overhang && !preview && !assembly, enabled: !preview && !assembly) {
                    onSet(AppConfigKeys.showOverhang, String($0))
                }
                SwitchRow(catalog.translate("Outline"), detail: nil, checked: canvas.outline, enabled: !preview) {
                    onSet(AppConfigKeys.showOutline, String($0))
                }
                // TRN View toggle that draws models see-through, so hidden parts show. Not on the preview;
                // the Plater keeps it while the app runs (Plater::toggle_show_xray()).
                SwitchRow(catalog.translate("X-Ray"), detail: nil, checked: xray, enabled: !preview) { _ in onToggleXray() }
                SwitchRow(catalog.translate("Realistic View"), detail: nil, checked: canvas.realistic) {
                    onSet(AppConfigKeys.openglRealisticMode, String($0))
                }
                Separator()
                SwitchRow(catalog.translate("Axes"), detail: nil, checked: canvas.axes, enabled: !assembly) {
                    onSet(AppConfigKeys.showAxes, String($0))
                }
                SwitchRow(catalog.translate("Gridlines"), detail: nil, checked: canvas.gridlines, enabled: !assembly) {
                    onSet(AppConfigKeys.showPlateGridlines, String($0))
                }
                // MainFrame's View menu: the IDEX/IQEX toolhead around each active nozzle, which
                // only the preview of an IDEX/IQEX printer shows, so it is offered there alone.
                if imex {
                    SwitchRow(
                        catalog.translate("Show IDEX/IQEX Toolhead"),
                        detail: catalog.translate("Show the IDEX/IQEX toolhead representation around each active nozzle in the G-code preview."),
                        checked: canvas.imexToolheadBoxes,
                        enabled: preview
                    ) { onSet(AppConfigKeys.showImexToolheadBoxes, String($0)) }
                }
                Separator()
                // Plater::priv::are_view3D_labels_shown(): off while the preview or the assembly view is shown.
                SwitchRow(catalog.translate("Labels"), detail: nil, checked: canvas.labels && !preview && !assembly, enabled: !preview && !assembly) {
                    onSet(AppConfigKeys.showLabels, String($0))
                }
                // GUI_App::toggle_show_center_of_mass(): the markers of the Prepare page's 3D view and of the
                // preview, there of the G-code's masses; not in the assembly view.
                SwitchRow(catalog.translate("Center of mass"), detail: nil, checked: canvas.centerOfMass, enabled: !assembly) {
                    onSet(AppConfigKeys.showCenterOfMass, String($0))
                }
                // MainFrame's View menu: Plater::show_collision_volumes(), while the 3D view is shown.
                SwitchRow(
                    catalog.translate("Show all collision volumes"),
                    detail: catalog.translate("Show the full height of every configured collision volume, including on an empty bed."),
                    checked: canvas.collisionVolumes,
                    enabled: !preview && !assembly
                ) { onSet(AppConfigKeys.showCollisionVolumes, String($0)) }
                // Belt printers, G-code preview only: show the raw machine-frame G-code instead of
                // the designed (upright) view; lit for the raw G-code.
                if preview, let beltRawGcode {
                    Separator()
                    SwitchRow(catalog.translate("Show raw G-code (belt only)"), detail: nil, checked: beltRawGcode) { _ in onToggleBeltRawGcode() }
                }
                Color.clear.frame(height: 8)
            }
        }
    }
}

/// HorizontalDivider(color = colors.separator).
private struct Separator: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.colors.separator)
            .frame(height: 1)
    }
}

private struct RadioRow: View {
    let title: String
    let selected: Bool
    let onSelect: () -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ title: String, selected: Bool, onSelect: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.onSelect = onSelect
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 16) {
                // The row takes the tap, so the radio button needs no finger-sized box of its own and
                // stands at the edge the other rows' text starts at, as Material's does in a list.
                OrcaRadioButton(selected: selected, onClick: nil)
                    .environment(\.orcaMinimumTouchTarget, false)
                Text(title)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
        .buttonStyle(.clickable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SwitchRow: View {
    let title: String
    let detail: String?
    let checked: Bool
    let enabled: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ title: String, detail: String?, checked: Bool, enabled: Bool = true, onChange: @escaping (Bool) -> Void) {
        self.title = title
        self.detail = detail
        self.checked = checked
        self.enabled = enabled
        self.onChange = onChange
    }

    var body: some View {
        let colors = theme.colors
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                        .font(theme.typography.body14)
                    if let detail {
                        Text(detail)
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // The row toggles; the switch only shows it, so the row is the one switch a tap and VoiceOver find.
                OrcaSwitch(checked: checked, onCheckedChange: nil, enabled: enabled)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 48)
        }
        .toggleStyle(RowToggleStyle())
        .disabled(!enabled)
    }
}

/// add_common_view_menu_items(): the label, its context, and the view; "Default View" has none.
private let views: [(String, String, CameraView?)] = [
    ("Default View", "", nil),
    ("Top", "", .top),
    ("Bottom", "", .bottom),
    ("Front", "", .front),
    ("Rear", "", .rear),
    ("Left", "Camera", .left),
    ("Right", "Camera", .right),
]

/// The drop-down's width, wide enough for the views' buttons in three rows and the switches' details.
private let menuWidth: CGFloat = 360
