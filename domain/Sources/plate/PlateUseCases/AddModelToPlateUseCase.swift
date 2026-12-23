// Port of :domain PlateUseCases.kt of the Android version: AddModelToPlateUseCase.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// Plater::priv::load_files() for a document the user picked: the file is
/// copied into app storage, and OrcaSlicer loads its objects, of any type the
/// desktop app imports, and places them beside the objects on the plate. The
/// plate is busy until the objects join the end of its list, and G-code sliced
/// before no longer applies. A question of the load waits on the plate for
/// [answer], as the desktop app's message box waits; the message boxes it only
/// informs with wait there until they are dismissed. A failure leaves the plate
/// as it was and reports the problem.
///
/// A 3MF file opens as the desktop app's Plater::open_3mf_file() opens it with
/// the Preferences' "Load behaviour": as a project, as geometry only, or as the
/// user chooses in ProjectDropDialog ([openAs]) — always, or by default only
/// when the plate already has objects. A project takes the plate's place with
/// its objects, settings and presets, and Undo starts afresh from it.
///
/// Several documents picked at once load as Plater::add_file() loads them:
/// model files together, asking whether they make one object of several parts
/// and whether it drops onto the plate; with 3MF files among them, the first
/// 3MF file opens as a single one does, then the other 3MF files load as
/// geometry, and the other files together.
public final class AddModelToPlateUseCase: Sendable {
    private let importModel: ImportModelUseCase
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let presetManager: any PresetManager
    private let platePresets: PresetsApplier
    /// iOS: the presets of a project that opens, which leave its towers and objects where the file puts them.
    private let projectPresets: PresetsApplier
    private let confirmClose: ProjectCloseConfirmation
    private let applicationScope: AppScope
    private let preferences: AppPreferences
    private let stepMeshPrompt: StepMeshPrompt
    private let editPlateObject: EditPlateObjectUseCase
    private let recentProjects: RecentProjects?
    private let texturePrompt: TextureImportPrompt?
    /// Plater::load_gcode() of a G-code file Open Project picked, and the G-code of an exported file's plates.
    private let loadGcode: LoadGcodeUseCase?
    /// The MTL files and textures of an OBJ file the user picked, which the document picker leaves out.
    private let objCompanions: ObjCompanionsPrompt?

    public init(
        importModel: ImportModelUseCase,
        inspector: any PlateInspector,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        placePlateObjects: PlacePlateObjectsUseCase,
        presetManager: any PresetManager,
        platePresets: @escaping PresetsApplier,
        confirmClose: @escaping ProjectCloseConfirmation,
        applicationScope: AppScope,
        preferences: AppPreferences,
        stepMeshPrompt: StepMeshPrompt,
        editPlateObject: EditPlateObjectUseCase,
        recentProjects: RecentProjects? = nil,
        texturePrompt: TextureImportPrompt? = nil,
        loadGcode: LoadGcodeUseCase? = nil,
        objCompanions: ObjCompanionsPrompt? = nil,
        projectPresets: PresetsApplier? = nil
    ) {
        self.importModel = importModel
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.placePlateObjects = placePlateObjects
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.projectPresets = projectPresets ?? platePresets
        self.confirmClose = confirmClose
        self.applicationScope = applicationScope
        self.preferences = preferences
        self.stepMeshPrompt = stepMeshPrompt
        self.editPlateObject = editPlateObject
        self.recentProjects = recentProjects
        self.texturePrompt = texturePrompt
        self.loadGcode = loadGcode
        self.objCompanions = objCompanions
    }

    public func callAsFunction(_ reference: ExternalDocumentReference) { callAsFunction([reference]) }

    /// Plater::add_file() of the documents the user picked at once; without
    /// [addFile], Plater::load_files() of files handed over, which joins no
    /// model to the recent files and names no project.
    public func callAsFunction(_ references: [ExternalDocumentReference], addFile: Bool = true) {
        if references.isEmpty { return }
        // MainFrame::can_add_models(): no model joins a G-code file or an exported file the preview shows.
        if addFile && repository.state.value.previewOnly != nil {
            repository.update { $0.plateNotices = $0.plateNotices + [Self.cannotAddModels] }
            return
        }
        if !start() { return }
        applicationScope.launch {
            var picked: [(ExternalDocumentReference, ImportedModelFile)] = []
            let imports = await self.importModel(references)
            for (reference, imported) in zip(references, imports) {
                switch imported {
                case .failure(let failure):
                    self.finish(.failure(ModelLoadOutcome.Failure(message: failure.message)))
                    return
                case .success(let success):
                    picked.append((reference, success.model))
                }
            }
            for (reference, model) in picked { await self.objCompanions?.complete(model.path, model.displayName, reference) }
            if Task.isCancelled { return }
            let projects = picked.filter { _, model in model.path.value.lowercased().hasSuffix(".3mf") }
            let models = picked.filter { pick in !projects.contains { $0 == pick } }
            // add_file(): with "Add STL/STEP files to recent files list" the models join the recent files once they load.
            let recentModels = addFile && self.preferences[AppConfigKeys.recentModels] == "true" ? models.map { $0.0 } : []
            if projects.isEmpty && models.count > 1 && models.contains(where: { _, model in model.path.value.wholeMatch(of: Self.bundleFiles) != nil }) {
                // load_files()'s pattern_bundle: with an AMF file among several, every
                // file loads one by one, asking nothing of one object of parts.
                let (document, model) = picked[0]
                let loads = models.map { reference, file in
                    ImportFiles(files: [file.path], recentModels: [reference].filter { recentModels.contains($0) })
                }
                await self.load(
                    loads[0],
                    ImportBatch(rest: Array(loads.dropFirst()), document: document, displayName: model.displayName, namesProject: addFile),
                    [:],
                    []
                )
            } else if projects.isEmpty {
                // LoadFilesType::SingleOther, and MultipleOther: the files load together,
                // asking whether they make one object; a plate without a name takes the first one's.
                let (document, model) = picked[0]
                let files = ImportFiles(files: models.map { $0.1.path }, askMulti: models.count > 1, recentModels: recentModels)
                await self.load(files, ImportBatch(document: document, displayName: model.displayName, namesProject: addFile), [:], [])
            } else {
                // Single3MF, Multiple3MF and Multiple3MFOther: the first 3MF file opens
                // as open_3mf_file() opens it, then the other 3MF files and the other
                // files load as geometry. The other 3MF files load one by one, as the
                // engine loads a 3MF file only on its own.
                let (document, project) = projects[0]
                let rest = projects.dropFirst().map { ImportFiles(file: $0.1.path) } +
                    (models.isEmpty ? [] : [ImportFiles(files: models.map { $0.1.path }, recentModels: recentModels)])
                await self.open3mf(project.path, ImportBatch(rest: rest, document: document, displayName: project.displayName))
            }
        }
    }

    /// Plater::preview_zip_archive()'s loads of the files unzipped from an
    /// archive, which stay in app storage: one project among them opens as a
    /// 3MF file dropped on the window does, and the models load after it as
    /// geometry; with no project, or several, every file loads as geometry,
    /// the projects one by one and the models together. None asks whether the
    /// models make one object of several parts.
    public func loadUnzipped(_ projects: [ModelPath], _ models: [ModelPath]) {
        if (projects.isEmpty && models.isEmpty) || !start() { return }
        // pattern_bundle: with an AMF file among them, the models load one by one.
        let modelFiles: [ImportFiles] = if models.count > 1 && models.contains(where: { $0.value.wholeMatch(of: Self.bundleFiles) != nil }) {
            models.map { ImportFiles(file: $0) }
        } else {
            models.isEmpty ? [] : [ImportFiles(files: models)]
        }
        applicationScope.launch {
            if let single = projects.count == 1 ? projects[0] : nil {
                await self.open3mf(single, ImportBatch(rest: modelFiles, displayName: Self.substringAfterLast(single.value, "/")))
            } else {
                let loads = projects.map { ImportFiles(file: $0) } + modelFiles
                await self.load(loads[0], ImportBatch(rest: Array(loads.dropFirst())), [:], [])
            }
        }
    }

    /// open_3mf_file(): "Ask When Relevant" asks only over a plate with objects.
    private func open3mf(_ path: ModelPath, _ picked: ImportBatch) async {
        let setting = preferences[AppConfigKeys.projectLoadBehaviour]
        let relevant = !repository.state.value.objects.isEmpty && setting == AppConfigKeys.askWhenRelevant
        // determine_load_type()
        switch relevant ? AppConfigKeys.alwaysAsk : setting {
        case AppConfigKeys.loadGeometryOnly:
            await load(ImportFiles(file: path), picked, [:], [])
        case AppConfigKeys.alwaysAsk:
            repository.update { state in
                state.projectDrop = path
                state.projectDropBatch = picked
            }
        default:
            await openProject(path, picked)
        }
    }

    /// Open Project: Plater::load_project() of the file the user picked.
    public func openProject(_ reference: ExternalDocumentReference) { loadProject(reference) }

    /// MainFrame::open_recent_project(): Plater::load_project() of a file of the
    /// home page's list, a 3MF file or a model file, which the list holds with
    /// "Add STL/STEP files to recent files list".
    public func openRecent(_ reference: ExternalDocumentReference) { loadProject(reference) }

    private func loadProject(_ reference: ExternalDocumentReference) {
        if !start() { return }
        applicationScope.launch {
            switch await self.importModel(reference) {
            case .failure(let imported):
                self.finish(.failure(ModelLoadOutcome.Failure(message: imported.message)))
            case .success(let imported):
                if let loadGcode = self.loadGcode, imported.model.displayName.wholeMatch(of: Self.gcodeFiles) != nil {
                    // The file dialog takes any file: a G-code file opens as Plater::load_files() opens a dropped one.
                    self.repository.update { $0.importing = false }
                    await loadGcode.load(reference, imported.model)
                } else {
                    await self.loadProject(imported.model.path, ImportBatch(document: reference, displayName: imported.model.displayName))
                }
            }
        }
    }

    /// Plater::load_project(): once the project before let it go
    /// (close_with_confirm), determine_load_type() of the Preferences' "Load
    /// behaviour" decides how the file loads: as geometry only, as the user
    /// chooses in ProjectDropDialog ([openAs]), or otherwise as a project, with
    /// "Ask When Relevant" too. Either way it takes the plate's place
    /// ([replacePlate]) and the project goes by the file's name.
    private func loadProject(_ path: ModelPath, _ picked: ImportBatch) async {
        guard await confirmClose(false) else {
            repository.update { $0.importing = false }
            return
        }
        if let document = picked.document {
            await objCompanions?.complete(path, picked.displayName ?? path.value.components(separatedBy: "/").last ?? path.value, document)
            if Task.isCancelled { return }
        }
        var batch = picked
        batch.loadProject = true
        switch preferences[AppConfigKeys.projectLoadBehaviour] {
        case AppConfigKeys.loadGeometryOnly:
            var geometry = batch
            geometry.load = .geometry
            await replacePlate(path, geometry)
        case AppConfigKeys.alwaysAsk:
            repository.update { state in
                state.projectDrop = path
                state.projectDropBatch = batch
            }
        default:
            var project = batch
            project.load = .project
            await replacePlate(path, project)
        }
    }

    /// load_project()'s reset() and load_files(): the plate is emptied
    /// (Plater::priv::reset(), which takes away the presets the project before
    /// brought) and the file loads. A 3MF file that opens as a project takes
    /// those presets away itself as it brings its own.
    private func replacePlate(_ path: ModelPath, _ batch: ImportBatch) async {
        if batch.load != .project || !path.value.lowercased().hasSuffix(".3mf") {
            let before = repository.state.value.profiles
            let presets = await presetManager.resetProjectPresets()
            if case .success(let reset) = presets { repository.update { $0.presets = reset.presets } }
            await platePresets(before, presets)
        }
        await load(ImportFiles(file: path), batch, [:], [])
    }

    /// Plater::load_project() of a backup with its origin (LoadStrategy::Restore):
    /// the project loads under the name of the document it came from, or as
    /// "Untitled" when it had none, and stays unsaved. The app has just
    /// started, so no project before asks anything.
    public func restoreProject(_ backup: ProjectBackup) async {
        if !start() { return }
        let document = backup.origin.document
        let batch = ImportBatch(
            load: .project,
            chosen: true,
            document: document,
            // The project's name is its document's without ".3mf" (projectNameOf).
            displayName: backup.origin.name.flatMap { document != nil ? $0 : nil }.map { "\($0).3mf" },
            restore: true
        )
        await load(ImportFiles(file: backup.file), batch, [:], [])
    }

    /// Plater::load_project(): the questions of the project before, then the
    /// load. A project the user keeps from opening leaves the other files of
    /// the batch to load, as add_file() goes on with them.
    private func openProject(_ path: ModelPath, _ picked: ImportBatch, chosen: Bool = false) async {
        guard await confirmClose(false) else {
            if picked.rest.isEmpty {
                repository.update { $0.importing = false }
            } else {
                await load(picked.rest[0], picked.next(picked.loaded), [:], [])
            }
            return
        }
        var project = picked
        project.load = .project
        project.chosen = chosen
        await load(ImportFiles(file: path), project, [:], [])
    }

    /// ProjectDropDialog's choice for the 3MF file that waits; null cancels its
    /// load, and the other files of the batch load still, as add_file() goes on.
    /// The file load_project() asked about takes the plate's place either way,
    /// the project before having let it go already.
    public func openAs(_ load: ModelLoad?) {
        var source: ModelPath?
        var picked = ImportBatch()
        repository.update { state in
            source = state.projectDrop
            picked = state.projectDropBatch
            if source == nil { return }
            state.projectDrop = nil
            state.projectDropBatch = ImportBatch()
            if load == nil { state.importing = !picked.rest.isEmpty }
        }
        guard let path = source else { return }
        guard let load else {
            if !picked.rest.isEmpty {
                applicationScope.launch { [picked] in await self.load(picked.rest[0], picked.next(picked.loaded), [:], []) }
            }
            return
        }
        applicationScope.launch { [picked] in
            if picked.loadProject {
                var chosen = picked
                chosen.load = load
                chosen.chosen = true
                await self.replacePlate(path, chosen)
            } else if load == .project {
                await self.openProject(path, picked, chosen: true)
            } else {
                var chosen = picked
                chosen.load = load
                chosen.chosen = true
                await self.load(ImportFiles(file: path), chosen, [:], [])
            }
        }
    }

    /// MenuFactory::append_submenu_add_handy_model(): the files of [model] load
    /// one after another as Plater::load_files() loads several, the plate is
    /// then arranged for the models that ask for it (ArrangeJob from the menu),
    /// and Orca String Hell ends with OrcaSlicer's suggestion.
    public func handy(_ model: HandyModel) {
        if !start() { return }
        applicationScope.launch {
            var files: [ModelPath?] = []
            for file in model.files {
                files.append(await self.inspector.handyModel(file: file))
            }
            guard let first = files.first ?? nil, !files.contains(where: { $0 == nil }) else {
                self.finish(.failure(ModelLoadOutcome.Failure(message: "\(model.label) is not among OrcaSlicer's handy models")))
                return
            }
            let batch = ImportBatch(
                rest: files.dropFirst().compactMap { $0 }.map { ImportFiles(file: $0) },
                arrange: model.arrangeAfterImport,
                suggestTopSurface: model.suggestsTopSurface
            )
            await self.load(ImportFiles(file: first), batch, [:], [])
        }
    }

    /// The plate starts loading unless it is busy or has no presets yet.
    private func start() -> Bool {
        var started = false
        repository.update { state in
            started = !state.busy && state.profiles != nil
            if started {
                state.importing = true
                state.problem = nil
            }
        }
        return started
    }

    /// The answer to the question the load asked, with the state of its check
    /// box when it has one: the files load again with every answer so far.
    public func answer(_ yes: Bool, _ checked: Bool = false) {
        var pending: PendingPlateQuestion?
        repository.update { state in
            pending = state.plateQuestion.flatMap { question in if case .import = question.request { question } else { nil } }
            if pending != nil { state.plateQuestion = nil }
        }
        guard let question = pending else { return }
        guard case .import(let request) = question.request else { preconditionFailure("The question of a load") }
        let dialog = question.question
        var answers = question.answers
        answers[dialog.id] = yes
        if dialog.checkbox != nil { answers[dialog.checkboxAnswer] = checked }
        applicationScope.launch { [answers] in await self.load(request.files, request.batch, answers, question.shown) }
    }

    /// The Cancel of load_files()'s ProgressDialog: the load stops at its next
    /// update, adds nothing and tells of no error, and the files of the batch
    /// after it do not load.
    public func cancelLoad() {
        if repository.state.value.loadProgress != nil { inspector.cancelLoad() }
    }

    private func load(_ files: ImportFiles, _ batch: ImportBatch, _ answers: LinkedHashMap<String, Bool>, _ shown: [SettingsDialog]) async {
        let state = repository.state.value
        guard let profiles = state.profiles else {
            finish(.failure(ModelLoadOutcome.Failure(message: "No printer is set up")))
            return
        }
        let prefix = sceneFiles.newImportPrefix()
        // Plater::load_project() resets the plate before the project loads.
        let plate = batch.load == .project || batch.loadProject ? [] : state.objects.map { $0.placed() }
        // load_files()'s ProgressDialog names a restored backup after its origin (real_filename).
        let restoredName = batch.displayName.flatMap { batch.restore ? $0 : nil }
        let outcome = await inspector.load(
            sources: files.files,
            profiles: profiles,
            plate: plate,
            prefix: prefix,
            answers: answers,
            load: batch.load,
            chosen: batch.chosen,
            stepMeshes: batch.stepMeshes,
            askMulti: files.askMulti,
            textures: batch.textures
        ) { percent, file in
            self.repository.update { $0.loadProgress = LoadProgress(percent: percent, file: restoredName ?? file) }
        }
        // Kotlin's catch of the CancellationException the load threw, which it rethrows.
        if Task.isCancelled {
            sceneFiles.deleteImport(prefix: prefix)
            return
        }
        switch outcome {
        // TextureImportDialog shows the meshes the load wrote for it until it ends.
        case .success, .texture: break
        default: sceneFiles.deleteImport(prefix: prefix)
        }
        // The progress dialog closes while a dialog of the load asks.
        switch outcome {
        case .stepMesh, .texture: repository.update { $0.loadProgress = nil }
        default: break
        }
        if case .stepMesh(let stepMesh) = outcome {
            // StepMeshDialog for the STEP file that asked. Its Cancel fails that file
            // alone, with no error (is_user_cancel): the other files of the load
            // load, and the loads after it.
            guard let options = await stepMeshPrompt.ask(files.files.getOrNull(stepMesh.file) ?? files.first, stepMesh.options) else {
                let others = files.files.enumerated().filter { index, _ in index != stepMesh.file }.map { $0.element }
                if !others.isEmpty {
                    var remaining = files
                    remaining.files = others
                    await load(remaining, batch, answers, shown)
                } else if !batch.rest.isEmpty {
                    await load(batch.rest[0], batch.next(batch.loaded), [:], [])
                } else {
                    repository.update { $0.importing = false }
                }
                return
            }
            var meshed = batch
            meshed.stepMeshes[stepMesh.file] = options
            await load(files, meshed, answers, shown)
            return
        }
        if case .texture(let texture) = outcome {
            // TextureImportDialog for the file that asked. Closing it cancels the
            // load as the progress dialog's Cancel does (load_files() returns
            // empty_result); its other answers load the file again.
            let source = files.files.getOrNull(texture.file) ?? files.first
            let choice = if let texturePrompt { await texturePrompt.ask(source, texture.question) } else { TextureImportChoice?.some(TextureImportChoice(answer: .skipped)) }
            sceneFiles.deleteImport(prefix: prefix)
            // Kotlin's ask() throws for a cancelled load, past its finally.
            if Task.isCancelled { return }
            guard let choice else {
                await inspector.releaseTextures()
                finish(.cancelled(ModelLoadOutcome.Cancelled(notices: texture.notices)), files, batch, answers, shown)
                return
            }
            var textured = batch
            textured.textures[texture.file] = choice
            await load(files, textured, answers, shown)
            return
        }
        // The presets the load selected (a project's, or more filaments for a
        // 3MF file's objects) reach the plate together with its objects, so no
        // request asks the engine for the presets before.
        let presets: PresetsOutcome? = if case .success(let success) = outcome, success.presetsChanged { await presetManager.presets() } else { nil }
        finish(outcome, files, batch, answers, shown, presets)
    }

    /// The load asks again what it asked before, and shows its message boxes
    /// again: each shows once. A load of a batch goes on with the next one,
    /// and the last one ends the batch. Files the user wants as objects that
    /// keep their places loaded as one object, which is then split into them
    /// (split_object() after load_model_objects()).
    private func finish(
        _ outcome: ModelLoadOutcome,
        _ files: ImportFiles? = nil,
        _ batch: ImportBatch = ImportBatch(),
        _ answers: LinkedHashMap<String, Bool> = [:],
        _ shown: [SettingsDialog] = [],
        _ presets: PresetsOutcome? = nil
    ) {
        var next: ImportBatch?
        var done = false
        var before: SlicingProfileSelection?
        var split: ScenePath?
        var exportedPlates: [OutputPath?]?
        // Plater::load_project() of a project that is no restored backup.
        let opensProject: Bool = if case .success(let success) = outcome {
            !batch.restore && (success.project != nil || batch.load == .project || batch.loadProject)
        } else {
            false
        }
        repository.update { state in
            next = nil
            done = false
            split = nil
            exportedPlates = nil
            before = state.profiles
            let notices = outcome.notices.filter { !shown.contains($0) }
            var informed = state
            informed.plateNotices = state.plateNotices + notices
            if case .success(let selected) = presets { informed.presets = selected.presets }
            informed.loadProgress = nil
            switch outcome {
            case .success(let success):
                // ModelObject::input_file: the document the objects came from; a
                // restored backup's objects come from its origin (load_files()'s real_filename).
                // The objects of several files each come from their own.
                let inputName = batch.displayName.flatMap { batch.restore ? $0 : nil } ?? Self.substringAfterLast(files?.first.value ?? "", "/")
                let added = success.objects.map { $0.toPlateObject($0.inputFile.ifEmpty(inputName)) }
                // load_files() selects every object it added.
                let loaded = batch.loaded.union(added.allCopies())
                if !batch.rest.isEmpty { next = batch.next(loaded) } else { done = true }
                if success.splitToObjects { split = added.count == 1 ? added[0].mesh : nil }
                if let project = success.project {
                    // Plater::load_project(): the project takes the plate's place with
                    // its plates, the first one current (load_from_3mf_structure), and
                    // its "Load Project" snapshot (a ProjectSeparator) clears Undo; it
                    // goes by the file's name, is saved into it again and is not dirty.
                    let projectPlates = project.plates.map { plate in
                        PartPlate(name: plate.name, locked: plate.locked, settings: plate.settings, layerGcodes: plate.layerGcodes)
                    }
                    let plates = projectPlates.isEmpty ? [PartPlate()] : projectPlates
                    // load_files(): a project of no objects whose plates carry their G-code
                    // is the exported file (m_exported_file), shown in the Preview from its
                    // first such plate; the plates' G-code is read once it stands.
                    let exported = added.isEmpty && loadGcode != nil && project.plates.contains { $0.gcode != nil }
                    if exported { exportedPlates = project.plates.map { $0.gcode } }
                    let first = exported ? (project.plates.firstIndex(where: { $0.gcode != nil }) ?? -1) : 0
                    var loaded = informed
                    loaded.importing = !batch.rest.isEmpty || exported
                    loaded.objects = added
                    // load_files() selects what it added only without load_config.
                    loaded.selectedInstances = []
                    loaded.selectedPart = nil
                    loaded.selectedRange = nil
                    loaded.simplifyTarget = nil
                    loaded.plates = plates
                    loaded.currentPlate = first
                    loaded.plateSettings = plates[first].settings
                    loaded.layerGcodes = plates[first].layerGcodes
                    // Plater::load_project()
                    loaded.paPattern = nil
                    loaded.previewOnly = exported
                        ? PreviewOnly(
                            kind: .exportedFile,
                            fileName: batch.displayName ?? "",
                            document: batch.document,
                            slicedPlates: project.plates.filter { $0.gcode != nil }.count
                        )
                        : nil
                    loaded.history = PlateHistory()
                    // Plater::priv::reset()
                    loaded.projectResets = state.projectResets + 1
                    loaded.result = nil
                    // ParamsPanel::switch_to_object_if_has_object_configs()
                    loaded.settingsScope = informed.hasObjectConfigs(added) ? .object : state.settingsScope
                    var opened = loaded.projectBaseline()
                    opened.name = batch.displayName.map(projectNameOf)
                    opened.document = batch.document
                    opened.info = project.info
                    // dirty_state.update_from_undo_redo_stack(true): a restored project is unsaved.
                    if batch.restore { opened.baseline = ProjectContent() }
                    loaded.project = opened
                    state = loaded
                } else if batch.load == .project || batch.loadProject {
                    // Plater::load_project() of a file that brings no project, such
                    // as a model file of the recent files or a 3MF file as geometry
                    // only: the reset plate holds the file's objects alone
                    // (Plater::priv::reset()), Undo starts afresh, and the project
                    // goes by the file's name. Orca saves the project of a model
                    // file beside it as a 3MF file; the document of a model takes
                    // no project, so Save asks for one.
                    let settings = state.projectConfigSettings()
                    let document = batch.displayName?.lowercased().hasSuffix(".3mf") == true ? batch.document : nil
                    var loaded = informed
                    loaded.importing = !batch.rest.isEmpty
                    loaded.objects = added
                    // Plater::load_project() loads with load_config: nothing is selected.
                    loaded.selectedInstances = []
                    loaded.selectedPart = nil
                    loaded.selectedRange = nil
                    loaded.simplifyTarget = nil
                    loaded.plates = [PartPlate(settings: settings)]
                    loaded.currentPlate = 0
                    loaded.plateSettings = settings
                    loaded.layerGcodes = []
                    loaded.paPattern = nil
                    loaded.history = PlateHistory()
                    loaded.projectResets = state.projectResets + 1
                    loaded.result = nil
                    loaded.previewOnly = nil
                    loaded.project = PlateProject(name: batch.displayName.map(projectNameOf), document: document)
                    var opened = loaded.projectBaseline()
                    if batch.restore { opened.baseline = ProjectContent() }
                    loaded.project = opened
                    state = loaded
                } else {
                    // Plater::add_file(): an untitled plate takes the name of the
                    // first model file it loads, a 3MF file's geometry aside.
                    let name = batch.displayName.flatMap { batch.namesProject && !added.isEmpty ? $0 : nil }
                    var named = informed
                    if let name, state.project.name == nil {
                        var project = state.project
                        project.name = projectNameOf(name)
                        named.project = project
                    }
                    // load_files(): "Import Object", once for all its files; the
                    // plate's print leaves the calibration it carried.
                    var imported = added.isEmpty || !batch.loaded.isEmpty ? named : named.recorded()
                    imported.importing = !batch.rest.isEmpty
                    imported.plates = state.plates.enumerated().map { index, plate in
                        if index != state.currentPlate { return plate }
                        var cleared = plate
                        cleared.calibration = nil
                        return cleared
                    }
                    imported.objects = state.objects + added
                    imported.selectedInstances = loaded
                    imported.selectedPart = nil
                    imported.selectedRange = nil
                    imported.result = added.isEmpty ? state.result : nil
                    imported.previewOnly = added.isEmpty ? state.previewOnly : nil
                    state = imported.joiningPlates(added)
                }
            case .question(let question):
                informed.plateQuestion = PendingPlateQuestion(
                    request: .import(PlateRequest.Import(files: files!, batch: batch)),
                    question: question.question,
                    answers: answers,
                    shown: shown + notices
                )
                state = informed
            // load() asked StepMeshDialog before.
            case .stepMesh, .texture:
                informed.importing = false
                state = informed
            // load_files() returned empty_result: nothing of the load joins the
            // plate, the batch ends there, and no error tells of it.
            case .cancelled:
                informed.importing = false
                state = informed
            case .failure(let failure):
                informed.importing = false
                informed.problem = PlateProblem(kind: .importFailed, detail: failure.message)
                state = informed
            }
        }
        let bringsPlates = if case .success(let success) = outcome { success.project != nil } else { false }
        // The plate follows the presets as any change of them: its description, the fit of its objects, the tabs.
        if presets != nil || opensProject {
            applicationScope.launch { [before] in
                if let presets { await (bringsPlates ? self.projectPresets : self.platePresets)(before, presets) }
                // load_project() ends with reset_project_dirty_initial_presets() and
                // up_to_date(true, ...): the project as its load left it, the plates'
                // plate types for the printer included, is the saved one.
                if opensProject {
                    await self.presetManager.updateSavedPresets()
                    self.repository.update { state in
                        var saved = state.withPresetsSaved()
                        saved.project = state.projectBaseline()
                        state = saved
                    }
                }
            }
        }
        // load_model_objects() closes UpdatedItemsInfo, then add_object_to_list()
        // of the last object it loaded tells of a part of a cut with connectors
        // (ObjectList::update_info_items()).
        if case .success(let success) = outcome, let last = success.objects.last {
            let cutPart = last.cutId != nil && !last.parts.isEmpty && last.parts.contains { $0.cutInfo.connector }
            repository.update { state in
                if cutPart {
                    state.cutPartsLoaded = 1
                    state.cutPartsLoads = state.cutPartsLoads + 1
                } else {
                    state.cutPartsLoaded = 0
                }
            }
        }
        // load_files(): GLGizmoSimplify::add_simplify_suggestion_notification() of the
        // objects it loaded; those of objects that are gone no longer show
        // (remove_simplify_suggestion_of_released_objects()).
        if case .success(let success) = outcome {
            let big = success.objects.filter { $0.suggestsSimplify() }.map { $0.instances[0].inspection.mesh }
            if !big.isEmpty {
                repository.update { state in
                    let living = state.simplifySuggestions.filter { mesh in state.objects.withMesh(mesh) != nil }
                    state.simplifySuggestions = Array(LinkedHashSet(living + big))
                }
            }
        }
        // set_project_filename() of a project that opened adds it to the recent files
        // (add_to_recent_projects()), as add_file() adds its models that loaded.
        let exported = exportedPlates
        if case .success(let success) = outcome, !success.objects.isEmpty || exported != nil {
            if batch.load == .project || batch.loadProject {
                if let document = batch.document { recentProjects?([document]) }
            } else {
                if let recentModels = files?.recentModels { recentProjects?(recentModels) }
            }
        }
        if let exported { applicationScope.launch { await self.loadGcode?.loadExportedPlates(exported, batch.displayName ?? "") } }
        if let following = next {
            applicationScope.launch { await self.load(batch.rest[0], following, [:], []) }
        } else if done {
            let state = repository.state.value
            // load_files(): split_object(idx, new_model_auto_drop), which is false here.
            if let split { editPlateObject(split, .splitToObjectsKeepingZ) }
            if batch.arrange && !state.objects.isEmpty {
                placePlateObjects(.arrangePlate(PlateManipulation.ArrangePlate(settings: state.currentArrangeSettings)))
            }
            if batch.suggestTopSurface { suggestTopSurface() }
        }
    }

    /// The handy model Orca String Hell has text embossed on its top: with
    /// "Only one wall on top surfaces" on and a "One Wall Threshold" above 0,
    /// OrcaSlicer suggests setting the threshold to 0.
    private func suggestTopSurface() {
        repository.update { state in
            let values = LinkedHashMap((state.settingsTabs[.print]?.settings?.settings ?? []).map { ($0.key, $0.value) })
            let oneWallTop = values[Self.onlyOneWallTop] == "1"
            let threshold = values[Self.minWidthTopSurface].flatMap { Double($0.hasSuffix("%") ? String($0.dropLast()) : $0) } ?? 0.0
            if !oneWallTop || threshold <= 0.0 || state.plateQuestion != nil { return }
            state.plateQuestion = PendingPlateQuestion(request: .topSurfaceSuggestion, question: Self.topSurfaceSuggestion, answers: [:], shown: [])
        }
    }

    /// Kotlin's substringAfterLast([delimiter]): what follows its last
    /// [delimiter], the whole string without one.
    private static func substringAfterLast(_ string: String, _ delimiter: Character) -> String {
        guard let index = string.lastIndex(of: delimiter) else { return string }
        return String(string[string.index(after: index)...])
    }

    // Computed rather than stored as in Kotlin: Regex is not Sendable.

    /// pattern_bundle of Plater::priv: files that load one by one.
    private static var bundleFiles: Regex<(Substring, Substring)> { #/.*[.](amf|amf[.]xml|zip[.]amf|3mf)/#.ignoresCase() }

    /// pattern_gcode_drop of Plater::load_files().
    private static var gcodeFiles: Regex<(Substring, Substring)> { #/.*[.](gcode|g)/#.ignoresCase() }

    /// Plater::load_files()'s show_info() in the preview-only modes.
    public static let cannotAddModels = SettingsDialog(
        id: "cannot_add_models",
        icon: .info,
        title: [OrcaText(msgid: "Add Models")],
        text: [OrcaText(msgid: "Unable to add models in preview mode")],
        question: false,
        yes: nil,
        no: nil
    )

    public static let onlyOneWallTop = "only_one_wall_top"
    public static let minWidthTopSurface = "min_width_top_surface"

    /// OrcaSlicer's MessageDialog after loading Orca String Hell.
    public static let topSurfaceSuggestion = SettingsDialog(
        id: "top_surface_suggestion",
        icon: .warning,
        title: [OrcaText(msgid: "Suggestion")],
        text: [
            OrcaText(
                msgid: "This model features text embossment on the top surface. For optimal results, it is " +
                    "advisable to set the 'One Wall Threshold (min_width_top_surface)' " +
                    "to 0 for the 'Only One Wall on Top Surfaces' to work best.\n" +
                    "Yes - Change these settings automatically\n" +
                    "No  - Do not change these settings for me"
            ),
        ],
        question: true,
        yes: nil,
        no: nil
    )
}

// AddModelToPlateUseCase's own extensions, which Kotlin declares inside the class.

private extension ImportBatch {
    /// The batch for its next load, with the copies [loaded] so far: add_file()
    /// loads the files after the first as geometry, which name nothing.
    func next(_ loaded: LinkedHashSet<PlateInstanceId>) -> ImportBatch {
        var next = self
        next.rest = Array(rest.dropFirst())
        next.loaded = loaded
        next.stepMeshes = [:]
        next.load = .geometry
        next.chosen = false
        next.displayName = nil
        next.loadProject = false
        return next
    }
}

private extension PlateState {
    /// ParamsPanel::notify_object_config_changed(): an object of [objects] or a
    /// volume of one overrides settings that fall into a category
    /// (SettingsFactory::get_bundle()); with one filament the "Extruders" and
    /// "Wipe options" ones do not count (is_improper_category()).
    func hasObjectConfigs(_ objects: [PlateObject]) -> Bool {
        let definitions = settingsTabs[.print]?.tab?.definitions ?? [:]
        let oneFilament = (presets?.selection.allFilaments.count ?? 1) == 1
        func counts(_ settings: ModelSettings) -> Bool {
            settings.values.keys.contains { key in
                let category = definitions[key]?.category ?? ""
                return !category.isEmpty && !(oneFilament && (category == "Extruders" || category == "Wipe options"))
            }
        }
        return objects.contains { plateObject in
            counts(plateObject.settings) || counts(plateObject.volume.settings) || plateObject.parts.contains { counts($0.settings) }
        }
    }
}
