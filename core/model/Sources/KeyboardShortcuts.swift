// Port of :core:model KeyboardShortcuts.kt of the Android version.
//
// iOS: KeyPress shares its name with SwiftUI's; a file that imports both
// modules writes CoreModel.KeyPress, as it writes CoreModel.Axis.

/// A key OrcaSlicer's shortcuts name: wxKeyCode's letters, digits and WXK_ keys.
public enum ShortcutKey: Hashable, Sendable, CaseIterable {
    case a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r, s, t, u, v, w, x, y, z
    case digit0, digit1, digit2, digit3, digit4, digit5, digit6, digit7, digit8, digit9
    case tab, delete, backspace, escape, up, down, left, right, home, end, pageUp, pageDown

    /// The characters '+', '-' and '?', wherever the keyboard has them.
    case plus, minus, questionMark

    /// WXK_SPACE, which opens the Speed Dial (Shortcut::SpeedDial).
    case space

    /// The digit of a digit key, null for any other.
    public var digit: Int? {
        (ShortcutKey.digit0.ordinal...ShortcutKey.digit9.ordinal).contains(ordinal) ? ordinal - ShortcutKey.digit0.ordinal : nil
    }

    public var letter: Bool { ordinal <= ShortcutKey.z.ordinal }

    public static func ofDigit(_ digit: Int) -> ShortcutKey { allCases[digit0.ordinal + digit] }
}

/// A key going down ([down]), or up, with the modifiers held: Ctrl (wxMOD_CONTROL,
/// which CmdDown() is off a Mac), Shift and Alt; [repeat] counts the times a
/// held key repeated.
public struct KeyPress: Hashable, Sendable {
    public var key: ShortcutKey
    public var down: Bool
    public var ctrl: Bool
    public var shift: Bool
    public var alt: Bool
    public var `repeat`: Int

    public init(key: ShortcutKey, down: Bool = true, ctrl: Bool = false, shift: Bool = false, alt: Bool = false, repeat: Int = 0) {
        self.key = key
        self.down = down
        self.ctrl = ctrl
        self.shift = shift
        self.alt = alt
        self.repeat = `repeat`
    }
}

/// The workspace's tab the keys go to: the 3D view's (tp3DEditor), the preview's (tpPreview), or another.
public enum ShortcutPage: Hashable, Sendable, CaseIterable { case prepare, preview, other }

/// GLGizmosManager::EType of the tool open on the Prepare page's canvas.
public enum CanvasTool: Hashable, Sendable, CaseIterable {
    case move, rotate, scale, layOnFace, cut, meshBoolean
    case supports, seam, fuzzySkin, color
    case text, svg, measure, assembly, brimEars, simplify

    /// GLGizmoPainterBase: the painting tools, which take Ctrl+A, C, V and X from the canvas.
    public var painting: Bool { self == .supports || self == .seam || self == .fuzzySkin || self == .color }
}

/// What decides where a key goes: the tab shown, a page over the workspace
/// ([covered], whose own keys these are), a text field taking the keys
/// ([typing], ImGui's WantCaptureKeyboard or a wxTextCtrl with the focus), and
/// the canvas holding the keyboard focus ([canvasFocused]); then what the
/// Prepare page's canvas shows: the open [tool], whether anything is
/// [selected], the variable layer height, the arrange options and the assembly view.
public struct ShortcutContext: Hashable, Sendable {
    public var page: ShortcutPage
    public var covered: Bool
    public var typing: Bool
    public var canvasFocused: Bool
    public var tool: CanvasTool?
    public var selected: Bool
    public var layerEditing: Bool
    public var arrangeOpen: Bool
    public var assemblyView: Bool

    public init(
        page: ShortcutPage,
        covered: Bool = false,
        typing: Bool = false,
        canvasFocused: Bool = false,
        tool: CanvasTool? = nil,
        selected: Bool = false,
        layerEditing: Bool = false,
        arrangeOpen: Bool = false,
        assemblyView: Bool = false
    ) {
        self.page = page
        self.covered = covered
        self.typing = typing
        self.canvasFocused = canvasFocused
        self.tool = tool
        self.selected = selected
        self.layerEditing = layerEditing
        self.arrangeOpen = arrangeOpen
        self.assemblyView = assemblyView
    }
}

/// What a key asks of the app: MainFrame's menus and char hook, GLCanvas3D's on_char() and on_key(), its gizmos' and the preview's sliders'.
public enum ShortcutAction: Hashable, Sendable {
    // MainFrame's wxEVT_CHAR_HOOK
    case newProject
    case openProject
    case saveProject
    case saveProjectAs
    case importModels
    case exportSlicedFile
    case slicePlate
    case printPlate
    case preferences

    /// The tab bar's Ctrl+Tab ("Switch table page"), and back with Shift.
    case switchTab(SwitchTab)

    /// Help's "Keyboard Shortcuts" (EVT_GLCANVAS_QUESTION_MARK).
    case showShortcuts

    // GLCanvas3D::on_key()
    /// EVT_GLCANVAS_TAB: Plater::priv::select_next_view_3D().
    case switchPrepareAndPreview

    /// EVT_GLCANVAS_COLLAPSE_SIDEBAR
    case collapseSidebar

    /// TranslationProcessor: the selection moves by [x] and [y] steps of 10 mm, of 1 mm when [fine], along the camera's axes with [cameraSpace].
    case moveSelection(MoveSelection)

    /// Page Up and Page Down: the selection turns by 45° about Z, counterclockwise when [counterclockwise].
    case rotateSelection(RotateSelection)

    /// The arrow or page key let go: do_move("Tool Move") or do_rotate("Tool Rotate") of what the keys did.
    case endKeyManipulation

    // GLGizmosManager::on_key() and on_char()
    /// GLGizmoCut3D::shift_cut(): the plane moves by [millimeters] along its normal.
    case shiftCutPlane(ShiftCutPlane)

    /// on_key_down_select_tool_type() of the painting gizmos.
    case selectPaintTool(SelectPaintTool)

    /// Esc with a gizmo open: GLGizmoMeasure's and GLGizmoAssembly's own, or reset_all_states().
    case escapeTool

    /// Delete with the cut, measure or assembly gizmo open (SLAGizmoEventType::Delete).
    case toolDelete

    /// handle_shortcut(): the gizmo with that key opens, or closes when it is open.
    case toggleTool(ToggleTool)

    /// A key the open gizmo takes without doing anything with it, as 'A' while it runs.
    case swallowed

    // GLCanvas3D::on_char()
    /// _deactivate_arrange_menu()
    case closeArrangeOptions
    case deselectAll
    case deleteSelected
    case deleteAll
    /// EVT_GLCANVAS_SELECT_CURR_PLATE_ALL
    case selectPlateObjects
    case selectAll
    case copy
    case paste
    case cut
    case clone
    case undo
    case redo
    case toggleLabels

    /// select_view(): a view of the camera, or null for "plate" with zoom_to_bed().
    case selectView(SelectView)

    case arrange
    case arrangePlate
    case orient
    case orientPlate

    /// A digit, which m_timer_set_color reads with the one before it: the
    /// filament of the selected items (set_extruder_for_selected_items()), or
    /// the one the colour tool paints with (on_number_key_down(), 0 for none).
    case filamentDigit(FilamentDigit)

    case increaseInstances
    case decreaseInstances

    /// _update_camera_zoom(1.0) and (-1.0).
    case zoom(Zoom)

    /// EVT_GLCANVAS_PRINTABLE: ObjectList::toggle_printable_state().
    case togglePrintable

    /// GUI_App::toggle_show_gcode_window()
    case toggleGcodeWindow

    // The preview's sliders
    /// The layer slider's active thumb by [steps] layers.
    case layerStep(LayerStep)

    /// The moves slider by [steps] moves, on to the next or the previous layer at its ends.
    case moveStep(MoveStep)

    /// Home and End: the moves slider at its start ([end] false) or its end.
    case movesTo(MovesTo)

    /// IMSlider::switch_one_layer_mode()
    case toggleOneLayer

    /// IMSlider::show_go_to_layer()
    case goToLayer

    /// Shortcut::ToggleBeltRawGcode: GCodeViewer::toggle_belt_show_designed() of a belt G-code.
    case toggleBeltRawGcode

    // Shortcut::SpeedDial, and the commands of the Speed Dial's catalog (NativeCommands.cpp) that
    // run what a menu, a toolbar or a tool's window of the page shown runs. A page that cannot
    // do one says why through KeyboardShortcuts.report(), as the command's AppActionRunResult.
    /// Space: GUI_App::open_speed_dial().
    case openSpeedDial

    /// obj_mirror_x, _y and _z: Plater::mirror() of the selection.
    case mirrorSelection(MirrorSelection)

    /// obj_split_objects and obj_split_parts: Plater::split_object() and split_volume().
    case splitSelection(SplitSelection)

    /// obj_center: Plater::center_selection().
    case centerSelection

    /// obj_drop: Plater::drop_selection().
    case dropSelection

    /// add_primitive_*: ObjectList::load_generic_subobject() of the shape named by its msgid ("Cube").
    case addPrimitive(AddPrimitive)

    /// add_primitive_text and add_primitive_svg: MenuFactory::add_text_volume() and add_svg_volume() of a new object.
    case addText
    case addSvg

    /// add_handy_*: MenuFactory::load_handy_model().
    case addHandyModel(AddHandyModel)

    /// plate_add, plate_duplicate, plate_delete, plate_rename and plate_toggle_lock, of the current plate.
    case addPlate
    case duplicatePlate
    case deletePlate
    case renamePlate
    case togglePlateLock

    /// plate_goto: Plater::select_plate() of the plate at [index], kept within the plates.
    case selectPlate(SelectPlate)

    /// view_fit_bed: GLCanvas3D::zoom_to_bed().
    case fitBedToView

    /// view_toggle_perspective: Camera::select_next_type().
    case togglePerspective

    /// go_to_layer: the layer slider's upper thumb at [percent] of its range (NativeCommands' go_to_layer()).
    case goToLayerPercent(GoToLayerPercent)

    /// calib_*: MainFrame::run_calibration(), the Calibration menu's dialog of [kind].
    case calibrate(Calibrate)

    /// export_gcode, export_all_sliced_file, export_stl, export_stl_multi, export_drc_*, export_3mf and export_toolpaths_obj.
    case exportGcode
    case exportAllSlicedFiles
    case exportMeshes(ExportMeshes)
    case exportGeneric3mf
    case exportToolpaths

    /// export_config: MainFrame::export_config(), the Export Preset Bundle dialog.
    case exportPresetBundle

    /// import_zip_archive and import_configs: Plater::import_zip_archive() and MainFrame::load_config_file().
    case importZipArchive
    case importConfigs

    /// preset_bundle: GUI_App::open_presetbundledialog().
    case openPresetBundles

    /// help_tip_of_the_day: DailyTipsWindow::open().
    case showTipOfTheDay

    public struct SwitchTab: Hashable, Sendable {
        public var forward: Bool

        public init(forward: Bool) {
            self.forward = forward
        }
    }

    public struct MoveSelection: Hashable, Sendable {
        public var x: Int
        public var y: Int
        public var fine: Bool
        public var cameraSpace: Bool

        public init(x: Int, y: Int, fine: Bool, cameraSpace: Bool) {
            self.x = x
            self.y = y
            self.fine = fine
            self.cameraSpace = cameraSpace
        }
    }

    public struct RotateSelection: Hashable, Sendable {
        public var counterclockwise: Bool

        public init(counterclockwise: Bool) {
            self.counterclockwise = counterclockwise
        }
    }

    public struct ShiftCutPlane: Hashable, Sendable {
        public var millimeters: Double

        public init(millimeters: Double) {
            self.millimeters = millimeters
        }
    }

    public struct SelectPaintTool: Hashable, Sendable {
        public var tool: PaintTool

        public init(tool: PaintTool) {
            self.tool = tool
        }
    }

    public struct ToggleTool: Hashable, Sendable {
        public var tool: CanvasTool

        public init(tool: CanvasTool) {
            self.tool = tool
        }
    }

    public struct SelectView: Hashable, Sendable {
        public var view: CameraView?

        public init(view: CameraView?) {
            self.view = view
        }
    }

    public struct FilamentDigit: Hashable, Sendable {
        public var digit: Int

        public init(digit: Int) {
            self.digit = digit
        }
    }

    public struct Zoom: Hashable, Sendable {
        public var zoomIn: Bool

        public init(zoomIn: Bool) {
            self.zoomIn = zoomIn
        }
    }

    public struct LayerStep: Hashable, Sendable {
        public var steps: Int

        public init(steps: Int) {
            self.steps = steps
        }
    }

    public struct MoveStep: Hashable, Sendable {
        public var steps: Int

        public init(steps: Int) {
            self.steps = steps
        }
    }

    public struct MovesTo: Hashable, Sendable {
        public var end: Bool

        public init(end: Bool) {
            self.end = end
        }
    }

    public struct MirrorSelection: Hashable, Sendable {
        public var axis: Axis

        public init(axis: Axis) {
            self.axis = axis
        }
    }

    public struct SplitSelection: Hashable, Sendable {
        public var toObjects: Bool

        public init(toObjects: Bool) {
            self.toObjects = toObjects
        }
    }

    public struct AddPrimitive: Hashable, Sendable {
        public var shape: String

        public init(shape: String) {
            self.shape = shape
        }
    }

    public struct AddHandyModel: Hashable, Sendable {
        public var model: HandyModel

        public init(model: HandyModel) {
            self.model = model
        }
    }

    public struct SelectPlate: Hashable, Sendable {
        public var index: Int

        public init(index: Int) {
            self.index = index
        }
    }

    public struct GoToLayerPercent: Hashable, Sendable {
        public var percent: Double

        public init(percent: Double) {
            self.percent = percent
        }
    }

    public struct Calibrate: Hashable, Sendable {
        public var kind: CalibrationKind

        public init(kind: CalibrationKind) {
            self.kind = kind
        }
    }

    public struct ExportMeshes: Hashable, Sendable {
        public var format: MeshFormat
        public var multi: Bool

        public init(format: MeshFormat, multi: Bool) {
            self.format = format
            self.multi = multi
        }
    }
}

/// How a row of the shortcuts list names its keys.
public enum ShortcutKeys: Hashable, Sendable {
    /// A key and the modifiers held with it, which the list writes as OrcaSlicer composes it ("Ctrl+Shift+S").
    case combo(Combo)

    /// Keys named in words, an msgid of OrcaSlicer's own ("Mouse wheel"), after the [prefix] of the modifiers.
    case words(Words)

    public struct Combo: Hashable, Sendable {
        public var key: ShortcutKey
        public var ctrl: Bool
        public var shift: Bool
        public var alt: Bool

        public init(key: ShortcutKey, ctrl: Bool = false, shift: Bool = false, alt: Bool = false) {
            self.key = key
            self.ctrl = ctrl
            self.shift = shift
            self.alt = alt
        }
    }

    public struct Words: Hashable, Sendable {
        public var msgid: String
        public var prefix: String

        public init(msgid: String, prefix: String = "") {
            self.msgid = msgid
            self.prefix = prefix
        }
    }
}

/// A row of KBShortcutsDialog: the keys, and the msgid of what they do.
public struct ShortcutRow: Hashable, Sendable {
    public var keys: ShortcutKeys
    public var description: String

    public init(keys: ShortcutKeys, description: String) {
        self.keys = keys
        self.description = description
    }
}

/// A page of KBShortcutsDialog: the msgid of its button, and its rows.
public struct ShortcutGroup: Hashable, Sendable {
    public var title: String
    public var rows: [ShortcutRow]

    public init(title: String, rows: [ShortcutRow]) {
        self.title = title
        self.rows = rows
    }
}

/// KBShortcutsDialog::fill_shortcuts(): OrcaSlicer's list of shortcuts, which "?" and Help's "Keyboard Shortcuts" show.
public enum OrcaKeyboardShortcuts {
    /// shortkey_ctrl_prefix() and shortkey_alt_prefix() off a Mac, and L("Shift+").
    public static let ctrl = "Ctrl+"
    public static let alt = "Alt+"
    public static let shift = "Shift+"

    /// mouse_actions: what left_mouse_drag_action and its kin name ("2", "1" and "1" by default, AppConfig::set_defaults()).
    private static let rotateView = "Rotate View"
    private static let panView = "Pan View"

    private static func combo(_ key: ShortcutKey, ctrl: Bool = false, shift: Bool = false, alt: Bool = false) -> ShortcutKeys {
        .combo(ShortcutKeys.Combo(key: key, ctrl: ctrl, shift: shift, alt: alt))
    }

    private static func row(_ keys: ShortcutKeys, _ description: String) -> ShortcutRow { ShortcutRow(keys: keys, description: description) }

    private static func row(_ words: String, _ description: String, _ prefix: String = "") -> ShortcutRow {
        ShortcutRow(keys: .words(ShortcutKeys.Words(msgid: words, prefix: prefix)), description: description)
    }

    public static let groups: [ShortcutGroup] = [
        ShortcutGroup(
            title: "Global",
            rows: [
                row(combo(.n, ctrl: true), "New Project"),
                row(combo(.o, ctrl: true), "Open Project"),
                row(combo(.s, ctrl: true), "Save Project"),
                row(combo(.s, ctrl: true, shift: true), "Save Project as"),
                row(combo(.i, ctrl: true), "Import geometry data from STL/STEP/3MF/OBJ/AMF files"),
                row(combo(.g, ctrl: true), "Export plate sliced file"),
                row(combo(.r, ctrl: true), "Slice plate"),
                row(combo(.g, ctrl: true, shift: true), "Print plate"),
                row(combo(.x, ctrl: true), "Cut"),
                row(combo(.c, ctrl: true), "Copy to clipboard"),
                row(combo(.v, ctrl: true), "Paste from clipboard"),
                row(combo(.p, ctrl: true), "Preferences"),
                // "Show/Hide 3Dconnexion devices settings dialog" (Ctrl+M) is left out: the app has no 3Dconnexion devices.
                row(combo(.tab, ctrl: true), "Switch table page"),
                row(combo(.delete), "Delete selected"),
                row(combo(.questionMark), "Show keyboard shortcuts list"),
                // The Speed Dial section: Shortcut::SpeedDial, and the keys the dial takes while it is open.
                row(combo(.space), "Open the Speed Dial"),
                row("1-9, 0", "Run favorite 1 to 10", alt),
                row(combo(.b, ctrl: true), "Pin or unpin the selected action"),
            ]
        ),
        ShortcutGroup(
            title: "Prepare",
            rows: [
                row("Left mouse button", rotateView),
                row("Middle mouse button", panView),
                row("Right mouse button", panView),
                row("Mouse wheel", "Zoom View"),
                row(combo(.a), "Arrange all objects"),
                row(combo(.a, shift: true), "Arrange objects on selected plates"),
                row(
                    combo(.q),
                    "Auto orients selected objects or all objects. If there are selected objects, it just orients the selected ones. "
                        + "Otherwise, it will orient all objects in the current project."
                ),
                row(combo(.q, shift: true), "Auto orients all objects on the active plate."),
                row(combo(.tab, shift: true), "Collapse/Expand the sidebar"),
                row("Any arrow", "Movement in camera space", ctrl),
                row("Left mouse button", "Select multiple objects", ctrl),
                row("Left mouse button", "Select objects by rectangle", shift),
                row(combo(.up), "Move selection 10 mm in positive Y direction"),
                row(combo(.down), "Move selection 10 mm in negative Y direction"),
                row(combo(.left), "Move selection 10 mm in negative X direction"),
                row(combo(.right), "Move selection 10 mm in positive X direction"),
                row("Any arrow", "Movement step set to 1 mm", shift),
                row(combo(.escape), "Deselect all"),
                row("1-9", "Keyboard 1-9: set filament for object/part"),
                row(combo(.digit0, ctrl: true), "Camera view - Default"),
                row(combo(.digit1, ctrl: true), "Camera view - Top"),
                row(combo(.digit2, ctrl: true), "Camera view - Bottom"),
                row(combo(.digit3, ctrl: true), "Camera view - Front"),
                row(combo(.digit4, ctrl: true), "Camera view - Behind"),
                row(combo(.digit5, ctrl: true), "Camera Angle - Left side"),
                row(combo(.digit6, ctrl: true), "Camera Angle - Right side"),
                row(combo(.a, ctrl: true), "Select all objects"),
                row(combo(.d, ctrl: true), "Delete all"),
                row(combo(.z, ctrl: true), "Undo"),
                row(combo(.y, ctrl: true), "Redo"),
                row(combo(.m), "Gizmo move"),
                row(combo(.r), "Gizmo rotate"),
                row(combo(.s), "Gizmo scale"),
                row(combo(.f), "Gizmo place face on bed"),
                row(combo(.c), "Gizmo cut"),
                row(combo(.b), "Gizmo mesh boolean"),
                row(combo(.h), "Gizmo FDM paint-on fuzzy skin"),
                row(combo(.l), "Gizmo SLA support points"),
                row(combo(.p), "Gizmo FDM paint-on seam"),
                row(combo(.t), "Gizmo text emboss/engrave"),
                row(combo(.u), "Gizmo measure"),
                row(combo(.y), "Gizmo assemble"),
                row(combo(.e), "Gizmo brim ears"),
                row(combo(.i), "Zoom in"),
                row(combo(.o), "Zoom out"),
                row(combo(.v), "Toggle printable for object/part"),
                row(combo(.tab), "Switch between Prepare/Preview"),
            ]
        ),
        ShortcutGroup(
            title: "Toolbar",
            rows: [
                row(combo(.escape), "Deselect all"),
                row(.words(ShortcutKeys.Words(msgid: shift)), "Move: press to snap by 1mm"),
                row("Mouse wheel", "Support/Color Painting: adjust pen radius", ctrl),
                row("Mouse wheel", "Support/Color Painting: adjust section position", alt),
            ]
        ),
        ShortcutGroup(
            title: "Objects list",
            rows: [
                row("1-9", "Set extruder number for the objects and parts"),
                row("Del", "Delete objects, parts, modifiers"),
                row(combo(.escape), "Deselect all"),
                row(combo(.c, ctrl: true), "Copy to clipboard"),
                row(combo(.v, ctrl: true), "Paste from clipboard"),
                row(combo(.x, ctrl: true), "Cut"),
                row(combo(.a, ctrl: true), "Select all objects"),
                row(combo(.k, ctrl: true), "Clone selected"),
                row(combo(.z, ctrl: true), "Undo"),
                row(combo(.y, ctrl: true), "Redo"),
                row("Space", "Select the object/part and press space to change the name"),
                row("Mouse click", "Select the object/part and mouse click to change the name"),
            ]
        ),
        ShortcutGroup(
            title: "Preview",
            rows: [
                row(combo(.up), "Vertical slider - Move active thumb Up"),
                row(combo(.down), "Vertical slider - Move active thumb Down"),
                row(combo(.left), "Horizontal slider - Move active thumb Left"),
                row(combo(.right), "Horizontal slider - Move active thumb Right"),
                row(combo(.l), "On/Off one layer mode of the vertical slider"),
                row(combo(.c), "On/Off G-code window"),
                row(combo(.b), "Show raw G-code (belt only)"),
                row(combo(.tab), "Switch between Prepare/Preview"),
                row("Any arrow", "Move slider 5x faster", shift),
                row("Mouse wheel", "Move slider 5x faster", shift),
                row("Any arrow", "Move slider 5x faster", ctrl),
                row("Mouse wheel", "Move slider 5x faster", ctrl),
                row(combo(.home), "Horizontal slider - Move to start position"),
                row(combo(.end), "Horizontal slider - Move to last position"),
            ]
        ),
    ]

    /// The keys of a row as KBShortcutsDialog composes them, before _() takes
    /// the whole: the prefixes, then the key's own name, OrcaSlicer's msgid
    /// for a key it names in words (L("Tab"), L("Del")).
    public static func label(_ keys: ShortcutKeys) -> String {
        switch keys {
        case .words(let words):
            return words.prefix + words.msgid
        case .combo(let combo):
            var label = ""
            if combo.ctrl { label += ctrl }
            if combo.alt { label += alt }
            if combo.shift { label += shift }
            label += keyName(combo.key)
            return label
        }
    }

    /// What KBShortcutsDialog calls a key.
    public static func keyName(_ key: ShortcutKey) -> String {
        if key.letter { return key.name }
        if let digit = key.digit { return String(digit) }
        switch key {
        case .tab: return "Tab"
        case .delete: return "Del"
        case .backspace: return "Backspace"
        case .escape: return "Esc"
        case .up: return "Arrow Up"
        case .down: return "Arrow Down"
        case .left: return "Arrow Left"
        case .right: return "Arrow Right"
        case .home: return "Home"
        case .end: return "End"
        case .pageUp: return "Page Up"
        case .pageDown: return "Page Down"
        case .plus: return "+"
        case .minus: return "-"
        case .space: return "Space"
        default: return "?"
        }
    }
}
