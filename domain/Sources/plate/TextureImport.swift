import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// apply_textured_mesh_import_result()'s new filaments while the load waits:
/// each physical one ("#RRGGBB" to its preset), then each mixed one; answers
/// whether they all joined (PlateFilamentsUseCase.addForImport()).
public typealias ImportedFilaments = @Sendable (_ physical: [(String, String)], _ mixed: [MixedFilament]) async -> Bool

/// TextureImportDialog: a load of a file with a texture or colours (an OBJ file
/// with a texture, vertex or material colours, or a GLB, GLTF or FBX file) asks
/// how its colours become filaments before it goes on. The dialog waits on the
/// plate for its answer, as the desktop app's modal dialog waits. It opens on
/// its first computation with "Auto" colours, whose Cancel cancels the load and
/// whose failure loads the geometry alone; its parameters, Apply and "Auto"
/// compute again, and its mapping rows choose the filament of each colour.
/// Confirm adds the filaments it made up (apply_textured_mesh_import_result())
/// before the load goes on, which paints the objects; "Skip Matching" loads the
/// geometry alone, and closing it cancels the load.
public final class TextureImportPrompt: Sendable {
    private let inspector: any PlateInspector
    private let filaments: ImportedFilaments
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    private let sceneFiles: (any SceneFiles)?
    /// The engine's ColorDecompose recipes, which the one-click auto-mix and "Decompose Color" ask.
    private let presets: (any PresetManager)?

    public init(
        inspector: any PlateInspector,
        filaments: @escaping ImportedFilaments,
        repository: any PlateRepository,
        applicationScope: AppScope,
        sceneFiles: (any SceneFiles)? = nil,
        presets: (any PresetManager)? = nil
    ) {
        self.inspector = inspector
        self.filaments = filaments
        self.repository = repository
        self.applicationScope = applicationScope
        self.sceneFiles = sceneFiles
        self.presets = presets
    }

    /// How the dialog ended.
    private enum Reply: Sendable {
        case cancel
        case skip
        case failed
        case confirm(mapping: TextureMapping, clusterCount: Int)
    }

    private let reply = PromptSlot<Reply>()

    private struct Computation {
        // m_current_computation_auto_color and m_mesh_repair_decision.
        var auto = true
        var repairDecision = TextureMeshRepair.ask

        // The files of the painting shown, which the next one replaces.
        var paintingPrefix: ScenePath?
    }

    private let computation = Mutex(Computation())

    /// The answer for the file [source], which the dialog opens on [question]; null when the load is cancelled.
    public func ask(_ source: ModelPath, _ question: TextureImportQuestion) async -> TextureImportChoice? {
        let ended = await reply.ask {
            computation.withLock { $0.repairDecision = .ask }
            repository.update { $0.textureImport = TextureImportDialogState(source: source, question: question) }
            // ShowModal(): the first computation, with "Auto" colours.
            start(auto: true, initial: true)
        }
        // cancel_computation()
        if repository.state.value.textureImport?.computing == true { inspector.cancelTexturePainting() }
        repository.update { $0.textureImport = nil }
        replacePainting(nil)
        switch ended {
        // Kotlin's await() throws for a cancelled load, past its finally.
        case nil, .cancel: return nil
        case .skip: return TextureImportChoice(answer: .skipped)
        case .failed: return TextureImportChoice(answer: .failed)
        case .confirm(let mapping, let clusterCount): return await confirm(mapping, clusterCount)
        }
    }

    /// The painting shown is the one of [prefix] now; the files of the one before go.
    private func replacePainting(_ prefix: ScenePath?) {
        let before = computation.withLock { computation in
            defer { computation.paintingPrefix = prefix }
            return computation.paintingPrefix
        }
        if let before { sceneFiles?.deleteImport(prefix: before) }
    }

    /// apply_textured_mesh_import_result(): the dialog's new physical
    /// filaments join before the mixed ones, its new mixed ones after them,
    /// and every colour of the painting gets the filament its row chose, where
    /// it now stands. Filaments that cannot join load the geometry alone.
    private func confirm(_ mapping: TextureMapping, _ clusterCount: Int) async -> TextureImportChoice {
        let remap = mapping.finalIndices()
        let physical = mapping.entries.filter { $0.kind == .newPhysical }.map { ($0.color, $0.presetName) }
        let mixed = mapping.entries.filter { $0.kind == .newMixed }.compactMap { entry -> MixedFilament? in
            let components = entry.mixedComponents.map { (remap.getOrNull($0 - 1) ?? -1) + 1 }
            if components.count < 2 || components.contains(where: { $0 <= 0 }) || components.count != entry.mixedRatios.count { return nil }
            return MixedFilament(components: components, ratios: entry.mixedRatios)
        }
        if await !filaments(physical, mixed) { return TextureImportChoice(answer: .failed) }
        return TextureImportChoice(answer: .confirmed, clusterFilaments: mapping.clusterFilaments(clusterCount))
    }

    /// start_computation(): the engine paints the mesh with the dialog's
    /// parameters, or with "Auto" colours; the dialog waits meanwhile.
    private func start(auto: Bool, initial: Bool) {
        guard let dialog = repository.state.value.textureImport else { return }
        guard let files = sceneFiles else { return }
        let repairDecision = computation.withLock { computation in
            computation.auto = auto
            return computation.repairDecision
        }
        update {
            $0.phase = .computing
            $0.initial = initial
            $0.progress = 0
            $0.repairQuestion = false
            $0.failed = false
        }
        let request = TexturePaintingRequest(colorCount: auto ? 0 : dialog.colorCount, smooth: dialog.smooth, repair: repairDecision)
        applicationScope.launch {
            let prefix = files.newImportPrefix()
            // Kotlin turns what the engine throws into Failed; the Swift port answers without throwing.
            let outcome = await self.inspector.texturePainting(source: dialog.source, request: request, prefix: prefix) { percent in
                self.update { if $0.computing { $0.progress = percent } }
            }
            let shown = self.repository.state.value.textureImport?.source == dialog.source
            if case .painted = outcome, shown {} else { files.deleteImport(prefix: prefix) }
            if !shown { return }
            switch outcome {
            case .painted(let painting): self.computed(painting, prefix)
            case .repairRequired: self.update { $0.repairQuestion = true }
            case .cancelled: self.cancelled(initial)
            case .failed: self.failed(initial)
            }
        }
    }

    /// on_computation_complete(): the colour count follows the colours found,
    /// the colours are matched anew, and the preview shows the filaments.
    private func computed(_ painting: TexturePaintingOutcome.Painted, _ prefix: ScenePath) {
        update { dialog in
            let found = painting.clusterColors.count
            let count = (2...TextureMapping.maxFilaments).contains(found) ? found : dialog.colorCount
            dialog.phase = .ready
            dialog.initial = false
            dialog.progress = 100
            dialog.mapping = dialog.mapping.computed(painting.clusterColors, dialog.autoMerge)
            // do_auto_match() reverts the one-click mix.
            dialog.autoMixApplied = false
            dialog.clusterColors = painting.clusterColors
            dialog.paintedMesh = painting.mesh
            dialog.paintedColors = painting.colors
            dialog.colorCount = count
            dialog.appliedColorCount = count
            dialog.appliedSmooth = dialog.smooth
            dialog.view = .filamentMap
        }
        replacePainting(prefix)
    }

    /// on_computation_error() of a cancelled computation: the first one cancels
    /// the load; any other leaves the last result with its parameters.
    private func cancelled(_ initial: Bool) {
        if initial {
            reply.answer(.cancel)
            return
        }
        update { dialog in
            if dialog.validResult {
                dialog.phase = .ready
                dialog.colorCount = dialog.appliedColorCount
                dialog.smooth = dialog.appliedSmooth
            } else {
                dialog.phase = .idle
            }
        }
    }

    /// on_computation_error() of a failed computation: the first one loads the
    /// geometry alone with a warning; any other tells the user to retry.
    private func failed(_ initial: Bool) {
        if initial {
            reply.answer(.failed)
            return
        }
        update {
            $0.phase = .error
            $0.failed = true
        }
    }

    /// on_mesh_repair_decision_required(): the mesh repair question's answer,
    /// null for its Cancel; the computation runs again with it.
    public func answerRepair(_ decision: TextureMeshRepair?) {
        guard let dialog = repository.state.value.textureImport else { return }
        if !dialog.repairQuestion { return }
        guard let decision else {
            if dialog.initial {
                reply.answer(.cancel)
                return
            }
            update {
                $0.repairQuestion = false
                $0.phase = $0.validResult ? .ready : .idle
            }
            return
        }
        let auto = computation.withLock { computation in
            computation.repairDecision = decision
            return computation.auto
        }
        start(auto: auto, initial: dialog.initial)
    }

    /// The error message box's OK.
    public func dismissFailure() { update { $0.failed = false } }

    /// The progress dialog's Cancel: the computation stops at its next check.
    public func cancelComputation() {
        if repository.state.value.textureImport?.computing == true { inspector.cancelTexturePainting() }
    }

    /// set_color_count_value(): the colour count, from 1 up to the filament limit.
    public func setColorCount(_ count: Int) { updateIdle { $0.colorCount = min(max(count, 1), TextureMapping.maxFilaments) } }

    /// set_smooth_value(): the smooth level, from 0 to 10.
    public func setSmooth(_ smooth: Int) { updateIdle { $0.smooth = min(max(smooth, 0), 10) } }

    /// on_apply_clicked(): a computation with the parameters.
    public func apply() {
        if repository.state.value.textureImport?.computing != false { return }
        start(auto: false, initial: false)
    }

    /// The "Auto" button: a computation that finds the colour count itself.
    public func auto() {
        if repository.state.value.textureImport?.computing != false { return }
        start(auto: true, initial: false)
    }

    /// on_auto_merge_toggled()
    public func setAutoMerge(_ autoMerge: Bool) {
        updateIdle { dialog in
            dialog.autoMerge = autoMerge
            if dialog.phase == .ready {
                dialog.mapping = dialog.mapping.autoMerged(dialog.clusterColors, autoMerge)
                dialog.autoMixApplied = false
            }
        }
    }

    /// The preview's view.
    public func setView(_ view: TexturePreviewMode) { update { $0.view = view } }

    /// The filament popup chose the filament at [filament] for the row [row].
    public func select(_ row: Int, _ filament: Int) { updateIdle { $0.mapping = $0.mapping.select(row, filament) } }

    /// The popup's "+ Add Material" with the colour the user picked.
    public func addMaterial(_ row: Int, _ color: String) { updateIdle { $0.mapping = $0.mapping.addMaterial(row, color) } }

    /// set_auto_mix_mode() from the auto-mix popup: the button shows [mode],
    /// and apply_auto_standard_mix() makes the rows' colours mixes of its base
    /// colours, from the engine's standard recipes.
    public func autoMix(_ mode: TextureAutoMixMode) {
        guard let dialog = repository.state.value.textureImport else { return }
        if dialog.computing { return }
        update { $0.autoMixMode = mode }
        guard let engine = presets else { return }
        let colors = dialog.mapping.matches.map(\.clusterColor)
        if colors.isEmpty { return }
        applicationScope.launch {
            guard let recipes = await engine.standardRecipes(colors: colors, mode: mode.mode) else { return }
            self.updateIdle { current in
                if current.source != dialog.source || current.mapping.matches.map(\.clusterColor) != colors { return }
                let mixed = current.mapping.autoMixed(recipes)
                current.mapping = mixed.mapping
                current.autoMixApplied = current.autoMixApplied || mixed.changed
            }
        }
    }

    /// reset_auto_mix(): the mapping as it was before the one-click mix.
    public func resetAutoMix() {
        updateIdle { dialog in
            if dialog.phase != .ready || !dialog.autoMixApplied { return }
            dialog.mapping = dialog.mapping.autoMixReset(dialog.clusterColors, dialog.autoMerge)
            dialog.autoMixApplied = false
        }
    }

    /// add_decomposed_mixed_filament()'s ColorDecomposeDialog for the colour
    /// of the row [row], with no source filament, for [preferredType].
    public func decomposition(_ row: Int, _ preferredType: String) async -> ColorDecomposition? {
        guard let color = repository.state.value.textureImport?.mapping.matches.getOrNull(row)?.clusterColor else { return nil }
        return await presets?.decomposeColor(slot: -1, target: color, preferredType: preferredType)
    }

    /// add_decomposed_mixed_filament() after the dialog's OK: the row prints with a new mix of [result].
    public func decompose(_ row: Int, _ result: ColorDecomposeResult, _ official: [Bool]) {
        updateIdle { $0.mapping = $0.mapping.decomposed(row, result, official) }
    }

    /// on_skip_clicked(): the model loads without colours.
    public func skip() {
        cancelComputation()
        reply.answer(.skip)
    }

    /// on_ok_clicked(): only with a result its parameters made.
    public func confirm() {
        guard let dialog = repository.state.value.textureImport else { return }
        if !dialog.canConfirm { return }
        let mapping = dialog.mapping.confirmed()
        if mapping.matches.isEmpty { return }
        reply.answer(.confirm(mapping: mapping, clusterCount: dialog.clusterColors.count))
    }

    /// The dialog closed: the load is cancelled.
    public func cancel() {
        cancelComputation()
        reply.answer(.cancel)
    }

    private func update(_ change: (inout TextureImportDialogState) -> Void) {
        repository.update { state in
            guard var dialog = state.textureImport else { return }
            change(&dialog)
            state.textureImport = dialog
        }
    }

    /// The parameters and the mapping change only while no computation runs.
    private func updateIdle(_ change: (inout TextureImportDialogState) -> Void) {
        update { if !$0.computing { change(&$0) } }
    }
}
