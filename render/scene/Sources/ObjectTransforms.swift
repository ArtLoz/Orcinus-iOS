// Port of :render:scene ObjectTransforms.kt of the Android version.

import CoreModel

/// The changes OrcaSlicer's gizmo windows make to an instance transformation in
/// world coordinates (GizmoObjectManipulation with Selection::rotate), so the
/// windows and the gizmos on the canvas manipulate objects alike.
public enum ObjectTransforms {
    /// Selection::rotate() of a single instance: [degrees] about the world [axis] through [pivot].
    public static func rotated(_ placement: Transform3, _ axis: Int, _ degrees: Double, _ pivot: Vector3) -> Transform3 {
        let start = Affine3(placement.columns)
        // Math.toRadians()
        let turned = RotateGizmo.rotated(start, axis: axis, angle: degrees * (Double.pi / 180), pivot: Vec3(x: pivot.x, y: pivot.y, z: pivot.z))
        return Transform3(columns: turned.elements())
    }

    /// GizmoObjectManipulation::do_scale() in world coordinates: the object
    /// scaled so its size is [factors] times [unscaledSize] per axis, about
    /// [center], the centre of its bounding box of [size].
    public static func scaled(_ placement: Transform3, _ factors: Vector3, _ unscaledSize: Vector3, _ size: Vector3, _ center: Vector3) -> Transform3 {
        let relative = Vec3(
            x: unscaledSize.x * factors.x / size.x,
            y: unscaledSize.y * factors.y / size.y,
            z: unscaledSize.z * factors.z / size.z
        )
        let start = Affine3(placement.columns)
        return Transform3(columns: ScaleGizmo.scaled(start, relative, Vec3(x: center.x, y: center.y, z: center.z)).elements())
    }

    /// Selection::scale_and_translate() of a copy of a group in world
    /// coordinates (transform_instance_relative()): [factors] along the world's
    /// axes about [center], the group's dragging centre.
    public static func scaledInWorld(_ placement: Transform3, _ factors: Vector3, _ center: Vector3) -> Transform3 {
        let start = Affine3(placement.columns)
        return Transform3(
            columns: ScaleGizmo.scaled(start, Vec3(x: factors.x, y: factors.y, z: factors.z), Vec3(x: center.x, y: center.y, z: center.z)).elements()
        )
    }

    /// Selection::scale_and_translate() of a copy in "Object coordinates"
    /// (TransformationType::Instance): the copy scaled by [factors] along its
    /// own axes, about [center], the centre of its bounding box (the
    /// selection's dragging centre).
    public static func scaledInObject(_ placement: Transform3, _ factors: Vector3, _ center: Vector3) -> Transform3 {
        let start = Affine3(placement.columns)
        let linear = start.withTranslation(Vec3.zero)
        let scale = Affine3.assemble(Vec3.zero, Vec3.zero, Vec3(x: factors.x, y: factors.y, z: factors.z))
        let pivot = Vec3(x: center.x, y: center.y, z: center.z)
        let scaled = Affine3().translated(pivot) * linear * scale * linear.inverse() * Affine3().translated(-pivot) * start
        return Transform3(columns: scaled.elements())
    }

    /// Selection::scale_and_translate() of a volume selected alone, which is
    /// independent: its transformation [matrix] in the object scaled by
    /// [factors] about its origin, along its own axes, its copy's (standing at
    /// [placement]) or the world's, as [coordinates] say.
    public static func volumeScaled(_ matrix: Transform3, _ placement: Transform3, _ factors: Vector3, _ coordinates: CoordinateSystem) -> Transform3 {
        let volume = Affine3(matrix.columns)
        let scale = Affine3.assemble(Vec3.zero, Vec3.zero, Vec3(x: factors.x, y: factors.y, z: factors.z))
        let origin = volume.translation()
        let scaled: Affine3 = switch coordinates {
        case .local: volume * scale
        case .instance: Affine3().translated(origin) * scale * Affine3().translated(-origin) * volume
        case .world: {
            let linear = Affine3(placement.columns).withTranslation(Vec3.zero)
            return Affine3().translated(origin) * linear.inverse() * scale * linear * Affine3().translated(-origin) * volume
        }()
        }
        return Transform3(columns: scaled.elements())
    }

    /// GizmoObjectManipulation::reset_rotation_value(true): the rotation and
    /// scale of [source], the rotation tool's placement when it opened, at the
    /// position of [placement].
    public static func withLinearPartOf(_ placement: Transform3, _ source: Transform3) -> Transform3 {
        var columns = source.columns
        for index in 12...14 { columns[index] = placement.columns[index] }
        return Transform3(columns: columns)
    }
}
