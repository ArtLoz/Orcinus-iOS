// Port of :feature:prepare PrepareViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation
import RenderScene
import Synchronization

@MainActor
@Observable
public final class PrepareViewModel {
    private let addModelToPlate: AddModelToPlateUseCase
    private let openFiles: OpenFilesUseCase
    private let addPrimitive: AddPrimitiveUseCase
    private let addCalibrationCubeToPlate: AddCalibrationCubeToPlateUseCase
    private let placePlateObject: PlacePlateObjectUseCase
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let setPlateObjectAutoDrop: SetPlateObjectAutoDropUseCase
    private let addPlateInstance: AddPlateInstanceUseCase
    private let removePlateInstance: RemovePlateInstanceUseCase
    private let removeLastPlateInstances: RemoveLastPlateInstancesUseCase
    private let setNumberOfInstances: SetNumberOfInstancesUseCase
    private let addObjectPart: AddObjectPartUseCase
    private let loadObjectVolumes: LoadObjectVolumesUseCase
    private let addLayerRange: AddLayerRangeUseCase
    private let selectLayerRange: SelectLayerRangeUseCase
    private let setSettingsScope: SetSettingsScopeUseCase
    private let setGizmoOpen: SetGizmoOpenUseCase
    private let editPlateObject: EditPlateObjectUseCase
    private let invalidateCutInfo: InvalidateCutInfoUseCase
    private let clonePlateObjects: ClonePlateObjectsUseCase
    private let plateObjects: PlateObjectsUseCase
    private let duplicatePlateUseCase: DuplicatePlateUseCase
    private let separatePlateInstances: SeparatePlateInstancesUseCase
    private let fillBedWithInstances: FillBedWithInstancesUseCase
    private let setArrangeSettings: SetArrangeSettingsUseCase
    private let copyToClipboard: CopyToClipboardUseCase
    private let pasteFromClipboard: PasteFromClipboardUseCase
    private let undoRedoPlate: UndoRedoPlateUseCase
    private let deletePlateObject: DeletePlateObjectUseCase
    private let describeFlatteningPlanes: DescribeFlatteningPlanesUseCase
    private let selectPlateObject: SelectPlateObjectUseCase
    private let selectObjectPart: SelectObjectPartUseCase
    private let moveTower: MoveWipeTowerUseCase
    private let paintObject: PaintObjectUseCase
    private let sliceAction: SliceActionUseCase
    private let setSliceMode: SetSliceModeUseCase
    private let cancelPlateSlicing: CancelPlateSlicingUseCase
    private let dismissPlateProblem: DismissPlateProblemUseCase
    private let meshBooleans: MeshBooleanUseCase
    private let placeObjectVolume: PlaceObjectVolumeUseCase
    private let paintingSection: PaintingSectionUseCase
    private let describeVolume: DescribeVolumeUseCase
    private let setPlateObjectPrintable: SetPlateObjectPrintableUseCase
    private let setExtruder: SetExtruderUseCase
    private let setFlushOption: SetFlushOptionUseCase
    // Kotlin's enablePaintedFuzzySkin, which Swift does not let share its name with the method enablePaintedFuzzySkin().
    private let enablePaintedFuzzySkinUseCase: EnablePaintedFuzzySkinUseCase
    private let cutObject: CutObjectUseCase
    private let copyProcessSettings: CopyProcessSettingsUseCase
    private let pasteProcessSettings: PasteProcessSettingsUseCase
    private let exportObjectMesh: ExportObjectMeshUseCase
    private let replaceObjectVolume: ReplaceObjectVolumeUseCase
    private let openSimplify: OpenSimplifyUseCase
    private let previewSimplify: PreviewSimplifyUseCase
    private let applySimplifyUseCase: ApplySimplifyUseCase
    private let replaceAllVolumesUseCase: ReplaceAllVolumesUseCase
    private let reloadFromDisk: ReloadFromDiskUseCase
    private let selectPlate: SelectPlateUseCase
    // Kotlin's addPlate, which Swift does not let share its name with the method addPlate().
    private let addPlateUseCase: AddPlateUseCase
    private let deletePlate: DeletePlateUseCase
    private let lockPlate: LockPlateUseCase
    private let renamePlate: RenamePlateUseCase
    private let movePlateToFront: MovePlateToFrontUseCase
    private let plateJobs: PlateJobsUseCase
    private let setPlateSettings: SetPlateSettingsUseCase
    private let editLayerHeights: EditLayerHeightsUseCase
    private let emboss: EmbossUseCase
    private let textFonts: TextFontsUseCase
    private let textStyles: TextStylesUseCase
    private let requestEmboss: RequestEmbossUseCase
    /// The object list's paint columns and activated rows.
    private let canvasRequests: CanvasRequestsUseCase
    private let removeObjectPart: RemoveObjectPartUseCase
    private let measureFeatures: MeasureUseCase
    private let brimEarsTool: EditBrimEarsUseCase
    private let enablePaintedBrim: EnablePaintedBrimUseCase
    private let takeSnapshot: TakePlateSnapshotUseCase
    private let placeInAssembly: PlaceInAssemblyUseCase
    private let assemblySection: AssemblySectionUseCase
    /// The part menu's Center, Drop and Mirror of a volume, its "Change type" and its Rename.
    private let volumeMenu: VolumeMenuUseCase
    private let changeVolumeType: ChangeVolumeTypeUseCase
    private let renamePlateItem: RenamePlateItemUseCase
    private let setPreference: SetPreferenceUseCase
    private let findValidationSetting: FindValidationSettingUseCase?
    /// MenuFactory::multi_selection_menu()'s items over the selected objects.
    private let selectionMenu: SelectionMenuUseCase?
    private let exportPlateMeshes: ExportPlateMeshesUseCase?
    private let textureDisplacement: TextureDisplacementUseCase?
    /// _render_section_view_caps(): the cut faces of the plate's objects.
    private let sectionViewCut: SectionViewCutUseCase?
    /// PrimitiveSizeDialog before a shape is added.
    private let primitiveSize: PrimitiveSizePrompt?
    /// The IDEX/IQEX mode of the current plate (PLATE_IMEX_MODE_ID).
    private let plateImexMode: SetPlateImexModeUseCase?
    /// The filament picker of a ghost of the current plate (Plater::on_imex_ghost_click()).
    private let imexHeadFilament: SetImexHeadFilamentUseCase?

    private let viewModelScope = AppScope()

    private let plate: StateFlow<PlateState>

    /// The canvas section view shared with Preview, and the assembly view canvas's own.
    private let sectionViews: SectionViewStore
    private let assemblySectionViews = SectionViewStore()

    /// Plater::priv::show_xray, shared with Preview.
    private let xrayViews: XrayViewStore

    /// What the Preferences change on the canvas and the clone dialog.
    public private(set) var canvas: CanvasPreferences

    /// An item of the canvas's View menu, which OrcaSlicer.conf keeps.
    public func setCanvasOption(_ key: String, _ value: String) { setPreference(key, value) }

    /// A stroke is being painted; the next one waits for the engine to answer.
    @ObservationIgnored private var painting = false

    /// A stroke began with a touch that was dropped: the next touch sent starts it.
    @ObservationIgnored private var strokeStarts = false

    /// The rays of the touches dropped since the last one sent, the latest first, which the next one paints along.
    @ObservationIgnored private var droppedPath: [PaintRay] = []

    /// The painting tool closing, which the next one waits for.
    @ObservationIgnored private var closingPainting: Task<Void, Never>?

    /// The gap areas the gap fill shows the painting with, null leaving it;
    /// a slider sends many, so only the last one waiting is shown.
    private let gapAreas: AsyncStream<Double?>.Continuation

    /// The planes the cut gizmo asks the engine about, with its connectors; a drag sends many, so only the last one waiting is described.
    private let cutPlanes: AsyncStream<CutMode>.Continuation

    /// The cut gizmo as it was left, which it opens with again (the gizmo's members outlive it).
    @ObservationIgnored private var lastCut: CutMode?

    /// ModelObject::cut_connectors of the objects the gizmo left, by their mesh, where they stand from the copy.
    @ObservationIgnored private var cutConnectors: [ScenePath: [CutConnector]] = [:]

    /// A connector is being dragged, its snapshot taken ("Move connector").
    @ObservationIgnored private var cutConnectorMoving = false

    /// The "Rotation" slider of the connectors' window is being changed, its snapshot taken.
    @ObservationIgnored private var editingCutConnectorAngle = false

    /// GLGizmoBase::INV_ZOOM of the 3D view: millimetres per desktop pixel at its target.
    @ObservationIgnored private var viewPixel = 0.1
    @ObservationIgnored private var openingCut: Task<Void, Never>?
    @ObservationIgnored private var closingCut: Task<Void, Never>?

    /// The text and style the text tool's window asks to be embossed; a typist
    /// sends many, so only the last one waiting is embossed (the job of
    /// GLGizmoEmboss::process() cancels the one before).
    private let textEdits: AsyncStream<TextMode>.Continuation

    /// StyleManager's styles and the last one loaded, read when the text tool first needs them.
    @ObservationIgnored private var styleList: TextStyleList?

    /// StyleManager's m_style_cache.style_index: the stored style the tool's
    /// style comes from, which a new text takes without the window's changes
    /// (discard_style_changes()); null for a temporary style.
    @ObservationIgnored private var styleIndex: Int?

    /// One change of the text's volume at a time: the window's edits and the renaming of a style.
    private let textLock = AsyncLock()

    /// GLGizmoEmboss::m_keep_up: the text's up is kept as it faces the camera; on from the start.
    @ObservationIgnored private var textKeepUp = true

    /// Translates the names of OrcaSlicer's default text styles (_u8L("NORMAL"), ...).
    @ObservationIgnored public var styleNames: @Sendable (String) -> String = { $0 }

    /// The fonts of the phone, by family, which the text tool offers once loaded.
    private var fontFamilies: [TextFontFamily] = []
    public var textFamilies: [TextFontFamily] { fontFamilies }

    /// The height under the finger on the variable layer height bar; null once it let go.
    private let layerPress = StateFlow<Double?>(nil)

    /// The presses on the bar the engine works through, then accept_changes().
    @ObservationIgnored private var layerPresses: Task<Void, Never>?

    /// What each painting tool was left with, which it opens with again, as the desktop gizmos keep it.
    @ObservationIgnored private var paintingTools: [PaintKind: PaintingMode] = [:]

    /// The measuring tool's touches and resets, which the engine works through in their order.
    private let measureCommands = UnlimitedChannel<MeasureCommand>()

    /// The planes of the assembly view's "Section View" the engine cuts the
    /// volumes at; a slider sends many, so only the last one waiting is cut.
    private let sectionPlanes: AsyncStream<Pair<Vector3, Double>>.Continuation
    @ObservationIgnored private var sectionPlane: Pair<Vector3, Double>?

    /// The brim ears tool's touches, which the engine works through in their order.
    private let brimEarsTouches = UnlimitedChannel<BrimEarsTouch>()

    /// The brim ears tool as it was left, whose parameters it opens with again (the gizmo's members outlive it).
    @ObservationIgnored private var brimEarsLeft: BrimEarsMode?

    /// GLGizmoAssembly's m_assembly_mode and m_flip_volume_2, which the gizmo keeps from one opening to the next.
    @ObservationIgnored private var assemblyMode = AssemblyMode.faceFace
    @ObservationIgnored private var assemblyFlip = false

    /// The selection the tools were refreshed by last (GLGizmosManager::refresh_on_off_state()).
    @ObservationIgnored private var refreshedTools: ToolActivity?
    private let view = StateFlow(PrepareViewState())

    /// GLGizmoSimplify::m_configuration and the slider's static reduction,
    /// which the gizmo keeps from one opening to the next; "Show wireframe" too.
    @ObservationIgnored private var simplifyConfig = SimplifyConfig()
    @ObservationIgnored private var simplifyReduction = PrepareViewModel.defaultReduction
    @ObservationIgnored private var simplifyWireframe = false

    /// What the gizmo asks the engine to work out; a newer request drops the older one (GLGizmoSimplify::process()).
    private let simplifyRequests = StateFlow<Pair<ObjectPartId, SimplifyConfig>?>(nil)

    public private(set) var state: PrepareUiState

    /// The page's state as a flow, which waits as Kotlin's `state.first { }` waits; the collector that keeps [state] keeps it too.
    private let uiState: StateFlow<PrepareUiState>

    /// GLGizmosManager::m_restore_realistic_view_after_paint
    @ObservationIgnored private var restoreRealisticView = false

    public init(
        observePlate: ObservePlateUseCase,
        addModelToPlate: AddModelToPlateUseCase,
        openFiles: OpenFilesUseCase,
        addPrimitive: AddPrimitiveUseCase,
        addCalibrationCubeToPlate: AddCalibrationCubeToPlateUseCase,
        placePlateObject: PlacePlateObjectUseCase,
        placePlateObjects: PlacePlateObjectsUseCase,
        setPlateObjectAutoDrop: SetPlateObjectAutoDropUseCase,
        addPlateInstance: AddPlateInstanceUseCase,
        removePlateInstance: RemovePlateInstanceUseCase,
        removeLastPlateInstances: RemoveLastPlateInstancesUseCase,
        setNumberOfInstances: SetNumberOfInstancesUseCase,
        addObjectPart: AddObjectPartUseCase,
        loadObjectVolumes: LoadObjectVolumesUseCase,
        addLayerRange: AddLayerRangeUseCase,
        selectLayerRange: SelectLayerRangeUseCase,
        setSettingsScope: SetSettingsScopeUseCase,
        setGizmoOpen: SetGizmoOpenUseCase,
        editPlateObject: EditPlateObjectUseCase,
        invalidateCutInfo: InvalidateCutInfoUseCase,
        clonePlateObjects: ClonePlateObjectsUseCase,
        plateObjects: PlateObjectsUseCase,
        duplicatePlateUseCase: DuplicatePlateUseCase,
        separatePlateInstances: SeparatePlateInstancesUseCase,
        fillBedWithInstances: FillBedWithInstancesUseCase,
        setArrangeSettings: SetArrangeSettingsUseCase,
        copyToClipboard: CopyToClipboardUseCase,
        pasteFromClipboard: PasteFromClipboardUseCase,
        undoRedoPlate: UndoRedoPlateUseCase,
        deletePlateObject: DeletePlateObjectUseCase,
        describeFlatteningPlanes: DescribeFlatteningPlanesUseCase,
        selectPlateObject: SelectPlateObjectUseCase,
        selectObjectPart: SelectObjectPartUseCase,
        moveTower: MoveWipeTowerUseCase,
        paintObject: PaintObjectUseCase,
        sliceAction: SliceActionUseCase,
        setSliceMode: SetSliceModeUseCase,
        cancelPlateSlicing: CancelPlateSlicingUseCase,
        dismissPlateProblem: DismissPlateProblemUseCase,
        meshBooleans: MeshBooleanUseCase,
        placeObjectVolume: PlaceObjectVolumeUseCase,
        paintingSection: PaintingSectionUseCase,
        describeVolume: DescribeVolumeUseCase,
        setPlateObjectPrintable: SetPlateObjectPrintableUseCase,
        setExtruder: SetExtruderUseCase,
        setFlushOption: SetFlushOptionUseCase,
        enablePaintedFuzzySkin: EnablePaintedFuzzySkinUseCase,
        cutObject: CutObjectUseCase,
        copyProcessSettings: CopyProcessSettingsUseCase,
        pasteProcessSettings: PasteProcessSettingsUseCase,
        exportObjectMesh: ExportObjectMeshUseCase,
        replaceObjectVolume: ReplaceObjectVolumeUseCase,
        openSimplify: OpenSimplifyUseCase,
        previewSimplify: PreviewSimplifyUseCase,
        applySimplifyUseCase: ApplySimplifyUseCase,
        replaceAllVolumesUseCase: ReplaceAllVolumesUseCase,
        reloadFromDisk: ReloadFromDiskUseCase,
        selectPlate: SelectPlateUseCase,
        addPlate: AddPlateUseCase,
        deletePlate: DeletePlateUseCase,
        lockPlate: LockPlateUseCase,
        renamePlate: RenamePlateUseCase,
        movePlateToFront: MovePlateToFrontUseCase,
        plateJobs: PlateJobsUseCase,
        setPlateSettings: SetPlateSettingsUseCase,
        editLayerHeights: EditLayerHeightsUseCase,
        emboss: EmbossUseCase,
        textFonts: TextFontsUseCase,
        textStyles: TextStylesUseCase,
        requestEmboss: RequestEmbossUseCase,
        canvasRequests: CanvasRequestsUseCase,
        removeObjectPart: RemoveObjectPartUseCase,
        measureFeatures: MeasureUseCase,
        brimEarsTool: EditBrimEarsUseCase,
        enablePaintedBrim: EnablePaintedBrimUseCase,
        takeSnapshot: TakePlateSnapshotUseCase,
        placeInAssembly: PlaceInAssemblyUseCase,
        assemblySection: AssemblySectionUseCase,
        volumeMenu: VolumeMenuUseCase,
        changeVolumeType: ChangeVolumeTypeUseCase,
        renamePlateItem: RenamePlateItemUseCase,
        preferences: AppPreferences,
        setPreference: SetPreferenceUseCase,
        findValidationSetting: FindValidationSettingUseCase? = nil,
        selectionMenu: SelectionMenuUseCase? = nil,
        exportPlateMeshes: ExportPlateMeshesUseCase? = nil,
        textureDisplacement: TextureDisplacementUseCase? = nil,
        /// The canvas section view the Prepare and Preview pages share.
        sectionView: SectionViewStore? = nil,
        sectionViewCut: SectionViewCutUseCase? = nil,
        primitiveSize: PrimitiveSizePrompt? = nil,
        plateImexMode: SetPlateImexModeUseCase? = nil,
        imexHeadFilament: SetImexHeadFilamentUseCase? = nil,
        /// The canvas menu's "X-Ray", which the Preview page's menu shows.
        xrayView: XrayViewStore? = nil
    ) {
        self.addModelToPlate = addModelToPlate
        self.openFiles = openFiles
        self.addPrimitive = addPrimitive
        self.addCalibrationCubeToPlate = addCalibrationCubeToPlate
        self.placePlateObject = placePlateObject
        self.placePlateObjects = placePlateObjects
        self.setPlateObjectAutoDrop = setPlateObjectAutoDrop
        self.addPlateInstance = addPlateInstance
        self.removePlateInstance = removePlateInstance
        self.removeLastPlateInstances = removeLastPlateInstances
        self.setNumberOfInstances = setNumberOfInstances
        self.addObjectPart = addObjectPart
        self.loadObjectVolumes = loadObjectVolumes
        self.addLayerRange = addLayerRange
        self.selectLayerRange = selectLayerRange
        self.setSettingsScope = setSettingsScope
        self.setGizmoOpen = setGizmoOpen
        self.editPlateObject = editPlateObject
        self.invalidateCutInfo = invalidateCutInfo
        self.clonePlateObjects = clonePlateObjects
        self.plateObjects = plateObjects
        self.duplicatePlateUseCase = duplicatePlateUseCase
        self.separatePlateInstances = separatePlateInstances
        self.fillBedWithInstances = fillBedWithInstances
        self.setArrangeSettings = setArrangeSettings
        self.copyToClipboard = copyToClipboard
        self.pasteFromClipboard = pasteFromClipboard
        self.undoRedoPlate = undoRedoPlate
        self.deletePlateObject = deletePlateObject
        self.describeFlatteningPlanes = describeFlatteningPlanes
        self.selectPlateObject = selectPlateObject
        self.selectObjectPart = selectObjectPart
        self.moveTower = moveTower
        self.paintObject = paintObject
        self.sliceAction = sliceAction
        self.setSliceMode = setSliceMode
        self.cancelPlateSlicing = cancelPlateSlicing
        self.dismissPlateProblem = dismissPlateProblem
        self.meshBooleans = meshBooleans
        self.placeObjectVolume = placeObjectVolume
        self.paintingSection = paintingSection
        self.describeVolume = describeVolume
        self.setPlateObjectPrintable = setPlateObjectPrintable
        self.setExtruder = setExtruder
        self.setFlushOption = setFlushOption
        self.enablePaintedFuzzySkinUseCase = enablePaintedFuzzySkin
        self.cutObject = cutObject
        self.copyProcessSettings = copyProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.exportObjectMesh = exportObjectMesh
        self.replaceObjectVolume = replaceObjectVolume
        self.openSimplify = openSimplify
        self.previewSimplify = previewSimplify
        self.applySimplifyUseCase = applySimplifyUseCase
        self.replaceAllVolumesUseCase = replaceAllVolumesUseCase
        self.reloadFromDisk = reloadFromDisk
        self.selectPlate = selectPlate
        self.addPlateUseCase = addPlate
        self.deletePlate = deletePlate
        self.lockPlate = lockPlate
        self.renamePlate = renamePlate
        self.movePlateToFront = movePlateToFront
        self.plateJobs = plateJobs
        self.setPlateSettings = setPlateSettings
        self.editLayerHeights = editLayerHeights
        self.emboss = emboss
        self.textFonts = textFonts
        self.textStyles = textStyles
        self.requestEmboss = requestEmboss
        self.canvasRequests = canvasRequests
        self.removeObjectPart = removeObjectPart
        self.measureFeatures = measureFeatures
        self.brimEarsTool = brimEarsTool
        self.enablePaintedBrim = enablePaintedBrim
        self.takeSnapshot = takeSnapshot
        self.placeInAssembly = placeInAssembly
        self.assemblySection = assemblySection
        self.volumeMenu = volumeMenu
        self.changeVolumeType = changeVolumeType
        self.renamePlateItem = renamePlateItem
        self.setPreference = setPreference
        self.findValidationSetting = findValidationSetting
        self.selectionMenu = selectionMenu
        self.exportPlateMeshes = exportPlateMeshes
        self.textureDisplacement = textureDisplacement
        self.sectionViewCut = sectionViewCut
        self.primitiveSize = primitiveSize
        self.plateImexMode = plateImexMode
        self.imexHeadFilament = imexHeadFilament
        sectionViews = sectionView ?? SectionViewStore()
        xrayViews = xrayView ?? XrayViewStore()
        let plate = observePlate()
        self.plate = plate
        canvas = preferences.canvas.value
        let (gapAreaValues, gapAreas) = AsyncStream.makeStream(of: Double?.self, bufferingPolicy: .bufferingNewest(1))
        self.gapAreas = gapAreas
        let (cutPlaneValues, cutPlanes) = AsyncStream.makeStream(of: CutMode.self, bufferingPolicy: .bufferingNewest(1))
        self.cutPlanes = cutPlanes
        let (textEditValues, textEdits) = AsyncStream.makeStream(of: TextMode.self, bufferingPolicy: .bufferingNewest(1))
        self.textEdits = textEdits
        let (sectionPlaneValues, sectionPlanes) = AsyncStream.makeStream(of: Pair<Vector3, Double>.self, bufferingPolicy: .bufferingNewest(1))
        self.sectionPlanes = sectionPlanes
        let initial = plate.value.toPrepareUiState(PrepareViewState())
        state = initial
        uiState = StateFlow(initial)
        let view = self.view
        let uiState = self.uiState
        let layerPress = self.layerPress
        let simplifyRequests = self.simplifyRequests
        let measureCommands = self.measureCommands
        let brimEarsTouches = self.brimEarsTouches
        let editLayerHeights = self.editLayerHeights
        let measureFeatures = self.measureFeatures
        let brimEarsTool = self.brimEarsTool
        let describeVolume = self.describeVolume
        let describeFlatteningPlanes = self.describeFlatteningPlanes
        let textLock = self.textLock
        // The page's state: the screen's, kept for the view model's life.
        viewModelScope.launch { @MainActor [weak self] in
            for await next in combine(plate, view, { $0.toPrepareUiState($1) }) {
                self?.state = next
                uiState.update { $0 = next }
            }
        }
        viewModelScope.launch { @MainActor [weak self] in
            for await next in preferences.canvas.values() { self?.canvas = next }
        }
        // GLGizmosManager::open_gizmo(): the support, seam and fuzzy skin painting turn the realistic
        // view off while they are open, and it comes back once no gizmo is open after them.
        viewModelScope.launch { @MainActor [weak self] in
            for await gizmo in view.changes(of: { OpenGizmo.of($0) }) {
                guard let self else { return }
                if gizmo == nil {
                    if restoreRealisticView {
                        setPreference(AppConfigKeys.openglRealisticMode, "true")
                        restoreRealisticView = false
                    }
                } else if case .painting(let kind)? = gizmo, Self.realisticOffPainting.contains(kind) {
                    if canvas.realistic {
                        restoreRealisticView = true
                        setPreference(AppConfigKeys.openglRealisticMode, "false")
                    }
                } else {
                    restoreRealisticView = false
                }
            }
        }
        // GLGizmosManager::get_current_type(): the plate knows while a tool is open.
        viewModelScope.launch {
            for await open in view.changes(of: { $0.gizmoOpen }) { setGizmoOpen(open) }
        }
        // GizmoObjectManipulation::m_coordinates_type stays as the move, rotation and scale windows leave it.
        viewModelScope.launch {
            // filterNotNull().distinctUntilChanged()
            var last: CoordinateSystem?
            for await shown in combine(plate, view, { $0.windowCoordinates($1) }) {
                guard let coordinates = shown, coordinates != last else { continue }
                last = coordinates
                view.update { if $0.coordinates != coordinates { $0.coordinates = coordinates } }
            }
        }
        // GLGizmosManager::refresh_on_off_state() whenever the selection changes.
        viewModelScope.launch { @MainActor [weak self] in
            for await tools in combine(plate, view, { $0.toolActivity($1) }) { self?.refreshTools(tools) }
        }
        // GLGizmoMeshBoolean::on_save(): the snapshots keep the mesh boolean tool's picks ...
        viewModelScope.launch {
            for await picks in view.changes(of: { $0.meshBooleanPicks() }) { setGizmoOpen.meshBoolean(picks) }
        }
        // ... and on_load() after Undo or Redo opens it again with them, or closes it.
        viewModelScope.launch { @MainActor [weak self] in
            for await _ in plate.changes(of: { $0.gizmoRestores }).dropFirst() {
                self?.restoreMeshBoolean(plate.value.meshBooleanTool)
            }
        }
        viewModelScope.launch { @MainActor in
            for await asked in cutPlaneValues {
                guard let plane = asked.plane else { continue }
                if view.value.cut == nil { continue }
                let groove = asked.kind == .dovetail ? asked.groove : nil
                let parts = asked.kind == .planar ? asked.partSelection : nil
                // reset_cut_by_contours(): the dovetail's parts once nothing is dragged.
                let outcome = await cutObject.describe(
                    plane,
                    asked.connectors,
                    asked.snapSpace,
                    asked.snapBulge,
                    groove,
                    preview: groove != nil && !asked.shaping,
                    parts: parts
                )
                guard case .success(let success) = outcome else { continue }
                view.update { state in
                    guard var cut = state.cut else { return }
                    cut.described = success.plane
                    cut.describedPlane = plane
                    cut.describedConnectors = asked.connectors
                    cut.describedGroove = groove
                    cut.describedParts = parts?.selected
                    state.cut = cut
                }
            }
        }
        // GLGizmoEmboss::process(): the latest text and style the window asks
        // for, embossed anew; the volume the engine wrote is the one edited next.
        viewModelScope.launch { @MainActor in
            for await asked in textEditValues {
                await textLock.withLock { @MainActor in
                    guard let open = view.value.text else { return }
                    if open.volume != asked.volume || asked.blank || asked.unknownFont { return }
                    view.update { $0.text?.busy = true }
                    let edited = await emboss.update(asked.volume, asked.text, asked.style)
                    view.update { state in
                        guard var now = state.text else { return }
                        now.volume = edited.flatMap { now.volume == asked.volume ? $0 : nil } ?? now.volume
                        now.busy = false
                        state.text = now
                    }
                }
            }
        }
        // GLGizmoEmboss::data_changed() and on_mouse_change_selection(): the
        // tool follows the selection to another text, and closes on anything else.
        viewModelScope.launch { @MainActor [weak self] in
            for await _ in plate.changes(of: { Pair($0.selectedInstances, $0.selectedPart) }) {
                guard let self else { return }
                if textLock.isLocked { continue }
                if let open = view.value.text, !open.busy {
                    let selected = plate.value.selectedEmbossVolume(.text)
                    if selected == nil {
                        leaveText()
                    } else if selected != open.volume {
                        openText(selected!)
                    }
                }
                if let open = view.value.svg, !open.busy {
                    let selected = plate.value.selectedEmbossVolume(.svg)
                    if selected == nil {
                        closeSvg()
                    } else if selected != open.volume {
                        openSvg(selected!)
                    }
                }
            }
        }
        // ObjectList::list_manipulation() of a paint column: the tool of its
        // kind opens on the object the click selected, or closes while it is
        // open; colour painting is not offered in the assembly view.
        viewModelScope.launch { @MainActor [weak self] in
            for await kind in plate.changes(of: { $0.paintingRequest }) {
                guard let kind else { continue }
                guard let self else { return }
                canvasRequests.paintingTaken()
                // The canvas's state takes the selection the click made first.
                let selected = plate.value.selectedInstance
                let shown = await withTimeoutOrNull(.milliseconds(Self.selectionWaitMillis)) {
                    try await uiState.first { $0.selectedCopy?.id == selected }
                }
                if shown == nil { continue }
                if kind != .color || !view.value.assemblyView { togglePainting(kind) }
            }
        }
        // The object list's "Edit text": the tool opens on the volume.
        viewModelScope.launch { @MainActor [weak self] in
            for await request in plate.changes(of: { $0.embossRequest }) {
                guard let self else { return }
                if case .edit(let edit)? = request {
                    requestEmboss.done()
                    switch plate.value.embossKindOf(edit.volume) {
                    case .text?: openText(edit.volume)
                    case .svg?: openSvg(edit.volume)
                    case nil: break
                    }
                }
            }
        }
        // Plater::priv::reset(): a project started afresh puts the assembly view's
        // explosion ratio back (reset_explosion_ratio()) and its volumes show
        // again; New Project returns to the 3D view (select_view_3D("3D")),
        // which a plate with no place in the assembly view does too.
        viewModelScope.launch {
            for await _ in plate.changes(of: { $0.projectResets }).dropFirst() {
                view.update {
                    $0.explosionRatio = 1.0
                    $0.assemblyHidden = []
                    $0.assemblyView = $0.assemblyView && plate.value.hasAssembleView()
                    $0.assemblySection = nil
                }
            }
        }
        // The section views as their stores have them, and the cut faces of the plate's
        // objects at the plane the section view puts over them.
        let sectionViews = self.sectionViews
        let assemblySectionViews = self.assemblySectionViews
        let xrayViews = self.xrayViews
        viewModelScope.launch {
            for await section in sectionViews.section.values() { view.update { $0.canvasSection = section } }
        }
        viewModelScope.launch {
            for await section in assemblySectionViews.section.values() { view.update { $0.assemblySectionView = section } }
        }
        viewModelScope.launch {
            for await shown in xrayViews.shown.values() { view.update { $0.xray = shown } }
        }
        viewModelScope.launch { @MainActor in
            // Kotlin combines the plane with the plate's objects and keeps the plane alone, so the plane's changes are all that arrive.
            let planes = uiState.changes(of: { state in state.canvasSection.flatMap { $0.assembly ? nil : $0 }?.plane })
            await collectLatest(planes) { plane in
                guard let sectionViewCut else { return }
                guard let plane else {
                    sectionViewCut.clear()
                    view.update { $0.canvasSectionCut = nil }
                    return
                }
                // A slider sends many planes: the last one is cut once it rests a moment.
                try? await Task.sleep(for: .milliseconds(PrepareViewModel.sectionCutDelayMillis))
                if Task.isCancelled { return }
                let cut = await sectionViewCut.cut(plane)
                if Task.isCancelled { return }
                view.update { $0.canvasSectionCut = cut }
            }
        }
        // ModelObjectsClipper::render_cut(): the engine cuts the volumes at the section's plane.
        viewModelScope.launch { @MainActor in
            for await plane in sectionPlaneValues {
                let (normal, offset) = (plane.first, plane.second)
                let shown = view.value
                if !shown.assemblyView || !shown.assemblySectionView.active { continue }
                // The volumes stand spread already, where the view placed the plane.
                let cut = await assemblySection.section(normal, offset, shown.explosionRatio)
                view.update { if $0.assemblyView && $0.assemblySectionView.active { $0.assemblySection = cut } }
            }
        }
        // Plater::priv::selection_changed(): the variable layer height closes once
        // the selection is no object it can edit.
        viewModelScope.launch {
            for await lost in plate.changes(of: { $0.layerEditing && $0.layerEditingObject() == nil }) {
                if lost { editLayerHeights.enable(false) }
            }
        }
        // Plater::priv::on_action_layersediting(): the bar opens over the other
        // tools of the canvas, which close (GLGizmosManager::reset_all_states()).
        viewModelScope.launch { @MainActor [weak self] in
            for await on in plate.changes(of: { $0.layerEditing }) {
                if !on { continue }
                guard let self else { return }
                closeCut()
                closePainting()
                closeEmbossTools()
                openSimplify.close()
                view.update {
                    $0.gizmo = nil
                    $0.arrangeOptionsOpen = false
                }
            }
        }
        // LayersEditing::select_object(): the engine opens on the object the bar
        // edits, and anew once it changed otherwise than the bar changed it.
        viewModelScope.launch { @MainActor [weak self] in
            await collectLatest(plate.changes(of: { editLayerHeights.targetOf($0) })) { [weak self] target in
                guard let target else {
                    layerPress.update { $0 = nil }
                    await editLayerHeights.end()
                    if Task.isCancelled { return }
                    view.update {
                        $0.layerDescription = nil
                        $0.layerCursor = nil
                    }
                    return
                }
                // A page made anew has not seen what the engine opened before it.
                let seen = view.value.layerDescription?.first == target.mesh
                let outcome = await editLayerHeights.open(target, again: !seen)
                if Task.isCancelled { return }
                switch outcome {
                case .success(let success)?: self?.showLayers(target.mesh, success.editing)
                case .failure?: view.update { $0.layerDescription = nil }
                case nil: break
                }
            }
        }
        // GLGizmoMeasure::data_changed(): while the tool is open the engine
        // measures the selected volumes, registered anew with the selections
        // reset whenever the selection or the plate changes; the tool closes
        // once nothing is selected (GLGizmosManager::refresh_on_off_state()).
        viewModelScope.launch { @MainActor [weak self] in
            let changes = combine(plate, view) { state, view -> MeasureChange in
                let open = view.measure != nil
                let assemblyView = view.assemblyView
                if !open { return .closed }
                if state.measuredVolumes().isEmpty { return .lost }
                return measureFeatures.targetOf(state, assemblyView).map { .open(MeasureChange.Open(target: $0)) } ?? .waiting
            }
            await collectLatest(changes) { [weak self] change in
                switch change {
                case .closed: await measureFeatures.end()
                case .lost: self?.closeMeasure()
                case .waiting: break
                case .open(let open):
                    let outcome = await measureFeatures.open(open.target)
                    if Task.isCancelled { return }
                    switch outcome {
                    case .success(let success)?: self?.showMeasurement(success.measurement)
                    case .failure?: self?.closeMeasure()
                    case nil: break
                    }
                }
            }
        }
        viewModelScope.launch { @MainActor [weak self] in
            while true {
                guard var command = await measureCommands.receive() else { return }
                // A finger moving faster than the engine answers: only its latest place is explored.
                while case .touch(let touch) = command, case .explore = touch.touch {
                    guard let next = measureCommands.tryReceive() else { break }
                    command = next
                }
                guard let self else { return }
                guard let open = view.value.measure else { continue }
                let pointSelection = open.pointSelection
                let assembly = open.assembly
                switch command {
                case .reset(let reset):
                    if case .success(let success) = await measureFeatures.reset(reset.reset) { showMeasurement(success.measurement) }
                case .scale(let scale):
                    if case .success(let success)? = await measureFeatures.scale(scale.ratio) { showMeasurement(success.measurement) }
                case .assemble(let assemble):
                    if case .success(let success)? = await measureFeatures.assemble(assemble.action, assemble.values) {
                        showMeasurement(success.measurement)
                    }
                case .touch(let touch):
                    switch touch.touch {
                    case .explore(let explore):
                        if case .success(let success) = await measureFeatures.hover(explore.ray(pointSelection, assembly)) {
                            showMeasureHover(success.hover)
                        }
                    // on_mouse() for a left press, and the finger is gone: nothing is under it any more.
                    case .select(let select):
                        if case .success(let success) = await measureFeatures.select(select.ray(pointSelection, assembly)) {
                            showMeasurement(success.measurement)
                        }
                    case .leave:
                        view.update { $0.measure?.hover = nil }
                    }
                }
            }
        }
        // ObjectList::fix_cut_selection(): while the scale gizmo is open, a part of a
        // cut in the selection takes every part of that cut with it, whatever
        // changed the selection or opened the gizmo.
        viewModelScope.launch {
            for await shown in combine(plate, view, { Pair(Pair($0.selectedInstances, $0.selectedPart), $1.gizmo) }) {
                if shown.second == .scale { selectPlateObject.withCutParts() }
            }
        }
        // GLGizmoBrimEars: the engine keeps the first layer of the copy the tool
        // is open on, sliced anew once the copy changed otherwise than by its
        // ears; the tool closes once the selection is another
        // (EVT_GLCANVAS_RESETGIZMOS of on_render()).
        viewModelScope.launch { @MainActor [weak self] in
            let changes = combine(plate, view) { state, view -> BrimEarsChange in
                guard let copy = view.brimEars?.copy else { return .closed }
                if brimEarsTool.copyOf(state) != copy { return .lost }
                return brimEarsTool.targetOf(state, copy).map { .open(BrimEarsChange.Open(target: $0)) } ?? .waiting
            }
            await collectLatest(changes) { [weak self] change in
                switch change {
                case .closed: await brimEarsTool.end()
                case .lost: self?.closeBrimEars()
                case .waiting: break
                case .open(let open):
                    let outcome = await brimEarsTool.open(open.target)
                    if Task.isCancelled { return }
                    switch outcome {
                    case .success(let success)?:
                        view.update { state in
                            guard var mode = state.brimEars else { return }
                            // m_detection_radius stays as it was left; its slider and box keep to the object's maximum.
                            mode.setup = success.setup
                            mode.headRadius = mode.headRadius ?? success.setup.defaultHeadRadius
                            state.brimEars = mode
                        }
                    case .failure?: self?.closeBrimEars()
                    case nil: break
                    }
                }
            }
        }
        // find_single() whenever the ears change: the ones that touch nothing.
        viewModelScope.launch { @MainActor in
            let ears = combine(plate, view) { state, current in
                current.brimEars.flatMap { $0.setup != nil ? $0 : nil }.flatMap { mode in PrepareViewModel.brimEarsOf(state, mode) }
            }
            await collectLatest(ears) { points in
                guard let points else { return }
                let invalid = Set(await brimEarsTool.invalid(points))
                if Task.isCancelled { return }
                view.update { $0.brimEars?.invalid = invalid }
            }
        }
        viewModelScope.launch { @MainActor [weak self] in
            while true {
                guard var touch = await brimEarsTouches.receive() else { return }
                // A finger faster than the engine: only its latest place is explored, and a dragged ear goes to the last.
                while true {
                    guard let next = brimEarsTouches.tryReceive() else { break }
                    if !touch.explores && !(touch.drags && next.drags) { await self?.handleBrimEarsTouch(touch) }
                    touch = next
                }
                await self?.handleBrimEarsTouch(touch)
            }
        }
        viewModelScope.launch { @MainActor [weak self] in
            for await area in gapAreaValues {
                guard let self else { return }
                if view.value.painting != nil { showStrokes(await paintObject.setGapFill(area)) }
            }
        }
        // GLGizmoFuzzySkin warns while fuzzy skin is disabled for the object it
        // paints, as the object's settings and the process preset have it now.
        viewModelScope.launch { @MainActor in
            let settings = combine(plate, view) { state, view in
                view.painting.flatMap { $0.kind == .fuzzySkin ? $0.mesh : nil }.map { FuzzySkinSettings.of(state, $0) }
            }
            await collectLatest(settings) { settings in
                var disabled = false
                if let settings { disabled = await paintObject.fuzzySkinDisabled(settings.mesh) }
                if Task.isCancelled { return }
                view.update { state in
                    if state.painting?.kind == .fuzzySkin { state.painting?.fuzzySkinDisabled = disabled }
                }
            }
        }
        // "Simplify Model" opens the gizmo from the canvas and from the object
        // list; it closes once the plate no longer has the volume.
        viewModelScope.launch { @MainActor [weak self] in
            let targets = plate.changes(of: { state in
                Pair(state.simplifyTarget.flatMap { target in state.objects.contains { $0.mesh == target.mesh } ? target : nil }, state.simplifyTarget)
            })
            for await change in targets {
                guard let self else { return }
                let (target, requested) = (change.first, change.second)
                if requested != nil && target == nil {
                    openSimplify.close()
                } else if target == nil {
                    endSimplify()
                } else if view.value.simplify?.volume != target {
                    startSimplify(target!)
                }
            }
        }
        viewModelScope.launch { @MainActor in
            await collectLatest(simplifyRequests.values()) { request in
                guard let request else { return }
                let (volume, config) = (request.first, request.second)
                view.update { $0.simplify?.running = true }
                let preview = await previewSimplify(volume, config)
                if Task.isCancelled { return }
                let mode = view.value.simplify
                guard let preview, let mode, mode.volume == volume else {
                    if let preview { previewSimplify.discard(preview) }
                    view.update { $0.simplify?.running = false }
                    return
                }
                if let old = mode.preview { previewSimplify.discard(old) }
                view.update { $0.simplify = mode.shown(preview) }
            }
        }
        // The objects a load or an edit added come selected; the rotation
        // window then starts from the one the tools work on.
        viewModelScope.launch {
            var known: Set<ScenePath>?
            for await state in plate.values() {
                let added = known.map { before in state.objects.contains { !before.contains($0.mesh) } } ?? false
                known = Set(state.objects.map { $0.mesh })
                if added { view.update { $0.rotationStart = state.selectedCopy?.inspection.placement } }
            }
        }
        // Selection::add_instance() and the like replace the selection: copies the
        // list, a load or an edit selected take it off the wipe tower.
        viewModelScope.launch {
            for await copies in plate.changes(of: { $0.selectedInstances }) {
                if !copies.isEmpty { view.update { if $0.wipeTowerSelected { $0.wipeTowerSelected = false } } }
            }
        }
        // GLGizmoRotate3D::data_changed(): another volume selected starts the rotation window from where it stands.
        viewModelScope.launch {
            // distinctUntilChanged { old, new -> old?.index == new?.index }
            var emitted = false
            var last: SelectedVolume?
            for await volume in combine(plate, view, { $0.selectedVolume($1) }) {
                if emitted && last?.index == volume?.index { continue }
                emitted = true
                last = volume
                view.update { $0.volumeRotationStart = volume?.matrix }
            }
        }
        // Selection::get_bounding_sphere() and the boxes of a volume selected alone, which the rotation and the scale
        // gizmo work with, and its size, volume and triangles, which the info notification shows (Plater::show_object_info()).
        viewModelScope.launch { @MainActor in
            let keys = combine(plate, view) { plate, view -> VolumeKey? in
                let volume = plate.selectedVolume(view)
                let target = plate.selected
                let copy = plate.selectedCopy
                let profiles = plate.profiles
                guard let volume, let target, let copy, let profiles else { return nil }
                return VolumeKey(index: volume.index, plateObject: target, instance: copy, profiles: profiles)
            }
            await collectLatest(keys) { key in
                view.update { view in view.volumeDescription = view.volumeDescription.flatMap { key != nil && $0.index == key!.index ? $0 : nil } }
                guard let key else { return }
                let outcome = await describeVolume(key.plateObject, key.instance, key.index.volume, key.profiles)
                if Task.isCancelled { return }
                if case .success(let success) = outcome {
                    view.update { $0.volumeDescription = DescribedVolume(index: key.index, description: success.description) }
                }
            }
        }
        // GLGizmoFlatten::is_plane_update_necessary(): the faces follow the object and its scale.
        viewModelScope.launch { @MainActor in
            let keys = combine(plate, view) { plate, view -> FlatteningKey? in
                let target = view.gizmo == .layOnFace ? plate.selected : nil
                let copy = plate.selectedCopy
                let profiles = plate.profiles
                guard let target, let copy, let profiles else { return nil }
                return FlatteningKey(
                    plateObject: target,
                    instance: copy,
                    profiles: profiles,
                    dimensions: copy.inspection.dimensions,
                    unscaledDimensions: copy.inspection.unscaledDimensions
                )
            }
            // distinctUntilChanged { old, new -> old?.sameFaces(new) ?: (new == null) }, then collectLatest.
            var emitted = false
            var last: FlatteningKey?
            var latest: Task<Void, Never>?
            for await key in keys {
                if emitted && (last.map { $0.sameFaces(key) } ?? (key == nil)) { continue }
                emitted = true
                last = key
                latest?.cancel()
                await latest?.value
                if Task.isCancelled { break }
                latest = Task { @MainActor in
                    view.update { $0.flatteningPlanes = [] }
                    guard let key else { return }
                    let outcome = await describeFlatteningPlanes(key.plateObject, key.instance, key.profiles)
                    if Task.isCancelled { return }
                    if case .success(let success) = outcome { view.update { $0.flatteningPlanes = success.planes } }
                }
            }
            latest?.cancel()
        }
    }

    /// What a volume's description depends on: the volume, its object and copy as they stand, and the presets.
    private struct VolumeKey: Hashable, Sendable {
        let index: VolumeIndex
        let plateObject: PlateObject
        let instance: PlateInstance
        let profiles: SlicingProfileSelection
    }

    private final class FlatteningKey: Equatable, Sendable {
        let plateObject: PlateObject
        let instance: PlateInstance
        let profiles: SlicingProfileSelection
        let dimensions: ModelDimensions
        let unscaledDimensions: ModelDimensions

        init(
            plateObject: PlateObject,
            instance: PlateInstance,
            profiles: SlicingProfileSelection,
            dimensions: ModelDimensions,
            unscaledDimensions: ModelDimensions
        ) {
            self.plateObject = plateObject
            self.instance = instance
            self.profiles = profiles
            self.dimensions = dimensions
            self.unscaledDimensions = unscaledDimensions
        }

        func sameFaces(_ other: FlatteningKey?) -> Bool {
            other != nil && other!.plateObject.mesh == plateObject.mesh &&
                other!.dimensions == dimensions && other!.unscaledDimensions == unscaledDimensions && other!.profiles == profiles
        }

        // Kotlin's equals() of a class that is no data class: the same object.
        static func == (lhs: FlatteningKey, rhs: FlatteningKey) -> Bool { lhs === rhs }
    }

    /// The documents the user picked at once (Plater::add_file()).
    public func addModels(_ references: [String]) { openFiles.addModels(references.map(ExternalDocumentReference.init)) }

    /// "Import Zip Archive": Plater::import_zip_archive() of the archive the user picked.
    public func importZip(_ reference: String) { openFiles.importZip(ExternalDocumentReference(reference)) }

    /// PlaterDropTarget::OnDropFiles() on the 3D view, which leaves the
    /// assembly view: one SVG alone becomes a part where it landed on the copy
    /// at [copy] ([hit]), or an object at [bedPoint] off the objects
    /// (emboss_svg(), GLGizmoSVG::create_volume()); other files load as
    /// load_files() loads them.
    public func dropFiles(_ documents: [String], _ copy: Int?, _ hit: SurfaceHit?, _ bedPoint: Point2?) {
        let references = documents.map(ExternalDocumentReference.init)
        returnFromAssemblyView()
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            if await openFiles.isSingleSvg(references) {
                chooseSvg(copy, .part, hit, bedPoint)
                svgPicked(documents[0])
            } else {
                openFiles.open(references)
            }
        }
    }

    public func addCalibrationCube() { addCalibrationCubeToPlate() }

    /// The setting a validation notification's "Jump to" opens, for the page to show.
    private let settingJumps = ConflatedChannel<SearchOption>()
    /// settingJumps.receiveAsFlow(): a new collection each time the page's task
    /// starts again, as one pushed over it ends the last.
    public var settingToOpen: AsyncStream<SearchOption> { settingJumps.receiveAsFlow() }

    /// "Jump to" of a validation notification: the object or the copy it is
    /// about is selected (ObjectList::select_items()), and the setting it names
    /// opens on its tab (Sidebar::jump_to_option()).
    public func jumpTo(_ notice: ValidationNotice) {
        if let target = notice.target { selectPlateObject(target) }
        guard let find = findValidationSetting else { return }
        if notice.option.isEmpty { return }
        let settingJumps = self.settingJumps
        viewModelScope.launch {
            if let option = await find(notice.option) { settingJumps.trySend(option) }
        }
    }

    /// "Jump to" of a slicing error (push_slicing_error_notification()): the objects it names are selected.
    public func jumpToObjects(_ meshes: [ScenePath]) { selectPlateObject.objects(meshes) }

    /// Clearing the selection closes the gizmo, as GLGizmosManager does when it is no longer activable.
    public func selectObject(_ index: Int?) {
        // The wipe tower is no object of the plate: picking it takes the
        // selection off the objects, as the desktop canvas does.
        if index == wipeTowerIndex {
            view.update { $0.wipeTowerSelected = true }
            select(nil, nil)
            return
        }
        view.update { if $0.wipeTowerSelected { $0.wipeTowerSelected = false } }
        let copy = index.flatMap { state.sceneCopies.getOrNull($0) }
        select(copy?.id, copy?.instance.inspection)
    }

    /// A Ctrl click of the selection mode on the copy at [index]: it joins the selection, or leaves it.
    public func toggleSelected(_ index: Int) {
        guard let copy = state.sceneCopies.getOrNull(index) else { return }
        view.update { if $0.wipeTowerSelected { $0.wipeTowerSelected = false } }
        selectPlateObject(copy.id, add: true)
    }

    /// The selection mode's rectangle let go: the copies at [indexes] join the selection.
    public func addToSelection(_ indexes: Set<Int>) {
        let copies = LinkedHashSet(indexes.compactMap { state.sceneCopies.getOrNull($0)?.id })
        if copies.isEmpty { return }
        view.update { if $0.wipeTowerSelected { $0.wipeTowerSelected = false } }
        selectPlateObject.add(copies)
    }

    /// GLCanvas3D::WipeTowerInfo::apply_wipe_tower(): the tower was dragged across the plate.
    public func moveWipeTower(_ x: Double, _ y: Double) { moveTower(x, y) }

    /// A tap on a plate or its number: it becomes the current plate.
    public func selectPlate(_ index: Int) { selectPlate.callAsFunction(index) }

    /// The toolbar's "Add plate".
    public func addPlate() { addPlateUseCase() }

    /// The plate's "Remove current plate (if not last one)".
    public func deletePlate(_ index: Int) { deletePlate.callAsFunction(index) }

    /// The plate's lock icon.
    public func lockPlate(_ index: Int) { lockPlate.callAsFunction(index) }

    /// PlateNameEditDialog's OK.
    public func renamePlate(_ index: Int, _ name: String) { renamePlate.callAsFunction(index, name) }

    /// The plate's "Move plate to the front".
    public func movePlateToFront(_ index: Int) { movePlateToFront.callAsFunction(index) }

    /// The plate's "Auto orient objects on current plate" and "Arrange objects on current plate".
    public func orientPlate(_ index: Int) { plateJobs.orient(index) }

    public func arrangePlate(_ index: Int) { plateJobs.arrange(index) }

    /// PlateSettingsDialog's OK for the current plate.
    public func setPlateSettings(_ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) { setPlateSettings.callAsFunction(choice, vaseSettingsAgreed) }

    /// PlateSettingsDialog closed without OK.
    public func cancelPlateSettings() { setPlateSettings.cancel() }

    /// The current plate's IDEX/IQEX mode, as the plate settings sheet chose it.
    public func setPlateImexMode(_ mode: String) { plateImexMode?(mode) }

    /// A tap on the plate's IDEX/IQEX mode icon: the next mode of the plate at [index], once it is current.
    public func cycleImexMode(_ index: Int) {
        selectPlate(index)
        plateImexMode?.cycle(index)
    }

    /// IMEXFilamentPickerPopover's choice for a ghost: the current plate's physical [head] prints filament [slot] (from 1).
    public func setImexHeadFilament(_ head: Int, _ slot: Int) { imexHeadFilament?(head, slot) }

    /// The painting gizmos (GLGizmoPainterBase): the tool of [kind] opens on
    /// the selected object, paints while a finger moves over it, and keeps the
    /// paint when it closes; the tool of another kind closes first, as
    /// GLGizmosManager opens one gizmo at a time. A stroke is dropped while the
    /// engine is still painting the one before, so a fast finger does not pile
    /// up work.
    public func togglePainting(_ kind: PaintKind = .color) {
        // open_gizmo(): a tool the selection can't take does not open.
        if view.value.painting?.kind != kind && !(kind == .color ? state.canPaint : state.canPaintFacets) { return }
        closeCut()
        closeMeshBoolean()
        closeEmbossTools()
        editLayerHeights.enable(false)
        let open = view.value.painting
        if let open {
            closePainting()
            if open.kind == kind { return }
        }
        guard let copy = state.selectedCopy else { return }
        let mesh = copy.plateObject.mesh
        // GLGizmoPainterBase paints the selected copy, in the assembly view where it stands there.
        let placement = PaintPlacement(instance: copy.id.instance, assemblyView: view.value.assemblyView, explosionRatio: view.value.explosionRatio)
        openSimplify.close()
        // GLGizmoFdmSupports::on_render_input_window() of a tool just opened (m_support_threshold_angle
        // is -1): the highlight starts from the auto supports' threshold angle; the others' stays at 0.
        let highlight = kind == .supports ? Double(plate.value.supportThresholdAngle(copy.plateObject)) : 0.0
        let texture = kind == .textureDisplacement ? TextureToolMode() : nil
        let mode = paintingTools[kind].map { left in
            var mode = left
            mode.mesh = mesh
            mode.painted = false
            mode.canUndo = false
            mode.canRedo = false
            mode.highlightAngle = highlight
            mode.texture = texture
            return mode
        } ?? PaintingMode(mesh: mesh, kind: kind, highlightAngle: highlight, texture: texture)
        view.update {
            $0.painting = mode
            $0.gizmo = nil
        }
        let closing = closingPainting
        viewModelScope.launch { @MainActor [weak self] in
            await closing?.value
            guard let self else { return }
            if kind == .textureDisplacement { return await openTexture(mesh, placement) }
            showStrokes(await paintObject.begin(mesh, kind, placement: placement))
            if mode.tool == .gapFill { showStrokes(await paintObject.setGapFill(mode.gapArea)) }
        }
    }

    /// The object menu's "Simplify Model" over the copy at [index] (ObjectList::simplify).
    public func simplifyAt(_ index: Int) {
        if let copy = copyAt(index) { openSimplify.ofObject(copy, wholeObject: false) }
    }

    /// check_gizmos_closed_except(): the gizmo opens once no other tool of the canvas is.
    private func startSimplify(_ volume: ObjectPartId) {
        let current = view.value
        var others = current
        others.simplify = nil
        if others.gizmoOpen {
            openSimplify.refuse()
            return
        }
        if let preview = current.simplify?.preview { previewSimplify.discard(preview) }
        closeEmbossTools()
        // A gizmo running closes the variable layer height (_deactivate_layersediting_menu()).
        editLayerHeights.enable(false)
        // A volume selected anew: half the triangles taken away, and the detail level kept.
        var config = simplifyConfig
        config.decimateRatio = Self.defaultDecimateRatio
        config.wantedCount = -1
        let mode = SimplifyMode(volume: volume, config: config, reduction: simplifyReduction, wireframe: simplifyWireframe)
        view.update {
            $0.simplify = mode
            $0.arrangeOptionsOpen = false
        }
        simplifyRequests.update { $0 = Pair(volume, config) }
    }

    private func endSimplify() {
        guard let mode = view.value.simplify else { return }
        simplifyConfig = mode.config
        simplifyReduction = mode.reduction
        simplifyWireframe = mode.wireframe
        simplifyRequests.update { $0 = nil }
        if let preview = mode.preview { previewSimplify.discard(preview) }
        view.update { $0.simplify = nil }
    }

    /// The radio buttons: the detail level, or the decimate ratio.
    public func setSimplifyUseCount(_ useCount: Bool) {
        updateSimplify { mode in
            var mode = mode
            mode.config.useCount = useCount
            return mode
        }
    }

    /// The detail level's step slider: the largest error a collapsed edge may have.
    public func setSimplifyReduction(_ reduction: Int) {
        updateSimplify { mode in
            let level = min(max(reduction, 0), Self.maxErrors.count - 1)
            var mode = mode
            mode.reduction = level
            mode.config.maxError = Self.maxErrors[level]
            return mode
        }
    }

    /// The decimate ratio's slider and field: the share of the triangles taken away.
    public func setSimplifyDecimateRatio(_ ratio: Float) {
        updateSimplify { mode in
            let clamped: Float = if ratio < 0 {
                0.01
            } else if ratio > 100 {
                100
            } else {
                ratio
            }
            var mode = mode
            guard let original = mode.preview?.original else {
                mode.config.decimateRatio = clamped
                mode.config.wantedCount = -1
                return mode
            }
            mode.config.decimateRatio = clamped
            mode.config = mode.config.withCountByRatio(triangleCount: original)
            return mode
        }
    }

    public func setSimplifyWireframe(_ wireframe: Bool) {
        view.update { $0.simplify?.wireframe = wireframe }
    }

    /// Apply: the volume takes the mesh the gizmo shows.
    public func applySimplify() {
        guard let mode = view.value.simplify, mode.canApply else { return }
        applySimplifyUseCase(mode.volume, mode.config)
    }

    /// Cancel (GLGizmoSimplify::close()).
    public func closeSimplify() { openSimplify.close() }

    deinit {
        viewModelScope.cancelAll()
        // The gizmo's mesh file goes with the screen that showed it.
        if let preview = view.value.simplify?.preview { previewSimplify.discard(preview) }
        // The tools' stacks go with the screen: the main stack is the active one again.
        if view.value.brimEars != nil { brimEarsTool.leave() }
        measureFeatures.leave()
        setGizmoOpen(false)
    }

    /// A change of the configuration: the engine works the mesh out again.
    private func updateSimplify(_ change: (SimplifyMode) -> SimplifyMode) {
        guard let mode = view.value.simplify else { return }
        let changed = change(mode)
        view.update { $0.simplify = changed }
        if changed.config.request() != mode.config.request() { simplifyRequests.update { $0 = Pair(changed.volume, changed.config) } }
    }

    public func closePainting() {
        guard let open = view.value.painting else { return }
        // ObjectClipper::on_release(): the section goes with the tool; GLGizmoMmuSegmentation::on_set_state()
        // leaves the gap fill for the circle.
        let tool: PaintTool = open.kind == .color && open.tool == .gapFill ? .circle : open.tool
        var left = open
        left.tool = tool
        left.sectionPlane = nil
        left.section = nil
        paintingTools[open.kind] = left
        paintingSectionJob?.cancel()
        paintingSection.clear()
        view.update { $0.painting = nil }
        // The texture tool's view or bake stops with it.
        if open.kind == .textureDisplacement { textureDisplacement?.cancel() }
        let textureJob = self.textureJob
        let paintObject = self.paintObject
        closingPainting = viewModelScope.launch {
            await textureJob?.value
            _ = await paintObject.end()
        }
    }

    @ObservationIgnored private var paintingSectionJob: Task<Void, Never>?

    /// The ratio of the section view of the canvas that shows, which the tools' clippers follow.
    private func sectionRatio() -> Double {
        let shown = view.value
        return (shown.assemblyView ? shown.assemblySectionView : shown.canvasSection).ratio
    }

    /// The section view of the canvas that shows.
    private func shownSection() -> SectionViewStore { view.value.assemblyView ? assemblySectionViews : sectionViews }

    /// set_section_view_ratio() of the canvas that shows.
    public func setSectionRatio(_ ratio: Double) { shownSection().setRatio(ratio) }

    /// toggle_section_view() of the canvas that shows.
    public func toggleSection() { shownSection().toggle() }

    /// "Set viewing angle" of the canvas that shows.
    public func alignSectionToCamera() { shownSection().alignToCamera() }

    /// The 3D view aimed the section along its camera.
    public func sectionAimed(_ normal: Vector3) { shownSection().aimed(normal) }

    /// The canvas menu's "X-Ray" (Plater::toggle_show_xray()).
    public func toggleXray() { xrayViews.toggle() }

    /// The 3D view placed the section's plane: strokes keep to its near side
    /// while the section is past 0, and the engine cuts the copy there. With
    /// the brim ears tool open, it is that tool's section.
    public func setPaintingSectionPlane(_ normal: Vector3, _ offset: Double) {
        let plane = ClippingPlane(normal: normal, offset: offset)
        if view.value.painting == nil { return setBrimEarsSectionPlane(plane) }
        view.update { $0.painting?.sectionPlane = plane }
        paintingSectionJob?.cancel()
        if view.value.painting == nil { return }
        if sectionRatio() <= 0.0 {
            paintingSection.clear()
            view.update { $0.painting?.section = nil }
            return
        }
        guard let copy = state.selectedCopy?.id else { return }
        paintingSectionJob = viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            let cut = await paintingSection.section(copy, plane)
            if Task.isCancelled { return }
            view.update { state in
                if state.painting?.sectionPlane == plane { state.painting?.section = cut }
            }
        }
    }

    /// The state the finger paints: a filament, enforcing or blocking, or the eraser ([PaintState.NONE]).
    public func paintWith(_ state: Int) {
        view.update { $0.painting?.state = state }
    }

    public func setFillAngle(_ angle: Double) {
        view.update { $0.painting?.fillAngle = angle }
    }

    /// "Erase all" of the painting tool, which its Undo brings back.
    public func clearPainting() {
        if view.value.painting == nil { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            showStrokes(await paintObject.clear())
        }
    }

    public func setBrushRadius(_ radius: Double) {
        view.update { $0.painting?.radius = radius }
    }

    /// GLGizmoFdmSupports::tool_changed(): the gap fill shows the painting as
    /// it would leave it while it is chosen (the selectors' filter state).
    public func setPaintTool(_ tool: PaintTool) {
        guard let before = view.value.painting else { return }
        view.update { $0.painting?.tool = tool }
        if tool == .gapFill && before.tool != .gapFill {
            gapAreas.yield(before.gapArea)
        } else if tool != .gapFill && before.tool == .gapFill {
            gapAreas.yield(Double?.none)
        }
    }

    /// "Gap area" of the gap fill, which the painting shows the gap fill with at once.
    public func setGapArea(_ area: Double) {
        guard let mode = view.value.painting else { return }
        view.update { $0.painting?.gapArea = area }
        if mode.tool == .gapFill { gapAreas.yield(area) }
    }

    /// "Perform" of the gap fill, which the tool's Undo brings back.
    public func fillGaps() {
        if view.value.painting?.tool != .gapFill { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            showStrokes(await paintObject.fillGaps())
        }
    }

    /// The toolbar's Cut (GLGizmoCut3D): the gizmo opens on the selected copy,
    /// the other tools closing first, or closes. Its plane starts at the centre
    /// of the copy's bounding box, not rotated, unless the gizmo was left on
    /// that very box (update_bb()); "After cut" stays as it was left.
    public func toggleCut() {
        if view.value.cut != nil { return closeCut() }
        let state = self.state
        guard let copy = state.sceneCopies.getOrNull(state.selectedObject ?? -1) else { return }
        if !state.canCut { return }
        closePainting()
        closeMeshBoolean()
        openSimplify.close()
        closeEmbossTools()
        editLayerHeights.enable(false)
        let left = lastCut
        let placement = copy.instance.inspection.placement.columns
        let mode = CutMode(
            mesh: copy.id.mesh,
            instance: copy.id.instance,
            keepUpper: left?.keepUpper ?? true,
            keepLower: left?.keepLower ?? true,
            keepAsParts: left?.keepAsParts ?? false,
            placeOnCutUpper: left?.placeOnCutUpper ?? true,
            placeOnCutLower: left?.placeOnCutLower ?? false,
            flipUpper: left?.flipUpper ?? false,
            flipLower: left?.flipLower ?? false,
            instanceOffset: Vector3(x: placement[12], y: placement[13], z: placement[14])
        )
        view.update {
            $0.cut = mode
            $0.gizmo = nil
            $0.arrangeOptionsOpen = false
        }
        let closing = closingCut
        openingCut = viewModelScope.launch { @MainActor [weak self] in
            await closing?.value
            guard let self else { return }
            let outcome = await cutObject.begin(mode.mesh, mode.instance)
            guard case .success(let success) = outcome else {
                view.update { if $0.cut?.mesh == mode.mesh { $0.cut = nil } }
                return
            }
            let kept = left.flatMap {
                $0.mesh == mode.mesh && $0.instance == mode.instance && $0.boundsMin == success.min && $0.boundsMax == success.max ? $0 : nil
            }
            // ModelObject::cut_connectors: the object keeps its connectors while the gizmo is closed, where
            // they stand from its copy (CutConnector::pos with the instance's offset).
            let connectors = (cutConnectors[mode.mesh] ?? []).map { connector in
                let at = connector.position
                var moved = connector
                moved.position = Vector3(x: at.x + mode.instanceOffset.x, y: at.y + mode.instanceOffset.y, z: at.z + mode.instanceOffset.z)
                return moved
            }
            // update_bb(): a new box gives the grooves their first size, half the
            // mean grabber size (32 desktop pixels) deep and four times as wide.
            let depth = max(1.0, 0.5 * 32.0 * viewPixel)
            let grooveInit = CutGroove(depth: depth, width: 4.0 * depth, flapsAngle: Double.pi / 3.0, angle: 0.0)
            let groove: CutGroove
            if let keptGroove = kept?.groove {
                groove = keptGroove
            } else {
                var first = left?.groove ?? CutGroove()
                first.depth = grooveInit.depth
                first.width = grooveInit.width
                first.flapsAngle = grooveInit.flapsAngle
                first.angle = grooveInit.angle
                groove = first
            }
            var bounds = mode
            bounds.boundsMin = success.min
            bounds.boundsMax = success.max
            // update_bb(): a new box of an object with connectors takes the planar cut.
            bounds.kind = kept == nil && !connectors.isEmpty ? .planar : (left?.kind ?? .planar)
            bounds.groove = groove
            bounds.grooveInit = kept?.grooveInit ?? grooveInit
            let plane: Transform3
            if let keptPlane = kept?.plane {
                plane = keptPlane
            } else {
                guard let center = bounds.boundsCenter else { return }
                plane = CutPlanes.at(center)
            }
            var opened = bounds
            opened.plane = plane
            opened.archivedPlane = plane
            // update_clipper(): put_connectors_on_cut_plane().
            opened.connectors = onPlane(connectors, plane)
            // on_set_state(): m_connectors_editing = !m_selected.empty(), which update_bb() of a new box
            // sized to the object's connectors and the gizmo's closing cleared otherwise.
            opened.editingConnectors = kept == nil && !connectors.isEmpty
            // The gizmo keeps what its connectors' window adds, and the snaps' proportions, from one opening to the next.
            opened.connectorSettings = left?.connectorSettings.validated() ?? CutConnectorSettings()
            opened.snapSpace = left?.snapSpace ?? CutMode.snapSpace
            opened.snapBulge = left?.snapBulge ?? CutMode.snapBulge
            view.update { if $0.cut?.mesh == mode.mesh && $0.cut?.instance == mode.instance { $0.cut = opened } }
            cutPlanes.yield(opened)
        }
    }

    /// "Cancel" (reset_all_gizmos()): the gizmo closes, and the engine lets its object go.
    public func closeCut() {
        guard let open = view.value.cut else { return }
        cutConnectorMoving = false
        editingCutConnectorAngle = false
        if open.plane != nil {
            lastCut = open
            cutConnectors[open.mesh] = open.connectors.map { connector in
                let at = connector.position
                var moved = connector
                moved.position = Vector3(x: at.x - open.instanceOffset.x, y: at.y - open.instanceOffset.y, z: at.z - open.instanceOffset.z)
                return moved
            }
        }
        view.update { $0.cut = nil }
        let opening = openingCut
        let cutObject = self.cutObject
        closingCut = viewModelScope.launch {
            await opening?.value
            await cutObject.end()
        }
    }

    /// The plane a grabber of the 3D view moved or turned the cut to
    /// (on_dragging()); the plane keeps within reach of the object as
    /// set_center_pos() keeps it. [finished] once the finger let go, which takes
    /// the gizmo's snapshot ("Move cut plane", "Rotate cut plane") of the plane
    /// as the drag found it (on_stop_dragging()).
    public func setCutPlane(_ plane: Transform3, _ finished: Bool) {
        guard let mode = view.value.cut else { return }
        guard let current = mode.plane else { return }
        let placed = CutPlanes.sameRotation(plane, current) ? movedCut(mode, CutPlanes.center(plane)) ?? current : plane
        updateCut(snapshot: finished, archive: finished) { cut in
            var cut = cut
            cut.plane = placed
            cut.shaping = !finished
            return cut
        }
    }

    /// A tap on the plane outside the section: flip_cut_plane(), which turns the pieces over too (turn_over_selection()).
    public func flipCutPlane() {
        guard let plane = view.value.cut?.plane else { return }
        updateCut(snapshot: true) { cut in
            var flipped = cut
            flipped.plane = CutPlanes.flipped(plane)
            flipped.parts = cut.parts?.map { part in
                var part = part
                part.upper = !part.upper
                return part
            }
            return flipped
        }
    }

    /// A long press on the object (a right click, GLGizmoCut3D::on_mouse()): the
    /// object is split into its pieces at the plane the first time
    /// (process_contours()), and the piece the finger's ray from [origin] along
    /// [direction] meets first goes to the other part.
    public func selectCutPart(_ origin: Vector3, _ direction: Vector3) {
        guard let mode = view.value.cut, mode.kind == .planar, !mode.editingConnectors else { return }
        guard let plane = mode.plane else { return }
        let selection = mode.partSelection ?? CutPartSelection(plane: plane, selected: [])
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await cutObject.selectPart(selection, origin, direction)
            guard case .success(let success) = outcome else { return }
            // The plane moved meanwhile: its pieces are gone with it.
            updateCut(snapshot: false) { cut in
                if cut.plane != plane || cut.kind != .planar { return cut }
                var selected = cut
                selected.parts = success.parts
                selected.partsPlane = selection.plane
                selected.keepAsParts = false
                return selected
            }
        }
    }

    /// "Draw cut line" (Shift + drag on the desktop): the next drag of a finger draws it.
    public func setCutLineDrawing(_ drawing: Bool) {
        updateCut(snapshot: false) { cut in
            var cut = cut
            cut.drawingLine = drawing
            return cut
        }
    }

    /// process_cut_line(): a finger draws the line and, once it lets go, the
    /// plane is laid across it ("Cut by line") where its centre still lies in
    /// the object's box; drawing it takes the pieces away and holds the
    /// dovetail's parts back (m_groove_editing).
    public func cutLineEvent(_ event: CutLineEvent) {
        guard let mode = view.value.cut else { return }
        switch event {
        case .start:
            updateCut(snapshot: false) { cut in
                var started = cut
                started.parts = nil
                started.partsPlane = nil
                started.shaping = cut.kind == .dovetail
                return started
            }
        case .drawn(let drawn):
            let boundsCenter = mode.boundsCenter
            let candidate = boundsCenter.flatMap { CutPlanes.byLine(drawn.start, drawn.end, drawn.direction, $0) }
            guard let candidate else {
                updateCut(snapshot: false) { cut in
                    var done = cut
                    done.drawingLine = false
                    done.shaping = false
                    return done
                }
                return
            }
            viewModelScope.launch { @MainActor [weak self] in
                guard let self else { return }
                let outcome = await cutObject.describe(candidate, [], mode.snapSpace, mode.snapBulge)
                let fits = if case .success(let success) = outcome {
                    CutPlanes.lineCutFits(candidate, mode.instanceOffset, success.plane.min, success.plane.max)
                } else {
                    false
                }
                updateCut(snapshot: fits) { cut in
                    var done = cut
                    done.drawingLine = false
                    done.shaping = false
                    if fits { done.plane = candidate }
                    return done
                }
            }
        }
    }

    /// "Cut position": the height of the plane's centre (render_move_center_input(Z)).
    public func setCutPosition(_ z: Double) {
        guard let mode = view.value.cut else { return }
        guard let plane = mode.plane else { return }
        let center = CutPlanes.center(plane)
        guard let moved = movedCut(mode, Vector3(x: center.x, y: center.y, z: z)) else { return }
        updateCut(snapshot: true) { cut in
            var cut = cut
            cut.plane = moved
            return cut
        }
    }

    /// GLGizmoCut3D::shift_cut(): Up and Down move the plane by [delta] millimetres along its normal, as one step of Undo.
    public func shiftCutPlane(_ delta: Double) {
        guard let mode = view.value.cut else { return }
        guard let plane = mode.plane else { return }
        let center = CutPlanes.center(plane)
        let normal = CutPlanes.normal(plane)
        guard let moved = movedCut(mode, Vector3(x: center.x + normal.x * delta, y: center.y + normal.y * delta, z: center.z + normal.z * delta)) else { return }
        updateCut(snapshot: true) { cut in
            var cut = cut
            cut.plane = moved
            return cut
        }
    }

    /// "Reset cutting plane": reset_cut_plane().
    public func resetCutPlane() {
        guard let center = view.value.cut?.boundsCenter else { return }
        updateCut(snapshot: true) { cut in
            var cut = cut
            cut.plane = CutPlanes.at(center)
            return cut
        }
    }

    /// "Reset" of the planar cut ("Reset Cut"): reset_cut_plane() and reset_connectors(), one step of Undo.
    public func resetCut() {
        guard let center = view.value.cut?.boundsCenter else { return }
        updateCut(snapshot: true) { cut in
            var reset = cut
            reset.plane = CutPlanes.at(center)
            reset.connectors = []
            return reset.withSelection([])
        }
    }

    /// "Keep" of the upper part and of the lower part.
    public func setCutKeep(_ upper: Bool, _ keep: Bool) {
        updateCut(snapshot: false) { cut in
            if cut.keepAsParts { return cut }
            var kept = cut
            if upper { kept.keepUpper = keep } else { kept.keepLower = keep }
            return kept
        }
    }

    /// "Place on cut", which clears "Flip" of the part.
    public func setCutPlaceOnCut(_ upper: Bool, _ place: Bool) {
        updateCut(snapshot: false) { cut in
            var placed = cut
            if cut.keepAsParts {
                return cut
            } else if upper {
                if !cut.keepUpper { return cut }
                placed.placeOnCutUpper = place
                placed.flipUpper = place ? false : cut.flipUpper
            } else {
                if !cut.keepLower { return cut }
                placed.placeOnCutLower = place
                placed.flipLower = place ? false : cut.flipLower
            }
            return placed
        }
    }

    /// "Flip", which clears "Place on cut" of the part.
    public func setCutFlip(_ upper: Bool, _ flip: Bool) {
        updateCut(snapshot: false) { cut in
            var flipped = cut
            if cut.keepAsParts {
                return cut
            } else if upper {
                if !cut.keepUpper { return cut }
                flipped.flipUpper = flip
                flipped.placeOnCutUpper = flip ? false : cut.placeOnCutUpper
            } else {
                if !cut.keepLower { return cut }
                flipped.flipLower = flip
                flipped.placeOnCutLower = flip ? false : cut.placeOnCutLower
            }
            return flipped
        }
    }

    /// "Cut to parts": both halves kept as the parts of one object, neither placed on the cut nor flipped; not with pieces.
    public func setCutToParts(_ parts: Bool) {
        updateCut(snapshot: false) { cut in
            var changed = cut
            if cut.parts != nil {
                return cut
            } else if parts {
                changed.keepAsParts = true
                changed.keepUpper = true
                changed.keepLower = true
                changed.placeOnCutUpper = false
                changed.placeOnCutLower = false
                changed.flipUpper = false
                changed.flipLower = false
            } else {
                changed.keepAsParts = false
            }
            return changed
        }
    }

    /// "Perform cut": the gizmo closes, then the object is cut (perform_cut()); the connectors' volumes are named after [connectorName].
    public func performCut(_ connectorName: String = "Connector") {
        guard let mode = view.value.cut, mode.canPerform else { return }
        guard let plane = mode.plane else { return }
        closeCut()
        editPlateObject.cut(
            mode.mesh,
            ObjectCut(
                instance: mode.instance,
                plane: plane,
                keepUpper: mode.keepUpper,
                keepLower: mode.keepLower,
                keepAsParts: mode.keepAsParts,
                placeOnCutUpper: mode.placeOnCutUpper,
                placeOnCutLower: mode.placeOnCutLower,
                flipUpper: mode.flipUpper,
                flipLower: mode.flipLower,
                connectors: mode.connectors,
                snapSpace: mode.snapSpace,
                snapBulge: mode.snapBulge,
                connectorName: connectorName,
                dovetail: mode.kind == .dovetail,
                groove: mode.groove,
                radius: mode.radius,
                parts: mode.kind == .planar ? mode.partSelection : nil
            )
        )
    }

    /// The 3D view's millimetres per desktop pixel, which the grooves take their first size from.
    public func setViewPixel(_ pixel: Double) {
        viewPixel = pixel
    }

    /// "Mode": "Planar" or "Dovetail" ("Change cut mode").
    public func setCutKind(_ kind: CutKind) {
        updateCut(snapshot: true) { cut in
            // switch_to_mode(): the pieces go (reset_cut_by_contours()).
            if !cut.connectors.isEmpty || cut.kind == kind { return cut }
            var switched = cut
            switched.kind = kind
            switched.shaping = false
            switched.parts = nil
            switched.partsPlane = nil
            return switched
        }
    }

    /// The groove's inputs: its depth and width with their tolerances, the flap
    /// and groove angles, the count and the gap; [finished] once a slider is let
    /// go, which works the parts out again (m_is_slider_editing_done). A slider
    /// takes its snapshot as it begins to change ("Groove change: <label>",
    /// "Edited: <label>"); the count's field takes none.
    public func setCutGroove(_ finished: Bool, _ change: (CutGroove) -> CutGroove) {
        updateCut(snapshot: !finished && view.value.cut?.shaping == false) { cut in
            var groove = change(cut.groove)
            groove.count = min(max(groove.count, 1), 100)
            var changed = cut
            changed.groove = groove
            changed.shaping = !finished
            return changed
        }
    }

    /// A reset of the groove's inputs, which brings back what the gizmo started with ("Reset: <label>").
    public func resetCutGroove(_ change: (_ current: CutGroove, _ initial: CutGroove) -> CutGroove) {
        updateCut(snapshot: true) { cut in
            var reset = cut
            reset.groove = change(cut.groove, cut.grooveInit)
            reset.shaping = false
            return reset
        }
    }

    /// "Add connectors" or "Edit connectors": the connectors' window opens (set_connectors_editing(true)).
    public func editCutConnectors() {
        updateCut(snapshot: false) { cut in
            if !cut.canEditConnectors { return cut }
            var editing = cut
            editing.editingConnectors = true
            return editing
        }
    }

    /// "Confirm connectors": the window closes with the connectors unselected.
    public func confirmCutConnectors() {
        updateCut(snapshot: false) { cut in
            var confirmed = cut.withSelection([])
            confirmed.editingConnectors = false
            return confirmed
        }
    }

    /// "Cancel" of the connectors' window: the connectors are gone (reset_connectors()) and the window closes.
    public func cancelCutConnectors() {
        updateCut(snapshot: false) { cut in
            var cancelled = cut
            cancelled.connectors = []
            cancelled = cancelled.withSelection([])
            cancelled.editingConnectors = false
            return cancelled
        }
    }

    /// "Remove connectors"
    public func removeCutConnectors() {
        updateCut(snapshot: true) { cut in
            var removed = cut
            removed.connectors = []
            return removed.withSelection([])
        }
    }

    /// "Flip cut plane" of the connectors' window.
    public func flipCutPlaneForConnectors() { flipCutPlane() }

    /// The 3D view's connector events while the connectors' window is open
    /// (gizmo_event()): a touch on the section adds one ("Add connector"), a
    /// touch on a connector selects it alone, a long press adds it to the
    /// selection or takes it out, a drag moves it ("Move connector"), and a
    /// touch elsewhere unselects them all.
    public func cutConnectorEvent(_ event: CutConnectorEvent) {
        guard let mode = view.value.cut, mode.editingConnectors else { return }
        if case .move = event {} else { cutConnectorMoving = false }
        switch event {
        case .add(let add):
            updateCut(snapshot: true) { cut in
                let settings = cut.withSelection([]).connectorSettings
                let added = CutConnector(
                    position: add.position,
                    radius: (settings.size ?? 2.5) * 0.5,
                    height: settings.depth ?? 3.0,
                    radiusTolerance: (settings.sizeTolerance ?? 0.0) * 0.5,
                    heightTolerance: settings.depthTolerance ?? 0.1,
                    zAngle: settings.angle ?? 0.0,
                    type: settings.type ?? .plug,
                    style: settings.style ?? .prism,
                    shape: settings.shape ?? .circle
                )
                var withAdded = cut
                withAdded.connectors = cut.connectors + [added]
                return withAdded.withSelection([cut.connectors.count])
            }
        case .select(let select):
            updateCut(snapshot: false) { cut in
                let selected: Set<Int> = if !select.toggle {
                    [select.index]
                } else if cut.selectedConnectors.contains(select.index) {
                    cut.selectedConnectors.subtracting([select.index])
                } else {
                    cut.selectedConnectors.union([select.index])
                }
                return cut.withSelection(selected)
            }
        case .move(let move):
            dragCutConnector(move.finished) { cut in
                if !cut.connectors.indices.contains(move.index) { return cut }
                var moved = cut.connectors
                moved[move.index].position = move.position
                var withMoved = cut
                withMoved.connectors = moved
                return move.finished ? withMoved.withSelection([move.index]) : withMoved
            }
        case .deselect:
            if !mode.selectedConnectors.isEmpty { updateCut(snapshot: false) { $0.withSelection([]) } }
        }
    }

    /// A connector dragged: the snapshot "Move connector" as the drag begins (on_start_dragging()).
    private func dragCutConnector(_ finished: Bool, _ change: (CutMode) -> CutMode) {
        let first = !finished && !cutConnectorMoving
        cutConnectorMoving = !finished
        updateCut(snapshot: first, change: change)
    }

    /// Ctrl+A of the desktop: "Select all connectors".
    public func selectAllCutConnectors() { updateCut(snapshot: false) { $0.withSelection(Set($0.connectors.indices)) } }

    /// Delete of the desktop, and its right click: the selected connectors go ("Delete connector").
    public func deleteCutConnectors() {
        guard let mode = view.value.cut else { return }
        if mode.connectors.isEmpty { return }
        updateCut(snapshot: true) { cut in
            var remaining = cut
            remaining.connectors = cut.connectors.enumerated().filter { !cut.selectedConnectors.contains($0.offset) }.map { $0.element }
            return remaining.withSelection([])
        }
    }

    /// The connectors' window sets what it adds, and the selected connectors
    /// with it (apply_selected_connectors()): a dowel is a prism, a snap round.
    public func setCutConnectorSettings(_ change: (CutConnectorSettings) -> CutConnectorSettings) {
        updateCut(snapshot: false) { cut in withConnectorSettings(cut, change) }
    }

    /// render_angle_input() of "Rotation": its slider takes the snapshot
    /// "Edited: Rotation" as it begins to change; its reset takes "Reset: Rotation".
    public func setCutConnectorAngle(_ angle: Double) {
        let first = !editingCutConnectorAngle
        editingCutConnectorAngle = true
        updateCut(snapshot: first) { cut in
            withConnectorSettings(cut) { settings in
                var settings = settings
                settings.angle = angle
                return settings
            }
        }
    }

    public func resetCutConnectorAngle() {
        updateCut(snapshot: true) { cut in
            withConnectorSettings(cut) { settings in
                var settings = settings
                settings.angle = 0.0
                return settings
            }
        }
    }

    /// A slider of the connectors' window let go.
    public func finishCutConnectorEdit() {
        editingCutConnectorAngle = false
    }

    /// The connectors' window sets what it adds, and the selected connectors with it.
    private func withConnectorSettings(_ cut: CutMode, _ change: (CutConnectorSettings) -> CutConnectorSettings) -> CutMode {
        let before = cut.connectorSettings
        var settings = change(before)
        if settings.type != before.type && settings.type == .dowel { settings.style = .prism }
        if settings.type != before.type && settings.type == .snap { settings.shape = .circle }
        let connectors = cut.connectors.enumerated().map { index, connector -> CutConnector in
            if !cut.selectedConnectors.contains(index) { return connector }
            var changed = connector
            changed.type = settings.type ?? connector.type
            changed.style = settings.style ?? connector.style
            changed.shape = settings.shape ?? connector.shape
            changed.height = settings.depth.flatMap { $0 > 0.0 ? $0 : nil } ?? connector.height
            changed.heightTolerance = settings.depthTolerance.flatMap { $0 >= 0.0 ? $0 : nil } ?? connector.heightTolerance
            changed.radius = settings.size.flatMap { $0 > 0.0 ? $0 * 0.5 : nil } ?? connector.radius
            changed.radiusTolerance = settings.sizeTolerance.flatMap { $0 >= 0.0 ? $0 * 0.5 : nil } ?? connector.radiusTolerance
            changed.zAngle = settings.angle ?? connector.zAngle
            return changed
        }
        var changed = cut
        changed.connectorSettings = settings
        changed.connectors = connectors
        return changed
    }

    /// "Bulge" and "Space" of the snaps, proportions of their radius, and their resets (render_snap_specific_input()), which take no snapshot.
    public func setCutSnap(_ space: Double, _ bulge: Double) {
        updateCut(snapshot: false) { cut in
            var snaps = cut
            snaps.snapSpace = space
            snaps.snapBulge = bulge
            return snaps
        }
    }

    /// set_center_pos(center, true): the plane at [center], or null where it would leave the object behind.
    private func movedCut(_ mode: CutMode, _ center: Vector3) -> Transform3? {
        guard let plane = mode.plane else { return nil }
        let described = mode.described
        let describedPlane = mode.describedPlane
        let boundsCenter = mode.boundsCenter
        if let described, let describedPlane, let boundsCenter,
           !CutPlanes.mayMoveTo(plane, center, describedPlane, described.min, described.max, boundsCenter) {
            return nil
        }
        return CutPlanes.withCenter(plane, center)
    }

    /// A change of the cut gizmo; [snapshot] takes the gizmo's snapshot before
    /// it (Plater::TakeSnapshot), and unless the change is still being dragged
    /// ([archive] off) the plane it leaves is the one the next snapshot keeps.
    /// A plane moved takes the connectors along onto it
    /// (put_connectors_on_cut_plane()), and a plane or connectors changed are
    /// described anew.
    private func updateCut(snapshot: Bool, archive: Bool = true, change: (CutMode) -> CutMode) {
        guard let before = view.value.cut else { return }
        view.update { state in
            guard let mode = state.cut else { return }
            var changed = change(snapshot ? mode.snapshotted() : mode)
            if changed.plane != mode.plane { changed.connectors = onPlane(changed.connectors, changed.plane) }
            // A plane moved or turned takes the pieces away (reset_cut_by_contours()); a flip turns them over itself.
            // Kotlin tells the pieces left alone by their list's identity (===); Swift's arrays have none.
            if changed.plane != mode.plane && changed.parts == mode.parts {
                changed.parts = nil
                changed.partsPlane = nil
            }
            if archive { changed.archivedPlane = changed.plane }
            state.cut = changed
        }
        describeCut(before)
    }

    /// Undo and Redo while the cut gizmo is open, on its own snapshots.
    private func restoreCut(_ restore: (CutMode) -> CutMode) {
        guard let before = view.value.cut else { return }
        view.update { state in
            if let cut = state.cut { state.cut = restore(cut) }
        }
        describeCut(before)
    }

    /// The engine describes the plane anew once it, the connectors or the snaps changed from [before].
    private func describeCut(_ before: CutMode) {
        guard let after = view.value.cut else { return }
        let moved = after.plane != before.plane || after.connectors != before.connectors
        let snaps = after.snapSpace != before.snapSpace || after.snapBulge != before.snapBulge
        let shape = after.kind != before.kind || after.groove != before.groove || after.shaping != before.shaping || after.parts != before.parts
        if after.plane != nil && (moved || snaps || shape) {
            cutPlanes.yield(after)
        }
    }

    /// put_connectors_on_cut_plane(): every connector moved along the normal of [plane] onto it.
    private func onPlane(_ connectors: [CutConnector], _ plane: Transform3?) -> [CutConnector] {
        guard let plane, !connectors.isEmpty else { return connectors }
        let normal = CutPlanes.normal(plane)
        let center = CutPlanes.center(plane)
        let offset = normal.x * center.x + normal.y * center.y + normal.z * center.z
        return connectors.map { connector in
            let p = connector.position
            let distance = offset - (normal.x * p.x + normal.y * p.y + normal.z * p.z)
            var moved = connector
            moved.position = Vector3(x: p.x + normal.x * distance, y: p.y + normal.y * distance, z: p.z + normal.z * distance)
            return moved
        }
    }

    /// "Enable painted fuzzy skin for this object" of the fuzzy skin tool's warning.
    public func enablePaintedFuzzySkin() {
        guard let mode = view.value.painting, mode.kind == .fuzzySkin else { return }
        enablePaintedFuzzySkinUseCase(mode.mesh)
    }

    /// "Highlight overhang areas", which the 3D view tints the object with.
    public func setHighlightAngle(_ angle: Double) {
        view.update { $0.painting?.highlightAngle = angle }
    }

    /// "On highlighted overhangs only".
    public func setOverhangsOnly(_ only: Bool) {
        view.update { $0.painting?.overhangsOnly = only }
    }

    /// "Vertical", which takes "Horizontal" off.
    public func setVerticalOnly(_ vertical: Bool) {
        view.update { state in
            guard var painting = state.painting else { return }
            painting.horizontalOnly = painting.horizontalOnly && !vertical
            painting.verticalOnly = vertical
            state.painting = painting
        }
    }

    /// The colour tool's "Horizontal", which takes "Vertical" off.
    public func setHorizontalOnly(_ horizontal: Bool) {
        view.update { state in
            guard var painting = state.painting else { return }
            painting.verticalOnly = painting.verticalOnly && !horizontal
            painting.horizontalOnly = horizontal
            state.painting = painting
        }
    }

    /// The colour tool's "Edge detection" of its fill.
    public func setEdgeDetection(_ detect: Bool) {
        view.update { $0.painting?.edgeDetection = detect }
    }

    /// "Remap filaments": filament [source] (0-based) is to become [target].
    public func setRemap(_ source: Int, _ target: Int) {
        view.update { state in
            guard var mode = state.painting else { return }
            let count = max(mode.remap.count, source + 1)
            let remap = (0..<count).map { index in index == source ? target : mode.remap.getOrNull(index) ?? index }
            mode.remap = remap
            state.painting = mode
        }
    }

    /// "Reset" of "Remap filaments": every filament stays itself.
    public func resetRemap() {
        view.update { $0.painting?.remap = [] }
    }

    /// "Remap": the mapping applies, and every filament stays itself again.
    public func remapFilaments() {
        guard let remap = view.value.painting?.remap else { return }
        resetRemap()
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            showStrokes(await paintObject.remap(remap))
        }
    }

    /// The height range's height.
    public func setCursorHeight(_ height: Double) {
        view.update { $0.painting?.cursorHeight = height }
    }

    /// A touch of the finger: [rays] are where it is, then its path on the
    /// screen back to its last touch (get_projected_mouse_positions());
    /// [starts] marks the first of a stroke. A touch that arrives while the
    /// last one is still painted is dropped, but its path is carried to the
    /// next touch sent, so the stroke follows the finger's whole path, and so
    /// is the start of a stroke, so the tool keeps what its Undo returns to.
    public func paint(_ rays: [PaintRay], _ starts: Bool = false) {
        guard let mode = view.value.painting else { return }
        // The gap fill paints no strokes.
        if mode.tool == .gapFill { return }
        // The texture tool paints its active layer's mask, while nothing else has the painting closed;
        // a stroke puts the "Normal" view and the Fast, Checker or Distortion view away, as they no longer show
        // the paint. While the UV editor marks seams (on_mouse_seam()), a finger marks one instead.
        if let texture = mode.texture {
            if texture.uvEditor?.markSeams == true && texture.unwrapLayer {
                if starts, let ray = rays.first { markTextureSeam(ray) }
                return
            }
            if texture.busy || texture.active == nil || texture.adjustPlacement { return }
            if texture.preview != nil || texture.viewFile != nil {
                updateTexture {
                    $0.preview = nil
                    $0.previewColors = []
                    $0.viewFile = nil
                }
            }
        }
        guard let touch = rays.first else { return }
        if starts {
            strokeStarts = true
            droppedPath = []
        }
        if painting {
            droppedPath = rays + droppedPath
            return
        }
        painting = true
        let first = strokeStarts
        strokeStarts = false
        let joined = Array(rays.dropFirst()) + droppedPath
        droppedPath = []
        let path = joined.enumerated().filter { index, ray in index == 0 || ray != joined[index - 1] }.map { $0.element }
        strokeJob = viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            defer { painting = false }
            let stroke = PaintStroke(
                origin: touch.origin,
                direction: touch.direction,
                state: mode.state,
                path: path,
                radius: mode.radius,
                tool: mode.tool,
                cursorHeight: mode.cursorHeight,
                // The colour tool's fill without "Edge detection" takes no angle (m_smart_fill_angle = -1).
                angle: mode.tool == .bucket && !mode.edgeDetection ? -1.0 : mode.fillAngle,
                overhangAngle: mode.overhangsOnly ? mode.highlightAngle : 0.0,
                startsStroke: first,
                clipping: sectionRatio() > 0.0 ? mode.sectionPlane : nil,
                sinkingLimit: !view.value.assemblyView
            )
            showStrokes(await paintObject.stroke(stroke))
        }
    }

    // GLGizmoTextureDisplacement ------------------------------------------------------------

    /// The texture tool's edit, view or bake, which closes the mask's painting while it runs.
    @ObservationIgnored private var textureJob: Task<Void, Never>?

    /// The stroke being painted, which the end of the stroke waits for.
    @ObservationIgnored private var strokeJob: Task<Void, Never>?

    /// m_preview_generation: raised by every build of the "Normal" view, so a
    /// view that finishes after a later one was asked for is not shown.
    @ObservationIgnored private var textureViewGeneration = 0

    /// queue_preview_job()'s one run in flight with "Auto", and whether another was asked for meanwhile.
    @ObservationIgnored private var liveTextureJob: Task<Void, Never>?
    @ObservationIgnored private var liveTexturePending = false

    /// What runs with the mask's painting closed: on the object's mesh, answering the object's mesh afterwards when it is another.
    private typealias TextureAction = @MainActor @Sendable (_ model: PrepareViewModel, _ mesh: ScenePath) async -> ScenePath?

    private nonisolated static func updateTexture(_ view: StateFlow<PrepareViewState>, _ change: (inout TextureToolMode) -> Void) {
        view.update { state in
            guard var open = state.painting, open.kind == .textureDisplacement else { return }
            var texture = open.texture ?? TextureToolMode()
            change(&texture)
            open.texture = texture
            state.painting = open
        }
    }

    private func updateTexture(_ change: (inout TextureToolMode) -> Void) { Self.updateTexture(view, change) }

    /// The percentage of a view or a bake, told from the engine's thread.
    private func textureProgress() -> @Sendable (Int) -> Void {
        { [view] percent in Self.updateTexture(view) { $0.progress = percent } }
    }

    private func textureOpen() -> PaintingMode? {
        view.value.painting.flatMap { $0.kind == .textureDisplacement && $0.texture != nil ? $0 : nil }
    }

    /// The stack the engine answered with; the active layer stays when it is still there, else [active], else the first.
    private func showTexture(_ state: TextureDisplacementState, _ active: Int? = nil) {
        updateTexture { mode in
            let slots = state.layers.map(\.settings.slot)
            let kept = slots.contains(mode.activeSlot) ? mode.activeSlot : nil
            let slot = active.flatMap { slots.contains($0) ? $0 : nil } ?? kept ?? slots.first ?? -1
            // "Adjust placement" has a handle only while the active layer has paint to anchor it on.
            let anchored = state.layers.first { $0.settings.slot == slot }?.anchor != nil
            mode.layers = state.layers
            mode.activeSlot = slot
            mode.refineMm = state.refineMm
            mode.budgetK = state.budgetK
            mode.recommendedRefineMm = state.recommendedRefineMm
            mode.recommendedBudgetK = state.recommendedBudgetK
            mode.baseTriangles = state.baseTriangles
            mode.options = state.options
            mode.meanEdgeMm = state.meanEdgeMm
            mode.paintedAreaMm2 = state.paintedAreaMm2
            mode.hasModelUv = state.hasModelUv
            // The adjustment panel goes with its layer (render_image_adjust_window()).
            mode.adjusting = mode.adjusting.flatMap { slots.contains($0.slot) ? $0 : nil }
            mode.colors = state.colors
            mode.printableColors = state.printableColors
            mode.colorFilaments = state.colorFilaments
            mode.maxMixes = state.maxMixes
            mode.ownerVolume = state.ownerVolume
            mode.handleHalf = state.handleHalf
            mode.adjustPlacement = mode.adjustPlacement && anchored
            mode.adjustNeedsPaint = false
            mode = mode.seeded()
        }
    }

    private func textureFailed(_ message: String) {
        textureDisplacement?.report(message)
    }

    /// The tool opens: the object's stack and the library are read, and the active layer's mask painted.
    private func openTexture(_ mesh: ScenePath, _ placement: PaintPlacement) async {
        guard let tool = textureDisplacement else { return }
        let library = await tool.library()
        updateTexture { $0.library = library }
        switch await tool.state(mesh) {
        case .success(let success):
            // update_from_model_object(true): the panel goes back to the mode and the layer it was left on;
            // Standard pins the mesh preparation to its recipe.
            let options = success.state.options
            updateTexture { $0.mesh = options.pro ? TextureMeshControls() : TextureMeshControls.standard() }
            showTexture(success.state, options.activeSlot)
            // A never-textured volume starts with one layer already in place.
            if success.state.layers.isEmpty {
                await editTexture(mesh, .add(TextureLayerEdit.Add())) { state in state.layers.first?.settings.slot }
            }
        case .failure(let failure): textureFailed(failure.message)
        }
        // An Unwrap layer shows its seams on the model from the start (render_seam_overlay()).
        await refreshTextureUv(mesh)
        await reopenTexturePainting(mesh, placement)
    }

    /// store_panel_state(): where the panel was left goes with the object, without a step of Undo.
    private func storeTexturePanel(_ mesh: ScenePath) async {
        guard let texture = textureOpen()?.texture else { return }
        var options = texture.options
        options.activeSlot = texture.activeSlot
        if options == texture.options { return }
        await editTexture(mesh, .setOptions(TextureLayerEdit.SetOptions(options: options)), record: false)
    }

    /// The painting of the active layer's mask opens anew, while the tool is still open and has a layer.
    private func reopenTexturePainting(_ mesh: ScenePath, _ placement: PaintPlacement? = nil) async {
        let open = textureOpen()
        let slot = open?.texture?.activeSlot ?? -1
        if let open, open.mesh == mesh, slot >= 0 {
            var at = placement ?? texturePlacement()
            at.textureSlot = slot
            showStrokes(await paintObject.begin(mesh, .textureDisplacement, placement: at))
        }
        updateTexture { $0.busy = false }
    }

    private func texturePlacement() -> PaintPlacement {
        PaintPlacement(instance: textureInstance(), assemblyView: view.value.assemblyView, explosionRatio: view.value.explosionRatio)
    }

    /// Runs [action] with the mask's painting closed, its strokes kept with the
    /// object first (update_model_object()), and opens it again on the active
    /// layer after, on the object [action] answers (a bake writes it anew).
    private func withTexturePaintingClosed(_ action: @escaping TextureAction) {
        guard let open = textureOpen() else { return }
        if open.texture?.busy == true { return }
        updateTexture { $0.busy = true }
        let closing = closingPainting
        textureJob = viewModelScope.launch { @MainActor [weak self] in
            await closing?.value
            guard let self else { return }
            _ = await paintObject.end()
            let mesh = await action(self, open.mesh) ?? open.mesh
            view.update { if $0.painting?.kind == .textureDisplacement { $0.painting?.mesh = mesh } }
            await reopenTexturePainting(mesh)
        }
    }

    /// The [edit] of the stack; with the "Normal" view shown, the view is built
    /// anew from what it left ([refresh]: rebuild_preview(), which the panel's
    /// own place needs not).
    private func editTexture(
        _ mesh: ScenePath,
        _ edit: TextureLayerEdit,
        record: Bool = true,
        refresh: Bool? = nil,
        active: (TextureDisplacementState) -> Int? = { _ in nil }
    ) async {
        guard let tool = textureDisplacement else { return }
        switch await tool.edit(mesh, edit, record: record) {
        case .success(let success):
            showTexture(success.state, active(success.state))
            // update_uv_editor() follows every edit: the pane its layer, the seams their layer.
            if refresh ?? record { await buildTextureViews(mesh) } else { await refreshTextureUv(mesh) }
        case .failure(let failure): textureFailed(failure.message)
        }
    }

    /// The one [edit] with the mask's painting closed.
    private func runTextureEdit(_ edit: TextureLayerEdit) {
        withTexturePaintingClosed { model, mesh in
            await model.editTexture(mesh, edit)
            return nil
        }
    }

    /// add_texture_layer() on [texture], or the library's first; the new layer is the active one.
    public func addTextureLayer(_ texture: String? = nil) {
        let before = (textureOpen()?.texture?.layers ?? []).map(\.settings.slot)
        updateTexture { $0.picking = nil }
        withTexturePaintingClosed { model, mesh in
            await model.editTexture(mesh, .add(TextureLayerEdit.Add(texture: texture))) { state in
                state.layers.map(\.settings.slot).first { !before.contains($0) }
            }
            await model.storeTexturePanel(mesh)
            return nil
        }
    }

    /// remove_texture_layer()
    public func removeTextureLayer(_ slot: Int) { runTextureEdit(.remove(TextureLayerEdit.Remove(slot: slot))) }

    /// "Move up" (applied earlier) and "Move down": move_to the place before its neighbour above, or after the one below.
    public func moveTextureLayer(_ slot: Int, _ up: Bool) {
        guard let slots = textureOpen()?.texture?.layers.map(\.settings.slot) else { return }
        guard let at = slots.firstIndex(of: slot) else { return }
        moveTextureLayerTo(slot, up ? at - 1 : at + 2)
    }

    /// move_texture_layer(): the layer at [slot] goes to the place [to] in the
    /// stack's order (an insertion index, so a layer dropped on one below it
    /// lands after it), as the arrows and a drag in the list move it; the
    /// active layer follows its mask from slot to slot.
    public func moveTextureLayerTo(_ slot: Int, _ to: Int) {
        guard let texture = textureOpen()?.texture else { return }
        let slots = texture.layers.map(\.settings.slot).sorted()
        guard let from = slots.firstIndex(of: slot) else { return }
        let target = min(max(to > from ? to - 1 : to, 0), slots.count - 1)
        if target == from { return }
        // swap_layer_slots() walked one neighbour at a time: the active slot goes where its layer goes.
        var active = texture.activeSlot
        let step = target > from ? 1 : -1
        var i = from
        while i != target {
            let a = slots[i]
            let b = slots[i + step]
            if active == a { active = b } else if active == b { active = a }
            i += step
        }
        let follows = active
        withTexturePaintingClosed { model, mesh in
            await model.editTexture(mesh, .move(TextureLayerEdit.Move(slot: slot, to: to))) { _ in follows }
            return nil
        }
    }

    /// The layer whose mask the finger paints.
    public func selectTextureLayer(_ slot: Int) {
        guard let open = textureOpen() else { return }
        if open.texture?.activeSlot == slot || open.texture?.busy == true { return }
        // The painting still open on the layer before keeps its strokes for it as it closes;
        // "Adjust placement" goes on with the layer's own anchor (update_adjust_anchor()).
        updateTexture { mode in
            mode.activeSlot = slot
            mode.adjustPlacement = mode.adjustPlacement && mode.layers.contains { $0.settings.slot == slot && $0.anchor != nil }
        }
        withTexturePaintingClosed { model, mesh in
            await model.storeTexturePanel(mesh)
            // The Fast, Checker and Distortion views and the UV editor show the active layer.
            await model.buildTextureShadedView(mesh)
            await model.refreshTextureUv(mesh)
            return nil
        }
    }

    /// The library sheet opens for the layer at [slot], or for a new layer (-1); null closes it.
    public func pickTexture(_ slot: Int?) { updateTexture { $0.picking = slot } }

    /// set_layer_texture() of the layer the sheet was opened for, or a new layer on it.
    public func textureChosen(_ path: String) {
        guard let slot = textureOpen()?.texture?.picking else { return }
        if slot < 0 { return addTextureLayer(path) }
        updateTexture { $0.picking = nil }
        runTextureEdit(.setTexture(TextureLayerEdit.SetTexture(slot: slot, texture: path)))
    }

    /// "Import" of the library sheet: the picked image joins the user's own textures.
    public func importTexture(_ document: String?) {
        guard let tool = textureDisplacement, let document else { return }
        viewModelScope.launch { @MainActor [weak self] in
            switch await tool.import(ExternalDocumentReference(document)) {
            case .success(let success):
                let library = await tool.library()
                self?.updateTexture { $0.library = library }
                self?.textureChosen(success.entry.path)
            case .failure(let failure): self?.textureFailed(failure.message)
            }
        }
    }

    /// "Remove from My textures"
    public func removeUserTexture(_ path: String) {
        guard let tool = textureDisplacement else { return }
        viewModelScope.launch { @MainActor [weak self] in
            if let message = await tool.remove(path) { self?.textureFailed(message) }
            let library = await tool.library()
            self?.updateTexture { $0.library = library }
        }
    }

    /// A layer's settings: shown at once, and kept with the object once [commit]
    /// (a slider let go, a switch flipped), as the gizmo applies them.
    public func setTextureLayer(_ settings: TextureLayerSettings, _ commit: Bool = true) {
        updateTexture { $0.show(settings) }
        if !commit { return refreshTextureLive() }
        runTextureEdit(.setSettings(TextureLayerEdit.SetSettings(settings: settings)))
    }

    /// A slider let go: the layer's settings as the state has them now.
    public func commitTextureLayer(_ slot: Int) {
        guard let settings = textureOpen()?.texture?.layers.first(where: { $0.settings.slot == slot })?.settings else { return }
        runTextureEdit(.setSettings(TextureLayerEdit.SetSettings(settings: settings)))
    }

    /// A quality slider let go: the quality as the state has it now.
    public func commitTextureQuality() {
        guard let texture = textureOpen()?.texture else { return }
        runTextureEdit(.setQuality(TextureLayerEdit.SetQuality(refineMm: texture.refineMm, budgetK: texture.budgetK)))
    }

    /// "Quality": the resolution (0 automatic) and the budget (-1 automatic).
    public func setTextureQuality(_ refineMm: Double, _ budgetK: Int, _ commit: Bool = true) {
        updateTexture {
            $0.refineMm = refineMm
            $0.budgetK = budgetK
        }
        if !commit { return refreshTextureLive() }
        runTextureEdit(.setQuality(TextureLayerEdit.SetQuality(refineMm: refineMm, budgetK: budgetK)))
    }

    /// The "Normal" view, shown or put away; once shown, every change builds it anew.
    public func toggleTexturePreview() {
        guard let open = textureOpen() else { return }
        if open.texture?.normalView == true { return updateTexture { $0.leaveNormalView() } }
        // The subdivision's preview and the Normal view stand in for the same part: one at a time; so do the
        // Fast, Checker and Distortion views. IslandViewFollow::picked(): Normal picked while islands are
        // highlighted stays.
        updateTexture { mode in
            let highlighted = mode.islandsHighlighted
            mode.normalView = true
            mode.subdivision = nil
            mode.shadedView = nil
            mode.viewFile = nil
            mode.islandSwitched = false
            mode.keepNormal = highlighted
        }
        showTextureNormalView()
    }

    /// The "Normal" view built anew, the painting's strokes kept with the object first.
    private func showTextureNormalView() {
        withTexturePaintingClosed { model, mesh in
            await model.buildTextureNormalView(mesh)
            return nil
        }
    }

    /// rebuild_preview() while the "Normal" view is on: every painted model part
    /// displaced as Bake would, in its colours; with the image-adjustment panel
    /// open, its layer shows the adjustment (preview_adjust).
    private func buildTextureNormalView(_ mesh: ScenePath) async {
        guard let tool = textureDisplacement else { return }
        guard let texture = textureOpen()?.texture, texture.normalView else { return }
        textureViewGeneration += 1
        let generation = textureViewGeneration
        let job = TextureJob.bake(texture.adjusting.map { TextureJob.Bake(adjustSlot: $0.slot, adjust: $0.adjust) } ?? TextureJob.Bake())
        updateTexture { $0.progress = 0 }
        switch await tool.preview(mesh, progress: textureProgress(), job: job) {
        case .success(let success):
            let shown = generation == textureViewGeneration
            updateTexture { mode in
                if shown && mode.normalView { mode.showNormalView(success) }
                mode.progress = nil
            }
        case .cancelled: updateTexture { $0.progress = nil }
        case .failure(let failure):
            updateTexture { $0.progress = nil }
            textureFailed(failure.message)
        }
    }

    /// "Auto": with the "Normal" view on, a slider being dragged (or the
    /// placement handle) rebuilds the view from the values it shows before they
    /// are kept. One run at a time; whatever changes meanwhile collapses into
    /// one more run once it is done (queue_preview_job()). An edit, the view or
    /// a bake that has the painting closed builds the view itself.
    private func refreshTextureLive() {
        guard let texture = textureOpen()?.texture else { return }
        if !texture.normalView || !texture.autoUpdate { return }
        if liveTextureJob != nil {
            liveTexturePending = true
            return
        }
        guard let tool = textureDisplacement else { return }
        liveTextureJob = viewModelScope.launch { @MainActor [weak self] in
            defer { self?.liveTextureJob = nil }
            repeat {
                self?.liveTexturePending = false
                guard let open = self?.textureOpen(), let mode = open.texture, mode.normalView && mode.autoUpdate && !mode.busy else { return }
                self?.textureViewGeneration += 1
                let generation = self?.textureViewGeneration
                let job = TextureJob.Bake(
                    adjustSlot: mode.adjusting?.slot ?? -1,
                    adjust: mode.adjusting?.adjust ?? TextureImageAdjust(),
                    layer: mode.active?.settings,
                    options: mode.options,
                    refineMm: mode.refineMm,
                    budgetK: mode.budgetK
                )
                let outcome = await tool.preview(open.mesh, job: .bake(job))
                if Task.isCancelled { return }
                if case .success(let success) = outcome {
                    let shown = generation == self?.textureViewGeneration
                    self?.updateTexture { if shown && $0.normalView && !$0.busy { $0.showNormalView(success) } }
                }
            } while self?.liveTexturePending == true
        }
    }

    /// The finger that painted let go: with the "Normal" view on, it is built
    /// anew from the stroke (rebuild_preview() on a stroke's end).
    public func endTextureStroke() {
        if textureOpen()?.texture?.followsStrokes != true { return }
        let stroke = strokeJob
        viewModelScope.launch { @MainActor [weak self] in
            await stroke?.value
            guard let self else { return }
            if textureOpen()?.texture?.followsStrokes == true { showTextureViews() }
        }
    }

    /// The View row's "Auto": turned on, the view catches up on what changed while it was off.
    public func setTextureAutoUpdate(_ on: Bool) {
        updateTexture { $0.autoUpdate = on }
        if on && textureOpen()?.texture?.normalView == true { showTextureNormalView() }
    }

    /// The View row's "Wireframe": the edges over the mesh on screen, whatever the view (refresh_wireframe()).
    public func toggleTextureWireframe() { updateTexture { $0.wireframe.toggle() } }

    /// m_preview_generation of the Fast, Checker and Distortion views.
    @ObservationIgnored private var textureShadedGeneration = 0

    /// The View row's "Fast", "Checker" or "Distortion" (apply_view_mode()),
    /// or picked again, put away: they stand in for the "Normal" view and the
    /// subdivision's preview. Checker and Distortion draw the unwrap, so they
    /// take a layer mapped with Unwrap and open the UV editor.
    public func setTextureView(_ kind: TextureViewKind) {
        guard let texture = textureOpen()?.texture else { return }
        if kind != .fast && !texture.unwrapLayer { return }
        let next = texture.shadedView != kind ? kind : nil
        updateTexture { mode in
            mode.showShaded(next)
            if next != nil && next != .fast { mode.uvEditor = mode.uvEditor ?? TextureUvEditorMode() }
            // IslandViewFollow::picked(): the user's view is theirs.
            mode.islandSwitched = false
            mode.keepNormal = false
        }
        showTextureViews()
    }

    /// rebuild_preview(): every view the tool shows built anew, with the painting's strokes kept with the object first.
    private func showTextureViews() {
        withTexturePaintingClosed { model, mesh in
            await model.buildTextureViews(mesh)
            return nil
        }
    }

    /// rebuild_preview(): the "Normal" view, the Fast, Checker or Distortion view, and the UV editor with the seams.
    private func buildTextureViews(_ mesh: ScenePath) async {
        // Either view of the unwrap over a layer that stopped being one shows nothing at all: back to none.
        if let texture = textureOpen()?.texture, texture.shadedView != nil && texture.shadedView != .fast && !texture.unwrapLayer {
            updateTexture {
                $0.shadedView = nil
                $0.viewFile = nil
            }
        }
        await buildTextureNormalView(mesh)
        await buildTextureShadedView(mesh)
        await refreshTextureUv(mesh)
    }

    /// rebuild_shaded_preview_mesh() and rebuild_uvcheck_mesh(): the engine's
    /// file of the Fast, Checker or Distortion view of the active layer; none
    /// while nothing is painted with it, and the part shows as it is.
    private func buildTextureShadedView(_ mesh: ScenePath) async {
        guard let tool = textureDisplacement else { return }
        guard let texture = textureOpen()?.texture, let kind = texture.shadedView else { return }
        guard let slot = texture.active?.settings.slot else { return updateTexture { $0.viewFile = nil } }
        textureShadedGeneration += 1
        let generation = textureShadedGeneration
        switch await tool.preview(mesh, job: .view(TextureJob.View(kind: kind, slot: slot))) {
        case .success(let success):
            let shown = generation == textureShadedGeneration
            updateTexture { if shown && $0.shadedView == kind { $0.viewFile = success.meshes.first } }
        case .cancelled: break
        case .failure(let failure): textureFailed(failure.message)
        }
    }

    /// update_uv_editor() and push_uv_pane_state(): the pane of the active
    /// layer while it is open - its islands, their placement and the height
    /// map under them - and the layer's seams on the model while it is mapped
    /// with Unwrap. A finger's [pick] finds the mesh vertex under it, which
    /// this answers (-1 for none). The highlight follows the selection, which
    /// a new unwrap of other islands drops (set_islands()).
    @discardableResult
    private func refreshTextureUv(_ mesh: ScenePath, _ pick: PaintRay? = nil) async -> Int {
        guard let tool = textureDisplacement, let texture = textureOpen()?.texture else { return -1 }
        let editor = texture.uvEditor
        if !texture.unwrapLayer {
            updateTexture {
                $0.uvSeams = nil
                $0.uvIslands = -1
            }
            return -1
        }
        guard let slot = texture.active?.settings.slot else { return -1 }
        let held = editor.flatMap { $0.geometry != nil ? $0 : nil }?.pane?.generation ?? 0
        let job = TextureJob.UvEditor(
            slot: slot,
            pane: editor != nil,
            generation: held,
            pick: pick,
            instance: textureInstance(),
            anchor: editor?.anchor ?? -1
        )
        let outcome = await tool.preview(mesh, job: .uvEditor(job))
        if case .failure(let failure) = outcome { textureFailed(failure.message) }
        guard case .success(let success) = outcome, let path = success.meshes.first else { return -1 }
        let read = await Task.detached { try? TextureUvFile.read(URL(filePath: path.value)) }.value
        guard let file = read else { return -1 }
        updateTexture { mode in
            mode.uvSeams = file.hasLayer && !file.seams.isEmpty ? file.seams : nil
            mode.uvInObject = file.inObject
            mode.uvIslands = file.unwrapped ? file.islandCount : -1
            mode.uvEditor = mode.uvEditor?.withPane(file, success.image)
        }
        await followTextureIslands(mesh)
        return file.picked
    }

    /// follow_island_highlight(): the highlight lies on the undisplaced
    /// surface, so the "Normal" view gives way to Fast while islands are
    /// selected, and comes back once none are - unless the user picked Normal
    /// meanwhile. [mesh] is given while the painting is closed already.
    private func followTextureIslands(_ mesh: ScenePath?) async {
        guard let texture = textureOpen()?.texture else { return }
        if !texture.islandsHighlighted {
            let restore = texture.islandSwitched && texture.shadedView == .fast
            if texture.islandSwitched || texture.keepNormal {
                updateTexture {
                    $0.islandSwitched = false
                    $0.keepNormal = false
                }
            }
            if !restore { return }
            updateTexture {
                $0.shadedView = nil
                $0.viewFile = nil
                $0.normalView = true
            }
        } else {
            if !texture.normalView || texture.shadedView != nil || texture.keepNormal { return }
            updateTexture {
                $0.islandSwitched = true
                $0.shadedView = .fast
                $0.leaveNormalView()
            }
        }
        if let mesh {
            await buildTextureNormalView(mesh)
            await buildTextureShadedView(mesh)
        } else {
            withTexturePaintingClosed { model, closed in
                await model.buildTextureNormalView(closed)
                await model.buildTextureShadedView(closed)
                return nil
            }
        }
    }

    /// "Open UV editor" (m_show_uv_editor): the pane over the view, the unwrap made at once when there is paint.
    public func openTextureUvEditor() {
        if textureOpen()?.texture == nil { return }
        updateTexture { $0.uvEditor = $0.uvEditor ?? TextureUvEditorMode() }
        withTexturePaintingClosed { model, mesh in
            await model.refreshTextureUv(mesh)
            return nil
        }
    }

    /// The pane's close button (Command::PaneClosed): seams are no longer marked, and the highlight goes.
    public func closeTextureUvEditor() {
        updateTexture { $0.uvEditor = nil }
        viewModelScope.launch { @MainActor [weak self] in await self?.followTextureIslands(nil) }
    }

    /// The pane over the lower part of the view, or over all of it.
    public func expandTextureUvEditor() { updateTexture { $0.uvEditor?.expanded.toggle() } }

    /// Command::SetSelectMode
    public func setTextureUvSelectMode(_ mode: Int) { updateTexture { $0.uvEditor?.selectMode = min(max(mode, 0), 2) } }

    /// Command::ToggleSnap
    public func toggleTextureUvSnap() { updateTexture { $0.uvEditor?.snap.toggle() } }

    /// Command::SetMarkSeams: a finger on the model marks seams instead of painting; "Adjust placement" goes, the two being exclusive.
    public func setTextureUvMarkSeams(_ on: Bool) {
        updateTexture { mode in
            if on { mode.adjustPlacement = false }
            mode.uvEditor?.markSeams = on
            mode.uvEditor?.anchor = -1
            mode.uvEditor?.ring = nil
        }
    }

    /// Command::SetSeamPath: two taps mark the shortest path between them; the start is picked anew.
    public func setTextureUvSeamPath(_ on: Bool) {
        updateTexture { mode in
            mode.uvEditor?.seamPath = on
            mode.uvEditor?.anchor = -1
            mode.uvEditor?.ring = nil
        }
    }

    /// Command::SetBackground: the height map goes back to whichever of
    /// Normal and Fast was showing; the checker and the distortion are views
    /// of their own.
    public func setTextureUvBackground(_ background: Int) {
        guard let texture = textureOpen()?.texture else { return }
        let kind: TextureViewKind? = switch background {
        case 1: .checker
        case 2: .distortion
        default: texture.shadedView == .fast ? .fast : nil
        }
        if kind == texture.shadedView { return }
        updateTexture { $0.showShaded(kind) }
        showTextureViews()
    }

    /// Command::SelectionChanged: the selected islands, shown on the model.
    public func selectTextureIslands(_ selection: [Int], _ primary: Int) {
        updateTexture { mode in
            guard var editor = mode.uvEditor else { return }
            editor.selection = selection
            editor.primary = primary
            editor.highlight = islandHighlight(editor.geometry, selection)
            mode.uvEditor = editor
        }
        viewModelScope.launch { @MainActor [weak self] in await self?.followTextureIslands(nil) }
    }

    /// on_island_edited(): an island gesture moves the islands in the pane
    /// and their relief in the Fast view as it goes, and is kept once the
    /// fingers let go (one step of Undo, "Move texture island").
    public func dragTextureIslands(_ drag: TextureUvDrag, _ finished: Bool) {
        guard let texture = textureOpen()?.texture, let slot = texture.active?.settings.slot else { return }
        if finished && texture.busy { return updateTexture { $0.uvEditor?.drag = nil } }
        updateTexture { $0.uvEditor?.drag = drag }
        if !finished { return }
        runTextureUvEdit(
            TextureLayerEdit.Uv(
                slot: slot,
                command: .moveIslands,
                island: drag.island,
                selection: drag.selection,
                offsetU: drag.offsetU,
                offsetV: drag.offsetV,
                rotation: drag.rotation,
                scale: drag.scale
            )
        )
    }

    /// on_uv_vertex_edited(): vertices or edges moved by hand, kept as the layer's UV edits ("Edit texture UV").
    public func editTextureUvVertices(_ vertices: [Int], _ uvs: [Double]) {
        guard let slot = textureOpen()?.texture?.active?.settings.slot else { return }
        runTextureUvEdit(TextureLayerEdit.Uv(slot: slot, command: .editVertices, vertices: vertices, vertexUvs: uvs))
    }

    /// run_uv_command(): Unwrap, Average scale, Cut, Join and Unjoin of the
    /// island picked last, Clear seams, Clear UV edits, the seam angle and
    /// "Connect islands" ([value]).
    public func textureUvCommand(_ command: TextureUvCommand, _ value: Double = 0.0) {
        guard let texture = textureOpen()?.texture, let slot = texture.active?.settings.slot else { return }
        let editor = texture.uvEditor
        runTextureUvEdit(
            TextureLayerEdit.Uv(slot: slot, command: command, island: editor?.primary ?? -1, selection: editor?.selection ?? [], value: value)
        )
    }

    /// A UV editor command on the object, the views and the pane built anew
    /// after it; each is a step of Undo as the gizmo's TakeSnapshot makes it,
    /// but Unwrap, the seam angle and "Connect islands", which take none.
    private func runTextureUvEdit(
        _ edit: TextureLayerEdit.Uv,
        _ after: @escaping @MainActor @Sendable (_ model: PrepareViewModel, _ mesh: ScenePath) async -> Void = { _, _ in }
    ) {
        withTexturePaintingClosed { model, mesh in
            let record = edit.command != .unwrap && edit.command != .seamAngle && edit.command != .connectIslands
            await model.editTexture(mesh, .uv(edit), record: record, refresh: true)
            await after(model, mesh)
            return nil
        }
    }

    /// on_mouse_seam(): a finger on the model while marking seams toggles the
    /// edge under it (toggle_seam_at()); with Path, the first marks where the
    /// path starts and each next one seams the shortest path to it and starts
    /// the next from there (mark_seam_path()).
    private func markTextureSeam(_ ray: PaintRay) {
        guard let texture = textureOpen()?.texture, let editor = texture.uvEditor else { return }
        guard let slot = texture.active?.settings.slot else { return }
        if !editor.seamPath {
            return runTextureUvEdit(TextureLayerEdit.Uv(slot: slot, command: .toggleSeam, ray: ray, instance: textureInstance()))
        }
        let pickStart: @MainActor @Sendable (PrepareViewModel, ScenePath) async -> Void = { model, mesh in
            let picked = await model.refreshTextureUv(mesh, ray)
            if picked >= 0 { model.updateTexture { $0.uvEditor?.anchor = picked } }
        }
        if editor.anchor < 0 {
            withTexturePaintingClosed { model, mesh in
                await pickStart(model, mesh)
                return nil
            }
        } else {
            runTextureUvEdit(
                TextureLayerEdit.Uv(slot: slot, command: .seamPath, ray: ray, instance: textureInstance(), anchor: editor.anchor),
                pickStart
            )
        }
    }

    /// "Adjust placement": turned on, the strokes are kept with the object and
    /// the handle anchored on the active layer's paint (update_adjust_anchor());
    /// with nothing painted with it, it stays off and says so.
    public func toggleTextureAdjust() {
        guard let texture = textureOpen()?.texture else { return }
        if texture.adjustPlacement {
            return updateTexture {
                $0.adjustPlacement = false
                $0.adjustNeedsPaint = false
            }
        }
        guard let tool = textureDisplacement else { return }
        withTexturePaintingClosed { model, mesh in
            switch await tool.state(mesh) {
            case .success(let success): model.showTexture(success.state)
            case .failure(let failure): model.textureFailed(failure.message)
            }
            let anchored = model.textureOpen()?.texture?.active?.anchor != nil
            model.updateTexture {
                $0.adjustPlacement = anchored
                $0.adjustNeedsPaint = !anchored
            }
            return nil
        }
    }

    /// The handle dragged, pinched or twisted: the active layer takes the
    /// placement at once, and keeps it once the fingers let go
    /// (on_mouse_adjust_texture()'s LeftUp).
    public func adjustTexture(_ touch: TextureAdjustTouch) {
        guard var settings = textureOpen()?.texture?.active?.settings else { return }
        settings.offsetU = touch.offsetU
        settings.offsetV = touch.offsetV
        settings.tileSize = touch.tileSize
        settings.rotation = touch.rotation
        setTextureLayer(settings, touch.finished)
    }

    /// Bake: the relief becomes the object's geometry, and the tool goes on on the baked object.
    public func bakeTexture() {
        if textureOpen()?.texture?.painted != true { return }
        runTextureJob(.bake(TextureJob.Bake()))
    }

    /// Bake, or one of Pro mode's mesh buttons (queue_prepare(), subdivide_model(),
    /// smooth_model()): the object takes the new meshes as one step of Undo, and
    /// the tool goes on on it, the subdivision's preview made anew when it shows.
    private func runTextureJob(_ job: TextureJob, _ after: @escaping @Sendable (inout TextureToolMode) -> Void = { _ in }) {
        guard let tool = textureDisplacement else { return }
        let subdividing = textureOpen()?.texture?.subdivision != nil
        withTexturePaintingClosed { model, mesh in
            model.updateTexture { mode in
                mode.baking = if case .bake = job { true } else { false }
                mode.progress = 0
                mode.preview = nil
                mode.previewColors = []
            }
            let changed = await tool.bake(mesh, progress: model.textureProgress(), job: job)
            model.updateTexture { mode in
                mode.baking = false
                mode.progress = nil
                after(&mode)
            }
            let now = changed ?? mesh
            switch await tool.state(now) {
            case .success(let success): model.showTexture(success.state)
            case .failure(let failure): model.textureFailed(failure.message)
            }
            if subdividing { await model.previewSubdivision(now) }
            // The post-bake refresh of the "Normal" view, the other views and the UV editor.
            await model.buildTextureViews(now)
            return changed
        }
    }

    /// The header's Standard / Pro: Standard pins the mesh preparation to its recipe and closes the subdivision's preview.
    public func setTexturePro(_ pro: Bool) {
        guard let texture = textureOpen()?.texture else { return }
        if texture.busy || texture.options.pro == pro { return }
        var options = texture.options
        options.panelMode = pro ? 1 : 0
        options.activeSlot = texture.activeSlot
        let chosen = options
        updateTexture { mode in
            mode.options = chosen
            if !pro {
                mode.mesh = mode.mesh.pinned()
                mode.subdivision = nil
            }
            mode = mode.seeded()
        }
        // apply_standard_mode_presets() changes what the view shows.
        withTexturePaintingClosed { model, mesh in
            await model.editTexture(mesh, .setOptions(TextureLayerEdit.SetOptions(options: chosen)), record: false, refresh: true)
            return nil
        }
    }

    /// Pro mode's "Result" and the colour card: the stack's options, kept with the object once [commit].
    public func setTextureOptions(_ options: TextureStackOptions, _ commit: Bool = true) {
        updateTexture { $0.options = options }
        if !commit { return refreshTextureLive() }
        runTextureEdit(.setOptions(TextureLayerEdit.SetOptions(options: options)))
    }

    /// A "Result" slider let go: the options as the state has them now.
    public func commitTextureOptions() {
        guard let options = textureOpen()?.texture?.options else { return }
        runTextureEdit(.setOptions(TextureLayerEdit.SetOptions(options: options)))
    }

    /// Pro mode's subdivision and remesh controls; with the subdivision's preview shown, it follows them once [commit].
    public func setTextureMesh(_ controls: TextureMeshControls, _ commit: Bool = true) {
        guard let texture = textureOpen()?.texture else { return }
        updateTexture { mode in
            mode.mesh = controls
            mode = mode.seeded()
        }
        if commit && texture.subdivision != nil { rebuildSubdivisionPreview() }
    }

    /// A subdivision slider let go.
    public func commitTextureMesh() {
        if textureOpen()?.texture?.subdivision != nil { rebuildSubdivisionPreview() }
    }

    /// "Preview subdivision" / "Hide preview".
    public func toggleSubdivisionPreview() {
        guard let texture = textureOpen()?.texture else { return }
        if texture.subdivision != nil { return updateTexture { $0.subdivision = nil } }
        updateTexture {
            $0.subdivision = TextureSubdivision()
            $0.leaveNormalView()
        }
        rebuildSubdivisionPreview()
    }

    private func rebuildSubdivisionPreview() {
        withTexturePaintingClosed { model, mesh in
            await model.previewSubdivision(mesh)
            return nil
        }
    }

    /// rebuild_subdivide_preview(): what Subdivide would make of the first model part, drawn as a wireframe.
    private func previewSubdivision(_ mesh: ScenePath) async {
        guard let tool = textureDisplacement, let texture = textureOpen()?.texture else { return }
        let outcome = await tool.preview(mesh, job: texture.mesh.subdivisionJob())
        updateTexture { mode in
            if mode.subdivision == nil { return }
            mode.subdivision = if case .success(let preview) = outcome {
                TextureSubdivision(volume: preview.volumes.first ?? -1, mesh: preview.meshes.first, triangles: preview.triangles)
            } else {
                TextureSubdivision()
            }
        }
        if case .failure(let failure) = outcome { textureFailed(failure.message) }
    }

    /// "Subdivide": the painted area refined, or every part split [TextureMeshControls.count] times, which then goes back to 0.
    public func subdivideTexture() {
        guard let controls = textureOpen()?.texture?.mesh else { return }
        if controls.adaptive {
            runTextureJob(controls.subdivisionJob())
        } else {
            runTextureJob(controls.subdivisionJob()) { $0.mesh.count = 0 }
        }
    }

    /// "Remesh"
    public func remeshTexture() {
        guard let controls = textureOpen()?.texture?.mesh else { return }
        runTextureJob(.remesh(TextureJob.Remesh(edgeMm: controls.remeshEdgeMm, sharpDeg: controls.keepSharpEdges ? controls.sharpAngleDeg : 0.0)))
    }

    /// "Smooth baked mesh now"
    public func smoothTextureMesh() { runTextureJob(.smooth) }

    /// "Select whole model": every face of the model painted with the active layer.
    public func selectWholeTextureModel() {
        guard let slot = textureOpen()?.texture?.active?.settings.slot else { return }
        runTextureEdit(.selectWholeModel(TextureLayerEdit.SelectWholeModel(slot: slot)))
    }

    /// The copy the tool paints, whose placement a view projection is seen from.
    private func textureInstance() -> Int { state.selectedCopy?.id.instance ?? 0 }

    /// The active layer's Mapping. Choosing "From view" captures the view the
    /// moment it is chosen (capture_view_projection()), from [camera].
    public func setTextureMapping(_ projection: TextureProjection, _ camera: TextureCamera?) {
        guard var settings = textureOpen()?.texture?.active?.settings else { return }
        settings.projection = projection
        // Unwrap and its tools live in the UV editor's pane, so picking it opens the pane.
        if projection == .lscm { updateTexture { $0.uvEditor = $0.uvEditor ?? TextureUvEditorMode() } }
        guard projection == .viewProjected, let camera else { return setTextureLayer(settings) }
        let chosen = settings
        updateTexture {
            $0.show(chosen)
            $0.preview = nil
        }
        runTextureEdit(
            .projectView(
                TextureLayerEdit.ProjectView(slot: chosen.slot, camera: camera, instance: textureInstance(), settings: chosen, capture: true)
            )
        )
    }

    /// "Capture current view": the projector re-laid from [camera], the visible faces painted with "Project only on visible".
    public func captureTextureView(_ camera: TextureCamera) {
        guard let texture = textureOpen()?.texture, let slot = texture.active?.settings.slot else { return }
        updateTexture { $0.preview = nil }
        runTextureEdit(
            .projectView(
                TextureLayerEdit.ProjectView(
                    slot: slot,
                    camera: camera,
                    instance: textureInstance(),
                    capture: true,
                    visibleOnly: texture.projectOnlyVisible
                )
            )
        )
    }

    /// "Project only on visible": turned on, the faces visible from [camera] replace the layer's paint.
    public func setTextureProjectOnlyVisible(_ on: Bool, _ camera: TextureCamera?) {
        guard let slot = textureOpen()?.texture?.active?.settings.slot else { return }
        updateTexture { $0.projectOnlyVisible = on }
        guard on, let camera else { return }
        updateTexture { $0.preview = nil }
        runTextureEdit(
            .projectView(TextureLayerEdit.ProjectView(slot: slot, camera: camera, instance: textureInstance(), visibleOnly: true))
        )
    }

    /// "Projection frame": the frame shown over the 3D view, or put away.
    public func toggleTextureFrame() { updateTexture { $0.frame = $0.frame == nil ? TextureProjectionFrame() : nil } }

    /// The frame dragged, resized or made more or less solid.
    public func setTextureFrame(_ frame: TextureProjectionFrame) { updateTexture { if $0.frame != nil { $0.frame = frame } } }

    /// "Apply projection frame": the texture projected through the frame from [camera], the faces inside it painted.
    public func applyTextureFrame(_ camera: TextureCamera) {
        guard let texture = textureOpen()?.texture, let slot = texture.active?.settings.slot else { return }
        guard let rect = texture.frame?.rect else { return }
        updateTexture { $0.preview = nil }
        runTextureEdit(
            .projectView(TextureLayerEdit.ProjectView(slot: slot, camera: camera, instance: textureInstance(), frameRect: rect))
        )
    }

    /// The frame's "Clear": back to the plain projection from the view's axes, tiled again.
    public func clearTextureFrame() {
        guard var settings = textureOpen()?.texture?.active?.settings else { return }
        settings.viewProjective = false
        settings.tile = true
        setTextureLayer(settings)
    }

    /// The image-adjustment panel's picture being made, one at a time.
    @ObservationIgnored private var textureAdjustJob: Task<Void, Never>?

    /// "Adjust image" (open_image_adjust()) of the layer at [slot].
    public func openTextureAdjust(_ slot: Int) {
        guard let texture = textureOpen()?.texture else { return }
        if !texture.layers.contains(where: { $0.settings.slot == slot && $0.image != nil }) { return }
        updateTexture { $0.adjusting = TextureImageAdjusting(slot: slot) }
        refreshTextureAdjustImage()
    }

    /// The panel's sliders: the picture follows them; once [commit], so does a shown "Normal" view.
    public func setTextureAdjust(_ adjust: TextureImageAdjust, _ commit: Bool = true) {
        guard let texture = textureOpen()?.texture else { return }
        if texture.adjusting == nil { return }
        updateTexture { $0.adjusting?.adjust = adjust }
        refreshTextureAdjustImage()
        if commit && texture.normalView { showTextureNormalView() } else if !commit { refreshTextureLive() }
    }

    /// A panel slider let go: the model follows when its "Normal" view shows.
    public func commitTextureAdjust() {
        if textureOpen()?.texture?.normalView == true { showTextureNormalView() }
    }

    /// Cancel, or the panel closed: the layer is as it was (close_image_adjust()).
    public func closeTextureAdjust() {
        guard let texture = textureOpen()?.texture else { return }
        let adjusted = texture.adjusting?.adjust.identity == false
        updateTexture { $0.adjusting = nil }
        if adjusted && texture.normalView { showTextureNormalView() }
    }

    /// "Save as copy" (commit_image_adjust()): the adjusted image joins the user's textures and the layer takes it.
    public func saveTextureAdjust() {
        guard let adjusting = textureOpen()?.texture?.adjusting else { return }
        if adjusting.adjust.identity { return closeTextureAdjust() }
        guard let tool = textureDisplacement else { return }
        updateTexture { $0.adjusting = nil }
        withTexturePaintingClosed { model, mesh in
            await model.editTexture(mesh, .adjustImage(TextureLayerEdit.AdjustImage(slot: adjusting.slot, adjust: adjusting.adjust)))
            let library = await tool.library()
            model.updateTexture { $0.library = library }
            return nil
        }
    }

    /// update_image_adjust_preview(): one picture at a time, the last sliders' values once it is done.
    private func refreshTextureAdjustImage() {
        if textureAdjustJob != nil { return }
        guard let tool = textureDisplacement else { return }
        textureAdjustJob = viewModelScope.launch { @MainActor [weak self] in
            defer { self?.textureAdjustJob = nil }
            while true {
                guard let open = self?.textureOpen(), let adjusting = open.texture?.adjusting else { return }
                let job = TextureJob.AdjustImage(slot: adjusting.slot, adjust: adjusting.adjust)
                let outcome = await tool.preview(open.mesh, job: .adjustImage(job))
                if Task.isCancelled { return }
                let image: ScenePath? = if case .success(let success) = outcome { success.image } else { nil }
                let now = self?.textureOpen()?.texture?.adjusting
                self?.updateTexture { mode in
                    guard var shown = mode.adjusting, shown.slot == adjusting.slot else { return }
                    shown.image = image ?? shown.image
                    mode.adjusting = shown
                }
                guard let now, now.adjust != adjusting.adjust && now.slot == adjusting.slot else { return }
            }
        }
    }

    /// "Stop" of the view or the bake.
    public func stopTexture() {
        textureDisplacement?.cancel()
    }

    /// What the painting tool carries and can undo and redo after [outcome].
    private func showStrokes(_ outcome: PaintingOutcome) {
        guard case .success(let success) = outcome else { return }
        let surface = success.surface
        view.update { state in
            guard var painting = state.painting else { return }
            let painted = !surface.states.isEmpty
            // The active layer's mask is the one painted: its row and Bake follow the stroke at once.
            if var texture = painting.texture {
                for index in texture.layers.indices where texture.layers[index].settings.slot == texture.activeSlot {
                    texture.layers[index].painted = painted
                }
                painting.texture = texture
            }
            painting.painted = painted
            painting.canUndo = surface.canUndo
            painting.canRedo = surface.canRedo
            state.painting = painting
        }
    }

    private func select(_ id: PlateInstanceId?, _ selected: ModelInspection?) {
        let before = plate.value.selectedInstance
        selectPlateObject(id)
        view.update { view in
            view.rotationStart = id != before ? (view.assemblyView ? id.flatMap { assembleOf($0) } : selected?.placement) : view.rotationStart
        }
    }

    /// GLGizmosManager::refresh_on_off_state() and the open gizmo's
    /// data_changed(): a tool the selection no longer takes closes, and the
    /// painting tools, the cut and the mesh boolean go over to the copy
    /// selected now (update_from_model_object(), update_bb()).
    private func refreshTools(_ tools: ToolActivity) {
        let moved = refreshedTools.map { $0.copy != tools.copy } ?? false
        refreshedTools = tools
        let current = view.value
        if let open = current.gizmo, !tools.allows(open) { view.update { $0.gizmo = nil } }
        if let open = current.painting {
            if !(open.kind == .color ? tools.colorPainting : tools.singleFullInstance) {
                closePainting()
            } else if moved {
                closePainting()
                reopenOn(tools) { [weak self] in self?.togglePainting(open.kind) }
            }
        }
        if let open = current.cut {
            if !tools.cut {
                closeCut()
            } else if tools.copy != PlateInstanceId(mesh: open.mesh, instance: open.instance) {
                closeCut()
                reopenOn(tools) { [weak self] in self?.toggleCut() }
            }
        }
        if let open = current.meshBoolean {
            let copy = tools.copy
            if !tools.meshBoolean || copy == nil {
                closeMeshBoolean()
            } else if copy!.mesh != open.copy.mesh {
                // GLGizmoMeshBoolean::on_render(): another object starts the picks over.
                view.update { $0.meshBoolean = MeshBooleanMode(copy: copy!) }
            } else if copy != open.copy {
                view.update { $0.meshBoolean?.copy = copy! }
            }
        }
        if let open = current.measure, !(open.assembly != nil ? tools.assembly : tools.measure) { closeMeasure() }
    }

    /// [open] a tool again once the page's state has the selection [tools] are of, unless it changed again meanwhile.
    private func reopenOn(_ tools: ToolActivity, _ open: @escaping @MainActor @Sendable () -> Void) {
        let uiState = self.uiState
        viewModelScope.launch { @MainActor [weak self] in
            guard (try? await uiState.first { $0.tools == tools }) != nil else { return }
            guard let self else { return }
            if refreshedTools == tools { open() }
        }
    }

    /// A gizmo's toolbar icon opens the gizmo, or closes it when it is open.
    public func toggleGizmo(_ type: PlateGizmo) {
        let state = self.state
        if !state.canOpen(type) { return }
        // GLGizmosManager::activate_gizmo(): the gizmo open before closes.
        openSimplify.close()
        closeCut()
        closePainting()
        closeMeshBoolean()
        closeEmbossTools()
        editLayerHeights.enable(false)
        view.update { view in
            view.gizmo = state.gizmo == type ? nil : type
            view.rotationStart = state.selectedCopy.flatMap { copy in view.assemblyView ? assembleOf(copy.id) : copy.instance.inspection.placement }
            view.volumeRotationStart = state.selectedVolume?.matrix
            // on_set_state(): a gizmo that opens takes the coordinates of the selection anew (change_cs_by_selection()).
            view.moveObjectCoordinatesCopy = nil
            view.moveWorldVolume = nil
            view.volumeScaleCoordinates = nil
            // Another toolbar item closes the arrange options.
            view.arrangeOptionsOpen = false
        }
    }

    /// The Arrange toolbar item opens its options window, or closes it; a gizmo closes.
    public func toggleArrangeOptions() {
        if !state.canArrange { return }
        editLayerHeights.enable(false)
        view.update {
            $0.arrangeOptionsOpen = !$0.arrangeOptionsOpen
            $0.gizmo = nil
        }
    }

    /// The toolbar's Text (GLGizmoEmboss::on_shortcut_key()): the tool closes
    /// when open; it opens on the selected text volume, or a text is added to
    /// the selected object where [hit] says, or the plate gets an object of a
    /// text standing at [bedPoint] when nothing is selected.
    public func toggleText(_ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) {
        if view.value.text != nil { return closeText() }
        let state = plate.value
        if let volume = state.selectedEmbossVolume(.text) { return openText(volume) }
        let copy = self.state.selectedCopy
        if let copy {
            createText(placementOn(copy.id, hit), .part, defaultText)
        } else {
            createText(EmbossPlacement.onBed(bedPoint), .part, defaultText)
        }
    }

    /// MenuFactory's "Text" of "Add part", "Add negative part" or "Add
    /// modifier" over the copy at [copy]: the text joins it where [hit] says,
    /// beside it without a hit; over empty space ([copy] null), an object of a
    /// text stands at [bedPoint].
    public func addText(_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) {
        let id = copy.flatMap { state.sceneCopies.getOrNull($0)?.id }
        createText(id.map { placementOn($0, hit) } ?? EmbossPlacement.onBed(bedPoint), type, defaultText)
    }

    /// The object list's "Add part" > "Text": the canvas places it as [addText] without a position.
    public func addRequestedText(_ request: EmbossRequest.Add, _ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) {
        requestEmboss.done()
        if request.kind != .text { return }
        let mesh = request.mesh
        createText(mesh.map { placementOn(PlateInstanceId(mesh: $0, instance: 0), hit) } ?? EmbossPlacement.onBed(bedPoint), request.type, defaultText)
    }

    /// The menus' "Edit text" over a volume.
    public func editText(_ volume: ObjectPartId) { openText(volume) }

    private func placementOn(_ copy: PlateInstanceId, _ hit: SurfaceHit?) -> EmbossPlacement {
        let index = plate.value.objects.firstIndex { $0.mesh == copy.mesh } ?? -1
        return EmbossPlacement(objectIndex: index, instanceIndex: copy.instance, position: hit?.position, normal: hit?.normal)
    }

    /// GLGizmoEmboss::create_volume(): init_create() makes no text on a part of
    /// a cut, and takes the stored style without the window's changes.
    private func createText(_ placement: EmbossPlacement, _ type: VolumeType, _ defaultText: String) {
        if !state.canEditPlate { return }
        if placement.objectIndex >= 0 && plate.value.objects.getOrNull(placement.objectIndex)?.isCut == true { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            await loadFamilies()
            guard let style = await discardStyleChanges() else { return }
            // The tool leaves the text it was open on for the new one.
            closeText()
            closeOtherTools()
            guard let created = await emboss.create(placement, type, defaultText, style) else { return }
            openText(created, style)
        }
    }

    /// The tool opens on the text [volume] (GLGizmoEmboss::set_volume_by_selection()):
    /// its text and style as the engine reads them, the font the phone's own
    /// when it has it, by its file or else its face name, or unknown.
    private func openText(_ volume: ObjectPartId, _ created: TextStyle? = nil) {
        closeSvg()
        closeOtherTools()
        view.update { $0.text = TextMode(volume: volume, text: "", style: created ?? TextStyle(name: "", fontPath: ""), busy: true) }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            var described: EmbossVolume?
            if case .success(let success) = await emboss.describe(volume) { described = success.volume }
            guard let described, described.kind == .text else {
                view.update { if $0.text?.volume == volume { $0.text = nil } }
                return
            }
            let families = await loadFamilies()
            let faces = families.flatMap { $0.faces }
            var style = described.style
            var unknown = false
            if !faces.contains(where: { $0.path == style.fontPath && $0.index == (style.collectionNumber ?? 0) }) {
                // get_installed_face_name(): another computer's font, found by its face name.
                // Kotlin's equals(faceName, ignoreCase = true).
                let installed = families.first { $0.name.lowercased() == style.faceName.lowercased() }?.faces.first
                if let installed {
                    style.fontPath = installed.path
                    style.collectionNumber = installed.index > 0 ? installed.index : nil
                } else {
                    unknown = true
                }
            }
            // Find style in stored styles
            let stored = await ensureStyles()?.styles ?? []
            let found = stored.firstIndex { $0.name == style.name } ?? -1
            if found < 0 {
                // style was not found
                styleIndex = nil
            } else if await loadStyle(found) == nil {
                // can`t load stored style
                eraseStyle(found)
                styleIndex = nil
            }
            let shownStyle = style
            view.update { state in
                guard var open = state.text, open.volume == volume else { return }
                open.text = described.text
                open.style = shownStyle
                open.described = described
                open.styles = styleList?.styles ?? []
                open.styleIndex = styleIndex
                open.unknownFont = unknown
                open.keepUp = textKeepUp
                open.busy = false
                state.text = open
            }
        }
    }

    /// The tool turned off (on_set_state()): "Done" (reset_all_gizmos()), the
    /// toolbar's Text, or another tool; an empty text stays as it is.
    public func closeText() {
        if view.value.text == nil { return }
        view.update { $0.text = nil }
        // on_set_state(): the styles' order and the active one go into the app configuration.
        viewModelScope.launch { @MainActor [weak self] in await self?.storeStyles() }
    }

    /// GLGizmoEmboss::close(), as the selection leaves the text
    /// (data_changed(), on_mouse_change_selection()): an empty text goes, its
    /// object with it when it is the object's only part, and the tool closes.
    private func leaveText() {
        guard let open = view.value.text else { return }
        closeText()
        if open.blank {
            if open.onlyPart { deletePlateObject(open.volume.mesh) } else { removeObjectPart(open.volume) }
        }
    }

    /// The window's text input: the volume is embossed anew (when the text is not blank).
    public func setText(_ text: String) {
        editText { mode in
            var mode = mode
            mode.text = text
            return mode
        }
    }

    /// A change of the style the window edits.
    public func setTextStyle(_ change: (TextStyle) -> TextStyle) {
        editText { mode in
            var mode = mode
            mode.style = change(mode.style)
            return mode
        }
    }

    /// GLGizmoEmboss::select_facename(): the [family]'s face of normal style and weight.
    public func setTextFont(_ family: TextFontFamily) {
        guard let open = view.value.text else { return }
        guard let style = open.style.withFamily(family) else { return }
        editText { mode in
            var mode = mode
            mode.unknownFont = false
            mode.style = style
            return mode
        }
    }

    /// draw_italic_button()
    public func toggleTextItalic() {
        let families = fontFamilies
        editText { mode in
            var mode = mode
            mode.style = mode.style.toggledItalic(families)
            return mode
        }
    }

    /// draw_bold_button()
    public func toggleTextBold() {
        let families = fontFamilies
        editText { mode in
            var mode = mode
            mode.style = mode.style.toggledBold(families)
            return mode
        }
    }

    /// The window's style list (draw_style_list()): the stored style at
    /// [index] becomes the tool's, with the text's turn and distance kept,
    /// which fix_transformation() would change; a style whose font does not
    /// load goes from the list, as the desktop app tells.
    public func selectTextStyle(_ index: Int) {
        if view.value.text == nil { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            guard let list = styleList else { return }
            guard let style = await loadStyle(index) else {
                guard let name = list.styles.getOrNull(index)?.name else { return }
                eraseStyle(index)
                let styles = styleList?.styles ?? []
                let styleIndex = self.styleIndex
                view.update {
                    $0.text?.styles = styles
                    $0.text?.styleIndex = styleIndex
                    $0.text?.notice = .invalidStyle(TextNotice.InvalidStyle(name: name))
                }
                return
            }
            guard let open = view.value.text else { return }
            var changed = open
            changed.unknownFont = false
            changed.style = style
            changed.styles = styleList?.styles ?? []
            changed.styleIndex = styleIndex
            // fix_transformation(): the text turns and moves to the style's angle and distance.
            let turn = (style.angle ?? 0.0) - (open.style.angle ?? 0.0)
            let move = (style.distance ?? 0.0) - (open.style.distance ?? 0.0)
            if sameOptional(open.style.angle, style.angle) && sameOptional(open.style.distance, style.distance) {
                editText { _ in changed }
            } else {
                view.update { $0.text = changed }
                transformEmboss(EmbossTransform(rotate: turn, move: move), reEmboss: true, angleFromVolume: false)
            }
        }
    }

    /// The Rotation slider let go: the text turns about its own Z axis to
    /// [degrees] clockwise (do_local_z_rotate()), and its angle is measured
    /// anew (calc_angle()).
    public func rotateText(_ degrees: Double) {
        guard let open = view.value.text else { return }
        // convert back to radians and CCW
        var angle = -(degrees * (Double.pi / 180))
        // Geometry::to_range_pi_pi()
        angle = atan2(sin(angle), cos(angle))
        let turn = angle - (open.style.angle ?? 0.0)
        if abs(turn) < Self.angleEpsilon { return }
        transformEmboss(EmbossTransform(rotate: turn), reEmboss: false, angleFromVolume: true)
    }

    /// The rotation ring let go (on_stop_dragging()): the text turns by [turn]
    /// radians about its own Z axis, as the Rotation slider turns it, after the
    /// snapshot "Text rotate", and its angle is measured anew
    /// (volume_transformation_changed()).
    public func turnText(_ turn: Double) {
        if view.value.text == nil || abs(turn) < Self.angleEpsilon { return }
        transformEmboss(EmbossTransform(rotate: turn), reEmboss: false, angleFromVolume: true)
    }

    /// The From surface slider let go: the text moves along its own Z axis to
    /// [distance] millimetres from the surface (do_local_z_move()); unset
    /// moves it back onto it.
    public func moveText(_ distance: Double?) {
        guard let open = view.value.text else { return }
        let move = (distance ?? 0.0) - (open.style.distance ?? 0.0)
        var style = open.style
        style.distance = distance
        view.update { $0.text?.style = style }
        if move == 0.0 { return }
        transformEmboss(EmbossTransform(move: move), reEmboss: false, angleFromVolume: false)
    }

    /// The lock beside Rotation: whether the text's up is kept as it faces the camera.
    public func setTextKeepUp(_ keepUp: Bool) {
        textKeepUp = keepUp
        view.update { $0.text?.keepUp = keepUp }
    }

    /// "Set text to face camera" (face_selected_volume_to_camera()) with the camera at [eye].
    public func faceTextToCamera(_ eye: CameraEye?) {
        guard let camera = eye else { return }
        transformEmboss(
            EmbossTransform(cameraPosition: camera.position, cameraForward: camera.forward, perspective: camera.perspective, keepUp: textKeepUp),
            reEmboss: false,
            angleFromVolume: !textKeepUp
        )
    }

    /// SurfaceDrag let go: the text takes [placement] in its object, and is embossed anew there (volume_transformation_changed()).
    public func dragText(_ placement: Transform3) {
        guard let open = view.value.text else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            await textLock.withLock { @MainActor [self] in
                view.update { $0.text?.busy = true }
                let moved = await emboss.update(open.volume, open.text, open.style, placement)
                await finishTransform(open.volume, moved, angleFromVolume: !textKeepUp)
            }
        }
    }

    /// The text turned and moved as [transform] says, embossed anew with the
    /// window's text and style when [reEmboss] is set; its angle measured
    /// anew from the volume when [angleFromVolume] is set.
    private func transformEmboss(_ transform: EmbossTransform, reEmboss: Bool, angleFromVolume: Bool) {
        guard let open = view.value.text else { return }
        let instance = plate.value.selectedInstances.first { $0.mesh == open.volume.mesh }?.instance ?? 0
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            await textLock.withLock { @MainActor [self] in
                view.update { $0.text?.busy = true }
                guard let now = view.value.text else { return }
                let moved = await emboss.transform(open.volume, instance, transform, now.text, now.style, reEmboss: reEmboss)
                await finishTransform(open.volume, moved, angleFromVolume: angleFromVolume)
            }
        }
    }

    /// The volume the text became, with its angle as the engine measures it when [angleFromVolume] is set.
    private func finishTransform(_ volume: ObjectPartId, _ moved: ObjectPartId?, angleFromVolume: Bool) async {
        var described: EmbossVolume?
        if let moved, angleFromVolume, case .success(let success) = await emboss.describe(moved) { described = success.volume }
        let measured = described
        view.update { state in
            guard var now = state.text, now.volume == volume else {
                state.text?.busy = false
                return
            }
            now.volume = moved ?? now.volume
            if let measured { now.style.angle = measured.style.angle }
            now.described = measured ?? now.described
            now.busy = false
            state.text = now
        }
    }

    /// GLGizmoSVG::m_keep_up and m_keep_ratio, kept from one opening to the next.
    @ObservationIgnored private var svgKeepUp = true
    @ObservationIgnored private var svgKeepRatio = true

    /// What the SVG document the picker gives next is for: a new SVG placed so, or another file of the open one.
    private enum SvgPick: Sendable {
        case create(Create)
        struct Create: Sendable {
            let placement: EmbossPlacement
            let type: VolumeType
        }

        case change(Change)
        struct Change: Sendable {
            let volume: ObjectPartId
        }
    }

    @ObservationIgnored private var svgPick: SvgPick?

    /// MenuFactory's "SVG" of "Add Primitive", "Add part", "Add negative part"
    /// or "Add modifier": the SVG goes over the copy at [copy] where [hit] says,
    /// beside it without a hit, or as an object at [bedPoint], once the picker
    /// gives its file (choose_svg_file()).
    public func chooseSvg(_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?) {
        let id = copy.flatMap { state.sceneCopies.getOrNull($0)?.id }
        svgPick = .create(SvgPick.Create(placement: id.map { placementOn($0, hit) } ?? EmbossPlacement.onBed(bedPoint), type: type))
    }

    /// The object list's "Add part" > "SVG", which the canvas places as without a position.
    public func chooseRequestedSvg(_ request: EmbossRequest.Add, _ hit: SurfaceHit?, _ bedPoint: Point2?) {
        requestEmboss.done()
        if request.kind != .svg { return }
        let mesh = request.mesh
        let placement = mesh.map { placementOn(PlateInstanceId(mesh: $0, instance: 0), hit) } ?? EmbossPlacement.onBed(bedPoint)
        svgPick = .create(SvgPick.Create(placement: placement, type: request.type))
    }

    /// "Change file" of the SVG window: the picker's file replaces the open SVG's.
    public func chooseSvgFile() {
        guard let open = view.value.svg else { return }
        svgPick = .change(SvgPick.Change(volume: open.volume))
    }

    /// The SVG document the picker gave, or none when it was cancelled.
    public func svgPicked(_ document: String?) {
        guard let pick = svgPick else { return }
        svgPick = nil
        guard let document else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            guard let file = await emboss.importSvg(ExternalDocumentReference(document)) else { return }
            switch pick {
            case .create(let create):
                if !state.canEditPlate { return }
                closeText()
                closeSvg()
                closeOtherTools()
                guard let created = await emboss.createSvg(create.placement, create.type, file) else { return }
                openSvg(created)
            case .change:
                let emboss = self.emboss
                svgOperation { open in await emboss.updateSvg(open.volume, open.depth, open.useSurface, file.path) }
            }
        }
    }

    /// "Edit SVG" of the menus.
    public func editSvg(_ volume: ObjectPartId) { openSvg(volume) }

    /// GLCanvas3D::on_mouse()'s double click on the volume drawn as the mesh
    /// [key] of the copy at [index]: while no tool is open but moving,
    /// rotating, scaling, the text's or the SVG's, a text is selected alone
    /// and the text tool opens on it, an SVG the SVG tool; the open one follows
    /// the selection itself.
    public func doubleTapVolume(_ index: Int, _ key: String) {
        let current = view.value
        let manipulating = current.gizmo == .move || current.gizmo == .rotate || current.gizmo == .scale
        var others = current
        others.gizmo = manipulating ? nil : current.gizmo
        others.text = nil
        others.svg = nil
        if current.assemblyView || others.gizmoOpen { return }
        guard let copy = state.sceneCopies.getOrNull(index) else { return }
        let plateObject = copy.plateObject
        let volume: Int
        if key == plateObject.mesh.value || key == copy.instance.inspection.mesh.value {
            volume = 0
        } else {
            guard let part = plateObject.parts.firstIndex(where: { $0.mesh.value == key }) else { return }
            volume = part + 1
        }
        let part = ObjectPartId(mesh: copy.id.mesh, index: volume)
        guard let kind = plate.value.embossKindOf(part) else { return }
        // m_selection.add_volumes(Selection::Volume, { hover_volume_id })
        selectAssemblyVolume(index, key)
        switch kind {
        case .text: if view.value.text == nil { openText(part) }
        case .svg: if view.value.svg == nil { openSvg(part) }
        }
    }

    /// GLGizmoSVG::set_volume_by_selection(): the window opens on the SVG [volume].
    private func openSvg(_ volume: ObjectPartId) {
        closeText()
        closeOtherTools()
        view.update { $0.svg = SvgMode(volume: volume, keepUp: svgKeepUp, keepRatio: svgKeepRatio) }
        viewModelScope.launch { @MainActor [weak self] in await self?.refreshSvg(volume, volume) }
    }

    /// The window closes (GLGizmoSVG::close()).
    public func closeSvg() {
        if view.value.svg == nil { return }
        view.update { $0.svg = nil }
    }

    /// The text and SVG tools close, as another gizmo opens; the measuring and brim ears tools too.
    private func closeEmbossTools() {
        closeText()
        closeSvg()
        closeMeasure()
        closeBrimEars()
    }

    /// What the engine tells of the SVG [volume] and its picture, for the window open on [open].
    private func refreshSvg(_ open: ObjectPartId, _ volume: ObjectPartId) async {
        var described: EmbossVolume?
        if case .success(let success) = await emboss.describe(volume) { described = success.volume }
        guard let described, described.kind == .svg else {
            view.update { if $0.svg?.volume == open { $0.svg = nil } }
            return
        }
        var preview: SvgPreview?
        if case .success(let success) = await emboss.previewSvg(volume, Self.svgPreviewSize) { preview = success.preview }
        let picture = preview
        view.update { state in
            guard var now = state.svg, now.volume == open else { return }
            now.volume = volume
            now.described = described
            now.preview = picture
            now.previewVersion = now.previewVersion + 1
            now.busy = false
            state.svg = now
        }
    }

    /// An edit of the open SVG by the engine; the window tells what the SVG became.
    private func svgOperation(_ edit: @escaping @MainActor @Sendable (SvgMode) async -> ObjectPartId?) {
        guard let open = view.value.svg else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            await textLock.withLock { @MainActor [self] in
                view.update { $0.svg?.busy = true }
                let edited = await edit(open) ?? open.volume
                await refreshSvg(open.volume, edited)
            }
        }
    }

    /// The SVG turned, moved, sized or mirrored as [transform] says.
    private func transformSvg(_ transform: EmbossTransform) {
        let plate = self.plate
        let emboss = self.emboss
        svgOperation { open in
            let instance = plate.value.selectedInstances.first { $0.mesh == open.volume.mesh }?.instance ?? 0
            return await emboss.transform(open.volume, instance, transform, "", TextStyle(name: "", fontPath: ""), reEmboss: false)
        }
    }

    /// draw_depth()
    public func setSvgDepth(_ depth: Double) {
        guard let open = view.value.svg else { return }
        let value = min(max(depth, Self.svgDepthMin), Self.svgDepthMax)
        if abs(value - open.depth) < 1e-4 { return }
        let emboss = self.emboss
        svgOperation { open in await emboss.updateSvg(open.volume, value, open.useSurface) }
    }

    /// draw_use_surface()
    public func setSvgUseSurface(_ use: Bool) {
        let emboss = self.emboss
        svgOperation { open in await emboss.updateSvg(open.volume, open.depth, use) }
    }

    /// draw_size(): the SVG [width] or [height] millimetres, the other with it
    /// while the ratio is locked; a change too small or too big is no change.
    public func setSvgSize(_ width: Double?, _ height: Double?) {
        guard let open = view.value.svg else { return }
        guard let described = open.described else { return }
        let scale: Vector3
        if let width, described.width > 0.0 {
            let ratio = width / described.width
            scale = open.keepRatio ? Vector3(x: ratio, y: ratio, z: 1.0) : Vector3(x: ratio, y: 1.0, z: 1.0)
        } else if let height, described.height > 0.0 {
            scale = Vector3(x: 1.0, y: height / described.height, z: 1.0)
        } else {
            return
        }
        if !isValidScaleRatio(width != nil ? scale.x : scale.y) { return }
        transformSvg(EmbossTransform(scale: scale))
    }

    /// The size's reset: the SVG unscaled again.
    public func resetSvgSize() {
        guard let described = view.value.svg?.described else { return }
        transformSvg(EmbossTransform(scale: Vector3(x: 1.0 / described.scaleWidth, y: 1.0 / described.scaleHeight, z: 1.0)))
    }

    /// The lock of the size: the ratio of width and height kept.
    public func setSvgKeepRatio(_ keep: Bool) {
        svgKeepRatio = keep
        view.update { $0.svg?.keepRatio = keep }
    }

    /// draw_distance(): the SVG [distance] millimetres from the surface; none moves it back onto it.
    public func moveSvg(_ distance: Double?) {
        guard let open = view.value.svg else { return }
        let move = (distance ?? 0.0) - (open.distance ?? 0.0)
        if move == 0.0 { return }
        transformSvg(EmbossTransform(move: move))
    }

    /// draw_rotation(): the SVG turned to [degrees] clockwise.
    public func rotateSvg(_ degrees: Double) {
        guard let open = view.value.svg else { return }
        var angle = -(degrees * (Double.pi / 180))
        angle = atan2(sin(angle), cos(angle))
        let turn = angle - (open.angle ?? 0.0)
        if abs(turn) < Self.angleEpsilon { return }
        transformSvg(EmbossTransform(rotate: turn))
    }

    /// The rotation ring let go (on_stop_dragging()): the SVG turned by [turn] radians about its own Z axis, after "SVG rotate".
    public func turnSvg(_ turn: Double) {
        if view.value.svg == nil || abs(turn) < Self.angleEpsilon { return }
        transformSvg(EmbossTransform(rotate: turn))
    }

    /// The rotation's reset.
    public func resetSvgRotation() {
        guard let angle = view.value.svg?.angle else { return }
        transformSvg(EmbossTransform(rotate: -angle))
    }

    /// The lock beside Rotation: the SVG's up kept as it is dragged and faced to the camera.
    public func setSvgKeepUp(_ keep: Bool) {
        svgKeepUp = keep
        view.update { $0.svg?.keepUp = keep }
    }

    /// draw_mirroring()
    public func mirrorSvg(_ axis: Axis) { transformSvg(EmbossTransform(mirror: axis)) }

    /// draw_face_the_camera() with the camera at [eye].
    public func faceSvgToCamera(_ eye: CameraEye?) {
        guard let camera = eye else { return }
        transformSvg(EmbossTransform(cameraPosition: camera.position, cameraForward: camera.forward, perspective: camera.perspective, keepUp: svgKeepUp))
    }

    /// SurfaceDrag let go: the SVG takes [placement] in its object, embossed anew on the surface.
    public func dragSvg(_ placement: Transform3) {
        let emboss = self.emboss
        svgOperation { open in await emboss.updateSvg(open.volume, open.depth, open.useSurface, placement: placement) }
    }

    /// draw_model_type(): Join, Cut or Modifier; the last solid part keeps its type.
    public func setSvgType(_ type: VolumeType) {
        guard let open = view.value.svg else { return }
        if open.onlyPart || open.described?.type == type { return }
        let emboss = self.emboss
        svgOperation { open in await emboss.changeSvgType(open.volume, type, open.depth, open.useSurface) }
    }

    /// The reload button: the SVG from its file anew, or its path forgotten when the file is gone.
    public func reloadSvg() {
        guard let path = view.value.svg?.preview?.svgPath, !path.isEmpty else { return }
        if FileManager.default.fileExists(atPath: path) {
            let emboss = self.emboss
            svgOperation { open in await emboss.updateSvg(open.volume, open.depth, open.useSurface, ModelPath(path)) }
        } else {
            forgetSvgPath()
        }
    }

    /// "Forget the file path"
    public func forgetSvgPath() {
        let emboss = self.emboss
        svgOperation { open in await emboss.editSvgFile(open.volume, .forgetPath) }
    }

    /// "Bake": the SVG becomes a part of no SVG, and the window closes.
    public func bakeSvg() {
        guard let open = view.value.svg else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            await textLock.withLock { @MainActor [self] in
                view.update { $0.svg?.busy = true }
                _ = await emboss.editSvgFile(open.volume, .bake)
                closeSvg()
            }
        }
    }

    /// The name "Save as" offers: the file's name, ".svg" after it.
    public func svgSaveName() -> String? { view.value.svg?.described.map { "\($0.svgName).svg" } }

    /// "Save as" into the [document] the user created.
    public func saveSvgAs(_ document: String) {
        guard let name = svgSaveName() else { return }
        let emboss = self.emboss
        svgOperation { open in await emboss.saveSvgAs(open.volume, name, ExternalDocumentReference(document)) }
    }

    /// "Collection" of a font file of several faces: the face at [index].
    public func setTextCollection(_ index: Int) {
        editText { mode in
            var mode = mode
            mode.style.collectionNumber = index > 0 ? index : nil
            return mode
        }
    }

    /// Reset (reset_to_default_style()): the first stored style.
    public func resetTextStyle() { selectTextStyle(0) }

    /// draw_style_save_button() and draw_style_add_button() of a temporary
    /// style (store_styles_to_app_config()): the stored style takes the
    /// window's, or it joins the list under a name of its own; then the
    /// styles are kept.
    public func saveTextStyle() {
        guard let open = view.value.text else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            guard let list = styleList else { return }
            let index = styleIndex
            var current = open.style
            var styles = list.styles
            if let index, styles.indices.contains(index) {
                // update stored item
                styles[index] = current
            } else {
                // add new into stored list
                current.name = makeUniqueName(styles, current.name)
                styleIndex = styles.count
                styles.append(current)
            }
            var saved = list
            saved.styles = styles
            styleList = saved
            await storeStyles()
            let style = current
            let shownStyles = styles
            let styleIndex = self.styleIndex
            view.update {
                $0.text?.style = style
                $0.text?.styles = shownStyles
                $0.text?.styleIndex = styleIndex
            }
        }
    }

    /// draw_style_save_as_popup(): the window's style joins the list as [name]
    /// (add_style()) and the styles are kept; the text takes the name, which
    /// the popup edits in the volume's text configuration.
    public func addTextStyle(_ name: String) {
        guard let open = view.value.text else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            guard let list = styleList else { return }
            var current = open.style
            current.name = makeUniqueName(list.styles, name)
            styleIndex = list.styles.count
            var added = list
            added.styles = list.styles + [current]
            styleList = added
            await storeStyles()
            let style = current
            let styles = styleList?.styles ?? []
            let styleIndex = self.styleIndex
            editText { mode in
                var mode = mode
                mode.style = style
                mode.styles = styles
                mode.styleIndex = styleIndex
                return mode
            }
        }
    }

    /// draw_style_rename_popup(): the stored style and every text of the
    /// plate in it take [name], and the styles are kept.
    public func renameTextStyle(_ name: String) {
        if view.value.text == nil { return }
        guard let index = styleIndex else { return }
        guard let old = styleList?.styles.getOrNull(index)?.name else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            await textLock.withLock { @MainActor [self] in
                view.update { $0.text?.busy = true }
                let renamed = await textStyles.renameInVolumes(old, name)
                styleList = styleList.map { list in
                    var renamedList = list
                    renamedList.styles = list.styles.enumerated().map { at, style in
                        if at != index { return style }
                        var style = style
                        style.name = name
                        return style
                    }
                    return renamedList
                }
                await storeStyles()
                let styles = styleList?.styles ?? []
                view.update { state in
                    guard var now = state.text else { return }
                    now.volume = renamed[now.volume.mesh].map { mesh in ObjectPartId(mesh: mesh, index: now.volume.index) } ?? now.volume
                    now.style.name = name
                    now.styles = styles
                    now.busy = false
                    state.text = now
                }
            }
        }
    }

    /// draw_delete_style_button(): the style beside the tool's must load, or it
    /// goes and the next one is tried; then the question, or the message that
    /// the last style can't go.
    public func askDeleteTextStyle() {
        if view.value.text == nil { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            var changed = false
            var notice: TextNotice?
            var asked: String?
            while true {
                guard let list = styleList else { break }
                // NOTE: can't use previous loaded activ index -> erase could change index
                guard let active = styleIndex else { break }
                let next = active > 0 ? active - 1 : active + 1
                if next >= list.styles.count {
                    notice = .lastStyle
                    break
                }
                // clean unactivable styles
                if !(await textStyles.canLoad(list.styles[next])) {
                    eraseStyle(next)
                    changed = true
                    continue
                }
                asked = list.styles[active].name
                break
            }
            if changed { await storeStyles() }
            let styles = styleList?.styles ?? []
            let styleIndex = self.styleIndex
            let shownNotice = notice
            let deleting = asked
            view.update {
                $0.text?.styles = styles
                $0.text?.styleIndex = styleIndex
                $0.text?.notice = shownNotice
                $0.text?.deleting = deleting
            }
        }
    }

    /// The answer to draw_delete_style_button()'s question: Yes erases the style, and the text takes the one beside it.
    public func deleteTextStyle(_ confirmed: Bool) {
        view.update { $0.text?.deleting = nil }
        if !confirmed { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            guard let active = styleIndex else { return }
            let next = active > 0 ? active - 1 : active + 1
            guard let style = await loadStyle(next) else { return }
            // delete style
            eraseStyle(active)
            await storeStyles()
            let styles = styleList?.styles ?? []
            let styleIndex = self.styleIndex
            editText { mode in
                var mode = mode
                mode.unknownFont = false
                mode.style = style
                mode.styles = styles
                mode.styleIndex = styleIndex
                return mode
            }
        }
    }

    /// The window's message box closes.
    public func dismissTextNotice() { view.update { $0.text?.notice = nil } }

    /// StyleManager::swap(), as dragging a style of the list over its
    /// neighbour does; the order is kept when the tool closes.
    public func swapTextStyles(_ first: Int, _ second: Int) {
        guard let list = styleList else { return }
        if !list.styles.indices.contains(first) || !list.styles.indices.contains(second) { return }
        var styles = list.styles
        styles[first] = list.styles[second]
        styles[second] = list.styles[first]
        var swapped = list
        swapped.styles = styles
        styleList = swapped
        // fix selected index
        styleIndex = switch styleIndex {
        case first: second
        case second: first
        default: styleIndex
        }
        let styleIndex = self.styleIndex
        view.update {
            $0.text?.styles = styles
            $0.text?.styleIndex = styleIndex
        }
    }

    /// "Advanced" opens or closes.
    public func setTextAdvanced(_ open: Bool) { view.update { $0.text?.advanced = open } }

    /// draw_model_type(): Join, Cut or Modifier; the last solid part keeps its type.
    public func setTextType(_ type: VolumeType) {
        guard let open = view.value.text else { return }
        if open.onlyPart || open.described?.type == type { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            view.update { $0.text?.busy = true }
            let changed = await emboss.changeType(open.volume, type, open.text, open.style)
            view.update { state in
                guard var now = state.text else { return }
                now.volume = changed ?? now.volume
                if changed != nil { now.described?.type = type }
                now.busy = false
                state.text = now
            }
        }
    }

    private func editText(_ change: (TextMode) -> TextMode) {
        guard let open = view.value.text else { return }
        let changed = change(open)
        view.update { $0.text = changed }
        textEdits.yield(changed)
    }

    @discardableResult
    private func loadFamilies() async -> [TextFontFamily] {
        if !fontFamilies.isEmpty { return fontFamilies }
        let families = await textFonts.families()
        fontFamilies = families
        return families
    }

    /// StyleManager::init(), once: the styles, and the active one the tool's.
    private func ensureStyles() async -> TextStyleList? {
        if let styleList { return styleList }
        await loadFamilies()
        guard let list = await textStyles.`init`(styleNames) else { return nil }
        styleList = list
        styleIndex = list.lastIndex
        return list
    }

    /// StyleManager::load_style(index): the stored style, the tool's and the last loaded; null when its font does not load.
    private func loadStyle(_ index: Int) async -> TextStyle? {
        guard let list = styleList else { return nil }
        guard let style = list.styles.getOrNull(index) else { return nil }
        if !(await textStyles.canLoad(style)) { return nil }
        styleIndex = index
        var loaded = list
        loaded.lastIndex = index
        styleList = loaded
        return style
    }

    /// StyleManager::discard_style_changes(): the stored style the tool's
    /// came from, or else the last loaded; when it does not load, the first
    /// style that does (load_valid_style()).
    private func discardStyleChanges() async -> TextStyle? {
        guard let list = await ensureStyles() else { return nil }
        let index = styleIndex
        let loaded: TextStyle?
        if let index {
            loaded = await loadStyle(index)
        } else {
            loaded = await loadStyle(list.lastIndex)
        }
        if let loaded { return loaded }
        // try to save situation by load some font
        guard let valid = await textStyles.loadValidStyle(list.styles, styleNames) else { return nil }
        styleList = valid
        styleIndex = valid.lastIndex
        return valid.styles[valid.lastIndex]
    }

    /// StyleManager::erase(): the style leaves the list; the tool's index follows, or goes with it.
    private func eraseStyle(_ index: Int) {
        guard let list = styleList else { return }
        if !list.styles.indices.contains(index) { return }
        // fix selected index
        styleIndex = styleIndex.flatMap { at in
            if index < at { return at - 1 }
            if index == at { return nil }
            return at
        }
        var erased = list
        erased.styles = list.styles.enumerated().filter { $0.offset != index }.map { $0.element }
        styleList = erased
    }

    /// store_styles_to_app_config(false): the styles and the active one's index, the tool's or else the last loaded.
    private func storeStyles() async {
        guard let list = styleList else { return }
        _ = await textStyles.store(list.styles, styleIndex ?? list.lastIndex)
    }

    /// The text tool and the other tools of the canvas close each other, as GLGizmosManager opens one gizmo.
    private func closeOtherTools() {
        closeCut()
        closePainting()
        closeMeasure()
        closeBrimEars()
        closeMeshBoolean()
        openSimplify.close()
        editLayerHeights.enable(false)
        view.update {
            $0.gizmo = nil
            $0.arrangeOptionsOpen = false
        }
    }

    /// The toolbar's Measure (GLGizmoMeasure): the tool opens on the selected
    /// volumes, the other tools of the canvas closing first, or closes.
    public func toggleMeasure() {
        let open = view.value.measure
        if let open, open.assembly == nil { return closeMeasure() }
        if !state.canMeasure { return }
        openMeasure(MeasureMode())
    }

    /// The toolbar's Assemble (GLGizmoAssembly): the measuring tool's
    /// selections in face to face mode, which assemble the selected volumes;
    /// it opens on two volumes or more, or closes.
    public func toggleAssembly() {
        let open = view.value.measure
        if open?.assembly != nil { return closeMeasure() }
        if !state.canAssemble { return }
        // The gizmo's m_assembly_mode and m_flip_volume_2 are as it was left.
        openMeasure(MeasureMode(assembly: assemblyMode, flipVolume2: assemblyFlip))
    }

    /// One of the two tools opens, the other tools of the canvas closing; the
    /// other of the two starts over. Each takes its entering and leaving
    /// snapshots (GLGizmosManager::activate_gizmo()).
    private func openMeasure(_ mode: MeasureMode) {
        let switching = view.value.measure != nil
        if !switching {
            closeOtherTools()
            closeEmbossTools()
        } else {
            measureFeatures.leave()
        }
        view.update { $0.measure = mode }
        measureFeatures.enter()
        if switching { measureCommands.trySend(.reset(MeasureCommand.Reset(reset: .all))) }
    }

    /// "Mode" (switch_to_mode()): face to face or point to point, the selections starting over.
    public func setAssemblyMode(_ mode: AssemblyMode) {
        guard let open = view.value.measure else { return }
        if open.assembly == nil || open.assembly == mode { return }
        assemblyMode = mode
        view.update { state in
            guard var measure = state.measure else { return }
            measure.assembly = mode
            measure.pointSelection = false
            state.measure = measure
        }
        measureCommands.trySend(.reset(MeasureCommand.Reset(reset: .all)))
    }

    /// The assembly tool's buttons and boxes: [action] on the second volume with its [values].
    public func assemble(_ action: AssemblyAction, _ values: [Double] = []) {
        if view.value.measure?.assembly != nil { measureCommands.trySend(.assemble(MeasureCommand.Assemble(action: action, values: values))) }
    }

    /// "Flip by Face 2": the box changes, and the second volume turns over (set_to_reverse_rotation()).
    public func flipByFace2() {
        guard let open = view.value.measure, open.assembly != nil else { return }
        assemblyFlip = !open.flipVolume2
        view.update { $0.measure?.flipVolume2 = !open.flipVolume2 }
        assemble(.reverseRotation, [1.0])
    }

    /// The toolbar's "Assembly View" (Plater::select_view_3D("Assemble")): the
    /// assembly view shows in the 3D view's place with the selection, the tools
    /// of the 3D view closing, as they are reset once it shows again.
    public func openAssemblyView() {
        if view.value.assemblyView || !state.canOpenAssemblyView { return }
        closeCanvasTools()
        view.update { $0.assemblyView = true }
    }

    /// "Return" (_render_return_toolbar()): the 3D view shows again, every tool
    /// reset (reset_all_states()), and the section with the clipper the view
    /// releases.
    public func returnFromAssemblyView() {
        if !view.value.assemblyView { return }
        closeCanvasTools()
        sectionPlane = nil
        view.update {
            $0.assemblyView = false
            $0.assemblySection = nil
        }
    }

    /// "Explosion Ratio" (bbl_slider_float_style("##ratio_slider", ..., 1.0f, 3.0f)); the section's cut follows the volumes.
    public func setExplosionRatio(_ ratio: Double) {
        let clamped = min(max(ratio, Self.minExplosionRatio), Self.maxExplosionRatio)
        view.update { $0.explosionRatio = clamped }
    }

    /// The plane the 3D view puts the assembly view's section at, which the engine cuts the spread volumes at.
    public func setSectionPlane(_ normal: Vector3, _ offset: Double) {
        sectionPlane = Pair(normal, offset)
        sectionPlanes.yield(Pair(normal, offset))
    }

    /// The assembly view's "Hide" or "Show" (Plater::set_selected_visible()):
    /// the selected copies are drawn faint, or as they are again; a snapshot
    /// marks it.
    public func setAssemblyVisible(_ visible: Bool) {
        let selected = plate.value.selectedInstances
        if selected.isEmpty || !view.value.assemblyView { return }
        takeSnapshot()
        view.update { $0.assemblyHidden = visible ? $0.assemblyHidden.subtracting(selected) : $0.assemblyHidden.union(selected) }
    }

    /// The assembly view's filament buttons (Plater::fill_color()): the selection prints with [filament].
    public func fillColor(_ filament: Int) {
        if view.value.assemblyView { setExtruder.selected(filament) }
    }

    /// GLGizmosManager::reset_all_states() of the canvas the view leaves; the
    /// variable layer height is the 3D view's and no gizmo, and stays.
    private func closeCanvasTools() {
        closeCut()
        closePainting()
        closeEmbossTools()
        openSimplify.close()
        view.update {
            $0.gizmo = nil
            $0.arrangeOptionsOpen = false
        }
    }

    /// "Done" (reset_all_gizmos()): the tool closes, its steps one step of Undo
    /// (reduce_noisy_snapshots()), and the engine lets the volumes go.
    public func closeMeasure() {
        if view.value.measure == nil { return }
        view.update { $0.measure = nil }
        measureFeatures.leave()
    }

    /// What a finger does on the 3D view while the tool is open.
    public func measureTouch(_ touch: MeasureTouch) {
        if view.value.measure != nil { measureCommands.trySend(.touch(MeasureCommand.Touch(touch: touch))) }
    }

    /// The window's reset buttons (reset_feature1(), reset_feature2()), and Delete's "Restart selection" (reset_all_feature()).
    public func resetMeasure(_ reset: MeasureReset) {
        if view.value.measure != nil { measureCommands.trySend(.reset(MeasureCommand.Reset(reset: reset))) }
    }

    /// Esc (gizmo_event(SLAGizmoEventType::Escape)): the second selection
    /// goes, or else the first; with none, the tool closes.
    public func escapeMeasure() {
        guard let mode = view.value.measure else { return }
        if mode.measurement.first == nil {
            closeMeasure()
        } else if mode.measurement.second != nil {
            resetMeasure(.second)
        } else {
            resetMeasure(.first)
        }
    }

    /// The distance label's "Edit to scale": the box asks for the distance it read, [distance] millimetres.
    public func editMeasureDistance(_ distance: Double) {
        view.update { $0.measure?.editingDistance = distance }
    }

    /// The box's Cancel.
    public func cancelMeasureScale() {
        view.update { $0.measure?.editingDistance = nil }
    }

    /// "Scale all" (perform_scale()): the selection scaled so the distance
    /// reads [value] where it read [current], both in the label's units; the
    /// same value, or none above zero, scales nothing.
    public func scaleMeasure(_ value: Double, _ current: Double) {
        cancelMeasureScale()
        if value == current || value <= 0.0 || current <= 0.0 { return }
        if view.value.measure != nil { measureCommands.trySend(.scale(MeasureCommand.Scale(ratio: value / current))) }
    }

    /// Shift held or let go: a finger selects points on the features (EMode::PointSelection), or the features.
    public func setMeasurePointSelection(_ on: Bool) {
        view.update { $0.measure?.pointSelection = on }
    }

    /// The selections and what they measure; nothing is under the finger once it let go.
    private func showMeasurement(_ measurement: CoreModel.Measurement) {
        view.update { state in
            guard var measure = state.measure else { return }
            measure.measurement = measurement
            measure.hover = nil
            state.measure = measure
        }
    }

    /// What the finger is on. A plane the engine told before comes without its
    /// triangles, which the tool still has from the hover, the selection or
    /// the measurement that told it.
    private func showMeasureHover(_ hover: MeasureHover) {
        view.update { state in
            guard var mode = state.measure else { return }
            let feature = hover.feature
            let shown: MeasureHover
            if hover.unchanged, let feature, feature.planeMesh == nil {
                let candidates = [
                    mode.hover?.feature,
                    mode.measurement.hovered,
                    mode.measurement.first?.feature,
                    mode.measurement.first?.source,
                    mode.measurement.second?.feature,
                    mode.measurement.second?.source,
                ].compactMap { $0 }
                let known = candidates.first { $0.planeMesh != nil && $0.sameAs(feature) }
                var withMesh = feature
                withMesh.planeMesh = known?.planeMesh
                var withFeature = hover
                withFeature.feature = withMesh
                shown = withFeature
            } else {
                shown = hover
            }
            mode.hover = shown
            state.measure = mode
        }
    }

    /// The toolbar's "Mesh Boolean" (GLGizmoMeshBoolean): the tool opens on the
    /// selected copy, picking the source first (on_set_state()), the other
    /// tools of the canvas closing first, or closes.
    public func toggleMeshBoolean() {
        if view.value.meshBoolean != nil { return closeMeshBoolean() }
        if !state.canMeshBoolean { return }
        let selected = plate.value.selectedInstances
        guard selected.count == 1, let copy = selected.first else { return }
        closeOtherTools()
        closeEmbossTools()
        view.update { $0.meshBoolean = MeshBooleanMode(copy: copy) }
    }

    /// GLGizmosManager::load() of the mesh boolean tool: open with the snapshot's picks, or closed.
    private func restoreMeshBoolean(_ picks: MeshBooleanPicks?) {
        guard let picks else {
            if view.value.meshBoolean != nil { closeMeshBoolean() }
            return
        }
        if view.value.meshBoolean == nil {
            closeOtherTools()
            closeEmbossTools()
        }
        view.update {
            $0.meshBoolean = MeshBooleanMode(
                copy: picks.copy,
                operation: picks.operation,
                selectingTool: picks.selectingTool,
                source: picks.source,
                tool: picks.tool
            )
            $0.meshBooleanDeleteDifference = picks.deleteDifference
            $0.meshBooleanDeleteIntersection = picks.deleteIntersection
        }
    }

    /// "Done": the tool closes, and with it its warning (close_plater_warning_notification()).
    public func closeMeshBoolean() {
        if view.value.meshBoolean == nil { return }
        view.update { $0.meshBoolean = nil }
        if plate.value.problem?.kind == .meshBooleanFailed { dismissPlateProblem() }
    }

    /// gizmo_event(): the volume a finger picked becomes the source, after
    /// which the tool is picked, or the tool; one volume is not both
    /// (set_src_volume(), set_tool_volume()).
    public func pickMeshBooleanVolume(_ key: String) {
        guard let mode = view.value.meshBoolean else { return }
        guard let target = plate.value.objects.first(where: { $0.mesh == mode.copy.mesh }) else { return }
        let index: Int
        if target.mesh.value == key {
            index = 0
        } else {
            guard let part = target.parts.firstIndex(where: { $0.mesh.value == key }) else { return }
            index = part + 1
        }
        view.update { state in
            guard var open = state.meshBoolean else { return }
            if open.selectingTool {
                open.source = open.source == index ? nil : open.source
                open.tool = index
            } else {
                open.tool = open.tool == index ? nil : open.tool
                open.source = index
                open.selectingTool = true
            }
            state.meshBoolean = open
        }
    }

    public func setMeshBooleanOperation(_ operation: MeshBooleanOperation) {
        view.update { $0.meshBoolean?.operation = operation }
    }

    /// The "Select" of the source's row or of the tool's.
    public func selectMeshBooleanTool(_ tool: Bool) { view.update { $0.meshBoolean?.selectingTool = tool } }

    /// The "×" beside the source or the tool (VolumeInfo::reset()).
    public func clearMeshBooleanVolume(_ tool: Bool) {
        view.update { state in
            if tool { state.meshBoolean?.tool = nil } else { state.meshBoolean?.source = nil }
        }
    }

    public func setMeshBooleanDeleteInput(_ delete: Bool) {
        view.update { state in
            switch state.meshBoolean?.operation {
            case .difference?: state.meshBooleanDeleteDifference = delete
            case .intersection?: state.meshBooleanDeleteIntersection = delete
            default: break
            }
        }
    }

    /// The operation's button. Once the volumes changed the list selects the
    /// new one, which leaves no whole copy selected, and the tool closes
    /// (GLGizmosManager::refresh_on_off_state()).
    public func applyMeshBoolean() {
        guard let mode = state.meshBoolean else { return }
        guard let source = mode.source else { return }
        guard let tool = mode.tool else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            if await meshBooleans(mode.copy, source, tool, mode.operation, deleteInput: mode.deleteInput).value {
                view.update { $0.meshBoolean = nil }
            }
        }
    }

    /// The toolbar's "Brim Ears" (GLGizmoBrimEars): the tool opens on the
    /// selected copy, the other tools of the canvas closing first, or closes.
    public func toggleBrimEars() {
        if view.value.brimEars != nil { return closeBrimEars() }
        guard let copy = brimEarsTool.copyOf(plate.value), state.canEditBrimEars else { return }
        closeOtherTools()
        closeEmbossTools()
        // The gizmo's brim ear radius, max angle and detection radius are as it was left.
        let left = brimEarsLeft
        view.update {
            $0.brimEars = BrimEarsMode(
                copy: copy,
                headRadius: left?.headRadius,
                maxAngle: left?.maxAngle ?? BrimEarsMode.maxAngle,
                detectionRadius: left?.detectionRadius ?? BrimEarsMode.detectionRadius
            )
        }
        brimEarsTool.enter()
    }

    /// "Done" (reset_all_gizmos()): the tool closes; the object keeps its ears
    /// as one step of Undo, and the section goes (ObjectClipper::on_release()).
    public func closeBrimEars() {
        guard let open = view.value.brimEars else { return }
        brimEarsLeft = open
        paintingSectionJob?.cancel()
        paintingSection.clear()
        view.update { $0.brimEars = nil }
        brimEarsTool.leave()
    }

    /// The 3D view placed the section's level plane: presses pass by what it clips, and the engine cuts the copy there.
    private func setBrimEarsSectionPlane(_ plane: ClippingPlane) {
        updateBrimEars { $0.sectionPlane = plane }
        paintingSectionJob?.cancel()
        guard let mode = view.value.brimEars else { return }
        if sectionRatio() <= 0.0 {
            paintingSection.clear()
            updateBrimEars { $0.section = nil }
            return
        }
        paintingSectionJob = viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            let cut = await paintingSection.section(mode.copy, plane)
            if Task.isCancelled { return }
            view.update { state in
                if state.brimEars?.sectionPlane == plane { state.brimEars?.section = cut }
            }
        }
    }

    /// What a finger does on the 3D view while the tool is open.
    public func brimEarsTouch(_ touch: BrimEarsTouch) {
        if view.value.brimEars != nil { brimEarsTouches.trySend(touch) }
    }

    /// "Brim ear radius" let go (apply_radius_change()): new ears take it, and
    /// the selected ears too, after the snapshot "Change brim ear radius".
    public func setBrimEarRadius(_ radius: Double) {
        guard let mode = view.value.brimEars else { return }
        view.update { $0.brimEars?.headRadius = radius }
        if mode.selected.isEmpty { return }
        guard let points = Self.brimEarsOf(plate.value, mode) else { return }
        brimEarsTool.commit(
            mode.copy.mesh,
            points.enumerated().map { index, point in
                if !mode.selected.contains(index) { return point }
                var resized = point
                resized.radius = radius
                return resized
            }
        )
    }

    /// The brim ear radius's box (BBLDragFloat): the radius new ears take, the selected ones keeping theirs.
    public func typeBrimEarRadius(_ radius: Double) {
        view.update { $0.brimEars?.headRadius = radius }
    }

    public func setBrimEarMaxAngle(_ angle: Double) {
        view.update { $0.brimEars?.maxAngle = angle }
    }

    public func setBrimEarDetectionRadius(_ radius: Double) {
        view.update { $0.brimEars?.detectionRadius = radius }
    }

    /// "Auto-generate" (auto_generate()): ears along the first layer's corners, after the snapshot "Auto generate brim ear".
    public func generateBrimEars() {
        guard let mode = view.value.brimEars else { return }
        guard let radius = mode.headRadius else { return }
        guard let points = Self.brimEarsOf(plate.value, mode) else { return }
        let brimEarsTool = self.brimEarsTool
        viewModelScope.launch {
            brimEarsTool.commit(mode.copy.mesh, await brimEarsTool.generate(points, mode.maxAngle, mode.detectionRadius, radius))
        }
    }

    /// "Remove" > "Selected" (delete_selected_points()), after the snapshot "Delete brim ear".
    public func removeSelectedBrimEars() {
        guard let mode = view.value.brimEars else { return }
        guard let points = Self.brimEarsOf(plate.value, mode) else { return }
        brimEarsTool.commit(mode.copy.mesh, points.enumerated().filter { !mode.selected.contains($0.offset) }.map { $0.element })
        view.update { $0.brimEars?.selected = [] }
    }

    /// "Remove" > "All": every ear selected and removed.
    public func removeAllBrimEars() {
        guard let mode = view.value.brimEars else { return }
        brimEarsTool.commit(mode.copy.mesh, [])
        view.update { $0.brimEars?.selected = [] }
    }

    /// The warning's link: the object's brim becomes "painted".
    public func setPaintedBrim() {
        if let mode = view.value.brimEars { enablePaintedBrim(mode.copy.mesh) }
    }

    /// The ears the tool works on: the dragged ones, or the object's.
    private nonisolated static func brimEarsOf(_ state: PlateState, _ mode: BrimEarsMode) -> [BrimPoint]? {
        mode.draft ?? state.objects.first { $0.mesh == mode.copy.mesh }?.brimPoints
    }

    private func updateBrimEars(_ change: (inout BrimEarsMode) -> Void) {
        view.update { state in
            guard var mode = state.brimEars else { return }
            change(&mode)
            state.brimEars = mode
        }
    }

    /// gizmo_event() and the grabbers' dragging, for a finger on the 3D view.
    private func handleBrimEarsTouch(_ touch: BrimEarsTouch) async {
        guard let mode = view.value.brimEars else { return }
        guard let points = Self.brimEarsOf(plate.value, mode) else { return }
        switch touch {
        // Moving: the ear the mouse would place, on the copy under it.
        case .explore(let explore):
            let hit = await brimEarsTool.hit(explore.origin, explore.direction, mode.clipping(sectionRatio()))
            updateBrimEars { $0.hover = hit?.position }
        case .leave:
            updateBrimEars { $0.hover = nil }
        case .place(let place):
            updateBrimEars { $0.hover = nil }
            // If there is some selection, don't add new point and deselect everything instead.
            if !mode.selected.isEmpty { return updateBrimEars { $0.selected = [] } }
            guard let radius = mode.headRadius else { return }
            guard let hit = await brimEarsTool.hit(place.origin, place.direction, mode.clipping(sectionRatio())) else { return }
            let ear = BrimPoint(position: hit.ear, radius: radius)
            // add_point_to_cache(): an ear there already is is not added again.
            if !points.contains(ear) { brimEarsTool.commit(mode.copy.mesh, points + [ear]) }
        case .select(let select):
            if let ear = points.getOrNull(select.index) {
                updateBrimEars {
                    $0.selected = [select.index]
                    $0.headRadius = ear.radius
                    $0.held = nil
                }
            }
        case .drag(let drag):
            guard let ear = points.getOrNull(drag.index) else { return }
            // on_start_dragging() selects the ear alone; on_dragging() moves it in X and Y to the copy under the finger.
            let hit = await brimEarsTool.hit(drag.origin, drag.direction, mode.clipping(sectionRatio()))
            let moved = hit.map { hit in
                var moved = ear
                moved.position = Vector3(x: hit.position.x, y: hit.position.y, z: ear.position.z)
                return moved
            } ?? ear
            updateBrimEars {
                $0.draft = points.enumerated().map { index, point in index == drag.index ? moved : point }
                $0.selected = [drag.index]
                $0.headRadius = ear.radius
                $0.held = drag.index
            }
        case .dropped:
            updateBrimEars {
                $0.draft = nil
                $0.held = nil
            }
            // on_stop_dragging(): the snapshot "Move support point" when the ear moved.
            if let draft = mode.draft { brimEarsTool.commit(mode.copy.mesh, draft) }
        case .delete(let delete):
            if !points.indices.contains(delete.index) { return }
            brimEarsTool.commit(mode.copy.mesh, points.enumerated().filter { $0.offset != delete.index }.map { $0.element })
            updateBrimEars {
                $0.selected = []
                $0.held = nil
            }
        }
    }

    /// The toolbar's "Variable layer height": the bar opens on the selected object, or closes.
    public func toggleLayerEditing() {
        if plate.value.layerEditing { return editLayerHeights.enable(false) }
        if !state.canEditLayers { return }
        editLayerHeights.enable(true)
    }

    /// The window's Done: the bar closes.
    public func closeLayerEditing() { editLayerHeights.enable(false) }

    /// The object list's variable layer height mark: the bar opens on that object.
    public func editLayersOf(_ mesh: ScenePath) { editLayerHeights.enableFor(mesh) }

    /// A finger on the bar at [z] (GLCanvas3D::_perform_layer_editing_action()):
    /// the band around it changes as the window's action says, again every
    /// 100 ms while the finger stays (on_timer()) and at once where it slides,
    /// and the object takes the profile once it lets go (accept_changes()).
    public func pressLayerBar(_ z: Double) {
        if state.layerEditing?.editing == nil { return }
        layerPress.update { $0 = z }
        view.update { $0.layerCursor = z }
        // Kotlin's layerPresses?.isActive: the job clears it as it ends.
        if layerPresses != nil { return }
        let layerPress = self.layerPress
        let editLayerHeights = self.editLayerHeights
        layerPresses = viewModelScope.launch { @MainActor [weak self] in
            defer { self?.layerPresses = nil }
            while layerPress.value != nil {
                while true {
                    guard let at = layerPress.value else { break }
                    guard let mode = self?.state.layerEditing else { break }
                    let outcome = await editLayerHeights.edit(mode.tools.action, at, PrepareViewModel.layerEditStrength, mode.tools.bandWidth)
                    if Task.isCancelled { return }
                    if case .success(let success) = outcome { self?.showLayers(mode.mesh, success.editing) }
                    _ = await withTimeoutOrNull(.milliseconds(PrepareViewModel.layerEditIntervalMillis)) {
                        try await layerPress.first { $0 != at }
                    }
                    if Task.isCancelled { return }
                }
                guard let mesh = self?.state.layerEditing?.mesh else { break }
                let accepted = await editLayerHeights.accept()
                if Task.isCancelled { return }
                if case .success(let success) = accepted {
                    editLayerHeights.commit(mesh, success.editing.profile)
                    self?.showLayers(mesh, success.editing)
                }
            }
        }
    }

    /// The finger slides along the bar.
    public func moveLayerBar(_ z: Double) {
        if layerPress.value == nil { return }
        layerPress.update { $0 = z }
        view.update { $0.layerCursor = z }
    }

    /// The finger lets go of the bar.
    public func releaseLayerBar() {
        layerPress.update { $0 = nil }
        view.update { $0.layerCursor = nil }
    }

    /// What a press on the bar does.
    public func setLayerEditAction(_ action: LayerHeightEdit) { updateLayerTools { $0.action = action } }

    /// The band a press edits: the mouse wheel over the bar, between 1.5 and 10 mm.
    public func setLayerBandWidth(_ width: Double) {
        updateLayerTools { $0.bandWidth = min(max(width, LayerEditingTools.minBandWidth), LayerEditingTools.maxBandWidth) }
    }

    public func setAdaptiveQuality(_ quality: Double) { updateLayerTools { $0.adaptiveQuality = min(max(quality, 0.0), 1.0) } }

    public func setSmoothRadius(_ radius: Int) {
        updateLayerTools { $0.smoothRadius = min(max(radius, LayerEditingTools.minSmoothRadius), LayerEditingTools.maxSmoothRadius) }
    }

    public func setKeepMin(_ keepMin: Bool) { updateLayerTools { $0.keepMin = keepMin } }

    /// Adaptive: the profile the object's shape asks for at the window's quality (GLCanvas3D::adaptive_layer_height_profile()).
    public func adaptiveLayers() {
        let editLayerHeights = self.editLayerHeights
        changeLayers { mode in await editLayerHeights.adaptive(mode.tools.adaptiveQuality) }
    }

    /// Smooth (GLCanvas3D::smooth_layer_height_profile()).
    public func smoothLayers() {
        let editLayerHeights = self.editLayerHeights
        changeLayers { mode in await editLayerHeights.smooth(mode.tools.smoothRadius, mode.tools.keepMin) }
    }

    /// Reset (GLCanvas3D::reset_layer_height_profile()): the object has no profile of its own.
    public func resetLayers() {
        let editLayerHeights = self.editLayerHeights
        changeLayers(own: { _ in [] }) { _ in await editLayerHeights.reset() }
    }

    /// A button of the window: the engine changes the profile, and the object takes it with its snapshot.
    private func changeLayers(
        own: @escaping @Sendable (LayerEditing) -> [Double] = { $0.profile },
        _ change: @escaping @MainActor @Sendable (LayerEditingMode) async -> LayerEditingOutcome
    ) {
        guard let mode = state.layerEditing, mode.editing != nil else { return }
        if layerPress.value != nil { return }
        viewModelScope.launch { @MainActor [weak self] in
            let outcome = await change(mode)
            guard let self else { return }
            guard case .success(let success) = outcome else { return }
            editLayerHeights.commit(mode.mesh, own(success.editing))
            showLayers(mode.mesh, success.editing)
        }
    }

    private func updateLayerTools(_ change: (inout LayerEditingTools) -> Void) { view.update { change(&$0.layerTools) } }

    private func showLayers(_ mesh: ScenePath, _ editing: LayerEditing) { view.update { $0.layerDescription = Pair(mesh, editing) } }

    public func changeArrangeSettings(_ settings: ArrangeSettings) { setArrangeSettings(settings) }

    /// _render_arrange_menu()'s Reset: OrcaSlicer's default arrange settings.
    public func resetArrangeSettings() { setArrangeSettings.reset() }

    /// _render_arrange_menu() over a printer without the lidar: "Avoid extrusion calibration region" is off.
    public func clearCalibrationRegion() { setArrangeSettings.withoutCalibrationRegion() }

    /// The Cancel of the progress notification of an arrangement, an orientation or a bed fill (Worker::cancel()).
    public func cancelPlateJob() { placePlateObjects.cancel() }

    /// _render_arrange_menu()'s Arrange: ArrangeJob for every object on the plate.
    public func arrange() { placePlateObjects(.arrange(PlateManipulation.Arrange(settings: plate.value.currentArrangeSettings))) }

    /// The toolbar's OrientJob (prepare_selected()): every copy of the objects
    /// the selection holds a copy of, or every object when none is selected.
    public func autoOrient() { placePlateObjects(.autoOrient(PlateManipulation.AutoOrient(selected: Set(plate.value.selectedInstances.map { $0.mesh })))) }

    /// The toolbar's "Add instance": another copy of the selected one (Plater::increase_instances).
    public func addInstance() {
        if !state.canCopy { return }
        if let id = selectedId() { addPlateInstance(id.mesh) }
    }

    /// The toolbar's "Remove instance" (Plater::decrease_instances): the object's last copy goes.
    public func removeInstance() {
        if !state.canRemoveCopy { return }
        if let id = selectedId() { removeLastPlateInstances(id.mesh) }
    }

    /// The object menu of the copy at [index] of the 3D view (MenuFactory::object_menu).
    public func addInstanceOf(_ index: Int) {
        if let copy = copyAt(index) { addPlateInstance(copy.mesh) }
    }

    public func removeInstanceOf(_ index: Int) {
        if let copy = copyAt(index) { removeLastPlateInstances(copy.mesh) }
    }

    public func setInstancesOf(_ index: Int, _ number: Int) {
        if let copy = copyAt(index) { setNumberOfInstances(copy.mesh, number) }
    }

    /// Center, Drop and Mirror of the copy where it stands.
    public func manipulate(_ index: Int, _ manipulation: Manipulation) {
        if let copy = copyAt(index) { placePlateObject(copy, manipulation) }
    }

    /// ObjectList::load_generic_subobject(): the shape at the size asked for, none when the dialog is cancelled.
    public func addPartTo(_ index: Int, _ shape: String, _ type: VolumeType, _ name: String) {
        guard let id = copyAt(index) else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self, let size = await sizeOf(shape) else { return }
            addObjectPart(id.mesh, shape, type, name, size)
        }
    }

    /// The size PrimitiveSizeDialog asks for the [shape]; empty for the shape's own, null when the dialog is cancelled.
    private func sizeOf(_ shape: String) async -> [Double]? {
        guard let primitiveSize else { return [] }
        return await primitiveSize.size(shape)
    }

    /// ObjectList::load_subobject() of the documents the file picker gave.
    public func loadVolumes(_ mesh: ScenePath, _ type: VolumeType, _ documents: [String]) {
        loadObjectVolumes(mesh, type, documents.map(ExternalDocumentReference.init))
    }

    /// ObjectList::layers_editing() and params_panel()->switch_to_object(): the object's ranges are shown with their settings.
    public func addHeightRangeTo(_ index: Int) {
        guard let id = copyAt(index) else { return }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            guard let added = await addLayerRange.layersEditing(id.mesh) else { return }
            selectLayerRange(added)
            setSettingsScope(.object)
        }
    }

    /// The object menu's commands that change the meshes of the object of the copy at [index].
    public func editObjectAt(_ index: Int, _ edit: ObjectEdit) {
        if let copy = copyAt(index) { editPlateObject(copy.mesh, edit) }
    }

    /// The info notification's " (Repair)" (Plater::priv::on_repair_model()):
    /// ObjectList::fix_through_cgal() of the volume selected alone, or of the
    /// selected object.
    public func repairSelected() {
        let state = plate.value
        let volume = state.selectedVolume(view.value)
        if let volume {
            editPlateObject(volume.id.mesh, .fix, volume.id.index)
        } else if let selected = state.selected {
            editPlateObject(selected.mesh, .fix)
        }
    }

    /// "Invalidate cut info" over a copy of a part of a cut.
    public func invalidateCutInfoAt(_ index: Int) {
        if let copy = copyAt(index) { invalidateCutInfo(copy.mesh) }
    }

    /// "Fill bed with instances" over a copy, which the new copies are modelled on.
    public func fillBedWith(_ index: Int) {
        guard let copy = copyAt(index) else { return }
        // FillBedJob::prepare(): Plater::get_selected_object_idx() is none for several objects.
        if Set(plate.value.selectedInstances.map { $0.mesh }).count > 1 { return }
        fillBedWithInstances(copy.mesh, copy.instance)
    }

    /// "Set as an individual object" over a copy: the selected copies of its object, or that copy alone.
    public func setAsIndividualObject(_ index: Int) {
        if let copy = copyAt(index) { separatePlateInstances.overCopy(copy) }
    }

    /// Cut, Copy and Paste over a copy, which the canvas selects alone.
    public func cutObjectAt(_ index: Int) {
        if let copy = copyAt(index) { copyToClipboard.objects([copy], cut: true) }
    }

    public func copyObjectAt(_ index: Int) {
        if let copy = copyAt(index) { copyToClipboard.objects([copy]) }
    }

    public func pasteInto(_ index: Int) {
        if let copy = copyAt(index) { pasteFromClipboard(copy) }
    }

    /// The multi-selection menu: Cut, Copy and Paste over the selected objects.
    public func cutSelection() {
        let copies = plate.value.selectedCopies()
        if !copies.isEmpty { copyToClipboard.objects(LinkedHashSet(copies), cut: true) }
    }

    public func copySelection() {
        let copies = plate.value.selectedCopies()
        if !copies.isEmpty { copyToClipboard.objects(LinkedHashSet(copies)) }
    }

    public func pasteIntoSelection() {
        if let copy = plate.value.selectedCopies().first { pasteFromClipboard(copy) }
    }

    public func centerSelection() { selectionMenu?.center() }

    public func dropSelection() { selectionMenu?.drop() }

    public func deleteSelection() { selectionMenu?.delete() }

    public func setSelectionPrintable(_ printable: Bool) { selectionMenu?.setPrintable(printable) }

    public func setSelectionAutoDrop(_ enabled: Bool) { selectionMenu?.setAutoDrop(enabled) }

    /// ObjectList::switch_to_object_process() over the selection: the settings of the selected objects.
    public func editSelectionProcessSettings() { setSettingsScope.objectProcess() }

    public func pasteSelectionProcessSettings() { pasteProcessSettings.selected() }

    public func setSelectionFilament(_ filament: Int) { setExtruder.selected(filament) }

    /// "Assemble", "Fix model" and the conversions of units over the selected objects.
    public func editSelection(_ edit: ObjectEdit) { editPlateObject.selected(edit) }

    /// "Replace all with 3D files" of the selected objects, from [folder].
    public func replaceAllInSelection(_ folder: String) {
        // Several volumes of one object: those volumes alone (Selection::get_volume_idxs()).
        let parts = plate.value.selectedParts()
        if parts.count > 1 {
            replaceAllVolumesUseCase.volumes(parts[0].mesh, parts.map { $0.index }, ExternalDocumentReference(folder))
        } else {
            replaceAllVolumesUseCase.selected(ExternalDocumentReference(folder))
        }
    }

    /// export_stl(false, true, multi): the selected objects into [document], one file, or a file each into the folder.
    public func exportSelection(_ format: MeshFormat, _ multi: Bool, _ document: String) {
        let reference = ExternalDocumentReference(document)
        let exportPlateMeshes = self.exportPlateMeshes
        viewModelScope.launch {
            if multi {
                _ = await exportPlateMeshes?.toFolder(format, reference, selection: true)
            } else {
                _ = await exportPlateMeshes?.toDocument(format, reference, selection: true)
            }
        }
    }

    /// The name "Export as one STL" of the selection offers.
    public func selectionExportName(_ format: MeshFormat, _ untitled: String) -> String {
        exportPlateMeshes?.suggestedName(format, untitled) ?? "\(untitled).\(format.extension)"
    }

    /// The canvas menu's "Add Primitive" and "Add Handy models".
    /// ObjectList::load_shape_object(): the shape at the size asked for, none when the dialog is cancelled.
    public func addPrimitiveShape(_ shape: String, _ name: String) {
        viewModelScope.launch { @MainActor [weak self] in
            guard let self, let size = await sizeOf(shape) else { return }
            addPrimitive(shape, name, size)
        }
    }

    public func addHandyModel(_ model: HandyModel) { addModelToPlate.handy(model) }

    /// Paste over empty space: the objects the clipboard holds.
    public func paste() { pasteFromClipboard(nil) }

    /// The top bar's Undo and Redo (Plater::undo, Plater::redo); while the
    /// painting tool is open they undo and redo its strokes, as the desktop
    /// app switches to the gizmo's stack.
    public func undo() {
        if let mode = view.value.cut {
            if mode.canUndo { restoreCut { $0.undone() } }
            return
        }
        if view.value.painting == nil { return undoRedoPlate.undo(assemblyView: view.value.assemblyView) }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            showStrokes(await paintObject.undo())
        }
    }

    public func redo() {
        if let mode = view.value.cut {
            if mode.canRedo { restoreCut { $0.redone() } }
            return
        }
        if view.value.painting == nil { return undoRedoPlate.redo() }
        viewModelScope.launch { @MainActor [weak self] in
            guard let self else { return }
            showStrokes(await paintObject.redo())
        }
    }

    /// The clone dialog's OK over a copy, which the canvas selects alone.
    ///
    /// The clone dialog over a copy: of the selection it is part of (Selection::clone()), or of the copy alone.
    public func clone(_ index: Int, _ count: Int, _ arrange: Bool) {
        guard let copy = copyAt(index) else { return }
        let selected = plate.value.selectedInstances
        clonePlateObjects(selected.contains(copy) && selected.count > 1 ? selected : [copy], count, arrange)
    }

    /// The Edit menu's "Delete all".
    public func deleteAllObjects() { plateObjects.deleteAll() }

    /// The plate menu of a plate the finger held (MenuFactory::plate_menu()), on the current plate.
    public func selectPlateObjects() { plateObjects.selectCurrentPlate() }

    public func selectAllPlates() { plateObjects.selectAll() }

    public func deletePlateObjects() { plateObjects.deleteCurrentPlate() }

    /// Its "Reload All" (Plater::reload_all_from_disk()).
    public func reloadAll() { reloadFromDisk.all() }

    /// Its "Replace all with 3D files": the objects on the plate at [index], from the files of [folder].
    public func replaceAllOnPlate(_ index: Int, _ folder: String) { replaceAllVolumesUseCase.onPlate(index, ExternalDocumentReference(folder)) }

    /// GLCanvas3D::on_mouse()'s double click: EVT_GLCANVAS_SWITCH_TO_OBJECT
    /// while the selection holds one object (Selection::get_object_idx(), the
    /// wipe tower too), EVT_GLCANVAS_SWITCH_TO_GLOBAL otherwise.
    public func switchSettingsScope() {
        let oneObject = Set(plate.value.selectedInstances.map { $0.mesh }).count == 1 || view.value.wipeTowerSelected
        setSettingsScope(oneObject ? .object : .global)
    }

    /// The Edit menu's "Duplicate Current Plate".
    public func duplicatePlate() { duplicatePlateUseCase() }

    /// The object menu's Printable: the copy the menu was opened over.
    public func setPrintableAt(_ index: Int, _ printable: Bool) {
        if let copy = copyAt(index) { setPlateObjectPrintable(copy, printable) }
    }

    /// "Change Filament" of the object.
    public func setFilamentAt(_ index: Int, _ filament: Int) {
        if let copy = copyAt(index) { setExtruder(copy.mesh, filament) }
    }

    public func toggleFlushOptionAt(_ index: Int, _ option: FlushOption) {
        if let copy = copyAt(index) { setFlushOption(copy.mesh, option) }
    }

    /// ObjectList::switch_to_object_process(): the copy is selected and the
    /// settings show the object's own; the sidebar that holds them opens.
    public func editProcessSettingsAt(_ index: Int) {
        guard let id = copyAt(index) else { return }
        selectPlateObject(id)
        setSettingsScope.objectProcess()
    }

    public func copyProcessSettingsAt(_ index: Int) {
        if let copy = copyAt(index) { copyProcessSettings(.object(SettingsItem.Object(mesh: copy.mesh))) }
    }

    public func pasteProcessSettingsAt(_ index: Int) {
        if let copy = copyAt(index) { pasteProcessSettings(.object(SettingsItem.Object(mesh: copy.mesh))) }
    }

    /// The copy the object menu was opened over, which the document pickers act on once they answer.
    public func copyOf(_ index: Int) -> PlateInstanceId? { copyAt(index) }

    /// "Export as one STL/DRC" of the object into the document the user picked.
    public func exportMesh(_ mesh: ScenePath, _ format: MeshFormat, _ document: String) {
        let exportObjectMesh = self.exportObjectMesh
        viewModelScope.launch { _ = await exportObjectMesh(mesh, format, ExternalDocumentReference(document)) }
    }

    /// "Replace all with 3D files" from the folder the user picked.
    public func replaceAllVolumes(_ copy: PlateInstanceId, _ folder: String) { replaceAllVolumesUseCase(copy, ExternalDocumentReference(folder)) }

    /// replace_with_stl() and replace_all_with_stl() before their dialogs
    /// open: check_gizmos_closed_except(Undefined), which says so otherwise.
    public func toolsClosedForReplace() -> Bool { replaceObjectVolume.toolsClosed() }

    /// Plater::reload_from_disk() of the object's volumes.
    public func reloadFromDiskAt(_ index: Int) {
        if let copy = copyAt(index) { reloadFromDisk(copy.mesh) }
    }

    /// "Replace 3D file": the volume [volume] of the object, its own mesh for the
    /// object menu, takes the one of the document the user picked.
    public func replaceMesh(_ copy: PlateInstanceId, _ volume: Int, _ document: String) {
        replaceObjectVolume(copy, volume, ExternalDocumentReference(document))
    }

    /// The part menu (MenuFactory::create_bbl_part_menu()) of the volume
    /// [volume] the canvas selected alone on the copy at [index]: Cut and Copy
    /// of the volume over that copy.
    public func copyVolumeAt(_ index: Int, _ volume: Int, _ cut: Bool) {
        if let copy = copyAt(index) { copyToClipboard.volumes(copy, [volume], cut: cut) }
    }

    /// ObjectList::simplify(): the gizmo opens on the volume, which stays selected on that copy.
    public func simplifyVolumeAt(_ index: Int, _ volume: Int) {
        if let copy = copyAt(index) { openSimplify.ofVolume(ObjectPartId(mesh: copy.mesh, index: volume), copy.instance) }
    }

    /// Center, Drop and Mirror of the volume in the world, by its box over that copy.
    public func centerVolumeAt(_ index: Int, _ volume: Int) {
        if let copy = copyAt(index) { volumeMenu.center(copy, volume) }
    }

    public func dropVolumeAt(_ index: Int, _ volume: Int) {
        if let copy = copyAt(index) { volumeMenu.drop(copy, volume) }
    }

    public func mirrorVolumeAt(_ index: Int, _ volume: Int, _ axis: Axis) {
        if let copy = copyAt(index) { volumeMenu.mirror(copy, volume, axis) }
    }

    /// Selection::center() and drop() of the box of the volumes selected together, over the copy at [index].
    public func centerVolumesAt(_ index: Int) {
        if let copy = copyAt(index) { volumeMenu.centerAll(copy, plate.value.selectedParts().map { $0.index }) }
    }

    public func dropVolumesAt(_ index: Int) {
        if let copy = copyAt(index) { volumeMenu.dropAll(copy, plate.value.selectedParts().map { $0.index }) }
    }

    /// Plater::remove_selected() of the volumes: the object's own mesh goes in the same step of Undo.
    public func removeSelectedVolumes() {
        let parts = plate.value.selectedParts()
        let removed = removeObjectPart.all(parts)
        if removed.ownVolume { editPlateObject.deleteOwnVolume(parts[0].mesh, joined: removed.recorded) }
    }

    /// "Fix model" and the conversions of units of the volumes selected together.
    public func editSelectedVolumes(_ edit: ObjectEdit) {
        let parts = plate.value.selectedParts()
        if let first = parts.first { editPlateObject.volumes(first.mesh, edit, parts.map { $0.index }) }
    }

    /// ObjectList::switch_to_object_process() of the volumes selected together.
    public func editSelectedVolumesProcessSettings() { setSettingsScope.objectProcess() }

    public func pasteSelectedProcessSettings() { pasteProcessSettings.selected() }

    /// ObjectList::set_volume_type() and set_extruder_for_selected_items() of the volumes selected together.
    public func setSelectedVolumesType(_ type: VolumeType) { changeVolumeType.all(plate.value.selectedParts(), type) }

    /// The "Precise Seam Type" submenu of Precise Seam modifiers selected together: the subtype as picked.
    public func setSelectedPreciseSeamType(_ type: VolumeType) {
        changeVolumeType.all(plate.value.selectedParts(), type, preserveSubtype: false)
    }

    public func setSelectedFilament(_ filament: Int) { setExtruder.selected(filament) }

    /// ObjectList::switch_to_object_process() of the volume: it stays selected
    /// on that copy, and the settings show its own.
    public func editVolumeProcessSettingsAt(_ index: Int, _ volume: Int) {
        guard let id = copyAt(index) else { return }
        selectObjectPart(ObjectPartId(mesh: id.mesh, index: volume), id.instance)
        setSettingsScope.objectProcess()
    }

    public func copyVolumeProcessSettings(_ volume: ObjectPartId) { copyProcessSettings(.volume(SettingsItem.Volume(id: volume))) }

    public func pasteVolumeProcessSettings(_ volume: ObjectPartId) { pasteProcessSettings(.volume(SettingsItem.Volume(id: volume))) }

    /// ObjectList::rename_item() of the volume.
    public func renameVolume(_ volume: ObjectPartId, _ name: String) { renamePlateItem(volume, name) }

    /// ObjectList::del_subobject_item() of the volume: the object's own mesh goes through the engine.
    public func removeVolume(_ volume: ObjectPartId) {
        if volume.index == 0 { editPlateObject.deleteOwnVolume(volume.mesh) } else { removeObjectPart(volume) }
    }

    /// The part menu's commands that change the volume's mesh.
    public func editVolume(_ volume: ObjectPartId, _ edit: ObjectEdit) { editPlateObject(volume.mesh, edit, volume.index) }

    /// "Change type" of the volume (ObjectList::set_volume_type).
    public func setVolumeType(_ volume: ObjectPartId, _ type: VolumeType) { changeVolumeType(volume, type) }

    /// "Precise Seam Type" of a Precise Seam modifier: the subtype as picked (set_volume_type(type, false)).
    public func setPreciseSeamType(_ volume: ObjectPartId, _ type: VolumeType) { changeVolumeType(volume, type, preserveSubtype: false) }

    /// Plater::reload_from_disk() of the volume.
    public func reloadVolumeFromDisk(_ volume: ObjectPartId) { reloadFromDisk(volume.mesh, volume.index) }

    /// "Change Filament" of the volume: 0 leaves a modifier to its object's.
    public func setVolumeFilament(_ volume: ObjectPartId, _ filament: Int) { setExtruder(volume, filament) }

    private func copyAt(_ index: Int) -> PlateInstanceId? { state.sceneCopies.getOrNull(index)?.id }

    /// GizmoObjectManipulation::change_rotation_value(): the selected object turns
    /// by [degrees] about the world [axis] through its bounding sphere's centre.
    public func rotateBy(_ axis: Int, _ degrees: Double) {
        if degrees == 0.0 { return }
        if let group = state.group {
            // Selection::rotate() of a group in world coordinates: about its sphere's centre.
            guard let pivot = group.sphere?.center else { return }
            placeGroup(
                groupPlacements(group).map { (first: $0.first, second: ObjectTransforms.rotated($0.second, axis, degrees, pivot)) },
                .rotate,
                gizmoAction: true
            )
            return
        }
        if let volume = state.selectedVolume {
            // Selection::rotate() of a volume in world coordinates: about the world axis through its sphere's centre.
            guard let pivot = state.volumeSphere?.center else { return }
            guard let copy = selectedId() else { return }
            placeObjectVolume.changedInWorld(
                copy,
                volume.id.index,
                ObjectTransforms.rotated(Transform3.identity, axis, degrees, pivot),
                .rotate,
                volumeFrame(copy),
                gizmoAction: true
            )
            return
        }
        guard let target = selected() else { return }
        if view.value.assemblyView {
            // In the assembly view, about the copy's sphere where it stands there (do_rotate("Set Orientation")).
            guard let copy = state.selectedCopy else { return }
            guard let assemble = assembleOf(copy.id) else { return }
            let own: Transform3 = if case .importedModel(let model) = copy.plateObject { model.frame ?? Transform3.identity } else { Transform3.identity }
            let pivot = AssemblyTransforms.pivot(copy.instance, own, target.boundingSphere.center, view.value.explosionRatio)
            placeInAssembly(copy.id, ObjectTransforms.rotated(assemble, axis, degrees, pivot), .rotate, gizmoAction: true)
            return
        }
        guard let id = selectedId() else { return }
        placePlateObject(
            id,
            ObjectTransforms.rotated(target.placement, axis, degrees, target.boundingSphere.center),
            .rotate,
            gizmoAction: true
        )
    }

    /// GizmoObjectManipulation::change_absolute_rotation_value(): turns by the difference to the rotation shown.
    public func setRotation(_ axis: Int, _ degrees: Double) {
        guard let shown = state.selectedRotation else { return }
        rotateBy(axis, degrees - shown[axis])
    }

    /// GizmoObjectManipulation::reset_rotation_value(true): the rotation from when the tool opened.
    public func resetRotation() {
        if let volume = state.selectedVolume {
            guard let start = view.value.volumeRotationStart else { return }
            guard let copy = selectedId() else { return }
            placeObjectVolume(copy, volume.id.index, ObjectTransforms.withLinearPartOf(volume.matrix, start), .rotate, inAssembly: volumeFrame(copy) != nil)
            return
        }
        guard let target = selected() else { return }
        guard let start = view.value.rotationStart else { return }
        guard let id = selectedId() else { return }
        if view.value.assemblyView {
            guard let assemble = assembleOf(id) else { return }
            placeInAssembly(id, ObjectTransforms.withLinearPartOf(assemble, start), .rotate)
            return
        }
        placePlateObject(id, ObjectTransforms.withLinearPartOf(target.placement, start), .rotate)
    }

    /// GizmoObjectManipulation::reset_rotation_value(false): no rotation (Transformation::reset_rotation()).
    public func resetRotationToZero() {
        if let volume = state.selectedVolume {
            guard let copy = selectedId() else { return }
            placeObjectVolume(copy, volume.id.index, AssemblyTransforms.withoutRotation(volume.matrix), .rotate, inAssembly: volumeFrame(copy) != nil)
            return
        }
        guard let target = selected() else { return }
        guard let id = selectedId() else { return }
        if view.value.assemblyView {
            guard let assemble = assembleOf(id) else { return }
            placeInAssembly(id, AssemblyTransforms.withoutRotation(assemble), .rotate)
            return
        }
        placePlateObject(id, target.placement, .resetRotation)
    }

    public func setUniformScale(_ uniform: Bool) {
        view.update { $0.uniformScale = uniform }
    }

    /// The scale window's "World coordinates", "Object coordinates" and "Part coordinates" for the selected volume.
    public func setScaleCoordinates(_ coordinates: CoordinateSystem) {
        guard let volume = state.selectedVolume else { return }
        view.update { $0.volumeScaleCoordinates = VolumeCoordinates(index: volume.index, coordinates: coordinates) }
    }

    /// change_scale_value() and change_size_value() of a volume: the ratio of the value typed to the one shown on [axis].
    private func scaleVolume(_ volume: SelectedVolume, _ axis: Int, _ ratio: Double) {
        scaleVolumeBy(volume, view.value.uniformScale ? Vector3(x: ratio, y: ratio, z: ratio) : Vector3(x: 1.0, y: 1.0, z: 1.0).with(axis, ratio))
    }

    /// do_scale() of a volume: Selection::scale() by [factors] in the window's coordinates.
    private func scaleVolumeBy(_ volume: SelectedVolume, _ factors: Vector3) {
        let state = self.state
        guard let coordinates = state.scaleCoordinates else { return }
        guard let size = state.selectedSize else { return }
        guard let placement = selected()?.placement else { return }
        // limit_scaling_ratio(): no side beyond MAX_NUM.
        let limited = Vector3(
            x: min(factors.x, Self.maxNum / size.x),
            y: min(factors.y, Self.maxNum / size.y),
            z: min(factors.z, Self.maxNum / size.z)
        )
        guard let id = selectedId() else { return }
        placeObjectVolume(id, volume.id.index, ObjectTransforms.volumeScaled(volume.matrix, placement, limited, coordinates), .scale)
    }

    /// GizmoObjectManipulation::change_scale_value(): [percent] of the unscaled size on [axis], or on every axis when uniform.
    public func setScale(_ axis: Int, _ percent: Double) {
        if let group = state.group {
            if percent <= 0.0 { return }
            let ratio = percent / 100.0
            scaleGroup(group, view.value.uniformScale ? Vector3(x: ratio, y: ratio, z: ratio) : Vector3(x: 1.0, y: 1.0, z: 1.0).with(axis, ratio))
            return
        }
        if let volume = state.selectedVolume {
            guard let shown = state.selectedScale else { return }
            if percent > 0.0 { scaleVolume(volume, axis, percent / shown[axis]) }
            return
        }
        guard let current = state.selectedScale else { return }
        if percent <= 0.0 { return }
        if state.moveObjectCoordinates {
            let ratio = percent / current[axis]
            return scaleInObject(view.value.uniformScale ? Vector3(x: ratio, y: ratio, z: ratio) : Vector3(x: 1.0, y: 1.0, z: 1.0).with(axis, ratio))
        }
        let factors: Vector3
        if view.value.uniformScale {
            factors = Vector3(x: percent / 100.0, y: percent / 100.0, z: percent / 100.0)
        } else {
            let scale = current.with(axis, percent)
            factors = Vector3(x: scale.x / 100.0, y: scale.y / 100.0, z: scale.z / 100.0)
        }
        scaleTo(factors)
    }

    /// GizmoObjectManipulation::change_size_value(): [millimeters] on [axis], as a scale of the unscaled size.
    public func setSize(_ axis: Int, _ millimeters: Double) {
        if let group = state.group {
            if millimeters <= 0.0 { return }
            let ratio = min(millimeters, Self.maxNum) / group.size[axis]
            scaleGroup(group, view.value.uniformScale ? Vector3(x: ratio, y: ratio, z: ratio) : Vector3(x: 1.0, y: 1.0, z: 1.0).with(axis, ratio))
            return
        }
        if let volume = state.selectedVolume {
            guard let size = state.selectedSize else { return }
            if millimeters > 0.0 { scaleVolume(volume, axis, min(millimeters, Self.maxNum) / size[axis]) }
            return
        }
        guard let target = selected() else { return }
        if millimeters <= 0.0 { return }
        if state.moveObjectCoordinates {
            guard let size = state.selectedSize else { return }
            let ratio = min(millimeters, Self.maxNum) / size[axis]
            return scaleInObject(view.value.uniformScale ? Vector3(x: ratio, y: ratio, z: ratio) : Vector3(x: 1.0, y: 1.0, z: 1.0).with(axis, ratio))
        }
        let unscaled = target.unscaledDimensions.vector()
        let size = target.dimensions.vector().with(axis, min(millimeters, Self.maxNum))
        let factors = Vector3(x: size.x / unscaled.x, y: size.y / unscaled.y, z: size.z / unscaled.z)
        scaleTo(view.value.uniformScale ? Vector3(x: factors[axis], y: factors[axis], z: factors[axis]) : factors)
    }

    /// GizmoObjectManipulation::reset_scale_value(): the unscaled size, or 100 % on every axis of a volume.
    public func resetScale() {
        // A group shows 100 % from where it stands.
        if state.group != nil { return }
        if let volume = state.selectedVolume {
            guard let shown = state.selectedScale else { return }
            scaleVolumeBy(volume, Vector3(x: 100.0 / shown.x, y: 100.0 / shown.y, z: 100.0 / shown.z))
            return
        }
        if state.moveObjectCoordinates {
            guard let shown = state.selectedScale else { return }
            return scaleInObject(Vector3(x: 100.0 / shown.x, y: 100.0 / shown.y, z: 100.0 / shown.z))
        }
        scaleTo(Vector3(x: 1.0, y: 1.0, z: 1.0))
    }

    /// do_scale() of a copy in object coordinates: Selection::scale() by [factors] along its own axes.
    private func scaleInObject(_ factors: Vector3) {
        guard let target = selected() else { return }
        guard let size = state.selectedSize else { return }
        // limit_scaling_ratio(): no side beyond MAX_NUM.
        let limited = Vector3(
            x: min(factors.x, Self.maxNum / size.x),
            y: min(factors.y, Self.maxNum / size.y),
            z: min(factors.z, Self.maxNum / size.z)
        )
        guard let id = selectedId() else { return }
        placePlateObject(id, ObjectTransforms.scaledInObject(target.placement, limited, target.boxCenter), .scale)
    }

    private func scaleTo(_ factors: Vector3) {
        guard let target = selected() else { return }
        let unscaled = target.unscaledDimensions.vector()
        // limit_scaling_ratio(): no side beyond MAX_NUM.
        let limited = Vector3(
            x: min(factors.x, Self.maxNum / unscaled.x),
            y: min(factors.y, Self.maxNum / unscaled.y),
            z: min(factors.z, Self.maxNum / unscaled.z)
        )
        let placement = ObjectTransforms.scaled(target.placement, limited, unscaled, target.dimensions.vector(), target.boxCenter)
        guard let id = selectedId() else { return }
        placePlateObject(id, placement, .scale)
    }

    private func selected() -> ModelInspection? { state.selectedCopy?.instance.inspection }

    /// The copy the tools work on, as the plate names it.
    private func selectedId() -> PlateInstanceId? { state.selectedCopy?.id }

    public func closeGizmo() {
        view.update { $0.gizmo = nil }
    }

    /// GizmoObjectManipulation::change_position_value(): the object moves so its
    /// position on [axis] is [value]; in the assembly view, its place there.
    public func setPosition(_ axis: Int, _ value: Double) {
        let state = self.state
        if state.wipeTowerSelected {
            // change_position_value() of the wipe tower: Selection::translate() by what was typed, and
            // do_move(), which writes its corner on the plate; the tower stands on the plate.
            guard let center = state.selectedPosition else { return }
            guard let tower = state.wipeTower else { return }
            if axis == 2 { return }
            let change = min(max(value, -Self.maxNum), Self.maxNum) - (axis == 0 ? center.x : center.y)
            if abs(change) < Self.positionEpsilon { return }
            moveTower(tower.x + (axis == 0 ? change : 0.0), tower.y + (axis == 1 ? change : 0.0))
            return
        }
        if let group = state.group {
            // change_position_value() of a group: Selection::translate() of every copy by what was typed.
            let clamped = min(max(value, -Self.maxNum), Self.maxNum)
            if abs(clamped) < Self.positionEpsilon { return }
            placeGroup(
                groupPlacements(group).map { placement in
                    var columns = placement.second.columns
                    columns[12 + axis] += clamped
                    return (first: placement.first, second: Transform3(columns: columns))
                },
                .move,
                gizmoAction: true
            )
            return
        }
        guard let index = state.selectedObject else { return }
        let copy = state.sceneCopies[index]
        if let volume = state.selectedVolume {
            setVolumePosition(copy.id, volume, state, axis, value)
            return
        }
        let assembly = view.value.assemblyView
        let frame: Transform3
        if assembly {
            guard let assemble = assembleOf(copy.id) else { return }
            frame = assemble
        } else {
            frame = copy.instance.inspection.placement
        }
        let current = frame.columns
        let clamped = min(max(value, -Self.maxNum), Self.maxNum)
        if abs(current[12 + axis] - clamped) < Self.positionEpsilon { return }
        var columns = current
        columns[12 + axis] = clamped
        let placement = Transform3(columns: columns)
        // take_snapshot("Set Position", UndoRedo::SnapshotType::GizmoAction).
        if assembly {
            placeInAssembly(copy.id, placement, .move, gizmoAction: true)
        } else {
            placeObject(index, placement, .move, gizmoAction: true)
        }
    }

    /// The move window's "World coordinates" / "Object coordinates"
    /// (GizmoObjectManipulation::set_coordinates_type()), which holds for the
    /// selected copy.
    public func setMoveObjectCoordinates(_ objectCoordinates: Bool) {
        if let volume = state.selectedVolume {
            view.update { $0.moveWorldVolume = objectCoordinates ? nil : volume.index }
            return
        }
        let copy = state.selectedObject.flatMap { copyAt($0) }
        view.update { $0.moveObjectCoordinatesCopy = objectCoordinates ? copy : nil }
    }

    /// change_position_value() of a volume: its offset in the object, or in the
    /// world, takes [value] along [axis] (Selection::translate() relative to the
    /// instance, or to the world).
    private func setVolumePosition(_ copy: PlateInstanceId, _ volume: SelectedVolume, _ state: PrepareUiState, _ axis: Int, _ value: Double) {
        guard let position = state.selectedPosition else { return }
        let current = [position.x, position.y, position.z][axis]
        let clamped = min(max(value, -Self.maxNum), Self.maxNum)
        if abs(current - clamped) < Self.positionEpsilon { return }
        let displacement = translationTransform(
            Vector3(x: axis == 0 ? clamped - current : 0.0, y: axis == 1 ? clamped - current : 0.0, z: axis == 2 ? clamped - current : 0.0)
        )
        if state.moveObjectCoordinates {
            placeObjectVolume(copy, volume.id.index, displacement * volume.matrix, .move, inAssembly: volumeFrame(copy) != nil, gizmoAction: true)
        } else {
            placeObjectVolume.changedInWorld(copy, volume.id.index, displacement, .move, volumeFrame(copy), gizmoAction: true)
        }
    }

    /// The move gizmo or a finger moved the selected volume of the copy at [index] by [change] in the world.
    public func placeVolume(_ index: Int, _ change: Transform3, _ manipulation: VolumeManipulation) {
        guard let volume = state.selectedVolume else { return }
        guard let copy = copyAt(index), copy.mesh == volume.id.mesh else { return }
        placeObjectVolume.changedInWorld(copy, volume.id.index, change, manipulation, volumeFrame(copy))
    }

    /// "Translate(Relative)" in object coordinates (change_position_value()):
    /// the copy moves by [value] along its own axis [axis], its rotation
    /// turning the distance into the world's (Selection::translate()).
    public func translateInObject(_ axis: Int, _ value: Double) {
        let state = self.state
        guard let index = state.selectedObject else { return }
        let copy = state.sceneCopies[index]
        let assembly = view.value.assemblyView
        let frame: Transform3
        if assembly {
            guard let assemble = assembleOf(copy.id) else { return }
            frame = assemble
        } else {
            frame = copy.instance.inspection.placement
        }
        let clamped = min(max(value, -Self.maxNum), Self.maxNum)
        if abs(clamped) < Self.positionEpsilon { return }
        let rotation = AssemblyTransforms.rotation(frame).columns
        var columns = frame.columns
        for row in 0..<3 { columns[12 + row] += rotation[axis * 4 + row] * clamped }
        let placement = Transform3(columns: columns)
        if assembly {
            placeInAssembly(copy.id, placement, .move, gizmoAction: true)
        } else {
            placeObject(index, placement, .move, gizmoAction: true)
        }
    }

    /// The assembly view's "Selection Mode" (set_volume_selection_mode() with
    /// lock_volume_selection_mode() for "Part").
    public func setAssemblyPartSelection(_ part: Bool) {
        view.update { $0.assemblyPartSelection = part }
    }

    /// A tap in "Part" mode (Selection::add() of a volume): the volume drawn as
    /// [key] of the copy at [index] alone, which the object list selects
    /// (update_selections()); an object of one volume, which the list shows
    /// without parts, is selected whole.
    public func selectAssemblyVolume(_ index: Int, _ key: String) {
        guard let copy = state.sceneCopies.getOrNull(index) else { return }
        let plateObject = copy.plateObject
        if plateObject.parts.isEmpty { return selectObject(index) }
        let volume: Int
        if key == plateObject.mesh.value || key == copy.instance.inspection.mesh.value {
            volume = 0
        } else {
            guard let part = plateObject.parts.firstIndex(where: { $0.mesh.value == key }) else { return }
            volume = part + 1
        }
        view.update { if $0.wipeTowerSelected { $0.wipeTowerSelected = false } }
        selectObjectPart(ObjectPartId(mesh: copy.id.mesh, index: volume), copy.id.instance)
    }

    /// The assemble transformation a volume's change in the world is measured against while the assembly view shows.
    private func volumeFrame(_ copy: PlateInstanceId) -> Transform3? { view.value.assemblyView ? assembleOf(copy) : nil }

    /// A gizmo of the assembly view placed the copy at [index] there.
    public func placeObjectInAssembly(_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) {
        if let copy = copyAt(index) { placeInAssembly(copy, assemble, manipulation) }
    }

    /// ModelInstance::get_assemble_transformation() of the copy [id], the identity while it has none.
    private func assembleOf(_ id: PlateInstanceId) -> Transform3? {
        plate.value.objects.first { $0.mesh == id.mesh }?.instances.getOrNull(id.instance).map { $0.assemble ?? Transform3.identity }
    }

    public func placeObject(_ index: Int, _ placement: Transform3, _ manipulation: Manipulation, gizmoAction: Bool = false) {
        if let copy = state.sceneCopies.getOrNull(index) { placePlateObject(copy.id, placement, manipulation, gizmoAction: gizmoAction) }
    }

    /// GLCanvas3D::do_move() of a selection the finger dragged: every copy placed, as one step of Undo ("Move Object").
    public func placeObjects(_ placements: [(first: Int, second: Transform3)], _ manipulation: Manipulation) {
        let copies = state.sceneCopies
        placeGroup(placements.compactMap { placement in copies.getOrNull(placement.first).map { (first: $0.id, second: placement.second) } }, manipulation)
    }

    /// do_move(), do_rotate() and do_scale() of a selection of copies: all of them, as one step of Undo.
    private func placeGroup(_ placements: [(first: PlateInstanceId, second: Transform3)], _ manipulation: Manipulation, gizmoAction: Bool = false) {
        for (step, placement) in placements.enumerated() {
            placePlateObject(placement.first, placement.second, manipulation, record: step == 0, gizmoAction: gizmoAction)
        }
    }

    /// The copies of the group and where they stand.
    private func groupPlacements(_ group: GroupSelection) -> [(first: PlateInstanceId, second: Transform3)] {
        group.copies.compactMap { id in state.sceneCopies.first { $0.id == id }.map { (first: id, second: $0.instance.inspection.placement) } }
    }

    /// The 3D view found the smallest sphere around the group, which its rotation window turns it about.
    public func setGroupSphere(_ sphere: BoundingSphere?) {
        view.update { if $0.groupSphere != sphere { $0.groupSphere = sphere } }
    }

    /// change_scale_value() and change_size_value() of a group: Selection::scale() of every copy about the group's centre.
    private func scaleGroup(_ group: GroupSelection, _ factors: Vector3) {
        // limit_scaling_ratio(): no side beyond MAX_NUM.
        let limited = Vector3(
            x: min(factors.x, Self.maxNum / group.size.x),
            y: min(factors.y, Self.maxNum / group.size.y),
            z: min(factors.z, Self.maxNum / group.size.z)
        )
        if limited == Vector3(x: 1.0, y: 1.0, z: 1.0) { return }
        placeGroup(groupPlacements(group).map { (first: $0.first, second: ObjectTransforms.scaledInWorld($0.second, limited, group.center)) }, .scale)
    }

    /// The object menu's "Auto Drop": ObjectList::toggle_auto_drop() for the object [index].
    public func setAutoDrop(_ index: Int, _ enabled: Bool) {
        if let copy = state.sceneCopies.getOrNull(index) { setPlateObjectAutoDrop(copy.id, enabled) }
    }

    /// The object menu's "Delete": Plater::remove_selected() for the object [index].
    ///
    /// Selection::erase() over the copy at [index]: that copy of an object that
    /// has several, or the object with its only one.
    public func deleteObject(_ index: Int) {
        if let copy = copyAt(index) { removePlateInstance(copy) }
    }

    /// The slice button: the plate or all plates, as its drop-down chose.
    public func slice() { sliceAction() }

    public func chooseSliceMode(_ mode: SliceMode) { setSliceMode(mode) }

    public func cancelSlicing() { cancelPlateSlicing() }

    public func dismissProblem() { dismissPlateProblem() }

    /// "Arranging..." of the job numbered [job] closes.
    public func dismissArrangeOngoing(_ job: Int64) { dismissPlateProblem.arrangeOngoing(job) }

    /// The warning of the object without area at [index] among them closes.
    public func dismissZeroSizeObject(_ index: Int) { dismissPlateProblem.zeroSizeObject(index) }

    public func dismissSeqPrintInfo() { dismissPlateProblem.seqPrintInfo() }

    public func dismissExportFinished() { dismissPlateProblem.exportFinished() }

    public func dismissNoticeNotification(_ notice: SettingsDialog) { dismissPlateProblem.notice(notice) }

    public func dismissSimplifySuggestion(_ mesh: ScenePath) { dismissPlateProblem.simplifySuggestion(mesh) }

    /// "Detail." ([detail]), or the close button, of "Configuration can update now.".
    public func closeProfileUpdates(_ detail: Bool) { dismissPlateProblem.profileUpdates(detail) }

    public func dismissProfileUpdateInstalled(_ update: ProfileUpdate) { dismissPlateProblem.profileUpdateInstalled(update) }

    /// "Simplify model" of the advice to simplify an object.
    public func simplifySuggested(_ mesh: ScenePath) { openSimplify.suggested(mesh) }

    /// is_valid_scale_ratio() of draw_size(): a ratio of effect, not too big, and positive.
    private func isValidScaleRatio(_ ratio: Double) -> Bool {
        abs(ratio - 1.0) >= Self.svgScaleRatioMin && ratio <= Self.svgScaleRatioMax && ratio >= 1e-4
    }

    /// is_approx() of two optional values: both unset, or both set and alike.
    private func sameOptional(_ a: Double?, _ b: Double?) -> Bool {
        guard let a, let b else { return a == b }
        return abs(a - b) < Self.angleEpsilon
    }

    /// libslic3r's EPSILON, which is_approx() compares the text's angles and distances by.
    private static let angleEpsilon = 1e-4

    /// The longer side of the SVG window's picture (GuiCfg::texture_max_size_px), in pixels.
    private static let svgPreviewSize = 512

    /// GLGizmoSVG's limits: depth, and the relative scale ratio of a change of size.
    private static let svgDepthMin = 0.01
    private static let svgDepthMax = 1e4
    private static let svgScaleRatioMin = 1e-5
    private static let svgScaleRatioMax = 1e4

    /// The gizmos that turn the realistic view off while they are open: Seam, FdmSupports and FuzzySkin.
    private static let realisticOffPainting: Set<PaintKind> = [.seam, .supports, .fuzzySkin]

    /// GLGizmoSimplify's "static int reduction = 2": Medium.
    private static let defaultReduction = 2

    /// How long the section view's plane rests before the engine cuts the objects there.
    private nonisolated static let sectionCutDelayMillis = 120

    /// The assembly view's "Explosion Ratio" goes from 1 to 3.
    private static let minExplosionRatio = 1.0
    private static let maxExplosionRatio = 3.0

    /// Configuration::decimate_ratio when a volume is selected.
    private static let defaultDecimateRatio: Float = 50

    /// The detail levels' max_error, from Extra high to Extra low.
    private static let maxErrors: [Float] = [1e-3, 1e-2, 0.1, 0.5, 1]

    /// How long the object list's paint column waits for the canvas to show the object it selected.
    private static let selectionWaitMillis = 1_000

    /// LayersEditing::strength, and the timer that repeats a press held on the bar (GLCanvas3D::_start_timer()).
    private static let layerEditStrength = 0.005
    private static let layerEditIntervalMillis = 100

    // GizmoObjectManipulation.cpp: MAX_NUM, and the change it ignores (EPSILON).
    private static let maxNum = 9999.99
    private static let positionEpsilon = 1e-4
}

extension SimplifyMode {
    /// The mesh the gizmo shows: without the count to keep, the count and
    /// ratio the window then shows are those of the mesh
    /// (GLGizmoSimplify::on_render_input_window()); a count still to be worked
    /// out from the ratio is now known.
    fileprivate func shown(_ preview: SimplifyPreview) -> SimplifyMode {
        let shownConfig: SimplifyConfig
        if !config.useCount {
            var counted = config
            // Kotlin's Long.toInt(): the low 32 bits.
            counted.wantedCount = Int(Int32(truncatingIfNeeded: preview.triangles))
            counted.decimateRatio = (1 - Float(preview.triangles) / Float(max(preview.original, 1))) * 100
            shownConfig = counted
        } else if config.wantedCount < 0 {
            shownConfig = config.withCountByRatio(triangleCount: preview.original)
        } else {
            shownConfig = config
        }
        var shown = self
        shown.config = shownConfig
        shown.preview = preview
        shown.running = false
        return shown
    }
}

/// What `request()` gives in Kotlin: a Triple of the count kept or a Pair of the largest error.
private enum SimplifyRequest: Equatable {
    case count(wantedCount: Int, decimateRatio: Float)
    case maxError(Float)
}

extension SimplifyConfig {
    /// What the engine decimates by: the count kept or the largest error, whichever the window picked.
    fileprivate func request() -> SimplifyRequest { useCount ? .count(wantedCount: wantedCount, decimateRatio: decimateRatio) : .maxError(maxError) }
}

extension ModelDimensions {
    fileprivate func vector() -> Vector3 { Vector3(x: widthMillimeters, y: depthMillimeters, z: heightMillimeters) }
}

extension Vector3 {
    fileprivate func with(_ axis: Int, _ value: Double) -> Vector3 {
        var vector = self
        switch axis {
        case 0: vector.x = value
        case 1: vector.y = value
        default: vector.z = value
        }
        return vector
    }
}

/// What `view.map { it.painting?.kind ?: it.gizmo ?: it.cut ?: it.simplify }`
/// gives in Kotlin, a value of any of the four types, as one type.
private enum OpenGizmo: Equatable, Sendable {
    case painting(PaintKind)
    case gizmo(PlateGizmo)
    case cut(CutMode)
    case simplify(SimplifyMode)

    static func of(_ view: PrepareViewState) -> OpenGizmo? {
        if let kind = view.painting?.kind { return .painting(kind) }
        if let gizmo = view.gizmo { return .gizmo(gizmo) }
        if let cut = view.cut { return .cut(cut) }
        if let simplify = view.simplify { return .simplify(simplify) }
        return nil
    }
}

/// What the measuring tool's engine session follows: the volumes to measure, or none.
private enum MeasureChange: Hashable, Sendable {
    /// The tool is closed.
    case closed

    /// Nothing is selected any more, which closes the tool.
    case lost

    /// The plate cannot change for now: the session stays as it is.
    case waiting

    case open(Open)
    struct Open: Hashable, Sendable {
        var target: MeasureTarget
    }
}

/// What the brim ears tool's engine session follows: the copy to work on, or none.
private enum BrimEarsChange: Hashable, Sendable {
    /// The tool is closed.
    case closed

    /// The selection is another, which closes the tool.
    case lost

    /// The plate cannot change for now: the session stays as it is.
    case waiting

    case open(Open)
    struct Open: Hashable, Sendable {
        var target: BrimEarsTarget
    }
}

/// What the measuring tool asks the engine, in order.
private enum MeasureCommand: Hashable, Sendable {
    case touch(Touch)
    struct Touch: Hashable, Sendable {
        var touch: MeasureTouch
    }

    case reset(Reset)
    struct Reset: Hashable, Sendable {
        var reset: MeasureReset
    }

    case scale(Scale)
    struct Scale: Hashable, Sendable {
        var ratio: Double
    }

    case assemble(Assemble)
    struct Assemble: Hashable, Sendable {
        var action: AssemblyAction
        var values: [Double]
    }
}

// m_only_select_plane: face to face, the features are the planes.
extension MeasureTouch.Explore {
    fileprivate func ray(_ pointSelection: Bool, _ assembly: AssemblyMode?) -> MeasureRay {
        MeasureRay(
            origin: origin,
            direction: direction,
            pointSelection: pointSelection,
            onlySelectPlane: assembly == .faceFace,
            sphereRadius: sphereRadius,
            assemblyMode: assembly
        )
    }
}

extension MeasureTouch.Select {
    fileprivate func ray(_ pointSelection: Bool, _ assembly: AssemblyMode?) -> MeasureRay {
        MeasureRay(
            origin: origin,
            direction: direction,
            pointSelection: pointSelection,
            onlySelectPlane: assembly == .faceFace,
            sphereRadius: sphereRadius,
            assemblyMode: assembly
        )
    }
}

/// What fuzzy skin of the object painted with it comes from: the object's own
/// settings, the presets chosen and the process preset's values as edited.
private struct FuzzySkinSettings: Hashable, Sendable {
    var mesh: ScenePath
    var settings: ModelSettings?
    var presets: Presets?
    var process: PresetSettings?

    static func of(_ state: PlateState, _ mesh: ScenePath) -> FuzzySkinSettings {
        FuzzySkinSettings(
            mesh: mesh,
            settings: state.objects.first { $0.mesh == mesh }?.settings,
            presets: state.presets,
            process: state.settingsTabs[.print]?.settings
        )
    }
}

extension BrimEarsTouch {
    /// `touch is BrimEarsTouch.Explore`
    fileprivate var explores: Bool {
        if case .explore = self { true } else { false }
    }

    /// `touch is BrimEarsTouch.Drag`
    fileprivate var drags: Bool {
        if case .drag = self { true } else { false }
    }
}

/// Kotlin's `collectLatest`: [action] for every value; a new value cancels the
/// action of the one before and waits for it to end, as transformLatest's
/// cancel() and join() do.
private func collectLatest<Value: Sendable>(_ values: AsyncStream<Value>, _ action: @escaping @MainActor @Sendable (Value) async -> Void) async {
    var latest: Task<Void, Never>?
    for await value in values {
        latest?.cancel()
        await latest?.value
        if Task.isCancelled { break }
        latest = Task { @MainActor in await action(value) }
    }
    latest?.cancel()
}

/// Kotlin's `Channel(Channel.UNLIMITED)` that one coroutine receives from:
/// every element sent is kept in its order, and besides waiting for the next
/// one (receive()) the receiver can take one only when there is one
/// (tryReceive()), which an AsyncStream cannot tell without waiting.
private final class UnlimitedChannel<Element: Sendable>: Sendable {
    private let elements = Mutex<[Element]>([])
    private let signal: AsyncStream<Void>
    private let signalled: AsyncStream<Void>.Continuation

    init() {
        (signal, signalled) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
    }

    func trySend(_ element: Element) {
        elements.withLock { $0.append(element) }
        signalled.yield()
    }

    func tryReceive() -> Element? {
        elements.withLock { $0.isEmpty ? nil : $0.removeFirst() }
    }

    /// The next element, once there is one; nil once the task is cancelled.
    func receive() async -> Element? {
        while true {
            if let element = tryReceive() { return element }
            var signals = signal.makeAsyncIterator()
            if await signals.next() == nil { return nil }
        }
    }
}

extension TextureToolMode {
    /// on_render_input_window()'s seeding of Pro mode's targets: the subdivision
    /// at half the mesh's mean edge, the remesh at the mean edge itself.
    fileprivate func seeded() -> TextureToolMode {
        if meanEdgeMm <= 0.0 { return self }
        var copy = self
        if mesh.targetMm <= 0.0 { copy.mesh.targetMm = min(max(meanEdgeMm * 0.5, 0.001), 20.0) }
        if mesh.remeshEdgeMm <= 0.0 { copy.mesh.remeshEdgeMm = min(max(meanEdgeMm, 0.1), 20.0) }
        return copy
    }

    /// The layer of the [settings]' slot shows them.
    fileprivate mutating func show(_ settings: TextureLayerSettings) {
        for index in layers.indices where layers[index].settings.slot == settings.slot { layers[index].settings = settings }
    }

    /// The "Normal" view as the engine built it: a mesh for every volume, and its colours.
    fileprivate mutating func showNormalView(_ built: TextureDisplacementPreviewOutcome.Success) {
        preview = LinkedHashMap(zip(built.volumes, built.meshes).map { ($0, $1) })
        previewColors = built.colors
    }

    /// The "Normal" view put away.
    fileprivate mutating func leaveNormalView() {
        normalView = false
        preview = nil
        previewColors = []
    }

    /// The Fast, Checker or Distortion view of [kind] in place of the "Normal"
    /// view and the subdivision's preview; none of the three for null.
    fileprivate mutating func showShaded(_ kind: TextureViewKind?) {
        shadedView = kind
        viewFile = nil
        if kind != nil {
            leaveNormalView()
            subdivision = nil
        }
    }
}

extension TextureUvEditorMode {
    /// set_islands() and set_pane_state(): the pane takes the engine's file, keeping the islands it holds while none come anew.
    fileprivate func withPane(_ file: TextureUvFile, _ image: ScenePath?) -> TextureUvEditorMode {
        let islands: TextureUvGeometry? = if !file.unwrapped {
            nil
        } else if let sent = file.geometry {
            sent
        } else if pane?.generation == file.generation {
            geometry
        } else {
            nil
        }
        // Re-uploads that keep the island and vertex counts keep the selection; another structure renumbers the islands.
        let same = geometry != nil && islands != nil && geometry?.vertexCount == islands?.vertexCount && pane?.islandCount == file.islandCount
        let picked = primary < file.islandCount ? primary : -1
        let kept = same ? selection.filter { $0 < file.islandCount } : picked >= 0 ? [picked] : []
        var copy = self
        copy.pane = file
        copy.geometry = islands
        copy.background = image ?? background
        copy.selection = kept
        copy.primary = picked
        copy.ring = file.ring.isEmpty ? nil : file.ring
        copy.highlight = islandHighlight(islands, kept)
        copy.drag = nil
        return copy
    }
}

/// rebuild_island_overlay(): the selected islands' triangles where they lie on the part, nine floats each.
private func islandHighlight(_ geometry: TextureUvGeometry?, _ selection: [Int]) -> [Float]? {
    guard let geometry, !selection.isEmpty else { return nil }
    let chosen = Set(selection)
    let triangles = geometry.triangles
    var out: [Float] = []
    for t in 0..<triangles.count / 3 where chosen.contains(geometry.islands.getOrNull(triangles[t * 3]) ?? -1) {
        for k in 0..<3 {
            let v = triangles[t * 3 + k]
            out += geometry.positions[v * 3..<v * 3 + 3]
        }
    }
    return out.isEmpty ? nil : out
}
