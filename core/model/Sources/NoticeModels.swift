// Port of :core:model NoticeModels.kt of the Android version.

/// The build the user runs, as its About page presents it.
public struct AppInfo: Hashable, Sendable {
    public var name: String
    public var version: String
    /// The OrcaSlicer release whose engine and profiles the build bundles.
    public var orcaRelease: String
    /// Where the source code of this build is published; null for a build without a public source.
    public var sourceUrl: String?
    /// The license the app is distributed under.
    public var license: LicenseId
    /// The commit of OrcaSlicer that release is built from; null when unknown.
    public var orcaCommit: String?
    /// The app's page in Google Play, where it is rated and which a user shares; null for none.
    /// iOS: its page in the App Store.
    public var storeUrl: String?

    public init(
        name: String,
        version: String,
        orcaRelease: String,
        sourceUrl: String?,
        license: LicenseId,
        orcaCommit: String? = nil,
        storeUrl: String? = nil
    ) {
        self.name = name
        self.version = version
        self.orcaRelease = orcaRelease
        self.sourceUrl = sourceUrl
        self.license = license
        self.orcaCommit = orcaCommit
        self.storeUrl = storeUrl
    }
}

public struct LicenseId: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct License: Hashable, Sendable {
    public var id: LicenseId
    public var name: String
    public var url: String?
    /// Full text; null when only the name and link are known.
    public var text: String?

    public init(id: LicenseId, name: String, url: String?, text: String?) {
        self.id = id
        self.name = name
        self.url = url
        self.text = text
    }
}

public struct ComponentId: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

/// A library, engine, or font the app is built from, with the licenses it is used under.
public struct ThirdPartyComponent: Hashable, Sendable {
    public var id: ComponentId
    public var name: String
    public var version: String?
    public var description: String?
    public var website: String?
    public var licenses: [License]

    public init(
        id: ComponentId,
        name: String,
        version: String?,
        description: String?,
        website: String?,
        licenses: [License]
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.description = description
        self.website = website
        self.licenses = licenses
    }
}
