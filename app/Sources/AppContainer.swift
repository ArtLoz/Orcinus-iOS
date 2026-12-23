// Port of :app di/AppContainer.kt of the Android version.

import CoreConcurrency
import CoreModel
import DataNotices
import DataPlate
import Domain
import FeatureAbout
import FeatureDevice
import FeatureHome
import FeatureObjectTable
import FeaturePreferences
import FeaturePrepare
import FeaturePreview
import FeatureProject
import FeatureSettings
import FeatureSetup
import FeatureSidebar
import Foundation
import OSLog
import RenderScene
import SlicingAPI
import SlicingNative
import StorageAPI
import StorageApple
import Synchronization

/// Composition root of the UI process: adapters, the plate repository, and the
/// use cases every screen gets. Created once per process by the Application.
///
/// iOS: Kotlin makes the members in their order as the container is
/// constructed, and a lambda among them reads a member made after it when it
/// runs (`autoSlice`, `profileUpdates`, `projectLifecycle`, `platePresets`).
/// Swift's init gives no closure `self` before every member is set, so these
/// closures reach the container through `this`, which init fills last. The
/// view model factories (prepareViewModel() and the rest, AboutViewModelFactory)
/// come with their features; the objects Kotlin builds inline over the
/// printers' network are AppNetwork.swift's.
@MainActor
final class AppContainer: AboutViewModelFactory {
    /// Kotlin's applicationContext: the app's own directories, which the
    /// Android version's adapters take from the Context.
    private let directories: AppDirectories

    /// Work that must outlive a screen, such as a running slice.
    private let applicationScope = AppScope()

    /// The Android version's RemoteSlicerEngine, which reaches the engine in its
    /// :slicer process (OrcaSlicerService); here the engine runs in the app's
    /// process, on its own thread, and offers every port of SlicingAPI.
    private let engine: NativeSlicerEngine

    // OrcaSlicer's Preferences, which the engine keeps in its app configuration.
    private let appPreferences: AppPreferences

    /// ColorPickerDialog's favorites and palette sidebar, in the engine's app configuration.
    let colorPickerPreferences: ColorPickerPreferences

    /// The app's access to documents, which the recent projects and the model files' documents keep.
    private let documentAccess: AppDocumentAccess

    /// The documents the model files the app copied came from ("Reload from disk").
    private let modelSources: AppModelSources
    private let modelFiles: AppModelFileImporter
    private let plateRepository = InMemoryPlateRepository()
    private let sceneFiles: AppSceneFiles
    private let plateCache: AppPlateCache
    private let inspectModel: InspectModelUseCase

    // The variable layer height, which the canvas's toolbar and the object list open.
    private let editLayerHeights: EditLayerHeightsUseCase
    // GLGizmoEmboss: the phone's fonts, read once, and the menus' requests of the canvas's text tool.
    private let textFonts: TextFontsUseCase
    private let textStyles: TextStylesUseCase
    private let requestEmboss: RequestEmbossUseCase
    // The object list's paint columns and activated rows, which the canvas takes.
    private let canvasRequests: CanvasRequestsUseCase
    // GLGizmoMeasure: the engine keeps the features of the measured volumes while the tool is open.
    private let measureFeatures: MeasureUseCase
    // GLGizmoBrimEars: the engine keeps the first layer of the copy while the tool is open.
    private let brimEarsTool: EditBrimEarsUseCase
    private let placePlateObjects: PlacePlateObjectsUseCase
    // Sidebar::auto_calc_flushing_volumes(), which filament, printer and settings changes ask for.
    private let flushVolumes: UpdateFlushVolumesUseCase
    // Plater::on_config_change() asks "Auto slice after changes", which is built with the slice below.
    // Plater::on_filaments_delete() and on_filament_count_change(): the objects and plates follow the filaments.
    private let filamentRenumbering: PlateFilamentRenumbering
    private let settingsTabs: PresetSettingsTabs
    private let platePresets: PlatePresets
    private let selectPreset: SelectPresetUseCase
    private let applySetup: ApplySetupUseCase

    /// The language the engine was last told, for the messages the app asks it for again in it.
    private let engineLanguage = StateFlow<EngineLanguage?>(nil)

    /// GUI_App::load_language(): the engine's own messages in the language of OrcaSlicer's catalogue the app shows.
    func setEngineLanguage(_ language: EngineLanguage) {
        applicationScope.launch { [engine, engineLanguage] in
            await engine.setLanguage(catalog: language.catalog)
            engineLanguage.update { $0 = language }
        }
    }

    /// Firebase Analytics and Crashlytics, off in Stealth mode as every other online request.
    let telemetry = Telemetry.start()

    /// Whether [startEngineEarly] ran.
    private var engineStarted = false

    /// Starts the engine and the work that follows the plate, once per process,
    /// which loads OrcaSlicer's profiles (the Android version binds the service
    /// of its :slicer process for it). The window calls it as it connects, so a
    /// process iOS launches in the background leaves the engine alone; another
    /// window of the iPad starts nothing again. The app shell calls
    /// [startEngine] again when it composes; a started engine returns at once.
    func startEngineEarly() {
        if engineStarted { return }
        engineStarted = true
        applicationScope.launch { [startEngine] in await startEngine() }
        telemetry.follow(
            appPreferences.values.changes { values in values.isEmpty ? nil : !AppConfigKeys.bool(value: values[AppConfigKeys.stealthMode] ?? "") },
            applicationScope
        )
        // The engine works on the plate the app shows.
        EnginePlateSync(inspector: engine, repository: plateRepository, placePlateObjects: placePlateObjects, applicationScope: applicationScope).start()
        // The wipe tower follows the plate, as the desktop canvas rebuilds it.
        wipeTowerUpdates.start()
        // update_background_process()'s ensure_belt_purge_tower(): a belt printer's purge prisms follow the plates.
        BeltPurgeTowerUpdates(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope).start()
        // The overhangs' angle follows the support settings of the edited presets.
        OverhangUpdates(inspector: engine, repository: plateRepository, applicationScope: applicationScope).start()
        // The center of mass markers weigh the objects while "Center of mass" is on.
        CenterOfMassUpdates(inspector: engine, repository: plateRepository, preferences: appPreferences, applicationScope: applicationScope).start()
        // The colours painted on the objects, which the 3D view draws over them.
        PaintedColorUpdates(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope).start()
        // Sidebar::set_flushing_volume_warning(): the flushing button's mark.
        FlushVolumesWarning(inspector: engine, repository: plateRepository, applicationScope: applicationScope).start()
        // The plate is validated after every change, as the desktop app's background process does.
        PlateValidationUpdates(
            inspector: engine,
            repository: plateRepository,
            preferences: appPreferences,
            language: engineLanguage,
            applicationScope: applicationScope
        ).start()
        // Meshes go once neither the plate, its undo/redo stack nor the clipboard needs them.
        applicationScope.launch { [plateRepository, sceneFiles] in await ObjectMeshRetention(repository: plateRepository, sceneFiles: sceneFiles).run() }
        applicationScope.launch { [plateRepository, sceneFiles] in
            // iOS: ActivityManager.MemoryInfo's totalMem is the device's memory as ProcessInfo tells it.
            let memory = Int64(ProcessInfo.processInfo.physicalMemory)
            await UndoStackMemoryLimit(repository: plateRepository, sceneFiles: sceneFiles, limitBytes: UndoStackMemoryLimit.limitFor(memory)).run()
        }
        // "Auto backup", and the restore of a project an earlier run left.
        projectBackup.start()
        // iOS: a slice goes on for a while in the background, as the slicing service's does.
        slicingBackgroundTask.start(observePlate: observePlate, cancelSlicing: cancelPlateSlicing, scope: applicationScope)
        // iOS: the network service's notification of the uploads.
        uploadBackgroundTask.start(queue: printHostQueue, scope: applicationScope)
    }

    private let slicingBackgroundTask = SlicingBackgroundTask()
    private let uploadBackgroundTask = UploadBackgroundTask()

    let observePlate: ObservePlateUseCase
    // GLCanvas3D's arrange options, which the app configuration keeps.
    private let arrangeSettings: SetArrangeSettingsUseCase
    let startEngine: StartEngineUseCase
    // The desktop app renders the G-code thumbnails with its 3D view's
    // renderer; the app's renderer draws them offscreen before it slices.
    // iOS ends an app that draws with OpenGL ES in the background, and the
    // renderer may be reached then: the next plate of Slice all, an auto slice,
    // and the upload queue's .gcode.3mf render pictures without the screen.
    private let thumbnailRenderer = ThumbnailRenderer()
    private let plateThumbnails: PlateThumbnailRenderer

    /// "Smooth normals", whose volumes the thumbnails are drawn with (GLModel::init_from()).
    nonisolated private func thumbnailSmoothNormals() -> Bool { appPreferences.canvas.value.smoothNormals }

    private let renderThumbnails: RenderThumbnailsUseCase
    let slicePlate: SlicePlateUseCase
    private let sliceAllPlates: SliceAllPlatesUseCase
    /// Plater's IDEX/IQEX parallel mode warnings before the slice button slices.
    let imexSliceWarnings: ImexSliceWarnings
    let sliceAction: SliceActionUseCase
    let setSliceMode: SetSliceModeUseCase
    /// The share sheet for the G-code and the project: the copy whose URL it
    /// takes (Android's FileProvider, whose authority iOS does not have).
    private let fileShare: AppFileShare
    /// MainFrame's recent projects, which the home page lists.
    let recentProjects: RecentProjectsUseCase
    private let saveProject: SaveProjectUseCase
    let projectLifecycle: ProjectLifecycleUseCase

    // PresetUpdater: the system profiles' updates of check-version.orcaslicer.com.
    let profileUpdates: ProfileUpdatesUseCase

    /// SavePresetDialog's check of a name, which the project's questions ask too.
    func checkPresetName(kind: PresetKind, name: String) async -> PresetNameOutcome {
        await engine.checkPresetName(kind: kind, name: name)
    }

    // StepMeshDialog, which a load or a replacement of a STEP file waits for.
    let stepMeshPrompt: StepMeshPrompt
    /// PrimitiveSizeDialog, which the Prepare page and the object list both open.
    let primitiveSizePrompt: PrimitiveSizePrompt

    // TextureImportDialog, which a load of a file with a texture or colours waits for.
    let texturePrompt: TextureImportPrompt

    /// The folder of an OBJ file's MTL files and textures, which a load of it asks for when it cannot read them.
    let objCompanions: ObjCompanionsPrompt

    private let editPlateObject: EditPlateObjectUseCase

    // Plater::load_gcode() and load_gcode_files(): G-code files and exported files the preview shows on their own.
    private let loadGcode: LoadGcodeUseCase
    let addModelToPlate: AddModelToPlateUseCase

    /// Files another app hands over, and "Import Zip Archive".
    let openFiles: OpenFilesUseCase
    private let addPrimitive: AddPrimitiveUseCase
    private let addCalibrationCube: AddCalibrationCubeToPlateUseCase
    private let cancelPlateSlicing: CancelPlateSlicingUseCase
    let autoSlice: AutoSliceUseCase
    let projectBackup: ProjectBackupUseCase
    // Sidebar: the filaments the plate prints with.
    private let plateFilaments: PlateFilamentsUseCase
    private let selectPlateObject: SelectPlateObjectUseCase
    private let selectObjectPart: SelectObjectPartUseCase
    private let setBedShape: SetBedShapeUseCase
    private let configFiles: AppConfigFiles
    // An upload and a login in the browser go on after the app's screen is left.
    private let networkWork = NetworkWork()

    // PrintHost::upload: the sliced G-code goes to the printer over the network.
    private let gcodeSender: any GcodeSender
    let printerConnection: ObservePrinterConnectionUseCase

    // The Device tab's page; Elegoo's LAN page takes the app's language as OrcaSlicer's code, "ru_RU".
    private let devicePage: DevicePageUseCase
    let testPhysicalPrinter: TestPhysicalPrinterUseCase
    private let listHostPrinters: ListHostPrintersUseCase
    private let cloudLogin: CloudLoginUseCase
    // PhysicalPrinterDialog's Browse button: the printers of the local network.
    private let browsePrintHosts: BrowsePrintHostsUseCase
    // PrintHostJobQueue: uploads go out one after another behind the screen, with the network kept for them.
    let printHostQueue: PrintHostJobQueue
    lazy var sendGcode = SendGcodeUseCase(uploader: gcodeSender, repository: plateRepository, queue: printHostQueue, saveProject: saveProject)
    let exportGcode: ExportGcodeUseCase
    let shareGcode: ShareGcodeUseCase
    private let importConfig: ImportConfigUseCase
    private let exportConfig: ExportConfigUseCase
    private let presetBundles: PresetBundlesUseCase
    private let addLayerRange: AddLayerRangeUseCase
    private let removeLayerRange: RemoveLayerRangeUseCase
    private let selectLayerRange: SelectLayerRangeUseCase
    private let editLayerRange: EditLayerRangeUseCase
    private let setExtruder: SetExtruderUseCase
    private let moveWipeTower: MoveWipeTowerUseCase
    private let selectPlate: SelectPlateUseCase
    private let deletePlate: DeletePlateUseCase
    private let lockPlate: LockPlateUseCase
    private let renamePlate: RenamePlateUseCase
    private lazy var plateJobs = PlateJobsUseCase(
        repository: plateRepository,
        selectPlate: selectPlate,
        placePlateObjects: placePlateObjects,
        applicationScope: applicationScope
    )
    private let wipeTowerUpdates: WipeTowerUpdates
    private let setSettingsScope: SetSettingsScopeUseCase
    // The object list of the sidebar and the object menu of the 3D view share them.
    private let placePlateObject: PlacePlateObjectUseCase
    private let setPlateObjectAutoDrop: SetPlateObjectAutoDropUseCase
    private let setPlateObjectPrintable: SetPlateObjectPrintableUseCase
    private let deletePlateObject: DeletePlateObjectUseCase
    private let plateObjects: PlateObjectsUseCase
    private let addPlateInstance: AddPlateInstanceUseCase
    private let addObjectPart: AddObjectPartUseCase
    private let loadObjectVolumes: LoadObjectVolumesUseCase
    private let removeObjectPart: RemoveObjectPartUseCase
    private let removePlateInstance: RemovePlateInstanceUseCase
    private let removeLastPlateInstances: RemoveLastPlateInstancesUseCase
    private let setNumberOfInstances: SetNumberOfInstancesUseCase
    private let renamePlateItem: RenamePlateItemUseCase
    private let clonePlateObjects: ClonePlateObjectsUseCase
    private let separatePlateInstances: SeparatePlateInstancesUseCase
    private let fillBedWithInstances: FillBedWithInstancesUseCase
    private let copyToClipboard: CopyToClipboardUseCase
    private let pasteFromClipboard: PasteFromClipboardUseCase
    private let undoRedoPlate: UndoRedoPlateUseCase
    private let invalidateCutInfo: InvalidateCutInfoUseCase
    private let cutConnectors: CutConnectorsUseCase
    let answerPlateQuestion: AnswerPlateQuestionUseCase
    private let setFlushOption: SetFlushOptionUseCase
    private let openSimplify: OpenSimplifyUseCase
    private let placeObjectVolume: PlaceObjectVolumeUseCase
    private let volumeMenu: VolumeMenuUseCase
    private let changeVolumeType: ChangeVolumeTypeUseCase
    private let replaceAllVolumes: ReplaceAllVolumesUseCase
    private let copyProcessSettings: CopyProcessSettingsUseCase
    private let pasteProcessSettings: PasteProcessSettingsUseCase
    private let exportObjectMesh: ExportObjectMeshUseCase
    private let replaceObjectVolume: ReplaceObjectVolumeUseCase

    /// Reload from disk, whose questions the workspace asks.
    let reloadFromDisk: ReloadFromDiskUseCase
    let dismissPlateNotice: DismissPlateNoticeUseCase
    private let dismissPlateProblem: DismissPlateProblemUseCase

    let appInfo: AppInfo

    /// BedShapeDialog's files: the shape, texture and model of a bed.
    private lazy var bedShapeFiles = BedShapeFilesUseCase(files: AppBedFiles(directories: directories), editor: engine)
    private lazy var hostCertificates = PrintHostCertificateUseCase(files: AppCertificateFiles(directories: directories))

    /// The Project tab's information, in the directory the next save writes into the 3MF file.
    private lazy var projectInfo = ProjectInfoUseCase(files: AppProjectInfoFiles(directories: directories), repository: plateRepository)

    /// The Preferences' "Default page" once OrcaSlicer.conf is read: "0" for Home, "1" for Prepare; null before.
    ///
    /// Kotlin's Flow is cold: every collector gets its own, as every read of this gets its own stream.
    var defaultPage: AsyncStream<String?> {
        appPreferences.values.changes { values in values.isEmpty ? nil : values[AppConfigKeys.defaultPage] ?? "" }
    }

    /// The Preferences' "Show splash screen" once OrcaSlicer.conf is read (GUI_App::on_init_inner() compares with "true"); null before.
    var showSplashScreen: AsyncStream<Bool?> {
        appPreferences.values.changes { values in values.isEmpty ? nil : values[AppConfigKeys.showSplashScreen] == "true" }
    }

    /// An item of the Preferences or of a canvas's View menu, written into OrcaSlicer.conf.
    private lazy var setPreference = SetPreferenceUseCase(
        preferences: appPreferences,
        settingsTabs: settingsTabs,
        presetManager: engine,
        platePresets: platePresets.port,
        repository: plateRepository,
        applicationScope: applicationScope
    )

    /// The canvas section view the Prepare and Preview pages share while the app runs.
    private lazy var sectionViewStore = SectionViewStore()

    /// The canvas menu's "X-Ray" the Prepare and Preview pages share while the app runs.
    private lazy var xrayViewStore = XrayViewStore()

    /// The Speed Dial's pins, run history and footer state, in OrcaSlicer.conf's "speed_dial" section.
    private lazy var speedDialPreferences = SpeedDialPreferences(store: engine)

    // GUI_App::troubleshoot(): the Troubleshoot Center of the Help menu.
    private lazy var troubleshoot = TroubleshootUseCase(
        appInfo: appInfo,
        device: AppDeviceInformation().port,
        engine: engine,
        files: AppTroubleshootFiles(directories: directories),
        repository: plateRepository,
        saveProject: saveProject.save
    )

    // NetworkTestDialog: Help's "Open Network Test" and the Preferences' "Network test".
    private lazy var networkTest = NetworkTestUseCase(appInfo: appInfo, device: AppDeviceInformation().port, probe: appNetworkProbe())

    /// The licence notices of the About page (:data:notices).
    private lazy var noticeCatalog = AboutLibrariesNoticeCatalog(readDefinitions: { AboutLibrariesNoticeCatalog.bundledDefinitions() })

    init() {
        do {
            directories = try AppDirectories.live()
            engine = NativeSlicerEngine(directories: try OrcaAssets.directories())
        } catch {
            // Without Application Support or its resources the app cannot work at all.
            fatalError("The app's directories are unavailable: \(error)")
        }
        appPreferences = AppPreferences(store: engine)
        colorPickerPreferences = ColorPickerPreferences(store: engine)
        documentAccess = AppDocumentAccess(directories: directories)
        modelSources = AppModelSources(directories: directories, documents: documentAccess)
        modelFiles = AppModelFileImporter(directories: directories, sources: modelSources)
        sceneFiles = AppSceneFiles(directories: directories)
        plateCache = AppPlateCache(directories: directories)
        inspectModel = InspectModelUseCase(inspector: engine)

        editLayerHeights = EditLayerHeightsUseCase(editor: engine, repository: plateRepository)
        textFonts = TextFontsUseCase(systemFonts: AppleSystemFonts().port, editor: engine)
        textStyles = TextStylesUseCase(editor: engine, fonts: textFonts, sceneFiles: sceneFiles, repository: plateRepository)
        requestEmboss = RequestEmbossUseCase(repository: plateRepository)
        canvasRequests = CanvasRequestsUseCase(repository: plateRepository)
        measureFeatures = MeasureUseCase(measurer: engine, sceneFiles: sceneFiles, repository: plateRepository)
        brimEarsTool = EditBrimEarsUseCase(editor: engine, repository: plateRepository)
        placePlateObjects = PlacePlateObjectsUseCase(placeModels: PlaceModelsUseCase(inspector: engine), repository: plateRepository, applicationScope: applicationScope)
        flushVolumes = UpdateFlushVolumesUseCase(inspector: engine, repository: plateRepository)
        filamentRenumbering = PlateFilamentRenumbering(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository)
        settingsTabs = PresetSettingsTabs(
            editor: engine,
            presetManager: engine,
            flushVolumes: flushVolumes.update,
            repository: plateRepository,
            applicationScope: applicationScope,
            onConfigChange: { [this] in this.value?.autoSlice.onConfigChange() },
            filamentRenumbering: filamentRenumbering,
            platePresets: { [this] in this.value?.platePresets.port ?? { _, _ in } }
        )
        platePresets = PlatePresets(
            inspector: engine,
            sceneFiles: sceneFiles,
            plateCache: plateCache,
            repository: plateRepository,
            placePlateObjects: placePlateObjects,
            settingsTabs: settingsTabs,
            onConfigChange: { [this] in this.value?.autoSlice.onConfigChange() },
            onPrinterChange: { [this] in this.value?.profileUpdates.printerChanged() }
        )
        selectPreset = SelectPresetUseCase(
            presetManager: engine,
            platePresets: platePresets,
            flushVolumes: flushVolumes.update,
            settingsTabs: settingsTabs,
            repository: plateRepository,
            applicationScope: applicationScope
        )
        applySetup = ApplySetupUseCase(presetManager: engine, platePresets: platePresets, repository: plateRepository, applicationScope: applicationScope) { [this] in
            await this.value?.projectLifecycle.keepPresetChangesForSetup()
        }

        observePlate = ObservePlateUseCase(repository: plateRepository)
        arrangeSettings = SetArrangeSettingsUseCase(repository: plateRepository, store: engine, applicationScope: applicationScope)
        startEngine = StartEngineUseCase(
            getEngineStatus: GetEngineStatusUseCase(engine: engine),
            presetManager: engine,
            platePresets: platePresets,
            sceneFiles: sceneFiles,
            plateCache: plateCache,
            repository: plateRepository,
            preferences: appPreferences
        ) { [this, applicationScope, arrangeSettings, appPreferences] in
            this.value?.profileUpdates.syncAtStartup()
            applicationScope.launch { await arrangeSettings.load() }
            // GUI_App::on_init_inner(): Space opens the Speed Dial by default, which the Preferences then show.
            applicationScope.launch {
                if appPreferences[AppConfigKeys.enableSpeedDial].isEmpty { _ = await appPreferences.set(AppConfigKeys.enableSpeedDial, "true") }
            }
        }
        plateThumbnails = { [thumbnailRenderer, this] objects, plate, origin, colors, sizes, picture, fileFor in
            try await thumbnailRenderer.render(
                objects: objects,
                plate: plate,
                origin: origin,
                filamentColors: colors,
                sizes: sizes,
                picture: picture,
                fileFor: fileFor,
                smoothNormals: this.value?.thumbnailSmoothNormals() ?? false
            )
        }
        renderThumbnails = RenderThumbnailsUseCase(
            engine: engine,
            renderer: plateThumbnails,
            sceneFiles: sceneFiles
        )
        slicePlate = SlicePlateUseCase(
            sliceModel: SliceModelUseCase(engine: engine),
            renderThumbnails: renderThumbnails,
            outputs: AppGcodeOutputs(directories: directories).port,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            applicationScope: applicationScope,
            projectModelName: { [directories] directory in AppProjectInfoFiles(directories: directories).read(directory: directory).modelName }
        )
        sliceAllPlates = SliceAllPlatesUseCase(slicePlate: slicePlate, repository: plateRepository, applicationScope: applicationScope)
        imexSliceWarnings = ImexSliceWarnings(inspector: engine, preferences: appPreferences, repository: plateRepository)
        sliceAction = SliceActionUseCase(
            slicePlate: slicePlate,
            sliceAllPlates: sliceAllPlates,
            repository: plateRepository,
            imexWarnings: imexSliceWarnings,
            applicationScope: applicationScope
        )
        setSliceMode = SetSliceModeUseCase(repository: plateRepository)
        fileShare = AppFileShare(directories: directories)
        recentProjects = RecentProjectsUseCase(
            store: engine,
            preferences: appPreferences,
            documents: documentAccess,
            repository: plateRepository,
            applicationScope: applicationScope
        )
        saveProject = SaveProjectUseCase(
            inspector: engine,
            thumbnails: plateThumbnails,
            sceneFiles: sceneFiles,
            documents: AppDocumentExport(directories: directories),
            repository: plateRepository,
            applicationScope: applicationScope,
            recentProjects: recentProjects.add,
            presetManager: engine,
            files: fileShare.port
        )
        projectLifecycle = ProjectLifecycleUseCase(
            repository: plateRepository,
            saveProject: saveProject,
            presetManager: engine,
            settingsEditor: engine,
            platePresets: platePresets.port,
            applicationScope: applicationScope,
            preferences: appPreferences
        )

        profileUpdates = ProfileUpdatesUseCase(
            updater: engine,
            source: AppProfileUpdateSource(),
            repository: plateRepository,
            platePresets: platePresets.port,
            savePresetChanges: { [projectLifecycle] in await projectLifecycle.savePresetChangesForUpdate() },
            applicationScope: applicationScope
        )

        stepMeshPrompt = StepMeshPrompt(inspector: engine, preferences: appPreferences, repository: plateRepository)
        primitiveSizePrompt = PrimitiveSizePrompt(preferences: appPreferences, store: engine, repository: plateRepository)
        texturePrompt = TextureImportPrompt(
            inspector: engine,
            filaments: { [this] physical, mixed in await this.value?.plateFilaments.addForImport(physical, mixed) ?? false },
            repository: plateRepository,
            applicationScope: applicationScope,
            sceneFiles: sceneFiles,
            presets: engine
        )
        objCompanions = ObjCompanionsPrompt(companions: AppModelCompanions(directories: directories), repository: plateRepository)

        editPlateObject = EditPlateObjectUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)

        loadGcode = LoadGcodeUseCase(
            importModel: ImportModelUseCase(importer: modelFiles),
            inspector: engine,
            presetManager: engine,
            platePresets: platePresets.port,
            outputs: AppGcodeOutputs(directories: directories).port,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            applicationScope: applicationScope,
            newProject: { [projectLifecycle] previewOnly in await projectLifecycle.startNewProject(previewOnly: previewOnly) },
            keepFile: { from, to in
                do {
                    try copyFile(from.value, to.value)
                    return true
                } catch {
                    return false
                }
            }
        )
        addModelToPlate = AddModelToPlateUseCase(
            importModel: ImportModelUseCase(importer: modelFiles),
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            placePlateObjects: placePlateObjects,
            presetManager: engine,
            platePresets: platePresets.port,
            confirmClose: { [projectLifecycle] newProject in await projectLifecycle.confirm(newProject: newProject) },
            applicationScope: applicationScope,
            preferences: appPreferences,
            stepMeshPrompt: stepMeshPrompt,
            editPlateObject: editPlateObject,
            recentProjects: recentProjects.add,
            texturePrompt: texturePrompt,
            loadGcode: loadGcode,
            objCompanions: objCompanions,
            projectPresets: platePresets.projectPort
        )

        openFiles = OpenFilesUseCase(
            documents: AppDocumentExport(directories: directories),
            archives: AppArchiveFiles(directories: directories),
            addModelToPlate: addModelToPlate,
            repository: plateRepository,
            applicationScope: applicationScope,
            loadGcode: loadGcode
        )
        addPrimitive = AddPrimitiveUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)
        addCalibrationCube = AddCalibrationCubeToPlateUseCase(inspectModel: inspectModel, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)
        cancelPlateSlicing = CancelPlateSlicingUseCase(cancelSlice: CancelSliceUseCase(engine: engine), repository: plateRepository, applicationScope: applicationScope)
        autoSlice = AutoSliceUseCase(
            preferences: appPreferences,
            slicePlate: slicePlate,
            cancelSlicing: cancelPlateSlicing,
            repository: plateRepository,
            applicationScope: applicationScope
        )
        projectBackup = ProjectBackupUseCase(
            inspector: engine,
            files: AppProjectBackupFiles(directories: directories),
            preferences: appPreferences,
            repository: plateRepository,
            restore: addModelToPlate.restoreProject,
            applicationScope: applicationScope
        )
        plateFilaments = PlateFilamentsUseCase(
            presetManager: engine,
            platePresets: platePresets,
            flushVolumes: flushVolumes.update,
            repository: plateRepository,
            applicationScope: applicationScope,
            renumbering: filamentRenumbering
        )
        selectPlateObject = SelectPlateObjectUseCase(repository: plateRepository)
        selectObjectPart = SelectObjectPartUseCase(repository: plateRepository)
        setBedShape = SetBedShapeUseCase(settingsTabs: settingsTabs, presetManager: engine, platePresets: platePresets)
        configFiles = AppConfigFiles(directories: directories)

        gcodeSender = AppGcodeSender(files: directories.files, networkWork: networkWork)
        printerConnection = ObservePrinterConnectionUseCase(engine: engine)

        devicePage = DevicePageUseCase(engine: engine, uploader: gcodeSender, preferences: appPreferences) {
            // Java's Locale.getDefault() is Locale.current.
            let locale = Locale.current
            let language = locale.language.languageCode?.identifier ?? ""
            let country = locale.region?.identifier ?? ""
            return country.isEmpty ? language : "\(language)_\(country)"
        }
        testPhysicalPrinter = TestPhysicalPrinterUseCase(uploader: gcodeSender)
        listHostPrinters = ListHostPrintersUseCase(uploader: gcodeSender)
        cloudLogin = CloudLoginUseCase(uploader: gcodeSender)
        browsePrintHosts = BrowsePrintHostsUseCase(discovery: AppPrintHostDiscovery())
        printHostQueue = PrintHostJobQueue(sender: gcodeSender, files: AppUploadFiles(directories: directories), scope: applicationScope) { [networkWork] work in
            await networkWork.keep(AppStrings.networkNotificationUploads) { await work() }
        }
        exportGcode = ExportGcodeUseCase(documents: AppDocumentExport(directories: directories), repository: plateRepository)
        shareGcode = ShareGcodeUseCase(files: fileShare.port, repository: plateRepository)
        importConfig = ImportConfigUseCase(engine: engine, presetManager: engine, configFiles: configFiles, platePresets: platePresets)
        exportConfig = ExportConfigUseCase(engine: engine, configFiles: configFiles)
        presetBundles = PresetBundlesUseCase(engine: engine, presetManager: engine, platePresets: platePresets)
        addLayerRange = AddLayerRangeUseCase(repository: plateRepository, editor: engine)
        removeLayerRange = RemoveLayerRangeUseCase(repository: plateRepository)
        selectLayerRange = SelectLayerRangeUseCase(repository: plateRepository)
        editLayerRange = EditLayerRangeUseCase(repository: plateRepository)
        setExtruder = SetExtruderUseCase(repository: plateRepository)
        moveWipeTower = MoveWipeTowerUseCase(repository: plateRepository)
        selectPlate = SelectPlateUseCase(repository: plateRepository)
        deletePlate = DeletePlateUseCase(repository: plateRepository)
        lockPlate = LockPlateUseCase(repository: plateRepository)
        renamePlate = RenamePlateUseCase(repository: plateRepository)
        wipeTowerUpdates = WipeTowerUpdates(inspector: engine, repository: plateRepository, applicationScope: applicationScope)
        setSettingsScope = SetSettingsScopeUseCase(
            repository: plateRepository,
            objectProcessTipsOff: { [appPreferences] in !appPreferences[AppConfigKeys.doNotShowObjectProcessTips].isEmpty }
        )
        placePlateObject = PlacePlateObjectUseCase(placeModel: PlaceModelUseCase(inspector: engine), repository: plateRepository, applicationScope: applicationScope)
        setPlateObjectAutoDrop = SetPlateObjectAutoDropUseCase(repository: plateRepository, placePlateObject: placePlateObject)
        setPlateObjectPrintable = SetPlateObjectPrintableUseCase(repository: plateRepository)
        deletePlateObject = DeletePlateObjectUseCase(repository: plateRepository)
        plateObjects = PlateObjectsUseCase(repository: plateRepository, deletePlateObject: deletePlateObject)
        addPlateInstance = AddPlateInstanceUseCase(repository: plateRepository, placePlateObject: placePlateObject, selectPlateObject: selectPlateObject)
        addObjectPart = AddObjectPartUseCase(
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            applicationScope: applicationScope,
            modifierTipsOff: { [appPreferences] in !appPreferences[AppConfigKeys.doNotShowModifierTips].isEmpty },
            placePlateObjects: placePlateObjects
        )
        loadObjectVolumes = LoadObjectVolumesUseCase(
            importModel: ImportModelUseCase(importer: modelFiles),
            inspector: engine,
            sceneFiles: sceneFiles,
            stepMeshPrompt: stepMeshPrompt,
            repository: plateRepository,
            applicationScope: applicationScope
        )
        removeObjectPart = RemoveObjectPartUseCase(repository: plateRepository, placePlateObject: placePlateObject)
        removePlateInstance = RemovePlateInstanceUseCase(repository: plateRepository, deletePlateObject: deletePlateObject)
        removeLastPlateInstances = RemoveLastPlateInstancesUseCase(repository: plateRepository, deletePlateObject: deletePlateObject)
        setNumberOfInstances = SetNumberOfInstancesUseCase(
            repository: plateRepository,
            addPlateInstance: addPlateInstance,
            removeLastPlateInstances: removeLastPlateInstances,
            deletePlateObject: deletePlateObject
        )
        renamePlateItem = RenamePlateItemUseCase(repository: plateRepository)
        clonePlateObjects = ClonePlateObjectsUseCase(
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            placePlateObjects: placePlateObjects,
            applicationScope: applicationScope
        )
        separatePlateInstances = SeparatePlateInstancesUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)
        fillBedWithInstances = FillBedWithInstancesUseCase(repository: plateRepository, placePlateObjects: placePlateObjects, applicationScope: applicationScope)
        copyToClipboard = CopyToClipboardUseCase(
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            removeObjectPart: removeObjectPart,
            editPlateObject: editPlateObject,
            applicationScope: applicationScope
        )
        pasteFromClipboard = PasteFromClipboardUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)
        undoRedoPlate = UndoRedoPlateUseCase(repository: plateRepository, placePlateObjects: placePlateObjects, settingsTabs: settingsTabs, applicationScope: applicationScope)
        invalidateCutInfo = InvalidateCutInfoUseCase(repository: plateRepository)
        cutConnectors = CutConnectorsUseCase(repository: plateRepository, invalidateCutInfo: invalidateCutInfo)
        answerPlateQuestion = AnswerPlateQuestionUseCase(
            repository: plateRepository,
            addModelToPlate: addModelToPlate,
            editPlateObject: editPlateObject,
            settingsTabs: settingsTabs,
            deletePlateObject: deletePlateObject,
            copyToClipboard: copyToClipboard,
            invalidateCutInfo: invalidateCutInfo,
            cutConnectors: cutConnectors
        )
        setFlushOption = SetFlushOptionUseCase(repository: plateRepository, settingsTabs: settingsTabs, applicationScope: applicationScope)
        openSimplify = OpenSimplifyUseCase(repository: plateRepository)
        placeObjectVolume = PlaceObjectVolumeUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)
        volumeMenu = VolumeMenuUseCase(inspector: engine, repository: plateRepository, placeObjectVolume: placeObjectVolume, applicationScope: applicationScope)
        changeVolumeType = ChangeVolumeTypeUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope)
        replaceAllVolumes = ReplaceAllVolumesUseCase(
            importModel: ImportModelUseCase(importer: modelFiles),
            folders: AppDocumentFolders(directories: directories),
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            applicationScope: applicationScope,
            stepMeshPrompt: stepMeshPrompt
        )
        copyProcessSettings = CopyProcessSettingsUseCase(repository: plateRepository)
        pasteProcessSettings = PasteProcessSettingsUseCase(editor: engine, repository: plateRepository, settingsTabs: settingsTabs, applicationScope: applicationScope)
        exportObjectMesh = ExportObjectMeshUseCase(
            inspector: engine,
            sceneFiles: sceneFiles,
            documents: AppDocumentExport(directories: directories),
            repository: plateRepository
        )
        replaceObjectVolume = ReplaceObjectVolumeUseCase(
            importModel: ImportModelUseCase(importer: modelFiles),
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            applicationScope: applicationScope,
            stepMeshPrompt: stepMeshPrompt
        )

        reloadFromDisk = ReloadFromDiskUseCase(
            importModel: ImportModelUseCase(importer: modelFiles),
            sources: modelSources,
            documents: documentAccess,
            inspector: engine,
            sceneFiles: sceneFiles,
            repository: plateRepository,
            applicationScope: applicationScope
        )
        dismissPlateNotice = DismissPlateNoticeUseCase(repository: plateRepository, preferences: appPreferences, applicationScope: applicationScope)
        dismissPlateProblem = DismissPlateProblemUseCase(repository: plateRepository)

        appInfo = AppInfo(
            name: AppStrings.appName,
            version: BuildConfig.versionName,
            orcaRelease: BuildConfig.orcaRelease,
            sourceUrl: BuildConfig.sourceUrl.isBlank ? nil : BuildConfig.sourceUrl,
            license: LicenseId(BuildConfig.licenseId),
            orcaCommit: BuildConfig.orcaCommit.isBlank ? nil : BuildConfig.orcaCommit,
            storeUrl: BuildConfig.storeUrl
        )

        this.set(self)
    }

    func prepareViewModel() -> PrepareViewModel {
        PrepareViewModel(
            observePlate: observePlate,
            addModelToPlate: addModelToPlate,
            openFiles: openFiles,
            addPrimitive: addPrimitive,
            addCalibrationCubeToPlate: addCalibrationCube,
            placePlateObject: placePlateObject,
            placePlateObjects: placePlateObjects,
            setPlateObjectAutoDrop: setPlateObjectAutoDrop,
            addPlateInstance: addPlateInstance,
            removePlateInstance: removePlateInstance,
            removeLastPlateInstances: removeLastPlateInstances,
            setNumberOfInstances: setNumberOfInstances,
            addObjectPart: addObjectPart,
            loadObjectVolumes: loadObjectVolumes,
            addLayerRange: addLayerRange,
            selectLayerRange: selectLayerRange,
            setSettingsScope: setSettingsScope,
            setGizmoOpen: SetGizmoOpenUseCase(repository: plateRepository),
            editPlateObject: editPlateObject,
            invalidateCutInfo: invalidateCutInfo,
            clonePlateObjects: clonePlateObjects,
            plateObjects: plateObjects,
            duplicatePlateUseCase: DuplicatePlateUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope),
            separatePlateInstances: separatePlateInstances,
            fillBedWithInstances: fillBedWithInstances,
            setArrangeSettings: arrangeSettings,
            copyToClipboard: copyToClipboard,
            pasteFromClipboard: pasteFromClipboard,
            undoRedoPlate: undoRedoPlate,
            deletePlateObject: deletePlateObject,
            describeFlatteningPlanes: DescribeFlatteningPlanesUseCase(inspector: engine),
            selectPlateObject: selectPlateObject,
            selectObjectPart: selectObjectPart,
            moveTower: moveWipeTower,
            paintObject: PaintObjectUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository),
            sliceAction: sliceAction,
            setSliceMode: setSliceMode,
            cancelPlateSlicing: cancelPlateSlicing,
            dismissPlateProblem: dismissPlateProblem,
            meshBooleans: MeshBooleanUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope),
            placeObjectVolume: placeObjectVolume,
            paintingSection: PaintingSectionUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository),
            describeVolume: DescribeVolumeUseCase(inspector: engine),
            setPlateObjectPrintable: setPlateObjectPrintable,
            setExtruder: setExtruder,
            setFlushOption: setFlushOption,
            enablePaintedFuzzySkin: EnablePaintedFuzzySkinUseCase(repository: plateRepository, settingsTabs: settingsTabs, applicationScope: applicationScope),
            cutObject: CutObjectUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository),
            copyProcessSettings: copyProcessSettings,
            pasteProcessSettings: pasteProcessSettings,
            exportObjectMesh: exportObjectMesh,
            replaceObjectVolume: replaceObjectVolume,
            openSimplify: openSimplify,
            previewSimplify: PreviewSimplifyUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository),
            applySimplifyUseCase: ApplySimplifyUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope),
            replaceAllVolumesUseCase: replaceAllVolumes,
            reloadFromDisk: reloadFromDisk,
            selectPlate: selectPlate,
            addPlate: AddPlateUseCase(repository: plateRepository),
            deletePlate: deletePlate,
            lockPlate: lockPlate,
            renamePlate: renamePlate,
            movePlateToFront: MovePlateToFrontUseCase(repository: plateRepository),
            plateJobs: plateJobs,
            setPlateSettings: SetPlateSettingsUseCase(repository: plateRepository),
            editLayerHeights: editLayerHeights,
            emboss: EmbossUseCase(
                editor: engine,
                inspector: engine,
                sceneFiles: sceneFiles,
                repository: plateRepository,
                importModel: ImportModelUseCase(importer: modelFiles),
                documents: AppDocumentExport(directories: directories)
            ),
            textFonts: textFonts,
            textStyles: textStyles,
            requestEmboss: requestEmboss,
            canvasRequests: canvasRequests,
            removeObjectPart: removeObjectPart,
            measureFeatures: measureFeatures,
            brimEarsTool: brimEarsTool,
            enablePaintedBrim: EnablePaintedBrimUseCase(repository: plateRepository, settingsTabs: settingsTabs, applicationScope: applicationScope),
            takeSnapshot: TakePlateSnapshotUseCase(repository: plateRepository),
            placeInAssembly: PlaceInAssemblyUseCase(repository: plateRepository),
            assemblySection: AssemblySectionUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository),
            volumeMenu: volumeMenu,
            changeVolumeType: changeVolumeType,
            renamePlateItem: renamePlateItem,
            preferences: appPreferences,
            setPreference: setPreference,
            findValidationSetting: FindValidationSettingUseCase(settingsTabs: settingsTabs),
            selectionMenu: SelectionMenuUseCase(
                repository: plateRepository,
                placePlateObject: placePlateObject,
                deletePlateObject: deletePlateObject,
                removePlateInstance: removePlateInstance
            ),
            exportPlateMeshes: ExportPlateMeshesUseCase(
                inspector: engine,
                sceneFiles: sceneFiles,
                documents: AppDocumentExport(directories: directories),
                folders: AppDocumentFolders(directories: directories),
                repository: plateRepository
            ),
            textureDisplacement: TextureDisplacementUseCase(
                editor: engine,
                sceneFiles: sceneFiles,
                repository: plateRepository,
                importModel: ImportModelUseCase(importer: modelFiles),
                filaments: { [plateFilaments] physical, mixed in await plateFilaments.addForImport(physical, mixed) }
            ),
            sectionView: sectionViewStore,
            sectionViewCut: SectionViewCutUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository),
            primitiveSize: primitiveSizePrompt,
            plateImexMode: SetPlateImexModeUseCase(repository: plateRepository),
            imexHeadFilament: SetImexHeadFilamentUseCase(repository: plateRepository),
            xrayView: xrayViewStore
        )
    }

    func previewViewModel() -> PreviewViewModel {
        PreviewViewModel(
            observePlate: observePlate,
            sliceAction: sliceAction,
            setSliceMode: setSliceMode,
            selectSlicedPlate: SelectSlicedPlateUseCase(selectPlate: selectPlate, slicePlate: slicePlate, repository: plateRepository, applicationScope: applicationScope),
            showAllPlatesStats: ShowAllPlatesStatsUseCase(sliceAllPlates: sliceAllPlates, repository: plateRepository),
            printerConnection: printerConnection,
            sendGcode: sendGcode,
            exportGcode: exportGcode,
            shareGcode: shareGcode,
            editLayerGcodes: EditLayerGcodesUseCase(repository: plateRepository),
            preferences: appPreferences,
            setPreference: setPreference,
            recentSendChoices: RecentSendChoicesUseCase(store: engine),
            cancelPlateSlicing: cancelPlateSlicing,
            selectPlateObject: selectPlateObject,
            dismissPlateProblem: dismissPlateProblem,
            openSimplify: openSimplify,
            findValidationSetting: FindValidationSettingUseCase(settingsTabs: settingsTabs),
            saveProject: saveProject,
            sectionView: sectionViewStore,
            xrayView: xrayViewStore
        )
    }

    func deviceViewModel() -> DeviceViewModel {
        DeviceViewModel(observePlate: observePlate, devicePage: devicePage, preferences: appPreferences)
    }

    func homeViewModel() -> HomeViewModel {
        HomeViewModel(recentProjects: recentProjects, projectLifecycle: projectLifecycle, addModelToPlate: addModelToPlate, observePlate: observePlate)
    }

    func projectViewModel() -> ProjectViewModel {
        ProjectViewModel(projectInfo: projectInfo, observePlate: observePlate) { [fileShare] path, name in
            await fileShare.shareable(path: path, name: name)
        }
    }

    /// The language the app shows, which iOS keeps for it.
    let appLanguage = AppleAppLanguage()

    func preferencesViewModel() -> PreferencesViewModel {
        PreferencesViewModel(preferences: appPreferences, setPreference: setPreference, appLanguage: appLanguage.port)
    }

    func speedDialViewModel() -> SpeedDialViewModel {
        SpeedDialViewModel(
            preferences: speedDialPreferences,
            appPreferences: appPreferences,
            setPreference: setPreference,
            settingsTabs: settingsTabs,
            recentProjects: recentProjects,
            addModelToPlate: addModelToPlate,
            observePlate: observePlate
        )
    }

    func sidebarViewModel() -> SidebarViewModel {
        SidebarViewModel(
            observePlate: observePlate,
            selectPreset: selectPreset,
            plateFilaments: plateFilaments,
            settingsTabs: settingsTabs,
            customPrinter: CustomPrinterUseCase(presetManager: engine, platePresets: platePresets),
            setBedShape: setBedShape,
            bedShapeFiles: bedShapeFiles,
            hostCertificates: hostCertificates,
            selectPlateObject: selectPlateObject,
            selectObjectPart: selectObjectPart,
            addLayerRange: addLayerRange,
            removeLayerRange: removeLayerRange,
            selectLayerRange: selectLayerRange,
            editLayerRange: editLayerRange,
            copyLayerRanges: CopyLayerRangesUseCase(repository: plateRepository),
            objectOrder: ObjectOrderUseCase(inspector: engine, sceneFiles: sceneFiles, repository: plateRepository, applicationScope: applicationScope),
            setExtruder: setExtruder,
            describeFlush: DescribeFlushVolumesUseCase(inspector: engine, repository: plateRepository),
            setFlush: SetFlushVolumesUseCase(repository: plateRepository),
            importConfig: importConfig,
            exportConfig: exportConfig,
            presetBundles: presetBundles,
            setSettingsScope: setSettingsScope,
            setPlateObjectPrintable: setPlateObjectPrintable,
            setPlateObjectAutoDrop: setPlateObjectAutoDrop,
            addPlateInstance: addPlateInstance,
            removeLastPlateInstances: removeLastPlateInstances,
            setNumberOfInstances: setNumberOfInstances,
            placePlateObject: placePlateObject,
            renamePlateItem: renamePlateItem,
            editPlateObject: editPlateObject,
            addObjectPart: addObjectPart,
            loadObjectVolumes: loadObjectVolumes,
            removeObjectPart: removeObjectPart,
            invalidateCutInfo: invalidateCutInfo,
            cutConnectors: cutConnectors,
            removePlateInstance: removePlateInstance,
            clonePlateObjects: clonePlateObjects,
            separatePlateInstances: separatePlateInstances,
            fillBedWithInstances: fillBedWithInstances,
            copyToClipboard: copyToClipboard,
            pasteFromClipboard: pasteFromClipboard,
            deletePlateObject: deletePlateObject,
            printerConnection: printerConnection,
            testPhysicalPrinter: testPhysicalPrinter,
            browsePrintHosts: browsePrintHosts,
            listHostPrinters: listHostPrinters,
            cloudLogin: cloudLogin,
            setFlushOption: setFlushOption,
            copySettings: copyProcessSettings,
            pasteSettings: pasteProcessSettings,
            exportObjectMesh: exportObjectMesh,
            replaceObjectVolume: replaceObjectVolume,
            openSimplify: openSimplify,
            volumeMenu: volumeMenu,
            changeVolumeType: changeVolumeType,
            replaceAllVolumesUseCase: replaceAllVolumes,
            reloadFromDiskUseCase: reloadFromDisk,
            saveProject: saveProject,
            exportGcode: exportGcode,
            exportToolpaths: ExportToolpathsUseCase(documents: AppDocumentExport(directories: directories), sceneFiles: sceneFiles, repository: plateRepository),
            exportPlateMeshes: ExportPlateMeshesUseCase(
                inspector: engine,
                sceneFiles: sceneFiles,
                documents: AppDocumentExport(directories: directories),
                folders: AppDocumentFolders(directories: directories),
                repository: plateRepository
            ),
            selectionMenu: SelectionMenuUseCase(
                repository: plateRepository,
                placePlateObject: placePlateObject,
                deletePlateObject: deletePlateObject,
                removePlateInstance: removePlateInstance
            ),
            projectLifecycle: projectLifecycle,
            calibrateUseCase: CalibrateUseCase(
                projectLifecycle: projectLifecycle,
                inspector: engine,
                presetManager: engine,
                platePresets: platePresets.port,
                sceneFiles: sceneFiles,
                repository: plateRepository,
                applicationScope: applicationScope
            ),
            describeCalibrationPrinterUseCase: DescribeCalibrationPrinterUseCase(inspector: engine, repository: plateRepository),
            addModelToPlate: addModelToPlate,
            selectPlate: selectPlate,
            plateObjects: plateObjects,
            plateJobs: plateJobs,
            deletePlate: deletePlate,
            lockPlate: lockPlate,
            renamePlate: renamePlate,
            addPrimitive: addPrimitive,
            editLayerHeights: editLayerHeights,
            requestEmboss: requestEmboss,
            pickListItem: PickListItemUseCase(repository: plateRepository),
            objectColumns: ObjectListColumnsUseCase(sceneFiles: sceneFiles, repository: plateRepository, placePlateObject: placePlateObject),
            canvasRequests: canvasRequests,
            preferences: appPreferences,
            primitiveSize: primitiveSizePrompt,
            openFiles: openFiles
        )
    }

    // The Parameter Table (ObjectTableDialog), which the sidebar and the object menus open.
    func objectTableViewModel() -> ObjectTableViewModel {
        ObjectTableViewModel(
            observePlate: observePlate,
            table: ObjectTableUseCase(
                repository: plateRepository,
                settingsTabs: settingsTabs,
                selectPlateObject: selectPlateObject,
                selectObjectPart: selectObjectPart,
                setPlateObjectPrintable: setPlateObjectPrintable,
                renamePlateItem: renamePlateItem
            ),
            settingsTabs: settingsTabs
        )
    }

    func presetSettingsViewModel(kind: PresetKind) -> PresetSettingsViewModel {
        PresetSettingsViewModel(
            kind: kind,
            observePlate: observePlate,
            selectPreset: selectPreset,
            settingsTabs: settingsTabs,
            setBedShape: setBedShape,
            bedShapeFiles: bedShapeFiles,
            preferences: appPreferences
        )
    }

    func setupWizardViewModel(start: SetupStart) -> SetupWizardViewModel {
        SetupWizardViewModel(
            start: start,
            getSetupPrinters: GetSetupPrintersUseCase(presetManager: engine),
            getSetupFilaments: GetSetupFilamentsUseCase(presetManager: engine),
            applySetup: applySetup,
            customFilaments: CustomFilamentsUseCase(presetManager: engine, platePresets: platePresets),
            saveStealthMode: { [setPreference] enabled in setPreference(AppConfigKeys.stealthMode, String(enabled)) }
        )
    }

    func thirdPartyViewModel() -> ThirdPartyViewModel {
        ThirdPartyViewModel(getComponents: GetThirdPartyComponentsUseCase(catalog: noticeCatalog))
    }

    func componentNoticeViewModel(id: ComponentId) -> NoticeViewModel {
        NoticeViewModel.forComponent(id: id, getComponent: GetThirdPartyComponentUseCase(catalog: noticeCatalog))
    }

    func licenseNoticeViewModel(id: LicenseId) -> NoticeViewModel {
        NoticeViewModel.forLicense(id: id, getLicense: GetLicenseUseCase(catalog: noticeCatalog))
    }

    func troubleshootViewModel() -> TroubleshootViewModel {
        TroubleshootViewModel(troubleshoot: troubleshoot, preferences: appPreferences, setPreference: setPreference)
    }

    func networkTestViewModel() -> NetworkTestViewModel {
        NetworkTestViewModel(networkTest: networkTest)
    }

    // MARK: iOS

    /// -OrcinusTrace: the plate's readiness as it changes, in the log
    /// (subsystem app.orcinus, category Trace), to see in the simulator where
    /// a start stops.
    func traceIfAsked() {
        guard ProcessInfo.processInfo.arguments.contains("-OrcinusTrace") else { return }
        let log = Logger(subsystem: "app.orcinus", category: "Trace")
        applicationScope.launch { [plateRepository] in
            let lines = plateRepository.state.changes { state in
                let presets = state.presets.map { "setupRequired \($0.setupRequired)" } ?? "none"
                return "engine \(state.engine.availability), presets \(presets), plate \(state.plate == nil ? "none" : "described"), objects \(state.objects.count)"
            }
            for await line in lines { log.notice("\(line, privacy: .public)") }
        }
        // What iOS counts against the app and what it still leaves it, whenever it moved by 50 MB: a device closes an app at its limit.
        applicationScope.launch {
            var last = 0
            while !Task.isCancelled {
                let used = Self.memoryFootprint() >> 20
                if abs(used - last) >= 50 {
                    last = used
                    log.notice("memory \(used) MB, left \(os_proc_available_memory() >> 20) MB")
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// phys_footprint of the process, in bytes.
    private nonisolated static func memoryFootprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }

    /// A picked document's lasting reference (DocumentAccess), which the
    /// pickers of the pages take through the documentReference environment value.
    func documentReference(to url: URL) -> ExternalDocumentReference {
        documentAccess.reference(to: url)
    }

    /// The container for the closures its members are made with, which reach
    /// it once it is made, as Kotlin's lambdas reach `this`.
    private let this = WeakReference<AppContainer>()

    /// The engine for the check screens of stage M0 (GLCheckScreen,
    /// EngineCheckScreen), which the Android version does not have.
    var checkScreensEngine: NativeSlicerEngine { engine }
}

/// A reference that does not keep its object, set once the object is made.
private final class WeakReference<Value: AnyObject & Sendable>: Sendable {
    private struct Box {
        weak var value: Value?
    }

    private let box = Mutex(Box())

    var value: Value? { box.withLock { $0.value } }

    func set(_ value: Value) {
        box.withLock { $0.value = value }
    }
}

/// The Android version's BuildConfig, which Gradle writes from the submodule's
/// lock file and the build's properties. Here the build copies the lock file
/// into the bundle, and Info.plist carries the version and the source's address.
private enum BuildConfig {
    /// versionName: MARKETING_VERSION, and in a debug build the debug build
    /// type's versionNameSuffix "-debug": the About page tells a debug build
    /// from a release of the same version.
    static var versionName: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        #if DEBUG
        return version + "-debug"
        #else
        return version
        #endif
    }

    /// The OrcaSlicer release the build bundles, from the submodule's lock file, without the tag's "v".
    static let orcaRelease: String = {
        let release = orcaLock?.release ?? ""
        return release.hasPrefix("v") ? String(release.dropFirst()) : release
    }()

    /// The commit of that release, which the Troubleshoot Center shows as the build.
    static let orcaCommit: String = orcaLock?.commit ?? ""

    /// The public repository with the source code of this build, shown on the
    /// About page: the build setting ORCINUS_SOURCE_URL (orcinus.sourceUrl of
    /// the Android build), empty for a build without one.
    static var sourceUrl: String {
        Bundle.main.object(forInfoDictionaryKey: "OrcinusSourceURL") as? String ?? ""
    }

    static let licenseId = "AGPL-3.0-only"

    /// The app's page in the store, where it is rated and which a user shares:
    /// the Android version's https://play.google.com/store/apps/details?id=<application id>.
    // iOS: the app has no App Store listing yet, so it has no page: nil hides
    // "Rate" and "Share" on the About page. With a listing, its page is
    // https://apps.apple.com/app/id<the number App Store Connect gives the app>,
    // and the two rows want iOS's own wording in strings-ios (they name Google
    // Play and Android).
    static let storeUrl: String? = nil

    /// upstream/orca.lock.json, which the build copies into the bundle.
    private struct OrcaLock: Decodable {
        var release: String
        var commit: String?
    }

    private static let orcaLock: OrcaLock? = Bundle.main.url(forResource: "orca.lock", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(OrcaLock.self, from: $0) }
}
