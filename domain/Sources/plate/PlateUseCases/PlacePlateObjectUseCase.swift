// Port of :domain PlateUseCases.kt of the Android version: PlacePlateObjectUseCase.

import CoreConcurrency
import CoreModel

/// Commits a manipulation of an object on the plate, as OrcaSlicer's canvas
/// does after a move, rotation, or scale, or after its orientation tools. The
/// object stands at the new placement at once and G-code sliced for the old one
/// no longer applies; OrcaSlicer then settles the placement (resting the object
/// on the plate as the manipulation requires, or finding its orientation) and
/// reports its size and whether it fits the build volume. Until then the plate
/// cannot be sliced.
///
/// The object is the one with the [mesh] file, so a placement that arrives
/// after the object was deleted changes nothing; nor does one while the plate
/// is busy, or a move, rotation, or scale that leaves the placement as it was.
/// An answer for a placement that a newer one replaced is ignored.
public final class PlacePlateObjectUseCase: Sendable {
    private let placeModel: PlaceModelUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(placeModel: PlaceModelUseCase, repository: any PlateRepository, applicationScope: AppScope) {
        self.placeModel = placeModel
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// [record] takes a snapshot before the change, as the canvas does before it
    /// commits a manipulation; an action that places copies it has already
    /// recorded leaves it out. [gizmoAction] is the snapshot's type: the move
    /// and rotate windows' values take a GizmoAction snapshot.
    public func callAsFunction(
        _ id: PlateInstanceId,
        _ placement: Transform3,
        _ manipulation: Manipulation = .move,
        record: Bool = true,
        gizmoAction: Bool = false
    ) {
        var request: (PlateObject, Transform3, SlicingProfileSelection)?
        // The copy where it stood, which leaves its plate or not.
        var stood: PlateInstance?
        repository.update { state in
            request = nil
            guard let target = state.objects.withMesh(id.mesh),
                  let copy = target.instances.getOrNull(id.instance),
                  let profiles = state.profiles,
                  !state.busy else { return }
            let unchanged = copy.inspection.placement == placement && manipulation.keepsUnchangedPlacement()
            if unchanged { return }
            var inspection = copy.inspection
            inspection.placement = placement
            let moved = target.with(id.instance, inspection, placing: true)
            request = (moved, copy.inspection.placement, profiles)
            stood = copy
            // G-code no longer applies once the copy stands elsewhere.
            var changed = record ? state.recorded(gizmoAction: gizmoAction) : state
            changed.objects = state.objects.replaced(moved)
            changed.result = placement == copy.inspection.placement ? state.result : nil
            state = changed
        }
        guard let request else { return }
        let (target, previous, profiles) = request
        let autoDrop = target.instances[id.instance].autoDrop
        applicationScope.launch { [stood] in
            let outcome = await self.placeModel(target.placed(), profiles, previous, placement, autoDrop, manipulation, id.instance)
            // Kotlin rethrows the CancellationException the call threw.
            if Task.isCancelled { return }
            self.repository.update { state in
                guard let current = state.objects.withMesh(id.mesh),
                      let copy = current.instances.getOrNull(id.instance),
                      copy.inspection.placement == placement else { return }
                switch outcome {
                case .success(let success):
                    // Selection::synchronize_unselected_instances(): the other copies the
                    // manipulation changed, unless they were moved since.
                    let followed = success.synchronized.filter { index, _ in
                        index != id.instance &&
                            current.instances.getOrNull(index)?.inspection.placement == target.instances.getOrNull(index)?.inspection.placement
                    }
                    var placed = current.with(id.instance, success.inspection, placing: false)
                    // Selection::scale_and_translate(): the copy's place in the assembly view takes its new scale.
                    let assemble = (manipulation == .scale ? copy.assemble : nil)?
                        .withScalingFactor(success.inspection.placement.scalingFactor())
                    if let assemble {
                        var instance = placed.instances[id.instance]
                        instance.assemble = assemble
                        placed = placed.withInstance(id.instance, instance)
                    }
                    placed = followed.reduce(placed) { synchronized, entry in
                        var instance = synchronized.instances[entry.key]
                        instance.inspection = entry.value
                        return synchronized.withInstance(entry.key, instance)
                    }
                    var changed = state
                    changed.objects = state.objects.replaced(placed)
                    changed.result = success.inspection.placement == previous && followed.isEmpty ? state.result : nil
                    state = changed.joiningPlate(id.mesh, id.instance, stood)
                case .failure(let failure):
                    state.objects = state.objects.replaced(current.with(id.instance, copy.inspection, placing: false))
                    state.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                }
            }
        }
    }

    /// A manipulation of the copy where it stands: the object menu's Center, Drop and Mirror.
    public func callAsFunction(_ id: PlateInstanceId, _ manipulation: Manipulation) {
        guard let copy = repository.state.value.objects.withMesh(id.mesh)?.instances.getOrNull(id.instance) else { return }
        callAsFunction(id, copy.inspection.placement, manipulation)
    }
}

// PlacePlateObjectUseCase's own extension, which Kotlin declares inside the class.

private extension Manipulation {
    /// Moves, rotations, and scales that end where they began change nothing; the other manipulations still act.
    func keepsUnchangedPlacement() -> Bool { self == .move || self == .rotate || self == .scale }
}
