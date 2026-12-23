import CoreModel

/// What OrcaSlicer 2.5's MixedFilamentDialog does to the mix as it is edited:
/// the components a row can take, two or three of them, their ratios of at least
/// [minComponentRatio] percent, the gradient, and a recommendation taken. The
/// dialog of the app draws this; the engine previews and stores the result.
public enum MixedFilamentEditing {
    /// MAX_COMPONENTS of MixedFilamentDialog.cpp
    public static let maxComponents = 3

    /// MIN_COMPONENT_RATIO of MixedFilamentDialog.cpp
    public static let minComponentRatio = 10

    /// The dialog opened to add a mix: the first two filaments, half each.
    public static func initial(_ physical: Int) -> MixedFilament {
        MixedFilament(components: [1, physical >= 2 ? 2 : 1], ratios: [50, 50])
    }

    /// The dialog opened on a mix: fewer than two components start as the first two, half each.
    public static func forEditing(_ mix: MixedFilament) -> MixedFilament {
        if mix.components.count >= 2 { return mix }
        var edited = mix
        edited.components = [1, 2]
        edited.ratios = [50, 50]
        return edited
    }

    /// A filament a component's row offers (rebuild_all_combos()): [filament]
    /// from 1, dimmed when its type is not one the other components have.
    public struct Choice: Hashable, Sendable {
        public var filament: Int
        public var dimmed: Bool

        public init(filament: Int, dimmed: Bool) {
            self.filament = filament
            self.dimmed = dimmed
        }
    }

    /// rebuild_all_combos(): the filaments the row of component [index] offers,
    /// every one the other components have not taken, after "-- Select --"
    /// (filament 0) while the row has none.
    public static func choices(_ mix: MixedFilament, _ index: Int, _ types: [String]) -> [Choice] {
        let others = mix.components.enumerated().filter { $0.offset != index }.map(\.element)
        let otherTypes = Set(others.compactMap { types.getOrNull($0 - 1) })
        let offered = types.indices.map { $0 + 1 }.filter { !others.contains($0) }.map { filament in
            let type = types.getOrNull(filament - 1) ?? "PLA"
            return Choice(filament: filament, dimmed: !otherTypes.isEmpty && !otherTypes.contains(type))
        }
        return (mix.components.getOrNull(index) ?? 0) == 0 ? [Choice(filament: 0, dimmed: false)] + offered : offered
    }

    /// on_filament_changed(): the row of component [index] took [filament].
    public static func select(_ mix: MixedFilament, _ index: Int, _ filament: Int) -> MixedFilament {
        var edited = mix
        if edited.components.indices.contains(index) { edited.components[index] = filament }
        return edited
    }

    /// on_add_material(): the first filament no component has joins, and the
    /// ratios become even, the rest on the last; null when none is left or the
    /// mix has as many components as it can.
    public static func addMaterial(_ mix: MixedFilament, _ physical: Int) -> MixedFilament? {
        let n = mix.components.count
        if n >= maxComponents { return nil }
        guard physical >= 1, let added = (1...physical).first(where: { !mix.components.contains($0) }) else { return nil }
        let each = 100 / (n + 1)
        var edited = mix
        edited.components = mix.components + [added]
        edited.ratios = Array(repeating: each, count: n) + [100 - each * n]
        return withoutThreeColorGradient(edited)
    }

    /// update_component_count_ui(): a mix of three colours has no gradient.
    private static func withoutThreeColorGradient(_ mix: MixedFilament) -> MixedFilament {
        if mix.components.count < 3 { return mix }
        var edited = mix
        edited.gradient = false
        edited.perPartGradient = false
        return edited
    }

    /// on_remove_material(): back to the first two components, half each.
    public static func removeMaterial(_ mix: MixedFilament) -> MixedFilament {
        if mix.components.count <= 2 { return mix }
        var edited = mix
        edited.components = Array(mix.components.prefix(2))
        edited.ratios = [50, 50]
        return edited
    }

    /// on_ratio_changed(): the slider of two components gives the first [ratioA] percent.
    public static func setRatio(_ mix: MixedFilament, _ ratioA: Int) -> MixedFilament {
        if mix.ratios.count < 2 { return mix }
        let first = min(max(ratioA, minComponentRatio), 100 - minComponentRatio)
        var edited = mix
        edited.ratios = [first, 100 - first] + mix.ratios.dropFirst(2)
        return edited
    }

    /// apply_dragged_triangle_ratio(): the triangle of three components gives
    /// them [r0], [r1] and [r2]; each keeps at least the minimum, and the sum is
    /// brought to 100 by the largest giving and the smallest taking.
    public static func setTriangle(_ mix: MixedFilament, _ r0: Int, _ r1: Int, _ r2: Int) -> MixedFilament {
        if mix.ratios.count < 3 { return mix }
        var ratios = [r0, r1, r2].map { min(max($0, minComponentRatio), 100) }
        var sum = ratios.reduce(0, +)
        while sum > 100 {
            var idx = 0
            for i in 1..<3 where ratios[i] > ratios[idx] { idx = i }
            if ratios[idx] <= minComponentRatio { break }
            ratios[idx] -= 1
            sum -= 1
        }
        while sum < 100 {
            var idx = 0
            for i in 1..<3 where ratios[i] < ratios[idx] { idx = i }
            ratios[idx] += 1
            sum += 1
        }
        var edited = mix
        edited.ratios = ratios
        return edited
    }

    /// on_gradient_toggled(): a gradient turned off takes the per-part gradient with it.
    public static func setGradient(_ mix: MixedFilament, _ on: Bool) -> MixedFilament {
        var edited = mix
        edited.gradient = on
        edited.perPartGradient = on && mix.perPartGradient
        return edited
    }

    /// on_per_part_gradient_toggled()
    public static func setPerPartGradient(_ mix: MixedFilament, _ on: Bool) -> MixedFilament {
        var edited = mix
        edited.perPartGradient = on
        return edited
    }

    /// on_gradient_direction_changed(): a custom curve is mirrored around the
    /// middle (GradientCurveEditor::reverse()), so its shape survives the turn;
    /// the tangents of a bent segment change sign with it.
    public static func setDirection(_ mix: MixedFilament, _ direction: Int) -> MixedFilament {
        if direction == mix.gradientDirection { return mix }
        var edited = mix
        edited.gradientDirection = direction
        edited.gradientCurve = GradientCurve.reversed(mix.gradientCurve)
        return edited
    }

    /// on_gradient_curve_changed(): the curve editor's points become the mix's curve.
    public static func setCurve(_ mix: MixedFilament, _ points: [GradientPoint]) -> MixedFilament {
        var edited = mix
        edited.gradientCurve = points
        return edited
    }

    /// on_recommendation_clicked() and on_recommendation_clicked_triple(): the recommended blend replaces the components and ratios.
    public static func recommend(_ mix: MixedFilament, _ recommendation: MixedFilamentRecommendation) -> MixedFilament {
        var edited = mix
        edited.components = recommendation.components
        edited.ratios = recommendation.ratios
        return withoutThreeColorGradient(edited)
    }
}
