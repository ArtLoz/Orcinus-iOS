import CoreModel
import Testing
@testable import CoreUI

@Suite struct GcodePlaceholderTreeTests {
    // [Global] Slicing State > Read Only > zhop; Specific for layer_change_gcode
    // (expanded) > layer_num; Presets > Printer settings > nozzle_diameter[].
    private let tree = GcodePlaceholderTree(
        [
            Self.group(-1, "[Global] Slicing State"),
            Self.group(0, "Read Only"),
            Self.param(1, "zhop", .scalar),
            Self.group(-1, "Specific for %1%", expanded: true),
            Self.param(3, "layer_num", .scalar),
            Self.group(-1, GcodePlaceholderTree.presets),
            Self.group(5, "Printer settings"),
            Self.param(6, "nozzle_diameter", .vector),
            Self.param(5, "print_preset", .scalar),
        ]
    )

    @Test func theListOpensWithTheGroupsCollapsedButTheOneOfTheGCodesOwnPlaceholders() {
        let rows = tree.rows(tree.initiallyExpanded, "")

        #expect(rows.map(\.index) == [0, 3, 4, 5])
        #expect(rows.map(\.depth) == [0, 0, 1, 0])
    }

    @Test func anExpandedGroupShowsItsChildrenInTheOrderTheDialogAppendedThem() throws {
        let rows = tree.rows([0, 1, 5, 6], "")

        #expect(rows.map(\.index) == [0, 1, 2, 3, 5, 6, 7, 8])
        #expect(try #require(rows.first { $0.index == 2 }).depth == 2)
    }

    @Test func aSearchKeepsTheMatchingPlaceholdersAndTheGroupsThatHoldThemExpandedAndMarked() {
        let rows = tree.rows([], "DIAM")

        #expect(rows.map(\.index) == [5, 6, 7])
        // "nozzle_diameter[]": the query is lowered, as the dialog lowers it.
        #expect(rows.last?.highlight == 7...10)
        // A group whose name matches but holds no match is left out.
        #expect(tree.rows([], "read").isEmpty)
    }

    @Test func aPlaceholderOfThePresetsGroupIsDescribedByThePresetsDefinition() {
        #expect(tree.inPresets(7))
        #expect(tree.inPresets(8))
        #expect(!tree.inPresets(2))
    }

    @Test func aPlaceholderGoesWhereTheCursorIsAndOnANewLineAtTheEnd() {
        let middle = GcodePlaceholderTree.insert(TextFieldValue("G28\nG1 Z", TextRange(6)), "layer_z")
        #expect(middle.text == "G28\nG1layer_z Z")
        #expect(middle.selection == TextRange(13))

        let end = GcodePlaceholderTree.insert(TextFieldValue("G28", TextRange(3)), "layer_num")
        #expect(end.text == "G28\nlayer_num")
        #expect(end.selection == TextRange(13))

        // A selection is replaced by the placeholder.
        let replaced = GcodePlaceholderTree.insert(TextFieldValue("M104 S200", TextRange(6, 9)), "layer_num")
        #expect(replaced.text == "M104 Slayer_num")
    }

    @Test func theCursorStandsBetweenTheBracketsOfAVectorAndSelectsTheExtruderOfAFilamentVector() {
        let vector = GcodePlaceholderTree.insert(TextFieldValue("M109 S", TextRange(6)), "nozzle_temperature[]")
        #expect(vector.text == "M109 S\nnozzle_temperature[]")
        #expect(vector.selection == TextRange(vector.text.utf16.count - 1))

        let filament = GcodePlaceholderTree.insert(TextFieldValue("S", TextRange(0)), "nozzle_temperature[current_extruder]")
        #expect(filament.text.substring(filament.selection.start, filament.selection.end) == "current_extruder")
    }

    private static func group(_ parent: Int, _ msgid: String, expanded: Bool = false) -> GcodePlaceholder {
        GcodePlaceholder(
            parent: parent,
            type: .group,
            label: [OrcaText(msgid: msgid)],
            key: "",
            text: "",
            icon: "",
            expanded: expanded
        )
    }

    private static func param(_ parent: Int, _ key: String, _ type: GcodePlaceholderType) -> GcodePlaceholder {
        GcodePlaceholder(
            parent: parent,
            type: type,
            label: [],
            key: key,
            text: type == .vector ? "\(key)[]" : key,
            icon: "custom-gcode_single",
            expanded: false
        )
    }
}
