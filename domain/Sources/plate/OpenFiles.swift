import CoreConcurrency
import CoreModel
import Foundation
import StorageAPI

/// Plater::load_files() of file names, which the desktop app runs for files
/// dropped on its window or handed over by the system (GUI_App::MacOpenFiles()),
/// and "Import Zip Archive" (Plater::import_zip_archive()): here the files
/// another app opens with the app or shares with it, and the archive the user
/// picks.
public final class OpenFilesUseCase: Sendable {
    private let documents: any DocumentExport
    private let archives: any ArchiveFiles
    private let addModelToPlate: AddModelToPlateUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// Plater::load_gcode() of a G-code file handed over alone.
    private let loadGcode: LoadGcodeUseCase?

    public init(
        documents: any DocumentExport,
        archives: any ArchiveFiles,
        addModelToPlate: AddModelToPlateUseCase,
        repository: any PlateRepository,
        applicationScope: AppScope,
        loadGcode: LoadGcodeUseCase? = nil
    ) {
        self.documents = documents
        self.archives = archives
        self.addModelToPlate = addModelToPlate
        self.repository = repository
        self.applicationScope = applicationScope
        self.loadGcode = loadGcode
        preview = previewState
    }

    private let previewState = StateFlow<ArchivePreview?>(nil)

    /// The archive whose files FileArchiveDialog offers now; null while none is open.
    public let preview: StateFlow<ArchivePreview?>

    private let reply = PromptSlot<[ArchiveEntry]>()

    /// One batch of files at a time, as the desktop app's modal dialogs take them.
    private let opening = AsyncLock()

    /// The model, project and archive files among [references], by their
    /// names, one after another as the desktop app sorts them; a G-code file
    /// goes alone, and opens on its own (Plater::load_gcode()). The archives
    /// are previewed first and their files picked, then the other files load
    /// as Plater::add_file() loads files picked at once, without joining the
    /// recent files. Models do not join a G-code file or an exported file the
    /// preview shows; a 3MF file opens over it.
    public func open(_ references: [ExternalDocumentReference]) {
        if references.isEmpty { return }
        applicationScope.launch { [self] in
            // Waiting for the plate throws once the task is cancelled, as Kotlin's first() does, which ends the batch.
            try? await opening.withLock {
                var named: [(ExternalDocumentReference, String)] = []
                for reference in references { named.append((reference, await name(reference))) }
                // Kotlin's sortedBy compares the names' UTF-16 units.
                let normal = named.filter { $0.1.wholeMatch(of: Self.modelFiles) != nil }
                    .stableSorted { $0.1.utf16.lexicographicallyPrecedes($1.1.utf16) }
                let gcode = named.filter { $0.1.wholeMatch(of: Self.gcodeFiles) != nil }
                if normal.isEmpty && gcode.isEmpty {
                    // Likely no supported files.
                } else if normal.isEmpty {
                    if gcode.count > 1 {
                        inform(Self.onlyOneGcode)
                    } else if let loadGcode {
                        try await awaitIdle()
                        await loadGcode.load(gcode[0].0)
                        try await awaitIdle()
                    }
                } else if !gcode.isEmpty {
                    inform(Self.gcodeWithModels)
                } else if repository.state.value.previewOnly != nil && !normal.contains(where: { $0.1.lowercased().hasSuffix(Self.threeMf) }) {
                    // LoadFilesType::SingleOther and MultipleOther in m_only_gcode or m_exported_file.
                    notice(AddModelToPlateUseCase.cannotAddModels)
                } else {
                    // The lambda handle_zips(): each archive is previewed, and leaves the files.
                    let zips = normal.filter { $0.1.lowercased().hasSuffix(Self.zip) }
                    let files = normal.filter { !$0.1.lowercased().hasSuffix(Self.zip) }
                    for (zip, zipName) in zips { try await previewArchive(zip, zipName) }
                    if !files.isEmpty {
                        try await awaitIdle()
                        addModelToPlate(files.map { $0.0 }, addFile: false)
                        try await awaitIdle()
                    }
                }
            }
        }
    }

    /// "Import Zip Archive": load_files() of the archive the user picked.
    public func importZip(_ reference: ExternalDocumentReference) { open([reference]) }

    /// Plater::add_model() of the documents the user picked. The desktop app's
    /// file dialog offers no ZIP archive there (FT_MODEL), but the phone's
    /// document picker cannot leave them out: an archive picked is previewed
    /// as "Import Zip Archive" previews it, and the other files load as
    /// add_model() loads them.
    public func addModels(_ references: [ExternalDocumentReference]) {
        if references.isEmpty { return }
        applicationScope.launch { [self] in
            var named: [(ExternalDocumentReference, String)] = []
            for reference in references { named.append((reference, await name(reference))) }
            let zips = named.filter { $0.1.lowercased().hasSuffix(Self.zip) }
            let files = named.filter { !$0.1.lowercased().hasSuffix(Self.zip) }
            if zips.isEmpty {
                addModelToPlate(references)
                return
            }
            // MainFrame::can_add_models(): no model joins a G-code file or an exported file the preview shows.
            if repository.state.value.previewOnly != nil {
                notice(AddModelToPlateUseCase.cannotAddModels)
                return
            }
            // Waiting for the plate throws once the task is cancelled, as Kotlin's first() does, which ends the batch.
            try? await opening.withLock {
                for (zip, zipName) in zips { try await previewArchive(zip, zipName) }
                if !files.isEmpty {
                    try await awaitIdle()
                    addModelToPlate(files.map { $0.0 })
                    try await awaitIdle()
                }
            }
        }
    }

    /// PlaterDropTarget::OnDropFiles(): files dropped on the 3D view are one
    /// SVG alone, which emboss_svg() places where it was dropped rather than
    /// load_files() loading it.
    public func isSingleSvg(_ references: [ExternalDocumentReference]) async -> Bool {
        guard references.count == 1 else { return false }
        return await name(references[0]).lowercased().hasSuffix(Self.svg)
    }

    /// FileArchiveDialog's Open with the files picked, or Cancel with null.
    public func answer(_ picked: [ArchiveEntry]?) {
        reply.answer(picked)
    }

    /// Plater::preview_zip_archive(): the files of the archive the user picks
    /// are unzipped and load as loadUnzipped() loads them; a project file is a
    /// 3MF file or an AMF file of a ZIP archive (".zip.amf"). An archive that
    /// cannot be read, or a file that cannot be unzipped, shows its error.
    private func previewArchive(_ archive: ExternalDocumentReference, _ archiveName: String) async throws {
        guard let entries = await archives.entries(archive: archive) else {
            // TRN %1% is archive path
            showError(OrcaText(msgid: "Loading of a ZIP archive on path %1% has failed.", args: [archiveName]))
            return
        }
        // FileArchiveDialog: only the files the desktop app loads from an archive are offered.
        let offered = entries.filter { $0.path.wholeMatch(of: Self.archiveFiles) != nil }
        let picked = await reply.ask {
            previewState.update { $0 = ArchivePreview(name: archiveName, entries: offered, picked: offered.count == 1 ? offered : []) }
        }
        previewState.update { $0 = nil }
        guard let picked, !picked.isEmpty else { return }
        switch await archives.extract(archive: archive, entries: picked) {
        case .failure(let unzipped):
            showError(unzipped.message)
        case .success(let unzipped):
            let projects = unzipped.files.filter { isProject($0) }
            let models = unzipped.files.filter { !isProject($0) }
            try await awaitIdle()
            addModelToPlate.loadUnzipped(projects, models)
            try await awaitIdle()
        }
    }

    private func isProject(_ path: ModelPath) -> Bool {
        let name = (path.value.components(separatedBy: "/").last ?? path.value).lowercased()
        return name.hasSuffix(".3mf") || name.hasSuffix(".zip.amf")
    }

    /// The plate takes another load only when the one before, with its questions, is over.
    private func awaitIdle() async throws {
        _ = try await repository.state.first { !$0.busy && $0.projectDrop == nil && $0.plateQuestion == nil }
    }

    private func name(_ reference: ExternalDocumentReference) async -> String {
        await documents.displayName(document: reference) ?? (reference.value.components(separatedBy: "/").last ?? reference.value)
    }

    /// show_info() with the caption "G-code loading".
    private func inform(_ text: OrcaText) {
        notice(SettingsDialog(id: Self.gcodeLoadingId, icon: .info, title: [Self.gcodeLoading], text: [text], question: false, yes: nil, no: nil))
    }

    /// show_error() of the archive's file.
    private func showError(_ text: OrcaText) {
        notice(SettingsDialog(id: Self.archiveErrorId, icon: .error, title: [], text: [text], question: false, yes: nil, no: nil))
    }

    private func notice(_ dialog: SettingsDialog) { repository.update { $0.plateNotices = $0.plateNotices + [dialog] } }

    // The patterns are computed rather than stored as in Kotlin: Regex is not Sendable.

    /// pattern_drop and pattern_gcode_drop of Plater::load_files().
    private static var modelFiles: Regex<(Substring, Substring)> { #/.*[.](stp|step|stl|oltp|obj|amf|3mf|svg|zip|drc|glb|gltf|fbx)/#.ignoresCase() }
    private static var gcodeFiles: Regex<(Substring, Substring)> { #/.*[.](gcode|g)/#.ignoresCase() }

    /// FileArchiveDialog's pattern_drop.
    private static var archiveFiles: Regex<(Substring, Substring)> { #/.*[.](stl|obj|amf|3mf|step|stp)/#.ignoresCase() }

    private static let zip = ".zip"
    private static let threeMf = ".3mf"
    private static let svg = ".svg"
    private static let gcodeLoadingId = "gcode_loading"
    private static let archiveErrorId = "archive_error"
    private static let gcodeLoading = OrcaText(msgid: "G-code loading")
    private static let onlyOneGcode = OrcaText(msgid: "Only one G-code file can be opened at a time.")
    private static let gcodeWithModels = OrcaText(msgid: "G-code files and models cannot be loaded together!")
}
