// Port of :domain PlateUseCases.kt of the Android version: AddPrimitiveUseCase.

import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// MenuFactory's "Add Primitive" over empty space (ObjectList::load_shape_object):
/// a shape of create_mesh() joins the plate as an object named [name], in the
/// empty cell nearest to its centre, and is selected ("Add Primitive"). Its
/// size is the one PrimitiveSizeDialog asks for, in primitive_size_fields()
/// order; empty for the default size.
public final class AddPrimitiveUseCase: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(inspector: any PlateInspector, sceneFiles: any SceneFiles, repository: any PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ shape: String, _ name: String, _ size: [Double] = []) {
        var request: ([PlateObject], SlicingProfileSelection)?
        repository.update { state in
            request = nil
            guard !state.busy, let profiles = state.profiles, !state.objects.contains(where: { $0.placing }) else { return }
            request = (state.objects, profiles)
            state.importing = true
            state.problem = nil
        }
        guard let request else { return }
        let (plate, profiles) = request
        applicationScope.launch {
            let prefix = self.sceneFiles.newImportPrefix()
            let outcome = await self.inspector.addPrimitive(
                plate: plate.map { $0.placed() }, shape: shape, name: name, profiles: profiles, prefix: prefix, size: size
            )
            // Kotlin's catch of the CancellationException the call threw, which it rethrows.
            if Task.isCancelled {
                self.sceneFiles.deleteImport(prefix: prefix)
                self.repository.update { $0.importing = false }
                return
            }
            // An object of no file names its G-code after itself.
            let added: [PlateObject] = if case .success(let success) = outcome { success.objects.map { $0.toPlateObject(name) } } else { [] }
            if added.isEmpty { self.sceneFiles.deleteImport(prefix: prefix) }
            let failure: String? = if case .failure(let failure) = outcome { failure.message } else { nil }
            self.repository.update { state in
                if !added.isEmpty {
                    var recorded = state.recorded()
                    recorded.importing = false
                    recorded.objects = state.objects + added
                    // paste_objects_into_list() selects it.
                    recorded.selectedInstances = added.allCopies()
                    recorded.selectedPart = nil
                    recorded.selectedRange = nil
                    recorded.result = nil
                    state = recorded.joiningPlates(added)
                } else {
                    state.importing = false
                    state.problem = PlateProblem(kind: .importFailed, detail: failure)
                }
            }
        }
    }
}
