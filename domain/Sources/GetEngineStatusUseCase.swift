import CoreModel
import SlicingAPI

public final class GetEngineStatusUseCase: Sendable {
    private let engine: any SlicerEngine

    public init(engine: any SlicerEngine) {
        self.engine = engine
    }

    // Kotlin catches an exception of status() as EngineStatus("unavailable",
    // ready = false, its message); the Swift port's status() throws none.
    public func callAsFunction() async -> EngineStatus { await engine.status() }
}
