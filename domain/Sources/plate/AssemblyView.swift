import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

extension PlateState {
    /// Plater::priv::has_assemble_view(): a copy has its place in the assembly view
    /// (ModelInstance::is_assemble_initialized()), which the toolbar's "Assembly
    /// View" then opens.
    public func hasAssembleView() -> Bool {
        objects.contains { plateObject in plateObject.instances.contains { $0.assemble != nil } }
    }
}

/// Plater::TakeSnapshot of an action that changes nothing the plate keeps, as
/// the assembly view's "Hide" and "Show" take one ("Set Selected Objects
/// Visible in AssembleView"): Undo steps over it.
public final class TakePlateSnapshotUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction() {
        repository.update { state in
            if !state.busy { state = state.recorded() }
        }
    }
}

/// GLCanvas3D::do_move() and do_rotate() of the assembly view: a snapshot, and
/// the copy's assemble transformation takes the placement the gizmo or the
/// window left (ModelInstance::set_assemble_transformation(), or
/// set_assemble_from_transform() after a rotation). A move of a hundredth of
/// a millimetre or less leaves it; nothing drops on the plate (ensure_on_bed()
/// skips the assembly view), and the G-code still applies.
public final class AssemblySectionUseCase: Sendable {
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

    /// ModelObjectsClipper::render_cut() of the assembly view: the cut of the
    /// plate's volumes at the plane of [normal] and [offset], the objects
    /// spread by [explosionRatio], as a mesh named anew each time; the one
    /// shown before goes. Null while the plane meets nothing.
    public func section(_ normal: Vector3, _ offset: Double, _ explosionRatio: Double) async -> ScenePath? {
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
        let path = ScenePath("\(base.value)-\(number)-section.mesh")
        let cut = await inspector.assemblySection(
            plate: state.objects.map { $0.placed() },
            profiles: profiles,
            normal: normal,
            offset: offset,
            explosionRatio: explosionRatio,
            meshPath: path
        )
        if let before = shown.withLock({ $0 }), before != cut { sceneFiles.deleteObjectMesh(mesh: before) }
        shown.withLock { $0 = cut }
        return cut
    }
}

public final class PlaceInAssemblyUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    /// [gizmoAction]: the window's values ("Set Position", "Set Orientation"), not a gizmo's drag.
    public func callAsFunction(_ id: PlateInstanceId, _ assemble: Transform3, _ manipulation: Manipulation, gizmoAction: Bool = false) {
        repository.update { state in
            let target = state.objects.withMesh(id.mesh)
            let copy = target?.instances.getOrNull(id.instance)
            guard let target, var copy, !state.busy else { return }
            let recorded = state.recorded(gizmoAction: gizmoAction)
            let before = (copy.assemble ?? Transform3.identity).columns
            let moved = (12...14).reduce(0.0) { sum, at in
                let offset = before[at] - assemble.columns[at]
                return sum + offset * offset
            } > Self.moveThreshold * Self.moveThreshold
            if manipulation == .move && !moved {
                state = recorded
                return
            }
            copy.assemble = assemble
            var placed = recorded
            placed.objects = state.objects.replaced(target.withInstance(id.instance, copy))
            state = placed
        }
    }

    /// do_move(): the assemble offset changes by more than 1e-2.
    private static let moveThreshold = 1e-2
}
