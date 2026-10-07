// Port of :render:scene AssemblyView.kt of the Android version.

import CoreModel
import Foundation

/// OrcaSlicer's assembly view (AssembleView, a GLCanvas3D of the
/// CanvasAssembleView type) while the plate view shows it: the model parts of
/// every copy where its assemble transformation puts them, spread by the
/// [explosionRatio] (GLVolume::explosion_ratio), with no plate, wipe tower,
/// labels or clearance, and a camera of its own. [hidden] are the copies its
/// menu's "Hide" made faint (GLCanvas3D::set_selected_visible()).
///
/// "Section View" (ModelObjectsClipper) clips the volumes at [sectionPosition],
/// 0 for none to 1, across their box along the plane's normal, which the
/// camera gave and [sectionResets] takes from it anew ("Reset direction");
/// [section] is the engine's mesh of the cut, drawn dark grey.
public struct AssemblyView: Hashable, Sendable {
    public var explosionRatio: Double
    public var hidden: Set<PlateInstanceId>
    public var sectionPosition: Double
    public var sectionResets: Int
    public var section: ScenePath?
    /// "Selection Mode: Part": a tap picks a volume, not its copy.
    public var partSelection: Bool

    public init(
        explosionRatio: Double = 1.0,
        hidden: Set<PlateInstanceId> = [],
        sectionPosition: Double = 0.0,
        sectionResets: Int = 0,
        section: ScenePath? = nil,
        partSelection: Bool = false
    ) {
        self.explosionRatio = explosionRatio
        self.hidden = hidden
        self.sectionPosition = sectionPosition
        self.sectionResets = sectionResets
        self.section = section
        self.partSelection = partSelection
    }
}

/// Where the volumes of a copy stand in the assembly view: GLVolume::world_matrix()
/// with the copy's assemble transformation for its instance transformation
/// (ModelInstance::get_assemble_transformation(), the identity while the copy
/// has none). The copy's offset to the assembly and the volume's own offset in
/// the object, times the explosion ratio less one, move each volume after its
/// transformation; [ownVolume] is the transformation of the object's own mesh
/// (its first ModelVolume).
internal final class AssemblyPlacement: @unchecked Sendable {
    private let assemble: Affine3
    private let fromPlate: Affine3
    private let offsetToAssembly: Vec3
    private let own: Affine3

    init(instance: PlateInstance, ownVolume: Transform3) {
        let assemble = instance.assemble.map(AssemblyPlacement.affine) ?? Affine3()
        self.assemble = assemble
        fromPlate = assemble * AssemblyPlacement.affine(instance.inspection.placement).inverse()
        offsetToAssembly = instance.offsetToAssembly.map { Vec3(x: $0.x, y: $0.y, z: $0.z) } ?? Vec3.zero
        own = AssemblyPlacement.affine(ownVolume)
    }

    /// The volume the 3D view drew as [sceneObject], whose transformation in the
    /// object is [volume]: the object's own mesh, and the paint over it, go by
    /// the object's own volume.
    func place(_ sceneObject: SceneObject, _ volume: Transform3? = nil, hidden: Bool = false, faint: Bool = false) -> SceneObject {
        let transformation = volume.map(AssemblyPlacement.affine) ?? own
        let explosion = (assemble * transformation).transformVector(offsetToAssembly + transformation.translation())
        return sceneObject.inAssembly(fromPlate * sceneObject.world, explosion, hidden, faint)
    }

    /// Where the point of the copy at [point] in the 3D view stands with the object's own mesh in the assembly view.
    func placeOwn(_ point: Vec3, _ explosionRatio: Double) -> Vec3 {
        let explosion = (assemble * own).transformVector(offsetToAssembly + own.translation())
        return fromPlate.transformPoint(point) + explosion * (explosionRatio - 1.0)
    }

    private static func affine(_ transform: Transform3) -> Affine3 { Affine3(transform.columns) }
}

/// What GizmoObjectManipulation's window shows of a copy in the assembly view,
/// and does to it: its assemble transformation's values, and the place it
/// turns about.
public enum AssemblyTransforms {
    /// Transformation::get_rotation_by_quaternion() in degrees, as
    /// update_settings_value() shows it, with delete_negative_sign()'s zero
    /// for less than a thousandth: the linear part, scale and all, as an
    /// Eigen::Quaterniond normalized, back to a matrix whose eulerAngles(2, 1, 0)
    /// come swapped.
    public static func rotationDegrees(_ transform: Transform3) -> Vector3 {
        let c = transform.columns
        let m: [[Double]] = [[c[0], c[4], c[8]], [c[1], c[5], c[9]], [c[2], c[6], c[10]]]
        let r = rotationMatrix(quaternion(m))
        // MatrixBase::eulerAngles(2, 1, 0): odd, i = 2, j = 1, k = 0, the Tait-Bryan angles.
        var z = atan2(r[1][0], r[0][0])
        let c2 = hypot(r[2][2], r[2][1])
        let y: Double
        if z < 0.0 {
            z += Double.pi
            y = atan2(-r[2][0], -c2)
        } else {
            y = atan2(-r[2][0], c2)
        }
        let s1 = sin(z)
        let c1 = cos(z)
        let x = atan2(s1 * r[0][2] - c1 * r[1][2], c1 * r[1][1] - s1 * r[0][1])
        func shown(_ radians: Double) -> Double {
            // Math.toDegrees()
            let degrees = radians * (180 / Double.pi)
            return abs(degrees) < 0.001 ? 0.0 : degrees
        }
        return Vector3(x: shown(x), y: shown(y), z: shown(z))
    }

    /// Transformation::get_rotation_matrix() (Transform3.rotationPart).
    public static func rotation(_ transform: Transform3) -> Transform3 { transform.rotationPart() }

    /// Transformation::reset_rotation() (Transform3.withoutRotation).
    public static func withoutRotation(_ transform: Transform3) -> Transform3 { transform.withoutRotation() }

    /// Transformation::get_scaling_factor() (Transform3.scalingFactor).
    public static func scalingFactor(_ transform: Transform3) -> Vector3 { transform.scalingFactor() }

    /// Selection::m_cache.rotation_pivot in the assembly view, which the
    /// window turns the copy about: the copy's bounding sphere centre
    /// ([sphereCenter], as the 3D view places it), where the assembly and its
    /// explosion ratio put it with the object's own mesh, as the view's
    /// rotation gizmo turns it.
    public static func pivot(_ instance: PlateInstance, _ ownVolume: Transform3, _ sphereCenter: Vector3, _ explosionRatio: Double) -> Vector3 {
        let point = AssemblyPlacement(instance: instance, ownVolume: ownVolume)
            .placeOwn(Vec3(x: sphereCenter.x, y: sphereCenter.y, z: sphereCenter.z), explosionRatio)
        return Vector3(x: point.x, y: point.y, z: point.z)
    }

    /// Eigen::Quaterniond(const Matrix3d&) (Shoemake's algorithm), normalized: w, x, y, z.
    private static func quaternion(_ m: [[Double]]) -> [Double] {
        var q = [Double](repeating: 0.0, count: 4)
        var t = m[0][0] + m[1][1] + m[2][2]
        if t > 0.0 {
            t = sqrt(t + 1.0)
            q[0] = 0.5 * t
            t = 0.5 / t
            q[1] = (m[2][1] - m[1][2]) * t
            q[2] = (m[0][2] - m[2][0]) * t
            q[3] = (m[1][0] - m[0][1]) * t
        } else {
            var i = 0
            if m[1][1] > m[0][0] { i = 1 }
            if m[2][2] > m[i][i] { i = 2 }
            let j = (i + 1) % 3
            let k = (j + 1) % 3
            t = sqrt(m[i][i] - m[j][j] - m[k][k] + 1.0)
            q[1 + i] = 0.5 * t
            t = 0.5 / t
            q[0] = (m[k][j] - m[j][k]) * t
            q[1 + j] = (m[j][i] + m[i][j]) * t
            q[1 + k] = (m[k][i] + m[i][k]) * t
        }
        let norm = sqrt(q.reduce(0.0) { $0 + $1 * $1 })
        return (0..<4).map { q[$0] / norm }
    }

    /// QuaternionBase::toRotationMatrix()
    private static func rotationMatrix(_ q: [Double]) -> [[Double]] {
        let (w, x, y, z) = (q[0], q[1], q[2], q[3])
        let tx = 2.0 * x
        let ty = 2.0 * y
        let tz = 2.0 * z
        let twx = tx * w
        let twy = ty * w
        let twz = tz * w
        let txx = tx * x
        let txy = ty * x
        let txz = tz * x
        let tyy = ty * y
        let tyz = tz * y
        let tzz = tz * z
        return [
            [1.0 - (tyy + tzz), txy - twz, txz + twy],
            [txy + twz, 1.0 - (txx + tzz), tyz - twx],
            [txz - twy, tyz + twx, 1.0 - (txx + tyy)],
        ]
    }
}
