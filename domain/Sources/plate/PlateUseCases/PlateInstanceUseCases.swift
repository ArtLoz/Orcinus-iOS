// Port of :domain PlateUseCases.kt of the Android version, from
// AddPlateInstanceUseCase to DeletePlateObjectUseCase: the copies of an
// object, its name, and the object leaving the plate.

import CoreModel

/// Plater::increase_instances(): [count] more copies of the object, each offset
/// from its last copy by another 5% of the largest side of the bed, which the
/// engine then places as it places a moved copy. The last new copy is
/// selected, as the desktop app selects it. A copy that is not printable keeps
/// the object from getting more (Plater::can_increase_instances).
public final class AddPlateInstanceUseCase: Sendable {
    private let repository: any PlateRepository
    private let placePlateObject: PlacePlateObjectUseCase
    private let selectPlateObject: SelectPlateObjectUseCase

    public init(repository: any PlateRepository, placePlateObject: PlacePlateObjectUseCase, selectPlateObject: SelectPlateObjectUseCase) {
        self.repository = repository
        self.placePlateObject = placePlateObject
        self.selectPlateObject = selectPlateObject
    }

    public func callAsFunction(_ mesh: ScenePath, _ count: Int = 1) {
        var added: [(PlateInstanceId, Transform3)] = []
        repository.update { state in
            added = []
            let target = state.objects.withMesh(mesh)
            let last = target?.instances.last
            let plate = state.plate
            // Plater::can_increase_instances(): every copy printed, and no part of a cut.
            guard let target, let last, let plate, !state.busy, count > 0,
                  target.instances.allSatisfy({ $0.printable }), !target.isCut
            else {
                return
            }
            // GLCanvas3D::get_size_proportional_to_max_bed_size(0.05)
            let area = plate.geometry.printableArea
            let width = (area.map { $0.x }.max() ?? 0.0) - (area.map { $0.x }.min() ?? 0.0)
            let depth = (area.map { $0.y }.max() ?? 0.0) - (area.map { $0.y }.min() ?? 0.0)
            let offsetBase = 0.05 * max(width, depth)
            added = (1...count).map { step in
                var columns = last.inspection.placement.columns
                columns[12] += offsetBase * Double(step)
                columns[13] += offsetBase * Double(step)
                return (PlateInstanceId(mesh: mesh, instance: target.instances.count + step - 1), Transform3(columns: columns))
            }
            // A new copy stands where the last one does until the engine
            // places it, so its placement below is a change the engine is asked for.
            var placing = last
            placing.placing = true
            let copies = Array(repeating: placing, count: count)
            // G-code sliced before no longer applies once more copies print.
            state = state.recorded()
            state.objects = state.objects.replaced(target.withInstances(target.instances + copies))
            state.result = nil
        }
        guard let selected = added.last else { return }
        selectPlateObject(selected.0)
        for (instance, placement) in added { placePlateObject(instance, placement, .move, record: false) }
    }
}

/// Plater::decrease_instances(): the last [count] copies of the object leave the
/// plate, and the object goes when that is all of them. The last copy left is
/// selected.
public final class RemoveLastPlateInstancesUseCase: Sendable {
    private let repository: any PlateRepository
    private let deletePlateObject: DeletePlateObjectUseCase

    public init(repository: any PlateRepository, deletePlateObject: DeletePlateObjectUseCase) {
        self.repository = repository
        self.deletePlateObject = deletePlateObject
    }

    public func callAsFunction(_ mesh: ScenePath, _ count: Int = 1) {
        var deleteObject = false
        repository.update { state in
            deleteObject = false
            let target = state.objects.withMesh(mesh)
            // Plater::can_decrease_instances(): no part of a cut.
            guard let target, !state.busy, target.instances.count > 1, count > 0, !target.isCut else { return }
            if target.instances.count <= count {
                deleteObject = true
                return
            }
            let kept = Array(target.instances.dropLast(count))
            state = state.recorded()
            state.objects = state.objects.replaced(target.withInstances(kept))
            state.selectedInstances = [PlateInstanceId(mesh: mesh, instance: kept.count - 1)]
            state.selectedPart = nil
            state.selectedRange = nil
            state.result = nil
        }
        if deleteObject { deletePlateObject(mesh) }
    }
}

/// Plater::set_number_of_copies(): the object gets as many copies as the user
/// asked for, from 0 to 1000; none takes the object off the plate.
public final class SetNumberOfInstancesUseCase: Sendable {
    private let repository: any PlateRepository
    private let addPlateInstance: AddPlateInstanceUseCase
    private let removeLastPlateInstances: RemoveLastPlateInstancesUseCase
    private let deletePlateObject: DeletePlateObjectUseCase

    public init(
        repository: any PlateRepository,
        addPlateInstance: AddPlateInstanceUseCase,
        removeLastPlateInstances: RemoveLastPlateInstancesUseCase,
        deletePlateObject: DeletePlateObjectUseCase
    ) {
        self.repository = repository
        self.addPlateInstance = addPlateInstance
        self.removeLastPlateInstances = removeLastPlateInstances
        self.deletePlateObject = deletePlateObject
    }

    public func callAsFunction(_ mesh: ScenePath, _ number: Int) {
        guard let target = repository.state.value.objects.withMesh(mesh) else { return }
        if !(0...Self.maxCopies).contains(number) { return }
        let difference = number - target.instances.count
        if number == 0 {
            // set_number_of_copies() of 0: decrease_instances() of every copy,
            // which keeps an object of one copy, or a part of a cut.
            removeLastPlateInstances(mesh, target.instances.count)
        } else if difference > 0 {
            addPlateInstance(mesh, difference)
        } else if difference < 0 {
            removeLastPlateInstances(mesh, -difference)
        }
    }

    /// GetNumberFromUser(..., 0, 1000, ...)
    public static let maxCopies = 1000
}

/// ObjectList::rename_item(): an object or one of its volumes takes the name
/// the user entered. An empty name changes nothing, and neither does a name
/// with a character a file name cannot hold (Plater::has_illegal_filename_characters).
public final class RenamePlateItemUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    /// The object itself; update_name_in_model() names its only volume too.
    public func callAsFunction(_ mesh: ScenePath, _ name: String) {
        rename(mesh, name) { target in
            let named = target.withName(name)
            if !named.parts.isEmpty { return named }
            var volume = named.volume
            volume.name = name
            return named.withVolume(volume)
        }
    }

    /// One volume of an object (an itVolume row).
    public func callAsFunction(_ id: ObjectPartId, _ name: String) {
        rename(id.mesh, name) { target in
            if id.index == 0 && !target.parts.isEmpty {
                var volume = target.volume
                volume.name = name
                return target.withVolume(volume)
            }
            guard var part = target.parts.getOrNull(id.index - 1) else { return nil }
            part.name = name
            return target.withPartAt(id.index - 1, part)
        }
    }

    private func rename(_ mesh: ScenePath, _ name: String, _ edit: (PlateObject) -> PlateObject?) {
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard let target, !state.busy, !name.isEmpty, !Self.hasIllegalCharacters(name) else { return }
            guard let renamed = edit(target) else { return }
            state = state.recorded()
            state.objects = state.objects.replaced(renamed)
        }
    }

    /// Plater::has_illegal_filename_characters()
    public static let illegalCharacters = "<>:/\\|?*\""

    // Kotlin's Char is a UTF-16 unit.
    public static func hasIllegalCharacters(_ name: String) -> Bool { name.utf16.contains { illegalCharacters.utf16.contains($0) } }
}

/// Plater::decrease_instances(): the copy leaves the plate; the object goes with
/// its last copy, as the desktop app removes it.
public final class RemovePlateInstanceUseCase: Sendable {
    private let repository: any PlateRepository
    private let deletePlateObject: DeletePlateObjectUseCase

    public init(repository: any PlateRepository, deletePlateObject: DeletePlateObjectUseCase) {
        self.repository = repository
        self.deletePlateObject = deletePlateObject
    }

    /// delete_from_model_and_list() of copies of several objects, none of them
    /// all the copies of its object, as one step of Undo.
    public func all(_ copies: [PlateInstanceId]) {
        repository.update { state in
            if state.busy { return }
            let gone = LinkedHashMap(grouping: copies, by: { $0.mesh }).mapValues { ids in ids.map { $0.instance } }
            let objects = state.objects.map { plateObject -> PlateObject in
                guard let removed = gone[plateObject.mesh].map({ Set($0) }) else { return plateObject }
                if removed.count >= plateObject.instances.count { return plateObject }
                return plateObject.withInstances(plateObject.instances.enumerated().filter { !removed.contains($0.offset) }.map { $0.element })
            }
            if objects == state.objects { return }
            state = state.recorded()
            state.objects = objects
            state.selectedInstances = state.selectedInstances.filter { gone[$0.mesh] == nil }
            state.result = nil
        }
    }

    public func callAsFunction(_ id: PlateInstanceId) {
        var deleteObject = false
        repository.update { state in
            deleteObject = false
            let target = state.objects.withMesh(id.mesh)
            guard let target, !state.busy, target.instances.indices.contains(id.instance) else { return }
            if target.instances.count == 1 {
                deleteObject = true
                return
            }
            let kept = target.instances.enumerated().filter { $0.offset != id.instance }.map { $0.element }
            state = state.recorded()
            state.objects = state.objects.replaced(target.withInstances(kept))
            // The copies after it move up, so the selection starts afresh.
            state.selectedInstances = state.selectedInstances.filter { $0.mesh != id.mesh }
            state.result = nil
        }
        if deleteObject { deletePlateObject(id.mesh) }
    }
}

/// Plater::remove_selected() for the object with the [mesh] file ("Delete
/// Selected Objects"): the object leaves the plate, and G-code sliced with it no
/// longer applies; its meshes stay while Undo can bring it back. Nothing is
/// deleted while the plate is busy.
public final class DeletePlateObjectUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ mesh: ScenePath) { delete([mesh], confirmed: false, recorded: false) }

    /// ObjectList::delete_from_model_and_list() of the objects with the
    /// [meshes] files, in their order, as one step of Undo: they go last first,
    /// and a part of a cut asks before it goes, as delete_object_from_model()
    /// does for each. Delete takes the cut off its other parts, which then go
    /// without asking; Cancel stops there, and the objects gone before stay gone.
    public func all(_ meshes: [ScenePath], recorded: Bool = false) { delete(meshes.reversed(), confirmed: false, recorded: recorded) }

    /// The warning about a part of a cut answered: Delete goes on, Cancel keeps the object and stops.
    public func answer(_ yes: Bool) {
        guard case .deleteCutObject(let request)? = repository.state.value.plateQuestion?.request else { return }
        repository.update { $0.plateQuestion = nil }
        if yes { delete([request.mesh] + request.after, confirmed: true, recorded: request.recorded) }
    }

    /// [confirmed]: the first of [meshes] was asked about; [recorded]: the step of Undo is taken.
    private func delete(_ meshes: [ScenePath], confirmed: Bool, recorded: Bool) {
        repository.update { state in
            if state.busy { return }
            var current = state
            var taken = recorded
            for (index, mesh) in meshes.enumerated() {
                guard let target = current.objects.withMesh(mesh) else { continue }
                // Plater::priv::delete_object_from_model(): a part of a cut warns
                // first, and the other parts of the cut lose it with it.
                let cutId = target.cutId
                if cutId != nil && !(confirmed && index == 0) {
                    current.plateQuestion = deleteCutObjectQuestion(
                        .deleteCutObject(PlateRequest.DeleteCutObject(mesh: mesh, after: Array(meshes.dropFirst(index + 1)), recorded: taken))
                    )
                    state = current
                    return
                }
                if !taken {
                    current = current.recorded()
                    taken = true
                }
                let kept = if let cutId { current.objects.withoutCut(cutId) } else { current.objects }
                current.objects = kept.filter { $0.mesh != mesh }
                // The settings follow the selection, which the deleted object leaves.
                current.selectedInstances = current.selectedInstances.filter { $0.mesh != mesh }
                current.selectedPart = current.selectedPart.flatMap { $0.mesh == mesh ? nil : $0 }
                current.selectedRange = current.selectedRange.flatMap { $0.mesh == mesh ? nil : $0 }
                current.result = nil
            }
            state = current
        }
    }
}
