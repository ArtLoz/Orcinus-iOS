// Port of :slicing:api Troubleshooting.kt of the Android version.

import CoreModel

/// What OrcaSlicer's Troubleshoot Center (TroubleshootDialog) asks of the engine: its Profiles section.
public protocol Troubleshooting: Sendable {
    /// create_item_loaded_profiles() and GetProfilesOverview(); null while the engine is not ready.
    func profilesOverview() async -> ProfilesOverview?

    /// RebuildSystemProfiles(): the system folder of the data directory goes
    /// at the engine's next start, which installs the bundles of the resources
    /// anew; false when that could not be arranged.
    func cleanSystemProfiles() async -> Bool
}

/// The overview as the engine's bridge gives it (profiles_overview()): the
/// JSON, whether the system profiles were cleaned ("1" or empty), then Active,
/// System and User of the printers, filaments and processes; null for none.
public func profilesOverviewOf(values: [String]) -> ProfilesOverview? {
    if values.count != profilesOverviewFields { return nil }
    // toIntOrNull() reads a 32-bit Int: a number beyond it counts as none.
    let counts = values.dropFirst(2).map { Int(Int32($0) ?? 0) }
    return ProfilesOverview(
        printers: ProfileCounts(active: counts[0], system: counts[1], user: counts[2]),
        filaments: ProfileCounts(active: counts[3], system: counts[4], user: counts[5]),
        processes: ProfileCounts(active: counts[6], system: counts[7], user: counts[8]),
        json: values[0],
        systemCleaned: !values[1].isEmpty
    )
}

extension ProfilesOverview {
    /// The values [profilesOverviewOf] reads, as the service passes them on.
    public func bridgeValues() -> [String] {
        [json, systemCleaned ? "1" : ""] +
            [printers, filaments, processes].flatMap { [$0.active, $0.system, $0.user] }.map { String($0) }
    }
}

private let profilesOverviewFields = 11
