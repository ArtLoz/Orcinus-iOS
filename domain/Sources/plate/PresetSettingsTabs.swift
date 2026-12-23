import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// OrcaSlicer's settings tabs: the engine edits the selected presets, and the
/// plate state mirrors the tabs. Requests run one after another in the
/// application scope. A question stops a request until it is answered, and the
/// request then runs again with every answer so far. A change of the settings
/// discards the G-code sliced before it; the sidebar's preset lists follow a
/// preset's label, and a saved or deleted preset. A tab is described when the
/// app first asks for it, and then again whenever the presets change.
public final class PresetSettingsTabs: Sendable {
    private let editor: any PresetSettingsEditor
    private let presetManager: any PresetManager
    private let flushVolumes: FlushVolumesUpdater
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// Plater::on_config_change(), which Tab::update() calls after a change of
    /// the values or of the preset a tab edits (auto slice after changes).
    private let onConfigChange: @Sendable () -> Void
    /// Plater::on_filament_count_change() of the objects and plates.
    private let filamentRenumbering: PlateFilamentRenumbering?
    /// Sidebar::on_filament_count_change(): the filament slots follow the
    /// extruder count of the printer. The plate is built after this class, so it
    /// is reached through a provider.
    private let platePresets: @Sendable () -> PresetsApplier

    public init(
        editor: any PresetSettingsEditor,
        presetManager: any PresetManager,
        flushVolumes: @escaping FlushVolumesUpdater,
        repository: any PlateRepository,
        applicationScope: AppScope,
        onConfigChange: @escaping @Sendable () -> Void = {},
        filamentRenumbering: PlateFilamentRenumbering? = nil,
        platePresets: @escaping @Sendable () -> PresetsApplier = { { _, _ in } }
    ) {
        self.editor = editor
        self.presetManager = presetManager
        self.flushVolumes = flushVolumes
        self.repository = repository
        self.applicationScope = applicationScope
        self.onConfigChange = onConfigChange
        self.filamentRenumbering = filamentRenumbering
        self.platePresets = platePresets
    }

    private let requests = AsyncLock()

    /// Describes the tabs the app has opened again; the presets call it when they change.
    public func refresh() async {
        for kind in openTabs() {
            await run(kind, .describe, [:])
        }
    }

    /// Runs [request] unless the plate cannot change now: a slice, an import, or a preset change is running.
    public func request(_ kind: PresetKind, _ request: SettingsRequest) {
        let state = repository.state.value
        if state.profiles == nil || state.busy || state.tab(kind).question != nil { return }
        // The settings of an object need the objects the plate has selected.
        if kind == .object && state.selectedInstances.isEmpty { return }
        applicationScope.launch { await self.run(kind, request, [:]) }
    }

    /// Runs [request] on the tab of [item] whatever the plate has selected: the
    /// Parameter Table writes into the ModelConfig of a row's object or volume
    /// (ObjectGridTable::SetValue()), so the request, and a question it asks,
    /// stay on that item even when another is selected before it runs.
    public func request(_ item: SettingsItem, _ request: SettingsRequest) {
        let kind = item.presetKind
        let state = repository.state.value
        if state.profiles == nil || state.busy || state.tab(kind).question != nil { return }
        applicationScope.launch { await self.run(kind, request, [:], item) }
    }

    /// Answers the pending question of the tab, and runs its request again.
    public func answer(_ kind: PresetKind, yes: Bool) {
        var question: PendingSettingsQuestion?
        repository.update { state in
            question = state.tab(kind).question
            state = state.withTab(kind) { $0.question = nil }
        }
        guard let pending = question else { return }
        applicationScope.launch { await self.run(kind, pending.request, pending.answers.merging([pending.dialog.id: yes]), pending.target) }
    }

    /// Saves the edited preset as [save] says and waits for it, as the Save
    /// button of the unsaved-changes dialog does before the preset is selected;
    /// the changes left unticked there, [unticked], go back to the saved values first.
    public func save(_ kind: PresetKind, _ save: PresetSave, _ unticked: [String] = []) async {
        await run(kind, .save(SettingsRequest.Save(save: save, unticked: unticked)), [:])
    }

    /// Tab::m_extruder_sync's button: what Tab::sync_excluder()'s dialog offers
    /// on the page the tab of [kind] shows. Its Yes is [SettingsRequest.SyncExtruders].
    public func extruderSync(_ kind: PresetKind) async -> ExtruderSyncOutcome {
        await editor.extruderSync(kind: kind, page: repository.state.value.tab(kind).page)
    }

    /// Tab::validate_filament_temperature_pairs(): what the Temperature Safety
    /// Check says of the edited filament preset before it is saved or its page
    /// closes; null when it says nothing.
    public func filamentTemperatureWarning() async -> FilamentTemperatureWarning? { await editor.filamentTemperatureWarning() }

    /// Its "Don't warn again for this preset".
    public func suppressFilamentTemperatureWarning(_ preset: String) async { await editor.suppressFilamentTemperatureWarning(preset: preset) }

    /// The first notice of the tab was dismissed.
    public func dismissNotice(_ kind: PresetKind) {
        repository.update { state in state = state.withTab(kind) { $0.notices = Array($0.notices.dropFirst()) } }
    }

    public func tooltip(_ kind: PresetKind, _ id: String) async -> [OrcaText] { await editor.settingTooltip(kind: kind, id: id) }

    public func checkPresetName(_ kind: PresetKind, _ name: String) async -> PresetNameOutcome {
        await editor.checkPresetName(kind: kind, name: name)
    }

    public func compatiblePresetChoices(_ kind: PresetKind, _ key: String) async -> PresetNamesOutcome {
        await editor.compatiblePresetChoices(kind: kind, key: key)
    }

    /// Search::OptionsSearcher: every setting the preset tabs show.
    public func searchCatalog() async -> SearchCatalogOutcome { await editor.searchCatalog() }

    /// DiffPresetDialog: the presets each side of the dialog can select, and what
    /// the ones it selects differ in; [showAll] lists the incompatible presets too.
    public func comparePresets(_ left: ComparedPresets, _ right: ComparedPresets, _ showAll: Bool) async -> PresetComparisonOutcome {
        await editor.comparePresets(left: left, right: right, showAll: showAll)
    }

    /// EditGCodeDialog: the custom G-code [key] of the tab of [kind], and the placeholders it lists.
    public func gcodePlaceholders(_ kind: PresetKind, _ key: String) async -> GcodePlaceholdersOutcome {
        await editor.gcodePlaceholders(kind: kind, key: key)
    }

    /// What EditGCodeDialog says about the placeholder [key]; [presets] for one of the "Presets" group.
    public func gcodePlaceholder(_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo {
        await editor.gcodePlaceholder(key: key, presets: presets)
    }

    /// BedShapeDialog: the printable area of the edited printer.
    public func bedShape() async -> BedShapeOutcome { await editor.bedShape() }

    /// The shape the dialog was closed with, written into the edited printer
    /// preset; the printer tab then shows it. Whether it succeeded is what the
    /// caller needs, since the plate follows the new area (SetBedShapeUseCase).
    public func setBedShape(_ shape: BedShape) async -> Bool {
        let outcome = await editor.setBedShape(shape: shape)
        switch outcome {
        case .failure(let outcome):
            repository.update { state in state = state.withTab(.printer) { $0.problem = outcome.message } }
        case .question(let outcome):
            repository.update { state in
                state = state.withTab(.printer) {
                    $0.question = PendingSettingsQuestion(dialog: outcome.question, request: .describe, answers: [:])
                }
            }
        case .success(let outcome):
            await apply(.printer, outcome)
        }
        if case .success = outcome { return true }
        return false
    }

    /// The process tab, which the sidebar always shows; the printer's, whose
    /// values the 3D view reads whether or not its page is open (the clearance
    /// heights PartPlateList::set_shapes() takes, scan_first_layer,
    /// printer_structure); and the filament's once its page has opened it.
    private func openTabs() -> [PresetKind] {
        [.print, .printer] + repository.state.value.settingsTabs.values
            .filter { $0.kind != .print && $0.kind != .printer && $0.settings != nil }
            .filter { $0.kind != .object || !repository.state.value.selectedInstances.isEmpty }
            .map { $0.kind }
    }

    /// Runs a request once the ones before it are done. The lock is not
    /// reentrant, so the requests a running request starts itself run inside its
    /// turn instead of waiting for it forever: a reset of the printer or a change
    /// of its bed applies the presets to the plate (PlatePresets), which ends with
    /// refresh().
    private func run(_ kind: PresetKind, _ request: SettingsRequest, _ answers: LinkedHashMap<String, Bool>, _ target: SettingsItem? = nil) async {
        if let running = Self.running, running.tabs === self, running.holdsHere { return await perform(kind, request, answers, target) }
        await requests.withLock {
            let running = RunningRequest(tabs: self)
            defer { running.end() }
            await Self.$running.withValue(running) { await self.perform(kind, request, answers, target) }
        }
    }

    // Kotlin's coroutine context element, as a value of the task.
    @TaskLocal private static var running: RunningRequest?

    /// Marks the task of the request that holds the lock of [tabs].
    private final class RunningRequest: Sendable {
        let tabs: PresetSettingsTabs
        private let task: Int?
        private let ended = Mutex(false)

        init(tabs: PresetSettingsTabs) {
            self.tabs = tabs
            task = Self.currentTask()
        }

        /// Whether the code runs inside the request. A task launched from there
        /// inherits its task-local values, whereas Kotlin's application scope
        /// starts one without the context element: it waits for its turn.
        var holdsHere: Bool { !ended.withLock { $0 } && task == Self.currentTask() }

        func end() { ended.withLock { $0 = true } }

        private static func currentTask() -> Int? { withUnsafeCurrentTask { $0?.hashValue } }
    }

    /// The request itself, which another request of the same run may follow; on
    /// the item [target] when it has one, otherwise on what the plate has selected.
    private func perform(
        _ kind: PresetKind,
        _ request: SettingsRequest,
        _ answers: LinkedHashMap<String, Bool>,
        _ target: SettingsItem? = nil
    ) async {
        if repository.state.value.profiles == nil { return }
        // The row's item left the plate before its request ran.
        if let target, repository.state.value.modelSettingsOf(target) == nil { return }
        repository.update { state in
            state = state.withTab(kind) {
                $0.changing = true
                $0.problem = nil
            }
        }
        if repository.state.value.tab(kind).tab == nil {
            switch await editor.settingsTab(kind: kind) {
            case .failure(let tab):
                repository.update { state in
                    state = state.withTab(kind) {
                        $0.changing = false
                        $0.problem = tab.message
                    }
                }
                return
            case .success(let tab):
                repository.update { state in state = state.withTab(kind) { $0.tab = tab.tab } }
            }
        }
        let page = repository.state.value.tab(kind).page
        // The tab of an object or of the plate is described with the overrides
        // the plate keeps, since the engine holds no plate of its own.
        let state = repository.state.value
        let model = if let target { state.modelRequestOf(target) } else { state.modelRequest(kind) }
        let outcome: PresetSettingsOutcome = switch request {
        case .describe: await editor.settings(kind: kind, page: page, answers: answers, model: model)
        case .selectPage(let request): await editor.settings(kind: kind, page: request.page, answers: answers, model: model)
        case .change(let request):
            await editor.changeSetting(kind: kind, page: page, id: request.id, text: request.text, answers: answers, model: model)
        case .reset(let request): await editor.resetSettings(kind: kind, page: page, ids: request.ids, answers: answers, model: model)
        case .setOverride(let request):
            await editor.setSettingOverride(kind: kind, page: page, id: request.id, enabled: request.enabled, answers: answers)
        case .setCompatible(let request):
            await editor.setCompatiblePresets(kind: kind, page: page, key: request.key, presets: request.presets, answers: answers)
        case .setMode(let request): await editor.setSettingsMode(kind: kind, mode: request.mode, model: model)
        case .setVariant(let request):
            await editor.setSettingsVariant(kind: kind, page: page, variant: request.variant, answers: answers, model: model)
        case .syncExtruders(let request):
            await editor.syncExtruders(kind: kind, page: page, copies: request.copies, answers: answers)
        case .editCustomGcode(let request):
            await editor.editCustomGcode(kind: kind, page: page, key: request.key, value: request.gcode, answers: answers)
        case .setRammingParameters(let request):
            await editor.setRammingParameters(kind: kind, page: page, parameters: request.parameters, answers: answers)
        case .setImexModes(let request):
            await editor.setImexModes(kind: kind, page: page, names: request.names, tools: request.tools, gcodes: request.gcodes, answers: answers)
        case .save(let request):
            await editor.savePreset(
                kind: kind,
                name: request.save.name,
                detach: request.save.detach,
                saveToProject: request.save.toProject,
                unticked: request.unticked
            )
        case .saveConnection(let request): await editor.savePrinterConnection(settings: request.settings, name: request.name)
        case .delete: await editor.deletePreset(kind: kind, answers: answers)
        }
        switch outcome {
        case .failure(let outcome):
            repository.update { state in
                state = state.withTab(kind) {
                    $0.changing = false
                    $0.problem = outcome.message
                }
            }
        case .question(let outcome):
            repository.update { state in
                let repeated: SettingsRequest = outcome.loadsSelection ? .describe : request
                let kept: LinkedHashMap<String, Bool> = outcome.loadsSelection ? [:] : answers
                state = state.withTab(kind) {
                    $0.changing = false
                    $0.question = PendingSettingsQuestion(dialog: outcome.question, request: repeated, answers: kept, target: target)
                }
            }
        case .success(let outcome):
            // Tab::on_value_change(): set_num_filaments() gave the plate as
            // many filaments as the printer has extruders, and
            // Sidebar::on_filament_count_change() rebuilds their combo boxes.
            // Not as the Android version (Android bug 38), which shows the tab's
            // values first: the watchers of those values (OverhangUpdates) would ask
            // the engine with the filaments of before, another selection to
            // select_profiles(), whose load_selections() drops the printer's changes.
            if case .change(let request) = request, String(request.id.prefix { $0 != "#" }) == Self.extrudersCountKey {
                let before = repository.state.value.profiles
                await platePresets()(before, await presetManager.presets())
                // MainFrame::on_value_changed(): Plater::on_filament_count_change() of the extruders.
                if let count = repository.state.value.profiles?.allFilaments.count {
                    await filamentRenumbering?.countChanged(count, before?.allFilaments.count)
                }
            }
            await apply(kind, outcome, target)
            if case .saveConnection = request { repository.update { $0.connectionSaves += 1 } }
            // Tab::update_dirty() and on_presets_changed() of a preset's tab end
            // with update_project_dirty_from_presets() once its values change.
            if Self.presetKinds.contains(kind) && request.editsPreset() { repository.update { $0 = $0.withOtherChanges() } }
            // Tab::on_value_change(): the long retractions change how much a
            // filament change flushes.
            if case .change(let request) = request, Self.longRetractionKeys.contains(String(request.id.prefix { $0 != "#" })) {
                await flushVolumes(.longRetractionChanged, -1)
            }
            // Tab::on_value_change(): get_tab(TYPE_PRINT)->update(), since
            // these printer settings change what the process tab shows.
            if case .change(let request) = request, Self.processTabKeys.contains(String(request.id.prefix { $0 != "#" })) {
                await perform(.print, .describe, [:])
            }
            // GUI_App::update_mode(): the mode is the app's, so every tab shows its settings anew.
            if case .setMode = request {
                for other in openTabs().filter({ $0 != kind }) { await perform(other, .describe, [:]) }
            }
            // Plater::on_config_change(): the bed is built anew when a printer
            // setting of its shape changes, and when a reset takes the printer
            // back to its saved preset, which may hold another bed.
            let bedChanged = switch request {
            case .reset: true
            case .change(let request): Self.bedShapeKeys.contains(String(request.id.prefix { $0 != "#" }))
            default: false
            }
            let imexChanged = switch request {
            case .change(let request): Self.imexKeys.contains(String(request.id.prefix { $0 != "#" }))
            case .setImexModes: true
            default: false
            }
            if kind == .printer && bedChanged {
                await platePresets()(nil, await presetManager.presets())
            } else if kind == .printer && imexChanged {
                // Plater::on_config_change() of is_imex refreshes the plates' mode icons,
                // and PartPlate::build_imex_cache_key() lays the zones out again after
                // the others: the presets and the plate are described anew.
                if case .setImexModes(let request) = request, !request.removed.isEmpty { resetImexModes(request.removed) }
                await platePresets()(nil, await presetManager.presets())
            }
            // TabPrintPlate::on_value_change(): "Customize" of a filament sequence,
            // which the plate takes in the filaments' order, posts
            // EVT_OPEN_PLATESETTINGSDIALOG with "only_layer_sequence".
            if kind == .plate, case .change(let request) = request,
               Self.layerSequenceChoices.contains(String(request.id.prefix { $0 != "#" })), request.text == Self.customize {
                repository.update { $0.layerSequencePrompt = true }
            }
        }
    }

    private func apply(_ kind: PresetKind, _ outcome: PresetSettingsOutcome.Success, _ target: SettingsItem? = nil) async {
        var before: PresetSettings?
        var valuesChanged = false
        // What the object or the plate overrides after the request: the target's, or the selection's.
        let answered = { (state: PlateState) -> PlateState in
            let settings = outcome.settings.modelSettings
            return if let target { state.withModelSettingsOf(target, settings) } else { state.withModelSettings(kind, settings) }
        }
        repository.update { state in
            before = state.tab(kind).settings
            // Tab::on_value_change() of an object, a part, a range or the plate: "Change Option".
            let changed = answered(state)
            let model = changed.objects != state.objects || changed.plateSettings != state.plateSettings
            valuesChanged = model || changesSlicing(state.tab(kind).settings, outcome.settings)
            var applied = answered(
                (model ? state.recorded() : state).withTab(kind) {
                    $0.settings = outcome.settings
                    $0.page = outcome.settings.activePage
                    $0.changing = false
                    $0.notices = $0.notices + outcome.notices
                }
            )
            applied.result = !state.keepsGcode && changesSlicing(before, outcome.settings) ? nil : state.result
            state = applied
        }
        let previous = before
        if previous == nil || previous?.preset != outcome.settings.preset || previous?.label != outcome.settings.label {
            guard case .success(let presets) = await presetManager.presets() else { return }
            repository.update { state in
                var updated = state
                updated.presets = presets.presets
                updated.result = state.keepsGcode || updated.profiles == state.profiles ? state.result : nil
                state = updated
            }
        }
        // A tab only described for the first time changes nothing.
        if valuesChanged || (previous != nil && previous?.preset != outcome.settings.preset) { onConfigChange() }
    }

    /// TabPrinter::build_fff()'s on_mode_removed: the plates still set to a mode
    /// the table no longer has ([removed]) go back to Primary in one undo step
    /// ("reset imex mode"), each losing its G-code (PartPlate::reset_imex_mode()),
    /// and the project counts as changed (update_project_dirty_from_presets()).
    private func resetImexModes(_ removed: [String]) {
        repository.update { state in
            let plates = state.partPlates()
            let affected = plates.indices.filter { index in
                let mode = plates[index].settings.imexMode()
                return mode != Imex.primary && removed.contains(mode)
            }
            if affected.isEmpty { return }
            var reset = state.recorded()
            reset.plates = reset.plates.enumerated().map { index, plate in
                guard affected.contains(index), index != reset.currentPlate else { return plate }
                var plate = plate
                plate.settings = plate.settings.withoutImexMode()
                plate.result = nil
                return plate
            }
            if affected.contains(reset.currentPlate) {
                reset.plateSettings = reset.plateSettings.withoutImexMode()
                reset.result = nil
            }
            state = reset.withOtherChanges()
        }
    }

    /// The same preset with other values slices differently.
    private func changesSlicing(_ before: PresetSettings?, _ after: PresetSettings) -> Bool {
        guard let before else { return false }
        return before.preset == after.preset &&
            LinkedHashMap(before.settings.map { ($0.id, $0.value) }) != LinkedHashMap(after.settings.map { ($0.id, $0.value) })
    }

    // The companion object.

    /// The tabs of the printer, filament and process presets, whose changes the project keeps (put_other_changes()).
    private static let presetKinds: Set<PresetKind> = [.printer, .filament, .print]

    /// The printer's and a filament's long retractions when the filament is cut.
    private static let longRetractionKeys: Set<String> = ["long_retractions_when_cut", "filament_long_retractions_when_cut"]

    /// The printer settings the process tab is shown again after.
    private static let processTabKeys: Set<String> = ["single_extruder_multi_material", "purge_in_prime_tower"]

    /// The printer setting the plate's filament slots follow.
    private static let extrudersCountKey = "extruders_count"

    /// Plater::on_config_change()'s keys of bed_shape_changed.
    private static let bedShapeKeys: Set<String> = [
        "printable_area",
        "bed_exclude_volume_mode",
        "bed_exclude_area",
        "bed_exclude_volumes",
        "extruder_bed_exclude_volumes",
        "extruder_offset",
        // exclusion_preview_changed: the collision volumes' preview is built anew.
        "master_extruder_id",
        "bed_custom_texture",
        "bed_custom_model",
        "extruder_clearance_height_to_lid",
        "extruder_clearance_height_to_rod",
    ]

    /// The printer settings of the plates' IDEX/IQEX zones, mode icon and the
    /// colours of the zones (PartPlate::build_imex_cache_key(), imex_viz_theme).
    private static let imexKeys: Set<String> = [
        "is_imex",
        "imex_tools_per_gantry",
        "imex_gantry_count",
        "imex_tool_layout",
        "imex_nozzle_clearance_x",
        "imex_nozzle_clearance_y",
        "imex_carriage_margin",
        "imex_viz_theme",
        "imex_mode_names",
        "imex_mode_active_tools",
    ]

    /// The plate's choices of a filament sequence, and their LayerSeq::flsCustomize.
    private static let layerSequenceChoices: Set<String> = ["first_layer_sequence_choice", "other_layers_sequence_choice"]
    private static let customize = "Customize"
}

// The member extensions of PresetSettingsTabs, which Swift keeps outside the class.

private extension SettingsRequest {
    /// A request that changes the values or the presets of a tab, rather than what it shows.
    func editsPreset() -> Bool {
        switch self {
        case .change, .reset, .setOverride, .setCompatible, .setRammingParameters, .setImexModes, .editCustomGcode, .save, .syncExtruders, .delete: true
        default: false
        }
    }
}

private extension ModelSettings {
    /// PartPlate::reset_imex_mode()
    func withoutImexMode() -> ModelSettings {
        var values = self.values
        values.removeValue(forKey: Imex.parallelMode)
        return ModelSettings(values)
    }
}

private extension PlateState {
    /// What the tab of an object or of the plate is described with.
    func modelRequest(_ kind: PresetKind) -> ModelSettingsRequest {
        switch kind {
        case .plate: ModelSettingsRequest(settings: [plateSettings], plate: plateSettings)
        case .object: ModelSettingsRequest(settings: selectedObjects().map(\.settings), plate: plateSettings)
        // A part's settings sit on the ones of the object it belongs to
        // (TabPrintPart::m_parent_tab is the model tab); several volumes of
        // it are edited at once, as the tab takes several model configs.
        case .part:
            selectedPartOwner.map { owner in
                let parts = selectedParts().compactMap { owner.volumeAt($0.index) }
                return ModelSettingsRequest(settings: parts.map(\.settings), plate: plateSettings, parent: owner.settings)
            }.flatMap { $0.settings.isEmpty ? nil : $0 } ?? ModelSettingsRequest()
        // A height range sits on the settings of its object in the same way;
        // several ranges of it are edited at once (TabPrintLayer's model configs).
        case .layer:
            selectedRangeOwner.map { owner in
                let ranges = selectedRanges().compactMap { owner.layerRanges.getOrNull($0.index) }
                return ModelSettingsRequest(settings: ranges.map(\.settings), plate: plateSettings, parent: owner.settings)
            }.flatMap { $0.settings.isEmpty ? nil : $0 } ?? ModelSettingsRequest()
        default: ModelSettingsRequest()
        }
    }

    /// The overrides the request answered with, kept with the objects or the plate.
    func withModelSettings(_ kind: PresetKind, _ settings: [ModelSettings]?) -> PlateState {
        guard let settings else { return self }
        var state = self
        switch kind {
        case .plate:
            state.plateSettings = settings.first ?? plateSettings
        case .object:
            // The answers come in the order the request carried the objects.
            let answered = LinkedHashMap(zip(selectedObjects().map(\.mesh), settings))
            state.objects = objects.map { plateObject in answered[plateObject.mesh].map { plateObject.withSettings($0) } ?? plateObject }
        case .layer:
            // The answers come in the order the request carried the ranges.
            let owner = selectedRangeOwner
            let answered = Array(zip(selectedRanges(), settings))
            guard let owner, !answered.isEmpty else { return self }
            state.objects = objects.replaced(
                answered.reduce(owner) { plateObject, answer in
                    let (id, values) = answer
                    return plateObject.layerRanges.getOrNull(id.index).map { range in
                        var range = range
                        range.settings = values
                        return plateObject.withLayerRangeAt(id.index, range)
                    } ?? plateObject
                }
            )
        case .part:
            // The answers come in the order the request carried the volumes.
            let owner = selectedPartOwner
            let answered = Array(zip(selectedParts(), settings))
            guard let owner, !answered.isEmpty else { return self }
            state.objects = objects.replaced(
                answered.reduce(owner) { plateObject, answer in
                    let (id, values) = answer
                    return plateObject.volumeAt(id.index).map { part in
                        var part = part
                        part.settings = values
                        return plateObject.withVolumeAt(id.index, part)
                    } ?? plateObject
                }
            )
        default:
            return self
        }
        return state
    }

    /// What the tab of [item] is described with: its overrides, on those of its object for a volume or a range.
    func modelRequestOf(_ item: SettingsItem) -> ModelSettingsRequest {
        guard let owner = objects.withMesh(item.mesh) else { return ModelSettingsRequest() }
        guard let settings = owner.settingsOf(item) else { return ModelSettingsRequest() }
        let parent = if case .object = item { ModelSettings() } else { owner.settings }
        return ModelSettingsRequest(settings: [settings], plate: plateSettings, parent: parent)
    }

    /// The overrides the request answered with, kept with [item].
    func withModelSettingsOf(_ item: SettingsItem, _ settings: [ModelSettings]?) -> PlateState {
        guard let answered = settings?.first else { return self }
        guard let owner = objects.withMesh(item.mesh) else { return self }
        var state = self
        state.objects = objects.replaced(owner.withSettingsOf(item, answered))
        return state
    }

    func tab(_ kind: PresetKind) -> SettingsTabState { settingsTabs[kind] ?? SettingsTabState(kind: kind) }

    func withTab(_ kind: PresetKind, _ change: (inout SettingsTabState) -> Void) -> PlateState {
        var tab = tab(kind)
        change(&tab)
        var state = self
        state.settingsTabs[kind] = tab
        return state
    }
}

extension SettingsItem {
    /// The tab that edits an item of the object list: TabPrintObject, TabPrintPart or TabPrintLayer.
    var presetKind: PresetKind {
        switch self {
        case .object: .object
        case .volume: .part
        case .layer: .layer
        }
    }
}

extension PlateState {
    /// What [item] overrides (ObjectList::get_item_config()); null once the item has left the plate.
    func modelSettingsOf(_ item: SettingsItem) -> ModelSettings? { objects.withMesh(item.mesh)?.settingsOf(item) }
}
