// Port of :domain plate/TextStylesTest.kt of the Android version.

import CoreModel
@testable import Domain
import Testing

@Suite struct TextStylesTests {
    private let serif = TextFontFamily(
        name: "Noto Serif",
        faces: [
            FontFace(path: "/fonts/NotoSerif-Regular.ttf", index: 0, family: "Noto Serif", subfamily: "Regular", weight: 400, italic: false),
            FontFace(path: "/fonts/NotoSerif-Bold.ttf", index: 0, family: "Noto Serif", subfamily: "Bold", weight: 700, italic: false),
            FontFace(path: "/fonts/NotoSerif-Italic.ttf", index: 0, family: "Noto Serif", subfamily: "Italic", weight: 400, italic: true),
            FontFace(path: "/fonts/NotoSerif-SemiBold.ttf", index: 0, family: "Noto Serif", subfamily: "SemiBold", weight: 600, italic: false),
        ]
    )
    private let mono = TextFontFamily(
        name: "Droid Sans Mono",
        faces: [FontFace(path: "/fonts/DroidSansMono.ttf", index: 0, family: "Droid Sans Mono", subfamily: "Regular", weight: 400, italic: false)]
    )
    private var families: [TextFontFamily] { [mono, serif] }

    @Test func makeUniqueNameNumbersARepeatedNameAsOrcaSlicerDoes() {
        let styles = [TextStyle(name: "NORMAL", fontPath: ""), TextStyle(name: "NORMAL (2)", fontPath: "")]
        #expect(makeUniqueName(styles, "SMALL") == "SMALL")
        #expect(makeUniqueName(styles, "") == "Text style")
        #expect(makeUniqueName(styles, "NORMAL") == "NORMAL (3)")
        // find_last_of(" (") stops at the bracket and keeps the space before it.
        #expect(makeUniqueName(styles, "NORMAL (2)") == "NORMAL  (2)")
    }

    @Test func boldTakesTheFamilysBoldFaceOrElseBoldness() {
        let regular = TextStyle(name: "NORMAL", fontPath: "/fonts/NotoSerif-Regular.ttf")
        let bold = regular.toggledBold(families)
        // WxFontUtils::set_bold() asks for bold first, not the nearest heavier face.
        #expect(bold.fontPath == "/fonts/NotoSerif-Bold.ttf")
        #expect(bold.weight == "bold")
        #expect(bold.boldness == nil)
        let unbold = bold.toggledBold(families)
        #expect(unbold.fontPath == "/fonts/NotoSerif-Regular.ttf")
        // update_property() leaves the weight of a normal face as it was.
        #expect(unbold.weight == "bold")
        let mono = TextStyle(name: "MODERN", fontPath: "/fonts/DroidSansMono.ttf").toggledBold(families)
        #expect(mono.fontPath == "/fonts/DroidSansMono.ttf")
        #expect(mono.boldness == 20.0)
        #expect(mono.toggledBold(families).boldness == nil)
    }

    @Test func italicTakesTheFamilysItalicFaceOrElseSkew() {
        let italic = TextStyle(name: "NORMAL", fontPath: "/fonts/NotoSerif-Regular.ttf").toggledItalic(families)
        #expect(italic.fontPath == "/fonts/NotoSerif-Italic.ttf")
        #expect(italic.style == "italic")
        #expect(italic.toggledItalic(families).fontPath == "/fonts/NotoSerif-Regular.ttf")
        let skewed = TextStyle(name: "MODERN", fontPath: "/fonts/DroidSansMono.ttf").toggledItalic(families)
        #expect(skewed.skew == 0.2)
        #expect(skewed.toggledItalic(families).skew == nil)
    }

    @Test func aFontKeepsTheStylesSkewAndBoldness() throws {
        let style = TextStyle(name: "NORMAL", fontPath: "/fonts/DroidSansMono.ttf", boldness: 20.0, skew: 0.2)
        let serif = try #require(style.withFamily(self.serif))
        #expect(serif.fontPath == "/fonts/NotoSerif-Regular.ttf")
        #expect(serif.faceName == "Noto Serif")
        #expect(serif.skew == 0.2)
        #expect(serif.boldness == 20.0)
    }

    @Test func aStyleIsModifiedByAnythingButNearlyEqualSizes() {
        let stored = TextStyle(name: "NORMAL", fontPath: "/fonts/NotoSerif-Regular.ttf", sizeInMm: 9.0)
        #expect(stored.sameStyleAs(copy(stored) { $0.sizeInMm = 9.00001 }))
        #expect(stored.sameStyleAs(copy(stored) { $0.faceName = "Noto Serif" }))
        #expect(!stored.sameStyleAs(copy(stored) { $0.angle = 0.5 }))
        #expect(!stored.sameStyleAs(copy(stored) { $0.name = "SMALL" }))
    }

    /// Kotlin's `copy(…)`: the value with `change` made to it.
    private func copy<Value>(_ value: Value, _ change: (inout Value) -> Void) -> Value {
        var copy = value
        change(&copy)
        return copy
    }
}
