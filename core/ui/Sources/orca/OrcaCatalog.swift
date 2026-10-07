import CoreModel
import Foundation

/// OrcaSlicer's translations for one language, read from its gettext catalogue
/// (localization/i18n/<language>/OrcaSlicer_<language>.po) as msgfmt compiles it
/// for the desktop app: fuzzy and untranslated entries are left out, so their
/// msgids show, as they do in OrcaSlicer.
public final class OrcaCatalog: Sendable {
    private let messages: [String: [String]]
    private let pluralIndex: @Sendable (Int64) -> Int

    private init(messages: [String: [String]], pluralIndex: @escaping @Sendable (Int64) -> Int) {
        self.messages = messages
        self.pluralIndex = pluralIndex
    }

    /// _(): the translation of `msgid`, with `context` when it has one.
    public func translate(_ msgid: String, context: String = "") -> String {
        if msgid.isEmpty { return msgid }
        return messages[Self.key(context, msgid)]?.first ?? msgid
    }

    /// _L_PLURAL(): the form of `msgid` for `count`; `msgidPlural` when untranslated and count is not 1.
    public func translatePlural(_ msgid: String, _ msgidPlural: String, _ count: Int64, context: String = "") -> String {
        let forms = messages[Self.key(context, msgid)]
        if let form = forms?.getOrNull(pluralIndex(count)), !form.isEmpty {
            return form
        }
        return count == 1 ? msgid : msgidPlural
    }

    /// The text as OrcaSlicer shows it: translated, with its placeholders filled.
    public func format(_ text: OrcaText) -> String {
        let translated = text.msgidPlural.isEmpty
            ? translate(text.msgid, context: text.context)
            : translatePlural(text.msgid, text.msgidPlural, text.count, context: text.context)
        if text.args.isEmpty { return translated }
        return Self.fill(translated, text.translateArgs ? text.args.map { translate($0) } : text.args)
    }

    /// Texts shown one after another, as OrcaSlicer concatenates the parts of a message.
    public func format(_ texts: [OrcaText]) -> String {
        texts.map { format($0) }.joined()
    }

    /// No translations: every text shows its msgid.
    public static let empty = OrcaCatalog(messages: [:]) { $0 == 1 ? 0 : 1 }

    /// Reads the entries of a .po file.
    public static func parse(_ po: String) -> OrcaCatalog {
        var messages: [String: [String]] = [:]
        var pluralIndex: @Sendable (Int64) -> Int = { $0 == 1 ? 0 : 1 }
        for entry in entries(po) {
            if entry.msgid.isEmpty && entry.context.isEmpty {
                // The header: Plural-Forms tells the form for a count.
                let header = entry.msgstr.first ?? ""
                if let expression = firstMatch(pluralForms, in: header, group: 1) {
                    pluralIndex = PluralExpression.parse(expression)
                }
                continue
            }
            if entry.fuzzy || entry.msgstr.allSatisfy(\.isEmpty) { continue }
            messages[key(entry.context, entry.msgid)] = entry.msgstr
        }
        return OrcaCatalog(messages: messages, pluralIndex: pluralIndex)
    }

    /// gettext's key of a message with a context: the context, EOT, the msgid.
    private static func key(_ context: String, _ msgid: String) -> String {
        context.isEmpty ? msgid : "\(context)\u{4}\(msgid)"
    }

    private final class Entry {
        var fuzzy = false
        var context = ""
        var msgid = ""
        var msgstr: [String] = []
    }

    private static func entries(_ po: String) -> [Entry] {
        var entries: [Entry] = []
        var entry = Entry()
        // Where the continuation lines of a string go.
        var append: ((String) -> Void)?
        func finish() {
            if append != nil { entries.append(entry) }
            entry = Entry()
            append = nil
        }
        for rawLine in po.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty {
                finish()
            } else if line.hasPrefix("#~") {
                continue
            } else if line.hasPrefix("#,") {
                if append != nil { finish() }
                if line.dropFirst(2).split(separator: ",", omittingEmptySubsequences: false)
                    .contains(where: { $0.trimmingCharacters(in: .whitespaces) == "fuzzy" }) {
                    entry.fuzzy = true
                }
            } else if line.hasPrefix("#") {
                if append != nil { finish() }
            } else if line.hasPrefix("msgctxt ") {
                if append != nil { finish() }
                entry.context = unquote(String(line.dropFirst("msgctxt ".count)))
                append = { entry.context += $0 }
                // An entry starts with its context; the msgid follows.
            } else if line.hasPrefix("msgid ") {
                if (append != nil && !entry.msgid.isEmpty) || !entry.msgstr.isEmpty { finish() }
                entry.msgid = unquote(String(line.dropFirst("msgid ".count)))
                append = { entry.msgid += $0 }
            } else if line.hasPrefix("msgid_plural ") {
                append = { _ in }
            } else if line.hasPrefix("msgstr[") {
                let current = entry.msgstr.count
                let after = line.range(of: "] ").map { String(line[$0.upperBound...]) } ?? line
                entry.msgstr.append(unquote(after))
                append = { entry.msgstr[current] += $0 }
            } else if line.hasPrefix("msgstr ") {
                let current = entry.msgstr.count
                entry.msgstr.append(unquote(String(line.dropFirst("msgstr ".count))))
                append = { entry.msgstr[current] += $0 }
            } else if line.hasPrefix("\"") {
                append?(unquote(line))
            }
        }
        finish()
        return entries
    }

    /// A C string literal's content.
    private static func unquote(_ literal: String) -> String {
        var text = literal.trimmingCharacters(in: .whitespacesAndNewlines)
        // Kotlin's removeSurrounding: both quotes, or none removed.
        if text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") {
            text = String(text.dropFirst().dropLast())
        }
        if !text.contains("\\") { return text }
        var result = ""
        var characters = text.makeIterator()
        while let character = characters.next() {
            guard character == "\\", let escaped = characters.next() else {
                result.append(character)
                continue
            }
            switch escaped {
            case "n": result.append("\n")
            case "t": result.append("\t")
            case "r": result.append("\r")
            default: result.append(escaped)
            }
        }
        return result
    }

    private static let pluralForms = try! NSRegularExpression(pattern: #"Plural-Forms:.*?plural\s*=\s*([^;\n]+)"#)
    private static let printfSpecifier = try! NSRegularExpression(
        pattern: #"(\d+\$)?[-+ 0#']*\d*(?:\.\d+)?(?:hh|h|ll|l|L|z|j|t)?[diouxXeEfFgGaAcsp]"#
    )
    private static let boostPositional = try! NSRegularExpression(pattern: #"(\d+)%"#)

    /// wxString::Format() and boost::format: every printf specifier (%s,
    /// %d, %0.3f, %1$s) and every %N% takes an argument, which the engine
    /// already formatted; %% is a percent sign.
    static func fill(_ format: String, _ args: [String]) -> String {
        // Positions in UTF-16, as Kotlin's strings index them.
        let source = format as NSString
        let units = Array(format.utf16)
        var result: [UInt16] = []
        var next = 0
        var index = 0
        func append(argument position: Int) {
            result += (args.getOrNull(position) ?? "").utf16
        }
        while index < units.count {
            let unit = units[index]
            if unit != 0x25 /* % */ || index + 1 == units.count {
                result.append(unit)
                index += 1
                continue
            }
            if units[index + 1] == 0x25 {
                result.append(0x25)
                index += 2
                continue
            }
            let rest = NSRange(location: index + 1, length: units.count - index - 1)
            if let boost = boostPositional.firstMatch(in: format, options: .anchored, range: rest) {
                append(argument: (Int(source.substring(with: boost.range(at: 1))) ?? 0) - 1)
                index = NSMaxRange(boost.range)
                continue
            }
            if let printf = printfSpecifier.firstMatch(in: format, options: .anchored, range: rest) {
                let positionRange = printf.range(at: 1)
                if positionRange.location != NSNotFound,
                   let position = Int(source.substring(with: positionRange).dropLast()) {
                    append(argument: position - 1)
                } else {
                    append(argument: next)
                    next += 1
                }
                index = NSMaxRange(printf.range)
                continue
            }
            result.append(unit)
            index += 1
        }
        return String(decoding: result, as: UTF16.self)
    }

    private static func firstMatch(_ expression: NSRegularExpression, in text: String, group: Int) -> String? {
        guard let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: group), in: text) else { return nil }
        return String(text[range])
    }
}

/// A gettext Plural-Forms expression: C operators over n.
enum PluralExpression {
    static func parse(_ expression: String) -> @Sendable (Int64) -> Int {
        let parser = Parser(expression)
        let node = parser.ternary()
        precondition(parser.atEnd(), "Unexpected text in the plural expression: \(expression)")
        // Kotlin's Long.toInt() keeps the low 32 bits.
        return { count in max(Int(Int32(truncatingIfNeeded: node(count))), 0) }
    }

    private typealias Node = @Sendable (Int64) -> Int64

    private final class Parser {
        private let text: [Character]
        private let source: String
        private var index = 0

        init(_ text: String) {
            self.text = Array(text)
            self.source = text
        }

        func atEnd() -> Bool {
            skipSpaces()
            return index == text.count
        }

        func ternary() -> Node {
            let condition = binary(0)
            if !take("?") { return condition }
            let yes = ternary()
            precondition(take(":"), "Expected ':' in the plural expression: \(source)")
            let no = ternary()
            return { n in condition(n) != 0 ? yes(n) : no(n) }
        }

        // From the loosest binding: ||, &&, equality, comparison, additive, multiplicative.
        private let levels: [[String]] = [
            ["||"],
            ["&&"],
            ["==", "!="],
            ["<=", ">=", "<", ">"],
            ["+", "-"],
            ["*", "/", "%"],
        ]

        private func binary(_ level: Int) -> Node {
            if level == levels.count { return unary() }
            var left = binary(level + 1)
            while true {
                guard let `operator` = levels[level].first(where: { take($0) }) else { return left }
                let right = binary(level + 1)
                let first = left
                left = switch `operator` {
                case "||": { n in first(n) != 0 || right(n) != 0 ? 1 : 0 }
                case "&&": { n in first(n) != 0 && right(n) != 0 ? 1 : 0 }
                case "==": { n in first(n) == right(n) ? 1 : 0 }
                case "!=": { n in first(n) != right(n) ? 1 : 0 }
                case "<=": { n in first(n) <= right(n) ? 1 : 0 }
                case ">=": { n in first(n) >= right(n) ? 1 : 0 }
                case "<": { n in first(n) < right(n) ? 1 : 0 }
                case ">": { n in first(n) > right(n) ? 1 : 0 }
                // Kotlin's Long arithmetic wraps around where Swift's would stop.
                case "+": { n in first(n) &+ right(n) }
                case "-": { n in first(n) &- right(n) }
                case "*": { n in first(n) &* right(n) }
                case "/": { n in
                    let divisor = right(n)
                    return divisor == 0 ? 0 : first(n).dividedReportingOverflow(by: divisor).partialValue
                }
                default: { n in
                    let divisor = right(n)
                    return divisor == 0 ? 0 : first(n).remainderReportingOverflow(dividingBy: divisor).partialValue
                }
                }
            }
        }

        private func unary() -> Node {
            if take("!") {
                let operand = unary()
                return { n in operand(n) == 0 ? 1 : 0 }
            }
            if take("(") {
                let inner = ternary()
                precondition(take(")"), "Expected ')' in the plural expression: \(source)")
                return inner
            }
            skipSpaces()
            if index < text.count && text[index] == "n" {
                index += 1
                return { n in n }
            }
            let start = index
            while index < text.count && text[index].isASCII && text[index].isNumber { index += 1 }
            precondition(index > start, "Unexpected text in the plural expression: \(source)")
            let value = Int64(String(text[start..<index])) ?? 0
            return { _ in value }
        }

        private func take(_ token: String) -> Bool {
            skipSpaces()
            let tokenCharacters = Array(token)
            guard index + tokenCharacters.count <= text.count,
                  Array(text[index..<(index + tokenCharacters.count)]) == tokenCharacters else { return false }
            // "<" must not take the first character of "<=", nor "!" of "!=".
            let after = text.getOrNull(index + tokenCharacters.count)
            if (token == "<" || token == ">" || token == "!") && after == "=" { return false }
            index += tokenCharacters.count
            return true
        }

        private func skipSpaces() {
            while index < text.count && text[index].isWhitespace { index += 1 }
        }
    }
}
