import CoreConcurrency
import CoreModel
import SlicingAPI

/// GLVolumeCollection::render() asks get_selection_support_normal_z() for every
/// frame, so the canvas's "Overhangs" follow the support settings as soon as
/// they change. The app asks the engine again whenever the selected presets or
/// the values of the edited ones change, and the plate keeps the answer.
public final class OverhangUpdates: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(inspector: any PlateInspector, repository: any PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.repository = repository
        self.applicationScope = applicationScope
    }

    private struct Input: Hashable, Sendable {
        var profiles: SlicingProfileSelection?
        var presetValues: [[String]?]
    }

    public func start() {
        applicationScope.launch {
            // map { } and distinctUntilChanged() as the collector runs them: on
            // each state it takes, the newest while it was busy.
            var last: Input?
            for await state in self.repository.state.values() {
                let input = Input(profiles: state.profiles, presetValues: state.presetValues())
                if input == last { continue }
                last = input
                let normalZ: Float? = if let profiles = input.profiles { await self.inspector.overhangNormalZ(profiles: profiles) } else { nil }
                if Task.isCancelled { return }
                self.repository.update { state in if state.overhangNormalZ != normalZ { state.overhangNormalZ = normalZ } }
            }
        }
    }
}
