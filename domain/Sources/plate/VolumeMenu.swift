// Port of :domain plate/VolumeMenu.kt of the Android version.

import CoreConcurrency
import CoreModel
import SlicingAPI

/// MenuFactory::create_bbl_part_menu()'s Center, Drop and Mirror of a volume
/// selected alone (Selection::Volume), over the copy [PlateInstanceId] the list
/// picks it on: the volume moves or mirrors in the world, by its box there
/// (the engine measures it), and the move or mirror is committed as the canvas
/// commits it (do_move(), do_mirror()).
public final class VolumeMenuUseCase: Sendable {
    private let inspector: PlateInspector
    private let repository: PlateRepository
    private let placeObjectVolume: PlaceObjectVolumeUseCase
    private let applicationScope: AppScope

    public init(inspector: PlateInspector, repository: PlateRepository, placeObjectVolume: PlaceObjectVolumeUseCase, applicationScope: AppScope) {
        self.inspector = inspector
        self.repository = repository
        self.placeObjectVolume = placeObjectVolume
        self.applicationScope = applicationScope
    }

    /// Selection::center(): the volume's box over the centre of the current plate, at its height.
    public func center(_ copy: PlateInstanceId, _ volume: Int) {
        withBox(copy, volume) { [self] box, state in
            guard let center = state.plateGrid?.centerOf(state.currentPlate, state.plates.count) else { return nil }
            return (translation(center.x - box.center.x, center.y - box.center.y, 0.0), .move)
        }
    }

    /// Selection::drop(): the volume's box down or up onto the plate.
    public func drop(_ copy: PlateInstanceId, _ volume: Int) {
        withBox(copy, volume) { [self] box, _ in
            let minZ = box.center.z - box.size.z / 2
            if abs(minZ) < Self.sinkingZThreshold { return nil }
            return (translation(0.0, 0.0, -minZ), .move)
        }
    }

    /// Selection::mirror() along the world's [axis] about the centre of the volume's box; do_mirror() rests it as do_scale().
    public func mirror(_ copy: PlateInstanceId, _ volume: Int, _ axis: Axis) {
        withBox(copy, volume) { [self] box, _ in
            let c = box.center
            let mirror = Transform3(
                columns: (0..<16).map { index -> Double in
                    switch index {
                    case 0: axis == .x ? -1.0 : 1.0
                    case 5: axis == .y ? -1.0 : 1.0
                    case 10: axis == .z ? -1.0 : 1.0
                    case 15: 1.0
                    default: 0.0
                    }
                }
            )
            return (translation(c.x, c.y, c.z) * mirror * translation(-c.x, -c.y, -c.z), .scale)
        }
    }

    /// Selection::center() of several volumes of one object: their box over
    /// the centre of the current plate, at its height, as one step of Undo.
    public func centerAll(_ copy: PlateInstanceId, _ volumes: [Int]) {
        withBoxes(copy, volumes) { [self] box, state in
            guard let center = state.plateGrid?.centerOf(state.currentPlate, state.plates.count) else { return nil }
            return translation(center.x - box.center.x, center.y - box.center.y, 0.0)
        }
    }

    /// Selection::drop() of several volumes of one object: their box down or up onto the plate.
    public func dropAll(_ copy: PlateInstanceId, _ volumes: [Int]) {
        withBoxes(copy, volumes) { [self] box, _ in
            let minZ = box.center.z - box.size.z / 2
            if abs(minZ) < Self.sinkingZThreshold { return nil }
            return translation(0.0, 0.0, -minZ)
        }
    }

    /// The world move [change] gives of the box around the volumes' world
    /// boxes, applied to each volume: inst⁻¹ · change · inst · volume.
    private func withBoxes(
        _ copy: PlateInstanceId,
        _ volumes: [Int],
        _ change: @escaping @Sendable (VolumeBox, PlateState) -> Transform3?
    ) {
        let state = repository.state.value
        guard let target = state.objects.withMesh(copy.mesh) else { return }
        guard let instance = target.instances.getOrNull(copy.instance) else { return }
        guard let profiles = state.profiles else { return }
        if state.busy || volumes.isEmpty { return }
        applicationScope.launch { [self] in
            var boxes: [VolumeBox] = []
            for volume in volumes {
                let described = await inspector.describeVolume(
                    plateObject: target.placed(),
                    profiles: profiles,
                    placement: instance.inspection.placement,
                    volume: volume
                )
                if Task.isCancelled { return }
                guard case .success(let success) = described else { return }
                boxes.append(success.description.world)
            }
            let min = [0, 1, 2].map { axis in boxes.map { $0.center.axis(axis) - $0.size.axis(axis) / 2 }.min()! }
            let max = [0, 1, 2].map { axis in boxes.map { $0.center.axis(axis) + $0.size.axis(axis) / 2 }.max()! }
            let box = VolumeBox(
                size: Vector3(x: max[0] - min[0], y: max[1] - min[1], z: max[2] - min[2]),
                center: Vector3(x: (min[0] + max[0]) / 2, y: (min[1] + max[1]) / 2, z: (min[2] + max[2]) / 2)
            )
            guard let world = change(box, repository.state.value) else { return }
            let inst = instance.inspection.placement
            let changes = volumes.compactMap { volume in target.volumeAt(volume).map { (volume, inst.inverse() * world * inst * $0.placement) } }
            placeObjectVolume.placeAll(copy, changes, .move)
        }
    }

    /// The world transformation [change] gives of the volume's box, applied to
    /// the volume in the object: inst⁻¹ · change · inst · volume.
    private func withBox(
        _ copy: PlateInstanceId,
        _ volume: Int,
        _ change: @escaping @Sendable (VolumeBox, PlateState) -> (Transform3, VolumeManipulation)?
    ) {
        let state = repository.state.value
        guard let target = state.objects.withMesh(copy.mesh) else { return }
        guard let instance = target.instances.getOrNull(copy.instance) else { return }
        guard let placement = target.volumeAt(volume)?.placement else { return }
        guard let profiles = state.profiles else { return }
        if state.busy { return }
        applicationScope.launch { [self] in
            let described = await inspector.describeVolume(
                plateObject: target.placed(),
                profiles: profiles,
                placement: instance.inspection.placement,
                volume: volume
            )
            if Task.isCancelled { return }
            guard case .success(let success) = described else { return }
            let box = success.description.world
            guard let (world, manipulation) = change(box, repository.state.value) else { return }
            let inst = instance.inspection.placement
            placeObjectVolume(copy, volume, inst.inverse() * world * inst * placement, manipulation)
        }
    }

    private func translation(_ x: Double, _ y: Double, _ z: Double) -> Transform3 {
        Transform3(
            columns: Transform3.identity.columns.enumerated().map { index, value in
                switch index {
                case 12: x
                case 13: y
                case 14: z
                default: value
                }
            }
        )
    }

    private static let sinkingZThreshold = 0.001
}

// VolumeMenuUseCase's private member extension.
private extension Vector3 {
    func axis(_ axis: Int) -> Double {
        switch axis {
        case 0: x
        case 1: y
        default: z
        }
    }
}
