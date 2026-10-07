import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// OrcaSlicer's cut gizmo (GLGizmoCut3D) sees its plane through the engine:
/// while it is open on a copy the engine keeps the object, as the gizmo's
/// clippers keep its meshes, and describes every position of the plane — the
/// size of what it cuts, whether it goes through the object, and the outline
/// and section of the cut, as meshes for the 3D view. The cut itself is
/// [EditPlateObjectUseCase.cut].
public final class CutObjectUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    /// Where the meshes of the open gizmo are written; null while it is closed.
    private let meshes = Mutex<ScenePath?>(nil)

    /// Opens the gizmo on the copy at [instance] of the object with the [mesh] file.
    public func begin(_ mesh: ScenePath, _ instance: Int) async -> CutObjectOutcome {
        let state = repository.state.value
        let target = state.objects.first { $0.mesh == mesh }
        let profiles = state.profiles
        guard let target, let profiles, !state.busy, target.instances.indices.contains(instance) else {
            return .failure(CutObjectOutcome.Failure(message: "The plate is not ready to be cut"))
        }
        await end()
        meshes.withLock { $0 = sceneFiles.newCutMeshes() }
        return await inspector.beginCut(plateObject: target.placed(), instance: instance, profiles: profiles)
    }

    /// What the gizmo shows of [plane], ObjectCut.plane, with [connectors] on it
    /// and the snaps' proportions, or with the dovetail cut's [groove], whose
    /// parts are worked out too while [preview]; the section leaves out the
    /// contours the pieces of a right click, [parts], join over.
    public func describe(
        _ plane: Transform3,
        _ connectors: [CutConnector],
        _ snapSpace: Double,
        _ snapBulge: Double,
        _ groove: CutGroove? = nil,
        preview: Bool = false,
        parts: CutPartSelection? = nil
    ) async -> CutPlaneOutcome {
        guard let prefix = meshes.withLock({ $0 }) else { return .failure(CutPlaneOutcome.Failure(message: "The cut gizmo is not open")) }
        return await inspector.describeCutPlane(
            plane: plane,
            connectors: connectors,
            snapSpace: snapSpace,
            snapBulge: snapBulge,
            groove: groove,
            preview: preview,
            parts: parts,
            meshPrefix: prefix
        )
    }

    /// A right click on the object (process_contours() and toggle_selection()):
    /// its pieces split by [CutPartSelection.plane] as they go now, the one the
    /// ray from [origin] along [direction] meets first turned over.
    public func selectPart(_ parts: CutPartSelection, _ origin: Vector3, _ direction: Vector3) async -> CutPartsOutcome {
        guard let prefix = meshes.withLock({ $0 }) else { return .failure(CutPartsOutcome.Failure(message: "The cut gizmo is not open")) }
        return await inspector.selectCutPart(parts: parts, origin: origin, direction: direction, meshPrefix: prefix)
    }

    /// Closes the gizmo: the engine lets the object go, and the meshes it wrote are gone.
    public func end() async {
        guard let prefix = meshes.withLock({ $0 }) else { return }
        meshes.withLock { $0 = nil }
        await inspector.endCut()
        sceneFiles.deleteImport(prefix: prefix)
    }
}
