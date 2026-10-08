// Stand-ins for what agent F2b ports at the same time from the module's
// *Panel.kt files (CutPanel, TextPanel, SvgPanel, MeasurePanel,
// AssemblyViewPanel, MeshBooleanPanel, BrimEarsPanel, LayerEditingPanel,
// SimplifyPanel), with the Swift signatures PrepareScreen.swift calls, written
// from the Kotlin signatures. They draw nothing. Delete this file when F2b's
// panels are merged: they declare every name here.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderScene
import SwiftUI

// MARK: CutPanel.kt

final class CutActions: @unchecked Sendable {
    let toggle: () -> Void
    let setPlane: (Transform3, Bool) -> Void
    let flip: () -> Void
    let setPosition: (Double) -> Void
    let resetPlane: () -> Void
    let setKeep: (_ upper: Bool, _ keep: Bool) -> Void
    let setPlaceOnCut: (_ upper: Bool, _ place: Bool) -> Void
    let setFlip: (_ upper: Bool, _ flip: Bool) -> Void
    let setCutToParts: (Bool) -> Void
    let perform: (_ connectorName: String) -> Void
    let cancel: () -> Void
    let connectors: CutConnectorActions
    let setKind: (CutKind) -> Void
    let setGroove: (_ finished: Bool, _ change: (CutGroove) -> CutGroove) -> Void
    let resetGroove: ((CutGroove, CutGroove) -> CutGroove) -> Void
    let pixelSize: (Double) -> Void
    let selectPart: (_ origin: Vector3, _ direction: Vector3) -> Void
    let drawLine: (Bool) -> Void
    let line: (CutLineEvent) -> Void
    let reset: () -> Void

    init(
        toggle: @escaping () -> Void,
        setPlane: @escaping (Transform3, Bool) -> Void,
        flip: @escaping () -> Void,
        setPosition: @escaping (Double) -> Void,
        resetPlane: @escaping () -> Void,
        setKeep: @escaping (_ upper: Bool, _ keep: Bool) -> Void,
        setPlaceOnCut: @escaping (_ upper: Bool, _ place: Bool) -> Void,
        setFlip: @escaping (_ upper: Bool, _ flip: Bool) -> Void,
        setCutToParts: @escaping (Bool) -> Void,
        perform: @escaping (_ connectorName: String) -> Void,
        cancel: @escaping () -> Void,
        connectors: CutConnectorActions = CutConnectorActions.none,
        setKind: @escaping (CutKind) -> Void = { _ in },
        setGroove: @escaping (_ finished: Bool, _ change: (CutGroove) -> CutGroove) -> Void = { _, _ in },
        resetGroove: @escaping ((CutGroove, CutGroove) -> CutGroove) -> Void = { _ in },
        pixelSize: @escaping (Double) -> Void = { _ in },
        selectPart: @escaping (_ origin: Vector3, _ direction: Vector3) -> Void = { _, _ in },
        drawLine: @escaping (Bool) -> Void = { _ in },
        line: @escaping (CutLineEvent) -> Void = { _ in },
        reset: @escaping () -> Void = {}
    ) {
        self.toggle = toggle
        self.setPlane = setPlane
        self.flip = flip
        self.setPosition = setPosition
        self.resetPlane = resetPlane
        self.setKeep = setKeep
        self.setPlaceOnCut = setPlaceOnCut
        self.setFlip = setFlip
        self.setCutToParts = setCutToParts
        self.perform = perform
        self.cancel = cancel
        self.connectors = connectors
        self.setKind = setKind
        self.setGroove = setGroove
        self.resetGroove = resetGroove
        self.pixelSize = pixelSize
        self.selectPart = selectPart
        self.drawLine = drawLine
        self.line = line
        self.reset = reset
    }

    static let none = CutActions(
        toggle: {}, setPlane: { _, _ in }, flip: {}, setPosition: { _ in }, resetPlane: {}, setKeep: { _, _ in },
        setPlaceOnCut: { _, _ in }, setFlip: { _, _ in }, setCutToParts: { _ in }, perform: { _ in }, cancel: {}
    )
}

final class CutConnectorActions: @unchecked Sendable {
    let edit: () -> Void
    let confirm: () -> Void
    let cancel: () -> Void
    let removeAll: () -> Void
    let flipPlane: () -> Void
    let event: (CutConnectorEvent) -> Void
    let selectAll: () -> Void
    let deleteSelected: () -> Void
    let setSettings: ((CutConnectorSettings) -> CutConnectorSettings) -> Void
    let setSnap: (_ space: Double, _ bulge: Double) -> Void
    let settingsDone: () -> Void
    let setAngle: (Double) -> Void
    let resetAngle: () -> Void

    init(
        edit: @escaping () -> Void,
        confirm: @escaping () -> Void,
        cancel: @escaping () -> Void,
        removeAll: @escaping () -> Void,
        flipPlane: @escaping () -> Void,
        event: @escaping (CutConnectorEvent) -> Void,
        selectAll: @escaping () -> Void,
        deleteSelected: @escaping () -> Void,
        setSettings: @escaping ((CutConnectorSettings) -> CutConnectorSettings) -> Void,
        setSnap: @escaping (_ space: Double, _ bulge: Double) -> Void,
        settingsDone: @escaping () -> Void = {},
        setAngle: @escaping (Double) -> Void = { _ in },
        resetAngle: @escaping () -> Void = {}
    ) {
        self.edit = edit
        self.confirm = confirm
        self.cancel = cancel
        self.removeAll = removeAll
        self.flipPlane = flipPlane
        self.event = event
        self.selectAll = selectAll
        self.deleteSelected = deleteSelected
        self.setSettings = setSettings
        self.setSnap = setSnap
        self.settingsDone = settingsDone
        self.setAngle = setAngle
        self.resetAngle = resetAngle
    }

    static let none = CutConnectorActions(
        edit: {}, confirm: {}, cancel: {}, removeAll: {}, flipPlane: {}, event: { _ in }, selectAll: {}, deleteSelected: {},
        setSettings: { _ in }, setSnap: { _, _ in }
    )
}

struct CutPanel: View {
    init(mode: CutMode, actions: CutActions, imperial: Bool, plateSize: Double = 350.0) {}
    var body: some View { EmptyView() }
}

// MARK: TextPanel.kt

final class TextActions: @unchecked Sendable {
    let toggle: (_ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void
    let add: (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void
    let addRequested: (EmbossRequest.Add, SurfaceHit?, Point2?, String) -> Void
    let edit: (ObjectPartId) -> Void
    let close: () -> Void
    let setText: (String) -> Void
    let setStyle: ((TextStyle) -> TextStyle) -> Void
    let setFont: (TextFontFamily) -> Void
    let toggleItalic: () -> Void
    let toggleBold: () -> Void
    let selectStyle: (Int) -> Void
    let reset: () -> Void
    let setAdvanced: (Bool) -> Void
    let setType: (VolumeType) -> Void
    let saveStyle: () -> Void
    let addStyle: (String) -> Void
    let renameStyle: (String) -> Void
    let askDeleteStyle: () -> Void
    let deleteStyle: (Bool) -> Void
    let swapStyles: (Int, Int) -> Void
    let dismissNotice: () -> Void
    let moveText: (Double?) -> Void
    let rotateText: (Double) -> Void
    let setKeepUp: (Bool) -> Void
    let faceCamera: (CameraEye?) -> Void
    let setCollection: (Int) -> Void
    let drag: (Transform3) -> Void
    let turn: (Double) -> Void
    let openByDoubleTap: (_ index: Int, _ key: String) -> Void

    init(
        toggle: @escaping (_ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void,
        add: @escaping (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void,
        addRequested: @escaping (EmbossRequest.Add, SurfaceHit?, Point2?, String) -> Void,
        edit: @escaping (ObjectPartId) -> Void,
        close: @escaping () -> Void,
        setText: @escaping (String) -> Void,
        setStyle: @escaping ((TextStyle) -> TextStyle) -> Void,
        setFont: @escaping (TextFontFamily) -> Void,
        toggleItalic: @escaping () -> Void,
        toggleBold: @escaping () -> Void,
        selectStyle: @escaping (Int) -> Void,
        reset: @escaping () -> Void,
        setAdvanced: @escaping (Bool) -> Void,
        setType: @escaping (VolumeType) -> Void,
        saveStyle: @escaping () -> Void,
        addStyle: @escaping (String) -> Void,
        renameStyle: @escaping (String) -> Void,
        askDeleteStyle: @escaping () -> Void,
        deleteStyle: @escaping (Bool) -> Void,
        swapStyles: @escaping (Int, Int) -> Void,
        dismissNotice: @escaping () -> Void,
        moveText: @escaping (Double?) -> Void,
        rotateText: @escaping (Double) -> Void,
        setKeepUp: @escaping (Bool) -> Void,
        faceCamera: @escaping (CameraEye?) -> Void,
        setCollection: @escaping (Int) -> Void,
        drag: @escaping (Transform3) -> Void,
        turn: @escaping (Double) -> Void,
        openByDoubleTap: @escaping (_ index: Int, _ key: String) -> Void = { _, _ in }
    ) {
        self.toggle = toggle
        self.add = add
        self.addRequested = addRequested
        self.edit = edit
        self.close = close
        self.setText = setText
        self.setStyle = setStyle
        self.setFont = setFont
        self.toggleItalic = toggleItalic
        self.toggleBold = toggleBold
        self.selectStyle = selectStyle
        self.reset = reset
        self.setAdvanced = setAdvanced
        self.setType = setType
        self.saveStyle = saveStyle
        self.addStyle = addStyle
        self.renameStyle = renameStyle
        self.askDeleteStyle = askDeleteStyle
        self.deleteStyle = deleteStyle
        self.swapStyles = swapStyles
        self.dismissNotice = dismissNotice
        self.moveText = moveText
        self.rotateText = rotateText
        self.setKeepUp = setKeepUp
        self.faceCamera = faceCamera
        self.setCollection = setCollection
        self.drag = drag
        self.turn = turn
        self.openByDoubleTap = openByDoubleTap
    }

    static let none = TextActions(
        toggle: { _, _, _ in }, add: { _, _, _, _, _ in }, addRequested: { _, _, _, _ in }, edit: { _ in }, close: {}, setText: { _ in },
        setStyle: { _ in }, setFont: { _ in }, toggleItalic: {}, toggleBold: {}, selectStyle: { _ in }, reset: {}, setAdvanced: { _ in },
        setType: { _ in }, saveStyle: {}, addStyle: { _ in }, renameStyle: { _ in }, askDeleteStyle: {}, deleteStyle: { _ in },
        swapStyles: { _, _ in }, dismissNotice: {}, moveText: { _ in }, rotateText: { _ in }, setKeepUp: { _ in }, faceCamera: { _ in },
        setCollection: { _ in }, drag: { _ in }, turn: { _ in }
    )
}

struct TextPanel: View {
    init(mode: TextMode, families: [TextFontFamily], actions: TextActions, imperial: Bool, eye: @escaping () -> CameraEye?, modifiersOffered: Bool = true) {}
    var body: some View { EmptyView() }
}

// MARK: SvgPanel.kt

final class SvgActions: @unchecked Sendable {
    let choose: (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?) -> Void
    let chooseRequested: (EmbossRequest.Add, SurfaceHit?, Point2?) -> Void
    let pickFile: () -> Void
    let changeFile: () -> Void
    let edit: (ObjectPartId) -> Void
    let close: () -> Void
    let setDepth: (Double) -> Void
    let setUseSurface: (Bool) -> Void
    let setSize: (_ width: Double?, _ height: Double?) -> Void
    let resetSize: () -> Void
    let setKeepRatio: (Bool) -> Void
    let move: (Double?) -> Void
    let rotate: (Double) -> Void
    let setKeepUp: (Bool) -> Void
    let mirror: (CoreModel.Axis) -> Void
    let faceCamera: (CameraEye?) -> Void
    let setType: (VolumeType) -> Void
    let reload: () -> Void
    let forgetPath: () -> Void
    let bake: () -> Void
    let saveAs: () -> Void
    let drag: (Transform3) -> Void
    let turn: (Double) -> Void

    init(
        choose: @escaping (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?) -> Void,
        chooseRequested: @escaping (EmbossRequest.Add, SurfaceHit?, Point2?) -> Void,
        pickFile: @escaping () -> Void,
        changeFile: @escaping () -> Void,
        edit: @escaping (ObjectPartId) -> Void,
        close: @escaping () -> Void,
        setDepth: @escaping (Double) -> Void,
        setUseSurface: @escaping (Bool) -> Void,
        setSize: @escaping (_ width: Double?, _ height: Double?) -> Void,
        resetSize: @escaping () -> Void,
        setKeepRatio: @escaping (Bool) -> Void,
        move: @escaping (Double?) -> Void,
        rotate: @escaping (Double) -> Void,
        setKeepUp: @escaping (Bool) -> Void,
        mirror: @escaping (CoreModel.Axis) -> Void,
        faceCamera: @escaping (CameraEye?) -> Void,
        setType: @escaping (VolumeType) -> Void,
        reload: @escaping () -> Void,
        forgetPath: @escaping () -> Void,
        bake: @escaping () -> Void,
        saveAs: @escaping () -> Void,
        drag: @escaping (Transform3) -> Void,
        turn: @escaping (Double) -> Void
    ) {
        self.choose = choose
        self.chooseRequested = chooseRequested
        self.pickFile = pickFile
        self.changeFile = changeFile
        self.edit = edit
        self.close = close
        self.setDepth = setDepth
        self.setUseSurface = setUseSurface
        self.setSize = setSize
        self.resetSize = resetSize
        self.setKeepRatio = setKeepRatio
        self.move = move
        self.rotate = rotate
        self.setKeepUp = setKeepUp
        self.mirror = mirror
        self.faceCamera = faceCamera
        self.setType = setType
        self.reload = reload
        self.forgetPath = forgetPath
        self.bake = bake
        self.saveAs = saveAs
        self.drag = drag
        self.turn = turn
    }

    static let none = SvgActions(
        choose: { _, _, _, _ in }, chooseRequested: { _, _, _ in }, pickFile: {}, changeFile: {}, edit: { _ in }, close: {}, setDepth: { _ in },
        setUseSurface: { _ in }, setSize: { _, _ in }, resetSize: {}, setKeepRatio: { _ in }, move: { _ in }, rotate: { _ in },
        setKeepUp: { _ in }, mirror: { _ in }, faceCamera: { _ in }, setType: { _ in }, reload: {}, forgetPath: {}, bake: {}, saveAs: {},
        drag: { _ in }, turn: { _ in }
    )
}

struct SvgPanel: View {
    init(mode: SvgMode, actions: SvgActions, imperial: Bool, eye: @escaping () -> CameraEye?, modifiersOffered: Bool = true) {}
    var body: some View { EmptyView() }
}

// MARK: MeasurePanel.kt

final class MeasureActions: @unchecked Sendable {
    let toggle: () -> Void
    let close: () -> Void
    let touch: (MeasureTouch) -> Void
    let reset: (MeasureReset) -> Void
    let escape: () -> Void
    let setPointSelection: (Bool) -> Void
    let editDistance: (Double) -> Void
    let scale: (_ value: Double, _ current: Double) -> Void
    let cancelScale: () -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        touch: @escaping (MeasureTouch) -> Void,
        reset: @escaping (MeasureReset) -> Void,
        escape: @escaping () -> Void,
        setPointSelection: @escaping (Bool) -> Void,
        editDistance: @escaping (Double) -> Void,
        scale: @escaping (_ value: Double, _ current: Double) -> Void,
        cancelScale: @escaping () -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.touch = touch
        self.reset = reset
        self.escape = escape
        self.setPointSelection = setPointSelection
        self.editDistance = editDistance
        self.scale = scale
        self.cancelScale = cancelScale
    }

    static let none = MeasureActions(
        toggle: {}, close: {}, touch: { _ in }, reset: { _ in }, escape: {}, setPointSelection: { _ in }, editDistance: { _ in },
        scale: { _, _ in }, cancelScale: {}
    )
}

struct MeasurePanel: View {
    init(mode: MeasureMode, actions: MeasureActions, imperial: Bool) {}
    var body: some View { EmptyView() }
}

/// MeasureScaleDialog, shown while `distance` is set.
struct MeasureScaleDialog: ViewModifier {
    init(distance: Double?, imperial: Bool, onScale: @escaping (_ value: Double, _ current: Double) -> Void, onCancel: @escaping () -> Void) {}
    func body(content: Content) -> some View { content }
}

extension View {
    func measureScaleDialog(
        distance: Double?,
        imperial: Bool,
        onScale: @escaping (_ value: Double, _ current: Double) -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        modifier(MeasureScaleDialog(distance: distance, imperial: imperial, onScale: onScale, onCancel: onCancel))
    }
}

final class AssemblyActions: @unchecked Sendable {
    let toggle: () -> Void
    let setMode: (AssemblyMode) -> Void
    let assemble: (AssemblyAction, [Double]) -> Void
    let flip: () -> Void

    init(toggle: @escaping () -> Void, setMode: @escaping (AssemblyMode) -> Void, assemble: @escaping (AssemblyAction, [Double]) -> Void, flip: @escaping () -> Void) {
        self.toggle = toggle
        self.setMode = setMode
        self.assemble = assemble
        self.flip = flip
    }

    static let none = AssemblyActions(toggle: {}, setMode: { _ in }, assemble: { _, _ in }, flip: {})
}

struct AssemblyPanel: View {
    init(mode: MeasureMode, actions: MeasureActions, assembly: AssemblyActions, imperial: Bool, inAssemblyView: Bool = false) {}
    var body: some View { EmptyView() }
}

// MARK: AssemblyViewPanel.kt

final class AssemblyViewActions: @unchecked Sendable {
    let open: () -> Void
    let back: () -> Void
    let setExplosionRatio: (Double) -> Void
    let setVisible: (Bool) -> Void
    let fillColor: (Int) -> Void
    let place: (_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) -> Void
    let setSectionPosition: (Double) -> Void
    let resetSectionDirection: () -> Void
    let sectionPlane: (_ normal: Vector3, _ offset: Double) -> Void
    let setPartSelection: (Bool) -> Void
    let selectVolume: (_ index: Int, _ key: String) -> Void

    init(
        open: @escaping () -> Void,
        back: @escaping () -> Void,
        setExplosionRatio: @escaping (Double) -> Void,
        setVisible: @escaping (Bool) -> Void,
        fillColor: @escaping (Int) -> Void,
        place: @escaping (_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) -> Void,
        setSectionPosition: @escaping (Double) -> Void,
        resetSectionDirection: @escaping () -> Void,
        sectionPlane: @escaping (_ normal: Vector3, _ offset: Double) -> Void,
        setPartSelection: @escaping (Bool) -> Void,
        selectVolume: @escaping (_ index: Int, _ key: String) -> Void
    ) {
        self.open = open
        self.back = back
        self.setExplosionRatio = setExplosionRatio
        self.setVisible = setVisible
        self.fillColor = fillColor
        self.place = place
        self.setSectionPosition = setSectionPosition
        self.resetSectionDirection = resetSectionDirection
        self.sectionPlane = sectionPlane
        self.setPartSelection = setPartSelection
        self.selectVolume = selectVolume
    }

    static let none = AssemblyViewActions(
        open: {}, back: {}, setExplosionRatio: { _ in }, setVisible: { _ in }, fillColor: { _ in }, place: { _, _, _ in },
        setSectionPosition: { _ in }, resetSectionDirection: {}, sectionPlane: { _, _ in }, setPartSelection: { _ in }, selectVolume: { _, _ in }
    )
}

struct AssemblyViewToolbar: View {
    init(
        state: PrepareUiState,
        actions: AssemblyViewActions,
        onToggleGizmo: @escaping (PlateGizmo) -> Void,
        onToggleMeasure: @escaping () -> Void,
        onToggleAssembly: @escaping () -> Void,
        onTogglePainting: @escaping (PaintKind) -> Void
    ) {}
    var body: some View { EmptyView() }
}

struct AssemblyPaintToolbar: View {
    init(state: PrepareUiState, onFill: @escaping (Int) -> Void) {}
    var body: some View { EmptyView() }
}

struct AssemblyViewPanel: View {
    init(mode: AssemblyViewMode, selection: Vector3?, actions: AssemblyViewActions, painting: Bool = false) {}
    var body: some View { EmptyView() }
}

/// MenuFactory::assemble_object_menu() for the copy at `index`: its items; the
/// screen opens them with orcaContextMenu(expanded:position:onDismissRequest:).
struct AssemblyObjectMenu: OrcaMenuComponent {
    init(
        state: PrepareUiState,
        index: Int,
        onDelete: @escaping (Int) -> Void,
        onSetFilament: @escaping (_ index: Int, _ filament: Int) -> Void,
        actions: AssemblyViewActions,
        catalog: OrcaCatalog
    ) {}
    var elements: [OrcaMenuElement] { [] }
}

// MARK: MeshBooleanPanel.kt

final class MeshBooleanActions: @unchecked Sendable {
    let toggle: () -> Void
    let close: () -> Void
    let pick: (String) -> Void
    let setOperation: (MeshBooleanOperation) -> Void
    let selectTool: (Bool) -> Void
    let clear: (_ tool: Bool) -> Void
    let setDeleteInput: (Bool) -> Void
    let apply: () -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        pick: @escaping (String) -> Void,
        setOperation: @escaping (MeshBooleanOperation) -> Void,
        selectTool: @escaping (Bool) -> Void,
        clear: @escaping (_ tool: Bool) -> Void,
        setDeleteInput: @escaping (Bool) -> Void,
        apply: @escaping () -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.pick = pick
        self.setOperation = setOperation
        self.selectTool = selectTool
        self.clear = clear
        self.setDeleteInput = setDeleteInput
        self.apply = apply
    }

    static let none = MeshBooleanActions(
        toggle: {}, close: {}, pick: { _ in }, setOperation: { _ in }, selectTool: { _ in }, clear: { _ in }, setDeleteInput: { _ in }, apply: {}
    )
}

struct MeshBooleanPanel: View {
    init(mode: MeshBooleanMode, plateObject: PlateObject?, actions: MeshBooleanActions) {}
    var body: some View { EmptyView() }
}

// MARK: BrimEarsPanel.kt

final class BrimEarsActions: @unchecked Sendable {
    let toggle: () -> Void
    let close: () -> Void
    let touch: (BrimEarsTouch) -> Void
    let setDiameter: (Double) -> Void
    let typeDiameter: (Double) -> Void
    let setMaxAngle: (Double) -> Void
    let setDetectionRadius: (Double) -> Void
    let generate: () -> Void
    let removeSelected: () -> Void
    let removeAll: () -> Void
    let setPainted: () -> Void
    let setSection: (Double) -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        touch: @escaping (BrimEarsTouch) -> Void,
        setDiameter: @escaping (Double) -> Void,
        typeDiameter: @escaping (Double) -> Void,
        setMaxAngle: @escaping (Double) -> Void,
        setDetectionRadius: @escaping (Double) -> Void,
        generate: @escaping () -> Void,
        removeSelected: @escaping () -> Void,
        removeAll: @escaping () -> Void,
        setPainted: @escaping () -> Void,
        setSection: @escaping (Double) -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.touch = touch
        self.setDiameter = setDiameter
        self.typeDiameter = typeDiameter
        self.setMaxAngle = setMaxAngle
        self.setDetectionRadius = setDetectionRadius
        self.generate = generate
        self.removeSelected = removeSelected
        self.removeAll = removeAll
        self.setPainted = setPainted
        self.setSection = setSection
    }

    static let none = BrimEarsActions(
        toggle: {}, close: {}, touch: { _ in }, setDiameter: { _ in }, typeDiameter: { _ in }, setMaxAngle: { _ in },
        setDetectionRadius: { _ in }, generate: {}, removeSelected: {}, removeAll: {}, setPainted: {}, setSection: { _ in }
    )
}

struct BrimEarsPanel: View {
    init(mode: BrimEarsMode, ears: Int, actions: BrimEarsActions) {}
    var body: some View { EmptyView() }
}

// MARK: LayerEditingPanel.kt

final class LayerEditingActions: @unchecked Sendable {
    let toggle: () -> Void
    let close: () -> Void
    let press: (Double) -> Void
    let move: (Double) -> Void
    let release: () -> Void
    let setAction: (LayerHeightEdit) -> Void
    let setBandWidth: (Double) -> Void
    let setAdaptiveQuality: (Double) -> Void
    let adaptive: () -> Void
    let setSmoothRadius: (Int) -> Void
    let setKeepMin: (Bool) -> Void
    let smooth: () -> Void
    let reset: () -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        press: @escaping (Double) -> Void,
        move: @escaping (Double) -> Void,
        release: @escaping () -> Void,
        setAction: @escaping (LayerHeightEdit) -> Void,
        setBandWidth: @escaping (Double) -> Void,
        setAdaptiveQuality: @escaping (Double) -> Void,
        adaptive: @escaping () -> Void,
        setSmoothRadius: @escaping (Int) -> Void,
        setKeepMin: @escaping (Bool) -> Void,
        smooth: @escaping () -> Void,
        reset: @escaping () -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.press = press
        self.move = move
        self.release = release
        self.setAction = setAction
        self.setBandWidth = setBandWidth
        self.setAdaptiveQuality = setAdaptiveQuality
        self.adaptive = adaptive
        self.setSmoothRadius = setSmoothRadius
        self.setKeepMin = setKeepMin
        self.smooth = smooth
        self.reset = reset
    }

    static let none = LayerEditingActions(
        toggle: {}, close: {}, press: { _ in }, move: { _ in }, release: {}, setAction: { _ in }, setBandWidth: { _ in },
        setAdaptiveQuality: { _ in }, adaptive: {}, setSmoothRadius: { _ in }, setKeepMin: { _ in }, smooth: {}, reset: {}
    )
}

extension LayerEditingMode {
    func view() -> LayerEditingView? { nil }
}

struct LayerEditingPanel: View {
    init(mode: LayerEditingMode, actions: LayerEditingActions) {}
    var body: some View { EmptyView() }
}

// MARK: SimplifyPanel.kt

final class SimplifyActions: @unchecked Sendable {
    let setUseCount: (Bool) -> Void
    let setReduction: (Int) -> Void
    let setDecimateRatio: (Float) -> Void
    let setWireframe: (Bool) -> Void
    let apply: () -> Void
    let cancel: () -> Void

    init(
        setUseCount: @escaping (Bool) -> Void,
        setReduction: @escaping (Int) -> Void,
        setDecimateRatio: @escaping (Float) -> Void,
        setWireframe: @escaping (Bool) -> Void,
        apply: @escaping () -> Void,
        cancel: @escaping () -> Void
    ) {
        self.setUseCount = setUseCount
        self.setReduction = setReduction
        self.setDecimateRatio = setDecimateRatio
        self.setWireframe = setWireframe
        self.apply = apply
        self.cancel = cancel
    }

    static let none = SimplifyActions(setUseCount: { _ in }, setReduction: { _ in }, setDecimateRatio: { _ in }, setWireframe: { _ in }, apply: {}, cancel: {})
}

struct SimplifyPanel: View {
    init(plateObject: PlateObject?, mode: SimplifyMode, actions: SimplifyActions) {}
    var body: some View { EmptyView() }
}
