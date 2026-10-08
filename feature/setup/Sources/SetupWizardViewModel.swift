// Port of :feature:setup SetupWizardViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation

/// Where the Setup Wizard opens, as GUI_App::run_wizard() starts it.
public enum SetupStart: Hashable, Sendable, CaseIterable, Codable {
    /// No printer is set up yet: closing the wizard installs OrcaSlicer's default printer.
    case firstRun

    /// Help's "Setup Wizard" (GUI_App::ShowUserGuide()): the whole guide again.
    case guide

    /// "Select/Remove printers (system presets)" (guide/24): the printers
    /// alone, which its Confirm installs at once.
    case printers

    /// "Add/Remove filaments": the filaments for the installed printers.
    case filaments
}

/// The guide's pages: the printers (21, or 24 alone), the filaments (22, or 23
/// alone), and the whole guide's Stealth Mode page (4orca) after them. The
/// Proprietary Plugins page that follows it (5) installs BambuLab's network
/// plug-in, which the app has not, so the Stealth Mode page finishes the guide.
enum SetupPage: Hashable, Sendable, CaseIterable { case printers, filaments, stealth }

enum SetupNotice: Hashable, Sendable, CaseIterable {
    /// "At least one printer must be selected."
    case noPrinter

    /// "At least one filament must be selected." with the offer of the default filaments.
    case noFilament
}

struct FilamentPageState: Hashable, Sendable {
    var loading: Bool
    /// The printer models the page offers filaments for.
    var models: [SetupPrinterModel]
    var lines: [FilamentLine]
    var checked: Set<Int>
    /// Indices of the models whose filaments are shown.
    var machines: Set<Int>
    var types: [String]
    var checkedTypes: Set<String>
    var vendors: [String]
    var checkedVendors: Set<String>
    var search: String
    var filter: FilamentFilter

    init(
        loading: Bool = true,
        models: [SetupPrinterModel] = [],
        lines: [FilamentLine] = [],
        checked: Set<Int> = [],
        machines: Set<Int> = [],
        types: [String] = [],
        checkedTypes: Set<String> = [],
        vendors: [String] = [],
        checkedVendors: Set<String> = [],
        search: String = "",
        filter: FilamentFilter = .all
    ) {
        self.loading = loading
        self.models = models
        self.lines = lines
        self.checked = checked
        self.machines = machines
        self.types = types
        self.checkedTypes = checkedTypes
        self.vendors = vendors
        self.checkedVendors = checkedVendors
        self.search = search
        self.filter = filter
    }

    /// The lines the machine, type, and vendor filters show.
    var shownLines: [Int] {
        lines.indices.filter { FilamentPage.shown(lines[$0], machines: machines, types: checkedTypes, vendors: checkedVendors) }
    }

    /// The shown lines the filter bar keeps.
    var listedLines: [Int] {
        shownLines.filter { FilamentPage.kept(lines[$0], checked: checked.contains($0), search: search, filter: filter) }
    }
}

struct SetupUiState: Hashable, Sendable {
    var start: SetupStart
    var page: SetupPage
    var loadingPrinters: Bool
    /// Every printer model, in the printer page's order.
    var printers: [SetupPrinterModel]
    /// Ids of the chosen printer models.
    var chosen: Set<String>
    var keyword: String
    var filaments: FilamentPageState
    var notice: SetupNotice?
    /// The Stealth Mode page's "Enable Stealth Mode.", which starts unticked as guide/4orca's does.
    var stealthMode: Bool
    /// The engine installs the choice.
    var applying: Bool
    var error: String?
    /// The wizard has done its work and closes.
    var finished: Bool
    /// The printer page's "Create" (user_guide_create_printer): the wizard closes for CreatePrinterPresetDialog.
    var creatingPrinter: Bool

    /// A nil `page` is Kotlin's default, which depends on `start`: the
    /// filament page of FILAMENTS, the printer page otherwise.
    init(
        start: SetupStart,
        page: SetupPage? = nil,
        loadingPrinters: Bool = true,
        printers: [SetupPrinterModel] = [],
        chosen: Set<String> = [],
        keyword: String = "",
        filaments: FilamentPageState = FilamentPageState(),
        notice: SetupNotice? = nil,
        stealthMode: Bool = false,
        applying: Bool = false,
        error: String? = nil,
        finished: Bool = false,
        creatingPrinter: Bool = false
    ) {
        self.start = start
        self.page = page ?? (start == .filaments ? .filaments : .printers)
        self.loadingPrinters = loadingPrinters
        self.printers = printers
        self.chosen = chosen
        self.keyword = keyword
        self.filaments = filaments
        self.notice = notice
        self.stealthMode = stealthMode
        self.applying = applying
        self.error = error
        self.finished = finished
        self.creatingPrinter = creatingPrinter
    }

    var vendors: [PrinterVendor] { PrinterPage.vendors(printers, keyword) }

    /// The whole guide, whose filament page goes on to the Stealth Mode page.
    var wholeGuide: Bool { start == .firstRun || start == .guide }
}

/// OrcaSlicer's Setup Wizard (GuideFrame) with its printer and filament pages.
/// Finish installs the chosen printers and filaments and selects a printer;
/// closing the wizard on first run installs OrcaSlicer's default printer.
@MainActor
@Observable
public final class SetupWizardViewModel {
    private let getSetupPrinters: GetSetupPrintersUseCase
    private let getSetupFilaments: GetSetupFilamentsUseCase
    private let applySetup: ApplySetupUseCase
    private let customFilaments: CustomFilamentsUseCase
    /// GuideFrame::SaveProfile()'s app_config->set_bool("stealth_mode", ...).
    private let saveStealthMode: (Bool) -> Void

    private let viewModelScope = AppScope()

    /// Kotlin's mutableState and the state the screen collects from it: the
    /// screen observes it, and the view model reads and updates it on the
    /// main actor, where viewModelScope runs.
    private(set) var state: SetupUiState

    public init(
        start: SetupStart,
        getSetupPrinters: GetSetupPrintersUseCase,
        getSetupFilaments: GetSetupFilamentsUseCase,
        applySetup: ApplySetupUseCase,
        customFilaments: CustomFilamentsUseCase,
        saveStealthMode: @escaping (Bool) -> Void = { _ in }
    ) {
        self.getSetupPrinters = getSetupPrinters
        self.getSetupFilaments = getSetupFilaments
        self.applySetup = applySetup
        self.customFilaments = customFilaments
        self.saveStealthMode = saveStealthMode
        state = SetupUiState(start: start)
        viewModelScope.launch { @MainActor [weak self] in
            let outcome = await getSetupPrinters()
            guard let self, !Task.isCancelled else { return }
            switch outcome {
            case .failure(let failure):
                update {
                    $0.loadingPrinters = false
                    $0.error = failure.message
                }
            case .success(let success):
                let sorted = PrinterPage.sorted(success.models)
                update {
                    $0.loadingPrinters = false
                    $0.printers = sorted
                    $0.chosen = PrinterPage.installed(sorted)
                }
                if start == .filaments { loadFilaments() }
            }
        }
        // Kotlin's second init { }, after the dialogs' state.
        viewModelScope.launch { @MainActor [weak self] in await self?.loadCustomFilaments() }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// The "Custom Filaments" of the wizard's filament page: the filaments of the
    /// user's own, which CreateFilamentPresetDialog adds to and
    /// EditFilamentPresetDialog changes.
    private(set) var custom: [CustomFilament] = []

    /// The question the creation or the deletion waits for an answer to.
    private(set) var filamentQuestion: SettingsDialog? = nil

    /// Whether CreateFilamentPresetDialog is open. Upstream runs it modally and
    /// ends it only once the filament is made, so an answer that refuses a
    /// question comes back to the pages the user has filled in.
    private(set) var creatingFilament = false

    func openCreateFilament() {
        creatingFilament = true
    }

    func closeCreateFilament() {
        creatingFilament = false
        filamentQuestion = nil
        pendingCreation = nil
        answers = [:]
    }

    private(set) var filamentProblem: String? = nil

    private func loadCustomFilaments() async {
        let outcome = await customFilaments.filaments()
        if Task.isCancelled { return }
        custom = if case .success(let success) = outcome { success.filaments } else { [] }
    }

    func filamentOptions(_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome {
        await customFilaments.options(type, baseFilament)
    }

    func filamentPresets(_ filamentId: String) async -> FilamentPresetsOutcome { await customFilaments.presets(filamentId) }

    /// EditFilamentPresetDialog: the filament it is open on, null while it is closed.
    private(set) var editingFilament: String? = nil

    /// The changes made to the presets it lists, which it asks for again after each.
    private(set) var filamentPresetsRevision = 0

    /// CreatePresetForPrinterDialog, which its "+ Add Preset" opens.
    private(set) var addingFilamentPreset = false

    func editFilament(_ filamentId: String) {
        editingFilament = filamentId
    }

    func closeEditFilament() {
        editingFilament = nil
        addingFilamentPreset = false
    }

    func openAddFilamentPreset() {
        addingFilamentPreset = true
    }

    func closeAddFilamentPreset() {
        addingFilamentPreset = false
    }

    func filamentPresetSources(_ filamentId: String) async -> FilamentPresetsOutcome { await customFilaments.presetSources(filamentId) }

    /// CreatePresetForPrinterDialog's OK.
    func addFilamentPreset(_ printer: String, _ preset: String) {
        guard let filamentId = editingFilament else { return }
        pendingAddition = FilamentPresetAddition(filamentId: filamentId, printer: printer, preset: preset)
        answers = [:]
        runCreation()
    }

    /// EditFilamentPresetDialog's "Delete": the whole filament.
    func deleteFilament() {
        guard let filamentId = editingFilament else { return }
        pendingFilamentDeletion = filamentId
        answers = [:]
        runCreation()
    }

    /// The Create button of the dialog, and the answers the user has given it.
    func createFilament(_ request: CreateFilamentRequest) {
        pendingCreation = request
        answers = [:]
        runCreation()
    }

    /// The Delete button of a preset row.
    func deleteFilamentPreset(_ preset: String) {
        pendingDeletion = preset
        answers = [:]
        runCreation()
    }

    /// The question's Yes or No: the request runs again with the answer.
    func answerFilamentQuestion(_ yes: Bool) {
        guard let question = filamentQuestion else { return }
        filamentQuestion = nil
        answers = answers.merging([question.id: yes])
        runCreation()
    }

    func dismissFilamentQuestion() {
        filamentQuestion = nil
        clearPending()
    }

    func dismissFilamentProblem() {
        filamentProblem = nil
    }

    /// CreatePresetSuccessfulDialog, which follows the dialog once the filament is made (on_create_filament).
    private(set) var filamentCreated = false

    func dismissFilamentCreated() {
        filamentCreated = false
    }

    @ObservationIgnored private var pendingCreation: CreateFilamentRequest? = nil
    @ObservationIgnored private var pendingDeletion: String? = nil
    @ObservationIgnored private var pendingAddition: FilamentPresetAddition? = nil
    @ObservationIgnored private var pendingFilamentDeletion: String? = nil
    @ObservationIgnored private var answers: LinkedHashMap<String, Bool> = [:]

    private func clearPending() {
        pendingCreation = nil
        pendingDeletion = nil
        pendingAddition = nil
        pendingFilamentDeletion = nil
    }

    private func runCreation() {
        let request = pendingCreation
        let deletion = pendingDeletion
        let addition = pendingAddition
        let filamentDeletion = pendingFilamentDeletion
        // Kotlin's launch on Dispatchers.Main.immediate reads them at once.
        let answers = self.answers
        let customFilaments = self.customFilaments
        viewModelScope.launch { @MainActor [weak self] in
            let outcome: PresetCreationOutcome
            if let request {
                outcome = await customFilaments.create(request, answers)
            } else if let deletion {
                outcome = await customFilaments.deletePreset(deletion, answers)
            } else if let addition {
                outcome = await customFilaments.addPreset(addition.filamentId, addition.printer, addition.preset, answers)
            } else if let filamentDeletion {
                outcome = await customFilaments.deleteFilament(filamentDeletion, answers)
            } else {
                return
            }
            guard let self, !Task.isCancelled else { return }
            switch outcome {
            case .question(let question):
                filamentQuestion = question.question
            case .failure(let failure):
                filamentProblem = failure.message
                clearPending()
            case .success(let success):
                if request != nil { filamentCreated = true }
                clearPending()
                creatingFilament = false
                // A No to the dialog's question changed nothing, and the dialog stays.
                if !success.name.isEmpty {
                    if addition != nil { addingFilamentPreset = false }
                    if filamentDeletion != nil { closeEditFilament() }
                }
                filamentPresetsRevision += 1
                await loadCustomFilaments()
                if Task.isCancelled { return }
                // The wizard's filament list follows the presets it made.
                if !state.filaments.lines.isEmpty { loadFilaments() }
            }
        }
    }

    func setKeyword(_ keyword: String) { update { $0.keyword = keyword } }

    func toggleModel(_ id: String) {
        update { $0.chosen = $0.chosen.contains(id) ? $0.chosen.subtracting([id]) : $0.chosen.union([id]) }
    }

    func toggleVendor(_ vendor: PrinterVendor) { update { $0.chosen = PrinterPage.toggleVendor($0.chosen, vendor.models) } }

    /// GotoFilamentPage() of the printer page; on the whole guide's filament
    /// page GotoNetPluginPage(), which takes its filaments
    /// (ResponseFilamentResult()) and goes on to the Stealth Mode page.
    func next() {
        let state = self.state
        switch state.page {
        case .printers:
            if state.chosen.isEmpty {
                update { $0.notice = .noPrinter }
                return
            }
            update { $0.page = .filaments }
            loadFilaments()
        case .filaments:
            if state.filaments.loading { return }
            if state.filaments.checked.isEmpty {
                update { $0.notice = .noFilament }
                return
            }
            update { $0.page = .stealth }
        case .stealth:
            break
        }
    }

    /// The Stealth Mode page's check box (SendStealthModeCheck()).
    func setStealthMode(_ enabled: Bool) { update { $0.stealthMode = enabled } }

    /// ConfirmSelect() of the printers-only page: the chosen printers are
    /// installed at once, their default materials selected among the installed
    /// filaments (save_userguide_models), as Finish installs them.
    func confirm() {
        let state = self.state
        if state.applying || state.loadingPrinters { return }
        if state.chosen.isEmpty {
            update { $0.notice = .noPrinter }
            return
        }
        let models = state.printers.filter { state.chosen.contains($0.id) }.map(\.id)
        let getSetupFilaments = self.getSetupFilaments
        let applySetup = self.applySetup
        apply {
            switch await getSetupFilaments(models) {
            case .failure(let outcome): PresetsOutcome.failure(PresetsOutcome.Failure(message: outcome.message))
            case .success(let outcome): await applySetup(models, outcome.filaments.filter(\.selected).map(\.name))
            }
        }
    }

    /// CreateNewPrinter(): the wizard closes, and CreatePrinterPresetDialog opens (user_guide_create_printer).
    func createPrinter() {
        if state.applying { return }
        update {
            $0.creatingPrinter = true
            $0.finished = true
        }
    }

    private func loadFilaments() {
        let state = self.state
        let models = state.printers.filter { state.chosen.contains($0.id) }
        update { $0.filaments = FilamentPageState(loading: true, models: models) }
        let getSetupFilaments = self.getSetupFilaments
        viewModelScope.launch { @MainActor [weak self] in
            let outcome = await getSetupFilaments(models.map(\.id))
            guard let self, !Task.isCancelled else { return }
            update { current in
                if current.filaments.models != models { return }
                switch outcome {
                case .failure(let failure):
                    current.filaments.loading = false
                    current.error = failure.message
                case .success(let success):
                    let lines = FilamentPage.lines(success.filaments)
                    let types = FilamentPage.types(lines)
                    let vendors = FilamentPage.vendors(lines)
                    let checked = FilamentPage.checked(success.filaments, lines)
                    current.filaments = FilamentPageState(
                        loading: false,
                        models: models,
                        lines: lines,
                        // SortUI(): without a selected filament, the defaults of the printers.
                        checked: checked.isEmpty ? FilamentPage.defaults(lines, models) : checked,
                        machines: Set(models.indices),
                        types: types,
                        checkedTypes: Set(types),
                        vendors: vendors,
                        checkedVendors: Set(vendors)
                    )
                }
            }
        }
    }

    func toggleLine(_ index: Int) {
        updateFilaments { $0.checked = $0.checked.contains(index) ? $0.checked.subtracting([index]) : $0.checked.union([index]) }
    }

    func toggleMachine(_ index: Int) { updateFilaments { $0.machines = $0.machines.toggled(index) } }

    /// ChooseAllMachine(): all printers, or none when all are shown.
    func toggleAllMachines() {
        updateFilaments { page in
            page.machines = page.machines.count == page.models.count ? [] : Set(page.models.indices)
        }
    }

    func toggleType(_ type: String) { updateFilaments { $0.checkedTypes = $0.checkedTypes.toggled(type) } }

    func toggleAllTypes() {
        updateFilaments { page in
            page.checkedTypes = page.checkedTypes.count == page.types.count ? [] : Set(page.types)
        }
    }

    func toggleFilamentVendor(_ vendor: String) { updateFilaments { $0.checkedVendors = $0.checkedVendors.toggled(vendor) } }

    func toggleAllFilamentVendors() {
        updateFilaments { page in
            page.checkedVendors = page.checkedVendors.count == page.vendors.count ? [] : Set(page.vendors)
        }
    }

    func setSearch(_ search: String) {
        updateFilaments {
            $0.search = search
            $0.filter = .all
        }
    }

    func setFilter(_ filter: FilamentFilter) { updateFilaments { $0.filter = filter } }

    /// SelectAllFilament(): the listed lines are checked or cleared.
    func checkListed(_ checked: Bool) {
        updateFilaments { page in
            let listed = Set(page.listedLines)
            page.checked = checked ? page.checked.union(listed) : page.checked.subtracting(listed)
        }
    }

    /// ChooseDefaultFilament()
    func useDefaultFilaments() {
        updateFilaments { $0.checked = FilamentPage.defaults($0.lines, $0.models) }
        dismissNotice()
    }

    func dismissNotice() { update { $0.notice = nil } }

    func dismissError() { update { $0.error = nil } }

    /// FinishGuide(): of the filament page alone, or of the Stealth Mode page,
    /// whose choice the app configuration takes first (GuideFrame::SaveProfile()).
    func finish() {
        let state = self.state
        if state.applying || state.filaments.loading { return }
        if state.filaments.checked.isEmpty {
            update { $0.notice = .noFilament }
            return
        }
        if state.page == .stealth { saveStealthMode(state.stealthMode) }
        let models = state.filaments.models.map(\.id)
        let filaments = FilamentPage.presets(state.filaments.lines, state.filaments.checked)
        let applySetup = self.applySetup
        apply { await applySetup(models, filaments) }
    }

    /// Back: the Stealth Mode page returns to the filament page, and that one to
    /// the printer page; otherwise the wizard closes, and on first run
    /// OrcaSlicer's default printer is installed.
    func back() {
        let state = self.state
        if state.applying {
            return
        } else if state.page == .stealth {
            update {
                $0.page = .filaments
                $0.notice = nil
            }
        } else if state.page == .filaments && state.start != .filaments {
            update {
                $0.page = .printers
                $0.notice = nil
            }
        } else if state.start == .firstRun {
            let applySetup = self.applySetup
            apply { await applySetup.defaults() }
        } else {
            update { $0.finished = true }
        }
    }

    private func apply(_ change: @escaping @Sendable () async -> PresetsOutcome?) {
        update {
            $0.applying = true
            $0.error = nil
        }
        viewModelScope.launch { @MainActor [weak self] in
            let outcome = await change()
            guard let self, !Task.isCancelled else { return }
            update {
                switch outcome {
                // The wizard applies its own presets, which have no unsaved changes.
                case .success?, .unsavedChanges?:
                    $0.applying = false
                    $0.finished = true
                case .failure(let failure)?:
                    $0.applying = false
                    $0.error = failure.message
                // The plate is busy: nothing changed yet.
                case nil:
                    $0.applying = false
                }
            }
        }
    }

    /// mutableState.update { }
    private func update(_ change: (inout SetupUiState) -> Void) {
        change(&state)
    }

    private func updateFilaments(_ transform: (inout FilamentPageState) -> Void) {
        update { transform(&$0.filaments) }
    }
}

extension Set {
    /// The set with `value` added, or without it when it holds it.
    fileprivate func toggled(_ value: Element) -> Set<Element> {
        contains(value) ? subtracting([value]) : union([value])
    }
}

/// CreatePresetForPrinterDialog's choice, which waits for the answer to its question.
private struct FilamentPresetAddition: Hashable, Sendable {
    let filamentId: String
    let printer: String
    let preset: String
}
