// iOS: the reader and writer of JSON that stand for kotlinx.serialization.json,
// whose behaviour the Android version's preferences rely on without a test of it.

@testable import Domain
import Foundation
import Testing

@Suite struct JsonTests {
    @Test func aStringIsWrittenWithTheEscapesOfNlohmannAndReadBack() throws {
        let text = "a\"b\\c/\u{8}\u{c}\n\r\t\u{1}\u{1f}\u{7f}é\u{1F600}"
        let written = JsonElement.string(text).text
        #expect(written == "\"a\\\"b\\\\c/\\b\\f\\n\\r\\t\\u0001\\u001f\u{7f}é\u{1F600}\"")
        #expect(JsonElement.parse(written) == .string(text))
        #expect(JsonElement.parse(#""\u0041\ud83d\ude00\/""#) == .string("A\u{1F600}/"))
    }

    @Test func aNumberKeepsItsTextAndTheOrderOfTheKeysStays() throws {
        let text = #"{"b":1.50,"a":[-0,1e2,null,true,{}],"c":{"z":"","y":[]}}"#
        #expect(try #require(JsonElement.parse(" \n" + text.replacingOccurrences(of: ",", with: " , ") + "\t")).text == text)
        #expect(SpeedDialPreferences.dump(try #require(JsonElement.parse(text))) == #"{"a":[-0,1e2,null,true,{}],"b":1.50,"c":{"y":[],"z":""}}"#)
    }

    @Test func aWholeNumberIsReadAsLongOrNullReadsIt() {
        #expect(JsonElement.parse("12")?.longOrNull == 12)
        #expect(JsonElement.parse("\"12\"")?.longOrNull == 12)
        #expect(JsonElement.parse("1e3")?.longOrNull == 1000)
        #expect(JsonElement.parse("1.5")?.longOrNull == nil)
        #expect(JsonElement.parse("9223372036854775808")?.longOrNull == nil)
        #expect(JsonElement.parse("4294967296")?.longOrNull == 4_294_967_296)
        #expect(JsonElement.parse("4294967296")?.intOrNull == nil)
        #expect(JsonElement.parse("null")?.longOrNull == nil)
    }

    @Test func aTextThatIsNoJsonIsNotRead() {
        for text in ["", "  ", "{", "[1,]", "{\"a\":1,}", "{\"a\" 1}", "{a:1}", "[1] x", "\"open", #""\x""#, "[1 2]", String(repeating: "[", count: 10_000)] {
            #expect(JsonElement.parse(text) == nil, "\(text.prefix(20))")
        }
    }
}
