import CoreConcurrency
import CoreModel
import Domain
import Testing

/// The domain's tests keep their own repositories, as the Android version's do.
@Suite struct PlateRepositoryTests {
    private final class Repository: PlateRepository {
        let state = StateFlow(PlateState())

        func update(_ transform: (inout PlateState) -> Void) {
            state.update(transform)
        }
    }

    @Test func anUpdateChangesTheStateObserversSee() {
        let repository = Repository()
        repository.update { $0.sliceMode = .all }
        #expect(repository.state.value.sliceMode == .all)
    }
}
