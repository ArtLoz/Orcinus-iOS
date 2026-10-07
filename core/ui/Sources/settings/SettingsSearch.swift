// Port of :core:ui settings/SettingsSearch.kt of the Android version.

import CoreModel

/// Search::OptionsSearcher of the desktop app: the settings whose text the query
/// matches, best first. A setting reads "Group : Label" the way OptionsSearcher
/// builds it, and the page it sits in is what the desktop app puts in the
/// tooltip of the line.
///
/// The texts are translated here, since the app holds OrcaSlicer's catalogue and
/// the user searches in their own language.
public enum SettingsSearch {
    /// The score OptionsSearcher::search() accepts a match from.
    private static let minimumScore = 90

    /// The " : " OptionsSearcher joins the parts of a line with.
    public static let separator = " : "

    /// `translate` turns OrcaSlicer's texts into the user's language, and `mode`
    /// keeps the settings the tabs show in that mode, as the desktop app does.
    public static func search(
        _ query: String,
        _ options: [SearchOption],
        _ mode: SettingsMode,
        _ translate: ([OrcaText]) -> String
    ) -> [SearchResult] {
        let shown = options.filter { $0.mode.ordinal <= mode.ordinal }
        let results = shown.compactMap { option -> SearchResult? in
            let text = lineOf(option, translate)
            if query.isBlank {
                return SearchResult(option: option, text: text, matches: [], score: 0)
            }
            guard let match = FuzzyMatch.match(query.trimStart(), text), match.score > minimumScore else { return nil }
            return SearchResult(option: option, text: text, matches: match.matches, score: match.score)
        }
        // An empty query lists the settings in the tabs' order; a query ranks them.
        if query.isBlank { return results }
        // Kotlin compares strings by their UTF-16 units.
        return results.stableSorted { lhs, rhs in
            lhs.score != rhs.score ? lhs.score > rhs.score : lhs.text.utf16.lexicographicallyPrecedes(rhs.text.utf16)
        }
    }

    /// get_label() of OptionsSearcher::search(): the parts, without repeating one.
    public static func lineOf(_ option: SearchOption, _ translate: ([OrcaText]) -> String) -> String {
        let parts = [option.group, option.label].map(translate).filter { !$0.isEmpty }
        // Kotlin's strings are equal when their UTF-16 units are, not when canonically equivalent.
        return parts.enumerated()
            .filter { at, part in at == 0 || !part.utf16.elementsEqual(parts[at - 1].utf16) }
            .map(\.element)
            .joined(separator: separator)
    }
}
