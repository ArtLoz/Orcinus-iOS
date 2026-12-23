// Port of :core:model GradientCurve.kt of the Android version.

/// The custom gradient curve of a two-colour mixed filament: the first
/// component's share over the height, through `GradientPoint`s sorted by x.
/// The sampler is FilamentMixer's (sample_gradient_curve(), which slicing and
/// the engine's preview use), so the editor draws what prints; the edits are
/// GradientCurveEditor's of OrcaSlicer 2.5.
public enum GradientCurve {
    /// kGradientMinRatio and kGradientMaxRatio: no component ever reaches 0 % or 100 %.
    public static let minRatio = 0.1
    public static let maxRatio = 0.9

    private static func clampY(_ value: Double) -> Double { coerceIn(value, minRatio, maxRatio) }

    /// reset_to_linear(): a straight line from `y0` at the bottom to `y1` at the top, tangents cleared.
    public static func linear(_ y0: Double, _ y1: Double) -> [GradientPoint] {
        [GradientPoint(x: 0.0, y: clampY(y0)), GradientPoint(x: 1.0, y: clampY(y1))]
    }

    /// The curve MixedFilamentDialog's editor opens on: the mix's own, or the
    /// straight line of `direction` (0 from 90 % down to 10 %, 1 the other way).
    public static func of(_ points: [GradientPoint], _ direction: Int) -> [GradientPoint] {
        if !points.isEmpty { normalized(points) } else if direction == 0 { linear(0.9, 0.1) } else { linear(0.1, 0.9) }
    }

    /// normalize_points(): x in [0, 1] and y in the blend band, sorted by x, the
    /// ends at x 0 and 1; a single point gets a second one at its height.
    public static func normalized(_ points: [GradientPoint]) -> [GradientPoint] {
        if points.isEmpty { return linear(minRatio, maxRatio) }
        var sorted = points.map { point in
            var copy = point
            copy.x = coerceIn(point.x, 0.0, 1.0)
            copy.y = clampY(point.y)
            return copy
        }.stableSorted { $0.x }
        if sorted.count < 2 { sorted.append(GradientPoint(x: 1.0, y: sorted[0].y)) }
        sorted[0].x = 0.0
        sorted[sorted.count - 1].x = 1.0
        return sorted
    }

    /// reverse(): the curve mirrored top to bottom; the tangents of a bent
    /// segment change sign with it, the derived ones stay derived.
    public static func reversed(_ points: [GradientPoint]) -> [GradientPoint] {
        points.map { point in
            var copy = point
            copy.y = 1.0 - point.y
            copy.tangentIn = point.tangentIn.isFinite ? -point.tangentIn : point.tangentIn
            copy.tangentOut = point.tangentOut.isFinite ? -point.tangentOut : point.tangentOut
            return copy
        }
    }

    /// compute_pchip_default_tangents(): Fritsch-Carlson PCHIP tangents, which
    /// never overshoot the anchors around them.
    public static func pchipTangents(_ points: [GradientPoint]) -> [Double] {
        let n = points.count
        var m = [Double](repeating: 0.0, count: n)
        if n < 2 { return m }
        let d = (0..<n - 1).map { i in (points[i + 1].y - points[i].y) / max(1e-12, points[i + 1].x - points[i].x) }
        m[0] = d[0]
        m[n - 1] = d[n - 2]
        for i in 1..<n - 1 { m[i] = 0.5 * (d[i - 1] + d[i]) }
        for i in 0..<n - 1 {
            if d[i] == 0.0 {
                m[i] = 0.0
                m[i + 1] = 0.0
                continue
            }
            let a = m[i] / d[i]
            let b = m[i + 1] / d[i]
            let s = a * a + b * b
            if s > 9.0 {
                let tau = 3.0 / s.squareRoot()
                m[i] = tau * a * d[i]
                m[i + 1] = tau * b * d[i]
            }
        }
        return m
    }

    /// sample_gradient_curve(): the first component's share at height `t`, a
    /// cubic Hermite between the anchors with PCHIP tangents unless a point
    /// has its own; 0.5 for fewer than two points.
    public static func sample(_ points: [GradientPoint], _ t: Double) -> Double {
        if points.count < 2 { return 0.5 }
        let first = points[0]
        let last = points[points.count - 1]
        if t <= first.x { return first.y }
        if t >= last.x { return last.y }
        let defaults = pchipTangents(points)
        for i in 1..<points.count {
            let x0 = points[i - 1].x
            let x1 = points[i].x
            if t > x1 { continue }
            let y0 = points[i - 1].y
            let y1 = points[i].y
            let h = max(1e-12, x1 - x0)
            let left = points[i - 1].tangentOut.isFinite ? points[i - 1].tangentOut : defaults[i - 1]
            let right = points[i].tangentIn.isFinite ? points[i].tangentIn : defaults[i]
            let u = (t - x0) / h
            let u2 = u * u
            let u3 = u2 * u
            let h00 = 2.0 * u3 - 3.0 * u2 + 1.0
            let h10 = u3 - 2.0 * u2 + u
            let h01 = -2.0 * u3 + 3.0 * u2
            let h11 = u3 - u2
            return clampY(h00 * y0 + h10 * h * left + h01 * y1 + h11 * h * right)
        }
        return last.y
    }

    /// on_left_down() on the curve's line between the anchors at `segment` and
    /// after it: a new anchor at height `x` on the curve as it runs, whose
    /// index the drag then moves; nil at the ends, where none goes.
    public static func inserted(_ points: [GradientPoint], _ segment: Int, _ x: Double) -> (first: [GradientPoint], second: Int)? {
        if x <= 0.0 || x >= 1.0 || segment < 0 || segment + 1 >= points.count { return nil }
        let at = segment + 1
        var copy = points
        copy.insert(GradientPoint(x: x, y: sample(points, x)), at: at)
        return (copy, at)
    }

    /// The segment (its left anchor) that covers height `x`, as hit_test_curve() finds it.
    public static func segmentAt(_ points: [GradientPoint], _ x: Double) -> Int {
        for i in points.indices.dropFirst() where x <= points[i].x { return i - 1 }
        return points.count - 2
    }

    /// on_left_down() on an anchor: its bent tangents go, so the curve around
    /// it takes its derived shape again.
    public static func straightened(_ points: [GradientPoint], _ index: Int) -> [GradientPoint] {
        points.enumerated().map { i, point in
            if i != index { return point }
            var copy = point
            copy.tangentIn = .nan
            copy.tangentOut = .nan
            return copy
        }
    }

    /// on_motion() of a dragged anchor to height `x` and share `y` of the
    /// curve's first component: the ends keep their height, the others stay
    /// between their neighbours; the share stays in the blend band.
    public static func moved(_ points: [GradientPoint], _ index: Int, _ x: Double, _ y: Double) -> [GradientPoint] {
        if !points.indices.contains(index) { return points }
        let interior = index > 0 && index < points.count - 1
        let eps = 1e-4
        // Kotlin's coerceIn() throws where the neighbours leave no room between
        // them (the minimum above the maximum); this one, like on_motion(), does not.
        let nx = interior ? coerceIn(x, points[index - 1].x + eps, points[index + 1].x - eps) : points[index].x
        return points.enumerated().map { i, point in
            if i != index { return point }
            var copy = point
            copy.x = nx
            copy.y = clampY(y)
            return copy
        }
    }

    /// on_right_down() on an inner anchor: it goes; the ends stay.
    public static func removed(_ points: [GradientPoint], _ index: Int) -> [GradientPoint] {
        if index > 0 && index < points.count - 1 { points.enumerated().filter { i, _ in i != index }.map(\.element) } else { points }
    }

    /// to_stored_y() and to_visual_y(): the second component's curve is the first's upside down.
    public static func visual(_ curve: Int, _ storedY: Double) -> Double { curve == 0 ? storedY : 1.0 - storedY }
}

/// Kotlin's coerceIn(): the bounds for a value beyond them, the value itself
/// otherwise, NaN as it is.
private func coerceIn(_ value: Double, _ minimumValue: Double, _ maximumValue: Double) -> Double {
    if value < minimumValue { return minimumValue }
    if value > maximumValue { return maximumValue }
    return value
}
