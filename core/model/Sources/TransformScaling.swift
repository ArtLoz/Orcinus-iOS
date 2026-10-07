// Port of :core:model TransformScaling.kt of the Android version.

import Foundation

extension Transform3 {
    /// Transformation::reset_rotation(): the offset, the scale without the
    /// rotation (V S V^T of the linear part's singular values, the symmetric
    /// square root of its square) and the mirroring.
    public func withoutRotation() -> Transform3 {
        let c = columns
        let m0: [[Double]] = [[c[0], c[4], c[8]], [c[1], c[5], c[9]], [c[2], c[6], c[10]]]
        let determinant = m0[0][0] * (m0[1][1] * m0[2][2] - m0[1][2] * m0[2][1]) -
            m0[0][1] * (m0[1][0] * m0[2][2] - m0[1][2] * m0[2][0]) +
            m0[0][2] * (m0[1][0] * m0[2][1] - m0[1][1] * m0[2][0])
        // TransformationSVD: a mirroring is taken off along x first, and put back after.
        let mirror = determinant < 0.0
        let m = (0..<3).map { (row: Int) -> [Double] in
            (0..<3).map { (column: Int) -> Double in mirror && column == 0 ? -m0[row][column] : m0[row][column] }
        }
        let square = (0..<3).map { (row: Int) -> [Double] in
            (0..<3).map { (column: Int) -> Double in (0..<3).reduce(0.0) { (sum: Double, it: Int) -> Double in sum + m[it][row] * m[it][column] } }
        }
        let root = symmetricSquareRoot(square)
        var result = columns
        for row in 0..<3 {
            for column in 0..<3 {
                result[column * 4 + row] = mirror && column == 0 ? -root[row][column] : root[row][column]
            }
        }
        return Transform3(columns: result)
    }

    /// Transformation::get_rotation_matrix(): the rotation of the linear part,
    /// without its scale and mirroring, and without its offset.
    public func rotationPart() -> Transform3 {
        var linearColumns = columns
        linearColumns[12] = 0.0
        linearColumns[13] = 0.0
        linearColumns[14] = 0.0
        let linear = Transform3(columns: linearColumns)
        let scale = linear.withoutRotation()
        return linear * scale.inverse()
    }

    /// Transformation::get_scaling_factor(): the absolute diagonal of the
    /// scaling Eigen's computeRotationScaling() splits off, V Σ V^T of the
    /// linear part's singular values, the smallest negated when it mirrors.
    public func scalingFactor() -> Vector3 {
        let c = columns
        let m: [[Double]] = [[c[0], c[4], c[8]], [c[1], c[5], c[9]], [c[2], c[6], c[10]]]
        let determinant = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) -
            m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
            m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
        let square = (0..<3).map { (row: Int) -> [Double] in
            (0..<3).map { (column: Int) -> Double in (0..<3).reduce(0.0) { (sum: Double, it: Int) -> Double in sum + m[it][row] * m[it][column] } }
        }
        let scaling = symmetricSquareRoot(square, smallestSign: determinant < 0.0 ? -1.0 : 1.0)
        return Vector3(x: abs(scaling[0][0]), y: abs(scaling[1][1]), z: abs(scaling[2][2]))
    }

    /// Transformation::set_scaling_factor(): the rotation of the transformation
    /// with `factor` for its scale, at its offset.
    public func withScalingFactor(_ factor: Vector3) -> Transform3 {
        let scale = Transform3(
            columns: [
                factor.x, 0.0, 0.0, 0.0,
                0.0, factor.y, 0.0, 0.0,
                0.0, 0.0, factor.z, 0.0,
                0.0, 0.0, 0.0, 1.0,
            ]
        )
        return translationTransform(translation) * rotationPart() * scale
    }
}

/// The symmetric square root of a symmetric positive semidefinite matrix, by
/// Jacobi's eigenvalue rotations; the root of its smallest eigenvalue taken
/// times `smallestSign`.
private func symmetricSquareRoot(_ matrix: [[Double]], smallestSign: Double = 1.0) -> [[Double]] {
    var a = (0..<3).map { (row: Int) -> [Double] in matrix[row] }
    var v = (0..<3).map { (row: Int) -> [Double] in (0..<3).map { (column: Int) -> Double in row == column ? 1.0 : 0.0 } }
    for _ in 0..<jacobiSweeps {
        let off = a[0][1] * a[0][1] + a[0][2] * a[0][2] + a[1][2] * a[1][2]
        if off < 1e-30 { continue }
        for (p, q) in [(0, 1), (0, 2), (1, 2)] {
            if abs(a[p][q]) < 1e-300 { continue }
            let theta = (a[q][q] - a[p][p]) / (2.0 * a[p][q])
            let t = (theta >= 0.0 ? 1.0 : -1.0) / (abs(theta) + sqrt(theta * theta + 1.0))
            let cosine = 1.0 / sqrt(t * t + 1.0)
            let sine = t * cosine
            for k in 0..<3 {
                let akp = a[k][p]
                let akq = a[k][q]
                a[k][p] = cosine * akp - sine * akq
                a[k][q] = sine * akp + cosine * akq
            }
            for k in 0..<3 {
                let apk = a[p][k]
                let aqk = a[q][k]
                a[p][k] = cosine * apk - sine * aqk
                a[q][k] = sine * apk + cosine * aqk
            }
            for k in 0..<3 {
                let vkp = v[k][p]
                let vkq = v[k][q]
                v[k][p] = cosine * vkp - sine * vkq
                v[k][q] = sine * vkp + cosine * vkq
            }
        }
    }
    var roots = (0..<3).map { (it: Int) -> Double in sqrt(a[it][it] < 0.0 ? 0.0 : a[it][it]) }
    let smallest = roots.indices.min { roots[$0] < roots[$1] }!
    roots[smallest] *= smallestSign
    return (0..<3).map { (row: Int) -> [Double] in
        (0..<3).map { (column: Int) -> Double in (0..<3).reduce(0.0) { (sum: Double, it: Int) -> Double in sum + v[row][it] * roots[it] * v[column][it] } }
    }
}

private let jacobiSweeps = 30
