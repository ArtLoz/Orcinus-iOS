// Port of :domain PlateUseCases.kt of the Android version: ObservePlateUseCase.
// The Kotlin file is split into this folder, one Swift file per class or
// small family of classes; its file-private helpers are internal here.

import CoreConcurrency
import CoreModel

// Plate use cases run long operations in the application scope, so an import
// or a slice outlives the screen that started it. Results land in the
// repository, which every screen observes. Objects are told apart by their
// mesh files.

public final class ObservePlateUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction() -> StateFlow<PlateState> { repository.state }
}
