// Port of :render:scene PlateView.kt of the Android version: its
// PlateViewController. PlateView.swift has the view and PlateViewModels.swift
// the file's models and helpers.

import CoreConcurrency
import CoreGraphics
import CoreModel
import Foundation
import SwiftUI

/// The camera and scene on the main thread. Every change recomputes the frame
/// the way GLCanvas3D::render() prepares the camera and hands it to the renderer.
///
/// iOS: the surface is the PlateSurfaceView that holds the controller, so the
/// controller holds it unowned; its requestRender() keeps the FPS cap.
@MainActor
internal final class PlateViewController {
    private unowned let surface: OrcaGLView
    private let renderer: PlateRenderer
    private let camera = OrcaCamera()
    private var bed: SceneBed?
    private var objects: [SceneObject] = []
    /// The objects of the plate alone; the scene also draws the wipe tower.
    private var plateObjects: [SceneObject] = []
    /// The wipe tower's volumes (its stripes, or the tower the slice built), which move together.
    private var wipeTower: [SceneObject] = []
    /// A painting tool is open, so a finger on the object paints (GLGizmoPainterBase).
    private var painting = false

    var isPainting: Bool { painting }
    private var paintingStroke = false

    /// GLGizmoMeasure open on the copies at [measuredIndexes], which the scene shows alone.
    private var measure: MeasureView?
    private var measuredIndexes: Set<Int> = []
    private let measureMeshes = MeasureMeshes()
    var isMeasuring: Bool { measure != nil }
    var onMeasure: (MeasureTouch) -> Void = { _ in }

    /// The ray of the finger exploring the measured volumes, and how far around a selection's centre it takes the sphere, in millimetres.
    private var measureRay: Line3?
    private var measureRadius = 0.0
    let measureDimensions = StateFlow<MeasureDimensions?>(nil)

    /// GLGizmoTextureDisplacement's "Adjust placement" handle, and the drag of it.
    private var textureAdjust: TextureAdjustView?
    private var textureAdjustDrag: TextureAdjustDrag?
    var onTextureAdjust: (TextureAdjustTouch) -> Void = { _ in }
    var onPaintEnd: () -> Void = {}

    /// A finger pressed the texture's handle, which two fingers then pinch and twist.
    var adjustsTexture: Bool { textureAdjustDrag != nil }

    /// "Adjust placement" turns on, off, or the layer's placement changed.
    func setTextureAdjust(_ view: TextureAdjustView?) {
        if textureAdjust == view { return }
        textureAdjust = view
        if view == nil { textureAdjustDrag = nil }
        invalidate()
    }

    /// on_mouse_adjust_texture()'s LeftDown: a press on an arrow or the panel
    /// grabs it, from the offset and the planar point under the finger then;
    /// elsewhere the finger turns the camera, as the gizmo leaves it the mouse.
    private func pressTextureAdjust(_ view: TextureAdjustView, _ x: Float, _ y: Float, _ grabberRadius: Float) -> Bool {
        guard let handle = TextureAdjustGizmo.pick(view, Double(x), Double(y), Double(grabberRadius), camera.project) else { return false }
        let start = camera.mouseRay(Double(x), Double(y)).flatMap { TextureAdjustGizmo.planarAt(view, $0) }
        textureAdjustDrag = TextureAdjustDrag(
            handle: handle,
            startOffsetU: view.offsetU,
            startOffsetV: view.offsetV,
            startPlanar: start,
            touch: TextureAdjustTouch(offsetU: view.offsetU, offsetV: view.offsetV, tileSize: view.tileSize, rotation: view.rotation, finished: false)
        )
        invalidate()
        return true
    }

    /// Two fingers on the texture's handle: [factor] apart and turned by [turn] radians on the screen.
    func pinchTexture(_ factor: Double, _ turn: Double) {
        guard let held = textureAdjustDrag else { return }
        held.pinched = true
        held.moved = true
        held.touch = TextureAdjustGizmo.pinched(held.touch, factor, turn)
        onTextureAdjust(held.touch)
    }

    /// GLGizmoBrimEars open on the copy at [brimEarsIndex].
    private var brimEars: BrimEarsView?
    private var brimEarsIndex: Int?
    var isBrimEars: Bool { brimEars != nil }
    var onBrimEars: (BrimEarsTouch) -> Void = { _ in }

    /// The ray of the finger on the copy, which places an ear where it lets go.
    private var brimRay: Line3?

    /// GLGizmoMeshBoolean open on the copy at [meshBooleanIndex].
    private var meshBoolean: MeshBooleanView?
    private var meshBooleanIndex: Int?
    var onMeshBooleanPick: (String) -> Void = { _ in }

    /// GLGizmoCut3D open on the copy at [cutIndex], which the scene shows alone.
    private var cut: CutView?
    private var cutIndex: Int?
    private var cutContour: [Float]?
    private var cutSection: [Float]?
    var isCutting: Bool { cut != nil }
    var onCutPlane: (Affine3, Bool) -> Void = { _, _ in }
    var onFlipCutPlane: () -> Void = {}
    var onCutConnector: (CutConnectorEvent) -> Void = { _ in }
    var onCutPart: (Line3) -> Void = { _ in }
    var onCutLine: (CutLineEvent) -> Void = { _ in }
    var onPixelSize: (Double) -> Void = { _ in }
    private var reportedPixel = 0.0
    private var cutConnectorMeshes: LinkedHashMap<String, MeshData> = [:]
    private var cutPartMeshes: LinkedHashMap<String, MeshData> = [:]
    private var layer: (any PlateLayer)?
    private var layerBox: Box3?
    /// GCodeViewer::m_shell_bounding_box. iOS only: Android leaves the shells out of the scene's box (Android bug 46).
    private var shellBox: Box3?
    private var selectedIndex: Int?
    private var selectedIndexes: Set<Int> = []

    /// Selection::Volume: the mesh of the selected copy's volume selected alone; null while copies are.
    private var selectedVolume: String?

    /// See [PlateView]'s selectionMode.
    var selectionMode = false
    var onToggleObject: (Int) -> Void = { _ in }
    var onAddObjects: (Set<Int>) -> Void = { _ in }

    /// GLSelectionRectangle while a finger draws it, in the view's pixels; null otherwise.
    let rectangle = StateFlow<CGRect?>(nil)
    private var rectangleStart = CGPoint.zero

    /// GLGizmosManager::get_tooltip() while a finger drags a grabber of the
    /// move, rotate or scale gizmo: the value it reaches, and where the finger is.
    let gizmoHint = StateFlow<GizmoHint?>(nil)

    /// GLCanvas3D::on_mouse(): the rectangle starts with Shift over empty space,
    /// but not while a painting tool, the cut or the assembly view holds the canvas.
    var drawsRectangle: Bool {
        drawsRectangle(shift: false)
    }

    /// [drawsRectangle] with Shift held on a keyboard, which the selection mode stands in for.
    func drawsRectangle(shift: Bool) -> Bool {
        (selectionMode || shift) && assembly == nil && !painting && cut == nil && measure == nil && brimEars == nil && !isEditingLayers
    }

    /// Ctrl held with a mouse's left press, which adds a copy to the selection or takes it out as the selection mode does.
    private var keyAdditive = false

    /// [press] of a mouse's left button, with Ctrl held when [additive].
    func pressWithKeys(_ x: Float, _ y: Float, _ grabberRadius: Float, additive: Bool) -> Bool {
        keyAdditive = additive
        defer { keyAdditive = false }
        return press(x, y, grabberRadius)
    }

    /// A mouse button pans the view, which shows the hand that holds it.
    let panning = StateFlow<Bool>(false)

    func setPanning(_ value: Bool) {
        panning.update { $0 = value }
    }

    /// GLGizmosManager::get_current() != nullptr: a tool holds the canvas, so the left button turns the view over its object too.
    var toolOpen: Bool {
        gizmo != nil || painting || cut != nil || measure != nil || brimEars != nil || meshBoolean != nil || textDrag != nil
    }
    private var highlightedVolumes: Set<String> = []

    /// The selected volume's sphere in the world, which the rotation gizmo turns it about; null until known.
    var volumeSphere: BoundingSphere?
    /// enable_ununiversal_scale(false) of a group: its scale gizmo keeps the corner grabbers alone.
    var groupUniformScale = false {
        didSet {
            if oldValue == groupUniformScale { return }
            invalidate()
        }
    }
    var onGroupSphere: (BoundingSphere?) -> Void = { _ in }
    private var reportedGroupSphere: (first: Vec3, second: Double)? {
        didSet {
            if samePair(oldValue, reportedGroupSphere) { return }
            invalidate()
        }
    }

    /// The selected volume's reference system and box, which the scale gizmo stands on; null until known.
    var volumeScale: VolumeScaleFrame? {
        didSet {
            if oldValue == volumeScale { return }
            invalidate()
        }
    }
    private var gizmo: PlateGizmo?
    private var flatteningPlanes: [FlatteningPlane] = []
    private var layOnFace = LayOnFaceGizmo([])
    private var editable = false
    private var drag: Drag?
    private var background: [Float] = [0, 0, 0, 1]
    private var dark = false
    private var density: Float = 1
    private var framedBed: SceneBed?
    private var plates = ScenePlates.single

    /// The assembly view while it shows (GLCanvas3D::CanvasAssembleView).
    private var assembly: AssemblyView?

    /// Whether [plateObjects] were made for the assembly view, which shows no others.
    private var objectsInAssembly = false

    /// The camera's view the 3D view and the assembly view each keep while the
    /// other shows (their canvases' cameras); the assembly view has none before
    /// it first shows, when it frames its volumes (first_enter_assemble and
    /// Camera::requires_zoom_to_volumes).
    private var plateCameraView: OrcaCamera.View?
    private var assemblyCameraView: OrcaCamera.View?
    private var zoomToVolumes = false

    /// Camera::requires_zoom_to_bed (false) or requires_zoom_to_plate of every plate (true) of a project started or opened; null for none.
    private var projectViewOfPlates: Bool?

    /// The camera holds the view its page kept through the activity's recreation, which the bed keeps rather than being framed anew.
    private var restoredView = false

    /// _render_assemble_info(): the size of the assembly view's selection, told as it changes.
    var onAssemblySelection: (Vector3?) -> Void = { _ in }
    var onPlaceInAssembly: (Int, Transform3, Manipulation) -> Void = { _, _, _ in }
    var onPlaceVolume: (Int, Transform3, VolumeManipulation) -> Void = { _, _, _ in }

    /// The objects of the plate the scene was last made from, and the volumes
    /// made of them, which a volume a gizmo left goes back to when the app
    /// placed none ([settleVolume]); [volumeLeft] while a volume stands where
    /// a gizmo left it for the app to place it.
    private var source: [PlateObject]?
    private var loaded: [SceneObject] = []
    private var volumeLeft = false

    /// The section view of the assembly view's canvas: its plane over the
    /// spread volumes, normal and offset, and the cut the engine made of it.
    private var sectionPlane: (first: Vec3, second: Double)?
    private var sectionCut: [Float]?
    var onAssemblySection: (Vector3, Double) -> Void = { _, _ in }

    /// The canvas section view as the page has it, and the cut faces of the plate's objects.
    private var canvasSection: CanvasSectionView?
    private var canvasSectionCut: [Float]?
    var onSectionAim: (Vector3) -> Void = { _ in }
    private var assemblySelection: Vector3?

    var onSelectObject: (Int?) -> Void = { _ in }
    var onSelectVolume: (Int, String) -> Void = { _, _ in }
    var onDoubleTapVolume: (Int, String) -> Void = { _, _ in }
    var onDoubleTap: () -> Void = {}
    var onMoveWipeTower: (Double, Double) -> Void = { _, _ in }
    var onPaint: ([Line3], _ starts: Bool) -> Void = { _, _ in }
    var onPlaceObject: (Int, Transform3, Manipulation) -> Void = { _, _, _ in }
    var onPlaceObjects: ([(first: Int, second: Transform3)], Manipulation) -> Void = { _, _ in }
    var onOpenObjectMenu: (Int, Float, Float) -> Void = { _, _, _ in }
    var onOpenPlateMenu: ((Float, Float, Int?) -> Void)?
    /// A tap on another plate, with its index; null where plates are not picked.
    var onSelectPlate: ((Int) -> Void)?

    /// A press that may become a manipulation of the object [index], which
    /// stood at [startWorld]; of its volume [key] alone (Selection::Volume),
    /// or of the copy with its parts when null.
    private class Drag {
        let index: Int
        let startWorld: Affine3
        let key: String?
        var moved = false

        /// The other copies of a group a grabber holds, from where they stood.
        var group: [(first: Int, second: Affine3)] = []

        init(_ index: Int, _ startWorld: Affine3, _ key: String? = nil) {
            self.index = index
            self.startWorld = startWorld
            self.key = key
        }

        /// The other copies that go with [this]: the ones a finger drags along, or a gizmo's group.
        ///
        /// iOS: Kotlin's extension of Drag in the controller.
        func together() -> [(first: Int, second: Affine3)] {
            if let others = (self as? ObjectDrag)?.others, !others.isEmpty { return others }
            return group
        }
    }

    /// GLCanvas3D::Mouse::Drag: the object itself, touched at [startPosition].
    /// A copy of a multiple selection is [held]: the finger keeps the selection
    /// for its menu, as a right click does, and moved, drags the whole
    /// selection, the [others] copies from where they stood.
    private final class ObjectDrag: Drag {
        let startPosition: Vec3
        let held: Bool
        let others: [(first: Int, second: Affine3)]
        /// The selection mode's press on a selected copy: let go where it was pressed, the copy leaves the selection.
        let leaves: Bool

        init(
            _ index: Int,
            _ startWorld: Affine3,
            _ startPosition: Vec3,
            _ key: String? = nil,
            held: Bool = false,
            others: [(first: Int, second: Affine3)] = [],
            leaves: Bool = false
        ) {
            self.startPosition = startPosition
            self.held = held
            self.others = others
            self.leaves = leaves
            super.init(index, startWorld, key)
        }
    }

    /// GLGizmoBase::use_grabbers(): the move gizmo's grabber of [axis] at [startGrabber], the box centre at [startCenter].
    private final class MoveGrabberDrag: Drag {
        let axis: Int
        let startGrabber: Vec3
        let startCenter: Vec3

        init(_ index: Int, _ startWorld: Affine3, _ axis: Int, _ startGrabber: Vec3, _ startCenter: Vec3, _ key: String?) {
            self.axis = axis
            self.startGrabber = startGrabber
            self.startCenter = startCenter
            super.init(index, startWorld, key)
        }
    }

    /// The scale gizmo's grabber [id], scaling about the box [center] as the
    /// grabber moves from [start], or the selected volume [key] as [volume] says.
    private final class ScaleGrabberDrag: Drag {
        let id: Int
        let start: Vec3
        let bottomCenter: Vec3
        let center: Vec3
        let volume: VolumeScaling?

        /// The scale reached, along the axes of the gizmo's frame.
        var scale = Vec3(x: 1.0, y: 1.0, z: 1.0)

        init(
            _ index: Int,
            _ startWorld: Affine3,
            _ id: Int,
            _ start: Vec3,
            _ bottomCenter: Vec3,
            _ center: Vec3,
            _ key: String?,
            _ volume: VolumeScaling?
        ) {
            self.id = id
            self.start = start
            self.bottomCenter = bottomCenter
            self.center = center
            self.volume = volume
            super.init(index, startWorld, key)
        }
    }

    /// Selection::scale_and_translate() of a volume, which is independent:
    /// along the reference system's [linear] part about the volume's [origin]
    /// in the world; [frame] the reference's rotation and [box] the volume's
    /// box along it, as the drag began.
    private final class VolumeScaling {
        let linear: Affine3
        let origin: Vec3
        let frame: Affine3
        let box: Box3

        init(_ linear: Affine3, _ origin: Vec3, _ frame: Affine3, _ box: Box3) {
            self.linear = linear
            self.origin = origin
            self.frame = frame
            self.box = box
        }
    }

    /// GLGizmoCut3D's [grabber], or the plane itself, pressed at [startPoint]
    /// while the plane stood at [startPlane]; the plane it has taken, and for a
    /// rotation the angle it turned by.
    private final class CutDrag: Drag {
        let grabber: CutGrabber
        let startPlane: Affine3
        let startPoint: Vec3
        var plane: Affine3
        var angle = 0.0

        init(_ index: Int, _ grabber: CutGrabber, _ startPlane: Affine3, _ startPoint: Vec3) {
            self.grabber = grabber
            self.startPlane = startPlane
            self.startPoint = startPoint
            plane = startPlane
            super.init(index, startPlane)
        }
    }

    /// An ear of the brim ears tool ([ear]), which the finger holds.
    private final class BrimEarDrag: Drag {
        let ear: Int

        init(_ index: Int, _ ear: Int, _ start: Affine3) {
            self.ear = ear
            super.init(index, start)
        }
    }

    /// A connector of the cut, held at [index], where the finger dragged it last.
    private final class CutConnectorDrag: Drag {
        let connector: Int
        var position: Vec3?

        init(_ index: Int, _ connector: Int, _ start: Affine3) {
            self.connector = connector
            super.init(index, start)
        }
    }

    /// The cut line (m_line_beg and m_line_end), from where the finger went down
    /// to where it is, a millimetre past the near plane, and the direction the
    /// finger's ray looks along there.
    private final class CutLineDrag: Drag {
        let begin: Vec3
        var end: Vec3
        var direction = Vec3.unitZ

        init(_ index: Int, _ start: Affine3, _ begin: Vec3) {
            self.begin = begin
            end = begin
            super.init(index, start)
        }
    }

    /// SurfaceDrag of the text tool's text, from [start], with the scene as it
    /// stood then; the transformation in its object it has taken.
    private final class TextDrag: Drag {
        let start: TextDragStart
        let startScene: [SceneObject]
        var volume: Affine3?

        init(_ start: TextDragStart, _ startWorld: Affine3, _ startScene: [SceneObject]) {
            self.start = start
            self.startScene = startScene
            super.init(start.index, startWorld)
        }
    }

    /// The rotation ring of the text or SVG tool held by its grabber
    /// (m_rotate_gizmo): the ring as it stood when the drag began, the ring's
    /// angle (up, PI / 2, at rest), and the scene as it stood then.
    private final class TextRotateDrag: Drag {
        let ring: RotateGizmo
        let startScene: [SceneObject]
        var angle = 0.5 * Double.pi

        init(_ index: Int, _ startWorld: Affine3, _ ring: RotateGizmo, _ startScene: [SceneObject]) {
            self.ring = ring
            self.startScene = startScene
            super.init(index, startWorld)
        }
    }

    /// The text tool's text, which a finger drags over its object's surface.
    private var textDrag: TextDragView?
    var onTextDragged: (Affine3) -> Void = { _ in }
    var onTextTurned: (Double) -> Void = { _ in }

    func setTextDrag(_ view: TextDragView?) {
        if textDrag == view { return }
        textDrag = view
        if drag is TextDrag || drag is TextRotateDrag { drag = nil }
        invalidate()
    }

    /// The 3D view's camera, which the page keeps through the activity's recreation; null before it framed the bed.
    func savedCameraState() -> [Double]? {
        if framedBed == nil && !restoredView { return nil }
        if assembly != nil {
            return plateCameraView.map { view in
                let camera = OrcaCamera()
                camera.loadView(view)
                return camera.saveState()
            }
        }
        return camera.saveState()
    }

    /// The camera's view the page kept through the activity's recreation (savedCameraState()).
    func restoreCameraState(_ state: [Double]) {
        if camera.restoreState(state) {
            restoredView = true
            invalidate()
        }
    }

    /// The camera's matrices and viewport (GLGizmoTextureDisplacement's view projection).
    func matrices() -> TextureCamera {
        TextureCamera(
            view: camera.viewMatrix.elements(),
            projection: camera.projectionMatrix,
            viewport: [0.0, 0.0, Double(camera.viewportWidth), Double(camera.viewportHeight)]
        )
    }

    /// Where the camera stands and looks, for the text tool's "Set text to face camera".
    func eye() -> CameraEye {
        let position = camera.position()
        let forward = camera.dirForward()
        return CameraEye(
            position: Vector3(x: position.x, y: position.y, z: position.z),
            forward: Vector3(x: forward.x, y: forward.y, z: forward.z),
            perspective: !camera.orthographic
        )
    }

    /// The rotation gizmo's grabber of [axis], turning about the sphere [center] by [angle].
    private final class RotateGrabberDrag: Drag {
        let axis: Int
        let center: Vec3
        let sphereRadius: Double
        var angle = 0.0

        init(_ index: Int, _ startWorld: Affine3, _ axis: Int, _ center: Vec3, _ sphereRadius: Double, _ key: String?) {
            self.axis = axis
            self.center = center
            self.sphereRadius = sphereRadius
            super.init(index, startWorld, key)
        }
    }

    /// Whether a finger holds an object or a grabber it can move, or paints a
    /// stroke that follows it, instead of orbiting the camera.
    var moving: Bool { drag != nil || paintingStroke || measureRay != nil || brimRay != nil || textureAdjustDrag != nil }

    /// Whether a finger holds an object it has not moved yet, which a long press turns into its context menu.
    var holdsObject: Bool {
        (drag as? ObjectDrag)?.moved == false || (drag as? CutConnectorDrag)?.moved == false || (drag as? BrimEarDrag)?.moved == false ||
            (drag as? CutDrag).map { $0.grabber == .plane && !$0.moved } == true
    }

    /// GLGizmoCut3D::on_mouse() takes a right click on the pieces of a planar cut outside the connectors' window.
    private var selectsCutParts: Bool { cut.map { !$0.editingConnectors && !$0.dovetail && !$0.drawingLine } == true }

    /// Plater::priv::on_right_click() for the object the finger holds: asks for
    /// its menu at the point ([x], [y]) and lets the object go. Returns false
    /// when the finger holds no object.
    func openObjectMenu(_ x: Float, _ y: Float) -> Bool {
        if let held = drag as? BrimEarDrag, !held.moved {
            // GLGizmoBrimEars::gizmo_event(RightDown) over an ear: it goes.
            drag = nil
            onBrimEars(.delete(BrimEarsTouch.Delete(index: held.ear)))
            invalidate()
            return true
        }
        if let held = drag as? CutDrag, held.grabber == .plane && !held.moved {
            // A right click on the plane: the piece under it (m_part_selection.toggle_selection()).
            drag = nil
            invalidate()
            return selectCutPart(x, y)
        }
        if let held = drag as? CutConnectorDrag, !held.moved {
            // A connector held still joins the selection or leaves it, as a click with Shift or Alt does.
            drag = nil
            onCutConnector(.select(CutConnectorEvent.Select(index: held.connector, toggle: true)))
            return true
        }
        guard let held = drag as? ObjectDrag else { return false }
        // GLCanvas3D::on_mouse(): no right click while the variable layer height is on.
        if held.moved || isEditingLayers { return false }
        drag = nil
        onOpenObjectMenu(held.index, x, y)
        return true
    }

    /// Plater::priv::on_right_click() over empty space: the canvas's menu at the
    /// point ([x], [y]), the plate's own over a plate (on_plate_right_click()).
    /// Returns false when the view has none.
    func openPlateMenu(_ x: Float, _ y: Float) -> Bool {
        if cut != nil { return selectCutPart(x, y) }
        if isEditingLayers { return false }
        guard let open = onOpenPlateMenu else { return false }
        if assembly != nil {
            // The assembly view picks no plate, and has no menu over empty space while something is selected.
            if selectedIndex != nil || !selectedIndexes.isEmpty { return false }
            open(x, y, nil)
            return true
        }
        // A right click on a plate selects it first.
        selectPlateAt(x, y)
        open(x, y, plateAt(x, y))
        return true
    }

    /// GLCanvas3D::on_mouse()'s double click, after its taps: the page switches
    /// the settings. The assembly view's canvas posts no such event.
    func doubleClicked() {
        if assembly == nil { onDoubleTap() }
    }

    /// GLGizmoCut3D::on_mouse() for a right click: the pieces, the one under the point ([x], [y]) turned over.
    private func selectCutPart(_ x: Float, _ y: Float) -> Bool {
        if !selectsCutParts { return false }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
        onCutPart(ray)
        return true
    }

    /// GLCanvas3D::on_mouse() for a click on a plate (m_hover_plate_idxs): the
    /// plate under the point ([x], [y]) becomes the current one.
    func selectPlateAt(_ x: Float, _ y: Float) {
        if assembly != nil { return }
        guard let select = onSelectPlate else { return }
        guard let index = plateAt(x, y) else { return }
        if index != plates.current { select(index) }
    }

    /// m_hover_plate_idxs: the plate under the point ([x], [y]) on the bed, null for none.
    private func plateAt(_ x: Float, _ y: Float) -> Int? {
        if assembly != nil { return nil }
        guard let bed else { return nil }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return nil }
        let direction = ray.b - ray.a
        if abs(direction.z) < 1e-12 { return nil }
        let t = -ray.a.z / direction.z
        if t < 0.0 { return nil }
        let point = ray.a + direction * t
        let area = bed.buildVolume
        return plates.origins.firstIndex { origin in
            point.x >= area.min.x + origin.x && point.x <= area.max.x + origin.x &&
                point.y >= area.min.y + origin.y && point.y <= area.max.y + origin.y
        }
    }

    /// iOS: Compose's Color gives its components; SwiftUI's gives them resolved,
    /// and the canvas colour is the same in every environment.
    func setAppearance(_ canvas: Color, _ dark: Bool, _ density: Float) {
        let resolved = canvas.resolve(in: EnvironmentValues())
        background = [resolved.red, resolved.green, resolved.blue, resolved.opacity]
        self.dark = dark
        self.density = density
        invalidate()
    }

    func setViewport(_ width: Int, _ height: Int) {
        camera.setViewport(width, height)
        invalidate()
    }

    func setBed(_ bed: SceneBed?) {
        self.bed = bed
        renderer.setBed(bed)
        invalidate()
    }

    /// The plates at [origins], with the one at [current] current. After a
    /// plate joins them, the view frames them all
    /// (Plater::priv::on_action_add_plate: REQUIRES_ZOOM_TO_ALL_PLATE); when
    /// the view [follows] the current plate, another one turns it to that plate.
    func setPlates(_ origins: [Point2], _ current: Int, _ follows: Bool, _ names: [String], _ imexModes: [String] = []) {
        let added = origins.count > plates.origins.count
        let moved = current != plates.current
        plates = ScenePlates(origins: origins.map { Vec3(x: $0.x, y: $0.y, z: 0.0) }, current: current, names: names, imexModes: imexModes)
        renderer.setPlates(plates)
        if let bed, framedBed === bed, camera.viewportWidth > 1 {
            if added {
                camera.sceneBox = sceneBox()
                if let box = allPlatesBox() { camera.zoomToBox(box, Self.zoomToPlateMarginFactor) }
            } else if follows && moved {
                if let box = currentPlateBox() { camera.selectPlateView(box.center()) }
            }
        }
        invalidate()
    }

    func setShells(_ shells: [SceneObject]) {
        shellBox = shells.map(\.bounds).reduceOrNull { $0.merge($1) }
        renderer.setShells(shells)
        invalidate()
    }

    func setToolMarker(_ mesh: MeshData?, _ position: Vec3?, _ imex: ImexMarkers? = nil, _ axis: Vec3? = nil) {
        renderer.setToolMarker(mesh, position, imex, axis)
        invalidate()
    }

    /// The ghosts of the current plate's secondary IDEX/IQEX heads, which the scene draws and a tap picks.
    private var imexGhosts: SceneImexGhosts?

    /// A tap on a ghost: its physical head (Plater::on_imex_ghost_click()).
    var onImexGhostTap: (Int) -> Void = { _ in }

    /// The plates' collision volume previews. GLCanvas3D::on_mouse() clears the
    /// intersections while a drag moves the copies
    /// (PartPlate::clear_exclusion_volume_intersections()); they show again
    /// with the next ones, worked out where the copies were left.
    private var exclusion: PlateExclusion?
    private var exclusionIntersectionsCleared = false

    func setExclusion(_ value: PlateExclusion?) {
        if value == exclusion { return }
        if !sameList(value?.intersections, exclusion?.intersections) { exclusionIntersectionsCleared = false }
        exclusion = value
        renderer.setExclusion(shownExclusion())
        invalidate()
    }

    private func shownExclusion() -> PlateExclusion? {
        guard var shown = exclusion else { return nil }
        if exclusionIntersectionsCleared && !shown.intersections.isEmpty { shown.intersections = [] }
        return shown
    }

    private func clearExclusionIntersections() {
        if exclusionIntersectionsCleared { return }
        exclusionIntersectionsCleared = true
        renderer.setExclusion(shownExclusion())
    }

    /// GLGizmoTextureDisplacement's view of the part it textures, and its file as it was read.
    private var textureView: TextureView?
    private var textureViewFile: LoadedTextureView?

    func setTextureView(_ view: TextureView?) {
        if view == textureView { return }
        textureView = view
        renderer.setTextureView(view, textureViewFile)
        invalidate()
    }

    func setTextureViewFile(_ loaded: LoadedTextureView?) {
        if loaded === textureViewFile { return }
        textureViewFile = loaded
        renderer.setTextureView(textureView, loaded)
        invalidate()
    }

    func setImexGhosts(_ ghosts: SceneImexGhosts?) {
        if ghosts === imexGhosts { return }
        imexGhosts = ghosts
        renderer.setImexGhosts(ghosts)
        invalidate()
    }

    /// GLCanvas3D::_picking_pass_imex_ghosts() and the left up that follows it:
    /// the ray under the finger against every ghost of the current plate's box
    /// (transformed_bounding_box()), in the order the ghosts are baked, copy by
    /// copy and head by head; the first hit is clicked. Whether one was.
    func tapImexGhost(_ x: Float, _ y: Float) -> Bool {
        guard let ghosts = imexGhosts else { return false }
        if ghosts.heads.isEmpty { return false }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
        let direction = ray.b - ray.a
        if direction.x == 0.0 && direction.y == 0.0 && direction.z == 0.0 { return false }
        let origin = plates.currentOrigin
        let copies = Dictionary(grouping: objects.filter(ghosts.ghosts), by: \.index).sorted { $0.key < $1.key }
        for (_, volumes) in copies {
            for head in ghosts.heads {
                let box = volumes.map { volume in volume.mesh.bounds.transformed(head.world(origin, volume.world)) }.reduce { $0.merge($1) }
                if rayHitsBox(ray.a, direction, box) {
                    onImexGhostTap(head.head)
                    return true
                }
            }
        }
        return false
    }

    /// The copies the center of mass markers weigh (GLCanvas3D::CenterOfMass); null while they hide.
    private var centerOfMassCopies: [SceneCopyMass]?

    /// The preview's: the G-code's masses and the top layer shown; null while they hide.
    private var gcodeCenterOfMass: GcodeCenterOfMass?

    /// The markers as they stood the last time, and what they were worked out from.
    private var massMarkers: [CenterOfMassMarkers] = []
    private var massMarkersOf: MassMarkersSource?

    /// iOS: Kotlin's List<Any> of what the markers were worked out from, whose lists it tells by
    /// their identity: [objects] and [centerOfMassCopies] by how many times they changed.
    private enum MassMarkersSource: Equatable {
        case gcode(GcodeCenterOfMass)
        case copies(objects: Int, copies: Int)
    }

    private var objectsVersion = 0
    private var copiesVersion = 0

    /// CenterOfMass::m_drawn: the markers drawn last, which a tap picks from, of
    /// the finished print and, in the preview, of what is printed up to the top
    /// layer shown; and m_picked, the one whose details show.
    private var drawnMarkers: [CenterOfMassMarkers] = []
    private var massPick: CenterOfMassPick?

    /// The details of the picked marker and where their window stands beside it, while they show.
    let centerOfMassShown = StateFlow<CenterOfMassShown?>(nil)

    /// Where the details' window stands on the view, which takes no tap but lets a finger turn the view (details_contain()).
    var centerOfMassDetailsBounds: CGRect?

    func setCenterOfMass(_ copies: [SceneCopyMass]?, _ gcode: GcodeCenterOfMass?) {
        if sameList(copies, centerOfMassCopies) && gcode == gcodeCenterOfMass { return }
        centerOfMassCopies = copies
        copiesVersion += 1
        gcodeCenterOfMass = gcode
        invalidate()
    }

    /// CenterOfMass::render(): the markers of the copies as they stand now,
    /// none while a tool but the move, rotate, scale and lay on face ones works
    /// on the surface a marker would cover, nor in the assembly view; the
    /// section view cuts them away by their centers, as it does the toolpaths'
    /// option markers.
    private func drawnCenterOfMass() -> [CenterOfMassMarkers] {
        let hidden = assembly != nil || painting || cut != nil || measure != nil || brimEars != nil || meshBoolean != nil || textDrag != nil
        let copies = hidden ? nil : centerOfMassCopies
        let sets: [CenterOfMassMarkers]
        if let gcode = gcodeCenterOfMass {
            if massMarkersOf != .gcode(gcode) {
                massMarkers = CenterOfMass.gcodeMarkers(gcode)
                massMarkersOf = .gcode(gcode)
            }
            sets = massMarkers
        } else if let copies {
            let of = MassMarkersSource.copies(objects: objectsVersion, copies: copiesVersion)
            if massMarkersOf != of {
                massMarkers = [CenterOfMass.modelMarkers(copies, objects)]
                massMarkersOf = of
            }
            sets = massMarkers
        } else {
            sets = []
        }
        if let plane = canvasClippingPlane() {
            let clips = plane.map { Double($0) }
            drawnMarkers = sets.map { markers in
                markers.map { ofKind in
                    ofKind.filter { marker in
                        let center = marker.center
                        return !(clips[0] * center.x + clips[1] * center.y + clips[2] * center.z + clips[3] < 0.0)
                    }
                }
            }
        } else {
            drawnMarkers = sets
        }
        return drawnMarkers
    }

    /// CenterOfMass::render_details(): the picked marker's details beside it,
    /// gone with the markers or with what it stood for.
    private func placeCenterOfMassDetails() {
        guard let pick = massPick, let ofKind = drawnMarkers.getOrNull(pick.set)?.getOrNull(pick.kind.ordinal), ofKind.count == pick.count else {
            massPick = nil
            centerOfMassShown.update { $0 = nil }
            return
        }
        let marker = ofKind[pick.index]
        let shown = camera.project(marker.center).map { x, y in
            CenterOfMassShown(
                details: CenterOfMass.details(pick, marker, gcodeCenterOfMass),
                x: Float(x + 2.0 * CenterOfMass.markerRadii[pick.kind.ordinal] * Double(density)),
                y: Float(y)
            )
        }
        centerOfMassShown.update { $0 = shown }
    }

    /// CenterOfMass::on_left_down(): the marker at the point of the view, in
    /// the order they cover each other; a finger takes one [slop] pixels off
    /// its disc when none holds the point. Null for none.
    func centerOfMassAt(_ x: Float, _ y: Float, _ slop: Float) -> CenterOfMassPick? {
        if drawnMarkers.allSatisfy({ set in set.allSatisfy(\.isEmpty) }) { return nil }
        let right = camera.dirRight()
        return CenterOfMass.pick(
            drawnMarkers, Double(x), Double(y), Double(slop), right, { CenterOfMass.markerRadii[$0.ordinal] * pixel() }, camera.project
        )
    }

    /// GLGizmosManager::on_mouse() takes a press before the canvas: a grabber of
    /// the open move, rotate or scale gizmo, or a face of the lay on face tool,
    /// under the point.
    func gizmoAt(_ x: Float, _ y: Float, _ grabberRadius: Float) -> Bool {
        if grabberAt(Double(x), Double(y), Double(grabberRadius)) != nil { return true }
        if gizmo != .layOnFace || !editable { return false }
        guard let target = objects.first(where: { $0.index == selectedIndex }) else { return false }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
        return layOnFace.faceAt(target.world, ray) != nil
    }

    /// The details of the marker a click picked show (m_picked).
    func showCenterOfMass(_ pick: CenterOfMassPick) {
        massPick = pick
        invalidate()
    }

    /// CenterOfMass::hide_details(): whether they showed.
    @discardableResult
    func hideCenterOfMass() -> Bool {
        if massPick == nil { return false }
        massPick = nil
        invalidate()
        return true
    }

    /// details_contain(): the details' window covers the point.
    func inCenterOfMassDetails(_ x: Float, _ y: Float) -> Bool {
        massPick != nil && centerOfMassDetailsBounds?.contains(CGPoint(x: CGFloat(x), y: CGFloat(y))) == true
    }

    /// A finger or a mouse button down on the view, which [layer] is told of.
    private var held = false

    func setHeld(_ held: Bool) {
        if held == self.held { return }
        self.held = held
        layer?.setHeld(held)
    }

    func setLayer(_ layer: (any PlateLayer)?) {
        if layer === self.layer { return }
        self.layer?.setOnChanged(nil)
        self.layer?.setHeld(false)
        self.layer = layer
        layer?.setHeld(held)
        layerBox = layer.map { layer in
            let bounds = layer.bounds
            return Box3(min: Vec3(x: bounds.min.x, y: bounds.min.y, z: bounds.min.z), max: Vec3(x: bounds.max.x, y: bounds.max.y, z: bounds.max.z))
        }
        // iOS: the layer asks from any thread, and the surface takes requests on the main one.
        layer?.setOnChanged { [weak surface = self.surface] in
            guard let surface else { return }
            Task { @MainActor in surface.requestRender() }
        }
        renderer.setLayer(layer)
        invalidate()
    }

    /// New objects replace what a finger was moving: the scene no longer has it where the move began.
    /// The volumes of the copies, made for the assembly view when [inAssembly], at an explosion ratio of 1.
    func setObjects(_ objects: [SceneObject], _ inAssembly: Bool = false, source: [PlateObject]? = nil) {
        drag = nil
        liveClearance = nil
        self.source = source
        copyOwners = (source ?? []).enumerated().flatMap { objectIndex, plateObject -> [CopyOwner] in
            let frame: Transform3? = if case .importedModel(let model) = plateObject { model.frame } else { nil }
            let ownVolume = Affine3((frame ?? Transform3.identity).columns)
            return plateObject.instances.map { CopyOwner(objectIndex, $0.inspection.mesh.value, ownVolume) }
        }
        meshExtents.retain(objects.map(\.mesh))
        loaded = objects
        volumeLeft = false
        objectsInAssembly = inAssembly
        plateObjects = inAssembly ? objects.map { $0.exploded((assembly?.explosionRatio ?? 1.0) - 1.0) } : objects
        showObjects(plateObjects + wipeTower)
        if inAssembly { placeAssemblySection() }
    }

    /// The cut of the assembly view's section the engine made, GL_TRIANGLES corners; null for none.
    func setAssemblySection(_ cut: [Float]?) {
        sectionCut = cut
        invalidate()
    }

    /// The canvas section view as the page has it. The view aims it
    /// (align_section_view_to_camera()): the first cut faces the camera, and
    /// "Set viewing angle" ([CanvasSectionView.aims]) takes its direction anew.
    func setCanvasSection(_ section: CanvasSectionView?) {
        let previous = canvasSection
        if previous == section { return }
        canvasSection = section
        let again = if let previous, let section { previous.assembly == section.assembly && previous.aims != section.aims } else { false }
        if let section, (section.ratio > 0.0 && section.normal == nil) || again {
            let forward = -camera.dirForward()
            // iOS: SwiftUI updates the view here, where the page's state takes no change
            // (see onAssemblySelection in invalidate()): the page hears of it on the main queue's next turn.
            let aim = onSectionAim
            DispatchQueue.main.async { aim(Vector3(x: forward.x, y: forward.y, z: forward.z)) }
        }
        if assembly != nil { placeAssemblySection() }
        invalidate()
    }

    /// The plane the canvas section view clips at now, normal and offset; null while it clips nothing.
    private func sectionViewPlane() -> (first: Vec3, second: Double)? {
        if assembly != nil { return sectionPlane }
        return canvasSection?.plane.map { (first: Vec3(x: $0.normal.x, y: $0.normal.y, z: $0.normal.z), second: $0.offset) }
    }

    func setCanvasSectionCut(_ cut: [Float]?) {
        canvasSectionCut = cut
        invalidate()
    }

    /// _get_section_view_plane() of the assembly view's canvas: the plane
    /// sweeping the sphere of its spread volumes' box from the camera's side,
    /// told to the page while it clips.
    private func placeAssemblySection() {
        guard assembly != nil, let section = canvasSection, section.assembly && section.ratio > 0.0,
            let normal = section.normal, let box = objectsBox()
        else {
            sectionPlane = nil
            return
        }
        let n = Vec3(x: normal.x, y: normal.y, z: normal.z)
        let radius = 0.5 * box.size().norm()
        let plane = (first: n, second: n.dot(box.center()) + radius - 2.0 * radius * section.ratio)
        if samePair(plane, sectionPlane) { return }
        sectionPlane = plane
        onAssemblySection(normal, plane.second)
    }

    /// Plater::priv::set_current_panel() between the 3D view and the assembly
    /// view: each keeps its view of the camera while the other shows. While the
    /// assembly view shows, the volumes move on with its explosion ratio
    /// (GLVolume::explosion_ratio).
    func setAssembly(_ view: AssemblyView?) {
        let previous = assembly
        if previous == view { return }
        assembly = view
        if (previous == nil) != (view == nil) {
            drag = nil
            if view != nil {
                plateCameraView = camera.view()
                let kept = assemblyCameraView
                if let kept {
                    camera.loadView(kept)
                } else {
                    camera.loadView(OrcaCamera().view())
                    zoomToVolumes = true
                }
            } else {
                assemblyCameraView = camera.view()
                if let plateCameraView { camera.loadView(plateCameraView) }
                zoomToVolumes = false
            }
            if view == nil { sectionPlane = nil }
            showObjects(plateObjects + wipeTower)
        } else if objectsInAssembly, let previous, let view, previous.explosionRatio != view.explosionRatio {
            plateObjects = plateObjects.map { $0.exploded(view.explosionRatio - previous.explosionRatio) }
            showObjects(plateObjects + wipeTower)
        }
        if view != nil {
            placeAssemblySection()
            invalidate()
        }
    }

    /// The cut gizmo on the copy at [index], or none. While it is open the scene
    /// shows that copy alone (InstancesHider and toggle_model_objects_visibility).
    ///
    /// GLGizmoMeasure opens, changes or closes: the scene shows the measured
    /// volumes alone (toggle_selected_volume_visibility()).
    func setMeasure(_ view: MeasureView?, _ indexes: Set<Int>) {
        if measure == view && measuredIndexes == indexes { return }
        let shownChanged = (measure == nil) != (view == nil) || measuredIndexes != indexes || measure?.volumes != view?.volumes
        measure = view
        measuredIndexes = indexes
        if view == nil { measureRay = nil }
        if shownChanged { showObjects(plateObjects + wipeTower) } else { invalidate() }
    }

    /// GLGizmoBrimEars opens, changes or closes.
    func setBrimEars(_ view: BrimEarsView?, _ index: Int?) {
        if brimEars == view && brimEarsIndex == index { return }
        brimEars = view
        brimEarsIndex = index
        if view == nil {
            brimRay = nil
            if drag is BrimEarDrag { drag = nil }
        }
        showHiddenCopies()
    }

    /// The move and scale gizmos' reference system: the copy's placement in object coordinates, null in the world's.
    private var moveFrame: Affine3?

    func setMoveFrame(_ frame: Transform3?) {
        let affine = frame.map { Affine3($0.columns) }
        if affine.map({ $0.elements() == moveFrame?.elements() }) ?? (moveFrame == nil) { return }
        moveFrame = affine
        invalidate()
    }

    /// GLGizmoMeshBoolean opens, takes other volumes, or closes.
    func setMeshBoolean(_ view: MeshBooleanView?, _ index: Int?) {
        if meshBoolean == view && meshBooleanIndex == index { return }
        meshBoolean = view
        meshBooleanIndex = index
        showHiddenCopies()
    }

    func setCut(_ cut: CutView?, _ index: Int?) {
        if self.cut == cut && cutIndex == index { return }
        let opened = (self.cut == nil) != (cut == nil) || cutIndex != index
        self.cut = cut
        cutIndex = index
        if cut == nil {
            cutContour = nil
            cutSection = nil
        }
        if opened {
            if drag is CutDrag || cut != nil { drag = nil }
            showObjects(plateObjects + wipeTower)
        } else if !(cut?.previewParts ?? []).isEmpty != shownPreview {
            showObjects(plateObjects + wipeTower)
        } else {
            invalidate()
        }
    }

    func setCutPartMeshes(_ meshes: LinkedHashMap<String, MeshData>) {
        cutPartMeshes = meshes
        // The object gives way to its parts once they are there (toggle_model_objects_visibility()).
        showObjects(plateObjects + wipeTower)
    }

    func setCutConnectorMeshes(_ meshes: LinkedHashMap<String, MeshData>) {
        cutConnectorMeshes = meshes
        invalidate()
    }

    /// The outline and the section of the cut plane, as GL_TRIANGLES corners.
    func setCutMeshes(_ contour: [Float]?, _ section: [Float]?) {
        cutContour = contour
        cutSection = section
        invalidate()
    }

    func setPainting(_ value: Bool) {
        if painting == value { return }
        painting = value
        paintingStroke = false
        clearPaintCursor()
        drag = nil
        showHiddenCopies()
    }

    /// The painting tool's brush cursor (GLGizmoPainterBase::render_cursor()); null for a tool without one.
    private var paintCursor: PaintCursor?

    /// Where the finger painting meets the painted copy, in the world (m_rr.hit), while it does.
    private var paintCursorHit: Vec3?

    /// render_cursor_circle()'s circle while a finger paints with the circle.
    let paintCircle = StateFlow<PaintCursorCircle?>(nil)

    func setPaintCursor(_ cursor: PaintCursor?) {
        if paintCursor == cursor { return }
        paintCursor = cursor
        clearPaintCursor()
        if let at = hoverPosition, painting && !paintingStroke {
            showPaintCursor(Float(at.x), Float(at.y), camera.mouseRay(Double(at.x), Double(at.y)).flatMap(paintedHit))
        }
        invalidate()
    }

    /// update_raycast_cache() of the 3D view: the nearest point where [ray]
    /// meets the painted copy's model parts, past what the section clips and,
    /// but in the assembly view, what sinks under the plate; null off them.
    private func paintedHit(_ ray: Line3) -> Vec3? {
        // get_raycaster_clipping_plane(): the tool's clipper, else (texture displacement) the section view's.
        let plane = ((paintSection?.position ?? 0.0) > 0.0 ? paintSectionPlane : nil) ?? (paintSection == nil ? sectionViewPlane() : nil)
        let clipped = { (point: Vec3) -> Bool in
            guard let plane else { return false }
            return plane.first.dot(point) > plane.second
        }
        return objects.filter { $0.index == selectedIndex && !$0.modifier && !$0.overlay }
            .compactMap { $0.unproject(ray, sinkingLimit: assembly == nil, clipped: clipped) }
            .min { ($0 - ray.a).norm() < ($1 - ray.a).norm() }
    }

    /// render_cursor(): the cursor where the finger at ([x], [y]) meets the
    /// painted copy at [hit], none off it; the circle's radius is
    /// m_cursor_radius at the camera's zoom.
    private func showPaintCursor(_ x: Float, _ y: Float, _ hit: Vec3?) {
        let cursor = paintCursor
        paintCursorHit = cursor != nil ? hit : nil
        let circle: PaintCursorCircle? = if let cursor, cursor.shape == .circle, hit != nil {
            PaintCursorCircle(
                center: CGPoint(x: CGFloat(x), y: CGFloat(y)),
                radius: Float(cursor.radius * camera.zoom),
                steps: circleCursorSteps(camera.zoom / Double(density)),
                rightButton: cursor.rightButton
            )
        } else {
            nil
        }
        paintCircle.update { $0 = circle }
        invalidate()
    }

    private func clearPaintCursor() {
        paintCursorHit = nil
        paintCircle.update { $0 = nil }
    }

    /// get_projected_mouse_positions()'s mouse positions as rays: the finger's
    /// at ([x], [y]), then, once it moved a desktop pixel or more since the
    /// stroke's last touch, the positions a desktop pixel apart from here back
    /// to there, that touch last. Null when the finger's own ray is not cast.
    private func strokeRays(_ x: Float, _ y: Float) -> [Line3]? {
        guard let current = camera.mouseRay(Double(x), Double(y)) else { return nil }
        var rays = [current]
        let dx = Double(lastStrokeX - x)
        let dy = Double(lastStrokeY - y)
        let between = (hypot(dx, dy) / Double(density)).toInt()
        if between > 0 {
            for patch in 1...between {
                if let ray = camera.mouseRay(Double(x) + Double(patch) * dx / Double(between + 1), Double(y) + Double(patch) * dy / Double(between + 1)) {
                    rays.append(ray)
                }
            }
            if let ray = camera.mouseRay(Double(lastStrokeX), Double(lastStrokeY)) { rays.append(ray) }
        }
        return rays
    }

    /// render_cursor()'s sphere and height range, which the 3D view draws at the finger; the circle is the page's.
    private func paintCursorFrame() -> GizmoFrame? {
        guard let cursor = paintCursor else { return nil }
        guard let hit = paintCursorHit else { return nil }
        switch cursor.shape {
        case .circle:
            return nil
        case .sphere:
            return sphereCursorFrame(cursor, hit)
        case .heightRange:
            // bounding_box() of the model parts; the contours of every volume of the object.
            let volumes = objects.filter { $0.index == selectedIndex && !$0.overlay }
            guard let box = volumes.filter({ !$0.modifier }).map(\.bounds).reduceOrNull({ $0.merge($1) }) else { return nil }
            return heightRangeCursorFrame(cursor, hit, box, volumes.map { (first: $0.mesh, second: $0.world) }, density)
        }
    }

    /// The painting tool's section (ObjectClipper): as the page has it, the
    /// normal its plane keeps, the plane itself (m_clp), and the cut.
    private var paintSection: PaintSectionView?
    private var paintSectionPlane: (first: Vec3, second: Double)?
    private var paintSectionCut: [Float]?
    var onPaintSection: (Vector3, Double) -> Void = { _, _ in }

    /// GLGizmosManager::update_section_view(): the tool's ObjectClipper at the
    /// canvas section's ratio and normal (set_position_by_ratio()), over the
    /// copy's box; the brim ears tool's plane is always level; the tool
    /// closing lets the plane go (on_release()).
    func setPaintSection(_ section: PaintSectionView?) {
        let previous = paintSection
        if previous == section { return }
        paintSection = section
        let normal = section.flatMap { $0.level ? Vec3(x: 0.0, y: 0.0, z: 1.0) : $0.normal.map { Vec3(x: $0.x, y: $0.y, z: $0.z) } }
        if let section, let normal, !(section.position <= 0.0) {
            let center = Vec3(x: section.center.x, y: section.center.y, z: section.center.z)
            let plane = (first: normal, second: normal.dot(center) + section.radius - section.position * 2.0 * section.radius)
            if !samePair(plane, paintSectionPlane) {
                paintSectionPlane = plane
                onPaintSection(Vector3(x: normal.x, y: normal.y, z: normal.z), plane.second)
            }
        } else {
            paintSectionPlane = nil
        }
        invalidate()
    }

    func setPaintSectionCut(_ cut: [Float]?) {
        paintSectionCut = cut
        invalidate()
    }

    /// GLGizmoPainterBase::get_clipping_plane_data(), and GLGizmosManager::get_clipping_plane()
    /// for the brim ears tool: the section's plane while it is past 0, as the shader takes it.
    private func paintingClippingPlane() -> [Float]? {
        if (!painting && brimEars == nil) || (paintSection?.position ?? 0.0) <= 0.0 { return nil }
        guard let plane = paintSectionPlane else { return nil }
        let (normal, offset) = plane
        return [-Float(normal.x), -Float(normal.y), -Float(normal.z), Float(offset)]
    }

    /// The wipe tower stands in the scene beside the objects, and is picked and moved like one.
    func setWipeTower(_ tower: [SceneObject]) {
        let same = wipeTower.count == tower.count && zip(wipeTower, tower).allSatisfy { shown, given in
            shown.key == given.key && shown.color == given.color && shown.world.elements() == given.world.elements()
        }
        if same { return }
        wipeTower = tower
        showObjects(plateObjects + tower)
    }

    func setFlatteningPlanes(_ planes: [FlatteningPlane]) {
        if planes == flatteningPlanes { return }
        flatteningPlanes = planes
        layOnFace = LayOnFaceGizmo(planes)
        invalidate()
    }

    func setGizmo(_ gizmo: PlateGizmo?) {
        if self.gizmo == gizmo { return }
        self.gizmo = gizmo
        hoveredGrabber = nil
        hoveredFace = nil
        if drag != nil && !(drag is ObjectDrag) { drag = nil }
        invalidate()
    }

    func setSelected(_ indexes: Set<Int>) {
        if selectedIndexes == indexes { return }
        selectedIndexes = indexes
        invalidate()
    }

    func setSelection(_ index: Int?) {
        if selectedIndex == index { return }
        selectedIndex = index
        showHiddenCopies()
    }

    /// The support painting tool's overhang highlight, slope.normal_z; null while it is closed.
    private var slopeNormalZ: Float?

    /// "Vertical" and "Horizontal", and the screen column and row the stroke started in.
    private var verticalOnly = false
    private var horizontalOnly = false
    private var strokeX: Float = 0
    private var strokeY: Float = 0

    /// Where the stroke's last touch was on the screen (m_last_mouse_click), which its path goes back to.
    private var lastStrokeX: Float = 0
    private var lastStrokeY: Float = 0

    func setVerticalOnly(_ vertical: Bool) {
        verticalOnly = vertical
    }

    func setHorizontalOnly(_ horizontal: Bool) {
        horizontalOnly = horizontal
    }

    func setSlope(_ normalZ: Float?) {
        if slopeNormalZ == normalZ { return }
        slopeNormalZ = normalZ
        invalidate()
    }

    func setEditable(_ editable: Bool) {
        self.editable = editable
    }

    func setSelectedVolume(_ key: String?) {
        if selectedVolume == key { return }
        selectedVolume = key
        if drag?.key != nil { drag = nil }
        invalidate()
    }

    func setHighlightedVolumes(_ keys: Set<String>) {
        if highlightedVolumes == keys { return }
        highlightedVolumes = keys
        invalidate()
    }

    /// Once the plate can be edited again after a volume was left for the app
    /// to place, and the plate's [objects] are still those the scene was made
    /// from (the engine placed nothing), the volume goes back where they have it.
    func settleVolume(_ editable: Bool, _ objects: [PlateObject]) {
        if !volumeLeft || !editable { return }
        volumeLeft = false
        if objects == source { setObjects(loaded, objectsInAssembly, source: source) }
    }

    /// Selection::Volume in the 3D view: the volume the move, rotation and
    /// scale gizmos and a finger change alone. Lay on face, and the assembly
    /// view, still work on the copy.
    private func volumeMode() -> String? { gizmo != .layOnFace ? selectedVolume : nil }

    /// What the gizmos stand around: the selected volume, the selected copy,
    /// the first copy of a group, whose gizmos take the box of them all, or
    /// the wipe tower picked alone (Selection::is_wipe_tower()), whose
    /// volumes move together.
    private func selectedTarget() -> SceneObject? {
        volumeMode().flatMap { key in objects.first { $0.index == selectedIndex && $0.key == key } }
            ?? objects.first { $0.index == selectedIndex }
            ?? groupIndexes()?.first.flatMap { first in objects.first { $0.index == first } }
            ?? objects.first { $0.index == wipeTowerIndex }.flatMap { selectedIndex == nil && selectedIndexes == [wipeTowerIndex] ? $0 : nil }
    }

    /// What [drag] moves: its volume, or the copy.
    private func targetOf(_ drag: Drag) -> SceneObject? {
        drag.key.flatMap { key in objects.first { $0.index == drag.index && $0.key == key } } ?? objects.first { $0.index == drag.index }
    }

    /// The volumes drawn selected while one is selected alone: it, with the paint on it; null while copies are.
    private func selectedVolumes() -> Set<String>? {
        if selectedVolume == nil && !highlightedVolumes.isEmpty && assembly == nil { return highlightedVolumes }
        guard let key = selectedVolume else { return nil }
        return Set(plateObjects.filter { $0.index == selectedIndex && ($0.key == key || $0.paintedOn == key) }.map(\.key))
    }

    /// GLCanvas3D::on_mouse() for a left press. Gizmo grabbers come first, as
    /// they are drawn over the scene: within [grabberRadius] pixels of one, the
    /// finger takes it. Otherwise the object under the finger, found as the
    /// scene raycaster finds the hovered volume, becomes the selection, and an
    /// editable scene gets ready to move it from the touched point. Returns
    /// false when the finger is on neither.
    func press(_ x: Float, _ y: Float, _ grabberRadius: Float) -> Bool {
        if cut != nil { return pressCut(Double(x), Double(y), Double(grabberRadius)) }
        if let open = measure {
            // GLGizmoMeasure::on_mouse(): over the measured volumes, or a
            // selection's sphere, the finger is the tool's, which shows what is
            // under it and selects that where it lets go; elsewhere it turns
            // the camera, as the desktop tool leaves the mouse to the canvas.
            guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
            // The sphere is 7.5 pixels wide on the desktop; a fingertip takes it from further.
            let radius = max(Self.measureSphereRadius * pixel(), Double(grabberRadius) / camera.zoom)
            if !onMeasured(open, ray, radius) { return false }
            measureRay = ray
            measureRadius = radius
            onMeasure(measureTouch(ray, select: false))
            return true
        }
        if meshBoolean != nil {
            // GLGizmoMeshBoolean::gizmo_event(LeftDown): the copy's volume the
            // ray hits closest to the eye, modifiers too; elsewhere the finger
            // turns the camera.
            guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
            guard let hit = objects.filter({ $0.index == meshBooleanIndex && !$0.overlay })
                .compactMap({ volume in volume.raycast(ray).map { point in (first: volume, second: (point - ray.a).norm()) } })
                .min(by: { $0.second < $1.second })
            else { return false }
            onMeshBooleanPick(hit.first.key)
            return true
        }
        if let open = brimEars {
            // GLGizmoBrimEars::gizmo_event(LeftDown): an ear's grabber first,
            // then the copy's model parts, where an ear goes once the finger
            // lets go; elsewhere the finger turns the camera.
            guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
            if let ear = brimEarAt(open, ray, Double(grabberRadius) / camera.zoom) {
                drag = BrimEarDrag(brimEarsIndex ?? -1, ear, Affine3())
                invalidate()
                return true
            }
            // unproject_on_mesh2(): the model parts' raycasters, which pass by what
            // the section clips and what sinks under the plate.
            let plane = (paintSection?.position ?? 0.0) > 0.0 ? paintSectionPlane : nil
            let clipped = { (point: Vec3) -> Bool in
                guard let plane else { return false }
                return plane.first.dot(point) > plane.second
            }
            if !objects.contains(where: { $0.index == brimEarsIndex && !$0.modifier && $0.unproject(ray, sinkingLimit: true, clipped: clipped) != nil }) {
                return false
            }
            brimRay = ray
            onBrimEars(.explore(BrimEarsTouch.Explore(origin: ray.a.toVector(), direction: (ray.b - ray.a).toVector())))
            return true
        }
        // GLGizmoTextureDisplacement::on_mouse() with "Adjust placement" on: the handle, never a stroke.
        if let view = textureAdjust { return pressTextureAdjust(view, x, y, grabberRadius) }
        if painting {
            // GLGizmoPainterBase::gizmo_event(): a press on the painted object
            // starts a stroke there, and the engine finds the triangle under
            // it; off the object the finger turns the camera, as the gizmo
            // leaves the mouse to the canvas.
            guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
            guard let hit = paintedHit(ray) else { return false }
            paintingStroke = true
            strokeX = x
            strokeY = y
            lastStrokeX = x
            lastStrokeY = y
            showPaintCursor(x, y, hit)
            onPaint([ray], true)
            return true
        }
        if let text = textDrag {
            // on_mouse_for_rotation() before on_mouse_for_translate(): the ring's grabber first.
            if let started = pressTextRing(text, x, y, grabberRadius) {
                drag = started
                invalidate()
                return true
            }
            if let start = pressText(text, x, y) {
                drag = TextDrag(start, start.world, plateObjects)
                return true
            }
        }
        if gizmo == .layOnFace && editable {
            let target = objects.first { $0.index == selectedIndex }
            let ray = camera.mouseRay(Double(x), Double(y))
            let face: (first: Int, second: Vector3)? = if let target, let ray { layOnFace.faceAt(target.world, ray) } else { nil }
            if let target, let face {
                // GLGizmoFlatten::on_mouse(): a press on a face lays the object on it.
                onPlaceObject(target.index, Transform3(columns: target.world.elements()), .layOnFace(Manipulation.LayOnFace(normal: face.second)))
                return true
            }
        }
        if let grabbed = grabberAt(Double(x), Double(y), Double(grabberRadius)) {
            let (target, axis) = grabbed
            switch gizmo {
            case .rotate:
                drag = rotationSphere(target).map { sphere in
                    RotateGrabberDrag(target.index, target.world, axis, sphere.first, sphere.second, volumeMode())
                }
            case .scale:
                drag = scaleGizmo(target).map { gizmo in
                    let key = volumeMode()
                    let scaling = key != nil ? volumeScaling(target) : groupIndexes() == nil ? instanceScaling(target) : nil
                    return ScaleGrabberDrag(target.index, target.world, axis, gizmo.grabberCenter(axis), gizmo.grabberCenter(4), gizmo.center, key, scaling)
                }
            default:
                let move = moveGizmo(target)
                drag = MoveGrabberDrag(target.index, target.world, axis, move.grabberCenter(axis), move.center, volumeMode())
            }
            drag?.group = groupStarts(target.index)
            invalidate()
            return true
        }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return false }
        // get_raycaster_clipping_plane(): what the section view cuts away is not picked.
        let section = toolOwnsClipper() ? nil : sectionViewPlane()
        guard let picked = objects
            .compactMap({ sceneObject -> (first: SceneObject, second: Vec3)? in
                let point = if let section {
                    sceneObject.unproject(ray, sinkingLimit: false) { section.first.dot($0) > section.second }
                } else {
                    sceneObject.raycast(ray)
                }
                return point.map { (first: sceneObject, second: $0) }
            })
            .min(by: { ($0.second - ray.a).norm() < ($1.second - ray.a).norm() })
        else { return false }
        let (volume, hit) = picked
        if assembly?.partSelection == true && volume.index != wipeTowerIndex {
            // Selection::Volume, locked: the volume itself is picked, and the
            // assembly view moves nothing a finger drags.
            onSelectVolume(volume.index, volume.paintedOn ?? volume.key)
            drag = nil
            return true
        }
        if (selectionMode || keyAdditive) && assembly == nil && volume.index != wipeTowerIndex {
            // GLCanvas3D::on_mouse() for a Ctrl click: another copy joins the
            // selection, and the finger moves the whole selection. A selected
            // copy leaves it once the finger lets go where it pressed, so a long
            // press still opens the selection's menu and a drag moves it.
            let target = objects.first { $0.index == volume.index } ?? volume
            let selected = selectedIndexes.contains(target.index)
            let others = selectedIndexes.filter { $0 != target.index }.compactMap { index in
                objects.first { $0.index == index }.map { (first: index, second: $0.world) }
            }
            // A plate that takes no change moves nothing: the copy leaves at once.
            if !selected || !editable { onToggleObject(target.index) }
            drag = editable ? ObjectDrag(target.index, target.world, hit, others: others, leaves: selected) : nil
            return true
        }
        if volume.modifier && assembly == nil && volume.index != wipeTowerIndex && selectedIndexes.count <= 1 {
            // Selection::add() of a modifier as the only selection: the modifier alone (Selection::Volume).
            onSelectVolume(volume.index, volume.key)
            drag = editable ? ObjectDrag(volume.index, volume.world, hit, volume.key) : nil
            return true
        }
        let volumeKey = volumeMode()
        if let volumeKey, volume.index == selectedIndex && volume.key == volumeKey {
            // Selection::add() of the selected volume keeps the selection, and the
            // finger drags the volume alone.
            drag = editable ? ObjectDrag(volume.index, volume.world, hit, volume.key) : nil
            return true
        }
        // A part of an object is picked with the object it belongs to, as the
        // desktop canvas moves the instance, not the volume (Selection::add()
        // of a model part takes the instance mode, even of the copy whose
        // volume was selected).
        let target = objects.first { $0.index == volume.index } ?? volume
        if volumeKey == nil && selectedIndexes.count > 1 && selectedIndexes.contains(target.index) {
            let others = selectedIndexes.filter { $0 != target.index }.compactMap { index in
                objects.first { $0.index == index }.map { (first: index, second: $0.world) }
            }
            drag = editable ? ObjectDrag(target.index, target.world, hit, held: true, others: others) : nil
            return true
        }
        if volumeKey != nil && target.index == selectedIndex { onSelectObject(target.index) } else { select(target.index) }
        drag = editable ? ObjectDrag(target.index, target.world, hit) : nil
        return true
    }

    /// GLCanvas3D::on_mouse() while dragging a selected object: the object
    /// follows the finger in the horizontal plane through the touched point, or
    /// in the plane of the screen when the camera looks along the plate.
    func moveTo(_ x: Float, _ y: Float) {
        if let held = textureAdjustDrag {
            // on_mouse_adjust_texture()'s Dragging: the offset from the planar delta since the press.
            guard let view = textureAdjust else { return }
            if held.pinched { return }
            guard let planar = camera.mouseRay(Double(x), Double(y)).flatMap({ TextureAdjustGizmo.planarAt(view, $0) }) else { return }
            let (offsetU, offsetV) = TextureAdjustGizmo.offsetFor(view, held, planar)
            held.moved = true
            held.touch.offsetU = offsetU
            held.touch.offsetV = offsetV
            onTextureAdjust(held.touch)
            return
        }
        if brimRay != nil {
            if let ray = camera.mouseRay(Double(x), Double(y)) {
                brimRay = ray
                onBrimEars(.explore(BrimEarsTouch.Explore(origin: ray.a.toVector(), direction: (ray.b - ray.a).toVector())))
            }
            return
        }
        if let held = drag as? BrimEarDrag {
            // on_dragging(): the ear follows the point of the copy under the finger.
            if let ray = camera.mouseRay(Double(x), Double(y)) {
                held.moved = true
                onBrimEars(.drag(BrimEarsTouch.Drag(index: held.ear, origin: ray.a.toVector(), direction: (ray.b - ray.a).toVector())))
            }
            return
        }
        if measureRay != nil {
            if let ray = camera.mouseRay(Double(x), Double(y)) {
                measureRay = ray
                onMeasure(measureTouch(ray, select: false))
            }
            return
        }
        if paintingStroke {
            // The brush follows the finger, as the desktop gizmo paints while
            // the left button is held; "Vertical" keeps the finger's x where
            // the stroke started (_mouse_position.x() = m_last_mouse_click.x()),
            // "Horizontal" its y. The cursor stays at the finger.
            let column = verticalOnly ? strokeX : x
            let row = horizontalOnly ? strokeY : y
            if paintCursor != nil { showPaintCursor(x, y, camera.mouseRay(Double(x), Double(y)).flatMap(paintedHit)) }
            guard let rays = strokeRays(column, row) else { return }
            lastStrokeX = column
            lastStrokeY = row
            onPaint(rays, false)
            return
        }
        guard let drag else { return }
        if let drag = drag as? TextDrag {
            dragText(drag, x, y)
            return
        }
        if let drag = drag as? TextRotateDrag {
            turnText(drag, x, y)
            return
        }
        if let drag = drag as? CutDrag {
            if let ray = camera.mouseRay(Double(x), Double(y)) { dragCut(drag, ray) }
            return
        }
        if let drag = drag as? CutLineDrag {
            // process_cut_line() while the finger moves: the line follows it.
            guard let ray = camera.mouseRay(Double(x), Double(y)) else { return }
            drag.direction = ray.unitVector()
            drag.end = ray.a + drag.direction
            drag.moved = true
            invalidate()
            return
        }
        if let drag = drag as? CutConnectorDrag {
            // dragging_connector(): the connector follows the finger over the section.
            guard let point = camera.mouseRay(Double(x), Double(y)).flatMap(cutPlaneHit) else { return }
            if !insideSection(point) { return }
            drag.moved = true
            drag.position = point
            onCutConnector(.move(CutConnectorEvent.Move(index: drag.connector, position: Vector3(x: point.x, y: point.y, z: point.z), finished: false)))
            return
        }
        guard let target = targetOf(drag) else { return }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return }
        if let drag = drag as? RotateGrabberDrag {
            // GLGizmoRotate3D::on_mouse(): the object turns about the sphere's centre by the ring's angle.
            drag.angle = RotateGizmo(drag.center, drag.sphereRadius, pixel: pixel()).dragAngle(drag.axis, ray)
            drag.moved = true
            // GLGizmoRotate::get_tooltip(): the ring's angle in degrees (Math.toDegrees()).
            showGizmoHint(x, y, "\(axisNames[drag.axis]): \(hintNumber(drag.angle * (180.0 / Double.pi), 2))")
            replaceObject(target.withWorld(RotateGizmo.rotated(drag.startWorld, axis: drag.axis, angle: drag.angle, pivot: drag.center)), alone: drag.key != nil)
            // Selection::rotate() in world coordinates: the group turns about its sphere's centre.
            for (index, start) in drag.group {
                if let copy = objects.first(where: { $0.index == index }) {
                    replaceObject(copy.withWorld(RotateGizmo.rotated(start, axis: drag.axis, angle: drag.angle, pivot: drag.center)))
                }
            }
            return
        }
        if let drag = drag as? ScaleGrabberDrag {
            // GLGizmoScale3D::do_scale_along_axis() and do_scale_uniform().
            let up = drag.volume?.frame.transformVector(Vec3.unitZ) ?? Vec3.unitZ
            let ratio = ScaleGizmo.ratio(drag.id, drag.start, drag.bottomCenter, ray, up)
            if ratio <= 0.0 || !ratio.isFinite { return }
            let scale = switch drag.id {
            case 0, 1: Vec3(x: ratio, y: 1.0, z: 1.0)
            case 2, 3: Vec3(x: 1.0, y: ratio, z: 1.0)
            case 4, 5: Vec3(x: 1.0, y: 1.0, z: ratio)
            default: Vec3(x: ratio, y: ratio, z: ratio)
            }
            drag.moved = true
            drag.scale = scale
            let world = drag.volume.map { volume in
                Affine3().translated(volume.origin) * volume.linear * Affine3.assemble(Vec3.zero, Vec3.zero, scale) * volume.linear.inverse() *
                    Affine3().translated(-volume.origin) * drag.startWorld
            } ?? ScaleGizmo.scaled(drag.startWorld, scale, drag.center)
            replaceObject(target.withWorld(world), alone: drag.key != nil)
            // Selection::scale_and_translate() of a group: every copy about the box's centre.
            for (index, start) in drag.group {
                if let copy = objects.first(where: { $0.index == index }) { replaceObject(copy.withWorld(ScaleGizmo.scaled(start, scale, drag.center))) }
            }
            showGizmoHint(x, y, scaleHint(drag, world))
            return
        }
        let offset: Vec3
        switch drag {
        case is RotateGrabberDrag, is ScaleGrabberDrag, is BrimEarDrag:
            return
        case let drag as ObjectDrag:
            // GLCanvas3D::on_mouse(): the assembly view moves nothing a finger drags.
            if assembly != nil { return }
            guard let moved = objectOffset(drag, ray) else { return }
            offset = moved
        case let drag as MoveGrabberDrag:
            // GLGizmoMove3D::on_dragging(): the displacement along the grabber's
            // axis, the world's or the copy's (Selection::translate() in instance coordinates).
            let displacement = MoveGizmo.projection(drag.startGrabber, drag.startCenter, ray)
            if !displacement.isFinite { return }
            offset = (drag.startGrabber - drag.startCenter).normalized() * displacement
        default:
            // Kotlin's when knows the other drags returned above.
            return
        }
        drag.moved = true
        replaceObject(target.withWorld(drag.startWorld.withTranslation(drag.startWorld.translation() + offset)), alone: drag.key != nil)
        // Selection::translate(): the other copies of the selection go the same way.
        for (index, start) in drag.together() {
            if let copy = objects.first(where: { $0.index == index }) { replaceObject(copy.withWorld(start.withTranslation(start.translation() + offset))) }
        }
        // GLCanvas3D::on_mouse(): a finger dragging the selection over a plate printed by object
        // shows where the clearances go; a grabber's drag does not (m_gizmos.is_dragging()).
        if drag is ObjectDrag && sequentialPrint != nil {
            updateSequentialClearance()
            invalidate()
        }
        if let drag = drag as? MoveGrabberDrag {
            // GLGizmoMove3D::get_tooltip(): the centre of the box of a single full instance, else the displacement.
            let value = if drag.key == nil && drag.group.isEmpty && drag.index != wipeTowerIndex {
                objects.filter { $0.index == drag.index && !$0.overlay }.map(\.bounds).reduceOrNull { $0.merge($1) }?.center().component(drag.axis) ?? 0.0
            } else {
                offset.dot((drag.startGrabber - drag.startCenter).normalized())
            }
            showGizmoHint(x, y, "\(axisNames[drag.axis]): \(hintNumber(value, 2))")
        }
    }

    /// The gizmo's value while its grabber is dragged, over the finger at ([x], [y]).
    private func showGizmoHint(_ x: Float, _ y: Float, _ text: String) {
        gizmoHint.update { $0 = GizmoHint(text: text, position: CGPoint(x: CGFloat(x), y: CGFloat(y))) }
    }

    /// GLGizmoScale3D::get_tooltip(): the scaling factor of a single full
    /// instance, or of a single volume, in percent (100 for anything else),
    /// along the dragged grabber's axis, or along all three for a corner; the
    /// object stands at [world].
    private func scaleHint(_ drag: ScaleGrabberDrag, _ world: Affine3) -> String {
        let factor: Vector3 = if !drag.group.isEmpty {
            Vector3(x: 1.0, y: 1.0, z: 1.0)
        } else if drag.key == nil {
            Transform3(columns: world.elements()).scalingFactor()
        } else {
            volumeScale.map { frame in
                // ModelVolume's own transformation: the change in the world, brought into the copy.
                let instance = Affine3(frame.instance.columns)
                let volume = Affine3(frame.volume.columns)
                return Transform3(columns: (instance.inverse() * world * drag.startWorld.inverse() * instance * volume).elements()).scalingFactor()
            } ?? Vector3(x: 1.0, y: 1.0, z: 1.0)
        }
        let percent = Vec3(x: factor.x * 100.0, y: factor.y * 100.0, z: factor.z * 100.0)
        switch drag.id {
        case 0, 1, 2, 3, 4, 5:
            return "\(axisNames[drag.id / 2]): \(hintNumber(percent.component(drag.id / 2), 4))%"
        default:
            return (0..<3).map { axis in "\(axisNames[axis]): \(hintNumber(percent.component(axis), 2))%" }.joined(separator: "\n")
        }
    }

    // Kotlin's Vec3.component() of the controller: the file's extension of Vec3, below the class.

    /// GLGizmoBase::format(): "%.*f".
    private func hintNumber(_ value: Double, _ decimals: Int) -> String { formatFixed(value, decimals) }

    private func objectOffset(_ drag: ObjectDrag, _ ray: Line3) -> Vec3? {
        let start = drag.startPosition
        let direction = ray.b - ray.a
        let position: Vec3
        if abs(camera.dirForward().z) < Self.epsilon {
            // Side view: the point of the ray closest to the start, projected on the camera's axes.
            let intersection = ray.a + direction * ((start - ray.a).dot(direction) / direction.dot(direction))
            let offset = intersection - start
            let right = camera.dirRight()
            let up = camera.dirUp()
            position = start + right * offset.dot(right) + up * offset.dot(up)
        } else {
            position = ray.intersectPlane(start.z)
        }
        // Above the horizon the ray meets the plane behind the eye; the object stays where it was.
        if !position.isFinite() || (position - ray.a).dot(direction) < 0.0 { return nil }
        return position - start
    }

    /// GLCanvas3D::do_move() when the finger lifts: an object above the plate
    /// drops onto it unless its auto drop is off, one sunk into the plate stays,
    /// and the placement goes to the app. A press that never moved changes nothing.
    ///
    /// The finger let go, or [cancelled] as another finger came.
    func endMove(cancelled: Bool = false) {
        gizmoHint.update { $0 = nil }
        // do_move(): reset_sequential_print_clearance(); the plate's validation shows it again.
        liveClearance = nil
        if let ray = brimRay {
            brimRay = nil
            onBrimEars(cancelled ? .leave : .place(BrimEarsTouch.Place(origin: ray.a.toVector(), direction: (ray.b - ray.a).toVector())))
            return
        }
        if let held = drag as? BrimEarDrag {
            // on_stop_dragging(), or a tap on the ear, which selects it alone (on_start_dragging()).
            drag = nil
            if held.moved {
                onBrimEars(.dropped(BrimEarsTouch.Dropped(index: held.ear)))
            } else if !cancelled {
                onBrimEars(.select(BrimEarsTouch.Select(index: held.ear)))
            }
            invalidate()
            return
        }
        if let ray = measureRay {
            measureRay = nil
            onMeasure(cancelled ? .leave : measureTouch(ray, select: true))
            return
        }
        if let held = textureAdjustDrag {
            // LeftUp: the placement is kept, and the view rebuilt from it.
            textureAdjustDrag = nil
            if held.moved {
                var touch = held.touch
                touch.finished = true
                onTextureAdjust(touch)
            }
            invalidate()
            return
        }
        if paintingStroke {
            paintingStroke = false
            clearPaintCursor()
            invalidate()
            onPaintEnd()
            return
        }
        guard let drag else { return }
        self.drag = nil
        if let drag = drag as? ObjectDrag, drag.leaves && !drag.moved {
            onToggleObject(drag.index)
            return
        }
        if let drag = drag as? ObjectDrag, drag.held && !drag.moved {
            // Let go without the menu, the copy is a click on it: it is selected alone (Selection::add()).
            selectedIndex = drag.index
            invalidate()
            onSelectObject(drag.index)
            return
        }
        if let drag = drag as? TextDrag {
            // write transformation from UI into model
            if let volume = drag.volume { onTextDragged(volume) }
            return
        }
        if let drag = drag as? TextRotateDrag {
            // on_stop_dragging(): the rotation is applied, and the grabber stands up again.
            if drag.moved { onTextTurned(drag.angle - 0.5 * Double.pi) }
            invalidate()
            return
        }
        if let drag = drag as? CutConnectorDrag {
            if drag.moved, let position = drag.position {
                onCutConnector(.move(CutConnectorEvent.Move(index: drag.connector, position: Vector3(x: position.x, y: position.y, z: position.z), finished: true)))
            } else {
                onCutConnector(.select(CutConnectorEvent.Select(index: drag.connector, toggle: false)))
            }
            invalidate()
            return
        }
        if let drag = drag as? CutLineDrag {
            // process_cut_line() for the left button let go: the plane is laid across the line.
            onCutLine(
                .drawn(
                    CutLineEvent.Drawn(
                        start: Vector3(x: drag.begin.x, y: drag.begin.y, z: drag.begin.z),
                        end: Vector3(x: drag.end.x, y: drag.end.y, z: drag.end.z),
                        direction: Vector3(x: drag.direction.x, y: drag.direction.y, z: drag.direction.z)
                    )
                )
            )
            invalidate()
            return
        }
        if let drag = drag as? CutDrag {
            // on_stop_dragging(): the plane is where the drag left it; a click on
            // the plane outside the section turns it over (on_mouse()).
            if drag.moved {
                onCutPlane(drag.plane, true)
            } else if drag.grabber == .plane && !insideSection(drag.startPoint) {
                onFlipCutPlane()
            }
            invalidate()
            return
        }
        if !drag.moved {
            if !(drag is ObjectDrag) { invalidate() }
            return
        }
        guard let target = targetOf(drag) else { return }
        if target.index == wipeTowerIndex {
            // apply_wipe_tower(): the tower keeps to the plate, so only its
            // corner on the current plate is written back.
            let corner = target.world.translation() - plates.currentOrigin
            onMoveWipeTower(corner.x, corner.y)
            return
        }
        if drag.key != nil {
            // GLCanvas3D::do_move() of a volume: the app places it and drops the
            // copies; the volume stands where it was left until then.
            volumeLeft = true
            let manipulation: VolumeManipulation = switch drag {
            case is RotateGrabberDrag: .rotate
            case is ScaleGrabberDrag: .scale
            default: .move
            }
            onPlaceVolume(target.index, Transform3(columns: (target.world * drag.startWorld.inverse()).elements()), manipulation)
            return
        }
        let manipulation: Manipulation = switch drag {
        case is RotateGrabberDrag: .rotate
        case is ScaleGrabberDrag: .scale
        default: .move
        }
        if let view = assembly {
            // do_move() and do_rotate() of the assembly view: the copy's assemble
            // transformation, the explosion's offsets turned with it and taken off,
            // with nothing dropped on the plate.
            let spread = (target.world * drag.startWorld.inverse()).transformVector(target.explosion) * (view.explosionRatio - 1.0)
            let assemble = target.world.withTranslation(target.world.translation() - spread)
            onPlaceInAssembly(target.index, Transform3(columns: assemble.elements()), manipulation)
            return
        }
        let together = drag.together()
        if !together.isEmpty {
            // do_move(), do_rotate() and do_scale() of the selection: each copy rests on
            // the plate as its manipulation lets it, and the app places them all as one step.
            let starts = LinkedHashMap(together.map { ($0.first, $0.second) } + [(target.index, drag.startWorld)])
            let placed = ([target] + together.compactMap { other in objects.first { $0.index == other.first } }).map { copy in
                dropped(copy, starts[copy.index] ?? copy.world, manipulation)
            }
            placed.forEach { replaceObject($0) }
            onPlaceObjects(placed.map { (first: $0.index, second: Transform3(columns: $0.world.elements())) }, manipulation)
            return
        }
        let placed = dropped(target, drag.startWorld, manipulation)
        replaceObject(placed)
        onPlaceObject(placed.index, Transform3(columns: placed.world.elements()), manipulation)
    }

    /// do_move(), do_rotate() and do_scale(): the copy [copy], which stood at
    /// [start], rests on the plate unless its auto drop is off — moved, when it
    /// floats; turned or scaled, unless it was sunk before.
    private func dropped(_ copy: SceneObject, _ start: Affine3, _ manipulation: Manipulation) -> SceneObject {
        let shiftZ = copy.minZ()
        let drops: Bool
        switch manipulation {
        case .move:
            drops = copy.autoDrop && shiftZ > Self.sinkingZThreshold
        default:
            // do_rotate(): an object that was not sunk before rests on the plate.
            drops = copy.autoDrop && (copy.withWorld(start).minZ() >= Self.sinkingZThreshold || shiftZ > Self.sinkingZThreshold) && shiftZ != 0.0
        }
        return drops ? copy.withWorld(copy.world.withTranslation(copy.world.translation() - Vec3(x: 0.0, y: 0.0, z: shiftZ))) : copy
    }

    /// Selection::is_multiple_full_instance() or is_multiple_full_object() in the
    /// 3D view ("Group Operations"): the copies the gizmos work on together;
    /// null for one copy, a volume or the assembly view.
    private func groupIndexes() -> [Int]? {
        let indexes = selectedIndexes.filter { $0 != wipeTowerIndex }.sorted()
        return indexes.count > 1 && volumeMode() == nil && assembly == nil ? indexes : nil
    }

    /// The other copies of the group but the copy [index], where they stand now.
    private func groupStarts(_ index: Int) -> [(first: Int, second: Affine3)] {
        (groupIndexes() ?? []).filter { $0 != index }.compactMap { other in
            objects.first { $0.index == other }.map { (first: other, second: $0.world) }
        }
    }

    /// Selection::get_bounding_box() of the group: every volume of its copies.
    private func groupBox(_ indexes: [Int]) -> Box3? {
        objects.filter { indexes.contains($0.index) && !$0.overlay }.map(\.bounds).reduceOrNull { $0.merge($1) }
    }

    /// The group's sphere as the volumes stood when it was found: their keys and places.
    private var groupSphereCache: (first: [(first: String, second: [Double])], second: (first: Vec3, second: Double)?)?

    /// Selection::get_bounding_sphere() of the group: the smallest sphere around
    /// the points of its volumes in the world (Min_sphere_of_spheres_d).
    private func groupSphere(_ indexes: [Int]) -> (first: Vec3, second: Double)? {
        let volumes = objects.filter { indexes.contains($0.index) && !$0.overlay }
        let key = volumes.map { (first: $0.key, second: $0.world.elements()) }
        if let cache = groupSphereCache, cache.first.elementsEqual(key, by: { $0.first == $1.first && $0.second == $1.second }) {
            return cache.second
        }
        var points: [Vec3] = []
        for volume in volumes {
            volume.mesh.forEachOuterPoint { x, y, z in points.append(volume.world.transformPoint(Vec3(x: Double(x), y: Double(y), z: Double(z)))) }
        }
        let sphere = MinimalSphere.of(points)
        groupSphereCache = (first: key, second: sphere)
        return sphere
    }

    /// start_dragging() of SurfaceDrag.cpp: a press on the text of the
    /// selected copy, the nearest of what the finger's ray meets, holds it;
    /// a text that is its object's only part moves with the object.
    private func pressText(_ text: TextDragView, _ x: Float, _ y: Float) -> TextDragStart? {
        if text.onlyPart || !editable { return nil }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return nil }
        guard let hovered = objects
            .compactMap({ sceneObject in sceneObject.raycast(ray).map { (first: sceneObject, second: $0) } })
            .min(by: { ($0.second - ray.a).norm() < ($1.second - ray.a).norm() })?.first
        else { return nil }
        if !text.keys.contains(hovered.key) || hovered.index != selectedIndex { return nil }
        let placement = Affine3(text.placement.columns)
        let fix = text.fix.map { Affine3($0.columns) }
        // The copy, from the scene's transformation of the text's mesh.
        let instance = hovered.world * Affine3(text.sceneFrame.columns).inverse()
        // world_matrix_fixed() without sla shift
        let world = instance * (fix.map { placement * $0.inverse() } ?? placement)
        // screen coordinate of volume center
        guard let screen = camera.project(world.translation()) else { return nil }
        let (screenX, screenY) = screen
        let upLimit = text.keepUp ? RenderScene.upLimit : nil
        let startAngle = upLimit.flatMap { calcUp(world, $0) }.map { world.isLeftHanded ? -$0 : $0 }
        return TextDragStart(hovered.index, screenX - Double(x), screenY - Double(y), world, instance.inverse(), startAngle, fix, upLimit)
    }

    /// The rotation ring of the text or SVG tool (m_rotate_gizmo, the Z ring
    /// in the volume's own axes, set_force_local_coordinate()): about the
    /// selection's bounding sphere, in the axes of the text's transformation
    /// to the world (get_bounding_box_in_reference_system(Local)).
    private func textRing(_ text: TextDragView) -> RotateGizmo? {
        guard let target = selectedTarget() else { return nil }
        guard let sphere = rotationSphere(target) else { return nil }
        let (center, radius) = sphere
        guard let volume = objects.first(where: { $0.index == selectedIndex && text.keys.contains($0.key) }) else { return nil }
        let placement = Affine3(text.placement.columns)
        let sceneFrame = Affine3(text.sceneFrame.columns)
        let world = volume.world * sceneFrame.inverse() * placement
        let orientation = Affine3(Transform3(columns: world.elements()).rotationPart().columns)
        return RotateGizmo(center, radius, pixel: pixel(), orientation: orientation)
    }

    /// use_grabbers() of the ring: a press on its grabber, which stands up (set_angle(PI / 2)).
    private func pressTextRing(_ text: TextDragView, _ x: Float, _ y: Float, _ grabberRadius: Float) -> TextRotateDrag? {
        if !editable { return nil }
        guard let ring = textRing(text) else { return nil }
        guard let index = selectedIndex else { return nil }
        let (from, to) = ring.grabberEnds(RotateGizmo.z, 0.5 * Double.pi)
        guard let base = camera.project(from) else { return nil }
        guard let tip = camera.project(to) else { return nil }
        if Self.distanceToSegment(Double(x), Double(y), base, tip) > Double(grabberRadius) { return nil }
        guard let start = objects.first(where: { $0.index == index }) else { return nil }
        return TextRotateDrag(index, start.world, ring, plateObjects)
    }

    /// dragging_rotate_gizmo(): the ring's angle less the grabber's up turns
    /// the text about its own Z axis (Selection::rotate() in local
    /// coordinates), on every copy of the object.
    private func turnText(_ drag: TextRotateDrag, _ x: Float, _ y: Float) {
        guard let text = textDrag else { return }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return }
        drag.angle = drag.ring.dragAngle(RotateGizmo.z, ray)
        drag.moved = true
        let placement = Affine3(text.placement.columns)
        let sceneFrame = Affine3(text.sceneFrame.columns)
        let volume = placement * Affine3.assemble(Vec3.zero, Vec3(x: 0.0, y: 0.0, z: drag.angle - 0.5 * Double.pi), Vec3(x: 1.0, y: 1.0, z: 1.0))
        let toScene = volume * placement.inverse() * sceneFrame
        plateObjects = drag.startScene.map { sceneObject in
            text.keys.contains(sceneObject.key) ? sceneObject.withWorld(sceneObject.world * sceneFrame.inverse() * toScene) : sceneObject
        }
        showObjects(plateObjects + wipeTower)
    }

    /// dragging() of SurfaceDrag.cpp: the text stands where the finger's ray,
    /// moved by the offset it was held at, meets the copy's other model parts,
    /// facing out of them with its up kept, on every copy of the object.
    private func dragText(_ drag: TextDrag, _ x: Float, _ y: Float) {
        guard let text = textDrag else { return }
        let start = drag.start
        guard let ray = camera.mouseRay(Double(x) + start.offsetX, Double(y) + start.offsetY) else { return }
        guard let hit = objects
            .filter({ $0.index == start.index && !$0.overlay && !$0.modifier && !text.keys.contains($0.key) })
            .compactMap({ $0.raycastHit(ray) })
            .min(by: { ($0.first - ray.a).norm() < ($1.first - ray.a).norm() })
        else { return }
        let (position, normal) = hit
        let volume = volumeTransformation(start.world, normal, position, start.fix, start.instanceInv, start.startAngle, start.upLimit)
        drag.volume = volume
        drag.moved = true
        // Update transformation for all instances: the scene's mesh of the text after the copy's.
        let placement = Affine3(text.placement.columns)
        let sceneFrame = Affine3(text.sceneFrame.columns)
        let toScene = volume * placement.inverse() * sceneFrame
        plateObjects = drag.startScene.map { sceneObject in
            text.keys.contains(sceneObject.key) ? sceneObject.withWorld(sceneObject.world * sceneFrame.inverse() * toScene) : sceneObject
        }
        showObjects(plateObjects + wipeTower)
    }

    /// GLCanvas3D::deselect_all() after a click on empty space.
    func clearSelection() { select(nil) }

    /// camera_orbit_mult of the Preferences.
    var orbitSpeed = 1.0

    /// GLCanvas3D::m_render_stats: the frames per second, -1 before the first measure.
    let fps = StateFlow<Int>(-1)

    // Kotlin's primary constructor, with the surface and the renderer, and its init block.
    init(_ surface: OrcaGLView, _ renderer: PlateRenderer) {
        self.surface = surface
        self.renderer = renderer
        navigatorView = StateFlow(ViewNavigator.viewOf(camera.viewRotationRows()))
        // The renderer tells them from the GL thread.
        renderer.onFps = { [fps] value in fps.update { $0 = value } }
    }

    /// opengl_fxaa_enabled, which takes effect at once.
    func setFxaa(_ enabled: Bool) {
        if renderer.fxaa == enabled { return }
        renderer.fxaa = enabled
        invalidate()
    }

    /// use_free_camera and zoom_to_mouse of the Preferences.
    var freeCamera = false
    var zoomToFingers = false

    /// GLCanvas3D::on_mouse() rotation: desktop pixels map to device-independent
    /// pixels. Every turn ends with Camera::auto_type(Perspective).
    func rotate(_ dx: Float, _ dy: Float) {
        let factor = Double.pi * Self.trackballSize / 180.0 / Double(density) * orbitSpeed
        let rotX = Double(dx) * factor
        let rotY = Double(dy) * factor
        if assembly != nil || painting {
            // The assembly view and the painting gizmos turn about the selection, or every volume, past the limits, whatever the camera.
            camera.rotateOnSphereWithTarget(rotX, rotY, false, (selectedVolumesBox() ?? objectsBox())?.center() ?? Vec3.zero)
        } else if freeCamera {
            // Virtual track ball (similar to the 3DConnexion mouse).
            camera.rotateLocalAroundTarget(Vec3(x: rotY, y: rotX, z: 0.0))
        } else {
            // The constrained camera keeps its right vector parallel to the plate.
            camera.recoverFromFreeCamera()
            // The preview, which shows no objects, turns about the current plate; the 3D view about the selection,
            // else the volumes over the current plate, else that plate when it is empty.
            let rotationTarget = (selectedVolumesBox() ?? currentPlateVolumesBox() ?? currentPlateBox())?.center() ?? Vec3.zero
            if !rotationTarget.isZero() {
                camera.rotateOnSphereWithTarget(rotX, rotY, true, rotationTarget)
            } else {
                camera.rotateOnSphere(rotX, rotY, true)
            }
        }
        autoType(true)
        invalidate()
    }

    /// GLCanvas3D::on_gesture() for wxEVT_GESTURE_ROTATE: two fingers twisting by
    /// [radians], clockwise on the screen, turn the view as far about the
    /// vertical through the current plate's centre, and Auto Perspective turns
    /// it back to perspective.
    func twist(_ radians: Double) {
        let plate = currentPlateBox()
        if let plate {
            camera.rotateOnSphereWithTarget(-radians, 0.0, true, plate.center())
        } else {
            camera.rotateOnSphere(-radians, 0.0, true)
        }
        autoType(true)
        invalidate()
    }

    /// Moves the scene with the fingers. OrcaSlicer pans by the pointer's motion
    /// on the near plane; on a touch screen the plate should stay under the
    /// fingers, so the motion is taken on the plane through the target, where
    /// one pixel spans 1 / zoom millimetres.
    func pan(_ dx: Float, _ dy: Float) {
        // A constrained camera is levelled before it pans; the assembly view's is not.
        if !freeCamera && assembly == nil { camera.recoverFromFreeCamera() }
        let scale = 1.0 / camera.zoom
        camera.setTarget(camera.target - camera.dirRight() * (Double(dx) * scale) + camera.dirUp() * (Double(dy) * scale))
        invalidate()
    }

    /// Over the measured volumes, or within [radius] millimetres of a selection's sphere.
    private func onMeasured(_ open: MeasureView, _ ray: Line3, _ radius: Double) -> Bool {
        let direction = ray.unitVector()
        let onSphere = measureSpheres(open.measurement).contains { center in
            let along = (center - ray.a).dot(direction)
            return along >= 0.0 && (center - ray.a - direction * along).norm() <= radius
        }
        return onSphere || objects.contains { $0.index != wipeTowerIndex && $0.raycast(ray) != nil }
    }

    /// GLCanvas3D::on_mouse_wheel(): the wheel's [rotation] in notches,
    /// Camera::update_zoom() of it, about the view's centre or, with "Zoom to
    /// mouse position", about the pointer at ([x], [y]).
    func wheelZoom(_ rotation: Float, _ x: Float, _ y: Float) {
        zoom(Float(updatedZoom(Double(rotation))), x, y)
    }

    /// GLCanvas3D::_update_camera_zoom() of 'I' (1) and 'O' (-1), about the view's centre.
    func zoomStep(_ delta: Double) {
        camera.setZoom(camera.zoom * updatedZoom(delta))
        invalidate()
    }

    /// Camera::update_zoom(): how much [delta] notches multiply the zoom, four at most (ZoomUnit).
    private func updatedZoom(_ delta: Double) -> Double {
        // coerceIn(-MAX_ZOOM_NOTCHES, MAX_ZOOM_NOTCHES)
        1.0 / (1.0 - min(max(delta, -Self.maxZoomNotches), Self.maxZoomNotches) * Self.zoomUnit)
    }

    /// Where the mouse rests over the view with no button down; null off it.
    private var hoverPosition: CGPoint?

    /// GLGizmoBase::m_hover_id of the move, rotate or scale gizmo's grabber, and of the flatten gizmo's plane.
    private var hoveredGrabber: Int?
    private var hoveredFace: Int?

    /// The measuring and brim ears tools show what the mouse is over.
    private var hoveringTool = false

    /// GLCanvas3D::_picking_pass() and the gizmos' Moving events as the mouse
    /// moves at [at] with no button down, [radius] pixels about it picking a
    /// grabber: the grabber or the plane under it in its hover colour, the
    /// brush of a painting tool where it would paint, and the feature or the ear
    /// the measuring and brim ears tools would take; null as it leaves the view.
    func hover(_ at: CGPoint?, _ radius: Float) {
        hoverPosition = at
        if drag != nil || paintingStroke || measureRay != nil || brimRay != nil { return }
        let ray = at.flatMap { camera.mouseRay(Double($0.x), Double($0.y)) }
        let open = measure
        let ears = brimEars
        if let open {
            measureRadius = max(Self.measureSphereRadius * pixel(), Double(radius) / camera.zoom)
            if let ray, onMeasured(open, ray, measureRadius) {
                hoveringTool = true
                onMeasure(measureTouch(ray, select: false))
            } else if hoveringTool {
                hoveringTool = false
                onMeasure(.leave)
            }
        } else if ears != nil {
            // gizmo_event(Moving): the ear where the mouse is over the copy's model parts.
            let plane = (paintSection?.position ?? 0.0) > 0.0 ? paintSectionPlane : nil
            let clipped = { (point: Vec3) -> Bool in
                guard let plane else { return false }
                return plane.first.dot(point) > plane.second
            }
            if let ray, objects.contains(where: { $0.index == brimEarsIndex && !$0.modifier && $0.unproject(ray, sinkingLimit: true, clipped: clipped) != nil }) {
                hoveringTool = true
                onBrimEars(.explore(BrimEarsTouch.Explore(origin: ray.a.toVector(), direction: (ray.b - ray.a).toVector())))
            } else if hoveringTool {
                hoveringTool = false
                onBrimEars(.leave)
            }
        } else if painting {
            if let at {
                showPaintCursor(Float(at.x), Float(at.y), ray.flatMap(paintedHit))
            } else {
                clearPaintCursor()
            }
            invalidate()
        } else {
            let grabber: Int? = if let at, gizmo == .move || gizmo == .rotate || gizmo == .scale {
                grabberAt(Double(at.x), Double(at.y), Double(radius))?.second
            } else {
                nil
            }
            let face: Int? = if let ray, gizmo == .layOnFace { selectedTarget().flatMap { layOnFace.faceAt($0.world, ray)?.first } } else { nil }
            if grabber != hoveredGrabber || face != hoveredFace {
                hoveredGrabber = grabber
                hoveredFace = face
                invalidate()
            }
        }
    }

    /// GLCanvas3D::on_mouse() for a right click that panned nothing: the menu
    /// a finger held at ([x], [y]) asks for, or what the open tool does with a
    /// right click there (an ear goes, a piece of the cut turns over). The
    /// painting, measuring and mesh boolean tools and the variable layer height
    /// take no right click here, nor the cut while its line is drawn.
    func contextClick(_ x: Float, _ y: Float, _ grabberRadius: Float) {
        if painting || measure != nil || meshBoolean != nil || isEditingLayers || cut?.drawingLine == true { return }
        let pressed = press(x, y, grabberRadius)
        if pressed { _ = openObjectMenu(x, y) } else { _ = openPlateMenu(x, y) }
        // What the press held is let go, as a finger held still lets it go.
        endMove(cancelled: true)
    }

    /// The arrow or page keys move or turn the selection until they are let go ([endKeyManipulation]).
    private var keyDrag = false

    /// GLCanvas3D::on_key()'s TranslationProcessor: the selection moves by
    /// [x] and [y] steps of 10 mm, 1 mm when [fine], along X and Y or, with
    /// [cameraSpace], along the camera's right and up, which lose their height.
    /// False when nothing could move.
    func keyMove(_ x: Int, _ y: Int, _ fine: Bool, _ cameraSpace: Bool) -> Bool {
        let step = fine ? 1.0 : 10.0
        let direction = cameraSpace ? camera.dirRight() * Double(x) + camera.dirUp() * Double(y) : Vec3(x: Double(x), y: Double(y), z: 0.0)
        let displacement = Vec3(x: direction.x, y: direction.y, z: 0.0) * step
        let kept = keyDrag ? drag as? ObjectDrag : nil
        guard let held = kept ?? startKeyDrag({ target, key, others in
            ObjectDrag(target.index, target.world, Vec3.zero, key, others: others)
        }) else { return false }
        guard let target = targetOf(held) else { return false }
        held.moved = true
        let offset = target.world.translation() - held.startWorld.translation() + displacement
        replaceObject(target.withWorld(held.startWorld.withTranslation(held.startWorld.translation() + offset)), alone: held.key != nil)
        for (index, start) in held.together() {
            if let copy = objects.first(where: { $0.index == index }) { replaceObject(copy.withWorld(start.withTranslation(start.translation() + offset))) }
        }
        if sequentialPrint != nil {
            updateSequentialClearance()
            invalidate()
        }
        return true
    }

    /// Page Up and Page Down: the selection turns about Z through its box's centre by 45°, counterclockwise for Page Up.
    func keyRotate(_ counterclockwise: Bool) -> Bool {
        let kept = keyDrag ? drag as? RotateGrabberDrag : nil
        guard let held = kept ?? startKeyDrag({ target, key, others -> RotateGrabberDrag? in
            guard let box = ([target] + others.compactMap { other in objects.first { $0.index == other.first } })
                .map(\.bounds).reduceOrNull({ $0.merge($1) })
            else { return nil }
            let started = RotateGrabberDrag(target.index, target.world, Self.zAxis, box.center(), 0.0, key)
            started.group = others
            return started
        }) else { return false }
        guard let target = targetOf(held) else { return false }
        held.moved = true
        held.angle += counterclockwise ? Self.keyRotation : -Self.keyRotation
        replaceObject(target.withWorld(RotateGizmo.rotated(held.startWorld, axis: held.axis, angle: held.angle, pivot: held.center)), alone: held.key != nil)
        for (index, start) in held.group {
            if let copy = objects.first(where: { $0.index == index }) {
                replaceObject(copy.withWorld(RotateGizmo.rotated(start, axis: held.axis, angle: held.angle, pivot: held.center)))
            }
        }
        return true
    }

    /// The drag the keys hold of the selection, as [make] makes it of the target, its volume key and the other copies.
    private func startKeyDrag<T: Drag>(_ make: (SceneObject, String?, [(first: Int, second: Affine3)]) -> T?) -> T? {
        if !editable || assembly != nil || drag != nil { return nil }
        guard let target = selectedTarget() else { return nil }
        let key = volumeMode()
        let others: [(first: Int, second: Affine3)] = if key != nil {
            []
        } else {
            selectedIndexes.filter { $0 != target.index }.compactMap { index in objects.first { $0.index == index }.map { (first: index, second: $0.world) } }
        }
        guard let started = make(target, key, others) else { return nil }
        drag = started
        keyDrag = true
        return started
    }

    /// The key let go: do_move("Tool Move") or do_rotate("Tool Rotate") of what the keys did.
    func endKeyManipulation() {
        if !keyDrag { return }
        keyDrag = false
        endMove()
    }

    /// GLCanvas3D::on_mouse_wheel(): zooms around the view's centre, or with
    /// "Zoom to mouse position" around the point between the fingers.
    func zoom(_ factor: Float, _ focusX: Float, _ focusY: Float) {
        if !zoomToFingers {
            camera.setZoom(camera.zoom * Double(factor))
            invalidate()
            return
        }
        let scale = 1.0 / camera.zoom
        let displacement = camera.dirRight() * ((Double(focusX) - Double(camera.viewportWidth) / 2.0) * scale) -
            camera.dirUp() * ((Double(focusY) - Double(camera.viewportHeight) / 2.0) * scale)
        camera.translate(displacement)
        let before = camera.zoom
        camera.setZoom(camera.zoom * Double(factor))
        camera.translate(-displacement / (camera.zoom / before))
        invalidate()
    }

    /// The canvas's "Overhangs" (GLCanvas3D::m_slope's global use), slope.normal_z; null while hidden.
    private var overhangNormalZ: Float?

    /// GLCanvas3D::m_sequential_print_clearance, visible while it is set.
    private var clearance: SceneClearance?

    /// print_sequence is ByObject: a gizmo's drag updates the clearance rather than showing the sinking contours.
    var printsByObject = false

    /// GLCanvas3D::m_sidebar_field of the move, rotate and scale windows; null while no field of theirs is edited.
    private var sidebarHint: SidebarHint?

    func setSidebarHint(_ value: SidebarHint?) {
        if sidebarHint == value { return }
        sidebarHint = value
        invalidate()
    }

    /// Selection::render_sidebar_hints(): about the centre of the selection's
    /// box, or outside world coordinates of a single copy or volume, turned to
    /// the reference system and about the centre of the box along its axes
    /// (get_bounding_box_in_current_reference_system()), which a volume's own
    /// system leaves at the world box's centre.
    private func sidebarHintFrame() -> [GizmoMesh] {
        guard let hint = sidebarHint else { return [] }
        let volumes = selectedVolumes()
        let selected = objects.filter { volume in
            (selectedIndexes.contains(volume.index) || volume.index == selectedIndex) && !volume.overlay &&
                (volumes == nil || volumes?.contains(volume.key) == true)
        }
        if selected.isEmpty { return [] }
        var center = selected.map(\.bounds).reduce { $0.merge($1) }.center()
        var orient = Affine3()
        let reference = hint.reference
        if let reference, groupIndexes() == nil {
            orient = Affine3(AssemblyTransforms.rotation(reference).columns)
            if !hint.local {
                let toReference = orient.inverse()
                center = orient.transformPoint(selected.map { $0.mesh.bounds.transformed(toReference * $0.world) }.reduce { $0.merge($1) }.center())
            }
        }
        // requires_uniform_scale(): but for a single copy or volume, as the gizmo's own "Uniform scale".
        return sidebarHintMeshes(hint, center, orient, hint.uniformScale || groupIndexes() != nil)
    }

    /// GLCanvas3D::m_sidebar_field of a height range.
    private var layerRangeHint: LayerRangeHint?

    /// GLCanvas3D::m_layers_editing while it is on.
    private var layerEditing: SceneLayerEditing?
    var isEditingLayers: Bool { layerEditing != nil }

    /// The point of the copy [copy] a ray through ([x], [y]) hits first, with
    /// the normal there; without a point, find_closest() of EmbossJob.cpp:
    /// the copy's model part whose outline on the screen (CameraUtils::create_hull2d())
    /// has its centroid nearest the view's centre, hit through that centroid.
    func surfaceHit(_ copy: Int, _ x: Float?, _ y: Float?) -> (first: Vec3, second: Vec3)? {
        let volumes = objects.filter { $0.index == copy && !$0.overlay }
        if let x, let y {
            guard let ray = camera.mouseRay(Double(x), Double(y)) else { return nil }
            return volumes.compactMap { $0.raycastHit(ray) }.min { ($0.first - ray.a).norm() < ($1.first - ray.a).norm() }
        }
        let centerX = Double(camera.viewportWidth) / 2.0
        let centerY = Double(camera.viewportHeight) / 2.0
        var centerSqDistance = Double.greatestFiniteMagnitude
        var closest: (first: SceneObject, second: (first: Double, second: Double))?
        for volume in volumes.filter({ !$0.modifier }) {
            let hull = convexHull(volume.worldPoints().compactMap(camera.project))
            guard let center = polygonCentroid(hull) else { continue }
            let dx = center.first - centerX
            let dy = center.second - centerY
            let biggerX = abs(dx) > abs(dy)
            if (biggerX && dx * dx > centerSqDistance) || (!biggerX && dy * dy > centerSqDistance) { continue }
            let distance = dx * dx + dy * dy
            if centerSqDistance < distance { continue }
            centerSqDistance = distance
            closest = (first: volume, second: center)
        }
        guard let closest else { return nil }
        let (volume, center) = closest
        guard let ray = camera.mouseRay(center.first, center.second) else { return nil }
        return volume.raycastHit(ray)
    }

    /// CameraUtils::get_z0_position() of ([x], [y]), or of the view's centre.
    func bedPoint(_ x: Float?, _ y: Float?) -> Point2? {
        let rayX = x.map { Double($0) } ?? (Double(camera.viewportWidth) / 2.0)
        let rayY = y.map { Double($0) } ?? (Double(camera.viewportHeight) / 2.0)
        guard let ray = camera.mouseRay(rayX, rayY) else { return nil }
        let direction = ray.b - ray.a
        if abs(direction.z) < Self.epsilon { return nil }
        let point = ray.intersectPlane(0.0)
        return Point2(x: point.x, y: point.y)
    }

    /// The variable layer height of [view] on the copies at [indexes], with its bar at [bar] in the view's pixels.
    func setLayerEditing(_ view: LayerEditingView?, _ indexes: Set<Int>, _ bar: CGRect?) {
        let editing = view.map { SceneLayerEditing(view: $0, indexes: indexes, bar: bar) }
        if editing == layerEditing { return }
        layerEditing = editing
        invalidate()
    }

    func setClearance(_ value: PlateClearance?) {
        clearance = value.map { SceneClearance($0) }
        invalidate()
    }

    /// The extruder's clearance heights of a plate printed by object, and the copies' outlines a drag shows.
    private var sequentialPrint: ExtruderClearance?
    private var copyClearances: [CopyClearance] = []

    /// GLCanvas3D::update_sequential_clearance()'s clearance while a finger drags copies; null otherwise.
    private var liveClearance: SceneClearance?

    func setSequentialPrint(_ clearance: ExtruderClearance?, _ copies: [CopyClearance]) {
        if sequentialPrint == clearance && copyClearances == copies { return }
        sequentialPrint = clearance
        copyClearances = copies
        invalidate()
    }

    /// GLCanvas3D::update_sequential_clearance() while a finger drags copies of
    /// a plate printed by object: the copies' outlines where they stand now.
    private func updateSequentialClearance() {
        guard let heights = sequentialPrint else { return }
        guard let bed else { return }
        guard let plate = currentPlateBox() else { return }
        // Outlines of copies the validation has not seen yet would stand on others.
        if copyClearances.isEmpty || copyClearances.count != copyOwners.count { return }
        liveClearance = SceneClearance(SequentialClearances.of(copyClearances, copyOffsets(), plate, heights, bed.buildVolume.max.z))
    }

    /// Where every copy stands now: where the engine placed it, moved as far as a drag moved its volumes.
    private func copyOffsets() -> LinkedHashMap<Int, Point2> {
        var offsets = LinkedHashMap<Int, Point2>()
        var index = 0
        for plateObject in source ?? [] {
            for instance in plateObject.instances {
                let copy = index
                index += 1
                guard let start = loaded.first(where: { $0.index == copy }) else { continue }
                guard let now = plateObjects.first(where: { $0.index == copy && $0.key == start.key }) else { continue }
                let shift = now.world.translation() - start.world.translation()
                let placement = instance.inspection.placement.columns
                offsets[copy] = Point2(x: placement[12] + shift.x, y: placement[13] + shift.y)
            }
        }
        return offsets
    }

    /// PartPlate::get_bed_type() of the current plate and _render_platelist()'s render_cali, for a Bambu Lab plate's pictures.
    private var bedType: String?
    private var calibrationLogo = false

    func setPlateLogo(_ type: String?, _ calibration: Bool) {
        if bedType == type && calibrationLogo == calibration { return }
        bedType = type
        calibrationLogo = calibration
        invalidate()
    }

    /// GizmoObjectManipulation::get_coordinates_type() and GLGizmosManager::is_running().
    private var selectionCoordinates = CoordinateSystem.world
    private var gizmoRunning = false
    private let meshExtents = MeshExtents()

    func setSelectionBox(_ coordinates: CoordinateSystem, _ running: Bool) {
        if selectionCoordinates == coordinates && gizmoRunning == running { return }
        selectionCoordinates = coordinates
        gizmoRunning = running
        invalidate()
    }

    /// Every copy by its index: its object's index on the plate, the key of
    /// the object's own mesh, which the scene draws in the object's coordinates,
    /// and that mesh's transformation in the object (its first ModelVolume's).
    private final class CopyOwner {
        let objectIndex: Int
        let ownKey: String
        let ownVolume: Affine3

        init(_ objectIndex: Int, _ ownKey: String, _ ownVolume: Affine3) {
            self.objectIndex = objectIndex
            self.ownKey = ownKey
            self.ownVolume = ownVolume
        }
    }

    private var copyOwners: [CopyOwner] = []

    /// ModelInstance's transformation of the copy at [index]: where its own mesh stands.
    private func instanceWorld(_ index: Int) -> Affine3? {
        copyOwners.getOrNull(index).flatMap { owner in objects.first { $0.index == index && $0.key == owner.ownKey }?.world }
    }

    /// GLVolume::world_matrix(): the object's own mesh goes by the object's own volume.
    private func volumeWorld(_ volume: SceneObject) -> Affine3 {
        guard let owner = copyOwners.getOrNull(volume.index), owner.ownKey == volume.key else { return volume.world }
        return volume.world * owner.ownVolume
    }

    /// Selection::render(): the box of each selected copy in the current
    /// reference system (Selection::get_bounding_box_in_current_reference_system()),
    /// which a whole copy takes in world or object coordinates. The desktop app
    /// draws one box around the whole selection; a plate of a phone holds few
    /// objects, so each selected one gets its brackets, around the copy and the
    /// parts that belong to it together, several copies in world coordinates.
    /// Then render_synchronized_volumes(): while volumes are selected alone,
    /// the same volumes of the object's other copies, in yellow. None while a
    /// tool runs (GLCanvas3D::_render_selection()).
    private func selectionBrackets() -> [SelectionBracket] {
        if gizmoRunning || measure != nil || brimEars != nil || cut != nil { return [] }
        let volumes = selectedVolumes()
        let copies = LinkedHashMap(
            grouping: objects.filter { selectedIndexes.contains($0.index) && volumes?.contains($0.key) != false && !$0.overlay },
            by: \.index
        )
        var brackets: [SelectionBracket] = []
        for (index, group) in copies {
            let first = group[0]
            let coordinates: CoordinateSystem = if copies.count > 1 {
                .world
            } else if volumes == nil && selectionCoordinates == .local {
                .world
            } else {
                selectionCoordinates
            }
            let reference: Affine3? = switch coordinates {
            case .world: nil
            case .instance: instanceWorld(index) ?? first.world
            case .local: volumeWorld(first)
            }
            // Fix for non centered volume: a volume alone in its own coordinates is boxed about its origin.
            let centre = coordinates == .local && group.count == 1 ? volumeWorld(first).translation() : nil
            let (box, transform) = SelectionBoxes.inReference(group, reference, meshExtents, centre: centre)
            // ColorRGB::YELLOW() in the assembly view, WHITE() in the 3D view.
            brackets.append(SelectionBracket(box: box, transform: transform, autoDrop: first.autoDrop, yellow: assembly != nil))
            if volumes == nil { continue }
            guard let owner = copyOwners.getOrNull(index) else { continue }
            for volume in group {
                // The same ModelVolume: a part by its mesh, the object's own mesh by each copy's.
                let own = volume.key == owner.ownKey
                for other in objects {
                    let otherOwner = copyOwners.getOrNull(other.index)
                    guard let otherOwner, other.index != index, !other.overlay, otherOwner.objectIndex == owner.objectIndex else { continue }
                    if own ? other.key != otherOwner.ownKey : other.key != volume.key { continue }
                    switch selectionCoordinates {
                    case .world:
                        brackets.append(SelectionBracket(box: meshExtents.of(other.mesh, other.world), transform: Affine3(), autoDrop: first.autoDrop, yellow: true))
                    case .local:
                        let world = volumeWorld(other)
                        brackets.append(
                            SelectionBracket(box: meshExtents.of(other.mesh, world.inverse() * other.world), transform: world, autoDrop: first.autoDrop, yellow: true)
                        )
                    case .instance:
                        let instance = instanceWorld(other.index) ?? other.world
                        brackets.append(
                            SelectionBracket(box: meshExtents.of(other.mesh, instance.inverse() * other.world), transform: instance, autoDrop: first.autoDrop, yellow: true)
                        )
                    }
                }
            }
        }
        return brackets
    }

    func setLayerRangeHint(_ value: LayerRangeHint?) {
        if layerRangeHint == value { return }
        layerRangeHint = value
        invalidate()
    }

    func setOverhangs(_ normalZ: Float?) {
        if overhangNormalZ == normalZ { return }
        overhangNormalZ = normalZ
        invalidate()
    }

    /// The copies whose labels the view shows (GLCanvas3D::Labels), and where they stand.
    private var labelled: Set<Int> = []
    let labelPlacements = StateFlow<[LabelPlacement]>([])

    func setLabelled(_ indexes: Set<Int>) {
        if labelled == indexes { return }
        labelled = indexes
        invalidate()
    }

    /// GLCanvas3D::Labels::render(): every labelled copy's box, merged from its
    /// volumes, labelled at its centre where that lies in the view; the
    /// selected ones last, the others from the farthest to the nearest. OrcaSlicer
    /// divides the perspective projection by 1000, the camera's usual distance,
    /// rather than by each point's own depth; the view projects the centre.
    private func placeLabels() {
        if labelled.isEmpty {
            if !labelPlacements.value.isEmpty { labelPlacements.update { $0 = [] } }
            return
        }
        let view = camera.viewMatrix
        // Kotlin's Triple.
        typealias Label = (index: Int, center: Vec3, eyeZ: Double)
        let labels: [Label] = LinkedHashMap(grouping: objects.filter { labelled.contains($0.index) }, by: \.index)
            .map { index, volumes in
                let center = volumes.map(\.bounds).reduce { $0.merge($1) }.center()
                return (index: index, center: center, eyeZ: view.transformPoint(center).z)
            }
        let placements = labels
            .stableSorted { (a: Label, b: Label) -> Bool in
                // compareBy(selected, eyeZ): false before true.
                let aSelected = selectedIndexes.contains(a.index) || a.index == selectedIndex
                let bSelected = selectedIndexes.contains(b.index) || b.index == selectedIndex
                return aSelected != bSelected ? !aSelected : a.eyeZ < b.eyeZ
            }
            .compactMap { (label: Label) -> LabelPlacement? in
                guard let projected = camera.project(label.center) else { return nil }
                let (x, y) = projected
                if x < 0.0 || Double(camera.viewportWidth) < x || y < 0.0 || Double(camera.viewportHeight) < y { return nil }
                return LabelPlacement(
                    index: label.index,
                    x: Float(x),
                    y: Float(y),
                    selected: selectedIndexes.contains(label.index) || label.index == selectedIndex
                )
            }
        labelPlacements.update { $0 = placements }
    }

    /// The View menu's projection, axes and grid, and Camera::m_prevent_auto_type.
    private var options = PlateViewOptions()
    private var preventAutoType = false
    var onPerspectiveChange: (Bool) -> Void = { _ in }

    func setOptions(_ value: PlateViewOptions) {
        options = value
        // Plater::priv::apply_free_camera_correction(): the type of OrcaSlicer.conf.
        setType(value.perspective, fromConfig: true)
        invalidate()
    }

    /// Camera::set_type(): a type of its own keeps Auto Perspective from switching to perspective.
    private func setType(_ perspective: Bool, fromConfig: Bool = false) {
        if camera.orthographic != perspective { return }
        camera.orthographic = !perspective
        preventAutoType = true
        // m_update_config_on_type_change_enabled: OrcaSlicer.conf follows every change.
        if !fromConfig { onPerspectiveChange(perspective) }
    }

    /// Camera::auto_type(), with Auto Perspective on.
    private func autoType(_ perspective: Bool) {
        if !options.autoPerspective { return }
        if perspective {
            if !preventAutoType {
                setType(true)
                preventAutoType = false
            }
        } else {
            setType(false)
            preventAutoType = false
        }
    }

    /// The camera's view rotation in the 3D navigator's space, as ImGuizmo::ViewManipulate() takes it.
    ///
    /// iOS: init sets it, as Swift's initial values cannot read the camera.
    let navigatorView: StateFlow<[Float]>

    /// GLCanvas3D::_render_3d_navigator() once the navigator changed the view:
    /// the camera turns to [view]; dragging the cube turns it to perspective,
    /// a click on the middle of a face ([clickedBox]) to orthographic and on
    /// another box back to perspective (Camera::auto_type()).
    func turnFromNavigator(_ view: [Float], dragging: Bool, clickedBox: Int) {
        camera.setRotation(ViewNavigator.rotationOf(view))
        if dragging {
            autoType(true)
        } else if clickedBox >= 0 {
            autoType(!ViewNavigator.faceBoxes.contains(clickedBox))
        }
        invalidate()
    }

    /// apply_free_camera_correction(): the camera type follows OrcaSlicer.conf (setOptions()); a free camera stands up.
    func applyFreeCameraCorrection() {
        if !freeCamera { return }
        camera.recoverFromFreeCamera()
        invalidate()
    }

    /// GLCanvas3D::select_view()
    func selectView(_ view: CameraView) {
        camera.selectView(view)
        autoType(view.prefersPerspective)
        invalidate()
    }

    /// "Default View": the plate view, framing the plate (zoom_to_bed()).
    func defaultView() {
        selectView(.plate)
        zoomToBed()
    }

    /// The canvas's zoom button: the plate view, framing the selection or, with
    /// none, the plate, or the assembly view's volumes (zoom_to_volumes()).
    func zoomToFit() {
        selectView(.plate)
        let selection = selectionBox()
        if let selection {
            // zoom_to_selection(): DefaultCameraZoomToBoxMarginFactor.
            camera.zoomToBox(selection, Self.zoomToBoxMarginFactor)
            invalidate()
        } else if assembly != nil {
            if let box = objectsBox() { camera.zoomToBox(box, Self.zoomToBoxMarginFactor) }
            invalidate()
        } else {
            zoomToBed()
        }
    }

    /// GLCanvas3D::zoom_to_selection(): DefaultCameraZoomToBoxMarginFactor about the selection, the view kept.
    func zoomToSelection() {
        guard let selection = selectionBox() else { return }
        camera.zoomToBox(selection, Self.zoomToBoxMarginFactor)
        invalidate()
    }

    /// PlateViewCamera.projectView(): the view frames the bed or every plate at its next frame.
    func requestProjectView(_ allPlates: Bool) {
        projectViewOfPlates = allPlates
        invalidate()
    }

    /// GLGizmosManager::get_assemble_view_clipping_plane(): the section's plane
    /// with its normal turned, which hides what lies beyond it; none while the
    /// section is at 0.
    private func assemblyClippingPlane() -> [Float]? {
        if assembly == nil { return nil }
        guard let plane = sectionPlane else { return nil }
        let (normal, offset) = plane
        return [-Float(normal.x), -Float(normal.y), -Float(normal.z), Float(offset)]
    }

    /// _get_volumes_clipping_plane() without a tool's clipper: the canvas
    /// section's plane turned, which hides the camera's side; the assembly
    /// view's own while it shows.
    private func canvasClippingPlane() -> [Float]? {
        if assembly != nil { return assemblyClippingPlane() }
        guard let plane = canvasSection?.plane else { return nil }
        return [-Float(plane.normal.x), -Float(plane.normal.y), -Float(plane.normal.z), Float(plane.offset)]
    }

    /// GLGizmosManager::get_clipping_plane() has a value: the open tool keeps an
    /// ObjectClipper (the painting tools but texture displacement, brim ears,
    /// cut and mesh boolean), whose plane alone clips while it is open.
    private func toolOwnsClipper() -> Bool { paintSection != nil || brimEars != nil || cut != nil || meshBoolean != nil }

    /// The cut faces drawn with the clipping: the tool's own, else the section view's.
    private func clippedCut() -> [Float]? {
        if toolOwnsClipper() { return paintingClippingPlane() != nil ? paintSectionCut : nil }
        if assembly != nil { return assemblyClippingPlane() != nil ? sectionCut : nil }
        return canvasClippingPlane() != nil ? canvasSectionCut : nil
    }

    /// Selection::get_bounding_box(): every volume of the selected copies, or
    /// in the assembly view the selected volume alone (its frame and
    /// "Assembly Info").
    private func selectionBox() -> Box3? {
        let volumes = assembly != nil ? selectedVolumes() : nil
        return objects
            .filter { (selectedIndexes.contains($0.index) || $0.index == selectedIndex) && (volumes == nil || volumes?.contains($0.key) == true) }
            .map(\.bounds)
            .reduceOrNull { $0.merge($1) }
    }

    /// Selection::get_bounding_box(): the volumes selected alone (Selection::Volume), else every volume of the selected copies.
    private func selectedVolumesBox() -> Box3? {
        let volumes = selectedVolumes()
        return objects
            .filter { (selectedIndexes.contains($0.index) || $0.index == selectedIndex) && (volumes == nil || volumes?.contains($0.key) == true) }
            .map(\.bounds)
            .reduceOrNull { $0.merge($1) }
    }

    /// GLCanvas3D::volumes_bounding_box(true): the volumes whose boxes overlap the current plate's in XY.
    private func currentPlateVolumesBox() -> Box3? {
        guard let plate = currentPlateBox() else { return objectsBox() }
        return objects.map(\.bounds)
            .filter { $0.max.x >= plate.min.x && $0.min.x <= plate.max.x && $0.max.y >= plate.min.y && $0.min.y <= plate.max.y }
            .reduceOrNull { $0.merge($1) }
    }

    /// GLCanvas3D::zoom_to_bed(): the current plate's build volume at z = 0 (DefaultCameraZoomToBedMarginFactor).
    func zoomToBed() {
        camera.sceneBox = sceneBox()
        if let box = currentPlateBox() { camera.zoomToBox(box, Self.zoomToBedMarginFactor) }
        invalidate()
    }

    /// GLCanvas3D::on_mouse()'s double click on m_hover_volume_idxs: the volume
    /// under the finger at ([x], [y]) goes to the page, which opens the text
    /// or SVG tool on a text or an SVG. Not in the assembly view, whose canvas
    /// has no such tools.
    func doubleTap(_ x: Float, _ y: Float) {
        if assembly != nil { return }
        guard let ray = camera.mouseRay(Double(x), Double(y)) else { return }
        guard let volume = objects
            .compactMap({ sceneObject in sceneObject.raycast(ray).map { (first: sceneObject, second: $0) } })
            .min(by: { ($0.second - ray.a).norm() < ($1.second - ray.a).norm() })?.first
        else { return }
        if volume.index == wipeTowerIndex { return }
        onDoubleTapVolume(volume.index, volume.paintedOn ?? volume.key)
    }

    /// OrcaSlicer's plate view: from the front and above, framing the current
    /// plate (GLCanvas3D::zoom_to_plate); the assembly view, which has no plate,
    /// frames its volumes as its zoom button does with nothing selected.
    func resetView() {
        if assembly != nil {
            camera.selectPlateView()
            if let box = objectsBox() { camera.zoomToBox(box, Self.zoomToBoxMarginFactor) }
            invalidate()
            return
        }
        guard let bed else { return }
        camera.selectPlateView()
        camera.sceneBox = sceneBox()
        if let box = currentPlateBox() { camera.zoomToBox(box, Self.zoomToPlateMarginFactor) }
        framedBed = bed
        invalidate()
    }

    /// The current plate at z = 0, which the view frames.
    private func currentPlateBox() -> Box3? {
        guard let box = bed?.plateBox else { return nil }
        let origin = plates.currentOrigin
        return Box3(min: box.min + origin, max: box.max + origin)
    }

    /// Every plate at z = 0 (PartPlateList::get_bounding_box()).
    private func allPlatesBox() -> Box3? {
        guard let box = bed?.plateBox else { return nil }
        return plates.origins.map { Box3(min: box.min + $0, max: box.max + $0) }.reduceOrNull { $0.merge($1) }
    }

    /// The grabber of the active gizmo nearest to the point, within [radius] pixels of it on the screen.
    private func grabberAt(_ x: Double, _ y: Double, _ radius: Double) -> (first: SceneObject, second: Int)? {
        if !editable { return nil }
        guard let target = selectedTarget() else { return nil }
        let ends: (Int) -> (first: Vec3, second: Vec3)
        switch gizmo {
        case .move:
            let move = moveGizmo(target)
            ends = { axis in (first: move.grabberCenter(axis), second: move.grabberTip(axis)) }
        case .rotate:
            guard let rotate = rotateGizmo(target) else { return nil }
            ends = { axis in rotate.grabberEnds(axis, 0.0) }
        case .scale:
            guard let scale = scaleGizmo(target) else { return nil }
            ends = { id in
                let center = scale.grabberCenter(id)
                return (first: center, second: center)
            }
        case .layOnFace, nil:
            return nil
        }
        let grabbers: [Int] = switch gizmo {
        case .scale: ScaleGizmo.grabbers(groupIndexes() != nil && groupUniformScale)
        case .move: moveGizmo(target).axes
        default: [0, 1, 2]
        }
        return grabbers
            .compactMap { axis -> (first: Int, second: Double)? in
                let (from, to) = ends(axis)
                guard let base = camera.project(from) else { return nil }
                guard let tip = camera.project(to) else { return nil }
                return (first: axis, second: Self.distanceToSegment(x, y, base, tip))
            }
            .filter { $0.second <= radius }
            .min { $0.second < $1.second }
            .map { (first: target, second: $0.first) }
    }

    /// GLGizmoCut3D of the open cut, with its plane where the finger has it while it drags.
    private func cutGizmo() -> CutGizmo? {
        guard let open = cut else { return nil }
        let plane = (drag as? CutDrag)?.plane ?? CutPlanes.affine(open.plane)
        return CutGizmo(plane, open.radius, pixel())
    }

    /// GLGizmoCut3D::on_mouse() for a left press: its grabbers first, nearest to
    /// the finger within [radius] pixels, then the plane itself. Returns false
    /// when the finger is on neither, so it turns the camera.
    private func pressCut(_ x: Double, _ y: Double, _ radius: Double) -> Bool {
        guard let gizmo = cutGizmo() else { return false }
        let index = cutIndex ?? -1
        if cut?.editingConnectors == true {
            // The connectors' raycasters: the one nearest to the finger, within
            // its own radius on the screen or the finger's reach.
            let reached = (cut?.connectors ?? []).enumerated().compactMap { connector, view -> (first: Int, second: Double)? in
                let center = Vec3(x: view.position.x, y: view.position.y, z: view.position.z)
                guard let projected = camera.project(center) else { return nil }
                let rim = camera.project(center + gizmo.rotation.transformVector(Vec3.unitX) * view.radius)
                let reach = rim.map { hypot($0.first - projected.first, $0.second - projected.second) } ?? 0.0
                let distance = hypot(projected.first - x, projected.second - y)
                return distance <= max(radius, reach) ? (first: connector, second: distance) : nil
            }
            guard let held = reached.min(by: { $0.second < $1.second })?.first else { return false }
            drag = CutConnectorDrag(index, held, gizmo.plane)
            invalidate()
            return true
        }
        guard let open = cut else { return false }
        if open.drawingLine {
            // process_cut_line() for a press with Shift: the line starts under the finger.
            guard let ray = camera.mouseRay(x, y) else { return false }
            let direction = ray.unitVector()
            let line = CutLineDrag(index, gizmo.plane, ray.a + direction)
            line.direction = direction
            drag = line
            onCutLine(.start)
            invalidate()
            return true
        }
        let dovetailGrabbers: [(first: CutGrabber, second: [Vec3])] = open.dovetail
            ? gizmo.dovetailGrabbers(open.grooveAngle).map { (first: $0.first, second: [$0.second]) }
            : []
        let grabbers: [(first: CutGrabber, second: [Vec3])] = [
            (first: CutGrabber.z, second: [gizmo.sphereCenter()]),
            (first: CutGrabber.x, second: gizmo.coneCenters(.x)),
            (first: CutGrabber.y, second: gizmo.coneCenters(.y)),
        ] + dovetailGrabbers
        let grabber = grabbers
            .flatMap { grabber, points in
                points.compactMap { point in camera.project(point).map { (grabber: grabber, point: point, projected: $0) } }
            }
            .map { (first: $0.grabber, second: $0.point, third: hypot($0.projected.first - x, $0.projected.second - y)) }
            .filter { $0.third <= radius }
            .min { $0.third < $1.third }
        if let grabber {
            // on_mouse(): a move along the plane starts from the point of the plane under the finger.
            let start = if grabber.first == .xMove || grabber.first == .yMove {
                camera.mouseRay(x, y).flatMap(gizmo.planePoint) ?? grabber.second
            } else {
                grabber.second
            }
            drag = CutDrag(index, grabber.first, gizmo.plane, start)
            invalidate()
            return true
        }
        guard let ray = camera.mouseRay(x, y) else { return false }
        guard let hit = gizmo.planeHit(ray, open.dovetail, open.groovePlane.flatMap { cutPartMeshes[$0.value] }?.cornerPositions()) else { return false }
        drag = CutDrag(index, .plane, gizmo.plane, hit)
        invalidate()
        return true
    }

    /// on_dragging(): the sphere and the plane move the plane along its normal
    /// (dragging_grabber_move()), X and Y turn it (dragging_grabber_rotation()).
    private func dragCut(_ drag: CutDrag, _ ray: Line3) {
        guard let open = cut else { return }
        let gizmo = CutGizmo(drag.startPlane, open.radius, pixel())
        switch drag.grabber {
        case .z, .plane:
            // The point of the ray nearest to where the drag began, taken along the normal.
            let direction = ray.unitVector()
            let intersection = ray.a + direction * (drag.startPoint - ray.a).dot(direction)
            let projection = (intersection - drag.startPoint).dot(gizmo.normal)
            if !projection.isFinite { return }
            drag.plane = drag.startPlane.withTranslation(gizmo.center + gizmo.normal * projection)
        case .x, .y, .zRotation:
            let (rotation, angle) = gizmo.dragRotation(drag.grabber, gizmo.rotation, ray)
            drag.angle = angle
            drag.plane = rotation.withTranslation(gizmo.center)
        case .xMove, .yMove:
            // dragging_grabber_move() along the plane's own X or Y axis.
            let axis = gizmo.rotation.transformVector(drag.grabber == .xMove ? Vec3.unitX : Vec3(x: 0.0, y: 1.0, z: 0.0)).normalized()
            let direction = ray.unitVector()
            let intersection = ray.a + direction * (drag.startPoint - ray.a).dot(direction)
            let projection = (intersection - drag.startPoint).dot(axis)
            if !projection.isFinite { return }
            drag.plane = drag.startPlane.withTranslation(gizmo.center + axis * projection)
        }
        drag.moved = true
        onCutPlane(drag.plane, false)
        invalidate()
    }

    /// gizmo_event() for a click that did not move: in the connectors' window a
    /// click on the section adds a connector there, elsewhere it unselects them.
    func tapCut(_ x: Float, _ y: Float) {
        if cut?.editingConnectors != true { return }
        let point = camera.mouseRay(Double(x), Double(y)).flatMap(cutPlaneHit)
        if let point, insideSection(point) {
            onCutConnector(.add(CutConnectorEvent.Add(position: Vector3(x: point.x, y: point.y, z: point.z))))
        } else {
            onCutConnector(.deselect)
        }
    }

    /// unproject_on_cut_plane(): where [ray] meets the cut plane.
    private func cutPlaneHit(_ ray: Line3) -> Vec3? {
        guard let gizmo = cutGizmo() else { return nil }
        let direction = ray.b - ray.a
        let den = gizmo.normal.dot(direction)
        if den == 0.0 { return nil }
        let t = (gizmo.normal.dot(gizmo.center) - gizmo.normal.dot(ray.a)) / den
        let point = ray.a + direction * t
        return point.isFinite() ? point : nil
    }

    /// is_looking_forward(): the camera looks against the normal of the cut plane.
    private func lookingForward(_ gizmo: CutGizmo) -> Bool { camera.dirForward().dot(gizmo.normal) < 0.05 }

    /// unproject_on_cut_plane() with the contours respected: whether [point] of the plane lies in the section.
    private func insideSection(_ point: Vec3) -> Bool {
        guard let triangles = cutSection else { return false }
        for start in 0..<(triangles.count / 9) {
            let base = start * 9
            let a = Vec3(x: Double(triangles[base]), y: Double(triangles[base + 1]), z: Double(triangles[base + 2]))
            let b = Vec3(x: Double(triangles[base + 3]), y: Double(triangles[base + 4]), z: Double(triangles[base + 5]))
            let c = Vec3(x: Double(triangles[base + 6]), y: Double(triangles[base + 7]), z: Double(triangles[base + 8]))
            let normal = (b - a).cross(c - a)
            if normal.norm() == 0.0 { continue }
            let inside = (b - a).cross(point - a).dot(normal) >= 0.0 &&
                (c - b).cross(point - b).dot(normal) >= 0.0 &&
                (a - c).cross(point - c).dot(normal) >= 0.0
            if inside { return true }
        }
        return false
    }

    /// OrcaSlicer's gizmo sizes are desktop pixels at the camera target.
    private func pixel() -> Double { Double(density) / camera.zoom }

    // Kotlin's Vec3.toVector() of the controller: the file's extension of Vec3, below the class.

    private func measureTouch(_ ray: Line3, select: Bool) -> MeasureTouch {
        let origin = Vector3(x: ray.a.x, y: ray.a.y, z: ray.a.z)
        let delta = ray.b - ray.a
        let direction = Vector3(x: delta.x, y: delta.y, z: delta.z)
        return select
            ? .select(MeasureTouch.Select(origin: origin, direction: direction, sphereRadius: measureRadius))
            : .explore(MeasureTouch.Explore(origin: origin, direction: direction, sphereRadius: measureRadius))
    }

    /// GLGizmoMove3D::on_render(): the box of the selection in the current
    /// reference system (Selection::get_bounding_box_in_current_reference_system()),
    /// the copy's rotation in object coordinates.
    private func moveGizmo(_ target: SceneObject) -> MoveGizmo {
        // A group moves in world coordinates on the box of all its copies.
        if let box = groupIndexes().flatMap(groupBox) { return MoveGizmo(box, pixel: pixel()) }
        // The wipe tower on the box of its volumes, along X and Y alone (data_changed()).
        if target.index == wipeTowerIndex {
            return MoveGizmo(wipeTower.map(\.bounds).reduceOrNull { $0.merge($1) } ?? target.bounds, pixel: pixel(), axes: [0, 1])
        }
        guard let placement = moveFrame else { return MoveGizmo(target.bounds, pixel: pixel()) }
        let rotation = Affine3(AssemblyTransforms.rotation(Transform3(columns: placement.elements())).columns)
        return MoveGizmo(target.mesh.bounds.transformed(rotation.inverse() * target.world), pixel: pixel(), frame: rotation, crossMark: placement)
    }

    /// The sphere the rotation gizmo turns [target] about: the copy's, or the selected volume's once the engine measured it.
    private func rotationSphere(_ target: SceneObject) -> (first: Vec3, second: Double)? {
        if let indexes = groupIndexes() { return groupSphere(indexes) }
        if volumeMode() == nil { return (first: target.sphereCenter(), second: target.sphereRadius) }
        guard let sphere = volumeSphere else { return nil }
        return (first: Vec3(x: sphere.center.x, y: sphere.center.y, z: sphere.center.z), second: sphere.radius)
    }

    private func rotateGizmo(_ target: SceneObject) -> RotateGizmo? {
        rotationSphere(target).map { sphere in RotateGizmo(sphere.first, sphere.second, pixel: pixel()) }
    }

    /// Around the copy's box in the world, or in object coordinates along the
    /// copy's axes (Selection::get_bounding_box_in_current_reference_system()
    /// of ECoordinatesType::Instance), or the selected volume's box in its
    /// reference system once the engine measured it, scaled as far as a drag
    /// of it has gone.
    private func scaleGizmo(_ target: SceneObject) -> ScaleGizmo? {
        if let indexes = groupIndexes() { return groupBox(indexes).map { ScaleGizmo($0, pixel: pixel()) } }
        if volumeMode() == nil {
            guard let rotation = instanceFrame() else { return ScaleGizmo(target.bounds, pixel: pixel()) }
            return ScaleGizmo(target.mesh.bounds.transformed(rotation.inverse() * target.world), pixel: pixel(), frame: rotation)
        }
        let held = drag as? ScaleGrabberDrag
        guard let held, let volume = held.volume else {
            return volumeScaling(target).map { ScaleGizmo($0.box, pixel: pixel(), frame: $0.frame) }
        }
        let origin = volume.frame.inverse().transformPoint(volume.origin)
        func scaled(_ point: Vec3) -> Vec3 {
            Vec3(
                x: origin.x + (point.x - origin.x) * held.scale.x,
                y: origin.y + (point.y - origin.y) * held.scale.y,
                z: origin.z + (point.z - origin.z) * held.scale.z
            )
        }
        return ScaleGizmo(Box3(min: scaled(volume.box.min), max: scaled(volume.box.max)), pixel: pixel(), frame: volume.frame)
    }

    /// The rotation of the copy's placement in object coordinates, which its scale gizmo stands along; null in the world's.
    private func instanceFrame() -> Affine3? {
        moveFrame.map { Affine3(AssemblyTransforms.rotation(Transform3(columns: $0.elements())).columns) }
    }

    /// Selection::scale_and_translate() of a copy in object coordinates
    /// (TransformationType::Instance): along its own axes, about the centre of
    /// its box in the world (m_cache.dragging_center); null in the world's.
    private func instanceScaling(_ target: SceneObject) -> VolumeScaling? {
        guard let rotation = instanceFrame() else { return nil }
        return VolumeScaling(rotation, target.bounds.center(), rotation, target.mesh.bounds.transformed(rotation.inverse() * target.world))
    }

    /// The selected volume's scaling as the window's coordinates have it, from the volume [target] as it stands.
    private func volumeScaling(_ target: SceneObject) -> VolumeScaling? {
        guard let scale = volumeScale else { return nil }
        let reference = Affine3(scale.reference.columns)
        let frame = Affine3(AssemblyTransforms.rotation(scale.reference).columns)
        let center = frame.inverse().transformPoint(Vec3(x: scale.box.center.x, y: scale.box.center.y, z: scale.box.center.z))
        let half = Vec3(x: scale.box.size.x, y: scale.box.size.y, z: scale.box.size.z) * 0.5
        return VolumeScaling(reference.withTranslation(Vec3.zero), target.world.translation(), frame, Box3(min: center - half, max: center + half))
    }

    private func select(_ index: Int?) {
        if selectedIndex == index { return }
        selectedIndex = index
        invalidate()
        onSelectObject(index)
    }

    func startRectangle(_ x: Float, _ y: Float) {
        rectangleStart = CGPoint(x: CGFloat(x), y: CGFloat(y))
        let start = rectangleStart
        rectangle.update { $0 = CGRect(origin: start, size: .zero) }
    }

    func dragRectangle(_ x: Float, _ y: Float) {
        let start = rectangleStart
        // Compose's Rect(left, top, right, bottom).
        let left = min(start.x, CGFloat(x))
        let top = min(start.y, CGFloat(y))
        let rect = CGRect(x: left, y: top, width: max(start.x, CGFloat(x)) - left, height: max(start.y, CGFloat(y)) - top)
        rectangle.update { $0 = rect }
    }

    func cancelRectangle() {
        rectangle.update { $0 = nil }
    }

    /// GLCanvas3D::_update_selection_from_hover() for the rectangle let go with
    /// Ctrl held: the copies it covers join the selection, a copy by any of its
    /// volumes but the modifiers (Selection::add() of the instance). The desktop
    /// app reads what the rectangle covers from a picking pass, which sees only
    /// what is in front; here a copy counts with a corner of its mesh inside the
    /// rectangle, or under the rectangle's corners or centre in front of the rest.
    /// With Shift alone ([replace]) the selection is cleared first.
    func finishRectangle(replace: Bool = false) {
        guard let rect = rectangle.value else { return }
        rectangle.update { $0 = nil }
        if replace {
            selectedIndex = nil
            onSelectObject(nil)
        }
        let clip = Matrix4.multiply(camera.projectionMatrix, camera.viewMatrix.elements())
        let candidates = plateObjects.filter { !$0.modifier && !$0.overlay }
        var covered = Set<Int>()
        for sceneObject in candidates {
            if covered.contains(sceneObject.index) { continue }
            let inside = sceneObject.hasCornerInside(
                clip,
                camera.viewportWidth,
                camera.viewportHeight,
                Double(rect.minX),
                Double(rect.minY),
                Double(rect.maxX),
                Double(rect.maxY)
            )
            if inside { covered.insert(sceneObject.index) }
        }
        // Compose's topLeft, topRight, bottomLeft, bottomRight and center.
        let points = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.midX, y: rect.midY),
        ]
        for point in points {
            guard let ray = camera.mouseRay(Double(point.x), Double(point.y)) else { continue }
            let nearest = candidates
                .compactMap { sceneObject in sceneObject.raycast(ray).map { (first: sceneObject, second: ($0 - ray.a).norm()) } }
                .min { $0.second < $1.second }
            if let nearest { covered.insert(nearest.first.index) }
        }
        if !covered.isEmpty { onAddObjects(covered) }
    }

    /// The moved volume replaces the one it was made from; the other volumes of
    /// the same copy — the parts of the object — follow it through the same
    /// transformation, as the desktop app moves a ModelObject with its volumes.
    /// A volume moved [alone] takes the paint on it along.
    private func replaceObject(_ sceneObject: SceneObject, alone: Bool = false) {
        if sceneObject.index == wipeTowerIndex {
            // The tower moves whole, its stripes together.
            let previous = wipeTower.first { $0.key == sceneObject.key }
            let transform = previous.map { sceneObject.world * $0.world.inverse() }
            wipeTower = wipeTower.map { stripe in
                if stripe.key == sceneObject.key { return sceneObject }
                guard let transform else { return stripe }
                return stripe.withWorld(transform * stripe.world)
            }
        } else {
            // GLCanvas3D::on_mouse() of a drag: the copies leave the intersections behind.
            clearExclusionIntersections()
            let previous = plateObjects.first { $0.index == sceneObject.index && $0.key == sceneObject.key }
            let transform = previous.map { sceneObject.world * $0.world.inverse() }
            plateObjects = plateObjects.map { volume in
                if volume.index != sceneObject.index { return volume }
                if volume.key == sceneObject.key { return sceneObject }
                guard let transform else { return volume }
                if alone && volume.paintedOn != sceneObject.key { return volume }
                return volume.withWorld(transform * volume.world)
            }
        }
        showObjects(plateObjects + wipeTower)
    }

    /// The dovetail's parts, or the pieces of a right click, stand in the object's place.
    private var shownPreview = false

    /// InstancesHider of GLGizmoBrimEars, GLGizmoMeshBoolean and the painting
    /// tools: the copy the open tool works on, which the scene shows alone, the
    /// wipe tower hidden too (toggle_model_objects_visibility()); null for none.
    private func hiderIndex() -> Int? { brimEarsIndex ?? meshBooleanIndex ?? (painting ? selectedIndex : nil) }

    /// The copy InstancesHider showed alone the last time the scene was shown.
    private var shownHider: Int?

    /// The scene anew once another tool hides the other copies, or none.
    private func showHiddenCopies() {
        if hiderIndex() != shownHider { showObjects(plateObjects + wipeTower) } else { invalidate() }
    }

    private func showObjects(_ objects: [SceneObject]) {
        let parts = cut?.previewParts ?? []
        let preview = !parts.isEmpty && parts.allSatisfy { cutPartMeshes[$0.mesh.value] != nil }
        shownPreview = !(cut?.previewParts ?? []).isEmpty
        let measured = measure
        let hider = hiderIndex()
        shownHider = hider
        let shown: [SceneObject]
        if let measured {
            // toggle_selected_volume_visibility() leaves the wipe tower as it is.
            shown = objects.filter { volume in
                volume.index == wipeTowerIndex ||
                    (measuredIndexes.contains(volume.index) && measured.volumes.map { volumes in volumes.contains { $0.value == volume.key } } != false)
            }
        } else if objectsInAssembly != (assembly != nil) {
            // The volumes made for the other view wait for those of this one; the assembly view has no wipe tower.
            shown = []
        } else if let hider {
            shown = objects.filter { $0.index == hider }
        } else if assembly != nil {
            shown = objects.filter { $0.index != wipeTowerIndex }
        } else if cut == nil {
            shown = objects
        } else if preview {
            shown = []
        } else {
            shown = objects.filter { $0.index == cutIndex }
        }
        self.objects = shown
        objectsVersion += 1
        renderer.setObjects(shown)
        invalidate()
    }

    private func invalidate() {
        // GLGizmoBase::INV_ZOOM, for what the gizmos size by it.
        if camera.zoom > 0.0 && pixel() != reportedPixel {
            reportedPixel = pixel()
            onPixelSize(reportedPixel)
        }
        // The group's sphere for the rotation window, found while nothing moves.
        if drag == nil {
            let sphere = gizmo == .rotate ? groupIndexes().flatMap(groupSphere) : nil
            if !samePair(sphere, reportedGroupSphere) {
                reportedGroupSphere = sphere
                onGroupSphere(sphere.map { BoundingSphere(center: Vector3(x: $0.first.x, y: $0.first.y, z: $0.first.z), radius: $0.second) })
            }
        }
        let bed = bed
        // GLCanvas3D::render(): the zoom a project started or opened asked for, which frames the bed it has now.
        let projectView = projectViewOfPlates
        if let projectView, let bed, camera.viewportWidth > 1, assembly == nil {
            projectViewOfPlates = nil
            framedBed = bed
            camera.selectView(.topFront)
            autoType(CameraView.topFront.prefersPerspective)
            camera.sceneBox = sceneBox()
            if projectView {
                if let box = allPlatesBox() { camera.zoomToBox(box, Self.zoomToPlateMarginFactor) }
            } else {
                if let box = currentPlateBox() { camera.zoomToBox(box, Self.zoomToBedMarginFactor) }
            }
        }
        if let bed, framedBed !== bed, camera.viewportWidth > 1, assembly == nil {
            if !restoredView {
                resetView()
                return
            }
            restoredView = false
            framedBed = bed
        }
        // Camera::requires_zoom_to_volumes: the assembly view first shows its volumes framed.
        if zoomToVolumes && assembly != nil && objectsInAssembly && camera.viewportWidth > 1 {
            zoomToVolumes = false
            if let box = objectsBox() { camera.zoomToBox(box, Self.zoomToBoxMarginFactor) }
        }
        let navigator = ViewNavigator.viewOf(camera.viewRotationRows())
        navigatorView.update { $0 = navigator }
        let box = sceneBox() ?? Box3(min: Vec3(x: -1.0, y: -1.0, z: -1.0), max: Vec3(x: 1.0, y: 1.0, z: 1.0))
        camera.sceneBox = box
        camera.applyProjection(box)
        placeLabels()
        let dimensions = measure.flatMap { open in RenderScene.measureDimensions(open, camera.project, density, pixel()) }
        measureDimensions.update { $0 = dimensions }
        // CenterOfMass::render() and render_details().
        let drawnMasses = drawnCenterOfMass()
        let printing = gcodeCenterOfMass.map { $0.topLayer + 1 < $0.layerCount } == true
        placeCenterOfMassDetails()
        // iOS: the arguments Swift cannot take in Kotlin's order, which their
        // values do not depend on, come first, in that order.
        // _render_sequential_clearance(): not while a gizmo's grabber is dragged.
        let frameClearance = drag is MoveGrabberDrag || drag is RotateGrabberDrag || drag is ScaleGrabberDrag ? nil : liveClearance ?? clearance
        let colorClipPlane: [Float]? = cutGizmo().map { gizmo in
            // update_clipper(): set_color_clip_plane(normal, normal . centre).
            [-Float(gizmo.normal.x), -Float(gizmo.normal.y), -Float(gizmo.normal.z), Float(gizmo.normal.dot(gizmo.center))]
        }
        let connectorsClip: [Float]? = (cut?.editingConnectors == true ? cutGizmo() : nil).map { gizmo in
            // set_behavior(true, ...): the object is clipped on the camera's side.
            let normal = gizmo.clippingNormal(lookingForward(gizmo))
            return [-Float(normal.x), -Float(normal.y), -Float(normal.z), Float(normal.dot(gizmo.center))]
        }
        let clippingPlane = connectorsClip ?? (toolOwnsClipper() ? paintingClippingPlane() : canvasClippingPlane())
        let clippedIndex = cut?.editingConnectors != true && toolOwnsClipper() && paintingClippingPlane() != nil ? selectedIndex : nil
        // GLGizmoMeshBoolean::on_render(): the source in white, the tool in Orca's green.
        let framedVolumes: [FramedVolume] = meshBoolean.map { open in
            objects.filter { $0.index == meshBooleanIndex && !$0.overlay }.compactMap { volume -> FramedVolume? in
                if volume.key == open.source {
                    FramedVolume(box: volume.bounds, color: meshBooleanSource)
                } else if volume.key == open.tool {
                    FramedVolume(box: volume.bounds, color: meshBooleanTool)
                } else {
                    nil
                }
            }
        } ?? []
        // GLCanvas3D::on_mouse(): the selection's contours over everything while a finger moves it (m_moving), or drags a
        // grabber of the move, rotate or scale gizmo on a plate printed by layer.
        let forceSinkingContours = drag.map { held in
            held.moved && (held is ObjectDrag || (!printsByObject && (held is MoveGrabberDrag || held is RotateGrabberDrag || held is ScaleGrabberDrag)))
        } == true
        // Preview fades the finished parts' markers under those of what is printed so far.
        let centerOfMass = drawnMasses.enumerated().flatMap { set, markers in
            let alpha: Float = set == 0 && printing ? 0.4 : 1
            return markers.enumerated().flatMap { kind, ofKind in
                ofKind.map { marker in
                    SceneMassMarker(center: marker.center, kind: CenterOfMassKind.allCases[kind], radius: CenterOfMass.markerRadii[kind] * pixel(), alpha: alpha)
                }
            }
        }
        renderer.setFrame(
            SceneFrame(
                view: camera.viewMatrix,
                projection: camera.projectionMatrix.map { Float($0) },
                nearZ: Float(camera.nearZ),
                farZ: Float(camera.farZ),
                lookingDownward: camera.isLookingDownward(),
                background: background,
                dark: dark,
                pixelScale: density,
                selectedIndex: selectedIndex,
                selectedIndexes: selectedIndexes,
                selectedVolumes: selectedVolumes(),
                showAxes: options.axes,
                // GLCanvas3D::render(): no grid under the brim ears tool while the camera does not look down.
                showGridlines: options.gridlines && (brimEars == nil || camera.isLookingDownward()),
                gizmo: gizmoFrame(),
                slopeNormalZ: slopeNormalZ,
                overhangNormalZ: overhangNormalZ,
                outline: options.outline,
                realistic: options.realistic,
                // GLCanvas3D::_render_objects(): "phong" in the realistic view with Phong shading.
                phong: options.realistic && options.phong,
                // _render_shadows() is the 3D view's and the preview's, not the assembly view's (SceneFrame::assembly).
                shadows: options.shadows,
                clearance: frameClearance,
                layerRangeHint: layerRangeHint,
                // _is_ssao_enabled()
                ssao: options.realistic && options.ssao,
                ssaoSetting: options.ssao,
                // _render_gcode(): set_gloss() in the realistic view with "Glossy toolpaths".
                gloss: options.realistic && options.gloss,
                colorClipPlane: colorClipPlane,
                // apply_color_clip_plane_colors(): the dovetail cut shows no parts' colours on the object.
                colorClipColors: cut?.dovetail == true ? [Self.cutPlaneDefColor, Self.cutPlaneDefColor] : [Self.upperPart, Self.lowerPart],
                clippingPlane: clippingPlane,
                layerEditing: layerEditing,
                selectionHidden: measure != nil || brimEars != nil,
                assembly: assembly != nil,
                // GLCanvas3D::_render(): no bed and no plates under a painting tool.
                platesHidden: painting,
                clippedIndex: clippedIndex,
                section: clippedCut(),
                framedVolumes: framedVolumes,
                // set_show_sinking_contours(): not in the assembly view, nor while a tool hides the other copies (is_hiding_instances()).
                sinkingContours: assembly == nil && !painting && cut == nil && brimEars == nil && meshBoolean == nil,
                forceSinkingContours: forceSinkingContours,
                sidebarHints: sidebarHintFrame(),
                selectionBrackets: selectionBrackets(),
                heightLimits: sequentialPrint,
                bedType: bedType,
                calibrationLogo: calibrationLogo,
                // _is_xray_view_active(): a painting tool and the variable layer height draw the objects themselves.
                xray: options.xray && !painting && layerEditing == nil,
                centerOfMass: centerOfMass
            )
        )
        surface.requestRender()
        // _render_assemble_info(): the selection's size while the assembly view shows.
        let selection = assembly.flatMap { _ in selectionBox()?.size() }.map { size in Vector3(x: size.x, y: size.y, z: size.z) }
        if selection != assemblySelection {
            assemblySelection = selection
            // iOS: the frame is set up while SwiftUI updates the view
            // (SurfaceHost's updateUIView runs the side effects, Kotlin's
            // SideEffect), where the page's state takes no change: the explosion
            // ratio's larger box was dropped, and "Assembly Info" kept the size
            // from before. The selection goes to the page on the main queue's next
            // turn, after the update, as Compose runs a SideEffect after its
            // composition.
            let report = onAssemblySelection
            DispatchQueue.main.async { report(selection) }
        }
    }

    private func gizmoFrame() -> GizmoFrame? {
        if let open = measure { return measureFrame(open, pixel(), measureMeshes) }
        if let open = brimEars { return brimEarsFrame(open) }
        if let view = textureAdjust { return TextureAdjustGizmo.frame(view, textureAdjustDrag?.handle, density) }
        if let gizmo = cutGizmo() {
            guard let open = cut else { return nil }
            let dragging = drag as? CutDrag
            return gizmo.frame(
                dragged: dragging?.grabber,
                angle: dragging?.angle ?? 0.0,
                dragStart: dragging?.startPlane.withTranslation(Vec3.zero),
                canCut: open.canCut,
                contour: cutContour,
                section: cutSection,
                connectors: open.connectors,
                meshes: cutConnectorMeshes,
                editing: open.editingConnectors,
                lookingForward: lookingForward(gizmo),
                hovered: (drag as? CutConnectorDrag)?.connector,
                dovetail: open.dovetail
                    ? CutDovetail(planeTriangles: open.groovePlane.flatMap { cutPartMeshes[$0.value] }?.cornerPositions(), grooveAngle: open.grooveAngle)
                    : nil,
                parts: open.previewParts.map { part in (first: part, second: cutPartMeshes[part.mesh.value]) },
                // cut_line_processing() from the press on.
                line: (drag as? CutLineDrag).map { (first: $0.begin, second: $0.end) },
                pixelScale: density
            )
        }
        // GLGizmoEmboss and GLGizmoSVG::on_render(): the ring, but while the text is dragged over its object.
        if let text = textDrag, !(drag is TextDrag) {
            let turning = drag as? TextRotateDrag
            if let ring = turning?.ring ?? textRing(text) {
                return ring.textFrame(dragging: turning != nil, angle: turning?.angle ?? (0.5 * Double.pi), pixelScale: density)
            }
        }
        if painting { return paintCursorFrame() }
        guard let target = selectedTarget() else { return nil }
        switch gizmo {
        case .move:
            return moveGizmo(target).frame(dragged: (drag as? MoveGrabberDrag)?.axis ?? hoveredGrabber, pixelScale: density)
        case .rotate:
            // The rings stay where the drag began while the object turns inside them.
            let rotating = drag as? RotateGrabberDrag
            guard let gizmo = rotating.map({ RotateGizmo($0.center, $0.sphereRadius, pixel: pixel()) }) ?? rotateGizmo(target) else { return nil }
            return gizmo.frame(dragged: rotating?.axis ?? hoveredGrabber, angle: rotating?.angle ?? 0.0, pixelScale: density)
        case .scale:
            return scaleGizmo(target)?.frame(
                dragged: (drag as? ScaleGrabberDrag)?.id ?? hoveredGrabber,
                pixelScale: density,
                uniformOnly: groupIndexes() != nil && groupUniformScale
            )
        case .layOnFace:
            return layOnFace.frame(target.world, pressed: hoveredFace)
        case nil:
            return nil
        }
    }

    private func objectsBox() -> Box3? { objects.map(\.bounds).reduceOrNull { $0.merge($1) } }

    /// GLCanvas3D::_max_bounding_box(): the objects, the bed and its model, and
    /// with a gizmo, room for it around the selection; the toolpaths, or until
    /// there are any, the shells, which the near plane cuts off otherwise.
    private func sceneBox() -> Box3? {
        let gizmoBox = objects.first { $0.index == selectedIndex && (gizmo != nil || cut != nil) }.map { volume -> Box3 in
            let selection = volume.bounds
            let extend = Vec3(x: 1.0, y: 1.0, z: 1.0) * selection.maxSize()
            return Box3(min: selection.center() - extend, max: selection.center() + extend)
        }
        let plateBoxes = bed.map { bed in plates.origins.map { Box3(min: bed.extendedBox.min + $0, max: bed.extendedBox.max + $0) } } ?? []
        return (plateBoxes + [objectsBox(), layerBox ?? shellBox, gizmoBox].compactMap { $0 }).reduceOrNull { $0.merge($1) }
    }

    // Kotlin's companion object.
    // GLCanvas3D.cpp
    private static let trackballSize = 0.8
    private static let zoomToPlateMarginFactor = 1.25
    private static let zoomToBoxMarginFactor = 1.25
    private static let zoomToBedMarginFactor = 2.0
    // libslic3r.h and Model.hpp
    private static let epsilon = 1e-4
    // Camera::ZoomUnit, and the most notches update_zoom() takes at once.
    private static let zoomUnit = 0.1
    private static let maxZoomNotches = 4.0
    // GLCanvas3D::on_key(): Page Up and Page Down turn by a quarter of PI.
    private static let keyRotation = 0.25 * Double.pi
    private static let zAxis = 2
    // GLGizmoMeasure's m_sphere: smooth_sphere(16, 7.5f), in pixels.
    private static let measureSphereRadius = 7.5
    private static let sinkingZThreshold = -0.001
    // GLGizmoCut.cpp: UPPER_PART_COLOR, LOWER_PART_COLOR and CUT_PLANE_DEF_COLOR.
    private static let upperPart: [Float] = [0, 1, 1, 1]
    private static let lowerPart: [Float] = [1, 0, 1, 1]
    private static let cutPlaneDefColor: [Float] = [0.9, 0.9, 0.9, 0.5]

    private static func distanceToSegment(_ x: Double, _ y: Double, _ a: (first: Double, second: Double), _ b: (first: Double, second: Double)) -> Double {
        let dx = b.first - a.first
        let dy = b.second - a.second
        let lengthSquared = dx * dx + dy * dy
        // coerceIn(0.0, 1.0)
        let t = lengthSquared == 0.0 ? 0.0 : min(max(((x - a.first) * dx + (y - a.second) * dy) / lengthSquared, 0.0), 1.0)
        return hypot(x - (a.first + t * dx), y - (a.second + t * dy))
    }
}

// PlateViewController's own extensions.
private extension Vec3 {
    func component(_ axis: Int) -> Double {
        switch axis {
        case 0: x
        case 1: y
        default: z
        }
    }

    func toVector() -> Vector3 { Vector3(x: x, y: y, z: z) }
}

private extension Array {
    /// Kotlin's reduce(), which an empty list fails.
    func reduce(_ operation: (Element, Element) -> Element) -> Element {
        precondition(!isEmpty, "Empty collection can't be reduced.")
        return dropFirst().reduce(self[0], operation)
    }

    /// Kotlin's reduceOrNull(): null for an empty list.
    func reduceOrNull(_ operation: (Element, Element) -> Element) -> Element? {
        isEmpty ? nil : dropFirst().reduce(self[0], operation)
    }
}

/// Kotlin's == of two Pair<Vec3, Double>?, which a Swift tuple has not.
private func samePair(_ a: (first: Vec3, second: Double)?, _ b: (first: Vec3, second: Double)?) -> Bool {
    switch (a, b) {
    case (nil, nil): true
    case let (a?, b?): a.first == b.first && a.second == b.second
    default: false
    }
}

/// Kotlin's === of two lists, which tells one made anew from the one it is equal to: Swift's arrays share their storage as long as neither changes.
private func sameList<Element>(_ a: [Element]?, _ b: [Element]?) -> Bool {
    switch (a, b) {
    case (nil, nil): true
    case let (a?, b?): a.count == b.count && a.withUnsafeBufferPointer(\.baseAddress) == b.withUnsafeBufferPointer(\.baseAddress)
    default: false
    }
}
