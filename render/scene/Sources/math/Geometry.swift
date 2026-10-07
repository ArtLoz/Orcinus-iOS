// Port of :render:scene math/Geometry.kt of the Android version.

import Foundation

// Double-precision geometry with Eigen's conventions, so OrcaSlicer's camera
// code ports line by line: matrices are column-major, quaternions are Hamilton
// quaternions, and transformations compose by post-multiplication.

internal struct Vec3: Hashable, Sendable {
    var x: Double
    var y: Double
    var z: Double

    init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    static func + (lhs: Vec3, other: Vec3) -> Vec3 { Vec3(x: lhs.x + other.x, y: lhs.y + other.y, z: lhs.z + other.z) }

    static func - (lhs: Vec3, other: Vec3) -> Vec3 { Vec3(x: lhs.x - other.x, y: lhs.y - other.y, z: lhs.z - other.z) }

    static func * (lhs: Vec3, scale: Double) -> Vec3 { Vec3(x: lhs.x * scale, y: lhs.y * scale, z: lhs.z * scale) }

    static func / (lhs: Vec3, scale: Double) -> Vec3 { Vec3(x: lhs.x / scale, y: lhs.y / scale, z: lhs.z / scale) }

    static prefix func - (vector: Vec3) -> Vec3 { Vec3(x: -vector.x, y: -vector.y, z: -vector.z) }

    func dot(_ other: Vec3) -> Double { x * other.x + y * other.y + z * other.z }

    func cross(_ other: Vec3) -> Vec3 { Vec3(x: y * other.z - z * other.y, y: z * other.x - x * other.z, z: x * other.y - y * other.x) }

    func norm() -> Double { sqrt(dot(self)) }

    func normalized() -> Vec3 {
        let length = norm()
        return length > 0.0 ? self / length : self
    }

    func isFinite() -> Bool { x.isFinite && y.isFinite && z.isFinite }

    /// Eigen's isApprox(Zero()), which only a zero vector satisfies.
    func isZero() -> Bool { x == 0.0 && y == 0.0 && z == 0.0 }

    static let zero = Vec3(x: 0.0, y: 0.0, z: 0.0)
    static let unitX = Vec3(x: 1.0, y: 0.0, z: 0.0)
    static let unitY = Vec3(x: 0.0, y: 1.0, z: 0.0)
    static let unitZ = Vec3(x: 0.0, y: 0.0, z: 1.0)
}

internal struct Quaternion: Hashable, Sendable {
    var w: Double
    var x: Double
    var y: Double
    var z: Double

    init(w: Double, x: Double, y: Double, z: Double) {
        self.w = w
        self.x = x
        self.y = y
        self.z = z
    }

    static func * (lhs: Quaternion, other: Quaternion) -> Quaternion {
        let (w, x, y, z) = (lhs.w, lhs.x, lhs.y, lhs.z)
        return Quaternion(
            w: w * other.w - x * other.x - y * other.y - z * other.z,
            x: w * other.x + x * other.w + y * other.z - z * other.y,
            y: w * other.y + y * other.w + z * other.x - x * other.z,
            z: w * other.z + z * other.w + x * other.y - y * other.x
        )
    }

    func normalized() -> Quaternion {
        let length = sqrt(w * w + x * x + y * y + z * z)
        return Quaternion(w: w / length, x: x / length, y: y / length, z: z / length)
    }

    /// The inverse of a unit quaternion.
    func conjugate() -> Quaternion { Quaternion(w: w, x: -x, y: -y, z: -z) }

    func rotate(_ vector: Vec3) -> Vec3 {
        let axis = Vec3(x: x, y: y, z: z)
        let t = axis.cross(vector) * 2.0
        return vector + t * w + axis.cross(t)
    }

    /// Rotation matrix, rows then columns.
    func toRotationRows() -> [Vec3] {
        let xx = x * x
        let yy = y * y
        let zz = z * z
        let xy = x * y
        let xz = x * z
        let yz = y * z
        let wx = w * x
        let wy = w * y
        let wz = w * z
        return [
            Vec3(x: 1 - 2 * (yy + zz), y: 2 * (xy - wz), z: 2 * (xz + wy)),
            Vec3(x: 2 * (xy + wz), y: 1 - 2 * (xx + zz), z: 2 * (yz - wx)),
            Vec3(x: 2 * (xz - wy), y: 2 * (yz + wx), z: 1 - 2 * (xx + yy)),
        ]
    }

    static let identity = Quaternion(w: 1.0, x: 0.0, y: 0.0, z: 0.0)

    /// Eigen::AngleAxisd converted to a quaternion; [axis] must be a unit vector.
    static func angleAxis(_ angle: Double, _ axis: Vec3) -> Quaternion {
        let half = 0.5 * angle
        let s = sin(half)
        return Quaternion(w: cos(half), x: axis.x * s, y: axis.y * s, z: axis.z * s)
    }

    /// Eigen's conversion from a rotation matrix given by its rows.
    static func fromRotationRows(_ rows: [Vec3]) -> Quaternion {
        let m: [[Double]] = [
            [rows[0].x, rows[0].y, rows[0].z],
            [rows[1].x, rows[1].y, rows[1].z],
            [rows[2].x, rows[2].y, rows[2].z],
        ]
        let trace = m[0][0] + m[1][1] + m[2][2]
        if trace > 0.0 {
            var t = sqrt(trace + 1.0)
            let w = 0.5 * t
            t = 0.5 / t
            return Quaternion(w: w, x: (m[2][1] - m[1][2]) * t, y: (m[0][2] - m[2][0]) * t, z: (m[1][0] - m[0][1]) * t)
        }
        var i = 0
        if m[1][1] > m[0][0] { i = 1 }
        if m[2][2] > m[i][i] { i = 2 }
        let j = (i + 1) % 3
        let k = (j + 1) % 3
        var t = sqrt(m[i][i] - m[j][j] - m[k][k] + 1.0)
        var q = [Double](repeating: 0.0, count: 3)
        q[i] = 0.5 * t
        t = 0.5 / t
        let w = (m[k][j] - m[j][k]) * t
        q[j] = (m[j][i] + m[i][j]) * t
        q[k] = (m[k][i] + m[i][k]) * t
        return Quaternion(w: w, x: q[0], y: q[1], z: q[2])
    }
}

/// A 4 x 4 affine transformation, column-major as Eigen::Transform3d.
internal final class Affine3: @unchecked Sendable {
    private let m: [Double]

    init(_ m: [Double] = Affine3.identityElements()) {
        precondition(m.count == 16, "Failed requirement.")
        self.m = m
    }

    subscript(row: Int, column: Int) -> Double { m[column * 4 + row] }

    func translation() -> Vec3 { Vec3(x: m[12], y: m[13], z: m[14]) }

    /// A row of the linear part.
    func linearRow(_ row: Int) -> Vec3 { Vec3(x: self[row, 0], y: self[row, 1], z: self[row, 2]) }

    /// GLVolume::is_left_handed(): a mirroring transformation turns the faces inside out.
    var isLeftHanded: Bool {
        self[0, 0] * (self[1, 1] * self[2, 2] - self[1, 2] * self[2, 1]) -
            self[0, 1] * (self[1, 0] * self[2, 2] - self[1, 2] * self[2, 0]) +
            self[0, 2] * (self[1, 0] * self[2, 1] - self[1, 1] * self[2, 0]) < 0.0
    }

    func transformPoint(_ point: Vec3) -> Vec3 {
        Vec3(
            x: self[0, 0] * point.x + self[0, 1] * point.y + self[0, 2] * point.z + m[12],
            y: self[1, 0] * point.x + self[1, 1] * point.y + self[1, 2] * point.z + m[13],
            z: self[2, 0] * point.x + self[2, 1] * point.y + self[2, 2] * point.z + m[14]
        )
    }

    func transformVector(_ vector: Vec3) -> Vec3 {
        Vec3(
            x: self[0, 0] * vector.x + self[0, 1] * vector.y + self[0, 2] * vector.z,
            y: self[1, 0] * vector.x + self[1, 1] * vector.y + self[1, 2] * vector.z,
            z: self[2, 0] * vector.x + self[2, 1] * vector.y + self[2, 2] * vector.z
        )
    }

    /// Eigen's Transform::translate(): the translation is applied first, in local coordinates.
    func translated(_ offset: Vec3) -> Affine3 {
        let shift = transformVector(offset)
        var elements = m
        elements[12] += shift.x
        elements[13] += shift.y
        elements[14] += shift.z
        return Affine3(elements)
    }

    static func * (lhs: Affine3, other: Affine3) -> Affine3 {
        var result = [Double](repeating: 0.0, count: 16)
        for column in 0..<4 {
            for row in 0..<4 {
                var sum = 0.0
                for k in 0..<4 { sum += lhs[row, k] * other[k, column] }
                result[column * 4 + row] = sum
            }
        }
        return Affine3(result)
    }

    /// Inverse of a rigid or scaled affine transformation.
    func inverse() -> Affine3 {
        let a = self[0, 0]
        let b = self[0, 1]
        let c = self[0, 2]
        let d = self[1, 0]
        let e = self[1, 1]
        let f = self[1, 2]
        let g = self[2, 0]
        let h = self[2, 1]
        let i = self[2, 2]
        let determinant = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
        let inverse: [[Double]] = [
            [(e * i - f * h) / determinant, (c * h - b * i) / determinant, (b * f - c * e) / determinant],
            [(f * g - d * i) / determinant, (a * i - c * g) / determinant, (c * d - a * f) / determinant],
            [(d * h - e * g) / determinant, (b * g - a * h) / determinant, (a * e - b * d) / determinant],
        ]
        let t = translation()
        var result = Affine3.identityElements()
        for row in 0..<3 {
            for column in 0..<3 { result[column * 4 + row] = inverse[row][column] }
            result[12 + row] = -(inverse[row][0] * t.x + inverse[row][1] * t.y + inverse[row][2] * t.z)
        }
        return Affine3(result)
    }

    func withTranslation(_ translation: Vec3) -> Affine3 {
        var elements = m
        elements[12] = translation.x
        elements[13] = translation.y
        elements[14] = translation.z
        return Affine3(elements)
    }

    func toFloatArray() -> [Float] { m.map { Float($0) } }

    /// The upper-left 3 x 3 block, column-major.
    func linearToFloatArray() -> [Float] { (0..<9).map { index in Float(self[index % 3, index / 3]) } }

    func elements() -> [Double] { m }

    static func identityElements() -> [Double] { (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 } }

    /// Eigen's Transform::fromPositionOrientationScale() with unit scale.
    static func fromPositionOrientation(_ position: Vec3, _ orientation: Quaternion) -> Affine3 {
        let rows = orientation.toRotationRows()
        var result = identityElements()
        for row in 0..<3 {
            result[0 * 4 + row] = rows[row].x
            result[1 * 4 + row] = rows[row].y
            result[2 * 4 + row] = rows[row].z
        }
        result[12] = position.x
        result[13] = position.y
        result[14] = position.z
        return Affine3(result)
    }

    /// Geometry::assemble_transform(): translation, then rotation about Z,
    /// Y, and X by the angles in [rotation], then [scale].
    static func assemble(_ translation: Vec3, _ rotation: Vec3, _ scale: Vec3) -> Affine3 {
        let orientation = Quaternion.angleAxis(rotation.z, Vec3.unitZ) *
            Quaternion.angleAxis(rotation.y, Vec3.unitY) *
            Quaternion.angleAxis(rotation.x, Vec3.unitX)
        let rows = orientation.toRotationRows()
        return fromRows(
            [rows[0].x * scale.x, rows[0].y * scale.y, rows[0].z * scale.z, translation.x],
            [rows[1].x * scale.x, rows[1].y * scale.y, rows[1].z * scale.z, translation.y],
            [rows[2].x * scale.x, rows[2].y * scale.y, rows[2].z * scale.z, translation.z]
        )
    }

    static func fromRows(_ row0: [Double], _ row1: [Double], _ row2: [Double]) -> Affine3 {
        var result = identityElements()
        for (row, values) in [row0, row1, row2].enumerated() {
            for column in 0..<4 { result[column * 4 + row] = values[column] }
        }
        return Affine3(result)
    }
}

internal struct Box3: Hashable, Sendable {
    var min: Vec3
    var max: Vec3

    init(min: Vec3, max: Vec3) {
        self.min = min
        self.max = max
    }

    func center() -> Vec3 { (min + max) * 0.5 }

    func size() -> Vec3 { max - min }

    func maxSize() -> Double {
        let size = self.size()
        return Swift.max(size.x, Swift.max(size.y, size.z))
    }

    func corners() -> [Vec3] {
        [
            min,
            Vec3(x: max.x, y: min.y, z: min.z),
            Vec3(x: max.x, y: max.y, z: min.z),
            Vec3(x: min.x, y: max.y, z: min.z),
            Vec3(x: min.x, y: min.y, z: max.z),
            Vec3(x: max.x, y: min.y, z: max.z),
            max,
            Vec3(x: min.x, y: max.y, z: max.z),
        ]
    }

    func merge(_ other: Box3) -> Box3 {
        Box3(
            min: Vec3(x: Swift.min(min.x, other.min.x), y: Swift.min(min.y, other.min.y), z: Swift.min(min.z, other.min.z)),
            max: Vec3(x: Swift.max(max.x, other.max.x), y: Swift.max(max.y, other.max.y), z: Swift.max(max.z, other.max.z))
        )
    }

    func transformed(_ transform: Affine3) -> Box3 { Box3.of(corners().map(transform.transformPoint)) }

    static func of(_ points: [Vec3]) -> Box3 {
        precondition(!points.isEmpty, "Failed requirement.")
        var low = points[0]
        var high = low
        for point in points {
            low = Vec3(x: Swift.min(low.x, point.x), y: Swift.min(low.y, point.y), z: Swift.min(low.z, point.z))
            high = Vec3(x: Swift.max(high.x, point.x), y: Swift.max(high.y, point.y), z: Swift.max(high.z, point.z))
        }
        return Box3(min: low, max: high)
    }
}

/// A 4 x 4 matrix, column-major, for projections, which are not affine.
internal enum Matrix4 {
    static func multiply(_ a: [Double], _ b: [Double]) -> [Double] {
        var result = [Double](repeating: 0.0, count: 16)
        for column in 0..<4 {
            for row in 0..<4 {
                var sum = 0.0
                for k in 0..<4 { sum += a[k * 4 + row] * b[column * 4 + k] }
                result[column * 4 + row] = sum
            }
        }
        return result
    }

    /// The inverse by cofactors; null for a singular matrix.
    static func inverse(_ m: [Double]) -> [Double]? {
        var inv = [Double](repeating: 0.0, count: 16)
        inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10]
        inv[4] = -m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10]
        inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9]
        inv[12] = -m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9]
        inv[1] = -m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10]
        inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10]
        inv[9] = -m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9]
        inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9]
        inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6]
        inv[6] = -m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6]
        inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5]
        inv[14] = -m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5]
        inv[3] = -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6]
        inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6]
        inv[11] = -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5]
        inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5]
        let determinant = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12]
        if determinant == 0.0 { return nil }
        return inv.map { $0 / determinant }
    }
}

/// A line through two points, as Slic3r::Linef3.
internal struct Line3: Hashable, Sendable {
    var a: Vec3
    var b: Vec3

    init(a: Vec3, b: Vec3) {
        self.a = a
        self.b = b
    }

    func unitVector() -> Vec3 { (b - a).normalized() }

    /// Linef3::intersect_plane(): the point of the line at height [z].
    func intersectPlane(_ z: Double) -> Vec3 {
        let direction = b - a
        return a + direction * ((z - a.z) / direction.z)
    }
}
