// Port of :data:notices AboutLibrariesNoticeCatalog.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Synchronization

/// Notices from the definitions the AboutLibraries Gradle plugin generates at
/// build time: the app's Maven dependencies plus the native engine libraries and
/// the font described in app/notices. [readDefinitions] returns that JSON; it is
/// parsed once, on first use.
///
/// iOS: the definitions are the ones scripts/update-notices.py writes in the
/// plugin's format, of the engine's libraries, the Swift packages and the
/// font, which the module carries (bundledDefinitions()). AboutLibraries'
/// Libs.Builder().withJson() is AboutLibraries.Libs.build(withJson:), which
/// reads them as the library's parser does. Kotlin's `dispatcher`, which the
/// parse ran on, is left out: the catalog's functions run off the main actor.
public final class AboutLibrariesNoticeCatalog: NoticeCatalog {
    private let readDefinitions: @Sendable () -> String
    private let mutex = AsyncLock()
    private let libs = Mutex<AboutLibraries.Libs?>(nil)

    public init(readDefinitions: @escaping @Sendable () -> String) {
        self.readDefinitions = readDefinitions
    }

    public func components() async -> [ThirdPartyComponent] {
        await libs().libraries.map { library in
            ThirdPartyComponent(
                id: ComponentId(library.uniqueId),
                name: library.name,
                version: library.artifactVersion.takeIfNotBlank(),
                description: library.description.takeIfNotBlank(),
                website: library.website.takeIfNotBlank(),
                // The parser keeps licenses in a hash set; order them for a stable page.
                licenses: library.licenses.map { $0.toLicense() }.stableSorted { $0.name.utf16.lexicographicallyPrecedes($1.name.utf16) }
            )
        }
    }

    public func license(id: LicenseId) async -> License? {
        await libs().licenses.first { $0.hash == id.value }?.toLicense()
    }

    private func libs() async -> AboutLibraries.Libs {
        await mutex.withLock {
            if let libs = self.libs.withLock({ $0 }) { return libs }
            let libs = AboutLibraries.Libs.build(withJson: self.readDefinitions())
            self.libs.withLock { $0 = libs }
            return libs
        }
    }
}

extension AboutLibrariesNoticeCatalog {
    /// iOS: the definitions scripts/update-notices.py writes into the module's
    /// resources, for [readDefinitions], where the Android version's app reads
    /// R.raw.aboutlibraries, which the plugin generates into it. Empty when
    /// they cannot be read, which the catalog takes as no components.
    public static func bundledDefinitions() -> String {
        guard let url = Bundle.module.url(forResource: "aboutlibraries", withExtension: "json") else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}

private extension AboutLibraries.License {
    func toLicense() -> License {
        License(
            id: LicenseId(hash),
            name: name,
            url: url.takeIfNotBlank(),
            text: licenseContent.takeIfNotBlank()
        )
    }
}

private extension Optional where Wrapped == String {
    /// Kotlin's `?.takeIf { it.isNotBlank() }`.
    func takeIfNotBlank() -> String? {
        flatMap { $0.isBlank ? nil : $0 }
    }
}

/// iOS: what the catalog uses of AboutLibraries (com.mikepenz.aboutlibraries
/// of aboutlibraries-core), the library the Android version reads the
/// definitions with: the parts of its entities the catalog reads, and its
/// parser, which fails on what the library's fails on.
private enum AboutLibraries {
    /// Libs: the libraries, ordered by their names, and the licenses.
    struct Libs: Sendable {
        var libraries: [Library]
        var licenses: [License]

        /// Libs.Builder().withJson(json).build(): the parsed definitions, the
        /// libraries sorted by their names in lower case. The library prints
        /// why definitions it cannot parse failed, and gives no libraries and
        /// no licenses for them.
        static func build(withJson json: String) -> Libs {
            let parsed = (try? parseData(json)) ?? Libs(libraries: [], licenses: [])
            let sorted = parsed.libraries.map { (key: $0.name.lowercased(), library: $0) }
                .stableSorted { $0.key.utf16.lexicographicallyPrecedes($1.key.utf16) }
                .map(\.library)
            return Libs(libraries: sorted, licenses: parsed.licenses)
        }
    }

    /// entity.Library
    struct Library: Sendable {
        var uniqueId: String
        var artifactVersion: String?
        var name: String
        var description: String?
        var website: String?
        /// A HashSet in the library; here in the order the definitions give, without repeats.
        var licenses: [License]
    }

    /// entity.License, which `hash`, the key of its definition, identifies.
    struct License: Sendable {
        var name: String
        var url: String?
        var licenseContent: String?
        var hash: String
    }

    /// A definition the parser cannot read.
    struct Malformed: Error {}

    /// parseData() of the library's JSON parser (kotlinx.serialization's
    /// JsonElement): getString() needs the field, optString() takes it when
    /// it is there and not null, and a field of another kind than the parser
    /// expects fails the whole parse.
    static func parseData(_ json: String) throws -> Libs {
        guard let metaData = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { throw Malformed() }

        let licenses = try getJSONObject(metaData, "licenses").map { key, value in
            let license = try jsonObject(value)
            _ = try optString(license, "year")
            _ = try optString(license, "spdxId")
            return License(
                name: try getString(license, "name"),
                url: try optString(license, "url"),
                licenseContent: try optString(license, "content"),
                hash: key
            )
        }
        let mappedLicenses = [String: License](licenses.map { ($0.hash, $0) }, uniquingKeysWith: { first, _ in first })
        let libraries = try getJSONArray(metaData, "libraries").map { element in
            let library = try jsonObject(element)
            var libLicenses: [License] = []
            for id in try optJSONArray(library, "licenses").map(jsonContent) {
                if let license = mappedLicenses[id], !libLicenses.contains(where: { $0.hash == license.hash }) {
                    libLicenses.append(license)
                }
            }
            // The developers, organization, scm, funding, tag and targets, which the catalog does not read.
            for developer in try optJSONArray(library, "developers") {
                let developer = try jsonObject(developer)
                _ = try optString(developer, "name")
                _ = try optString(developer, "organisationUrl")
            }
            if let organization = try optJSONObject(library, "organization") {
                _ = try optString(organization, "name")
                _ = try optString(organization, "url")
            }
            if let scm = try optJSONObject(library, "scm") {
                for field in ["connection", "developerConnection", "url"] { _ = try optString(scm, field) }
            }
            for funding in try optJSONArray(library, "funding") {
                let funding = try jsonObject(funding)
                _ = try getString(funding, "platform")
                _ = try getString(funding, "url")
            }
            _ = try optJSONArray(library, "targets").map(jsonContent)
            _ = try optString(library, "tag")

            let id = try getString(library, "uniqueId")
            return Library(
                uniqueId: id,
                artifactVersion: try optString(library, "artifactVersion"),
                name: try optString(library, "name") ?? id,
                description: try optString(library, "description"),
                website: try optString(library, "website"),
                licenses: libLicenses
            )
        }
        return Libs(libraries: libraries, licenses: licenses)
    }

    private static func jsonObject(_ value: Any) throws -> [String: Any] {
        guard let object = value as? [String: Any] else { throw Malformed() }
        return object
    }

    private static func getJSONObject(_ object: [String: Any], _ key: String) throws -> [String: Any] {
        guard let value = object[key] else { throw Malformed() }
        return try jsonObject(value)
    }

    /// optJSONObject(): nil without the field; a null fails, as it is no object.
    private static func optJSONObject(_ object: [String: Any], _ key: String) throws -> [String: Any]? {
        guard let value = object[key] else { return nil }
        return try jsonObject(value)
    }

    private static func getJSONArray(_ object: [String: Any], _ key: String) throws -> [Any] {
        guard let value = object[key] as? [Any] else { throw Malformed() }
        return value
    }

    /// optJSONArray() as forEachObject() and forEachString() take it: empty without the field; a null fails.
    private static func optJSONArray(_ object: [String: Any], _ key: String) throws -> [Any] {
        guard let value = object[key] else { return [] }
        guard let array = value as? [Any] else { throw Malformed() }
        return array
    }

    /// getString(): the field's content, "null" for a null.
    private static func getString(_ object: [String: Any], _ key: String) throws -> String {
        guard let value = object[key] else { throw Malformed() }
        return try jsonContent(value)
    }

    /// optString(): the field's content, nil without it or for a null.
    private static func optString(_ object: [String: Any], _ key: String) throws -> String? {
        guard let value = object[key], !(value is NSNull) else { return nil }
        return try jsonContent(value)
    }

    /// JsonPrimitive.content: a string as it is, a number or a boolean as
    /// JSON writes it, "null" for a null; an object or an array is no primitive.
    private static func jsonContent(_ value: Any) throws -> String {
        switch value {
        case let string as String:
            return string
        case is NSNull:
            return "null"
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
            return number.stringValue
        default:
            throw Malformed()
        }
    }
}
