import CoreConcurrency
import CoreModel

/// Single source of truth for the plate. Screens observe it; plate use cases are
/// the only writers. Implemented by DataPlate.
public protocol PlateRepository: Sendable {
    var state: StateFlow<PlateState> { get }

    /// Applies `transform` atomically to the current state: Kotlin's
    /// `update { it.copy(a = b) }` is `update { $0.a = b }`.
    func update(_ transform: (inout PlateState) -> Void)
}
