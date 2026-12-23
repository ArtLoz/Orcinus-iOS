// Port of :feature:preview PreviewScreen.kt of the Android version.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import Foundation
import RenderGCode
import RenderScene
import SwiftUI
import UniformTypeIdentifiers

struct PreviewRoute: View {
    private let viewModel: PreviewViewModel
    private let onSliceRequested: () -> Void
    private let onOpenDevice: () -> Void
    private let onOpenPrepare: () -> Void
    private let onOpenSetting: (SearchOption) -> Void
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaWindowTall) private var tall

    init(
        viewModel: PreviewViewModel,
        onSliceRequested: @escaping () -> Void,
        onOpenDevice: @escaping () -> Void = {},
        onOpenPrepare: @escaping () -> Void = {},
        /// The page of a setting a validation error's "Jump to" opens.
        onOpenSetting: @escaping (SearchOption) -> Void = { _ in }
    ) {
        self.viewModel = viewModel
        self.onSliceRequested = onSliceRequested
        self.onOpenDevice = onOpenDevice
        self.onOpenPrepare = onOpenPrepare
        self.onOpenSetting = onOpenSetting
    }

    var body: some View {
        let viewModel = self.viewModel
        let onSliceRequested = self.onSliceRequested
        let onOpenPrepare = self.onOpenPrepare
        PreviewScreen(
            state: viewModel.state,
            layout: layout,
            onSlice: {
                onSliceRequested()
                viewModel.slice()
            },
            printers: PrinterActions(
                load: { await viewModel.printerHost() },
                send: { viewModel.send($0, $1, $2) },
                jobs: viewModel.uploadJobs,
                cancelUpload: { viewModel.cancelUpload($0) },
                acknowledgeUpload: { viewModel.acknowledgeUpload($0) },
                slots: { await viewModel.printerSlots($0) },
                filaments: { viewModel.sentFilaments() },
                flashforgeSlots: { await viewModel.flashforgeSlots($0) },
                plateBedType: { viewModel.plateBedType() },
                printer3dOsLists: { await viewModel.printer3dOsLists($0) },
                recentChoices: { await viewModel.recentSendChoices($0) },
                keepChoices: { viewModel.keepSendChoices($0) },
                groups: { await viewModel.hostGroups($0) },
                storage: { await viewModel.hostStorage($0) },
                switchToDeviceTab: { viewModel.switchToDeviceTab() },
                keepSwitchToDeviceTab: { viewModel.keepSwitchToDeviceTab($0) },
                openDevice: onOpenDevice
            ),
            gcodeName: { viewModel.gcodeName() },
            gcodeNameError: { viewModel.gcodeNameError() },
            onCancelSlicing: { viewModel.cancelSlicing() },
            onExportGcode: { await viewModel.exportGcode($0) },
            onCloseExportFinished: { viewModel.dismissExportFinished() },
            onSimplifySuggested: { mesh in
                viewModel.simplifySuggested(mesh)
                onOpenPrepare()
            },
            onCloseSimplifySuggestion: { viewModel.dismissSimplifySuggestion($0) },
            onProfileUpdates: { viewModel.closeProfileUpdates($0) },
            onCloseProfileUpdateInstalled: { viewModel.dismissProfileUpdateInstalled($0) },
            onShareGcode: { await viewModel.shareGcode() },
            layerGcodeActions: LayerGcodeActions(
                addPause: { viewModel.addPause($0) },
                addTemplate: { viewModel.addTemplate($0) },
                changeFilament: { viewModel.changeFilament($0, $1) },
                setCustom: { viewModel.setCustomGcode($0, $1) },
                delete: { viewModel.deleteLayerGcode($0) }
            ),
            onSelectPlate: { viewModel.selectPlate($0) },
            onJumpTo: { mesh, instance in
                viewModel.jumpTo(mesh, instance)
                onOpenPrepare()
            },
            onSliceModeChange: { viewModel.chooseSliceMode($0) },
            onShowAllPlates: { viewModel.showAllPlates() },
            canvas: viewModel.canvas,
            onSetCanvas: { viewModel.setCanvasOption($0, $1) },
            notifications: PreviewNotificationActions(
                jumpToObjects: { meshes in
                    viewModel.jumpToObjects(meshes)
                    onOpenPrepare()
                },
                jumpToValidation: { error in viewModel.jumpToValidation(error, onEditor: onOpenPrepare) },
                closeProblem: { viewModel.dismissProblem() }
            ),
            slicedExport: SlicedExport(
                name: { viewModel.slicedName() },
                nameError: { viewModel.slicedNameError() },
                export: { await viewModel.exportSliced($0) }
            ),
            tall: tall,
            xray: viewModel.xray,
            sectionActions: SectionViewActions(
                setRatio: { viewModel.setSectionRatio($0) },
                toggle: { viewModel.toggleSection() },
                alignToCamera: { viewModel.alignSectionToCamera() }
            ),
            onSectionAimed: { viewModel.sectionAimed($0) }
        )
        .task(id: ObjectIdentifier(viewModel)) {
            for await option in viewModel.settingToOpen { onOpenSetting(option) }
        }
    }
}

/// What the send sheet needs of the app: the printer preset's host, and what to do with it.
@MainActor
final class PrinterActions {
    let load: @MainActor () async -> PrinterConnectionOutcome
    /// The upload joins the queue (PrintHostJobQueue), which sends it behind the screen.
    let send: (PhysicalPrinter, Bool, PrintOptions) -> Void
    /// PrintHostQueueDialog's jobs, its cancel, and how the screen notes that it showed a job's end.
    let jobs: StateFlow<[PrintHostJob]>
    let cancelUpload: (Int) -> Void
    let acknowledgeUpload: (Int) -> Void
    /// The slots of a printer's material boxes, and the plate's filaments they are matched to.
    let slots: @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome
    let filaments: () -> [SentFilament]
    /// The slots of a Flashforge printer's material station.
    let flashforgeSlots: @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome
    /// The plate's type as a BedType value, which the Elegoo dialog checks its plate side against.
    let plateBedType: () -> Int
    /// 3DPrinterOS's session check and the cloud's projects and printer types.
    let printer3dOsLists: @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome
    /// The send dialogs' last choices, which OrcaSlicer.conf keeps in "recent".
    let recentChoices: @MainActor ([String]) async -> LinkedHashMap<String, String>
    let keepChoices: (LinkedHashMap<String, String>) -> Void
    /// The groups and the storages the dialog offers (get_groups(), get_storage()).
    let groups: @MainActor (PhysicalPrinter) async -> [String]
    let storage: @MainActor (PhysicalPrinter) async -> HostStorageOutcome
    /// open_device_tab_post_upload, which the dialog's check box shows and keeps.
    let switchToDeviceTab: () -> Bool
    let keepSwitchToDeviceTab: (Bool) -> Void
    /// The Device tab, which an upload with the check box shows.
    let openDevice: () -> Void

    init(
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        send: @escaping (PhysicalPrinter, Bool, PrintOptions) -> Void,
        jobs: StateFlow<[PrintHostJob]> = StateFlow([]),
        cancelUpload: @escaping (Int) -> Void = { _ in },
        acknowledgeUpload: @escaping (Int) -> Void = { _ in },
        slots: @escaping @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome = { _ in .success(.init(slots: [])) },
        filaments: @escaping () -> [SentFilament] = { [] },
        flashforgeSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome = { _ in .failure(.init(message: "")) },
        plateBedType: @escaping () -> Int = { 1 },
        printer3dOsLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome = { _ in .failure(.init(message: "")) },
        recentChoices: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String> = { _ in [:] },
        keepChoices: @escaping (LinkedHashMap<String, String>) -> Void = { _ in },
        groups: @escaping @MainActor (PhysicalPrinter) async -> [String] = { _ in [] },
        storage: @escaping @MainActor (PhysicalPrinter) async -> HostStorageOutcome = { _ in .success(.init(paths: [], names: [])) },
        switchToDeviceTab: @escaping () -> Bool = { false },
        keepSwitchToDeviceTab: @escaping (Bool) -> Void = { _ in },
        openDevice: @escaping () -> Void = {}
    ) {
        self.load = load
        self.send = send
        self.jobs = jobs
        self.cancelUpload = cancelUpload
        self.acknowledgeUpload = acknowledgeUpload
        self.slots = slots
        self.filaments = filaments
        self.flashforgeSlots = flashforgeSlots
        self.plateBedType = plateBedType
        self.printer3dOsLists = printer3dOsLists
        self.recentChoices = recentChoices
        self.keepChoices = keepChoices
        self.groups = groups
        self.storage = storage
        self.switchToDeviceTab = switchToDeviceTab
        self.keepSwitchToDeviceTab = keepSwitchToDeviceTab
        self.openDevice = openDevice
    }

    static let none = PrinterActions(
        load: { .failure(.init(message: "")) },
        send: { _, _, _ in }
    )
}

/// What the links and the close buttons of the notifications NotificationManager keeps on the preview do.
@MainActor
final class PreviewNotificationActions {
    /// "Jump to" of a slicing error: the objects it names, on the 3D editor.
    let jumpToObjects: ([ScenePath]) -> Void
    /// "Jump to" of a validation error: its copy, and the setting it names.
    let jumpToValidation: (PreviewValidationError) -> Void
    /// The close button of the plate's problem.
    let closeProblem: () -> Void

    init(
        jumpToObjects: @escaping ([ScenePath]) -> Void = { _ in },
        jumpToValidation: @escaping (PreviewValidationError) -> Void = { _ in },
        closeProblem: @escaping () -> Void = {}
    ) {
        self.jumpToObjects = jumpToObjects
        self.jumpToValidation = jumpToValidation
        self.closeProblem = closeProblem
    }

    static let none = PreviewNotificationActions()
}

/// "Export plate sliced file" (Plater::export_gcode_3mf()): the name it offers, the template's error that stops it, and the export.
@MainActor
final class SlicedExport {
    let name: () -> String
    let nameError: () -> String?
    let export: @MainActor (ExternalDocumentReference) async -> Bool

    init(name: @escaping () -> String, nameError: @escaping () -> String?, export: @escaping @MainActor (ExternalDocumentReference) async -> Bool) {
        self.name = name
        self.nameError = nameError
        self.export = export
    }

    static let none = SlicedExport(name: { "plate.gcode.3mf" }, nameError: { nil }, export: { _ in false })
}

/// What the preview keeps from one G-code to the next, as the desktop app's one
/// GCodeViewer does while it runs.
private let previewToolpathsMemory = ToolpathsMemory()

extension SectionView {
    /// _get_section_view_plane() of the toolpaths' box, about its centre with the radius of its sphere.
    fileprivate func plane(_ box: LayerBounds) -> ClippingPlane? {
        let center = Vector3(x: (box.min.x + box.max.x) / 2, y: (box.min.y + box.max.y) / 2, z: (box.min.z + box.max.z) / 2)
        let dx = box.max.x - box.min.x
        let dy = box.max.y - box.min.y
        let dz = box.max.z - box.min.z
        return plane(center, 0.5 * (dx * dx + dy * dy + dz * dz).squareRoot())
    }
}

/// GCodeViewer::load_shells()' alpha, and GLCanvas3D::set_shell_transparence()'s once the G-code is loaded.
private let shellAlpha: Float = 0.5
private let shellAlphaGcode: Float = 0.2

/// LocalInspectionMode: Xcode's previews, which draw no OpenGL.
private let inspection = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"

/// OrcaSlicer's Preview page. The canvas fills the window edge to edge with the
/// plate and the sliced toolpaths. The legend is a bottom sheet whose collapsed
/// part sums the print up, or on a wide canvas a panel at its side that folds
/// up to that sum, and the layer and move controls float over the canvas.
/// Until the toolpaths are read, the slicing result sits at the bottom, as the
/// "Sliced Info" box at the bottom of OrcaSlicer's sidebar.
///
/// iOS: the legend is BottomSheetScaffold's sheet drawn over the page
/// (ScaffoldSheet), not iOS's sheet: iOS shows one sheet at a time, which would
/// keep the page's dialogs from showing over it, and an iPad shows a sheet as a
/// form in the middle of the screen. The page measures the window's insets and
/// height, which Compose reads from the window. The canvas keeps its place
/// whether the sheet or the panel shows, so a window that changes size keeps
/// what the canvas shows and holds, where Compose builds it anew.
struct PreviewScreen: View {
    private let state: PreviewUiState
    private let layout: OrcaWindowLayout
    private let onSlice: () -> Void
    private let printers: PrinterActions
    private let gcodeName: () -> String
    private let gcodeNameError: () -> String?
    private let onCancelSlicing: () -> Void
    private let onExportGcode: @MainActor (ExternalDocumentReference) async -> Bool
    private let onCloseExportFinished: () -> Void
    private let onSimplifySuggested: (ScenePath) -> Void
    private let onCloseSimplifySuggestion: (ScenePath) -> Void
    private let onProfileUpdates: (_ detail: Bool) -> Void
    private let onCloseProfileUpdateInstalled: (ProfileUpdate) -> Void
    private let onShareGcode: @MainActor () async -> ExternalDocumentReference?
    private let layerGcodeActions: LayerGcodeActions
    private let onSelectPlate: (Int) -> Void
    private let onJumpTo: (ScenePath, Int) -> Void
    private let onSliceModeChange: (SliceMode) -> Void
    private let onShowAllPlates: () -> Void
    private let canvas: CanvasPreferences
    private let onSetCanvas: (_ key: String, _ value: String) -> Void
    private let notifications: PreviewNotificationActions
    private let slicedExport: SlicedExport
    private let tall: Bool
    private let xray: Bool
    private let sectionActions: SectionViewActions
    private let onSectionAimed: (Vector3) -> Void

    @State private var viewCamera = rememberPlateViewCamera()
    // GLCanvas3D's wxGLCanvas, which holds the keyboard focus as the page shows and as it is pressed.
    @State private var shortcutCanvas = rememberShortcutCanvas(.preview)
    @State private var sending = false
    // A printer on Wi-Fi is a device of the local network, so the sheet opens
    // once Android 17 has asked the user for it.
    @State private var localNetworkDenied = false
    // Plater::priv::warnings_dialog(): once an export or an upload begins, the
    // warnings of the slice's steps, the first line of each.
    @State private var warningsShown = false
    // MainFrame's m_print_select between "Print plate" and "Print all", and what the sheet sends.
    @State private var printSelectAll = false
    @State private var sendingAll = false
    // Plater::export_gcode() and Plater::send_gcode(): a template that could
    // not name the file shows its error, and nothing is saved or sent.
    @State private var nameError: String?
    // PrintHostQueueDialog: the uploads, which go on behind the screen, and the sheet that lists them.
    @State private var uploadJobs: [PrintHostJob]
    @State private var queueShown = false
    @State private var saved: Bool?
    // Export G-code and "Export plate sliced file": the file goes into a document of the user's own.
    @State private var creating: DocumentCreation?
    @State private var exporting = false
    // render_position_window()'s properties_shown, kept while the app runs.
    @State private var propertiesShown = false
    @State private var profileShown = false
    // GCodeWindow::load_gcode(): the G-code of the slice, with where its lines end.
    @State private var gcodeLines: GcodeLines?
    // The plate view owns the layer once it has it; it starts from what the G-code before left.
    @State private var layer: ToolpathsLayer?
    @State private var layerView: LayerView?
    // iOS: the toolpaths are being read, or their layer has not drawn its first frame yet.
    @State private var loadingToolpaths = false
    // GCodeViewer::m_belt_show_designed, which the one viewer keeps while the app runs.
    @State private var beltShowDesigned = previewToolpathsMemory.beltShowDesigned
    // set_section_view_ratio() and align_section_view_to_camera(): the aims this view's camera answered.
    @State private var aimsSeen: Int
    // A wide canvas: the size of the navigator and its buttons in the top right corner, which
    // the layer slider and the notifications keep clear of, where the plate bar ends, under
    // which the legend stands, and whether the legend is folded away.
    @State private var navigatorSize = CGSize.zero
    @State private var plateBarBottom: CGFloat = 0
    @State private var legendExpanded = true
    // BottomSheetScaffold's sheet state: partially expanded first.
    @State private var sheetExpanded = false
    // The collapsed sheet shows the print actions over the summary, whatever their height.
    @State private var printActionsHeight: CGFloat = 0
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog
    // The File menu's "Export toolpaths as OBJ" writes what the preview shows, while it shows
    // an extrusion (MainFrame::can_export_toolpaths()).
    @Environment(\.toolpathsExport) private var toolpathsExport
    @Environment(\.documentReference) private var documentReference
    @Environment(\.openURL) private var openURL

    init(
        state: PreviewUiState,
        layout: OrcaWindowLayout,
        onSlice: @escaping () -> Void,
        printers: PrinterActions = .none,
        /// Export G-code: the name the file is offered under, and the save itself.
        gcodeName: @escaping () -> String = { "plate.gcode" },
        /// The message that stops Export and Send when filename_format could not name the G-code.
        gcodeNameError: @escaping () -> String? = { nil },
        /// SlicingProgressNotification's Cancel.
        onCancelSlicing: @escaping () -> Void = {},
        onExportGcode: @escaping @MainActor (ExternalDocumentReference) async -> Bool = { _ in false },
        /// The export's notification closes.
        onCloseExportFinished: @escaping () -> Void = {},
        /// "Simplify model", and the close button, of the advice to simplify an object.
        onSimplifySuggested: @escaping (ScenePath) -> Void = { _ in },
        onCloseSimplifySuggestion: @escaping (ScenePath) -> Void = { _ in },
        /// "Detail." (true), and the close button, of "Configuration can update now."; the close button of a forced update's.
        onProfileUpdates: @escaping (_ detail: Bool) -> Void = { _ in },
        onCloseProfileUpdateInstalled: @escaping (ProfileUpdate) -> Void = { _ in },
        /// The G-code as Android's share sheet takes it; null when there is none.
        onShareGcode: @escaping @MainActor () async -> ExternalDocumentReference? = { nil },
        layerGcodeActions: LayerGcodeActions = .none,
        onSelectPlate: @escaping (Int) -> Void = { _ in },
        /// "Jump to" of a slicing notification: the copy of the object on the 3D editor.
        onJumpTo: @escaping (ScenePath, Int) -> Void = { _, _ in },
        onSliceModeChange: @escaping (SliceMode) -> Void = { _ in },
        onShowAllPlates: @escaping () -> Void = {},
        canvas: CanvasPreferences = CanvasPreferences(),
        /// An item of the canvas's View menu, which OrcaSlicer.conf keeps.
        onSetCanvas: @escaping (_ key: String, _ value: String) -> Void = { _, _ in },
        notifications: PreviewNotificationActions = .none,
        slicedExport: SlicedExport = .none,
        /// The window has the height for the legend beside the canvas; a phone in landscape keeps the sheet.
        tall: Bool = true,
        /// Plater::is_show_xray(): the canvas menu's "X-Ray", which the preview's menu shows but does not draw with.
        xray: Bool = false,
        /// The canvas section view's button and window, and the direction the view aimed its plane along.
        sectionActions: SectionViewActions = .none,
        onSectionAimed: @escaping (Vector3) -> Void = { _ in }
    ) {
        self.state = state
        self.layout = layout
        self.onSlice = onSlice
        self.printers = printers
        self.gcodeName = gcodeName
        self.gcodeNameError = gcodeNameError
        self.onCancelSlicing = onCancelSlicing
        self.onExportGcode = onExportGcode
        self.onCloseExportFinished = onCloseExportFinished
        self.onSimplifySuggested = onSimplifySuggested
        self.onCloseSimplifySuggestion = onCloseSimplifySuggestion
        self.onProfileUpdates = onProfileUpdates
        self.onCloseProfileUpdateInstalled = onCloseProfileUpdateInstalled
        self.onShareGcode = onShareGcode
        self.layerGcodeActions = layerGcodeActions
        self.onSelectPlate = onSelectPlate
        self.onJumpTo = onJumpTo
        self.onSliceModeChange = onSliceModeChange
        self.onShowAllPlates = onShowAllPlates
        self.canvas = canvas
        self.onSetCanvas = onSetCanvas
        self.notifications = notifications
        self.slicedExport = slicedExport
        self.tall = tall
        self.xray = xray
        self.sectionActions = sectionActions
        self.onSectionAimed = onSectionAimed
        _aimsSeen = State(initialValue: state.section?.aims ?? 0)
        _uploadJobs = State(initialValue: printers.jobs.value)
    }

    /// Plater::priv::warnings_dialog()'s warnings: those of the slice's steps.
    private var stepWarnings: [SliceNotice] { (state.result?.notices ?? []).filter(\.stepWarning) }

    private func beginExport() {
        if !stepWarnings.isEmpty { warningsShown = true }
    }

    // MainFrame::get_enable_print_status(): exporting, sending and uploading the
    // G-code need a valid slice of the current plate, exporting its sliced file
    // one that is ready for export; none while all plates are selected.
    private var allPlatesSelected: Bool { state.allPlates?.selected == true }
    private var sliceValid: Bool { state.result != nil && !allPlatesSelected }
    private var slicedFileReady: Bool { state.readyForExport && !allPlatesSelected }

    // "Print" (eSendGcode) uploads to the printer's host, which it needs; a Bambu
    // Lab printer's "Print plate" (ePrintPlate) wants a slice ready for print.
    private var printPlateEnabled: Bool {
        state.bambuVendor ? state.result?.printReady == true && !allPlatesSelected : sliceValid && state.canSendGcode
    }

    private func send() {
        if let error = gcodeNameError() { nameError = error } else { openSending() }
    }

    /// GCodeViewer::toggle_belt_show_designed() of belt G-code (is_belt_view()), and
    /// Preview::refresh_belt_view(): the toolpaths load again in the other view.
    private func toggleBeltRawGcode() {
        if previewToolpathsMemory.beltView {
            beltShowDesigned.toggle()
            previewToolpathsMemory.beltShowDesigned = beltShowDesigned
        }
    }

    /// The G-code Preview preferences: the view type the next G-code opens with,
    /// and what the loaded one shows at once (translucent filaments, dimmed layers).
    private var display: ToolpathsDisplay {
        ToolpathsDisplay(
            defaultViewType: canvas.previewDefaultViewType,
            lastViewType: canvas.previewLastViewType,
            translucentFilaments: canvas.translucentFilaments,
            dimPreviousLayers: canvas.dimPreviousLayers,
            dimBrightness: canvas.dimPreviousLayersBrightness
        )
    }

    /// The legend's view type combo: GCodeViewer remembers the pick for the "Last used" default (preview_last_view_type).
    private func changeViewType(_ type: ToolpathsViewType) {
        layer?.setViewType(type)
        if let name = type.configName { onSetCanvas(AppConfigKeys.previewLastViewType, name) }
    }

    /// GLCanvas3D::_render() of the preview: m_gcode_viewer.set_clipping_plane(_get_section_view_plane()),
    /// the plane of the Prepare page's objects, or of the toolpaths' box for a G-code without objects.
    private var sectionPlane: ClippingPlane? {
        state.sectionPlane ?? state.section.flatMap { cut in layer.flatMap { cut.plane($0.bounds) } }
    }

    /// set_section_view_ratio() and align_section_view_to_camera(): the plane faces this view's
    /// camera (-get_dir_forward()) on the first cut, and again on "Set viewing angle"; the aims to
    /// answer, nil for none. The camera is the plate view's, once it shows.
    private var aimDue: Int? {
        guard let section = state.section, section.aims != aimsSeen || section.active && section.normal == nil else { return nil }
        return viewCamera.eye() == nil ? nil : section.aims
    }

    private func openSending() {
        rememberLocalNetworkAccess { denied in
            localNetworkDenied = denied
            sending = true
        }()
    }

    /// The view of the layer, which the layer's flow gives once its viewer has drawn.
    private var view: ToolpathsView? {
        guard let layer else { return nil }
        if let layerView, layerView.layer === layer { return layerView.view }
        return layer.view.value
    }

    // GLCanvas3D::_render_imgui_select_plate_toolbar(): the statistics of all
    // plates show instead of the plate once they are all sliced.
    private var allPlatesShown: Bool {
        guard let allPlates = state.allPlates else { return false }
        return allPlates.selected && allPlates.state == .sliced
    }

    /// The layer the File menu's export writes, while its view shows an extrusion.
    private var exportable: ToolpathsLayer? { view?.canExportToolpaths == true ? layer : nil }

    private var filamentSwatches: [Color] {
        state.filamentColors.map { value in parseFilamentColor(value).map(swatch) ?? theme.colors.accent }
    }

    // A wide canvas with the height for it: the legend at its side instead of the sheet.
    private var legendBeside: Bool { layout.wide && tall }

    var body: some View {
        dialogs(content)
            .previewShortcuts(
                camera: viewCamera,
                canvas: canvas,
                onSetCanvas: onSetCanvas,
                printPlate: printPlateEnabled ? {
                    sendingAll = false
                    send()
                } : nil,
                toggleBeltRawGcode: toggleBeltRawGcode,
                plateCount: state.plateOrigins.count,
                onSelectPlate: onSelectPlate
            )
    }

    private var content: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            page(insets: insets, screenHeight: proxy.size.height + insets.top + insets.bottom)
                .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
        // WindowInsets.navigationBars, which the keyboard of a dialog leaves alone.
        .ignoresSafeArea(.keyboard)
        .task(id: ObjectIdentifier(printers.jobs)) {
            for await jobs in printers.jobs.values() { uploadJobs = jobs }
        }
        // Kotlin keys it with the path alone. A plate sliced again with its G-code still there (which
        // Android bug 13 keeps from happening) writes the same path, whose lines end elsewhere.
        .task(id: GcodeSource(path: state.result?.gcode, toolpaths: state.result?.toolpaths, job: state.result?.jobId)) {
            let gcodePath = state.result?.gcode.value
            let lines: GcodeLines? = if inspection {
                nil
            } else if let gcodePath {
                await GcodeLines.open(gcodePath)
            } else {
                nil
            }
            if Task.isCancelled { return }
            gcodeLines = lines
        }
        .task(id: ToolpathsSource(path: state.result?.toolpaths, designed: beltShowDesigned)) {
            let toolpaths = state.result?.toolpaths
            loadingToolpaths = !inspection && toolpaths != nil
            let loaded: ToolpathsLayer? = if inspection {
                nil
            } else if let toolpaths {
                await ToolpathsLayer.load(toolpaths, previewToolpathsMemory, display: display, designed: beltShowDesigned)
            } else {
                nil
            }
            // Kotlin's load() throws for a cancelled producer: the layer read meanwhile is freed.
            if Task.isCancelled {
                loaded?.release()
                return
            }
            if let loaded { loaded.keepTimeMode(loaded.statistics.keepsTimeMode()) }
            loadingToolpaths = loaded != nil
            layer = loaded
        }
        .task(id: layer.map(ObjectIdentifier.init)) {
            guard let layer else { return }
            for await next in layer.view.values() { layerView = LayerView(layer: layer, view: next) }
        }
        .task(id: layer.map(ObjectIdentifier.init)) {
            guard let layer else { return }
            for await drawn in layer.drawn.values() where drawn { loadingToolpaths = false }
        }
        .onChange(of: LayerValue(layer, display), initial: true) { _, shown in shown.layer?.setDisplay(shown.value) }
        .onChange(of: LayerValue(layer, sectionPlane), initial: true) { _, shown in shown.layer?.setClippingPlane(shown.value) }
        .onChange(of: aimDue, initial: true) { _, aims in
            guard let aims, let forward = viewCamera.eye()?.forward else { return }
            aimsSeen = aims
            onSectionAimed(Vector3(x: -forward.x, y: -forward.y, z: -forward.z))
        }
        // DisposableEffect(exportable): the writer of the layer shown, none once the page goes.
        .onAppear { keepToolpathsExport() }
        .onChange(of: exportable.map(ObjectIdentifier.init)) { keepToolpathsExport() }
        .onDisappear { toolpathsExport.wrappedValue = nil }
    }

    private func keepToolpathsExport() {
        if let layer = exportable {
            toolpathsExport.wrappedValue = { path in await Task.detached { layer.exportToObj(path) }.value }
        } else {
            toolpathsExport.wrappedValue = nil
        }
    }

    @ViewBuilder
    private func page(insets: EdgeInsets, screenHeight: CGFloat) -> some View {
        let navigationBar = insets.bottom
        let shown = layer
        let view = self.view
        // The collapsed sheet shows the print actions over the summary, whatever their height.
        let peek: CGFloat = shown != nil && view != nil && !allPlatesShown ? sheetPeekHeight + printActionsHeight + navigationBar : 0
        ZStack(alignment: .bottom) {
            OrcaCanvas {
                canvasContent(insets: insets, shown: shown, view: view, peek: peek)
            }
            // iOS: the center of mass details stand over the page's controls, as Compose's Popup does.
            .centerOfMassDetailsHost()
            .coordinateSpace(.named(previewCanvasSpace))
            .shortcutCanvas(shortcutCanvas)
            // A wide canvas with the height for it has the legend at its side instead.
            if !legendBeside, let shown, let view {
                ScaffoldSheet(peek: peek, expanded: $sheetExpanded) {
                    ToolpathsSheet(
                        view: view,
                        statistics: shown.statistics,
                        imperial: canvas.imperialUnits,
                        onViewTypeChange: changeViewType,
                        onRoleVisibleChange: { shown.setRoleVisible($0, $1) },
                        onOptionVisibleChange: { shown.setOptionVisible($0, $1) },
                        gcodeWindow: canvas.gcodeWindow,
                        onGcodeWindowChange: { onSetCanvas(AppConfigKeys.showGcodeWindow, String($0)) },
                        layerGcodes: state.layerGcodes,
                        onTimeModeChange: { shown.setTimeMode($0) },
                        // m_only_gcode_in_preview: the presets the G-code names.
                        gcodeSettings: state.previewOnly == .gcode ? state.result?.settingsIds : nil,
                        header: AnyView(
                            VStack(spacing: 0) { printActions }
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { printActionsHeight = $0 }
                        ),
                        navigationBar: navigationBar,
                        screenHeight: screenHeight
                    )
                }
            }
        }
    }

    // The print button's exports, the upload and the share sheet, or the slice button while the codes on the
    // layers wait for a new slice: the top of the legend's sheet, or of its panel on a wide canvas, as the
    // print and export buttons stand at the top of the desktop window.
    @ViewBuilder
    private var printActions: some View {
        let colors = theme.colors
        // PrintHost::upload: the sliced plate goes to a printer of the
        // user, which the desktop app sends from its sidebar.
        // A code changed on the slider makes the slice invalid
        // (PartPlate::update_slice_result_valid_state): the plate is sliced again first.
        if state.outdated {
            Text(PreviewStrings.layerCodesOutdated)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 8)
        }
        if state.outdated {
            // MainFrame::update_slice_print_status(): the slice button is back, printing waits for it.
            let progress = state.slicingProgress
            SliceButton(
                mode: state.sliceMode,
                enabled: state.sliceEnabled,
                onSlice: onSlice,
                onModeChange: onSliceModeChange,
                text: progress.map { PreviewStrings.slicingProgress(Double($0 * 100).roundToInt()) }
            )
            // Modifier.fillMaxWidth(): the split button keeps its width at the start of the row.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        } else {
            HStack(alignment: .center, spacing: 0) {
                printButtons
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var printButtons: some View {
        // The print button's exports: "Export G-code file", or "Export plate sliced file"
        // by default for a printer that takes a .gcode.3mf and has no host.
        if state.exportsSlicedFile {
            OrcaButton(
                catalog.translate("Export plate sliced file"),
                onClick: {
                    if let error = slicedExport.nameError() { nameError = error } else { create(.sliced, slicedExport.name()) }
                },
                enabled: slicedFileReady
            )
            .orcaButtonFillsWidth()
        } else {
            OrcaButton(
                CoreUIStrings.gcodeSave,
                onClick: {
                    if let error = gcodeNameError() { nameError = error } else { create(.gcode, gcodeName()) }
                },
                enabled: sliceValid
            )
            .orcaButtonFillsWidth()
        }
        if state.printAllSupported {
            // A Bambu Lab printer sent to SimplyPrint: "Print plate" or "Print all", as the drop-down chose.
            OrcaSplitButton(
                catalog.translate(printSelectAll ? "Print all" : "Print plate"),
                onClick: {
                    sendingAll = printSelectAll
                    send()
                },
                menuDescription: catalog.translate("Print plate") + ", " + catalog.translate("Print all"),
                menu: {
                    for all in [false, true] {
                        OrcaMenuCheckItem(
                            catalog.translate(all ? "Print all" : "Print plate"),
                            checked: all == printSelectAll,
                            onClick: { printSelectAll = all }
                        )
                    }
                },
                enabled: printSelectAll ? state.allReadyForPrint : printPlateEnabled
            )
            // weight(1f): the split button keeps its width at the start of its half.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 8)
        } else {
            OrcaButton(
                CoreUIStrings.printerHostSend,
                onClick: {
                    sendingAll = false
                    send()
                },
                enabled: printPlateEnabled
            )
            .orcaButtonFillsWidth()
            .padding(.leading, 8)
        }
        if !uploadJobs.isEmpty {
            PrintHostQueueButton(jobs: uploadJobs, onClick: { queueShown = true })
                .padding(.leading, 4)
        }
        // Android's share sheet, the phone's way of handing the file to another app; iOS's share glyph.
        OrcaIconButton(
            image: Image(systemName: "square.and.arrow.up"),
            contentDescription: CoreUIStrings.share,
            onClick: {
                Task { @MainActor in
                    if let document = await onShareGcode() { shareDocument(document, mimeType: gcodeMimeType) }
                }
            },
            enabled: sliceValid
        )
        .padding(.leading, 4)
    }

    /// The file dialog of Export G-code or of "Export plate sliced file", offering `name`.
    private func create(_ kind: DocumentCreation.Kind, _ name: String) {
        creating = DocumentCreation(kind: kind, name: name)
        exporting = true
    }

    /// The document the user created: Export G-code writes the G-code into it,
    /// "Export plate sliced file" the current plate's sliced file.
    private func created(_ result: Result<URL, any Error>) {
        let kind = creating?.kind
        creating = nil
        guard case .success(let url) = result, let kind else { return }
        let document = documentReference(url)
        switch kind {
        case .gcode:
            Task { @MainActor in
                beginExport()
                // Plater::export_gcode(): a notification says where the file went; a failure keeps its message box.
                if !(await onExportGcode(document)) { saved = false }
            }
        case .sliced:
            // Plater::export_gcode_3mf()'s file dialog for the current plate, whose message boxes the export shows itself.
            Task { @MainActor in _ = await slicedExport.export(document) }
        }
    }

    @ViewBuilder
    private func canvasContent(insets: EdgeInsets, shown: ToolpathsLayer?, view: ToolpathsView?, peek: CGFloat) -> some View {
        // Previews have no OpenGL; they show the canvas colour.
        if !inspection {
            plateView(shown: shown, view: view)
            // The 3D navigator and the canvas toolbar (View menu and zoom button) under it; the layer
            // slider takes the right side and the legend and the move slider the bottom, so they stand
            // under the sidebar's button. A wide canvas has the legend at the left, and them in the
            // top right corner as on the Prepare page, the buttons beside the navigator as OrcaSlicer
            // sets them (GLCanvas3D::_render_canvas_toolbar() at m_canvas_toolbar_pos), the layer
            // slider under them.
            let navigator = canvas.navigator ? PlateNavigator(camera: viewCamera, faceLabels: navigatorFaceLabels(catalog: catalog)) : nil
            let viewButtons = CanvasViewButtons(
                canvas: canvas,
                onView: { view in
                    if let view { viewCamera.selectView(view) } else { viewCamera.defaultView() }
                },
                onSet: { key, value in
                    onSetCanvas(key, value)
                    // MainFrame's camera menu items run update_ui_from_settings().
                    if key == AppConfigKeys.usePerspectiveCamera { viewCamera.applyFreeCameraCorrection() }
                },
                onZoom: { viewCamera.zoomToFit() },
                preview: true,
                section: state.section,
                sectionActions: sectionActions,
                imex: state.imexPrinter,
                // Belt printers: the raw machine-frame G-code instead of the designed view.
                beltRawGcode: shown?.belt.map { _ in !beltShowDesigned },
                onToggleBeltRawGcode: toggleBeltRawGcode,
                xray: xray
            )
            NavigatorStack(row: legendBeside, spacing: 8) {
                navigator
                viewButtons
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                if legendBeside { navigatorSize = size }
            }
            .padding(
                legendBeside
                    ? EdgeInsets(top: 12, leading: 0, bottom: 0, trailing: insets.trailing + 12)
                    : EdgeInsets(top: 56, leading: insets.leading + 12, bottom: 0, trailing: 0)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: legendBeside ? .topTrailing : .topLeading)
        }
        if allPlatesShown, let allPlates = state.allPlates {
            AllPlatesStatsPanel(
                statistics: allPlates.statistics,
                filamentColors: filamentSwatches,
                imperial: canvas.imperialUnits,
                stealth: view?.timeMode == .stealth
            )
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
        }
        // The notifications of the preview's canvas, under the plate bar, beside the
        // navigator and clear of the layer slider and of the label of its top layer.
        // A wide canvas has them beside the navigator in the top right corner, over the
        // legend where the canvas is too narrow for both.
        canvasNotifications
            .frame(maxWidth: .infinity, alignment: legendBeside ? .trailing : .center)
            .padding(
                legendBeside
                    ? EdgeInsets(top: 12, leading: insets.leading + OrcaSidebarToggleSpace, bottom: 0, trailing: insets.trailing + navigatorSize.width + 24)
                    : EdgeInsets(top: 112, leading: insets.leading + 96, bottom: 0, trailing: insets.trailing + 72)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .zIndex(legendBeside ? 1 : 0)
        // The preview's plate bar (GLCanvas3D::_render_imgui_select_plate_toolbar), with how far each plate is sliced.
        if state.plateBar {
            PlateStrip(
                count: state.plateOrigins.count,
                // No plate is picked while the statistics of all of them are.
                current: state.allPlates?.selected == true ? -1 : state.currentPlate,
                onSelect: onSelectPlate,
                enabled: state.canSelectPlate,
                leading: {
                    if let stats = state.allPlates {
                        AllPlatesItem(stats: stats, enabled: state.canSliceAll, onClick: onShowAllPlates)
                    }
                },
                itemBackground: { index in
                    if let slice = state.plateSlices.getOrNull(index) { PlateSliceMark(slice: slice) }
                }
            )
            // onGloballyPositioned { boundsInParent().bottom }: where the strip ends in the canvas.
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(previewCanvasSpace)).maxY } action: { plateBarBottom = $0 }
            .padding(.leading, insets.leading + OrcaSidebarToggleSpace)
            .padding(.trailing, insets.trailing)
            .padding(.top, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        pageContent(insets: insets, shown: shown, view: view, peek: peek)
        // iOS: the toolpaths of a large print take seconds to show after its slice, while the
        // Android version's page stands empty; the shells of the objects are behind this one.
        if loadingToolpaths && !allPlatesShown {
            busy(catalog.translate("Loading") + "...")
                .padding(20)
                .orcaSurface(theme.colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .allowsHitTesting(false)
        }
    }

    private func plateView(shown: ToolpathsLayer?, view: ToolpathsView?) -> some View {
        let untitled = catalog.translate("Untitled")
        // GLCanvas3D::CenterOfMass::render() of the preview while "Center of mass" is on: the G-code's
        // masses, of the finished print and of what is printed up to the slider's top layer.
        let gcodeCenterOfMass: GcodeCenterOfMass? = if let view, let shown, canvas.centerOfMass, !shown.masses.isEmpty {
            GcodeCenterOfMass(masses: shown.masses, topLayer: view.upperLayer, layerCount: view.layerZs.count)
        } else {
            nil
        }
        // GCodeViewer::render_markers(): the secondary carriages of the plate's parallel mode, coloured by
        // filament in the Filament view (EViewType::ColorPrint) and by carriage elsewhere.
        let imexMarkers = state.imexMarkerPlan.map { plan in
            ImexMarkers(
                plan: plan,
                colors: imexMarkerColors(
                    plan,
                    state.imexPhysicalExtruderMap,
                    state.imexHeadFilamentMap,
                    state.filamentColors,
                    view?.viewType == .colorPrint
                ),
                toolheadBoxes: canvas.imexToolheadBoxes
            )
        }
        return PlateView(
            plate: state.plate,
            objects: [],
            filamentColors: state.filamentColors.compactMap(parseFilamentColor),
            selectedObject: nil,
            gizmo: nil,
            flatteningPlanes: [],
            editable: false,
            onSelectObject: { _ in },
            onPlaceObject: { _, _, _ in },
            onOpenObjectMenu: { _, _ in },
            contentDescription: PreviewStrings.previewView,
            layer: shown,
            // The toolpaths stand where the current plate does (GCodeProcessor::set_xy_offset).
            plateOrigins: state.plateOrigins,
            currentPlate: state.currentPlate,
            followCurrentPlate: true,
            plateNames: state.plateNames.map { $0.ifEmpty(untitled) },
            plateImexModes: state.plateImexModes,
            orbitSpeed: canvas.orbitSpeed,
            freeCamera: canvas.freeCamera,
            zoomToFingers: canvas.zoomToMouse,
            antialiasingSamples: canvas.antialiasingSamples,
            // The FPS overlay beside the sidebar button; the layer slider takes the top right corner.
            graphics: PlateGraphics(
                fxaa: canvas.fxaa,
                fpsCap: canvas.fpsCap,
                fpsOverlay: canvas.fpsOverlay,
                fpsAlignment: .topLeading,
                fpsPadding: EdgeInsets(top: 19, leading: 58, bottom: 0, trailing: 0)
            ),
            options: PlateViewOptions(
                perspective: canvas.perspective,
                autoPerspective: canvas.autoPerspective,
                axes: canvas.axes,
                gridlines: canvas.gridlines,
                // GLCanvas3D::_is_realistic_view_enabled(): Preview needs its own opt-in.
                realistic: canvas.realistic && canvas.realisticPreview,
                phong: canvas.phong,
                shadows: canvas.shadows,
                ssao: canvas.ssao,
                gloss: canvas.realisticGloss
            ),
            onPerspectiveChange: { onSetCanvas(AppConfigKeys.usePerspectiveCamera, String($0)) },
            camera: viewCamera,
            smoothNormals: canvas.smoothNormals,
            // PartPlate::render_logo() of a Bambu Lab plate, without the calibration lines (render_cali).
            bedType: state.bedType,
            // Preview::load_print_as_fff(): the shells, more see-through once the G-code shows.
            shells: PlateShells(objects: state.shells, alpha: view != nil ? shellAlphaGcode : shellAlpha),
            toolMarker: view?.marker,
            // ORCA Tilt the marker to the layer normal of the designed belt view.
            toolMarkerAxis: shown?.belt.flatMap { $0.designedShown ? $0.nozzleAxis : nil },
            imexMarkers: imexMarkers,
            // PartPlate::render_exclusion_volume_previews() of every plate, whole with
            // Plater::are_collision_volumes_shown(); the intersections are the 3D view's.
            exclusion: PlateExclusion(heights: state.exclusionHeights, showAll: canvas.collisionVolumes, colors: state.exclusionColors),
            gcodeCenterOfMass: gcodeCenterOfMass,
            centerOfMassDetails: { details, close in AnyView(CenterOfMassDetailsPanel(details: details, onClose: close)) },
            onPress: { shortcutCanvas.requestFocus() }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var canvasNotifications: some View {
        let showHints = canvas.showHints
        let keepHints = { (on: Bool) in onSetCanvas(AppConfigKeys.showHints, String(on)) }
        // The slicing progress Orca shows on the preview's canvas once Slice moved there.
        let progress = state.slicingProgress
        let job = state.slicingJob
        return VStack(alignment: legendBeside ? .trailing : .center, spacing: 8) {
            SliceCompletedNotification(completions: state.slicesCompleted, sliceRunning: progress != nil && job != nil) {
                DailyTipsPanel(expanded: showHints, onExpand: keepHints)
            }
            SliceCancelledNotification(cancellations: state.slicesCancelled, sliceRunning: progress != nil && job != nil) {
                DailyTipsPanel(expanded: showHints, onExpand: keepHints)
            }
            if let progress, let job {
                SlicingNotification(
                    job: AnyHashable(job),
                    title: state.slicingCancelling ? PreviewStrings.slicingCancelling : PreviewStrings.slicingProgress(Double(progress * 100).roundToInt()),
                    detail: state.slicingDetail,
                    progress: progress,
                    cancelLabel: catalog.translate("Cancel"),
                    onCancel: onCancelSlicing,
                    showHints: showHints,
                    onShowHints: keepHints
                )
            }
            if let name = state.exportFinished { ExportFinishedNotification(name: name, onClose: onCloseExportFinished) }
            ForEach(state.simplifySuggestions.indices, id: \.self) { index in
                let target = state.simplifySuggestions[index]
                SimplifySuggestionNotification(
                    name: target.displayName(),
                    onSimplify: { onSimplifySuggested(target.mesh) },
                    onClose: { onCloseSimplifySuggestion(target.mesh) }
                )
            }
            if state.profileUpdates?.notified == true {
                ProfileUpdateAvailableNotification(onDetail: { onProfileUpdates(true) }, onClose: { onProfileUpdates(false) })
            }
            ForEach(state.profileUpdatesInstalled.indices, id: \.self) { index in
                let update = state.profileUpdatesInstalled[index]
                ProfileUpdateFinishedNotification(vendor: update.vendor, version: update.version, onClose: { onCloseProfileUpdateInstalled(update) })
            }
            preservedNotifications
        }
    }

    // The notifications that stay on the preview (NotificationManager::set_in_preview()):
    // the validation error, the objects laid over the plate, the slicing notifications,
    // the warnings of the plate's filaments and the plate's problem.
    @ViewBuilder
    private var preservedNotifications: some View {
        if let error = state.validationError {
            ValidationNotification(
                level: .error,
                title: catalog.translate("Error:"),
                text: error.text,
                objectName: error.targetObject?.displayName(),
                option: error.option,
                onJumpTo: { notifications.jumpToValidation(error) }
            )
        }
        if !state.clashedObjects.isEmpty { ObjectClashedNotification(names: state.clashedObjects.map { $0.displayName() }) }
        if let sliced = state.result {
            ForEach(sliced.notices.indices, id: \.self) { index in
                let notice = sliced.notices[index]
                let target = sliced.objects.getOrNull(notice.objectIndex)
                SliceNoticeNotification(
                    notice: notice,
                    objectName: target?.displayName(),
                    onJumpTo: { if let target { onJumpTo(target.mesh, max(notice.instanceIndex, 0)) } }
                )
            }
            if sliced.postProcessSkipped { PostProcessSkippedNotification() }
        }
        ForEach(state.plateNotices.indices, id: \.self) { index in PlateNoticeNotification(notice: state.plateNotices[index]) }
        if let problem = state.problem {
            PlateProblemNotification(
                problem: problem,
                objectNames: state.problemObjects.map { $0.displayName() },
                onJumpTo: { notifications.jumpToObjects(problem.objects) },
                onClose: notifications.closeProblem
            )
        }
    }

    private func busy(_ text: String) -> some View {
        VStack(alignment: .center, spacing: 12) {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(theme.colors.accent)
            Text(text)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body14)
        }
    }

    @ViewBuilder
    private func pageContent(insets: EdgeInsets, shown: ToolpathsLayer?, view: ToolpathsView?, peek: CGFloat) -> some View {
        let colors = theme.colors
        let controls = EdgeInsets(top: 0, leading: insets.leading, bottom: insets.bottom, trailing: insets.trailing)
        let result = state.result
        if allPlatesShown {
            EmptyView()
        } else if result == nil, let loading = state.gcodeLoading {
            // Plater::load_gcode()'s wxBusyCursor while the G-code is read.
            busy(catalog.format(OrcaText(msgid: "Loading file: %s", args: [loading])))
                .padding(controls)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else if result == nil {
            VStack(alignment: .center, spacing: 12) {
                Text(PreviewStrings.previewEmpty)
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body14)
                if state.sliceEnabled {
                    SliceButton(mode: state.sliceMode, enabled: true, onSlice: onSlice, onModeChange: onSliceModeChange)
                }
            }
            .padding(controls)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else if let shown, let view, let result {
            ToolpathsControls(
                layer: shown,
                view: view,
                // A wide canvas has no sheet: the controls keep clear of the navigation bar alone.
                bottomInset: legendBeside ? insets.bottom : peek,
                layerGcodes: LayerGcodeUi(
                    codes: state.layerGcodes,
                    rules: result.layerGcodeRules,
                    filamentColors: filamentSwatches,
                    actions: layerGcodeActions,
                    // GCodeViewer::load_as_gcode(): no menu on the slider of a G-code file or an exported file.
                    menuEnabled: state.previewOnly == nil
                ),
                // GCodeViewer::SequentialView::render(): the window while it is on and the move has a line.
                gcodeWindow: gcodeLines.flatMap { lines in
                    canvas.gcodeWindow && view.currentLine > 0 ? AnyView(GcodeWindow(lines: lines, current: view.currentLine)) : nil
                },
                // SequentialView::render(): the marker's position window while the marker shows.
                positionWindow: view.vertex.map { vertex in
                    AnyView(ToolPositionWindow(vertex: vertex, viewType: view.viewType, propertiesShown: propertiesShown, onPropertiesShownChange: { propertiesShown = $0 }))
                },
                positionDetails: view.vertex.flatMap { vertex in propertiesShown ? AnyView(positionDetails(vertex, view)) : nil },
                wide: layout.wide,
                topInset: legendBeside && navigatorSize.height > 0 ? navigatorSize.height + 12 : 0,
                // The legend at the left under the plate bar, or under the sidebar's button.
                legend: legendBeside
                    ? AnyView(
                        ToolpathsLegendPanel(
                            view: view,
                            statistics: shown.statistics,
                            imperial: canvas.imperialUnits,
                            onViewTypeChange: changeViewType,
                            onRoleVisibleChange: { shown.setRoleVisible($0, $1) },
                            onOptionVisibleChange: { shown.setOptionVisible($0, $1) },
                            expanded: legendExpanded,
                            onExpandedChange: { legendExpanded = $0 },
                            gcodeWindow: canvas.gcodeWindow,
                            onGcodeWindowChange: { onSetCanvas(AppConfigKeys.showGcodeWindow, String($0)) },
                            layerGcodes: state.layerGcodes,
                            onTimeModeChange: { shown.setTimeMode($0) },
                            // m_only_gcode_in_preview: the presets the G-code names.
                            gcodeSettings: state.previewOnly == .gcode ? result.settingsIds : nil,
                            actions: AnyView(printActions)
                        )
                    )
                    : nil,
                legendTop: state.plateBar ? plateBarBottom + 8 : OrcaSidebarToggleSpace
            )
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
        } else if shown == nil, let result {
            VStack(alignment: .leading, spacing: 0) {
                SlicedInfo(result: result)
                // PrintHost::upload: the G-code goes to a printer of the user.
                HStack(alignment: .center, spacing: 0) {
                    OrcaButton(
                        CoreUIStrings.printerHostSend,
                        onClick: {
                            sendingAll = false
                            send()
                        },
                        enabled: printPlateEnabled
                    )
                    .orcaButtonFillsWidth()
                    if !uploadJobs.isEmpty {
                        PrintHostQueueButton(jobs: uploadJobs, onClick: { queueShown = true })
                            .padding(.leading, 4)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .frame(maxWidth: layout.wide ? 480 : nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: layout.wide ? .bottomLeading : .bottom)
        }
    }

    private func positionDetails(_ vertex: ToolpathsVertex, _ view: ToolpathsView) -> some View {
        // The profile's window by the properties (ToolPositionTableWnd), above them here.
        let profileExists = vertex.extrusion || vertex.type == .travel || vertex.type == .wipe
        return VStack(alignment: .center, spacing: 8) {
            if let profile = view.speedProfile, profileShown && profileExists {
                ActualSpeedWindow(profile: profile)
                    .frame(maxWidth: .infinity)
            }
            ToolPropertiesWindow(vertex: vertex, profileShown: profileShown, onProfileShownChange: { profileShown = $0 })
                .frame(maxWidth: .infinity)
        }
    }

    /// The dialogs and sheets of the page, shown by its state.
    private func dialogs(_ content: some View) -> some View {
        content
            .settingsNoticeDialog(dialog: warningsShown ? warningsDialog : nil, onDismiss: { warningsShown = false })
            .sendToPrinterSheet(
                isPresented: sending,
                load: printers.load,
                onSend: { printer, startPrint, options in
                    sending = false
                    beginExport()
                    // send_gcode_legacy(): a .gcode.3mf names the plate it carries, 1-based, the
                    // current one for "Print all" too, whose file carries every plate.
                    var sent = options
                    if options.use3mf {
                        sent.plateIndex = state.currentPlate + 1
                        sent.allPlates = sendingAll
                    }
                    printers.send(printer, startPrint, sent)
                },
                onDismiss: { sending = false },
                loadSlots: printers.slots,
                filaments: printers.filaments(),
                notice: localNetworkDenied ? CoreUIStrings.printerHostLocalNetwork : nil,
                loadFlashforgeSlots: printers.flashforgeSlots,
                plateBedType: printers.plateBedType(),
                loadPrinter3dOsLists: printers.printer3dOsLists,
                loadRecent: printers.recentChoices,
                keepRecent: printers.keepChoices,
                uploadName: gcodeName(),
                loadGroups: printers.groups,
                loadStorage: printers.storage,
                switchToDeviceTab: printers.switchToDeviceTab(),
                keepSwitchToDeviceTab: printers.keepSwitchToDeviceTab
            )
            .printHostQueueSheet(isPresented: queueShown && !uploadJobs.isEmpty, jobs: uploadJobs, onCancel: printers.cancelUpload, onDismiss: { queueShown = false })
            .printHostJobsReport(
                jobs: uploadJobs,
                onAcknowledge: printers.acknowledgeUpload,
                onCompleted: { job in
                    // PrintHostJobQueue::priv::perform_job(): the Device tab once the upload went through.
                    if job.switchToDeviceTab { printers.openDevice() }
                    // A host that opens a page after the upload (SimplyPrint's import, 3DPrinterOS's quick print):
                    // the desktop opens it in the browser.
                    if let url = job.openUrl { openInBrowser(openURL, url) }
                }
            )
            .exportResultDialog(title: catalog.translate("Export G-code"), written: saved, success: CoreUIStrings.gcodeSaved, onDismiss: { saved = nil })
            .nameErrorDialog(message: nameError, onDismiss: { nameError = nil })
            // rememberLauncherForActivityResult(CreateDocument(type)): iOS's file
            // exporter writes an empty file of the name where the user picks, which
            // the export then fills (AppDocumentExport).
            .fileExporter(
                isPresented: $exporting,
                document: PlaceholderDocument(),
                contentTypes: [creating?.kind.contentType ?? .data],
                defaultFilename: creating?.name,
                onCompletion: { created($0) },
                onCancellation: { creating = nil }
            )
    }

    private var warningsDialog: SettingsDialog {
        SettingsDialog(
            id: "warnings_dialog",
            icon: .info,
            title: [OrcaText(msgid: "warnings")],
            text: [OrcaText(msgid: "There are warnings after slicing models:"), OrcaText(msgid: "\n")] +
                stepWarnings.map { warning in OrcaText(msgid: "\n" + firstLine(warning.text.first?.msgid ?? "")) },
            question: false,
            yes: nil,
            no: nil
        )
    }
}

/// What the lines of the G-code are read from: the file, and the slice that wrote it.
private struct GcodeSource: Hashable {
    let path: OutputPath?
    let toolpaths: ScenePath?
    let job: SliceJobId?
}

/// What the toolpaths are read from: produceState(null, toolpaths, beltShowDesigned).
private struct ToolpathsSource: Hashable {
    let path: ScenePath?
    let designed: Bool
}

/// A value the layer shown takes: LaunchedEffect(shown, value).
private struct LayerValue<Value: Equatable>: Equatable {
    let layer: ToolpathsLayer?
    let value: Value

    init(_ layer: ToolpathsLayer?, _ value: Value) {
        self.layer = layer
        self.value = value
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.layer === rhs.layer && lhs.value == rhs.value }
}

/// The layer's view as its flow gave it last, with the layer it is of.
private struct LayerView {
    let layer: ToolpathsLayer
    let view: ToolpathsView?
}

/// Kotlin's substringBefore('\n'), by code point: Swift reads "\r\n" as one character.
private func firstLine(_ text: String) -> String {
    guard let end = text.unicodeScalars.firstIndex(of: "\n") else { return text }
    return String(text.unicodeScalars[..<end])
}

/// Compose's Color(red, green, blue, alpha) of a filament's colour.
private func swatch(_ color: ColorRgba) -> Color {
    Color(.sRGB, red: Double(color.red), green: Double(color.green), blue: Double(color.blue), opacity: Double(color.alpha))
}

/// A file dialog of the page and the name it offers.
private struct DocumentCreation: Equatable {
    enum Kind: Equatable {
        case gcode
        case sliced

        /// The type of GCODE_MIME_TYPE or SLICED_FILE_MIME_TYPE, which iOS tells by the file's extension.
        var contentType: UTType {
            switch self {
            case .gcode: gcodeContentType
            case .sliced: slicedFileContentType
            }
        }
    }

    let kind: Kind
    let name: String
}

/// The empty document iOS's exporter writes, as ActivityResultContracts.CreateDocument creates one.
private struct PlaceholderDocument: FileDocument {
    static let readableContentTypes: [UTType] = [gcodeContentType, slicedFileContentType]

    init() {}

    init(configuration: ReadConfiguration) throws {}

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data())
    }
}

/// The type a G-code file is offered under, as OrcaSlicer writes .gcode.
private let gcodeMimeType = "text/x-gcode"

/// The type a plate's sliced file (.gcode.3mf) is offered under, a 3MF project's.
private let slicedFileMimeType = "model/3mf"

/// iOS's types of the two, by the extensions the files take, which iOS tells
/// a document's type by (a share and an exporter take no MIME type).
private let gcodeContentType = UTType(filenameExtension: "gcode", conformingTo: .data) ?? .data
private let slicedFileContentType = UTType(filenameExtension: "3mf", conformingTo: .data) ?? .data

/// BottomSheetScaffold's standard sheet, over the page at its bottom edge:
/// `peek` of it shows while it is collapsed, all of it once expanded, and a
/// drag moves it between the two, settling where it was flung. The top of the
/// content (scaffoldSheetDragArea(), the handle and what stands under it)
/// takes the drags in either state; the rest, which scrolls once expanded,
/// takes them while the sheet is collapsed.
private struct ScaffoldSheet<Content: View>: View {
    private let peek: CGFloat
    @Binding private var expanded: Bool
    private let content: Content
    @State private var height: CGFloat = 0
    @State private var drag: CGFloat = 0
    @Environment(\.orcaTheme) private var theme

    init(peek: CGFloat, expanded: Binding<Bool>, @ViewBuilder content: () -> Content) {
        self.peek = peek
        self._expanded = expanded
        self.content = content()
    }

    var body: some View {
        let collapsed = max(height - peek, 0)
        let resting: CGFloat = expanded ? 0 : collapsed
        VStack(spacing: 0) {
            content
                .scrollDisabled(!expanded)
                .environment(
                    \.scaffoldSheetDrag,
                    ScaffoldSheetDrag(changed: { drag = $0.translation.height }, ended: { settle($0, collapsed) })
                )
        }
        .frame(maxWidth: .infinity)
        // sheetContentColor, sheetContainerColor, sheetShape and sheetShadowElevation.
        .foregroundStyle(theme.colors.text)
        .orcaSurface(theme.colors.window, in: UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .circular), elevation: 8)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .gesture(dragGesture(collapsed), including: expanded ? .subviews : .all)
        .offset(y: min(max(resting + drag, 0), collapsed))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func dragGesture(_ collapsed: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in drag = value.translation.height }
            .onEnded { value in settle(value, collapsed) }
    }

    /// The sheet let go of: expanded or collapsed, as the drag flung it.
    private func settle(_ value: DragGesture.Value, _ collapsed: CGFloat) {
        let resting: CGFloat = expanded ? 0 : collapsed
        let end = resting + value.predictedEndTranslation.height
        withAnimation(.smooth(duration: 0.3)) {
            expanded = end < collapsed / 2
            drag = 0
        }
    }
}

/// What a drag of a ScaffoldSheet's content does to the sheet: it follows the
/// finger, and settles where the finger flung it.
struct ScaffoldSheetDrag {
    let changed: (DragGesture.Value) -> Void
    let ended: (DragGesture.Value) -> Void
}

extension EnvironmentValues {
    /// The drag of the ScaffoldSheet around a view; nil outside one.
    @Entry var scaffoldSheetDrag: ScaffoldSheetDrag?
}

extension View {
    /// The top of a ScaffoldSheet's content, which moves the sheet whether it
    /// is collapsed or expanded, as the sheet's handle does.
    func scaffoldSheetDragArea() -> some View {
        modifier(ScaffoldSheetDragArea())
    }
}

private struct ScaffoldSheetDragArea: ViewModifier {
    @Environment(\.scaffoldSheetDrag) private var drag

    func body(content: Content) -> some View {
        if let drag {
            content
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 8, coordinateSpace: .global)
                        .onChanged(drag.changed)
                        .onEnded(drag.ended)
                )
        } else {
            content
        }
    }
}

/// The canvas's own coordinates, in which the plate bar tells where it ends (Compose's boundsInParent()).
private let previewCanvasSpace = "PreviewCanvas"

/// The Android version's Column of the navigator over the canvas toolbar's
/// buttons, centred, or on a wide canvas (`row`) its Row of the buttons and the
/// navigator after them, tops aligned, `spacing` apart. The subviews are the
/// navigator, while it shows, and the buttons.
///
/// iOS: one arrangement for both, so the navigator and the View menu keep their
/// places in the page as the canvas changes between them, where Compose builds
/// them anew: a navigator made anew would let go of its square after the new
/// one took it (PlateNavigator), and the menu's sheet would close.
private struct NavigatorStack: Layout {
    let row: Bool
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let gaps = spacing * CGFloat(max(sizes.count - 1, 0))
        return row
            ? CGSize(width: sizes.reduce(0) { $0 + $1.width } + gaps, height: sizes.map(\.height).max() ?? 0)
            : CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.reduce(0) { $0 + $1.height } + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var at = row ? bounds.minX : bounds.minY
        // The row has the buttons first, the navigator at the corner.
        for subview in row ? Array(subviews.reversed()) : Array(subviews) {
            let size = subview.sizeThatFits(.unspecified)
            if row {
                subview.place(at: CGPoint(x: at, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(size))
                at += size.width + spacing
            } else {
                subview.place(at: CGPoint(x: bounds.midX, y: at), anchor: .top, proposal: ProposedViewSize(size))
                at += size.height + spacing
            }
        }
    }
}

private struct SlicedInfo: View {
    let result: PlateSliceResult

    var body: some View {
        OrcaInfoPanel(
            title: PreviewStrings.slicedInfo,
            items: [
                OrcaInfoItem(label: PreviewStrings.estimatedTime, value: printTime(result.statistics.estimatedPrintTimeSeconds)),
                OrcaInfoItem(label: PreviewStrings.usedFilament, value: filamentLength(result.statistics.filamentMillimeters)),
                OrcaInfoItem(label: PreviewStrings.layers, value: String(result.statistics.layerCount)),
                // The objects the plate printed: a copy inside its build volume when it was sliced.
                OrcaInfoItem(
                    label: PreviewStrings.model,
                    value: result.objects.filter { plateObject in plateObject.instances.contains { $0.printable && $0.inspection.fit == .inside } }
                        .map { $0.displayName() }.joined(separator: ", ")
                ),
            ]
        )
    }
}

private let previewResult = PlateSliceResult(
    jobId: SliceJobId("preview"),
    objects: [
        .calibrationCube(
            PlateObject.CalibrationCube(
                instances: [
                    PlateInstance(
                        inspection: ModelInspection(
                            facetCount: 12,
                            dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
                            boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
                            mesh: ScenePath("preview.mesh"),
                            placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
                            fit: .inside,
                            boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
                            rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
                            unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
                        )
                    ),
                ]
            )
        ),
    ],
    gcode: OutputPath("/files/gcode/calibration-cube-20mm.gcode"),
    statistics: SliceStatistics(layerCount: 100, estimatedPrintTimeSeconds: 731, filamentMillimeters: 1209.0)
)

#Preview("Compact") {
    PreviewScreen(state: PreviewUiState(plate: nil, result: previewResult, canSlice: true), layout: .compact, onSlice: {})
        .frame(width: 400, height: 800)
        .orcinusTheme(darkTheme: false)
}

#Preview("Compact dark") {
    PreviewScreen(state: PreviewUiState(plate: nil, result: previewResult, canSlice: true), layout: .compact, onSlice: {})
        .frame(width: 400, height: 800)
        .orcinusTheme(darkTheme: true)
}

#Preview("Expanded") {
    PreviewScreen(state: PreviewUiState(plate: nil, result: previewResult, canSlice: true), layout: .expanded, onSlice: {})
        .frame(width: 1000, height: 640)
        .orcinusTheme(darkTheme: false)
}
