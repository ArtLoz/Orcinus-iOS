// Port of :render:scene PlateView.kt of the Android version: the PlateView
// composable and what it draws and takes the fingers with, PlateViewCamera,
// PlateGraphics and PlateSurfaceView. The file's PlateViewController is in
// PlateViewController.swift, its models in PlateViewModels.swift.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import Foundation
import Synchronization
import SwiftUI
import UIKit

/// OrcaSlicer's 3D plate view: the printer's plate with the objects on it,
/// drawn with OrcaSlicer's shaders and camera.
///
/// As on OrcaSlicer's canvas, touching an object selects it and dragging it
/// moves it over the plate; touching empty space clears the selection. Holding
/// an object, as a right click does, asks for its context menu. The active
/// [gizmo] shows on the selected object, and dragging its grabbers manipulates
/// the object. One finger elsewhere orbits, two fingers pan and pinch to zoom
/// and, twisted, turn the view about the vertical, and a double tap on empty
/// space returns to the plate view. A mouse works as on the desktop: the left
/// button picks and turns the view, the middle and right buttons pan, a right
/// click opens the menu a held finger opens, the wheel zooms, and what the
/// pointer rests on shows as the desktop shows it hovered.
///
/// [plate] is the engine's description of the plate, null until it arrives;
/// [objects] are the plate's objects, painted with the filament colour, and
/// [selectedObject] indexes them. Objects change only while [editable]; a
/// finished manipulation reports the object's new placement to [onPlaceObject],
/// a selection of several dragged together the placements of its copies to
/// [onPlaceObjects], and a held object its index and the finger's position in the view to
/// [onOpenObjectMenu]. A [layer], such as the G-code toolpaths of the preview,
/// is drawn after the bed; the view owns it and releases it when it is replaced.
///
/// iOS: the positions the view reports and the camera takes are in the view's
/// pixels, as on Android (points times the display scale); the page applies
/// its own modifiers to the view, which Compose's `modifier` parameter carried.
/// The mouse is iPadOS's pointer, a mouse's or a trackpad's.
public struct PlateView: View {
    fileprivate let plate: PlateDescription?
    fileprivate let objects: [PlateObject]
    fileprivate let wipeTower: WipeTower?
    fileprivate let filamentColors: [ColorRgba]
    fileprivate let builtWipeTower: ScenePath?
    fileprivate let onMoveWipeTower: (_ x: Double, _ y: Double) -> Void
    fileprivate let painting: PaintingView?
    fileprivate let onPaint: (_ rays: [PaintRay], _ starts: Bool) -> Void
    fileprivate let onPaintEnd: () -> Void
    fileprivate let textureAdjust: TextureAdjustView?
    fileprivate let onTextureAdjust: (TextureAdjustTouch) -> Void
    fileprivate let textureView: TextureView?
    fileprivate let cut: CutView?
    fileprivate let onCutPlane: (_ plane: Transform3, _ finished: Bool) -> Void
    fileprivate let onFlipCutPlane: () -> Void
    fileprivate let onCutConnector: (CutConnectorEvent) -> Void
    fileprivate let onCutPart: (_ origin: Vector3, _ direction: Vector3) -> Void
    fileprivate let onCutLine: (CutLineEvent) -> Void
    fileprivate let onPixelSize: (Double) -> Void
    fileprivate let selectedObject: Int?
    fileprivate let selectedObjects: Set<Int>
    fileprivate let gizmo: PlateGizmo?
    fileprivate let flatteningPlanes: [FlatteningPlane]
    fileprivate let wireframes: Set<ScenePath>
    fileprivate let editable: Bool
    fileprivate let onSelectObject: (Int?) -> Void
    fileprivate let onSelectVolume: (_ index: Int, _ key: String) -> Void
    fileprivate let onDoubleTapVolume: (_ index: Int, _ key: String) -> Void
    fileprivate let onDoubleTap: () -> Void
    fileprivate let selectionMode: Bool
    fileprivate let onToggleObject: (Int) -> Void
    fileprivate let onAddObjects: (Set<Int>) -> Void
    fileprivate let onPlaceObject: (_ index: Int, _ placement: Transform3, _ manipulation: Manipulation) -> Void
    fileprivate let onOpenObjectMenu: (_ index: Int, _ position: CGPoint) -> Void
    fileprivate let onPlaceObjects: (_ placements: [(first: Int, second: Transform3)], _ manipulation: Manipulation) -> Void
    fileprivate let contentDescription: String
    fileprivate let layer: (any PlateLayer)?
    fileprivate let onOpenPlateMenu: ((_ position: CGPoint, _ plate: Int?) -> Void)?
    fileprivate let plateOrigins: [Point2]
    fileprivate let currentPlate: Int
    fileprivate let onSelectPlate: ((Int) -> Void)?
    fileprivate let followCurrentPlate: Bool
    fileprivate let plateNames: [String]
    fileprivate let plateImexModes: [String]
    fileprivate let orbitSpeed: Double
    fileprivate let freeCamera: Bool
    fileprivate let zoomToFingers: Bool
    fileprivate let antialiasingSamples: Int
    fileprivate let graphics: PlateGraphics
    fileprivate let options: PlateViewOptions
    fileprivate let onPerspectiveChange: (Bool) -> Void
    fileprivate let camera: PlateViewCamera?
    fileprivate let overhangNormalZ: Float?
    fileprivate let labels: LinkedHashMap<Int, PlateLabel>
    fileprivate let smoothNormals: Bool
    fileprivate let clearance: PlateClearance?
    fileprivate let layerRangeHint: LayerRangeHint?
    fileprivate let sidebarHint: SidebarHint?
    fileprivate let printsByObject: Bool
    fileprivate let sequentialPrint: ExtruderClearance?
    fileprivate let copyClearances: [CopyClearance]
    fileprivate let bedType: String?
    fileprivate let calibrationLogo: Bool
    fileprivate let selectionCoordinates: CoordinateSystem
    fileprivate let gizmoRunning: Bool
    fileprivate let shells: PlateShells?
    fileprivate let toolMarker: Vector3?
    fileprivate let toolMarkerAxis: Vector3?
    fileprivate let imexMarkers: ImexMarkers?
    fileprivate let imexGhosts: ImexGhosts?
    fileprivate let exclusion: PlateExclusion?
    fileprivate let onImexGhostTap: (_ head: Int) -> Void
    fileprivate let centerOfMass: CenterOfMassView?
    fileprivate let gcodeCenterOfMass: GcodeCenterOfMass?
    fileprivate let centerOfMassDetails: (_ details: CenterOfMassDetails, _ onClose: @escaping () -> Void) -> AnyView
    fileprivate let layerEditing: LayerEditingView?
    fileprivate let textDrag: TextDragView?
    fileprivate let onTextDragged: (Transform3) -> Void
    fileprivate let onTextTurned: (Double) -> Void
    fileprivate let measure: MeasureView?
    fileprivate let onMeasure: (MeasureTouch) -> Void
    fileprivate let onEditMeasureDistance: (Double) -> Void
    fileprivate let brimEars: BrimEarsView?
    fileprivate let onBrimEars: (BrimEarsTouch) -> Void
    fileprivate let meshBoolean: MeshBooleanView?
    fileprivate let onMeshBooleanPick: (String) -> Void
    fileprivate let moveFrame: Transform3?
    fileprivate let assembly: AssemblyView?
    fileprivate let onAssemblySelection: (Vector3?) -> Void
    fileprivate let onPlaceInAssembly: (_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) -> Void
    fileprivate let onAssemblySection: (_ normal: Vector3, _ offset: Double) -> Void
    fileprivate let canvasSection: CanvasSectionView?
    fileprivate let onSectionAim: (_ normal: Vector3) -> Void
    fileprivate let selectedVolume: String?
    fileprivate let highlightedVolumes: Set<String>
    fileprivate let selectedVolumeSphere: BoundingSphere?
    fileprivate let groupUniformScale: Bool
    fileprivate let onGroupSphere: (BoundingSphere?) -> Void
    fileprivate let selectedVolumeScale: VolumeScaleFrame?
    fileprivate let onPaintSection: (_ normal: Vector3, _ offset: Double) -> Void
    fileprivate let onPlaceVolume: (_ index: Int, _ change: Transform3, _ manipulation: VolumeManipulation) -> Void
    fileprivate let onPress: () -> Void
    fileprivate let onToolWheel: (ToolWheel) -> Bool

    public init(
        plate: PlateDescription?,
        objects: [PlateObject],
        /// The wipe tower of the plate, drawn when the plate prints with several filaments.
        wipeTower: WipeTower? = nil,
        /// The colour of every filament of the plate, which the tower takes its own from.
        filamentColors: [ColorRgba] = [],
        /// The tower the last slice built, which replaces the estimated box.
        builtWipeTower: ScenePath? = nil,
        /// GLCanvas3D::WipeTowerInfo::apply_wipe_tower(): the tower was dragged to that corner.
        onMoveWipeTower: @escaping (_ x: Double, _ y: Double) -> Void = { _, _ in },
        /// The painting tool open on an object: a finger on it paints instead of moving it.
        painting: PaintingView? = nil,
        /// A touch of the finger painting, as rays in world coordinates: where it
        /// is, then its path on the screen back to its last touch, which [rays]
        /// ends with (get_projected_mouse_positions()); [starts] is true for the
        /// first touch of a stroke.
        onPaint: @escaping (_ rays: [PaintRay], _ starts: Bool) -> Void = { _, _ in },
        /// The finger that painted let go: the stroke ended.
        onPaintEnd: @escaping () -> Void = {},
        /// The texture displacement tool's "Adjust placement" while it is on: its
        /// handle is drawn on the model, a finger on it moves the texture and two
        /// fingers on it scale and turn it; elsewhere the finger turns the camera
        /// and paints nothing. Null while it is off.
        textureAdjust: TextureAdjustView? = nil,
        /// The placement the handle left the texture in.
        onTextureAdjust: @escaping (TextureAdjustTouch) -> Void = { _ in },
        /// The texture displacement tool's views of the part it textures ("Fast",
        /// "Checker", "Distortion"), the islands selected in its UV editor and the
        /// seams marked on its layer; null while the tool is closed.
        textureView: TextureView? = nil,
        /// The cut gizmo open on a copy: the view shows that copy alone, cut by the plane with its grabbers.
        cut: CutView? = nil,
        /// The plane a grabber moved or turned it to; [finished] once the finger let go.
        onCutPlane: @escaping (_ plane: Transform3, _ finished: Bool) -> Void = { _, _ in },
        /// A tap on the plane outside the section: flip_cut_plane().
        onFlipCutPlane: @escaping () -> Void = {},
        /// What a finger does to the connectors while their window is open.
        onCutConnector: @escaping (CutConnectorEvent) -> Void = { _ in },
        /// A long press with the cut gizmo open (a right click): the piece under the finger goes to the other part.
        onCutPart: @escaping (_ origin: Vector3, _ direction: Vector3) -> Void = { _, _ in },
        /// The cut line a finger draws while "Draw cut line" is on.
        onCutLine: @escaping (CutLineEvent) -> Void = { _ in },
        /// GLGizmoBase::INV_ZOOM as it changes: millimetres per desktop pixel at the camera's target.
        onPixelSize: @escaping (Double) -> Void = { _ in },
        selectedObject: Int?,
        /// Every selected object, which the scene draws as selected; the tools work on a single one.
        ///
        /// iOS: nil stands for Kotlin's default, setOfNotNull(selectedObject), which a Swift default cannot refer to.
        selectedObjects: Set<Int>? = nil,
        gizmo: PlateGizmo?,
        flatteningPlanes: [FlatteningPlane],
        /// The meshes drawn with the edges of their triangles over them.
        wireframes: Set<ScenePath> = [],
        editable: Bool,
        onSelectObject: @escaping (Int?) -> Void,
        /// The assembly view's "Part" selection: a tap on the volume drawn as a mesh (its key) of the copy at an index.
        onSelectVolume: @escaping (_ index: Int, _ key: String) -> Void = { _, _ in },
        /// A double tap on the volume drawn as a mesh (its key) of the copy at an index: GLCanvas3D's double click on a text or an SVG.
        onDoubleTapVolume: @escaping (_ index: Int, _ key: String) -> Void = { _, _ in },
        /// Any double tap of the 3D view, after its taps changed the selection:
        /// GLCanvas3D::on_mouse()'s double click, which switches the settings to
        /// the selected object or to the global ones. The assembly view has none.
        onDoubleTap: @escaping () -> Void = {},
        /// The page's selection mode, which stands in for the keys a phone has not:
        /// a tap on a copy adds it to the selection or takes it out (a Ctrl click),
        /// and a finger drawn over empty space draws a rectangle that adds what it
        /// covers (Ctrl and Shift held).
        selectionMode: Bool = false,
        /// A Ctrl click on the copy at an index: it joins the selection, or leaves it.
        onToggleObject: @escaping (Int) -> Void = { _ in },
        /// GLCanvas3D::_update_selection_from_hover() of the rectangle: the copies at the indexes join the selection.
        onAddObjects: @escaping (Set<Int>) -> Void = { _ in },
        onPlaceObject: @escaping (_ index: Int, _ placement: Transform3, _ manipulation: Manipulation) -> Void,
        onOpenObjectMenu: @escaping (_ index: Int, _ position: CGPoint) -> Void,
        onPlaceObjects: @escaping (_ placements: [(first: Int, second: Transform3)], _ manipulation: Manipulation) -> Void = { _, _ in },
        contentDescription: String,
        layer: (any PlateLayer)? = nil,
        /// A finger held on empty space: the canvas's menu there, at that position:
        /// the menu of the plate under the finger (on_plate_right_click(),
        /// MenuFactory::plate_menu()), or off the plates MenuFactory::default_menu
        /// (plate null); null for none.
        onOpenPlateMenu: ((_ position: CGPoint, _ plate: Int?) -> Void)? = nil,
        /// Where every plate stands, in their order (PartPlateList); the objects stand among them.
        plateOrigins: [Point2] = [Point2(x: 0.0, y: 0.0)],
        /// The plate the view works on, which the bed model stands under and the objects are judged by.
        currentPlate: Int = 0,
        /// A tap on another plate, which selects it (Plater::select_plate_by_hover_id); null where plates are not picked.
        onSelectPlate: ((Int) -> Void)? = nil,
        /// Another current plate turns the view to it, as the preview's plate bar does (Plater::select_sliced_plate).
        followCurrentPlate: Bool = false,
        /// What the view writes over every plate (PartPlate::generate_plate_name_texture).
        plateNames: [String] = [],
        /// The IDEX/IQEX mode every plate prints in, whose zones it shows (PartPlate::render_imex_zones()).
        plateImexModes: [String] = [],
        /// The Preferences' orbit speed multiplier (camera_orbit_mult).
        orbitSpeed: Double = 1.0,
        /// The Preferences' "Use free camera" (use_free_camera): the finger turns the view freely, not about the vertical.
        freeCamera: Bool = false,
        /// The Preferences' "Zoom to mouse position" (zoom_to_mouse): a pinch zooms towards the fingers, not the view's centre.
        zoomToFingers: Bool = false,
        /// The Preferences' multisampling (opengl_antialiasing_samples); unsupported counts fall back to none.
        antialiasingSamples: Int = 4,
        /// The Preferences' graphics: FXAA, the FPS cap and the FPS overlay.
        graphics: PlateGraphics = PlateGraphics(),
        /// The View menu's projection, axes and grid.
        options: PlateViewOptions = PlateViewOptions(),
        /// Camera::set_type() by Auto Perspective, which OrcaSlicer.conf keeps (use_perspective_camera).
        onPerspectiveChange: @escaping (Bool) -> Void = { _ in },
        /// The View menu's commands to the camera: its views and the zoom button.
        camera: PlateViewCamera? = nil,
        /// The canvas's "Overhangs": slope.normal_z they are tinted from; null while they are hidden.
        overhangNormalZ: Float? = nil,
        /// The canvas's "Labels": what each labelled copy's label reads, by the copy's index; none while they are hidden.
        labels: LinkedHashMap<Int, PlateLabel> = [:],
        /// "Smooth normals" (opengl_phong_smooth_normals): the meshes are read with smooth normals.
        smoothNormals: Bool = false,
        /// The sequential printing's clearances while the plate's validation fails; null for none.
        clearance: PlateClearance? = nil,
        /// The height range the object list edits (Selection::render_sidebar_layers_hints()); null for none.
        layerRangeHint: LayerRangeHint? = nil,
        /// The field of the move, rotate or scale window being edited, shown as arrows at the selection; null for none.
        sidebarHint: SidebarHint? = nil,
        /// The plate prints by object (print_sequence), so a gizmo's drag shows no sinking contours.
        printsByObject: Bool = false,
        /// The extruder's clearance heights while the plate prints by object: the
        /// current plate shows its height limits (PartPlate::render_height_limit());
        /// null while it prints by layer.
        sequentialPrint: ExtruderClearance? = nil,
        /// Every copy's clearance outline about its offset, by the copy's index,
        /// which a finger dragging copies shows where they go
        /// (GLCanvas3D::update_sequential_clearance()); empty for none.
        copyClearances: [CopyClearance] = [],
        /// The plate type of the current plate (PartPlate::get_bed_type()), whose pictures a Bambu Lab plate shows.
        bedType: String? = nil,
        /// The calibration lines a Bambu Lab plate shows in the 3D view (_render_platelist()'s render_cali).
        calibrationLogo: Bool = false,
        /// GizmoObjectManipulation::get_coordinates_type(): the axes the selection's box stands along.
        selectionCoordinates: CoordinateSystem = .world,
        /// GLGizmosManager::is_running(): a tool is open, which hides the selection's box.
        gizmoRunning: Bool = false,
        /// The preview's shells (GCodeViewer::load_shells()); null for none.
        shells: PlateShells? = nil,
        /// GCodeViewer's tool marker, the plate's hotend model standing at this point; null while it hides.
        toolMarker: Vector3? = nil,
        /// Marker::set_nozzle_axis(): the nozzle's axis, tilted in a belt print's designed view; null for straight down.
        toolMarkerAxis: Vector3? = nil,
        /// GCodeViewer::render_markers()' IDEX/IQEX carriages: the markers of the
        /// secondary carriages beside [toolMarker] and the toolhead boxes, while the
        /// current plate prints in a parallel mode; null for none.
        imexMarkers: ImexMarkers? = nil,
        /// The ghosts of the current plate's secondary IDEX/IQEX heads
        /// (PartPlate::get_imex_ghost_volumes()), drawn after the transparent
        /// volumes; null for none.
        imexGhosts: ImexGhosts? = nil,
        /// The printer's toolhead collision volumes on the plates beside their
        /// geometry (PartPlate::render_exclusion_volume_previews()): the prisms'
        /// heights, the borders' colours and the copies' intersections, which a
        /// drag of the copies hides until new ones come; null for none.
        exclusion: PlateExclusion? = nil,
        /// A tap on a ghost (Plater::on_imex_ghost_click()): the physical head it is of.
        onImexGhostTap: @escaping (_ head: Int) -> Void = { _ in },
        /// The canvas's center of mass markers (GLCanvas3D::CenterOfMass) while
        /// "Center of mass" shows them; null while they hide. A tap on a marker
        /// shows its details, a tap elsewhere hides them.
        centerOfMass: CenterOfMassView? = nil,
        /// The preview's center of mass markers, of the G-code's masses: of the
        /// finished print and of what is printed up to the top layer shown; null
        /// while they hide.
        gcodeCenterOfMass: GcodeCenterOfMass? = nil,
        /// CenterOfMass::render_details(): the window of the picked marker's details, which [onClose] closes.
        ///
        /// iOS: it stands over the page's controls where the page's root has
        /// [SwiftUI.View.centerOfMassDetailsHost]; without it, over the view alone.
        centerOfMassDetails: @escaping (_ details: CenterOfMassDetails, _ onClose: @escaping () -> Void) -> AnyView = { _, _ in AnyView(EmptyView()) },
        /// The variable layer height while it is on: the object it edits is drawn
        /// in the colours of its layers, and the bar the page placed with
        /// [LayerHeightBar] shows them too.
        layerEditing: LayerEditingView? = nil,
        /// The text tool's text, which a finger drags over its object's surface (SurfaceDrag); null while it is closed.
        textDrag: TextDragView? = nil,
        /// The text's transformation in its object where the finger let it go.
        onTextDragged: @escaping (Transform3) -> Void = { _ in },
        /// The text or SVG let go on its rotation ring, turned by the angle (radians) about its own Z axis.
        onTextTurned: @escaping (Double) -> Void = { _ in },
        /// The measuring tool while it is open (GLGizmoMeasure): the view shows the
        /// measured volumes alone, a finger on them explores their features and
        /// selects one where it lets go, and the selections are highlighted and
        /// dimensioned. Null while it is closed.
        measure: MeasureView? = nil,
        /// What a finger does with the measuring tool open.
        onMeasure: @escaping (MeasureTouch) -> Void = { _ in },
        /// The distance label's "Edit to scale", with the distance it reads in millimetres.
        onEditMeasureDistance: @escaping (Double) -> Void = { _ in },
        /// The brim ears tool while it is open (GLGizmoBrimEars): its ears are
        /// drawn, a finger on the copy places one and a finger on an ear selects,
        /// drags or removes it. Null while it is closed.
        brimEars: BrimEarsView? = nil,
        /// What a finger does with the brim ears tool open.
        onBrimEars: @escaping (BrimEarsTouch) -> Void = { _ in },
        /// The mesh boolean tool while it is open (GLGizmoMeshBoolean): its volumes
        /// are framed, and a finger on a volume of its copy picks it. Null while
        /// it is closed.
        meshBoolean: MeshBooleanView? = nil,
        /// The mesh file of the volume a finger picked with the mesh boolean tool open.
        onMeshBooleanPick: @escaping (String) -> Void = { _ in },
        /// The move and scale gizmos' reference system for their windows' "Object
        /// coordinates": the selected copy's placement, which turns the gizmo's box,
        /// arrows and grabbers to the copy's axes; null for world coordinates.
        moveFrame: Transform3? = nil,
        /// The assembly view while it shows (AssembleView): every copy's model parts
        /// where they stand in the assembly, spread by its explosion ratio, under a
        /// camera of the view's own; null for the 3D view.
        assembly: AssemblyView? = nil,
        /// The size of the assembly view's selection, which its "Assembly Info" tells; null while nothing is selected.
        onAssemblySelection: @escaping (Vector3?) -> Void = { _ in },
        /// A gizmo of the assembly view placed the copy at [index]: its new assemble transformation.
        onPlaceInAssembly: @escaping (_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) -> Void = { _, _, _ in },
        /// The plane of the assembly view's section view, its normal and offset, as it changes while it clips.
        onAssemblySection: @escaping (_ normal: Vector3, _ offset: Double) -> Void = { _, _ in },
        /// The canvas section view (GLCanvas3D::SectionView) of the 3D view or of the assembly view; null for none.
        canvasSection: CanvasSectionView? = nil,
        /// align_section_view_to_camera(): the direction the view aims the section along, -get_dir_forward().
        onSectionAim: @escaping (_ normal: Vector3) -> Void = { _ in },
        /// Selection::Volume: the mesh of the selected copy's volume the object
        /// list selected alone, which is drawn selected and which the move gizmo
        /// and a finger move alone; null while copies are selected.
        selectedVolume: String? = nil,
        /// Volumes of the selected copy drawn selected while no volume is selected alone, as its cut connectors.
        highlightedVolumes: Set<String> = [],
        /// Selection::get_bounding_sphere() of the selected volume in the world,
        /// which the rotation gizmo turns it about; null until the engine measured
        /// it, when the gizmo waits.
        selectedVolumeSphere: BoundingSphere? = nil,
        /// A group of copies holds a part of a cut (GUI_ObjectList's
        /// disable_ununiform_scale), so its scale gizmo keeps the corner grabbers alone.
        groupUniformScale: Bool = false,
        /// Selection::get_bounding_sphere() of a group of copies while the rotation gizmo shows, which its window turns them about.
        onGroupSphere: @escaping (BoundingSphere?) -> Void = { _ in },
        /// The scale gizmo of the selected volume: its reference system and box there; null until the engine measured it.
        selectedVolumeScale: VolumeScaleFrame? = nil,
        /// The painting tool's section plane as the view placed it, its normal and offset.
        onPaintSection: @escaping (_ normal: Vector3, _ offset: Double) -> Void = { _, _ in },
        /// GLCanvas3D::do_move() and do_rotate() of a volume: the selected volume
        /// of the copy at [index] changed by [change] in the world; the app places it.
        onPlaceVolume: @escaping (_ index: Int, _ change: Transform3, _ manipulation: VolumeManipulation) -> Void = { _, _, _ in },
        /// A press of the view, by a finger or a mouse button, before the view
        /// takes it: GLCanvas3D::on_mouse() takes the keyboard to the canvas on a
        /// button down (m_canvas->SetFocus()).
        onPress: @escaping () -> Void = {},
        /// GLGizmosManager::on_mouse_wheel(), and the assembly view's: a turn of the
        /// wheel with Ctrl or Alt held, which the open tool takes (true) before the
        /// view zooms (false).
        onToolWheel: @escaping (ToolWheel) -> Bool = { _ in false }
    ) {
        self.plate = plate
        self.objects = objects
        self.wipeTower = wipeTower
        self.filamentColors = filamentColors
        self.builtWipeTower = builtWipeTower
        self.onMoveWipeTower = onMoveWipeTower
        self.painting = painting
        self.onPaint = onPaint
        self.onPaintEnd = onPaintEnd
        self.textureAdjust = textureAdjust
        self.onTextureAdjust = onTextureAdjust
        self.textureView = textureView
        self.cut = cut
        self.onCutPlane = onCutPlane
        self.onFlipCutPlane = onFlipCutPlane
        self.onCutConnector = onCutConnector
        self.onCutPart = onCutPart
        self.onCutLine = onCutLine
        self.onPixelSize = onPixelSize
        self.selectedObject = selectedObject
        self.selectedObjects = selectedObjects ?? Set([selectedObject].compactMap { $0 })
        self.gizmo = gizmo
        self.flatteningPlanes = flatteningPlanes
        self.wireframes = wireframes
        self.editable = editable
        self.onSelectObject = onSelectObject
        self.onSelectVolume = onSelectVolume
        self.onDoubleTapVolume = onDoubleTapVolume
        self.onDoubleTap = onDoubleTap
        self.selectionMode = selectionMode
        self.onToggleObject = onToggleObject
        self.onAddObjects = onAddObjects
        self.onPlaceObject = onPlaceObject
        self.onOpenObjectMenu = onOpenObjectMenu
        self.onPlaceObjects = onPlaceObjects
        self.contentDescription = contentDescription
        self.layer = layer
        self.onOpenPlateMenu = onOpenPlateMenu
        self.plateOrigins = plateOrigins
        self.currentPlate = currentPlate
        self.onSelectPlate = onSelectPlate
        self.followCurrentPlate = followCurrentPlate
        self.plateNames = plateNames
        self.plateImexModes = plateImexModes
        self.orbitSpeed = orbitSpeed
        self.freeCamera = freeCamera
        self.zoomToFingers = zoomToFingers
        self.antialiasingSamples = antialiasingSamples
        self.graphics = graphics
        self.options = options
        self.onPerspectiveChange = onPerspectiveChange
        self.camera = camera
        self.overhangNormalZ = overhangNormalZ
        self.labels = labels
        self.smoothNormals = smoothNormals
        self.clearance = clearance
        self.layerRangeHint = layerRangeHint
        self.sidebarHint = sidebarHint
        self.printsByObject = printsByObject
        self.sequentialPrint = sequentialPrint
        self.copyClearances = copyClearances
        self.bedType = bedType
        self.calibrationLogo = calibrationLogo
        self.selectionCoordinates = selectionCoordinates
        self.gizmoRunning = gizmoRunning
        self.shells = shells
        self.toolMarker = toolMarker
        self.toolMarkerAxis = toolMarkerAxis
        self.imexMarkers = imexMarkers
        self.imexGhosts = imexGhosts
        self.exclusion = exclusion
        self.onImexGhostTap = onImexGhostTap
        self.centerOfMass = centerOfMass
        self.gcodeCenterOfMass = gcodeCenterOfMass
        self.centerOfMassDetails = centerOfMassDetails
        self.layerEditing = layerEditing
        self.textDrag = textDrag
        self.onTextDragged = onTextDragged
        self.onTextTurned = onTextTurned
        self.measure = measure
        self.onMeasure = onMeasure
        self.onEditMeasureDistance = onEditMeasureDistance
        self.brimEars = brimEars
        self.onBrimEars = onBrimEars
        self.meshBoolean = meshBoolean
        self.onMeshBooleanPick = onMeshBooleanPick
        self.moveFrame = moveFrame
        self.assembly = assembly
        self.onAssemblySelection = onAssemblySelection
        self.onPlaceInAssembly = onPlaceInAssembly
        self.onAssemblySection = onAssemblySection
        self.canvasSection = canvasSection
        self.onSectionAim = onSectionAim
        self.selectedVolume = selectedVolume
        self.highlightedVolumes = highlightedVolumes
        self.selectedVolumeSphere = selectedVolumeSphere
        self.groupUniformScale = groupUniformScale
        self.onGroupSphere = onGroupSphere
        self.selectedVolumeScale = selectedVolumeScale
        self.onPaintSection = onPaintSection
        self.onPlaceVolume = onPlaceVolume
        self.onPress = onPress
        self.onToolWheel = onToolWheel
    }

    public var body: some View {
        // OpenGLManager::create_wxglcanvas(): the samples are chosen with the
        // surface, so another count builds the view anew.
        PlateViewContent(view: self)
            .id(antialiasingSamples)
    }
}

/// What Kotlin's key(antialiasingSamples) { } holds: the composable's body,
/// with all it remembers, made anew for another count of samples.
///
/// iOS: LaunchedEffect(keys) is launchedEffect(keys) for a plain setter and
/// launchedTask(keys) for one that suspends, whose reading of files runs off
/// the main actor, as withContext(Dispatchers.IO) does; SideEffect is
/// SurfaceHost's updateUIView, and the DisposableEffects are set up with
/// SurfaceHost and disposed of with it.
private struct PlateViewContent: View {
    let view: PlateView
    @State private var remembered: Remembered
    @State private var bed: SceneBed?
    @State private var hotend: MeshData?
    // collectAsState(): the controller is made with this view, so its flows start at these values.
    @State private var labelPlacements: [LabelPlacement] = []
    @State private var measureDimensions: MeasureDimensions?
    @State private var fps = -1
    /// boundsInRoot().topLeft, in the window's points.
    @State private var viewOrigin: CGPoint?
    @Environment(\.orcaTheme) private var theme
    /// LocalDensity's density: pixels per point.
    @Environment(\.displayScale) private var displayScale

    init(view: PlateView) {
        self.view = view
        _remembered = State(initialValue: Remembered(samples: view.antialiasingSamples))
    }

    var body: some View {
        let controller = remembered.controller
        let stacked = stack(controller)
        let set = viewSetters(moreSetters(setters(stacked, controller), controller), controller)
        let loaded = cutLoads(sceneLoads(plateLoads(set, controller), controller), controller)
        return collections(loaded, controller)
    }

    // The assembly view's canvas shows no overhangs ("Overhangs" works on the
    // Prepare page's 3D view alone), no clearance and no labels.
    private var inAssembly: Bool { view.assembly != nil }
    private var shownLabels: LinkedHashMap<Int, PlateLabel> { inAssembly ? [:] : view.labels }

    private var color: ColorRgba { view.plate?.filamentColor ?? defaultFilamentColor }

    // The tower stands on the current plate, where wipe_tower_x and wipe_tower_y of the plate put it.
    private var towerOrigin: Point2 { view.plateOrigins.getOrNull(view.currentPlate) ?? Point2(x: 0.0, y: 0.0) }

    private var paintedByTool: ScenePath? { view.painting.flatMap { $0.kind != .color ? $0.mesh : nil } }

    // GLCanvas3D::toggle_model_objects_visibility() under GLGizmoTextureDisplacement: the object
    // shows its model parts alone, its modifiers and other volumes hidden.
    private var modelPartsOnly: ScenePath? { view.painting.flatMap { $0.kind == .textureDisplacement ? $0.mesh : nil } }
    private var hiddenCopies: Set<PlateInstanceId> { view.assembly?.hidden ?? [] }

    private var sceneInput: SceneInput {
        SceneInput(
            objects: view.objects,
            color: color,
            filamentColors: view.filamentColors,
            wireframes: view.wireframes,
            paintedByTool: paintedByTool,
            modelPartsOnly: modelPartsOnly,
            smoothNormals: view.smoothNormals,
            inAssembly: inAssembly,
            hiddenCopies: hiddenCopies
        )
    }

    // GLGizmoTextureDisplacement's view of its part: the file the engine wrote for it, with its images.
    private var textureViewPath: ScenePath? { view.textureView?.view }

    // ModelObjectsClipper::render_cut(): the cut the engine made of the assembly view's section.
    private var sectionPath: ScenePath? { view.assembly?.section }

    // _render_section_view_caps(): the cut faces the engine made of the plate's objects.
    private var canvasCutPath: ScenePath? { view.canvasSection?.cut }

    // ObjectClipper::render_cut() of the painting tool's section, or of the brim ears tool's.
    private var paintCutPath: ScenePath? { (view.painting?.section ?? view.brimEars?.section)?.cut }

    // The dovetail's plane, and the pieces shown in the object's place.
    private var dovetailPaths: [String] {
        [view.cut?.groovePlane?.value].compactMap { $0 } + (view.cut?.previewParts.map { $0.mesh.value } ?? [])
    }

    // The shapes of the cut's connectors.
    private var connectorMeshPaths: [String] {
        var seen = Set<String>()
        return (view.cut?.connectors.compactMap { $0.mesh?.value } ?? []).filter { seen.insert($0).inserted }
    }

    // The copy the cut gizmo is open on, numbered as the scene numbers the copies.
    private var cutIndex: Int? {
        guard let open = view.cut else { return nil }
        var index = 0
        var found: Int?
        for plateObject in view.objects {
            for instance in plateObject.instances.indices {
                if plateObject.mesh == open.mesh && instance == open.instance { found = index }
                index += 1
            }
        }
        return found
    }

    // The copies of the object the variable layer height edits, numbered as the scene numbers the copies.
    private var layerEditingIndexes: Set<Int> {
        guard let open = view.layerEditing else { return [] }
        var index = 0
        var indexes = Set<Int>()
        for plateObject in view.objects {
            for _ in plateObject.instances.indices {
                if plateObject.mesh == open.mesh { indexes.insert(index) }
                index += 1
            }
        }
        return indexes
    }

    // The copies the measuring tool measures, numbered as the scene numbers the copies.
    private var measuredIndexes: Set<Int> {
        guard let open = view.measure else { return [] }
        var index = 0
        var indexes = Set<Int>()
        for plateObject in view.objects {
            for instance in plateObject.instances.indices {
                if open.copies.contains(PlateInstanceId(mesh: plateObject.mesh, instance: instance)) { indexes.insert(index) }
                index += 1
            }
        }
        return indexes
    }

    // The copy the mesh boolean tool is open on, numbered as the scene numbers the copies.
    private var meshBooleanIndex: Int? {
        guard let open = view.meshBoolean else { return nil }
        var index = 0
        var found: Int?
        for plateObject in view.objects {
            for instance in plateObject.instances.indices {
                if PlateInstanceId(mesh: plateObject.mesh, instance: instance) == open.copy { found = index }
                index += 1
            }
        }
        return found
    }

    // The copy the brim ears tool is open on, numbered as the scene numbers the copies.
    private var brimEarsIndex: Int? {
        guard let open = view.brimEars else { return nil }
        var index = 0
        var found: Int?
        for plateObject in view.objects {
            for instance in plateObject.instances.indices {
                if PlateInstanceId(mesh: plateObject.mesh, instance: instance) == open.copy { found = index }
                index += 1
            }
        }
        return found
    }

    /// slot.bounds.translate(-viewOrigin): the navigator's square in the view, in points, as NavigatorCube draws it.
    private func navigatorSquare(_ slot: NavigatorSlot?) -> CGRect? {
        guard let slot, let viewOrigin else { return nil }
        return slot.bounds.offsetBy(dx: -viewOrigin.x, dy: -viewOrigin.y)
    }

    /// The layer height bar's slot in the view, in pixels, as the controller takes it.
    private var layerBar: CGRect? {
        guard let slot = view.camera?.layerBarSlot, let viewOrigin else { return nil }
        return slot.offsetBy(dx: -viewOrigin.x * displayScale, dy: -viewOrigin.y * displayScale)
    }

    /// Box(modifier.onGloballyPositioned { viewOrigin = … }) and what it holds, from the bottom up.
    private func stack(_ controller: PlateViewController) -> some View {
        let colors = theme.colors
        let surface = remembered.surface
        let navigatorInput = remembered.navigatorInput
        let navigatorSlot = view.camera?.navigatorSlot
        let navigatorSquare = navigatorSquare(navigatorSlot)
        let layerBar = self.layerBar
        let shownLabels = self.shownLabels
        return ZStack(alignment: .topLeading) {
            SurfaceHost(surface: surface, camera: view.camera) {
                sideEffects(controller, navigatorSquare, layerBar)
            }
            // pointerHoverIcon(TYPE_GRABBING) while controller.panning: iPadOS has no
            // grabbing hand for its pointer (SwiftUI's PointerStyle.grabActive is the
            // Mac's alone), so the pointer keeps its look while a mouse button pans.
            GestureHost(
                surface: surface,
                navigatorInput: navigatorInput,
                contentDescription: view.contentDescription,
                onPress: view.onPress,
                onToolWheel: view.onToolWheel
            )
            SelectionRectangle(controller, colors.accent)
            PaintCursorOverlay(controller)
            if let navigatorSlot, let navigatorSquare {
                NavigatorCube(controller: controller, input: navigatorInput, square: navigatorSquare, faceLabels: navigatorSlot.faceLabels)
                    // The gestures take the touches on the cube (NavigatorInput.handle()), as Compose's Canvas takes none.
                    .allowsHitTesting(false)
            }
            if !shownLabels.isEmpty {
                ObjectLabels(placements: labelPlacements, labels: shownLabels)
            }
            CenterOfMassDetailsWindow(controller, view.centerOfMassDetails)
            GizmoHintLabel(controller)
            if let dimensions = measureDimensions {
                MeasureDimensionsOverlay(
                    dimensions: dimensions,
                    imperial: view.measure?.imperial == true,
                    units: view.measure?.units ?? "",
                    editDescription: view.measure?.editToScaleDescription ?? "",
                    dark: colors.isDark,
                    onEditDistance: view.onEditMeasureDistance
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // GLCanvas3D::_render_fps_overlay(): nothing until the first second is measured.
            if view.graphics.fpsOverlay && fps >= 0 {
                Text(verbatim: "FPS: \(fps)")
                    .font(theme.typography.body12)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(Double(fpsBackgroundAlpha)), in: RoundedRectangle(cornerRadius: 4))
                    .padding(view.graphics.fpsPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: view.graphics.fpsAlignment)
                    .allowsHitTesting(false)
            }
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            proxy.frame(in: .global).origin
        } action: { origin in
            viewOrigin = origin
        }
    }

    /// The LaunchedEffects that hand the controller a value, in Kotlin's order.
    private func setters(_ content: some View, _ controller: PlateViewController) -> some View {
        let overhangKeys = effectKeys(view.overhangNormalZ, inAssembly)
        let clearanceKeys = effectKeys(view.clearance, inAssembly)
        let layerRangeKeys = effectKeys(view.layerRangeHint, inAssembly)
        return content
            .launchedEffect(view.orbitSpeed) { controller.orbitSpeed = view.orbitSpeed }
            .launchedEffect(view.graphics.fxaa) { controller.setFxaa(view.graphics.fxaa) }
            .launchedEffect(view.options) { controller.setOptions(view.options) }
            .launchedEffect(overhangKeys) { controller.setOverhangs(inAssembly ? nil : view.overhangNormalZ) }
            .launchedEffect(clearanceKeys) { controller.setClearance(inAssembly ? nil : view.clearance) }
            .launchedEffect(layerRangeKeys) { controller.setLayerRangeHint(inAssembly ? nil : view.layerRangeHint) }
    }

    private func moreSetters(_ content: some View, _ controller: PlateViewController) -> some View {
        let sequentialKeys = effectKeys(view.sequentialPrint, view.copyClearances, inAssembly)
        let logoKeys = effectKeys(view.bedType, view.calibrationLogo)
        let selectionBoxKeys = effectKeys(view.selectionCoordinates, view.gizmoRunning)
        let labelled: LinkedHashSet<Int> = shownLabels.keys
        return content
            .launchedEffect(view.sidebarHint) { controller.setSidebarHint(view.sidebarHint) }
            // The assembly view's canvas has no plates, so no height limits, and no clearance.
            .launchedEffect(sequentialKeys) {
                controller.setSequentialPrint(inAssembly ? nil : view.sequentialPrint, inAssembly ? [] : view.copyClearances)
            }
            .launchedEffect(logoKeys) { controller.setPlateLogo(view.bedType, view.calibrationLogo) }
            .launchedEffect(selectionBoxKeys) { controller.setSelectionBox(view.selectionCoordinates, view.gizmoRunning) }
            .launchedEffect(labelled) { controller.setLabelled(Set(labelled)) }
    }

    private func viewSetters(_ content: some View, _ controller: PlateViewController) -> some View {
        let surface = remembered.surface
        let colors = theme.colors
        let density = Float(displayScale)
        let cameraKeys = effectKeys(view.freeCamera, view.zoomToFingers)
        let appearanceKeys = effectKeys(colors.canvas, colors.isDark, density)
        return content
            .launchedEffect(view.graphics.fpsCap) { surface.fpsCap = view.graphics.fpsCap }
            .launchedEffect(cameraKeys) {
                controller.freeCamera = view.freeCamera
                controller.zoomToFingers = view.zoomToFingers
            }
            .launchedEffect(appearanceKeys) { controller.setAppearance(colors.canvas, colors.isDark, density) }
    }

    /// The plate's files, read off the main thread, and what the controller is handed of them.
    private func plateLoads(_ content: some View, _ controller: PlateViewController) -> some View {
        let bedKeys = effectKeys(view.plate, view.smoothNormals)
        let bedIdentity: ObjectIdentifier? = bed.map { ObjectIdentifier($0) }
        let platesKeys = effectKeys(view.plateOrigins, view.currentPlate, view.plateNames, view.plateImexModes)
        let layerIdentity: ObjectIdentifier? = view.layer.map { ObjectIdentifier($0) }
        let hotendPath = view.plate?.hotendModel
        let markerKeys = effectKeys(hotend.map { ObjectIdentifier($0) }, view.toolMarker, view.imexMarkers, view.toolMarkerAxis)
        return content
            // produceState(null, plate, smoothNormals) { … }
            .launchedTask(bedKeys) {
                let loaded = await loadBed(view.plate, view.smoothNormals)
                if Task.isCancelled { return }
                bed = loaded
            }
            .launchedEffect(bedIdentity) { controller.setBed(bed) }
            .launchedEffect(platesKeys) {
                controller.setPlates(view.plateOrigins, view.currentPlate, view.followCurrentPlate, view.plateNames, view.plateImexModes)
            }
            .launchedEffect(layerIdentity) { controller.setLayer(view.layer) }
            // Marker::init(): the hotend of the printer, read once for the plate.
            .launchedTask(hotendPath) {
                let loaded = await loadHotend(hotendPath)
                if Task.isCancelled { return }
                hotend = loaded
            }
            .launchedEffect(markerKeys) {
                controller.setToolMarker(
                    hotend,
                    view.toolMarker.map { Vec3(x: $0.x, y: $0.y, z: $0.z) },
                    view.imexMarkers,
                    view.toolMarkerAxis.map { Vec3(x: $0.x, y: $0.y, z: $0.z) }
                )
            }
    }

    /// The scene's volumes, read off the main thread.
    private func sceneLoads(_ content: some View, _ controller: PlateViewController) -> some View {
        let shellMeshes = remembered.shellMeshes
        let color = self.color
        let inAssembly = self.inAssembly
        let shellKeys = effectKeys(view.shells, color, view.filamentColors, view.smoothNormals)
        let towerKeys = effectKeys(view.wipeTower, view.filamentColors, view.builtWipeTower, towerOrigin, view.smoothNormals, inAssembly)
        let sceneInput = self.sceneInput
        return content
            .launchedTask(shellKeys) {
                let loaded = await loadShells(view.shells, view.filamentColors, color, view.smoothNormals, shellMeshes)
                if Task.isCancelled { return }
                controller.setShells(loaded)
            }
            .launchedTask(towerKeys) {
                // GLCanvas3D::reload_scene(): the assembly view loads no wipe tower.
                let tower = await loadWipeTower(inAssembly ? nil : view.wipeTower, view.filamentColors, view.builtWipeTower, towerOrigin, view.smoothNormals)
                if Task.isCancelled { return }
                controller.setWipeTower(tower)
            }
            // GLCanvas3D::reload_scene() for every change of what the scene shows. A reload under way is let
            // finish rather than dropped for a newer one, as a painting tool's stroke changes the painted
            // meshes at every touch: the newest change waiting loads next, the ones between are skipped.
            .launchedEffect(sceneInput) { remembered.sceneInput.update { $0 = sceneInput } }
            .task { await reloadScene(controller) }
    }

    /// LaunchedEffect(controller) { snapshotFlow { sceneInput.value }.conflate().collect { … } }: a
    /// StateFlow hands a slow observer its newest value alone.
    ///
    /// iOS: the view may disappear, which ends the task, and appear again with
    /// the scene the controller has, which is not loaded anew.
    private func reloadScene(_ controller: PlateViewController) async {
        let remembered = self.remembered
        var trees: Task<Void, Never>?
        defer { trees?.cancel() }
        var appeared = true
        for await value in remembered.sceneInput.values() {
            guard let input = value else { continue }
            let loaded: [SceneObject]
            if appeared, let scene = remembered.scene, scene.input == input {
                loaded = scene.objects
            } else {
                loaded = await loadSceneObjects(input, remembered.meshes)
                if Task.isCancelled { return }
                controller.setObjects(loaded, input.inAssembly, source: input.objects)
                remembered.scene = (input: input, objects: loaded)
            }
            appeared = false
            // The trees a tap finds large meshes' triangles with are built now, not on the tap;
            // a newer scene's take their place.
            trees?.cancel()
            trees = Task { await buildTrees(loaded) }
        }
    }

    /// The cut's meshes and the sections' cuts, read off the main thread.
    private func cutLoads(_ content: some View, _ controller: PlateViewController) -> some View {
        let contourPath = view.cut?.contour
        let sectionOfCut = view.cut?.section
        let cutKeys = effectKeys(contourPath, sectionOfCut)
        let sectionPath = self.sectionPath
        let textureViewPath = self.textureViewPath
        let canvasCutPath = self.canvasCutPath
        let paintCutPath = self.paintCutPath
        let dovetailPaths = self.dovetailPaths
        let dovetailKeys = effectKeys(dovetailPaths, view.smoothNormals)
        let connectorMeshPaths = self.connectorMeshPaths
        let connectorKeys = effectKeys(connectorMeshPaths, view.smoothNormals)
        let smoothNormals = view.smoothNormals
        return content
            .launchedTask(textureViewPath) {
                let loaded = await loadTextureView(textureViewPath)
                if Task.isCancelled { return }
                controller.setTextureViewFile(loaded)
            }
            // GLGizmoCut3D: the outline and the section of the plane, which the
            // engine writes for every position of it.
            .launchedTask(cutKeys) {
                let contour = await loadCorners(contourPath)
                let section = await loadCorners(sectionOfCut)
                if Task.isCancelled { return }
                controller.setCutMeshes(contour, section)
            }
            .launchedTask(sectionPath) {
                let loaded = await loadCorners(sectionPath)
                if Task.isCancelled { return }
                controller.setAssemblySection(loaded)
            }
            .launchedTask(canvasCutPath) {
                let loaded = await loadCorners(canvasCutPath)
                if Task.isCancelled { return }
                controller.setCanvasSectionCut(loaded)
            }
            .launchedTask(paintCutPath) {
                let loaded = await loadCorners(paintCutPath)
                if Task.isCancelled { return }
                controller.setPaintSectionCut(loaded)
            }
            .launchedTask(dovetailKeys) {
                let loaded = await loadMeshes(dovetailPaths, smoothNormals)
                if Task.isCancelled { return }
                controller.setCutPartMeshes(loaded)
            }
            .launchedTask(connectorKeys) {
                let loaded = await loadMeshes(connectorMeshPaths, smoothNormals)
                if Task.isCancelled { return }
                controller.setCutConnectorMeshes(loaded)
            }
    }

    /// collectAsState() of the controller's flows.
    private func collections(_ content: some View, _ controller: PlateViewController) -> some View {
        content
            .task {
                for await value in controller.labelPlacements.values() { labelPlacements = value }
            }
            .task {
                for await value in controller.measureDimensions.values() { measureDimensions = value }
            }
            .task {
                for await value in controller.fps.values() { fps = value }
            }
    }

    /// The SideEffect blocks, in their order, which SurfaceHost runs after every update.
    /// [navigatorSquare] and [layerBar] are read in the body, as Kotlin reads them in the composition.
    private func sideEffects(_ controller: PlateViewController, _ navigatorSquare: CGRect?, _ layerBar: CGRect?) {
        controller.printsByObject = view.printsByObject
        controller.onPerspectiveChange = view.onPerspectiveChange

        // LocalHapticFeedback's performHapticFeedback(HapticFeedbackType.LongPress).
        let longPressHaptic = { [weak surface = remembered.surface] in
            guard let surface else { return }
            UIImpactFeedbackGenerator(style: .medium, view: surface).impactOccurred()
        }
        controller.setCenterOfMass(remembered.sceneMasses(view.centerOfMass, view.objects), view.gcodeCenterOfMass)
        controller.setImexGhosts(remembered.sceneGhosts(view.imexGhosts, view.objects))
        controller.setExclusion(view.exclusion)
        controller.onImexGhostTap = view.onImexGhostTap
        controller.onSelectObject = view.onSelectObject
        controller.onSelectVolume = view.onSelectVolume
        controller.onDoubleTapVolume = view.onDoubleTapVolume
        controller.onDoubleTap = view.onDoubleTap
        controller.selectionMode = view.selectionMode
        controller.onToggleObject = view.onToggleObject
        controller.onAddObjects = view.onAddObjects
        controller.onSelectPlate = view.onSelectPlate
        controller.onPlaceObject = view.onPlaceObject
        controller.onPlaceObjects = view.onPlaceObjects
        controller.onMoveWipeTower = view.onMoveWipeTower
        let onPaint = view.onPaint
        controller.onPaint = { rays, starts in
            onPaint(
                rays.map { ray in
                    let direction = ray.b - ray.a
                    return PaintRay(origin: Vector3(x: ray.a.x, y: ray.a.y, z: ray.a.z), direction: Vector3(x: direction.x, y: direction.y, z: direction.z))
                },
                starts
            )
        }
        controller.onPaintEnd = view.onPaintEnd
        controller.onTextureAdjust = view.onTextureAdjust
        controller.setTextureAdjust(view.textureAdjust)
        controller.setTextureView(view.textureView)
        let onCutPlane = view.onCutPlane
        controller.onCutPlane = { plane, finished in onCutPlane(Transform3(columns: plane.elements()), finished) }
        controller.onFlipCutPlane = view.onFlipCutPlane
        controller.onCutConnector = view.onCutConnector
        let onCutPart = view.onCutPart
        controller.onCutPart = { ray in
            longPressHaptic()
            let direction = ray.b - ray.a
            onCutPart(Vector3(x: ray.a.x, y: ray.a.y, z: ray.a.z), Vector3(x: direction.x, y: direction.y, z: direction.z))
        }
        controller.onCutLine = view.onCutLine
        let onTextDragged = view.onTextDragged
        controller.onTextDragged = { volume in onTextDragged(Transform3(columns: volume.elements())) }
        controller.onTextTurned = view.onTextTurned
        controller.setTextDrag(view.textDrag)
        controller.onMeasure = view.onMeasure
        controller.setMeasure(view.measure, measuredIndexes)
        let onBrimEars = view.onBrimEars
        controller.onBrimEars = { touch in
            if case .delete = touch { longPressHaptic() }
            onBrimEars(touch)
        }
        controller.setBrimEars(view.brimEars, brimEarsIndex)
        controller.onMeshBooleanPick = view.onMeshBooleanPick
        controller.setMeshBoolean(view.meshBoolean, meshBooleanIndex)
        controller.setMoveFrame(view.moveFrame)
        controller.onPixelSize = view.onPixelSize
        controller.setCut(view.cut, cutIndex)
        controller.setPainting(view.painting != nil)
        controller.setPaintCursor(view.painting?.cursor)
        controller.setVerticalOnly(view.painting?.verticalOnly == true)
        controller.setHorizontalOnly(view.painting?.horizontalOnly == true)
        // GLGizmoFdmSupports::on_opening() turns the slope on; the painting's
        // highlight angle sets it (-cos of m_highlight_by_angle_threshold_deg).
        controller.setSlope(view.painting.flatMap { $0.kind == .supports ? Float(-cos($0.overhangAngle * (Double.pi / 180))) : nil })
        let onOpenObjectMenu = view.onOpenObjectMenu
        controller.onOpenObjectMenu = { index, x, y in
            longPressHaptic()
            onOpenObjectMenu(index, CGPoint(x: CGFloat(x), y: CGFloat(y)))
        }
        controller.onOpenPlateMenu = view.onOpenPlateMenu.map { open in
            { x, y, plate in
                longPressHaptic()
                open(CGPoint(x: CGFloat(x), y: CGFloat(y)), plate)
            }
        }
        controller.onAssemblySelection = view.onAssemblySelection
        controller.onPlaceInAssembly = view.onPlaceInAssembly
        controller.onPlaceVolume = view.onPlaceVolume
        controller.onAssemblySection = view.onAssemblySection
        controller.onSectionAim = view.onSectionAim
        controller.setAssembly(view.assembly)
        controller.setCanvasSection(view.canvasSection)
        controller.setSelection(view.selectedObject)
        controller.setSelected(view.selectedObjects)
        controller.setGizmo(view.gizmo)
        controller.setFlatteningPlanes(view.flatteningPlanes)
        controller.setEditable(view.editable)
        controller.setSelectedVolume(view.selectedVolume)
        controller.setHighlightedVolumes(view.highlightedVolumes)
        controller.volumeSphere = view.selectedVolumeSphere
        controller.groupUniformScale = view.groupUniformScale
        controller.onGroupSphere = view.onGroupSphere
        controller.volumeScale = view.selectedVolumeScale
        controller.onPaintSection = view.onPaintSection
        controller.setPaintSection(view.painting?.section ?? view.brimEars?.section)
        controller.settleVolume(view.editable, view.objects)

        // The 3D navigator, which the view draws and takes the touches of where the page placed it.
        let navigatorInput = remembered.navigatorInput
        controller.setLayerEditing(inAssembly ? nil : view.layerEditing, layerEditingIndexes, layerBar)
        // NavigatorInput works in the view's pixels, as the touches come.
        navigatorInput.square = navigatorSquare.map { scaled($0, displayScale) }
        navigatorInput.density = Float(displayScale)
        navigatorInput.touchSlop = Float(ViewConfiguration.touchSlop * displayScale)
    }
}

/// What the composable remembers: the surface with its controller, the meshes
/// read for the scene and for the shells, and the navigator's input. @State
/// keeps the first of the holders its initial value makes, so they are made
/// on first use, by that one.
@MainActor
private final class Remembered {
    private let samples: Int

    init(samples: Int) {
        self.samples = samples
    }

    /// remember { PlateSurfaceView(context, antialiasingSamples) }
    private(set) lazy var surface = PlateSurfaceView(samples: samples)

    var controller: PlateViewController { surface.controller }

    /// remember { MeshCache(hulls = true) }
    private(set) lazy var meshes = MeshCache(hulls: true)
    /// iOS: Kotlin's has the hulls too, which take qhull seconds and which nobody asks a shell for.
    private(set) lazy var shellMeshes = MeshCache(drawn: true)

    /// remember(controller) { NavigatorInput(controller) }
    private(set) lazy var navigatorInput = NavigatorInput(controller: controller)

    /// rememberUpdatedState(SceneInput(…)): what the scene shows, null until the view appears.
    let sceneInput = StateFlow<SceneInput?>(nil)
    /// The scene the controller has, and what it was loaded from.
    var scene: (input: SceneInput, objects: [SceneObject])?

    private var ghostsOf: (ghosts: ImexGhosts, objects: [PlateObject])?
    private var ghostsMade: SceneImexGhosts?

    /// The copies of the current plate the ghosts are of, numbered as the scene numbers the copies.
    ///
    /// iOS: remember(imexGhosts, objects) { … }, as sceneMasses is remember(centerOfMass, objects) { … }.
    func sceneGhosts(_ imexGhosts: ImexGhosts?, _ objects: [PlateObject]) -> SceneImexGhosts? {
        guard let ghosts = imexGhosts else {
            ghostsOf = nil
            ghostsMade = nil
            return nil
        }
        if let of = ghostsOf, of.ghosts == ghosts, of.objects == objects { return ghostsMade }
        var index = 0
        var copies = Set<Int>()
        for plateObject in objects {
            for instance in plateObject.instances.indices {
                if ghosts.copies.contains(PlateInstanceId(mesh: plateObject.mesh, instance: instance)) { copies.insert(index) }
                index += 1
            }
        }
        ghostsOf = (ghosts: ghosts, objects: objects)
        ghostsMade = SceneImexGhosts(
            heads: ghosts.heads.map { head in
                SceneImexGhostHead(
                    head: head.head,
                    transform: Affine3(head.transform.columns),
                    color: ghosts.colors[head.head] ?? ColorRgba(red: 0, green: 0, blue: 0, alpha: 0.55)
                )
            },
            copies: copies
        )
        return ghostsMade
    }

    private var massesOf: (view: CenterOfMassView, objects: [PlateObject])?
    private var massesMade: [SceneCopyMass]?

    /// The copies the center of mass markers weigh, numbered as the scene numbers the copies:
    /// the object's own mesh, which stands at the copy's transformation, and its model parts.
    func sceneMasses(_ centerOfMass: CenterOfMassView?, _ objects: [PlateObject]) -> [SceneCopyMass]? {
        guard let view = centerOfMass else {
            massesOf = nil
            massesMade = nil
            return nil
        }
        if let of = massesOf, of.view == view, of.objects == objects { return massesMade }
        var index = 0
        var masses: [SceneCopyMass] = []
        for plateObject in objects {
            let parts = plateObject.parts.filter { $0.type == .part }.map { $0.mesh.value }
            for (instanceIndex, instance) in plateObject.instances.enumerated() {
                let copyIndex = index
                index += 1
                guard let mass = view.objects[plateObject.mesh] else { continue }
                let own = instance.inspection.mesh.value
                masses.append(
                    SceneCopyMass(
                        index: copyIndex,
                        objectKey: own,
                        partKeys: Set([own] + parts),
                        mass: mass,
                        plate: view.plates[PlateInstanceId(mesh: plateObject.mesh, instance: instanceIndex)]
                    )
                )
            }
        }
        massesOf = (view: view, objects: objects)
        massesMade = masses
        return masses
    }
}

/// What the scene's reload takes; equal inputs load the same scene.
private struct SceneInput: Equatable, Sendable {
    let objects: [PlateObject]
    let color: ColorRgba
    let filamentColors: [ColorRgba]
    let wireframes: Set<ScenePath>
    let paintedByTool: ScenePath?
    let modelPartsOnly: ScenePath?
    let smoothNormals: Bool
    let inAssembly: Bool
    let hiddenCopies: Set<PlateInstanceId>
}

/// AndroidView(factory = { surface }), with the composable's effects that run
/// as Compose applies a composition: updateUIView runs after every update of
/// the view, as SideEffect after every composition, and the DisposableEffects
/// are set up with the view and disposed of with it (dismantleUIView).
private struct SurfaceHost: UIViewRepresentable {
    let surface: PlateSurfaceView
    let camera: PlateViewCamera?
    let sideEffects: () -> Void

    final class Coordinator {
        /// DisposableEffect(camera, controller): the camera the controller was given to.
        var camera: PlateViewCamera?
        /// DisposableEffect(lifecycle): the observer's registrations.
        var lifecycle: [NSObjectProtocol] = []
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> PlateSurfaceView {
        // DisposableEffect(lifecycle), before the surface enters a window and its GL thread starts.
        observeLifecycle(context.coordinator)
        return surface
    }

    func updateUIView(_ surface: PlateSurfaceView, context: Context) {
        // DisposableEffect(camera, controller) {
        //     camera?.takeRestoredState()?.let(controller::restoreCameraState); camera?.controller = controller; onDispose { … }
        // }
        let coordinator = context.coordinator
        if coordinator.camera !== camera {
            if let old = coordinator.camera, old.controller === surface.controller { old.controller = nil }
            coordinator.camera = camera
            // iOS: a view made anew comes before the one it replaces goes
            // (dismantleUIView), which still holds the camera: it saves it now.
            if let camera, let held = camera.controller, held !== surface.controller { camera.save() }
            if let state = camera?.takeRestoredState() { surface.controller.restoreCameraState(state) }
            camera?.controller = surface.controller
        }
        sideEffects()
    }

    /// DisposableEffect(lifecycle)'s LifecycleEventObserver: the app becoming
    /// active is Android's ON_RESUME, and its resigning ON_PAUSE, which UIKit
    /// posts on the main thread before the app leaves the foreground, so the
    /// paused surface has finished its frame by then. Kotlin resumes a surface
    /// whose lifecycle is already resumed, and leaves one that is not as it is;
    /// iOS pauses that one, as a GL call in the background ends the app.
    private func observeLifecycle(_ coordinator: Coordinator) {
        let center = NotificationCenter.default
        coordinator.lifecycle = [
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak surface = self.surface] _ in
                MainActor.assumeIsolated { surface?.onResume() }
            },
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak surface = self.surface] _ in
                MainActor.assumeIsolated { surface?.onPause() }
            },
        ]
        if UIApplication.shared.applicationState == .active {
            surface.onResume()
        } else {
            surface.onPause()
        }
    }

    static func dismantleUIView(_ surface: PlateSurfaceView, coordinator: Coordinator) {
        // onDispose { lifecycle.removeObserver(observer); surface.onPause() }
        for registration in coordinator.lifecycle { NotificationCenter.default.removeObserver(registration) }
        coordinator.lifecycle = []
        surface.onPause()
        // onDispose { if (camera?.controller === controller) camera.controller = null }
        if let camera = coordinator.camera, camera.controller === surface.controller {
            // iOS: the camera keeps the view for the view made next with it (PlateViewCamera.save()).
            camera.save()
            camera.controller = nil
        }
    }
}

/// The Box over the surface: its semantics, pointerInput(surface) { detectPlateGestures(…) }
/// and pointerInput(surface) { observeMouse(…) }.
private struct GestureHost: UIViewRepresentable {
    let surface: PlateSurfaceView
    let navigatorInput: NavigatorInput
    let contentDescription: String
    let onPress: () -> Void
    let onToolWheel: (ToolWheel) -> Bool

    /// rememberUpdatedState(onPress) and rememberUpdatedState(onToolWheel):
    /// what the gestures, made once, call of the view as it is now.
    final class Coordinator {
        var press: () -> Void
        var toolWheel: (ToolWheel) -> Bool

        init(press: @escaping () -> Void, toolWheel: @escaping (ToolWheel) -> Bool) {
            self.press = press
            self.toolWheel = toolWheel
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(press: onPress, toolWheel: onToolWheel)
    }

    func makeUIView(context: Context) -> PlateTouchView {
        // LocalViewConfiguration and LocalDensity, as the gestures start.
        let density = context.environment.displayScale
        let touchSlop = Float(ViewConfiguration.touchSlop * density)
        let updated = context.coordinator
        let gestures = PlateGestures(
            surface.controller,
            navigatorInput,
            touchSlop,
            ViewConfiguration.doubleTapTimeoutMillis,
            ViewConfiguration.longPressTimeoutMillis,
            Float(gestureEdge * density)
        ) { updated.press() }
        let mouse = MouseObserver(surface.controller, touchSlop) { updated.toolWheel($0) }
        return PlateTouchView(gestures, mouse, surface)
    }

    func updateUIView(_ view: PlateTouchView, context: Context) {
        // semantics { this.contentDescription = contentDescription }
        view.accessibilityLabel = contentDescription
        context.coordinator.press = onPress
        context.coordinator.toolWheel = onToolWheel
    }
}

/// The keys of an effect, compared as Compose compares them; an object by its identity.
private func effectKeys(_ keys: AnyHashable?...) -> [AnyHashable?] {
    keys
}

extension View {
    /// LaunchedEffect(key) { action() } of a plain setter: it runs once the
    /// view appears and again whenever [key] changes, but not when the view
    /// merely appears again, as an effect runs once for its keys while its
    /// composition lasts.
    fileprivate func launchedEffect<Key: Equatable>(_ key: Key, _ action: @escaping () -> Void) -> some View {
        modifier(LaunchedEffect(key: key, action: action))
    }

    /// LaunchedEffect(key) { … } that suspends: .task(id: key), which is
    /// cancelled when [key] changes or the view goes, and which, once it has
    /// finished for its key, does not run again when the view appears again.
    fileprivate func launchedTask<Key: Equatable>(_ key: Key, _ action: @escaping @MainActor () async -> Void) -> some View {
        modifier(LaunchedTask(key: key, action: action))
    }
}

private struct LaunchedEffect<Key: Equatable>: ViewModifier {
    let key: Key
    let action: () -> Void
    /// The key the action last ran for: none before it ran.
    @State private var ranFor: [Key] = []

    func body(content: Content) -> some View {
        content
            .onAppear { run() }
            .onChange(of: key) { run() }
    }

    private func run() {
        if !ranFor.isEmpty && ranFor[0] == key { return }
        ranFor = [key]
        action()
    }
}

private struct LaunchedTask<Key: Equatable>: ViewModifier {
    let key: Key
    let action: @MainActor () async -> Void
    /// The key the task last finished for: none before it finished.
    @State private var finishedFor: [Key] = []

    func body(content: Content) -> some View {
        content.task(id: key) {
            if !finishedFor.isEmpty && finishedFor[0] == key { return }
            await action()
            if !Task.isCancelled { finishedFor = [key] }
        }
    }
}

private func scaled(_ rect: CGRect, _ scale: CGFloat) -> CGRect {
    CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
}

/// produceState { value = plate?.let { withContext(Dispatchers.IO) { runCatching { SceneLoader.loadBed(…) }.getOrNull() } } }
@concurrent
private func loadBed(_ plate: PlateDescription?, _ smoothNormals: Bool) async -> SceneBed? {
    guard let plate else { return nil }
    return try? SceneLoader.loadBed(plate, smoothNormals)
}

@concurrent
private func loadHotend(_ path: ScenePath?) async -> MeshData? {
    guard let path else { return nil }
    return try? MeshFiles.read(URL(filePath: path.value))
}

@concurrent
private func loadShells(_ shells: PlateShells?, _ filamentColors: [ColorRgba], _ color: ColorRgba, _ smoothNormals: Bool, _ shellMeshes: MeshCache) async -> [SceneObject] {
    shellMeshes.smoothNormals = smoothNormals
    shellMeshes.retain(shells.map(ShellLoader.meshKeys) ?? [])
    return shells.flatMap { try? ShellLoader.load($0, filamentColors, color, shellMeshes) } ?? []
}

@concurrent
private func loadWipeTower(_ wipeTower: WipeTower?, _ filamentColors: [ColorRgba], _ builtWipeTower: ScenePath?, _ towerOrigin: Point2, _ smoothNormals: Bool) async -> [SceneObject] {
    // Kotlin catches nothing here, so a failure would end the app; the box it builds never fails.
    wipeTower.map { try! SceneLoader.loadWipeTower($0, filamentColors, builtWipeTower, towerOrigin, smoothNormals) } ?? []
}

/// GLCanvas3D::reload_scene(): the volumes of every copy of the plate's objects, with their parts and paint.
@concurrent
private func loadSceneObjects(_ input: SceneInput, _ meshes: MeshCache) async -> [SceneObject] {
    let objects = input.objects
    let color = input.color
    let filamentColors = input.filamentColors
    let wireframes = input.wireframes
    let paintedByTool = input.paintedByTool
    let modelPartsOnly = input.modelPartsOnly
    let smoothNormals = input.smoothNormals
    let inAssembly = input.inAssembly
    let hiddenCopies = input.hiddenCopies
    meshes.smoothNormals = smoothNormals
    meshes.retain(
        Set(
            objects.flatMap { plateObject in
                [plateObject.mesh.value] +
                    plateObject.parts.map { part in part.mesh.value } +
                    plateObject.paintedMeshes.map { painted in painted.mesh.value }
            }
        )
    )
    // The scene draws every copy of every object, numbered in the
    // plate's order, as the app's selection counts them.
    var index = 0
    return objects.flatMap { plateObject in
        plateObject.instances.enumerated().flatMap { instanceIndex, instance -> [SceneObject] in
            // The copy itself is picked and moved; its parts carry its
            // own index, so they are picked and moved with it.
            let copyIndex = index
            index += 1
            // GLVolumeCollection::update_colors_by_extruder(): every
            // volume is drawn in the colour of the filament it prints
            // with; a part without one of its own takes its object's.
            let objectColor = filamentColors.getOrNull(plateObject.extruderNumber - 1) ?? color
            // GLGizmoPainterBase: a painting tool of another kind than
            // colour draws the model parts of its object itself, the
            // facets it has not painted in the neutral colour.
            let byTool = plateObject.mesh == paintedByTool
            // GLCanvas3D::reload_scene(): the volumes of the belt purge prism are translucent.
            let prism = plateObject.settings.beltPurgeTowerObject
            let copy = (try? SceneLoader.loadObject(copyIndex, plateObject, instance, objectColor, meshes))
                .map { prism ? $0.asBeltPurgeTower() : $0 }
                .map { $0.withWireframe(wireframes.contains(instance.inspection.mesh)) }
                .map { byTool ? $0.paintedByTool(GizmoColors.neutral) : $0 }
            let shownParts = plateObject.mesh == modelPartsOnly ? plateObject.parts.filter { $0.type == .part } : plateObject.parts
            let parts: [(first: ObjectPart, second: SceneObject)] = shownParts.compactMap { part in
                let extruder = part.settings.extruderNumber > 0 ? part.settings.extruderNumber : plateObject.extruderNumber
                let partColor = filamentColors.getOrNull(extruder - 1) ?? color
                return (try? SceneLoader.loadPart(copyIndex, part, instance, partColor, meshes))
                    .map { prism ? $0.asBeltPurgeTower() : $0 }
                    .map { $0.withWireframe(wireframes.contains(part.mesh)) }
                    .map { byTool && part.type == .part ? $0.paintedByTool(GizmoColors.neutral) : $0 }
                    .map { (first: part, second: $0) }
            }
            // The colours the object is painted with, over its surface, or
            // the paint of the open painting tool of another kind.
            let painted: [(first: ObjectPart?, second: SceneObject)] = plateObject.paintedMeshes.compactMap { mesh in
                let paint = switch mesh.kind {
                // A colour of its own: the texture tool's preview of a mix no slot has yet.
                case .color: mesh.color.flatMap(parseFilamentColor) ?? filamentColors.getOrNull(mesh.state - 1) ?? color
                case .textureDisplacement: GizmoColors.textureDisplacement
                default: mesh.state == PaintState.blocker ? GizmoColors.blockers : GizmoColors.enforcers
                }
                // The paint of a part lies on the part, where it stands in the object.
                let part = plateObject.parts.getOrNull(mesh.volume - 1)
                return (try? SceneLoader.loadPaintedMesh(copyIndex, mesh, instance, paint, meshes, part))
                    .map { byTool ? $0.paintedByTool(paint) : $0 }
                    .map { (first: part, second: $0) }
            }
            if !inAssembly {
                return [copy].compactMap { $0 } + parts.map(\.second) + painted.map(\.second)
            }
            // GLCanvas3D::reload_scene() for the assembly view: the
            // copy's model parts alone, where it stands in the assembly.
            let frame: Transform3? = if case .importedModel(let model) = plateObject { model.frame } else { nil }
            let placement = AssemblyPlacement(instance: instance, ownVolume: frame ?? Transform3.identity)
            let hidden = hiddenCopies.contains(PlateInstanceId(mesh: plateObject.mesh, instance: instanceIndex))
            // GLVolume::render(): a hidden volume under paint keeps the paint's colours.
            let faint = hidden && !painted.isEmpty
            return [copy.map { placement.place($0, hidden: hidden && !faint, faint: faint) }].compactMap { $0 } +
                parts.filter { $0.first.type == .part }.map { placement.place($0.second, $0.first.placement, hidden: hidden) } +
                painted.map { placement.place($0.second, $0.first?.placement, faint: hidden) }
        }
    }
}

/// launch(Dispatchers.Default) { loaded.forEach { ensureActive(); it.mesh.tree } }
@concurrent
private func buildTrees(_ objects: [SceneObject]) async {
    for object in objects {
        if Task.isCancelled { return }
        _ = object.mesh.tree
    }
}

@concurrent
private func loadTextureView(_ path: ScenePath?) async -> LoadedTextureView? {
    path.flatMap { LoadedTextureView.load($0) }
}

/// MeshFiles.read(…).cornerPositions() of a file, null where it cannot be read.
@concurrent
private func loadCorners(_ path: ScenePath?) async -> [Float]? {
    guard let path else { return nil }
    return try? MeshFiles.read(URL(filePath: path.value)).cornerPositions()
}

/// The meshes of the files that can be read, by file (toMap()).
@concurrent
private func loadMeshes(_ paths: [String], _ smoothNormals: Bool) async -> LinkedHashMap<String, MeshData> {
    LinkedHashMap(paths.compactMap { path in (try? MeshFiles.read(URL(filePath: path), smoothNormals)).map { (path, $0) } })
}

/// GLSelectionRectangle::render(): the rectangle in dashes of the ORCA colour while a finger draws it.
private struct SelectionRectangle: View {
    private let controller: PlateViewController
    private let color: Color
    // collectAsState()
    @State private var rect: CGRect?
    /// LocalDensity: the rectangle is in pixels.
    @Environment(\.displayScale) private var density

    init(_ controller: PlateViewController, _ color: Color) {
        self.controller = controller
        self.color = color
        _rect = State(initialValue: controller.rectangle.value)
    }

    var body: some View {
        Color.clear
            .overlay {
                if let shown = rect {
                    let dash = selectionDash * density
                    let width = selectionLine * density
                    Canvas { context, _ in
                        // Compose draws in pixels, which the rectangle is in.
                        context.scaleBy(x: 1 / density, y: 1 / density)
                        context.stroke(Path(shown), with: .color(color), style: StrokeStyle(lineWidth: width, dash: [dash, dash * 0.75]))
                    }
                }
            }
            .allowsHitTesting(false)
            .task(id: ObjectIdentifier(controller)) {
                for await value in controller.rectangle.values() { rect = value }
            }
    }
}

private let selectionDash: CGFloat = 6
private let selectionLine: CGFloat = 1.5

/// CenterOfMass::render_details(): the picked marker's details in a window
/// beside it, its left edge two marker radii right of the marker and centred
/// on it, kept on the view. ImGui draws it over everything the canvas shows,
/// so it stands over the screen's controls (the layer slider and the buttons
/// the screen lays over the view). That window takes no touch: a finger on it
/// reaches the view, which turns as over empty space, as a drag on the
/// desktop's window moves the view, and a tap on it closes it.
///
/// iOS: Kotlin's Popup is a window of its own, which would stay on the screen
/// here while the workspace shows another page, whose pages stay alive; the
/// page's centerOfMassDetailsHost() shows it over the page instead. A page
/// without one shows it over the view, under its controls. Internal for its test.
struct CenterOfMassDetailsWindow: View {
    private let controller: PlateViewController
    private let content: (CenterOfMassDetails, @escaping () -> Void) -> AnyView
    // collectAsState()
    @State private var shown: CenterOfMassShown?
    @Environment(\.hasCenterOfMassDetailsHost) private var hosted
    /// LocalDensity: the window's place is in pixels.
    @Environment(\.displayScale) private var density

    init(_ controller: PlateViewController, _ content: @escaping (CenterOfMassDetails, @escaping () -> Void) -> AnyView) {
        self.controller = controller
        self.content = content
        _shown = State(initialValue: controller.centerOfMassShown.value)
    }

    var body: some View {
        Color.clear
            .overlay {
                if let details = shown, !hosted { window(details) }
            }
            .anchorPreference(key: CenterOfMassDetailsKey.self, value: .bounds) { bounds in
                hosted ? shown.map { HostedCenterOfMassDetails(bounds: bounds, window: AnyView(window($0))) } : nil
            }
            .allowsHitTesting(false)
            .task(id: ObjectIdentifier(controller)) {
                for await value in controller.centerOfMassShown.values() { shown = value }
            }
    }

    /// The window in a frame of the view's bounds, which it keeps to.
    private func window(_ details: CenterOfMassShown) -> some View {
        let controller = self.controller
        let density = self.density
        return CenterOfMassDetailsPlacement(x: details.x, y: details.y, density: density) {
            content(details.details) { controller.hideCenterOfMass() }
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named(centerOfMassDetailsSpace))
                } action: { frame in
                    controller.centerOfMassDetailsBounds = scaled(frame, density)
                }
        }
        .coordinateSpace(.named(centerOfMassDetailsSpace))
    }
}

/// The PopupPositionProvider of CenterOfMassDetailsWindow(), in pixels as Kotlin's.
private struct CenterOfMassDetailsPlacement: Layout {
    let x: Float
    let y: Float
    let density: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let popup = subviews.first else { return }
        let free = ProposedViewSize(width: bounds.width, height: bounds.height)
        let size = popup.sizeThatFits(free)
        let popupWidth = Int((size.width * density).rounded(.up))
        let popupHeight = Int((size.height * density).rounded(.up))
        let width = Int((bounds.width * density).rounded())
        let height = Int((bounds.height * density).rounded())
        let left = min(max(Double(x).roundToInt(), 0), max(width - popupWidth, 0))
        let top = min(max((Double(y) - Double(popupHeight) / 2).roundToInt(), 0), max(height - popupHeight, 0))
        popup.place(at: CGPoint(x: bounds.minX + CGFloat(left) / density, y: bounds.minY + CGFloat(top) / density), anchor: .topLeading, proposal: free)
    }
}

private let centerOfMassDetailsSpace = "centerOfMassDetails"

/// The details' window a view hands to its page's host, and the view's bounds, which it keeps to.
private struct HostedCenterOfMassDetails {
    let bounds: Anchor<CGRect>
    let window: AnyView
}

private struct CenterOfMassDetailsKey: PreferenceKey {
    static var defaultValue: HostedCenterOfMassDetails? { nil }

    static func reduce(value: inout HostedCenterOfMassDetails?, nextValue: () -> HostedCenterOfMassDetails?) {
        value = value ?? nextValue()
    }
}

extension EnvironmentValues {
    /// An ancestor shows the center of mass details' window (centerOfMassDetailsHost()).
    @Entry fileprivate var hasCenterOfMassDetailsHost = false
}

extension View {
    /// Shows the center of mass details of the [PlateView] in this view over
    /// everything in it. The page gives it to the view that holds its
    /// PlateView and the controls laid over it.
    public func centerOfMassDetailsHost() -> some View {
        environment(\.hasCenterOfMassDetailsHost, true)
            .overlayPreferenceValue(CenterOfMassDetailsKey.self) { hosted in
                if let hosted {
                    GeometryReader { proxy in
                        let bounds = proxy[hosted.bounds]
                        hosted.window
                            .frame(width: bounds.width, height: bounds.height)
                            .offset(x: bounds.minX, y: bounds.minY)
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

/// GLCanvas3D::_render_tooltip() of a grabber being dragged
/// (GLGizmosManager::get_tooltip()): the gizmo's value in a small label above
/// the finger, which would hide one beside it, kept on the view.
private struct GizmoHintLabel: View {
    private let controller: PlateViewController
    // collectAsState()
    @State private var hint: GizmoHint?
    @Environment(\.orcaTheme) private var theme
    /// LocalDensity: the hint's position is in pixels.
    @Environment(\.displayScale) private var density

    init(_ controller: PlateViewController) {
        self.controller = controller
        _hint = State(initialValue: controller.gizmoHint.value)
    }

    var body: some View {
        Color.clear
            .overlay {
                if let shown = hint {
                    HintPlacement(position: shown.position, lift: (Double(gizmoHintLift) * Double(density)).roundToInt(), density: density) {
                        Text(shown.text)
                            .font(theme.typography.body12)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(Double(gizmoHintAlpha)), in: RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            .allowsHitTesting(false)
            .task(id: ObjectIdentifier(controller)) {
                for await value in controller.gizmoHint.values() { hint = value }
            }
    }
}

/// The layout { } of GizmoHintLabel(): as large as the view, with the label
/// measured free of its minimum size and placed, in pixels, centred above the
/// finger by [lift] and kept within the view.
private struct HintPlacement: Layout {
    let position: CGPoint
    let lift: Int
    let density: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // layout(constraints.maxWidth, constraints.maxHeight)
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let placeable = subviews.first else { return }
        // measurable.measure(constraints.copy(minWidth = 0, minHeight = 0)), in whole pixels as Compose measures.
        let free = ProposedViewSize(width: bounds.width, height: bounds.height)
        let size = placeable.sizeThatFits(free)
        let placeableWidth = Int((size.width * density).rounded(.up))
        let placeableHeight = Int((size.height * density).rounded(.up))
        let width = Int((bounds.width * density).rounded())
        let height = Int((bounds.height * density).rounded())
        let x = min(max((Double(position.x) - Double(placeableWidth) / 2).roundToInt(), 0), max(width - placeableWidth, 0))
        let y = min(max((Double(position.y) - Double(lift) - Double(placeableHeight)).roundToInt(), 0), max(height - placeableHeight, 0))
        placeable.place(at: CGPoint(x: bounds.minX + CGFloat(x) / density, y: bounds.minY + CGFloat(y) / density), anchor: .topLeading, proposal: free)
    }
}

/// How far above the finger the gizmo's value shows, and how dark its label is.
private let gizmoHintLift: CGFloat = 56
private let gizmoHintAlpha: Float = 0.75

/// The View menu's commands to the camera of the [PlateView] it is given to:
/// a view of the camera, "Default View", and the canvas's zoom button.
@MainActor
@Observable
public final class PlateViewCamera {
    /// The camera's view the page kept through the activity's recreation, until the view takes it.
    @ObservationIgnored private var restoredState: [Double]?

    // Kotlin's internal primary constructor.
    internal init(_ restoredState: [Double]?) {
        self.restoredState = restoredState
    }

    public convenience init() {
        self.init(nil)
    }

    /// The view's controller while it is shown.
    internal var controller: PlateViewController?

    internal func takeRestoredState() -> [Double]? {
        defer { restoredState = nil }
        return restoredState
    }

    // Kotlin's internal companion object.
    /// The camera's view, kept through the page's saved state as a desktop window keeps it while it is resized.
    ///
    /// iOS: Kotlin's Saver, whose save (it.controller?.savedCameraState() ?: it.restoredState)
    /// rememberSaveable runs as the activity is made anew, and whose restore
    /// gives the camera made anew what it saved. A page here is not made anew
    /// as the device turns, and keeps its camera while a PlateView of it may be
    /// made anew, so the camera saves into itself as its view goes, for the
    /// view made next with it.
    internal func save() {
        restoredState = controller?.savedCameraState() ?? restoredState
    }

    /// Where the page placed the 3D navigator ([PlateNavigator]); null while it shows none.
    internal var navigatorSlot: NavigatorSlot?

    /// Where the page placed the variable layer height bar ([LayerHeightBar]), in the root's pixels; null while it shows none.
    internal var layerBarSlot: CGRect?

    /// GLCanvas3D::select_view()
    public func selectView(_ view: CameraView) {
        controller?.selectView(view)
    }

    /// The View menu's "Default View": the plate view framing the plate.
    public func defaultView() {
        controller?.defaultView()
    }

    /// The zoom button of the canvas toolbar: the plate view framing the selection, or the plate.
    public func zoomToFit() {
        controller?.zoomToFit()
    }

    /// GLCanvas3D::zoom_to_bed(), the Speed Dial's "Fit Bed to View": the plate framed, the view kept.
    public func zoomToBed() {
        controller?.zoomToBed()
    }

    /// GLCanvas3D::zoom_to_selection(): the camera frames the selection as it looks; nothing without one.
    public func zoomToSelection() {
        controller?.zoomToSelection()
    }

    /// Plater::new_project() and load_project(): the view from the front and
    /// above (select_view("topfront")), framing the bed of a new project
    /// (requires_zoom_to_bed) or, [allPlates], every plate of an opened one
    /// (requires_zoom_to_plate = REQUIRES_ZOOM_TO_ALL_PLATE), once the view
    /// has its plates, as the next frame does.
    public func projectView(allPlates: Bool) {
        controller?.requestProjectView(allPlates)
    }

    /// Plater::priv::apply_free_camera_correction() of update_ui_from_settings(),
    /// which the View menu's "Use Perspective View" and "Use Orthogonal View"
    /// run: with "Use free camera" on, the camera stands up again.
    public func applyFreeCameraCorrection() {
        controller?.applyFreeCameraCorrection()
    }

    /// Where a ray through [at] of the view (the copy's volume whose outline
    /// on the screen centres nearest the view's centre without it, as
    /// start_create_volume_without_position() looks) hits the copy [copy]
    /// first, with the surface's normal there; null where it misses.
    public func surfaceHit(_ copy: Int, _ at: CGPoint? = nil) -> SurfaceHit? {
        controller?.surfaceHit(copy, at.map { Float($0.x) }, at.map { Float($0.y) }).map { hit in
            SurfaceHit(
                position: Vector3(x: hit.first.x, y: hit.first.y, z: hit.first.z),
                normal: Vector3(x: hit.second.x, y: hit.second.y, z: hit.second.z)
            )
        }
    }

    /// CameraUtils::get_z0_position(): where a ray through [at] of the view, or through its centre, meets the bed.
    public func bedPoint(_ at: CGPoint? = nil) -> Point2? {
        controller?.bedPoint(at.map { Float($0.x) }, at.map { Float($0.y) })
    }

    /// Where the camera stands, where it looks and whether in perspective (Camera::get_position(), get_dir_forward()).
    public func eye() -> CameraEye? {
        controller?.eye()
    }

    /// Camera::get_view_matrix(), get_projection_matrix() and get_viewport() as
    /// the view drew its last frame, the matrices column-major; the viewport's
    /// pixels are the view's own, from its top left.
    public func matrices() -> TextureCamera? {
        controller?.matrices()
    }

    /// GLCanvas3D::_update_camera_zoom(1.0) of 'I', or (-1.0) of 'O'.
    public func zoomStep(_ zoomIn: Bool) {
        controller?.zoomStep(zoomIn ? 1.0 : -1.0)
    }

    /// The arrow keys (TranslationProcessor): the selection moves by [x] and
    /// [y] steps of 10 mm, 1 mm when [fine], along the camera's axes with
    /// [cameraSpace]; false when nothing moves.
    public func moveSelection(_ x: Int, _ y: Int, _ fine: Bool, _ cameraSpace: Bool) -> Bool {
        controller?.keyMove(x, y, fine, cameraSpace) == true
    }

    /// Page Up and Page Down: the selection turns by 45° about Z; false when nothing turns.
    public func rotateSelection(_ counterclockwise: Bool) -> Bool {
        controller?.keyRotate(counterclockwise) == true
    }

    /// The arrow or page key let go: what the keys did is placed (do_move(), do_rotate()).
    public func endKeyManipulation() {
        controller?.endKeyManipulation()
    }
}

/// A [PlateViewCamera] for as long as the page is shown, its view kept when a turn or a resized window builds the page anew.
///
/// iOS: SwiftUI remembers it in the page's state,
/// `@State private var viewCamera = rememberPlateViewCamera()`, through which
/// a PlateView made anew keeps the view of the one before ([PlateViewCamera.save]):
/// the page is not built anew as the device turns, which rememberSaveable is for.
@MainActor
public func rememberPlateViewCamera() -> PlateViewCamera {
    PlateViewCamera()
}

extension CameraView {
    /// Camera::select_view()'s auto_type(): the side views are orthographic, the others in perspective.
    ///
    /// iOS: internal, as PlateViewController's file uses it.
    var prefersPerspective: Bool {
        self == .iso || self == .topFront || self == .plate
    }
}

/// ImGui::SetNextWindowBgAlpha(0.35f) of the FPS overlay.
private let fpsBackgroundAlpha: Float = 0.35

/// The Preferences' graphics (the Graphics tab): [fxaa] (opengl_fxaa_enabled),
/// [fpsCap] (opengl_fps_cap, 0 for none) and [fpsOverlay]
/// (opengl_show_fps_overlay), which the page places at [fpsAlignment] with
/// [fpsPadding], clear of its own controls.
public struct PlateGraphics: Hashable, Sendable {
    public var fxaa: Bool
    public var fpsCap: Int
    public var fpsOverlay: Bool
    public var fpsAlignment: Alignment
    public var fpsPadding: EdgeInsets

    public init(
        fxaa: Bool = false,
        fpsCap: Int = 0,
        fpsOverlay: Bool = false,
        fpsAlignment: Alignment = .topTrailing,
        fpsPadding: EdgeInsets = EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
    ) {
        self.fxaa = fxaa
        self.fpsCap = fpsCap
        self.fpsOverlay = fpsOverlay
        self.fpsAlignment = fpsAlignment
        self.fpsPadding = fpsPadding
    }

    // SwiftUI's Alignment and EdgeInsets are Equatable alone: the hash leaves the alignment out.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(fxaa)
        hasher.combine(fpsCap)
        hasher.combine(fpsOverlay)
        hasher.combine(fpsPadding.top)
        hasher.combine(fpsPadding.leading)
        hasher.combine(fpsPadding.bottom)
        hasher.combine(fpsPadding.trailing)
    }
}

/// Gestures that start this close to the start edge are left to the app's drawer and the system.
private let gestureEdge: CGFloat = 20

/// Android's ViewConfiguration, which LocalViewConfiguration gives the
/// composable: the touch slop (8 dp, here points), the double tap timeout and
/// the long press timeout. iOS's own long press takes 0.5 s; the view keeps
/// Android's 400 ms.
private enum ViewConfiguration {
    static let touchSlop: CGFloat = 8
    static let doubleTapTimeoutMillis: Int64 = 300
    static let longPressTimeoutMillis: Int64 = 400
}

/// A finger in an event, as Compose's PointerInputChange: where it is in the
/// view's pixels, whether it is down, whether it went down with this event,
/// when the event came, in milliseconds of uptime, and what kind of pointer it is.
private struct PointerChange {
    let id: ObjectIdentifier
    let position: CGPoint
    let pressed: Bool
    let changedToDown: Bool
    let uptimeMillis: Int64
    let type: PointerType
}

/// Compose's PointerType: a finger on the screen, a mouse, or a stylus.
///
/// iOS: a mouse is iPadOS's pointer, a mouse's or a trackpad's (UITouch.TouchType.indirectPointer); a stylus the Apple Pencil.
private enum PointerType {
    case touch
    case mouse
    case stylus
}

/// Compose's PointerEvent: every finger the view tracks, those that just lifted
/// included, the mouse's buttons down, and the keyboard's modifiers held.
///
/// iOS: UIEvent's buttonMask and modifierFlags.
private struct PointerEvent {
    let changes: [PointerChange]
    let buttons: UIEvent.ButtonMask
    let keyboardModifiers: UIKeyModifierFlags
}

/// GLCanvas3D::on_mouse() for a touch screen. A finger pressing a gizmo grabber
/// takes it; one pressing an object selects it at once, as the left button
/// does. What the finger holds moves once it travels past the touch slop, so a
/// tap never nudges an object; held in place for a long press, an object opens
/// its context menu instead, as the right button does. A second finger ends the
/// move and pans and zooms instead; two fingers twisted past [twistSlop] turn
/// the view as a rotate gesture does (on_gesture()), so a pinch does not turn it.
///
/// iOS: Kotlin's detectPlateGestures() awaits the pointer events of each
/// gesture in a coroutine; here PlateTouchView hands them over as they come,
/// so the locals of its awaitEachGesture { } block live in a [Gesture], its
/// loop runs once per event ([process]), and [awaitEvent] stands for the top of
/// the loop, where Kotlin awaits the next event, with the long press timeout
/// while the finger holds still. A mouse's gesture is mouseGesture()'s, below.
@MainActor
private final class PlateGestures {
    private let controller: PlateViewController
    private let navigator: NavigatorInput
    private let touchSlop: Float
    private let doubleTapTimeoutMillis: Int64
    private let longPressTimeoutMillis: Int64
    private let edgePx: Float
    private let onPress: () -> Void

    private var lastTapUptime: Int64 = 0
    private var lastObjectTapUptime: Int64 = 0
    private let clicks = MouseClicks()

    /// Where awaitEachGesture { } stands.
    private enum Phase {
        /// awaitFirstDown(requireUnconsumed = true): no gesture.
        case awaitingDown
        /// navigator.handle(down) holds the gesture until its finger, the one named, lifts.
        case navigator(ObjectIdentifier)
        /// The block's loop, with its locals.
        case gesture(Gesture)
        /// mouseGesture()'s loop of the middle or the right button, with its locals.
        case mousePan(MousePan)
        /// mouseGesture()'s loop of the left button, with its locals.
        case mouseLeft(MouseLeft)
        /// The block returned while fingers are down: awaitEachGesture { } awaits them all up (awaitAllPointersUp()).
        case awaitingAllUp
    }

    private var phase = Phase.awaitingDown

    /// withTimeoutOrNull(remaining) { awaitPointerEvent() } while a finger holds still: the timeout.
    private var longPressTimeout: Task<Void, Never>?

    /// The block's locals after the down.
    private final class Gesture {
        let down: PointerChange
        let onMassDetails: Bool
        let massMarker: CenterOfMassPick?
        let pressedObject: Bool
        var positions: [(id: ObjectIdentifier, position: CGPoint)]
        var dragging = false
        var multiTouch = false
        var menuOpened = false
        var longPressed = false
        var rectangle = false
        var travelled: Float = 0
        var twisted = 0.0
        var twisting = false

        init(down: PointerChange, onMassDetails: Bool, massMarker: CenterOfMassPick?, pressedObject: Bool) {
            self.down = down
            self.onMassDetails = onMassDetails
            self.massMarker = massMarker
            self.pressedObject = pressedObject
            positions = [(id: down.id, position: down.position)]
        }
    }

    init(
        _ controller: PlateViewController,
        _ navigator: NavigatorInput,
        _ touchSlop: Float,
        _ doubleTapTimeoutMillis: Int64,
        _ longPressTimeoutMillis: Int64,
        _ edgePx: Float,
        _ onPress: @escaping () -> Void
    ) {
        self.controller = controller
        self.navigator = navigator
        self.touchSlop = touchSlop
        self.doubleTapTimeoutMillis = doubleTapTimeoutMillis
        self.longPressTimeoutMillis = longPressTimeoutMillis
        self.edgePx = edgePx
        self.onPress = onPress
    }

    /// The next pointer event, to whichever part of awaitEachGesture { } awaits it.
    func handle(_ event: PointerEvent) {
        switch phase {
        case .awaitingDown:
            // awaitFirstDown(): an event whose every change went down, a mouse's
            // with any of its buttons, as on Android (firstDownRefersToPrimaryMouseButtonOnly()).
            guard let down = event.changes.first, event.changes.allSatisfy(\.changedToDown) else { return }
            start(down, event)
        case .navigator(let finger):
            // NavigatorInput.handle()'s loop: every event of its finger until the finger lifts.
            if let change = event.changes.first(where: { $0.id == finger }), change.pressed {
                navigator.handleMove(change.position)
                return
            }
            navigator.handleUp()
            awaitAllPointersUp(event)
        case .gesture(let gesture):
            process(gesture, event)
        case .mousePan(let pan):
            processMousePan(pan, event)
        case .mouseLeft(let left):
            processMouseLeft(left, event)
        case .awaitingAllUp:
            awaitAllPointersUp(event)
        }
    }

    /// awaitEachGesture { } after its block: the next gesture starts once every finger is up.
    private func awaitAllPointersUp(_ event: PointerEvent) {
        phase = event.changes.contains(where: \.pressed) ? .awaitingAllUp : .awaitingDown
    }

    /// The block, from the down to its loop; [event] is the down's.
    private func start(_ down: PointerChange, _ event: PointerEvent) {
        if down.type == .mouse {
            onPress()
            mouseGesture(down, event)
            return
        }
        if Float(down.position.x) < edgePx {
            phase = .awaitingAllUp
            return
        }
        onPress()
        if navigator.handle(down.position) {
            phase = .navigator(down.id)
            return
        }
        // down.consume()
        // CenterOfMass::on_left_down() after the gizmos: a press on a marker shows its details instead of
        // selecting, and one on their window is no press on the canvas (details_contain()); either lets the
        // finger turn the view, as the 2.5.1 window lets a drag on it.
        let x = Float(down.position.x)
        let y = Float(down.position.y)
        let onMassDetails = controller.inCenterOfMassDetails(x, y)
        let picked = onMassDetails ? nil : controller.centerOfMassAt(x, y, touchSlop)
        let massMarker = picked != nil && controller.gizmoAt(x, y, touchSlop * grabberTouchSlops) ? nil : picked
        let pressedObject = !onMassDetails && massMarker == nil && controller.press(x, y, touchSlop * grabberTouchSlops)
        let gesture = Gesture(down: down, onMassDetails: onMassDetails, massMarker: massMarker, pressedObject: pressedObject)
        phase = .gesture(gesture)
        awaitEvent(gesture)
    }

    /// The top of the loop, where it awaits the next event.
    private func awaitEvent(_ gesture: Gesture) {
        // A finger held still on an object, or on empty space, asks for a menu.
        let holding = (controller.holdsObject || !gesture.pressedObject) && !gesture.dragging && !gesture.multiTouch && !gesture.longPressed &&
            !gesture.onMassDetails
        if !holding { return }
        let remaining = gesture.down.uptimeMillis + longPressTimeoutMillis - uptimeMillis()
        // withTimeoutOrNull() with no time left gives null at once.
        if remaining <= 0 {
            longPress(gesture)
            return
        }
        longPressTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(remaining)) } catch { return }
            if Task.isCancelled { return }
            self?.longPress(gesture)
        }
    }

    /// The event did not come before the timeout (event == null).
    private func longPress(_ gesture: Gesture) {
        longPressTimeout = nil
        guard case .gesture(let current) = phase, current === gesture else { return }
        gesture.longPressed = true
        // A right click off the details hides them (CenterOfMass::hide_details()).
        controller.hideCenterOfMass()
        // GLCanvas3D::on_mouse() for a right click: the object's context
        // menu, and the finger no longer moves it; over empty space the
        // canvas's own menu. Over a marker, the object under it is pressed first.
        let down = gesture.down.position
        gesture.menuOpened = if gesture.pressedObject ||
            (gesture.massMarker != nil && controller.press(Float(down.x), Float(down.y), touchSlop * grabberTouchSlops)) {
            controller.openObjectMenu(Float(down.x), Float(down.y))
        } else {
            controller.openPlateMenu(Float(down.x), Float(down.y))
        }
        // continue
        awaitEvent(gesture)
    }

    /// An iteration of the loop, with the event awaited.
    private func process(_ gesture: Gesture, _ event: PointerEvent) {
        longPressTimeout?.cancel()
        longPressTimeout = nil
        let pressed = event.changes.filter(\.pressed)
        let current = pressed.map { (id: $0.id, position: $0.position) }
        let common = current.map(\.id).filter { id in gesture.positions.contains { $0.id == id } }
        if pressed.count >= 2 && !gesture.multiTouch {
            gesture.multiTouch = true
            // The texture's handle keeps its drag: two fingers scale and turn it.
            if !controller.adjustsTexture { controller.endMove(cancelled: true) }
            if gesture.rectangle {
                gesture.rectangle = false
                controller.cancelRectangle()
            }
        }
        if gesture.menuOpened {
            // event.changes.forEach(PointerInputChange::consume)
            if pressed.isEmpty { return end(gesture) }
            return awaitEvent(gesture)
        }
        if common.count == 1 && pressed.count == 1 {
            let id = common[0]
            let position = current.first { $0.id == id }!.position
            let delta = position - gesture.positions.first { $0.id == id }!.position
            gesture.travelled += Float(delta.getDistance())
            if gesture.dragging || gesture.travelled > touchSlop {
                if controller.moving {
                    controller.moveTo(Float(position.x), Float(position.y))
                } else if !gesture.dragging && !gesture.pressedObject && controller.drawsRectangle {
                    // GLSelectionRectangle::start_dragging() of a Shift press over empty space.
                    gesture.rectangle = true
                    controller.startRectangle(Float(gesture.down.position.x), Float(gesture.down.position.y))
                    controller.dragRectangle(Float(position.x), Float(position.y))
                } else if gesture.rectangle {
                    controller.dragRectangle(Float(position.x), Float(position.y))
                } else if gesture.dragging {
                    controller.rotate(Float(delta.x), Float(delta.y))
                }
                gesture.dragging = true
            }
        } else if common.count >= 2 {
            let ids = common.prefix(2)
            let before = ids.map { id in gesture.positions.first { $0.id == id }!.position }
            let after = ids.map { id in current.first { $0.id == id }!.position }
            let centroidBefore = (before[0] + before[1]) / 2
            let centroidAfter = (after[0] + after[1]) / 2
            let spanBefore = Float((before[0] - before[1]).getDistance())
            let spanAfter = Float((after[0] - after[1]).getDistance())
            if controller.adjustsTexture {
                if spanBefore > 0 && spanAfter > 0 {
                    controller.pinchTexture(Double(spanAfter) / Double(spanBefore), twistAngle(before[1] - before[0], after[1] - after[0]))
                }
                gesture.dragging = true
                // event.changes.forEach(PointerInputChange::consume)
                gesture.positions = current
                if pressed.isEmpty { return end(gesture) }
                return awaitEvent(gesture)
            }
            controller.pan(Float(centroidAfter.x - centroidBefore.x), Float(centroidAfter.y - centroidBefore.y))
            if spanBefore > 0 && spanAfter > 0 { controller.zoom(spanAfter / spanBefore, Float(centroidAfter.x), Float(centroidAfter.y)) }
            let turn = twistAngle(before[1] - before[0], after[1] - after[0])
            if gesture.twisting {
                controller.twist(turn)
            } else {
                gesture.twisted += turn
                gesture.twisting = abs(gesture.twisted) > twistSlop
            }
            gesture.dragging = true
        }
        // event.changes.forEach(PointerInputChange::consume)
        gesture.positions = current
        if pressed.isEmpty { return end(gesture) }
        awaitEvent(gesture)
    }

    /// After the loop: every finger is up, which ends the gesture.
    private func end(_ gesture: Gesture) {
        phase = .awaitingDown
        controller.endMove()
        if gesture.rectangle { controller.finishRectangle() }

        let down = gesture.down
        // CenterOfMass::on_left_down(): a tap on a marker shows its details; a tap elsewhere hides
        // them before it does what it does there. The window takes no touch of its own (it stands
        // over the screen's controls), so a tap on it is its close button's.
        if !gesture.dragging && !gesture.multiTouch && !gesture.menuOpened {
            if gesture.onMassDetails || gesture.massMarker != nil {
                if gesture.onMassDetails { controller.hideCenterOfMass() }
                if let massMarker = gesture.massMarker { controller.showCenterOfMass(massMarker) }
                lastTapUptime = 0
                lastObjectTapUptime = 0
                return
            }
            controller.hideCenterOfMass()
        }
        if !gesture.dragging && !gesture.multiTouch && !gesture.pressedObject && !gesture.menuOpened {
            // The connectors' window: a touch on the section places a connector, elsewhere unselects them.
            if controller.isCutting { controller.tapCut(Float(down.position.x), Float(down.position.y)) }
            // A painting tool and the cut gizmo keep their object while the finger turns the camera around it,
            // and the variable layer height its selection (GLCanvas3D::on_mouse() for a left up).
            // With Shift held, as the selection mode holds it, a click there keeps the selection.
            // A tap on an IDEX/IQEX ghost is the ghost's click, which takes the place of both.
            if !controller.isPainting && !controller.isCutting && !controller.isEditingLayers && !controller.isMeasuring && !controller.isBrimEars &&
                !controller.tapImexGhost(Float(down.position.x), Float(down.position.y)) {
                if !controller.selectionMode { controller.clearSelection() }
                // A tap on another plate selects it.
                controller.selectPlateAt(Float(down.position.x), Float(down.position.y))
            }
            let now = down.uptimeMillis
            if now - lastTapUptime <= doubleTapTimeoutMillis {
                controller.resetView()
                controller.doubleClicked()
                lastTapUptime = 0
            } else {
                lastTapUptime = now
            }
            lastObjectTapUptime = 0
        } else if !gesture.dragging && !gesture.multiTouch && gesture.pressedObject && !gesture.menuOpened && !gesture.longPressed {
            // _picking_pass_imex_ghosts() runs after the volumes' picking: a ghost in front of the
            // object the finger pressed still takes the click.
            if !controller.isPainting && !controller.isCutting && !controller.isEditingLayers && !controller.isMeasuring && !controller.isBrimEars {
                _ = controller.tapImexGhost(Float(down.position.x), Float(down.position.y))
            }
            // GLCanvas3D::on_mouse()'s double click on an object: a text or an SVG opens its tool.
            let now = down.uptimeMillis
            if now - lastObjectTapUptime <= doubleTapTimeoutMillis {
                controller.doubleClicked()
                controller.doubleTap(Float(down.position.x), Float(down.position.y))
                lastObjectTapUptime = 0
            } else {
                lastObjectTapUptime = now
            }
            lastTapUptime = 0
        }
    }

    /// SystemClock.uptimeMillis(), on the clock of UITouch.timestamp.
    private func uptimeMillis() -> Int64 {
        Int64((ProcessInfo.processInfo.systemUptime * 1000).rounded(.down))
    }
}

/// The Box over the surface that takes the fingers, as Compose's pointerInput:
/// its UIKit touches become the pointer events of [PlateGestures], in the
/// view's pixels. Android tells of every finger that goes down or up in an
/// event of its own (ACTION_POINTER_DOWN, ACTION_POINTER_UP), where UIKit may
/// tell of several at once, so they are handed over one at a time; a move is
/// one event with every finger, as ACTION_MOVE; a cancel lifts the fingers
/// where they were last, in one event, as Compose's onCancelPointerInput().
///
/// A mouse's or a trackpad's press is a touch of its own from its first
/// button down to its last button up, as Android's pointer of a mouse; its
/// hover and its wheel, which Compose gives the same pointerInput, come to
/// UIKit's recognizers of them, which hand them over to [MouseObserver].
///
/// iOS: what Android's pointer has no counterpart of comes to recognizers of
/// its own too. A trackpad's pinch and twist, which touch nothing, zoom and
/// turn the view as two fingers do (GLCanvas3D::on_gesture() for a Mac's
/// trackpad). The Apple Pencil touches as a finger does, as Android's stylus;
/// held over a painting tool's object, it shows the brush where it would
/// paint, as the mouse does, where Android's stylus hover shows nothing.
private final class PlateTouchView: UIView, UIGestureRecognizerDelegate {
    private let gestures: PlateGestures
    private let mouse: MouseObserver
    /// The surface under the view, whose pixels the positions are in. Held
    /// while the view is, as the controller the gestures drive holds it unowned.
    private let surface: PlateSurfaceView
    /// The fingers down, in the order they went down, where they were last, and what they are.
    private var fingers: [(id: ObjectIdentifier, position: CGPoint, type: PointerType)] = []
    /// Where the scroll has gone since it began, as UIKit tells it, in points, at its last turn.
    private var scrollTranslation = CGPoint.zero
    /// How far a trackpad's pinch and twist had gone at their last change.
    private var pinchScale: CGFloat = 1
    private var twistRotation: CGFloat = 0

    /// Tells the UI scenarios when the canvas shows what it was asked for: the
    /// simulator draws OpenGL ES on the CPU, where a frame can take seconds.
    /// No one hears it: VoiceOver reads the label.
    override var accessibilityIdentifier: String? {
        get { surface.isDrawing ? "canvas.drawing" : "canvas" }
        set {}
    }

    init(_ gestures: PlateGestures, _ mouse: MouseObserver, _ surface: PlateSurfaceView) {
        self.gestures = gestures
        self.mouse = mouse
        self.surface = surface
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isAccessibilityElement = true
        // The pointer resting on the view, and the wheel turned over it. Neither
        // takes the touches, which stay the gestures' own.
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
        hover.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        hover.cancelsTouchesInView = false
        hover.delaysTouchesEnded = false
        addGestureRecognizer(hover)
        let wheel = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
        wheel.allowedScrollTypesMask = .all
        wheel.allowedTouchTypes = []
        wheel.cancelsTouchesInView = false
        wheel.delaysTouchesEnded = false
        addGestureRecognizer(wheel)
        // A trackpad's pinch and twist, together, which no finger on the screen makes.
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        let twist = UIRotationGestureRecognizer(target: self, action: #selector(twisted(_:)))
        for recognizer in [pinch, twist] as [UIGestureRecognizer] {
            recognizer.allowedTouchTypes = []
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            addGestureRecognizer(recognizer)
        }
        // The Apple Pencil held over the view.
        let pencil = UIHoverGestureRecognizer(target: self, action: #selector(pencilHovered(_:)))
        pencil.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        pencil.cancelsTouchesInView = false
        pencil.delaysTouchesEnded = false
        addGestureRecognizer(pencil)
    }

    /// A trackpad pinches and twists at once.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let id = ObjectIdentifier(touch)
            let type: PointerType = switch touch.type {
            case .indirectPointer: .mouse
            case .pencil: .stylus
            default: .touch
            }
            fingers.append((id: id, position: position(of: touch), type: type))
            send(touch.timestamp, event, downs: [id])
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        var moved = false
        var timestamp: TimeInterval = 0
        for touch in touches {
            guard let index = fingers.firstIndex(where: { $0.id == ObjectIdentifier(touch) }) else { continue }
            fingers[index].position = position(of: touch)
            timestamp = max(timestamp, touch.timestamp)
            moved = true
        }
        if moved { send(timestamp, event) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let id = ObjectIdentifier(touch)
            guard let index = fingers.firstIndex(where: { $0.id == id }) else { continue }
            fingers[index].position = position(of: touch)
            send(touch.timestamp, event, lifted: [id])
            fingers.removeAll { $0.id == id }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let ids = Set(touches.map { ObjectIdentifier($0) }).filter { id in fingers.contains { $0.id == id } }
        cancel(ids, touches.map(\.timestamp).max() ?? ProcessInfo.processInfo.systemUptime)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Out of the window, no touch comes back to the view.
        if window == nil && !fingers.isEmpty { cancel(Set(fingers.map(\.id)), ProcessInfo.processInfo.systemUptime) }
    }

    private func cancel(_ ids: Set<ObjectIdentifier>, _ timestamp: TimeInterval) {
        if ids.isEmpty { return }
        send(timestamp, nil, lifted: ids)
        fingers.removeAll { ids.contains($0.id) }
    }

    /// Where the touch is, in the surface's pixels, as Android's positions are.
    private func position(of touch: UITouch) -> CGPoint {
        pixels(touch.location(in: self))
    }

    /// A point of the view in the surface's pixels.
    private func pixels(_ point: CGPoint) -> CGPoint {
        let scale = surface.contentScaleFactor
        return CGPoint(x: point.x * scale, y: point.y * scale)
    }

    private func send(_ timestamp: TimeInterval, _ event: UIEvent?, downs: Set<ObjectIdentifier> = [], lifted: Set<ObjectIdentifier> = []) {
        let uptimeMillis = Int64((timestamp * 1000).rounded(.down))
        let changes = fingers.map { finger in
            PointerChange(
                id: finger.id,
                position: finger.position,
                pressed: !lifted.contains(finger.id),
                changedToDown: downs.contains(finger.id),
                uptimeMillis: uptimeMillis,
                type: finger.type
            )
        }
        let pointerEvent = PointerEvent(changes: changes, buttons: Self.buttons(event), keyboardModifiers: event?.modifierFlags ?? [])
        // pointerInput(surface) { observeHold(controller) }, in the Initial pass: before the gestures.
        observeHold(surface.controller, pointerEvent)
        gestures.handle(pointerEvent)
    }

    /// The mouse's buttons down: the primary button pressed with Control held is
    /// the right button, as a Mac takes a Control-click, and wxWidgets on it for
    /// OrcaSlicer (thisButtonIsFakeRight).
    private static func buttons(_ event: UIEvent?) -> UIEvent.ButtonMask {
        guard let event else { return [] }
        if event.buttonMask == .primary && event.modifierFlags.contains(.control) { return .secondary }
        return event.buttonMask
    }

    /// The pointer entering the view (Enter), moving over it (Move) and leaving it (Exit).
    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
        let type: MouseEventType
        switch recognizer.state {
        case .began:
            type = .enter
        case .changed:
            type = .move
        case .ended, .cancelled:
            // A button pressed ends the hover too, where Compose gives no exit:
            // the pointer is still over the view.
            if !recognizer.buttonMask.isEmpty { return }
            type = .exit
        default:
            return
        }
        mouse.handle(
            MouseEvent(
                type: type,
                position: pixels(recognizer.location(in: self)),
                scrollDelta: .zero,
                buttons: recognizer.buttonMask,
                keyboardModifiers: recognizer.modifierFlags
            )
        )
    }

    /// A trackpad's pinch: on_gesture() for wxEVT_GESTURE_ZOOM, as two fingers zoom on the screen.
    @objc private func pinched(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            pinchScale = 1
        case .changed:
            let factor = recognizer.scale / pinchScale
            pinchScale = recognizer.scale
            let at = pixels(recognizer.location(in: self))
            if factor > 0 { surface.controller.zoom(Float(factor), Float(at.x), Float(at.y)) }
        default:
            pinchScale = 1
        }
    }

    /// A trackpad's twist: on_gesture() for wxEVT_GESTURE_ROTATE, clockwise on the screen as UIKit measures it.
    @objc private func twisted(_ recognizer: UIRotationGestureRecognizer) {
        switch recognizer.state {
        case .began:
            twistRotation = 0
        case .changed:
            let turn = recognizer.rotation - twistRotation
            twistRotation = recognizer.rotation
            surface.controller.twist(Double(turn))
        default:
            twistRotation = 0
        }
    }

    /// The Apple Pencil held over the view, and taken away or down.
    @objc private func pencilHovered(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            mouse.pencilHover(pixels(recognizer.location(in: self)))
        case .ended, .cancelled:
            mouse.pencilHover(nil)
        default:
            break
        }
    }

    /// The wheel turned, or a trackpad scrolled, over the view (Scroll).
    @objc private func scrolled(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            let translation = recognizer.translation(in: self)
            let delta = translation - scrollTranslation
            scrollTranslation = translation
            // Compose's scrollDelta, in notches and positive as the view scrolls
            // down, which UIKit gives as a translation up, with the system's
            // natural scrolling applied as a Mac applies it to OrcaSlicer's wheel.
            mouse.handle(
                MouseEvent(
                    type: .scroll,
                    position: pixels(recognizer.location(in: self)),
                    scrollDelta: CGPoint(x: -delta.x / scrollPointsPerNotch, y: -delta.y / scrollPointsPerNotch),
                    buttons: recognizer.buttonMask,
                    keyboardModifiers: recognizer.modifierFlags
                )
            )
        default:
            scrollTranslation = .zero
        }
    }
}

/// The points of UIKit's scroll that make a notch of the wheel, as wxWidgets
/// counts them for OrcaSlicer on a Mac: ten points of a trackpad's scroll
/// (wheelDelta 10), and a line of a wheel's as ten points.
private let scrollPointsPerNotch: CGFloat = 10

extension CGPoint {
    // Kotlin's Offset.getDistance() extension, which Compose's own member of that name shadows there: the same length.
    fileprivate func getDistance() -> CGFloat {
        hypot(x, y)
    }

    fileprivate static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    fileprivate static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    fileprivate static func / (lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        CGPoint(x: lhs.x / rhs, y: lhs.y / rhs)
    }
}

/// A turn of the mouse wheel, up (away from the user) or down, and the modifiers held with it (GLGizmosManager::on_mouse_wheel()).
///
/// iOS: up and down as the system scrolls, natural scrolling applied as a Mac
/// applies it to OrcaSlicer's wheel; [ctrl] is the Command key, as OrcaSlicer's
/// CmdDown() and ControlDown() are on a Mac, and [alt] the Option key.
public struct ToolWheel: Hashable, Sendable {
    public var up: Bool
    public var ctrl: Bool
    public var alt: Bool
    public var shift: Bool

    public init(up: Bool, ctrl: Bool, alt: Bool, shift: Bool) {
        self.up = up
        self.ctrl = ctrl
        self.alt = alt
        self.shift = shift
    }
}

/// When the left button last clicked the view, on empty space or on an object, for the double click.
private final class MouseClicks {
    var empty: Int64 = 0
    var onObject: Int64 = 0
}

/// Compose's isCtrlPressed of a mouse's press or of its wheel: the Command key,
/// which OrcaSlicer's CmdDown() and ControlDown() read on a Mac.
private let ctrlKey = UIKeyModifierFlags.command

/// Compose's isTertiaryPressed: the mouse's middle button.
private let tertiaryButton = UIEvent.ButtonMask.button(3)

/// GLCanvas3D::on_mouse() for a mouse, whose buttons do what they do on the
/// desktop with the default left_mouse_drag_action (rotate) and the middle's
/// and right's (pan): the left button picks, moves what it pressed, or turns
/// the view over empty space or with a tool open, and with Shift draws the
/// selection rectangle, with Ctrl adds a copy to the selection or takes it
/// out; the middle and right buttons pan; the right button let go where it
/// pressed opens the context menu a finger held there opens, and a double
/// click is on_mouse()'s LeftDClick.
///
/// iOS: Kotlin's mouseGesture() awaits the events of its pointer in a loop of
/// either kind of button; here the locals of the loop live in a [MousePan] or
/// a [MouseLeft], its iterations run once per event, and the block after the
/// loop once the buttons are up. [touchSlop] is its slop, and
/// [doubleTapTimeoutMillis] its double click's time.
extension PlateGestures {
    /// The locals of the middle or the right button's loop.
    fileprivate final class MousePan {
        let down: PointerChange
        let right: Bool
        let onMassDetails: Bool
        var last: CGPoint
        var travelled: Float = 0
        var panned = false

        init(down: PointerChange, right: Bool, onMassDetails: Bool) {
            self.down = down
            self.right = right
            self.onMassDetails = onMassDetails
            last = down.position
        }
    }

    /// The locals of the left button's loop.
    fileprivate final class MouseLeft {
        let down: PointerChange
        let ctrl: Bool
        let onMassDetails: Bool
        let massMarker: CenterOfMassPick?
        let rectangleOnly: Bool
        let pressedObject: Bool
        var last: CGPoint
        var travelled: Float = 0
        var dragging = false
        var rectangle = false

        init(down: PointerChange, ctrl: Bool, onMassDetails: Bool, massMarker: CenterOfMassPick?, rectangleOnly: Bool, pressedObject: Bool) {
            self.down = down
            self.ctrl = ctrl
            self.onMassDetails = onMassDetails
            self.massMarker = massMarker
            self.rectangleOnly = rectangleOnly
            self.pressedObject = pressedObject
            last = down.position
        }
    }

    /// The gesture from the down, whose event is [event] (currentEvent), to its loop.
    fileprivate func mouseGesture(_ down: PointerChange, _ event: PointerEvent) {
        let buttons = event.buttons
        let modifiers = event.keyboardModifiers
        let x = Float(down.position.x)
        let y = Float(down.position.y)
        if !buttons.contains(.primary) {
            // The middle and right buttons pan the view (is_camera_pan()); the right one, let go unmoved, asks for the menu.
            // down.consume()
            let right = buttons.contains(.secondary)
            // A right click off the center of mass details hides them; on them it is the window's.
            let onMassDetails = controller.inCenterOfMassDetails(x, y)
            if right && !onMassDetails { controller.hideCenterOfMass() }
            phase = .mousePan(MousePan(down: down, right: right, onMassDetails: onMassDetails))
            return
        }
        if navigator.handle(down.position) {
            phase = .navigator(down.id)
            return
        }
        // down.consume()
        let ctrl = modifiers.contains(ctrlKey)
        // CenterOfMass::on_left_down() after the gizmos: a click on a marker shows its details instead of
        // selecting, one elsewhere hides them; one on their window is the window's (details_contain()).
        // Either leaves a drag to turn the view.
        let onMassDetails = controller.inCenterOfMassDetails(x, y)
        let picked = onMassDetails ? nil : controller.centerOfMassAt(x, y, 0)
        let massMarker = picked != nil && controller.gizmoAt(x, y, touchSlop) ? nil : picked
        if let massMarker {
            controller.showCenterOfMass(massMarker)
        } else if !onMassDetails {
            controller.hideCenterOfMass()
        }
        // GLSelectionRectangle::start_dragging() of a left press with Shift, over an object too.
        let rectangleOnly = !onMassDetails && massMarker == nil && modifiers.contains(.shift) && controller.drawsRectangle(shift: true)
        let pressedObject = !onMassDetails && massMarker == nil && !rectangleOnly && controller.pressWithKeys(x, y, touchSlop, additive: ctrl)
        phase = .mouseLeft(
            MouseLeft(
                down: down,
                ctrl: ctrl,
                onMassDetails: onMassDetails,
                massMarker: massMarker,
                rectangleOnly: rectangleOnly,
                pressedObject: pressedObject
            )
        )
    }

    /// An iteration of the middle or the right button's loop, with the event awaited.
    fileprivate func processMousePan(_ pan: MousePan, _ event: PointerEvent) {
        // change.consume()
        if let change = event.changes.first(where: { $0.id == pan.down.id }), change.pressed {
            let delta = change.position - pan.last
            pan.last = change.position
            pan.travelled += Float(delta.getDistance())
            if pan.panned || pan.travelled > touchSlop {
                if !pan.panned { controller.setPanning(true) }
                pan.panned = true
                controller.pan(Float(delta.x), Float(delta.y))
            }
            return
        }
        awaitAllPointersUp(event)
        controller.setPanning(false)
        // m_mouse.ignore_right_up after a pan.
        if pan.right && !pan.panned && !pan.onMassDetails { controller.contextClick(Float(pan.down.position.x), Float(pan.down.position.y), touchSlop) }
    }

    /// An iteration of the left button's loop, with the event awaited.
    fileprivate func processMouseLeft(_ left: MouseLeft, _ event: PointerEvent) {
        // change.consume()
        guard let change = event.changes.first(where: { $0.id == left.down.id }), change.pressed else { return endMouseLeft(left, event) }
        let delta = change.position - left.last
        left.last = change.position
        left.travelled += Float(delta.getDistance())
        if !left.dragging && left.travelled <= touchSlop { return }
        if left.rectangleOnly {
            if !left.rectangle { controller.startRectangle(Float(left.down.position.x), Float(left.down.position.y)) }
            left.rectangle = true
            controller.dragRectangle(Float(change.position.x), Float(change.position.y))
        } else if controller.moving {
            controller.moveTo(Float(change.position.x), Float(change.position.y))
        } else if left.dragging && (!left.pressedObject || controller.toolOpen) {
            // is_camera_rotate(): over empty space, or with a gizmo open, the left button turns the view.
            controller.rotate(Float(delta.x), Float(delta.y))
        }
        left.dragging = true
    }

    /// After the left button's loop: the button is up.
    private func endMouseLeft(_ left: MouseLeft, _ event: PointerEvent) {
        awaitAllPointersUp(event)
        controller.endMove()
        // _update_selection_from_hover(): the rectangle with Shift alone takes the place of the selection.
        if left.rectangle { controller.finishRectangle(replace: !left.ctrl) }
        // A click on the details window, which takes no click of its own, is its close button's.
        if left.onMassDetails && !left.dragging { controller.hideCenterOfMass() }
        // m_mouse.ignore_left_up of a click on a marker.
        if left.dragging || left.rectangleOnly || left.onMassDetails || left.massMarker != nil { return }
        let down = left.down
        let now = down.uptimeMillis
        if !left.pressedObject {
            if controller.isCutting { controller.tapCut(Float(down.position.x), Float(down.position.y)) }
            // A left up over empty space deselects all, but with Ctrl or a tool holding its object;
            // over an IDEX/IQEX ghost it is the ghost's click instead.
            if !controller.isPainting && !controller.isCutting && !controller.isEditingLayers && !controller.isMeasuring && !controller.isBrimEars &&
                !controller.tapImexGhost(Float(down.position.x), Float(down.position.y)) {
                if !left.ctrl { controller.clearSelection() }
                controller.selectPlateAt(Float(down.position.x), Float(down.position.y))
            }
            if now - clicks.empty <= doubleTapTimeoutMillis {
                controller.doubleClicked()
                clicks.empty = 0
            } else {
                clicks.empty = now
            }
            clicks.onObject = 0
        } else {
            // LeftDClick on a volume: the settings switch to the object, and a text or an SVG opens its tool.
            if now - clicks.onObject <= doubleTapTimeoutMillis {
                controller.doubleClicked()
                controller.doubleTap(Float(down.position.x), Float(down.position.y))
                clicks.onObject = 0
            } else {
                clicks.onObject = now
            }
            clicks.empty = 0
        }
    }
}

/// Whether a finger or a mouse button holds the view, whatever the gesture it makes.
///
/// iOS: Kotlin's loop awaits every pointer event of the view; PlateTouchView
/// hands it the events of its touches, a mouse's press among them. The
/// mouse's hover and wheel, which UIKit's recognizers take, hold nothing.
@MainActor
private func observeHold(_ controller: PlateViewController, _ event: PointerEvent) {
    controller.setHeld(event.changes.contains { $0.pressed })
}

/// Compose's PointerEventType of the events observeMouse() takes.
private enum MouseEventType {
    case scroll
    case move
    case enter
    case exit
}

/// An event of the mouse that is no press: Compose's PointerEvent of its
/// pointer, at [position] in the view's pixels, with its [scrollDelta] in
/// notches, the buttons down and the keyboard's modifiers held.
private struct MouseEvent {
    let type: MouseEventType
    let position: CGPoint
    let scrollDelta: CGPoint
    let buttons: UIEvent.ButtonMask
    let keyboardModifiers: UIKeyModifierFlags
}

/// GLCanvas3D::on_mouse_wheel() and on_mouse()'s Moving for a mouse: the wheel
/// zooms, unless the open tool takes it with Ctrl or Alt held ([toolWheel]),
/// and the pointer moving with no button down shows what is under it
/// (_picking_pass()); it leaving the view, nothing.
///
/// iOS: Kotlin's observeMouse() awaits every pointer event of the view, where
/// UIKit gives the mouse's hover and wheel to recognizers of their own, which
/// PlateTouchView hands over here: a mouse's alone, so Kotlin's check of the
/// pointer's type is theirs.
@MainActor
private final class MouseObserver {
    private let controller: PlateViewController
    private let slop: Float
    private let toolWheel: (ToolWheel) -> Bool

    init(_ controller: PlateViewController, _ slop: Float, _ toolWheel: @escaping (ToolWheel) -> Bool) {
        self.controller = controller
        self.slop = slop
        self.toolWheel = toolWheel
    }

    /// The loop's next event.
    func handle(_ event: MouseEvent) {
        switch event.type {
        case .scroll:
            // A wheel turned away from the user scrolls up, which Compose gives as a negative y.
            let rotation = Float(-event.scrollDelta.y)
            // Ignore the wheel events if the middle button is pressed.
            if rotation != 0 && !event.buttons.contains(tertiaryButton) {
                let keys = event.keyboardModifiers
                let wheel = ToolWheel(up: rotation > 0, ctrl: keys.contains(ctrlKey), alt: keys.contains(.alternate), shift: keys.contains(.shift))
                if !((wheel.ctrl || wheel.alt) && toolWheel(wheel)) { controller.wheelZoom(rotation, Float(event.position.x), Float(event.position.y)) }
            }
            // change.consume(): UIKit's scroll moves nothing else of the view.
        case .move, .enter:
            if event.buttons.isEmpty { controller.hover(event.position, slop) }
        case .exit:
            controller.hover(nil, slop)
        }
    }

    /// iOS: the Apple Pencil held over the view, at [position], or taken away
    /// (null): a painting tool's brush shows where it would paint, as under
    /// the mouse; nothing else answers it, as nothing does Android's stylus.
    func pencilHover(_ position: CGPoint?) {
        if position != nil && !controller.isPainting { return }
        controller.hover(position, slop)
    }
}

/// The angle, clockwise on the screen and within ±π, that turns [from] to [to].
///
/// iOS: internal for its test.
func twistAngle(_ from: CGPoint, _ to: CGPoint) -> Double {
    let angle = atan2(Double(to.y), Double(to.x)) - atan2(Double(from.y), Double(from.x))
    if angle > Double.pi { return angle - 2.0 * Double.pi }
    if angle < -Double.pi { return angle + 2.0 * Double.pi }
    return angle
}

/// How far two fingers twist, in radians, before they turn the view: a pinch twists them a little.
private let twistSlop = 15.0 * Double.pi / 180.0

/// How far from a grabber, in touch slops, a finger still takes it: a fingertip is wider than a mouse pointer.
private let grabberTouchSlops: Float = 3

/// A GLSurfaceView with OpenGL ES 3.0, a depth buffer, and [samples] of multisampling where available, drawn on demand.
///
/// iOS: OrcaGLView makes its OpenGL ES 3.0 context with an RGBA 8888 colour,
/// a 24-bit depth and an 8-bit stencil buffer, keeps it while paused
/// (preserveEGLContextOnPause) and draws when asked (RENDERMODE_WHEN_DIRTY).
internal final class PlateSurfaceView: OrcaGLView {
    private let renderer: PlateRenderer
    /// Made with the surface, as Kotlin's val controller = PlateViewController(this, renderer).
    private(set) var controller: PlateViewController!

    /// A frame was asked for that does not show yet, one that waits for the FPS cap included.
    override var isDrawing: Bool {
        frameScheduled.load(ordering: .sequentiallyConsistent) || super.isDrawing
    }

    /// opengl_fps_cap: frames at most this often; 0 for no limit.
    // @Volatile
    nonisolated var fpsCap: Int {
        get { fpsCapState.load(ordering: .sequentiallyConsistent) }
        set { fpsCapState.store(newValue, ordering: .sequentiallyConsistent) }
    }

    private let fpsCapState = Atomic<Int>(0)
    private let frameScheduled = Atomic<Bool>(false)
    /// The size onSizeChanged() last reported: Android's view starts at none.
    private var viewportSize = CGSize.zero

    /// GLCanvas3D::on_idle() with an FPS cap: a frame asked for sooner than the
    /// cap allows after the last one started waits for the rest of the interval.
    nonisolated override func requestRender() {
        let cap = fpsCap
        if cap <= 0 { return super.requestRender() }
        let minFrameTime = 1_000_000_000 / Int64(cap)
        let elapsed = Int64(DispatchTime.now().uptimeNanoseconds) - renderer.lastFrameStart
        if elapsed >= minFrameTime { return super.requestRender() }
        if !frameScheduled.compareExchange(expected: false, desired: true, ordering: .sequentiallyConsistent).exchanged { return }
        let waitMs = max(1, Int64(ceil(Double(minFrameTime - elapsed) / 1_000_000.0)))
        // postDelayed(): on the main thread.
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(waitMs))) { [self] in
            frameScheduled.store(false, ordering: .sequentiallyConsistent)
            renderNow()
        }
    }

    private nonisolated func renderNow() {
        super.requestRender()
    }

    /// iOS: there is no Context to take; the renderer reads its shaders from the package (context.assets).
    init(samples: Int) {
        let renderer = PlateRenderer()
        self.renderer = renderer
        super.init(renderer: renderer, samples: samples)
        controller = PlateViewController(self, renderer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// onSizeChanged(): the drawable's size in pixels, which the controller's camera takes.
    override func layoutSubviews() {
        super.layoutSubviews()
        let size = drawableSize
        if size == viewportSize { return }
        viewportSize = size
        controller.setViewport(Int(size.width), Int(size.height))
    }

    /// onDetachedFromWindow(): out of a window, once the GL thread has ended.
    override func didMoveToWindow() {
        // Waits for the GL thread to end, which destroys the context.
        super.didMoveToWindow()
        if window == nil { renderer.releaseLayers() }
    }
}

// MultisampleConfigChooser has no counterpart: OrcaGLView asks for RGBA 8888,
// a 24-bit depth and an 8-bit stencil buffer itself, as OrcaSlicer's canvas
// asks for them (OpenGLManager::create_wxglcanvas()), and clamps the samples
// to GL_MAX_SAMPLES rather than falling back to no multisampling
// (OpenGLManager::can_multisample()); iOS's OpenGL ES 3.0 has the stencil, so
// nothing falls back to none.
