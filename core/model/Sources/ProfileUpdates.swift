// Port of :core:model ProfileUpdates.kt of the Android version.

/// PresetUpdater::sync() and check_vendor_update(): the [vendor] of the edited
/// printer preset, empty for a printer of the user's own, and the [url] its
/// check asks, empty when it is not asked: in stealth mode, without "Update
/// built-in presets automatically.", or when the vendor was asked about before
/// while the app runs. [enabled] is whether checks are made at all.
public struct ProfileUpdateRequest: Hashable, Sendable {
    public var enabled: Bool
    public var vendor: String
    public var url: String

    public init(enabled: Bool, vendor: String, url: String) {
        self.enabled = enabled
        self.vendor = vendor
        self.url = url
    }
}

/// What the server answered to the check of a vendor: the HTTP [status], 0 when
/// no answer came, its [body], and the [error] that came instead of a success.
public struct ProfileCheckAnswer: Hashable, Sendable {
    public var status: Int
    public var body: String
    public var error: String

    public init(status: Int, body: String, error: String = "") {
        self.status = status
        self.body = body
        self.error = error
    }
}

/// The newer bundle the server named for a vendor: where it is ([url]) and the
/// file of the engine's cache it is downloaded into ([path]).
public struct ProfileDownload: Hashable, Sendable {
    public var url: String
    public var path: String

    public init(url: String, path: String) {
        self.url = url
        self.path = path
    }
}

/// A configuration package of the cache newer than the installed one
/// (PresetUpdater's Update of a vendor's bundle): its [vendor], the [version]
/// the cache has, the [changelog] kept beside it, and whether it installs
/// without asking ([forced], force_update).
public struct ProfileUpdate: Hashable, Sendable {
    public var vendor: String
    public var version: String
    public var changelog: String
    public var forced: Bool

    public init(vendor: String, version: String, changelog: String, forced: Bool) {
        self.vendor = vendor
        self.version = version
        self.changelog = changelog
        self.forced = forced
    }
}

/// PresetUpdater's waiting updates (has_waiting_updates): the configuration
/// packages it offers to install.
public struct ProfileUpdatesNotice: Hashable, Sendable {
    public var updates: [ProfileUpdate]
    /// PresetUpdateAvailable's "Configuration can update now.", until "Detail." or its close button.
    public var notified: Bool
    /// MsgUpdateConfig, which "Detail." opens, until it is answered.
    public var confirming: Bool

    public init(
        updates: [ProfileUpdate],
        notified: Bool = true,
        confirming: Bool = false
    ) {
        self.updates = updates
        self.notified = notified
        self.confirming = confirming
    }
}
