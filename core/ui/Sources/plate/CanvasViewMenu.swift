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
    @State private var open = false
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
        assembly: Bool = false
    ) {
        self.canvas = canvas
        self.onView = onView
        self.onSet = onSet
        self.onZoom = onZoom
        self.preview = preview
        self.assembly = assembly
    }

    public var body: some View {
        VStack(alignment: .center, spacing: 0) {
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
                onView: { view in
                    open = false
                    onView(view)
                },
                onSet: onSet
            )
        }
    }
}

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
                Separator()
                // Plater::priv::are_view3D_labels_shown(): off while the preview or the assembly view is shown.
                SwitchRow(catalog.translate("Labels"), detail: nil, checked: canvas.labels && !preview && !assembly, enabled: !preview && !assembly) {
                    onSet(AppConfigKeys.showLabels, String($0))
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
        .buttonStyle(.orcaPlain)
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
