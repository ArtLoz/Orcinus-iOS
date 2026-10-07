import CoreModel
import NativeBridge
import SlicingAPI

// Troubleshooting of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine: Troubleshooting {
    public func profilesOverview() async -> ProfilesOverview? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            profilesOverviewOf(values: try NativeBindings.profilesOverview().values())
        }
    }

    public func cleanSystemProfiles() async -> Bool {
        await whenReady({ _ in false }) { () throws(NativeEngineError) in try NativeBindings.cleanSystemProfiles() }
    }
}

extension NativeProfilesOverview {
    /// profilesOverview() of native_bridge.cpp: the JSON, whether the system
    /// profiles were cleaned ("1" or empty), then Active, System and User of the
    /// printers, filaments and processes; none while the engine is not ready.
    fileprivate func values() -> [String] {
        if json.isEmpty { return [] }
        return [json, systemCleaned ? "1" : ""] + [
            printersActive, printersSystem, printersUser,
            filamentsActive, filamentsSystem, filamentsUser,
            processesActive, processesSystem, processesUser,
        ].map { String($0) }
    }
}
