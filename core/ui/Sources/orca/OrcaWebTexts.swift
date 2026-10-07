import CoreConcurrency
import Foundation
import Synchronization
import SwiftUI

/// The texts of OrcaSlicer's web pages (resources/web/data/text.js, LangText):
/// each language's texts by their ids (the pages' "tid"), read from
/// orca/web/text.js in the app's bundle.
public final class OrcaWebTexts: Sendable {
    private let languages: [String: [String: String]]

    private init(_ languages: [String: [String: String]]) {
        self.languages = languages
    }

    /// TranslatePage(): the text `tid` in the page's `language`, whose texts
    /// are the English ones when the file has none of it; `default`, the
    /// page's own text, where those lack it.
    public func text(_ language: String, _ tid: String, _ default: String) -> String {
        (languages[language] ?? languages[Self.english])?[tid] ?? `default`
    }

    public static let empty = OrcaWebTexts([:])
    private static let english = "en"
    // Java's \s and \w, which are ASCII only.
    private static let language = try! NSRegularExpression(pattern: #"^[ \t\n\x0B\f\r]*([A-Za-z_]+):[ \t\n\x0B\f\r]*\{[ \t\n\x0B\f\r]*$"#)
    private static let textLine = try! NSRegularExpression(
        pattern: #"^[ \t\n\x0B\f\r]*([A-Za-z0-9_]+):[ \t\n\x0B\f\r]*"((?:[^"\\]|\\.)*)",?[ \t\n\x0B\f\r]*$"#
    )

    /// LangText of text.js: a language opens its block, and each of its texts is a line of its own.
    public static func parse(_ source: String) -> OrcaWebTexts {
        var languages: [String: [String: String]] = [:]
        var current: String?
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for line in lines.drop(while: { !$0.hasPrefix("var LangText") }).dropFirst() {
            // The object ends with the first line back at the start.
            if line.hasPrefix("}") { break }
            if let name = wholeMatch(language, line)?.first {
                current = name
                if languages[name] == nil { languages[name] = [:] }
            }
            if let text = wholeMatch(textLine, line), let current {
                languages[current]?[text[0]] = unescape(text[1])
            }
        }
        return OrcaWebTexts(languages)
    }

    /// The groups of a match of the whole line.
    private static func wholeMatch(_ expression: NSRegularExpression, _ line: String) -> [String]? {
        let range = NSRange(line.startIndex..., in: line)
        guard let match = expression.firstMatch(in: line, options: .anchored, range: range), match.range == range else { return nil }
        return (1..<match.numberOfRanges).map { group in
            Range(match.range(at: group), in: line).map { String(line[$0]) } ?? ""
        }
    }

    /// A JavaScript string's escapes.
    private static func unescape(_ text: String) -> String {
        if !text.contains("\\") { return text }
        let units = Array(text.utf16)
        var result: [UInt16] = []
        var index = 0
        while index < units.count {
            let unit = units[index]
            index += 1
            if unit != 0x5C /* \ */ || index == units.count {
                result.append(unit)
                continue
            }
            let escaped = units[index]
            index += 1
            switch escaped {
            case 0x6E: result.append(0x0A) // n
            case 0x74: result.append(0x09) // t
            case 0x72: result.append(0x0D) // r
            case 0x75: // u
                if index + 4 <= units.count {
                    // Kotlin's toInt(16) throws on a broken escape; it is skipped here.
                    if let value = UInt16(String(decoding: units[index..<(index + 4)], as: UTF16.self), radix: 16) {
                        result.append(value)
                    }
                    index += 4
                }
            default: result.append(escaped)
            }
        }
        return String(decoding: result, as: UTF16.self)
    }
}

/// GUI_App::current_language_code_safe(): the code of the language the home
/// page is opened in ("lang"), which keeps a language's own region only for
/// the languages Prusa Research translated, and is English otherwise.
public func webLanguageCode(_ language: OrcaLanguage) -> String {
    webLanguageCodes[String(language.canonicalName.prefix { $0 != "_" })] ?? "en_US"
}

private let webLanguageCodes = [
    "cs": "cs_CZ",
    "sk": "cs_CZ",
    "de": "de_DE",
    "nl": "nl_NL",
    "sv": "sv_SE",
    "es": "es_ES",
    "fr": "fr_FR",
    "it": "it_IT",
    "ja": "ja_JP",
    "ko": "ko_KR",
    "pl": "pl_PL",
    "uk": "uk_UA",
    "zh": "zh_CN",
    "ru": "ru_RU",
    "tr": "tr_TR",
    "pt": "pt_BR",
    "lt": "lt_LT",
    "vi": "vi_VN",
    "th": "th_TH",
]

/// A web page's text `tid` in the app's language; `default` is the page's own.
public struct OrcaWebText: Sendable {
    private let texts: OrcaWebTexts
    private let language: String

    public init(_ texts: OrcaWebTexts, _ language: String) {
        self.texts = texts
        self.language = language
    }

    public func callAsFunction(_ tid: String, _ default: String) -> String {
        texts.text(language, tid, `default`)
    }
}

/// Reads text.js once per process, from orca/web/text.js in the app's bundle.
public enum OrcaWebTextsFile {
    private static let lock = AsyncLock()
    private static let cache = Mutex<OrcaWebTexts?>(nil)

    public static var loaded: OrcaWebTexts? {
        cache.withLock { $0 }
    }

    public static func load(bundle: Bundle = .main) async -> OrcaWebTexts {
        await lock.withLock {
            if let loaded { return loaded }
            let url = bundle.resourceURL?.appending(path: "orca/web/text.js")
            let texts = await Task.detached {
                url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(OrcaWebTexts.parse) ?? .empty
            }.value
            cache.withLock { $0 = texts }
            return texts
        }
    }
}

extension EnvironmentValues {
    /// rememberOrcaWebText(): the texts of OrcaSlicer's web pages in the app's
    /// language; the page's own until the file is read (`orcaWebTexts()`).
    @Entry public var orcaWebText = OrcaWebText(.empty, "en_US")
}

extension View {
    /// Gives the views inside the texts of OrcaSlicer's web pages in the app's language.
    public func orcaWebTexts(language: String = webLanguageCode(orcaLanguageOf(appLocale()))) -> some View {
        modifier(OrcaWebTextsProvider(language: language))
    }
}

private struct OrcaWebTextsProvider: ViewModifier {
    let language: String
    @State private var texts = OrcaWebTextsFile.loaded ?? .empty

    func body(content: Content) -> some View {
        content
            .environment(\.orcaWebText, OrcaWebText(texts, language))
            .task { texts = await OrcaWebTextsFile.load() }
    }
}
