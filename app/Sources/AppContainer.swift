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

    /// The engine in the app's process, which offers every port of SlicingAPI:
    /// the Android version's RemoteSlicerEngine, which reaches its :slicer process.
    let engine: NativeSlicerEngine

    let plateRepository: any PlateRepository = InMemoryPlateRepository()

    init() {
        do {
            engine = NativeSlicerEngine(directories: try OrcaAssets.directories())
        } catch {
            // Without Application Support or its resources the app cannot work at all.
            fatalError("OrcaSlicer's directories are unavailable: \(error)")
        }
    }
}
