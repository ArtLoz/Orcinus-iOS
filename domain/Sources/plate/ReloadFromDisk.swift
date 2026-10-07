import CoreConcurrency
import CoreModel
import Foundation
import SlicingAPI
import StorageAPI

/// Plater::priv::reload_from_disk() and reload_all_from_disk(): the volumes
/// that came from a file read it again. A volume's file is a copy the app made
/// of a document, which is read again where the app can still read it, or a
/// file of the device (OrcaSlicer's own models). For a file it can no longer
/// read the user picks one ("Please select a file"): one of the same name
/// stands for it, one of another name replaces the volumes of it when the user
/// agrees ("Do you want to replace it ?", replace_volume_with_stl()); without
/// a pick nothing is reloaded. Each file is read once and every volume it
/// holds a match for takes the new mesh; one Undo step takes it all, and
/// "Error during reload" names the volumes the files had nothing for. A file
/// that cannot be read ends the reload there, as on the desktop.
public final class ReloadFromDiskUseCase: Sendable {
    private let importModel: ImportModelUseCase
    private let sources: any ModelSources
    private let documents: any DocumentAccess
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    private let objColorPrompt: ObjColorPrompt?

    public init(
        importModel: ImportModelUseCase,
        sources: any ModelSources,
        documents: any DocumentAccess,
        inspector: any PlateInspector,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope,
        objColorPrompt: ObjColorPrompt? = nil
    ) {
        self.importModel = importModel
        self.sources = sources
        self.documents = documents
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
        self.objColorPrompt = objColorPrompt
    }

    private let picked = PromptSlot<ExternalDocumentReference>()
    private let replacing = PromptSlot<Bool>()

    /// "Reload from disk" of the object menu: the object's volumes, or of the part menu: the volume at [volume].
    public func callAsFunction(_ mesh: ScenePath, _ volume: Int? = nil) {
        reload { objects in
            let index = objects.firstIndex { $0.mesh == mesh } ?? -1
            // Plater::priv::can_reload_from_disk(): nothing of a cut is reloaded.
            guard let target = objects.getOrNull(index), !target.isCut else { return [] }
            return target.reloadableVolumes().filter { volume == nil || $0 == volume }.map { (index, $0) }
        }
    }

    /// "Reload All" of the plate menu (reload_all_from_disk()): every object's volumes, parts of a cut too.
    public func all() {
        reload { objects in objects.enumerated().flatMap { index, target in target.reloadableVolumes().map { (index, $0) } } }
    }

    /// "Please select a file": the document the user picked; null for Cancel.
    public func pick(_ document: ExternalDocumentReference?) {
        picked.answer(document)
    }

    /// "Do you want to replace it ?"
    public func replace(_ yes: Bool) {
        replacing.answer(yes)
    }

    private func reload(_ volumesOf: ([PlateObject]) -> [(Int, Int)]) {
        var request: ([PlateObject], SlicingProfileSelection, [(Int, Int)])?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            var seen = Set<[Int]>()
            let selected = volumesOf(state.objects)
                .filter { seen.insert([$0.0, $0.1]).inserted }
                .stableSorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
            guard !state.busy, let profiles, !selected.isEmpty, !state.objects.contains(where: { $0.placing }) else {
                return
            }
            request = (state.objects, profiles, selected)
            state.editing = true
            state.problem = nil
        }
        guard let request else { return }
        let (plate, profiles, selected) = request
        applicationScope.launch { [self] in
            var objects = plate
            var notices: [SettingsDialog] = []
            var written: [ScenePath] = []
            // Kotlin's try, whose finally follows it: a return leaves it for what follows.
            func reloading() async {
                let files = selected.map { index, volume in plate[index].volumeInputFile(volume) }
                var inputs: [ReloadSource] = []
                var missing: [String] = []
                // Kotlin's sorted() compares the files' UTF-16 units.
                for file in LinkedHashSet(files).sorted(by: { $0.utf16.lexicographicallyPrecedes($1.utf16) }) {
                    if let source = sourceOf(file) { inputs.append(source) } else { missing.append(file) }
                }
                var replacements: [(String, ExternalDocumentReference)] = []
                while !missing.isEmpty {
                    // ask user to select the missing file
                    let search = missing[missing.count - 1]
                    let name = search.components(separatedBy: "/").last ?? search
                    guard let document = await ask(.pickFile(ReloadPrompt.PickFile(name: name)), picked) else { return }
                    let pickedName = documents.describe(document: document)?.name ?? ""
                    if pickedName.lowercased() == name.lowercased() {
                        inputs.append(.document(ReloadSource.Document(document: document)))
                    } else if await ask(.replace(ReloadPrompt.Replace(name: name)), replacing) == true {
                        replacements.append((search, document))
                    }
                    missing.removeLast()
                }

                var failed: [String] = []
                // load one file at a time
                reading: for input in LinkedHashSet(inputs) {
                    let path: ModelPath
                    switch input {
                    case .file(let file):
                        path = file.path
                    case .document(let document):
                        guard case .success(let imported) = await importModel(document.document) else { break reading }
                        path = imported.model.path
                    }
                    // obj_color_fun: ObjColorDialog once for the file, which every object reads alike.
                    var objColor: ObjColorChoice?
                    for (index, volumes) in LinkedHashMap(grouping: selected, by: { $0.0 }).mapValues({ $0.map { $0.1 } }) {
                        let prefix = sceneFiles.newImportPrefix()
                        // Kotlin turns an exception of the engine into a Failure; the Swift port throws none.
                        var outcome = await inspector.reloadVolumes(
                            plate: objects.map { $0.placed() }, index: index, volumes: volumes, source: path, profiles: profiles, prefix: prefix, objColor: objColor
                        )
                        if case .objColors(let colors) = outcome {
                            objColor = await objColorPrompt?.ask(path, colors.question) ?? ObjColorChoice()
                            outcome = await inspector.reloadVolumes(
                                plate: objects.map { $0.placed() }, index: index, volumes: volumes, source: path, profiles: profiles, prefix: prefix,
                                objColor: objColor
                            )
                        }
                        // error while loading
                        guard case .success(let loaded) = outcome else {
                            sceneFiles.deleteImport(prefix: prefix)
                            break reading
                        }
                        failed += loaded.failed
                        guard loaded.objects.count == 1 else {
                            sceneFiles.deleteImport(prefix: prefix)
                            continue
                        }
                        let reloaded = loaded.objects[0].toPlateObjectOf(objects[index])
                        written.append(prefix)
                        objects = objects.enumerated().map { at, target in at == index ? reloaded : target }
                    }
                }

                for (search, document) in replacements {
                    guard case .success(let imported) = await importModel(document) else { continue }
                    let path = imported.model.path
                    for (index, volume) in selected {
                        if objects[index].volumeInputFile(volume).lowercased() != search.lowercased() { continue }
                        let prefix = sceneFiles.newImportPrefix()
                        // Kotlin turns an exception of the engine into a Failure; the Swift port throws none.
                        let outcome = await inspector.replaceVolume(
                            plate: objects.map { $0.placed() }, index: index, volume: volume, source: path, profiles: profiles, prefix: prefix
                        )
                        notices += outcome.notices
                        guard case .success(let loaded) = outcome, loaded.objects.count == 1 else {
                            sceneFiles.deleteImport(prefix: prefix)
                            break
                        }
                        let replaced = loaded.objects[0].toPlateObjectOf(objects[index])
                        written.append(prefix)
                        objects = objects.enumerated().map { at, target in at == index ? replaced : target }
                    }
                }

                if !failed.isEmpty {
                    notices.append(
                        SettingsDialog(
                            id: "reload_failed",
                            icon: .warning,
                            title: [OrcaText(msgid: "Error during reload")],
                            // The desktop app names a file by its path; the app's files are copies it made.
                            text: [
                                OrcaText(msgid: "Unable to reload:"),
                                OrcaText(msgid: "%s", args: ["\n" + failed.map { ($0.components(separatedBy: "/").last ?? $0) + "\n" }.joined()]),
                            ],
                            question: false,
                            yes: nil,
                            no: nil
                        )
                    )
                }
            }
            await reloading()
            // Kotlin's finally.
            // The colours kept for ObjColorDialog go with the reload.
            await inspector.releaseObjColors()
            let changed = objects != plate
            repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + notices
                // Every object as the plate had it is still there, unless it went meanwhile.
                if !changed || plate.contains(where: { before in !state.objects.contains { $0.mesh == before.mesh } }) {
                    state = done
                } else {
                    let meshes = LinkedHashMap(zip(plate, objects).map { before, after in (before.mesh, after.mesh) })
                    var reloaded = done.recorded()
                    reloaded.objects = objects
                    reloaded.selectedInstances = LinkedHashSet(
                        state.selectedInstances.map { id in
                            var id = id
                            id.mesh = meshes[id.mesh] ?? id.mesh
                            return id
                        }
                    )
                    reloaded.selectedPart = state.selectedPart.map { part in
                        var part = part
                        part.mesh = meshes[part.mesh] ?? part.mesh
                        return part
                    }
                    reloaded.selectedRange = nil
                    reloaded.result = nil
                    state = reloaded
                }
            }
            if changed && repository.state.value.objects != objects { written.forEach { sceneFiles.deleteImport(prefix: $0) } }
        }
    }

    /// Where the file a volume came from is read again: the document the app
    /// copied it from while the app can read it, or the file itself on the
    /// device; null for a file the app can no longer read (fs::exists()).
    private func sourceOf(_ file: String) -> ReloadSource? {
        guard let document = sources.documentOf(file: file) else {
            return sources.isFile(file: file) ? .file(ReloadSource.File(path: ModelPath(file))) : nil
        }
        return documents.describe(document: document) != nil ? .document(ReloadSource.Document(document: document)) : nil
    }

    /// A question of the reload waits on the plate for its answer.
    private func ask<T: Sendable>(_ prompt: ReloadPrompt, _ slot: PromptSlot<T>) async -> T? {
        repository.update { $0.reloadPrompt = prompt }
        let answer = await slot.ask()
        repository.update { if $0.reloadPrompt == prompt { $0.reloadPrompt = nil } }
        return answer
    }

    private enum ReloadSource: Hashable, Sendable {
        case document(Document)
        case file(File)

        struct Document: Hashable, Sendable {
            var document: ExternalDocumentReference
        }

        struct File: Hashable, Sendable {
            var path: ModelPath
        }
    }
}
