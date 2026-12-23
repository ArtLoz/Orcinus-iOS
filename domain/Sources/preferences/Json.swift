// iOS: what the Android version takes of kotlinx.serialization.json for the
// values OrcaSlicer.conf keeps as JSON. Foundation's JSONSerialization
// neither keeps a number as it is written nor writes a string as nlohmann::json
// and kotlinx write it.

import CoreModel

/// JsonElement: JSON as it is written, a number, a boolean and null by their text.
enum JsonElement: Hashable, Sendable {
    /// JsonObject, its keys in their order.
    case object(LinkedHashMap<String, JsonElement>)
    /// JsonArray
    case array([JsonElement])
    /// JsonPrimitive of a string (isString).
    case string(String)
    /// JsonPrimitive of anything else, null too (JsonNull).
    case literal(String)

    /// JsonPrimitive(value) of a number.
    static func number(_ value: some BinaryInteger) -> JsonElement { .literal(String(value)) }

    /// `as? JsonObject`
    var object: LinkedHashMap<String, JsonElement>? { if case .object(let members) = self { members } else { nil } }

    /// `as? JsonArray`
    var array: [JsonElement]? { if case .array(let elements) = self { elements } else { nil } }

    /// `(this as? JsonPrimitive)?.takeIf { it.isString }?.content`
    var string: String? { if case .string(let content) = self { content } else { nil } }

    /// JsonPrimitive.content; null for an object or an array.
    private var content: String? {
        switch self {
        case .object, .array: nil
        case .string(let content), .literal(let content): content
        }
    }

    /// `(this as? JsonPrimitive)?.booleanOrNull`: true or false in any case, quoted too.
    var booleanOrNull: Bool? {
        switch content?.lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    /// `(this as? JsonPrimitive)?.longOrNull`: a whole number, quoted too.
    var longOrNull: Int64? { content.flatMap(Self.parseLong) }

    /// `(this as? JsonPrimitive)?.intOrNull`: [longOrNull] within Kotlin's Int.
    var intOrNull: Int? { longOrNull.flatMap { Int32(exactly: $0) }.map { Int($0) } }

    /// AbstractJsonLexer.consumeNumericLiteral(): digits after an optional sign, with an exponent when the value stays whole.
    private static func parseLong(_ content: String) -> Int64? {
        let trimmed = content.drop { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" }
        if let value = trimmed.first == "+" ? nil : Int64(trimmed) { return value }
        guard let match = trimmed.wholeMatch(of: #/(-?[0-9]+)[eE]([+\-]?)([0-9]*)/#), let accumulator = Int64(match.1) else { return nil }
        guard let exponent = match.3.isEmpty ? 0 : Int(match.3) else { return nil }
        // calculateExponent()
        var factor = 1.0
        for _ in 0..<min(exponent, 400) { factor *= 10.0 }
        return Int64(exactly: match.2 == "-" ? Double(accumulator) / factor : Double(accumulator) * factor)
    }

    /// JsonElement.toString(): no spaces, the keys in their order.
    var text: String {
        switch self {
        case .object(let members): "{" + members.map { Self.printQuoted($0.key) + ":" + $0.value.text }.joined(separator: ",") + "}"
        case .array(let elements): "[" + elements.map(\.text).joined(separator: ",") + "]"
        case .string(let content): Self.printQuoted(content)
        case .literal(let content): content
        }
    }

    /// StringBuilder.printQuoted(): the quote, the backslash and the control characters escaped, as nlohmann::json::dump() does.
    static func printQuoted(_ value: String) -> String {
        var quoted = "\"".unicodeScalars
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": quoted.append(contentsOf: "\\\"".unicodeScalars)
            case "\\": quoted.append(contentsOf: "\\\\".unicodeScalars)
            case "\t": quoted.append(contentsOf: "\\t".unicodeScalars)
            case "\u{8}": quoted.append(contentsOf: "\\b".unicodeScalars)
            case "\n": quoted.append(contentsOf: "\\n".unicodeScalars)
            case "\r": quoted.append(contentsOf: "\\r".unicodeScalars)
            case "\u{c}": quoted.append(contentsOf: "\\f".unicodeScalars)
            case "\0"..."\u{1f}":
                let digits = String(scalar.value, radix: 16)
                quoted.append(contentsOf: "\\u\(String(repeating: "0", count: 4 - digits.count))\(digits)".unicodeScalars)
            default: quoted.append(scalar)
            }
        }
        quoted.append("\"")
        return String(quoted)
    }

    /// `runCatching { Json.parseToJsonElement(text) }.getOrNull()`: null for a text that is no JSON.
    static func parse(_ text: String) -> JsonElement? {
        var reader = JsonTreeReader(text)
        guard let element = try? reader.read(), (try? reader.expectEof()) != nil else { return nil }
        return element
    }
}

/// JsonTreeReader over a StringJsonLexer, with Json's default configuration:
/// an unquoted word is taken for a literal, and no comma may trail.
private struct JsonTreeReader {
    private let source: [UInt16]
    private var position = 0
    private var depth = 0

    init(_ text: String) {
        source = Array(text.utf16)
    }

    private struct Malformed: Error {}

    private enum Token {
        case comma, colon, beginObject, endObject, beginList, endList, string, other, invalid, eof
    }

    /// charToTokenClass() of a character that is no whitespace.
    private static func token(_ unit: UInt16) -> Token {
        switch unit {
        case UInt16(ascii: ","): .comma
        case UInt16(ascii: ":"): .colon
        case UInt16(ascii: "{"): .beginObject
        case UInt16(ascii: "}"): .endObject
        case UInt16(ascii: "["): .beginList
        case UInt16(ascii: "]"): .endList
        case UInt16(ascii: "\""): .string
        case UInt16(ascii: "\\"), 0...0x20: .invalid
        default: .other
        }
    }

    private mutating func skipWhitespaces() {
        while position < source.count, [0x20, 0x0A, 0x0D, 0x09].contains(source[position]) { position += 1 }
    }

    private mutating func peekNextToken() -> Token {
        skipWhitespaces()
        return position < source.count ? Self.token(source[position]) : .eof
    }

    private mutating func consumeNextToken() -> Token {
        let token = peekNextToken()
        if token != .eof { position += 1 }
        return token
    }

    private mutating func consumeNextToken(_ expected: Token) throws {
        if consumeNextToken() != expected { throw Malformed() }
    }

    mutating func expectEof() throws { try consumeNextToken(.eof) }

    mutating func read() throws -> JsonElement {
        switch peekNextToken() {
        case .string: return .string(try consumeString())
        case .other: return .literal(consumeStringLenient())
        case .beginObject, .beginList:
            // Kotlin reads on without the stack, or fails when it overflows; no value OrcaSlicer keeps is this deep.
            if depth == Self.maxDepth { throw Malformed() }
            depth += 1
            defer { depth -= 1 }
            return if peekNextToken() == .beginObject { try readObject() } else { try readArray() }
        default: throw Malformed()
        }
    }

    private mutating func readObject() throws -> JsonElement {
        try consumeNextToken(.beginObject)
        var result = LinkedHashMap<String, JsonElement>()
        if peekNextToken() == .endObject {
            position += 1
            return .object(result)
        }
        while true {
            let key = try consumeString()
            try consumeNextToken(.colon)
            result[key] = try read()
            switch consumeNextToken() {
            case .comma: continue
            case .endObject: return .object(result)
            default: throw Malformed()
            }
        }
    }

    private mutating func readArray() throws -> JsonElement {
        try consumeNextToken(.beginList)
        var result: [JsonElement] = []
        if peekNextToken() == .endList {
            position += 1
            return .array(result)
        }
        while true {
            result.append(try read())
            switch consumeNextToken() {
            case .comma: continue
            case .endList: return .array(result)
            default: throw Malformed()
            }
        }
    }

    /// A quoted string with its escapes read; its characters are taken as they are, control characters too.
    private mutating func consumeString() throws -> String {
        try consumeNextToken(.string)
        var units: [UInt16] = []
        while position < source.count {
            let unit = source[position]
            position += 1
            switch unit {
            case UInt16(ascii: "\""):
                return String(decoding: units, as: UTF16.self)
            case UInt16(ascii: "\\"):
                units.append(try consumeEscape())
            default:
                units.append(unit)
            }
        }
        throw Malformed()
    }

    private mutating func consumeEscape() throws -> UInt16 {
        guard position < source.count else { throw Malformed() }
        let unit = source[position]
        position += 1
        switch unit {
        case UInt16(ascii: "\""), UInt16(ascii: "\\"), UInt16(ascii: "/"): return unit
        case UInt16(ascii: "b"): return 0x08
        case UInt16(ascii: "f"): return 0x0C
        case UInt16(ascii: "n"): return 0x0A
        case UInt16(ascii: "r"): return 0x0D
        case UInt16(ascii: "t"): return 0x09
        case UInt16(ascii: "u"):
            guard position + 4 < source.count else { throw Malformed() }
            var value: UInt16 = 0
            for digit in source[position..<position + 4] {
                guard digit < 0x80, let hex = Character(Unicode.Scalar(UInt8(digit))).hexDigitValue else { throw Malformed() }
                value = value << 4 | UInt16(hex)
            }
            position += 4
            return value
        default: throw Malformed()
        }
    }

    /// An unquoted word, up to a delimiter, a whitespace or the end.
    private mutating func consumeStringLenient() -> String {
        let start = position
        while position < source.count, Self.token(source[position]) == .other { position += 1 }
        return String(decoding: source[start..<position], as: UTF16.self)
    }

    private static let maxDepth = 200
}

private extension UInt16 {
    init(ascii scalar: Unicode.Scalar) { self = UInt16(UInt8(ascii: scalar)) }
}
