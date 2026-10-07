// Port of :domain plate/ObjColorsTest.kt of the Android version.

import CoreModel
import Testing

@Suite struct ObjColorsTests {
    private let question = ObjColorQuestion(clusterColors: ["#FF0000", "#0102FF"], recommended: 2)

    @Test func thePanelOpensWithTheColoursAppendedAndMatchedThePlatesOwnColourFirst() {
        // A red filament on the plate, and a red and a blue colour in the file.
        let panel = ObjColorPanel.open(["#FF0000"], question: question)

        // deal_default_strategy(): Append adds both colours as filaments 2 and 3,
        // then Color match takes the nearest, the first of equals: the plate's red.
        #expect(panel.items == ["#FF0000", "#FF0000", "#0102FF"])
        #expect(panel.clusterMapFilaments == [1, 3])
        #expect(panel.isOk)
        #expect(panel.note)
        // update_new_add_final_colors(): only the blue joins the plate, as filament 3; 2 is chosen by none.
        #expect(panel.newFilaments() == [nil, "#0102FF"])
    }

    @Test func resetLeavesEveryBoxWithoutAFilamentWhichOKWaitsFor() {
        let reset = ObjColorPanel.open(["#FF0000"], question: question).reset()

        #expect(reset.items == ["#FF0000"])
        #expect(!reset.isOk)
        let chosen = reset.select(0, index: 1).select(1, index: 1)
        #expect(chosen.isOk)
        #expect(chosen.newFilaments() == [])
    }
}
