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
                let own = try SceneLoader.loadObject(shellIndex, plateObject, instance, colorOf(plateObject.volume.settings.extruderNumber), meshes)
                let parts = try plateObject.parts.filter { $0.type == .part }.map { part in
                    try SceneLoader.loadPart(shellIndex, part, instance, colorOf(part.settings.extruderNumber), meshes)
                }
                return ([own] + parts).map { $0.withWorld(raise * $0.world) }
            }
        }
    }
}
