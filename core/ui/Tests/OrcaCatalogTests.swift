import CoreModel
import Foundation
import Testing
@testable import CoreUI

@Suite struct OrcaCatalogTests {
    private let catalog = OrcaCatalog.parse(
        """
        # Translation header
        msgid ""
        msgstr ""
        "Language: ru_RU\\n"
        "Plural-Forms: nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && "
        "n%10<=4 && (n%100<12 || n%100>14) ? 1 : 2);\\n"

        msgid "Layer height"
        msgstr "Высота слоя"

        msgctxt "PresetName"
        msgid "Copy"
        msgstr "Копировать"

        msgid "Copy"
        msgstr "Копия"

        #, c-format, boost-format
        msgid "%1$d error repaired"
        msgid_plural "%1$d errors repaired"
        msgstr[0] "Исправлена %1$d ошибка"
        msgstr[1] "Исправлено %1$d ошибки"
        msgstr[2] "Исправлено %1$d ошибок"

        #, fuzzy
        #| msgid "Old text"
        msgid "Fuzzy text"
        msgstr "Неточный перевод"

        msgid "Untranslated"
        msgstr ""

        msgid ""
        "Too small layer height.\\n"
        "Reset to 0.2."
        msgstr ""
        "Слишком маленькая высота слоя.\\n"
        "Сброс до 0.2."

        #, c-format, boost-format
        msgid "%s can't be a percentage"
        msgstr "%s не может быть в процентах"

        #, boost-format
        msgid "Preset \\"%1%\\" already exists."
        msgstr "Профиль «%1%» уже существует."

        msgid "Quote \\"inside\\" and a backslash \\\\"
        msgstr "Кавычки «внутри» и обратная косая черта \\\\"
        """
    )

    @Test func msgidsAreTranslatedWithTheirContextWhenTheyHaveOne() {
        #expect(catalog.translate("Layer height") == "Высота слоя")
        #expect(catalog.translate("Copy", context: "PresetName") == "Копировать")
        #expect(catalog.translate("Copy") == "Копия")
        #expect(catalog.translate("Too small layer height.\nReset to 0.2.") == "Слишком маленькая высота слоя.\nСброс до 0.2.")
        #expect(catalog.translate("Quote \"inside\" and a backslash \\") == "Кавычки «внутри» и обратная косая черта \\")
    }

    @Test func fuzzyUntranslatedAndUnknownMsgidsStayAsTheyAreAsMsgfmtCompilesTheCatalogue() {
        #expect(catalog.translate("Fuzzy text") == "Fuzzy text")
        #expect(catalog.translate("Untranslated") == "Untranslated")
        #expect(catalog.translate("Unknown") == "Unknown")
        #expect(catalog.translate("") == "")
    }

    @Test func pluralFormsFollowTheCataloguesPluralForms() {
        let forms = [1, 2, 5, 11, 21, 22, 112].map { (count: Int64) in
            catalog.format(OrcaText(msgid: "%1$d error repaired", args: ["\(count)"], msgidPlural: "%1$d errors repaired", count: count))
        }

        #expect(forms == [
            "Исправлена 1 ошибка",
            "Исправлено 2 ошибки",
            "Исправлено 5 ошибок",
            "Исправлено 11 ошибок",
            "Исправлена 21 ошибка",
            "Исправлено 22 ошибки",
            "Исправлено 112 ошибок",
        ])
        #expect(OrcaCatalog.empty.translatePlural("error", "errors", 3) == "errors")
    }

    @Test func placeholdersTakeTheArgumentsTranslatedWhenTheTextAsks() {
        #expect(catalog.format(OrcaText(msgid: "%s can't be a percentage", args: ["Layer height"], translateArgs: true)) == "Высота слоя не может быть в процентах")
        #expect(catalog.format(OrcaText(msgid: "Preset \"%1%\" already exists.", args: ["Layer height"])) == "Профиль «Layer height» уже существует.")
        #expect(
            catalog.format(OrcaText(msgid: "Is it %s%% or %s %s?\nYES for %s%%, \nNO for %s %s.", args: ["150", "150", "mm/s", "150", "150", "mm/s"]))
                == "Is it 150% or 150 mm/s?\nYES for 150%, \nNO for 150 mm/s."
        )
        #expect(OrcaCatalog.fill("Reset to %0.3f.", ["0.300"]) == "Reset to 0.300.")
        #expect(OrcaCatalog.fill("%2$s %1$s", ["a", "b"]) == "b a")
        // Without arguments a text is shown as it is.
        #expect(catalog.format(OrcaText(msgid: "Reset to 50% of skin depth.")) == "Reset to 50% of skin depth.")
    }

    @Test func messagePartsAreJoined() {
        #expect(
            catalog.format([OrcaText(msgid: "Layer height"), OrcaText(msgid: "\n\n"), OrcaText(msgid: "Copy", context: "PresetName")])
                == "Высота слоя\n\nКопировать"
        )
    }

    @Test func orcaSlicersRussianCatalogueTranslatesTheProcessSettings() throws {
        let russian = OrcaCatalog.parse(try String(contentsOf: upstream("localization/i18n/ru/OrcaSlicer_ru.po"), encoding: .utf8))

        #expect(russian.translate("Layer height") == "Высота слоя")
        #expect(russian.translate("Copy", context: "PresetName") == "Копировать")
        #expect(russian.translate("mm") == "мм")
    }
}

/// A file of the pinned OrcaSlicer, found from this file up to the checkout.
func upstream(_ path: String) -> URL {
    var repository = URL(filePath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: repository.appending(path: "upstream/orca.lock.json").path(percentEncoded: false)) {
        repository.deleteLastPathComponent()
    }
    return repository.appending(path: "upstream/OrcaSlicer/\(path)")
}
