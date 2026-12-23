// Port of :feature:prepare PrepareUiState.kt of the Android version. The cut
// gizmo's state (CutMode, CutConnectorSettings, CutSnapshot, CutKind) is in
// PrepareUiState+Cut.swift.

import CoreModel
import CoreUI
import Domain
import Foundation
import RenderScene

/// An object's instance offset, which OrcaSlicer's move window shows as its position, in millimetres.
public struct ObjectPosition: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public subscript(axis: Int) -> Double {
        switch axis {
        case 0: x
        case 1: y
        default: z
        }
    }
}

/// One copy of an object on the plate, as the 3D view draws and numbers them.
public struct SceneCopy: Hashable, Sendable {
    public var id: PlateInstanceId
    public var plateObject: PlateObject
    public var instance: PlateInstance

    public init(id: PlateInstanceId, plateObject: PlateObject, instance: PlateInstance) {
        self.id = id
        self.plateObject = plateObject
        self.instance = instance
    }
}

/// A message of the plate's validation as its notification shows it
/// (NotificationManager::push_validate_error_notification() and
/// Plater::priv::process_validation_warning()): the [text], and what "Jump to"
/// goes to — the [target] object or copy it is about, which it selects and
/// names, and the setting [option] it names (opt_key).
public struct ValidationNotice: Hashable, Sendable {
    public var text: String
    public var target: PlateInstanceId?
    public var targetObject: PlateObject?
    /// The message is about one copy of the object, not the object as a whole.
    public var copy: Bool
    public var option: String

    public init(
        text: String,
        target: PlateInstanceId? = nil,
        targetObject: PlateObject? = nil,
        copy: Bool = false,
        option: String = ""
    ) {
        self.text = text
        self.target = target
        self.targetObject = targetObject
        self.copy = copy
        self.option = option
    }
}

private func notice(_ message: PlateValidationMessage, _ objects: [PlateObject]) -> ValidationNotice {
    let target = objects.getOrNull(message.objectIndex)
    return ValidationNotice(
        text: message.text,
        target: target.map { PlateInstanceId(mesh: $0.mesh, instance: max(message.instanceIndex, 0)) },
        targetObject: target,
        copy: target != nil && message.instanceIndex >= 0,
        option: message.option
    )
}

/// A notification of the sliced plate with the object, still on the plate, its "Jump to" selects.
public struct SliceNoticeView: Hashable, Sendable {
    public var notice: SliceNotice
    public var jump: ValidationNotice?

    public init(notice: SliceNotice, jump: ValidationNotice?) {
        self.notice = notice
        self.jump = jump
    }
}

/// The object of the plate [notice] names among the [sliced] ones, as it stands now among [objects].
private func sliceNotice(_ notice: SliceNotice, _ sliced: [PlateObject], _ objects: [PlateObject]) -> SliceNoticeView {
    let mesh = sliced.getOrNull(notice.objectIndex)?.mesh
    let target = mesh.flatMap { mesh in objects.first { plateObject in plateObject.mesh == mesh } }
    return SliceNoticeView(
        notice: notice,
        jump: target.map {
            ValidationNotice(
                text: "",
                target: PlateInstanceId(mesh: $0.mesh, instance: max(notice.instanceIndex, 0)),
                targetObject: $0,
                copy: notice.instanceIndex >= 0
            )
        }
    )
}

public struct PrepareUiState: Hashable, Sendable {
    /// The printer's plate for the 3D view; null until the engine described it.
    @Boxed public var plate: PlateDescription?
    /// The plate is busy adding objects, while no load's progress dialog shows over the app.
    public var importing: Bool
    /// The objects on the plate, as the 3D view shows them.
    public var sceneObjects: [PlateObject]
    /// Every copy on the plate, in the order the 3D view draws them.
    public var sceneCopies: [SceneCopy]
    /// Index of the object the tools work on; null when none or several are selected.
    public var selectedObject: Int?
    /// Every selected object, which the 3D view draws as selected.
    public var selectedObjects: Set<Int>
    /// MenuFactory::multi_selection_menu() while the selection holds several objects whole; null otherwise.
    public var selectionMenu: SelectionMenuState?
    /// The open gizmo; gizmos need a selected object on a plate that can change.
    public var gizmo: PlateGizmo?
    /// The faces the selected object can lie on while "Lay on face" is open.
    public var flatteningPlanes: [FlatteningPlane]
    /// The colour painting tool, while it is open on an object.
    @Boxed public var painting: PaintingMode?
    /// The cut gizmo, while it is open on a copy.
    @Boxed public var cut: CutMode?
    /// The variable layer height, while it is on and the plate can change.
    @Boxed public var layerEditing: LayerEditingMode?
    /// The text tool (GLGizmoEmboss), while it is open on a text volume.
    @Boxed public var text: TextMode?
    /// The SVG tool (GLGizmoSVG), while it is open on an SVG volume.
    @Boxed public var svg: SvgMode?
    /// What the object list asks of the text or SVG tool, which the canvas places.
    public var embossRequest: EmbossRequest?
    /// PlateState.zoomToSelection: a row of the object list activated, each change framing the selection.
    public var zoomToSelection: Int
    /// PlateState.projectResets: a project started or opened, each change
    /// turning the camera to it; [projectOpened] while the project came from a
    /// file, with its objects or its document, rather than New Project.
    public var projectResets: Int
    public var projectOpened: Bool
    /// The measuring tool (GLGizmoMeasure), while it is open.
    @Boxed public var measure: MeasureMode?
    /// The copies the measuring tool measures: the selected ones.
    public var measuredCopies: Set<PlateInstanceId>
    /// The meshes of the volumes it measures when the selection is a part; null for all of the copies' volumes.
    public var measuredVolumes: Set<ScenePath>?
    /// GLGizmoMeasure::on_is_activable(): something is selected to measure.
    public var canMeasure: Bool
    /// GLGizmoAssembly::on_is_activable(): at least two volumes are selected.
    public var canAssemble: Bool
    /// The brim ears tool (GLGizmoBrimEars), while it is open.
    @Boxed public var brimEars: BrimEarsMode?
    /// GLGizmoBrimEars::on_is_activable(): a single copy is selected whole.
    public var canEditBrimEars: Bool
    /// The mesh boolean tool (GLGizmoMeshBoolean), while it is open.
    public var meshBoolean: MeshBooleanMode?
    /// GLGizmoMeshBoolean::on_is_activable(): a single copy is selected whole, of an object of several volumes.
    public var canMeshBoolean: Bool
    /// The assembly view (AssembleView), while it shows in the 3D view's place.
    public var assemblyView: AssemblyViewMode?
    /// Plater::priv::has_assemble_view(): a copy has a place in the assembly view, which the toolbar's "Assembly View" opens.
    public var canOpenAssemblyView: Bool
    /// Plater::can_layers_editing(): the toolbar's "Variable layer height" can open on the selection.
    public var canEditLayers: Bool
    /// The wipe tower of the plate; null when the plate prints with one filament.
    public var wipeTower: WipeTower?
    /// The tower the last slice built, which the plate shows once it is sliced.
    public var builtWipeTower: ScenePath?
    /// The colour of every filament of the plate, which the tower takes its own from.
    public var filamentColors: [ColorRgba]
    /// What the sidebar calls every filament of the plate: its preset, as its combo box shows it.
    public var filamentNames: [String]
    /// The displayed type of every filament of the plate, which the assembly view's filament buttons show.
    public var filamentDisplayTypes: [String]
    /// The tower as the engine last described it, which the object menu's Flush Options go by.
    public var flushing: WipeTower
    /// What "Copy Process Settings" took.
    public var settingsClipboard: SettingsClipboard?
    /// The height ranges the object list copied, which Paste puts into the selected object.
    public var listClipboard: ListClipboard?
    /// The height range the object list edits, which the 3D view draws (Selection::render_sidebar_layers_hints()).
    public var layerRangeHint: LayerRangeHint?
    /// The Simplify gizmo, while it is open on a volume.
    @Boxed public var simplify: SimplifyMode?
    /// The meshes the 3D view draws with their triangle edges over them (the gizmo's "Show wireframe").
    public var wireframes: Set<ScenePath>
    /// The texture tool's "Adjust placement" handle while it is on.
    @Boxed public var textureAdjust: TextureAdjustView?
    /// The texture tool's Fast, Checker or Distortion view, its UV editor's islands and its seams on the model.
    @Boxed public var textureView: TextureView?
    /// The canvas's "Overhangs": slope.normal_z, which the support settings give; null until the engine answered.
    public var overhangNormalZ: Float?
    /// The copies of the current plate, by their index among [sceneCopies], which the canvas's labels name.
    public var currentPlateCopies: Set<Int>
    /// The labels' "Sequence#": each copy's place in the print order, -1 for one not printed; empty while the plate prints by layer.
    public var printSequence: [Int]
    /// The plate's validation (Plater::priv::update_background_process()): its error and its warnings.
    @Boxed public var validationError: ValidationNotice?
    public var validationWarnings: [ValidationNotice]
    /// The notifications of the current plate's G-code, with the objects their "Jump to" selects.
    public var sliceNotices: [SliceNoticeView]
    /// The process names post-processing scripts, which the G-code was sliced without.
    public var postProcessSkipped: Bool
    /// GLCanvas3D::reload_scene()'s warnings of the plate's filaments.
    public var plateNotices: [PlateNotice]
    /// EWarning::PrimeTowerOutside: the tower of the current plate's slice reaches beyond the plate.
    public var primeTowerOutside: Bool
    /// PlateState.seqPrintInfo: the advice to arrange a plate printed by object.
    public var seqPrintInfo: Bool
    /// PlateState.exportFinished: the file the last export wrote, while its notification shows.
    public var exportFinished: String?
    /// The engine's notices OrcaSlicer shows here rather than as message boxes (SettingsDialog.notificationLevel).
    public var noticeNotifications: [SettingsDialog]
    /// PlateState.simplifySuggestions: the objects advised to be simplified.
    public var simplifySuggestions: [PlateObject]
    /// PlateState.profileUpdates: "Configuration can update now." shows while it is notified.
    public var profileUpdates: ProfileUpdatesNotice?
    /// PlateState.profileUpdatesInstalled: the packages a forced update installed.
    public var profileUpdatesInstalled: [ProfileUpdate]
    /// The sequential printing's clearances while the validation fails.
    public var clearance: PlateClearance?
    /// The extruder's clearance heights while the current plate prints by
    /// object (its print_sequence, or the process preset's); null while it
    /// prints by layer.
    public var sequentialPrint: ExtruderClearance?
    /// GLCanvas3D::update_sequential_clearance()'s outlines of the copies, by their index, from the plate's validation.
    public var copyClearances: [CopyClearance]
    /// PartPlate::get_bed_type() of the current plate: its own plate type, or the project's.
    public var bedType: String?
    /// GizmoObjectManipulation::get_coordinates_type(): what the open move,
    /// rotation or scale window shows, else what they showed last, which the
    /// selection's box stands in.
    public var selectionCoordinates: CoordinateSystem
    public var arrangeOptionsOpen: Bool
    public var arrangeSettings: ArrangeSettings
    /// _render_arrange_menu()'s has_lidar: a Bambu Lab printer that scans its
    /// first layer (scan_first_layer), whose window offers "Avoid extrusion
    /// calibration region"; null until the printer's settings are known.
    public var lidar: Bool?
    /// The arrangement, orientation or bed fill that runs, as its progress notification shows it; null for none.
    public var plateJob: PlateJobProgress?
    /// "Arranging...": the number of the job that pushed it; null while it does not show.
    public var arrangeOngoing: Int64?
    /// The objects without area the last arrangement left out, each with its warning.
    public var zeroSizeObjects: [String]
    /// What Copy and Cut took, which Paste puts on the plate.
    @Boxed public var clipboard: PlateClipboard?
    /// Plater::can_undo() and can_redo().
    public var canUndo: Bool
    public var canRedo: Bool
    /// Where every plate stands (PartPlateList), and the one the view works on.
    public var plateOrigins: [Point2]
    public var currentPlate: Int
    /// Plater::can_add_plate() and can_delete_plate().
    public var canAddPlate: Bool
    public var canDeletePlate: Bool
    /// The plates' names, empty for one the user did not name, and the locked plates.
    public var plateNames: [String]
    public var lockedPlates: Set<Int>
    /// The plates with settings of their own (PartPlate's settings icon).
    public var customizedPlates: Set<Int>
    /// What PlateSettingsDialog shows for the current plate.
    public var plateSettings: PlateSettingsChoice
    /// An IDEX/IQEX printer's modes a plate can be set to, Primary first; empty for another printer.
    public var imexModes: [ImexModeChoice]
    /// The mode the current plate stores (PartPlate::get_imex_mode()).
    public var plateImexMode: String
    /// The mode every plate prints in (PartPlate::get_effective_imex_mode()), whose zones and icon it shows.
    public var plateImexModes: [String]
    /// PartPlate::has_imex_multimaterial_conflict() of the current plate: its mode icon's warning badge.
    public var imexConflict: Bool
    /// The printer's toolhead collision volumes on the plates beside their
    /// geometry: the prisms' heights, the nozzles' border colours and the
    /// copies' red intersections (PartPlate::render_exclusion_volume_previews()
    /// and render_exclusion_volume_intersections()); the View menu's "Show all
    /// collision volumes" is the screen's.
    public var exclusion: PlateExclusion
    /// The ghosts of the current plate's secondary IDEX/IQEX heads (PartPlate::get_imex_ghost_volumes()); null for none.
    public var imexGhosts: ImexGhosts?
    /// What the canvas's center of mass markers weigh (GLCanvas3D::CenterOfMass),
    /// once the engine worked it out while "Center of mass" is on; null while
    /// a tool but the move, rotate, scale and lay on face ones works on the
    /// surface a marker would cover, and in the assembly view.
    public var centerOfMass: CenterOfMassView?
    /// Plater::is_show_xray(): the canvas menu's "X-Ray".
    public var xray: Bool
    /// What a tap on a ghost of each head shows (Plater::format_imex_ghost_tooltip(), on_imex_ghost_click()).
    public var imexGhostTooltips: LinkedHashMap<Int, ImexGhostTooltip>
    /// PlateSettingsDialog opens with the filament sequences alone (PlateState.layerSequencePrompt).
    public var layerSequencePrompt: Bool
    /// GLGizmoCut3D::on_is_selectable(): the toolbar has Cut unless the app is in simple mode.
    public var cutSelectable: Bool
    /// wxGetApp().get_mode() != comSimple: the text and SVG tools offer "Modifier" among their operations.
    public var modifiersOffered: Bool
    public var bedTypes: [BedTypeChoice]
    /// PlateSettingsDialog chooses a plate's own type: a Bambu Lab printer.
    public var plateBedTypeSelectable: Bool
    /// The current plate prints in spiral vase mode, its own or the process preset's.
    public var spiralVaseMode: Bool
    /// The printer's structure is I3 (printer_structure).
    public var printerI3: Bool
    /// What the info notification shows of the selection (Plater::show_object_info()); null for nothing.
    @Boxed public var objectInfo: ObjectInfo?
    /// Several copies selected together in the 3D view, which the gizmos and
    /// their windows work on as one ("Group Operations"); null otherwise.
    @Boxed public var group: GroupSelection?
    /// Position of the selected object; of the wipe tower's box centre while the tower is selected.
    public var selectedPosition: ObjectPosition?
    /// Selection::is_wipe_tower(): the tower is the picked volume.
    public var wipeTowerSelected: Bool
    /// What the tools' on_is_activable() say of the selection.
    public var tools: ToolActivity
    /// The move window shows "Object coordinates" for the selected copy (ECoordinatesType::Instance).
    public var moveObjectCoordinates: Bool
    /// The move window offers "Object coordinates": one copy is selected, not the wipe tower.
    public var canMoveObjectCoordinates: Bool
    /// The move gizmo's reference system in object coordinates: the copy's placement (or its place in the assembly).
    public var moveFrame: Transform3?
    /// Selection::Volume: the volume of the one selected copy the object list
    /// selected alone, which the move gizmo and its window move ("Volume
    /// Operations"); null while copies are selected.
    @Boxed public var selectedVolume: SelectedVolume?
    /// Selection::is_multiple_volume(): the volumes of the selected copy's
    /// object selected together, which the canvas's menu of several volumes is
    /// for; empty for none or one.
    public var volumeGroup: [ObjectPartId]
    /// The volumes drawn selected besides: the connectors of the copy while the list selected them.
    public var highlightedVolumes: Set<String>
    /// UpdatedItemsInfo: the objects the last load brought as parts of a cut object, and the loads that told of them.
    public var cutPartsLoaded: Int
    public var cutPartsLoads: Int
    /// The scale window's coordinates for the selected volume; null while copies are selected (world coordinates).
    public var scaleCoordinates: CoordinateSystem?
    /// The scale gizmo of the selected volume, once the engine measured it.
    @Boxed public var volumeScale: VolumeScaleFrame?
    /// A tool of the canvas is open (PrepareViewState.gizmoOpen), which stays
    /// so while the engine rewrites what the tool works on.
    public var toolOpen: Bool
    /// The "Section view" of the painting tool on the painted copy, or of the brim ears tool on its copy.
    ///
    /// Selection::get_bounding_sphere() of the selected volume, which its
    /// rotation turns it about: the engine's, or in the assembly view where the
    /// volume stands there with the explosion (GLVolume::world_matrix()).
    public var volumeSphere: BoundingSphere?
    @Boxed public var paintSection: PaintSectionView?
    /// The section view of the canvas that shows: the assembly view's own, else the one shared with Preview.
    public var section: SectionView
    /// That section view as the 3D view draws it, with the plane over the plate's objects and their cut faces.
    @Boxed public var canvasSection: CanvasSectionView?
    /// GLGizmoMmuSegmentation::update_used_filaments(): the filaments, 0-based,
    /// the painted object uses, as its model parts' own and as paint.
    public var paintedFilaments: [Int]
    /// Rotation of the selected object in degrees, as the rotation window shows it.
    public var selectedRotation: Vector3?
    /// GizmoObjectManipulation::update_reset_buttons_visibility(): the rotation differs from when the tool opened.
    public var canResetRotation: Bool
    /// ... and from no rotation.
    public var canResetRotationToZero: Bool
    /// Scale ratios of the selected object in percent and its size, as the scale window shows them.
    public var selectedScale: Vector3?
    public var selectedSize: Vector3?
    public var uniformScale: Bool
    /// GLCanvas3D::EWarning::ObjectClashed: an object lies across the plate boundary or above the build height.
    public var objectClashed: Bool
    /// ObjectFilamentResults::partly_outside_objects of check_outside_state():
    /// the objects with a printable copy across the plate's boundary or above
    /// its height, which construct_error_string() names.
    public var clashedObjects: [PlateObject]
    public var slicing: PlateSlicing?
    /// PlateState.slicesCompleted, which "Slice ok." follows.
    public var slicesCompleted: Int
    /// PlateState.slicesCancelled, which "Slicing Canceled" follows.
    public var slicesCancelled: Int
    public var problem: PlateProblem?
    public var canEditPlate: Bool
    public var canSlice: Bool
    /// What the slice button slices, and whether it can now (MainFrame::get_enable_slice_status).
    public var sliceMode: SliceMode
    public var sliceEnabled: Bool

    public init(
        plate: PlateDescription?,
        importing: Bool,
        sceneObjects: [PlateObject],
        sceneCopies: [SceneCopy] = [],
        selectedObject: Int?,
        selectedObjects: Set<Int> = [],
        selectionMenu: SelectionMenuState? = nil,
        gizmo: PlateGizmo?,
        flatteningPlanes: [FlatteningPlane],
        painting: PaintingMode? = nil,
        cut: CutMode? = nil,
        layerEditing: LayerEditingMode? = nil,
        text: TextMode? = nil,
        svg: SvgMode? = nil,
        embossRequest: EmbossRequest? = nil,
        zoomToSelection: Int = 0,
        projectResets: Int = 0,
        projectOpened: Bool = false,
        measure: MeasureMode? = nil,
        measuredCopies: Set<PlateInstanceId> = [],
        measuredVolumes: Set<ScenePath>? = nil,
        canMeasure: Bool = false,
        canAssemble: Bool = false,
        brimEars: BrimEarsMode? = nil,
        canEditBrimEars: Bool = false,
        meshBoolean: MeshBooleanMode? = nil,
        canMeshBoolean: Bool = false,
        assemblyView: AssemblyViewMode? = nil,
        canOpenAssemblyView: Bool = false,
        canEditLayers: Bool = false,
        wipeTower: WipeTower? = nil,
        builtWipeTower: ScenePath? = nil,
        filamentColors: [ColorRgba] = [],
        filamentNames: [String] = [],
        filamentDisplayTypes: [String] = [],
        flushing: WipeTower = WipeTower(),
        settingsClipboard: SettingsClipboard? = nil,
        listClipboard: ListClipboard? = nil,
        layerRangeHint: LayerRangeHint? = nil,
        simplify: SimplifyMode? = nil,
        wireframes: Set<ScenePath> = [],
        textureAdjust: TextureAdjustView? = nil,
        textureView: TextureView? = nil,
        overhangNormalZ: Float? = nil,
        currentPlateCopies: Set<Int> = [],
        printSequence: [Int] = [],
        validationError: ValidationNotice? = nil,
        validationWarnings: [ValidationNotice] = [],
        sliceNotices: [SliceNoticeView] = [],
        postProcessSkipped: Bool = false,
        plateNotices: [PlateNotice] = [],
        primeTowerOutside: Bool = false,
        seqPrintInfo: Bool = false,
        exportFinished: String? = nil,
        noticeNotifications: [SettingsDialog] = [],
        simplifySuggestions: [PlateObject] = [],
        profileUpdates: ProfileUpdatesNotice? = nil,
        profileUpdatesInstalled: [ProfileUpdate] = [],
        clearance: PlateClearance? = nil,
        sequentialPrint: ExtruderClearance? = nil,
        copyClearances: [CopyClearance] = [],
        bedType: String? = nil,
        selectionCoordinates: CoordinateSystem = .world,
        arrangeOptionsOpen: Bool,
        arrangeSettings: ArrangeSettings,
        lidar: Bool? = nil,
        plateJob: PlateJobProgress? = nil,
        arrangeOngoing: Int64? = nil,
        zeroSizeObjects: [String] = [],
        clipboard: PlateClipboard? = nil,
        canUndo: Bool = false,
        canRedo: Bool = false,
        plateOrigins: [Point2] = [Point2(x: 0.0, y: 0.0)],
        currentPlate: Int = 0,
        canAddPlate: Bool = false,
        canDeletePlate: Bool = false,
        plateNames: [String] = [""],
        lockedPlates: Set<Int> = [],
        customizedPlates: Set<Int> = [],
        plateSettings: PlateSettingsChoice = PlateSettingsChoice(),
        imexModes: [ImexModeChoice] = [],
        plateImexMode: String = Imex.primary,
        plateImexModes: [String] = [],
        imexConflict: Bool = false,
        exclusion: PlateExclusion = PlateExclusion(),
        imexGhosts: ImexGhosts? = nil,
        centerOfMass: CenterOfMassView? = nil,
        xray: Bool = false,
        imexGhostTooltips: LinkedHashMap<Int, ImexGhostTooltip> = [:],
        layerSequencePrompt: Bool = false,
        cutSelectable: Bool = true,
        modifiersOffered: Bool = true,
        bedTypes: [BedTypeChoice] = [],
        plateBedTypeSelectable: Bool = false,
        spiralVaseMode: Bool = false,
        printerI3: Bool = false,
        objectInfo: ObjectInfo? = nil,
        group: GroupSelection? = nil,
        selectedPosition: ObjectPosition?,
        wipeTowerSelected: Bool = false,
        tools: ToolActivity = ToolActivity(),
        moveObjectCoordinates: Bool = false,
        canMoveObjectCoordinates: Bool = false,
        moveFrame: Transform3? = nil,
        selectedVolume: SelectedVolume? = nil,
        volumeGroup: [ObjectPartId] = [],
        highlightedVolumes: Set<String> = [],
        cutPartsLoaded: Int = 0,
        cutPartsLoads: Int = 0,
        scaleCoordinates: CoordinateSystem? = nil,
        volumeScale: VolumeScaleFrame? = nil,
        toolOpen: Bool = false,
        volumeSphere: BoundingSphere? = nil,
        paintSection: PaintSectionView? = nil,
        section: SectionView = SectionView(),
        canvasSection: CanvasSectionView? = nil,
        paintedFilaments: [Int] = [],
        selectedRotation: Vector3?,
        canResetRotation: Bool,
        canResetRotationToZero: Bool,
        selectedScale: Vector3?,
        selectedSize: Vector3?,
        uniformScale: Bool,
        objectClashed: Bool,
        clashedObjects: [PlateObject] = [],
        slicing: PlateSlicing?,
        slicesCompleted: Int = 0,
        slicesCancelled: Int = 0,
        problem: PlateProblem?,
        canEditPlate: Bool,
        canSlice: Bool,
        sliceMode: SliceMode = .plate,
        sliceEnabled: Bool = false
    ) {
        self.plate = plate
        self.importing = importing
        self.sceneObjects = sceneObjects
        self.sceneCopies = sceneCopies
        self.selectedObject = selectedObject
        self.selectedObjects = selectedObjects
        self.selectionMenu = selectionMenu
        self.gizmo = gizmo
        self.flatteningPlanes = flatteningPlanes
        self.painting = painting
        self.cut = cut
        self.layerEditing = layerEditing
        self.text = text
        self.svg = svg
        self.embossRequest = embossRequest
        self.zoomToSelection = zoomToSelection
        self.projectResets = projectResets
        self.projectOpened = projectOpened
        self.measure = measure
        self.measuredCopies = measuredCopies
        self.measuredVolumes = measuredVolumes
        self.canMeasure = canMeasure
        self.canAssemble = canAssemble
        self.brimEars = brimEars
        self.canEditBrimEars = canEditBrimEars
        self.meshBoolean = meshBoolean
        self.canMeshBoolean = canMeshBoolean
        self.assemblyView = assemblyView
        self.canOpenAssemblyView = canOpenAssemblyView
        self.canEditLayers = canEditLayers
        self.wipeTower = wipeTower
        self.builtWipeTower = builtWipeTower
        self.filamentColors = filamentColors
        self.filamentNames = filamentNames
        self.filamentDisplayTypes = filamentDisplayTypes
        self.flushing = flushing
        self.settingsClipboard = settingsClipboard
        self.listClipboard = listClipboard
        self.layerRangeHint = layerRangeHint
        self.simplify = simplify
        self.wireframes = wireframes
        self.textureAdjust = textureAdjust
        self.textureView = textureView
        self.overhangNormalZ = overhangNormalZ
        self.currentPlateCopies = currentPlateCopies
        self.printSequence = printSequence
        self.validationError = validationError
        self.validationWarnings = validationWarnings
        self.sliceNotices = sliceNotices
        self.postProcessSkipped = postProcessSkipped
        self.plateNotices = plateNotices
        self.primeTowerOutside = primeTowerOutside
        self.seqPrintInfo = seqPrintInfo
        self.exportFinished = exportFinished
        self.noticeNotifications = noticeNotifications
        self.simplifySuggestions = simplifySuggestions
        self.profileUpdates = profileUpdates
        self.profileUpdatesInstalled = profileUpdatesInstalled
        self.clearance = clearance
        self.sequentialPrint = sequentialPrint
        self.copyClearances = copyClearances
        self.bedType = bedType
        self.selectionCoordinates = selectionCoordinates
        self.arrangeOptionsOpen = arrangeOptionsOpen
        self.arrangeSettings = arrangeSettings
        self.lidar = lidar
        self.plateJob = plateJob
        self.arrangeOngoing = arrangeOngoing
        self.zeroSizeObjects = zeroSizeObjects
        self.clipboard = clipboard
        self.canUndo = canUndo
        self.canRedo = canRedo
        self.plateOrigins = plateOrigins
        self.currentPlate = currentPlate
        self.canAddPlate = canAddPlate
        self.canDeletePlate = canDeletePlate
        self.plateNames = plateNames
        self.lockedPlates = lockedPlates
        self.customizedPlates = customizedPlates
        self.plateSettings = plateSettings
        self.imexModes = imexModes
        self.plateImexMode = plateImexMode
        self.plateImexModes = plateImexModes
        self.imexConflict = imexConflict
        self.exclusion = exclusion
        self.imexGhosts = imexGhosts
        self.centerOfMass = centerOfMass
        self.xray = xray
        self.imexGhostTooltips = imexGhostTooltips
        self.layerSequencePrompt = layerSequencePrompt
        self.cutSelectable = cutSelectable
        self.modifiersOffered = modifiersOffered
        self.bedTypes = bedTypes
        self.plateBedTypeSelectable = plateBedTypeSelectable
        self.spiralVaseMode = spiralVaseMode
        self.printerI3 = printerI3
        self.objectInfo = objectInfo
        self.group = group
        self.selectedPosition = selectedPosition
        self.wipeTowerSelected = wipeTowerSelected
        self.tools = tools
        self.moveObjectCoordinates = moveObjectCoordinates
        self.canMoveObjectCoordinates = canMoveObjectCoordinates
        self.moveFrame = moveFrame
        self.selectedVolume = selectedVolume
        self.volumeGroup = volumeGroup
        self.highlightedVolumes = highlightedVolumes
        self.cutPartsLoaded = cutPartsLoaded
        self.cutPartsLoads = cutPartsLoads
        self.scaleCoordinates = scaleCoordinates
        self.volumeScale = volumeScale
        self.toolOpen = toolOpen
        self.volumeSphere = volumeSphere
        self.paintSection = paintSection
        self.section = section
        self.canvasSection = canvasSection
        self.paintedFilaments = paintedFilaments
        self.selectedRotation = selectedRotation
        self.canResetRotation = canResetRotation
        self.canResetRotationToZero = canResetRotationToZero
        self.selectedScale = selectedScale
        self.selectedSize = selectedSize
        self.uniformScale = uniformScale
        self.objectClashed = objectClashed
        self.clashedObjects = clashedObjects
        self.slicing = slicing
        self.slicesCompleted = slicesCompleted
        self.slicesCancelled = slicesCancelled
        self.problem = problem
        self.canEditPlate = canEditPlate
        self.canSlice = canSlice
        self.sliceMode = sliceMode
        self.sliceEnabled = sliceEnabled
    }

    /// GLGizmoBase::on_is_activable() for the manipulation gizmos: an object is selected.
    public var canManipulate: Bool { selectedObject != nil && canEditPlate }

    /// EWarning::SomethingNotShown of toggle_model_objects_visibility(): a tool
    /// that shows its object alone (the InstancesHider of the painting tools,
    /// the cut, the brim ears and the mesh boolean) is open while the project
    /// has another object or copy.
    public var somethingNotShown: Bool {
        (painting != nil || cut != nil || brimEars != nil || meshBoolean != nil) &&
            (sceneObjects.count > 1 || (sceneObjects.first?.instances.count ?? 0) > 1)
    }

    /// The manipulation gizmos' on_is_activable() ([ToolActivity.allows]) while the plate can change.
    public func canOpen(_ gizmo: PlateGizmo) -> Bool { canEditPlate && tools.allows(gizmo) }

    /// GLGizmoCut3D::on_is_activable() while the plate can change.
    public var canCut: Bool { canEditPlate && tools.cut }

    /// GLGizmoMmuSegmentation::on_is_activable(): a copy or a volume of it, and more than one filament.
    public var canPaint: Bool { canEditPlate && tools.colorPainting }

    /// GLGizmoPainterBase::on_is_activable() of the support, seam and fuzzy skin painting: a single full instance.
    public var canPaintFacets: Bool { canEditPlate && tools.singleFullInstance }

    /// Plater::can_arrange(), which also enables auto orient: the plate has
    /// objects. The jobs start from settled placements.
    public var canArrange: Bool { !sceneObjects.isEmpty && canEditPlate && !sceneObjects.contains(where: { $0.placing }) }

    /// Plater::can_paste_from_clipboard() with nothing held: objects the
    /// clipboard holds, which go on the plate; volumes need an object to join.
    public var canPasteOnPlate: Bool {
        let objects = if case .objects? = clipboard { true } else { false }
        return canEditPlate && (objects || listClipboard?.holdsRanges == true && selectedPlateObject != nil)
    }

    /// Whether another copy can be made of the selected one (Plater::can_increase_instances): no part of a cut.
    public var canCopy: Bool {
        selectedCopy != nil && canEditPlate && (selectedCopy?.plateObject.instances ?? []).allSatisfy { $0.printable } &&
            selectedCopy?.plateObject.isCut != true
    }

    /// ... and whether the selected copy can go (Plater::can_decrease_instances).
    public var canRemoveCopy: Bool { (selectedCopy?.plateObject.instances.count ?? 0) > 1 && canEditPlate && selectedCopy?.plateObject.isCut != true }

    /// Plater::can_split_to_objects() of the toolbar: ObjectList::is_splittable(true)
    /// of the selected object, which has parts or a mesh of several shells.
    public var canSplitToObjects: Bool { canEditPlate && selectedPlateObject.map { !$0.parts.isEmpty || $0.volume.splittable } == true }

    /// Plater::can_split_to_volumes(): the selected object is one mesh of several shells.
    public var canSplitToParts: Bool { canEditPlate && selectedPlateObject.map { $0.parts.isEmpty && $0.volume.splittable } == true }

    /// The object the info notification describes: Plater::show_object_info() for a single selected object.
    public var selectedPlateObject: PlateObject? { selectedObject.flatMap { sceneCopies.getOrNull($0) }?.plateObject }

    /// The copy the tools work on.
    public var selectedCopy: SceneCopy? { selectedObject.flatMap { sceneCopies.getOrNull($0) } }
}

/// What the Prepare page itself keeps: the open gizmo with its state. The
/// selected object is the plate's, since the settings of an object follow it.
///
/// One of OrcaSlicer's painting gizmos while it is open (GLGizmoPainterBase):
/// what it paints, the state the finger paints, the tool and its size.
public struct PaintingMode: Hashable, Sendable {
    /// The object being painted.
    public var mesh: ScenePath
    public var kind: PaintKind
    /// The state the finger paints ([PaintState]); for colour, the filament, 1-based; 0 takes the paint off.
    public var state: Int
    /// GLGizmoPainterBase::m_cursor_radius.
    public var radius: Double
    /// Every painting gizmo starts with the circle (m_current_tool).
    public var tool: PaintTool
    /// The angle the smart fill keeps to (m_smart_fill_angle), in degrees.
    public var fillAngle: Double
    /// "Highlight overhang areas" (m_highlight_by_angle_threshold_deg): facets
    /// overhanging more than this angle below the horizontal are highlighted,
    /// in degrees; 0 highlights none.
    public var highlightAngle: Double
    /// "On highlighted overhangs only" (m_paint_on_overhangs_only).
    public var overhangsOnly: Bool
    /// The gap fill's area (TriangleSelectorPatch::gap_area), in square millimetres.
    public var gapArea: Double
    /// "Vertical" (m_vertical_only): a stroke keeps to a screen column; "Horizontal" (m_horizontal_only), to a row.
    public var verticalOnly: Bool
    public var horizontalOnly: Bool
    /// The colour tool's "Edge detection" (m_detect_geometry_edge): its fill keeps to the smart fill angle.
    public var edgeDetection: Bool
    /// The height range's height in millimetres (m_cursor_height).
    public var cursorHeight: Double
    /// "Remap filaments" (m_extruder_remap): the filament, 0-based, each one
    /// becomes; none or the filament itself for one left as it is.
    public var remap: [Int]
    /// The fuzzy skin tool's warning: fuzzy skin is disabled for the object, by
    /// its settings or the process preset, so what is painted does not take effect.
    public var fuzzySkinDisabled: Bool
    /// Whether the model carries the tool's kind of paint at all, which "Erase all" takes off.
    public var painted: Bool
    /// Whether the tool can undo or redo a stroke, which the Undo and Redo buttons do while it is open.
    public var canUndo: Bool
    public var canRedo: Bool
    /// The tool's ObjectClipper, which follows the canvas section view: the
    /// plane the 3D view placed, and the cut the engine made.
    public var sectionPlane: ClippingPlane?
    public var section: ScenePath?
    /// The texture displacement tool's own state, while it is the tool (PaintKind.TEXTURE_DISPLACEMENT).
    public var texture: TextureToolMode?

    public init(
        mesh: ScenePath,
        kind: PaintKind = .color,
        state: Int = 1,
        radius: Double = 1.0,
        tool: PaintTool = .circle,
        fillAngle: Double = 30.0,
        highlightAngle: Double = 0.0,
        overhangsOnly: Bool = false,
        gapArea: Double = 0.0,
        verticalOnly: Bool = false,
        horizontalOnly: Bool = false,
        edgeDetection: Bool = true,
        cursorHeight: Double = 0.2,
        remap: [Int] = [],
        fuzzySkinDisabled: Bool = false,
        painted: Bool = false,
        canUndo: Bool = false,
        canRedo: Bool = false,
        sectionPlane: ClippingPlane? = nil,
        section: ScenePath? = nil,
        texture: TextureToolMode? = nil
    ) {
        self.mesh = mesh
        self.kind = kind
        self.state = state
        self.radius = radius
        self.tool = tool
        self.fillAngle = fillAngle
        self.highlightAngle = highlightAngle
        self.overhangsOnly = overhangsOnly
        self.gapArea = gapArea
        self.verticalOnly = verticalOnly
        self.horizontalOnly = horizontalOnly
        self.edgeDetection = edgeDetection
        self.cursorHeight = cursorHeight
        self.remap = remap
        self.fuzzySkinDisabled = fuzzySkinDisabled
        self.painted = painted
        self.canUndo = canUndo
        self.canRedo = canRedo
        self.sectionPlane = sectionPlane
        self.section = section
        self.texture = texture
    }

    /// ToolType::BRUSH: the strokes "Vertical" and "Horizontal" keep to a
    /// column or a row, but the height range's, which gizmo_event() takes
    /// before it applies them.
    public var brushing: Bool { tool == .brush || tool == .circle || tool == .triangle }

    /// get_cursor_radius_min(): GLGizmoSeam's and GLGizmoMmuSegmentation's own, GLGizmoPainterBase's for the others.
    public var radiusMin: Double {
        switch kind {
        case .seam: 0.05
        case .color: 0.1
        default: 0.4
        }
    }

    /// render_cursor(): the circle, the sphere or the height range of the
    /// brush, in the colour of the right mouse button while the finger paints
    /// as it would (blocking supports or the seam, taking fuzzy skin off);
    /// none for the fills, the triangles and the gap fill.
    public var cursor: PaintCursor? {
        let shape: PaintCursorShape
        switch tool {
        case .circle: shape = .circle
        case .brush: shape = .sphere
        case .heightRange: shape = .heightRange
        default: return nil
        }
        let rightButton = switch kind {
        case .supports, .seam: state == PaintState.blocker
        case .fuzzySkin, .textureDisplacement: state == PaintState.none
        case .color: false
        }
        return PaintCursor(shape: shape, radius: radius, height: cursorHeight, rightButton: rightButton)
    }
}

/// GLGizmoTextureDisplacement while it is open, over the painting tool that
/// paints the [activeSlot]'s mask: the object's layer stack, the texture
/// library, the default pipeline's quality, and the "Normal" view ([preview],
/// the painted parts as Bake would leave them, by volume; null while not
/// shown). [progress] is the view's or the bake's percentage while one runs;
/// [busy] while an edit, the view or the bake has the painting closed.
/// [picking] is the slot whose texture the library sheet picks, -1 for a new
/// layer, null while it is closed. [options] are the stack's own (Standard or
/// Pro, Pro's "Result"), [mesh] Pro mode's mesh preparation as the panel holds
/// it, and [subdivision] the subdivision's preview while it is shown
/// (m_subdivide_editing). [projectOnlyVisible] is the "From view" mapping's
/// "Project only on visible", [frame] the projection frame while it is open,
/// and [adjusting] the image-adjustment panel while it is open. [normalView]
/// is the "Normal" view turned on, which [autoUpdate] ("Auto") rebuilds as a
/// slider moves rather than once it is let go; [previewColors] are what that
/// view prints in colour. [wireframe] is the View row's "Wireframe",
/// [adjustPlacement] "Adjust placement" (m_adjust_texture_mode), and
/// [adjustNeedsPaint] that it was asked for on a layer with nothing painted.
/// [colors] to [maxMixes] are the colour card's; [ownerVolume] and
/// [handleHalf] where the handle of "Adjust placement" lies and its size.
/// [shadedView] is the View row's "Fast", "Checker" or "Distortion" in place
/// of "Normal", drawn from the engine's [viewFile]; [uvEditor] the UV
/// editor's pane while it shows, and [uvSeams] the active layer's seams on
/// the model. [islandSwitched] and [keepNormal] are IslandViewFollow's.
public struct TextureToolMode: Hashable, Sendable {
    public var layers: [TextureLayerState]
    public var activeSlot: Int
    public var library: [TextureLibraryEntry]
    public var refineMm: Double
    public var budgetK: Int
    public var recommendedRefineMm: Double
    public var recommendedBudgetK: Int
    public var baseTriangles: Int
    public var preview: LinkedHashMap<Int, ScenePath>?
    public var progress: Int?
    public var baking: Bool
    public var busy: Bool
    public var picking: Int?
    public var options: TextureStackOptions
    public var meanEdgeMm: Double
    public var paintedAreaMm2: Double
    public var hasModelUv: Bool
    public var mesh: TextureMeshControls
    public var subdivision: TextureSubdivision?
    public var projectOnlyVisible: Bool
    public var frame: TextureProjectionFrame?
    public var adjusting: TextureImageAdjusting?
    public var normalView: Bool
    public var autoUpdate: Bool
    public var previewColors: [TexturePreviewColor]
    public var wireframe: Bool
    public var adjustPlacement: Bool
    public var adjustNeedsPaint: Bool
    public var colors: Bool
    public var printableColors: Int
    public var colorFilaments: Int
    public var maxMixes: Int
    public var ownerVolume: Int
    public var handleHalf: Double
    public var shadedView: TextureViewKind?
    public var viewFile: ScenePath?
    public var uvEditor: TextureUvEditorMode?
    public var uvSeams: [Float]?
    /// Where the first model part's own coordinates, which the seams and the islands are in, lie in the frame its volume is drawn in.
    public var uvInObject: [Float]?
    public var islandSwitched: Bool
    public var keepNormal: Bool
    /// The islands of the active layer's unwrap the UV editor last made, -1 while there is none ("Not unwrapped yet").
    public var uvIslands: Int

    public init(
        layers: [TextureLayerState] = [],
        activeSlot: Int = -1,
        library: [TextureLibraryEntry] = [],
        refineMm: Double = 0.0,
        budgetK: Int = -1,
        recommendedRefineMm: Double = 0.0,
        recommendedBudgetK: Int = 0,
        baseTriangles: Int = 0,
        preview: LinkedHashMap<Int, ScenePath>? = nil,
        progress: Int? = nil,
        baking: Bool = false,
        busy: Bool = true,
        picking: Int? = nil,
        options: TextureStackOptions = TextureStackOptions(),
        meanEdgeMm: Double = 0.0,
        paintedAreaMm2: Double = 0.0,
        hasModelUv: Bool = false,
        mesh: TextureMeshControls = TextureMeshControls.standard(),
        subdivision: TextureSubdivision? = nil,
        projectOnlyVisible: Bool = false,
        frame: TextureProjectionFrame? = nil,
        adjusting: TextureImageAdjusting? = nil,
        normalView: Bool = false,
        autoUpdate: Bool = true,
        previewColors: [TexturePreviewColor] = [],
        wireframe: Bool = false,
        adjustPlacement: Bool = false,
        adjustNeedsPaint: Bool = false,
        colors: Bool = false,
        printableColors: Int = 0,
        colorFilaments: Int = 0,
        maxMixes: Int = 1,
        ownerVolume: Int = 0,
        handleHalf: Double = 1.0,
        shadedView: TextureViewKind? = nil,
        viewFile: ScenePath? = nil,
        uvEditor: TextureUvEditorMode? = nil,
        uvSeams: [Float]? = nil,
        uvInObject: [Float]? = nil,
        islandSwitched: Bool = false,
        keepNormal: Bool = false,
        uvIslands: Int = -1
    ) {
        self.layers = layers
        self.activeSlot = activeSlot
        self.library = library
        self.refineMm = refineMm
        self.budgetK = budgetK
        self.recommendedRefineMm = recommendedRefineMm
        self.recommendedBudgetK = recommendedBudgetK
        self.baseTriangles = baseTriangles
        self.preview = preview
        self.progress = progress
        self.baking = baking
        self.busy = busy
        self.picking = picking
        self.options = options
        self.meanEdgeMm = meanEdgeMm
        self.paintedAreaMm2 = paintedAreaMm2
        self.hasModelUv = hasModelUv
        self.mesh = mesh
        self.subdivision = subdivision
        self.projectOnlyVisible = projectOnlyVisible
        self.frame = frame
        self.adjusting = adjusting
        self.normalView = normalView
        self.autoUpdate = autoUpdate
        self.previewColors = previewColors
        self.wireframe = wireframe
        self.adjustPlacement = adjustPlacement
        self.adjustNeedsPaint = adjustNeedsPaint
        self.colors = colors
        self.printableColors = printableColors
        self.colorFilaments = colorFilaments
        self.maxMixes = maxMixes
        self.ownerVolume = ownerVolume
        self.handleHalf = handleHalf
        self.shadedView = shadedView
        self.viewFile = viewFile
        self.uvEditor = uvEditor
        self.uvSeams = uvSeams
        self.uvInObject = uvInObject
        self.islandSwitched = islandSwitched
        self.keepNormal = keepNormal
        self.uvIslands = uvIslands
    }

    public var active: TextureLayerState? { layers.first { $0.settings.slot == activeSlot } }

    /// The active layer is mapped with Unwrap (LSCM), which the UV editor, Checker and Distortion work on.
    public var unwrapLayer: Bool { active?.settings.projection == .lscm }

    /// island_highlight_selection(): the UV editor shows islands selected on an Unwrap layer, which the model shows too.
    public var islandsHighlighted: Bool { unwrapLayer && uvEditor.map { !$0.selection.isEmpty && $0.geometry != nil } == true }

    /// rebuild_preview() on a stroke's end: a view or the UV editor follows the paint; a finger marking seams painted none.
    public var followsStrokes: Bool {
        !(uvEditor?.markSeams == true && unwrapLayer) && (normalView || shadedView != nil || (uvEditor != nil && unwrapLayer))
    }

    /// any_part_painted(): Bake has something to bake.
    public var painted: Bool { layers.contains { $0.painted } }
}

/// The UV editor's pane (UVEditorPanel and its UVEditorCanvas) while it
/// shows: the engine's last word on it ([pane], push_uv_pane_state() and the
/// islands' placement), the unwrap's islands it holds ([geometry], kept while
/// the engine sends none anew), the height map under them ([background]);
/// the selection mode ([selectMode] 0 island, 1 vertex, 2 edge), the
/// selected islands with the one picked last ([primary], selected_island())
/// among them, Snap, "Mark seams" and "Path" with the path's start vertex
/// ([anchor]) and its edges ([ring]); whether the pane fills the screen
/// ([expanded]); the selected islands on the model ([highlight], triangles
/// in the first model part's coordinates); and an island gesture before it
/// is kept ([drag]).
public struct TextureUvEditorMode: Hashable, Sendable {
    public var pane: TextureUvFile?
    public var geometry: TextureUvGeometry?
    public var background: ScenePath?
    public var selectMode: Int
    public var selection: [Int]
    public var primary: Int
    public var snap: Bool
    public var markSeams: Bool
    public var seamPath: Bool
    public var anchor: Int
    public var ring: [Float]?
    public var expanded: Bool
    public var highlight: [Float]?
    public var drag: TextureUvDrag?

    public init(
        pane: TextureUvFile? = nil,
        geometry: TextureUvGeometry? = nil,
        background: ScenePath? = nil,
        selectMode: Int = 0,
        selection: [Int] = [],
        primary: Int = -1,
        snap: Bool = false,
        markSeams: Bool = false,
        seamPath: Bool = false,
        anchor: Int = -1,
        ring: [Float]? = nil,
        expanded: Bool = false,
        highlight: [Float]? = nil,
        drag: TextureUvDrag? = nil
    ) {
        self.pane = pane
        self.geometry = geometry
        self.background = background
        self.selectMode = selectMode
        self.selection = selection
        self.primary = primary
        self.snap = snap
        self.markSeams = markSeams
        self.seamPath = seamPath
        self.anchor = anchor
        self.ring = ring
        self.expanded = expanded
        self.highlight = highlight
        self.drag = drag
    }

    /// UVEditorCanvas::has_islands()
    public var hasIslands: Bool { pane?.unwrapped == true && geometry != nil && (pane?.islandCount ?? 0) > 0 }
}

/// An island gesture in the UV editor (on_island_edited()), on the [island]
/// picked with the [selection]: so far moved by [offsetU] and [offsetV]
/// (unwrap millimetres), turned by [rotation] degrees and scaled by [scale].
public struct TextureUvDrag: Hashable, Sendable {
    public var island: Int
    public var selection: [Int]
    public var offsetU: Double
    public var offsetV: Double
    public var rotation: Double
    public var scale: Double

    public init(
        island: Int,
        selection: [Int],
        offsetU: Double = 0.0,
        offsetV: Double = 0.0,
        rotation: Double = 0.0,
        scale: Double = 1.0
    ) {
        self.island = island
        self.selection = selection
        self.offsetU = offsetU
        self.offsetV = offsetV
        self.rotation = rotation
        self.scale = scale
    }
}

/// Pro mode's mesh preparation as the panel holds it (GLGizmoTextureDisplacement's
/// m_subdivide_* and m_remesh_*, not kept with the object): the subdivision of
/// [count] uniform steps or, [adaptive], of the painted area down to [targetMm]
/// - following the texture's detail ([feature]: [detailMm], [minEdgeMm]) - with
/// the paint's outline at [borderMm], where colours meet at [colorMm] (0 for
/// colour ignored), and at most [budgetK] thousand triangles added; and the
/// remesh to [remeshEdgeMm], keeping edges sharper than [sharpAngleDeg] when
/// [keepSharpEdges]. A length of 0 is not yet seeded.
public struct TextureMeshControls: Hashable, Sendable {
    public var adaptive: Bool
    public var feature: Bool
    public var targetMm: Double
    public var detailMm: Double
    public var minEdgeMm: Double
    public var borderMm: Double
    public var count: Int
    public var budgetK: Int
    public var remeshEdgeMm: Double
    public var keepSharpEdges: Bool
    public var sharpAngleDeg: Double
    public var colorMm: Double

    public init(
        adaptive: Bool = false,
        feature: Bool = false,
        targetMm: Double = 0.0,
        detailMm: Double = 0.05,
        minEdgeMm: Double = 0.1,
        borderMm: Double = 0.4,
        count: Int = 1,
        budgetK: Int = 750,
        remeshEdgeMm: Double = 0.0,
        keepSharpEdges: Bool = true,
        sharpAngleDeg: Double = 40.0,
        colorMm: Double = 0.3
    ) {
        self.adaptive = adaptive
        self.feature = feature
        self.targetMm = targetMm
        self.detailMm = detailMm
        self.minEdgeMm = minEdgeMm
        self.borderMm = borderMm
        self.count = count
        self.budgetK = budgetK
        self.remeshEdgeMm = remeshEdgeMm
        self.keepSharpEdges = keepSharpEdges
        self.sharpAngleDeg = sharpAngleDeg
        self.colorMm = colorMm
    }

    /// apply_standard_mode_presets(): Standard mode's fixed recipe (the STD_* values); the budget and the steps are the user's.
    public func pinned() -> TextureMeshControls {
        var copy = self
        copy.adaptive = true
        copy.feature = true
        copy.targetMm = 20.0
        copy.detailMm = 0.02
        copy.minEdgeMm = 0.1
        copy.borderMm = 0.4
        copy.remeshEdgeMm = 1.0
        copy.keepSharpEdges = true
        copy.sharpAngleDeg = 40.0
        copy.colorMm = 0.25
        return copy
    }

    /// The subdivision the controls ask for: subdivide_model_adaptive()'s or subdivide_model()'s.
    public func subdivisionJob() -> TextureJob {
        adaptive
            ? .subdivideAdaptive(
                TextureJob.SubdivideAdaptive(
                    targetMm: targetMm,
                    detailMm: detailMm,
                    minEdgeMm: minEdgeMm,
                    borderMm: borderMm,
                    feature: feature,
                    budgetK: budgetK,
                    colorMm: colorMm
                )
            )
            : .subdivide(TextureJob.Subdivide(count: count))
    }

    public static func standard() -> TextureMeshControls { TextureMeshControls().pinned() }
}

/// rebuild_subdivide_preview(): the subdivided first model part ([mesh] of its [volume]) and its [triangles], null while it is worked out.
public struct TextureSubdivision: Hashable, Sendable {
    public var volume: Int
    public var mesh: ScenePath?
    public var triangles: Int

    public init(
        volume: Int = -1,
        mesh: ScenePath? = nil,
        triangles: Int = -1
    ) {
        self.volume = volume
        self.mesh = mesh
        self.triangles = triangles
    }
}

/// The projection frame (TextureProjectorFrame): a window over the 3D view,
/// [rect] its left, top, width and height in the view's pixels (null until the
/// view placed it), [opacity] how solid it is (20 to 255).
public struct TextureProjectionFrame: Hashable, Sendable {
    public var rect: [Double]?
    public var opacity: Int

    public init(
        rect: [Double]? = nil,
        opacity: Int = 140
    ) {
        self.rect = rect
        self.opacity = opacity
    }
}

/// The image-adjustment panel, open on the layer at [slot]: what its sliders
/// say ([adjust]), and the picture of the image adjusted so ([image]; null
/// until it is made).
public struct TextureImageAdjusting: Hashable, Sendable {
    public var slot: Int
    public var adjust: TextureImageAdjust
    public var image: ScenePath?

    public init(
        slot: Int,
        adjust: TextureImageAdjust = TextureImageAdjust(),
        image: ScenePath? = nil
    ) {
        self.slot = slot
        self.adjust = adjust
        self.image = image
    }
}

/// The assembly view while it shows (AssembleView): its explosion ratio
/// (GLCanvas3D::m_explosion_ratio, 1 to 3), the copies its menu's "Hide" made
/// faint (GLCanvas3D::set_selected_visible()), and the cut the engine made of
/// its canvas's own section view.
public struct AssemblyViewMode: Hashable, Sendable {
    public var explosionRatio: Double
    public var hidden: Set<PlateInstanceId>
    public var section: ScenePath?
    /// "Selection Mode": "Part" (true) or "Object".
    public var partSelection: Bool

    public init(
        explosionRatio: Double = 1.0,
        hidden: Set<PlateInstanceId> = [],
        section: ScenePath? = nil,
        partSelection: Bool = false
    ) {
        self.explosionRatio = explosionRatio
        self.hidden = hidden
        self.section = section
        self.partSelection = partSelection
    }
}

internal struct PrepareViewState: Hashable, Sendable {
    var gizmo: PlateGizmo?
    /// The selected object's placement when the rotation tool opened: GizmoObjectManipulation::set_init_rotation().
    var rotationStart: Transform3?
    /// GizmoObjectManipulation::m_uniform_scale, on by default.
    var uniformScale: Bool
    /// The faces "Lay on face" offers for the selected object.
    var flatteningPlanes: [FlatteningPlane]
    /// The wipe tower is the picked volume, so the 3D view draws it selected.
    var wipeTowerSelected: Bool
    /// The colour painting tool, while it is open.
    @Boxed var painting: PaintingMode?
    /// The cut gizmo, while it is open.
    @Boxed var cut: CutMode?
    /// The arrange options window is open, as the pressed Arrange toolbar item shows it.
    var arrangeOptionsOpen: Bool
    /// The Simplify gizmo, while it is open.
    @Boxed var simplify: SimplifyMode?
    /// The variable layer height window's tools, kept while it is closed.
    var layerTools: LayerEditingTools
    /// The text tool, while it is open.
    @Boxed var text: TextMode?
    /// The SVG tool, while it is open.
    @Boxed var svg: SvgMode?
    /// The layers of the object the variable layer height edits, as the engine described them last.
    @Boxed var layerDescription: Pair<ScenePath, LayerEditing>?
    /// The height under the finger on the variable layer height bar.
    var layerCursor: Double?
    /// The measuring tool, while it is open.
    @Boxed var measure: MeasureMode?
    /// The brim ears tool, while it is open.
    @Boxed var brimEars: BrimEarsMode?
    /// The mesh boolean tool, while it is open.
    var meshBoolean: MeshBooleanMode?
    /// The copy the move window shows in "Object coordinates"; another copy
    /// selected shows world coordinates again (GLGizmoMove3D::change_cs_by_selection()).
    var moveObjectCoordinatesCopy: PlateInstanceId?
    /// The volume the move window shows in "World coordinates"; another volume
    /// selected shows object coordinates again (change_cs_by_selection()).
    var moveWorldVolume: VolumeIndex?
    /// The selected volume as the engine measured it last, which the rotation
    /// gizmo turns about; kept while the same volume stays selected, as a turn
    /// about its sphere's centre leaves the sphere where it was.
    @Boxed var volumeDescription: DescribedVolume?
    /// GizmoObjectManipulation::m_init_rotation_scale_tran of the selected
    /// volume: its transformation when the rotation tool opened or it was
    /// selected, which "Reset current rotation" goes back to.
    var volumeRotationStart: Transform3?
    /// The scale window's coordinates picked for a volume; another volume
    /// selected scales in its own coordinates again (change_cs_by_selection()).
    var volumeScaleCoordinates: VolumeCoordinates?
    /// GizmoObjectManipulation::m_coordinates_type as the move, rotation and
    /// scale windows left it, which stays once they close.
    var coordinates: CoordinateSystem
    /// Its "Delete input" of the difference and of the intersection, which the
    /// desktop tool keeps from one opening to the next.
    var meshBooleanDeleteDifference: Bool
    var meshBooleanDeleteIntersection: Bool
    /// The assembly view shows in the 3D view's place.
    var assemblyView: Bool
    /// GLCanvas3D::m_explosion_ratio of the assembly view, which it keeps until the project starts afresh (reset_explosion_ratio()).
    var explosionRatio: Double
    /// The copies the assembly view's "Hide" made faint, which it keeps while it shows them.
    var assemblyHidden: Set<PlateInstanceId>
    /// The section view of the assembly view's canvas, and the cut the engine made of it.
    var assemblySectionView: SectionView
    var assemblySection: ScenePath?
    /// The canvas section view the Prepare and Preview pages share, and the cut faces the engine made of the plate's objects.
    var canvasSection: SectionView
    var canvasSectionCut: ScenePath?
    /// Plater::priv::show_xray as the store the Prepare and Preview pages share has it.
    var xray: Bool
    /// The assembly view's "Selection Mode": "Part" locks its selection to
    /// volumes (Selection::lock_volume_selection_mode()), so a tap picks the
    /// volume itself; it keeps while the app runs, as the assembly canvas's
    /// selection keeps it.
    var assemblyPartSelection: Bool
    /// Selection::get_bounding_sphere() of a group of copies, as the 3D view found it for the rotation window.
    var groupSphere: BoundingSphere?

    init(
        gizmo: PlateGizmo? = nil,
        rotationStart: Transform3? = nil,
        uniformScale: Bool = true,
        flatteningPlanes: [FlatteningPlane] = [],
        wipeTowerSelected: Bool = false,
        painting: PaintingMode? = nil,
        cut: CutMode? = nil,
        arrangeOptionsOpen: Bool = false,
        simplify: SimplifyMode? = nil,
        layerTools: LayerEditingTools = LayerEditingTools(),
        text: TextMode? = nil,
        svg: SvgMode? = nil,
        layerDescription: Pair<ScenePath, LayerEditing>? = nil,
        layerCursor: Double? = nil,
        measure: MeasureMode? = nil,
        brimEars: BrimEarsMode? = nil,
        meshBoolean: MeshBooleanMode? = nil,
        moveObjectCoordinatesCopy: PlateInstanceId? = nil,
        moveWorldVolume: VolumeIndex? = nil,
        volumeDescription: DescribedVolume? = nil,
        volumeRotationStart: Transform3? = nil,
        volumeScaleCoordinates: VolumeCoordinates? = nil,
        coordinates: CoordinateSystem = .world,
        meshBooleanDeleteDifference: Bool = false,
        meshBooleanDeleteIntersection: Bool = false,
        assemblyView: Bool = false,
        explosionRatio: Double = 1.0,
        assemblyHidden: Set<PlateInstanceId> = [],
        assemblySectionView: SectionView = SectionView(),
        assemblySection: ScenePath? = nil,
        canvasSection: SectionView = SectionView(),
        canvasSectionCut: ScenePath? = nil,
        xray: Bool = false,
        assemblyPartSelection: Bool = false,
        groupSphere: BoundingSphere? = nil
    ) {
        self.gizmo = gizmo
        self.rotationStart = rotationStart
        self.uniformScale = uniformScale
        self.flatteningPlanes = flatteningPlanes
        self.wipeTowerSelected = wipeTowerSelected
        self.painting = painting
        self.cut = cut
        self.arrangeOptionsOpen = arrangeOptionsOpen
        self.simplify = simplify
        self.layerTools = layerTools
        self.text = text
        self.svg = svg
        self.layerDescription = layerDescription
        self.layerCursor = layerCursor
        self.measure = measure
        self.brimEars = brimEars
        self.meshBoolean = meshBoolean
        self.moveObjectCoordinatesCopy = moveObjectCoordinatesCopy
        self.moveWorldVolume = moveWorldVolume
        self.volumeDescription = volumeDescription
        self.volumeRotationStart = volumeRotationStart
        self.volumeScaleCoordinates = volumeScaleCoordinates
        self.coordinates = coordinates
        self.meshBooleanDeleteDifference = meshBooleanDeleteDifference
        self.meshBooleanDeleteIntersection = meshBooleanDeleteIntersection
        self.assemblyView = assemblyView
        self.explosionRatio = explosionRatio
        self.assemblyHidden = assemblyHidden
        self.assemblySectionView = assemblySectionView
        self.assemblySection = assemblySection
        self.canvasSection = canvasSection
        self.canvasSectionCut = canvasSectionCut
        self.xray = xray
        self.assemblyPartSelection = assemblyPartSelection
        self.groupSphere = groupSphere
    }

    /// GLGizmosManager::get_current_type() != Undefined: a gizmo is open — the
    /// manipulations, the painting tools, the cut, simplify, the text and SVG
    /// tools, measure and assembly, the brim ears and the mesh boolean.
    var gizmoOpen: Bool {
        gizmo != nil || painting != nil || cut != nil || simplify != nil || text != nil || svg != nil ||
            measure != nil || brimEars != nil || meshBoolean != nil
    }

    /// GLGizmoMeshBoolean::on_save() while the tool is open.
    func meshBooleanPicks() -> MeshBooleanPicks? {
        meshBoolean.map {
            MeshBooleanPicks(
                copy: $0.copy,
                operation: $0.operation,
                selectingTool: $0.selectingTool,
                source: $0.source,
                tool: $0.tool,
                deleteDifference: meshBooleanDeleteDifference,
                deleteIntersection: meshBooleanDeleteIntersection
            )
        }
    }
}

/// GLGizmoMeshBoolean while it is open on [copy]: its operation, whether a
/// finger picks the tool rather than the source (MeshBooleanSelectingState),
/// the volumes picked (VolumeInfo::volume_idx, ModelObject::volumes), and
/// whether the operation deletes its input.
public struct MeshBooleanMode: Hashable, Sendable {
    public var copy: PlateInstanceId
    public var operation: MeshBooleanOperation
    public var selectingTool: Bool
    public var source: Int?
    public var tool: Int?
    public var deleteInput: Bool

    public init(
        copy: PlateInstanceId,
        operation: MeshBooleanOperation = .union,
        selectingTool: Bool = false,
        source: Int? = nil,
        tool: Int? = nil,
        deleteInput: Bool = true
    ) {
        self.copy = copy
        self.operation = operation
        self.selectingTool = selectingTool
        self.source = source
        self.tool = tool
        self.deleteInput = deleteInput
    }
}

/// Selection of several copies in the 3D view (GizmoObjectManipulation's
/// "Group Operations"): the copies, the box of them all in the world, whether
/// a part of a cut among several objects keeps the scale uniform
/// (enable_ununiversal_scale(false)), and the smallest sphere around them,
/// which they turn about, once the 3D view found it.
public struct GroupSelection: Hashable, Sendable {
    public var copies: [PlateInstanceId]
    public var center: Vector3
    public var size: Vector3
    public var uniformOnly: Bool
    public var sphere: BoundingSphere?

    public init(
        copies: [PlateInstanceId],
        center: Vector3,
        size: Vector3,
        uniformOnly: Bool,
        sphere: BoundingSphere? = nil
    ) {
        self.copies = copies
        self.center = center
        self.size = size
        self.uniformOnly = uniformOnly
        self.sphere = sphere
    }
}

/// ObjectClipper's m_active_inst_bb_radius: the radius of the copy's box.
private func clipperRadius(_ copy: SceneCopy) -> Double {
    let size = copy.instance.inspection.dimensions
    return 0.5 * sqrt(pow(size.widthMillimeters, 2) + pow(size.depthMillimeters, 2) + pow(size.heightMillimeters, 2))
}

/// GLGizmoBrimEars while it is open on [copy]: what the engine opened it with
/// ([setup]), the ears while one is dragged ([draft]; the object's otherwise),
/// the selected ones, the ear the finger holds (m_hover_id), the head
/// diameter of a new ear (m_new_point_head_diameter; null until the engine
/// told the default), the window's "Max angle" and "Detection radius", the
/// ears that touch nothing (find_single()), the point of the copy under the
/// finger (render_hover_point), in the object's coordinates, and "Section
/// view" (ObjectClipper with a level plane): how far its plane has come down
/// through the copy, 0 to 1, 0 clipping nothing, the plane the 3D view placed,
/// and the cut the engine made.
public struct BrimEarsMode: Hashable, Sendable {
    public var copy: PlateInstanceId
    public var setup: BrimEarsSetup?
    public var draft: [BrimPoint]?
    public var selected: Set<Int>
    public var held: Int?
    public var headRadius: Double?
    public var maxAngle: Double
    public var detectionRadius: Double
    public var invalid: Set<Int>
    public var hover: Vector3?
    public var sectionPlane: ClippingPlane?
    public var section: ScenePath?

    public init(
        copy: PlateInstanceId,
        setup: BrimEarsSetup? = nil,
        draft: [BrimPoint]? = nil,
        selected: Set<Int> = [],
        held: Int? = nil,
        headRadius: Double? = nil,
        maxAngle: Double = BrimEarsMode.maxAngle,
        detectionRadius: Double = BrimEarsMode.detectionRadius,
        invalid: Set<Int> = [],
        hover: Vector3? = nil,
        sectionPlane: ClippingPlane? = nil,
        section: ScenePath? = nil
    ) {
        self.copy = copy
        self.setup = setup
        self.draft = draft
        self.selected = selected
        self.held = held
        self.headRadius = headRadius
        self.maxAngle = maxAngle
        self.detectionRadius = detectionRadius
        self.invalid = invalid
        self.hover = hover
        self.sectionPlane = sectionPlane
        self.section = section
    }

    /// clp_dist != 0. ? clp : nullptr: the plane a press passes by while the section, at [ratio], clips.
    public func clipping(_ ratio: Double) -> ClippingPlane? { ratio > 0.0 ? sectionPlane : nil }

    /// GLGizmoBrimEars::m_max_angle and m_detection_radius as the gizmo starts.
    public static let maxAngle = 125.0
    public static let detectionRadius = 1.0
}

/// GLGizmoMeasure while it is open: the selections and what they measure as
/// the engine told them last, what the finger is on while it explores, and
/// whether a finger selects points (m_mode, which the desktop app's Shift
/// switches).
public struct MeasureMode: Hashable, Sendable {
    public var measurement: CoreModel.Measurement
    public var hover: MeasureHover?
    public var pointSelection: Bool
    /// m_editing_distance: "Edit to scale" asks for the distance the label read, in millimetres.
    public var editingDistance: Double?
    /// The assembly tool's mode (GLGizmoAssembly); null for the measuring tool.
    public var assembly: AssemblyMode?
    /// m_flip_volume_2: "Flip by Face 2", which turns the second volume over each time it changes.
    public var flipVolume2: Bool

    public init(
        measurement: CoreModel.Measurement = CoreModel.Measurement(),
        hover: MeasureHover? = nil,
        pointSelection: Bool = false,
        editingDistance: Double? = nil,
        assembly: AssemblyMode? = nil,
        flipVolume2: Bool = false
    ) {
        self.measurement = measurement
        self.hover = hover
        self.pointSelection = pointSelection
        self.editingDistance = editingDistance
        self.assembly = assembly
        self.flipVolume2 = flipVolume2
    }
}

/// GLGizmoEmboss while it is open on the text [volume]: the [text] and the
/// [style] its window edits (the style's angle and distance measured from where
/// the volume stands), what the engine said of the volume ([described]: its
/// type, whether it is the object's only part, its scale), the styles the
/// window offers with the one it started from ([styles], StyleManager's
/// stored styles), whether the window's font is one the phone has not
/// ([unknownFont]: only another font can be chosen), whether "Advanced" is
/// open, and whether the engine is embossing it anew.
public struct TextMode: Hashable, Sendable {
    public var volume: ObjectPartId
    public var text: String
    public var style: TextStyle
    public var described: EmbossVolume?
    /// StyleManager's styles, which the style list offers.
    public var styles: [TextStyle]
    /// The stored style [style] comes from (StyleManager's style_index); null for a temporary style.
    public var styleIndex: Int?
    public var unknownFont: Bool
    public var advanced: Bool
    public var busy: Bool
    /// A message box of the window.
    public var notice: TextNotice?
    /// draw_delete_style_button()'s question about the style of this name.
    public var deleting: String?
    /// GLGizmoEmboss::m_keep_up: the lock beside Rotation.
    public var keepUp: Bool

    public init(
        volume: ObjectPartId,
        text: String,
        style: TextStyle,
        described: EmbossVolume? = nil,
        styles: [TextStyle] = [],
        styleIndex: Int? = nil,
        unknownFont: Bool = false,
        advanced: Bool = false,
        busy: Bool = false,
        notice: TextNotice? = nil,
        deleting: String? = nil,
        keepUp: Bool = true
    ) {
        self.volume = volume
        self.text = text
        self.style = style
        self.described = described
        self.styles = styles
        self.styleIndex = styleIndex
        self.unknownFont = unknownFont
        self.advanced = advanced
        self.busy = busy
        self.notice = notice
        self.deleting = deleting
        self.keepUp = keepUp
    }

    /// is_text_empty(): the text holds nothing but spaces, new lines, tabs and returns, and embosses nothing.
    public var blank: Bool { text.unicodeScalars.allSatisfy { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" } }

    /// ModelVolume::is_the_only_one_part(): the text is its object, which takes no other operation.
    public var onlyPart: Bool { described?.onlyPart != false }

    /// StyleManager::get_stored_style()
    public var storedStyle: TextStyle? { styleIndex.flatMap { styles.getOrNull($0) } }

    /// draw_style_list()'s is_modified: the window changed the stored style it shows.
    public var styleModified: Bool { storedStyle.map { !$0.sameStyleAs(style) } == true }

    /// Reset loads the first style, while the window's is another (is_changed_from_default_style()).
    public var resettable: Bool { styles.first.map { !$0.sameStyleAs(style) } == true }
}

/// GLGizmoSVG while it is open on the SVG [volume]: what the engine tells of it
/// ([described]: the file's name, its size, depth, use of the surface, angle,
/// distance and type), its picture and warnings ([preview]; [previewVersion]
/// counts the pictures written into the same file), the locks of its up and
/// of its ratio, and whether the engine works on it.
public struct SvgMode: Hashable, Sendable {
    public var volume: ObjectPartId
    public var described: EmbossVolume?
    public var preview: SvgPreview?
    public var previewVersion: Int
    public var keepUp: Bool
    public var keepRatio: Bool
    public var busy: Bool

    public init(
        volume: ObjectPartId,
        described: EmbossVolume? = nil,
        preview: SvgPreview? = nil,
        previewVersion: Int = 0,
        keepUp: Bool = true,
        keepRatio: Bool = true,
        busy: Bool = true
    ) {
        self.volume = volume
        self.described = described
        self.preview = preview
        self.previewVersion = previewVersion
        self.keepUp = keepUp
        self.keepRatio = keepRatio
        self.busy = busy
    }

    /// ModelVolume::is_the_only_one_part(): the SVG is its object, which takes no other operation.
    public var onlyPart: Bool { described?.onlyPart != false }
    public var depth: Double { described?.style.depth ?? 0.0 }
    public var useSurface: Bool { described?.style.useSurface == true }

    /// m_angle and m_distance: calc_angle() and calc_distance() of where it stands.
    public var angle: Double? { described?.style.angle }
    public var distance: Double? { described?.style.distance }

    /// draw_size()'s can_reset: the world scales its width or height.
    public var scaled: Bool { described.map { $0.scaleWidth != 1.0 || $0.scaleHeight != 1.0 } == true }
}

/// The message boxes of the text tool's style list.
public enum TextNotice: Hashable, Sendable {
    /// "Not valid style.": the style's font does not load, and it left the list.
    case invalidStyle(InvalidStyle)
    public struct InvalidStyle: Hashable, Sendable {
        public var name: String

        public init(name: String) {
            self.name = name
        }
    }

    /// "Can't remove the last existing style."
    case lastStyle
}

/// What the variable layer height bar keeps from one opening to the next
/// (members of GLCanvas3D::LayersEditing): the band a press edits
/// ([bandWidth], which the mouse wheel sets), Adaptive's quality and Smooth's
/// radius and "Keep min". A finger has no right button and no Shift, so what a
/// press does ([action]) is chosen in the window: the left button's "Add
/// detail" at first.
public struct LayerEditingTools: Hashable, Sendable {
    public var action: LayerHeightEdit
    public var bandWidth: Double
    public var adaptiveQuality: Double
    public var smoothRadius: Int
    public var keepMin: Bool

    public init(
        action: LayerHeightEdit = .decrease,
        bandWidth: Double = LayerEditingTools.defaultBandWidth,
        adaptiveQuality: Double = LayerEditingTools.defaultAdaptiveQuality,
        smoothRadius: Int = LayerEditingTools.defaultSmoothRadius,
        keepMin: Bool = false
    ) {
        self.action = action
        self.bandWidth = bandWidth
        self.adaptiveQuality = adaptiveQuality
        self.smoothRadius = smoothRadius
        self.keepMin = keepMin
    }

    /// LayersEditing::band_width, which the wheel keeps between 1.5 and 10 mm.
    public static let defaultBandWidth = 2.0
    public static let minBandWidth = 1.5
    public static let maxBandWidth = 10.0

    /// LayersEditing::m_adaptive_quality
    public static let defaultAdaptiveQuality = 0.5

    /// HeightProfileSmoothingParams: radius 5 of 1 to 10.
    public static let defaultSmoothRadius = 5
    public static let minSmoothRadius = 1
    public static let maxSmoothRadius = 10
}

/// The variable layer height on the object with the [mesh] file: its layers as
/// the engine describes them (null until it has), the window's [tools], and
/// the height under the finger on the bar ([cursorZ], null while none is).
public struct LayerEditingMode: Hashable, Sendable {
    public var mesh: ScenePath
    public var editing: LayerEditing?
    public var tools: LayerEditingTools
    public var cursorZ: Double?

    public init(mesh: ScenePath, editing: LayerEditing?, tools: LayerEditingTools, cursorZ: Double?) {
        self.mesh = mesh
        self.editing = editing
        self.tools = tools
        self.cursorZ = cursorZ
    }
}

/// GLGizmoSimplify while it is open on a [volume]: its configuration, the
/// detail level its slider shows, and the decimated mesh it draws in the
/// volume's place once the engine made it.
public struct SimplifyMode: Hashable, Sendable {
    public var volume: ObjectPartId
    public var config: SimplifyConfig
    /// The detail level of the slider: Extra high, High, Medium, Low, Extra low.
    public var reduction: Int
    /// "Show wireframe"
    public var wireframe: Bool
    /// The mesh the gizmo shows, with the triangles of the volume; null until the engine made one.
    public var preview: SimplifyPreview?
    /// The engine is decimating the mesh (the worker thread is running).
    public var running: Bool

    public init(
        volume: ObjectPartId,
        config: SimplifyConfig,
        reduction: Int,
        wireframe: Bool,
        preview: SimplifyPreview? = nil,
        running: Bool = false
    ) {
        self.volume = volume
        self.config = config
        self.reduction = reduction
        self.wireframe = wireframe
        self.preview = preview
        self.running = running
    }

    /// The Apply button: a mesh is shown and nothing is being worked out.
    public var canApply: Bool { preview != nil && !running }
}

/// Selection::get_selected_single_volume(): the object's index on the plate and the volume's in it (ModelObject::volumes).
public struct VolumeIndex: Hashable, Sendable {
    public var objectIndex: Int
    public var volume: Int

    public init(objectIndex: Int, volume: Int) {
        self.objectIndex = objectIndex
        self.volume = volume
    }
}

/// A volume selected alone: [id] in the object list, [mesh] the 3D view draws
/// it from, [index] as the desktop selection counts it, and [matrix] its
/// transformation in the object.
public struct SelectedVolume: Hashable, Sendable {
    public var id: ObjectPartId
    public var mesh: ScenePath
    public var index: VolumeIndex
    public var matrix: Transform3
    /// Its sphere and boxes where it stands, once the engine measured them; null until then.
    public var description: VolumeDescription?

    public init(
        id: ObjectPartId,
        mesh: ScenePath,
        index: VolumeIndex,
        matrix: Transform3,
        description: VolumeDescription? = nil
    ) {
        self.id = id
        self.mesh = mesh
        self.index = index
        self.matrix = matrix
        self.description = description
    }
}

/// The coordinates a window works in for the volume [index].
public struct VolumeCoordinates: Hashable, Sendable {
    public var index: VolumeIndex
    public var coordinates: CoordinateSystem

    public init(index: VolumeIndex, coordinates: CoordinateSystem) {
        self.index = index
        self.coordinates = coordinates
    }
}

/// A volume selected alone, by [index], as the engine measured it last.
public struct DescribedVolume: Hashable, Sendable {
    public var index: VolumeIndex
    public var description: VolumeDescription

    public init(index: VolumeIndex, description: VolumeDescription) {
        self.index = index
        self.description = description
    }
}

/// What Plater::show_object_info() shows of the selection.
public enum ObjectInfo: Hashable, Sendable {
    /// "Number of currently selected objects": the objects of the selected copies.
    case count(Count)
    public struct Count: Hashable, Sendable {
        public var objects: Int

        public init(objects: Int) {
            self.objects = objects
        }
    }

    /// "Number of currently selected parts": the volumes of one copy selected together (Selection::Volume).
    case partCount(PartCount)
    public struct PartCount: Hashable, Sendable {
        public var parts: Int

        public init(parts: Int) {
            self.parts = parts
        }
    }

    /// One copy of [plateObject], or its volume [part] selected alone: the size
    /// in the world, the volume in cubic millimetres, the triangles, the open
    /// edges and the errors the repair of its file fixed
    /// (ObjectList::get_mesh_errors_info()).
    case single(Single)
    public struct Single: Hashable, Sendable {
        public var plateObject: PlateObject
        public var part: Int?
        public var size: Vector3
        public var volume: Double
        public var facets: Int64
        public var openEdges: Int64
        public var repairedErrors: Int

        public init(
            plateObject: PlateObject,
            part: Int?,
            size: Vector3,
            volume: Double,
            facets: Int64,
            openEdges: Int64,
            repairedErrors: Int = 0
        ) {
            self.plateObject = plateObject
            self.part = part
            self.size = size
            self.volume = volume
            self.facets = facets
            self.openEdges = openEdges
            self.repairedErrors = repairedErrors
        }
    }
}

extension PlateState {
    /// Plater::show_object_info(), which the assembly view hides: several volumes
    /// selected count the objects (a copy of an object of several volumes counts
    /// as several, as there), or the parts of one copy selected together; one
    /// copy, or a model part selected alone, is described; all copies of one
    /// object, a modifier alone or the wipe tower alone show nothing.
    internal func objectInfo(_ view: PrepareViewState, _ volume: SelectedVolume?) -> ObjectInfo? {
        if view.assemblyView { return nil }
        if selectsSeveralParts {
            // Selection::Volume: every volume of an object of one copy is the object itself (is_single_full_object()).
            let parts = selectedParts()
            let owner = selectedPartOwner
            if owner == nil || owner!.instances.count > 1 || parts.count < owner!.parts.count + 1 {
                return .partCount(ObjectInfo.PartCount(parts: parts.count))
            }
        }
        if let volume {
            // Selection::is_single_volume(): a model part.
            guard let owner = objects.getOrNull(volume.index.objectIndex) else { return nil }
            if owner.volumeAt(volume.index.volume)?.type != .part { return nil }
            guard let described = volume.description else { return nil }
            return .single(
                ObjectInfo.Single(
                    plateObject: owner,
                    part: volume.index.volume,
                    size: described.world.size,
                    volume: described.volume,
                    facets: described.facets,
                    openEdges: described.openEdges,
                    repairedErrors: owner.volumeMeshErrors(volume.index.volume).repairedCount
                )
            )
        }
        let owners = selectedObjects()
        // Selection::get_volume_idxs(): every volume of every selected copy, and the tower.
        let tower = wipeTower != nil && view.wipeTowerSelected
        let volumes = selectedInstances.reduce(0) { sum, id in
            sum + (owners.first { $0.mesh == id.mesh }.map { $0.parts.count + 1 } ?? 0)
        } + (tower ? 1 : 0)
        let owner = owners.count == 1 && !tower ? owners[0] : nil
        let fullObject = owner != nil && selectedInstances.count == owner!.instances.count
        if volumes > 1 && !fullObject { return .count(ObjectInfo.Count(objects: owners.count + (tower ? 1 : 0))) }
        guard let owner, !(fullObject && owner.instances.count > 1) else { return nil }
        guard let inspection = selectedCopy?.inspection else { return nil }
        let dimensions = inspection.dimensions
        let size = Vector3(x: dimensions.widthMillimeters, y: dimensions.depthMillimeters, z: dimensions.heightMillimeters)
        return .single(
            ObjectInfo.Single(
                plateObject: owner,
                part: nil,
                size: size,
                volume: inspection.volume,
                facets: inspection.facetCount,
                openEdges: inspection.openEdges,
                repairedErrors: owner.meshErrors.repairedCount
            )
        )
    }

    /// PartPlate::render_height_limit() and GLCanvas3D::update_sequential_clearance()
    /// of a plate whose print prints by object (the plate's own print_sequence, or
    /// the process preset's): the printer's extruder_clearance_height_to_lid and
    /// extruder_clearance_height_to_rod; null while it prints by layer.
    fileprivate func sequentialPrint() -> ExtruderClearance? {
        let sequence = plateSettings.plateSettingsChoice().printSequence ?? presetValue(.print, "print_sequence")
        if sequence != "by object" { return nil }
        // Double() stands for Kotlin's toDoubleOrNull(), which also takes an f or d suffix.
        guard let lid = presetValue(.printer, "extruder_clearance_height_to_lid").flatMap({ Double($0) }) else { return nil }
        guard let rod = presetValue(.printer, "extruder_clearance_height_to_rod").flatMap({ Double($0) }) else { return nil }
        return ExtruderClearance(heightToLid: lid, heightToRod: rod)
    }

    /// GizmoObjectManipulation::m_coordinates_type while the move, rotation or
    /// scale tool is open: what its window shows (the rotation tool's world
    /// coordinates, set_coordinates_type() as it opens); null while none is.
    internal func windowCoordinates(_ view: PrepareViewState) -> CoordinateSystem? {
        guard let gizmo = view.gizmo else { return nil }
        let volume = selectedVolume(view)
        let shown: CoordinateSystem = moveObjectCoordinates(view, volume) ? .instance : .world
        return switch gizmo {
        case .move: shown
        case .scale: scaleCoordinates(view, volume) ?? shown
        case .rotate: .world
        case .layOnFace: nil
        }
    }

    /// GLGizmoMove3D::change_cs_by_selection(): a volume shows object coordinates, a copy world coordinates, until the other is picked.
    fileprivate func moveObjectCoordinates(_ view: PrepareViewState, _ volume: SelectedVolume?) -> Bool {
        if let volume {
            view.moveWorldVolume != volume.index
        } else {
            view.moveObjectCoordinatesCopy != nil && view.moveObjectCoordinatesCopy == selectedInstance && selectedInstances.count == 1 &&
                !view.wipeTowerSelected
        }
    }
}

/// GLGizmoScale3D::change_cs_by_selection(): a volume scales in its own coordinates until others are picked; null for a copy.
private func scaleCoordinates(_ view: PrepareViewState, _ volume: SelectedVolume?) -> CoordinateSystem? {
    volume.map { selected in
        view.volumeScaleCoordinates.flatMap { $0.index == selected.index ? $0 : nil }?.coordinates ?? .local
    }
}

extension PlateState {
    /// Selection::Volume: the volume of the one selected copy the object list, or
    /// the assembly view's "Part" selection, selected alone.
    internal func selectedVolume(_ view: PrepareViewState) -> SelectedVolume? {
        guard let part = selectedPart else { return nil }
        // Several volumes of the object (Selection::MultipleVolume) are drawn selected, and no tool takes one of them alone.
        if selectsSeveralParts { return nil }
        if view.wipeTowerSelected || (selectedInstances.count == 1 ? selectedInstances.first : nil)?.mesh != part.mesh { return nil }
        let objectIndex = objects.firstIndex { $0.mesh == part.mesh } ?? -1
        guard let volume = objects.getOrNull(objectIndex)?.volumeAt(part.index) else { return nil }
        let index = VolumeIndex(objectIndex: objectIndex, volume: part.index)
        return SelectedVolume(
            id: part,
            mesh: volume.mesh,
            index: index,
            matrix: volume.placement,
            description: view.volumeDescription.flatMap { $0.index == index ? $0 : nil }?.description
        )
    }
}

/// on_is_activable() of the tools for the selection, whatever the plate can do
/// now, which GLGizmosManager::refresh_on_off_state() closes a tool by.
public struct ToolActivity: Hashable, Sendable {
    /// The copy selected alone, or with volumes of it; null for none, several, or the wipe tower.
    public var copy: PlateInstanceId?
    /// Selection::is_single_full_instance(): one copy, whole.
    public var singleFullInstance: Bool
    /// Several copies ("Group Operations").
    public var group: Bool
    /// Selection::is_wipe_tower().
    public var wipeTower: Bool
    /// GLGizmoCut3D: a single full instance, of no dowel a cut made, while no variable layer height is on.
    public var cut: Bool
    /// GLGizmoMmuSegmentation: a copy or volumes of it (is_any_volume()), and more than one filament.
    public var colorPainting: Bool
    /// GLGizmoMeshBoolean: a single full instance of several volumes.
    public var meshBoolean: Bool
    /// GLGizmoMeasure: a volume or more, in the assembly view with an explosion ratio of 1.
    public var measure: Bool
    /// GLGizmoAssembly: two volumes or more, in the assembly view with an explosion ratio of 1.
    public var assembly: Bool

    public init(
        copy: PlateInstanceId? = nil,
        singleFullInstance: Bool = false,
        group: Bool = false,
        wipeTower: Bool = false,
        cut: Bool = false,
        colorPainting: Bool = false,
        meshBoolean: Bool = false,
        measure: Bool = false,
        assembly: Bool = false
    ) {
        self.copy = copy
        self.singleFullInstance = singleFullInstance
        self.group = group
        self.wipeTower = wipeTower
        self.cut = cut
        self.colorPainting = colorPainting
        self.meshBoolean = meshBoolean
        self.measure = measure
        self.assembly = assembly
    }

    /// GLGizmoMove3D::on_is_activable(): anything selected, the wipe tower too;
    /// GLGizmoRotate3D and GLGizmoScale3D: anything but the wipe tower;
    /// GLGizmoFlatten: a single full instance.
    public func allows(_ gizmo: PlateGizmo) -> Bool {
        switch gizmo {
        case .move: copy != nil || group || wipeTower
        case .rotate, .scale: copy != nil || group
        case .layOnFace: singleFullInstance
        }
    }
}

extension PlateState {
    internal func toolActivity(_ view: PrepareViewState) -> ToolActivity {
        let tower = view.wipeTowerSelected && wipeTower != nil
        let copy = selectedInstance.flatMap { !tower && objects.withMeshOrNull($0.mesh) != nil ? $0 : nil }
        let target = copy.flatMap { objects.withMeshOrNull($0.mesh) }
        let singleFullInstance = copy != nil && selectedPart == nil
        // GLGizmoCut3D::on_is_activable(): not the dowel a cut made an object of (a part of a cut whose one volume is that connector).
        let dowel = target.map { target in
            target.isCut && target.parts.isEmpty && target.volume.cutInfo.connector && target.volume.cutInfo.connectorType == .dowel
        } ?? false
        let explosionOne = !view.assemblyView || abs(view.explosionRatio - 1.0) < explosionRatioEpsilon
        // Selection::volumes_count(): a copy in the assembly view has its model parts alone.
        let volumes = measuredVolumes().reduce(0) { sum, volume in
            if volume.volumeIndex != nil {
                sum + 1
            } else {
                sum + (objects.getOrNull(volume.objectIndex).map { 1 + (view.assemblyView ? $0.parts.filter { part in part.type == .part }.count : $0.parts.count) } ?? 0)
            }
        }
        return ToolActivity(
            copy: copy,
            singleFullInstance: singleFullInstance,
            group: selectedInstances.count > 1 && selectedPart == nil && !tower && !view.assemblyView,
            wipeTower: tower,
            cut: singleFullInstance && !dowel && !(layerEditing && !view.assemblyView),
            colorPainting: copy != nil && (presets?.filamentColors ?? []).count > 1,
            meshBoolean: singleFullInstance && !view.assemblyView && target.map { !$0.parts.isEmpty } == true,
            measure: !tower && explosionOne && volumes > 0,
            assembly: !tower && explosionOne && volumes >= 2
        )
    }
}

extension Array where Element == PlateObject {
    fileprivate func withMeshOrNull(_ mesh: ScenePath) -> PlateObject? { first { $0.mesh == mesh } }
}

extension PlateState {
    /// Selection::get_bounding_box() of the wipe tower on the current plate: the
    /// box of its estimated shape (GLVolumeCollection::load_wipe_tower_preview()),
    /// turned by its rotation about its front left corner.
    fileprivate func wipeTowerCenter() -> Vector3? {
        guard let tower = wipeTower else { return nil }
        let origin = plateOrigins().getOrNull(currentPlate) ?? Point2(x: 0.0, y: 0.0)
        // Java's Math.toRadians(x) is x * (Double.pi / 180).
        let angle = tower.rotation * (Double.pi / 180)
        let points: [(Double, Double)] = [(0.0, 0.0), (tower.width, 0.0), (tower.width, tower.depth), (0.0, tower.depth)]
        let corners = points.map { (x: Double, y: Double) -> Point2 in
            let cornerX: Double = tower.x + origin.x + x * cos(angle) - y * sin(angle)
            let cornerY: Double = tower.y + origin.y + x * sin(angle) + y * cos(angle)
            return Point2(x: cornerX, y: cornerY)
        }
        let height = tower.height == 0.0 ? wipeTowerMinHeight : tower.height
        let xs = corners.map { $0.x }
        let ys = corners.map { $0.y }
        return Vector3(x: (xs.min()! + xs.max()!) / 2, y: (ys.min()! + ys.max()!) / 2, z: height / 2)
    }
}

/// load_wipe_tower_preview(): a tower of no height stands 0.1 mm tall.
private let wipeTowerMinHeight = 0.1

extension PlateState {
    /// PartPlate::calc_imex_ghosts() and update_imex_ghost_colors() of the current
    /// plate: the secondary heads of the mode it prints in, their colours, and the
    /// copies standing on it (obj_to_instance_set); null when it shows none.
    fileprivate func currentImexGhosts() -> ImexGhosts? {
        let mode = plateSettings.effectiveImexMode(presets?.imexProcessMode ?? "")
        let heads = (plate?.geometry.imexGhostHeads ?? []).filter { $0.mode == mode }
        if heads.isEmpty { return nil }
        let copies = LinkedHashSet(
            objects.flatMap { plateObject in
                plateObject.instances.enumerated().compactMap { index, instance in
                    plateOf(instance) == currentPlate ? PlateInstanceId(mesh: plateObject.mesh, instance: index) : nil
                }
            }
        )
        if copies.isEmpty { return nil }
        let pem = presets?.imexPhysicalExtruderMap ?? []
        let plateMap = plateSettings.imexHeadFilamentMap()
        let colors = presets?.filamentColors ?? []
        return ImexGhosts(
            heads: heads,
            colors: LinkedHashMap(heads.map { ($0.head, imexGhostColor($0.head, pem, plateMap, colors)) }),
            copies: copies
        )
    }
}

extension PlateState {
    internal func toPrepareUiState(_ view: PrepareViewState) -> PrepareUiState {
        // The canvas that shows keeps its section view: the assembly view's own, else the one Preview shares.
        let section = view.assemblyView ? view.assemblySectionView : view.canvasSection
        let gizmo = view.gizmo
        let rotationStart = view.rotationStart
        let uniformScale = view.uniformScale
        // The copies in the order the 3D view draws and picks them.
        let copies = objects.flatMap { plateObject in
            plateObject.instances.enumerated().map { index, instance in
                SceneCopy(id: PlateInstanceId(mesh: plateObject.mesh, instance: index), plateObject: plateObject, instance: instance)
            }
        }
        // GLVolumeCollection::check_outside_state(): the copies a collision volume turns Colliding on a
        // printer with one nozzle, which count as laid over the plate's boundary.
        let collidingCopies = Set((validation?.exclusionColliding ?? []).compactMap { copy in
            objects.getOrNull(copy.objectIndex).map { PlateInstanceId(mesh: $0.mesh, instance: copy.instanceIndex) }
        })
        let selectedObject = copies.firstIndex { $0.id == selectedInstance }
        var selectedIndexes = Set(copies.indices.filter { selectedInstances.contains(copies[$0].id) })
        // The tower is drawn selected while it is the picked volume.
        if wipeTower != nil && view.wipeTowerSelected { selectedIndexes.insert(wipeTowerIndex) }
        let selected = selectedObject.map { copies[$0] }?.instance.inspection
        // GizmoObjectManipulation in the assembly view: the copy's assemble transformation.
        let assembled = selectedObject.flatMap { view.assemblyView ? copies[$0].instance : nil }.map { $0.assemble ?? Transform3.identity }
        let assembledRotation = assembled.map(AssemblyTransforms.rotationDegrees)
        let volume = selectedVolume(view)
        // update_settings_value() of a volume: the rotation of its own transformation.
        let volumeRotation = volume.map { AssemblyTransforms.rotationDegrees($0.matrix) }
        let scaleCoordinates = FeaturePrepare.scaleCoordinates(view, volume)
        let volumeBox: VolumeBox? = volume?.description.map { described in
            switch scaleCoordinates {
            case .world?: described.world
            case .instance?: described.instance
            default: described.local
            }
        }
        let moveObjectCoordinates = self.moveObjectCoordinates(view, volume)
        // The plate changes once OrcaSlicer has the presets it places objects with.
        let canEditPlate = !busy && !slicingAll && engine.availability == .ready && profiles != nil
        let tools = toolActivity(view)
        // "Group Operations": several copies, and nothing of them alone, in the 3D view.
        let group: GroupSelection?
        if selectedInstances.count > 1 && selectedPart == nil && !view.wipeTowerSelected && !view.assemblyView {
            let chosen = copies.filter { selectedInstances.contains($0.id) }
            let boxes = chosen.map { $0.instance.inspection }
            func low(_ axis: (ModelInspection) -> (Double, Double)) -> Double { boxes.map { axis($0).0 - axis($0).1 / 2 }.min()! }
            func high(_ axis: (ModelInspection) -> (Double, Double)) -> Double { boxes.map { axis($0).0 + axis($0).1 / 2 }.max()! }
            let x = { (it: ModelInspection) in (it.boxCenter.x, it.dimensions.widthMillimeters) }
            let y = { (it: ModelInspection) in (it.boxCenter.y, it.dimensions.depthMillimeters) }
            let z = { (it: ModelInspection) in (it.boxCenter.z, it.dimensions.heightMillimeters) }
            group = GroupSelection(
                copies: chosen.map { $0.id },
                center: Vector3(x: (low(x) + high(x)) / 2, y: (low(y) + high(y)) / 2, z: (low(z) + high(z)) / 2),
                size: Vector3(x: high(x) - low(x), y: high(y) - low(y), z: high(z) - low(z)),
                // GUI_ObjectList's disable_ununiform_scale: several objects, a part of a cut among them.
                uniformOnly: Set(chosen.map { $0.id.mesh }).count > 1 && chosen.contains { $0.plateObject.cutId != nil },
                sphere: view.groupSphere
            )
        } else {
            group = nil
        }
        // GLGizmoSimplify::init_model(): the decimated mesh is drawn in the volume's place.
        let sceneObjects = (view.simplify.map { mode in objects.withSimplified(mode, selectedInstance) } ?? objects)
            .withTexturePreview(view.painting)
            .withTextureView(view.painting)
        let selectionMenu = !view.assemblyView && selectsSeveralObjects()
            ? selectionMenuState(self, canEditPlate, clipboard, settingsClipboard, [])
            : nil
        // The assembly view's canvas edits no layers; the 3D view's keeps them for when it shows again.
        let layerEditingMode = layerEditingObject().flatMap { target -> LayerEditingMode? in
            guard layerEditing && canEditPlate && !view.assemblyView else { return nil }
            return LayerEditingMode(
                mesh: target.mesh,
                editing: view.layerDescription.flatMap { $0.first == target.mesh ? $0 : nil }?.second,
                tools: view.layerTools,
                cursorZ: view.layerCursor
            )
        }
        let meshBoolean = view.meshBoolean.flatMap { mode in objects.contains { $0.mesh == mode.copy.mesh } && canEditPlate ? mode : nil }
            .map { mode in
                var mode = mode
                mode.deleteInput = switch mode.operation {
                case .union: true
                case .difference: view.meshBooleanDeleteDifference
                case .intersection: view.meshBooleanDeleteIntersection
                }
                return mode
            }
        let assemblyView = view.assemblyView
            ? AssemblyViewMode(
                explosionRatio: view.explosionRatio,
                hidden: view.assemblyHidden,
                section: view.assemblySection,
                partSelection: view.assemblyPartSelection
            )
            : nil
        let measuredVolumes = selectedPart.flatMap { part in objects.first { $0.mesh == part.mesh }?.volumeAt(part.index)?.mesh }.map { Set([$0]) }
        let filamentNames = (profiles?.allFilaments ?? []).map { id in
            presets?.filaments.first { $0.name == id.value }?.label ?? id.value
        }
        let layerRangeHint = selectedLayerRange.flatMap { range -> LayerRangeHint? in
            if view.assemblyView { return nil }
            let owner = selectedRange?.mesh
            return LayerRangeHint(bottom: range.bottom, top: range.top, field: layerRangeEditor, indexes: Set(copies.indices.filter { copies[$0].id.mesh == owner }))
        }
        let simplified: Set<ScenePath> = view.simplify.flatMap { $0.wireframe ? $0 : nil }?.preview.map { [$0.mesh] } ?? []
        let subdivided: Set<ScenePath> = (view.painting?.texture?.subdivision?.mesh).map { [$0] } ?? []
        let wireframes = simplified.union(subdivided).union(textureWireframe(view.painting))
        let sliceNotices = result.map { sliced in sliced.notices.map { sliceNotice($0, sliced.objects, objects) } } ?? []
        let clearance = validation.flatMap { $0.error != nil && (!$0.clearance.isEmpty || !$0.heightLimitFill.isEmpty) ? $0 : nil }
            .map { PlateClearance(outlines: $0.clearance, fill: $0.clearanceFill, heightLimitFill: $0.heightLimitFill) }
        // is_bbl_vendor(), which the plate settings dialog's own plate type goes by too.
        let lidar = presetValue(.printer, "scan_first_layer").map { presets?.plateBedTypeSelectable == true && $0 == "1" }
        let exclusion = PlateExclusion(
            heights: validation?.exclusionHeights ?? [],
            colors: validation.flatMap { $0.exclusionColors.isEmpty ? nil : $0.exclusionColors } ?? plate?.geometry.exclusionColors ?? [],
            intersections: validation?.exclusionIntersections ?? []
        )
        let imexGhosts = currentImexGhosts()
        // CenterOfMass::render(): not in the assembly view, nor under a tool but the move, rotate,
        // scale and lay on face ones; the variable layer height is no tool there.
        let weighed = !objectMasses.isEmpty && !view.assemblyView && view.painting == nil && view.cut == nil && view.simplify == nil &&
            view.text == nil && view.svg == nil && view.measure == nil && view.brimEars == nil && view.meshBoolean == nil
        let centerOfMass = weighed
            ? CenterOfMassView(
                objects: objectMasses,
                plates: LinkedHashMap(copies.compactMap { copy in plateOf(copy.instance).map { (copy.id, $0) } })
            )
            : nil
        let imexGhostTooltips = LinkedHashMap((imexGhosts?.heads ?? []).map { ghost in
            (
                ghost.head,
                imexGhostTooltip(
                    ghost.head,
                    presets?.imexPhysicalExtruderMap ?? [],
                    plateSettings.imexHeadFilamentMap(),
                    presets?.filamentColors ?? []
                )
            )
        })
        let canvasSection = CanvasSectionView(
            ratio: section.ratio,
            normal: section.normal,
            aims: section.aims,
            assembly: view.assemblyView,
            // _get_section_view_plane() over the plate's objects; the assembly view places its own.
            plane: view.assemblyView ? nil : sectionViewSphere().flatMap { section.plane($0.first, $0.second) },
            cut: !view.assemblyView && section.active ? view.canvasSectionCut : nil
        )
        let customizedPlates = Set(partPlates().indices.filter { partPlates()[$0].settings.plateSettingsChoice() != PlateSettingsChoice() })
        let selectedPosition: ObjectPosition?
        if tools.wipeTower {
            // update_settings_value() of the wipe tower: the centre of its box.
            selectedPosition = wipeTowerCenter().map { ObjectPosition(x: $0.x, y: $0.y, z: $0.z) }
        } else if group != nil {
            // update_settings_value() of a group: "Translate" from where it stands.
            selectedPosition = ObjectPosition(x: 0.0, y: 0.0, z: 0.0)
        } else if let volume, let selected {
            // update_settings_value() of a volume: its offset in the object, or in the world.
            let translation = (moveObjectCoordinates ? volume.matrix : selected.placement * volume.matrix).translation
            selectedPosition = ObjectPosition(x: translation.x, y: translation.y, z: translation.z)
        } else {
            selectedPosition = (view.assemblyView ? assembled : selected?.placement).map { ObjectPosition(x: $0.columns[12], y: $0.columns[13], z: $0.columns[14]) }
        }
        let connectorVolumes: Set<String>? = (connectorsSelected ? selectedConnectors : nil)
            .flatMap { copy in objects.first { $0.mesh == copy.mesh } }
            .map { Set($0.parts.filter { $0.cutInfo.connector }.map { $0.mesh.value }) }
        let highlightedVolumes = connectorVolumes ?? (
            selectedParts().count > 1 ? Set(selectedParts().compactMap { part in selectedPartOwner?.volumeAt(part.index)?.mesh.value }) : []
        )
        let shownRotation = volumeRotation ?? (view.assemblyView ? assembledRotation : selected?.rotationDegrees)
        let selectedRotation = group != nil ? Vector3(x: 0.0, y: 0.0, z: 0.0) : shownRotation
        let canResetRotation: Bool
        if group != nil {
            canResetRotation = false
        } else if let volume {
            // update_reset_buttons_visibility() of a volume: its own rotation against the one it started from.
            canResetRotation = view.volumeRotationStart.map { start in !volume.matrix.hasLinearPartOf(start) } == true
        } else if view.assemblyView {
            canResetRotation = assembled != nil && rotationStart != nil && !assembled!.hasLinearPartOf(rotationStart!)
        } else {
            canResetRotation = selected != nil && rotationStart != nil && !selected!.placement.hasLinearPartOf(rotationStart!)
        }
        let canResetRotationToZero = group == nil && shownRotation.map { rotation in [rotation.x, rotation.y, rotation.z].contains { abs($0) > 0.001 } } == true
        let selectedScale: Vector3?
        if group != nil {
            selectedScale = Vector3(x: 100.0, y: 100.0, z: 100.0)
        } else if let volume {
            // update_settings_value() of a volume: its own scaling factor in its own coordinates, 100 % in the others.
            if scaleCoordinates == .local {
                let factor = AssemblyTransforms.scalingFactor(volume.matrix)
                selectedScale = Vector3(x: factor.x * 100.0, y: factor.y * 100.0, z: factor.z * 100.0)
            } else {
                selectedScale = Vector3(x: 100.0, y: 100.0, z: 100.0)
            }
        } else if moveObjectCoordinates {
            // update_settings_value() of a copy in object coordinates: its scaling factor.
            selectedScale = (selected?.placement.scalingFactor()).map { Vector3(x: $0.x * 100.0, y: $0.y * 100.0, z: $0.z * 100.0) }
        } else {
            // update_settings_value() in world coordinates: size over the unscaled size.
            selectedScale = selected.map {
                Vector3(
                    x: $0.dimensions.widthMillimeters / $0.unscaledDimensions.widthMillimeters * 100.0,
                    y: $0.dimensions.depthMillimeters / $0.unscaledDimensions.depthMillimeters * 100.0,
                    z: $0.dimensions.heightMillimeters / $0.unscaledDimensions.heightMillimeters * 100.0
                )
            }
        }
        let selectedSize: Vector3?
        if let group {
            selectedSize = group.size
        } else if volume != nil {
            selectedSize = volumeBox?.size
        } else if moveObjectCoordinates {
            // The bounding box in the copy's own axes: its unscaled size times its scaling factor.
            selectedSize = selected.map { copy in
                let factor = copy.placement.scalingFactor()
                let local = copy.localDimensions
                return Vector3(x: local.widthMillimeters * factor.x, y: local.depthMillimeters * factor.y, z: local.heightMillimeters * factor.z)
            }
        } else {
            selectedSize = (selected?.dimensions).map { Vector3(x: $0.widthMillimeters, y: $0.depthMillimeters, z: $0.heightMillimeters) }
        }
        let paintedFilaments: [Int] = view.painting.flatMap { $0.kind == .color ? $0 : nil }.map { mode -> [Int] in
            guard let target = objects.first(where: { $0.mesh == mode.mesh }) else { return [] }
            let count = (presets?.filamentColors ?? []).count
            // ModelVolume::extruder_id() of the model parts, then the painted states.
            func used(_ own: Int) -> Int {
                let extruder = own > 0 ? own : target.settings.extruderNumber
                return extruder > 0 ? extruder - 1 : 0
            }
            let bases = [used(target.volume.settings.extruderNumber)] +
                target.parts.filter { $0.type == .part }.map { used($0.settings.extruderNumber) }
            let painted = target.paintedMeshes.filter { $0.kind == .color }.map { $0.state - 1 }
            return Set((bases + painted).filter { (0..<count).contains($0) }).sorted()
        } ?? []
        let volumeSphere = (volume?.description?.sphere).map { sphere -> BoundingSphere in
            let copy = selectedObject.map { copies[$0] }
            guard view.assemblyView, let copy else { return sphere }
            let assemble = copy.instance.assemble ?? Transform3.identity
            let matrix = volume!.matrix
            // AssemblyPlacement: the volume's explosion along its assemble offset and its own offset.
            let toAssembly = copy.instance.offsetToAssembly ?? Vector3(x: 0.0, y: 0.0, z: 0.0)
            let own = matrix.translation
            let explosion = (assemble * matrix).transformVector(Vector3(x: toAssembly.x + own.x, y: toAssembly.y + own.y, z: toAssembly.z + own.z))
            let fromPlate = assemble * copy.instance.inspection.placement.inverse()
            let moved = {
                let v = fromPlate.transformVector(sphere.center)
                let t = fromPlate.translation
                return Vector3(x: v.x + t.x, y: v.y + t.y, z: v.z + t.z)
            }()
            let ratio = view.explosionRatio - 1.0
            return BoundingSphere(
                center: Vector3(x: moved.x + explosion.x * ratio, y: moved.y + explosion.y * ratio, z: moved.z + explosion.z * ratio),
                radius: sphere.radius
            )
        }
        let paintSection = view.painting.flatMap { mode -> PaintSectionView? in
            guard let copy = selectedObject.map({ copies[$0] }) else { return nil }
            // ObjectClipper::set_position_by_ratio(): about the copy's offset, or in the
            // assembly view its assemble offset spread by the explosion, as far as the
            // radius of its box (m_active_inst_bb_radius) either side.
            let center: Vector3
            if view.assemblyView {
                let assemble = (copy.instance.assemble ?? Transform3.identity).translation
                let spread = copy.instance.offsetToAssembly ?? Vector3(x: 0.0, y: 0.0, z: 0.0)
                let ratio = view.explosionRatio - 1.0
                center = Vector3(x: assemble.x + spread.x * ratio, y: assemble.y + spread.y * ratio, z: assemble.z + spread.z * ratio)
            } else {
                center = copy.instance.inspection.placement.translation
            }
            // GLGizmoTextureDisplacement keeps no ObjectClipper: the section view clips it as any volume.
            if mode.kind == .textureDisplacement { return nil }
            return PaintSectionView(
                position: section.ratio,
                normal: section.normal,
                center: center,
                radius: clipperRadius(copy),
                cut: section.active ? mode.section : nil
            )
        } ?? view.brimEars.flatMap { mode -> PaintSectionView? in
            // set_position_by_ratio(ratio, false, true): a level plane about the copy's offset.
            guard let copy = copies.first(where: { $0.id == mode.copy }) else { return nil }
            let center = copy.instance.inspection.placement.translation
            return PaintSectionView(
                position: section.ratio,
                normal: section.normal,
                center: center,
                radius: clipperRadius(copy),
                cut: section.active ? mode.section : nil,
                level: true
            )
        }
        let volumeScale: VolumeScaleFrame?
        if let volume, let selected, let volumeBox {
            let reference = switch scaleCoordinates {
            case .world?: Transform3.identity
            case .instance?: selected.placement
            default: selected.placement * volume.matrix
            }
            volumeScale = VolumeScaleFrame(reference: reference, box: volumeBox, instance: selected.placement, volume: volume.matrix)
        } else {
            volumeScale = nil
        }
        let clashes = { (copy: SceneCopy) in copy.instance.inspection.fit == .partlyOutside || collidingCopies.contains(copy.id) }
        var clashed: [PlateObject] = []
        for copy in copies where copy.instance.printable && clashes(copy) && !clashed.contains(copy.plateObject) {
            clashed.append(copy.plateObject)
        }
        return PrepareUiState(
            plate: plate,
            importing: importing && loadProgress == nil,
            sceneObjects: sceneObjects,
            sceneCopies: copies,
            selectedObject: selectedObject,
            selectedObjects: selectedIndexes,
            selectionMenu: selectionMenu,
            // GLGizmosManager::refresh_on_off_state(): a gizmo the selection can't take closes.
            gizmo: gizmo.flatMap { canEditPlate && tools.allows($0) ? $0 : nil },
            flatteningPlanes: gizmo == .layOnFace ? view.flatteningPlanes : [],
            painting: view.painting.flatMap { mode in objects.contains { $0.mesh == mode.mesh } && canEditPlate ? mode : nil },
            cut: view.cut.flatMap { mode in objects.contains { $0.mesh == mode.mesh } && canEditPlate ? mode : nil },
            layerEditing: layerEditingMode,
            // iOS: also while the text is embossed anew (busy). EmbossUseCase puts the object it
            // wrote on the plate off the main actor, a hop before the page takes its volume, which
            // Kotlin does at once on the main thread; in between the window went for a frame, and
            // its text box with the keyboard's focus and the keys typed into it.
            text: view.text.flatMap { mode in (objects.contains { $0.mesh == mode.volume.mesh } || mode.busy) && canEditPlate ? mode : nil },
            svg: view.svg.flatMap { mode in objects.contains { $0.mesh == mode.volume.mesh } && canEditPlate ? mode : nil },
            embossRequest: canEditPlate ? embossRequest : nil,
            zoomToSelection: zoomToSelection,
            projectResets: projectResets,
            projectOpened: !objects.isEmpty || project.document != nil,
            measure: canEditPlate ? view.measure : nil,
            measuredCopies: Set(selectedInstances),
            measuredVolumes: measuredVolumes,
            // In the assembly view the tools need an explosion ratio of 1 ("Please confirm
            // explosion ratio = 1"), and a copy there has its model parts alone.
            canMeasure: canEditPlate && tools.measure,
            canAssemble: canEditPlate && tools.assembly,
            brimEars: view.brimEars.flatMap { mode in objects.contains { $0.mesh == mode.copy.mesh } && canEditPlate ? mode : nil },
            canEditBrimEars: canEditPlate && selectedInstances.count == 1 && selectedPart == nil,
            meshBoolean: meshBoolean,
            canMeshBoolean: canEditPlate && tools.meshBoolean,
            assemblyView: assemblyView,
            canOpenAssemblyView: hasAssembleView(),
            canEditLayers: canEditPlate && layerEditingObject() != nil,
            wipeTower: wipeTower,
            builtWipeTower: result?.wipeTower,
            filamentColors: (presets?.filamentColors ?? []).compactMap(parseFilamentColor),
            filamentNames: filamentNames,
            filamentDisplayTypes: presets?.filamentDisplayTypes ?? [],
            flushing: flushing,
            settingsClipboard: settingsClipboard,
            listClipboard: listClipboard,
            layerRangeHint: layerRangeHint,
            simplify: view.simplify.flatMap { mode in objects.contains { $0.mesh == mode.volume.mesh } ? mode : nil },
            wireframes: wireframes,
            textureAdjust: textureAdjustView(view.painting, selectedObject.map { copies[$0] }),
            textureView: textureViewOf(view.painting),
            overhangNormalZ: overhangNormalZ,
            currentPlateCopies: Set(copies.indices.filter { plateOf(copies[$0].instance) == currentPlate }),
            printSequence: validation?.sequence ?? [],
            validationError: validation?.error.map { notice($0, objects) },
            validationWarnings: (validation?.warnings ?? []).map { notice($0, objects) },
            sliceNotices: sliceNotices,
            postProcessSkipped: result?.postProcessSkipped == true,
            plateNotices: validation?.notices ?? [],
            primeTowerOutside: result?.primeTowerOutside == true,
            seqPrintInfo: seqPrintInfo,
            exportFinished: exportFinished,
            noticeNotifications: plateNotices.filter { $0.notificationLevel != nil },
            simplifySuggestions: simplifySuggestions.compactMap { mesh in objects.first { $0.mesh == mesh } },
            profileUpdates: profileUpdates,
            profileUpdatesInstalled: profileUpdatesInstalled,
            clearance: clearance,
            sequentialPrint: sequentialPrint(),
            copyClearances: validation?.copyClearances ?? [],
            bedType: currentBedType(),
            selectionCoordinates: windowCoordinates(view) ?? view.coordinates,
            arrangeOptionsOpen: view.arrangeOptionsOpen && !objects.isEmpty && canEditPlate,
            arrangeSettings: currentArrangeSettings,
            lidar: lidar,
            plateJob: plateJob,
            arrangeOngoing: arrangeOngoing,
            zeroSizeObjects: zeroSizeObjects,
            clipboard: clipboard,
            // While the painting tool is open, Undo and Redo work on its strokes (the gizmo's stack),
            // and while the cut gizmo is, on its plane.
            canUndo: view.cut?.canUndo ?? view.painting?.canUndo ?? canUndo,
            canRedo: view.cut?.canRedo ?? view.painting?.canRedo ?? canRedo,
            plateOrigins: plateOrigins(),
            currentPlate: currentPlate,
            canAddPlate: canAddPlate && canEditPlate,
            canDeletePlate: canDeletePlate && canEditPlate,
            plateNames: plates.map { $0.name },
            lockedPlates: lockedPlates(),
            customizedPlates: customizedPlates,
            plateSettings: plateSettings.plateSettingsChoice(),
            imexModes: presets?.imexModes ?? [],
            plateImexMode: plateSettings.imexMode(),
            plateImexModes: partPlates().map { $0.settings.effectiveImexMode(presets?.imexProcessMode ?? "") },
            imexConflict: validation?.imexConflict == true,
            exclusion: exclusion,
            imexGhosts: imexGhosts,
            centerOfMass: centerOfMass,
            xray: view.xray,
            imexGhostTooltips: imexGhostTooltips,
            layerSequencePrompt: layerSequencePrompt,
            // wxGetApp().get_mode(), which the tabs describe their settings in.
            cutSelectable: settingsTabs[.print]?.settings?.mode != .simple,
            modifiersOffered: settingsTabs[.print]?.settings?.mode != .simple,
            bedTypes: presets?.bedTypes ?? [],
            plateBedTypeSelectable: presets?.plateBedTypeSelectable == true,
            spiralVaseMode: spiralVaseMode(),
            printerI3: presetValue(.printer, "printer_structure") == "i3",
            objectInfo: objectInfo(view, volume),
            group: group,
            selectedPosition: selectedPosition,
            wipeTowerSelected: tools.wipeTower,
            tools: tools,
            moveObjectCoordinates: moveObjectCoordinates,
            canMoveObjectCoordinates: selectedObject != nil && selectedInstances.count == 1 && !view.wipeTowerSelected,
            moveFrame: moveObjectCoordinates ? (view.assemblyView ? assembled : selected?.placement) : nil,
            selectedVolume: volume,
            volumeGroup: selectedParts().count > 1 ? selectedParts() : [],
            highlightedVolumes: highlightedVolumes,
            cutPartsLoaded: cutPartsLoaded,
            cutPartsLoads: cutPartsLoads,
            scaleCoordinates: scaleCoordinates,
            volumeScale: volumeScale,
            toolOpen: view.gizmoOpen,
            volumeSphere: volumeSphere,
            paintSection: paintSection,
            section: section,
            canvasSection: canvasSection,
            paintedFilaments: paintedFilaments,
            selectedRotation: selectedRotation,
            canResetRotation: canResetRotation,
            canResetRotationToZero: canResetRotationToZero,
            selectedScale: selectedScale,
            selectedSize: selectedSize,
            uniformScale: uniformScale,
            objectClashed: copies.contains(where: clashes),
            clashedObjects: clashed,
            slicing: slicing,
            slicesCompleted: slicesCompleted,
            slicesCancelled: slicesCancelled,
            problem: problem,
            // Objects are loaded and placed by the engine.
            canEditPlate: canEditPlate,
            canSlice: canSlice,
            sliceMode: sliceMode,
            sliceEnabled: sliceEnabled
        )
    }
}

extension Array where Element == PlateObject {
    /// The objects with the gizmo's decimated mesh in place of its volume: the
    /// object's own mesh of the copy it works on, or the part in every copy, and
    /// without the painting drawn over the old mesh.
    fileprivate func withSimplified(_ mode: SimplifyMode, _ selected: PlateInstanceId?) -> [PlateObject] {
        guard let preview = mode.preview?.mesh else { return self }
        return map { plateObject in
            if plateObject.mesh != mode.volume.mesh { return plateObject }
            let shown: PlateObject
            if mode.volume.index == 0 {
                let copy = selected.flatMap { $0.mesh == plateObject.mesh ? $0 : nil }?.instance ?? 0
                var instance = plateObject.instances[copy]
                instance.inspection.mesh = preview
                shown = plateObject.withInstance(copy, instance)
            } else {
                var part = plateObject.parts[mode.volume.index - 1]
                part.mesh = preview
                shown = plateObject.withPartAt(mode.volume.index - 1, part)
            }
            return shown.withPainted(PaintedFacets(), [])
        }
    }
}

extension PlateState {
    /// GLGizmoTextureDisplacement::refresh_wireframe(): with "Wireframe" on, the
    /// edges of the first model part as it is on screen - its displaced preview
    /// in the "Normal" view, else its own mesh.
    fileprivate func textureWireframe(_ painting: PaintingMode?) -> Set<ScenePath> {
        guard let painting, let texture = painting.texture, texture.wireframe else { return [] }
        if let shown = texture.preview?[texture.ownerVolume] { return [shown] }
        guard let owner = objects.first(where: { $0.mesh == painting.mesh }) else { return [] }
        if texture.ownerVolume == 0 { return Set(owner.instances.map { $0.inspection.mesh }) }
        return (owner.parts.getOrNull(texture.ownerVolume - 1)?.mesh).map { [$0] } ?? []
    }

    /// render_adjust_texture_gizmo()'s handle while "Adjust placement" is on: the
    /// active layer's anchor and placement, on the first model part of the copy
    /// the tool paints (the copy's placement times the part's own).
    fileprivate func textureAdjustView(_ painting: PaintingMode?, _ copy: SceneCopy?) -> TextureAdjustView? {
        guard let painting, let texture = painting.texture, texture.adjustPlacement else { return nil }
        guard let layer = texture.active, let anchor = layer.anchor else { return nil }
        guard let owner = objects.first(where: { $0.mesh == painting.mesh }) else { return nil }
        guard let instance = owner.instances.getOrNull(copy.flatMap { $0.id.mesh == owner.mesh ? $0 : nil }?.id.instance ?? 0) else { return nil }
        let placement = instance.inspection.placement
        let world: Transform3
        if texture.ownerVolume == 0 {
            world = placement
        } else {
            guard let part = owner.parts.getOrNull(texture.ownerVolume - 1) else { return nil }
            world = placement * part.placement
        }
        let settings = layer.settings
        return TextureAdjustView(
            world: world,
            plane: anchor.plane,
            u: anchor.u,
            v: anchor.v,
            normal: anchor.normal,
            handleHalf: texture.handleHalf,
            tileSize: settings.tileSize,
            rotation: settings.rotation,
            offsetU: settings.offsetU,
            offsetV: settings.offsetV,
            aspect: layer.aspect
        )
    }

    /// GLGizmoTextureDisplacement's drawings on its first model part
    /// (render_painter_gizmo()): the View row's Fast, Checker or Distortion from
    /// the engine's file, with the active layer as its controls show it; the
    /// islands selected in the UV editor, with an island gesture in the pane
    /// moving their texture in the fast view; and the seams of an Unwrap layer
    /// with the start of a seam path, over everything while they are being
    /// marked or "Wireframe" is on.
    fileprivate func textureViewOf(_ painting: PaintingMode?) -> TextureView? {
        guard let painting, let texture = painting.texture else { return nil }
        guard let owner = objects.first(where: { $0.mesh == painting.mesh }) else { return nil }
        let keys: Set<String>
        if texture.ownerVolume == 0 {
            keys = Set(owner.instances.map { $0.inspection.mesh.value })
        } else {
            guard let mesh = owner.parts.getOrNull(texture.ownerVolume - 1)?.mesh.value else { return nil }
            keys = [mesh]
        }
        guard let settings = texture.active?.settings else { return nil }
        let editor = texture.unwrapLayer ? texture.uvEditor : nil
        let drag = editor?.drag
        let pane = editor?.pane
        let dragged: Set<Int> = if let drag, let pane {
            textureUvMoveSet(pane, drag.island, drag.selection, drag.rotation == 0.0 && drag.scale == 1.0)
        } else {
            []
        }
        let islandDelta: [Float]? = if let drag, let pane { textureUvDragDelta(pane, settings, drag) } else { nil }
        return TextureView(
            volumeKeys: keys,
            view: texture.shadedView != nil ? texture.viewFile : nil,
            depth: settings.depth,
            tileSize: settings.tileSize,
            rotation: settings.rotation,
            offsetU: settings.offsetU,
            offsetV: settings.offsetV,
            invert: settings.invert,
            midlevel: settings.midlevel,
            tile: settings.tile,
            mirroredRepeat: settings.tileMethod == .mirroredRepeat,
            inObject: texture.uvInObject,
            seams: texture.unwrapLayer ? texture.uvSeams : nil,
            ring: editor.flatMap { $0.markSeams && $0.seamPath ? $0.ring : nil },
            seamsOnTop: texture.wireframe || editor?.markSeams == true,
            islands: editor?.highlight,
            // The fast view moves the dragged island's relief with it (island_delta); only its own triangles move
            // while it turns or scales, the selection with it while it moves.
            draggedIslands: texture.shadedView == .fast ? dragged : [],
            islandDelta: islandDelta
        )
    }
}

extension Array where Element == PlateObject {
    /// render_painter_gizmo()'s show_paint_overlay: the Fast view shows the paint
    /// of its own layer in its relief, Checker and Distortion show no paint on
    /// the part at all.
    fileprivate func withTextureView(_ painting: PaintingMode?) -> [PlateObject] {
        guard let painting, let texture = painting.texture else { return self }
        guard let kind = texture.shadedView, texture.viewFile != nil else { return self }
        return map { plateObject in
            if plateObject.mesh != painting.mesh { return plateObject }
            let kept = plateObject.paintedMeshes.filter { mesh in
                switch kind {
                case .fast: mesh.kind != .textureDisplacement
                default: mesh.volume != texture.ownerVolume
                }
            }
            return kept.count == plateObject.paintedMeshes.count ? plateObject : plateObject.withPainted(plateObject.painted, kept)
        }
    }

    /// GLGizmoTextureDisplacement::render_preview_mesh(): the painted parts of the
    /// object drawn as Bake would leave them, in every copy, without the paint;
    /// with a colouring layer, each triangle in the colour it prints in
    /// (group_preview_by_color()).
    /// render_subdivide_preview(): while the subdivision's preview is shown, the
    /// first model part is drawn subdivided with its wireframe, the paint kept.
    fileprivate func withTexturePreview(_ painting: PaintingMode?) -> [PlateObject] {
        guard let painting, let texture = painting.texture else { return self }
        func withOwnMesh(_ plateObject: PlateObject, _ mesh: ScenePath) -> PlateObject {
            var shown = plateObject
            for copy in plateObject.instances.indices {
                var instance = shown.instances[copy]
                instance.inspection.mesh = mesh
                shown = shown.withInstance(copy, instance)
            }
            return shown
        }
        if let subdivision = texture.subdivision {
            guard let mesh = subdivision.mesh else { return self }
            return map { plateObject in
                if plateObject.mesh != painting.mesh { return plateObject }
                if subdivision.volume == 0 { return withOwnMesh(plateObject, mesh) }
                return plateObject.withParts(plateObject.parts.enumerated().map { index, part in
                    if index + 1 != subdivision.volume { return part }
                    var part = part
                    part.mesh = mesh
                    return part
                })
            }
        }
        guard let preview = texture.preview, !preview.isEmpty else { return self }
        return map { plateObject in
            if plateObject.mesh != painting.mesh { return plateObject }
            let shown = preview[0].map { withOwnMesh(plateObject, $0) } ?? plateObject
            let parts = shown.parts.enumerated().map { index, part in
                guard let mesh = preview[index + 1] else { return part }
                var part = part
                part.mesh = mesh
                return part
            }
            let colors = texture.previewColors.map { run in
                PaintedMesh(state: 0, mesh: run.mesh, kind: .color, volume: run.volume, color: run.color)
            }
            return shown.withParts(parts).withPainted(shown.painted, colors)
        }
    }
}

/// GLGizmoMeasure::on_is_activable() in the assembly view: abs(explosion ratio - 1) < 1e-2.
private let explosionRatioEpsilon = 1e-2

extension Transform3 {
    /// Whether the rotation and scale match [other]'s, within rounding.
    fileprivate func hasLinearPartOf(_ other: Transform3) -> Bool {
        (0..<11).filter { $0 % 4 != 3 }.allSatisfy { abs(columns[$0] - other.columns[$0]) < 1e-6 }
    }
}

/// Kotlin's Pair, which compares and hashes by value where a Swift tuple does not.
internal struct Pair<A, B> {
    var first: A
    var second: B

    init(_ first: A, _ second: B) {
        self.first = first
        self.second = second
    }
}

extension Pair: Equatable where A: Equatable, B: Equatable {}

extension Pair: Hashable where A: Hashable, B: Hashable {}

extension Pair: Sendable where A: Sendable, B: Sendable {}
