// Port of :slicing:api ProfileUpdater.kt of the Android version.

import CoreModel

/// OrcaSlicer's PresetUpdater for the system profiles of a vendor: the engine
/// says what to ask the server, keeps the bundle the server names in its cache
/// (data_dir/ota/profiles), and installs from there the bundles newer than the
/// installed ones. Asking the server and downloading are the app's.
public protocol ProfileUpdater: Sendable {
    /// sync() at start-up ([startup], which also removes the downloads a check
    /// left behind) and check_vendor_update() when another printer is selected.
    func profileUpdateRequest(startup: Bool) async -> ProfileUpdateRequest

    /// sync_vendor_config() with the server's [answer] to the check of [vendor]:
    /// the newer bundle it names, with the vendor's cache cleared for it; null
    /// when it names none.
    func profileUpdateAnswer(vendor: String, answer: ProfileCheckAnswer) async -> ProfileDownload?

    /// extract_file(): the bundle downloaded for [vendor] unpacked into the cache; false when it could not be.
    func cacheProfileUpdate(vendor: String) async -> Bool

    /// get_config_updates(): the bundles of the cache newer than the installed ones.
    func profileUpdates() async -> [ProfileUpdate]

    /// perform_updates(): the bundles of the cache copied over the installed ones; false when a copy failed.
    func performProfileUpdates() async -> Bool

    /// reload_configs_update_gui() after its question about unsaved changes: the
    /// presets loaded again with the installed bundles, and every tab with them.
    func reloadSystemPresets() async -> PresetsOutcome
}
