// Port of :app ui/OrcinusApp.kt's Workspace of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import FeatureDevice
import FeatureHome
import FeaturePrepare
import FeaturePreview
import FeatureProject
import FeatureSidebar
import RenderScene
import SwiftUI

/// The workspace's tabs, in the order of MainFrame's notebook.
enum WorkspaceTab: Hashable, CaseIterable {
    case home
    case prepare
    case preview
    /// MainFrame::show_device(): the Device tab, after the preview.
    case device
    /// MainFrame's Project tab (ProjectPanel), after the device.
    case project
}

/// OrcaSlicer's tab bar over the feature destinations, and its sidebar, which
/// Prepare and Preview share. On a phone the sidebar is a modal drawer over the
/// whole screen; in a wide window it is docked under the tab bar. Features do
/// not know each other; the workspace opens Preview when a slice finishes, and
/// Prepare when a project is created or opened, as OrcaSlicer does.
///
/// iOS: every tab stays alive while another one shows, so the 3D views of
/// Prepare and Preview keep their scenes; the Android version keeps Prepare
/// under the other tabs of its back stack, which iOS's tab bar does not have.
struct Workspace: View {
    let container: AppContainer
    let shell: AppShellViewModel
    let onSliceRequested: () -> Void
    let openedDocuments: [ExternalDocumentReference]
    let onDocumentsTaken: () -> Void
    let onOpenWizard: (PresetWizardPage) -> Void
    let onOpenSettings: (PresetKind) -> Void
    let onOpenSetting: (SearchOption) -> Void
    let onOpenAbout: () -> Void
    let onOpenPreferences: () -> Void
    let onOpenTroubleshoot: () -> Void
    /// Plater::PopupObjectTable(): the Parameter Table, on the row of the item or on none.
    let onOpenObjectTable: (SettingsItem?) -> Void
    /// Help's "Open Network Test".
    let onOpenNetworkTest: () -> Void
    /// The Setup Wizard's "Create" waits for the sidebar's CreatePrinterPresetDialog.
    let createPrinterPending: Bool
    let onCreatePrinterTaken: () -> Void

    @Environment(\.orcaWindowLayout) private var layout
    /// currentOrcaSidebarDocked(): the sidebar stands beside the content rather than opening over it.
    @Environment(\.orcaSidebarDocked) private var currentOrcaSidebarDocked
    @Environment(\.orcaCatalog) private var catalog
    /// The reference a dropped document becomes, which the app can open again.
    @Environment(\.documentReference) private var documentReference
    // GUI_App::on_init_inner() selects the Home tab first (MainFrame::tpHome);
    // -OrcinusTab <tab> opens another one, for screenshots in the simulator.
    @State private var shownTab: WorkspaceTab = Self.launchTab ?? .home
    // "Reload from disk"'s file dialog for a file the app can no longer read.
    @State private var reloadPicking = false
    // The system's folder picker for an OBJ file's MTL files and textures.
    @State private var objFolderPicking = false
    /// The launch of the reload's picker, the OBJ file's folder's or Save Project's, which waits for the picker.
    @State private var documentLaunch: DocumentLaunch?
    // Whether the docked sidebar shows and whether the one over the content is open, each kept
    // across size changes and turns: a tablet turned to portrait does not open the panel over the
    // canvas because the sidebar stood docked in landscape, and turned back finds it as it was.
    @State private var sidebarDocked = true
    @State private var sidebarOpened = false
    // A slice that finishes shows its G-code; another plate becoming current,
    // with the G-code it was sliced into before, leaves the tab as it is.
    @State private var runningSlice: SliceJobId?
    // "Slice all" moves on to the next plate as soon as one is sliced, so its
    // G-code shows once it is done with every plate.
    @State private var slicingAll = false
    // MainFrame's page change to the Prepare tab (tp3DEditor) posts
    // EVT_GLVIEWTOOLBAR_3D: the tab shows the 3D view again, not the assembly view.
    @State private var prepareShown = 0
    // ...and then Prepare, when the Preferences' "Default page" says so.
    @State private var startPageChosen = false
    @State private var projectResets: Int?
    // MainFrame::preview_only_hint(): the Prepare tab of a G-code file or an
    // exported file asks first whether they close for a new project.
    @State private var previewOnlyHint = false
    // The Prepare page shows its assembly view in the 3D view's place (Plater::is_view3D_shown()).
    @State private var assemblyShown = false
    /// The sidebar's view model, which the workspace keeps: OrcaSidebarLayout
    /// drops the sidebar whenever it is hidden, where the Android version's
    /// activity keeps its view model in the ViewModelStore. ProjectShortcuts
    /// shares it, as it shares the activity's.
    @State private var sidebarStore = SidebarStore()
    /// viewModel { container.speedDialViewModel() }
    @State private var speedDialStore = SpeedDialStore()

    var body: some View {
        let plate = shell.plate
        let docksSidebar = currentOrcaSidebarDocked
        let tabIndex = WorkspaceTab.allCases.firstIndex(of: shownTab) ?? 0
        // The Speed Dial (GUI_App::open_speed_dial()), with the notebook's pages by their ids for "Go to tab...".
        let speedDial = speedDialStore.viewModel { container.speedDialViewModel() }
        let shortcutPage: ShortcutPage = switch shownTab {
        case .prepare: .prepare
        case .preview: .preview
        default: .other
        }
        OrcaSidebarLayout(
            layout: layout,
            sidebarVisible: Binding(get: { sidebarVisible }, set: { showSidebar($0) }),
            toggleDescription: sidebarVisible ? SidebarStrings.collapseSidebar : SidebarStrings.expandSidebar
        ) {
            OrcaTabBar(
                tabs: tabs,
                selectedIndex: tabIndex,
                onSelect: { selectTab($0) },
                fillWidth: layout == .compact
            ) {
                SliceButton(
                    mode: plate.sliceMode,
                    enabled: plate.sliceEnabled,
                    onSlice: {
                        sliceRequested()
                        shell.slice()
                    },
                    onModeChange: { shell.chooseSliceMode($0) }
                )
            }
        } sidebar: {
            sidebar
        } content: {
            ZStack {
                ForEach(WorkspaceTab.allCases, id: \.self) { tab in
                    let shown = tab == shownTab
                    page(tab)
                        .opacity(shown ? 1 : 0)
                        .allowsHitTesting(shown)
                        .accessibilityHidden(!shown)
                }
            }
        }
        // PlaterDropTarget::OnDropFiles(): documents another app drags onto the window (split
        // screen, a desktop mode) load as load_files() loads them, on the Prepare tab
        // (select_tab(tp3DEditor)); the 3D view takes a drop on itself where it lands.
        //
        // iOS: the drop's items give their files (DroppedFiles), which come in once loaded.
        .onDrop(of: DroppedFiles.types, isTargeted: nil) { providers, _ in
            if providers.isEmpty { return false }
            let items = DroppedFiles.Items(providers)
            Task { @MainActor in
                // The documents of another app are readable while the activity holds the drop's permissions.
                // iOS: while the references the app's root makes of them keep their access.
                let dropped = await DroppedFiles.load(items).map { documentReference($0) }
                if dropped.isEmpty { return }
                showTab(.prepare)
                shell.openFiles(dropped)
            }
            return true
        }
        // The shortcuts draw nothing: they stand behind the workspace.
        .background {
            WorkspaceShortcuts(
                page: shortcutPage,
                onSwitchTab: { forward in
                    let count = WorkspaceTab.allCases.count
                    selectTab(((tabIndex + (forward ? 1 : -1)) % count + count) % count)
                },
                onSwitchPrepareAndPreview: {
                    selectTab(WorkspaceTab.allCases.firstIndex(of: shownTab == .preview ? .prepare : .preview) ?? 0)
                },
                onToggleSidebar: { showSidebar(!sidebarVisible) },
                sliceEnabled: plate.sliceEnabled,
                onSlicePlate: {
                    sliceRequested()
                    container.slicePlate()
                },
                onOpenPreferences: onOpenPreferences,
                speedDialEnabled: speedDial.keyboardEnabled,
                onOpenSpeedDial: { speedDial.open() }
            )
        }
        // The File menu's shortcuts, which work with the sidebar collapsed too.
        .background {
            ProjectShortcuts(viewModel: sidebarViewModel)
        }
        .modifier(SpeedDialHost(
            viewModel: speedDial,
            shownTab: shownTab.id,
            tabs: speedDialTabs,
            onShowTab: { id in
                if let index = WorkspaceTab.allCases.firstIndex(where: { $0.id == id }) { selectTab(index) }
            },
            onShowSidebar: { showSidebar(true) },
            onOpenSetting: onOpenSetting,
            onOpenPreferences: onOpenPreferences,
            onOpenSetupWizard: { onOpenWizard(.guide) },
            onOpenTroubleshoot: onOpenTroubleshoot,
            onOpenNetworkTest: onOpenNetworkTest,
            onOpenAbout: onOpenAbout
        ))
        .modifier(PlateDialogs(
            shell: shell,
            reloadPicking: reloadPicking,
            objFolderPicking: objFolderPicking,
            onPickReloadFile: {
                reloadPicking = true
                reloadPicker.launch()
            },
            onPickObjFolder: { folder in
                objFolderPicking = true
                objFolderPicker.launch(folder: folder)
            }
        ))
        // On a view of their own: a file importer above the tabs would keep
        // the importers of the pages inside from showing.
        .background { Color.clear.documentLaunches($documentLaunch) }
        // Save Project's file dialog, when the project to be saved has no document yet.
        .onChange(of: plate.projectPrompt, initial: true) { _, prompt in
            if prompt == .saveAs { saveAsPicker.launch(shell.saveAsName(catalog.translate("Untitled"))) }
        }
        .onChange(of: SliceJobs(slicing: plate.slicingJob, result: plate.resultJob), initial: true) { _, jobs in
            if let slicing = jobs.slicing { runningSlice = slicing }
            if let result = jobs.result, result == runningSlice {
                runningSlice = nil
                showTab(.preview)
            }
        }
        .onChange(of: plate.slicingAll, initial: true) { _, all in
            if all {
                slicingAll = true
            } else if slicingAll {
                slicingAll = false
                showTab(.preview)
            }
        }
        .onChange(of: shell.defaultPage, initial: true) { _, page in
            guard let page, !startPageChosen else { return }
            startPageChosen = true
            if page == defaultPagePrepare, shownTab == .home { showTab(.prepare) }
        }
        // Plater::new_project() and load_project() select the Prepare tab: the
        // plate was reset (Plater::priv::reset()) for a new or an opened project.
        // load_gcode() and an exported file (m_exported_file) select the Preview.
        .onChange(of: plate.projectResets, initial: true) { _, resets in
            guard let seen = projectResets else {
                projectResets = resets
                return
            }
            if resets != seen {
                projectResets = resets
                showTab(shell.plate.previewOnly != nil ? .preview : .prepare)
            }
        }
        .settingsQuestionDialog(
            dialog: previewOnlyHint ? plate.previewOnly.map(previewOnlyHintDialog) : nil,
            onAnswer: { yes in
                previewOnlyHint = false
                if yes { shell.newProject() }
            }
        )
        // The files another app handed over load on the Prepare tab once a printer
        // is set up, as the desktop app loads them once it has started.
        .task(id: openedDocuments) {
            if openedDocuments.isEmpty { return }
            _ = try? await shell.plateFlow.first { $0.profiles != nil }
            if Task.isCancelled { return }
            let taken = openedDocuments
            onDocumentsTaken()
            showTab(.prepare)
            shell.openFiles(taken)
        }
        // Plater::priv::is_preview_shown()
        .onChange(of: shownTab, initial: true) { shell.showingPreview(shownTab == .preview) }
        // The tab shown, under a name of its own, which the language does not change.
        .onChange(of: shownTab, initial: true) {
            let name = switch shownTab {
            case .home: "Home"
            case .prepare: "Prepare"
            case .preview: "Preview"
            case .device: "Device"
            case .project: "Project"
            }
            container.telemetry.screen(name)
        }
        // CreatePrinterPresetDialog of the Setup Wizard's "Create" opens from the docked sidebar.
        // iOS: and from the drawer, which, closed, holds no sidebar to open it.
        .onChange(of: createPrinterPending, initial: true) {
            if createPrinterPending {
                if docksSidebar { sidebarDocked = true } else { sidebarOpened = true }
            }
        }
    }

    private var tabs: [OrcaTab] {
        [
            // MainFrame's Home tab has its icon alone.
            OrcaTab("", icon: .tabHomeActive, description: catalog.translate("Home")),
            OrcaTab(PrepareStrings.prepareTitle, icon: .tab3dActive),
            OrcaTab(PreviewStrings.previewTitle, icon: .tabPreviewActive),
            // MainFrame::show_device(): the Device tab, after the preview.
            OrcaTab(catalog.translate("Device"), icon: .tabMonitorActive),
            // MainFrame's Project tab (ProjectPanel), after the device.
            OrcaTab(catalog.translate("Project"), icon: .tabAuxiliaryActive),
        ]
    }

    private var speedDialTabs: [SpeedDialTab] {
        let deviceTitle = catalog.translate("Device")
        return [
            // MainFrame adds the Home page without a label.
            SpeedDialTab(id: tabHome, title: ""),
            SpeedDialTab(id: tabPrepare, title: PrepareStrings.prepareTitle),
            SpeedDialTab(id: tabPreview, title: PreviewStrings.previewTitle),
            // tab_options()'s English label of the Device page, whose id is no English name.
            SpeedDialTab(id: tabMonitor, title: deviceTitle, titleEn: SpeedDialAction.alias("Device", deviceTitle)),
            SpeedDialTab(id: tabProject, title: catalog.translate("Project")),
        ]
    }

    private var sidebarVisible: Bool { currentOrcaSidebarDocked ? sidebarDocked : sidebarOpened }

    private func showSidebar(_ visible: Bool) {
        if currentOrcaSidebarDocked { sidebarDocked = visible } else { sidebarOpened = visible }
    }

    /// The sidebar's view model, which ProjectShortcuts shares.
    private var sidebarViewModel: SidebarViewModel {
        sidebarStore.viewModel { container.sidebarViewModel() }
    }

    private var sidebar: some View {
        PlateSidebar(
            viewModel: sidebarViewModel,
            onOpenWizard: { page in
                sidebarOpened = false
                onOpenWizard(page)
            },
            onOpenSettings: { kind in
                sidebarOpened = false
                onOpenSettings(kind)
            },
            onOpenSetting: { option in
                sidebarOpened = false
                onOpenSetting(option)
            },
            onOpenAbout: {
                // The sidebar over the content, a phone's drawer or a tablet's panel, is closed when the page comes back.
                sidebarOpened = false
                onOpenAbout()
            },
            onOpenPreferences: {
                sidebarOpened = false
                onOpenPreferences()
            },
            onOpenTroubleshoot: {
                sidebarOpened = false
                onOpenTroubleshoot()
            },
            onShowCanvas: {
                sidebarOpened = false
            },
            onShowPrepare: {
                sidebarOpened = false
                showTab(.prepare)
            },
            onOpenObjectTable: { item in
                sidebarOpened = false
                onOpenObjectTable(item)
            },
            prepareShown: shownTab == .prepare,
            view3DShown: shownTab == .prepare && !assemblyShown,
            onOpenNetworkTest: {
                sidebarOpened = false
                onOpenNetworkTest()
            },
            createPrinterPending: createPrinterPending,
            onCreatePrinterTaken: onCreatePrinterTaken,
            onOpenSpeedDial: {
                sidebarOpened = false
                speedDialStore.viewModel { container.speedDialViewModel() }.open()
            }
        )
    }

    @ViewBuilder
    private func page(_ tab: WorkspaceTab) -> some View {
        switch tab {
        case .home:
            // Drawn only while it shows, as the Android version's back stack keeps
            // the entries of Home and Project only then: their lists are read
            // again when they show.
            if shownTab == .home {
                homeEntry(createViewModel: { [container] in container.homeViewModel() }, onShowPrepare: { showTab(.prepare) })
            } else {
                TabPlaceholder(tab: tab)
            }
        case .prepare:
            prepareEntry(
                createViewModel: { [container] in container.prepareViewModel() },
                shown: prepareShown,
                onSliceRequested: sliceRequested,
                onOpenSidebar: { showSidebar(true) },
                onOpenSetting: onOpenSetting,
                onOpenObjectTable: onOpenObjectTable,
                onAssemblyViewChange: { assemblyShown = $0 },
                // iOS: the page lives under the other tabs, where its keys are not its own.
                visible: shownTab == .prepare
            )
        case .preview:
            // Drawn only while it shows, as the Android version's back stack
            // keeps Preview's entry only then: what it set up (the File menu's
            // toolpaths export, an upload's alert, its sheets) goes with it.
            if shownTab == .preview {
                previewEntry(
                    createViewModel: { [container] in container.previewViewModel() },
                    onSliceRequested: onSliceRequested,
                    onOpenDevice: { showTab(.device) },
                    onOpenPrepare: { showTab(.prepare) },
                    onOpenSetting: onOpenSetting
                )
            } else {
                TabPlaceholder(tab: tab)
            }
        case .project:
            if shownTab == .project {
                projectEntry(createViewModel: { [container] in container.projectViewModel() })
            } else {
                TabPlaceholder(tab: tab)
            }
        case .device:
            // Drawn only while it shows: the printer's page loads anew at each
            // visit, and its streams stop behind the other tabs, as on Android.
            if shownTab == .device {
                deviceEntry(createViewModel: { [container] in container.deviceViewModel() })
            } else {
                TabPlaceholder(tab: tab)
            }
        }
    }

    // MainFrame's Slice button: the slice starts and the Preview tab shows
    // its progress (m_tabpanel->SetSelection(tpPreview)).
    private func sliceRequested() {
        onSliceRequested()
        showTab(.preview)
    }

    private func showTab(_ destination: WorkspaceTab) {
        if destination == .prepare, shownTab != .prepare { prepareShown += 1 }
        shownTab = destination
    }

    /// The tab bar's selection, which Ctrl+Tab and the canvases' Tab make too.
    private func selectTab(_ index: Int) {
        let destination = WorkspaceTab.allCases[index]
        if destination == .prepare, shell.plate.previewOnly != nil, shownTab != .prepare {
            previewOnlyHint = true
        } else {
            showTab(destination)
        }
    }

    private var reloadPicker: DocumentLauncher {
        DocumentLauncher(contract: .openDocument, launches: $documentLaunch) { documents in
            reloadPicking = false
            shell.reloadPick(documents.first)
        }
    }

    private var objFolderPicker: DocumentLauncher {
        DocumentLauncher(contract: .openDocumentTree, launches: $documentLaunch) { documents in
            objFolderPicking = false
            shell.answerObjFolder(documents.first)
        }
    }

    private var saveAsPicker: DocumentLauncher {
        DocumentLauncher(contract: .createDocument(mimeType: projectMimeType), launches: $documentLaunch) { documents in
            shell.saveProjectTo(documents.first)
        }
    }

    private static var launchTab: WorkspaceTab? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-OrcinusTab"), index + 1 < arguments.count else { return nil }
        return WorkspaceTab.allCases.first { "\($0)" == arguments[index + 1] }
    }
}

/// viewModel { container.sidebarViewModel() }: made once, the first time the
/// sidebar or ProjectShortcuts asks for it, and kept by the workspace's state.
@MainActor
private final class SidebarStore {
    private var made: SidebarViewModel?

    func viewModel(_ create: () -> SidebarViewModel) -> SidebarViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

/// viewModel { container.speedDialViewModel() }: made once, the first time the
/// workspace asks for it, and kept by the workspace's state.
@MainActor
private final class SpeedDialStore {
    private var made: SpeedDialViewModel?

    func viewModel(_ create: () -> SpeedDialViewModel) -> SpeedDialViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

extension WorkspaceTab {
    /// The notebook's page id (TAB_ID_*) of the tab.
    fileprivate var id: String {
        switch self {
        case .home: tabHome
        case .prepare: tabPrepare
        case .preview: tabPreview
        case .device: tabMonitor
        case .project: tabProject
        }
    }
}

/// The jobs of the slice running and of the result, which Kotlin's LaunchedEffect keys on together.
private struct SliceJobs: Equatable {
    let slicing: SliceJobId?
    let result: SliceJobId?
}

/// MainFrame::preview_only_hint()'s question.
private func previewOnlyHintDialog(_ previewOnly: PreviewOnly) -> SettingsDialog {
    SettingsDialog(
        id: "preview_only_hint",
        icon: .warning,
        title: [OrcaText(msgid: "Warning")],
        text: [OrcaText(msgid: "%s will be closed before creating a new model. Do you want to continue?", args: [previewOnly.fileName])],
        question: true,
        yes: OrcaText(msgid: "Yes"),
        no: OrcaText(msgid: "No")
    )
}

/// The progress dialog of a load, the message boxes OrcaSlicer showed while
/// it changed the plate, in their order, then the question it waits on,
/// over whichever tab is open: one at a time, the first of Kotlin's `when`.
private struct PlateDialogs: ViewModifier {
    let shell: AppShellViewModel
    let reloadPicking: Bool
    let objFolderPicking: Bool
    /// "Please select a file"'s OK: the picker of the file to reload from.
    let onPickReloadFile: () -> Void
    /// The picker of an OBJ file's folder, at the folder the file is in.
    let onPickObjFolder: (ExternalDocumentReference?) -> Void

    /// The dialog the plate waits on, the first of Kotlin's `when`.
    private enum Shown: Equatable {
        case loadProgress(LoadProgress)
        case notice(SettingsDialog)
        case question(SettingsDialog)
        case primitiveSize(PrimitiveSizeQuestion)
        case imexWarning(ImexSliceWarning)
        case stepMesh(StepMeshQuestion)
        case objFolder(ObjFolderQuestion)
        case textureImport(TextureImportDialogState)
        case saveChanges
        case restoreBackup
        case presetChanges(ProjectPrompt.PresetChanges)
        case profileUpdates([ProfileUpdate])
        case projectDrop(String)
        case archivePreview(ArchivePreview)
        case reloadPickFile(SettingsDialog)
        case reloadReplace(SettingsDialog)

        var loadProgress: LoadProgress? { if case .loadProgress(let value) = self { value } else { nil } }
        var notice: SettingsDialog? { if case .notice(let value) = self { value } else { nil } }
        var question: SettingsDialog? { if case .question(let value) = self { value } else { nil } }
        var stepMesh: StepMeshQuestion? { if case .stepMesh(let value) = self { value } else { nil } }
        var primitiveSize: PrimitiveSizeQuestion? { if case .primitiveSize(let value) = self { value } else { nil } }
        var imexWarning: ImexSliceWarning? { if case .imexWarning(let value) = self { value } else { nil } }
        var objFolder: ObjFolderQuestion? { if case .objFolder(let value) = self { value } else { nil } }
        var textureImport: TextureImportDialogState? { if case .textureImport(let value) = self { value } else { nil } }
        var presetChanges: ProjectPrompt.PresetChanges? { if case .presetChanges(let value) = self { value } else { nil } }
        var profileUpdates: [ProfileUpdate]? { if case .profileUpdates(let value) = self { value } else { nil } }
        var projectDrop: String? { if case .projectDrop(let value) = self { value } else { nil } }
        var archivePreview: ArchivePreview? { if case .archivePreview(let value) = self { value } else { nil } }
        var reloadPickFile: SettingsDialog? { if case .reloadPickFile(let value) = self { value } else { nil } }
        var reloadReplace: SettingsDialog? { if case .reloadReplace(let value) = self { value } else { nil } }

        /// Which of the dialogs this is, whatever it shows.
        var kind: Int {
            switch self {
            case .loadProgress: 0
            case .notice: 1
            case .question: 2
            case .stepMesh: 3
            case .primitiveSize: 13
            case .imexWarning: 14
            case .objFolder: 15
            case .textureImport: 4
            case .saveChanges: 5
            case .restoreBackup: 6
            case .presetChanges: 7
            case .profileUpdates: 8
            case .projectDrop: 9
            case .archivePreview: 10
            case .reloadPickFile: 11
            case .reloadReplace: 12
            }
        }
    }

    /// iOS: the dialog on the screen, which follows `shown`. UIKit presents
    /// one view controller at a time and drops a presentation or a dismissal
    /// asked for while another one comes or goes, as SwiftUI asks when one
    /// dialog takes another's place in a single update, where Compose swaps
    /// them at once: the restore question of a start, taken over by the
    /// question of a document handed over with it, left neither on the screen
    /// and the plate waiting for an answer, and a load that ended while its
    /// progress was still coming left the progress on the screen. So a dialog
    /// of another kind comes once the one before has gone, and nothing changes
    /// sooner than UIKit's transition after the last change.
    @State private var presented: Shown?
    @State private var presentedAt = Date.distantPast

    @Environment(\.orcaTheme) private var theme

    /// How long UIKit takes to present or dismiss a dialog, with a margin.
    private static let transition: TimeInterval = 0.6

    private var shown: Shown? {
        let plate = shell.plate
        if let progress = plate.loadProgress { return .loadProgress(progress) }
        if let notice = plate.notice { return .notice(notice) }
        if let question = plate.question { return .question(question) }
        if let primitiveSize = shell.primitiveSize { return .primitiveSize(primitiveSize) }
        if let imexWarning = shell.imexWarning { return .imexWarning(imexWarning) }
        if let stepMesh = plate.stepMesh { return .stepMesh(stepMesh) }
        if let objFolder = plate.objFolder, !objFolderPicking { return .objFolder(objFolder) }
        if let textureImport = plate.textureImport { return .textureImport(textureImport) }
        switch plate.projectPrompt {
        case .saveChanges: return .saveChanges
        case .restoreBackup: return .restoreBackup
        case .presetChanges(let prompt): return .presetChanges(prompt)
        default: break
        }
        if let profileUpdates = plate.profileUpdates, profileUpdates.confirming { return .profileUpdates(profileUpdates.updates) }
        if let projectDrop = plate.projectDrop { return .projectDrop(projectDrop.value.substringAfterLast("/")) }
        if let archivePreview = shell.archivePreview { return .archivePreview(archivePreview) }
        switch plate.reloadPrompt {
        // wxFileDialog's "Please select a file:", named after the file it looks for.
        case .pickFile(let prompt) where !reloadPicking:
            return .reloadPickFile(SettingsDialog(
                id: "reload_select_file",
                icon: .question,
                title: [OrcaText(msgid: "Please select a file")],
                text: [OrcaText(msgid: "%s", args: [prompt.name])],
                question: true,
                yes: OrcaText(msgid: "OK"),
                no: OrcaText(msgid: "Cancel")
            ))
        case .replace:
            return .reloadReplace(SettingsDialog(
                id: "reload_replace",
                icon: .question,
                title: [OrcaText(msgid: "Message")],
                text: [OrcaText(msgid: "Do you want to replace it?")],
                question: true,
                yes: nil,
                no: nil
            ))
        default: return nil
        }
    }

    /// `presented` follows `shown`, a change at a time once UIKit's transition
    /// after the last one is over: to another dialog after the one shown has
    /// gone, else straight to what is wanted.
    private func follow() async {
        while presented != shown {
            let wait = presentedAt.addingTimeInterval(Self.transition).timeIntervalSinceNow
            if wait > 0 {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            }
            let target = shown
            if let current = presented, let target, current.kind != target.kind {
                presented = nil
            } else {
                presented = target
            }
            presentedAt = .now
        }
    }

    func body(content: Content) -> some View {
        let shown = presented
        let texturePrompt = shell.texturePrompt
        content
            .loadProgressDialog(progress: shown?.loadProgress, onCancel: { shell.cancelLoad() })
            .settingsNoticeDialog(
                dialog: shown?.notice,
                onDismissChecked: { shell.dismissNotice($0) }
            )
            .settingsQuestionDialog(
                dialog: shown?.question,
                onAnswerChecked: { shell.answer($0, $1) },
                onCancel: { shell.cancelQuestion() }
            )
            .primitiveSizeDialog(
                question: shown?.primitiveSize,
                onAnswer: { shell.primitiveSizePrompt.answer($0) },
                onCancel: { shell.primitiveSizePrompt.cancel() }
            )
            .imexWarningDialog(
                warning: shown?.imexWarning,
                onAnswer: { shell.imexSliceWarnings?.answer($0, $1) }
            )
            .stepMeshDialog(
                question: shown?.stepMesh,
                countTriangles: { [shell] linear, angle in await shell.stepTriangleCount(linear, angle) },
                onAnswer: { shell.answerStepMesh($0) }
            )
            .objFolderDialog(
                question: shown?.objFolder,
                onChoose: { onPickObjFolder(shown?.objFolder?.folder) },
                onSkip: { shell.answerObjFolder(nil) }
            )
            .textureImportDialog(
                dialog: shown?.textureImport,
                actions: TextureImportActions(
                    setColorCount: { texturePrompt.setColorCount($0) },
                    setSmooth: { texturePrompt.setSmooth($0) },
                    apply: { texturePrompt.apply() },
                    auto: { texturePrompt.auto() },
                    cancelComputation: { texturePrompt.cancelComputation() },
                    setAutoMerge: { texturePrompt.setAutoMerge($0) },
                    setView: { texturePrompt.setView($0) },
                    select: { texturePrompt.select($0, $1) },
                    addMaterial: { texturePrompt.addMaterial($0, $1) },
                    answerRepair: { texturePrompt.answerRepair($0) },
                    dismissFailure: { texturePrompt.dismissFailure() },
                    skip: { texturePrompt.skip() },
                    confirm: { texturePrompt.confirm() },
                    cancel: { texturePrompt.cancel() },
                    autoMix: { texturePrompt.autoMix($0) },
                    resetAutoMix: { texturePrompt.resetAutoMix() },
                    decomposition: { await texturePrompt.decomposition($0, $1) },
                    decompose: { texturePrompt.decompose($0, $1, $2) }
                )
            ) { dialog, resets in
                // TexturePreviewCanvas: the original mesh, or the painting in its or the filaments' colours.
                TexturePreview(
                    original: dialog.question.originalMesh.flatMap { mesh in
                        dialog.question.originalColors.map { ColoredMesh(mesh: mesh, colors: $0, texture: dialog.question.originalTexture) }
                    },
                    painted: dialog.paintedMesh.flatMap { mesh in dialog.paintedColors.map { ColoredMesh(mesh: mesh, colors: $0) } },
                    showPainted: dialog.view != .original,
                    palette: dialog.previewPalette(),
                    resets: resets,
                    background: theme.colors.buttonBackground
                )
            }
            .projectSaveChangesDialog(isPresented: shown == .saveChanges, onAnswer: { shell.answerSaveChanges($0, $1) })
            .projectRestoreDialog(isPresented: shown == .restoreBackup, onAnswer: { shell.answerRestore($0) })
            .projectPresetChangesDialog(
                prompt: shown?.presetChanges,
                checkName: { [shell] kind, name in await shell.checkPresetName(kind, name) },
                onAnswer: { shell.answerPresetChanges($0, $1) }
            )
            .profileUpdateDialog(
                updates: shown?.profileUpdates,
                onAnswer: { shell.answerProfileUpdates($0) }
            )
            .projectDropSheet(
                fileName: shown?.projectDrop,
                onChoose: { shell.openProjectAs($0) }
            )
            .archivePreviewSheet(
                preview: shown?.archivePreview,
                onAnswer: { shell.answerArchive($0) }
            )
            .settingsQuestionDialog(
                dialog: shown?.reloadPickFile,
                onAnswer: { yes in
                    if yes { onPickReloadFile() } else { shell.reloadPick(nil) }
                }
            )
            .settingsQuestionDialog(
                dialog: shown?.reloadReplace,
                onAnswer: { shell.reloadReplace($0) }
            )
            .task(id: self.shown) { await follow() }
    }
}

/// The media type of a 3MF project.
private let projectMimeType = "model/3mf"

/// default_page: the Prepare tab, the second of DefaultPage's entries.
private let defaultPagePrepare = "1"

/// A tab until its feature arrives.
private struct TabPlaceholder: View {
    let tab: WorkspaceTab
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(verbatim: "\(tab)")
            .font(theme.typography.body14)
            .foregroundStyle(theme.colors.textSide)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tab == .prepare || tab == .preview ? theme.colors.canvas : theme.colors.window)
    }
}
