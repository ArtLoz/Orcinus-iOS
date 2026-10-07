import CoreModel
import SlicingAPI

/// Loads a model and places it on the plate of [profiles]'s printer beside the
/// objects already there, writing its mesh to a file.
public final class InspectModelUseCase: Sendable {
    private let inspector: any PlateInspector

    public init(inspector: any PlateInspector) {
        self.inspector = inspector
    }

    public func callAsFunction(
        _ model: ModelSource,
        _ profiles: SlicingProfileSelection,
        _ mesh: ScenePath,
        _ plate: [PlacedModel]
    ) async -> ModelInspectionOutcome {
        if case .localFile(let file) = model, file.path.value.isBlank {
            return .failure(ModelInspectionOutcome.Failure(message: "Model path is empty"))
        }
        return await inspector.inspect(model: model, profiles: profiles, mesh: mesh, plate: plate)
    }
}
