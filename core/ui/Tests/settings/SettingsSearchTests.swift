import CoreModel
import Testing
@testable import CoreUI

@Suite struct SettingsSearchTests {
    @Test func aSettingIsFoundByAPartOfItsLabelBestMatchFirst() throws {
        let results = SettingsSearch.search("стен", Self.catalog, .expert, translate)

        #expect(!results.isEmpty)
        let first = try #require(results.first)
        #expect(first.option.key == "wall_loops")
        // OptionsSearcher builds the line as "Group : Label".
        #expect(first.text == "Стенки : Периметры")
        // The characters the query matched are marked in the line.
        #expect(!first.matches.isEmpty)
    }

    @Test func aQueryThatMatchesAWholeWordFindsTheSettingItBelongsTo() {
        let results = SettingsSearch.search("периметры", Self.catalog, .expert, translate)

        #expect(results.map(\.option.key) == ["wall_loops"])
    }

    @Test func aSettingWhoseLabelMatchesScoresAboveOneThatOnlyMatchesThroughItsPage() throws {
        // "шва" is in the label of the seam setting, and its characters are
        // scattered over the line of the layer height.
        let results = SettingsSearch.search("шва", Self.catalog, .expert, translate)

        let first = try #require(results.first)
        #expect(first.option.key == "seam_position")
        results.dropFirst().forEach { #expect($0.score < first.score) }
    }

    @Test func settingsAboveTheModeAreLeftOutAsTheTabsLeaveThemOut() {
        let simple = SettingsSearch.search("", Self.catalog, .simple, translate)

        #expect(simple.map(\.option.key) == ["wall_loops"])
        // An empty query lists every setting of the mode in the tabs' order.
        #expect(SettingsSearch.search("", Self.catalog, .expert, translate).map(\.option.key) == Self.catalog.map(\.key))
    }

    @Test func aQueryThatMatchesNothingFindsNothing() {
        #expect(SettingsSearch.search("щщщ", Self.catalog, .expert, translate).isEmpty)
    }

    @Test func theMatcherTakesTheCharactersInTheirOrderAndMarksWhereTheyMatched() throws {
        let match = try #require(FuzzyMatch.match("wall", "Walls : Wall loops"))

        #expect(match.matches.count == 4)
        // A run of characters scores above the 90 the search accepts.
        #expect(match.score > 90)

        #expect(FuzzyMatch.match("zzz", "Walls : Wall loops") == nil)
    }

    private func translate(_ texts: [OrcaText]) -> String {
        texts.map { text in Self.translations[text.msgid] ?? text.msgid }.joined()
    }

    private static let translations: [String: String] = [
        "Strength": "Прочность",
        "Walls": "Стенки",
        "Wall loops": "Периметры",
        "Quality": "Вид",
        "Layer height": "Высота слоя",
        "Seam": "Шов",
        "Seam position": "Положение шва",
    ]

    private static func option(_ key: String, _ page: String, _ group: String, _ label: String, _ mode: SettingsMode) -> SearchOption {
        SearchOption(
            kind: .print,
            key: key,
            id: key,
            page: [OrcaText(msgid: page)],
            group: [OrcaText(msgid: group)],
            label: [OrcaText(msgid: label)],
            mode: mode
        )
    }

    private static let catalog = [
        option("wall_loops", "Strength", "Walls", "Wall loops", .simple),
        option("layer_height", "Quality", "Layer height", "Layer height", .advanced),
        option("seam_position", "Quality", "Seam", "Seam position", .expert),
    ]
}
