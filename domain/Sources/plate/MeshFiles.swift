// Port of :domain plate/MeshFiles.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// "Export as one STL" and "Export as one DRC" (Plater::export_stl): the object
/// with the [mesh] file, whole, is written into the document the user picked.
/// The plate shows why it failed, and OrcaSlicer's notification when only the
/// positive volumes could be written.
public final class ExportObjectMeshUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let documents: DocumentExport
    private let repository: PlateRepository

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, documents: DocumentExport, repository: PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.documents = documents
        self.repository = repository
    }

    public func callAsFunction(_ mesh: ScenePath, _ format: MeshFormat, _ document: ExternalDocumentReference) async -> Bool {
        let state = repository.state.value
        let index = state.objects.firstIndex { $0.mesh == mesh } ?? -1
        let profiles = state.profiles
        guard index >= 0, let profiles else { return false }
        let prefix = sceneFiles.newImportPrefix()
        let file = ScenePath("\(prefix.value)-export.\(format.extension)")
        defer { sceneFiles.deleteImport(prefix: prefix) }
        let outcome = await inspector.exportMesh(plate: state.objects.map { $0.placed() }, index: index, format: format, profiles: profiles, path: file)
        // Kotlin's CancellationException leaves through the finally.
        if Task.isCancelled { return false }
        let problem: PlateProblem?
        switch outcome {
        case .failure(let failure):
            problem = PlateProblem(kind: .exportFailed, detail: failure.message)
        case .success(let success):
            if !(await documents.copyTo(path: file.value, document: document)) {
                problem = PlateProblem(kind: .exportFailed)
            } else if success.warning != nil {
                problem = PlateProblem(kind: .exportWithoutNegativeVolumes)
            } else {
                problem = nil
            }
        }
        if Task.isCancelled { return false }
        if let problem { repository.update { $0.problem = problem } }
        return problem?.kind != .exportFailed
    }
}

/// The File menu's "Export all objects as one STL" and "as one DRC", and "as
/// STLs" and "as DRCs" (Plater::export_stl(false, false, multi_stls)): every
/// object of the plate, every copy where it stands, merged into the document
/// the user picked; or each object in a file of its own in the folder the user
/// picked, named after the object as get_save_file() names it ("name.stl",
/// then "name(1).stl" and on while the folder has the name). The plate shows
/// why it failed, and OrcaSlicer's notification when only the positive
/// volumes could be written.
public final class ExportPlateMeshesUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let documents: DocumentExport
    private let folders: DocumentFolders
    private let repository: PlateRepository

    public init(
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        documents: DocumentExport,
        folders: DocumentFolders,
        repository: PlateRepository
    ) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.documents = documents
        self.folders = folders
        self.repository = repository
    }

    /// Plater::priv::get_export_file_path(): an STL file is named after the
    /// project; a Draco file as exportFileBase() names it; [untitled] for none.
    public func suggestedName(_ format: MeshFormat, _ untitled: String) -> String {
        let state = repository.state.value
        let base = switch format {
        case .stl: state.project.name ?? untitled
        case .drc: state.exportFileBase() ?? untitled
        }
        return "\(base).\(format.extension)"
    }

    /// Every object, or with [selection] every copy of the selected objects
    /// (export_stl(false, true)), merged into [document]; false when nothing
    /// was written.
    public func toDocument(_ format: MeshFormat, _ document: ExternalDocumentReference, selection: Bool = false) async -> Bool {
        await export(format, multi: false, selection) { _, file in await documents.copyTo(path: file.value, document: document) }
    }

    /// Every object, or every selected copy, into a file of its own in [folder]; false when not every file was written.
    public func toFolder(_ format: MeshFormat, _ folder: ExternalDocumentReference, selection: Bool = false) async -> Bool {
        await export(format, multi: true, selection) { outcome, _ in
            for mesh in outcome.files {
                // get_save_file(): the object's name, numbered while the folder has it.
                var name = "\(mesh.name).\(format.extension)"
                var number = 1
                while await folders.find(folder: folder, name: name) != nil {
                    if Task.isCancelled { return false }
                    name = "\(mesh.name)(\(number)).\(format.extension)"
                    number += 1
                }
                if Task.isCancelled { return false }
                let document = await folders.create(folder: folder, name: name, mimeType: Self.meshMimeType)
                if Task.isCancelled { return false }
                guard let document, await documents.copyTo(path: mesh.path.value, document: document) else { return false }
            }
            return true
        }
    }

    private func export(
        _ format: MeshFormat,
        multi: Bool,
        _ selection: Bool,
        _ deliver: (MeshExportOutcome.Success, ScenePath) async -> Bool
    ) async -> Bool {
        let state = repository.state.value
        let profiles = state.profiles
        // Selection::get_selected_object_instances() of the objects the selection holds whole.
        let copies: [SelectedCopy] = if !selection {
            []
        } else {
            state.selectedCopies().map { id in
                SelectedCopy(objectIndex: state.objects.firstIndex { $0.mesh == id.mesh } ?? -1, instanceIndex: id.instance)
            }
        }
        // MainFrame::can_export_model()
        guard !state.objects.isEmpty, let profiles, !(selection && copies.isEmpty) else { return false }
        let prefix = sceneFiles.newImportPrefix()
        let file = ScenePath("\(prefix.value)-export\(multi ? "" : ".\(format.extension)")")
        defer { sceneFiles.deleteImport(prefix: prefix) }
        let outcome = await inspector.exportMeshes(
            plate: state.objects.map { $0.placed() },
            copies: copies,
            multi: multi,
            format: format,
            profiles: profiles,
            path: file
        )
        // Kotlin's CancellationException leaves through the finally.
        if Task.isCancelled { return false }
        let problem: PlateProblem?
        switch outcome {
        case .failure(let failure):
            problem = PlateProblem(kind: .exportFailed, detail: failure.message)
        case .success(let success):
            if !(await deliver(success, file)) {
                problem = PlateProblem(kind: .exportFailed)
            } else if success.warning != nil {
                problem = PlateProblem(kind: .exportWithoutNegativeVolumes)
            } else {
                problem = nil
            }
        }
        if Task.isCancelled { return false }
        if let problem { repository.update { $0.problem = problem } }
        return problem?.kind != .exportFailed
    }

    private static let meshMimeType = "application/octet-stream"
}

/// "Replace 3D file" (Plater::priv::replace_with_stl): the volume at [volume]
/// (ModelObject::volumes) of the object with the [mesh] file takes the mesh of
/// the document the user picked, as one step of Undo ("Replace with 3D file").
/// The object takes its place in the list and stays selected; the engine's
/// message boxes say why nothing changed.
public final class ReplaceObjectVolumeUseCase: Sendable {
    private let importModel: ImportModelUseCase
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let applicationScope: AppScope
    private let stepMeshPrompt: StepMeshPrompt

    public init(
        importModel: ImportModelUseCase,
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        repository: PlateRepository,
        applicationScope: AppScope,
        stepMeshPrompt: StepMeshPrompt
    ) {
        self.importModel = importModel
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
        self.stepMeshPrompt = stepMeshPrompt
    }

    /// Plater::priv::replace_with_stl() before its file dialog: check_gizmos_closed_except(Undefined).
    public func toolsClosed() -> Bool { repository.gizmosClosed() }

    public func callAsFunction(_ copy: PlateInstanceId, _ volume: Int, _ reference: ExternalDocumentReference) {
        var profiles: SlicingProfileSelection?
        repository.update { state in
            profiles = nil
            let target = state.objects.withMesh(copy.mesh)
            guard !state.busy, state.profiles != nil, let target, !target.placing, (0...target.parts.count).contains(volume) else { return }
            profiles = state.profiles
            state.editing = true
            state.problem = nil
        }
        guard let selection = profiles else { return }
        applicationScope.launch { [self] in
            let imported = await importModel(reference)
            if Task.isCancelled { return }
            let source: ModelPath
            switch imported {
            case .success(let success):
                source = success.model.path
            case .failure(let failure):
                repository.update { state in
                    state.editing = false
                    state.problem = PlateProblem(kind: .importFailed, detail: failure.message)
                }
                return
            }
            let plate = repository.state.value.objects
            let index = plate.firstIndex { $0.mesh == copy.mesh } ?? -1
            let old = plate.getOrNull(index)
            let prefix = sceneFiles.newImportPrefix()
            let outcome: ModelLoadOutcome
            if old == nil {
                outcome = .failure(ModelLoadOutcome.Failure(message: "The object is not on the plate"))
            } else {
                outcome = await replaceVolume(inspector, stepMeshPrompt, plate.map { $0.placed() }, index, volume, source, selection, prefix)
                if Task.isCancelled {
                    sceneFiles.deleteImport(prefix: prefix)
                    repository.update { $0.editing = false }
                    return
                }
            }
            let replaced: PlateObject? =
                if let old, case .success(let success) = outcome, success.objects.count == 1 { success.objects[0].toPlateObjectOf(old) } else { nil }
            if replaced == nil { sceneFiles.deleteImport(prefix: prefix) }
            repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + outcome.notices
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if let replaced, state.objects.withMesh(copy.mesh) != nil {
                    state = done.recorded()
                    state.objects = done.objects.map { $0.mesh == copy.mesh ? replaced : $0 }
                    state.selectedInstances = [PlateInstanceId(mesh: replaced.mesh, instance: Swift.min(copy.instance, replaced.instances.count - 1))]
                    state.selectedPart = nil
                    state.selectedRange = nil
                    state.result = nil
                } else {
                    state = done
                }
            }
        }
    }
}

/// "Replace all with 3D files" (Plater::priv::replace_all_with_stl): every
/// volume of the object — or of every object a plate item of the object list
/// holds — that was read from a file takes the mesh of the file of the same
/// name in the folder the user picked, one after another, each as a step of
/// Undo ("Replace with 3D file"). OrcaSlicer's "Replaced volumes" says which
/// volumes were replaced and why the others were skipped.
public final class ReplaceAllVolumesUseCase: Sendable {
    private let importModel: ImportModelUseCase
    private let folders: DocumentFolders
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let applicationScope: AppScope
    private let stepMeshPrompt: StepMeshPrompt

    public init(
        importModel: ImportModelUseCase,
        folders: DocumentFolders,
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        repository: PlateRepository,
        applicationScope: AppScope,
        stepMeshPrompt: StepMeshPrompt
    ) {
        self.importModel = importModel
        self.folders = folders
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
        self.stepMeshPrompt = stepMeshPrompt
    }

    /// Plater::priv::replace_all_with_stl() before its folder dialog: check_gizmos_closed_except(Undefined).
    public func toolsClosed() -> Bool { repository.gizmosClosed() }

    public func callAsFunction(_ copy: PlateInstanceId, _ folder: ExternalDocumentReference) { replaceAll([copy.mesh], folder) }

    /// The multi-selection menu's item: every volume of the selected objects.
    public func selected(_ folder: ExternalDocumentReference) { replaceAll(repository.state.value.selectedObjectMeshes(), folder) }

    /// The menu of several volumes of one object: the selected volumes alone
    /// (Selection::get_volume_idxs()), in their order in the object.
    public func volumes(_ mesh: ScenePath, _ volumes: [Int], _ folder: ExternalDocumentReference) {
        replaceAll([mesh], folder, Array(Set(volumes)).sorted())
    }

    /// A plate item: the objects whose first copy stands on the plate whole (PartPlate::contain_instance_totally).
    public func onPlate(_ index: Int, _ folder: ExternalDocumentReference) {
        let state = repository.state.value
        replaceAll(state.objects.filter { state.listPlateOf($0) == index }.map(\.mesh), folder)
    }

    private func replaceAll(_ meshes: [ScenePath], _ folder: ExternalDocumentReference, _ volumes: [Int]? = nil) {
        var profiles: SlicingProfileSelection?
        repository.update { state in
            profiles = nil
            let targets = meshes.compactMap { state.objects.withMesh($0) }
            if state.busy || state.profiles == nil || targets.count != meshes.count || targets.contains(where: \.placing) { return }
            profiles = state.profiles
            state.editing = true
            state.problem = nil
        }
        guard let selection = profiles else { return }
        applicationScope.launch { [self] in
            let directory = await folders.displayName(folder: folder)
            // Kotlin's CancellationException comes before its try: no "Replaced volumes".
            if Task.isCancelled { return }
            var status = [OrcaText(msgid: "Replaced with 3D files from directory:\n"), OrcaText(msgid: "%s", args: [directory + "\n\n"])]
            defer {
                repository.update { state in
                    state.editing = false
                    state.plateNotices = state.plateNotices + [
                        SettingsDialog(
                            id: "replaced_volumes",
                            icon: .info,
                            title: [OrcaText(msgid: "Replaced volumes")],
                            text: status,
                            question: false,
                            yes: nil,
                            no: nil
                        ),
                    ]
                }
            }
            for first in meshes {
                await replaceVolumes(first, folder, selection, &status, volumes)
                // Kotlin's CancellationException leaves the loop through the finally.
                if Task.isCancelled { break }
            }
        }
    }

    /// The volumes of the object, one after another; each replaced one gives the object another mesh file.
    private func replaceVolumes(
        _ first: ScenePath,
        _ folder: ExternalDocumentReference,
        _ selection: SlicingProfileSelection,
        _ status: inout [OrcaText],
        _ only: [Int]?
    ) async {
        var mesh = first
        let volumes = (repository.state.value.objects.withMesh(mesh)?.parts.count ?? 0) + 1
        for index in only ?? Array(0..<volumes) {
            guard let target = repository.state.value.objects.withMesh(mesh) else { break }
            // volumeAt() lists the object's own mesh only once the object has parts.
            let part = target.volumeAt(index)
            let inputFile = part?.inputFile ?? (index == 0 ? target.volume.inputFile : "")
            if inputFile.isEmpty { continue }
            let objectName: String = if case .importedModel(let model) = target { model.file.displayName } else { "" }
            let name = (part?.name ?? target.volume.name).ifEmpty(objectName)
            // substringAfterLast('/')
            let fileName = inputFile.lastIndex(of: "/").map { String(inputFile[inputFile.index(after: $0)...]) } ?? inputFile
            let document = await folders.find(folder: folder, name: fileName)
            if Task.isCancelled { return }
            guard let document else {
                status.append(OrcaText(msgid: "✖ Skipped %1%: file does not exist.\n", args: [name]))
                continue
            }
            let replaced = await replace(mesh, index, document, selection)
            if Task.isCancelled { return }
            guard let replaced else {
                status.append(OrcaText(msgid: "✖ Skipped %1%: failed to replace.\n", args: [name]))
                continue
            }
            mesh = replaced
            status.append(OrcaText(msgid: "✔ Replaced %1%.\n", args: [name]))
        }
    }

    /// Plater::priv::replace_volume_with_stl(): the mesh file of the object afterwards; null when nothing changed.
    private func replace(_ mesh: ScenePath, _ volume: Int, _ document: ExternalDocumentReference, _ profiles: SlicingProfileSelection) async -> ScenePath? {
        let imported = await importModel(document)
        if Task.isCancelled { return nil }
        guard case .success(let success) = imported else { return nil }
        let source = success.model.path
        let plate = repository.state.value.objects
        let index = plate.firstIndex { $0.mesh == mesh } ?? -1
        guard let old = plate.getOrNull(index) else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await replaceVolume(inspector, stepMeshPrompt, plate.map { $0.placed() }, index, volume, source, profiles, prefix)
        if Task.isCancelled {
            sceneFiles.deleteImport(prefix: prefix)
            return nil
        }
        let replaced: PlateObject? =
            if case .success(let loaded) = outcome, loaded.objects.count == 1 { loaded.objects[0].toPlateObjectOf(old) } else { nil }
        if replaced == nil { sceneFiles.deleteImport(prefix: prefix) }
        repository.update { state in
            var informed = state
            informed.plateNotices = state.plateNotices + outcome.notices
            if let replaced, state.objects.withMesh(mesh) != nil {
                state = informed.recorded()
                state.objects = informed.objects.map { $0.mesh == mesh ? replaced : $0 }
                state.selectedInstances = LinkedHashSet(
                    informed.selectedInstances.map { $0.mesh == mesh ? PlateInstanceId(mesh: replaced.mesh, instance: $0.instance) : $0 }
                )
                state.selectedPart = nil
                state.selectedRange = nil
                state.result = nil
            } else {
                state = informed
            }
        }
        return replaced?.mesh
    }
}

/// Plater::priv::replace_volume_with_stl(): a STEP file asks StepMeshDialog
/// first; its Cancel replaces nothing, as the desktop app returns false.
private func replaceVolume(
    _ inspector: PlateInspector,
    _ stepMeshPrompt: StepMeshPrompt,
    _ plate: [PlacedModel],
    _ index: Int,
    _ volume: Int,
    _ source: ModelPath,
    _ profiles: SlicingProfileSelection,
    _ prefix: ScenePath
) async -> ModelLoadOutcome {
    let outcome = await inspector.replaceVolume(plate: plate, index: index, volume: volume, source: source, profiles: profiles, prefix: prefix)
    guard case .stepMesh(let stepMesh) = outcome else { return outcome }
    // Kotlin's CancellationException asks nothing more: the caller, which checks it too, cleans up.
    if Task.isCancelled { return outcome }
    guard let options = await stepMeshPrompt.ask(source, stepMesh.options) else {
        return .success(ModelLoadOutcome.Success(objects: [], notices: stepMesh.notices))
    }
    if Task.isCancelled { return outcome }
    return await inspector.replaceVolume(plate: plate, index: index, volume: volume, source: source, profiles: profiles, prefix: prefix, stepMesh: options)
}
