import Foundation
import Testing
@testable import CoreUI

@Suite struct OrcaWebTextsTests {
    @Test func theHomePagesTextsComeFromOrcaSlicersTextJsInThePagesLanguage() throws {
        let texts = OrcaWebTexts.parse(try String(contentsOf: upstream("resources/web/data/text.js"), encoding: .utf8))
        let russian = webLanguageCode(orcaLanguages.first { $0.catalog == "ru" }!)
        #expect(russian == "ru_RU")
        #expect(texts.text(russian, "t31", "new project") == "Новый проект")
        #expect(texts.text(russian, "t35", "recent open") == "Недавно открытые")
        // English has no region of its own, and Catalan none Prusa Research keeps: both read LangText.en.
        #expect(texts.text(webLanguageCode(orcaLanguages.first { $0.catalog == "en" }!), "t12", "Clear all") == "Clear all")
        #expect(webLanguageCode(orcaLanguages.first { $0.catalog == "ca" }!) == "en_US")
        // Ukrainian has a code, but no texts in the file: English ones.
        #expect(texts.text(webLanguageCode(orcaLanguages.first { $0.catalog == "uk" }!), "t88", "clear") == "Remove")
        // A text no language has is the page's own.
        #expect(texts.text(russian, "missing", "own") == "own")
    }
}
