import CoreModel
import Domain
import Testing

/// Where a key goes: MainFrame's char hook, the gizmos' and the canvas's
/// on_key() and on_char(), and the preview's sliders.
@Suite struct KeyboardShortcutsTests {
    private let resolve = ResolveShortcutUseCase()
    private let prepare = ShortcutContext(page: .prepare, canvasFocused: true, selected: true)
    private let preview = ShortcutContext(page: .preview, canvasFocused: true)

    private func key(_ key: ShortcutKey, ctrl: Bool = false, shift: Bool = false, alt: Bool = false, down: Bool = true) -> KeyPress {
        KeyPress(key: key, down: down, ctrl: ctrl, shift: shift, alt: alt)
    }

    @Test func charHookWorksOnEveryTabAndWhileTyping() {
        let home = ShortcutContext(page: .other)
        #expect(resolve(key(.n, ctrl: true), home) == .newProject)
        #expect(resolve(key(.s, ctrl: true, shift: true), copy(prepare) { $0.typing = true }) == .saveProjectAs)
        #expect(resolve(key(.s, ctrl: true), preview) == .saveProject)
        #expect(resolve(key(.g, ctrl: true, shift: true), prepare) == .printPlate)
        #expect(resolve(key(.g, ctrl: true), prepare) == .exportSlicedFile)
        #expect(resolve(key(.r, ctrl: true), home) == .slicePlate)
        #expect(resolve(key(.tab, ctrl: true, shift: true), home) == .switchTab(ShortcutAction.SwitchTab(forward: false)))
        // A page over the workspace keeps its keys.
        #expect(resolve(key(.n, ctrl: true), copy(home) { $0.covered = true }) == nil)
    }

    @Test func aTextFieldKeepsTheCanvasKeys() {
        let typing = copy(prepare) { $0.typing = true }
        #expect(resolve(key(.m), typing) == nil)
        #expect(resolve(key(.delete), typing) == nil)
        #expect(resolve(key(.c, ctrl: true), typing) == nil)
        #expect(resolve(key(.questionMark, shift: true), typing) == nil)
    }

    @Test func gizmoLettersNeedASelectionButTheText() {
        #expect(resolve(key(.m), prepare) == .toggleTool(ShortcutAction.ToggleTool(tool: .move)))
        #expect(resolve(key(.l), prepare) == .toggleTool(ShortcutAction.ToggleTool(tool: .supports)))
        // Shift is no modifier to handle_shortcut().
        #expect(resolve(key(.s, shift: true), prepare) == .toggleTool(ShortcutAction.ToggleTool(tool: .scale)))
        let nothing = copy(prepare) { $0.selected = false }
        #expect(resolve(key(.m), nothing) == nil)
        #expect(resolve(key(.t), nothing) == .toggleTool(ShortcutAction.ToggleTool(tool: .text)))
        // Without a selection C falls through to the canvas: the G-code window.
        #expect(resolve(key(.c), nothing) == .toggleGcodeWindow)
        // The preview's canvas has no gizmos.
        #expect(resolve(key(.m), preview) == nil)
    }

    @Test func theOpenGizmoTakesItsKeysFirst() {
        let supports = copy(prepare) { $0.tool = .supports }
        #expect(resolve(key(.s), supports) == .selectPaintTool(ShortcutAction.SelectPaintTool(tool: .brush)))
        #expect(resolve(key(.f), supports) == .selectPaintTool(ShortcutAction.SelectPaintTool(tool: .fill)))
        // A painting gizmo takes Ctrl+A, C, V and X from the canvas.
        #expect(resolve(key(.c, ctrl: true), supports) == nil)
        #expect(resolve(key(.a, ctrl: true), supports) == nil)
        let color = copy(prepare) { $0.tool = .color }
        #expect(resolve(key(.h), color) == .selectPaintTool(ShortcutAction.SelectPaintTool(tool: .heightRange)))
        #expect(resolve(key(.digit3), color) == .filamentDigit(ShortcutAction.FilamentDigit(digit: 3)))
        // The fuzzy skin tool has no keys of its own: S opens the scale gizmo.
        #expect(resolve(key(.s), copy(prepare) { $0.tool = .fuzzySkin }) == .toggleTool(ShortcutAction.ToggleTool(tool: .scale)))
        let cut = copy(prepare) { $0.tool = .cut }
        #expect(resolve(key(.up), cut) == .shiftCutPlane(ShortcutAction.ShiftCutPlane(millimeters: 1.0)))
        #expect(resolve(key(.delete), cut) == .toolDelete)
        #expect(resolve(key(.escape), cut) == .escapeTool)
        // 'A' while a gizmo runs arranges nothing.
        #expect(resolve(key(.a), cut) == .swallowed)
        #expect(resolve(key(.escape), copy(prepare) { $0.tool = .simplify }) == .escapeTool)
    }

    @Test func canvasCharacters() {
        #expect(resolve(key(.a), prepare) == .arrange)
        #expect(resolve(key(.a, shift: true), prepare) == .arrangePlate)
        #expect(resolve(key(.q, shift: true), prepare) == .orientPlate)
        #expect(resolve(key(.a, ctrl: true), prepare) == .selectPlateObjects)
        #expect(resolve(key(.a, ctrl: true, shift: true), prepare) == .selectAll)
        #expect(resolve(key(.a, ctrl: true), copy(prepare) { $0.layerEditing = true }) == nil)
        #expect(resolve(key(.digit0, ctrl: true), prepare) == .selectView(ShortcutAction.SelectView(view: nil)))
        #expect(resolve(key(.digit4, ctrl: true), preview) == .selectView(ShortcutAction.SelectView(view: .rear)))
        #expect(resolve(key(.digit7), prepare) == .filamentDigit(ShortcutAction.FilamentDigit(digit: 7)))
        #expect(resolve(key(.backspace), prepare) == .deleteSelected)
        #expect(resolve(key(.plus, shift: true), prepare) == .increaseInstances)
        #expect(resolve(key(.o), preview) == .zoom(ShortcutAction.Zoom(zoomIn: false)))
        #expect(resolve(key(.questionMark, shift: true), ShortcutContext(page: .other)) == .showShortcuts)
        #expect(resolve(key(.escape), copy(prepare) { $0.arrangeOpen = true }) == .closeArrangeOptions)
        #expect(resolve(key(.escape), prepare) == .deselectAll)
        // Undo and Redo of the 3D view and the assembly view, not the preview's.
        #expect(resolve(key(.z, ctrl: true), copy(prepare) { $0.assemblyView = true }) == .undo)
        #expect(resolve(key(.z, ctrl: true), preview) == nil)
        #expect(resolve(key(.delete), copy(prepare) { $0.assemblyView = true }) == nil)
    }

    @Test func theNavigationKeysWantTheCanvasFocused() {
        #expect(resolve(key(.tab), prepare) == .switchPrepareAndPreview)
        #expect(resolve(key(.tab, shift: true), preview) == .collapseSidebar)
        #expect(resolve(key(.tab), copy(prepare) { $0.canvasFocused = false }) == nil)
        #expect(resolve(key(.up), prepare) == .moveSelection(ShortcutAction.MoveSelection(x: 0, y: 1, fine: false, cameraSpace: false)))
        #expect(resolve(key(.left, ctrl: true, shift: true), prepare) == .moveSelection(ShortcutAction.MoveSelection(x: -1, y: 0, fine: true, cameraSpace: true)))
        #expect(resolve(key(.pageUp), prepare) == .rotateSelection(ShortcutAction.RotateSelection(counterclockwise: true)))
        #expect(resolve(key(.up), copy(prepare) { $0.selected = false }) == nil)
        #expect(resolve(key(.up, down: false), prepare) == .endKeyManipulation)
        #expect(resolve(key(.up, shift: true), preview) == .layerStep(ShortcutAction.LayerStep(steps: 5)))
        #expect(resolve(key(.left), preview) == .moveStep(ShortcutAction.MoveStep(steps: -1)))
        #expect(resolve(key(.end), preview) == .movesTo(ShortcutAction.MovesTo(end: true)))
        #expect(resolve(key(.l), preview) == .toggleOneLayer)
        #expect(resolve(key(.g, shift: true), preview) == .goToLayer)
        #expect(resolve(key(.b), preview) == .toggleBeltRawGcode)
    }

    @Test func oneThenADigitMakesTenToSixteen() {
        let digits = FilamentDigits()
        #expect(digits.press(1, now: 0) == nil)
        #expect(digits.press(2, now: 300) == 12)
        #expect(digits.press(1, now: 1000) == nil)
        #expect(digits.expire(now: 1200) == nil)
        #expect(digits.expire(now: 1500) == 1)
        #expect(digits.press(1, now: 2000) == nil)
        // 7, 8 and 9 stand for themselves, the '1' lost.
        #expect(digits.press(8, now: 2100) == 8)
        #expect(digits.press(3, now: 2200) == 3)
        #expect(digits.press(1, now: 3000) == nil)
        #expect(digits.press(4, now: 3600) == 4)
    }

    @Test func theListWritesKeysAsOrcaSlicerComposesThem() {
        #expect(OrcaKeyboardShortcuts.label(.combo(ShortcutKeys.Combo(key: .s, ctrl: true, shift: true))) == "Ctrl+Shift+S")
        #expect(OrcaKeyboardShortcuts.label(.combo(ShortcutKeys.Combo(key: .delete))) == "Del")
        #expect(OrcaKeyboardShortcuts.label(.words(ShortcutKeys.Words(msgid: "Any arrow", prefix: OrcaKeyboardShortcuts.ctrl))) == "Ctrl+Any arrow")
        #expect(OrcaKeyboardShortcuts.groups.map(\.title) == ["Global", "Prepare", "Toolbar", "Objects list", "Preview"])
    }

    /// Kotlin's `copy(…)`: the value with `change` made to it.
    private func copy<Value>(_ value: Value, _ change: (inout Value) -> Void) -> Value {
        var copy = value
        change(&copy)
        return copy
    }
}
