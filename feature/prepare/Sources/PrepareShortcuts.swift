// Port of :feature:prepare PrepareShortcuts.kt of the Android version.

import CoreModel
import CoreUI
import Domain
import Foundation
import RenderScene
import SwiftUI

/// What the Prepare page's canvas does with OrcaSlicer's keys: GLCanvas3D's
/// on_char() and on_key() and its gizmos', each through the action the
/// toolbar, the menus or the tool's window run for it, under the same
/// conditions (the tools' is_activable(), Plater's can_*()).
internal final class PrepareShortcutActions: @unchecked Sendable {
    let selectObject: (Int?) -> Void
    let deleteObject: (_ index: Int) -> Void
    let objectMenu: PrepareObjectMenuActions
    let paste: () -> Void
    let plateMenu: PlateMenuActions
    let plate: PlateActions
    let arrange: ArrangeActions
    let autoOrient: () -> Void
    let addInstance: () -> Void
    let removeInstance: () -> Void
    let undo: () -> Void
    let redo: () -> Void
    let toggleGizmo: (PlateGizmo) -> Void
    let closeGizmo: () -> Void
    let togglePainting: (PaintKind) -> Void
    let painting: PaintingActions
    let cut: CutActions
    let text: TextActions
    let svg: SvgActions
    let measure: MeasureActions
    let assembly: AssemblyActions
    let assemblyView: AssemblyViewActions
    let brimEars: BrimEarsActions
    let meshBoolean: MeshBooleanActions
    let simplify: SimplifyActions
    let setCanvas: (_ key: String, _ value: String) -> Void
    /// Plater::clone_selection(): the Clone dialog over the copy at an index.
    let askClone: (_ index: Int) -> Void

    init(
        selectObject: @escaping (Int?) -> Void,
        deleteObject: @escaping (_ index: Int) -> Void,
        objectMenu: PrepareObjectMenuActions,
        paste: @escaping () -> Void,
        plateMenu: PlateMenuActions,
        plate: PlateActions,
        arrange: ArrangeActions,
        autoOrient: @escaping () -> Void,
        addInstance: @escaping () -> Void,
        removeInstance: @escaping () -> Void,
        undo: @escaping () -> Void,
        redo: @escaping () -> Void,
        toggleGizmo: @escaping (PlateGizmo) -> Void,
        closeGizmo: @escaping () -> Void,
        togglePainting: @escaping (PaintKind) -> Void,
        painting: PaintingActions,
        cut: CutActions,
        text: TextActions,
        svg: SvgActions,
        measure: MeasureActions,
        assembly: AssemblyActions,
        assemblyView: AssemblyViewActions,
        brimEars: BrimEarsActions,
        meshBoolean: MeshBooleanActions,
        simplify: SimplifyActions,
        setCanvas: @escaping (_ key: String, _ value: String) -> Void,
        askClone: @escaping (_ index: Int) -> Void
    ) {
        self.selectObject = selectObject
        self.deleteObject = deleteObject
        self.objectMenu = objectMenu
        self.paste = paste
        self.plateMenu = plateMenu
        self.plate = plate
        self.arrange = arrange
        self.autoOrient = autoOrient
        self.addInstance = addInstance
        self.removeInstance = removeInstance
        self.undo = undo
        self.redo = redo
        self.toggleGizmo = toggleGizmo
        self.closeGizmo = closeGizmo
        self.togglePainting = togglePainting
        self.painting = painting
        self.cut = cut
        self.text = text
        self.svg = svg
        self.measure = measure
        self.assembly = assembly
        self.assemblyView = assemblyView
        self.brimEars = brimEars
        self.meshBoolean = meshBoolean
        self.simplify = simplify
        self.setCanvas = setCanvas
        self.askClone = askClone
    }
}

/// The Prepare page's keys while it is shown: it tells the keyboard what its
/// canvas shows (the open tool, the selection), and does what the keys ask.
///
/// iOS: a modifier, `.prepareShortcuts(state:canvas:camera:actions:)`, whose
/// handler the keyboard takes while the view it is on is shown
/// (ShortcutHandler). The workspace keeps the page under its other tabs, where
/// the Android version's back stack composes it only while it shows: the
/// handler is the keyboard's while `enabled`, the page being the tab shown. The
/// canvas's state is told all along; the keyboard reads it on the Prepare tab alone.
internal struct PrepareShortcuts: ViewModifier {
    let state: PrepareUiState
    let canvas: CanvasPreferences
    let camera: PlateViewCamera
    let actions: PrepareShortcutActions
    let enabled: Bool
    @State private var digits = FilamentDigits()
    /// rememberCoroutineScope()
    @State private var scope = ViewScope()
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        let defaultText = catalog.translate("Embossed text")
        content
            .reportCanvasShortcutState(
                CanvasShortcutState(
                    tool: state.openTool(),
                    selected: state.selectedObject != nil || !state.selectedObjects.isEmpty,
                    layerEditing: state.layerEditing != nil,
                    arrangeOpen: state.arrangeOptionsOpen,
                    assemblyView: state.assemblyView != nil
                )
            )
            .shortcutHandler(enabled: enabled) { action in
                perform(action, state, canvas, camera, actions, defaultText) { digit in filamentDigit(digit, digits, state, actions, scope) }
            }
    }
}

extension View {
    /// PrepareShortcuts while this view is shown, and while `enabled`.
    func prepareShortcuts(
        state: PrepareUiState,
        canvas: CanvasPreferences,
        camera: PlateViewCamera,
        actions: PrepareShortcutActions,
        enabled: Bool = true
    ) -> some View {
        modifier(PrepareShortcuts(state: state, canvas: canvas, camera: camera, actions: actions, enabled: enabled))
    }
}

extension PrepareUiState {
    /// GLGizmosManager::get_current_type() of the page's open tool.
    fileprivate func openTool() -> CanvasTool? {
        if simplify != nil { return .simplify }
        if cut != nil { return .cut }
        if let painting {
            switch painting.kind {
            case .supports: return .supports
            case .seam: return .seam
            case .fuzzySkin: return .fuzzySkin
            default: return .color
            }
        }
        if text != nil { return .text }
        if svg != nil { return .svg }
        if let measure { return measure.assembly != nil ? .assembly : .measure }
        if meshBoolean != nil { return .meshBoolean }
        if brimEars != nil { return .brimEars }
        switch gizmo {
        case .move: return .move
        case .rotate: return .rotate
        case .scale: return .scale
        case .layOnFace: return .layOnFace
        case nil: return nil
        }
    }
}

@MainActor
private func perform(
    _ action: ShortcutAction,
    _ state: PrepareUiState,
    _ canvas: CanvasPreferences,
    _ camera: PlateViewCamera,
    _ actions: PrepareShortcutActions,
    _ defaultText: String,
    _ filamentDigit: (Int) -> Void
) -> Bool {
    let selected = state.selectedObject ?? state.selectedObjects.min()
    let editable = state.canEditPlate
    switch action {
    case .undo: if state.canUndo { actions.undo() }
    case .redo: if state.canRedo { actions.redo() }
    case .selectView(let action): if let view = action.view { camera.selectView(view) } else { camera.defaultView() }
    case .zoom(let action): camera.zoomStep(action.zoomIn)
    case .moveSelection(let action): return camera.moveSelection(action.x, action.y, action.fine, action.cameraSpace)
    case .rotateSelection(let action): return camera.rotateSelection(action.counterclockwise)
    case .endKeyManipulation: camera.endKeyManipulation()
    case .closeArrangeOptions: if state.arrangeOptionsOpen { actions.arrange.toggle() }
    case .escapeTool: escapeTool(state, actions)
    // GLCanvas3D::deselect_all()
    case .deselectAll: if selected != nil { actions.selectObject(nil) }
    case .toolDelete:
        if let cut = state.cut {
            // delete_selected_connectors()
            if !cut.selectedConnectors.isEmpty { actions.cut.connectors.deleteSelected() }
        } else if state.measure != nil {
            // GLGizmoMeasure: reset_all_feature()
            actions.measure.reset(.all)
        }
    case .shiftCutPlane(let action): actions.cut.shift(action.millimeters)
    case .selectPaintTool(let action): actions.painting.setTool(action.tool)
    case .filamentDigit(let action): filamentDigit(action.digit)
    case .toggleTool(let action): toggleTool(action.tool, state, camera, actions, defaultText)
    case .toggleLabels: actions.setCanvas(AppConfigKeys.showLabels, String(!canvas.labels))
    case .toggleGcodeWindow: actions.setCanvas(AppConfigKeys.showGcodeWindow, String(!canvas.gcodeWindow))
    // Plater::remove_selected()
    case .deleteSelected: if editable, let selected { deleteSelected(state, selected, actions) }
    // MainFrame::can_delete_all()
    case .deleteAll: if editable && !state.sceneCopies.isEmpty { actions.plateMenu.deleteAll() }
    case .selectPlateObjects: actions.plateMenu.selectPlateObjects()
    case .selectAll: actions.plateMenu.selectAllPlates()
    case .copy: if let selected { copy(state, selected, actions, cut: false) }
    case .cut: if editable, let selected { copy(state, selected, actions, cut: true) }
    case .paste:
        if !editable {
        } else if selected != nil {
            actions.objectMenu.selection?.paste()
        } else if state.canPasteOnPlate {
            actions.paste()
        }
    case .clone: if editable, let selected, state.canCopy { actions.askClone(selected) }
    case .arrange: if state.canArrange { actions.arrange.arrange() }
    case .arrangePlate: if state.canArrange { actions.plate.arrange(state.currentPlate) }
    case .orient: if state.canArrange { actions.autoOrient() }
    case .orientPlate: if state.canArrange { actions.plate.orient(state.currentPlate) }
    case .increaseInstances: if state.canCopy { actions.addInstance() }
    case .decreaseInstances: if state.canRemoveCopy { actions.removeInstance() }
    case .togglePrintable: if editable, let selected { togglePrintable(state, selected, actions) }
    default: return false
    }
    return true
}

/// Esc with a gizmo open: GLGizmoMeasure's and GLGizmoAssembly's own Escape, GLGizmoSimplify::on_esc_key_down(), else reset_all_states().
@MainActor
private func escapeTool(_ state: PrepareUiState, _ actions: PrepareShortcutActions) {
    if state.simplify != nil {
        actions.simplify.cancel()
    } else if state.measure != nil {
        actions.measure.escape()
    } else if state.cut != nil {
        actions.cut.cancel()
    } else if state.painting != nil {
        actions.painting.close()
    } else if state.text != nil {
        actions.text.close()
    } else if state.svg != nil {
        actions.svg.close()
    } else if state.meshBoolean != nil {
        actions.meshBoolean.close()
    } else if state.brimEars != nil {
        actions.brimEars.close()
    } else if state.gizmo != nil {
        actions.closeGizmo()
    }
}

/// handle_shortcut(): the gizmo opens, or closes, as its toolbar button does while it is enabled.
@MainActor
private func toggleTool(_ tool: CanvasTool, _ state: PrepareUiState, _ camera: PlateViewCamera, _ actions: PrepareShortcutActions, _ defaultText: String) {
    func gizmo(_ gizmo: PlateGizmo) {
        if state.canOpen(gizmo) { actions.toggleGizmo(gizmo) }
    }
    func paint(_ kind: PaintKind) {
        if state.canPaintFacets || state.painting?.kind == kind { actions.togglePainting(kind) }
    }
    switch tool {
    case .move: gizmo(.move)
    case .rotate: gizmo(.rotate)
    case .scale: gizmo(.scale)
    case .layOnFace: gizmo(.layOnFace)
    case .cut: if state.cutSelectable && (state.canCut || state.cut != nil) { actions.cut.toggle() }
    case .meshBoolean: if state.canMeshBoolean || state.meshBoolean != nil { actions.meshBoolean.toggle() }
    case .supports: paint(.supports)
    case .seam: paint(.seam)
    case .fuzzySkin: paint(.fuzzySkin)
    // GLGizmoMmuSegmentation::on_is_selectable(): more than one filament.
    case .color: if state.filamentColors.count > 1 && (state.canPaint || state.painting?.kind == .color) { actions.togglePainting(.color) }
    // GLGizmoEmboss::on_shortcut_key(): on the selected copy, where its volume nearest the view's centre is hit.
    case .text: if state.canEditPlate { actions.text.toggle(state.selectedObject.flatMap { camera.surfaceHit($0) }, camera.bedPoint(), defaultText) }
    case .measure: if state.canMeasure || (state.measure != nil && state.measure?.assembly == nil) { actions.measure.toggle() }
    case .assembly: if state.canAssemble || state.measure?.assembly != nil { actions.assembly.toggle() }
    case .brimEars: if state.canEditBrimEars || state.brimEars != nil { actions.brimEars.toggle() }
    case .svg, .simplify: break
    }
}

/// Plater::remove_selected(): the volumes selected, the copies of a selection of several, or the copy.
@MainActor
private func deleteSelected(_ state: PrepareUiState, _ selected: Int, _ actions: PrepareShortcutActions) {
    let volume = state.selectedVolume?.id
    if state.volumeGroup.count > 1 {
        actions.objectMenu.volumes?(selected).delete()
    } else if let volume {
        actions.objectMenu.part?.delete(volume)
    } else if state.selectedObjects.count > 1 {
        actions.objectMenu.selection?.delete()
    } else if state.sceneCopies.getOrNull(selected) != nil {
        actions.deleteObject(selected)
    }
}

/// Plater::copy_selection_to_clipboard() and cut_selection_to_clipboard(): the volume selected alone, or the selected copies.
@MainActor
private func copy(_ state: PrepareUiState, _ selected: Int, _ actions: PrepareShortcutActions, cut: Bool) {
    let volume = state.selectedVolume?.id
    let part = actions.objectMenu.part
    if let volume, let part {
        part.copy(selected, volume.index, cut)
    } else if cut {
        actions.objectMenu.selection?.cut()
    } else {
        actions.objectMenu.selection?.copy()
    }
}

/// ObjectList::toggle_printable_state(): the first selected copy's printable state, turned, for every selected copy.
@MainActor
private func togglePrintable(_ state: PrepareUiState, _ selected: Int, _ actions: PrepareShortcutActions) {
    guard let current = state.sceneCopies.getOrNull(selected)?.instance.printable else { return }
    let printable = !current
    if state.selectedObjects.count > 1 { actions.objectMenu.selection?.setPrintable(printable) } else { actions.objectMenu.setPrintable(selected, printable) }
}

/// A digit (m_timer_set_color): the filament the colour tool paints with
/// (on_number_key_down(), 0 for none), or that of the selected items
/// (set_extruder_for_selected_items()), a filament the plate has.
@MainActor
private func filamentDigit(_ digit: Int, _ digits: FilamentDigits, _ state: PrepareUiState, _ actions: PrepareShortcutActions, _ scope: ViewScope) {
    func apply(_ filament: Int) {
        if filament > state.filamentColors.count { return }
        if state.painting?.kind == .color {
            actions.painting.setState(filament)
        } else if filament >= 1 && state.canEditPlate {
            actions.objectMenu.selection?.setFilament(filament)
        }
    }
    let now = uptimeMillis()
    let filament = digits.press(digit, now: now)
    if let filament {
        apply(filament)
        return
    }
    scope.launch {
        do { try await Task.sleep(for: .milliseconds(FilamentDigits.waitMillis)) } catch { return }
        if let filament = digits.expire(now: uptimeMillis()) { apply(filament) }
    }
}

/// GLGizmosManager::on_mouse_wheel() of the painting and brim ears tools, and
/// the assembly view's: Ctrl turns the painting tool's brush, its height range,
/// its fill's angle or its gap area by a step; Alt moves the section by a
/// hundredth, and in the assembly view Ctrl spreads it by a hundredth. True
/// when the tool took the turn, which then does not zoom.
@MainActor
internal func toolWheel(_ wheel: ToolWheel, _ state: PrepareUiState, _ actions: PrepareShortcutActions) -> Bool {
    let sign = wheel.up ? 1.0 : -1.0
    if let mode = state.painting {
        if wheel.ctrl {
            switch mode.tool {
            case .heightRange: actions.painting.setCursorHeight(coerceIn(mode.cursorHeight + sign * cursorHeightStep, cursorHeightMin, cursorHeightMax))
            case .brush, .circle: actions.painting.setRadius(coerceIn(mode.radius + sign * cursorRadiusStep, mode.radiusMin, cursorRadiusMax))
            case .fill, .bucket: actions.painting.setFillAngle(coerceIn(mode.fillAngle + sign * smartFillAngleStep, 0.0, smartFillAngleMax))
            case .gapFill: actions.painting.setGapArea(coerceIn(mode.gapArea + sign * gapAreaStep, 0.0, gapAreaMax))
            case .triangle: return false
            }
            return true
        }
        if wheel.alt {
            actions.painting.setSection(coerceIn(mode.sectionPosition + sign * sectionStep, 0.0, 1.0))
            return true
        }
        return false
    }
    if let mode = state.brimEars {
        if !wheel.alt { return false }
        actions.brimEars.setSection(coerceIn(mode.sectionPosition + sign * sectionStep, 0.0, 1.0))
        return true
    }
    if let mode = state.assemblyView {
        // GLCanvas3D::on_mouse_wheel() of the assembly view: Alt the clipping plane, Ctrl the explosion ratio.
        if wheel.alt {
            actions.assemblyView.setSectionPosition(coerceIn(mode.sectionPosition + sign * sectionStep, 0.0, 1.0))
        } else if wheel.ctrl {
            actions.assemblyView.setExplosionRatio(mode.explosionRatio + sign * sectionStep)
        } else {
            return false
        }
        return true
    }
    return false
}

// GLGizmoPainterBase's CursorRadiusMax and CursorRadiusStep, CursorHeightMin, -Max and -Step,
// SmartFillAngleMax and -Step, TriangleSelectorPatch's GapAreaMax and GapAreaStep, and the
// clipper's step of a hundredth.
private let cursorRadiusMax = 8.0
private let cursorRadiusStep = 0.2
private let cursorHeightMin = 0.1
private let cursorHeightMax = 8.0
private let cursorHeightStep = 0.2
private let smartFillAngleMax = 90.0
private let smartFillAngleStep = 1.0
private let gapAreaMax = 5.0
private let gapAreaStep = 0.2
private let sectionStep = 0.01

// MARK: - iOS

/// SystemClock.uptimeMillis()
private func uptimeMillis() -> Int64 {
    Int64((ProcessInfo.processInfo.systemUptime * 1000).rounded(.down))
}

/// Kotlin's coerceIn(minimumValue, maximumValue), which throws where the minimum is over the maximum.
private func coerceIn(_ value: Double, _ minimumValue: Double, _ maximumValue: Double) -> Double {
    precondition(minimumValue <= maximumValue, "Cannot coerce value to an empty range: maximum \(maximumValue) is less than minimum \(minimumValue).")
    return min(max(value, minimumValue), maximumValue)
}

/// rememberCoroutineScope(), kept in a view's @State: the work the view
/// starts, cancelled once the view goes and its state with it, as a
/// composable's scope is once it leaves the composition.
private final class ViewScope: @unchecked Sendable {
    // Touched on the main actor alone, and by deinit once nothing else holds it.
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var next = 0

    @MainActor
    func launch(_ work: @escaping @MainActor () async -> Void) {
        let id = next
        next += 1
        tasks[id] = Task { @MainActor [weak self] in
            await work()
            self?.ended(id)
        }
    }

    @MainActor
    private func ended(_ id: Int) {
        tasks[id] = nil
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }
}
