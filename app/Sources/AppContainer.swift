import SlicingAPI
import SlicingNative

/// The composition root, as the Android version's AppContainer: it builds the
/// adapters once per process and hands the ports to the screens.
@MainActor
final class AppContainer {
    let slicerEngine: any SlicerEngine
    let presetManager: any PresetManager

    init() {
        let engine: NativeSlicerEngine
        do {
            engine = NativeSlicerEngine(directories: try OrcaAssets.directories())
        } catch {
            // Without Application Support or its resources the app cannot work at all.
            fatalError("OrcaSlicer's directories are unavailable: \(error)")
        }
        slicerEngine = engine
        presetManager = engine
    }
}
