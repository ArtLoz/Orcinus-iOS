import CoreConcurrency
import CoreModel
import Foundation
import SlicingAPI
import StorageAPI
import Synchronization

/// What joins the recent files (MainFrame::add_to_recent_projects()), in their order, the last on top.
public typealias RecentProjects = @Sendable (_ documents: [ExternalDocumentReference]) -> Void

/// A recent file as the home page lists it (MainFrame::get_recent_projects()):
/// its name, when it last changed, or that it is missing.
public struct RecentProject: Hashable, Sendable {
    public var document: ExternalDocumentReference
    public var name: String
    public var modified: Int64?
    public var missing: Bool

    public init(document: ExternalDocumentReference, name: String, modified: Int64?, missing: Bool) {
        self.document = document
        self.name = name
        self.modified = modified
        self.missing = missing
    }
}

/// MainFrame's recent projects (m_recent_projects): the documents of the
/// projects opened and saved and, with "Add STL/STEP files to recent files
/// list", of the models added, the most recent first and at most "Maximum
/// recent files" of them, which OrcaSlicer.conf keeps
/// (AppConfig::set_recent_projects()). Android grants the app its access to a
/// document per document; the list keeps it across starts while the document
/// is on it.
public final class RecentProjectsUseCase: Sendable {
    // Kotlin's class implements RecentProjects, a closure here: its add(_:).
    private let store: any AppConfigStore
    private let preferences: AppPreferences
    private let documents: any DocumentAccess
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    private let lock = AsyncLock()
    private let loaded = Mutex(false)
    private let state = StateFlow<[ExternalDocumentReference]>([])

    /// The documents, the most recent first.
    public let recent: StateFlow<[ExternalDocumentReference]>

    public init(
        store: any AppConfigStore,
        preferences: AppPreferences,
        documents: any DocumentAccess,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        self.store = store
        self.preferences = preferences
        self.documents = documents
        self.repository = repository
        self.applicationScope = applicationScope
        recent = state
        // MainFrame::set_max_recent_count() as "Maximum recent files" changes.
        applicationScope.launch { [self] in
            for await max in preferences.values.changes(of: { AppConfigKeys.maxRecentCount(value: $0[AppConfigKeys.maxRecentCount]) }) {
                await lock.withLock { if await ensureLoaded() { await keep(Array(state.value.prefix(max)), Array(state.value.dropFirst(max))) } }
            }
        }
    }

    /// The list as OrcaSlicer.conf keeps it, read once the engine can answer.
    public func load() async {
        await lock.withLock { _ = await ensureLoaded() }
    }

    /// MainFrame::add_to_recent_projects(): a document that is there goes to
    /// the top (FileHistory::AddFileToHistory()), and the oldest beyond the
    /// maximum leave; with a maximum of 0 nothing is added.
    public func add(_ documents: [ExternalDocumentReference]) {
        if documents.isEmpty { return }
        applicationScope.launch { [self] in
            await lock.withLock {
                if !(await ensureLoaded()) { return }
                let max = maxCount()
                if max == 0 { return }
                var list = state.value
                for document in documents {
                    if self.documents.describe(document: document) == nil { continue }
                    self.documents.keep(document: document, holder: Self.holder)
                    list = [document] + list.filter { $0 != document }
                }
                await keep(Array(list.prefix(max)), Array(list.dropFirst(max)))
            }
        }
    }

    /// MainFrame::remove_recent_project(): the document, or with none every one ("Clear all").
    public func remove(_ document: ExternalDocumentReference?) {
        applicationScope.launch { [self] in
            await lock.withLock {
                if !(await ensureLoaded()) { return }
                let gone = state.value.filter { document == nil || $0 == document }
                let kept = state.value.filter { !(document == nil || $0 == document) }
                if !gone.isEmpty { await keep(kept, gone) }
            }
        }
    }

    /// What the home page shows of [document]: its name, when it last changed, or that it is missing.
    public func describe(_ document: ExternalDocumentReference) async -> RecentProject {
        let description = documents.describe(document: document)
        return RecentProject(document: document, name: description?.name ?? Self.nameOf(document), modified: description?.modified, missing: description == nil)
    }

    /// bbs_3mf_get_thumbnail(): the picture the 3MF document carries; null for none.
    public func thumbnail(_ document: ExternalDocumentReference) async -> Data? {
        ThreeMfThumbnail.read { documents.open(document: document) }
    }

    /// wxFileExists() of a recent file before it opens (MainFrame::open_recent_project()).
    public func exists(_ document: ExternalDocumentReference) async -> Bool { documents.describe(document: document) != nil }

    private func ensureLoaded() async -> Bool {
        if loaded.withLock({ $0 }) { return true }
        guard let kept = await store.recentProjects() else { return false }
        loaded.withLock { $0 = true }
        // MainFrame(): every kept file added to the history, the most recent last,
        // within "Maximum recent files".
        let list = LinkedHashSet(kept).map { ExternalDocumentReference($0) }
        let max = maxCount()
        state.update { $0 = list }
        if list.count > max { await keep(Array(list.prefix(max)), Array(list.dropFirst(max))) }
        return true
    }

    /// The list becomes [list], written into OrcaSlicer.conf; the documents [gone] lose the access the list kept.
    private func keep(_ list: [ExternalDocumentReference], _ gone: [ExternalDocumentReference]) async {
        if list == state.value && gone.isEmpty { return }
        state.update { $0 = list }
        _ = await store.setRecentProjects(projects: list.map { $0.value })
        // The project open now keeps its document, which Save writes into.
        let current = repository.state.value.project.document
        for document in gone where document != current && !list.contains(document) { documents.release(document: document, holder: Self.holder) }
    }

    private func maxCount() -> Int { AppConfigKeys.maxRecentCount(value: preferences[AppConfigKeys.maxRecentCount]) }

    /// What holds the access to the documents of the list (DocumentAccess).
    private static let holder = "recent_projects"

    /// The file's name of a document that does not tell it: the last part of its path.
    private static func nameOf(_ document: ExternalDocumentReference) -> String {
        let last = document.value.components(separatedBy: "/").last ?? document.value
        // URLDecoder.decode(): "+" is a space, and a malformed escape leaves the name as it was.
        let decoded = last.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? last
        let name = decoded.components(separatedBy: "/").last ?? decoded
        return name.components(separatedBy: ":").last ?? name
    }
}

/// _BBS_3MF_Importer::get_thumbnail(): the picture the relationships name — the
/// Bambu cover's middle size, or the package thumbnail — or else
/// Metadata/plate_1.png; none without relationships.
enum ThreeMfThumbnail {
    private static let relationshipsFile = "_rels/.rels"
    private static let thumbnailFile = "Metadata/plate_1.png"

    // Java's InputStream is Foundation's here; it is closed once read, as Kotlin's use() closes it.
    static func read(_ open: () -> InputStream?) -> Data? {
        guard let stream = open() else { return nil }
        defer { stream.close() }
        return ZipDirectory.of(stream).flatMap { thumbnailOf($0) }
    }

    private static func thumbnailOf(_ archive: ZipDirectory) -> Data? {
        guard let relationships = archive.entry(relationshipsFile) else { return nil }
        // Kotlin's SAX DefaultHandler, which is not namespace aware: an element by its qualified name.
        let handler = RelationshipsHandler()
        let parser = XMLParser(data: relationships)
        parser.delegate = handler
        if !parser.parse() { return nil }
        var middle = handler.middle
        if middle.isEmpty { middle = handler.thumbnail }
        let name = middle.ifEmpty(thumbnailFile)
        return archive.entry(name.hasPrefix("/") ? String(name.dropFirst()) : name)
    }

    private final class RelationshipsHandler: NSObject, XMLParserDelegate {
        var thumbnail = ""
        var middle = ""

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            if elementName != "Relationship" { return }
            let path = attributeDict["Target"] ?? ""
            let type = attributeDict["Type"] ?? ""
            if type.hasPrefix("http://schemas.openxmlformats.org/") && type.hasSuffix("thumbnail") {
                if path.hasSuffix(".png") { thumbnail = path }
            } else if type.hasPrefix("http://schemas.bambulab.com/") && type.hasSuffix("cover-thumbnail-middle") {
                middle = path
            }
        }
    }
}
