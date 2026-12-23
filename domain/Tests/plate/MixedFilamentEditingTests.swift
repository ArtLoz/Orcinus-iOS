// Port of :domain plate/MixedFilamentEditingTest.kt of the Android version.

import CoreModel
import Domain
import Testing

@Suite struct MixedFilamentEditingTests {
    private let two = MixedFilament(components: [1, 2], ratios: [50, 50])

    @Test func aThirdMaterialTakesTheFirstFilamentLeftAndTheRatiosBecomeEven() throws {
        let three = try #require(MixedFilamentEditing.addMaterial(two, 3))
        #expect(three.components == [1, 2, 3])
        #expect(three.ratios == [33, 33, 34])
        #expect(MixedFilamentEditing.addMaterial(three, 4) == nil)
        #expect(MixedFilamentEditing.addMaterial(two, 2) == nil)
        #expect(MixedFilamentEditing.removeMaterial(three) == two)
    }

    @Test func ratiosKeepEachComponentAtTenPercentAndSumToAHundred() {
        #expect(MixedFilamentEditing.setRatio(two, 3).ratios == [10, 90])
        let three = MixedFilament(components: [1, 2, 3], ratios: [33, 33, 34])
        // apply_dragged_triangle_ratio(): 5 is raised to 10, then the largest gives until the sum is 100.
        #expect(MixedFilamentEditing.setTriangle(three, 5, 50, 50).ratios == [10, 45, 45])
        #expect(MixedFilamentEditing.setTriangle(three, 33, 33, 33).ratios == [34, 33, 33])
    }

    @Test func aRowOffersTheFilamentsTheOthersHaveNotTakenDimmingOtherTypes() {
        let types = ["PLA", "PLA", "PETG"]
        #expect(
            MixedFilamentEditing.choices(two, 0, types) ==
                [MixedFilamentEditing.Choice(filament: 1, dimmed: false), MixedFilamentEditing.Choice(filament: 3, dimmed: true)]
        )
        let unset = MixedFilament(components: [1, 0], ratios: [50, 50])
        #expect(MixedFilamentEditing.choices(unset, 1, types).map(\.filament) == [0, 2, 3])
    }

    @Test func turningTheGradientMirrorsItsCurveAndTurningItOffDropsThePerPartGradient() {
        let curve = MixedFilament(
            components: [1, 2],
            ratios: [50, 50],
            gradient: true,
            perPartGradient: true,
            gradientCurve: [GradientPoint(x: 0.0, y: 0.9), GradientPoint(x: 1.0, y: 0.2, tangentIn: 0.5)]
        )
        let turned = MixedFilamentEditing.setDirection(curve, 1)
        #expect(turned.gradientDirection == 1)
        #expect(turned.gradientCurve.map { ($0.y * 10).rounded() / 10.0 } == [0.1, 0.8])
        #expect(turned.gradientCurve[1].tangentIn == -0.5)
        #expect(MixedFilamentEditing.setGradient(curve, false).perPartGradient == false)
        let recommended = MixedFilamentEditing.recommend(
            curve, MixedFilamentRecommendation(components: [2, 3, 1], ratios: [25, 25, 50], color: "#000000", names: "")
        )
        #expect(recommended.components == [2, 3, 1])
        #expect(recommended.ratios == [25, 25, 50])
    }
}
