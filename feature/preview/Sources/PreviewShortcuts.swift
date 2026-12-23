// Port of :feature:preview PreviewShortcuts.kt of the Android version.

import CoreModel
import CoreUI
import RenderScene
import SwiftUI

/// What the preview's canvas does with OrcaSlicer's keys (GLCanvas3D::on_char()
/// of the preview's canvas): the camera's views and zoom, the G-code window,
/// Esc, which selects nothing there, the belt's raw G-code ([toggleBeltRawGcode]),
/// and the char hook's Ctrl+Shift+G, the print button's ([printPlate], null
/// while it is disabled). The sliders take theirs in [ToolpathsControls]. The
/// Speed Dial's commands of the preview's canvas go here too: "Fit Bed to
/// View", "Toggle Perspective" and "Go to Plate", which picks a plate of the
/// plate bar ([plateCount] of them, [onSelectPlate]) as Plater::select_plate() does.
///
/// iOS: a modifier, `.previewShortcuts(camera:canvas:onSetCanvas:printPlate:...)`,
/// whose handler the keyboard takes while the view it is on is shown (ShortcutHandler).
internal struct PreviewShortcuts: ViewModifier {
    let camera: PlateViewCamera
    let canvas: CanvasPreferences
    let onSetCanvas: (_ key: String, _ value: String) -> Void
    let printPlate: (() -> Void)?
    let toggleBeltRawGcode: () -> Void
    let plateCount: Int
    let onSelectPlate: (Int) -> Void
    @Environment(\.keyboardShortcuts) private var shortcuts

    func body(content: Content) -> some View {
        content.shortcutHandler { action in
            switch action {
            case .selectView(let select):
                if let view = select.view { camera.selectView(view) } else { camera.defaultView() }
            case .zoom(let zoom):
                camera.zoomStep(zoom.zoomIn)
            case .toggleGcodeWindow:
                onSetCanvas(AppConfigKeys.showGcodeWindow, String(!canvas.gcodeWindow))
            case .deselectAll:
                // deselect_all() of the preview's canvas: nothing is selected there, and the key goes no further.
                break
            case .printPlate:
                // MainFrame's char hook: EVT_GLTOOLBAR_PRINT_PLATE or EVT_GLTOOLBAR_SEND_GCODE while printing is enabled.
                printPlate?()
            case .toggleBeltRawGcode:
                toggleBeltRawGcode()
            // view_fit_bed and view_toggle_perspective, as the View menu's camera items run it.
            case .fitBedToView:
                camera.zoomToBed()
            case .togglePerspective:
                onSetCanvas(AppConfigKeys.usePerspectiveCamera, String(!canvas.perspective))
                camera.applyFreeCameraCorrection()
            // plate_goto: the plate within the plates, or "No plates available.".
            case .selectPlate(let select):
                if plateCount <= 0 {
                    shortcuts?.report(OrcaText(msgid: "No plates available."))
                } else {
                    onSelectPlate(min(max(select.index, 0), plateCount - 1))
                }
            default:
                return false
            }
            return true
        }
    }
}

extension View {
    /// PreviewShortcuts while this view is shown.
    func previewShortcuts(
        camera: PlateViewCamera,
        canvas: CanvasPreferences,
        onSetCanvas: @escaping (_ key: String, _ value: String) -> Void,
        printPlate: (() -> Void)?,
        toggleBeltRawGcode: @escaping () -> Void = {},
        plateCount: Int = 1,
        onSelectPlate: @escaping (Int) -> Void = { _ in }
    ) -> some View {
        modifier(
            PreviewShortcuts(
                camera: camera,
                canvas: canvas,
                onSetCanvas: onSetCanvas,
                printPlate: printPlate,
                toggleBeltRawGcode: toggleBeltRawGcode,
                plateCount: plateCount,
                onSelectPlate: onSelectPlate
            )
        )
    }
}
