import CoreModel
import SlicingAPI

/// Commits a manipulation of every object on the plate at once, as OrcaSlicer's
/// orient and arrange jobs do: the job numbered [job] tells [progress] what it
/// got to, and [cancel] stops it.
public final class PlaceModelsUseCase: Sendable {
    private let inspector: any PlateInspector

    public init(inspector: any PlateInspector) {
        self.inspector = inspector
    }

    public func callAsFunction(
        _ plate: [PlacedModel],
        _ profiles: SlicingProfileSelection,
        _ manipulation: PlateManipulation,
        _ job: Int64 = 0,
        _ progress: (@Sendable (PlateJobProgress) -> Void)? = nil
    ) async -> PlateInspectionOutcome {
        if plate.isEmpty {
            return .failure(PlateInspectionOutcome.Failure(message: "The plate has no objects"))
        }
        if plate.contains(where: { placed in placed.instances.contains { copy in copy.placement.columns.contains { !$0.isFinite } } }) {
            return .failure(PlateInspectionOutcome.Failure(message: "A placement is not a finite transformation"))
        }
        return if let progress {
            await inspector.placeObjects(plate: plate, profiles: profiles, manipulation: manipulation, job: job, progress: progress)
        } else {
            await inspector.placeObjects(plate: plate, profiles: profiles, manipulation: manipulation)
        }
    }

    /// The Cancel of the job numbered [job].
    public func cancel(_ job: Int64) { inspector.cancelPlacement(job: job) }
}
