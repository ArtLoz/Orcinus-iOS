// Port of :feature:settings PresetSettingsScreen.kt of the Android version.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import Observation
import SwiftUI

/// What the settings page of one preset kind shows.
public struct PresetSettingsUiState: Hashable, Sendable {
    public var kind: PresetKind
    /// Null until the engine reported the presets.
    public var presets: Presets?
    /// The preset can be chosen and edited: the plate is not busy.
    public var enabled: Bool
    public var tab: SettingsTabState
    /// A preset choice that waits for what happens to the unsaved changes.
    public var presetChange: PendingPresetChange?

    public init(
        kind: PresetKind,
        presets: Presets? = nil,
        enabled: Bool = false,
        tab: SettingsTabState = SettingsTabState(kind: .print),
        presetChange: PendingPresetChange? = nil
    ) {
        self.kind = kind
        self.presets = presets
        self.enabled = enabled
        self.tab = tab
        self.presetChange = presetChange
    }
}

@MainActor
@Observable
public final class PresetSettingsViewModel {
    private let kind: PresetKind
    private let selectPreset: SelectPresetUseCase
    private let settingsTabs: PresetSettingsTabs
    /// Kotlin's `setBedShape`, which names the function below too.
    private let setBedShapeUseCase: SetBedShapeUseCase
    /// The app configuration, whose imex_pre_slice_warnings the printer tab's check box shows and sets.
    private let preferences: AppPreferences?
    @ObservationIgnored private let plate: StateFlow<PlateState>
    @ObservationIgnored private let viewModelScope = AppScope()

    /// iOS: Kotlin's `plate.map { it.toUiState(kind) }.stateIn(…)`, which the
    /// screen collects, kept current here for the view model's life.
    public private(set) var state: PresetSettingsUiState

    public init(
        kind: PresetKind,
        observePlate: ObservePlateUseCase,
        selectPreset: SelectPresetUseCase,
        settingsTabs: PresetSettingsTabs,
        setBedShape: SetBedShapeUseCase,
        bedShapeFiles: BedShapeFilesUseCase? = nil,
        /// The app configuration, whose imex_pre_slice_warnings the printer tab's check box shows and sets.
        preferences: AppPreferences? = nil
    ) {
        self.kind = kind
        self.selectPreset = selectPreset
        self.settingsTabs = settingsTabs
        setBedShapeUseCase = setBedShape
        self.preferences = preferences
        let plate = observePlate()
        self.plate = plate
        state = plate.value.toUiState(kind)
        bedFiles = bedShapeFiles.map { use in
            BedShapeFileActions(
                loadShape: { await use.loadShape($0) },
                keep: { await use.keep($0, $1) },
                preview: { await use.preview($0) },
                exists: { use.exists($0) }
            )
        } ?? BedShapeFileActions.none
        viewModelScope.launch { @MainActor [weak self] in
            for await next in plate.changes(of: { $0.toUiState(kind) }) { self?.state = next }
        }
        // The page is the first to open this tab; the engine describes it once,
        // and the plate keeps it for the next time the page opens.
        if state.tab.settings == nil {
            settingsTabs.request(kind, .describe)
        }
    }

    // ParamsDialog closing: Sidebar::finish_param_edit().
    // iOS: onCleared(), which follows the cancellation of viewModelScope.
    deinit {
        viewModelScope.cancelAll()
        if kind == .filament { selectPreset.finishFilamentEdit() }
    }

    public func choose(_ choice: PresetChoice) { selectPreset(choice) }

    @ObservationIgnored private var editedPreset: String?

    /// Plater::priv::on_modify_filament(): the tab selects [preset] of
    /// EditFilamentPresetDialog, and once more when the printer does not suit
    /// it, as a filament of unsaved changes left behind makes the selection go
    /// to another one (Tab::select_preset()).
    public func editPreset(_ preset: String) {
        if editedPreset == preset { return }
        editedPreset = preset
        let choice = PresetChoice.filament(PresetChoice.Filament(preset: ProfileId(preset)))
        selectPreset(choice)
        viewModelScope.launch { @MainActor [plate, selectPreset] in
            guard let settled = try? await plate.first(where: { !$0.changingPresets && $0.presetChange == nil }) else { return }
            // The tab lists an incompatible preset only while it is selected.
            guard let filaments = settled.presets?.tabFilaments else { return }
            if !filaments.contains(where: { $0.name == preset }) { selectPreset(choice) }
        }
    }

    public func filamentTemperatureWarning() async -> FilamentTemperatureWarning? { await settingsTabs.filamentTemperatureWarning() }

    public func suppressFilamentTemperatureWarning(_ preset: String) {
        viewModelScope.launch { @MainActor [settingsTabs] in await settingsTabs.suppressFilamentTemperatureWarning(preset) }
    }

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

    /// Search::OptionsSearcher: every setting the preset tabs show.
    public func searchCatalog() async -> SearchCatalogOutcome { await settingsTabs.searchCatalog() }

    /// EditGCodeDialog: the G-code of a setting with the placeholders, and what a placeholder is.
    public func gcodePlaceholders(_ kind: PresetKind, _ key: String) async -> GcodePlaceholdersOutcome {
        await settingsTabs.gcodePlaceholders(kind, key)
    }

    public func gcodePlaceholder(_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo { await settingsTabs.gcodePlaceholder(key, presets) }

    /// BedShapeDialog: the printable area of the edited printer, and the shape it is set to.
    public func bedShape() async -> BedShapeOutcome { await settingsTabs.bedShape() }

    /// Tab::m_extruder_sync's button: what its dialog offers.
    public func extruderSync(_ kind: PresetKind) async -> ExtruderSyncOutcome { await settingsTabs.extruderSync(kind) }

    public func setBedShape(_ shape: BedShape) async { await setBedShapeUseCase(shape) }

    /// TabPrinter's "Pre-slice warnings": on unless the app configuration says "false".
    public func imexPreSliceWarnings() -> Bool { preferences?.values.value[AppConfigKeys.imexPreSliceWarnings] != "false" }

    public func setImexPreSliceWarnings(_ enabled: Bool) {
        guard let preferences else { return }
        viewModelScope.launch { await preferences.set(AppConfigKeys.imexPreSliceWarnings, enabled ? "true" : "false") }
    }

    /// BedShapeDialog's files and drawing.
    public let bedFiles: BedShapeFileActions

    // STOP_TIMEOUT_MILLIS kept Kotlin's state through configuration changes
    // (WhileSubscribed); the state here is collected for the view model's life.
}

extension PlateState {
    fileprivate func toUiState(_ kind: PresetKind) -> PresetSettingsUiState {
        PresetSettingsUiState(
            kind: kind,
            presets: presets,
            enabled: profiles != nil && !busy,
            tab: settingsTabs[kind] ?? SettingsTabState(kind: kind),
            presetChange: presetChange
        )
    }
}

/// The settings of one preset kind, as OrcaSlicer shows them in the dialog its
/// sidebar opens (ParamsDialog with the filament or the printer tab): the preset
/// of the plate, the buttons that save, delete or undo it, and the pages of the
/// tab.
public struct PresetSettingsRoute: View {
    private let viewModel: PresetSettingsViewModel
    private let onBack: () -> Void
    private let onOpenTab: (SearchOption) -> Void
    private let openOption: String?
    private let openPage: String?
    /// EditFilamentPresetDialog's preset, which the tab edits alone (Tab::set_just_edit()).
    private let editedPreset: String?

    public init(
        viewModel: PresetSettingsViewModel,
        onBack: @escaping () -> Void,
        onOpenTab: @escaping (SearchOption) -> Void = { _ in },
        openOption: String? = nil,
        openPage: String? = nil,
        /// EditFilamentPresetDialog's preset, which the tab edits alone (Tab::set_just_edit()).
        editedPreset: String? = nil
    ) {
        self.viewModel = viewModel
        self.onBack = onBack
        self.onOpenTab = onOpenTab
        self.openOption = openOption
        self.openPage = openPage
        self.editedPreset = editedPreset
    }

    public var body: some View {
        let viewModel = self.viewModel
        PresetSettingsScreen(
            state: viewModel.state,
            onChoose: { viewModel.choose($0) },
            onBack: onBack,
            actions: SettingsActions(
                request: { viewModel.requestSettings($0, $1) },
                answer: { viewModel.answerSettingsQuestion($0, $1) },
                dismissNotice: { viewModel.dismissSettingsNotice($0) },
                tooltip: { await viewModel.settingTooltip($0, $1) },
                checkPresetName: { await viewModel.checkPresetName($0, $1) },
                compatibleChoices: { await viewModel.compatiblePresetChoices($0, $1) },
                bedShape: { await viewModel.bedShape() },
                setBedShape: { await viewModel.setBedShape($0) },
                bedShapeFiles: viewModel.bedFiles,
                gcodePlaceholders: { await viewModel.gcodePlaceholders($0, $1) },
                gcodePlaceholder: { await viewModel.gcodePlaceholder($0, $1) },
                filamentTemperatureWarning: { await viewModel.filamentTemperatureWarning() },
                suppressFilamentTemperatureWarning: { viewModel.suppressFilamentTemperatureWarning($0) },
                imexPreSliceWarnings: { viewModel.imexPreSliceWarnings() },
                setImexPreSliceWarnings: { viewModel.setImexPreSliceWarnings($0) },
                extruderSync: { await viewModel.extruderSync($0) }
            ),
            presetChange: PresetChangeActions(
                resolve: { viewModel.resolvePresetChange($0, $1) },
                save: { viewModel.savePresetChange($0, $1) },
                cancel: { viewModel.cancelPresetChange() }
            ),
            onOpenTab: onOpenTab,
            openOption: openOption,
            openPage: openPage,
            justEdit: editedPreset != nil,
            searchCatalog: { await viewModel.searchCatalog() }
        )
        // LaunchedEffect(editedPreset)
        .onChange(of: editedPreset, initial: true) {
            if let editedPreset { viewModel.editPreset(editedPreset) }
        }
    }
}

/// iOS: a page of the app's navigation stack, with iOS's navigation bar in the
/// tab bar's colours for OrcaPageTopBar, as the app's pages have it, and the
/// search button at its end. The bar's back button is iOS's own, whose gesture
/// closes the page, except on the filament tab: there the back button is the
/// page's own (BackHandler), which runs the Temperature Safety Check before
/// the page closes, and the edge swipe that pops a page is off, as it would
/// leave without the check.
struct PresetSettingsScreen: View {
    let state: PresetSettingsUiState
    let onChoose: (PresetChoice) -> Void
    let onBack: () -> Void
    let actions: SettingsActions
    let presetChange: PresetChangeActions
    /// A setting the search found on another tab opens that tab.
    let onOpenTab: (SearchOption) -> Void
    /// The setting the search found before the page opened, and its page.
    let openOption: String?
    let openPage: String?
    /// Tab::set_just_edit(): the preset list and Delete are off, and Save keeps the preset's name.
    let justEdit: Bool
    let searchCatalog: @MainActor () async -> SearchCatalogOutcome
    @State private var choosingPreset = false
    // TabPresetComboBox, which its list drops down from on a large window.
    @State private var presetAnchor = rememberOrcaPickerAnchor()
    // The search button, which Search::SearchDialog pops up under.
    @State private var searchAnchor = rememberOrcaPickerAnchor()
    @State private var searching = false
    // ParamsDialog closing: the Temperature Safety Check of a filament's
    // changes, whose "Back" keeps the page open.
    @State private var leavingWarning: FilamentTemperatureWarning?
    // rememberSettingsTab(state.tab, actions, enabled)
    @State private var tab = SettingsTabUi()
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        state: PresetSettingsUiState,
        onChoose: @escaping (PresetChoice) -> Void,
        onBack: @escaping () -> Void,
        actions: SettingsActions,
        presetChange: PresetChangeActions,
        onOpenTab: @escaping (SearchOption) -> Void = { _ in },
        openOption: String? = nil,
        openPage: String? = nil,
        justEdit: Bool = false,
        searchCatalog: @escaping @MainActor () async -> SearchCatalogOutcome = { .failure(SearchCatalogOutcome.Failure(message: "")) }
    ) {
        self.state = state
        self.onChoose = onChoose
        self.onBack = onBack
        self.actions = actions
        self.presetChange = presetChange
        self.onOpenTab = onOpenTab
        self.openOption = openOption
        self.openPage = openPage
        self.justEdit = justEdit
        self.searchCatalog = searchCatalog
    }

    var body: some View {
        let colors = theme.colors
        let leave: () -> Void = {
            if state.kind == .filament {
                Task { @MainActor in
                    let warning = await actions.filamentTemperatureWarning()
                    if warning == nil { onBack() } else { leavingWarning = warning }
                }
            } else {
                onBack()
            }
        }
        let warning = leavingWarning
        let presets = state.presets
        // TabPresetComboBox: the tab names the preset it edits, which for a
        // filament is the one of the slot it was opened on, not always the first.
        let tabItems = presets?.items(state.kind)
        let enabled = state.enabled && presets != nil
        // A large window lists the pages beside the page, as the desktop tab does;
        // a smaller one keeps them as tabs over it.
        let panes = layout == .expanded
        VStack(spacing: 0) {
            if panes {
                OrcaListDetailPanes {
                    SettingsPageList(ui: tab)
                } content: {
                    page(tabItems: tabItems, enabled: enabled, panes: panes)
                }
            } else {
                page(tabItems: tabItems, enabled: enabled, panes: panes)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.window)
        .settingsTabDialogs(tab)
        .rememberSettingsTab(tab, state: state.tab, actions: actions, enabled: enabled)
        .navigationTitle(catalog.translate(state.kind.tabTitle))
        .navigationBarTitleDisplayMode(.inline)
        // BackHandler(enabled = state.kind == PresetKind.FILAMENT, onBack = leave)
        .navigationBarBackButtonHidden(state.kind == .filament)
        .toolbar {
            if state.kind == .filament {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: leave) {
                        Image(systemName: "chevron.backward")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel(SettingsStrings.settingsBack)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                // The search of the desktop app's sidebar, which finds a setting on
                // any of the tabs (Search::SearchDialog).
                OrcaIconButton(
                    .search,
                    contentDescription: CoreUIStrings.settingsSearch,
                    onClick: { searching = true },
                    enabled: enabled,
                    tint: colors.onTabBar
                )
                .orcaPickerAnchor(searchAnchor)
            }
        }
        .toolbarBackground(colors.tabBar, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        // The setting the search found on another tab, which opened this page.
        .onChange(of: openOption, initial: true) {
            guard let openOption else { return }
            tab.highlighted = openOption
            actions.request(state.kind, .selectPage(SettingsRequest.SelectPage(page: openPage ?? "")))
        }
        .temperatureSafetyDialog(warning: warning) { proceed, dontWarn in
            leavingWarning = nil
            if dontWarn, let warning { actions.suppressFilamentTemperatureWarning(warning.preset) }
            if proceed { onBack() }
        }
        .settingsSearchSheet(
            isPresented: searching,
            mode: state.tab.settings?.mode ?? .simple,
            loadCatalog: searchCatalog,
            onChoose: { option in
                searching = false
                // Tab::activate_option(): the setting's own tab and page open.
                if option.kind == state.kind {
                    tab.highlighted = option.id
                    actions.request(state.kind, .selectPage(SettingsRequest.SelectPage(page: option.page.first?.msgid ?? "")))
                } else {
                    onOpenTab(option)
                }
            },
            onDismiss: { searching = false },
            kind: state.kind,
            anchor: searchAnchor
        )
        .presetListSheet(
            isPresented: choosingPreset && presets != nil,
            title: catalog.translate(state.kind.tabTitle),
            items: tabItems ?? [],
            onDismiss: { choosingPreset = false },
            onChoose: { item in
                choosingPreset = false
                onChoose(state.kind.choiceOf(item))
            },
            anchor: presetAnchor
        )
        .presetChangeDialog(change: state.presetChange, presets: presets, actions: presetChange, settings: actions)
    }

    /// The preset of the tab, its buttons and mode switch, then the page.
    ///
    /// iOS: Kotlin's LazyColumn and its state: a lazy stack in a scroll view,
    /// whose rows are the preset's row and those of settingsTabItems, taken one
    /// by one, so that the index Kotlin scrolls to names the row it scrolls to.
    private func page(tabItems: [PresetListItem]?, enabled: Bool, panes: Bool) -> some View {
        // ParamsDialog keeps the label and the field of a line close together:
        // the rows stay at most as wide as a settings page needs.
        OrcaCentredContent(OrcaPageWidth.settings) { padding in
            Group(subviews: rows(tabItems: tabItems, enabled: enabled, panes: panes)) { rows in
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(rows) { row in row }
                        }
                        .padding(padding)
                    }
                    // Tab::activate_option(): the tab scrolls to the setting the search found
                    // once its page is shown, and marks it there.
                    .task(id: HighlightedRow(option: tab.highlighted, page: tab.page?.title, panes: panes)) {
                        guard let id = tab.highlighted else { return }
                        guard let index = tab.indexOf(id, leading: 1, pageTabs: !panes), rows.indices.contains(index) else { return }
                        withAnimation { proxy.scrollTo(rows[index].id, anchor: .top) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rows(tabItems: [PresetListItem]?, enabled: Bool, panes: Bool) -> some View {
        let colors = theme.colors
        OrcaSidebarSection {
            HStack(alignment: .center, spacing: 0) {
                OrcaComboField(tabItems?.selectedLabel() ?? "", enabled: enabled && !justEdit, onClick: { choosingPreset = true })
                    .orcaPickerAnchor(presetAnchor)
                if let settings = state.tab.settings {
                    SettingsPresetButtons(kind: state.kind, settings: settings, enabled: enabled, actions: actions, justEdit: justEdit)
                }
            }
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Settings"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let settings = state.tab.settings {
                    SettingsModeSwitch(kind: state.kind, settings: settings, enabled: enabled, actions: actions)
                }
            }
            .padding(.top, 8)
        }
        .id("preset")

        settingsTabItems(tab, pageTabs: !panes)
    }
}

/// What the scroll to the setting the search found follows: the setting, the page shown and the layout.
private struct HighlightedRow: Equatable {
    let option: String?
    let page: String?
    let panes: Bool
}

extension Presets {
    /// TabPresetComboBox::update() of the tab: the presets by their own names, every nozzle of a printer model too.
    fileprivate func items(_ kind: PresetKind) -> [PresetListItem] {
        switch kind {
        case .filament: tabFilaments
        case .printer: tabPrinters
        // The settings of an object and of the plate override the process preset.
        default: processes
        }
    }
}

extension PresetKind {
    fileprivate func choiceOf(_ item: PresetListItem) -> PresetChoice {
        switch self {
        case .filament: .filament(PresetChoice.Filament(preset: ProfileId(item.name)))
        case .printer: .printer(PresetChoice.Printer(preset: ProfileId(item.name)))
        default: .process(PresetChoice.Process(preset: ProfileId(item.name)))
        }
    }
}

extension [PresetListItem] {
    /// The label the combo box shows for its selected entry.
    fileprivate func selectedLabel() -> String { first(where: \.selected)?.label ?? "" }
}
