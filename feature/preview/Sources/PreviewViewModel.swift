// Port of :feature:preview PreviewViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation
import Synchronization

public struct PreviewUiState: Sendable {
    /// The printer's plate for the 3D view; null until the engine described it.
    public var plate: PlateDescription?
    public var result: PlateSliceResult?
    public var canSlice: Bool
    /// What the slice button slices, and whether it can now (MainFrame::get_enable_slice_status).
    public var sliceMode: SliceMode
    public var sliceEnabled: Bool
    /// The codes the layer slider put on the layers.
    public var layerGcodes: [LayerGcode]
    /// The colour of every filament of the plate, "#RRGGBB".
    public var filamentColors: [String]
    /// How far the slice that is running has got, from 0 to 1; null when nothing is being sliced.
    public var slicingProgress: Float?
    /// The slice that runs, its status text, and whether it is being cancelled (SlicingProgressNotification).
    public var slicingJob: SliceJobId?
    public var slicingDetail: String?
    public var slicingCancelling: Bool
    /// PlateState.slicesCompleted, which "Slice ok." follows.
    public var slicesCompleted: Int
    /// Where every plate stands (PartPlateList), and the one whose G-code the preview shows.
    public var plateOrigins: [Point2]
    public var currentPlate: Int
    /// PartPlate::get_bed_type() of the current plate, whose pictures a Bambu Lab plate shows.
    public var bedType: String?
    /// Plater::priv::set_current_panel()'s enable_select_plate_toolbar(): the
    /// plate bar of several plates, but not of a G-code file nor of an exported
    /// file of one sliced plate.
    public var plateBar: Bool
    /// Another plate can be shown: nothing is being sliced or changed.
    public var canSelectPlate: Bool
    /// The plates' names, empty for one the user did not name.
    public var plateNames: [String]
    /// The IDEX/IQEX mode every plate prints in (PartPlate::get_effective_imex_mode()), whose zones it shows.
    public var plateImexModes: [String]
    /// An IDEX/IQEX printer (is_imex), whose View menu offers its toolhead.
    public var imexPrinter: Bool
    /// GCodeViewer::render_markers()' plan of the current plate's mode: the
    /// markers of its secondary carriages; nil while it prints with one.
    public var imexMarkerPlan: ImexMarkerPlan?
    /// effective_physical_extruder_map() and the current plate's imex_head_filament_map, which a carriage's filament colour is resolved with.
    public var imexPhysicalExtruderMap: [Int]
    public var imexHeadFilamentMap: LinkedHashMap<Int, Int>
    /// The all plates stats item of the plate bar; null while there is none.
    public var allPlates: AllPlatesStats?
    /// "Slice all" can start, which the all plates stats item does.
    public var canSliceAll: Bool
    /// GCodeViewer::load_shells(): the objects the print holds, each with the height its raft lifts it to.
    public var shells: [(first: PlateObject, second: Double)]
    /// PlateState.exportFinished: the file the last export wrote, while its notification shows.
    public var exportFinished: String?
    /// PlateState.simplifySuggestions: the objects advised to be simplified.
    public var simplifySuggestions: [PlateObject]
    /// PlateState.profileUpdates: "Configuration can update now." shows while it is notified.
    public var profileUpdates: ProfileUpdatesNotice?
    /// PlateState.profileUpdatesInstalled: the packages a forced update installed.
    public var profileUpdatesInstalled: [ProfileUpdate]
    /// The preview-only mode of a G-code file or an exported file the preview shows; null for none.
    public var previewOnly: PreviewOnlyKind?
    /// The file whose G-code load_gcode() or load_gcode_files() reads while the preview waits for it (wxBusyCursor).
    public var gcodeLoading: String?
    /// IMToolbarItem::SliceState of every plate of the plate bar.
    public var plateSlices: [PlateSlice]
    /// The notifications NotificationManager keeps while the preview shows
    /// (set_in_preview()): the validation error, the objects laid over the
    /// plate's boundary, the warnings of the plate's filaments and the plate's
    /// problem; the plater warnings, the validation warning, the plates'
    /// information and the objects' hide.
    public var validationError: PreviewValidationError?
    public var clashedObjects: [PlateObject]
    /// The plates' collision volume previews (PartPlate::render_exclusion_volume_previews()):
    /// the height every plate's prisms rise to and the nozzles' border colours.
    public var exclusionHeights: [Double]
    public var exclusionColors: [ColorRgba]
    public var plateNotices: [PlateNotice]
    public var problem: PlateProblem?
    /// The objects of [problem] still on the plate, which its "Jump to" names.
    public var problemObjects: [PlateObject]
    /// PlateState.slicesCancelled, which "Slicing Canceled" follows.
    public var slicesCancelled: Int
    /// PartPlate::is_slice_result_ready_for_export(): the G-code may be printed
    /// and the plate has a printable copy inside it, which "Export plate sliced
    /// file" needs.
    public var readyForExport: Bool
    /// MainFrame::can_send_gcode(): the printer preset names a host, or the plate has no object.
    public var canSendGcode: Bool
    /// Sidebar::update_all_preset_comboboxes(): a printer that takes the sliced
    /// plate as a .gcode.3mf (use_3mf) and has no host exports the plate's
    /// sliced file by default instead of its G-code.
    public var exportsSlicedFile: Bool
    /// PresetBundle::is_bbl_vendor(): a Bambu Lab printer, whose print button prints the plate (ePrintPlate).
    public var bambuVendor: Bool
    /// The print button's "Print all" of a Bambu Lab printer sent to a host of
    /// its own (bbl_use_printhost): SimplyPrint alone takes every plate.
    public var printAllSupported: Bool
    /// PartPlateList::is_all_slice_results_ready_for_print(), which "Print all" needs.
    public var allReadyForPrint: Bool
    /// The canvas section view the Prepare page shares (share_section_view()); nil for none.
    public var section: SectionView?
    /// _get_section_view_plane() of the Prepare page's objects; nil while it clips nothing or the plate has none.
    public var sectionPlane: ClippingPlane?

    /// iOS: nil `sliceEnabled` and `plateBar` stand for Kotlin's defaults, `canSlice` and
    /// `plateOrigins.size > 1`, which a Swift default cannot refer to.
    public init(
        plate: PlateDescription?,
        result: PlateSliceResult?,
        canSlice: Bool,
        sliceMode: SliceMode = .plate,
        sliceEnabled: Bool? = nil,
        layerGcodes: [LayerGcode] = [],
        filamentColors: [String] = [],
        slicingProgress: Float? = nil,
        slicingJob: SliceJobId? = nil,
        slicingDetail: String? = nil,
        slicingCancelling: Bool = false,
        slicesCompleted: Int = 0,
        plateOrigins: [Point2] = [Point2(x: 0.0, y: 0.0)],
        currentPlate: Int = 0,
        bedType: String? = nil,
        plateBar: Bool? = nil,
        canSelectPlate: Bool = false,
        plateNames: [String] = [""],
        plateImexModes: [String] = [],
        imexPrinter: Bool = false,
        imexMarkerPlan: ImexMarkerPlan? = nil,
        imexPhysicalExtruderMap: [Int] = [],
        imexHeadFilamentMap: LinkedHashMap<Int, Int> = [:],
        allPlates: AllPlatesStats? = nil,
        canSliceAll: Bool = false,
        shells: [(first: PlateObject, second: Double)] = [],
        exportFinished: String? = nil,
        simplifySuggestions: [PlateObject] = [],
        profileUpdates: ProfileUpdatesNotice? = nil,
        profileUpdatesInstalled: [ProfileUpdate] = [],
        previewOnly: PreviewOnlyKind? = nil,
        gcodeLoading: String? = nil,
        plateSlices: [PlateSlice] = [],
        validationError: PreviewValidationError? = nil,
        clashedObjects: [PlateObject] = [],
        exclusionHeights: [Double] = [],
        exclusionColors: [ColorRgba] = [],
        plateNotices: [PlateNotice] = [],
        problem: PlateProblem? = nil,
        problemObjects: [PlateObject] = [],
        slicesCancelled: Int = 0,
        readyForExport: Bool = false,
        canSendGcode: Bool = false,
        exportsSlicedFile: Bool = false,
        bambuVendor: Bool = false,
        printAllSupported: Bool = false,
        allReadyForPrint: Bool = false,
        section: SectionView? = nil,
        sectionPlane: ClippingPlane? = nil
    ) {
        self.plate = plate
        self.result = result
        self.canSlice = canSlice
        self.sliceMode = sliceMode
        self.sliceEnabled = sliceEnabled ?? canSlice
        self.layerGcodes = layerGcodes
        self.filamentColors = filamentColors
        self.slicingProgress = slicingProgress
        self.slicingJob = slicingJob
        self.slicingDetail = slicingDetail
        self.slicingCancelling = slicingCancelling
        self.slicesCompleted = slicesCompleted
        self.plateOrigins = plateOrigins
        self.currentPlate = currentPlate
        self.bedType = bedType
        self.plateBar = plateBar ?? (plateOrigins.count > 1)
        self.canSelectPlate = canSelectPlate
        self.plateNames = plateNames
        self.plateImexModes = plateImexModes
        self.imexPrinter = imexPrinter
        self.imexMarkerPlan = imexMarkerPlan
        self.imexPhysicalExtruderMap = imexPhysicalExtruderMap
        self.imexHeadFilamentMap = imexHeadFilamentMap
        self.allPlates = allPlates
        self.canSliceAll = canSliceAll
        self.shells = shells
        self.exportFinished = exportFinished
        self.simplifySuggestions = simplifySuggestions
        self.profileUpdates = profileUpdates
        self.profileUpdatesInstalled = profileUpdatesInstalled
        self.previewOnly = previewOnly
        self.gcodeLoading = gcodeLoading
        self.plateSlices = plateSlices
        self.validationError = validationError
        self.clashedObjects = clashedObjects
        self.exclusionHeights = exclusionHeights
        self.exclusionColors = exclusionColors
        self.plateNotices = plateNotices
        self.problem = problem
        self.problemObjects = problemObjects
        self.slicesCancelled = slicesCancelled
        self.readyForExport = readyForExport
        self.canSendGcode = canSendGcode
        self.exportsSlicedFile = exportsSlicedFile
        self.bambuVendor = bambuVendor
        self.printAllSupported = printAllSupported
        self.allReadyForPrint = allReadyForPrint
        self.section = section
        self.sectionPlane = sectionPlane
    }

    /// The codes changed since the slice: its G-code no longer holds them (PartPlate's invalid slice result).
    public var outdated: Bool {
        guard let result else { return false }
        return result.layerGcodes != layerGcodes
    }
}

// Kotlin's data class equality: Swift's tuples of [shells] are not Equatable,
// so the fields are compared and hashed one by one, in Kotlin's order.
extension PreviewUiState: Hashable {
    public static func == (lhs: PreviewUiState, rhs: PreviewUiState) -> Bool {
        lhs.plate == rhs.plate &&
            lhs.result == rhs.result &&
            lhs.canSlice == rhs.canSlice &&
            lhs.sliceMode == rhs.sliceMode &&
            lhs.sliceEnabled == rhs.sliceEnabled &&
            lhs.layerGcodes == rhs.layerGcodes &&
            lhs.filamentColors == rhs.filamentColors &&
            lhs.slicingProgress == rhs.slicingProgress &&
            lhs.slicingJob == rhs.slicingJob &&
            lhs.slicingDetail == rhs.slicingDetail &&
            lhs.slicingCancelling == rhs.slicingCancelling &&
            lhs.slicesCompleted == rhs.slicesCompleted &&
            lhs.plateOrigins == rhs.plateOrigins &&
            lhs.currentPlate == rhs.currentPlate &&
            lhs.bedType == rhs.bedType &&
            lhs.plateBar == rhs.plateBar &&
            lhs.canSelectPlate == rhs.canSelectPlate &&
            lhs.plateNames == rhs.plateNames &&
            lhs.plateImexModes == rhs.plateImexModes &&
            lhs.imexPrinter == rhs.imexPrinter &&
            lhs.imexMarkerPlan == rhs.imexMarkerPlan &&
            lhs.imexPhysicalExtruderMap == rhs.imexPhysicalExtruderMap &&
            lhs.imexHeadFilamentMap == rhs.imexHeadFilamentMap &&
            lhs.allPlates == rhs.allPlates &&
            lhs.canSliceAll == rhs.canSliceAll &&
            lhs.shells.count == rhs.shells.count &&
            zip(lhs.shells, rhs.shells).allSatisfy { $0.first == $1.first && $0.second == $1.second } &&
            lhs.exportFinished == rhs.exportFinished &&
            lhs.simplifySuggestions == rhs.simplifySuggestions &&
            lhs.profileUpdates == rhs.profileUpdates &&
            lhs.profileUpdatesInstalled == rhs.profileUpdatesInstalled &&
            lhs.previewOnly == rhs.previewOnly &&
            lhs.gcodeLoading == rhs.gcodeLoading &&
            lhs.plateSlices == rhs.plateSlices &&
            lhs.validationError == rhs.validationError &&
            lhs.clashedObjects == rhs.clashedObjects &&
            lhs.exclusionHeights == rhs.exclusionHeights &&
            lhs.exclusionColors == rhs.exclusionColors &&
            lhs.plateNotices == rhs.plateNotices &&
            lhs.problem == rhs.problem &&
            lhs.problemObjects == rhs.problemObjects &&
            lhs.slicesCancelled == rhs.slicesCancelled &&
            lhs.readyForExport == rhs.readyForExport &&
            lhs.canSendGcode == rhs.canSendGcode &&
            lhs.exportsSlicedFile == rhs.exportsSlicedFile &&
            lhs.bambuVendor == rhs.bambuVendor &&
            lhs.printAllSupported == rhs.printAllSupported &&
            lhs.allReadyForPrint == rhs.allReadyForPrint &&
            lhs.section == rhs.section &&
            lhs.sectionPlane == rhs.sectionPlane
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(plate)
        hasher.combine(result)
        hasher.combine(canSlice)
        hasher.combine(sliceMode)
        hasher.combine(sliceEnabled)
        hasher.combine(layerGcodes)
        hasher.combine(filamentColors)
        hasher.combine(slicingProgress)
        hasher.combine(slicingJob)
        hasher.combine(slicingDetail)
        hasher.combine(slicingCancelling)
        hasher.combine(slicesCompleted)
        hasher.combine(plateOrigins)
        hasher.combine(currentPlate)
        hasher.combine(bedType)
        hasher.combine(plateBar)
        hasher.combine(canSelectPlate)
        hasher.combine(plateNames)
        hasher.combine(plateImexModes)
        hasher.combine(imexPrinter)
        hasher.combine(imexMarkerPlan)
        hasher.combine(imexPhysicalExtruderMap)
        hasher.combine(imexHeadFilamentMap)
        hasher.combine(allPlates)
        hasher.combine(canSliceAll)
        hasher.combine(shells.count)
        for shell in shells {
            hasher.combine(shell.first)
            hasher.combine(shell.second)
        }
        hasher.combine(exportFinished)
        hasher.combine(simplifySuggestions)
        hasher.combine(profileUpdates)
        hasher.combine(profileUpdatesInstalled)
        hasher.combine(previewOnly)
        hasher.combine(gcodeLoading)
        hasher.combine(plateSlices)
        hasher.combine(validationError)
        hasher.combine(clashedObjects)
        hasher.combine(exclusionHeights)
        hasher.combine(exclusionColors)
        hasher.combine(plateNotices)
        hasher.combine(problem)
        hasher.combine(problemObjects)
        hasher.combine(slicesCancelled)
        hasher.combine(readyForExport)
        hasher.combine(canSendGcode)
        hasher.combine(exportsSlicedFile)
        hasher.combine(bambuVendor)
        hasher.combine(printAllSupported)
        hasher.combine(allReadyForPrint)
        hasher.combine(section)
        hasher.combine(sectionPlane)
    }
}

/// A message of the plate's validation, with the copy it is about and the setting its "Jump to" opens.
public struct PreviewValidationError: Hashable, Sendable {
    public var text: String
    public var target: PlateInstanceId?
    public var targetObject: PlateObject?
    public var option: String

    public init(text: String, target: PlateInstanceId?, targetObject: PlateObject?, option: String) {
        self.text = text
        self.target = target
        self.targetObject = targetObject
        self.option = option
    }
}

@MainActor
@Observable
public final class PreviewViewModel {
    private let sliceAction: SliceActionUseCase
    private let setSliceMode: SetSliceModeUseCase
    private let selectSlicedPlate: SelectSlicedPlateUseCase
    private let showAllPlatesStats: ShowAllPlatesStatsUseCase
    private let printerConnection: ObservePrinterConnectionUseCase
    private let sendGcode: SendGcodeUseCase
    // Kotlin's exportGcode, which Swift does not let share its name with the method exportGcode(_:).
    private let exportGcodeUseCase: ExportGcodeUseCase
    // Kotlin's shareGcode, which Swift does not let share its name with the method shareGcode().
    private let shareGcodeUseCase: ShareGcodeUseCase
    private let editLayerGcodes: EditLayerGcodesUseCase
    private let setPreference: SetPreferenceUseCase
    /// The send dialogs' choices OrcaSlicer.conf keeps in "recent".
    ///
    /// Kotlin's recentSendChoices, which Swift does not let share its name with the method recentSendChoices(_:).
    private let recentSendChoicesUseCase: RecentSendChoicesUseCase?
    /// SlicingProgressNotification's Cancel on the preview's canvas.
    private let cancelPlateSlicing: CancelPlateSlicingUseCase?
    /// A slicing notification's "Jump to" selects the object it names.
    private let selectPlateObject: SelectPlateObjectUseCase?
    /// The export's notification closes.
    private let dismissPlateProblem: DismissPlateProblemUseCase?
    /// "Simplify model" of the advice to simplify an object.
    private let openSimplify: OpenSimplifyUseCase?
    /// The setting a validation error's "Jump to" opens.
    private let findValidationSetting: FindValidationSettingUseCase?
    /// "Export plate sliced file" of the print button (Plater::export_gcode_3mf()).
    private let saveProject: SaveProjectUseCase?
    /// The canvas section view, shared with the Prepare page.
    private let sectionView: SectionViewStore?

    private let viewModelScope = AppScope()

    private let plate: StateFlow<PlateState>

    /// What the Preferences change on the canvas.
    public private(set) var canvas: CanvasPreferences

    /// Plater::is_show_xray(), which the menu shows here disabled.
    public private(set) var xray: Bool

    private let preferencesValues: StateFlow<LinkedHashMap<String, String>>

    /// An item of the canvas's View menu, which OrcaSlicer.conf keeps.
    public func setCanvasOption(_ key: String, _ value: String) { setPreference(key, value) }

    /// NotificationManager's "Jump to": the object list selects the object the
    /// slicing notification names; the 3D editor opens on it.
    public func jumpTo(_ mesh: ScenePath, _ instance: Int) {
        selectPlateObject?.callAsFunction(PlateInstanceId(mesh: mesh, instance: instance))
    }

    /// push_slicing_error_notification()'s "Jump to": the objects the error names; the 3D editor opens on them.
    public func jumpToObjects(_ meshes: [ScenePath]) {
        selectPlateObject?.objects(meshes)
    }

    /// The setting a validation error's "Jump to" opens, for the page to show.
    private let settingJumps = ConflatedChannel<SearchOption>()
    public var settingToOpen: AsyncStream<SearchOption> { settingJumps.receiveAsFlow() }

    /// push_validate_error_notification()'s "Jump to": the object or the copy
    /// the error is about is selected, and the setting it names opens on its
    /// tab (Sidebar::jump_to_option()); one that names none opens the 3D editor
    /// ([onEditor]).
    public func jumpToValidation(_ error: PreviewValidationError, onEditor: () -> Void) {
        if let target = error.target { selectPlateObject?.callAsFunction(target) }
        if error.option.isEmpty { return onEditor() }
        guard let find = findValidationSetting else { return }
        let settingJumps = self.settingJumps
        viewModelScope.launch {
            if let option = await find(error.option) { settingJumps.trySend(option) }
        }
    }

    /// The printer's connection as the print button reads it, read again when
    /// the presets change or the connection is saved; null until it is read.
    private let connection = StateFlow<PrinterConnection?>(nil)

    public private(set) var state: PreviewUiState

    public init(
        observePlate: ObservePlateUseCase,
        sliceAction: SliceActionUseCase,
        setSliceMode: SetSliceModeUseCase,
        selectSlicedPlate: SelectSlicedPlateUseCase,
        showAllPlatesStats: ShowAllPlatesStatsUseCase,
        printerConnection: ObservePrinterConnectionUseCase,
        sendGcode: SendGcodeUseCase,
        exportGcode: ExportGcodeUseCase,
        shareGcode: ShareGcodeUseCase,
        editLayerGcodes: EditLayerGcodesUseCase,
        preferences: AppPreferences,
        setPreference: SetPreferenceUseCase,
        /// The send dialogs' choices OrcaSlicer.conf keeps in "recent".
        recentSendChoices: RecentSendChoicesUseCase? = nil,
        /// SlicingProgressNotification's Cancel on the preview's canvas.
        cancelPlateSlicing: CancelPlateSlicingUseCase? = nil,
        /// A slicing notification's "Jump to" selects the object it names.
        selectPlateObject: SelectPlateObjectUseCase? = nil,
        /// The export's notification closes.
        dismissPlateProblem: DismissPlateProblemUseCase? = nil,
        /// "Simplify model" of the advice to simplify an object.
        openSimplify: OpenSimplifyUseCase? = nil,
        /// The setting a validation error's "Jump to" opens.
        findValidationSetting: FindValidationSettingUseCase? = nil,
        /// "Export plate sliced file" of the print button (Plater::export_gcode_3mf()).
        saveProject: SaveProjectUseCase? = nil,
        /// The canvas section view, shared with the Prepare page.
        sectionView: SectionViewStore? = nil,
        /// The canvas menu's "X-Ray", which the Prepare page's views draw with.
        xrayView: XrayViewStore? = nil
    ) {
        self.sliceAction = sliceAction
        self.setSliceMode = setSliceMode
        self.selectSlicedPlate = selectSlicedPlate
        self.showAllPlatesStats = showAllPlatesStats
        self.printerConnection = printerConnection
        self.sendGcode = sendGcode
        self.exportGcodeUseCase = exportGcode
        self.shareGcodeUseCase = shareGcode
        self.editLayerGcodes = editLayerGcodes
        self.setPreference = setPreference
        self.recentSendChoicesUseCase = recentSendChoices
        self.cancelPlateSlicing = cancelPlateSlicing
        self.selectPlateObject = selectPlateObject
        self.dismissPlateProblem = dismissPlateProblem
        self.openSimplify = openSimplify
        self.findValidationSetting = findValidationSetting
        self.saveProject = saveProject
        self.sectionView = sectionView
        let plate = observePlate()
        self.plate = plate
        canvas = preferences.canvas.value
        xray = xrayView?.shown.value ?? false
        preferencesValues = preferences.values
        // Kotlin's flowOf(null) of a page without a section view.
        let section = SectionFlow(sectionView)
        state = plate.value.toPreviewUiState(nil, section.value)
        let connection = self.connection
        viewModelScope.launch { @MainActor [weak self] in
            for await next in preferences.canvas.values() { self?.canvas = next }
        }
        if let xrayView {
            viewModelScope.launch { @MainActor [weak self] in
                for await next in xrayView.shown.values() { self?.xray = next }
            }
        }
        viewModelScope.launch {
            for await _ in plate.changes(of: { Pair($0.presets, $0.connectionSaves) }) {
                let outcome = await printerConnection()
                // Kotlin's collect stops at a cancelled read.
                if Task.isCancelled { return }
                connection.update { value in
                    value = if case .success(let success) = outcome { success.connection } else { nil }
                }
            }
        }
        // The page's state: the screen's, kept for the view model's life
        // (Kotlin's stateIn(WhileSubscribed(STOP_TIMEOUT_MILLIS))).
        viewModelScope.launch { @MainActor [weak self] in
            for await next in section.combined(plate, connection) { self?.state = next }
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// The slice button: the plate or all plates, as its drop-down chose.
    public func slice() { sliceAction() }

    public func chooseSliceMode(_ mode: SliceMode) { setSliceMode(mode) }

    /// The preview's plate bar (GLCanvas3D::_render_imgui_select_plate_toolbar): another plate's G-code.
    public func selectPlate(_ index: Int) { selectSlicedPlate(index) }

    /// The plate bar's all plates stats item: every plate is sliced, then their statistics show.
    public func showAllPlates() { showAllPlatesStats() }

    /// The canvas section view's slider, its button's long press and "Set viewing angle".
    public func setSectionRatio(_ ratio: Double) { sectionView?.setRatio(ratio) }

    public func toggleSection() { sectionView?.toggle() }

    public func alignSectionToCamera() { sectionView?.alignToCamera() }

    /// align_section_view_to_camera(): the view's camera direction the plane faces (-get_dir_forward()).
    public func sectionAimed(_ normal: Vector3) { sectionView?.aimed(normal) }

    /// The layer slider's menu (IMSlider::add_code_as_tick, add_custom_gcode, delete_tick).
    public func addPause(_ printZ: Double) { editLayerGcodes.add(printZ, .pausePrint) }

    public func addTemplate(_ printZ: Double) { editLayerGcodes.add(printZ, .template) }

    public func changeFilament(_ printZ: Double, _ filament: Int) { editLayerGcodes.add(printZ, .toolChange, filament) }

    public func setCustomGcode(_ printZ: Double, _ gcode: String) { editLayerGcodes.addCustom(printZ, gcode) }

    public func deleteLayerGcode(_ printZ: Double) { editLayerGcodes.delete(printZ) }

    /// Plater::send_gcode_legacy(): the host of the printer preset the G-code goes to.
    public func printerHost() async -> PrinterConnectionOutcome { await printerConnection() }

    /// PrintHost::upload: the G-code of the last slice joins the upload queue for the printer.
    public func send(_ printer: PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) { sendGcode(printer, startPrint, options) }

    /// PrintHostQueueDialog: the uploads sent since the app started.
    public var uploadJobs: StateFlow<[PrintHostJob]> { sendGcode.jobs }

    public func cancelUpload(_ id: Int) { sendGcode.cancel(id) }

    public func acknowledgeUpload(_ id: Int) { sendGcode.acknowledge(id) }

    /// CrealityPrintHostSendDialog: the slots of the printer's material boxes.
    public func printerSlots(_ printer: PhysicalPrinter) async -> PrinterSlotsOutcome { await sendGcode.printerSlots(printer) }

    /// The plate's type as a BedType value (curr_bed_type), which the Elegoo
    /// send dialog checks its plate side against; OrcaSlicer's default is the
    /// cool plate, 1.
    public func plateBedType() -> Int { ElegooOptions.bedTypeOf(key: plate.value.plateSettings.values["curr_bed_type"] ?? "") ?? 1 }

    /// FlashforgePrintHostSendDialog: the slots of the printer's material station.
    public func flashforgeSlots(_ printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome { await sendGcode.flashforgeSlots(printer) }

    public func hostGroups(_ printer: PhysicalPrinter) async -> [String] { await sendGcode.groups(printer) }

    public func hostStorage(_ printer: PhysicalPrinter) async -> HostStorageOutcome { await sendGcode.storage(printer) }

    /// "Switch to Device tab after upload." as the last send left it (open_device_tab_post_upload).
    public func switchToDeviceTab() -> Bool { preferencesValues.value[AppConfigKeys.openDeviceTabPostUpload] == "1" }

    public func keepSwitchToDeviceTab(_ on: Bool) { setPreference(AppConfigKeys.openDeviceTabPostUpload, on ? "1" : "0") }

    public func cancelSlicing() {
        cancelPlateSlicing?.callAsFunction()
    }

    /// The choices a send dialog opens with (init()).
    public func recentSendChoices(_ keys: [String]) async -> LinkedHashMap<String, String> {
        await recentSendChoicesUseCase?.get(keys) ?? [:]
    }

    /// The choices a send dialog keeps when it uploads (EndModal(wxID_OK)); written after the sheet is gone.
    public func keepSendChoices(_ values: LinkedHashMap<String, String>) {
        guard let choices = recentSendChoicesUseCase else { return }
        viewModelScope.launch { await choices.set(values) }
    }

    public func printer3dOsLists(_ printer: PhysicalPrinter) async -> Printer3dOsListsOutcome { await sendGcode.printer3dOsLists(printer) }

    /// The filaments of the plate, as the send dialogs match them to the
    /// printer's slots, each marked with whether the slice prints with it
    /// (its statistics number the filaments from 1).
    public func sentFilaments() -> [SentFilament] {
        let state = plate.value
        guard let presets = state.presets else { return [] }
        let used = state.result.map { Set($0.statistics.filaments.map { $0.filament - 1 }) }
        return presets.filamentColors.enumerated().map { index, color in
            SentFilament(
                color: color,
                type: presets.filamentTypes.getOrNull(index) ?? "",
                tool: index,
                used: used == nil || used?.contains(index) == true
            )
        }
    }

    /// Export G-code: the name the file is offered under, and the save itself.
    public func gcodeName() -> String { exportGcodeUseCase.suggestedName() ?? "plate.gcode" }

    /// Why filename_format could not name the G-code, which stops Export and Send; null when it could.
    public func gcodeNameError() -> String? { exportGcodeUseCase.nameError() }

    public func exportGcode(_ document: ExternalDocumentReference) async -> Bool { await exportGcodeUseCase(document) }

    /// "Export plate sliced file": the name it offers, the template's error that stops it, and the export of the current plate.
    public func slicedName() -> String { saveProject?.slicedName() ?? "plate.gcode.3mf" }

    public func slicedNameError() -> String? { saveProject?.slicedNameError() }

    public func exportSliced(_ document: ExternalDocumentReference) async -> Bool {
        await saveProject?.exportSliced(document, all: false) == true
    }

    /// The name the exported document goes by, which the export's notification shows.
    public func dismissExportFinished() {
        dismissPlateProblem?.exportFinished()
    }

    /// The close button of the plate's problem.
    public func dismissProblem() {
        dismissPlateProblem?.callAsFunction()
    }

    public func dismissSimplifySuggestion(_ mesh: ScenePath) {
        dismissPlateProblem?.simplifySuggestion(mesh)
    }

    /// "Detail." ([detail]), or the close button, of "Configuration can update now.".
    public func closeProfileUpdates(_ detail: Bool) {
        dismissPlateProblem?.profileUpdates(detail)
    }

    public func dismissProfileUpdateInstalled(_ update: ProfileUpdate) {
        dismissPlateProblem?.profileUpdateInstalled(update)
    }

    /// "Simplify model": the 3D editor opens with the Simplify gizmo on the object.
    public func simplifySuggested(_ mesh: ScenePath) {
        openSimplify?.suggested(mesh)
    }

    /// The G-code as the share sheet takes it; null when there is none.
    public func shareGcode() async -> ExternalDocumentReference? { await shareGcodeUseCase() }

    // Kotlin's companion STOP_TIMEOUT_MILLIS kept the upstream flow through
    // configuration changes; the view model collects for its whole life instead.
}

/// The section view the page's state is combined with, nil for a page without one.
private struct SectionFlow: Sendable {
    let store: SectionViewStore?

    init(_ store: SectionViewStore?) { self.store = store }

    var value: SectionView? { store?.section.value }

    func combined(_ plate: StateFlow<PlateState>, _ connection: StateFlow<PrinterConnection?>) -> AsyncStream<PreviewUiState> {
        if let store { return combine(plate, connection, store.section) { $0.toPreviewUiState($1, $2) } }
        return combine(plate, connection) { $0.toPreviewUiState($1, nil) }
    }
}

extension PlateState {
    fileprivate func toPreviewUiState(_ connection: PrinterConnection?, _ section: SectionView?) -> PreviewUiState {
        let plateBar = switch previewOnly?.kind {
        case nil: true
        case .gcode?: false
        case .exportedFile?: (previewOnly?.slicedPlates ?? 0) > 1
        }
        let shells = (validation?.printObjects ?? []).compactMap { printed in
            objects.getOrNull(printed.objectIndex).map { (first: $0, second: printed.printZMin) }
        }
        let validationError = validation?.error.map { error in
            let target = objects.getOrNull(error.objectIndex)
            return PreviewValidationError(
                text: error.text,
                target: target.map { PlateInstanceId(mesh: $0.mesh, instance: max(error.instanceIndex, 0)) },
                targetObject: target,
                option: error.option
            )
        }
        let canSendGcode = objects.isEmpty || !(connection?.settings.values[printHost]?.isEmpty ?? true)
        // ...without the host's page (PrintHost::get_print_host_webui()), unless it prints over Bambu Lab's network.
        let exportsSlicedFile = if let connection, connection.use3mf {
            !useBblNetwork(connection) && [printHostWebui, printHost].allSatisfy { connection.settings.values[$0]?.isEmpty ?? true }
        } else {
            false
        }
        let printAllSupported = if presets?.plateBedTypeSelectable == true, let connection {
            !useBblNetwork(connection) && connection.settings.values[hostType] == PrintHostType.simplyprint.key
        } else {
            false
        }
        // render_markers(): the plan of the mode the current plate prints in (resolve_imex_marker_plan()).
        let imexMode = plateSettings.effectiveImexMode(presets?.imexProcessMode ?? "")
        // ... and the copies a collision volume turns Colliding (GLVolumeCollection::check_outside_state()).
        let colliding = validation?.exclusionColliding ?? []
        let clashedObjects = objects.enumerated().filter { objectIndex, plateObject in
            plateObject.instances.enumerated().contains { index, instance in
                instance.printable &&
                    (instance.inspection.fit == .partlyOutside || colliding.contains { $0.objectIndex == objectIndex && $0.instanceIndex == index })
            }
        }.map(\.element)
        let validatedColors = validation?.exclusionColors ?? []
        // The owner's objects, so the preview cuts where the Prepare page does.
        let sectionPlane = section.flatMap { active in
            active.active ? sectionViewSphere().flatMap { active.plane($0.first, $0.second) } : nil
        }
        return PreviewUiState(
            plate: plate,
            result: result,
            canSlice: canSlice,
            sliceMode: sliceMode,
            sliceEnabled: sliceEnabled,
            layerGcodes: layerGcodes,
            filamentColors: presets?.filamentColors ?? [],
            slicingProgress: slicing.map { $0.progress?.fraction ?? 0 },
            slicingJob: slicing?.jobId,
            slicingDetail: slicing?.progress?.detail,
            slicingCancelling: slicing?.cancelling == true,
            slicesCompleted: slicesCompleted,
            plateOrigins: plateOrigins(),
            currentPlate: currentPlate,
            bedType: currentBedType(),
            plateBar: plateBar,
            canSelectPlate: !busy && !slicingAll,
            plateNames: plates.map(\.name),
            plateImexModes: partPlates().map { $0.settings.effectiveImexMode(presets?.imexProcessMode ?? "") },
            imexPrinter: !(presets?.imexModes ?? []).isEmpty,
            imexMarkerPlan: plate?.geometry.imexMarkerPlans.first { $0.mode == imexMode },
            imexPhysicalExtruderMap: presets?.imexPhysicalExtruderMap ?? [],
            imexHeadFilamentMap: plateSettings.imexHeadFilamentMap(),
            allPlates: allPlatesStats(),
            canSliceAll: canSliceAll,
            shells: shells,
            exportFinished: exportFinished,
            simplifySuggestions: simplifySuggestions.compactMap { mesh in objects.first { $0.mesh == mesh } },
            profileUpdates: profileUpdates,
            profileUpdatesInstalled: profileUpdatesInstalled,
            previewOnly: previewOnly?.kind,
            gcodeLoading: importing && result?.toolpaths == nil ? previewOnly?.fileName : nil,
            plateSlices: plateSlices(),
            validationError: validationError,
            clashedObjects: clashedObjects,
            exclusionHeights: validation?.exclusionHeights ?? [],
            exclusionColors: validatedColors.isEmpty ? plate?.geometry.exclusionColors ?? [] : validatedColors,
            plateNotices: validation?.notices ?? [],
            problem: problem.flatMap { $0.kind.shownInPreview ? $0 : nil },
            problemObjects: (problem?.objects ?? []).compactMap { mesh in objects.first { $0.mesh == mesh } },
            slicesCancelled: slicesCancelled,
            readyForExport: result?.printReady == true && copies().contains { $0.printable && $0.inspection.fit == .inside },
            canSendGcode: canSendGcode,
            exportsSlicedFile: exportsSlicedFile,
            bambuVendor: presets?.plateBedTypeSelectable == true,
            printAllSupported: printAllSupported,
            allReadyForPrint: allSliceResultsReady(),
            section: section,
            sectionPlane: sectionPlane
        )
    }

    /// PresetBundle::use_bbl_network(): a Bambu Lab printer that is not sent to a host of its own (bbl_use_printhost).
    fileprivate func useBblNetwork(_ connection: PrinterConnection) -> Bool {
        presets?.plateBedTypeSelectable == true && connection.settings.values[bblUsePrinthost] != "1"
    }
}

private let printHost = "print_host"
private let printHostWebui = "print_host_webui"
private let hostType = "host_type"
private let bblUsePrinthost = "bbl_use_printhost"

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
