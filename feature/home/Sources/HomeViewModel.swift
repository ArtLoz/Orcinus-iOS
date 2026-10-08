// Port of :feature:home HomeViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation
import UIKit

/// A file of the home page's list (MainFrame::get_recent_projects()).
public struct RecentFile: Hashable, Sendable {
    public var document: ExternalDocumentReference
    public var name: String
    /// When it last changed, in milliseconds since the epoch; null where its provider does not tell.
    public var modified: Int64?
    /// "File is missing": it is gone, or the app may no longer read it.
    public var missing: Bool
    /// The picture its 3MF file carries (GetThumbnailUrl()); null for none.
    public var thumbnail: UIImage?

    public init(document: ExternalDocumentReference, name: String, modified: Int64?, missing: Bool, thumbnail: UIImage?) {
        self.document = document
        self.name = name
        self.modified = modified
        self.missing = missing
        self.thumbnail = thumbnail
    }
}

public struct HomeUiState: Hashable, Sendable {
    public var files: [RecentFile]
    /// A file loads: OrcaSlicer's progress dialog stands over the page meanwhile.
    public var loading: Bool
    /// A message box of the page's actions, which OK dismisses.
    public var message: SettingsDialog?

    public init(files: [RecentFile] = [], loading: Bool = false, message: SettingsDialog? = nil) {
        self.files = files
        self.loading = loading
        self.message = message
    }
}

/// The home page (WebViewPanel and the commands of homepage/js/home.js that
/// GUI_App::handle_script_message() runs): New Project, Open Project and the
/// recent files, each of which opens, or leaves the list with "Remove" or
/// "Clear all".
@MainActor
@Observable
public final class HomeViewModel {
    private let recentProjects: RecentProjectsUseCase
    private let projectLifecycle: ProjectLifecycleUseCase
    private let addModelToPlate: AddModelToPlateUseCase

    private let viewModelScope = AppScope()

    private let plate: StateFlow<PlateState>
    private let files = StateFlow<[RecentFile]>([])
    private let message = StateFlow<SettingsDialog?>(nil)
    private let refreshes = StateFlow(0)
    private let prepare = ConflatedChannel<Void>()

    /// Pictures read before, with the time of the change they show.
    private var thumbnails: [ExternalDocumentReference: Pair<Int64?, UIImage?>] = [:]

    public private(set) var state: HomeUiState

    /// Prepare shows instead: a project that could not be opened tells why there.
    public var showPrepare: AsyncStream<Void> { prepare.receiveAsFlow() }

    public init(
        recentProjects: RecentProjectsUseCase,
        projectLifecycle: ProjectLifecycleUseCase,
        addModelToPlate: AddModelToPlateUseCase,
        observePlate: ObservePlateUseCase
    ) {
        self.recentProjects = recentProjects
        self.projectLifecycle = projectLifecycle
        self.addModelToPlate = addModelToPlate
        let plate = observePlate()
        self.plate = plate
        state = HomeUiState()
        let files = self.files
        let message = self.message
        let refreshes = self.refreshes
        // The page's state: the screen's, kept for the view model's life
        // (Kotlin's stateIn(WhileSubscribed(STOP_TIMEOUT_MILLIS))). The plate's
        // `importing` alone counts: an equal state is not shown again.
        viewModelScope.launch { @MainActor [weak self] in
            for await next in combine(files, plate, message, { files, plate, message in
                HomeUiState(files: files, loading: plate.importing, message: message)
            }) {
                self?.state = next
            }
        }
        // MainFrame(): the recent projects OrcaSlicer.conf keeps, once the engine reads them.
        viewModelScope.launch { await recentProjects.load() }
        // Kotlin's combine() gives the list again at every refresh, which a
        // pair with the refresh's count does here: combine() of CoreConcurrency
        // leaves out a result equal to the one before.
        viewModelScope.launch { @MainActor [weak self] in
            await collectLatest(combine(recentProjects.recent, refreshes, { recent, refresh in Pair(recent, refresh) })) { [weak self] recent in
                await self?.describe(recent.first)
            }
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// SendRecentList(): the files as they are now, which may have changed or gone since.
    public func refresh() {
        refreshes.update { $0 += 1 }
    }

    /// "New Project" (homepage_newproject): GUI_App::request_open_project("<new>").
    public func newProject() {
        if refusedWhileSlicing() { return }
        projectLifecycle.newProject()
    }

    /// "Open Project" (homepage_openproject) asks for its file unless the plate is slicing.
    public func mayOpenProject() -> Bool { !refusedWhileSlicing() }

    /// Plater::load_project() of the file Open Project's file dialog gave.
    public func openProject(_ document: ExternalDocumentReference) {
        addModelToPlate.openProject(document)
        followLoad()
    }

    /// A recent file (homepage_open_recentfile): request_open_project() and
    /// MainFrame::open_recent_project(), which opens a file that is there and
    /// says "The project is no longer available." of one that is not. Its
    /// message box has OK only, while the file would leave the list on Yes,
    /// so the file stays on the list.
    public func openRecent(_ file: RecentFile) {
        if refusedWhileSlicing() { return }
        let recentProjects = self.recentProjects
        viewModelScope.launch { @MainActor [weak self] in
            let exists = await recentProjects.exists(file.document)
            // Kotlin's withContext() stops at a cancelled launch.
            guard let self, !Task.isCancelled else { return }
            if exists {
                addModelToPlate.openRecent(file.document)
                followLoad()
            } else {
                message.update { $0 = Self.projectMissing }
            }
        }
    }

    /// The context menu's "Remove" (homepage_delete_recentfile).
    public func remove(_ file: RecentFile) { recentProjects.remove(file.document) }

    /// "Clear all" (homepage_delete_all_recentfile).
    public func clearAll() { recentProjects.remove(nil) }

    public func dismissMessage() {
        message.update { $0 = nil }
    }

    /// GUI_App::request_open_project(): no project is created or opened while the plate slices.
    private func refusedWhileSlicing() -> Bool {
        if plate.value.slicing == nil { return false }
        message.update { $0 = Self.notWhileSlicing }
        return true
    }

    /// Plater::load_project() selects the Prepare tab once it loaded, even
    /// when the load failed; a project that opened shows Prepare anyway, as
    /// the plate is reset.
    private func followLoad() {
        let started = plate.value
        if !started.importing { return }
        let plate = self.plate
        let prepare = self.prepare
        viewModelScope.launch {
            guard let ended = try? await plate.first(where: { !$0.importing }) else { return }
            if ended.problem != nil && ended.problem != started.problem { prepare.trySend(()) }
        }
    }

    /// The files with their names and times at once, then with their pictures one by one.
    private func describe(_ recent: [ExternalDocumentReference]) async {
        var described: [RecentProject] = []
        for document in recent {
            described.append(await recentProjects.describe(document))
            // Kotlin's withContext() stops at a cancelled collection, as collectLatest cancels it.
            if Task.isCancelled { return }
        }
        var shown = described.map { project in
            project.toFile(thumbnails[project.document].flatMap { cached in cached.first == project.modified ? cached.second : nil })
        }
        files.update { $0 = shown }
        for (index, project) in described.enumerated() {
            let cached = thumbnails[project.document]
            if project.missing || (cached != nil && cached?.first == project.modified) { continue }
            var picture: UIImage?
            if let bytes = await recentProjects.thumbnail(project.document) {
                if Task.isCancelled { return }
                // BitmapFactory.decodeByteArray() on Dispatchers.Default: the picture is decoded off the main thread.
                picture = await Task.detached { decodeThumbnail(bytes) }.value
            }
            if Task.isCancelled { return }
            thumbnails[project.document] = Pair(project.modified, picture)
            shown[index].thumbnail = picture
            files.update { $0 = shown }
        }
    }

    // Kotlin's companion STOP_TIMEOUT_MILLIS kept the upstream flow through
    // configuration changes; the view model collects for its whole life instead.

    /// GUI_App::request_open_project()'s show_info().
    private static let notWhileSlicing = SettingsDialog(
        id: "open_project_while_slicing",
        icon: .info,
        title: [OrcaText(msgid: "Open Project")],
        text: [OrcaText(msgid: "new or open project file is not allowed during the slicing process!")],
        question: false,
        yes: nil,
        no: nil
    )

    /// MainFrame::open_recent_project()'s message box of a file that is gone.
    private static let projectMissing = SettingsDialog(
        id: "recent_project_missing",
        icon: .error,
        title: [OrcaText(msgid: "Error")],
        text: [OrcaText(msgid: "The project is no longer available.")],
        question: false,
        yes: nil,
        no: nil
    )
}

// Kotlin's private member extension of the view model, at file scope here.
private extension RecentProject {
    func toFile(_ thumbnail: UIImage?) -> RecentFile {
        RecentFile(document: document, name: name, modified: modified, missing: missing, thumbnail: missing ? nil : thumbnail)
    }
}

/// BitmapFactory.decodeByteArray(): the picture of `bytes`, decoded at once; nil for bytes of no picture.
private func decodeThumbnail(_ bytes: Data) -> UIImage? {
    guard let image = UIImage(data: bytes) else { return nil }
    return image.preparingForDisplay() ?? image
}

/// Kotlin's `collectLatest`: [action] for every value; a new value cancels the
/// action of the one before and waits for it to end, as transformLatest's
/// cancel() and join() do.
private func collectLatest<Value: Sendable>(_ values: AsyncStream<Value>, _ action: @escaping @MainActor @Sendable (Value) async -> Void) async {
    var latest: Task<Void, Never>?
    for await value in values {
        latest?.cancel()
        await latest?.value
        if Task.isCancelled { break }
        latest = Task { @MainActor in await action(value) }
    }
    latest?.cancel()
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
