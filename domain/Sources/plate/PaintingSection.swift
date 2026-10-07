import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// ObjectClipper::render_cut() of a painting tool's "Section view": the cut of
/// the volumes of the painted copy's object at the plane, where the copy
/// stands on the plate, as a mesh named anew each time; the one shown before
/// goes.
public final class PaintingSectionUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    private let prefix = Mutex<ScenePath?>(nil)
    private let made = Mutex(0)
    private let shown = Mutex<ScenePath?>(nil)

    /// The cut of the copy [copy] at [plane]; null while the plane meets nothing.
    public func section(_ copy: PlateInstanceId, _ plane: ClippingPlane) async -> ScenePath? {
        let state = repository.state.value
        guard let profiles = state.profiles else { return nil }
        guard let target = state.objects.withMesh(copy.mesh) else { return nil }
        guard let instance = target.instances.getOrNull(copy.instance) else { return nil }
        let base = prefix.withLock { prefix in
            if prefix == nil { prefix = sceneFiles.newCutMeshes() }
            return prefix!
        }
        let number = made.withLock { made in
            defer { made += 1 }
            return made
        }
        let path = ScenePath("\(base.value)-\(number)-painting-section.mesh")
        let cut = await inspector.paintingSection(
            plateObject: target.placed(),
            profiles: profiles,
            placement: instance.inspection.placement,
            plane: plane,
            meshPath: path
        )
        if let before = shown.withLock({ $0 }), before != cut { sceneFiles.deleteObjectMesh(mesh: before) }
        shown.withLock { $0 = cut }
        return cut
    }

    /// ObjectClipper::on_release(): the cut goes with the tool, or with a section back at 0.
    public func clear() {
        if let before = shown.withLock({ $0 }) { sceneFiles.deleteObjectMesh(mesh: before) }
        shown.withLock { $0 = nil }
    }
}
