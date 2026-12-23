// Port of :domain shortcuts/KeyboardShortcuts.kt of the Android version.

import CoreModel
import Synchronization

/// Where OrcaSlicer sends a key: MainFrame's wxEVT_CHAR_HOOK, which every page
/// of the main window has, even with a text field taking the keys; then, on the
/// Prepare and Preview tabs, GLGizmosManager::on_key() and on_char() of the
/// open gizmo, GLCanvas3D::on_key() and on_char(), and the preview's
/// Preview::update_layers_slider_from_canvas(). A modal dialog takes the keys
/// itself, and a page over the workspace keeps its own.
///
/// The canvas takes the navigation keys (Tab, the arrows, Home, End, Page Up and
/// Page Down) while it holds the keyboard focus, as on the desktop; its other
/// keys wherever the focus is but in a text field, so they also stand for the
/// object list's, which are the same.
public final class ResolveShortcutUseCase: Sendable {
    public init() {}

    public func callAsFunction(_ press: KeyPress, _ context: ShortcutContext) -> ShortcutAction? {
        if context.covered { return nil }
        if !press.down { return keyUp(press, context) }
        if let action = charHook(press) { return action }
        if context.typing { return nil }
        // Help's "Keyboard Shortcuts", whose accelerator is "?".
        if press.key == .questionMark && !press.ctrl && !press.alt { return .showShortcuts }
        // Shortcut::SpeedDial, a GLOBAL shortcut: Space alone on any page; a text field keeps it (focus_keeps_space()).
        if press.key == .space && !press.ctrl && !press.alt && !press.shift { return press.repeat == 0 ? .openSpeedDial : nil }
        if context.page == .other { return nil }
        let prepare = context.page == .prepare
        // GLCanvas3D::on_key(): the open gizmo's keys first (GLGizmosManager::on_key()).
        if prepare && !context.assemblyView, let action = gizmoKey(press, context) { return action }
        if Self.navigationKeys.contains(press.key) { return context.canvasFocused ? navigation(press, context) : nil }
        // GLCanvas3D::on_char(): Esc first closes the arrange options (_deactivate_arrange_menu()).
        let plain = !press.ctrl && !press.alt
        if prepare && press.key == .escape && plain && context.arrangeOpen && !context.assemblyView { return .closeArrangeOptions }
        if prepare, let action = gizmoChar(press, context) { return action }
        return canvasChar(press, context)
    }

    /// MainFrame's wxEVT_CHAR_HOOK; the menu's accelerators of the same keys do
    /// the same. Ctrl+Tab is the tab bar's own ("Switch table page").
    private func charHook(_ press: KeyPress) -> ShortcutAction? {
        if !press.ctrl || press.alt || press.repeat > 0 { return nil }
        switch press.key {
        case .r: return .slicePlate
        case .g: return press.shift ? .printPlate : .exportSlicedFile
        case .n: return .newProject
        case .o: return .openProject
        case .s: return press.shift ? .saveProjectAs : .saveProject
        case .p: return .preferences
        case .i: return .importModels
        case .tab: return .switchTab(ShortcutAction.SwitchTab(forward: !press.shift))
        default: return nil
        }
    }

    /// GLCanvas3D::on_key() for a key let go: TranslationProcessor's up action and do_rotate().
    private func keyUp(_ press: KeyPress, _ context: ShortcutContext) -> ShortcutAction? {
        if context.page != .prepare || context.assemblyView || context.typing { return nil }
        return Self.arrows.contains(press.key) || press.key == .pageUp || press.key == .pageDown ? .endKeyManipulation : nil
    }

    /// GLGizmosManager::on_key() for a key going down.
    private func gizmoKey(_ press: KeyPress, _ context: ShortcutContext) -> ShortcutAction? {
        let plain = !press.ctrl && !press.alt
        switch context.tool {
        // GLGizmoCut3D::shift_cut(), by a millimetre.
        case .cut:
            switch press.key {
            case .up: return context.canvasFocused ? .shiftCutPlane(ShortcutAction.ShiftCutPlane(millimeters: 1.0)) : nil
            case .down: return context.canvasFocused ? .shiftCutPlane(ShortcutAction.ShiftCutPlane(millimeters: -1.0)) : nil
            default: return nil
            }
        case .color:
            if !plain { return nil }
            // The digits pick the filament (on_number_key_down()), 1 then 0-6 making 10-16.
            if let digit = press.key.digit { return .filamentDigit(ShortcutAction.FilamentDigit(digit: digit)) }
            return paintTool(press.key, Self.colorTools).map { .selectPaintTool(ShortcutAction.SelectPaintTool(tool: $0)) }
        case .supports: return plain ? paintTool(press.key, Self.supportTools).map { .selectPaintTool(ShortcutAction.SelectPaintTool(tool: $0)) } : nil
        case .seam: return plain ? paintTool(press.key, Self.seamTools).map { .selectPaintTool(ShortcutAction.SelectPaintTool(tool: $0)) } : nil
        // GLGizmoSimplify::on_esc_key_down()
        case .simplify: return press.key == .escape && plain ? .escapeTool : nil
        default: return nil
        }
    }

    private func paintTool(_ key: ShortcutKey, _ tools: LinkedHashMap<ShortcutKey, PaintTool>) -> PaintTool? { tools[key] }

    /// GLCanvas3D::on_key() for Tab and the keys that move: Tab switches between
    /// Prepare and Preview, Shift+Tab collapses the sidebar; on the 3D view the
    /// arrows move the selection and Page Up and Down turn it, on the preview
    /// they move the sliders' thumbs, five times as far with Ctrl or Shift.
    private func navigation(_ press: KeyPress, _ context: ShortcutContext) -> ShortcutAction? {
        let prepare = context.page == .prepare
        if press.key == .tab {
            if press.ctrl || press.alt { return nil }
            // The assembly view's canvas posts no EVT_GLCANVAS_TAB.
            if !press.shift { return !context.assemblyView && press.repeat == 0 ? .switchPrepareAndPreview : nil }
            return press.repeat == 0 ? .collapseSidebar : nil
        }
        if press.alt { return nil }
        if prepare {
            // m_gizmos.is_enabled() && !m_selection.is_empty() && m_canvas_type != CanvasAssembleView
            if !context.selected || context.assemblyView { return nil }
            let fine = press.shift
            switch press.key {
            case .left: return .moveSelection(ShortcutAction.MoveSelection(x: -1, y: 0, fine: fine, cameraSpace: press.ctrl))
            case .right: return .moveSelection(ShortcutAction.MoveSelection(x: 1, y: 0, fine: fine, cameraSpace: press.ctrl))
            case .up: return .moveSelection(ShortcutAction.MoveSelection(x: 0, y: 1, fine: fine, cameraSpace: press.ctrl))
            case .down: return .moveSelection(ShortcutAction.MoveSelection(x: 0, y: -1, fine: fine, cameraSpace: press.ctrl))
            case .pageUp: return .rotateSelection(ShortcutAction.RotateSelection(counterclockwise: true))
            case .pageDown: return .rotateSelection(ShortcutAction.RotateSelection(counterclockwise: false))
            default: return nil
            }
        }
        let increment = press.ctrl || press.shift ? Self.fastSteps : 1
        switch press.key {
        case .up: return .layerStep(ShortcutAction.LayerStep(steps: increment))
        case .down: return .layerStep(ShortcutAction.LayerStep(steps: -increment))
        case .left: return .moveStep(ShortcutAction.MoveStep(steps: -increment))
        case .right: return .moveStep(ShortcutAction.MoveStep(steps: increment))
        case .home: return .movesTo(ShortcutAction.MovesTo(end: false))
        case .end: return .movesTo(ShortcutAction.MovesTo(end: true))
        default: return nil
        }
    }

    /// GLGizmosManager::on_char(): Esc for the open gizmo, 'A' and Delete as it
    /// takes them, then handle_shortcut(): the letter of a gizmo opens it, the
    /// text tool's even with nothing selected, which it then adds.
    private func gizmoChar(_ press: KeyPress, _ context: ShortcutContext) -> ShortcutAction? {
        // HasModifiers(): Ctrl or Alt; Shift is no modifier here.
        if press.ctrl || press.alt { return nil }
        if let tool = context.tool, !context.assemblyView {
            switch press.key {
            case .escape: return .escapeTool
            case .a: return .swallowed
            case .delete, .backspace:
                if tool == .cut || tool == .measure || tool == .assembly { return .toolDelete }
            default: break
            }
        }
        if context.assemblyView || press.repeat > 0 { return nil }
        guard let gizmo = Self.gizmoKeys[press.key] else { return nil }
        return gizmo == .text || context.selected ? .toggleTool(ShortcutAction.ToggleTool(tool: gizmo)) : nil
    }

    /// GLCanvas3D::on_char()
    private func canvasChar(_ press: KeyPress, _ context: ShortcutContext) -> ShortcutAction? {
        let prepare = context.page == .prepare
        // The 3D view's own events, which neither the preview's canvas nor the assembly view's handles.
        let view3D = prepare && !context.assemblyView
        let painting = context.tool?.painting == true
        if press.ctrl && !press.alt {
            switch press.key {
            case .a:
                if !view3D || painting || context.layerEditing { return nil }
                return press.shift ? .selectAll : .selectPlateObjects
            case .c: return view3D && !painting ? .copy : nil
            case .v: return view3D && !painting ? .paste : nil
            case .x: return view3D && !painting ? .cut : nil
            // Undo and Redo of the 3D view and the assembly view alone.
            case .y: return prepare ? .redo : nil
            case .z: return prepare ? .undo : nil
            case .e: return view3D ? .toggleLabels : nil
            case .d: return view3D && press.repeat == 0 ? .deleteAll : nil
            case .k: return view3D && press.repeat == 0 ? .clone : nil
            default: return press.key.digit.flatMap { digit in Self.views[digit].map { .selectView(ShortcutAction.SelectView(view: $0.view)) } }
            }
        }
        if press.alt { return nil }
        let preview = context.page == .preview
        switch press.key {
        // Delete everywhere but on a Mac, where Backspace is the key that deletes.
        case .delete, .backspace: return view3D ? .deleteSelected : nil
        case .escape: return .deselectAll
        case .plus: return view3D ? .increaseInstances : nil
        case .minus: return view3D ? .decreaseInstances : nil
        case .a: return view3D && press.repeat == 0 ? (press.shift ? .arrangePlate : .arrange) : nil
        case .q: return view3D && press.repeat == 0 ? (press.shift ? .orientPlate : .orient) : nil
        case .c: return press.repeat == 0 ? .toggleGcodeWindow : nil
        case .i: return .zoom(ShortcutAction.Zoom(zoomIn: true))
        case .o: return .zoom(ShortcutAction.Zoom(zoomIn: false))
        case .v: return view3D && press.repeat == 0 ? .togglePrintable : nil
        // Preview::update_layers_slider_from_canvas(), which takes no modifiers.
        case .l: return preview && !press.shift && press.repeat == 0 ? .toggleOneLayer : nil
        // GLCanvas3D::on_key(): Shift+G (Ctrl+G is the char hook's export) asks for a layer to go to.
        case .g: return preview && press.shift && press.repeat == 0 ? .goToLayer : nil
        // Shortcut::ToggleBeltRawGcode, the preview's B: the raw G-code of a belt print or its designed view.
        case .b: return preview && !press.shift && press.repeat == 0 ? .toggleBeltRawGcode : nil
        default: return press.key.digit.flatMap { digit in view3D && press.repeat == 0 ? .filamentDigit(ShortcutAction.FilamentDigit(digit: digit)) : nil }
        }
    }

    private final class View: Sendable {
        let view: CameraView?

        init(_ view: CameraView?) {
            self.view = view
        }
    }

    // The companion object.

    private static let arrows: Set<ShortcutKey> = [.up, .down, .left, .right]
    private static let navigationKeys: Set<ShortcutKey> = arrows.union([.tab, .home, .end, .pageUp, .pageDown])

    /// Ctrl or Shift with the keys that move the sliders: "Move slider 5x faster".
    private static let fastSteps = 5

    /// Ctrl+0 to Ctrl+6: select_view() of "plate" (with zoom_to_bed()), "top", "bottom", "front", "rear", "left" and "right".
    private static let views: LinkedHashMap<Int, View> = [
        0: View(nil),
        1: View(.top),
        2: View(.bottom),
        3: View(.front),
        4: View(.rear),
        5: View(.left),
        6: View(.right),
    ]

    /// GLGizmoBase::m_shortcut_key of the gizmos an FFF printer has, in GLGizmosManager's order.
    private static let gizmoKeys: LinkedHashMap<ShortcutKey, CanvasTool> = [
        .m: .move,
        .r: .rotate,
        .s: .scale,
        .f: .layOnFace,
        .c: .cut,
        .b: .meshBoolean,
        .l: .supports,
        .p: .seam,
        .h: .fuzzySkin,
        .n: .color,
        .t: .text,
        .u: .measure,
        .y: .assembly,
        .e: .brimEars,
    ]

    /// GLGizmoMmuSegmentation::on_key_down_select_tool_type(): Fill, Triangle, Sphere, Circle, Height Range and Gap Fill.
    private static let colorTools: LinkedHashMap<ShortcutKey, PaintTool> = [
        .f: .bucket,
        .t: .triangle,
        .s: .brush,
        .c: .circle,
        .h: .heightRange,
        .g: .gapFill,
    ]

    /// GLGizmoFdmSupports::on_key_down_select_tool_type(): Fill, Sphere, Circle and Gap Fill.
    private static let supportTools: LinkedHashMap<ShortcutKey, PaintTool> = [
        .f: .fill,
        .s: .brush,
        .c: .circle,
        .g: .gapFill,
    ]

    /// GLGizmoSeam::on_key_down_select_tool_type(): Sphere and Circle.
    private static let seamTools: LinkedHashMap<ShortcutKey, PaintTool> = [
        .s: .brush,
        .c: .circle,
    ]
}

/// m_timer_set_color of GLCanvas3D (and of GLGizmosManager for the colour
/// tool): '1' waits [waitMillis] for a second digit, so 1 then 0 to 6 makes 10
/// to 16; once the wait is over the '1' stands alone. Any other digit, or one
/// after the wait, stands for itself. The times are the caller's clock.
public final class FilamentDigits: Sendable {
    private let waitingSince = Mutex<Int64?>(nil)

    public init() {}

    /// The filament [digit] at [now] makes, or null while '1' waits for a second digit.
    public func press(_ digit: Int, now: Int64) -> Int? {
        waitingSince.withLock { waitingSince in
            let waiting = waitingSince.flatMap { now - $0 < Self.waitMillis ? $0 : nil }
            waitingSince = nil
            if waiting == nil && digit == 1 {
                waitingSince = now
                return nil
            }
            if waiting != nil && digit < 7 { return digit + 10 }
            return digit
        }
    }

    /// on_set_color_timer(): the '1' that waited at [now] stands alone, null when none waits or it is too early.
    public func expire(now: Int64) -> Int? {
        waitingSince.withLock { waitingSince in
            guard let since = waitingSince else { return nil }
            if now - since < Self.waitMillis { return nil }
            waitingSince = nil
            return 1
        }
    }

    // The companion object.

    /// m_timer_set_color.StartOnce(500)
    public static let waitMillis: Int64 = 500
}
