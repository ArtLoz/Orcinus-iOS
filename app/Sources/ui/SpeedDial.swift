// Port of :app ui/SpeedDial.kt of the Android version.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import Foundation
import SwiftUI

/// What the open Speed Dial lists: the pool's entries (the catalog's commands,
/// the plates and the recent projects at once, the settings once the engine
/// listed them, [complete]), and the state OrcaSlicer.conf keeps for it.
struct SpeedDialData: Equatable, Sendable {
    var entries: [SpeedDialEntry]
    var favourites: [String]
    var stats: LinkedHashMap<String, SpeedDialStats>
    var tooltipExpanded: Bool
    /// The opening's time (epoch seconds), which the frecency counts from.
    var now: Int64
    var complete = false
}

/// ActionRegistry and the parts of SpeedDialWebDialog that are no page:
/// request_show() materialises the pool (snapshot()), and the page's commands
/// pin, reorder, collapse the footer and record each run (run()'s write-through),
/// with the mode switches and the recent projects the commands run.
@MainActor
@Observable
final class SpeedDialViewModel {
    private let preferences: SpeedDialPreferences
    private let appPreferences: AppPreferences
    private let setPreference: SetPreferenceUseCase
    private let settingsTabs: PresetSettingsTabs
    private let recentProjects: RecentProjectsUseCase
    private let addModelToPlate: AddModelToPlateUseCase
    @ObservationIgnored private let plate: StateFlow<PlateState>
    @ObservationIgnored private let viewModelScope = AppScope()

    /// The open dial's pool; null while it is closed.
    private(set) var data: SpeedDialData?

    /// "Open the Speed Dial from the keyboard" (enable_speed_dial).
    private(set) var keyboardEnabled = false

    init(
        preferences: SpeedDialPreferences,
        appPreferences: AppPreferences,
        setPreference: SetPreferenceUseCase,
        settingsTabs: PresetSettingsTabs,
        recentProjects: RecentProjectsUseCase,
        addModelToPlate: AddModelToPlateUseCase,
        observePlate: ObservePlateUseCase
    ) {
        self.preferences = preferences
        self.appPreferences = appPreferences
        self.setPreference = setPreference
        self.settingsTabs = settingsTabs
        self.recentProjects = recentProjects
        self.addModelToPlate = addModelToPlate
        plate = observePlate()
        viewModelScope.launch { @MainActor [weak self, values = appPreferences.values] in
            for await enabled in values.changes(of: { AppConfigKeys.bool(value: $0[AppConfigKeys.enableSpeedDial]) }) { self?.keyboardEnabled = enabled }
        }
    }

    deinit { viewModelScope.cancelAll() }

    /// get_speed_dial_recent_count()
    func recentLimit() -> Int { SpeedDialModel.recentCount(appPreferences[AppConfigKeys.speedDialRecentCount]) }

    /// GUI_App::get_mode(): the developer-mode override, else the mode the settings show.
    func userMode() -> SettingsMode { plate.value.settingsTabs[.print]?.settings?.mode ?? .simple }

    /// request_show(): the pool, materialised as it is now; the settings follow as the engine lists them.
    func open() {
        if data != nil { return }
        viewModelScope.launch { @MainActor [weak self, preferences, recentProjects, settingsTabs, plate] in
            let saved = await preferences.load()
            let now = Int64(Date.now.timeIntervalSince1970)
            let current = plate.value
            let commands = SpeedDialCatalog.commands.map { SpeedDialEntry.command(SpeedDialEntry.Command(command: $0)) }
            // materialize_plate_actions(): a plate per "Go to Plate N", not in the preview-only mode of a G-code.
            let plates = current.previewOnly == nil
                ? current.plates.enumerated().map { SpeedDialEntry.plate(SpeedDialEntry.Plate(index: $0.offset, name: $0.element.name)) }
                : []
            // materialize_recent_project_actions(): the recent projects that are still there.
            await recentProjects.load()
            var recents: [SpeedDialEntry] = []
            for document in recentProjects.recent.value {
                let project = await recentProjects.describe(document)
                if !project.missing { recents.append(.recentProject(SpeedDialEntry.RecentProject(path: project.document.value, name: project.name))) }
            }
            self?.data = SpeedDialData(
                entries: commands + plates + recents,
                favourites: saved.favourites,
                stats: saved.stats,
                tooltipExpanded: saved.tooltipExpanded,
                now: now
            )
            // materialize_setting_actions(): every setting the tabs show, in every mode.
            let options: [SearchOption] = if case .success(let catalog) = await settingsTabs.searchCatalog() { catalog.options } else { [] }
            var seen = Set<String>()
            let settings = options
                .filter { seen.insert(SpeedDialCatalog.settingId($0.id, $0.kind)).inserted }
                .map { SpeedDialEntry.setting(SpeedDialEntry.Setting(option: $0)) }
            guard var data = self?.data else { return }
            data.entries += settings
            data.complete = true
            self?.data = data
        }
    }

    /// Hide(): the dial closes.
    func close() { data = nil }

    /// The entry the page's action stands for.
    func entry(_ id: String) -> SpeedDialEntry? { data?.entries.first { $0.id == id } }

    /// toggle_favourite: false when the bar is full, which the page says.
    func setFavourite(_ id: String, _ on: Bool) async -> Bool {
        if !(await preferences.setFavourite(id, on)) { return false }
        if let favourites = data?.favourites { data?.favourites = SpeedDialModel.setFavourite(favourites, id, on) ?? favourites }
        return true
    }

    /// reorder_favourites
    func reorderFavourites(_ ids: [String]) {
        if let favourites = data?.favourites { data?.favourites = SpeedDialModel.reorderFavourites(favourites, ids) }
        viewModelScope.launch { [preferences] in await preferences.reorderFavourites(ids) }
    }

    /// snapshot(): the pins without a live action are dropped from what is kept, once the whole pool is there.
    func pruneFavourites(_ live: [String]) {
        data?.favourites = live
        viewModelScope.launch { [preferences] in await preferences.saveFavourites(live) }
    }

    /// set_tooltip_expanded
    func setTooltipExpanded(_ expanded: Bool) {
        data?.tooltipExpanded = expanded
        viewModelScope.launch { [preferences] in await preferences.setTooltipExpanded(expanded) }
    }

    /// ActionRegistry::run()'s write-through of the action that ran.
    func recordRun(_ id: String) {
        viewModelScope.launch { [preferences] in await preferences.recordRun(id, Int64(Date.now.timeIntervalSince1970)) }
    }

    /// GUI_App::set_mode(): a developer-mode override is cleared first, then
    /// the mode is saved (save_mode()), as the process tab's mode switch saves it.
    func setMode(_ mode: SettingsMode) {
        if appPreferences.bool(AppConfigKeys.developerMode) { setPreference(AppConfigKeys.developerMode, "false") }
        settingsTabs.request(.print, .setMode(SettingsRequest.SetMode(mode: mode)))
    }

    /// toggle_developer_mode: Preferences > Developer > Developer mode flipped; true when it is now on.
    func toggleDeveloperMode() -> Bool {
        let on = !appPreferences.bool(AppConfigKeys.developerMode)
        setPreference(AppConfigKeys.developerMode, String(on))
        return on
    }

    /// GUI_App::enable_developer_mode(), before a jump to a Developer setting.
    func enableDeveloperMode() { setPreference(AppConfigKeys.developerMode, "true") }

    /// RecentProjectAction::run(): MainFrame::open_recent_project(), which
    /// refuses while the plate slices and says so of a file that is gone.
    func openRecent(_ path: String) async -> OrcaText? {
        if plate.value.slicing != nil { return OrcaText(msgid: "new or open project file is not allowed during the slicing process!") }
        let document = ExternalDocumentReference(path)
        if !(await recentProjects.exists(document)) { return OrcaText(msgid: "The project is no longer available.") }
        addModelToPlate.openRecent(document)
        return nil
    }

    /// is_fff_plater(): the plates' commands are refused in the preview-only mode of a G-code.
    func platesAvailable() -> Bool { plate.value.previewOnly == nil }
}

/// The workspace's side of the Speed Dial: the dial while it is open, the
/// commands it runs, each through what the menu, the toolbar or the page that
/// has it runs (NativeCommands' runners), and their results as notifications
/// (push_notification(CustomNotification)). [shownTab] is the notebook page
/// shown, by its id; [onShowTab] selects one as the tab bar does.
///
/// iOS: a modifier of the workspace, which presents the dial and the question
/// before a setting above the current mode, and draws the notification over it.
struct SpeedDialHost: ViewModifier {
    let viewModel: SpeedDialViewModel
    let shownTab: String
    let tabs: [SpeedDialTab]
    let onShowTab: (String) -> Void
    let onShowSidebar: () -> Void
    let onOpenSetting: (SearchOption) -> Void
    let onOpenPreferences: () -> Void
    let onOpenSetupWizard: () -> Void
    let onOpenTroubleshoot: () -> Void
    let onOpenNetworkTest: () -> Void
    let onOpenAbout: () -> Void

    @Environment(\.keyboardShortcuts) private var shortcuts
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.openURL) private var openURL
    @State private var notice: Notice?
    @State private var modePrompt: ModePrompt?
    @State private var current = CurrentTab()
    @State private var snapshots = SnapshotStore()

    /// iOS: a report of its own each time, as LaunchedEffect(report) starts
    /// again for another object of the same text.
    private struct Notice: Equatable {
        let id = UUID()
        let report: ShortcutReport
    }

    /// The action and the setting it opens, which waits for the switch of the mode.
    private struct ModePrompt: Equatable {
        let action: SpeedDialAction
        let option: SearchOption
    }

    /// rememberUpdatedState(shownTab): the tab as a command under way finds it.
    @MainActor
    private final class CurrentTab {
        var id = ""
    }

    func body(content: Content) -> some View {
        let _ = (current.id = shownTab)
        let open = viewModel.data
        let snapshot = open.map { snapshots.snapshot($0, catalog: catalog, recentLimit: viewModel.recentLimit()) }
        content
            .overlay(alignment: .bottomTrailing) { notification }
            .speedDialSheet(
                snapshot: snapshot,
                userMode: viewModel.userMode(),
                tooltipExpanded: open?.tooltipExpanded ?? true,
                tabs: tabs,
                actions: SpeedDialSheetActions(
                    run: { run($0, $1) },
                    setFavourite: { await viewModel.setFavourite($0, $1) },
                    reorderFavourites: { viewModel.reorderFavourites($0) },
                    setTooltipExpanded: { viewModel.setTooltipExpanded($0) },
                    openWiki: { action in
                        viewModel.close()
                        if !action.wiki.isEmpty { openUri(action.wiki) }
                    }
                ),
                onDismiss: { viewModel.close() }
            )
            // snapshot() writes back the pins left without a live action, once every action is there.
            .onChange(of: PruneKey(pruned: snapshot?.favouritesPruned ?? false, complete: open?.complete ?? false), initial: true) { _, key in
                if key.complete, key.pruned, let snapshot { viewModel.pruneFavourites(snapshot.favourites) }
            }
            // run_action()'s prompt before a setting above the current mode: switch, then jump to it.
            .settingsQuestionDialog(dialog: modePrompt.map(modeQuestion), onAnswer: { yes in
                guard let prompt = modePrompt else { return }
                modePrompt = nil
                if yes {
                    if prompt.option.mode == .develop { viewModel.enableDeveloperMode() } else { viewModel.setMode(prompt.option.mode) }
                    onOpenSetting(prompt.option)
                    viewModel.recordRun(prompt.action.id)
                }
            })
            // push_notification(CustomNotification): an error stays until it is closed, the rest fade after ten seconds.
            .task(id: notice) {
                guard let shown = notice, !shown.report.error else { return }
                try? await Task.sleep(for: noticeDuration)
                if !Task.isCancelled, notice == shown { notice = nil }
            }
    }

    /// The keys of the pins' write-back, which LaunchedEffect starts on together.
    private struct PruneKey: Equatable {
        let pruned: Bool
        let complete: Bool
    }

    @ViewBuilder
    private var notification: some View {
        if let notice {
            OrcaNotification(level: notice.report.error ? .error : .regular, onClose: { self.notice = nil }) {
                OrcaNotificationText(catalog.format(notice.report.text))
            }
            .padding(12)
            // Prepare's notifications stand over its slice button, as this one does there.
            .padding(.bottom, shownTab == tabPrepare ? sliceButtonClearance : 0)
        }
    }

    private func modeQuestion(_ prompt: ModePrompt) -> SettingsDialog {
        let current = viewModel.userMode()
        func label(_ mode: SettingsMode) -> String {
            let name = switch mode {
            case .simple: "Simple"
            case .advanced: "Advanced"
            case .expert: "Expert"
            case .develop: "Developer"
            }
            return catalog.translate(name, context: settingsModeContext)
        }
        let developer = prompt.option.mode == .develop
        return SettingsDialog(
            id: "speed_dial_mode_switch",
            icon: .question,
            title: [OrcaText(msgid: developer ? "Developer setting" : "Switch settings mode")],
            text: [
                developer
                    ? OrcaText(msgid: "\"%s\" is a Developer setting. Enable Developer mode to edit it?", args: [prompt.action.title])
                    : OrcaText(
                        msgid: "\"%s\" is a %s setting. Switch from %s mode to %s mode to edit it?",
                        args: [prompt.action.title, label(prompt.option.mode), label(current), label(prompt.option.mode)]
                    ),
            ],
            question: true,
            yes: OrcaText(msgid: "OK"),
            no: OrcaText(msgid: "Cancel")
        )
    }

    private func openUri(_ address: String) {
        if let url = URL(string: address) { openURL(url) }
    }

    /// The command done by the page shown that has it; or, with [ensureTab],
    /// by that tab's page once it shows (ensure_3d_view()); with [fallbackTab],
    /// by that page when the one shown has none; with [sidebar], by the
    /// sidebar once it shows. Null when no page took it.
    private func perform(_ action: ShortcutAction, ensureTab: String? = nil, fallbackTab: String? = nil, sidebar: Bool = false) async -> ShortcutOutcome? {
        guard let keys = shortcuts else { return nil }
        let wait = sidebar ? tabWait : pageWait
        if let ensureTab, current.id != ensureTab {
            onShowTab(ensureTab)
            if let outcome = await keys.performWithin(action, wait) { return outcome }
        } else {
            if let outcome = keys.performReporting(action) { return outcome }
            if let fallbackTab, current.id != fallbackTab {
                onShowTab(fallbackTab)
                if let outcome = await keys.performWithin(action, wait) { return outcome }
            }
        }
        if !sidebar { return nil }
        onShowSidebar()
        return await keys.performWithin(action, pageWait)
    }

    private func show(_ report: ShortcutReport?) {
        if let report { notice = Notice(report: report) }
    }

    /// The plate commands, refused in the preview-only mode of a G-code (plate_unavailable()).
    private func plateCommand(_ action: ShortcutAction) async {
        if !viewModel.platesAvailable() {
            show(ShortcutReport(text: OrcaText(msgid: "Plates are a filament (FFF) feature.")))
            return
        }
        show(await perform(action, fallbackTab: tabPrepare)?.report)
    }

    private func object3D(_ action: ShortcutAction) async { show(await perform(action, ensureTab: tabPrepare)?.report) }

    private func sidebar(_ action: ShortcutAction) async { show(await perform(action, sidebar: true)?.report) }

    private func page(_ action: ShortcutAction) async { show(await perform(action)?.report) }

    private func calibrate(_ kind: CalibrationKind) async {
        show(await perform(.calibrate(ShortcutAction.Calibrate(kind: kind)), ensureTab: tabPrepare, sidebar: true)?.report)
    }

    private func selectView(_ view: CameraView?) async { await page(.selectView(ShortcutAction.SelectView(view: view))) }

    private func exportMeshes(_ format: MeshFormat, multi: Bool) async {
        await sidebar(.exportMeshes(ShortcutAction.ExportMeshes(format: format, multi: multi)))
    }

    /// NativeCommands::run(): what the command of [key] runs, with the second phase's [param].
    private func command(_ key: String, _ param: String) async {
        switch key {
        case "slice_and_preview":
            await page(.slicePlate)
            onShowTab(tabPreview)
        case "go_to_layer":
            show(await perform(.goToLayerPercent(ShortcutAction.GoToLayerPercent(percent: param.toDoubleOrNull() ?? 50)), ensureTab: tabPreview)?.report)
        case "go_to_tab": if !param.isEmpty { onShowTab(param) }
        case "load_project": await page(.openProject)
        case "save_project": await page(.saveProject)
        case "save_project_as": await page(.saveProjectAs)
        case "open_preferences": onOpenPreferences()
        case "mode_simple": viewModel.setMode(.simple)
        case "mode_advanced": viewModel.setMode(.advanced)
        case "mode_expert": viewModel.setMode(.expert)
        case "toggle_developer_mode":
            show(ShortcutReport(text: OrcaText(msgid: viewModel.toggleDeveloperMode() ? "Developer mode enabled." : "Developer mode disabled.")))
        case "export_gcode": await sidebar(.exportGcode)
        case "export_stl": await exportMeshes(.stl, multi: false)
        case "export_3mf": await sidebar(.exportGeneric3mf)
        case "export_sliced_file": await page(.exportSlicedFile)
        case "export_all_sliced_file": await sidebar(.exportAllSlicedFiles)
        case "calib_temperature": await calibrate(.temperature)
        case "calib_max_volumetric": await calibrate(.maxVolumetric)
        case "calib_pressure_advance": await calibrate(.pressureAdvance)
        case "calib_flow_ratio": await calibrate(.flowRatio)
        case "calib_retraction": await calibrate(.retraction)
        case "calib_cornering": await calibrate(.cornering)
        case "calib_input_shaping_freq": await calibrate(.inputShapingFrequency)
        case "calib_input_shaping_damp": await calibrate(.inputShapingDamping)
        case "calib_vfa": await calibrate(.vfa)
        // view_command(): Plater::select_view() of the panel shown.
        case "view_top": await selectView(.top)
        case "view_bottom": await selectView(.bottom)
        case "view_front": await selectView(.front)
        case "view_rear": await selectView(.rear)
        case "view_left": await selectView(.left)
        case "view_right": await selectView(.right)
        case "view_iso": await selectView(.iso)
        case "view_default": await selectView(nil)
        case "view_fit_bed": await page(.fitBedToView)
        case "view_toggle_perspective": await page(.togglePerspective)
        case "obj_delete": await object3D(.deleteSelected)
        case "obj_delete_all": await object3D(.deleteAll)
        case "obj_mirror_x": await object3D(.mirrorSelection(ShortcutAction.MirrorSelection(axis: .x)))
        case "obj_mirror_y": await object3D(.mirrorSelection(ShortcutAction.MirrorSelection(axis: .y)))
        case "obj_mirror_z": await object3D(.mirrorSelection(ShortcutAction.MirrorSelection(axis: .z)))
        case "obj_split_objects": await object3D(.splitSelection(ShortcutAction.SplitSelection(toObjects: true)))
        case "obj_split_parts": await object3D(.splitSelection(ShortcutAction.SplitSelection(toObjects: false)))
        case "obj_center": await object3D(.centerSelection)
        case "obj_drop": await object3D(.dropSelection)
        case "obj_instances_up": await object3D(.increaseInstances)
        case "obj_instances_down": await object3D(.decreaseInstances)
        case "obj_arrange": await object3D(.arrange)
        case "obj_orient": await object3D(.orient)
        case "add_primitive_text": await object3D(.addText)
        case "add_primitive_svg": await object3D(.addSvg)
        case "plate_add": await plateCommand(.addPlate)
        case "plate_duplicate": await plateCommand(.duplicatePlate)
        case "plate_delete": await plateCommand(.deletePlate)
        case "plate_rename": await plateCommand(.renamePlate)
        case "plate_toggle_lock": await plateCommand(.togglePlateLock)
        // std::stoi() of the plate's index, the first plate without one.
        case "plate_goto": await plateCommand(.selectPlate(ShortcutAction.SelectPlate(index: param.toIntOrNull() ?? 0)))
        case "preset_bundle": await sidebar(.openPresetBundles)
        case "import_file": await page(.importModels)
        case "import_zip_archive": await object3D(.importZipArchive)
        case "import_configs": await sidebar(.importConfigs)
        case "export_stl_multi": await exportMeshes(.stl, multi: true)
        case "export_drc_single": await exportMeshes(.drc, multi: false)
        case "export_drc_multi": await exportMeshes(.drc, multi: true)
        case "export_toolpaths_obj": await sidebar(.exportToolpaths)
        case "export_config": await sidebar(.exportPresetBundle)
        case "help_keyboard_shortcuts": await page(.showShortcuts)
        case "help_setup_wizard": onOpenSetupWizard()
        case "help_troubleshoot": onOpenTroubleshoot()
        case "help_network_test": onOpenNetworkTest()
        case "help_tip_of_the_day": await sidebar(.showTipOfTheDay)
        case "help_about": onOpenAbout()
        case "open_wiki": openUri(SpeedDialCatalog.wikiUrl)
        case "open_youtube": openUri(SpeedDialCatalog.youtubeUrl)
        default:
            if key.hasPrefix(primitivePrefix) {
                if let command = SpeedDialCatalog.commands.first(where: { $0.key == key }) {
                    await object3D(.addPrimitive(ShortcutAction.AddPrimitive(shape: command.title)))
                }
            } else if key.hasPrefix(handyPrefix) {
                if let model = HandyModel.allCases.first(where: { handyPrefix + SpeedDialCatalog.handyKey($0) == key }) {
                    await object3D(.addHandyModel(ShortcutAction.AddHandyModel(model: model)))
                }
            } else {
                show(ShortcutReport(text: OrcaText(msgid: "Unknown command.")))
            }
        }
    }

    /// ActionRegistry::run(): the action's own run, then its stats.
    ///
    /// iOS: once the dial has gone, as UIKit drops a dialog or a page's sheet
    /// asked for while the dial still leaves the screen (PlateDialogs).
    private func run(_ action: SpeedDialAction, _ param: String) {
        guard let entry = viewModel.entry(action.id) else { return }
        viewModel.close()
        Task { @MainActor in
            try? await Task.sleep(for: dialTransition)
            // A setting the current mode hides asks for the switch first, while the dial is still up.
            if case .setting(let setting) = entry, SpeedDialModel.needsModeSwitch(setting.option.mode, viewModel.userMode()) {
                modePrompt = ModePrompt(action: action, option: setting.option)
                return
            }
            switch entry {
            case .command(let command): await self.command(command.command.key, param)
            case .setting(let setting): onOpenSetting(setting.option)
            case .plate(let plate): await plateCommand(.selectPlate(ShortcutAction.SelectPlate(index: plate.index)))
            case .recentProject(let project):
                if let refusal = await viewModel.openRecent(project.path) { show(ShortcutReport(text: refusal, error: true)) }
            }
            viewModel.recordRun(action.id)
        }
    }
}

/// remember(open.entries, catalog) and the snapshot's remember(): the pool's
/// actions and their order, made again only when what they come from changes.
@MainActor
private final class SnapshotStore {
    private var entries: [SpeedDialEntry]?
    private var language: OrcaCatalog?
    private var actions: [SpeedDialAction] = []
    private var key: Key?
    private var made: SpeedDialSnapshot?

    private struct Key: Equatable {
        let stats: LinkedHashMap<String, SpeedDialStats>
        let favourites: [String]
        let recentLimit: Int
    }

    func snapshot(_ open: SpeedDialData, catalog: OrcaCatalog, recentLimit: Int) -> SpeedDialSnapshot {
        if entries != open.entries || language !== catalog {
            entries = open.entries
            language = catalog
            actions = open.entries.map { catalog.speedDialAction($0) }
            made = nil
        }
        let key = Key(stats: open.stats, favourites: open.favourites, recentLimit: recentLimit)
        if let made, self.key == key { return made }
        let snapshot = SpeedDialModel.snapshot(actions, open.stats, favourites: open.favourites, recentLimit: recentLimit, now: open.now)
        self.key = key
        made = snapshot
        return snapshot
    }
}

extension KeyboardShortcuts {
    /// [KeyboardShortcuts.performReporting] each frame until a page takes [action], for at most [duration].
    fileprivate func performWithin(_ action: ShortcutAction, _ duration: Duration) async -> ShortcutOutcome? {
        let clock = ContinuousClock()
        let end = clock.now + duration
        while clock.now < end {
            // withFrameNanos {}
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return nil }
            if let outcome = performReporting(action) { return outcome }
        }
        return nil
    }
}

// The notebook's page ids (TAB_ID_*), by which "Go to tab..." names them.
let tabHome = "home"
let tabPrepare = "prepare"
let tabPreview = "preview"
let tabMonitor = "monitor"
let tabProject = "project"

private let primitivePrefix = "add_primitive_"
private let handyPrefix = "add_handy_"

/// How long a command waits for the page a tab switch or the sidebar shows, as the preview loads its toolpaths.
private let pageWait: Duration = .milliseconds(5000)

/// How long a command of the sidebar waits for the tab before it opens the sidebar, which a docked panel may hide.
private let tabWait: Duration = .milliseconds(1000)

/// NotificationManager::get_standard_duration(): a regular notification fades after ten seconds.
private let noticeDuration: Duration = .milliseconds(10000)

/// The slice button's touch height and the gap Prepare keeps over it for its notifications.
private let sliceButtonClearance: CGFloat = 56

/// iOS: how long UIKit takes to dismiss the dial, with a margin, as PlateDialogs waits between its dialogs.
private let dialTransition: Duration = .milliseconds(600)
