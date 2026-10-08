// Port of :feature:preview GcodeWindowTest.kt of the Android version.

@testable import FeaturePreview
import Testing

@Suite struct GcodeWindowTests {
    @Test func aLineSplitsAsUpdateLinesSplitsIt() {
        #expect(GcodeWindowLine.parse(7, "G1 X10.5 Y20 E0.3\n") == GcodeWindowLine(id: 7, command: "G1", parameters: " X10.5 Y20 E0.3", comment: ""))
        // The comment is what follows the last ';', and spaces side by side make one.
        #expect(GcodeWindowLine.parse(8, "G1  X1 ;; perimeter\r\n") == GcodeWindowLine(id: 8, command: "G1", parameters: " X1 ", comment: "; perimeter"))
        #expect(GcodeWindowLine.parse(9, ";LAYER_CHANGE\n") == GcodeWindowLine(id: 9, command: "", parameters: "", comment: ";LAYER_CHANGE"))
        // Longer than 55 characters with its break: 52 of them and "...".
        let long = "M117 " + String(repeating: "a", count: 60) + "\n"
        #expect(GcodeWindowLine.parse(10, long) == GcodeWindowLine(id: 10, command: "M117", parameters: " " + String(repeating: "a", count: 47) + "...", comment: ""))
    }

    @Test func theWindowHoldsTheLinesAroundTheCurrentOneInsideTheFile() {
        // Kotlin's IntRange first..last is first..<last + 1.
        #expect(gcodeWindowRange(current: 100, lines: 5, count: 1_000) == 98..<103)
        // At the start, the lines from the first; at the end, GCodeWindow::render() stops a line short of the count.
        #expect(gcodeWindowRange(current: 1, lines: 5, count: 1_000) == 1..<5)
        #expect(gcodeWindowRange(current: 999, lines: 5, count: 1_000) == 995..<1_000)
    }
}
