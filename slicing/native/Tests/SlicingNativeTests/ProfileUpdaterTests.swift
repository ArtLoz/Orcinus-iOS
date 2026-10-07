import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// PresetUpdater without a server: the check of the selected printer's
    /// vendor, the answers that name no bundle and one that names a newer
    /// bundle, an empty cache that updates nothing, and the presets loaded again.
    @Test func theProfileUpdaterFollowsTheServersAnswers() async throws {
        let engine = Self.engine
        let request = await engine.profileUpdateRequest(startup: true)
        // A vendor is asked about once while the app runs, with OrcaSlicer's version.
        if !request.url.isEmpty {
            #expect(request.enabled && request.url.contains("vendor=\(request.vendor)"))
        }
        #expect(await engine.profileUpdateRequest(startup: false).url.isEmpty)

        let vendor = "OrcinusTestVendor"
        #expect(await engine.profileUpdateAnswer(vendor: vendor, answer: ProfileCheckAnswer(status: 0, body: "", error: "offline")) == nil)
        #expect(await engine.profileUpdateAnswer(vendor: vendor, answer: ProfileCheckAnswer(status: 200, body: "{}")) == nil)
        let download = try #require(await engine.profileUpdateAnswer(
            vendor: vendor,
            answer: ProfileCheckAnswer(status: 200, body: #"{"vendor_version": "99.0.0.0", "download_url": "https://example.invalid/bundle.zip"}"#)
        ))
        #expect(download.url == "https://example.invalid/bundle.zip")
        #expect(download.path.hasSuffix(vendor + ".tmp") || download.path.contains(vendor))

        // Nothing was downloaded into the cache.
        #expect(await !engine.cacheProfileUpdate(vendor: vendor))
        #expect(await engine.profileUpdates().isEmpty)
        #expect(await engine.performProfileUpdates())

        let presets = try #require(Self.presets(await engine.presets()))
        let reloaded = try #require(Self.presets(await engine.reloadSystemPresets()))
        #expect(reloaded.selection == presets.selection)
    }
}
