import CoreModel
import NativeBridge
import SlicingAPI

// ProfileUpdater of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine: ProfileUpdater {
    public func profileUpdateRequest(startup: Bool) async -> ProfileUpdateRequest {
        await whenReady({ _ in ProfileUpdateRequest(enabled: false, vendor: "", url: "") }) { () throws(NativeEngineError) in
            let request = try NativeBindings.profileUpdateRequest(startup: startup)
            return ProfileUpdateRequest(enabled: request.enabled, vendor: request.vendor, url: request.url)
        }
    }

    public func profileUpdateAnswer(vendor: String, answer: ProfileCheckAnswer) async -> ProfileDownload? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) -> ProfileDownload? in
            let values = try NativeBindings.profileUpdateAnswer(vendor: vendor, httpStatus: Int32(answer.status), body: answer.body, error: answer.error)
            let download = ProfileDownload(url: values.url, path: values.path)
            return !download.url.isEmpty && !download.path.isEmpty ? download : nil
        }
    }

    public func cacheProfileUpdate(vendor: String) async -> Bool {
        await whenReady({ _ in false }) { () throws(NativeEngineError) in try NativeBindings.cacheProfileUpdate(vendor: vendor) }
    }

    public func profileUpdates() async -> [ProfileUpdate] {
        await whenReady({ _ in [] }) { () throws(NativeEngineError) in
            try NativeBindings.profileUpdates().map { ProfileUpdate(vendor: $0.vendor, version: $0.version, changelog: $0.changelog, forced: $0.forced) }
        }
    }

    public func performProfileUpdates() async -> Bool {
        await whenReady({ _ in false }) { () throws(NativeEngineError) in try NativeBindings.performProfileUpdates() }
    }

    public func reloadSystemPresets() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.reloadSystemPresets().toOutcome()
        }
    }
}
