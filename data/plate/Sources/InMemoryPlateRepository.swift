import CoreConcurrency
import CoreModel
import Domain

/// The plate kept in memory for the life of the process. Saving and reopening
/// projects will replace this implementation, not its callers. The presets live
/// in the engine's app configuration, which outlives the process.
public final class InMemoryPlateRepository: PlateRepository {
    private let mutableState = StateFlow(PlateState())

    public var state: StateFlow<PlateState> { mutableState }

    public init() {}

    public func update(_ transform: (inout PlateState) -> Void) {
        mutableState.update(transform)
    }
}
