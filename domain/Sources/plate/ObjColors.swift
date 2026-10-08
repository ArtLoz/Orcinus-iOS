import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// Plater::update_obj_preview_thumbnail(): a picture of one object from
/// [view], in [colors] by filament, written to [file] at [size].
public typealias ObjectPreviewRenderer = @Sendable (
    _ plateObject: PlateObject,
    _ colors: [String],
    _ view: CameraView,
    _ size: ThumbnailSize,
    _ file: ScenePath
) async -> ThumbnailImage?

/// ObjColorDialog: a load of an OBJ file with colours asks which filaments
/// print them before it goes on. The dialog waits on the plate for its answer,
/// as the desktop app's modal dialog waits; its panel's buttons and combo boxes
/// change it there, and its number of colours has the engine cluster them
/// again. OK adds the filaments of the colours it appended to the plate
/// (ObjColorPanel::send_new_filament_to_ui()) before the load goes on, which
/// paints the object with the chosen filaments; Cancel loads it without colours.
/// Every change of the panel draws the thumbnail of the object in the chosen
/// filaments again (deal_thumbnail()), from the view the dialog chose.
public final class ObjColorPrompt: Sendable {
    private let inspector: PlateInspector
    private let presetManager: PresetManager
    private let platePresets: PresetsApplier
    private let flushVolumes: FlushVolumesUpdater
    private let repository: PlateRepository
    private let applicationScope: AppScope
    private let sceneFiles: SceneFiles?
    private let previewRenderer: ObjectPreviewRenderer?

    public init(
        inspector: PlateInspector,
        presetManager: PresetManager,
        platePresets: @escaping PresetsApplier,
        flushVolumes: @escaping FlushVolumesUpdater,
        repository: PlateRepository,
        applicationScope: AppScope,
        sceneFiles: SceneFiles? = nil,
        previewRenderer: ObjectPreviewRenderer? = nil
    ) {
        self.inspector = inspector
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.flushVolumes = flushVolumes
        self.repository = repository
        self.applicationScope = applicationScope
        self.sceneFiles = sceneFiles
        self.previewRenderer = previewRenderer
    }

    private let reply = PromptSlot<Bool>()
    private let previewJob = Mutex<Task<Void, Never>?>(nil)

    // The files of the thumbnail shown, which the next one replaces.
    private let previewPrefix = Mutex<ScenePath?>(nil)

    /// The answer for the OBJ file [source], which the dialog opens on [question].
    public func ask(_ source: ModelPath, _ question: ObjColorQuestion) async -> ObjColorChoice {
        // get_extruder_colors_from_plater_config()
        let colours = repository.state.value.presets?.filamentColors ?? []
        let ok = await reply.ask {
            let panel = question.error ? nil : ObjColorPanel.open(colours, question: question)
            repository.update { $0.objColor = ObjColorDialogState(source: source, question: question, panel: panel) }
            drawPreview()
        } ?? false
        let answered = repository.state.value.objColor?.panel
        previewJob.withLock { $0 }?.cancel()
        repository.update { $0.objColor = nil }
        if let prefix = previewPrefix.withLock({ $0 }) { sceneFiles?.deleteImport(prefix: prefix) }
        previewPrefix.withLock { $0 = nil }
        // Kotlin's await() throws for a cancelled load, past its finally.
        if Task.isCancelled { return ObjColorChoice() }
        // The error page's OK ends the dialog as its Cancel.
        guard ok, let answered else { return ObjColorChoice() }
        await addFilaments(answered.newFilaments())
        return ObjColorChoice(clusterFilaments: answered.clusterMapFilaments)
    }

    /// OK, which waits until every combo box has a filament, or Cancel.
    public func answer(_ ok: Bool) {
        if ok && repository.state.value.objColor?.panel?.isOk == false { return }
        reply.answer(ok)
    }

    /// The spin box's number of colours, held between 1 and the recommended
    /// one: the engine clusters the colours into it unless they were last.
    public func setClusterNumber(_ number: Int) {
        guard let dialog = repository.state.value.objColor else { return }
        guard let panel = dialog.panel else { return }
        let clamped = min(max(number, 1), max(1, panel.recommended))
        updatePanel { panel in
            var changed = panel
            changed.clusterNumber = clamped
            return changed
        }
        if clamped == panel.lastClusterNumber { return }
        repository.update { $0.objColor?.clustering = true }
        applicationScope.launch {
            let clusters = await self.inspector.objColorClusters(source: dialog.source, count: clamped)
            self.repository.update { state in
                guard var current = state.objColor, current.source == dialog.source else { return }
                let reclustered = (clusters.isEmpty ? nil : current.panel)?.reclustered(clusters, number: clamped) ?? current.panel
                current.panel = reclustered
                current.clustering = false
                state.objColor = current
            }
            self.drawPreview()
        }
    }

    /// set_view_angle_type(): the thumbnail from another view.
    public func setView(_ view: CameraView) {
        repository.update { $0.objColor?.view = view }
        drawPreview()
    }

    /// The combo box of the colour [cluster] chose its item [index].
    public func select(_ cluster: Int, _ index: Int) {
        updatePanel { $0.select(cluster, index: index) }
    }

    /// "Append": the colours join the filaments the boxes offer, each box its own.
    public func append() {
        updatePanel { $0.append().first }
    }

    /// "Color match": each box the nearest colour.
    public func colorMatch() {
        updatePanel { $0.approximateMatch() }
    }

    /// "Reset": the boxes choose nothing and lose the appended colours.
    public func reset() {
        updatePanel { $0.reset() }
    }

    private func updatePanel(_ change: (ObjColorPanel) -> ObjColorPanel) {
        repository.update { state in
            guard var dialog = state.objColor else { return }
            guard let panel = dialog.panel else { return }
            dialog.panel = change(panel)
            state.objColor = dialog
        }
        drawPreview()
    }

    /// deal_thumbnail() and generate_thumbnail(): the engine paints the object
    /// with the boxes' filaments, and the picture draws it in the plate's
    /// filament colours followed by the colours the boxes chose
    /// (m_new_add_colors). A newer change cancels a picture still being drawn.
    private func drawPreview() {
        guard let files = sceneFiles else { return }
        guard let renderer = previewRenderer else { return }
        guard let dialog = repository.state.value.objColor else { return }
        guard let panel = dialog.panel else { return }
        previewJob.withLock { $0 }?.cancel()
        let job = applicationScope.launch {
            let prefix = files.newImportPrefix()
            let outcome = await self.inspector.objColorPreview(
                source: dialog.source,
                choice: ObjColorChoice(clusterFilaments: panel.clusterMapFilaments),
                prefix: prefix
            )
            if Task.isCancelled { return }
            let loaded: PlateObject? = if case .success(let success) = outcome, success.objects.count == 1 {
                success.objects[0].toPlateObject("")
            } else {
                nil
            }
            // The volume draws the colours painted on it (GLVolume's mmu_segmentation_facets).
            let profiles = self.repository.state.value.profiles
            var colors: PaintingOutcome?
            if let loaded, let profiles {
                colors = await self.inspector.paintedColors(plateObject: loaded.placed(), profiles: profiles, meshPrefix: ScenePath(prefix.value + "-colors"))
                if Task.isCancelled { return }
            }
            let painted: PlateObject? = if case .success(let success)? = colors, let loaded {
                loaded.withPainted(
                    loaded.painted,
                    success.surface.meshes.enumerated().map { index, path in
                        PaintedMesh(state: success.surface.states[index], mesh: path, kind: .color, volume: success.surface.volumes.getOrNull(index) ?? 0)
                    }
                )
            } else {
                loaded
            }
            let file = ScenePath(prefix.value + "-thumbnail.rgba")
            var image: ThumbnailImage?
            if let painted {
                image = await renderer(painted, panel.colours + panel.newAddColors, dialog.view, Self.previewSize, file)
                if Task.isCancelled { return }
            }
            var shown = false
            self.repository.update { state in
                guard var current = state.objColor, current.source == dialog.source, image != nil else { return }
                shown = true
                current.preview = image
                state.objColor = current
            }
            if !shown {
                files.deleteImport(prefix: prefix)
                return
            }
            if let previous = self.previewPrefix.withLock({ $0 }) { files.deleteImport(prefix: previous) }
            self.previewPrefix.withLock { $0 = prefix }
        }
        previewJob.withLock { $0 = job }
    }

    /// Sidebar::add_custom_filament() for each colour, the palette's next one
    /// where the dialog has none; each ends with auto_calc_flushing_volumes().
    private func addFilaments(_ colours: [String?]) async {
        for colour in colours {
            guard let before = repository.state.value.profiles else { return }
            let outcome = await presetManager.addFilament(color: colour)
            await platePresets(before, outcome)
            guard case .success = outcome else { return }
            guard let added = repository.state.value.profiles.map({ $0.allFilaments.count - 1 }) else { return }
            await flushVolumes(.filamentAdded, added)
        }
    }

    /// PartPlate::plate_thumbnail_width and plate_thumbnail_height.
    private static let previewSize = ThumbnailSize(width: 512, height: 512)
}
