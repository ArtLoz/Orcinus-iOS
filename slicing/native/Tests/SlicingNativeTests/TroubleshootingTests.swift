import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// The Troubleshoot Center's Profiles section: the counts of the loaded
    /// profiles, which its JSON overview repeats, and the system profiles'
    /// cleaning, which waits for the engine's next start.
    @Test func theTroubleshootCenterCountsTheLoadedProfiles() async throws {
        let engine = Self.engine
        let overview = try #require(await engine.profilesOverview())
        #expect(!overview.systemCleaned)
        #expect(overview.filaments.system > 0)
        let json = try #require(try JSONSerialization.jsonObject(with: Data(overview.json.utf8)) as? [String: Any])
        let counts = try #require(json["Overview"] as? [String: Int])
        #expect(counts["printers__act"] == overview.printers.active)
        #expect(counts["printers__usr"] == overview.printers.user)
        #expect(counts["filaments_act"] == overview.filaments.active)
        #expect(counts["filaments_usr"] == overview.filaments.user)
        #expect(counts["processes_act"] == overview.processes.active)
        #expect(counts["processes_usr"] == overview.processes.user)
        #expect((json["printers_enabled"] as? [Any])?.count == overview.printers.active)

        #expect(await engine.cleanSystemProfiles())
        #expect(await engine.profilesOverview()?.systemCleaned == true)
        // The mark is the next start's; the engine of these tests never starts again.
        try FileManager.default.removeItem(at: Self.work.appending(path: "data/system.clean"))
        #expect(await engine.profilesOverview()?.systemCleaned == false)
    }
}
