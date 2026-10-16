// iOS: the part of kotlinx.serialization.json the hosts read and write their
// JSON with, with kotlinx's behaviour: an object keeps the order of its keys,
// a primitive keeps its text as it came ("1.50" stays "1.50"), the string "8"
// reads as the number 8 and "true" as true, JsonNull is a primitive whose
// content is "null", a bare word ("ok") parses as a primitive as kotlinx's
// tree reader takes it, and toString() writes kotlinx's compact form.

import Foundation

/// kotlinx's SerializationException (JsonDecodingException): text that is not JSON.
struct SerializationException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// JsonElement: an object, an array or a primitive.
class JsonElement: @unchecked Sendable, CustomStringConvertible {
    fileprivate init() {}

    /// kotlinx's toString(): the element's JSON, without whitespace.
    func toString() -> String { "" }

    var description: String { toString() }
}

/// JsonObject: the entries of an object, in their order.
final class JsonObject: JsonElement, @unchecked Sendable {
    let entries: [(key: String, value: JsonElement)]
    private let positions: [String: Int]

    /// A key given twice keeps its last value at its first position, as a LinkedHashMap does.
    init(_ pairs: [(String, JsonElement)]) {
        var entries: [(key: String, value: JsonElement)] = []
        var positions: [String: Int] = [:]
        for (key, value) in pairs {
            if let position = positions[key] {
                entries[position].value = value
            } else {
                positions[key] = entries.count
                entries.append((key, value))
            }
        }
        self.entries = entries
        self.positions = positions
        super.init()
    }

    subscript(key: String) -> JsonElement? { positions[key].map { entries[$0].value } }

    func containsKey(_ key: String) -> Bool { positions[key] != nil }

    var isEmpty: Bool { entries.isEmpty }

    /// Map.getValue(): the value of [key]; a failure (NoSuchElementException) without one.
    func getValue(_ key: String) throws -> JsonElement {
        guard let value = self[key] else { throw IllegalArgumentException("Key \(key) is missing in the map.") }
        return value
    }

    override func toString() -> String {
        "{" + entries.map { printQuoted($0.key) + ":" + $0.value.toString() }.joined(separator: ",") + "}"
    }
}

/// JsonArray: the elements of an array.
final class JsonArray: JsonElement, RandomAccessCollection, @unchecked Sendable {
    let content: [JsonElement]

    init(_ content: [JsonElement]) {
        self.content = content
        super.init()
    }

    var startIndex: Int { content.startIndex }
    var endIndex: Int { content.endIndex }
    subscript(position: Int) -> JsonElement { content[position] }

    override func toString() -> String {
        "[" + content.map { $0.toString() }.joined(separator: ",") + "]"
    }
}

/// JsonPrimitive: a string ([isString]) or a literal — a number, a boolean, a bare word — by its text.
class JsonPrimitive: JsonElement, @unchecked Sendable {
    let content: String
    let isString: Bool

    init(content: String, isString: Bool) {
        self.content = content
        self.isString = isString
        super.init()
    }

    convenience init(_ value: String) { self.init(content: value, isString: true) }

    convenience init(_ value: Int) { self.init(content: String(value), isString: false) }

    convenience init(_ value: Int64) { self.init(content: String(value), isString: false) }

    convenience init(_ value: Bool) { self.init(content: value ? "true" : "false", isString: false) }

    override func toString() -> String { isString ? printQuoted(content) : content }
}

/// JsonNull: the primitive null.
final class JsonNull: JsonPrimitive, @unchecked Sendable {
    static let instance = JsonNull()

    private init() {
        super.init(content: "null", isString: false)
    }
}

extension JsonElement {
    /// kotlinx's jsonObject: the element as an object; IllegalArgumentException for another one.
    var jsonObject: JsonObject {
        get throws {
            guard let object = self as? JsonObject else { throw IllegalArgumentException("Element \(kind) is not a JsonObject") }
            return object
        }
    }

    var jsonArray: JsonArray {
        get throws {
            guard let array = self as? JsonArray else { throw IllegalArgumentException("Element \(kind) is not a JsonArray") }
            return array
        }
    }

    var jsonPrimitive: JsonPrimitive {
        get throws {
            guard let primitive = self as? JsonPrimitive else { throw IllegalArgumentException("Element \(kind) is not a JsonPrimitive") }
            return primitive
        }
    }

    private var kind: String { String(describing: type(of: self)) }
}

extension JsonPrimitive {
    /// contentOrNull: the text, nil for JsonNull.
    var contentOrNull: String? { self is JsonNull ? nil : content }

    /// longOrNull: the text as a whole number (of a string too), nil when it is none.
    var longOrNull: Int64? { parseLong(content) }

    /// intOrNull: longOrNull within Int's 32 bits.
    var intOrNull: Int? {
        guard let value = longOrNull, value >= Int64(Int32.min), value <= Int64(Int32.max) else { return nil }
        return Int(value)
    }

    /// int: intOrNull, a NumberFormatException when it is none.
    var int: Int {
        get throws {
            guard let value = intOrNull else { throw IllegalArgumentException("\(content) is not an Int") }
            return value
        }
    }

    /// booleanOrNull: Kotlin's toBooleanStrictOrNull() of the text, "true" or "false".
    var booleanOrNull: Bool? {
        switch content {
        case "true": true
        case "false": false
        default: nil
        }
    }
}

/// consumeNumericLiteralFully(): an optional minus, digits, and an exponent
/// that keeps the number whole.
private func parseLong(_ text: String) -> Int64? {
    let units = Array(text.utf8)
    var index = 0
    var negative = false
    if index < units.count && units[index] == UInt8(ascii: "-") {
        negative = true
        index += 1
    }
    var value: Int64 = 0
    var digits = 0
    while index < units.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(units[index]) {
        let (multiplied, overflow) = value.multipliedReportingOverflow(by: 10)
        let (added, carry) = multiplied.addingReportingOverflow(Int64(units[index] - UInt8(ascii: "0")))
        if overflow || carry { return nil }
        value = added
        digits += 1
        index += 1
    }
    if digits == 0 { return nil }
    if index < units.count && (units[index] == UInt8(ascii: "e") || units[index] == UInt8(ascii: "E")) {
        index += 1
        if index < units.count && units[index] == UInt8(ascii: "+") { index += 1 }
        var exponent = 0
        var exponentDigits = 0
        while index < units.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(units[index]), exponent < 19 {
            exponent = exponent * 10 + Int(units[index] - UInt8(ascii: "0"))
            exponentDigits += 1
            index += 1
        }
        if exponentDigits == 0 { return nil }
        for _ in 0..<exponent {
            let (multiplied, overflow) = value.multipliedReportingOverflow(by: 10)
            if overflow { return nil }
            value = multiplied
        }
    }
    if index != units.count { return nil }
    return negative ? -value : value
}

/// printQuoted(): a string as kotlinx writes it, with its quotes, `"` and `\`
/// escaped, and every control character as \n, \t … or \u00XX.
private func printQuoted(_ value: String) -> String {
    var printed = "\""
    for scalar in value.unicodeScalars {
        switch scalar {
        case "\"": printed += "\\\""
        case "\\": printed += "\\\\"
        case "\t": printed += "\\t"
        case "\u{08}": printed += "\\b"
        case "\n": printed += "\\n"
        case "\r": printed += "\\r"
        case "\u{0C}": printed += "\\f"
        default:
            if scalar.value < 0x20 {
                printed += String(format: "\\u%04x", scalar.value)
            } else {
                printed.unicodeScalars.append(scalar)
            }
        }
    }
    return printed + "\""
}

/// Json, the default instance: Json.parseToJsonElement().
enum Json {
    /// The element [string] holds, which must be the whole of it; a SerializationException otherwise.
    static func parseToJsonElement(_ string: String) throws -> JsonElement {
        var reader = JsonTreeReader(Array(string.utf16))
        let element = try reader.read()
        try reader.expectEof()
        return element
    }
}

/// JsonTreeReader over the text's UTF-16 units, as kotlinx reads a String.
private struct JsonTreeReader {
    private let source: [UInt16]
    private var position = 0

    init(_ source: [UInt16]) {
        self.source = source
    }

    /// The classes of charToTokenClass().
    private enum Token {
        case other, string, escape, whitespace, comma, colon, beginObject, endObject, beginList, endList, invalid
    }

    private func token(_ unit: UInt16) -> Token {
        switch unit {
        case 0x09, 0x0A, 0x0D, 0x20: .whitespace
        case ascii(","): .comma
        case ascii(":"): .colon
        case ascii("{"): .beginObject
        case ascii("}"): .endObject
        case ascii("["): .beginList
        case ascii("]"): .endList
        case ascii("\""): .string
        case ascii("\\"): .escape
        case 0..<0x20: .invalid
        default: .other
        }
    }

    private mutating func skipWhitespace() {
        while position < source.count && token(source[position]) == .whitespace { position += 1 }
    }

    private func fail(_ message: String) -> SerializationException {
        SerializationException("Unexpected JSON token at offset \(position): \(message)")
    }

    mutating func read() throws -> JsonElement {
        skipWhitespace()
        guard position < source.count else { throw fail("Expected start of the element, but had 'EOF' instead") }
        switch token(source[position]) {
        case .string: return JsonPrimitive(content: try consumeString(), isString: true)
        case .other:
            // readValue(isString = false): a bare word, which "null" makes JsonNull.
            let literal = consumeLiteral()
            return literal == "null" ? JsonNull.instance : JsonPrimitive(content: literal, isString: false)
        case .beginObject: return try readObject()
        case .beginList: return try readArray()
        default: throw fail("Cannot read Json element because of unexpected token")
        }
    }

    mutating func expectEof() throws {
        skipWhitespace()
        if position != source.count { throw fail("Expected EOF after parsing, but had more content") }
    }

    private mutating func readObject() throws -> JsonObject {
        position += 1
        var pairs: [(String, JsonElement)] = []
        skipWhitespace()
        if position < source.count && token(source[position]) == .endObject {
            position += 1
            return JsonObject(pairs)
        }
        while true {
            skipWhitespace()
            guard position < source.count, token(source[position]) == .string else { throw fail("Expected quotation mark '\"'") }
            let key = try consumeString()
            skipWhitespace()
            guard position < source.count, token(source[position]) == .colon else { throw fail("Expected ':'") }
            position += 1
            pairs.append((key, try read()))
            skipWhitespace()
            guard position < source.count else { throw fail("Expected end of the object or comma") }
            switch token(source[position]) {
            case .comma:
                position += 1
                skipWhitespace()
                if position < source.count && token(source[position]) == .endObject { throw fail("Trailing comma before the end of JSON object") }
            case .endObject:
                position += 1
                return JsonObject(pairs)
            default: throw fail("Expected end of the object or comma")
            }
        }
    }

    private mutating func readArray() throws -> JsonArray {
        position += 1
        var elements: [JsonElement] = []
        skipWhitespace()
        if position < source.count && token(source[position]) == .endList {
            position += 1
            return JsonArray(elements)
        }
        while true {
            elements.append(try read())
            skipWhitespace()
            guard position < source.count else { throw fail("Expected end of the array or comma") }
            switch token(source[position]) {
            case .comma:
                position += 1
                skipWhitespace()
                if position < source.count && token(source[position]) == .endList { throw fail("Trailing comma before the end of JSON array") }
            case .endList:
                position += 1
                return JsonArray(elements)
            default: throw fail("Expected end of the array or comma")
            }
        }
    }

    /// consumeStringLenient(): the run of characters a bare word is.
    private mutating func consumeLiteral() -> String {
        let start = position
        while position < source.count && token(source[position]) == .other { position += 1 }
        return String(decoding: source[start..<position], as: UTF16.self)
    }

    /// consumeString(): a quoted string, its escapes resolved.
    private mutating func consumeString() throws -> String {
        position += 1
        var units: [UInt16] = []
        while true {
            guard position < source.count else { throw fail("Expected quotation mark '\"', but had 'EOF' instead") }
            let unit = source[position]
            position += 1
            if unit == ascii("\"") { break }
            if unit != ascii("\\") {
                units.append(unit)
                continue
            }
            guard position < source.count else { throw fail("Expected escape sequence to continue, got EOF") }
            let escaped = source[position]
            position += 1
            switch escaped {
            case ascii("\""), ascii("\\"), ascii("/"): units.append(escaped)
            case ascii("b"): units.append(0x08)
            case ascii("f"): units.append(0x0C)
            case ascii("n"): units.append(0x0A)
            case ascii("r"): units.append(0x0D)
            case ascii("t"): units.append(0x09)
            case ascii("u"):
                guard position + 4 <= source.count,
                      let value = UInt16(String(decoding: source[position..<(position + 4)], as: UTF16.self), radix: 16) else {
                    throw fail("Invalid toHexChar char")
                }
                units.append(value)
                position += 4
            default: throw fail("Invalid escaped char")
            }
        }
        return String(decoding: units, as: UTF16.self)
    }
}

/// JsonObjectBuilder of buildJsonObject { }: the entries in the order they are put.
final class JsonObjectBuilder {
    private var pairs: [(String, JsonElement)] = []

    func put(_ key: String, _ element: JsonElement) { pairs.append((key, element)) }

    /// put(key, String?): a string, JsonNull for none.
    func put(_ key: String, _ value: String?) { put(key, value.map { JsonPrimitive($0) } ?? JsonNull.instance) }

    func put(_ key: String, _ value: Int) { put(key, JsonPrimitive(value)) }

    func put(_ key: String, _ value: Int64) { put(key, JsonPrimitive(value)) }

    func put(_ key: String, _ value: Bool) { put(key, JsonPrimitive(value)) }

    func putJsonObject(_ key: String, _ build: (JsonObjectBuilder) throws -> Void) rethrows {
        put(key, try buildJsonObject(build))
    }

    func putJsonArray(_ key: String, _ build: (JsonArrayBuilder) throws -> Void) rethrows {
        put(key, try buildJsonArray(build))
    }

    fileprivate func build() -> JsonObject { JsonObject(pairs) }
}

/// JsonArrayBuilder of buildJsonArray { }.
final class JsonArrayBuilder {
    private var elements: [JsonElement] = []

    func add(_ element: JsonElement) { elements.append(element) }

    func addJsonObject(_ build: (JsonObjectBuilder) throws -> Void) rethrows { add(try buildJsonObject(build)) }

    fileprivate func build() -> JsonArray { JsonArray(elements) }
}

func buildJsonObject(_ build: (JsonObjectBuilder) throws -> Void) rethrows -> JsonObject {
    let builder = JsonObjectBuilder()
    try build(builder)
    return builder.build()
}

func buildJsonArray(_ build: (JsonArrayBuilder) throws -> Void) rethrows -> JsonArray {
    let builder = JsonArrayBuilder()
    try build(builder)
    return builder.build()
}

/// The UTF-16 unit of an ASCII character.
private func ascii(_ character: Unicode.Scalar) -> UInt16 { UInt16(character.value) }
