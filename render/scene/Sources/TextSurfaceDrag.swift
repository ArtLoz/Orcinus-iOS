// Port of :render:scene TextSurfaceDrag.kt of the Android version.

import CoreModel
import Foundation

/// The text the text tool is open on, which a finger drags over its object's
/// surface (SurfaceDrag.cpp): the meshes the scene draws it with (`keys`, one
/// per copy for an object's own mesh), its transformation in the object
/// (`placement`), the transformation the scene puts its mesh in after the
/// copy's (`sceneFrame`: the placement for a part, none for the object's own
/// mesh, which the engine writes in place), the fix of a text from a 3MF file
/// (EmbossShape::fix_3mf_tr), whether it is its object's only part, which
/// moves as the object, and whether its up is kept within UP_LIMIT (always for
/// a text, by the SVG tool's lock for an SVG).
public struct TextDragView: Hashable, Sendable {
    public var keys: Set<String>
    public var placement: Transform3
    public var sceneFrame: Transform3
    public var fix: Transform3?
    public var onlyPart: Bool
    public var keepUp: Bool

    public init(keys: Set<String>, placement: Transform3, sceneFrame: Transform3, fix: Transform3?, onlyPart: Bool, keepUp: Bool = true) {
        self.keys = keys
        self.placement = placement
        self.sceneFrame = sceneFrame
        self.fix = fix
        self.onlyPart = onlyPart
        self.keepUp = keepUp
    }
}

/// SurfaceDrag.hpp's UP_LIMIT: a text's up keeps between the sides and the top of a model.
let upLimit = 0.9

/// SurfaceDrag: the text held at the copy `index`, the screen offset of its
/// origin from the finger (`offsetX`, `offsetY`), its transformation to the
/// world (`world`, without the fix) and the copy's inverse (`instanceInv`),
/// its angle about its own Z when the drag began, the fix, and the limit of
/// its up; none keeps no up.
final class TextDragStart: @unchecked Sendable {
    let index: Int
    let offsetX: Double
    let offsetY: Double
    let world: Affine3
    let instanceInv: Affine3
    let startAngle: Double?
    let fix: Affine3?
    let upLimit: Double?

    init(
        _ index: Int,
        _ offsetX: Double,
        _ offsetY: Double,
        _ world: Affine3,
        _ instanceInv: Affine3,
        _ startAngle: Double?,
        _ fix: Affine3?,
        _ upLimit: Double?
    ) {
        self.index = index
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.world = world
        self.instanceInv = instanceInv
        self.startAngle = startAngle
        self.fix = fix
        self.upLimit = upLimit
    }
}

/// Eigen's Quaternion::FromTwoVectors(): the shortest rotation that turns `a` into `b`.
func quaternionFromTwoVectors(_ a: Vec3, _ b: Vec3) -> Quaternion {
    let v0 = a.normalized()
    let v1 = b.normalized()
    var c = v1.dot(v0)
    // if dot == -1, vectors are nearly opposites
    if c < -1.0 + dummyPrecision {
        c = max(c, -1.0)
        // Any axis across both, which Eigen takes from an SVD.
        let axis = across(v0)
        let w2 = (1.0 + c) * 0.5
        let s = sqrt(1.0 - w2)
        return Quaternion(w: sqrt(w2), x: axis.x * s, y: axis.y * s, z: axis.z * s)
    }
    let axis = v0.cross(v1)
    let s = sqrt((1.0 + c) * 2.0)
    let invs = 1.0 / s
    return Quaternion(w: s * 0.5, x: axis.x * invs, y: axis.y * invs, z: axis.z * invs)
}

/// A unit vector perpendicular to `v`.
private func across(_ v: Vec3) -> Vec3 {
    let other = if abs(v.x) <= abs(v.y) && abs(v.x) <= abs(v.z) {
        Vec3.unitX
    } else if abs(v.y) <= abs(v.z) {
        Vec3.unitY
    } else {
        Vec3.unitZ
    }
    return v.cross(other).normalized()
}

/// Emboss::suggest_up(): the up of a text on a surface of `normal`, the Y axis on a top within `upLimit`.
func suggestUp(_ normal: Vec3, _ upLimit: Double) -> Vec3 {
    // wanted up direction of result
    let wantedUpSide = abs(normal.z) > upLimit ? Vec3.unitY : Vec3.unitZ
    // create perpendicular unit vector to surface triangle normal vector
    // lay on surface of triangle and define up vector for text
    return normal.cross(wantedUpSide).cross(normal).normalized()
}

/// Emboss::calc_up(): how far the text of `tr` is turned from the suggested up; nil for no turn.
func calcUp(_ tr: Affine3, _ upLimit: Double) -> Double? {
    // z base of transformation ( tr * UnitZ ); scaled matrix has base with different size
    let normal = column(tr, 2).normalized()
    let suggested = suggestUp(normal, upLimit)
    let up = column(tr, 1).normalized()
    // The determinant of the rows up, suggested and normal.
    let det = up.dot(suggested.cross(normal))
    let dot = suggested.dot(up)
    let res = -atan2(det, dot)
    return abs(res) < approxEpsilon ? nil : res
}

/// get_volume_transformation() of SurfaceDrag.cpp: the text's transformation
/// in its copy, `world` turned so that its Z axis looks along `worldDir` and
/// moved to `worldPosition`, its up kept within `upLimit`, `fix` applied, and
/// `currentAngle` turning it about Z again.
func volumeTransformation(
    _ world: Affine3,
    _ worldDir: Vec3,
    _ worldPosition: Vec3,
    _ fix: Affine3?,
    _ instanceInv: Affine3,
    _ currentAngle: Double?,
    _ upLimit: Double?
) -> Affine3 {
    // Reset skew of the text Z axis:
    // Project the old Z axis into a new Z axis, which is perpendicular to the old XY plane.
    let oldZ = column(world, 2)
    let newZ = column(world, 0).cross(column(world, 1))
    let textZWorld = newZ * (oldZ.dot(newZ) / newZ.dot(newZ))
    let zRotation = quaternionFromTwoVectors(textZWorld, worldDir)
    var columns = (0..<3).map { zRotation.rotate(column(world, $0)) }
    // Fix direction of up vector to zero initial rotation
    if let upLimit {
        let zWorld = columns[2].normalized()
        let wantedUp = suggestUp(zWorld, upLimit)
        let yRotation = quaternionFromTwoVectors(columns[1], wantedUp)
        columns = columns.map(yRotation.rotate)
    }
    // Edit position from right
    let position = instanceInv.transformPoint(worldPosition)
    let linear = columns.map(instanceInv.transformVector)
    var volumeNew = Affine3.fromRows(
        [linear[0].x, linear[1].x, linear[2].x, position.x],
        [linear[0].y, linear[1].y, linear[2].y, position.y],
        [linear[0].z, linear[1].z, linear[2].z, position.z]
    )
    // Check that transformation matrix is valid transformation
    if volumeNew[0, 0].isNaN { return Affine3() }
    // fix baked transformation from .3mf store process
    if let fix { volumeNew = volumeNew * fix }
    // apply move in Z direction and rotation by up vector
    if let currentAngle { volumeNew = volumeNew * Affine3.fromPositionOrientation(Vec3.zero, Quaternion.angleAxis(currentAngle, Vec3.unitZ)) }
    return volumeNew
}

private func column(_ tr: Affine3, _ index: Int) -> Vec3 { Vec3(x: tr[0, index], y: tr[1, index], z: tr[2, index]) }

/// Eigen's NumTraits<double>::dummy_precision().
private let dummyPrecision = 1e-12

/// libslic3r's EPSILON, which is_approx() compares by.
private let approxEpsilon = 1e-4
