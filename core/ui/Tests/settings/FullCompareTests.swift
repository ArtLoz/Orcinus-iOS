import Testing
@testable import CoreUI

@Suite struct FullCompareTests {
    @Test func aValueOfOneLineUnder30CharactersStaysWhole() {
        #expect(FullCompare.shortValue("0.2") == "0.2")
        #expect(FullCompare.shortValue("") == "")
        #expect(FullCompare.shortValue(String(repeating: "a", count: 29)) == String(repeating: "a", count: 29))
    }

    @Test func aValueOf30CharactersOrMoreIsCutAtThe30th() {
        #expect(FullCompare.shortValue(String(repeating: "x", count: 30)) == String(repeating: "x", count: 30) + "...")
        #expect(FullCompare.shortValue(String(repeating: "y", count: 45)) == String(repeating: "y", count: 30) + "...")
    }

    @Test func aValueOfSeveralLinesIsCutAtItsFirstLineOrAtThe30thCharacterBeforeIt() {
        #expect(FullCompare.shortValue("G28\nG1 Z5 F3000") == "G28...")
        #expect(FullCompare.shortValue(String(repeating: "M", count: 40) + "\nG28") == String(repeating: "M", count: 30) + "...")
    }

    @Test func aColourStaysWholeHoweverLongItIs() {
        let colours = "#FF0000;#00FF00;#0000FF;#FFFFFF;#000000"

        #expect(FullCompare.shortValue(colours) == colours)
    }

    @Test func aRowIsLongWhenEitherOfItsValuesIsCutShort() {
        #expect(FullCompare.isLong("G28", "G28\nG29"))
        #expect(!FullCompare.isLong("0.2", "0.3"))
    }

    @Test func theLinesOneValueHasAndTheOtherHasNotAreMarked() {
        let old = "G28\nG1 Z5\nM104 S200"
        let new = "G28\nG1 Z10\nM104 S200"

        #expect(FullCompare.marks(old, new) == [4...8])
        #expect(FullCompare.marks(new, old) == [4...9])
    }

    @Test func aValueOfOneLineIsComparedByItsWordsEachMarkedWhereItFirstStands() {
        #expect(FullCompare.marks("rectilinear grid", "rectilinear honeycomb") == [12...15])
        #expect(FullCompare.marks("rectilinear honeycomb", "rectilinear grid") == [12...20])
        // wxString::First() finds the word "1" inside "a1" first.
        #expect(FullCompare.marks("a1 1", "a1") == [1...1])
    }
}
