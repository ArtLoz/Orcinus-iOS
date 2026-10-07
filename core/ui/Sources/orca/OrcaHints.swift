import CoreConcurrency
import Synchronization
import Foundation

/// A hint of OrcaSlicer's resources/data/hints.ini (HintData), as DailyTipsPanel
/// shows it: `text` is the catalogue's msgid, a headline and a body divided by
/// a new line, with <b> marks; the panel translates it as it shows it.
public struct OrcaHint: Hashable, Sendable {
    public var text: String
    public var documentationLink: String
    public var image: String

    public init(text: String, documentationLink: String = "", image: String = "") {
        self.text = text
        self.documentationLink = documentationLink
        self.image = image
    }
}

/// HintDatabase::load_hints_from_file(): the hints of hints.ini in the file's
/// order, each section "[hint:<name>]" with its keys; the text unescaped as
/// unescape_string_cstyle() does. A hint whose hypertext marks are broken is
/// left out, as Orca leaves it.
public enum OrcaHints {
    public static func parse(_ ini: String) -> [OrcaHint] {
        var hints: [OrcaHint] = []
        var section: String?
        var keys: [String: String] = [:]
        func close() {
            if section?.hasPrefix("hint:") == true, let hint = hintOf(keys) { hints.append(hint) }
        }
        for raw in ini.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(";") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                close()
                section = String(line.dropFirst().dropLast())
                keys = [:]
                continue
            }
            if let equals = line.firstIndex(of: "="), equals > line.startIndex {
                keys[line[..<equals].trimmingCharacters(in: .whitespacesAndNewlines)] =
                    line[line.index(after: equals)...].trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        close()
        return hints
    }

    private static func hintOf(_ keys: [String: String]) -> OrcaHint? {
        let text = unescape(keys["text"] ?? "")
        // Hypertext must be one per hint and closed by </a>.
        if let start = text.range(of: hypertextStart) {
            let rest = text[start.upperBound...]
            if rest.contains(hypertextStart) { return nil }
            guard let end = rest.range(of: hypertextEnd) else { return nil }
            if rest[end.upperBound...].contains(hypertextEnd) { return nil }
        }
        return OrcaHint(text: text, documentationLink: keys["documentation_link"] ?? "", image: keys["image"] ?? "")
    }

    /// unescape_string_cstyle()
    private static func unescape(_ text: String) -> String {
        var result = ""
        var characters = text.makeIterator()
        while let character = characters.next() {
            guard character == "\\", let next = characters.next() else {
                result.append(character)
                continue
            }
            switch next {
            case "n": result.append("\n")
            case "t": result.append("\t")
            case "r": result.append("\r")
            default: result.append(next)
            }
        }
        return result
    }

    /// DailyTipsData's main text: the part before a hint's hypertext, which the
    /// panel does not show (its hyper_text and follow_text are "currently not
    /// used").
    public static func mainText(_ translated: String) -> String {
        let before = translated.range(of: hypertextStart).map { String(translated[..<$0.lowerBound]) } ?? translated
        return before.replacingOccurrences(of: hypertextEnd, with: "")
    }

    private static let hypertextStart = "<a>"
    private static let hypertextEnd = "</a>"
}

/// Reads hints.ini once per process, from orca/data/hints.ini in the app's
/// bundle (scripts/copy-orca-resources.py).
public enum OrcaHintsFile {
    private static let lock = AsyncLock()
    private static let cache = Mutex<[OrcaHint]?>(nil)

    public static var loaded: [OrcaHint]? {
        cache.withLock { $0 }
    }

    public static func load(bundle: Bundle = .main) async -> [OrcaHint] {
        await lock.withLock {
            if let loaded { return loaded }
            let url = bundle.resourceURL?.appending(path: "orca/data/hints.ini")
            let hints = await Task.detached {
                url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(OrcaHints.parse) ?? []
            }.value
            cache.withLock { $0 = hints }
            return hints
        }
    }
}
