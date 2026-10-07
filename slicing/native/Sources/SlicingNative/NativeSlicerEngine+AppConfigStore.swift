import CoreModel
import NativeBridge
import SlicingAPI

// AppConfigStore of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine: AppConfigStore {
    public func appConfigValues(keys: [String], section: String) async -> AppConfigOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.appConfigValues(keys: keys, section: section).toOutcome(keys)
        }
    }

    public func setAppConfigValue(key: String, value: String, section: String) async -> AppConfigOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setAppConfigValue(key: key, value: value, section: section).toOutcome([key])
        }
    }

    public func recentProjects() async -> [String]? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) -> [String]? in
            let projects = try NativeBindings.recentProjects()
            return projects.status == .success ? projects.values : nil
        }
    }

    public func setRecentProjects(projects: [String]) async -> [String]? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) -> [String]? in
            let written = try NativeBindings.setRecentProjects(projects: projects)
            return written.status == .success ? written.values : nil
        }
    }
}
