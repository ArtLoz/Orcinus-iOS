// Port of :slicing:api SlicerEngine.kt of the Android version.

import CoreModel

public typealias SliceProgressListener = @Sendable (_ progress: SliceProgress) -> Void

/// Stable port into a slicing engine. No OrcaSlicer, JNI, or Android type may
/// appear in this contract. Implementations may run the engine in another
/// process, so every call can suspend.
public protocol SlicerEngine: Sendable {
    /// Prepares the engine on first use and reports whether it can slice.
    func status() async -> EngineStatus

    /// Suspends until the job ends. Cancelling the calling coroutine cancels
    /// the job. Progress may arrive on any thread.
    func slice(
        request: SliceRequest,
        progressListener: @escaping SliceProgressListener
    ) async -> SliceOutcome

    /// Returns true only when the active job accepted the cancellation.
    func cancel(jobId: SliceJobId) async -> Bool

    /// GUI_App::load_language(): the engine's own messages, such as its print
    /// validation, in the language of OrcaSlicer's catalogue [catalog] ("ru",
    /// "zh_CN"; "en" for none), as the app shows its texts.
    func setLanguage(catalog: String) async

    /// The thumbnails the G-code of the printer of [profiles] holds, which the
    /// caller renders before it slices (SliceRequest.thumbnails).
    func thumbnailSizes(profiles: SlicingProfileSelection) async -> ThumbnailSizesOutcome
}

public extension SlicerEngine {
    func setLanguage(catalog: String) async {}
}

/// The plate and its models as the engine sees them, for the 3D view: the plate
/// of the selected printer, and models placed on it the way slicing places them.
/// Geometry is written into files the caller chooses.
public protocol PlateInspector: Sendable {
    /// PartPlateList::select_plate(): the requests that follow are for the
    /// plate at [index] of [count] plates, which stands where PlateGrid puts
    /// it: objects are judged by its build volume, new ones placed on it, and
    /// slicing prints it.
    func selectPlate(index: Int, count: Int) async

    /// Describes the plate and writes its bed model and texture into [directory].
    func describePlate(profiles: SlicingProfileSelection, directory: ScenePath) async -> PlateDescriptionOutcome

    /// GLVolumeCollection::get_selection_support_normal_z(): the slope.normal_z
    /// the canvas highlights overhangs from, after the support settings of the
    /// edited presets of [profiles]; null when they cannot be selected.
    func overhangNormalZ(profiles: SlicingProfileSelection) async -> Float?

    /// GLCanvas3D::CenterOfMass::model_markers(): what the canvas's center of
    /// mass markers weigh of every object of [plate], in its order and in its
    /// own coordinates, with the filament densities of [profiles]; null when
    /// they cannot be read.
    func objectMasses(plate: [PlacedModel], profiles: SlicingProfileSelection) async -> [ObjectMass]?

    /// Plater::priv::update_background_process(): [plate] applied to its print
    /// and validated, as the desktop app does after every change; null when it
    /// cannot be read.
    func validatePlate(plate: [PlacedModel], profiles: SlicingProfileSelection, plateSettings: ModelSettings) async -> PlateValidation?

    /// Plater.cpp's collect_imex_warnings() before the slice button slices: of
    /// the plates at [plates], among the plates whose own settings
    /// [plateSettings] are and whose objects stand in [plate], what a parallel
    /// IDEX/IQEX mode warns of; one list per plate asked for, empty for none.
    func imexPreSliceWarnings(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: [ModelSettings],
        plates: [Int]
    ) async -> [[String]]

    /// Loads [model], writes its mesh to [mesh], and places it as OrcaSlicer
    /// places an object added to the plate that already holds [plate].
    func inspect(
        model: ModelSource,
        profiles: SlicingProfileSelection,
        mesh: ScenePath,
        plate: [PlacedModel]
    ) async -> ModelInspectionOutcome

    /// Plater::priv::load_files() for the model files [sources] of any type the
    /// desktop app imports: their objects are loaded, with the questions and
    /// message boxes of the desktop app, and placed together on the plate that
    /// holds [plate]. A question is answered by loading again with [answers],
    /// by dialog id; the questions about every file but the first are told
    /// apart by the file's place ("model_in_meters@1"). The engine writes
    /// every object's meshes into files whose names start with [prefix]. A
    /// single 3MF file loads as [load] asks, which the user [chosen] in
    /// ProjectDropDialog when set; a project loads onto an empty plate and
    /// selects its presets. Several files are model files, none a 3MF file;
    /// with [askMulti] the user is asked whether they make one object.
    /// [progress] is told, on any thread while the load runs, what load_files()
    /// tells its ProgressDialog; [cancelLoad] is its Cancel.
    func load(
        sources: [ModelPath],
        profiles: SlicingProfileSelection,
        plate: [PlacedModel],
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        load: ModelLoad,
        chosen: Bool,
        /// StepMeshDialog's answers for the STEP files that asked, by their place among [sources].
        stepMeshes: LinkedHashMap<Int, StepMeshOptions>,
        askMulti: Bool,
        /// TextureImportDialog's answers for the files that asked, by their place among [sources].
        textures: LinkedHashMap<Int, TextureImportChoice>,
        /// The load's percent and the name of the file it reads ("Loading file: %s").
        progress: @escaping @Sendable (_ percent: Int, _ file: String) -> Void
    ) async -> ModelLoadOutcome

    /// The Cancel of load_files()'s ProgressDialog: the load that runs stops
    /// at its next update and answers ModelLoadOutcome.Cancelled. It returns
    /// at once, from any thread.
    func cancelLoad()

    /// Plater::load_gcode() and Print::export_gcode_from_previous_file(): the
    /// G-code file [gcode] read by GCodeProcessor::process_file(), its moves
    /// standing on the plate at [plateIndex] of [plateCount], written as the
    /// preview's toolpaths into [toolpaths], and what the plate keeps of it for
    /// its 3MF files into [sliceInfo] (null writes none). With [applyBedType]
    /// the G-code's plate type becomes the project's, as load_gcode() sets it.
    func loadGcode(
        gcode: OutputPath,
        toolpaths: ScenePath,
        sliceInfo: ScenePath?,
        plateIndex: Int,
        plateCount: Int,
        applyBedType: Bool
    ) async -> GcodeLoadOutcome

    /// Plater::export_3mf() for "Save project": the objects of every plate in
    /// [plate], the configuration of [profiles] with the project's values the
    /// [plates] keep (their wipe tower positions, the flushing volumes), the
    /// presets the project brought, and the plates with their names, locks,
    /// own settings, codes on their layers and pictures, written to [path] as
    /// OrcaSlicer writes a project, with what the project it was opened from
    /// holds besides its objects ([projectInfo], LoadedProject.info). With
    /// [sliced], Plater::export_gcode_3mf(): the G-code and slice info of the
    /// plate at [currentPlate] or of every sliced plate besides.
    func saveProject(
        path: ScenePath,
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plates: [ProjectPlate],
        projectInfo: ScenePath?,
        currentPlate: Int,
        sliced: SlicedPlates
    ) async -> ProjectSaveOutcome

    /// Plater::export_stl(false, true): the object at [index] of [plate], whole,
    /// written to [path] as [format].
    func exportMesh(
        plate: [PlacedModel],
        index: Int,
        format: MeshFormat,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> MeshExportOutcome

    /// Plater::export_stl(false, selection_only, multi_stls): the [copies] of
    /// the selection, or every object of [plate] when there are none, merged
    /// into one file at [path], or with [multi] a file each beside it.
    func exportMeshes(
        plate: [PlacedModel],
        copies: [SelectedCopy],
        multi: Bool,
        format: MeshFormat,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> MeshExportOutcome

    /// GLGizmoSimplify::process(): the mesh of the volume at [volume] of the
    /// object at [index] decimated as [config] says, written to [path] as the
    /// 3D view draws that volume.
    func simplifyVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        config: SimplifyConfig,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> SimplifyOutcome

    /// ObjectList::set_volume_type(): the volume at [volume] of the object at
    /// [index] takes [type], and the volumes are sorted by type; the engine
    /// writes the object anew, with the volume's new place.
    func setVolumeType(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// GLGizmoSimplify::apply_simplify(): the volume takes its decimated mesh; the engine writes the object anew.
    func applySimplify(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        config: SimplifyConfig,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// Plater::priv::replace_volume_with_stl(): the volume at [volume]
    /// (ModelObject::volumes) of the object at [index] takes the mesh of
    /// [source]; the engine writes the object anew, named after [prefix].
    func replaceVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions?
    ) async -> ModelLoadOutcome

    /// GLCanvas3D::do_move(), do_rotate() and do_scale() of a volume: the
    /// volume at [volume] of the object at [index] takes [matrix] in the
    /// object's coordinates, and the object's copies drop onto the plate as
    /// [manipulation] lets them; the engine writes the object anew, named
    /// after [prefix]. In the assembly view ([inAssembly]) nothing drops.
    func placeVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        matrix: Transform3,
        manipulation: VolumeManipulation,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        inAssembly: Bool
    ) async -> ModelLoadOutcome

    /// GLGizmoMeshBoolean: the volumes [source] and [tool] (ModelObject::volumes)
    /// of the object at [index] are joined, subtracted or intersected; the
    /// engine writes the object anew, named after [prefix]: after the operation
    /// and, when the tool went too, after that, and tells the new volume. No
    /// object comes back for an empty result.
    func meshBoolean(
        plate: [PlacedModel],
        index: Int,
        source: Int,
        tool: Int,
        operation: MeshBooleanOperation,
        deleteInput: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// ObjectList::OnDrop() of a volume: the volume [from] (ModelObject::volumes)
    /// of the object at [index] takes the place of the volume [to], the ones
    /// between moving by one; the engine writes the object anew, named after
    /// [prefix], and tells the moved volume.
    func moveVolume(
        plate: [PlacedModel],
        index: Int,
        from: Int,
        to: Int,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// Plater::priv::reload_from_disk() of one file: [source] takes the place of
    /// the [volumes] (ModelObject::volumes) of the object at [index] that came
    /// from a file of its name or are named after it; the engine writes the
    /// object anew, named after [prefix], when one changed, and names the
    /// volumes the file had nothing for (ModelLoadOutcome.Success.failed).
    func reloadVolumes(
        plate: [PlacedModel],
        index: Int,
        volumes: [Int],
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// ObjectList::load_modifier() of one file: [source] joins the object at
    /// [index] as one volume of [type] named [name]; the engine writes the
    /// object anew, named after [prefix], and tells the new volume
    /// (ModelLoadOutcome.Success.selectedVolume). A STEP file waits for
    /// StepMeshDialog without [stepMesh].
    func loadVolume(
        plate: [PlacedModel],
        index: Int,
        source: ModelPath,
        name: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions?
    ) async -> ModelLoadOutcome

    /// StepMeshDialog::update_mesh_number_text(): the triangles the STEP file
    /// [source] that waits for the dialog makes at these deflections; 0 when
    /// the count was stopped.
    func stepTriangleCount(source: ModelPath, linearDeflection: Double, angleDeflection: Double) async -> Int64

    /// StepMeshDialog::stop_task(): a running count stops at once.
    func stopStepTriangleCount() async

    /// The STEP file kept for the dialog is let go.
    func releaseStepFile() async

    /// TextureImportDialog::start_computation(): the textured mesh of the file
    /// [source] that waits for the dialog, painted as [request] asks, its
    /// meshes written into files whose names start with [prefix]; [progress] is
    /// told the percentage done, on any thread.
    func texturePainting(
        source: ModelPath,
        request: TexturePaintingRequest,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void
    ) async -> TexturePaintingOutcome

    /// The computation that runs stops at its next check; it returns at once, from any thread.
    func cancelTexturePainting()

    /// The textured meshes kept for TextureImportDialog are let go.
    func releaseTextures() async

    /// ObjectList::load_shape_object(): a [shape] of create_mesh() joins [plate]
    /// as an object named [name], in the empty cell nearest to the centre of
    /// the plate. The engine writes its meshes named after [prefix]. [size] holds
    /// the dimensions PrimitiveSizeDialog asks for, in primitive_size_fields()
    /// order; empty, or not one finite value above zero per field, gives the
    /// default size.
    func addPrimitive(
        plate: [PlacedModel],
        shape: String,
        name: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        size: [Double]
    ) async -> ModelLoadOutcome

    /// One of OrcaSlicer's handy models, the [file] under resources/handy_models; null when it is not there.
    func handyModel(file: String) async -> ModelPath?

    /// Plater::calib_temp() and the other calibrations once the new project for
    /// them stands: the calibration's model set up on the empty plate as the
    /// calibration sets it, and the values of the selected presets it prints
    /// with changed. The engine writes its meshes named after [prefix].
    func prepareCalibration(
        params: CalibrationParams,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// What the dialogs of Input Shaping and Cornering read of the edited preset
    /// of the printer [profiles] select: its firmware, its junction deviation
    /// and the input shapers the firmware knows.
    func describeCalibrationPrinter(profiles: SlicingProfileSelection) async -> CalibrationPrinterOutcome

    /// Plater::calib_flowrate() once the new project for it stands: the objects
    /// of the flow ratio [test] set up on the empty plate, each with the flow
    /// ratio its name tells, and the values of the selected presets changed.
    /// The engine writes its meshes named after [prefix].
    func prepareFlowRateCalibration(
        test: FlowRateCalibration,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// Selection::paste_volumes_from_clipboard(): the [volumes] (ModelObject::volumes)
    /// of [source], the object the clipboard copied them from, join the object at
    /// [index] of [plate] over its copy [instance]; they keep their place when
    /// [sameInputFile] and the copies turn alike. The engine writes the object
    /// anew, named after [prefix].
    func pasteVolumes(
        plate: [PlacedModel],
        index: Int,
        instance: Int,
        source: PlacedModel,
        volumes: [Int],
        sameInputFile: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// New objects copied from [sources], objects with only the copies taken,
    /// onto [plate]: [count] rounds of them placed as [placement] says. The
    /// engine writes their meshes named after [prefix].
    func copy(
        plate: [PlacedModel],
        sources: [PlacedModel],
        count: Int,
        placement: CopyPlacement,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// The object menu's commands that change meshes: [edit] of the object at
    /// [index] of [plate], or of its volume at [volume] (ModelObject::volumes;
    /// null for the whole object). Questions are answered as for [load], and the
    /// engine writes the meshes of the objects that come of it named after [prefix].
    func edit(
        plate: [PlacedModel],
        index: Int,
        edit: ObjectEdit,
        volume: Int?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        /// What [ObjectEdit.CUT] cuts with.
        cut: ObjectCut?
    ) async -> ModelLoadOutcome

    /// The multi-selection menu's commands that change meshes: [edit] of the
    /// objects at [indexes] of [plate] as one change (edit_objects()), or of
    /// the [volumes] (ObjectPartId.index) of the one object at [indexes].
    func editObjects(
        plate: [PlacedModel],
        indexes: [Int],
        edit: ObjectEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        volumes: [Int]
    ) async -> ModelLoadOutcome

    /// GLGizmoCut3D opened on the copy at [instance] of [plateObject]: the
    /// engine keeps the object until [endCut], as the gizmo's clippers keep its
    /// meshes, and reports the bounding box its plane starts in the centre of.
    func beginCut(plateObject: PlacedModel, instance: Int, profiles: SlicingProfileSelection) async -> CutObjectOutcome

    /// What the cut gizmo shows of [plane] (ObjectCut.plane): the size of what it
    /// cuts, whether it goes through the object, the outline of the section,
    /// which of [connectors] cannot be cut with, and their shapes, written as
    /// meshes named after [meshPrefix].
    func describeCutPlane(
        plane: Transform3,
        connectors: [CutConnector],
        snapSpace: Double,
        snapBulge: Double,
        /// The dovetail cut's grooves; null for the planar cut.
        groove: CutGroove?,
        /// Whether the parts of the dovetail cut are worked out too.
        preview: Bool,
        /// The pieces of a right click as they go now, whose joined contours the section leaves out.
        parts: CutPartSelection?,
        meshPrefix: ScenePath
    ) async -> CutPlaneOutcome

    /// A right click of the cut gizmo (PartSelection::toggle_selection()): the
    /// pieces of the object split by [CutPartSelection.plane], set as
    /// [CutPartSelection.selected] (as they fall where it does not fit), with
    /// the piece the ray from [origin] along [direction] meets first turned over.
    func selectCutPart(parts: CutPartSelection, origin: Vector3, direction: Vector3, meshPrefix: ScenePath) async -> CutPartsOutcome

    /// Closes the cut gizmo, which lets its object go.
    func endCut() async

    /// Commits [manipulation] of the copy [instance] of [plateObject], with its
    /// parts, from [previous] to the instance transformation [placement], as
    /// OrcaSlicer does; with [autoDrop] off the copy is never moved onto the
    /// plate. Reports the placed copy, and the other copies of the object the
    /// manipulation changed with it (Selection::synchronize_unselected_instances()),
    /// which stand where [plateObject] says.
    func place(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        previous: Transform3,
        placement: Transform3,
        autoDrop: Bool,
        manipulation: Manipulation,
        instance: Int
    ) async -> ModelInspectionOutcome

    /// The wipe tower of the plate as the desktop canvas draws it: where it
    /// stands, how big it is and which filaments stripe it. [plateSettings]
    /// carries wipe_tower_x and wipe_tower_y when the plate places it; without
    /// them the engine answers with the position a new tower takes.
    func describeWipeTower(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings
    ) async -> WipeTowerOutcome

    /// Plater::priv::ensure_belt_purge_tower(), which update_background_process()
    /// runs on every change: the auto-generated belt purge prisms of a belt
    /// printer, one per plate whose parts print with more than one filament, kept
    /// in sync with the presets, [plateSettings] and what stands on the plates.
    /// [signatures] are the inputs the prisms were last made from, as the last
    /// call answered them (empty at first); a prism whose inputs did not change
    /// stays where it stands. The engine writes the new prisms' meshes named
    /// after [prefix].
    func ensureBeltPurgeTower(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings,
        signatures: [Int64],
        prefix: ScenePath
    ) async -> BeltPurgeTowerOutcome

    /// The flushing volumes of the plate (WipingDialog): the matrix the project
    /// carries in [plateSettings] as flush_volumes_matrix and flush_multiplier,
    /// beside the volumes OrcaSlicer works out from the filament colours.
    func describeFlushVolumes(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings
    ) async -> FlushVolumesOutcome

    /// The project's flushing volumes after [change] to the filament at [index]:
    /// the matrix of [plateSettings] brought to the filaments of [profiles], then
    /// worked out again from the colours where OrcaSlicer does it, as its "Auto
    /// flush after changing..." preference asks. The outcome tells whether the
    /// project's volumes changed, which the caller then keeps.
    func updateFlushVolumes(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings,
        change: FlushVolumesChange,
        index: Int
    ) async -> FlushVolumesOutcome

    /// GLGizmoPainterBase: opens the painting tool of [kind] on [plateObject],
    /// or on one of its parts, with the facets it is already painted with. The
    /// engine keeps the tool open until [endPainting], as the desktop gizmo
    /// keeps its selectors, and writes the painted triangles as meshes named
    /// after [meshPrefix] for the 3D view.
    func beginPainting(
        /// The object, whose model parts are painted with the facets they carry.
        plateObject: PlacedModel,
        kind: PaintKind,
        profiles: SlicingProfileSelection,
        meshPrefix: ScenePath,
        /// The copy painted and where it stands.
        placement: PaintPlacement
    ) async -> PaintingOutcome

    /// The colours the 3D view draws on [plateObject] while no painting tool is
    /// open (GLVolume's mmu_segmentation_facets): the triangles of every
    /// filament of each model part, into files whose names start with [meshPrefix].
    func paintedColors(plateObject: PlacedModel, profiles: SlicingProfileSelection, meshPrefix: ScenePath) async -> PaintingOutcome

    /// ModelVolume::update_extruder_count_when_delete_filament() and
    /// update_extruder_count() of the colours painted on [plateObject]: with
    /// [deletedFilament] (from 1) its facets take [replaceFilament] (from 1, 0
    /// for none) and those of the filaments after it the one before; then the
    /// facets beyond [filamentCount] lose their colour. The surface's facets and
    /// part facets are the object's own painting and each part's, written to
    /// files whose names start with [outputPrefix].
    func renumberPaintedFilaments(
        plateObject: PlacedModel,
        filamentCount: Int,
        deletedFilament: Int,
        replaceFilament: Int,
        profiles: SlicingProfileSelection,
        outputPrefix: ScenePath
    ) async -> PaintingOutcome

    /// Sidebar::add_custom_filament() with mixed filaments: a physical filament
    /// goes in before them, and what the object is painted with from
    /// [firstFilament] (from 1) on moves up one, as their slots do.
    func shiftPaintedFilaments(
        plateObject: PlacedModel,
        firstFilament: Int,
        profiles: SlicingProfileSelection,
        outputPrefix: ScenePath
    ) async -> PaintingOutcome

    /// One touch of a finger on the model being painted.
    func paint(stroke: PaintStroke, meshPrefix: ScenePath) async -> PaintingOutcome

    /// GLGizmoFuzzySkin's warning: fuzzy skin is "Disabled" for [plateObject],
    /// by its own settings or else by the process preset of [profiles], so the
    /// fuzzy skin painted on it does not take effect.
    func fuzzySkinDisabled(plateObject: PlacedModel, profiles: SlicingProfileSelection) async -> Bool

    /// ModelObjectsClipper::render_cut() of the assembly view: the sections of
    /// every volume of [plate] with the "Section View" plane ([normal] and
    /// [offset]), every object at its first copy's assemble transformation
    /// spread by [explosionRatio], written to [meshPath]; null while the plane
    /// meets nothing.
    func assemblySection(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        normal: Vector3,
        offset: Double,
        explosionRatio: Double,
        meshPath: ScenePath
    ) async -> ScenePath?

    /// ObjectClipper::render_cut() of a painting tool's "Section view": the
    /// sections of the volumes of [plateObject], standing at the instance
    /// transformation [placement], with [plane], kept above the plate, written
    /// to [meshPath]; null while the plane meets nothing.
    func paintingSection(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3,
        plane: ClippingPlane,
        meshPath: ScenePath
    ) async -> ScenePath?

    /// GLCanvas3D::_render_section_view_caps() of the canvas's section view:
    /// every model part of every copy of [plate] cut by [plane], kept above
    /// the plate, written to [meshPath]; null while the plane meets nothing.
    func sectionViewCut(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plane: ClippingPlane,
        meshPath: ScenePath
    ) async -> ScenePath?

    /// The painting tool's own Undo and Redo: the painting before the last stroke, or after the one undone.
    func undoPainting(meshPrefix: ScenePath) async -> PaintingOutcome

    func redoPainting(meshPrefix: ScenePath) async -> PaintingOutcome

    /// "Erase all": the painting tool's kind of paint comes off the model, which its Undo brings back.
    func clearPainting(meshPrefix: ScenePath) async -> PaintingOutcome

    /// GLGizmoMmuSegmentation::remap_filament_assignments() of the painting:
    /// the facets painted with filament i + 1 take filament remap[i] + 1, on
    /// every model part, which the tool's Undo brings back.
    func remapPainting(remap: [Int], meshPrefix: ScenePath) async -> PaintingOutcome

    /// The gap fill tool (TriangleSelectorPatch's filter state): while [gapArea]
    /// is set, in square millimetres, the painted meshes show the painting as
    /// the gap fill would leave it; null leaves the tool.
    func setGapFill(gapArea: Double?, meshPrefix: ScenePath) async -> PaintingOutcome

    /// "Perform" of the gap fill: the patches under the gap area take the state around them, which Undo brings back.
    func fillGaps(meshPrefix: ScenePath) async -> PaintingOutcome

    /// Closes the tool and reports the painted facets to keep with the object.
    func endPainting() async -> PaintingOutcome

    /// Commits [manipulation] of the objects on the plate, [plate], and reports every object as placed.
    func placeObjects(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        manipulation: PlateManipulation
    ) async -> PlateInspectionOutcome

    /// placeObjects() as the job numbered [job] (ArrangeJob, OrientJob,
    /// FillBedJob), which [progress] is told of, on any thread, as its
    /// Ctl::update_status() tells; [cancelPlacement] is its Cancel.
    func placeObjects(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        manipulation: PlateManipulation,
        job: Int64,
        progress: @escaping @Sendable (PlateJobProgress) -> Void
    ) async -> PlateInspectionOutcome

    /// The Cancel of the job numbered [job] (Worker::cancel()), which may not
    /// have started yet: it answers PlateInspectionOutcome.Cancelled and places
    /// nothing. It returns at once, from any thread.
    func cancelPlacement(job: Int64)

    /// ObjectList::load_generic_subobject(): one of OrcaSlicer's shapes joins
    /// [plateObject] as a part, a negative volume, a modifier, or a support
    /// blocker or enforcer. The engine writes the part's mesh to [mesh] and
    /// reports where it stands in the object. [size] is as addPrimitive() takes it.
    func addPart(
        plateObject: PlacedModel,
        shape: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        mesh: ScenePath,
        size: [Double]
    ) async -> ModelInspectionOutcome

    /// The faces [plateObject], with its parts, can lie on with the instance transformation [placement].
    func flatteningPlanes(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3
    ) async -> FlatteningPlanesOutcome

    /// The volume [volume] (ModelObject::volumes) of [plateObject] selected
    /// alone, its copy standing at the instance transformation [placement]:
    /// its sphere and boxes, as the gizmos and their windows take them.
    func describeVolume(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3,
        volume: Int
    ) async -> VolumeDescriptionOutcome
}

// The Kotlin interface's default arguments and default bodies. A method that
// has both takes its default body here and its default arguments as overloads
// without those parameters: one Swift method cannot be both.
public extension PlateInspector {
    func selectPlate(index: Int, count: Int) async {}

    func overhangNormalZ(profiles: SlicingProfileSelection) async -> Float? { nil }

    func objectMasses(plate: [PlacedModel], profiles: SlicingProfileSelection) async -> [ObjectMass]? { nil }

    func validatePlate(plate: [PlacedModel], profiles: SlicingProfileSelection, plateSettings: ModelSettings) async -> PlateValidation? {
        nil
    }

    func imexPreSliceWarnings(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: [ModelSettings],
        plates: [Int]
    ) async -> [[String]] {
        plates.map { _ in [] }
    }

    func load(
        sources: [ModelPath],
        profiles: SlicingProfileSelection,
        plate: [PlacedModel],
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool> = [:],
        load: ModelLoad = ModelLoad.geometry,
        chosen: Bool = false,
        stepMeshes: LinkedHashMap<Int, StepMeshOptions> = [:],
        askMulti: Bool = false,
        textures: LinkedHashMap<Int, TextureImportChoice> = [:],
        progress: @escaping @Sendable (_ percent: Int, _ file: String) -> Void = { _, _ in }
    ) async -> ModelLoadOutcome {
        await self.load(
            sources: sources, profiles: profiles, plate: plate, prefix: prefix, answers: answers, load: load, chosen: chosen,
            stepMeshes: stepMeshes, askMulti: askMulti, textures: textures, progress: progress
        )
    }

    func cancelLoad() {}

    func loadGcode(
        gcode: OutputPath,
        toolpaths: ScenePath,
        sliceInfo: ScenePath?,
        plateIndex: Int,
        plateCount: Int,
        applyBedType: Bool
    ) async -> GcodeLoadOutcome {
        .failure(GcodeLoadOutcome.Failure(message: "Opening G-code is not supported"))
    }

    func saveProject(
        path: ScenePath,
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plates: [ProjectPlate],
        projectInfo: ScenePath? = nil,
        currentPlate: Int = 0,
        sliced: SlicedPlates = SlicedPlates.none
    ) async -> ProjectSaveOutcome {
        await self.saveProject(
            path: path, plate: plate, profiles: profiles, plates: plates, projectInfo: projectInfo, currentPlate: currentPlate,
            sliced: sliced
        )
    }

    func exportMeshes(
        plate: [PlacedModel],
        copies: [SelectedCopy],
        multi: Bool,
        format: MeshFormat,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> MeshExportOutcome {
        .failure(MeshExportOutcome.Failure(message: "Exporting meshes is not supported"))
    }

    func replaceVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions? = nil
    ) async -> ModelLoadOutcome {
        await self.replaceVolume(
            plate: plate, index: index, volume: volume, source: source, profiles: profiles, prefix: prefix, stepMesh: stepMesh
        )
    }

    func placeVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        matrix: Transform3,
        manipulation: VolumeManipulation,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        inAssembly: Bool
    ) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "Placing a volume is not supported"))
    }

    // Kotlin's default: inAssembly = false.
    func placeVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        matrix: Transform3,
        manipulation: VolumeManipulation,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await self.placeVolume(
            plate: plate, index: index, volume: volume, matrix: matrix, manipulation: manipulation, profiles: profiles,
            prefix: prefix, inAssembly: false
        )
    }

    func meshBoolean(
        plate: [PlacedModel],
        index: Int,
        source: Int,
        tool: Int,
        operation: MeshBooleanOperation,
        deleteInput: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "Mesh booleans are not supported"))
    }

    func moveVolume(
        plate: [PlacedModel],
        index: Int,
        from: Int,
        to: Int,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "Moving a volume is not supported"))
    }

    func reloadVolumes(
        plate: [PlacedModel],
        index: Int,
        volumes: [Int],
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "Reloading volumes from a file is not supported"))
    }

    func loadVolume(
        plate: [PlacedModel],
        index: Int,
        source: ModelPath,
        name: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions?
    ) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "Loading a volume from a file is not supported"))
    }

    // Kotlin's default: stepMesh = null.
    func loadVolume(
        plate: [PlacedModel],
        index: Int,
        source: ModelPath,
        name: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await self.loadVolume(
            plate: plate, index: index, source: source, name: name, type: type, profiles: profiles, prefix: prefix, stepMesh: nil
        )
    }

    func texturePainting(
        source: ModelPath,
        request: TexturePaintingRequest,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void
    ) async -> TexturePaintingOutcome {
        .failed
    }

    // Kotlin's default: progress = {}.
    func texturePainting(source: ModelPath, request: TexturePaintingRequest, prefix: ScenePath) async -> TexturePaintingOutcome {
        await self.texturePainting(source: source, request: request, prefix: prefix, progress: { _ in })
    }

    func cancelTexturePainting() {}

    func releaseTextures() async {}

    func addPrimitive(
        plate: [PlacedModel],
        shape: String,
        name: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        size: [Double] = []
    ) async -> ModelLoadOutcome {
        await self.addPrimitive(plate: plate, shape: shape, name: name, profiles: profiles, prefix: prefix, size: size)
    }

    func edit(
        plate: [PlacedModel],
        index: Int,
        edit: ObjectEdit,
        volume: Int?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool> = [:],
        cut: ObjectCut? = nil
    ) async -> ModelLoadOutcome {
        await self.edit(
            plate: plate, index: index, edit: edit, volume: volume, profiles: profiles, prefix: prefix, answers: answers, cut: cut
        )
    }

    func editObjects(
        plate: [PlacedModel],
        indexes: [Int],
        edit: ObjectEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        volumes: [Int]
    ) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "Editing several objects is not supported"))
    }

    // Kotlin's defaults: answers = emptyMap(), volumes = emptyList().
    func editObjects(
        plate: [PlacedModel],
        indexes: [Int],
        edit: ObjectEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        volumes: [Int] = []
    ) async -> ModelLoadOutcome {
        await self.editObjects(
            plate: plate, indexes: indexes, edit: edit, profiles: profiles, prefix: prefix, answers: [:], volumes: volumes
        )
    }

    // Kotlin's default: volumes = emptyList().
    func editObjects(
        plate: [PlacedModel],
        indexes: [Int],
        edit: ObjectEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>
    ) async -> ModelLoadOutcome {
        await self.editObjects(
            plate: plate, indexes: indexes, edit: edit, profiles: profiles, prefix: prefix, answers: answers, volumes: []
        )
    }

    func beginPainting(
        plateObject: PlacedModel,
        kind: PaintKind,
        profiles: SlicingProfileSelection,
        meshPrefix: ScenePath,
        placement: PaintPlacement = PaintPlacement()
    ) async -> PaintingOutcome {
        await self.beginPainting(plateObject: plateObject, kind: kind, profiles: profiles, meshPrefix: meshPrefix, placement: placement)
    }

    func paintedColors(plateObject: PlacedModel, profiles: SlicingProfileSelection, meshPrefix: ScenePath) async -> PaintingOutcome {
        .failure(PaintingOutcome.Failure(message: "Painted colours are not supported"))
    }

    func renumberPaintedFilaments(
        plateObject: PlacedModel,
        filamentCount: Int,
        deletedFilament: Int,
        replaceFilament: Int,
        profiles: SlicingProfileSelection,
        outputPrefix: ScenePath
    ) async -> PaintingOutcome {
        .failure(PaintingOutcome.Failure(message: "Renumbering painted filaments is not supported"))
    }

    func shiftPaintedFilaments(
        plateObject: PlacedModel,
        firstFilament: Int,
        profiles: SlicingProfileSelection,
        outputPrefix: ScenePath
    ) async -> PaintingOutcome {
        .failure(PaintingOutcome.Failure(message: "Shifting painted filaments is not supported"))
    }

    func ensureBeltPurgeTower(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings,
        signatures: [Int64],
        prefix: ScenePath
    ) async -> BeltPurgeTowerOutcome {
        .failure(BeltPurgeTowerOutcome.Failure(message: "Not supported"))
    }

    func assemblySection(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        normal: Vector3,
        offset: Double,
        explosionRatio: Double,
        meshPath: ScenePath
    ) async -> ScenePath? {
        nil
    }

    func paintingSection(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3,
        plane: ClippingPlane,
        meshPath: ScenePath
    ) async -> ScenePath? {
        nil
    }

    func sectionViewCut(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plane: ClippingPlane,
        meshPath: ScenePath
    ) async -> ScenePath? {
        nil
    }

    func remapPainting(remap: [Int], meshPrefix: ScenePath) async -> PaintingOutcome {
        .failure(PaintingOutcome.Failure(message: "Remapping filaments is not supported"))
    }

    func placeObjects(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        manipulation: PlateManipulation,
        job: Int64,
        progress: @escaping @Sendable (PlateJobProgress) -> Void
    ) async -> PlateInspectionOutcome {
        await placeObjects(plate: plate, profiles: profiles, manipulation: manipulation)
    }

    func cancelPlacement(job: Int64) {}

    func addPart(
        plateObject: PlacedModel,
        shape: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        mesh: ScenePath,
        size: [Double] = []
    ) async -> ModelInspectionOutcome {
        await self.addPart(plateObject: plateObject, shape: shape, type: type, profiles: profiles, mesh: mesh, size: size)
    }

    func describeVolume(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3,
        volume: Int
    ) async -> VolumeDescriptionOutcome {
        .failure(VolumeDescriptionOutcome.Failure(message: "Describing a volume is not supported"))
    }
}

/// OrcaSlicer's Preferences: the "app" section of the app configuration, which
/// the engine keeps and saves with the presets (OrcaSlicer.conf).
public protocol AppConfigStore: Sendable {
    /// AppConfig::get() of every key, its default where it was never set; of
    /// another [section] than "app", such as the "recent" choices of the send
    /// dialogs, AppConfig::get(section, key).
    func appConfigValues(keys: [String], section: String) async -> AppConfigOutcome

    /// AppConfig::set() and save(): the value the key has afterwards.
    func setAppConfigValue(key: String, value: String, section: String) async -> AppConfigOutcome

    /// AppConfig::get_recent_projects(): MainFrame's recent projects as
    /// OrcaSlicer.conf keeps them, the most recent first; null when the engine
    /// could not answer.
    func recentProjects() async -> [String]?

    /// AppConfig::set_recent_projects() and save(): what the list holds afterwards; null when it could not be written.
    func setRecentProjects(projects: [String]) async -> [String]?
}

public extension AppConfigStore {
    func appConfigValues(keys: [String], section: String = AppConfigStoreCompanion.appSection) async -> AppConfigOutcome {
        await self.appConfigValues(keys: keys, section: section)
    }

    func setAppConfigValue(key: String, value: String, section: String = AppConfigStoreCompanion.appSection) async -> AppConfigOutcome {
        await self.setAppConfigValue(key: key, value: value, section: section)
    }

    func recentProjects() async -> [String]? { nil }

    func setRecentProjects(projects: [String]) async -> [String]? { nil }
}

// AppConfigStore's companion object (AppConfigStore.APP_SECTION and
// RECENT_SECTION in Kotlin): a Swift protocol cannot hold constants.
public enum AppConfigStoreCompanion {
    public static let appSection = "app"

    /// The section the send dialogs keep their last choices in.
    public static let recentSection = "recent"
}

/// OrcaSlicer's presets as its sidebar and Setup Wizard offer them. The engine
/// keeps the installed printers and filaments and the selection in its app
/// configuration, which outlives the process.
public protocol PresetManager: Sendable {
    /// The presets the sidebar offers for the selection the engine remembers.
    func presets() async -> PresetsOutcome

    /// Selects a preset as the sidebar does and remembers the selection.
    /// Tab::select_preset() asks about the unsaved changes of the edited
    /// preset, then of the presets that depend on it; [answers] are what the
    /// user answered so far, in that order.
    func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome

    /// GUI_App::has_current_preset_changes(): the presets of the process,
    /// filament and printer tabs that have unsaved changes.
    func dirtyPresets() async -> DirtyPresetsOutcome

    /// Every tab's preset loses its unsaved changes (Tab's discard_current_changes).
    func discardPresetChanges() async -> PresetsOutcome

    /// Plater::priv::on_select_bed_type(): the project prints on the plate type
    /// [value], one of curr_bed_type's, which OrcaSlicer remembers for the printer.
    func selectBedType(value: String) async -> PresetsOutcome

    /// combo_flow of a sidebar extruder card (TabPrinter::set_extruder_volume_type()):
    /// [extruder], -1 for the card of a printer that is not a dual one, takes
    /// the nozzle volume type [volumeType] (NozzleVolumeType), which OrcaSlicer
    /// remembers for the printer.
    func selectNozzleVolumeType(extruder: Int, volumeType: Int) async -> PresetsOutcome

    /// AMSCountPopupWindow::SetAMSCount(): the AMS of four slots [ams4] and of
    /// one slot [ams1] installed on [extruder], which the filament grouping plans with.
    func setExtruderAmsCount(extruder: Int, ams4: Int, ams1: Int) async -> PresetsOutcome

    /// A new project: the presets the project before brought go
    /// (reset_project_embedded_presets). With [kept], the Transfer of
    /// GUI_App::check_and_keep_current_preset_changes(): every preset with
    /// unsaved changes first keeps those whose box was ticked, all but the ids
    /// [kept] holds for its kind (get_selected_options(type)), and the presets
    /// left selected take them (apply_keeped_preset_modifications()).
    func resetProjectPresets(kept: LinkedHashMap<PresetKind, [String]>?) async -> PresetsOutcome

    /// GUI_App::update_saved_preset_from_current_preset(): a saved or new
    /// project has the edited presets, which no longer count as unsaved
    /// changes of the project.
    func updateSavedPresets() async

    /// DiffPresetDialog's Transfer (Tab::transfer_options): the values [options]
    /// hold in the preset [from] move into the preset [to] of [kind], which the
    /// app selects and edits with them as unsaved changes.
    func transferPresetOptions(kind: PresetKind, from: String, to: String, options: [String]) async -> PresetsOutcome

    /// CreateFilamentPresetDialog: the vendors and types it offers, the filaments
    /// of [type], and the presets of [baseFilament]; both may be empty, as the
    /// dialog opens with nothing chosen.
    func createFilamentOptions(type: String, baseFilament: String) async -> CreateFilamentOptionsOutcome

    /// Its Create button: a filament of the user's own for every chosen preset.
    func createFilament(request: CreateFilamentRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome

    /// CreatePrinterPresetDialog: what its pages offer for what [request] fills
    /// them in with — the models of its vendor, the printer presets of its
    /// preset vendor, and the presets that come with its printer preset.
    func createPrinterOptions(request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome

    /// Its first page's OK: Success with no name when the second page follows,
    /// or with the name of the system printer the user switched to instead.
    func checkPrinterPage(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome

    /// Its Create button: a printer of the user's own with the presets it prints with.
    func createPrinter(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome

    /// The filaments of the user's own (GuideFrame::update_custom_filaments).
    func customFilaments() async -> CustomFilamentsOutcome

    /// EditFilamentPresetDialog: what it shows for the filament with [filamentId].
    func filamentPresets(filamentId: String) async -> FilamentPresetsOutcome

    /// Its Delete button: the preset is deleted once the user has answered.
    func deleteFilamentPreset(preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome

    /// Its "Delete" button: every preset of the filament with [filamentId] goes once the user has answered.
    func deleteFilament(filamentId: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome

    /// CreatePresetForPrinterDialog, which its "+ Add Preset" opens: the printers
    /// the filament can get a preset for, each with the presets it can copy.
    func filamentPresetSources(filamentId: String) async -> FilamentPresetsOutcome

    /// Its OK: a preset of the filament for [printer], copied from [preset].
    func addFilamentPreset(filamentId: String, printer: String, preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome

    /// Sidebar::add_custom_filament(): another filament joins the plate, with
    /// [color] ("#RRGGBB") or the palette's next one, and the preset [preset]
    /// when it names one (TextureImportDialog's new filaments).
    func addFilament(color: String?, preset: String?) async -> PresetsOutcome

    /// Sidebar::delete_filament(): the filament at [index] leaves it; the first one stays.
    func removeFilament(index: Int) async -> PresetsOutcome

    /// The preset of the filament at [index].
    func selectFilament(index: Int, name: ProfileId, action: PresetChangeAction) async -> PresetsOutcome

    /// PlaterPresetComboBox::sync_colour_config() after the colour picker's OK:
    /// the filament at [index] takes [colors] ("#RRGGBB", or "#RRGGBBAA" with
    /// transparency; the first is its filament_colour), fading when [gradient].
    func setFilamentColor(index: Int, colors: [String], gradient: Bool) async -> PresetsOutcome

    /// Sidebar::add_mixed_filament() after MixedFilamentDialog's OK: the mix joins the plate as its last filament.
    func addMixedFilament(mix: MixedFilament) async -> PresetsOutcome

    /// Sidebar::edit_mixed_filament() after the dialog's OK: the mixed filament at [slot] takes the mix.
    func editMixedFilament(slot: Int, mix: MixedFilament) async -> PresetsOutcome

    /// MixedFilamentDialog's preview, OK state and recommendations for the mix; null when the engine cannot tell.
    func previewMixedFilament(mix: MixedFilament) async -> MixedFilamentPreview?

    /// ColorDecomposeDialog of the filament at [slot] (Sidebar::decompose_filament_color()),
    /// or of [target] with no source filament ([slot] -1, TextureImportDialog's
    /// "Decompose Color"): the results of its modes for [preferredType], empty
    /// for the type the dialog opens with; null when the engine cannot tell.
    func decomposeColor(slot: Int, target: String, preferredType: String) async -> ColorDecomposition?

    /// PlaterPresetComboBox's clr_picker: what FilamentPickerDialog offers for
    /// the filament at [index], Bambu Lab's official colours of its preset.
    func filamentColorCodes(index: Int) async -> FilamentColorCodesOutcome

    /// TextureImportDialog::apply_auto_standard_mix(): lookup_standard_recipe()
    /// of each of [colors] in [mode] (CMYW or RYBW) for PLA Basic, null for a
    /// colour without one; null when the engine cannot tell.
    func standardRecipes(colors: [String], mode: ColorDecomposeMode) async -> [StandardRecipe?]?

    /// ParamsDialog closing (Sidebar::finish_param_edit()): the filament tab edits no slot any more.
    func finishFilamentEdit() async

    /// GUI_App's m_config_corrupted: OrcaSlicer.conf was made anew at start-up; true once.
    func takeConfigCorrupted() async -> Bool

    /// Every printer model the Setup Wizard offers.
    func setupPrinters() async -> SetupPrintersOutcome

    /// The filaments the Setup Wizard offers for the printer models with the ids [models].
    func setupFilaments(models: [String]) async -> SetupFilamentsOutcome

    /// The Setup Wizard's Finish: installs the printer models with the ids
    /// [models], each with all its nozzle diameters, and the [filaments] in place
    /// of the installed ones, and selects the printer it added first. With
    /// [keepChanges], the presets it leaves selected take the unsaved changes
    /// but for the ones left unticked, [unticked] by preset kind.
    func applySetup(
        models: [String],
        filaments: [String],
        keepChanges: Bool,
        unticked: LinkedHashMap<PresetKind, [String]>
    ) async -> PresetsOutcome

    /// GuideFrame::apply_config()'s check_unsaved_preset_changes: the wizard
    /// installs other printers or filaments than the app has, after which the
    /// presets' unsaved changes are asked about; [applySetup] with keepChanges
    /// moves them into the presets it leaves selected.
    func setupChangesInstallation(models: [String], filaments: [String]) async -> Bool

    /// The Setup Wizard closed while no printer is installed: OrcaSlicer's default printer and filament.
    func applyDefaultSetup() async -> PresetsOutcome
}

// The Kotlin interface's default arguments and default bodies. A method that
// has both takes its default body here and its default arguments as an
// overload without that parameter: one Swift method cannot be both.
public extension PresetManager {
    func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer] = []) async -> PresetsOutcome {
        await self.selectPreset(choice: choice, answers: answers)
    }

    func dirtyPresets() async -> DirtyPresetsOutcome { .success(DirtyPresetsOutcome.Success(presets: [])) }

    func discardPresetChanges() async -> PresetsOutcome { await presets() }

    func selectBedType(value: String) async -> PresetsOutcome { await presets() }

    func selectNozzleVolumeType(extruder: Int, volumeType: Int) async -> PresetsOutcome { await presets() }

    func setExtruderAmsCount(extruder: Int, ams4: Int, ams1: Int) async -> PresetsOutcome { await presets() }

    func resetProjectPresets(kept: LinkedHashMap<PresetKind, [String]>?) async -> PresetsOutcome { await presets() }

    // Kotlin's default: kept = null.
    func resetProjectPresets() async -> PresetsOutcome { await self.resetProjectPresets(kept: nil) }

    func updateSavedPresets() async {}

    func createFilamentOptions(type: String = "", baseFilament: String = "") async -> CreateFilamentOptionsOutcome {
        await self.createFilamentOptions(type: type, baseFilament: baseFilament)
    }

    func createFilament(request: CreateFilamentRequest, answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        await self.createFilament(request: request, answers: answers)
    }

    func checkPrinterPage(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        await self.checkPrinterPage(request: request, answers: answers)
    }

    func createPrinter(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        await self.createPrinter(request: request, answers: answers)
    }

    func deleteFilamentPreset(preset: String, answers: LinkedHashMap<String, Bool> = [:]) async -> PresetCreationOutcome {
        await self.deleteFilamentPreset(preset: preset, answers: answers)
    }

    func deleteFilament(filamentId: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        .failure(PresetCreationOutcome.Failure(message: "not supported"))
    }

    // Kotlin's default: answers = emptyMap().
    func deleteFilament(filamentId: String) async -> PresetCreationOutcome {
        await self.deleteFilament(filamentId: filamentId, answers: [:])
    }

    func filamentPresetSources(filamentId: String) async -> FilamentPresetsOutcome {
        .failure(FilamentPresetsOutcome.Failure(message: "not supported"))
    }

    func addFilamentPreset(filamentId: String, printer: String, preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        .failure(PresetCreationOutcome.Failure(message: "not supported"))
    }

    // Kotlin's default: answers = emptyMap().
    func addFilamentPreset(filamentId: String, printer: String, preset: String) async -> PresetCreationOutcome {
        await self.addFilamentPreset(filamentId: filamentId, printer: printer, preset: preset, answers: [:])
    }

    func addFilament(color: String? = nil, preset: String? = nil) async -> PresetsOutcome {
        await self.addFilament(color: color, preset: preset)
    }

    func addMixedFilament(mix: MixedFilament) async -> PresetsOutcome {
        .failure(PresetsOutcome.Failure(message: "Mixed filaments are not supported"))
    }

    func editMixedFilament(slot: Int, mix: MixedFilament) async -> PresetsOutcome {
        .failure(PresetsOutcome.Failure(message: "Mixed filaments are not supported"))
    }

    func previewMixedFilament(mix: MixedFilament) async -> MixedFilamentPreview? { nil }

    func decomposeColor(slot: Int, target: String, preferredType: String) async -> ColorDecomposition? { nil }

    // Kotlin's defaults: target = "", preferredType = "".
    func decomposeColor(slot: Int, target: String) async -> ColorDecomposition? {
        await self.decomposeColor(slot: slot, target: target, preferredType: "")
    }

    func decomposeColor(slot: Int, preferredType: String) async -> ColorDecomposition? {
        await self.decomposeColor(slot: slot, target: "", preferredType: preferredType)
    }

    func decomposeColor(slot: Int) async -> ColorDecomposition? {
        await self.decomposeColor(slot: slot, target: "", preferredType: "")
    }

    func filamentColorCodes(index: Int) async -> FilamentColorCodesOutcome {
        .failure(FilamentColorCodesOutcome.Failure(message: "The official colours are not supported"))
    }

    func standardRecipes(colors: [String], mode: ColorDecomposeMode) async -> [StandardRecipe?]? { nil }

    func selectFilament(index: Int, name: ProfileId, action: PresetChangeAction = PresetChangeAction.ask) async -> PresetsOutcome {
        await self.selectFilament(index: index, name: name, action: action)
    }

    func finishFilamentEdit() async {}

    func takeConfigCorrupted() async -> Bool { false }

    func applySetup(
        models: [String],
        filaments: [String],
        keepChanges: Bool = false,
        unticked: LinkedHashMap<PresetKind, [String]> = [:]
    ) async -> PresetsOutcome {
        await self.applySetup(models: models, filaments: filaments, keepChanges: keepChanges, unticked: unticked)
    }

    func setupChangesInstallation(models: [String], filaments: [String]) async -> Bool { false }
}

/// OrcaSlicer's settings tabs: the edited presets, which the engine keeps, as
/// the tabs show and change them, and saving and deleting user presets. A
/// change answers with the corrections OrcaSlicer made and the message boxes it
/// showed; a question it asks is answered by requesting the change again with
/// the answers so far, by dialog id (true for Yes).
public protocol PresetSettingsEditor: Sendable {
    /// The definitions of the settings the tab of [kind] can show.
    func settingsTab(kind: PresetKind) async -> SettingsTabOutcome

    /// The edited preset of [kind] with its pages, [page] shown; the page the
    /// tab shows already when [page] is empty. The settings of an object or of
    /// the plate ([PresetKind.OBJECT], [PresetKind.PLATE]) are described with
    /// the overrides [model] carries, and the result gives them back.
    func settings(
        kind: PresetKind,
        page: String,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome

    /// The field of the setting [id] changed to [text].
    func changeSetting(
        kind: PresetKind,
        page: String,
        id: String,
        text: String,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome

    /// The undo buttons: the settings [ids], or every modified setting when empty, back to the saved preset.
    func resetSettings(
        kind: PresetKind,
        page: String,
        ids: [String],
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome

    /// ObjectList::paste_settings_into_list(): the settings of an item of the
    /// object list once [clipboard], copied from an item of the same kind, is
    /// pasted into its own [target]. A part or a height range sits on the
    /// settings of its object, [parent]; an object has none.
    func pasteModelSettings(clipboard: ModelSettings, target: ModelSettings, parent: ModelSettings?) async -> ModelSettingsOutcome

    /// ObjectList::get_default_layer_config(): the settings a new height range
    /// of the object with [objectSettings] starts with: the layer height of the
    /// object, or of the edited process preset, and the object's filament.
    func defaultLayerConfig(objectSettings: ModelSettings) async -> ModelSettingsOutcome

    /// The check box of a filament override: switched on, the setting takes the
    /// value of the preset it overrides; switched off, the filament leaves it to it.
    func setSettingOverride(
        kind: PresetKind,
        page: String,
        id: String,
        enabled: Bool,
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome

    /// The presets the edited preset is compatible with; empty for every preset.
    func setCompatiblePresets(
        kind: PresetKind,
        page: String,
        key: String,
        presets: [String],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome

    /// The presets the list of compatible presets offers.
    func compatiblePresetChoices(kind: PresetKind, key: String) async -> PresetNamesOutcome

    /// The printer's host as the edited printer preset holds it (PhysicalPrinterDialog's m_config).
    func printerConnection() async -> PrinterConnectionOutcome

    /// PhysicalPrinterDialog::OnOK(): the host's [settings] on the edited printer preset, saved as [name] and selected.
    func savePrinterConnection(settings: ModelSettings, name: String) async -> PresetSettingsOutcome

    /// PresetBundle::import_presets(): the user presets the files hold, which
    /// are OrcaSlicer's .json, .zip, .orca_printer, .orca_bundle and
    /// .orca_filament. A preset of the same name is replaced.
    func importPresets(paths: [String], answers: LinkedHashMap<String, ConfigOverwriteAnswer>) async -> ConfigTransferOutcome

    /// PresetBundle::export_current_configs(): the user presets of the selection, written into [directory].
    func configExportOptions(kind: ConfigExportKind) async -> ConfigExportOptionsOutcome

    /// Its OK: the entries chosen by name are written into [directory] as the
    /// bundles and archives the desktop app writes.
    func exportConfigs(kind: ConfigExportKind, names: [String], directory: String) async -> ConfigTransferOutcome

    /// PresetBundleDialog::ListBundles(): the preset bundles the user has.
    func presetBundles() async -> PresetBundlesOutcome

    /// Its "Delete bundle" (DeleteBundleById()): the bundle and the presets it
    /// brought go; the bundles left come back.
    func deletePresetBundle(id: String) async -> PresetBundlesOutcome

    /// DiffPresetDialog: what the presets [left] and [right] of [kind] differ in.
    func comparePresets(left: ComparedPresets, right: ComparedPresets, showAll: Bool) async -> PresetComparisonOutcome

    /// Search::OptionsSearcher: every setting the preset tabs show, with where it sits.
    func searchCatalog() async -> SearchCatalogOutcome

    /// EditGCodeDialog for the custom G-code [key] on the tab of [kind]: the
    /// G-code it opens with, and the placeholders it lists.
    func gcodePlaceholders(kind: PresetKind, key: String) async -> GcodePlaceholdersOutcome

    /// What the dialog says about the placeholder [key]; [presets] when it is
    /// one of the "Presets" group, whose definitions win.
    func gcodePlaceholder(key: String, presets: Bool) async -> GcodePlaceholderInfo

    /// Tab::edit_custom_gcode() once the dialog is closed with OK: the custom
    /// G-code [key] becomes [value], without the checks a change of its field makes.
    func editCustomGcode(
        kind: PresetKind,
        page: String,
        key: String,
        value: String,
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome

    /// RammingDialog closed with OK: filament_ramming_parameters of the edited
    /// filament becomes [parameters], the string the dialog wrote.
    func setRammingParameters(
        kind: PresetKind,
        page: String,
        parameters: String,
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome

    /// IMEXModesCtrl::on_change of the printer tab's "Modes": the IDEX/IQEX
    /// mode table as the editor holds it, one entry of [names], [tools] and
    /// [gcodes] per row, becomes the edited printer's imex_mode_names,
    /// imex_mode_active_tools and imex_mode_gcodes.
    func setImexModes(
        kind: PresetKind,
        page: String,
        names: [String],
        tools: [String],
        gcodes: [String],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome

    /// BedShapeDialog: the printable area of the edited printer, as its dialog shows it.
    func bedShape() async -> BedShapeOutcome

    /// The shape the dialog was closed with, written into the edited printer
    /// preset; a custom shape is its points (BedShapePanel::m_loaded_shape).
    func setBedShape(shape: BedShape, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome

    /// BedShapePanel::load_stl(): the horizontal projection of the STL file at
    /// [path] as a custom shape's points, or Orca's message why it gives none.
    func loadBedShape(path: ModelPath) async -> BedShapeOutcome

    /// Bed_2D::repaint(): the grid the dialog draws over [points].
    func bedPreview(points: [Point2]) async -> BedPreview

    /// Which settings the tabs show; remembered in the app configuration.
    func setSettingsMode(
        kind: PresetKind,
        mode: SettingsMode,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome

    /// Tab::m_variant_combo: the tab shows the values of the extruder variant
    /// [variant] of its list (Tab::update_extruder_variants).
    func setSettingsVariant(
        kind: PresetKind,
        page: String,
        variant: Int,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome

    /// Tab::m_extruder_sync's button: what Tab::sync_excluder()'s dialog offers
    /// to copy on [page], from the switch's selection to the other extruders
    /// (or a filament's other nozzle variants).
    func extruderSync(kind: PresetKind, page: String) async -> ExtruderSyncOutcome

    /// The dialog's Yes: the values of the ticked boxes, [copies], take the source's.
    func syncExtruders(
        kind: PresetKind,
        page: String,
        copies: [ExtruderCopy],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome

    /// The tooltip of the setting [id]'s field, with the parent preset's value and the range; empty when unknown.
    func settingTooltip(kind: PresetKind, id: String) async -> [OrcaText]

    /// Whether the edited preset can be saved as [name].
    func checkPresetName(kind: PresetKind, name: String) async -> PresetNameOutcome

    /// Saves the edited preset as [name] and selects it: a new preset as a user
    /// preset, or inside the project with [saveToProject]; [detach] cuts it from
    /// its parent (SavePresetDialog's "Detach from parent"). The changes
    /// UnsavedChangesDialog's Save left unticked, [unticked], go back to the
    /// saved values first.
    func savePreset(
        kind: PresetKind,
        name: String,
        detach: Bool,
        saveToProject: Bool,
        unticked: [String]
    ) async -> PresetSettingsOutcome

    /// Tab::validate_filament_temperature_pairs() of the edited filament preset,
    /// before its save dialog and as its page closes; null when there is
    /// nothing to warn of.
    func filamentTemperatureWarning() async -> FilamentTemperatureWarning?

    /// "Don't warn again for this preset", while the app runs.
    func suppressFilamentTemperatureWarning(preset: String) async

    /// Deletes the selected user preset, which asks first, and selects another.
    func deletePreset(kind: PresetKind, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome
}

public extension PresetSettingsEditor {
    func settings(
        kind: PresetKind,
        page: String = "",
        answers: LinkedHashMap<String, Bool> = [:],
        model: ModelSettingsRequest = ModelSettingsRequest()
    ) async -> PresetSettingsOutcome {
        await self.settings(kind: kind, page: page, answers: answers, model: model)
    }

    func changeSetting(
        kind: PresetKind,
        page: String,
        id: String,
        text: String,
        answers: LinkedHashMap<String, Bool> = [:],
        model: ModelSettingsRequest = ModelSettingsRequest()
    ) async -> PresetSettingsOutcome {
        await self.changeSetting(kind: kind, page: page, id: id, text: text, answers: answers, model: model)
    }

    func resetSettings(
        kind: PresetKind,
        page: String,
        ids: [String],
        answers: LinkedHashMap<String, Bool> = [:],
        model: ModelSettingsRequest = ModelSettingsRequest()
    ) async -> PresetSettingsOutcome {
        await self.resetSettings(kind: kind, page: page, ids: ids, answers: answers, model: model)
    }

    func setSettingOverride(
        kind: PresetKind,
        page: String,
        id: String,
        enabled: Bool,
        answers: LinkedHashMap<String, Bool> = [:]
    ) async -> PresetSettingsOutcome {
        await self.setSettingOverride(kind: kind, page: page, id: id, enabled: enabled, answers: answers)
    }

    func setCompatiblePresets(
        kind: PresetKind,
        page: String,
        key: String,
        presets: [String],
        answers: LinkedHashMap<String, Bool> = [:]
    ) async -> PresetSettingsOutcome {
        await self.setCompatiblePresets(kind: kind, page: page, key: key, presets: presets, answers: answers)
    }

    func importPresets(paths: [String], answers: LinkedHashMap<String, ConfigOverwriteAnswer> = [:]) async -> ConfigTransferOutcome {
        await self.importPresets(paths: paths, answers: answers)
    }

    func editCustomGcode(
        kind: PresetKind,
        page: String,
        key: String,
        value: String,
        answers: LinkedHashMap<String, Bool> = [:]
    ) async -> PresetSettingsOutcome {
        await self.editCustomGcode(kind: kind, page: page, key: key, value: value, answers: answers)
    }

    func setRammingParameters(
        kind: PresetKind,
        page: String,
        parameters: String,
        answers: LinkedHashMap<String, Bool> = [:]
    ) async -> PresetSettingsOutcome {
        await self.setRammingParameters(kind: kind, page: page, parameters: parameters, answers: answers)
    }

    func setBedShape(shape: BedShape, answers: LinkedHashMap<String, Bool> = [:]) async -> PresetSettingsOutcome {
        await self.setBedShape(shape: shape, answers: answers)
    }

    func loadBedShape(path: ModelPath) async -> BedShapeOutcome {
        .failure(BedShapeOutcome.Failure(message: "Loading a bed shape is not supported"))
    }

    func bedPreview(points: [Point2]) async -> BedPreview { BedPreview() }

    func setSettingsMode(
        kind: PresetKind,
        mode: SettingsMode,
        model: ModelSettingsRequest = ModelSettingsRequest()
    ) async -> PresetSettingsOutcome {
        await self.setSettingsMode(kind: kind, mode: mode, model: model)
    }

    func setSettingsVariant(
        kind: PresetKind,
        page: String,
        variant: Int,
        answers: LinkedHashMap<String, Bool> = [:],
        model: ModelSettingsRequest = ModelSettingsRequest()
    ) async -> PresetSettingsOutcome {
        await self.setSettingsVariant(kind: kind, page: page, variant: variant, answers: answers, model: model)
    }

    func setImexModes(
        kind: PresetKind,
        page: String,
        names: [String],
        tools: [String],
        gcodes: [String],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        .failure(PresetSettingsOutcome.Failure(message: "The IDEX/IQEX modes cannot be edited"))
    }

    // Kotlin's default: answers = emptyMap().
    func setImexModes(kind: PresetKind, page: String, names: [String], tools: [String], gcodes: [String]) async -> PresetSettingsOutcome {
        await self.setImexModes(kind: kind, page: page, names: names, tools: tools, gcodes: gcodes, answers: [:])
    }

    func extruderSync(kind: PresetKind, page: String) async -> ExtruderSyncOutcome {
        .failure(ExtruderSyncOutcome.Failure(message: "Copying between extruders is not supported"))
    }

    func syncExtruders(
        kind: PresetKind,
        page: String,
        copies: [ExtruderCopy],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        .failure(PresetSettingsOutcome.Failure(message: "Copying between extruders is not supported"))
    }

    // Kotlin's default: answers = emptyMap().
    func syncExtruders(kind: PresetKind, page: String, copies: [ExtruderCopy]) async -> PresetSettingsOutcome {
        await self.syncExtruders(kind: kind, page: page, copies: copies, answers: [:])
    }

    func savePreset(
        kind: PresetKind,
        name: String,
        detach: Bool = false,
        saveToProject: Bool = false,
        unticked: [String] = []
    ) async -> PresetSettingsOutcome {
        await self.savePreset(kind: kind, name: name, detach: detach, saveToProject: saveToProject, unticked: unticked)
    }

    func filamentTemperatureWarning() async -> FilamentTemperatureWarning? { nil }

    func suppressFilamentTemperatureWarning(preset: String) async {}

    func deletePreset(kind: PresetKind, answers: LinkedHashMap<String, Bool> = [:]) async -> PresetSettingsOutcome {
        await self.deletePreset(kind: kind, answers: answers)
    }
}
