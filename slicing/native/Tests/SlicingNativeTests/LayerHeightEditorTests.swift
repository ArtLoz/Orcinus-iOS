import CoreModel
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// GLCanvas3D::LayersEditing on the 20 mm cube: it opens on the plain
    /// profile, takes the adaptive one, accepts it as the object's, and closes.
    @Test func theLayerHeightEditorAcceptsTheCubesAdaptiveProfile() async throws {
        let engine = Self.engine
        let presets = try #require(Self.presets(await engine.presets()))

        let begun = try #require(Self.layerEditingOf(await engine.begin(plate: [Self.cube], index: 0, profiles: presets.selection, plateSettings: ModelSettings())))
        #expect(abs(begun.objectMaxZ - 20) < 0.001)
        #expect(begun.layerHeight > 0)
        #expect(begun.minLayerHeight > 0 && begun.minLayerHeight <= begun.layerHeight)
        #expect(begun.maxLayerHeight >= begun.layerHeight)
        #expect(begun.fixed)
        // generate_object_layers(): the bottom and top of every layer, from the bed to the top.
        #expect(begun.layers.count >= 2 && begun.layers.count % 2 == 0)
        #expect(abs((begun.layers.last ?? 0) - 20) < 0.001)

        // "Add detail" pressed at mid height: thinner layers there, which Smoothing evens out.
        let detailed = try #require(Self.layerEditingOf(await engine.edit(action: .decrease, z: 10, strength: 0.2, bandWidth: 2)))
        #expect(!detailed.fixed)
        #expect(detailed.layers.count > begun.layers.count)
        let smoothed = try #require(Self.layerEditingOf(await engine.smooth(radius: 5, keepMin: false)))
        #expect(!smoothed.profile.isEmpty)

        let adapted = try #require(Self.layerEditingOf(await engine.adaptive(quality: 0.5)))
        #expect(!adapted.profile.isEmpty && adapted.profile.count % 2 == 0)
        #expect(abs(adapted.objectMaxZ - 20) < 0.001)

        let accepted = try #require(Self.layerEditingOf(await engine.accept()))
        #expect(accepted.profile == adapted.profile)
        #expect(accepted.layers == adapted.layers)

        let reset = try #require(Self.layerEditingOf(await engine.reset()))
        #expect(reset.fixed)

        await engine.end()
        // The engine forgot the object: an edit has nothing to work on.
        guard case .failure(let failure) = await engine.adaptive(quality: 0.5) else {
            Issue.record("The layer heights were still edited after end()")
            return
        }
        #expect(!failure.message.isEmpty)
    }

    static func layerEditingOf(_ outcome: LayerEditingOutcome) -> LayerEditing? {
        if case .success(let success) = outcome {
            return success.editing
        }
        Issue.record("The layer heights failed: \(outcome)")
        return nil
    }
}
