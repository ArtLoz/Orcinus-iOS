import CoreConcurrency
import DataPlate
import Domain
import SlicingAPI
import SlicingNative

/// Composition root of the app, as the Android version's AppContainer:
/// adapters, the plate repository, and the use cases every screen gets.
/// Created once per process by the app. It grows with the use cases each
/// stage ports.
@MainActor
final class AppContainer {
    /// Work that must outlive a screen, such as a running slice.
    let applicationScope = AppScope()

    let plateRepository: any PlateRepository = InMemoryPlateRepository()

    let slicerEngine: any SlicerEngine
    /// The engine itself, for the check screens of stage M0 until it offers
    /// every port (PresetManager among them).
    let engine: NativeSlicerEngine

    init() {
        do {
            engine = NativeSlicerEngine(directories: try OrcaAssets.directories())
        } catch {
            // Without Application Support or its resources the app cannot work at all.
            fatalError("OrcaSlicer's directories are unavailable: \(error)")
        }
        slicerEngine = engine
    }
}
