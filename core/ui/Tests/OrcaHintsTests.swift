import Foundation
import Testing
@testable import CoreUI

@Suite struct OrcaHintsTests {
    @Test func theDailyTipsAreTheHintsOfOrcaSlicersHintsIniInItsOrderEachTextAMsgidOfTheCatalogue() throws {
        let hints = OrcaHints.parse(try String(contentsOf: upstream("resources/data/hints.ini"), encoding: .utf8))

        #expect(hints.count == 37)
        let first = try #require(hints.first)
        #expect(first.text == "Precise wall\nDid you know that turning on precise wall can improve precision and layer consistency?")
        #expect(first.documentationLink == "https://www.orcaslicer.com/wiki/quality_settings_precision#precise-wall")
        // unescape_string_cstyle() makes \" a quote.
        #expect(hints.contains { $0.text.contains("\"Place on face\"") })
    }

    @Test func aHintsMainTextEndsBeforeItsHypertext() {
        let hints = OrcaHints.parse("[hint:Link]\ntext = Head\\nBody <a>open</a> more\n[other]\ntext = skipped\n[hint:Broken]\ntext = Head\\n<a>one</a><a>two</a>\n")

        #expect(hints.count == 1)
        #expect(OrcaHints.mainText(hints[0].text) == "Head\nBody ")
    }
}
