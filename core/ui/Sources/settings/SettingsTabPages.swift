// Port of :core:ui settings/SettingsTabPages.kt of the Android version.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import Observation
import SwiftUI

/// What a settings tab asks of the app: its requests, and what it reads while a dialog is open.
public final class SettingsActions: @unchecked Sendable {
    public let request: (PresetKind, SettingsRequest) -> Void
    public let answer: (PresetKind, Bool) -> Void
    public let dismissNotice: (PresetKind) -> Void
    public let tooltip: @MainActor (PresetKind, String) async -> [OrcaText]
    public let checkPresetName: @MainActor (PresetKind, String) async -> PresetNameOutcome
    public let compatibleChoices: @MainActor (PresetKind, String) async -> PresetNamesOutcome
    /// BedShapeDialog: the printable area of the edited printer, and the shape it is set to.
    public let bedShape: @MainActor () async -> BedShapeOutcome
    public let setBedShape: @MainActor (BedShape) async -> Void
    /// BedShapeDialog's files and drawing.
    public let bedShapeFiles: BedShapeFileActions
    /// EditGCodeDialog: the G-code of a setting of a tab with the placeholders, and what one of them is.
    public let gcodePlaceholders: @MainActor (PresetKind, String) async -> GcodePlaceholdersOutcome
    public let gcodePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    /// The Temperature Safety Check of the edited filament preset, nil for none, and its "Don't warn again for this preset".
    public let filamentTemperatureWarning: @MainActor () async -> FilamentTemperatureWarning?
    public let suppressFilamentTemperatureWarning: (String) -> Void
    /// TabPrinter's "Pre-slice warnings": whether the app configuration's
    /// imex_pre_slice_warnings is on as the line is built, and its change.
    public let imexPreSliceWarnings: () -> Bool
    public let setImexPreSliceWarnings: (Bool) -> Void
    /// Tab::m_extruder_sync's button: what Tab::sync_excluder()'s dialog offers on the page the tab of a kind shows.
    public let extruderSync: @MainActor (PresetKind) async -> ExtruderSyncOutcome

    public init(
        request: @escaping (PresetKind, SettingsRequest) -> Void,
        answer: @escaping (PresetKind, Bool) -> Void,
        dismissNotice: @escaping (PresetKind) -> Void,
        tooltip: @escaping @MainActor (PresetKind, String) async -> [OrcaText],
        checkPresetName: @escaping @MainActor (PresetKind, String) async -> PresetNameOutcome,
        compatibleChoices: @escaping @MainActor (PresetKind, String) async -> PresetNamesOutcome,
        bedShape: @escaping @MainActor () async -> BedShapeOutcome,
        setBedShape: @escaping @MainActor (BedShape) async -> Void,
        bedShapeFiles: BedShapeFileActions = BedShapeFileActions.none,
        gcodePlaceholders: @escaping @MainActor (PresetKind, String) async -> GcodePlaceholdersOutcome,
        gcodePlaceholder: @escaping @MainActor (String, Bool) async -> GcodePlaceholderInfo,
        filamentTemperatureWarning: @escaping @MainActor () async -> FilamentTemperatureWarning? = { nil },
        suppressFilamentTemperatureWarning: @escaping (String) -> Void = { _ in },
        imexPreSliceWarnings: @escaping () -> Bool = { true },
        setImexPreSliceWarnings: @escaping (Bool) -> Void = { _ in },
        extruderSync: @escaping @MainActor (PresetKind) async -> ExtruderSyncOutcome = { _ in .failure(ExtruderSyncOutcome.Failure(message: "")) }
    ) {
        self.request = request
        self.answer = answer
        self.dismissNotice = dismissNotice
        self.tooltip = tooltip
        self.checkPresetName = checkPresetName
        self.compatibleChoices = compatibleChoices
        self.bedShape = bedShape
        self.setBedShape = setBedShape
        self.bedShapeFiles = bedShapeFiles
        self.gcodePlaceholders = gcodePlaceholders
        self.gcodePlaceholder = gcodePlaceholder
        self.filamentTemperatureWarning = filamentTemperatureWarning
        self.suppressFilamentTemperatureWarning = suppressFilamentTemperatureWarning
        self.imexPreSliceWarnings = imexPreSliceWarnings
        self.setImexPreSliceWarnings = setImexPreSliceWarnings
        self.extruderSync = extruderSync
    }
}

/// One of OrcaSlicer's settings tabs while it is on screen: what the engine
/// described, and the dialogs the tab opens over it. A page of a tab has up to a
/// few hundred lines, so they are rows of the screen's list
/// (settingsTabItems), and only the ones in view are built.
///
/// The screen keeps it in its state (`@State private var tab = SettingsTabUi()`),
/// as rememberSettingsTab() remembers it, and gives it the tab with
/// `.rememberSettingsTab(tab, state:actions:enabled:)`.
@MainActor
@Observable
public final class SettingsTabUi {
    @ObservationIgnored internal let scope: AppScope
    internal var state = SettingsTabState(kind: .print)
    /// Read when a dialog or a field calls it, so it is not observed.
    @ObservationIgnored internal var actions: SettingsActions = SettingsTabUi.noActions
    internal var enabled = false
    internal var tooltip: SettingTooltip?
    internal var compatible: CompatibleChoice?
    /// The shape of the plate is being set (TabPrinter::create_bed_shape_widget).
    internal var bedShapeOpen = false
    /// The custom G-code EditGCodeDialog edits (Tab::edit_custom_gcode).
    internal var gcodeEdited: String?
    /// The ramming parameters RammingDialog opened with.
    internal var rammingEdited: String?
    /// What the dialog of the copy button offers (Tab::sync_excluder()), while it is open.
    internal var extruderSync: ExtruderSync?

    /// The setting the search jumped to, which the tab marks (Tab::activate_option).
    /// The mark blinks and goes out by itself (Tab::Highlighter).
    public var highlighted: String?

    /// Whether the mark of `highlighted` is showing in this blink.
    internal var highlightShown = false

    public init() {
        scope = AppScope()
    }

    /// What the tab draws, or nil until the engine has described it.
    public var view: SettingsView? {
        let current = state
        // Kotlin compares the tab and the settings by reference; these are values.
        if viewOf != current.tab || viewFor != current.settings {
            viewOf = current.tab
            viewFor = current.settings
            lastView = current.tab.flatMap { tab in current.settings.map { SettingsView(tab, $0) } }
        }
        return lastView
    }

    /// Where the line of `optionId` sits in the list, counting the rows the tab
    /// itself adds; `leading` is what the screen put before them. Nil while the
    /// setting is not on the page the tab shows.
    public func indexOf(_ optionId: String, leading: Int = 0, pageTabs: Bool = true) -> Int? {
        guard let view, let page else { return nil }
        var index = leading
        if state.problem != nil { index += 1 }
        if pageTabs { index += 1 }
        if view.settings.variants.count > 1 { index += 1 }
        for group in page.groups.filter({ view.isVisible($0) }) {
            if !group.title.isEmpty { index += 1 }
            let lines = group.lines.filter { view.isVisible($0) }
            for (at, line) in lines.enumerated() where line.options.contains(where: { $0.id == optionId }) {
                return index + at
            }
            index += lines.count
        }
        return nil
    }

    /// The page the tab shows: the one the engine toggled, or the first visible one.
    public var page: SettingsPage? {
        view.flatMap { view in view.visiblePages.first { $0.title == view.settings.activePage } ?? view.visiblePages.first }
    }

    internal var request: (SettingsRequest) -> Void {
        { [self] request in actions.request(state.kind, request) }
    }

    internal var showTooltip: (String, String, String?, String?) -> Void {
        { [self] id, label, url, note in
            tooltip = SettingTooltip(label: label, text: nil, url: url, note: note)
            let kind = state.kind
            scope.launch { @MainActor [self] in
                let text = await actions.tooltip(kind, id)
                if Task.isCancelled { return }
                tooltip = tooltip.flatMap { $0.label == label ? $0 : nil }.map { tooltip in
                    var loaded = tooltip
                    loaded.text = text
                    return loaded
                }
            }
        }
    }

    internal var chooseCompatible: (String, [String]) -> Void {
        { [self] key, selected in compatible = CompatibleChoice(key: key, selected: selected) }
    }

    internal var openBedShape: () -> Void {
        { [self] in bedShapeOpen = true }
    }

    internal var editCustomGcode: (String) -> Void {
        { [self] key in gcodeEdited = key }
    }

    internal var editRamming: (String) -> Void {
        { [self] parameters in rammingEdited = parameters }
    }

    @ObservationIgnored private var viewOf: SettingsTab?
    @ObservationIgnored private var viewFor: PresetSettings?
    @ObservationIgnored private var lastView: SettingsView?

    private static let noActions = SettingsActions(
        request: { _, _ in },
        answer: { _, _ in },
        dismissNotice: { _ in },
        tooltip: { _, _ in [] },
        checkPresetName: { _, _ in .failure(PresetNameOutcome.Failure(message: "")) },
        compatibleChoices: { _, _ in .failure(PresetNamesOutcome.Failure(message: "")) },
        bedShape: { .failure(BedShapeOutcome.Failure(message: "")) },
        setBedShape: { _ in },
        gcodePlaceholders: { _, _ in .failure(GcodePlaceholdersOutcome.Failure(message: "")) },
        gcodePlaceholder: { _, _ in GcodePlaceholderInfo(label: [], type: "", description: [], undefined: true) }
    )
}

extension View {
    /// Keeps the tab of `state` on screen: its dialogs stay open while the engine describes it again.
    ///
    /// rememberSettingsTab(state, actions, enabled), of the SettingsTabUi the
    /// screen keeps: `ui` takes the tab's state, actions and whether it takes
    /// changes as they come, blinks the mark of the setting the search jumped
    /// to, and stops what it started when the view goes, as the remembered
    /// coroutine scope stops.
    public func rememberSettingsTab(_ ui: SettingsTabUi, state: SettingsTabState, actions: SettingsActions, enabled: Bool) -> some View {
        modifier(RememberSettingsTab(ui: ui, state: state, actions: actions, enabled: enabled))
    }
}

private struct RememberSettingsTab: ViewModifier {
    let ui: SettingsTabUi
    let state: SettingsTabState
    let actions: SettingsActions
    let enabled: Bool

    func body(content: Content) -> some View {
        // The actions are read when they are called, so they need not wait for an update.
        let _ = (ui.actions = actions)
        content
            .onChange(of: state, initial: true) { ui.state = state }
            .onChange(of: enabled, initial: true) { ui.enabled = enabled }
            // Tab::Highlighter: the marked line blinks every 300 ms, and the mark goes
            // out after the eleventh blink (blink() calls invalidate()).
            .task(id: ui.highlighted) {
                if ui.highlighted == nil { return }
                ui.highlightShown = true
                for _ in 0..<highlightBlinks {
                    do { try await Task.sleep(for: .milliseconds(highlightIntervalMillis)) } catch { return }
                    ui.highlightShown.toggle()
                }
                ui.highlighted = nil
                ui.highlightShown = false
            }
            .onDisappear { ui.scope.cancelAll() }
    }
}

/// Highlighter::init(): m_timer.Start(300, false).
private let highlightIntervalMillis = 300

/// Highlighter::blink(): the eleventh tick invalidates the mark.
private let highlightBlinks = 11

/// The rows of the tab: the pages of the edited preset under underline tabs, and
/// the lines of the chosen page's option groups.
///
/// LazyListScope.settingsTabItems(): the rows, each with Kotlin's key as its
/// id, for the screen's List or LazyVStack, which builds only the ones in view.
@MainActor
public func settingsTabItems(_ ui: SettingsTabUi, pageTabs: Bool = true) -> some View {
    SettingsTabItems(ui: ui, pageTabs: pageTabs)
}

/// The page the engine toggled and the page the tab shows.
private struct ShownPage: Equatable {
    let active: String
    let shown: String
}

private struct SettingsTabItems: View {
    let ui: SettingsTabUi
    let pageTabs: Bool
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let state = ui.state
        if let problem = state.problem {
            Text(problem)
                .foregroundStyle(theme.colors.error)
                .font(theme.typography.body12)
                .padding(.horizontal, 12)
                .id("settings:problem")
        }
        if let view = ui.view {
            if let page = ui.page {
                if pageTabs {
                    SettingsPageTabs(view: view, page: page, onRequest: ui.request)
                        // The engine toggles the fields of the page it was given; it is
                        // asked for another one when that page is not among the visible ones.
                        .onChange(of: ShownPage(active: view.settings.activePage, shown: page.title), initial: true) {
                            if view.settings.activePage != page.title { ui.request(.selectPage(SettingsRequest.SelectPage(page: page.title))) }
                        }
                        .id("settings:tabs")
                }
                // Tab::m_variant_combo, which the desktop shows only with more than one
                // extruder variant (m_variant_combo->Enable(options.size() > 1)), and
                // m_extruder_sync beside it, its copy button.
                if view.settings.variants.count > 1 {
                    HStack(alignment: .center, spacing: 0) {
                        // Not as the Android version (Android bug 37): the six variants of
                        // 2.5.3's Generic PLA do not fit a phone, so the switch keeps its
                        // labels whole and scrolls sideways.
                        ScrollView(.horizontal, showsIndicators: false) {
                            OrcaSegmentedSwitch(
                                view.settings.variants,
                                selectedIndex: view.settings.variant,
                                onSelect: { ui.request(.setVariant(SettingsRequest.SetVariant(variant: $0))) },
                                enabled: ui.enabled
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        ExtruderSyncButton(ui: ui, enabled: ui.enabled && view.settings.extruderSync)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .id("settings:variant")
                }
                settingsPageItems(ui: ui, view: view, page: page)
            }
        } else if state.changing {
            Text(CoreUIStrings.settingsLoading)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
                .padding(.horizontal, 12)
                .id("settings:loading")
        }
    }
}

/// The dialogs of the tab: its message boxes, a tooltip, and the presets it is compatible with.
///
/// Each as its own modifier says: the tooltip, the compatible presets and the
/// bed shape are sheets, the G-code editor and the ramming are sheets of the
/// screen's height, the copy to the other extruders is a sheet, a question or a notice is iOS's alert.
public struct SettingsTabDialogs: ViewModifier {
    let ui: SettingsTabUi

    public init(ui: SettingsTabUi) {
        self.ui = ui
    }

    public func body(content: Content) -> some View {
        let state = ui.state
        let tooltip = ui.tooltip
        let choice = ui.compatible
        let gcodeKey = ui.gcodeEdited
        content
            .settingTooltipDialog(label: tooltip?.label, tooltip: tooltip?.text, onDismiss: { ui.tooltip = nil }, wikiUrl: tooltip?.url, note: tooltip?.note)
            .compatiblePresetsDialog(
                title: choice.map { $0.key == "compatible_printers" ? "Compatible printers" : "Compatible process profiles" },
                selected: choice?.selected ?? [],
                loadChoices: { await ui.actions.compatibleChoices(state.kind, choice?.key ?? "") },
                onApply: { presets in
                    ui.compatible = nil
                    if let choice { ui.request(.setCompatible(SettingsRequest.SetCompatible(key: choice.key, presets: presets))) }
                },
                onDismiss: { ui.compatible = nil }
            )
            .bedShapeSheet(
                isPresented: ui.bedShapeOpen,
                load: { await ui.actions.bedShape() },
                files: ui.actions.bedShapeFiles,
                onApply: { shape in
                    ui.bedShapeOpen = false
                    ui.scope.launch { @MainActor in await ui.actions.setBedShape(shape) }
                },
                onDismiss: { ui.bedShapeOpen = false }
            )
            .editGcodeDialog(
                key: gcodeKey,
                loadPlaceholders: { await ui.actions.gcodePlaceholders(state.kind, gcodeKey ?? "") },
                describePlaceholder: { key, presets in await ui.actions.gcodePlaceholder(key, presets) },
                onApply: { gcode in
                    ui.gcodeEdited = nil
                    if let gcodeKey { ui.request(.editCustomGcode(SettingsRequest.EditCustomGcode(key: gcodeKey, gcode: gcode))) }
                },
                onDismiss: { ui.gcodeEdited = nil }
            )
            .rammingDialog(
                parameters: ui.rammingEdited,
                onApply: { written in
                    ui.rammingEdited = nil
                    ui.request(.setRammingParameters(SettingsRequest.SetRammingParameters(parameters: written)))
                },
                onDismiss: { ui.rammingEdited = nil }
            )
            .extruderSyncDialog(
                sync: ui.extruderSync,
                onCopy: { copies in
                    ui.extruderSync = nil
                    // if (!config_to_apply.empty()): nothing ticked copies nothing.
                    if !copies.isEmpty { ui.request(.syncExtruders(SettingsRequest.SyncExtruders(copies: copies))) }
                },
                onDismiss: { ui.extruderSync = nil }
            )
            // An answered alert stays away while its dialog stays the same, where
            // Compose shows it again as long as it is called with it: the next
            // question, or the next notice of the queue, may be the same box, so
            // each has a presenter of its own.
            .background {
                Color.clear
                    .settingsQuestionDialog(dialog: state.question?.dialog, onAnswer: { ui.actions.answer(state.kind, $0) })
                    .id(state.question)
            }
            .background {
                Color.clear
                    .settingsNoticeDialog(dialog: state.question == nil ? state.notices.first : nil, onDismiss: { ui.actions.dismissNotice(state.kind) })
                    .id(state.notices.count)
            }
    }
}

extension View {
    /// SettingsTabDialogs of `ui`.
    public func settingsTabDialogs(_ ui: SettingsTabUi) -> some View {
        modifier(SettingsTabDialogs(ui: ui))
    }
}

/// The preset buttons of Tab: save the edited preset, delete a user preset, and
/// undo every change back to the saved preset.
///
/// The buttons side by side, as the Android version puts them in the row it is
/// called in; the save dialog is a sheet, the Temperature Safety Check one.
public struct SettingsPresetButtons: View {
    private let kind: PresetKind
    private let settings: PresetSettings
    private let enabled: Bool
    private let actions: SettingsActions
    private let justEdit: Bool
    @State private var saving = false
    @State private var temperatureWarning: FilamentTemperatureWarning?
    @Environment(\.orcaCatalog) private var catalog

    public init(kind: PresetKind, settings: PresetSettings, enabled: Bool, actions: SettingsActions, justEdit: Bool = false) {
        self.kind = kind
        self.settings = settings
        self.enabled = enabled
        self.actions = actions
        self.justEdit = justEdit
    }

    public var body: some View {
        let copy = catalog.translate("Copy", context: "PresetName")
        let suggestedName = settings.saveNameCopySuffix ? "\(settings.saveName) - \(copy)" : settings.saveName
        // Tab::save_preset() with m_just_edit: SavePresetDialog is not shown, and its name is taken.
        let save = {
            if justEdit { actions.request(kind, .save(SettingsRequest.Save(save: PresetSave(name: suggestedName)))) } else { saving = true }
        }
        let warning = temperatureWarning
        HStack(alignment: .center, spacing: 0) {
            OrcaIconButton(
                .save,
                contentDescription: catalog.format(OrcaText(msgid: "Save current %s", args: [kind.tabTitle], translateArgs: true)),
                onClick: {
                    if kind == .filament {
                        // Tab::save_preset(): "Validate before opening any save-name UI for filament presets."
                        Task { @MainActor in
                            let warning = await actions.filamentTemperatureWarning()
                            if warning == nil { save() } else { temperatureWarning = warning }
                        }
                    } else {
                        save()
                    }
                },
                enabled: enabled
            )
            if settings.canDelete {
                OrcaIconButton(
                    .cross,
                    contentDescription: catalog.translate("Delete this preset"),
                    onClick: { actions.request(kind, .delete) },
                    // Tab::set_just_edit(): m_btn_delete_preset->Disable().
                    enabled: enabled && !justEdit
                )
            }
            if settings.dirty {
                OrcaIconButton(
                    .undo,
                    contentDescription: catalog.translate("Click to reset all settings to the last saved preset."),
                    onClick: { actions.request(kind, .reset(SettingsRequest.Reset(ids: []))) },
                    enabled: enabled
                )
            }
        }
        .temperatureSafetyDialog(warning: warning) { proceed, dontWarn in
            temperatureWarning = nil
            if dontWarn, let warning { actions.suppressFilamentTemperatureWarning(warning.preset) }
            if proceed { save() }
        }
        .savePresetDialog(
            isPresented: saving,
            kind: kind,
            suggestedName: suggestedName,
            checkName: { name in await actions.checkPresetName(kind, name) },
            onSave: { save in
                saving = false
                actions.request(kind, .save(SettingsRequest.Save(save: save)))
            },
            onDismiss: { saving = false },
            // Tab::save_preset() passes the tab's mode.
            developer: settings.mode == .develop
        )
    }
}

/// ParamsPanel's mode switch: which settings the tab shows.
public struct SettingsModeSwitch: View {
    private let kind: PresetKind
    private let settings: PresetSettings
    private let enabled: Bool
    private let actions: SettingsActions
    @Environment(\.orcaCatalog) private var catalog

    public init(kind: PresetKind, settings: PresetSettings, enabled: Bool, actions: SettingsActions) {
        self.kind = kind
        self.settings = settings
        self.enabled = enabled
        self.actions = actions
    }

    public var body: some View {
        OrcaModeSwitch(
            selection: settings.mode.switchPosition,
            // Every choice of the switch is sent, even one that looks like the mode
            // already shown: while a change is on its way the shown mode is the old
            // one, and a comparison with it would swallow the next choice.
            onSelect: { actions.request(kind, .setMode(SettingsRequest.SetMode(mode: settingsModeAt($0)))) },
            contentDescription: catalog.translate(["Simple settings", "Advanced settings", "Expert settings"][settings.mode.switchPosition]),
            enabled: enabled,
            developer: settings.mode == .develop
        )
    }
}

/// The tooltip dialog of a setting: its label, and its text once the engine gave it.
internal struct SettingTooltip: Hashable {
    var label: String
    var text: [OrcaText]?
    var url: String?
    var note: String?

    init(label: String, text: [OrcaText]?, url: String? = nil, note: String? = nil) {
        self.label = label
        self.text = text
        self.url = url
        self.note = note
    }
}

/// The open dialog of compatible presets: which setting, and what it holds.
internal struct CompatibleChoice: Hashable {
    var key: String
    var selected: [String]

    init(key: String, selected: [String]) {
        self.key = key
        self.selected = selected
    }
}
