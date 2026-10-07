// Port of :domain PlateUseCases.kt of the Android version:
// AddCalibrationCubeToPlateUseCase and the PlateObjectLoader it adds with.

import CoreConcurrency
import CoreModel
import StorageAPI

/// Adds OrcaSlicer's 20 mm calibration cube to the plate.
public final class AddCalibrationCubeToPlateUseCase: Sendable {
    private let loader: PlateObjectLoader

    public init(
        inspectModel: InspectModelUseCase,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        loader = PlateObjectLoader(inspectModel: inspectModel, sceneFiles: sceneFiles, repository: repository, applicationScope: applicationScope)
    }

    public func callAsFunction() {
        loader.load { inspect in
            await inspect(.builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm))).map {
                .calibrationCube(PlateObject.CalibrationCube(instances: [PlateInstance(inspection: $0)]))
            }
        }
    }
}

/// Adds an object to the plate, as Plater::priv::load_model_objects() does. The
/// plate is busy while OrcaSlicer loads the object and places it among the
/// objects on the plate in the application scope. The object joins the end of
/// the plate's list, and G-code sliced before no longer applies; a failure
/// leaves the plate as it was, without the new mesh file, and reports the problem.
final class PlateObjectLoader: Sendable {
    private let inspectModel: InspectModelUseCase
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    init(inspectModel: InspectModelUseCase, sceneFiles: any SceneFiles, repository: any PlateRepository, applicationScope: AppScope) {
        self.inspectModel = inspectModel
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    func load(
        _ block: @escaping @Sendable (_ inspect: (ModelSource) async -> Result<ModelInspection, any Error>) async -> Result<PlateObject, any Error>
    ) {
        var request: (SlicingProfileSelection, [PlacedModel])?
        repository.update { state in
            request = nil
            guard !state.busy, let profiles = state.profiles else { return }
            request = (profiles, state.objects.map { $0.placed() })
            state.importing = true
            state.problem = nil
        }
        guard let request else { return }
        let (selection, plate) = request
        applicationScope.launch {
            var meshes: [ScenePath] = []
            let loaded = await block { source in
                let mesh = self.sceneFiles.newObjectMesh()
                meshes.append(mesh)
                switch await self.inspectModel(source, selection, mesh, plate) {
                case .success(let inspected): return .success(inspected.inspection)
                case .failure(let inspected): return .failure(InspectionFailure(message: inspected.message))
                }
            }
            // Kotlin's catch of the CancellationException the block threw, which it rethrows.
            if Task.isCancelled {
                meshes.forEach { self.sceneFiles.deleteObjectMesh(mesh: $0) }
                return
            }

            self.repository.update { state in
                switch loaded {
                case .success(let plateObject):
                    var recorded = state.recorded()
                    recorded.importing = false
                    recorded.objects = state.objects + [plateObject]
                    // load_model_objects() selects the object it added.
                    recorded.selectedInstances = [plateObject].allCopies()
                    recorded.selectedPart = nil
                    recorded.selectedRange = nil
                    recorded.result = nil
                    state = recorded.joiningPlates([plateObject])
                case .failure(let error):
                    state.importing = false
                    state.problem = PlateProblem(kind: .importFailed, detail: (error as? InspectionFailure)?.message)
                }
            }
            let shown = (try? loaded.get())?.mesh
            meshes.filter { $0 != shown }.forEach { self.sceneFiles.deleteObjectMesh(mesh: $0) }
        }
    }

    /// Kotlin's IllegalArgumentException with the message of the inspection that failed.
    struct InspectionFailure: Error {
        let message: String
    }
}
