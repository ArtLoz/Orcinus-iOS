// Port of :feature:sidebar PlateSidebar.kt of the Android version, its first
// part: SidebarUiState, SidebarViewModel, PlateState.toSidebarUiState() and
// ObjectListPlate. The sidebar's views, from LayerRangeSheet on, are in
// PlateSidebar.swift.

import CoreConcurrency
import CoreModel
import CoreUI
import Domain
import Foundation
import Observation

public struct SidebarUiState: Hashable, Sendable {
    public var engine: EngineState
    /// Null until the engine reported the presets.
    public var presets: Presets?
    /// PlateState.flushVolumesModified: the flushing button's mark.
    public var flushVolumesModified: Bool
    /// The first filament's colour, as the plate shows it.
    public var filamentColor: ColorRgba?
    /// Presets can be chosen: the plate is not busy and no placement is settling.
    public var canChoose: Bool
    /// A preset choice is being applied.
    public var changing: Bool
    /// OrcaSlicer's process tab for the selected presets.
    public var processSettings: SettingsTabState
    /// A preset choice that waits for what happens to the unsaved changes.
    public var presetChange: PendingPresetChange?
    /// ParamsPanel's switch: the presets, or the settings of the plate and its objects.
    public var settingsScope: SettingsScope
    /// The objects on the plate, as the object list offers them.
    public var objects: [PlateObject]
    /// The copies whose settings are shown; none shows the plate's.
    public var selectedInstances: LinkedHashSet<PlateInstanceId>
    /// The part of an object whose settings are shown, when one is selected.
    public var selectedPart: ObjectPartId?
    /// PlateState.selectedParts(): the selected volumes of one object, [selectedPart] alone or several.
    public var selectedParts: [ObjectPartId]
    /// The height range whose settings are shown, when one is selected.
    public var selectedRange: LayerRangeId?
    /// PlateState.selectedRanges(): the selected ranges of one object, [selectedRange] alone or several.
    public var selectedRanges: [LayerRangeId]
    /// The copy whose object's "Cut connectors" item is the selection; null for none.
    public var selectedConnectors: PlateInstanceId?
    /// OrcaSlicer's tabs for the plate, for the selected object and for its part.
    public var plateSettings: SettingsTabState
    public var objectSettings: SettingsTabState
    public var partSettings: SettingsTabState
    public var rangeSettings: SettingsTabState
    /// The plate, whose centre the object menu's Center moves an object over.
    public var plate: PlateDescription?
    /// What Copy and Cut took, which the menus' Paste puts back.
    public var clipboard: PlateClipboard?
    /// The tower as the engine last described it, which the object menu's Flush Options go by.
    public var flushing: WipeTower
    /// What "Copy Process Settings" took.
    public var settingsClipboard: SettingsClipboard?
    /// MenuFactory::multi_selection_menu() while the selection holds several objects whole; null otherwise.
    public var selectionMenu: SelectionMenuState?
    /// The height ranges the object list copied.
    public var listClipboard: ListClipboard?
    /// The Simplify gizmo is open on the canvas.
    public var simplifying: Bool
    /// The project's name, none while it is "Untitled".
    public var projectName: String?
    /// The project changed since it was opened, saved or started, which its name's star marks.
    public var projectDirty: Bool
    /// MainFrame::can_save_as(): the project can be saved, not while the plate
    /// shows a G-code file or an exported file; a slice going on does not stop
    /// it, as nothing but a slice runs beside the desktop app's menus.
    public var canSaveProject: Bool
    /// MainFrame::can_start_new_project() and can_open_project(): New Project
    /// and Open Project, which wait for no slice, and the calibrations, which
    /// start a project of their own.
    public var canStartProject: Bool
    /// "Export plate sliced file" and "Export all plate sliced file" can write
    /// their file (MainFrame::can_export_gcode(), can_export_all_gcode()).
    public var canExportSliced: Bool
    public var canExportAllSliced: Bool
    /// The Export menu's objects and Generic 3MF can be written (MainFrame::can_export_model()).
    public var canExportModel: Bool
    /// The plates of the object list (ObjectDataViewModel's plate items), each with the objects under it.
    public var plates: [ObjectListPlate]
    /// The objects that stand on no plate whole, under "Outside".
    public var outsideObjects: [PlateObject]
    public var currentPlate: Int
    /// Plater::can_delete_plate().
    public var canDeletePlate: Bool
    /// The kinds of paint on each object, by its mesh, as the object list's columns show them.
    public var paintedKinds: LinkedHashMap<ScenePath, Set<PaintKind>>
    /// PlateState.objectProcessHints: each change blinks the arrow at the switch of the settings.
    public var objectProcessHints: Int

    public init(
        engine: EngineState,
        presets: Presets? = nil,
        flushVolumesModified: Bool = false,
        filamentColor: ColorRgba? = nil,
        canChoose: Bool = false,
        changing: Bool = false,
        processSettings: SettingsTabState = SettingsTabState(kind: .print),
        presetChange: PendingPresetChange? = nil,
        settingsScope: SettingsScope = .global,
        objects: [PlateObject] = [],
        selectedInstances: LinkedHashSet<PlateInstanceId> = [],
        selectedPart: ObjectPartId? = nil,
        selectedParts: [ObjectPartId] = [],
        selectedRange: LayerRangeId? = nil,
        selectedRanges: [LayerRangeId] = [],
        selectedConnectors: PlateInstanceId? = nil,
        plateSettings: SettingsTabState = SettingsTabState(kind: .plate),
        objectSettings: SettingsTabState = SettingsTabState(kind: .object),
        partSettings: SettingsTabState = SettingsTabState(kind: .part),
        rangeSettings: SettingsTabState = SettingsTabState(kind: .layer),
        plate: PlateDescription? = nil,
        clipboard: PlateClipboard? = nil,
        flushing: WipeTower = WipeTower(),
        settingsClipboard: SettingsClipboard? = nil,
        selectionMenu: SelectionMenuState? = nil,
        listClipboard: ListClipboard? = nil,
        simplifying: Bool = false,
        projectName: String? = nil,
        projectDirty: Bool = false,
        canSaveProject: Bool = false,
        canStartProject: Bool = false,
        canExportSliced: Bool = false,
        canExportAllSliced: Bool = false,
        canExportModel: Bool = false,
        plates: [ObjectListPlate] = [ObjectListPlate(index: 0)],
        outsideObjects: [PlateObject] = [],
        currentPlate: Int = 0,
        canDeletePlate: Bool = false,
        paintedKinds: LinkedHashMap<ScenePath, Set<PaintKind>> = [:],
        objectProcessHints: Int = 0
    ) {
        self.engine = engine
        self.presets = presets
        self.flushVolumesModified = flushVolumesModified
        self.filamentColor = filamentColor
        self.canChoose = canChoose
        self.changing = changing
        self.processSettings = processSettings
        self.presetChange = presetChange
        self.settingsScope = settingsScope
        self.objects = objects
        self.selectedInstances = selectedInstances
        self.selectedPart = selectedPart
        self.selectedParts = selectedParts
        self.selectedRange = selectedRange
        self.selectedRanges = selectedRanges
        self.selectedConnectors = selectedConnectors
        self.plateSettings = plateSettings
        self.objectSettings = objectSettings
        self.partSettings = partSettings
        self.rangeSettings = rangeSettings
        self.plate = plate
        self.clipboard = clipboard
        self.flushing = flushing
        self.settingsClipboard = settingsClipboard
        self.selectionMenu = selectionMenu
        self.listClipboard = listClipboard
        self.simplifying = simplifying
        self.projectName = projectName
        self.projectDirty = projectDirty
        self.canSaveProject = canSaveProject
        self.canStartProject = canStartProject
        self.canExportSliced = canExportSliced
        self.canExportAllSliced = canExportAllSliced
        self.canExportModel = canExportModel
        self.plates = plates
        self.outsideObjects = outsideObjects
        self.currentPlate = currentPlate
        self.canDeletePlate = canDeletePlate
        self.paintedKinds = paintedKinds
        self.objectProcessHints = objectProcessHints
    }

    /// Which settings the Objects side shows: a selected part's, the objects', or the plate's.
    public var modelKind: PresetKind {
        if selectedRange != nil { return .layer }
        if selectedPart != nil { return .part }
        if selectedInstances.isEmpty { return .plate }
        return .object
    }

    public var modelSettings: SettingsTabState {
        switch modelKind {
        case .layer: rangeSettings
        case .part: partSettings
        case .object: objectSettings
        default: plateSettings
        }
    }
}

@MainActor
@Observable
public final class SidebarViewModel {
    private let selectPreset: SelectPresetUseCase
    private let plateFilaments: PlateFilamentsUseCase
    private let settingsTabs: PresetSettingsTabs
    private let customPrinter: CustomPrinterUseCase
    // Kotlin's setBedShape, which Swift does not let share its name with the method setBedShape(_:).
    private let setBedShapeUseCase: SetBedShapeUseCase
    private let bedShapeFiles: BedShapeFilesUseCase?
    private let hostCertificates: PrintHostCertificateUseCase?
    private let selectPlateObject: SelectPlateObjectUseCase
    private let selectObjectPart: SelectObjectPartUseCase
    private let addLayerRange: AddLayerRangeUseCase
    private let removeLayerRange: RemoveLayerRangeUseCase
    private let selectLayerRange: SelectLayerRangeUseCase
    private let editLayerRange: EditLayerRangeUseCase
    private let copyLayerRanges: CopyLayerRangesUseCase
    private let objectOrder: ObjectOrderUseCase
    private let setExtruder: SetExtruderUseCase
    private let describeFlush: DescribeFlushVolumesUseCase
    private let setFlush: SetFlushVolumesUseCase
    // Kotlin's importConfig, which Swift does not let share its name with the method importConfig(_:).
    private let importConfigUseCase: ImportConfigUseCase
    private let exportConfig: ExportConfigUseCase
    private let presetBundles: PresetBundlesUseCase
    private let setSettingsScope: SetSettingsScopeUseCase
    private let setPlateObjectPrintable: SetPlateObjectPrintableUseCase
    private let setPlateObjectAutoDrop: SetPlateObjectAutoDropUseCase
    private let addPlateInstance: AddPlateInstanceUseCase
    private let removeLastPlateInstances: RemoveLastPlateInstancesUseCase
    private let setNumberOfInstances: SetNumberOfInstancesUseCase
    private let placePlateObject: PlacePlateObjectUseCase
    private let renamePlateItem: RenamePlateItemUseCase
    private let editPlateObject: EditPlateObjectUseCase
    private let addObjectPart: AddObjectPartUseCase
    private let loadObjectVolumes: LoadObjectVolumesUseCase
    private let removeObjectPart: RemoveObjectPartUseCase
    private let invalidateCutInfo: InvalidateCutInfoUseCase
    private let cutConnectors: CutConnectorsUseCase
    private let removePlateInstance: RemovePlateInstanceUseCase
    private let clonePlateObjects: ClonePlateObjectsUseCase
    private let separatePlateInstances: SeparatePlateInstancesUseCase
    private let fillBedWithInstances: FillBedWithInstancesUseCase
    private let copyToClipboard: CopyToClipboardUseCase
    private let pasteFromClipboard: PasteFromClipboardUseCase
    private let deletePlateObject: DeletePlateObjectUseCase
    // Kotlin's printerConnection, which Swift does not let share its name with the method printerConnection().
    private let printerConnectionUseCase: ObservePrinterConnectionUseCase
    private let testPhysicalPrinter: TestPhysicalPrinterUseCase
    private let browsePrintHosts: BrowsePrintHostsUseCase
    private let listHostPrinters: ListHostPrintersUseCase
    // Kotlin's cloudLogin, which Swift does not let share its name with the method cloudLogin(_:_:).
    private let cloudLoginUseCase: CloudLoginUseCase
    private let setFlushOption: SetFlushOptionUseCase
    private let copySettings: CopyProcessSettingsUseCase
    private let pasteSettings: PasteProcessSettingsUseCase
    private let exportObjectMesh: ExportObjectMeshUseCase
    private let replaceObjectVolume: ReplaceObjectVolumeUseCase
    private let openSimplify: OpenSimplifyUseCase
    private let volumeMenu: VolumeMenuUseCase
    private let changeVolumeType: ChangeVolumeTypeUseCase
    private let replaceAllVolumesUseCase: ReplaceAllVolumesUseCase
    private let reloadFromDiskUseCase: ReloadFromDiskUseCase
    // Kotlin's saveProject, which Swift does not let share its name with the method saveProject(_:).
    private let saveProjectUseCase: SaveProjectUseCase
    // Kotlin's exportGcode, which Swift does not let share its name with the method exportGcode(_:).
    private let exportGcodeUseCase: ExportGcodeUseCase
    // Kotlin's exportToolpaths, which Swift does not let share its name with the method exportToolpaths(_:_:_:).
    private let exportToolpathsUseCase: ExportToolpathsUseCase
    private let exportPlateMeshes: ExportPlateMeshesUseCase?
    private let selectionMenu: SelectionMenuUseCase?
    private let projectLifecycle: ProjectLifecycleUseCase
    private let calibrateUseCase: CalibrateUseCase
    private let describeCalibrationPrinterUseCase: DescribeCalibrationPrinterUseCase
    private let addModelToPlate: AddModelToPlateUseCase
    private let selectPlate: SelectPlateUseCase
    private let plateObjects: PlateObjectsUseCase
    private let plateJobs: PlateJobsUseCase
    private let deletePlate: DeletePlateUseCase
    private let lockPlate: LockPlateUseCase
    private let renamePlate: RenamePlateUseCase
    private let addPrimitive: AddPrimitiveUseCase
    private let editLayerHeights: EditLayerHeightsUseCase
    private let requestEmboss: RequestEmbossUseCase
    private let pickListItem: PickListItemUseCase
    private let objectColumns: ObjectListColumnsUseCase
    private let canvasRequests: CanvasRequestsUseCase
    private let preferences: AppPreferences
    /// PrimitiveSizeDialog before a shape is added.
    private let primitiveSize: PrimitiveSizePrompt?
    /// A ZIP archive picked with the models, which "Import Zip Archive" previews.
    private let openFiles: OpenFilesUseCase?

    private let viewModelScope = AppScope()

    /// What the Preferences change on the clone dialog.
    public private(set) var canvas: CanvasPreferences

    /// Sidebar::update_filaments_counter()'s filaments_area_preferred_count.
    public private(set) var filamentsPreferredCount: Int

    public init(
        observePlate: ObservePlateUseCase,
        selectPreset: SelectPresetUseCase,
        plateFilaments: PlateFilamentsUseCase,
        settingsTabs: PresetSettingsTabs,
        customPrinter: CustomPrinterUseCase,
        setBedShape: SetBedShapeUseCase,
        bedShapeFiles: BedShapeFilesUseCase? = nil,
        hostCertificates: PrintHostCertificateUseCase? = nil,
        selectPlateObject: SelectPlateObjectUseCase,
        selectObjectPart: SelectObjectPartUseCase,
        addLayerRange: AddLayerRangeUseCase,
        removeLayerRange: RemoveLayerRangeUseCase,
        selectLayerRange: SelectLayerRangeUseCase,
        editLayerRange: EditLayerRangeUseCase,
        copyLayerRanges: CopyLayerRangesUseCase,
        objectOrder: ObjectOrderUseCase,
        setExtruder: SetExtruderUseCase,
        describeFlush: DescribeFlushVolumesUseCase,
        setFlush: SetFlushVolumesUseCase,
        importConfig: ImportConfigUseCase,
        exportConfig: ExportConfigUseCase,
        presetBundles: PresetBundlesUseCase,
        setSettingsScope: SetSettingsScopeUseCase,
        setPlateObjectPrintable: SetPlateObjectPrintableUseCase,
        setPlateObjectAutoDrop: SetPlateObjectAutoDropUseCase,
        addPlateInstance: AddPlateInstanceUseCase,
        removeLastPlateInstances: RemoveLastPlateInstancesUseCase,
        setNumberOfInstances: SetNumberOfInstancesUseCase,
        placePlateObject: PlacePlateObjectUseCase,
        renamePlateItem: RenamePlateItemUseCase,
        editPlateObject: EditPlateObjectUseCase,
        addObjectPart: AddObjectPartUseCase,
        loadObjectVolumes: LoadObjectVolumesUseCase,
        removeObjectPart: RemoveObjectPartUseCase,
        invalidateCutInfo: InvalidateCutInfoUseCase,
        cutConnectors: CutConnectorsUseCase,
        removePlateInstance: RemovePlateInstanceUseCase,
        clonePlateObjects: ClonePlateObjectsUseCase,
        separatePlateInstances: SeparatePlateInstancesUseCase,
        fillBedWithInstances: FillBedWithInstancesUseCase,
        copyToClipboard: CopyToClipboardUseCase,
        pasteFromClipboard: PasteFromClipboardUseCase,
        deletePlateObject: DeletePlateObjectUseCase,
        printerConnection: ObservePrinterConnectionUseCase,
        testPhysicalPrinter: TestPhysicalPrinterUseCase,
        browsePrintHosts: BrowsePrintHostsUseCase,
        listHostPrinters: ListHostPrintersUseCase,
        cloudLogin: CloudLoginUseCase,
        setFlushOption: SetFlushOptionUseCase,
        copySettings: CopyProcessSettingsUseCase,
        pasteSettings: PasteProcessSettingsUseCase,
        exportObjectMesh: ExportObjectMeshUseCase,
        replaceObjectVolume: ReplaceObjectVolumeUseCase,
        openSimplify: OpenSimplifyUseCase,
        volumeMenu: VolumeMenuUseCase,
        changeVolumeType: ChangeVolumeTypeUseCase,
        replaceAllVolumesUseCase: ReplaceAllVolumesUseCase,
        reloadFromDiskUseCase: ReloadFromDiskUseCase,
        saveProject: SaveProjectUseCase,
        exportGcode: ExportGcodeUseCase,
        exportToolpaths: ExportToolpathsUseCase,
        exportPlateMeshes: ExportPlateMeshesUseCase? = nil,
        selectionMenu: SelectionMenuUseCase? = nil,
        projectLifecycle: ProjectLifecycleUseCase,
        calibrateUseCase: CalibrateUseCase,
        describeCalibrationPrinterUseCase: DescribeCalibrationPrinterUseCase,
        addModelToPlate: AddModelToPlateUseCase,
        selectPlate: SelectPlateUseCase,
        plateObjects: PlateObjectsUseCase,
        plateJobs: PlateJobsUseCase,
        deletePlate: DeletePlateUseCase,
        lockPlate: LockPlateUseCase,
        renamePlate: RenamePlateUseCase,
        addPrimitive: AddPrimitiveUseCase,
        editLayerHeights: EditLayerHeightsUseCase,
        requestEmboss: RequestEmbossUseCase,
        pickListItem: PickListItemUseCase,
        objectColumns: ObjectListColumnsUseCase,
        canvasRequests: CanvasRequestsUseCase,
        preferences: AppPreferences,
        primitiveSize: PrimitiveSizePrompt? = nil,
        openFiles: OpenFilesUseCase? = nil
    ) {
        self.selectPreset = selectPreset
        self.plateFilaments = plateFilaments
        self.settingsTabs = settingsTabs
        self.customPrinter = customPrinter
        self.setBedShapeUseCase = setBedShape
        self.bedShapeFiles = bedShapeFiles
        self.hostCertificates = hostCertificates
        self.selectPlateObject = selectPlateObject
        self.selectObjectPart = selectObjectPart
        self.addLayerRange = addLayerRange
        self.removeLayerRange = removeLayerRange
        self.selectLayerRange = selectLayerRange
        self.editLayerRange = editLayerRange
        self.copyLayerRanges = copyLayerRanges
        self.objectOrder = objectOrder
        self.setExtruder = setExtruder
        self.describeFlush = describeFlush
        self.setFlush = setFlush
        self.importConfigUseCase = importConfig
        self.exportConfig = exportConfig
        self.presetBundles = presetBundles
        self.setSettingsScope = setSettingsScope
        self.setPlateObjectPrintable = setPlateObjectPrintable
        self.setPlateObjectAutoDrop = setPlateObjectAutoDrop
        self.addPlateInstance = addPlateInstance
        self.removeLastPlateInstances = removeLastPlateInstances
        self.setNumberOfInstances = setNumberOfInstances
        self.placePlateObject = placePlateObject
        self.renamePlateItem = renamePlateItem
        self.editPlateObject = editPlateObject
        self.addObjectPart = addObjectPart
        self.loadObjectVolumes = loadObjectVolumes
        self.removeObjectPart = removeObjectPart
        self.invalidateCutInfo = invalidateCutInfo
        self.cutConnectors = cutConnectors
        self.removePlateInstance = removePlateInstance
        self.clonePlateObjects = clonePlateObjects
        self.separatePlateInstances = separatePlateInstances
        self.fillBedWithInstances = fillBedWithInstances
        self.copyToClipboard = copyToClipboard
        self.pasteFromClipboard = pasteFromClipboard
        self.deletePlateObject = deletePlateObject
        self.printerConnectionUseCase = printerConnection
        self.testPhysicalPrinter = testPhysicalPrinter
        self.browsePrintHosts = browsePrintHosts
        self.listHostPrinters = listHostPrinters
        self.cloudLoginUseCase = cloudLogin
        self.setFlushOption = setFlushOption
        self.copySettings = copySettings
        self.pasteSettings = pasteSettings
        self.exportObjectMesh = exportObjectMesh
        self.replaceObjectVolume = replaceObjectVolume
        self.openSimplify = openSimplify
        self.volumeMenu = volumeMenu
        self.changeVolumeType = changeVolumeType
        self.replaceAllVolumesUseCase = replaceAllVolumesUseCase
        self.reloadFromDiskUseCase = reloadFromDiskUseCase
        self.saveProjectUseCase = saveProject
        self.exportGcodeUseCase = exportGcode
        self.exportToolpathsUseCase = exportToolpaths
        self.exportPlateMeshes = exportPlateMeshes
        self.selectionMenu = selectionMenu
        self.projectLifecycle = projectLifecycle
        self.calibrateUseCase = calibrateUseCase
        self.describeCalibrationPrinterUseCase = describeCalibrationPrinterUseCase
        self.addModelToPlate = addModelToPlate
        self.selectPlate = selectPlate
        self.plateObjects = plateObjects
        self.plateJobs = plateJobs
        self.deletePlate = deletePlate
        self.lockPlate = lockPlate
        self.renamePlate = renamePlate
        self.addPrimitive = addPrimitive
        self.editLayerHeights = editLayerHeights
        self.requestEmboss = requestEmboss
        self.pickListItem = pickListItem
        self.objectColumns = objectColumns
        self.canvasRequests = canvasRequests
        self.preferences = preferences
        self.primitiveSize = primitiveSize
        self.openFiles = openFiles
        canvas = preferences.canvas.value
        filamentsPreferredCount = AppConfigKeys.filamentsAreaPreferredCount(value: nil)
        let plate = observePlate()
        plateState = plate
        state = plate.value.toSidebarUiState()
        bedFiles = bedShapeFiles.map { use in
            BedShapeFileActions(
                loadShape: { await use.loadShape($0) },
                keep: { await use.keep($0, $1) },
                preview: { await use.preview($0) },
                exists: { use.exists($0) }
            )
        } ?? BedShapeFileActions.none
        let paintedKinds = self.paintedKinds
        viewModelScope.launch { @MainActor [weak self] in
            for await next in preferences.canvas.values() { self?.canvas = next }
        }
        // SharingStarted.Eagerly: the count is collected from the start.
        viewModelScope.launch { @MainActor [weak self] in
            let counts = preferences.values.changes(of: {
                AppConfigKeys.filamentsAreaPreferredCount(value: $0[AppConfigKeys.filamentsAreaPreferredCount])
            })
            for await count in counts { self?.filamentsPreferredCount = count }
        }
        // paintingsOf(objects).distinctUntilChanged().map(objectColumns::paintedKinds).
        viewModelScope.launch { @MainActor [objectColumns] in
            for await paintings in plate.changes(of: { paintingsOf($0.objects) }) {
                let kinds = await objectColumns.paintedKinds(paintings)
                if Task.isCancelled { return }
                paintedKinds.update { $0 = kinds }
            }
        }
        // The sidebar's state, kept for the view model's life.
        viewModelScope.launch { @MainActor [weak self] in
            let states = combine(plate, paintedKinds) { state, kinds in
                var next = state.toSidebarUiState()
                next.paintedKinds = kinds
                return next
            }
            for await next in states { self?.state = next }
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// The variable layer height mark of an object's row: the bar opens on the object.
    public func editLayersOf(_ mesh: ScenePath) { editLayerHeights.enableFor(mesh) }

    /// A row picked while several are being picked (ObjectList::fix_multiselection_conflicts()).
    public func pickCopy(_ id: PlateInstanceId, _ copyRow: Bool) { pickListItem.copy(id, copyRow: copyRow) }

    public func pickPart(_ id: ObjectPartId) { pickListItem.part(id) }

    public func pickRange(_ id: LayerRangeId) { pickListItem.range(id) }

    /// The paint columns of an object's row: the tool of the kind opens on the object, or closes.
    public func paint(_ mesh: ScenePath, _ kind: PaintKind) { canvasRequests.paint(mesh, kind) }

    /// The sinking column of an object's row: "Shift objects to bed".
    public func shiftToBed(_ mesh: ScenePath) { objectColumns.shiftToBed(mesh) }

    /// A row activated by a second tap: the 3D view frames the selection.
    public func zoomToSelection() { canvasRequests.zoomToSelection() }

    /// "Text" and "SVG" of the plate menu's "Add Primitive": objects of their own, which the canvas places.
    public func addTextObject() { requestEmboss.addObject(.text) }

    public func addSvgObject() { requestEmboss.addObject(.svg) }

    /// "Edit text" of a row: the canvas's text tool opens on the volume.
    public func editTextOf(_ volume: ObjectPartId) { requestEmboss.edit(volume) }

    /// "Text" of a row's "Add part": the canvas places a text on the object, as without a mouse position.
    public func addTextTo(_ mesh: ScenePath, _ type: VolumeType) { requestEmboss.add(.text, mesh, type) }

    /// "Edit SVG" of a row: the canvas's SVG tool opens on the volume.
    public func editSvgOf(_ volume: ObjectPartId) { requestEmboss.edit(volume) }

    /// "SVG" of a row's "Add part": the canvas asks for the file and places the SVG on the object.
    public func addSvgTo(_ mesh: ScenePath, _ type: VolumeType) { requestEmboss.add(.svg, mesh, type) }

    /// A plate item of the object list: nothing stays selected and the plate becomes current (ObjectList::selection_changed).
    public func choosePlate(_ index: Int) {
        selectPlateObject(nil)
        selectPlate(index)
    }

    /// The settings row of a plate, whose settings the parameter panel then edits.
    public func openPlateSettings(_ index: Int) {
        openSettingsOf(nil)
        selectPlate(index)
    }

    /// The plate menu's "Replace all with 3D files": the objects the list shows under the plate.
    public func replaceAllOnPlate(_ index: Int, _ folder: ExternalDocumentReference) { replaceAllVolumesUseCase.onPlate(index, folder) }

    /// The multi-selection menu's "Replace all with 3D files", from [folder].
    public func replaceAllInSelection(_ folder: ExternalDocumentReference) {
        // Several volumes of one object: those volumes alone.
        let selected = plateState.value.selectedParts()
        let parts = selected.count > 1 ? selected : nil
        if let parts {
            replaceAllVolumesUseCase.volumes(parts.first!.mesh, parts.map(\.index), folder)
        } else {
            replaceAllVolumesUseCase.selected(folder)
        }
    }

    /// The plate menu of the object list (MenuFactory::create_plate_menu) for the current plate.
    public func selectPlateObjects() { plateObjects.selectCurrentPlate() }

    public func selectAllPlates() { plateObjects.selectAll() }

    public func deletePlateObjects() { plateObjects.deleteCurrentPlate() }

    public func arrangePlate(_ index: Int) { plateJobs.arrange(index) }

    public func orientPlate(_ index: Int) { plateJobs.orient(index) }

    public func removePlate(_ index: Int) { deletePlate(index) }

    public func togglePlateLock(_ index: Int) { lockPlate(index) }

    public func setPlateName(_ index: Int, _ name: String) { renamePlate(index, name) }

    /// The menu's Add Primitive, Add Handy models and Add Models.
    /// ObjectList::load_shape_object(): the shape at the size asked for, none when the dialog is cancelled.
    public func addShape(_ shape: String, _ name: String) {
        let primitiveSize = self.primitiveSize
        let addPrimitive = self.addPrimitive
        viewModelScope.launch { @MainActor in
            var size: [Double] = []
            if let primitiveSize {
                guard let asked = await primitiveSize.size(shape) else { return }
                size = asked
            }
            if Task.isCancelled { return }
            addPrimitive(shape, name, size)
        }
    }

    public func addHandyModel(_ model: HandyModel) { addModelToPlate.handy(model) }

    public func addModels(_ documents: [ExternalDocumentReference]) {
        if let openFiles { openFiles.addModels(documents) } else { addModelToPlate(documents) }
    }

    /// Plater::new_project()
    public func newProject() { projectLifecycle.newProject() }

    /// A test of the Calibration menu: its own project, its model and the presets it prints with.
    public func calibrate(_ params: CalibrationParams) { calibrateUseCase(params) }

    /// The flow ratio test of the Calibration menu (Plater::calib_flowrate).
    public func calibrateFlowRate(_ test: FlowRateCalibration) { calibrateUseCase(test) }

    /// What the dialogs of Input Shaping and Cornering read of the printer.
    public func describeCalibrationPrinter() async -> CalibrationPrinterOutcome { await describeCalibrationPrinterUseCase() }

    /// Open Project: the document the user picked opens as a project.
    public func openProject(_ document: ExternalDocumentReference) { addModelToPlate.openProject(document) }

    /// "Save Project" asks for a document first when the project has none to write again.
    public var projectNeedsDocument: Bool { saveProjectUseCase.needsDocument }

    /// Plater::save_project(): into [document] for "Save Project as", into the project's own otherwise.
    public func saveProject(_ document: ExternalDocumentReference? = nil) { saveProjectUseCase(document) }

    /// The project as Android's share sheet takes it, written under [name]; null when it could not be written.
    public func shareProject(_ name: String) async -> ExternalDocumentReference? { await saveProjectUseCase.share(name) }

    /// Plater::export_gcode_3mf() into [document]: the current plate's G-code, or every sliced plate's when [all].
    public func exportSliced(_ document: ExternalDocumentReference, _ all: Bool) {
        let saveProject = saveProjectUseCase
        viewModelScope.launch { @MainActor in _ = await saveProject.exportSliced(document, all: all) }
    }

    /// The name "Export plate sliced file" offers.
    public func slicedName() -> String? { saveProjectUseCase.slicedName() }

    public func slicedNameError() -> String? { saveProjectUseCase.slicedNameError() }

    /// The name "Save Project as" and "Export Generic 3MF" offer (get_export_file(FT_3MF)).
    public func projectFileName(_ untitled: String) -> String { saveProjectUseCase.projectFileName(untitled) }

    /// The File menu's "Export G-code": the name filename_format made, why it could not, and the export.
    public func gcodeName() -> String { exportGcodeUseCase.suggestedName() ?? "plate.gcode" }

    public func gcodeNameError() -> String? { exportGcodeUseCase.nameError() }

    public func exportGcode(_ document: ExternalDocumentReference) {
        let exportGcode = exportGcodeUseCase
        viewModelScope.launch { @MainActor in _ = await exportGcode(document) }
    }

    /// Plater::export_core_3mf() into [document].
    public func exportGeneric(_ document: ExternalDocumentReference) {
        let saveProject = saveProjectUseCase
        viewModelScope.launch { @MainActor in _ = await saveProject.exportGeneric(document) }
    }

    /// "Export all objects as one STL" (or DRC) into [document], or with [selection] "Export as one STL" of the selected objects.
    public func exportAllMeshes(_ format: MeshFormat, _ document: ExternalDocumentReference, selection: Bool = false) {
        let exportPlateMeshes = self.exportPlateMeshes
        viewModelScope.launch { @MainActor in _ = await exportPlateMeshes?.toDocument(format, document, selection: selection) }
    }

    /// "Export all objects as STLs" (or DRCs) into [folder], or with [selection] "Export as STLs" of the selected objects.
    public func exportEachMesh(_ format: MeshFormat, _ folder: ExternalDocumentReference, selection: Bool = false) {
        let exportPlateMeshes = self.exportPlateMeshes
        viewModelScope.launch { @MainActor in _ = await exportPlateMeshes?.toFolder(format, folder, selection: selection) }
    }

    /// The multi-selection menu's items over the selected objects.
    public func selectionActions(
        openSettings: @escaping () -> Void,
        replaceAll: @escaping () -> Void,
        export: @escaping (MeshFormat, Bool) -> Void
    ) -> SelectionMenuActions {
        let plateState = self.plateState
        let copyToClipboard = self.copyToClipboard
        let pasteFromClipboard = self.pasteFromClipboard
        let editPlateObject = self.editPlateObject
        let selectionMenu = self.selectionMenu
        let setSettingsScope = self.setSettingsScope
        let pasteSettings = self.pasteSettings
        let setExtruder = self.setExtruder
        return SelectionMenuActions(
            cut: {
                let copies = plateState.value.selectedCopies()
                if !copies.isEmpty { copyToClipboard.objects(LinkedHashSet(copies), cut: true) }
            },
            copy: {
                let copies = plateState.value.selectedCopies()
                if !copies.isEmpty { copyToClipboard.objects(LinkedHashSet(copies)) }
            },
            paste: { plateState.value.selectedCopies().first.map { pasteFromClipboard($0) } },
            edit: { editPlateObject.selected($0) },
            center: { selectionMenu?.center() },
            drop: { selectionMenu?.drop() },
            delete: { selectionMenu?.delete() },
            setPrintable: { selectionMenu?.setPrintable($0) },
            setAutoDrop: { selectionMenu?.setAutoDrop($0) },
            editProcessSettings: {
                setSettingsScope.objectProcess()
                openSettings()
            },
            pasteProcessSettings: { pasteSettings.selected() },
            setFilament: { setExtruder.selected($0) },
            replaceAll: replaceAll,
            export: export
        )
    }

    /// The multi-selection menu's items over the selected volumes of one object.
    public func volumesActions(openSettings: @escaping () -> Void, replaceAll: @escaping () -> Void = {}) -> VolumesMenuActions {
        let plateState = self.plateState
        let volumeMenu = self.volumeMenu
        let removeObjectPart = self.removeObjectPart
        let editPlateObject = self.editPlateObject
        let setSettingsScope = self.setSettingsScope
        let pasteSettings = self.pasteSettings
        let changeVolumeType = self.changeVolumeType
        let setExtruder = self.setExtruder
        return VolumesMenuActions(
            // The list picks the volumes over the object's first copy.
            center: {
                let parts = plateState.value.selectedParts()
                if let first = parts.first { volumeMenu.centerAll(PlateInstanceId(mesh: first.mesh, instance: 0), parts.map(\.index)) }
            },
            drop: {
                let parts = plateState.value.selectedParts()
                if let first = parts.first { volumeMenu.dropAll(PlateInstanceId(mesh: first.mesh, instance: 0), parts.map(\.index)) }
            },
            delete: {
                let parts = plateState.value.selectedParts()
                // Plater::remove_selected(): the own mesh goes in the same step of Undo.
                let removed = removeObjectPart.all(parts)
                if removed.ownVolume { editPlateObject.deleteOwnVolume(parts.first!.mesh, joined: removed.recorded) }
            },
            edit: { edit in
                let parts = plateState.value.selectedParts()
                if let first = parts.first { editPlateObject.volumes(first.mesh, edit, parts.map(\.index)) }
            },
            replaceAll: replaceAll,
            editProcessSettings: {
                setSettingsScope.objectProcess()
                openSettings()
            },
            pasteProcessSettings: { pasteSettings.selected() },
            changeType: { changeVolumeType.all(plateState.value.selectedParts(), $0) },
            setPreciseSeamType: { changeVolumeType.all(plateState.value.selectedParts(), $0, preserveSubtype: false) },
            setFilament: { setExtruder.selected($0) }
        )
    }

    /// The name "Export all objects as one STL" (or DRC) offers.
    public func allMeshesName(_ format: MeshFormat, _ untitled: String) -> String {
        exportPlateMeshes?.suggestedName(format, untitled) ?? "\(untitled).\(format.extension)"
    }

    /// The name "Export toolpaths as OBJ" offers its OBJ file under.
    public func toolpathsName(_ untitled: String) -> String { exportToolpathsUseCase.suggestedName(untitled) }

    /// "Export toolpaths as OBJ" into [document]: [write] writes what the preview shows; null when it could not.
    public func exportToolpaths(
        _ document: ExternalDocumentReference,
        _ untitled: String,
        _ write: @escaping @Sendable (String) async -> Bool
    ) async -> ExportToolpathsUseCase.Materials? {
        await exportToolpathsUseCase.writeToolpaths(document, untitled) { @Sendable path in await write(path) }
    }

    /// The materials of the toolpaths written, into [document], or dropped for null.
    public func saveToolpathMaterials(_ materials: ExportToolpathsUseCase.Materials, _ document: ExternalDocumentReference?) async -> Bool {
        await exportToolpathsUseCase.saveMaterials(materials, document)
    }

    private let plateState: StateFlow<PlateState>

    /// ObjectList::update_info_items(): the kinds of paint on each object, read off its paintings as they change.
    ///
    /// Kotlin's flow of them, which starts empty (onStart { emit(emptyMap()) }).
    private let paintedKinds = StateFlow<LinkedHashMap<ScenePath, Set<PaintKind>>>([:])

    public private(set) var state: SidebarUiState

    public func choose(_ choice: PresetChoice) { selectPreset(choice) }

    public func chooseBedType(_ value: String) { selectPreset.selectBedType(value) }

    /// The sidebar's extruder cards: a dual card's diameter, a card's flow, a dual card's AMS.
    public func chooseExtruderDiameter(_ extruder: Int, _ diameter: String) { selectPreset.selectExtruderDiameter(extruder, diameter) }

    public func chooseNozzleVolumeType(_ extruder: Int, _ volumeType: Int) { selectPreset.selectNozzleVolumeType(extruder, volumeType) }

    public func setAmsCount(_ extruder: Int, _ ams4: Int, _ ams1: Int) { selectPreset.setAmsCount(extruder, ams4, ams1) }

    public func chooseSettingsScope(_ scope: SettingsScope) { setSettingsScope(scope) }

    /// The filaments of the plate, as OrcaSlicer's sidebar keeps them.
    public func addFilament() { plateFilaments.add() }

    public func removeFilament(_ index: Int) { plateFilaments.remove(index) }

    /// "Merge with" of a slot's menu (Sidebar::change_filament()): [index] leaves, and [into] takes its objects.
    public func mergeFilament(_ index: Int, _ into: Int) { plateFilaments.remove(index, into) }

    /// "Edit" of a slot (Sidebar::edit_filament()): the filament tab edits that slot.
    public func editFilament(_ index: Int) { selectPreset.editFilament(index) }

    public func selectFilament(_ index: Int, _ name: ProfileId) { plateFilaments.select(index, name) }

    public func setFilamentColor(_ index: Int, _ colors: [String], _ gradient: Bool) { plateFilaments.setColor(index, colors, gradient) }

    /// The mixed filaments of the plate (Sidebar::add_mixed_filament() and the rest).
    public func addMixedFilament(_ mix: MixedFilament) { plateFilaments.addMixed(mix) }

    public func editMixedFilament(_ slot: Int, _ mix: MixedFilament) { plateFilaments.editMixed(slot, mix) }

    public func removeAllMixedFilaments() { plateFilaments.removeAllMixed() }

    public func previewMixedFilament(_ mix: MixedFilament) async -> MixedFilamentPreview? { await plateFilaments.preview(mix) }

    /// ColorDecomposeDialog of the filament at [slot], for [preferredType].
    public func colorDecomposition(_ slot: Int, _ preferredType: String) async -> ColorDecomposition? {
        await plateFilaments.decomposition(slot, preferredType)
    }

    /// FilamentPickerDialog's official colours of the filament at [index].
    public func filamentColorCodes(_ index: Int) async -> FilamentColorCodes? { await plateFilaments.colorCodes(index) }

    /// Sidebar::decompose_filament_color() after the dialog's OK.
    public func decomposeColor(_ result: ColorDecomposeResult) { plateFilaments.decompose(result) }

    /// confirm_create_decompose_missing_components()'s "Don't show again", once ticked.
    public func decomposeTipOff() -> Bool { preferences[AppConfigKeys.notShowColorDecomposeMissingComponentTip] == "1" }

    public func turnDecomposeTipOff() {
        let preferences = self.preferences
        viewModelScope.launch { @MainActor in await preferences.set(AppConfigKeys.notShowColorDecomposeMissingComponentTip, "1") }
    }

    /// WipingDialog: the flushing volumes of the plate and what the sheet writes back.
    public func describeFlushVolumes() async -> FlushVolumesOutcome { await describeFlush() }

    public func setFlushVolumes(_ matrix: [Double], _ multipliers: [Double]) { setFlush(matrix, multipliers) }

    /// The plate or one of its objects, as the object list picks what the
    /// settings are of; with [add] the object joins the selection or leaves it.
    public func chooseSettingsTarget(_ id: PlateInstanceId?, add: Bool = false) { selectPlateObject(id, add: add) }

    /// The row of a part, whose own settings the parameter panel then edits.
    public func chooseSettingsPart(_ id: ObjectPartId?) { selectObjectPart(id) }

    /// A row of a part tapped while several items are being picked.
    public func openSettingsOfPart(_ id: ObjectPartId) {
        selectObjectPart(id)
        setSettingsScope(.object)
    }

    /// The height ranges of an object, which the object list edits: a range
    /// after the one [after], or with none ObjectList::layers_editing() of the
    /// "Height range Modifier" item and the "Layers" row.
    public func addRange(_ mesh: ScenePath, _ after: LayerRangeId?) {
        let addLayerRange = self.addLayerRange
        let selectLayerRange = self.selectLayerRange
        let setSettingsScope = self.setSettingsScope
        viewModelScope.launch { @MainActor in
            let added = if after == nil { await addLayerRange.layersEditing(mesh) } else { await addLayerRange(mesh, after) }
            guard let added, !Task.isCancelled else { return }
            selectLayerRange(added)
            setSettingsScope(.object)
        }
    }

    public func removeRange(_ id: LayerRangeId) { removeLayerRange(id) }

    /// ObjectList::remove() of the ranges selected together, and del_layers_from_object() of the "Layers" row.
    public func removeSelectedRanges() { removeLayerRange.selected() }

    public func removeAllRanges(_ mesh: ScenePath) { removeLayerRange.all(mesh) }

    public func chooseSettingsRange(_ id: LayerRangeId?) { selectLayerRange(id) }

    public func openSettingsOfRange(_ id: LayerRangeId) {
        selectLayerRange(id)
        setSettingsScope(.object)
    }

    public func editRange(_ id: LayerRangeId, _ bottom: Double, _ top: Double) { editLayerRange(id, bottom, top) }

    /// A field of the range being edited took the focus, whose plane the 3D view shows solid.
    public func focusRangeField(_ field: LayerRangeEditor) { selectLayerRange.focus(field) }

    public func copyRange(_ id: LayerRangeId) { copyLayerRanges(id) }

    /// ObjectList::can_drop() of an object onto another, and OnDrop() of an object and of a volume.
    public func canMoveObject(_ from: ScenePath, _ to: ScenePath) -> Bool { plateState.value.canMoveObject(from, to) }

    public func moveObject(_ from: ScenePath, _ to: ScenePath) { objectOrder.moveObject(from, to) }

    public func moveVolume(_ mesh: ScenePath, _ from: Int, _ to: Int) { objectOrder.moveVolume(mesh, from, to) }

    public func copyRanges(_ mesh: ScenePath) { copyLayerRanges.all(mesh) }

    public func copySelectedRanges() { copyLayerRanges.selected() }

    /// The filament column of the object list (set_extruder_for_selected_items).
    public func setObjectExtruder(_ mesh: ScenePath, _ extruder: Int) { setExtruder(mesh, extruder) }

    public func setPartExtruder(_ id: ObjectPartId, _ extruder: Int) { setExtruder(id, extruder) }

    public func setRangeExtruder(_ id: LayerRangeId, _ extruder: Int) { setExtruder(id, extruder) }

    /// Import Configs and Export Preset Bundle of the desktop app's File menu.
    public private(set) var configTransfer: ConfigTransferOutcome?

    /// Whether the result that waits is of an export or of an import.
    public private(set) var configExported = false

    /// ConfigsOverwriteConfirmDialog: the preset the import waits for an answer
    /// about, and what the user has answered so far.
    public private(set) var configOverwrite: String?

    @ObservationIgnored private var importDocuments: [ExternalDocumentReference] = []
    @ObservationIgnored private var importAnswers = LinkedHashMap<String, ConfigOverwriteAnswer>()

    /// How many files the import was given, which its result counts (MainFrame::load_config_file()).
    public var configImportFiles: Int { importDocuments.count }

    public func importConfig(_ references: [ExternalDocumentReference]) {
        importDocuments = references
        importAnswers = [:]
        runImport()
    }

    /// Its buttons: the import runs again with the answer.
    public func answerOverwrite(_ answer: ConfigOverwriteAnswer) {
        guard let preset = configOverwrite else { return }
        configOverwrite = nil
        importAnswers[preset] = answer
        runImport()
    }

    public func cancelOverwrite() {
        configOverwrite = nil
    }

    private func runImport() {
        let importConfig = importConfigUseCase
        // Main.immediate reads them as the coroutine starts.
        let documents = importDocuments
        let answers = importAnswers
        viewModelScope.launch { @MainActor [weak self] in
            self?.configExported = false
            let outcome = await importConfig(documents, answers)
            guard let self, !Task.isCancelled else { return }
            switch outcome {
            case .overwrite(let overwrite): configOverwrite = overwrite.preset
            default: configTransfer = outcome
            }
        }
    }

    /// ExportConfigsDialog: what it offers for an export kind.
    public func configExportOptions(_ kind: ConfigExportKind) async -> ConfigExportOptionsOutcome { await exportConfig.options(kind) }

    public func exportConfigs(_ kind: ConfigExportKind, _ names: [String], _ folder: ExternalDocumentReference) {
        let exportConfig = self.exportConfig
        viewModelScope.launch { @MainActor [weak self] in
            self?.configExported = true
            let outcome = await exportConfig(kind, names, folder)
            guard let self, !Task.isCancelled else { return }
            configTransfer = outcome
        }
    }

    public func dismissConfigTransfer() {
        configTransfer = nil
    }

    /// PresetBundleDialog: the bundles it lists.
    public func listPresetBundles() async -> PresetBundlesOutcome { await presetBundles.list() }

    /// Its "Delete bundle", which runs on if the dialog closes meanwhile.
    public func deletePresetBundle(_ id: String) async -> PresetBundlesOutcome {
        let presetBundles = self.presetBundles
        let viewModelScope = self.viewModelScope
        // viewModelScope.async { }.await(): the deletion is the scope's, whatever becomes of the caller.
        return await withCheckedContinuation { continuation in
            viewModelScope.launch { continuation.resume(returning: await presetBundles.delete(id)) }
        }
    }

    /// The settings row of the object list: the item and its settings are shown.
    public func openSettingsOf(_ id: PlateInstanceId?) {
        selectPlateObject(id)
        setSettingsScope(.object)
    }

    public func setObjectPrintable(_ id: PlateInstanceId, _ printable: Bool) { setPlateObjectPrintable(id, printable) }

    /// The check box of an object's row: every copy of it.
    public func setWholeObjectPrintable(_ mesh: ScenePath, _ printable: Bool) { setPlateObjectPrintable.all(mesh, printable) }

    public func toggleFlushOption(_ mesh: ScenePath, _ option: FlushOption) { setFlushOption(mesh, option) }

    /// ObjectList::switch_to_object_process(): the item is selected and its own settings are shown, with the tip of it.
    public func editProcessSettings(_ item: SettingsItem) {
        switch item {
        case .object(let object): selectPlateObject(PlateInstanceId(mesh: object.mesh))
        case .volume(let volume): selectObjectPart(volume.id)
        case .layer(let layer): selectLayerRange(layer.id)
        }
        setSettingsScope.objectProcess()
    }

    public func copyProcessSettings(_ item: SettingsItem) { copySettings(item) }

    public func pasteProcessSettings(_ item: SettingsItem) { pasteSettings(item) }

    /// "Export as one STL/DRC" of the object into the document the user picked.
    public func exportMesh(_ mesh: ScenePath, _ format: MeshFormat, _ document: ExternalDocumentReference) {
        let exportObjectMesh = self.exportObjectMesh
        viewModelScope.launch { @MainActor in _ = await exportObjectMesh(mesh, format, document) }
    }

    /// "Simplify Model": the gizmo opens on the canvas, over the whole object or one of its volumes.
    public func simplifyObject(_ mesh: ScenePath) { openSimplify.ofObject(PlateInstanceId(mesh: mesh), wholeObject: true) }

    public func simplifyVolume(_ id: ObjectPartId) { openSimplify.ofVolume(id) }

    /// The part menu's Center, Drop and Mirror of the volume, over the object's first copy as the list picks it.
    public func centerVolume(_ id: ObjectPartId) { volumeMenu.center(PlateInstanceId(mesh: id.mesh, instance: 0), id.index) }

    public func dropVolume(_ id: ObjectPartId) { volumeMenu.drop(PlateInstanceId(mesh: id.mesh, instance: 0), id.index) }

    public func mirrorVolume(_ id: ObjectPartId, _ axis: Axis) { volumeMenu.mirror(PlateInstanceId(mesh: id.mesh, instance: 0), id.index, axis) }

    /// "Change type" of a volume.
    public func setVolumeType(_ id: ObjectPartId, _ type: VolumeType) { changeVolumeType(id, type) }

    /// "Precise Seam Type" of a Precise Seam modifier: the subtype as picked.
    public func setPreciseSeamType(_ id: ObjectPartId, _ type: VolumeType) { changeVolumeType(id, type, preserveSubtype: false) }

    /// "Replace all with 3D files" from the folder the user picked.
    public func replaceAllVolumes(_ copy: PlateInstanceId, _ folder: ExternalDocumentReference) { replaceAllVolumesUseCase(copy, folder) }

    /// "Replace 3D file": the volume takes the mesh of the document the user picked.
    public func replaceVolume(_ copy: PlateInstanceId, _ volume: Int, _ document: ExternalDocumentReference) {
        replaceObjectVolume(copy, volume, document)
    }

    /// replace_with_stl() and replace_all_with_stl() before their dialogs
    /// open: check_gizmos_closed_except(Undefined), which says so otherwise.
    public func toolsClosedForReplace() -> Bool { replaceObjectVolume.toolsClosed() }

    /// Plater::reload_from_disk() of the object's volumes, or of its volume [volume].
    public func reloadFromDisk(_ mesh: ScenePath, _ volume: Int?) { reloadFromDiskUseCase(mesh, volume) }

    /// Plater::reload_all_from_disk()
    public func reloadAll() { reloadFromDiskUseCase.all() }

    public func setObjectAutoDrop(_ id: PlateInstanceId, _ autoDrop: Bool) { setPlateObjectAutoDrop(id, autoDrop) }

    /// The Auto Drop of an object's row: every copy.
    public func setWholeObjectAutoDrop(_ mesh: ScenePath, _ autoDrop: Bool) { setPlateObjectAutoDrop.wholeObject(mesh, autoDrop) }

    /// Plater::increase_instances(), decrease_instances() and set_number_of_copies().
    public func addInstance(_ mesh: ScenePath) { addPlateInstance(mesh) }

    public func removeInstance(_ mesh: ScenePath) { removeLastPlateInstances(mesh) }

    public func setInstances(_ mesh: ScenePath, _ number: Int) { setNumberOfInstances(mesh, number) }

    /// Selection::erase() of one copy.
    public func removeObjectCopy(_ id: PlateInstanceId) { removePlateInstance(id) }

    /// "Fill bed with instances" of the whole object, which the list selects.
    public func fillBed(_ mesh: ScenePath) { fillBedWithInstances(mesh) }

    /// ObjectList::split_instances() of those copies of the object.
    public func setAsIndividual(_ mesh: ScenePath, _ instances: Set<Int>) { separatePlateInstances(mesh, instances) }

    /// MenuFactory::instance_menu() over a copy: the selected copies of its object, or the copy alone.
    public func setAsIndividualOver(_ id: PlateInstanceId) { separatePlateInstances.overCopy(id) }

    /// Cut and Copy of copies of objects, and of volumes of an object over one of its copies.
    public func copyObjects(_ copies: LinkedHashSet<PlateInstanceId>, _ cut: Bool) { copyToClipboard.objects(copies, cut: cut) }

    public func copyVolumes(_ id: PlateInstanceId, _ volumes: Set<Int>, _ cut: Bool) { copyToClipboard.volumes(id, volumes, cut: cut) }

    /// Paste over a copy: the objects the clipboard holds, or its volumes into that object.
    public func paste(_ id: PlateInstanceId) { pasteFromClipboard(id) }

    /// The clone dialog's OK for the whole object, with every copy of it.
    public func clone(_ mesh: ScenePath, _ count: Int, _ arrange: Bool) {
        guard let target = state.objects.first(where: { $0.mesh == mesh }) else { return }
        clonePlateObjects(LinkedHashSet(target.instances.indices.map { PlateInstanceId(mesh: mesh, instance: $0) }), count, arrange)
    }

    /// The object menu's Center, Drop and Mirror.
    public func manipulate(_ id: PlateInstanceId, _ manipulation: Manipulation) { placePlateObject(id, manipulation) }

    /// ObjectList::rename_item()
    public func rename(_ mesh: ScenePath, _ name: String) { renamePlateItem(mesh, name) }

    public func renamePart(_ id: ObjectPartId, _ name: String) { renamePlateItem(id, name) }

    /// The object menu's commands that change meshes.
    public func editObject(_ mesh: ScenePath, _ edit: ObjectEdit, _ volume: Int?) { editPlateObject(mesh, edit, volume) }

    /// ObjectList::load_generic_subobject(): the shape at the size asked for, none when the dialog is cancelled.
    public func addPart(_ mesh: ScenePath, _ shape: String, _ type: VolumeType, _ name: String) {
        let primitiveSize = self.primitiveSize
        let addObjectPart = self.addObjectPart
        viewModelScope.launch { @MainActor in
            var size: [Double] = []
            if let primitiveSize {
                guard let asked = await primitiveSize.size(shape) else { return }
                size = asked
            }
            if Task.isCancelled { return }
            addObjectPart(mesh, shape, type, name, size)
        }
    }

    /// ObjectList::load_subobject() of the documents the file picker gave.
    public func loadPart(_ mesh: ScenePath, _ type: VolumeType, _ documents: [ExternalDocumentReference]) {
        loadObjectVolumes(mesh, type, documents)
    }

    /// ObjectList::del_subobject_item() of a volume: the object's own mesh goes through the engine.
    public func removePart(_ id: ObjectPartId) {
        if id.index == 0 { editPlateObject.deleteOwnVolume(id.mesh) } else { removeObjectPart(id) }
    }

    /// "Invalidate cut info" of an object's menu.
    public func invalidateCutInfoOf(_ mesh: ScenePath) { invalidateCutInfo(mesh) }

    /// The "Cut connectors" item: picked, deleted, given a filament.
    public func selectCutConnectors(_ copy: PlateInstanceId) { cutConnectors.select(copy) }

    public func deleteCutConnectors(_ mesh: ScenePath) { cutConnectors.delete(mesh) }

    public func setConnectorsExtruder(_ mesh: ScenePath, _ extruder: Int) { setExtruder.connectors(mesh, extruder) }

    public func deleteObject(_ mesh: ScenePath) { deletePlateObject(mesh) }

    public func resolvePresetChange(_ action: PresetChangeAction, _ unticked: [String]) { selectPreset.resolve(action, unticked) }

    public func savePresetChange(_ save: PresetSave, _ unticked: [String]) { selectPreset.save(save, unticked) }

    public func cancelPresetChange() { selectPreset.cancelPresetChange() }

    public func requestSettings(_ kind: PresetKind, _ request: SettingsRequest) { settingsTabs.request(kind, request) }

    public func answerSettingsQuestion(_ kind: PresetKind, _ yes: Bool) { settingsTabs.answer(kind, yes: yes) }

    public func dismissSettingsNotice(_ kind: PresetKind) { settingsTabs.dismissNotice(kind) }

    public func settingTooltip(_ kind: PresetKind, _ id: String) async -> [OrcaText] { await settingsTabs.tooltip(kind, id) }

    public func checkPresetName(_ kind: PresetKind, _ name: String) async -> PresetNameOutcome { await settingsTabs.checkPresetName(kind, name) }

    public func compatiblePresetChoices(_ kind: PresetKind, _ key: String) async -> PresetNamesOutcome {
        await settingsTabs.compatiblePresetChoices(kind, key)
    }

    /// EditGCodeDialog: the G-code of a setting with the placeholders, and what a placeholder is.
    public func gcodePlaceholders(_ kind: PresetKind, _ key: String) async -> GcodePlaceholdersOutcome {
        await settingsTabs.gcodePlaceholders(kind, key)
    }

    public func gcodePlaceholder(_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo { await settingsTabs.gcodePlaceholder(key, presets) }

    /// CreatePrinterPresetDialog: what its pages offer for what they are filled in with.
    public func printerOptions(_ request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome { await customPrinter.options(request) }

    /// PhysicalPrinterDialog's Browse button for the HTTPS CA file: the path of the kept copy.
    public func keepCaFile(_ document: ExternalDocumentReference) async -> String? { await hostCertificates?.keep(document) }

    /// load_texture() and load_model_stl() of the dialog: the file kept for the printer.
    public func keepPrinterBedFile(_ document: ExternalDocumentReference, _ texture: Bool) async -> BedFileOutcome {
        await bedShapeFiles?.keepForPrinter(document, texture) ?? .failure(BedFileOutcome.Failure(message: "Invalid file format."))
    }

    public private(set) var printerQuestion: SettingsDialog?

    /// The dialog's message box ("Info").
    public private(set) var printerMessage: String?

    /// The page of the dialog: the second shows once the first page's OK is through.
    public private(set) var printerPage = 1

    /// Whether the dialog is open. Upstream runs it modally and ends it only
    /// once the printer is created, so a question answered with Cancel comes
    /// back to the pages the user has filled in.
    public private(set) var creatingPrinter = false

    /// CreatePresetSuccessfulDialog, which follows the dialog once the printer is made.
    public private(set) var printerCreated = false

    @ObservationIgnored private var pendingPrinter: CreatePrinterRequest?
    @ObservationIgnored private var pendingPrinterCheck = false
    @ObservationIgnored private var printerAnswers = LinkedHashMap<String, Bool>()

    public func openCreatePrinter() {
        creatingPrinter = true
        printerPage = 1
    }

    public func closeCreatePrinter() {
        creatingPrinter = false
        printerPage = 1
        printerQuestion = nil
        printerMessage = nil
        pendingPrinter = nil
        printerAnswers = [:]
    }

    /// The first page's OK (validate_input_valid()).
    public func checkPrinterPage(_ request: CreatePrinterRequest) { runPrinterRequest(request, check: true) }

    /// The second page's Return.
    public func returnToPrinterPage() {
        printerPage = 1
    }

    public func createPrinter(_ request: CreatePrinterRequest) { runPrinterRequest(request, check: false) }

    public func dismissPrinterMessage() {
        printerMessage = nil
    }

    public func dismissPrinterCreated() {
        printerCreated = false
    }

    /// The question's Yes or Cancel: the request runs again with the answer.
    public func answerPrinterQuestion(_ yes: Bool) {
        guard let question = printerQuestion else { return }
        printerQuestion = nil
        printerAnswers[question.id] = yes
        if yes { runPrinterRequest() } else { pendingPrinter = nil }
    }

    private func runPrinterRequest(_ request: CreatePrinterRequest, check: Bool) {
        pendingPrinter = request
        pendingPrinterCheck = check
        printerAnswers = [:]
        runPrinterRequest()
    }

    private func runPrinterRequest() {
        guard let request = pendingPrinter else { return }
        let check = pendingPrinterCheck
        let customPrinter = self.customPrinter
        // Main.immediate reads them as the coroutine starts.
        let answers = printerAnswers
        viewModelScope.launch { @MainActor [weak self] in
            let outcome = if check { await customPrinter.check(request, answers) } else { await customPrinter.create(request, answers) }
            guard let self, !Task.isCancelled else { return }
            switch outcome {
            case .question(let question): printerQuestion = question.question
            case .failure(let failure):
                pendingPrinter = nil
                printerMessage = failure.message.isEmpty ? nil : failure.message
            case .success(let success):
                pendingPrinter = nil
                if check && success.name.isEmpty {
                    // data_init() and show_page2()
                    printerPage = 2
                } else if check {
                    // The system printer the user switched to: EndModal(wxID_CANCEL).
                    closeCreatePrinter()
                } else {
                    closeCreatePrinter()
                    printerCreated = true
                }
            }
        }
    }

    /// Search::OptionsSearcher: every setting the preset tabs show.
    public func searchCatalog() async -> SearchCatalogOutcome { await settingsTabs.searchCatalog() }

    /// The Connection button of the sidebar's printer title (Plater's
    /// m_printer_connect): the printer's host on its edited preset.
    public func printerConnection() async -> PrinterConnectionOutcome { await printerConnectionUseCase() }

    /// PhysicalPrinterDialog's OK: the host on the edited printer preset, which is saved as [name].
    public func savePrinterConnection(_ settings: ModelSettings, _ name: String) {
        settingsTabs.request(.printer, .saveConnection(SettingsRequest.SaveConnection(settings: settings, name: name)))
    }

    public func checkPrinterName(_ name: String) async -> PresetNameOutcome { await settingsTabs.checkPresetName(.printer, name) }

    public func testNetworkPrinter(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome { await testPhysicalPrinter(printer) }

    /// PhysicalPrinterDialog's Browse button: BonjourDialog's lookup of OctoPrint's service.
    public func lookupPrintHosts() -> AsyncStream<[BonjourReply]> { browsePrintHosts.lookup() }

    /// PhysicalPrinterDialog's Browse button for Creality's firmware (CrealityDiscoveryDialog).
    public func scanCrealityPrinters() async -> [CrealityHost] { await browsePrintHosts.scanCreality() }

    /// The Test button's login of a cloud host outside the app (OAuthDialog).
    public func cloudLogin(_ printer: PhysicalPrinter, _ openPage: @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome {
        await cloudLoginUseCase(printer, openPage)
    }

    public func cloudLoggedIn(_ printer: PhysicalPrinter) async -> Bool { await cloudLoginUseCase.isLoggedIn(printer) }

    /// PhysicalPrinterDialog's Log Out button.
    public func cloudLogOut(_ printer: PhysicalPrinter) async { await cloudLoginUseCase.logOut(printer) }

    /// PhysicalPrinterDialog's Browse button for Flashforge (Flashforge::discover_printers()).
    public func discoverFlashforge() async -> FlashforgeDiscoveryOutcome { await browsePrintHosts.discoverFlashforge() }

    /// PhysicalPrinterDialog's Refresh button: the printers of a server that serves several.
    public func hostPrinters(_ printer: PhysicalPrinter) async -> HostPrintersOutcome { await listHostPrinters(printer) }

    /// DiffPresetDialog: the presets of either side, and what the selected ones differ in.
    public func comparePresets(_ left: ComparedPresets, _ right: ComparedPresets, _ showAll: Bool) async -> PresetComparisonOutcome {
        await settingsTabs.comparePresets(left, right, showAll)
    }

    /// Its Transfer button: the chosen values move into the right presets.
    public func transferPresetOptions(_ transfers: [PresetTransfer]) { selectPreset.transfer(transfers) }

    /// BedShapeDialog: the printable area of the edited printer, and the shape it is set to.
    public func bedShape() async -> BedShapeOutcome { await settingsTabs.bedShape() }

    /// Tab::m_extruder_sync's button: what its dialog offers.
    public func extruderSync(_ kind: PresetKind) async -> ExtruderSyncOutcome { await settingsTabs.extruderSync(kind) }

    public func setBedShape(_ shape: BedShape) async { await setBedShapeUseCase(shape) }

    /// BedShapeDialog's files and drawing.
    public let bedFiles: BedShapeFileActions

    // STOP_TIMEOUT_MILLIS kept Kotlin's state through configuration changes
    // (WhileSubscribed); the state here is collected for the view model's life.
}

extension PlateState {
    /// The plate changes in a way that the desktop app runs in its menus' place
    /// (a load, an edit of the object menu, a preset change), as opposed to the
    /// background slice, which leaves its File menu working.
    fileprivate var busyBesideSlice: Bool {
        var withoutSlice = self
        withoutSlice.slicing = nil
        return withoutSlice.busy
    }

    fileprivate func toSidebarUiState() -> SidebarUiState {
        let groups = LinkedHashMap(grouping: objects, by: { listPlateOf($0) })
        let plates = partPlates().enumerated().map { index, plate in
            ObjectListPlate(
                index: index,
                name: plate.name,
                locked: plate.locked,
                overrides: plate.settings,
                objects: groups[index] ?? [],
                occupied: copies().contains { plateOf($0) == index }
            )
        }
        return SidebarUiState(
            engine: engine,
            presets: presets,
            flushVolumesModified: flushVolumesModified,
            filamentColor: plate?.filamentColor,
            canChoose: profiles != nil && !busy && !objects.contains(where: { $0.placing }),
            changing: changingPresets,
            processSettings: settingsTabs[.print] ?? SettingsTabState(kind: .print),
            presetChange: presetChange,
            settingsScope: settingsScope,
            objects: objects,
            selectedInstances: selectedInstances,
            selectedPart: selectedPart,
            selectedParts: selectedParts(),
            selectedRange: selectedRange,
            selectedRanges: selectedRanges(),
            selectedConnectors: connectorsSelected ? selectedConnectors : nil,
            plateSettings: settingsTabs[.plate] ?? SettingsTabState(kind: .plate),
            objectSettings: settingsTabs[.object] ?? SettingsTabState(kind: .object),
            partSettings: settingsTabs[.part] ?? SettingsTabState(kind: .part),
            rangeSettings: settingsTabs[.layer] ?? SettingsTabState(kind: .layer),
            plate: plate,
            clipboard: clipboard,
            flushing: flushing,
            settingsClipboard: settingsClipboard,
            selectionMenu: selectsSeveralObjects() ? selectionMenuState(self, profiles != nil && !busy, clipboard, settingsClipboard, []) : nil,
            listClipboard: listClipboard,
            simplifying: simplifyTarget != nil,
            projectName: project.name,
            projectDirty: projectDirty,
            canSaveProject: profiles != nil && !busyBesideSlice && previewOnly == nil,
            canStartProject: profiles != nil && !busy,
            // PartPlate::is_slice_result_ready_for_export()
            canExportSliced: profiles != nil && !busyBesideSlice && !objects.isEmpty && result?.printReady == true,
            canExportAllSliced: profiles != nil && !busyBesideSlice && !objects.isEmpty && allSliceResultsReady(),
            canExportModel: profiles != nil && !busyBesideSlice && !objects.isEmpty,
            plates: plates,
            outsideObjects: objects.filter { listPlateOf($0) == nil },
            currentPlate: currentPlate,
            canDeletePlate: canDeletePlate,
            objectProcessHints: objectProcessHints
        )
    }
}

/// A plate item of the object list: the plate at [index], named "Plate N" or
/// "Plate N (name)", with its settings of its own and the objects the list
/// shows under it; [occupied] while a copy stands on it (PartPlate::get_objects).
public struct ObjectListPlate: Hashable, Sendable {
    public var index: Int
    public var name: String
    public var locked: Bool
    public var overrides: ModelSettings
    public var objects: [PlateObject]
    public var occupied: Bool

    public init(
        index: Int,
        name: String = "",
        locked: Bool = false,
        overrides: ModelSettings = ModelSettings(),
        objects: [PlateObject] = [],
        occupied: Bool = false
    ) {
        self.index = index
        self.name = name
        self.locked = locked
        self.overrides = overrides
        self.objects = objects
        self.occupied = occupied
    }
}
