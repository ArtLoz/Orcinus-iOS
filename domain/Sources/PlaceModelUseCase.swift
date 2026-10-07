import CoreModel
import SlicingAPI

/// Commits a manipulation of a placed model from one instance transformation to another, as OrcaSlicer does.
public final class PlaceModelUseCase: Sendable {
    private let inspector: any PlateInspector

    public init(inspector: any PlateInspector) {
        self.inspector = inspector
    }

    public func callAsFunction(
        _ plateObject: PlacedModel,
        _ profiles: SlicingProfileSelection,
        _ previous: Transform3,
        _ placement: Transform3,
        _ autoDrop: Bool,
        _ manipulation: Manipulation,
        /// The copy of [plateObject] the manipulation is of; its others may follow it.
        _ instance: Int = 0
    ) async -> ModelInspectionOutcome {
        if (previous.columns + placement.columns).contains(where: { !$0.isFinite }) {
            return .failure(ModelInspectionOutcome.Failure(message: "The placement is not a finite transformation"))
        }
        return await inspector.place(
            plateObject: plateObject, profiles: profiles, previous: previous, placement: placement, autoDrop: autoDrop,
            manipulation: manipulation, instance: instance
        )
    }
}
