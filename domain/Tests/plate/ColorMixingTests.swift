// Port of :domain plate/ColorMixingTest.kt of the Android version.

import CoreModel
import Domain
import Testing

/// GradientCurveEditor's curve, ColorDecomposeDialog's rules, and TextureImportDialog's auto-mix and decomposition.
@Suite struct ColorMixingTests {
    @Test func theCurveSamplesAsFilamentMixerDoesAndStaysInTheBlendBand() {
        // Two points: PCHIP's tangents are the slope, so the curve is the straight line.
        let line = GradientCurve.of([], 0)
        #expect(line == [GradientPoint(x: 0.0, y: 0.9), GradientPoint(x: 1.0, y: 0.1)])
        #expect(near(GradientCurve.sample(line, 0.5), 0.5))
        // A dip: symmetric, monotone on each side, never under its anchor.
        let dip = [GradientPoint(x: 0.0, y: 0.9), GradientPoint(x: 0.5, y: 0.1), GradientPoint(x: 1.0, y: 0.9)]
        #expect(near(GradientCurve.sample(dip, 0.75), GradientCurve.sample(dip, 0.25)))
        #expect(near(GradientCurve.sample(dip, 0.5), 0.1))
        #expect((1...99).allSatisfy { (0.1...0.9).contains(GradientCurve.sample(dip, Double($0) / 100.0)) })
        // A bent tangent overrides PCHIP's, the clamp keeps the share in the band.
        let bent = [GradientPoint(x: 0.0, y: 0.85, tangentOut: 5.0), GradientPoint(x: 1.0, y: 0.85)]
        #expect(near(GradientCurve.sample(bent, 0.3), 0.9))
    }

    @Test func theEditorAddsDragsRemovesAndMirrorsAnchorsAsGradientCurveEditorDoes() throws {
        let line = GradientCurve.linear(0.9, 0.1)
        let (added, index) = try #require(GradientCurve.inserted(line, GradientCurve.segmentAt(line, 0.25), 0.25))
        #expect(index == 1)
        #expect(near(added[1].y, 0.7))
        #expect(GradientCurve.inserted(line, 0, 0.0) == nil)
        // An inner anchor stays between its neighbours, an end keeps its height.
        let dragged = GradientCurve.moved(added, 1, 1.5, 0.95)
        #expect(near(dragged[1].x, 1.0 - 1e-4))
        #expect(near(dragged[1].y, 0.9))
        #expect(near(GradientCurve.moved(added, 0, 0.4, 0.5)[0].x, 0.0))
        // The ends cannot be removed.
        #expect(GradientCurve.removed(added, 0) == added)
        #expect(GradientCurve.removed(added, 1) == line)
        // The direction mirrors the curve and its bent tangents.
        let mirrored = GradientCurve.reversed([GradientPoint(x: 0.0, y: 0.8, tangentOut: 2.0), GradientPoint(x: 1.0, y: 0.3)])
        #expect(near(mirrored[0].y, 0.2))
        #expect(near(mirrored[0].tangentOut, -2.0))
        #expect(mirrored[1].tangentIn.isNaN)
        let mix = MixedFilamentEditing.setDirection(MixedFilament(components: [1, 2], ratios: [50, 50], gradient: true, gradientCurve: added), 1)
        #expect(GradientCurve.reversed(added) == mix.gradientCurve)
    }

    private func decomposition(_ types: [String], source: Int = -1, preferred: String) -> ColorDecomposition {
        ColorDecomposition(
            target: "#808080",
            colors: types.map { _ in "#FFFFFF" },
            names: types,
            types: types,
            source: source,
            preferredType: preferred,
            results: ColorDecomposeMode.allCases.map { mode in
                ColorDecomposeResult(
                    mode: mode,
                    matchedColor: "#808080",
                    components: [DecomposeComponent(color: "#FFFFFF", ratio: 50), DecomposeComponent(color: "#000000", ratio: 50)],
                    newPhysical: 2
                )
            }
        )
    }

    @Test func theDialogShowsTheCardsItsTypeHasAndKeepsOkUnderTheFilamentLimit() {
        // PLA Basic: CMYW and RYBW; the material list wants two other filaments of the type.
        let basic = ColorDecomposeDialogState.opened(decomposition(["PLA Basic", "PLA", "PLA Basic"], source: 0, preferred: "PLA Basic"))
        #expect(basic.visible == ColorDecomposeMode.allCases)
        #expect(basic.selected == .materialList)
        let petg = ColorDecomposeDialogState.opened(decomposition(["PETG", "PETG"], source: 0, preferred: "PETG"))
        #expect(petg.visible.isEmpty)
        #expect(!petg.canConfirm(2, 64, 0))
        // A chosen card that hides gives way to the first one shown.
        var chosen = basic.select(.rybw)
        chosen.decomposition = decomposition(["PLA", "PLA", "PLA"], preferred: "PLA")
        let standard = chosen.shown()
        #expect(standard.selected == .materialList)
        // The mix and its new base colours must fit.
        #expect(basic.canConfirm(61, 64, 2))
        #expect(basic.limitExceeded(62, 64, 2))
        #expect(
            ColorDecomposeDialogState.typeItems(["PLA Basic", "PLA", "PLA Basic 2"], ["PLA Basic", "PLA", "PLA Basic"]).map(\.label) ==
                ["Project Filament List", "PLA Basic", "PLA", "Standard Mode Recommendations", "Bambu PLA Basic"]
        )
    }

    private func opened(_ filaments: TextureFilamentEntry...) -> TextureMapping {
        TextureMapping.opened(TextureImportQuestion(filaments: filaments, defaultPreset: "Bambu PLA Basic @BBL A1"))
    }

    @Test func oneClickAutoMixMakesTheColoursMixesOfPlaBasicBaseColoursAndItsResetTakesThemBack() {
        let white = TextureFilamentEntry(kind: .existingPhysical, projectIndex: 0, color: "#FFFFFF", name: "Bambu PLA Basic", type: "PLA")
        let mapping = opened(white).computed(["#808080", "#7F7F7F"], true)
        let recipe = StandardRecipe(matchedColor: "#7A7A7A", colors: ["#0086D6", "#FFFFFF"], ratios: [20, 80])
        let mixed = mapping.autoMixed([recipe, recipe])

        #expect(mixed.changed)
        let entries = mixed.mapping.entries
        // The project's white is reused, cyan joins as PLA Basic, and both rows share one mix.
        #expect(entries.map(\.kind) == [.existingPhysical, .newPhysical, .newMixed])
        #expect(entries[1].type == "PLA Basic")
        #expect(entries[2].mixedComponents == [2, 1])
        #expect(entries[2].mixedRatios == [20, 80])
        #expect(mixed.mapping.matches.map(\.filament) == [2, 2])
        // A colour without a recipe stays as it is.
        #expect(!mapping.autoMixed([nil, nil]).changed)
        // reset_auto_mix(): the mixes and the base colours they alone used go.
        let reset = mixed.mapping.autoMixReset(["#808080", "#7F7F7F"], true)
        #expect(!reset.entries.contains { $0.kind.mixed })
        #expect(reset.matches.map(\.cluster) == mapping.matches.map(\.cluster))
    }

    @Test func aDecomposedColourMixesTheProjectsFilamentsAndOfficialBaseColours() throws {
        let red = TextureFilamentEntry(kind: .existingPhysical, projectIndex: 0, color: "#FF0000", name: "PLA")
        let white = TextureFilamentEntry(kind: .existingPhysical, projectIndex: 1, color: "#FFFFFF", name: "Bambu PLA Basic")
        let mapping = opened(red, white).computed(["#FF8080"], true)
        let result = ColorDecomposeResult(
            mode: .cmyw,
            matchedColor: "#FF7F7F",
            components: [DecomposeComponent(color: "#FF0000", ratio: 40, filament: 1), DecomposeComponent(color: "#FFFFFF", ratio: 60, base: .white)]
        )
        // White is an official Bambu PLA Basic filament of the project: reused, nothing new.
        #expect(mapping.decomposeNewPhysical(result, [false, true]) == 0)
        let decomposed = mapping.decomposed(0, result, [false, true])
        let mix = try #require(decomposed.entries.last)
        #expect(mix.kind == .newMixed)
        #expect(mix.mixedComponents == [1, 2])
        #expect(mix.color == "#FF7F7F")
        #expect(decomposed.matches[0].filament == decomposed.entries.count - 1)
        // Not official: the base colour joins as a new physical filament.
        #expect(mapping.decomposeNewPhysical(result, [false, false]) == 1)
        let added = mapping.decomposed(0, result, [false, false])
        #expect(added.entries.contains { $0.kind == .newPhysical && $0.color == "#FFFFFF" })
    }

    /// Kotlin's assertEquals with a tolerance of 1e-12.
    private func near(_ value: Double, _ expected: Double) -> Bool { abs(value - expected) <= 1e-12 }
}
