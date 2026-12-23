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
    /// The canvas section view, which Alt and the wheel move.
    let section: SectionViewActions
    /// PlateNameEditDialog over the plate at an index (the Speed Dial's plate_rename).
    let askPlateName: (_ index: Int) -> Void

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
        askClone: @escaping (_ index: Int) -> Void,
        section: SectionViewActions = .none,
        askPlateName: @escaping (_ index: Int) -> Void = { _ in }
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
        self.section = section
        self.askPlateName = askPlateName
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
    @Environment(\.keyboardShortcuts) private var shortcuts

    func body(content: Content) -> some View {
        let defaultText = catalog.translate("Embossed text")
        // The Speed Dial's commands say why they did nothing, and add their primitives with translated names.
        let report: (OrcaText) -> Void = { shortcuts?.report($0) }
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
                perform(action, state, canvas, camera, actions, defaultText, report) { digit in filamentDigit(digit, digits, state, actions, scope) }
                    || speedDialCommand(action, state, canvas, camera, actions, defaultText, { catalog.translate($0) }, report)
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
            // GLGizmoTextureDisplacement has no shortcut of its own.
            case .textureDisplacement: return nil
            case .color: return .color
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
    /// The Speed Dial's object_op(): why a command of the selection did nothing.
    _ report: (OrcaText) -> Void,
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
    case .deleteSelected: if editable, let selected { deleteSelected(state, selected, actions) } else { report(selectAnObject) }
    // MainFrame::can_delete_all()
    case .deleteAll: if editable && !state.sceneCopies.isEmpty { actions.plateMenu.deleteAll() } else { report(selectAnObject) }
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
    case .arrange: if state.canArrange { actions.arrange.arrange() } else { report(selectAnObject) }
    case .arrangePlate: if state.canArrange { actions.plate.arrange(state.currentPlate) }
    case .orient: if state.canArrange { actions.autoOrient() } else { report(selectAnObject) }
    case .orientPlate: if state.canArrange { actions.plate.orient(state.currentPlate) }
    case .increaseInstances: if state.canCopy { actions.addInstance() } else { report(selectAnObject) }
    case .decreaseInstances: if state.canRemoveCopy { actions.removeInstance() } else { report(selectAnObject) }
    case .togglePrintable: if editable, let selected { togglePrintable(state, selected, actions) }
    default: return false
    }
    return true
}

/// The Speed Dial's commands of the 3D view (NativeCommands.cpp), each through
/// what the object menu, the plate menu, the toolbar or the plate's icons run,
/// under their conditions; object_op()'s "Select an object first." and the
/// plate commands' messages when they cannot run.
@MainActor
private func speedDialCommand(
    _ action: ShortcutAction,
    _ state: PrepareUiState,
    _ canvas: CanvasPreferences,
    _ camera: PlateViewCamera,
    _ actions: PrepareShortcutActions,
    _ defaultText: String,
    _ translate: (String) -> String,
    _ report: (OrcaText) -> Void
) -> Bool {
    let selected = state.selectedObject ?? state.selectedObjects.min()
    let editable = state.canEditPlate
    let volume = state.selectedVolume?.id
    let several = state.selectedObjects.count > 1
    switch action {
    // Plater::mirror(): the volume selected alone, or each selected object, as the object menu mirrors it.
    case .mirrorSelection(let action):
        guard editable, let selected else {
            report(selectAnObject)
            break
        }
        if let volume, let part = actions.objectMenu.part {
            part.mirror(selected, volume.index, action.axis)
        } else if several {
            for index in state.selectedObjects { actions.objectMenu.manipulate(index, .mirror(Manipulation.Mirror(axis: action.axis))) }
        } else {
            actions.objectMenu.manipulate(selected, .mirror(Manipulation.Mirror(axis: action.axis)))
        }
    // The toolbar's split buttons (can_split_to_objects(), can_split_to_volumes()).
    case .splitSelection(let action):
        guard action.toObjects ? state.canSplitToObjects : state.canSplitToParts else {
            report(selectAnObject)
            break
        }
        if let index = state.selectedObject { actions.objectMenu.edit(index, action.toObjects ? .splitToObjects : .splitToParts) }
    // Plater::center_selection() and drop_selection(), as the menus of a volume, a selection or an object run them.
    case .centerSelection, .dropSelection:
        guard editable, let selected else {
            report(selectAnObject)
            break
        }
        let center = action == .centerSelection
        if let volume, let part = actions.objectMenu.part {
            if center { part.center(selected, volume.index) } else { part.drop(selected, volume.index) }
        } else if several {
            if let selection = actions.objectMenu.selection {
                if center { selection.center() } else { selection.drop() }
            }
        } else {
            actions.objectMenu.manipulate(selected, center ? .center : .drop)
        }
    // ObjectList::load_shape_object() with the shape's translated name, as Add Primitive adds it.
    case .addPrimitive(let action): if editable { actions.plateMenu.addPrimitive(action.shape, translate(action.shape)) }
    // add_text_volume() and add_svg_volume() without a menu's position: under the view's centre.
    case .addText: if editable { actions.text.add(nil, .part, nil, camera.bedPoint(), defaultText) }
    case .addSvg:
        if editable {
            actions.svg.choose(nil, .part, nil, camera.bedPoint())
            actions.svg.pickFile()
        }
    case .addHandyModel(let action): if editable { actions.plateMenu.addHandyModel(action.model) }
    case .importZipArchive: if editable { actions.plateMenu.importZip() }
    // The plate commands of the current plate.
    case .addPlate:
        if !editable {
        } else if !state.canAddPlate {
            report(OrcaText(msgid: "Cannot add another plate (maximum reached)."))
        } else {
            actions.plate.add()
        }
    case .duplicatePlate:
        if !editable {
        } else if !state.canAddPlate {
            report(OrcaText(msgid: "Cannot duplicate a plate (maximum reached)."))
        } else {
            actions.plateMenu.duplicatePlate()
        }
    case .deletePlate:
        if !editable {
        } else if !state.canDeletePlate {
            report(OrcaText(msgid: "Cannot delete the only plate."))
        } else {
            actions.plate.delete(state.currentPlate)
        }
    case .renamePlate: if editable { actions.askPlateName(state.currentPlate) }
    case .togglePlateLock: if editable { actions.plate.lock(state.currentPlate) }
    case .selectPlate(let action):
        let count = state.plateNames.count
        if count <= 0 { report(OrcaText(msgid: "No plates available.")) } else { actions.plate.select(min(max(action.index, 0), count - 1)) }
    // GLCanvas3D::zoom_to_bed() and Camera::select_next_type(), as the View menu's camera items run it.
    case .fitBedToView: camera.zoomToBed()
    case .togglePerspective:
        actions.setCanvas(AppConfigKeys.usePerspectiveCamera, String(!canvas.perspective))
        camera.applyFreeCameraCorrection()
    default: return false
    }
    return true
}

/// object_op()'s result when the command has nothing to work on.
private let selectAnObject = OrcaText(msgid: "Select an object first.")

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

/// GLGizmosManager::on_mouse_wheel() of the painting tools, and
/// GLCanvas3D::on_mouse_wheel(): Ctrl turns the painting tool's brush, its
/// height range, its fill's angle or its gap area by a step, and in the
/// assembly view spreads it by a hundredth; Alt moves the canvas section view
/// by a hundredth. True when the wheel was taken, which then does not zoom.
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
    }
    // GLCanvas3D::on_mouse_wheel() of the assembly view: Ctrl the explosion ratio.
    if let mode = state.assemblyView, wheel.ctrl {
        actions.assemblyView.setExplosionRatio(mode.explosionRatio + sign * sectionStep)
        return true
    }
    // Alt the section view of the canvas that shows.
    if wheel.alt {
        actions.section.setRatio(state.section.ratio + sign * sectionStep)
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
