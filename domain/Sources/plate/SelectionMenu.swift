// Port of :domain plate/SelectionMenu.kt of the Android version.

import CoreModel

/// MenuFactory::multi_selection_menu() over several objects, held whole
/// (Selection::is_multiple_full_object()) or some of them by some copies
/// (Selection::is_mixed()): what its items do to all of them at once, each item
/// as one step of Undo.
public final class SelectionMenuUseCase: Sendable {
    private let repository: PlateRepository
    private let placePlateObject: PlacePlateObjectUseCase
    private let deletePlateObject: DeletePlateObjectUseCase
    private let removePlateInstance: RemovePlateInstanceUseCase

    public init(
        repository: PlateRepository,
        placePlateObject: PlacePlateObjectUseCase,
        deletePlateObject: DeletePlateObjectUseCase,
        removePlateInstance: RemovePlateInstanceUseCase
    ) {
        self.repository = repository
        self.placePlateObject = placePlateObject
        self.deletePlateObject = deletePlateObject
        self.removePlateInstance = removePlateInstance
    }

    /// Selection::center(): the selection moves on the plate, keeping its
    /// height, until the centre of its box stands over the centre of the
    /// current plate (PartPlate::get_center_origin()); do_move() then rests
    /// every copy that drops automatically on the plate.
    public func center() {
        let state = repository.state.value
        guard let box = state.selectionBox() else { return }
        guard let center = state.plateCenter() else { return }
        moveSelection(state, center.x - box.centerX, center.y - box.centerY, 0.0)
    }

    /// Selection::drop(): the selection moves down, or up, until its box stands on the plate.
    public func drop() {
        let state = repository.state.value
        guard let box = state.selectionBox() else { return }
        if abs(box.minZ) <= Self.sinkingZThreshold { return }
        moveSelection(state, 0.0, 0.0, -box.minZ)
    }

    /// Plater::remove_selected() ("Delete Selected Objects"): the selected
    /// objects leave the plate as one step of Undo, the last first; a part of a
    /// cut asks first, as Plater::priv::delete_object_from_model() does for
    /// each one, and Cancel stops there. Of a mixed selection (Selection::erase()),
    /// an object goes when all its copies are picked, or it has one, and
    /// otherwise only its picked copies go; the copies go before the objects.
    public func delete() {
        let state = repository.state.value
        let meshes = state.selectedObjectMeshes()
        if state.busy || meshes.isEmpty { return }
        let whole = meshes.filter { state.selectsWhole($0) }
        let copies = state.selectedCopies().filter { !whole.contains($0.mesh) }
        if !copies.isEmpty { removePlateInstance.all(copies) }
        if !whole.isEmpty { deletePlateObject.all(whole, recorded: !copies.isEmpty) }
    }

    /// Selection::set_printable(): every copy of every selected object.
    public func setPrintable(_ printable: Bool) {
        repository.update { state in
            let meshes = state.selectedObjectMeshes()
            if state.busy || meshes.isEmpty { return }
            let objects = state.objects.map { plateObject in
                if !meshes.contains(plateObject.mesh) { return plateObject }
                return plateObject.withInstances(
                    plateObject.instances.map { instance in
                        var copy = instance
                        copy.printable = printable
                        return copy
                    }
                )
            }
            state = state.recorded()
            state.objects = objects
            state.result = nil
        }
    }

    /// Selection::set_auto_drop(): every copy of every selected object; the
    /// copies stay where they are until they are moved again.
    public func setAutoDrop(_ enabled: Bool) {
        repository.update { state in
            let meshes = state.selectedObjectMeshes()
            if state.busy || meshes.isEmpty { return }
            let objects = state.objects.map { plateObject in
                if !meshes.contains(plateObject.mesh) { return plateObject }
                return plateObject.withInstances(
                    plateObject.instances.map { instance in
                        var copy = instance
                        copy.autoDrop = enabled
                        return copy
                    }
                )
            }
            state = state.recorded()
            state.objects = objects
        }
    }

    /// Selection::move_to_center() of every selected copy by the distance,
    /// then GLCanvas3D::do_move("Move Object"): one step of Undo, the copies
    /// settled as a move settles them.
    private func moveSelection(_ state: PlateState, _ dx: Double, _ dy: Double, _ dz: Double) {
        if state.busy { return }
        for (index, id) in state.selectedCopies().enumerated() {
            guard let copy = state.objects.withMesh(id.mesh)?.instances.getOrNull(id.instance) else { continue }
            let placement = copy.inspection.placement.translated(dx, dy, dz)
            placePlateObject(id, placement, .move, record: index == 0)
        }
    }

    private static let sinkingZThreshold = 0.001
}

private extension Transform3 {
    /// The transformation moved by the distance in the world (a translation applied after it).
    func translated(_ dx: Double, _ dy: Double, _ dz: Double) -> Transform3 {
        Transform3(
            columns: columns.enumerated().map { index, value in
                let offset = switch index {
                case 12: dx
                case 13: dy
                case 14: dz
                default: 0.0
                }
                return value + offset
            }
        )
    }
}
