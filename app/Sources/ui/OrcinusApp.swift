// Port of :app ui/OrcinusApp.kt of the Android version: the app shell's view
// model and the app's root, the workspace with the pages over it. The
// workspace itself is in Workspace.swift.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import FeatureAbout
import FeatureObjectTable
import FeaturePreferences
import FeatureSettings
import FeatureSetup
import FeatureSidebar
import SwiftUI

/// App-wide state behind the tab bar: engine start, the slice action, and results that open Preview.
@MainActor
@Observable
final class AppShellViewModel {
    private let sliceAction: SliceActionUseCase
    private let setSliceMode: SetSliceModeUseCase
    private let answerPlateQuestion: AnswerPlateQuestionUseCase
    private let dismissPlateNotice: DismissPlateNoticeUseCase
    private let addModelToPlate: AddModelToPlateUseCase
    private let projectLifecycle: ProjectLifecycleUseCase
    private let presetNames: @MainActor (PresetKind, String) async -> PresetNameOutcome
    private let stepMeshPrompt: StepMeshPrompt
    private let autoSlice: AutoSliceUseCase
    private let projectBackup: ProjectBackupUseCase
    private let openFilesUseCase: OpenFilesUseCase
    private let reloadFromDisk: ReloadFromDiskUseCase
    /// TextureImportDialog's controls and answer.
    let texturePrompt: TextureImportPrompt
    /// PrimitiveSizeDialog's question and answer.
    let primitiveSizePrompt: PrimitiveSizePrompt
    private let profileUpdates: ProfileUpdatesUseCase
    /// The IDEX/IQEX parallel mode warning before the slice button slices, and its answer.
    let imexSliceWarnings: ImexSliceWarnings?
    /// The folder of an OBJ file's MTL files and textures, which its load waits for.
    private let objCompanions: ObjCompanionsPrompt?
    @ObservationIgnored private let viewModelScope = AppScope()

    /// The plate, which the shell waits on (the profiles, before the files handed over load).
    @ObservationIgnored let plateFlow: StateFlow<PlateState>

    /// iOS: what the shell reads of the plate, Kotlin's `plate` collected by
    /// the screen, so the workspace draws again only when that changes rather
    /// than with every change of the plate's state.
    private(set) var plate: ShellPlate

    /// The Preferences' "Default page" once it is read; null before.
    private(set) var defaultPage: String?

    /// FileArchiveDialog over an archive whose files wait to be picked; null while none does.
    private(set) var archivePreview: ArchivePreview?

    /// PrimitiveSizeDialog's question; null while none waits.
    private(set) var primitiveSize: PrimitiveSizeQuestion?

    /// The parallel mode warning a slice waits on; null while none does.
    private(set) var imexWarning: ImexSliceWarning?

    init(
        observePlate: ObservePlateUseCase,
        startEngine: StartEngineUseCase,
        sliceAction: SliceActionUseCase,
        setSliceMode: SetSliceModeUseCase,
        answerPlateQuestion: AnswerPlateQuestionUseCase,
        dismissPlateNotice: DismissPlateNoticeUseCase,
        addModelToPlate: AddModelToPlateUseCase,
        projectLifecycle: ProjectLifecycleUseCase,
        presetNames: @escaping @MainActor (PresetKind, String) async -> PresetNameOutcome,
        stepMeshPrompt: StepMeshPrompt,
        autoSlice: AutoSliceUseCase,
        projectBackup: ProjectBackupUseCase,
        defaultPage: AsyncStream<String?>,
        openFiles: OpenFilesUseCase,
        reloadFromDisk: ReloadFromDiskUseCase,
        texturePrompt: TextureImportPrompt,
        primitiveSizePrompt: PrimitiveSizePrompt,
        profileUpdates: ProfileUpdatesUseCase,
        imexSliceWarnings: ImexSliceWarnings? = nil,
        objCompanions: ObjCompanionsPrompt? = nil
    ) {
        self.sliceAction = sliceAction
        self.setSliceMode = setSliceMode
        self.answerPlateQuestion = answerPlateQuestion
        self.dismissPlateNotice = dismissPlateNotice
        self.addModelToPlate = addModelToPlate
        self.projectLifecycle = projectLifecycle
        self.presetNames = presetNames
        self.stepMeshPrompt = stepMeshPrompt
        self.autoSlice = autoSlice
        self.projectBackup = projectBackup
        self.openFilesUseCase = openFiles
        self.reloadFromDisk = reloadFromDisk
        self.texturePrompt = texturePrompt
        self.primitiveSizePrompt = primitiveSizePrompt
        self.profileUpdates = profileUpdates
        self.imexSliceWarnings = imexSliceWarnings
        self.objCompanions = objCompanions
        plateFlow = observePlate()
        plate = ShellPlate(plateFlow.value)
        archivePreview = openFiles.preview.value

        viewModelScope.launch { await startEngine() }
        viewModelScope.launch { @MainActor [weak self, plateFlow] in
            for await next in plateFlow.changes(of: { ShellPlate($0) }) { self?.plate = next }
        }
        viewModelScope.launch { @MainActor [weak self, preview = openFiles.preview] in
            for await next in preview.values() { self?.archivePreview = next }
        }
        viewModelScope.launch { @MainActor [weak self, question = primitiveSizePrompt.question] in
            for await next in question.values() { self?.primitiveSize = next }
        }
        if let question = imexSliceWarnings?.question {
            viewModelScope.launch { @MainActor [weak self] in
                for await next in question.values() { self?.imexWarning = next }
            }
        }
        viewModelScope.launch { @MainActor [weak self] in
            for await next in defaultPage { self?.defaultPage = next }
        }
    }

    deinit { viewModelScope.cancelAll() }

    /// The slice button: the plate or all plates, as its drop-down chose.
    func slice() { sliceAction() }

    func chooseSliceMode(_ mode: SliceMode) { setSliceMode(mode) }

    /// OrcaSlicer's message boxes while it changes the plate: a load or the object menu.
    func answer(_ yes: Bool, _ checked: Bool) { answerPlateQuestion(yes, checked) }

    /// The question's third button.
    func cancelQuestion() { answerPlateQuestion.cancel() }

    /// OK of the message box, with its "Don't show again" when it has one.
    func dismissNotice(_ checked: Bool) { dismissPlateNotice(checked: checked) }

    /// ProjectDropDialog's choice for the 3MF file that waits; null cancels.
    func openProjectAs(_ load: ModelLoad?) { addModelToPlate.openAs(load) }

    /// The Cancel of the load's progress dialog.
    func cancelLoad() { addModelToPlate.cancelLoad() }

    /// The files another app handed over: Plater::load_files() of them.
    func openFiles(_ documents: [ExternalDocumentReference]) { openFilesUseCase.open(documents) }

    /// FileArchiveDialog's Open with the files picked, or Cancel with null.
    func answerArchive(_ picked: [ArchiveEntry]?) { openFilesUseCase.answer(picked) }

    /// The questions of New Project and Open Project (Plater::close_with_confirm and the presets' check).
    func answerSaveChanges(_ save: Bool?, _ remember: Bool) { projectLifecycle.answerSaveChanges(save, remember: remember) }

    /// MainFrame::preview_only_hint()'s Yes: Plater::new_project().
    func newProject() { projectLifecycle.newProject() }

    func saveProjectTo(_ document: ExternalDocumentReference?) { projectLifecycle.saveTo(document) }

    func saveAsName(_ untitled: String) -> String { projectLifecycle.saveAsName(untitled) }

    func answerPresetChanges(_ answer: PresetChangesAnswer?, _ remember: Bool) { projectLifecycle.answerPresetChanges(answer, remember: remember) }

    /// "Previously unsaved items have been detected. Do you want to restore them?"
    func answerRestore(_ yes: Bool) { projectBackup.answerRestore(yes) }

    func checkPresetName(_ kind: PresetKind, _ name: String) async -> PresetNameOutcome { await presetNames(kind, name) }

    /// StepMeshDialog's answer, null for Cancel, and its count of triangles.
    func answerStepMesh(_ choice: StepMeshChoice?) { stepMeshPrompt.answer(choice) }

    func stepTriangleCount(_ linear: Double, _ angle: Double) async -> Int64 { await stepMeshPrompt.triangleCount(linear, angle) }

    /// "Reload from disk": the file the user picked for one the app can no longer read; null for Cancel.
    func reloadPick(_ document: ExternalDocumentReference?) { reloadFromDisk.pick(document) }

    /// The folder the user picked for an OBJ file's MTL files and textures; null loads it without them.
    func answerObjFolder(_ folder: ExternalDocumentReference?) { objCompanions?.answer(folder) }

    /// "Do you want to replace it?" of "Reload from disk".
    func reloadReplace(_ yes: Bool) { reloadFromDisk.replace(yes) }

    /// MsgUpdateConfig's OK, which installs the configuration packages, or Cancel.
    func answerProfileUpdates(_ install: Bool) { profileUpdates.answer(install: install) }

    /// Whether the workspace shows Preview, which "Auto slice after changes" asks.
    func showingPreview(_ shown: Bool) { autoSlice.setPreviewShown(shown) }
}

/// iOS: the parts of PlateState the app shell reads, which it follows as one
/// value, so that only their changes draw the workspace again.
struct ShellPlate: Equatable, Sendable {
    /// GUI_App::config_wizard_startup(): no printer is set up.
    var setupRequired: Bool?
    var loadProgress: LoadProgress?
    /// The notices the 3D view shows as notifications are no message boxes.
    var notice: SettingsDialog?
    var question: SettingsDialog?
    var projectDrop: ModelPath?
    var projectPrompt: ProjectPrompt?
    var reloadPrompt: ReloadPrompt?
    var stepMesh: StepMeshQuestion?
    var textureImport: TextureImportDialogState?
    var objFolder: ObjFolderQuestion?
    var profileUpdates: ProfileUpdatesNotice?
    var slicingJob: SliceJobId?
    var resultJob: SliceJobId?
    var slicingAll: Bool
    var previewOnly: PreviewOnly?
    var projectResets: Int
    var hasProfiles: Bool
    var sliceMode: SliceMode
    var sliceEnabled: Bool

    init(_ plate: PlateState) {
        setupRequired = plate.presets?.setupRequired
        loadProgress = plate.loadProgress
        notice = plate.plateNotices.first { $0.notificationLevel == nil }
        question = plate.plateQuestion?.question
        projectDrop = plate.projectDrop
        projectPrompt = plate.projectPrompt
        reloadPrompt = plate.reloadPrompt
        stepMesh = plate.stepMesh
        textureImport = plate.textureImport
        objFolder = plate.objFolder
        profileUpdates = plate.profileUpdates
        slicingJob = plate.slicing?.jobId
        resultJob = plate.result?.jobId
        slicingAll = plate.slicingAll
        previewOnly = plate.previewOnly
        projectResets = plate.projectResets
        hasProfiles = plate.profiles != nil
        sliceMode = plate.sliceMode
        sliceEnabled = plate.sliceEnabled
    }
}

/// A page opened over the whole window on top of the workspace: the keys of
/// the Android version's root back stack above WorkspaceNavKey, which is the
/// navigation stack's root here.
enum AppPage: Hashable {
    case setup(SetupNavKey)
    case presetSettings(PresetSettingsNavKey)
    /// The About page, the licence pages it opens, the Troubleshoot Center and the Network Test.
    case about(AboutEntryKey)
    case preferences
    /// ObjectTableNavKey.of(item): the Parameter Table, on the row of the item or on none.
    case objectTable(ObjectTableNavKey)
}

/// The app: the workspace at the root of a navigation stack, and pages pushed
/// over the whole window on top of it. The workspace stays alive under them,
/// so its 3D view keeps its OpenGL context and scene, as the Android version's
/// PageOverlaySceneStrategy keeps the workspace composed under a page. The
/// pages have the system's navigation bar in the colours of OrcaSlicer's tab
/// bar, which OrcaPageTopBar draws on Android, and its back gesture.
struct OrcinusApp: View {
    let container: AppContainer
    let onSliceRequested: () -> Void
    /// The files another app handed over that wait to load.
    let openedDocuments: [ExternalDocumentReference]
    let onDocumentsTaken: () -> Void
    @State private var shell: AppShellViewModel
    @State private var backStack: [AppPage] = []
    @Environment(\.keyboardShortcuts) private var shortcuts
    // The Setup Wizard's "Create" (user_guide_create_printer): CreatePrinterPresetDialog
    // of the sidebar opens once the wizard has closed.
    @State private var createPrinterPending = false

    init(
        container: AppContainer,
        onSliceRequested: @escaping () -> Void = {},
        openedDocuments: [ExternalDocumentReference] = [],
        onDocumentsTaken: @escaping () -> Void = {}
    ) {
        self.container = container
        self.onSliceRequested = onSliceRequested
        self.openedDocuments = openedDocuments
        self.onDocumentsTaken = onDocumentsTaken
        _shell = State(initialValue: AppShellViewModel(
            observePlate: container.observePlate,
            startEngine: container.startEngine,
            sliceAction: container.sliceAction,
            setSliceMode: container.setSliceMode,
            answerPlateQuestion: container.answerPlateQuestion,
            dismissPlateNotice: container.dismissPlateNotice,
            addModelToPlate: container.addModelToPlate,
            projectLifecycle: container.projectLifecycle,
            presetNames: { [container] kind, name in await container.checkPresetName(kind: kind, name: name) },
            stepMeshPrompt: container.stepMeshPrompt,
            autoSlice: container.autoSlice,
            projectBackup: container.projectBackup,
            defaultPage: container.defaultPage,
            openFiles: container.openFiles,
            reloadFromDisk: container.reloadFromDisk,
            texturePrompt: container.texturePrompt,
            primitiveSizePrompt: container.primitiveSizePrompt,
            profileUpdates: container.profileUpdates,
            imexSliceWarnings: container.imexSliceWarnings,
            objCompanions: container.objCompanions
        ))
    }

    var body: some View {
        // A page over the workspace keeps its keys, as the desktop app's dialogs do.
        let covered = !backStack.isEmpty
        // SideEffect { shortcuts?.covered = covered }
        let _ = (shortcuts?.covered = covered)
        NavigationStack(path: $backStack) {
            Workspace(
                container: container,
                shell: shell,
                onSliceRequested: onSliceRequested,
                openedDocuments: openedDocuments,
                onDocumentsTaken: onDocumentsTaken,
                onOpenWizard: { page in
                    let start: SetupStart = switch page {
                    case .printers: .printers
                    case .filaments: .filaments
                    case .guide: .guide
                    }
                    backStack.append(.setup(SetupNavKey(start: start)))
                },
                onOpenSettings: { kind in backStack.append(.presetSettings(PresetSettingsNavKey(kind: kind))) },
                // The search of the process panel opens the page of the
                // setting it found (Tab::activate_option).
                onOpenSetting: { option in
                    backStack.append(.presetSettings(PresetSettingsNavKey(kind: option.kind, option: option.id, page: option.page.first?.msgid)))
                },
                onOpenAbout: { backStack.append(.about(AboutEntryKey(AboutNavKey()))) },
                onOpenPreferences: { backStack.append(.preferences) },
                onOpenTroubleshoot: { backStack.append(.about(AboutEntryKey(TroubleshootNavKey()))) },
                onOpenObjectTable: { item in backStack.append(.objectTable(ObjectTableNavKey.of(item))) },
                onOpenNetworkTest: { backStack.append(.about(AboutEntryKey(NetworkTestNavKey()))) },
                createPrinterPending: createPrinterPending,
                onCreatePrinterTaken: { createPrinterPending = false }
            )
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppPage.self) { page in
                destination(page)
            }
        }
        // GUI_App::config_wizard_startup(): the Setup Wizard opens while no printer is set up.
        .onChange(of: shell.plate.setupRequired, initial: true) {
            if shell.plate.setupRequired == true, !backStack.contains(where: \.isSetup) {
                backStack.append(.setup(SetupNavKey(start: .firstRun)))
            }
        }
    }

    /// A page closes itself only while it is on top: it stays on screen, and
    /// takes taps, through its exit animation, and a second tap on its back
    /// button closed the page under it, or emptied the back stack (Android:
    /// Crashlytics 895174dd; here removeLast() on an empty stack ends the
    /// app). The workspace, the stack's root, never closes. Android's entries
    /// hand their key to onBack; here each destination has its page already.
    private func closePage(_ page: AppPage) {
        if backStack.last == page { backStack.removeLast() }
    }

    @ViewBuilder
    private func destination(_ page: AppPage) -> some View {
        switch page {
        case .setup(let key):
            SetupEntry(
                key: key,
                createViewModel: { [container] start in container.setupWizardViewModel(start: start) },
                onClose: { backStack.removeAll(where: \.isSetup) },
                onCreatePrinter: { createPrinterPending = true },
                covered: !(backStack.last?.isSetup ?? false),
                // Plater::priv::on_modify_filament(): the filament tab opens over
                // the wizard on the preset, in just-edit mode.
                onEditFilamentPreset: { filament, preset in
                    backStack.append(.presetSettings(PresetSettingsNavKey(kind: .filament, editingFilament: filament, editedPreset: preset)))
                }
            )
        case .presetSettings(let key):
            presetSettingsEntry(
                key,
                createViewModel: { [container] kind in container.presetSettingsViewModel(kind: kind) },
                onBack: { closePage(page) },
                // A setting the search found on another tab opens that tab in
                // its place, as the desktop app's search jumps between tabs.
                onOpenTab: { option in
                    _ = backStack.popLast()
                    backStack.append(.presetSettings(PresetSettingsNavKey(kind: option.kind, option: option.id, page: option.page.first?.msgid)))
                }
            )
        case .preferences:
            preferencesEntry(
                createViewModel: { [container] in container.preferencesViewModel() },
                onBack: { closePage(page) },
                onOpenNetworkTest: { backStack.append(.about(AboutEntryKey(NetworkTestNavKey()))) }
            )
        case .about(let key):
            aboutEntries(
                key,
                appInfo: container.appInfo,
                viewModels: container,
                logo: { AppLogo() },
                onNavigate: { backStack.append(.about($0)) },
                onBack: { closePage(page) }
            )
        case .objectTable(let key):
            objectTableEntry(
                key,
                createViewModel: { [container] in container.objectTableViewModel() },
                onBack: { closePage(page) }
            )
        }
    }
}

private extension AppPage {
    var isSetup: Bool {
        if case .setup = self { true } else { false }
    }
}

/// The launcher icon, drawn from its layers (the Android version's
/// ic_launcher_foreground over launcher_background, branding/icon.svg): an
/// orca's dorsal fin printed layer by layer on a build plate. A launcher shows
/// the middle 72 of the 108 units of the layers, as the 88 points here do.
private struct AppLogo: View {
    var body: some View {
        Canvas { context, size in
            let scale = size.width / 72
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -18, y: -18)
            context.fill(Path(CGRect(x: 0, y: 0, width: 108, height: 108)), with: .color(Color(red: 0x1F / 255, green: 0x24 / 255, blue: 0x27 / 255)))
            var fin = Path()
            fin.move(to: CGPoint(x: 30, y: 72))
            fin.addCurve(to: CGPoint(x: 70, y: 26), control1: CGPoint(x: 42, y: 62), control2: CGPoint(x: 52, y: 44))
            fin.addCurve(to: CGPoint(x: 76, y: 72), control1: CGPoint(x: 64, y: 44), control2: CGPoint(x: 64, y: 60))
            fin.closeSubpath()
            var layers = Path()
            for top in stride(from: 18, through: 66, by: 8) {
                layers.addRect(CGRect(x: 0, y: CGFloat(top), width: 108, height: 6))
            }
            context.drawLayer { layer in
                layer.clip(to: layers)
                layer.fill(fin, with: .color(.white))
            }
            context.fill(
                Path(roundedRect: CGRect(x: 28, y: 75, width: 52, height: 4), cornerRadius: 2),
                with: .color(Color(red: 0x26 / 255, green: 0xA6 / 255, blue: 0x9A / 255))
            )
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityHidden(true)
    }
}
