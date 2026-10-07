import CoreModel
import NativeBridge
import SlicingAPI

// LayerHeightEditor of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine: LayerHeightEditor {
    public func begin(plate: [PlacedModel], index: Int, profiles: SlicingProfileSelection, plateSettings: ModelSettings) async -> LayerEditingOutcome {
        await layerEditing { () throws(NativeEngineError) in
            try NativeBindings.beginLayerEditing(
                plate: nativePlate(plate),
                objectIndex: Int32(index),
                profiles: nativeProfilesWithAllFilaments(profiles),
                plateSettings: nativeSettings(plateSettings)
            )
        }
    }

    public func edit(action: LayerHeightEdit, z: Double, strength: Double, bandWidth: Double) async -> LayerEditingOutcome {
        await layerEditing { () throws(NativeEngineError) in
            try NativeBindings.editLayerHeights(
                action: NativeLayerHeightEdit(rawValue: Int64(action.ordinal)) ?? .increase,
                z: z,
                strength: strength,
                bandWidth: bandWidth
            )
        }
    }

    public func adaptive(quality: Double) async -> LayerEditingOutcome {
        await layerEditing { () throws(NativeEngineError) in try NativeBindings.adaptiveLayerHeights(quality: quality) }
    }

    public func smooth(radius: Int, keepMin: Bool) async -> LayerEditingOutcome {
        await layerEditing { () throws(NativeEngineError) in try NativeBindings.smoothLayerHeights(radius: Int32(radius), keepMin: keepMin) }
    }

    public func reset() async -> LayerEditingOutcome {
        await layerEditing { () throws(NativeEngineError) in try NativeBindings.resetLayerHeights() }
    }

    public func accept() async -> LayerEditingOutcome {
        await layerEditing { () throws(NativeEngineError) in try NativeBindings.acceptLayerHeights() }
    }

    public func end() async {
        await thread.perform { _ = try? NativeBindings.endLayerEditing() }
    }

    private func layerEditing(_ call: @escaping @Sendable () throws(NativeEngineError) -> NativeLayerEditing) async -> LayerEditingOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try call()
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not edit the layer heights")))
            }
            return .success(.init(editing: LayerEditing(
                profile: result.profile,
                layers: result.layers,
                objectMaxZ: result.objectMaxZ,
                layerHeight: result.layerHeight,
                minLayerHeight: result.minLayerHeight,
                maxLayerHeight: result.maxLayerHeight,
                objectPrintZHeight: result.objectPrintZHeight,
                fixed: result.fixed
            )))
        }
    }
}
