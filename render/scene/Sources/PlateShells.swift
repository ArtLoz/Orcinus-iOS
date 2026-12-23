// Port of :render:scene PlateShells.kt of the Android version.

import CoreModel

/// GCodeViewer's shells: the objects the print holds (load_shells()), which the
/// preview draws see-through before the toolpaths (render_shells()).
public struct PlateShells: Hashable, Sendable {
    /// The objects of the print, each with the height its raft lifts it to (SlicingParameters::object_print_z_min).
    public var objects: [(first: PlateObject, second: Double)]
    /// Their alpha: load_shells() gives them 0.5, and set_shell_transparence()
    /// 0.2 once the G-code preview is loaded.
    public var alpha: Float

    public init(objects: [(first: PlateObject, second: Double)], alpha: Float) {
        self.objects = objects
        self.alpha = alpha
    }

    // Kotlin's Pair compares and hashes by value; a Swift tuple is not
    // Hashable, so both are written out.
    public static func == (lhs: PlateShells, rhs: PlateShells) -> Bool {
        lhs.objects.count == rhs.objects.count &&
            zip(lhs.objects, rhs.objects).allSatisfy { $0.first == $1.first && $0.second == $1.second } &&
            lhs.alpha == rhs.alpha
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(objects.count)
        for object in objects {
            hasher.combine(object.first)
            hasher.combine(object.second)
        }
        hasher.combine(alpha)
    }
}

/// The scene index of a shell, which is no object the view picks.
internal let shellIndex = -3

internal enum ShellLoader {
    /// GLVolumeCollection::load_object() of every printable copy, without its
    /// modifiers, negative volumes, blockers and enforcers; each volume in the
    /// colour of its filament (update_colors_by_extruder(), the first
    /// filament's for one out of range) at the shells' alpha, and raised by
    /// its object's raft.
    ///
    /// iOS: a painted volume is drawn as GLVolume::simple_render() draws it, the
    /// triangles of every filament in its colour and the rest in the volume's
    /// own. Android draws the whole volume in its own (Android bug 47).
    static func load(_ shells: PlateShells, _ filamentColors: [ColorRgba], _ fallback: ColorRgba, _ meshes: MeshCache) throws -> [SceneObject] {
        try shells.objects.flatMap { plateObject, lift in
            let raise = Affine3().translated(Vec3(x: 0.0, y: 0.0, z: lift))
            // ModelVolume::extruder_id(): the volume's own filament, or its object's.
            let colorOf = { (extruder: Int) -> ColorRgba in
                let filament = extruder > 0 ? extruder : plateObject.extruderNumber
                var color = filamentColors.getOrNull(filament - 1) ?? filamentColors.first ?? fallback
                color.alpha = shells.alpha
                return color
            }
            return try plateObject.instances.filter(\.printable).flatMap { instance in
                // The paint of the [volume] of the object (ModelObject::volumes) and the colour of the rest.
                let paintOf = { (volume: Int) -> [PaintedMesh] in paint(plateObject, volume) }
                let restOf = { (color: ColorRgba, painted: [PaintedMesh]) -> ColorRgba in
                    painted.isEmpty ? color : VolumeColors.adjustForRendering(color)
                }
                let onOwn = paintOf(0)
                let own = try SceneLoader.loadObject(
                    shellIndex, plateObject, instance, restOf(colorOf(plateObject.volume.settings.extruderNumber), onOwn), meshes,
                    painted: onOwn.map(\.mesh.value)
                )
                let parts = try plateObject.parts.enumerated().filter { $0.element.type == .part }.flatMap { index, part in
                    let onPart = paintOf(index + 1)
                    let rest = try SceneLoader.loadPart(
                        shellIndex, part, instance, restOf(colorOf(part.settings.extruderNumber), onPart), meshes, painted: onPart.map(\.mesh.value)
                    )
                    return try [rest] + onPart.map { mesh in
                        try SceneLoader.loadPaintedMesh(shellIndex, mesh, instance, VolumeColors.adjustForRendering(colorOf(mesh.state)), meshes, part)
                    }
                }
                let painted = try onOwn.map { mesh in
                    try SceneLoader.loadPaintedMesh(shellIndex, mesh, instance, VolumeColors.adjustForRendering(colorOf(mesh.state)), meshes)
                }
                // A volume painted all over leaves an empty mesh.
                return ([own] + painted + parts).filter { $0.mesh.bounds.maxSize() > 0 }.map { $0.withWorld(raise * $0.world) }
            }
        }
    }

    /// The meshes [load] reads, as [MeshCache] knows them.
    static func meshKeys(_ shells: PlateShells) -> Set<String> {
        Set(
            shells.objects.flatMap { plateObject, _ in
                ([plateObject.mesh] + plateObject.parts.map(\.mesh)).enumerated().flatMap { volume, mesh in
                    let painted = paint(plateObject, volume).map(\.mesh.value)
                    return [MeshCache.key(mesh.value, painted)] + painted
                }
            }
        )
    }

    /// The colours [volume] of the object (ModelObject::volumes) is painted with.
    private static func paint(_ plateObject: PlateObject, _ volume: Int) -> [PaintedMesh] {
        plateObject.paintedMeshes.filter { $0.kind == .color && $0.volume == volume }
    }
}
