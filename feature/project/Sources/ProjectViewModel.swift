// Port of :feature:project ProjectViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation

/// What the Project tab shows: the project page (the web page of
/// ProjectPanel), or its editor (AuxiliaryPanel) on the tab [editorTab], with
/// the file being renamed and why its name was refused.
public struct ProjectUiState: Hashable, Sendable {
    public var info: ProjectInfo
    public var editing: Bool
    public var editorTab: Int
    public var renaming: AuxiliaryFile?
    public var renameError: [OrcaText]?

    public init(
        info: ProjectInfo = ProjectInfo(),
        editing: Bool = false,
        editorTab: Int = 0,
        renaming: AuxiliaryFile? = nil,
        renameError: [OrcaText]? = nil
    ) {
        self.info = info
        self.editing = editing
        self.editorTab = editorTab
        self.renaming = renaming
        self.renameError = renameError
    }
}

/// ProjectPanel: the project's information, read again whenever another
/// project is on the plate or the tab is shown (ProjectPanel::Show() calls
/// update_model_data()), and the editor's changes, which the page shows once
/// the editor returns (EVT_AUXILIARY_DONE).
@MainActor
@Observable
public final class ProjectViewModel {
    private let projectInfo: ProjectInfoUseCase
    /// The document the file at the path is offered as, under the name, for another app to open.
    private let shareable: @Sendable (_ path: String, _ name: String) async -> ExternalDocumentReference?

    private let viewModelScope = AppScope()

    /// Kotlin's mutableState and the state the screen collects from it: the
    /// screen observes it, and the view model reads and updates it on the
    /// main actor, where viewModelScope runs.
    public private(set) var state = ProjectUiState()

    /// Kotlin's Channel(BUFFERED) of the documents: iOS shows one document at
    /// a time, and AppFileShare keeps only the latest copy it shared, so a
    /// document the page has not taken yet gives way to the next.
    private let opened = ConflatedChannel<ExternalDocumentReference>()

    /// The documents to open in another app (wxLaunchDefaultApplication()).
    public var documents: AsyncStream<ExternalDocumentReference> { opened.receiveAsFlow() }

    public init(
        projectInfo: ProjectInfoUseCase,
        observePlate: ObservePlateUseCase,
        /// The document the file at the path is offered as, under the name, for another app to open.
        shareable: @escaping @Sendable (_ path: String, _ name: String) async -> ExternalDocumentReference?
    ) {
        self.projectInfo = projectInfo
        self.shareable = shareable
        let plate = observePlate()
        viewModelScope.launch { @MainActor [weak self] in
            for await _ in plate.changes(of: { Pair($0.project.info, $0.projectResets) }) { self?.reload() }
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// ProjectPanel::Show(): the page shows the information as it is now, the editor closed.
    public func shown() {
        update {
            $0.editing = false
            $0.renaming = nil
            $0.renameError = nil
        }
        reload()
    }

    /// "Edit Project Info" (edit_project_info): the editor on "Basic Info" (AuxiliaryPanel::Reload()).
    public func edit() {
        update {
            $0.editing = true
            $0.editorTab = 0
        }
    }

    /// The editor's "Return" (EVT_AUXILIARY_DONE).
    public func done() {
        update {
            $0.editing = false
            $0.renaming = nil
            $0.renameError = nil
        }
        reload()
    }

    public func selectTab(_ index: Int) { update { $0.editorTab = index } }

    public func setDesigner(_ designer: String) { change { [projectInfo] in await projectInfo.setDesigner(designer) } }

    public func setModelName(_ name: String) { change { [projectInfo] in await projectInfo.setModelName(name) } }

    public func setLicense(_ license: String) { change { [projectInfo] in await projectInfo.setLicense(license) } }

    public func setDescription(_ description: String) { change { [projectInfo] in await projectInfo.setDescription(description) } }

    public func `import`(_ folder: AuxiliaryFolder, _ documents: [ExternalDocumentReference]) {
        if !documents.isEmpty { change { [projectInfo] in await projectInfo.import(folder, documents) } }
    }

    public func delete(_ file: AuxiliaryFile) { change { [projectInfo] in await projectInfo.delete(file) } }

    public func setCover(_ file: AuxiliaryFile) { change { [projectInfo] in await projectInfo.setCover(file) } }

    /// AuFile::enter_rename_mode()
    public func startRename(_ file: AuxiliaryFile) {
        update {
            $0.renaming = file
            $0.renameError = nil
        }
    }

    /// AuFile::exit_rename_mode()
    public func cancelRename() {
        update {
            $0.renaming = nil
            $0.renameError = nil
        }
    }

    /// AuFile::on_input_enter(): a name it refuses keeps the rename open, with why.
    public func rename(_ name: String) {
        guard let file = state.renaming else { return }
        let projectInfo = self.projectInfo
        viewModelScope.launch { @MainActor [weak self] in
            let renamed = await projectInfo.rename(file, name)
            // Kotlin's withContext() stops at a cancelled launch.
            if Task.isCancelled { return }
            switch renamed {
            case .renamed:
                let info = await projectInfo.read()
                guard let self, !Task.isCancelled else { return }
                update {
                    $0.info = info
                    $0.renaming = nil
                    $0.renameError = nil
                }
            case .invalid(let invalid):
                guard let self else { return }
                update { $0.renameError = invalid.message }
            }
        }
    }

    /// open_3mf_accessory and AuFile::on_dclick(): the file in the app the system opens it with.
    public func open(_ file: AuxiliaryFile) {
        let shareable = self.shareable
        let opened = self.opened
        viewModelScope.launch { @MainActor in
            guard let document = await shareable(file.path.value, file.name), !Task.isCancelled else { return }
            opened.trySend(document)
        }
    }

    /// iOS: the changes and reads of the information run one after another,
    /// in the order they are made. Kotlin's change() launches each on
    /// Dispatchers.IO with no order and no lock, and every key typed is one:
    /// a write could read info.json while another rewrote it, take it for
    /// empty and write back its own field alone, so the author, model name
    /// and licence went once the description was typed (docs/android-bugs.md).
    private var lastChange: Task<Void, Never>?

    private func change(_ action: @escaping @Sendable () async -> ProjectInfo) {
        let previous = lastChange
        lastChange = viewModelScope.launch { @MainActor [weak self] in
            await previous?.value
            let info = await action()
            guard let self, !Task.isCancelled else { return }
            update { $0.info = info }
        }
    }

    private func reload() {
        let projectInfo = self.projectInfo
        change { await projectInfo.read() }
    }

    /// mutableState.update { }
    private func update(_ change: (inout ProjectUiState) -> Void) {
        change(&state)
    }
}

/// Kotlin's Pair, which compares and hashes by value where a Swift tuple does not.
internal struct Pair<A, B> {
    var first: A
    var second: B

    init(_ first: A, _ second: B) {
        self.first = first
        self.second = second
    }
}

extension Pair: Equatable where A: Equatable, B: Equatable {}

extension Pair: Hashable where A: Hashable, B: Hashable {}

extension Pair: Sendable where A: Sendable, B: Sendable {}
