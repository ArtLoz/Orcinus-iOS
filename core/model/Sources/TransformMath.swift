// Port of :core:model TransformMath.kt of the Android version.

extension Transform3 {
    /// `other` first, then this transformation (Eigen's this * other), both column-major.
    public static func * (lhs: Transform3, other: Transform3) -> Transform3 {
        let a = lhs.columns
        let b = other.columns
        return Transform3(
            columns: (0..<16).map { (index: Int) -> Double in
                let column = index / 4
                let row = index % 4
                return (0..<4).reduce(0.0) { (sum: Double, k: Int) -> Double in sum + a[k * 4 + row] * b[column * 4 + k] }
            }
        )
    }

    /// The inverse of an affine transformation: its linear part inverted, and the offset taken back.
    public func inverse() -> Transform3 {
        let c = columns
        // The linear part, row by row.
        let m00 = c[0]
        let m01 = c[4]
        let m02 = c[8]
        let m10 = c[1]
        let m11 = c[5]
        let m12 = c[9]
        let m20 = c[2]
        let m21 = c[6]
        let m22 = c[10]
        let determinant = m00 * (m11 * m22 - m12 * m21) - m01 * (m10 * m22 - m12 * m20) + m02 * (m10 * m21 - m11 * m20)
        let i00 = (m11 * m22 - m12 * m21) / determinant
        let i01 = (m02 * m21 - m01 * m22) / determinant
        let i02 = (m01 * m12 - m02 * m11) / determinant
        let i10 = (m12 * m20 - m10 * m22) / determinant
        let i11 = (m00 * m22 - m02 * m20) / determinant
        let i12 = (m02 * m10 - m00 * m12) / determinant
        let i20 = (m10 * m21 - m11 * m20) / determinant
        let i21 = (m01 * m20 - m00 * m21) / determinant
        let i22 = (m00 * m11 - m01 * m10) / determinant
        let tx = c[12]
        let ty = c[13]
        let tz = c[14]
        return Transform3(
            columns: [
                i00, i10, i20, 0.0,
                i01, i11, i21, 0.0,
                i02, i12, i22, 0.0,
                -(i00 * tx + i01 * ty + i02 * tz), -(i10 * tx + i11 * ty + i12 * tz), -(i20 * tx + i21 * ty + i22 * tz), 1.0,
            ]
        )
    }

    /// The offset of the transformation.
    public var translation: Vector3 { Vector3(x: columns[12], y: columns[13], z: columns[14]) }
}

/// Geometry::translation_transform()
public func translationTransform(_ offset: Vector3) -> Transform3 {
    var columns = Transform3.identity.columns
    columns[12] = offset.x
    columns[13] = offset.y
    columns[14] = offset.z
    return Transform3(columns: columns)
}

extension Transform3 {
    /// The linear part of the transformation applied to `vector`.
    public func transformVector(_ vector: Vector3) -> Vector3 {
        Vector3(
            x: columns[0] * vector.x + columns[4] * vector.y + columns[8] * vector.z,
            y: columns[1] * vector.x + columns[5] * vector.y + columns[9] * vector.z,
            z: columns[2] * vector.x + columns[6] * vector.y + columns[10] * vector.z
        )
    }
}
