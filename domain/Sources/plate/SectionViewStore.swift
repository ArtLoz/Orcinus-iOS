import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// The canvas section view (GLCanvas3D::SectionView): one the Prepare and
/// Preview pages share (Plater's share_section_view()), as long as the app
/// runs; the assembly view keeps one of its own.
public final class SectionViewStore: Sendable {
    private let state = StateFlow(SectionView())
    public var section: StateFlow<SectionView> { state }

    public init() {}

    /// set_section_view_ratio().
    public func setRatio(_ ratio: Double) { state.update { $0 = $0.withRatio(ratio) } }

    /// toggle_section_view().
    public func toggle() { state.update { $0 = $0.toggled() } }

    /// "Set viewing angle": the view aims the plane along its camera.
    public func alignToCamera() { state.update { $0 = $0.aimedAgain() } }

    /// The camera's direction the view aimed the plane along (-get_dir_forward()).
    public func aimed(_ normal: Vector3) { state.update { $0.normal = normal } }
}

/// GLCanvas3D::_render_section_view_caps(): the cut faces of every model part
/// of every copy at the canvas section view's [ClippingPlane], kept above the
/// plate, as a mesh named anew each time; the one shown before goes. Null
/// while the plane meets nothing.
public final class SectionViewCutUseCase: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository

    public init(inspector: any PlateInspector, sceneFiles: any SceneFiles, repository: any PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    private let prefix = Mutex<ScenePath?>(nil)
    private let made = Mutex(0)
    private let shown = Mutex<ScenePath?>(nil)

    public func cut(_ plane: ClippingPlane) async -> ScenePath? {
        let state = repository.state.value
        guard let profiles = state.profiles else { return nil }
        let base = prefix.withLock { prefix in
            if prefix == nil { prefix = sceneFiles.newCutMeshes() }
            return prefix!
        }
        let number = made.withLock { made in
            defer { made += 1 }
            return made
        }
        let path = ScenePath("\(base.value)-\(number)-section-view.mesh")
        let cut = await inspector.sectionViewCut(plate: state.objects.map { $0.placed() }, profiles: profiles, plane: plane, meshPath: path)
        if let before = shown.withLock({ $0 }), before != cut { sceneFiles.deleteObjectMesh(mesh: before) }
        shown.withLock { $0 = cut }
        return cut
    }

    /// The section view switched off: its cut goes.
    public func clear() {
        if let before = shown.withLock({ $0 }) { sceneFiles.deleteObjectMesh(mesh: before) }
        shown.withLock { $0 = nil }
    }
}
