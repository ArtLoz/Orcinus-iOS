import CoreModel
import SlicingAPI
import StorageAPI

/// OrcaSlicer's texture displacement tool (GLGizmoTextureDisplacement): the
/// layer stack of the object the user picked, edited as the gizmo's controls
/// edit it, each edit one step of Undo kept with the object's painted files;
/// the "Normal" view of the bake; and Bake, which replaces the painted parts'
/// meshes with the relief (TextureDisplacementBakeJob, one step of Undo). The
/// layers' paint masks are painted with the painting tool of
/// PaintKind.textureDisplacement, which is closed while an edit, the view or
/// the bake runs, so they read the paint as the object keeps it.
public final class TextureDisplacementUseCase: Sendable {
    private let editor: any TextureDisplacementEditor
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let importModel: ImportModelUseCase?
    /// Sidebar::ensure_mixed_filament(): the mixes a colouring bake prints in join the plate's filaments.
    private let filaments: ImportedFilaments?

    public init(
        editor: any TextureDisplacementEditor,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        importModel: ImportModelUseCase? = nil,
        filaments: ImportedFilaments? = nil
    ) {
        self.editor = editor
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.importModel = importModel
        self.filaments = filaments
    }

    /// The stack of the object [mesh] names.
    public func state(_ mesh: ScenePath) async -> TextureDisplacementOutcome {
        let state = repository.state.value
        guard let target = state.objects.withMesh(mesh) else { return .failure(.init(message: "The object is not on the plate")) }
        guard let profiles = state.profiles else { return .failure(.init(message: "No printer is set up")) }
        return await editor.textureDisplacement(plateObject: target.placed(), profiles: profiles, prefix: sceneFiles.newPaintedMeshes())
    }

    /// The [edit] of the stack of the object [mesh] names: the object keeps the
    /// painted files it leaves (one step of Undo, as the gizmo's TakeSnapshot,
    /// unless not [record]ed, as store_panel_state() writes the panel's place
    /// without one); what it told is shown.
    @discardableResult
    public func edit(_ mesh: ScenePath, _ edit: TextureLayerEdit, record: Bool = true) async -> TextureDisplacementOutcome {
        let state = repository.state.value
        guard let target = state.objects.withMesh(mesh) else { return .failure(.init(message: "The object is not on the plate")) }
        guard let profiles = state.profiles else { return .failure(.init(message: "No printer is set up")) }
        let outcome = await editor.editTextureDisplacement(
            plateObject: target.placed(),
            edit: edit,
            profiles: profiles,
            prefix: sceneFiles.newPaintedMeshes()
        )
        guard case .success(let success) = outcome else { return outcome }
        repository.update { current in
            guard let now = current.objects.withMesh(mesh) else { return }
            let parts = now.parts.enumerated().map { index, part in
                var part = part
                if let painted = success.state.partFacets.getOrNull(index) { part.painted = painted }
                return part
            }
            let edited = now.withPainted(success.state.facets, now.paintedMeshes).withParts(parts)
            var informed = current
            informed.plateNotices = current.plateNotices + success.state.notices
            if edited != now {
                if record { informed = informed.recorded(gizmoAction: true) }
                informed.objects = current.objects.map { $0.mesh == mesh ? edited : $0 }
                informed.result = nil
            }
            current = informed
        }
        return outcome
    }

    /// The "Normal" view of the object [mesh] names, or what a subdivision
    /// [job] would make of it, or an image adjustment's picture; [progress] is
    /// told the percentage done.
    public func preview(
        _ mesh: ScenePath,
        progress: @escaping @Sendable (Int) -> Void = { _ in },
        job: TextureJob = .bake(TextureJob.Bake())
    ) async -> TextureDisplacementPreviewOutcome {
        let state = repository.state.value
        guard let target = state.objects.withMesh(mesh) else { return .failure(.init(message: "The object is not on the plate")) }
        guard let profiles = state.profiles else { return .failure(.init(message: "No printer is set up")) }
        return await editor.previewTextureDisplacement(
            plateObject: target.placed(),
            profiles: profiles,
            prefix: sceneFiles.newPaintedMeshes(),
            progress: progress,
            job: job
        )
    }

    /// Bake: the object [mesh] names takes the relief, as one step of Undo
    /// ("Bake texture displacement"); answers the mesh of the object afterwards,
    /// null when nothing changed. The notices it left are shown. Pro mode's
    /// Remesh, Subdivide and Smooth [job]s replace its meshes the same way.
    /// The mixes the bake's colours print in join the plate's filaments first
    /// (TextureDisplacementBakeJob's ensure_mixed_filament(), done before
    /// anything names them), as the object's paint names their slots.
    @discardableResult
    public func bake(
        _ mesh: ScenePath,
        progress: @escaping @Sendable (Int) -> Void = { _ in },
        job: TextureJob = .bake(TextureJob.Bake())
    ) async -> ScenePath? {
        let state = repository.state.value
        guard let profiles = state.profiles else { return nil }
        guard let index = state.objects.firstIndex(where: { $0.mesh == mesh }) else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await editor.bakeTextureDisplacement(
            plate: state.objects.map { $0.placed() },
            index: index,
            profiles: profiles,
            prefix: prefix,
            progress: progress,
            job: job
        )
        let success: ModelLoadOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        if success?.objects.isEmpty ?? true { sceneFiles.deleteImport(prefix: prefix) }
        let mixes = success?.mixedFilaments ?? []
        if !mixes.isEmpty, await filaments?([], mixes) != true {
            // A mix with no slot prints in no filament at all: the bake is not kept.
            sceneFiles.deleteImport(prefix: prefix)
            repository.update {
                $0.problem = PlateProblem(kind: .placementFailed, detail: "The mixed filaments of the texture's colors could not be added")
            }
            return nil
        }
        var baked: ScenePath?
        repository.update { current in
            baked = nil
            var informed = current
            informed.plateNotices = current.plateNotices + outcome.notices
            guard let old = current.objects.withMesh(mesh), let loaded = success?.objects.count == 1 ? success?.objects.first : nil else {
                if case .failure(let failure) = outcome { informed.problem = PlateProblem(kind: .placementFailed, detail: failure.message) }
                current = informed
                return
            }
            let edited = loaded.toPlateObjectOf(old)
            baked = edited.mesh
            var changed = informed.recorded()
            changed.objects = current.objects.map { $0.mesh == mesh ? edited : $0 }
            changed.selectedInstances = [PlateInstanceId(mesh: edited.mesh)]
            changed.selectedPart = nil
            changed.result = nil
            current = changed
        }
        return baked
    }

    /// show_error() of the tool: what went wrong shows as the plate's problem.
    public func report(_ message: String) { repository.update { $0.problem = PlateProblem(kind: .placementFailed, detail: message) } }

    /// The view or bake that runs stops (the job's Cancel).
    public func cancel() { editor.cancelTextureDisplacement() }

    public func library() async -> [TextureLibraryEntry] { await editor.textureLibrary() }

    /// import_custom_texture(): the picked image among the user's own textures,
    /// named after its document.
    public func `import`(_ document: ExternalDocumentReference) async -> TextureImportOutcome {
        guard let importer = importModel else { return .failure(.init(message: "Importing is not supported")) }
        switch await importer(document) {
        case .success(let copied):
            let displayName = copied.model.displayName
            let name = displayName.lastIndex(of: ".").map { String(displayName[..<$0]) } ?? displayName
            return await editor.importTexture(source: copied.model.path.value, name: name)
        case .failure(let failure):
            return .failure(.init(message: failure.message))
        }
    }

    /// "Remove from My textures": null when it went, else why it did not.
    @discardableResult
    public func remove(_ path: String) async -> String? { await editor.removeUserTexture(path: path) }
}
