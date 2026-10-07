import CoreModel
import SlicingAPI

public final class CancelSliceUseCase: Sendable {
    private let engine: any SlicerEngine

    public init(engine: any SlicerEngine) {
        self.engine = engine
    }

    public func callAsFunction(_ jobId: SliceJobId) async -> Bool { await engine.cancel(jobId: jobId) }
}
