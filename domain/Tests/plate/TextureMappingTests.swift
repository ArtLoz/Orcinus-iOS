// Port of :domain plate/TextureMappingTest.kt of the Android version.

import CoreModel
import Testing

@Suite struct TextureMappingTests {
    private func physical(_ index: Int, _ color: String) -> TextureFilamentEntry {
        TextureFilamentEntry(kind: .existingPhysical, projectIndex: index, color: color, name: "PLA \(index)")
    }

    private func opened(_ filaments: TextureFilamentEntry...) -> TextureMapping { opened(filaments) }

    private func opened(_ filaments: [TextureFilamentEntry]) -> TextureMapping {
        TextureMapping.opened(TextureImportQuestion(filaments: filaments, defaultPreset: "Bambu PLA Basic @BBL X1C"))
    }

    @Test func computeDeltaEIsCiede2000OfThePaintingsColourAndTheFilaments() {
        // Worked out with a line-by-line copy of ColorUtils.cpp's ciede2000().
        #expect(abs(deltaE2000("#336699", "#336699") - 0.0) <= 1e-12)
        #expect(abs(deltaE2000("#FF0000", "#FA0A0A") - 1.2285767053983987) <= 1e-9)
        #expect(abs(deltaE2000("#0000FF", "#FF0000") - 50.88308791645342) <= 1e-9)
        #expect(abs(deltaE2000("#12C85A", "#1EB478") - 9.375844836450968) <= 1e-9)
        #expect(abs(deltaE2000("#808080", "#C8321E") - 29.138071701973402) <= 1e-9)
    }

    @Test func autoMergeMapsANearColourToTheProjectsFilamentAndAddsOneForAFarColour() {
        let mapping = opened(physical(0, "#ff0000")).computed(["#0000FF", "#FA0A0A"], true)

        #expect(mapping.entries.count == 2)
        let added = mapping.entries[1]
        #expect(added.kind == .newPhysical)
        #expect(added.color == "#0000FF")
        #expect(added.presetName == "Bambu PLA Basic @BBL X1C")
        // Shown by filament: the red colour (cluster 1) first.
        #expect(mapping.matches.map(\.cluster) == [1, 0])
        #expect(mapping.matches.map(\.filament) == [0, 1])
        #expect(mapping.valid)
        #expect(mapping.clusterFilaments(2) == [1, 0])
    }

    @Test func withoutAutoMergeEveryColourGetsAFilamentOfItsOwn() {
        let mapping = opened(physical(0, "#FF0000")).computed(["#FF0000", "#00FF00"], false)

        #expect(mapping.entries.count == 3)
        #expect(mapping.matches.map(\.filament) == [1, 2])
        // Toggling it back merges the red one again and drops its filament.
        let merged = mapping.autoMerged(["#FF0000", "#00FF00"], true)
        #expect(merged.entries.count == 2)
        #expect(merged.matches.sorted { $0.cluster < $1.cluster }.map(\.filament) == [0, 1])
    }

    @Test func newPhysicalFilamentsGoBeforeTheProjectsMixedOnes() {
        let mixed = TextureFilamentEntry(
            kind: .existingMixed, projectIndex: 2, color: "#7F007F", mixedComponents: [1, 2], mixedRatios: [50, 50]
        )
        let mapping = opened(physical(0, "#FF0000"), physical(1, "#0000FF"), mixed).computed(["#7F007F", "#00FF00"], true)

        let numbers = mapping.displayNumbers()
        #expect([numbers[0], numbers[1], numbers[3], numbers[2]] == [1, 2, 3, 4])
        // The mix stays mapped, its slot one up after the new physical filament.
        #expect(mapping.finalIndices() == [0, 1, 3, 2])
        #expect(mapping.clusterFilaments(2) == [3, 2])
    }

    @Test func aColourPastTheFilamentLimitTakesTheNearestFilament() throws {
        let full = (0..<TextureMapping.maxFilaments).map { index in
            let red = String(index * 8, radix: 16, uppercase: true)
            return physical(index, "#\(red.count < 2 ? "0" : "")\(red)0000")
        }
        let mapping = opened(full).computed(["#00FF00"], false)

        #expect(mapping.filamentsDropped)
        #expect(mapping.entries.count == TextureMapping.maxFilaments)
        #expect(mapping.matches.count == 1)
        #expect((0..<TextureMapping.maxFilaments).contains(try #require(mapping.matches.first).filament))
        #expect(!mapping.canAddFilament)
    }

    @Test func aMaterialAddedAndThenReplacedIsDroppedOnConfirm() {
        let computed = opened(physical(0, "#FF0000")).computed(["#FF0000"], true)
        let added = computed.addMaterial(0, "#00ff00")
        #expect(added.entries.count == 2)
        #expect(added.matches.map(\.filament) == [1])

        let back = added.select(0, 0).confirmed()
        #expect(back.entries.count == 1)
        #expect(back.matches.map(\.filament) == [0])
    }
}
