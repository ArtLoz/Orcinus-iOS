import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// GLCanvas3D::do_move(), do_rotate() and do_scale() of a volume
/// (Selection::Volume): the volume (ModelObject::volumes) of the object of the
/// copy takes a new transformation in the object, which the move, rotation or
/// scale gizmo or its window gave it, and the engine drops the object's copies
/// onto the plate as the manipulation lets them, a step of Undo. The object
/// list keeps the volume selected. A transformation the volume has already
/// changes nothing.
public final class PlaceObjectVolumeUseCase: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let applicationScope: AppScope

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    /// The volume [volume] of the object of [copy] takes [matrix] in the
    /// object's coordinates; in the assembly view ([inAssembly]) no copy drops.
    /// [gizmoAction]: the window's values, whose snapshot is a GizmoAction.
    public func callAsFunction(
        _ copy: PlateInstanceId,
        _ volume: Int,
        _ matrix: Transform3,
        _ manipulation: VolumeManipulation,
        inAssembly: Bool = false,
        gizmoAction: Bool = false
    ) {
        var request: (first: [PlateObject], second: SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let target = state.objects.withMesh(copy.mesh)
            let before = target?.volumeAt(volume)?.placement
            guard !state.busy, let profiles, let target, !target.placing, let before, before != matrix else { return }
            request = (state.objects, profiles)
            state.editing = true
            state.problem = nil
        }
        guard let request else { return }
        let (plate, profiles) = request
        applicationScope.launch {
            let index = plate.firstIndex { $0.mesh == copy.mesh } ?? -1
            let target = plate[index]
            let prefix = self.sceneFiles.newImportPrefix()
            // The inspector does not throw: what Kotlin caught as a failure is its outcome.
            let outcome = await self.inspector.placeVolume(
                plate: plate.map { $0.placed() },
                index: index,
                volume: volume,
                matrix: matrix,
                manipulation: manipulation,
                profiles: profiles,
                prefix: prefix,
                inAssembly: inAssembly
            )
            if Task.isCancelled {
                self.sceneFiles.deleteImport(prefix: prefix)
                self.repository.update { $0.editing = false }
                return
            }
            let placed: PlateObject? = if case .success(let success) = outcome, success.objects.count == 1 {
                success.objects[0].toPlateObjectOf(target)
            } else {
                nil
            }
            var applied = false
            self.repository.update { state in
                applied = false
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + outcome.notices
                if case .failure(let failure) = outcome {
                    done.problem = PlateProblem(kind: .placementFailed, detail: failure.message)
                    state = done
                } else if let placed, state.objects.withMesh(copy.mesh) != nil {
                    applied = true
                    var recorded = done.recorded(gizmoAction: gizmoAction)
                    recorded.objects = done.objects.replaced(copy.mesh, placed)
                    recorded.selectedInstances = LinkedHashSet(
                        done.selectedInstances.map { id in id.mesh == copy.mesh ? PlateInstanceId(mesh: placed.mesh, instance: id.instance) : id }
                    )
                    recorded.selectedPart = done.selectedPart.map { part in part.mesh == copy.mesh ? ObjectPartId(mesh: placed.mesh, index: part.index) : part }
                    recorded.result = nil
                    state = recorded
                } else {
                    state = done
                }
            }
            if !applied { self.sceneFiles.deleteImport(prefix: prefix) }
        }
    }

    /// do_move() of several volumes of one object selected together
    /// (Selection::Volume): [changes] give each volume its matrix in the
    /// object's coordinates, which the engine takes in turn; the plate takes
    /// the object they leave as one step of Undo, the volumes still selected.
    public func placeAll(_ copy: PlateInstanceId, _ changes: [(first: Int, second: Transform3)], _ manipulation: VolumeManipulation) {
        var request: (first: [PlateObject], second: SlicingProfileSelection)?
        repository.update { state in
            request = nil
            let profiles = state.profiles
            let target = state.objects.withMesh(copy.mesh)
            guard !state.busy, let profiles, let target, !target.placing, !changes.isEmpty else { return }
            request = (state.objects, profiles)
            state.editing = true
            state.problem = nil
        }
        guard let request else { return }
        let (plate, profiles) = request
        applicationScope.launch {
            var objects = plate
            var current = plate.first { $0.mesh == copy.mesh }!
            var notices: [SettingsDialog] = []
            for (volume, matrix) in changes {
                if current.volumeAt(volume)?.placement == matrix { continue }
                let index = objects.firstIndex { $0.mesh == current.mesh } ?? -1
                let prefix = self.sceneFiles.newImportPrefix()
                // The inspector does not throw: what Kotlin caught as a failure is its outcome.
                let outcome = await self.inspector.placeVolume(
                    plate: objects.map { $0.placed() },
                    index: index,
                    volume: volume,
                    matrix: matrix,
                    manipulation: manipulation,
                    profiles: profiles,
                    prefix: prefix,
                    inAssembly: false
                )
                if Task.isCancelled {
                    self.sceneFiles.deleteImport(prefix: prefix)
                    self.repository.update { $0.editing = false }
                    return
                }
                notices += outcome.notices
                let placed: PlateObject? = if case .success(let success) = outcome, success.objects.count == 1 {
                    success.objects[0].toPlateObjectOf(current)
                } else {
                    nil
                }
                guard let placed else {
                    self.sceneFiles.deleteImport(prefix: prefix)
                    self.repository.update { state in
                        state.editing = false
                        state.plateNotices = state.plateNotices + notices
                        if case .failure(let failure) = outcome { state.problem = PlateProblem(kind: .placementFailed, detail: failure.message) }
                    }
                    return
                }
                objects = objects.replaced(current.mesh, placed)
                current = placed
            }
            let placed = current
            self.repository.update { state in
                var done = state
                done.editing = false
                done.plateNotices = state.plateNotices + notices
                if placed.mesh == copy.mesh || state.objects.withMesh(copy.mesh) == nil {
                    state = done
                    return
                }
                func moved(_ id: ObjectPartId) -> ObjectPartId {
                    id.mesh == copy.mesh ? ObjectPartId(mesh: placed.mesh, index: id.index) : id
                }
                var recorded = done.recorded()
                recorded.objects = done.objects.replaced(copy.mesh, placed)
                recorded.selectedInstances = LinkedHashSet(
                    done.selectedInstances.map { id in id.mesh == copy.mesh ? PlateInstanceId(mesh: placed.mesh, instance: id.instance) : id }
                )
                recorded.selectedPart = done.selectedPart.map(moved)
                recorded.selectedPartGroup = Set(done.selectedPartGroup.map(moved))
                recorded.result = nil
                state = recorded
            }
        }
    }

    /// The volume [volume] of the object of [copy] changed by [change] in the
    /// world, about the world's origin, as a gizmo moved, turned or scaled it
    /// where the copy stands: in the object, P⁻¹ · change · P · M. In the
    /// assembly view the copy stands at its assemble transformation ([assemble],
    /// the instance transformation of the assembly view's volumes).
    public func changedInWorld(
        _ copy: PlateInstanceId,
        _ volume: Int,
        _ change: Transform3,
        _ manipulation: VolumeManipulation,
        _ assemble: Transform3? = nil,
        gizmoAction: Bool = false
    ) {
        guard let target = repository.state.value.objects.withMesh(copy.mesh) else { return }
        guard let placement = assemble ?? target.instances.getOrNull(copy.instance)?.inspection.placement else { return }
        guard let before = target.volumeAt(volume)?.placement else { return }
        callAsFunction(
            copy,
            volume,
            placement.inverse() * change * placement * before,
            manipulation,
            inAssembly: assemble != nil,
            gizmoAction: gizmoAction
        )
    }
}
