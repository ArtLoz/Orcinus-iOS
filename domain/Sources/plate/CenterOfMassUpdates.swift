import CoreConcurrency
import CoreModel
import SlicingAPI

/// GLCanvas3D::CenterOfMass::render() weighs the objects for every frame while
/// "Center of mass" is on, from the meshes and the filament densities, which
/// Plater::on_config_change() redraws for when filament_density changes. The
/// app asks the engine whenever the objects, the presets or their values
/// change while the markers show, in the objects' own coordinates, so a copy
/// that only moves keeps what its object weighs; the plate keeps the answer.
public final class CenterOfMassUpdates: Sendable {
    private let inspector: any PlateInspector
    private let repository: any PlateRepository
    private let preferences: AppPreferences
    private let applicationScope: AppScope

    public init(inspector: any PlateInspector, repository: any PlateRepository, preferences: AppPreferences, applicationScope: AppScope) {
        self.inspector = inspector
        self.repository = repository
        self.preferences = preferences
        self.applicationScope = applicationScope
    }

    private struct Input: Hashable, Sendable {
        var shown: Bool
        var objects: [PlacedModel]
        var profiles: SlicingProfileSelection?
        var presetValues: [[String]?]

        /// What the masses depend on: the copies' placements are left out.
        var weighed: Input {
            var weighed = self
            for index in weighed.objects.indices { weighed.objects[index].instances = [] }
            return weighed
        }
    }

    public func start() {
        applicationScope.launch {
            let inputs = combine(self.repository.state, self.preferences.canvas) { state, canvas in
                Input(
                    shown: canvas.centerOfMass,
                    objects: state.objects.map { $0.placed() },
                    profiles: state.profiles,
                    presetValues: state.presetValues()
                )
            }
            // distinctUntilChangedBy(Input::weighed); mapLatest { }: the work
            // for an input is cancelled by the next one, which waits for it to end.
            var last: Input?
            var latest: Task<Void, Never>?
            for await input in inputs {
                let weighed = input.weighed
                if weighed == last { continue }
                last = weighed
                latest?.cancel()
                await latest?.value
                latest = Task {
                    var masses = LinkedHashMap<ScenePath, ObjectMass>()
                    if input.shown, let profiles = input.profiles, !input.objects.isEmpty,
                       let weighed = await self.inspector.objectMasses(plate: input.objects, profiles: profiles),
                       weighed.count == input.objects.count {
                        masses = LinkedHashMap(zip(input.objects.map(\.mesh), weighed).map { ($0, $1) })
                    }
                    if Task.isCancelled { return }
                    self.repository.update { [masses] state in if state.objectMasses != masses { state.objectMasses = masses } }
                }
            }
            latest?.cancel()
        }
    }
}
