// Port of :feature:about NoticeViewModels.kt of the Android version.

import CoreConcurrency
import CoreModel
import CoreUI
import Domain
import Foundation
import Observation

public enum ThirdPartyUiState: Hashable, Sendable {
    case loading

    case ready(Ready)

    public struct Ready: Hashable, Sendable {
        public var components: [ThirdPartyComponent]

        public init(components: [ThirdPartyComponent]) {
            self.components = components
        }
    }
}

@MainActor
@Observable
public final class ThirdPartyViewModel {
    private let viewModelScope = AppScope()

    /// Kotlin's mutableState and the state the screen collects from it.
    public private(set) var state: ThirdPartyUiState = .loading

    public init(getComponents: GetThirdPartyComponentsUseCase) {
        viewModelScope.launch { @MainActor [weak self] in
            let components = await getComponents()
            guard let self, !Task.isCancelled else { return }
            state = .ready(ThirdPartyUiState.Ready(components: components))
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }
}

/// A license as the notice page shows it: its text split into paragraphs that wrap to the screen.
public struct LicenseTextUi: Hashable, Sendable {
    public var name: String
    public var url: String?
    public var paragraphs: [String]

    public init(name: String, url: String?, paragraphs: [String]) {
        self.name = name
        self.url = url
        self.paragraphs = paragraphs
    }
}

public enum NoticeUiState: Hashable, Sendable {
    case loading

    case missing

    case ready(Ready)

    public struct Ready: Hashable, Sendable {
        public var title: String
        public var version: String?
        public var website: String?
        public var description: String?
        public var licenses: [LicenseTextUi]

        public init(
            title: String,
            version: String? = nil,
            website: String? = nil,
            description: String? = nil,
            licenses: [LicenseTextUi]
        ) {
            self.title = title
            self.version = version
            self.website = website
            self.description = description
            self.licenses = licenses
        }
    }
}

/// The notice of one component or the text of one license.
///
/// iOS: `load` runs off the main actor, as Kotlin's withContext(Dispatchers.Default) runs it.
@MainActor
@Observable
public final class NoticeViewModel {
    private let viewModelScope = AppScope()

    /// Kotlin's mutableState and the state the screen collects from it.
    public private(set) var state: NoticeUiState = .loading

    private init(load: @escaping @Sendable () async -> NoticeUiState.Ready?) {
        viewModelScope.launch { @MainActor [weak self] in
            let ready = await load()
            guard let self, !Task.isCancelled else { return }
            state = ready.map { .ready($0) } ?? .missing
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    // The companion object.

    public static func forComponent(id: ComponentId, getComponent: GetThirdPartyComponentUseCase) -> NoticeViewModel {
        NoticeViewModel {
            await getComponent(id).map { component in
                NoticeUiState.Ready(
                    title: component.name,
                    version: component.version,
                    website: component.website,
                    description: component.description,
                    licenses: component.licenses.map { $0.toUi() }
                )
            }
        }
    }

    public static func forLicense(id: LicenseId, getLicense: GetLicenseUseCase) -> NoticeViewModel {
        NoticeViewModel {
            await getLicense(id).map { license in NoticeUiState.Ready(title: license.name, licenses: [license.toUi()]) }
        }
    }
}

private extension License {
    func toUi() -> LicenseTextUi {
        LicenseTextUi(name: name, url: url, paragraphs: text.map(licenseParagraphs) ?? [])
    }
}

// Java's patterns: \s and \S are ASCII whitespace and the rest, as Java's regular expressions take them.
private let listItem = try! NSRegularExpression(pattern: #"^(?:[-*•]|\(?[0-9]{1,2}[.)]|\(?[a-zA-Z][.)]|\([ivx]{1,4}\))[ \t\n\x0B\f\r]"#)
private let alignedColumns = try! NSRegularExpression(pattern: #"[^ \t\n\x0B\f\r] {3,}[^ \t\n\x0B\f\r]"#)
private let centred = try! NSRegularExpression(pattern: #"^ {8,}[^ \t\n\x0B\f\r]"#)
private let paragraphBreak = try! NSRegularExpression(pattern: #"\n[ \t]*\n"#)

/// Splits a plain-text license into paragraphs that wrap to the screen width.
/// License files are hard-wrapped near 80 columns, which reads badly on a phone,
/// so lines of a paragraph are joined; list items keep their own lines, and a
/// paragraph laid out in columns or centred, such as a license title, keeps its
/// lines.
func licenseParagraphs(_ text: String) -> [String] {
    split(text.replacingOccurrences(of: "\r\n", with: "\n"), paragraphBreak)
        .map { paragraph in linesOf(paragraph).map { $0.trimEnd() }.filter { !$0.isBlank } }
        .filter { !$0.isEmpty }
        .map { lines in
            if lines.contains(where: { containsMatch(alignedColumns, in: $0.trim()) }) {
                lines.joined(separator: "\n")
            } else if lines.allSatisfy({ containsMatch(centred, in: $0) }) {
                lines.map { $0.trim() }.joined(separator: "\n")
            } else {
                lines.map { $0.trim() }.dropFirst().reduce(lines[0].trim()) { joined, line in
                    containsMatch(listItem, in: line) ? "\(joined)\n\(line)" : "\(joined) \(line)"
                }
            }
        }
}

/// Regex.containsMatchIn(): a match anywhere in `text`, which Java and NSRegularExpression read as UTF-16.
private func containsMatch(_ regex: NSRegularExpression, in text: String) -> Bool {
    regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
}

/// Kotlin's split(regex): the text between the matches, the empty pieces too.
private func split(_ text: String, _ regex: NSRegularExpression) -> [String] {
    let whole = text as NSString
    var pieces: [String] = []
    var start = 0
    for match in regex.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
        pieces.append(whole.substring(with: NSRange(location: start, length: match.range.location - start)))
        start = match.range.location + match.range.length
    }
    pieces.append(whole.substring(from: start))
    return pieces
}

/// Kotlin's lines(): the text split at "\r\n", "\n" and "\r".
private func linesOf(_ text: String) -> [String] {
    var lines: [String] = []
    var line = String.UnicodeScalarView()
    var scalars = text.unicodeScalars.makeIterator()
    var next = scalars.next()
    while let scalar = next {
        next = scalars.next()
        if scalar == "\r" || scalar == "\n" {
            lines.append(String(line))
            line = String.UnicodeScalarView()
            if scalar == "\r" && next == "\n" { next = scalars.next() }
        } else {
            line.append(scalar)
        }
    }
    lines.append(String(line))
    return lines
}
