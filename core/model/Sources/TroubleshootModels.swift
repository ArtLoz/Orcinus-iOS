// Port of :core:model TroubleshootModels.kt of the Android version.

/// A line of the Troubleshoot Center's profile counts (create_item_loaded_profiles()): Active, then System + User.
public struct ProfileCounts: Hashable, Sendable {
    public var active: Int
    public var system: Int
    public var user: Int

    public init(
        active: Int,
        system: Int,
        user: Int
    ) {
        self.active = active
        self.system = system
        self.user = user
    }
}

/// TroubleshootDialog's Profiles section: how many printers, filaments and
/// processes are active, system and the user's own, and the overview of the
/// loaded profiles (GetProfilesOverview()) that its "Export..." writes as JSON.
public struct ProfilesOverview: Hashable, Sendable {
    public var printers: ProfileCounts
    public var filaments: ProfileCounts
    public var processes: ProfileCounts
    public var json: String
    /// "Clean system profiles cache" was confirmed: the engine's next start removes the folder and installs the bundles anew.
    public var systemCleaned: Bool

    public init(
        printers: ProfileCounts,
        filaments: ProfileCounts,
        processes: ProfileCounts,
        json: String,
        systemCleaned: Bool = false
    ) {
        self.printers = printers
        self.filaments = filaments
        self.processes = processes
        self.json = json
        self.systemCleaned = systemCleaned
    }
}
