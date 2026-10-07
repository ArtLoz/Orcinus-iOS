import CoreModel
import SlicingAPI

/// The faces a copy of an object on the plate can lie on, for OrcaSlicer's "Lay on face" tool.
public final class DescribeFlatteningPlanesUseCase: Sendable {
    private let inspector: any PlateInspector

    public init(inspector: any PlateInspector) {
        self.inspector = inspector
    }

    public func callAsFunction(
        _ plateObject: PlateObject,
        _ instance: PlateInstance,
        _ profiles: SlicingProfileSelection
    ) async -> FlatteningPlanesOutcome {
        await inspector.flatteningPlanes(plateObject: plateObject.placed(), profiles: profiles, placement: instance.inspection.placement)
    }
}
