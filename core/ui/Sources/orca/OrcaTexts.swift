import CoreConcurrency
import CoreModel
import Foundation
import Synchronization
import SwiftUI

extension EnvironmentValues {
    /// LocalOrcaCatalog: the catalogue OrcaSlicer's texts are translated with.
    /// The app's root provides it (`orcaCatalog()`); a view reads it with
    /// `@Environment(\.orcaCatalog) private var catalog` and shows
    /// `catalog.format(text)` for orcaText(text), `catalog.translate("Home")`
    /// for orcaString("Home").
    @Entry public var orcaCatalog: OrcaCatalog = .empty
}

extension View {
    /// rememberOrcaCatalog(): gives the views inside the catalogue of the app's
    /// language, orca/i18n/<catalog>.po in the bundle: English for a language
    /// OrcaSlicer does not translate; empty until it is read.
    public func orcaCatalog(language: String = orcaLanguageOf(appLocale()).catalog) -> some View {
        modifier(OrcaCatalogProvider(language: language))
    }
}

private struct OrcaCatalogProvider: ViewModifier {
    let language: String
    @State private var catalog: OrcaCatalog

    init(language: String) {
        self.language = language
        _catalog = State(initialValue: OrcaCatalogs.loaded(language) ?? .empty)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.orcaCatalog, catalog)
            .task(id: language) { catalog = await OrcaCatalogs.load(language) }
    }
}

/// Reads each catalogue once per process.
public enum OrcaCatalogs {
    private static let lock = AsyncLock()
    private static let catalogs = Mutex<[String: OrcaCatalog]>([:])

    static func loaded(_ language: String) -> OrcaCatalog? {
        catalogs.withLock { $0[language] }
    }

    public static func load(_ language: String, bundle: Bundle = .main) async -> OrcaCatalog {
        await lock.withLock {
            if let loaded = loaded(language) { return loaded }
            let url = bundle.resourceURL?.appending(path: "orca/i18n/\(language).po")
            let catalog = await Task.detached {
                url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(OrcaCatalog.parse) ?? .empty
            }.value
            catalogs.withLock { $0[language] = catalog }
            return catalog
        }
    }
}
