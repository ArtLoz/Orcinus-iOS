// Port of :core:ui settings/FuzzyMatch.kt of the Android version.

/// fts_fuzzy_match.h of the desktop app, which OrcaSlicer's settings search
/// matches a query with: the characters of the pattern must appear in the text
/// in their order, and the score rewards matches that run together, that start a
/// word, and that leave little unmatched text behind.
///
/// The desktop app matches over wide characters, so this matches over the text's
/// code points; a match is the index of the code point in the text.
enum FuzzyMatch {
    /// Its max_matches, which also caps how long a pattern may be.
    private static let maxMatches = 255

    private static let recursionLimit = 10

    // The bonuses and penalties of fuzzy_match_recursive().
    private static let sequentialBonus = 75
    private static let separatorBonus = 10
    private static let firstLetterBonus = -30
    private static let leadingLetterPenalty = -1
    private static let maxLeadingLetterPenalty = -15
    private static let unmatchedLetterPenalty = -1

    /// A match of a pattern in a text: its score and the places it matched.
    struct Match: Hashable, Sendable {
        var score: Int
        var matches: [Int]

        init(score: Int, matches: [Int]) {
            self.score = score
            self.matches = matches
        }
    }

    /// Null when the pattern does not appear in `text` at all.
    static func match(_ pattern: String, _ text: String) -> Match? {
        let patternPoints = Array(pattern.lowercased().unicodeScalars)
        let textPoints = Array(text.unicodeScalars)
        if patternPoints.isEmpty || textPoints.isEmpty { return nil }
        let lowered = textPoints.map(toLowerCase)
        var matches = [Int](repeating: 0, count: maxMatches + 1)
        guard let score = matchRecursive(
            pattern: patternPoints,
            patternIndex: 0,
            text: lowered,
            textIndex: 0,
            source: nil,
            matches: &matches,
            nextMatch: 0,
            recursionCount: 0
        ) else { return nil }
        return Match(score: score, matches: Array(matches.prefix(countMatches(matches, pattern: patternPoints.count, found: score))))
    }

    /// The recursive matcher: it takes the better of matching the character here
    /// and skipping it, as the desktop app does.
    private static func matchRecursive(
        pattern: [Unicode.Scalar],
        patternIndex: Int,
        text: [Unicode.Scalar],
        textIndex: Int,
        source: [Int]?,
        matches: inout [Int],
        nextMatch: Int,
        recursionCount: Int
    ) -> Int? {
        if recursionCount + 1 >= recursionLimit { return nil }
        if patternIndex >= pattern.count || textIndex >= text.count { return nil }

        var bestRecursiveMatches: [Int]?
        var bestRecursiveScore = 0
        var firstMatch = true
        var patternAt = patternIndex
        var textAt = textIndex
        var matched = nextMatch

        while patternAt < pattern.count && textAt < text.count {
            if pattern[patternAt] == text[textAt] {
                if matched + 1 > maxMatches { return nil }
                // "Copy-on-write" of the matches this call started with.
                if firstMatch, let source {
                    matches.replaceSubrange(0..<matched + 1, with: source[0..<matched + 1])
                    firstMatch = false
                }
                // The recursive call that skips this match.
                var skipped = [Int](repeating: 0, count: maxMatches + 1)
                let skippedScore = matchRecursive(
                    pattern: pattern,
                    patternIndex: patternAt,
                    text: text,
                    textIndex: textAt + 1,
                    source: matches,
                    matches: &skipped,
                    nextMatch: matched,
                    recursionCount: recursionCount + 1
                )
                if let skippedScore, bestRecursiveMatches == nil || skippedScore > bestRecursiveScore {
                    bestRecursiveMatches = skipped
                    bestRecursiveScore = skippedScore
                }
                matches[matched] = textAt
                matched += 1
                patternAt += 1
            }
            textAt += 1
        }

        let complete = patternAt >= pattern.count
        let score = complete ? Self.score(text, matches, matched) : Int.min
        if let bestRecursiveMatches, !complete || bestRecursiveScore > score {
            matches = bestRecursiveMatches
            return bestRecursiveScore
        } else if complete {
            return score
        } else {
            return nil
        }
    }

    /// The scoring of fuzzy_match_recursive() once the whole pattern matched.
    private static func score(_ text: [Unicode.Scalar], _ matches: [Int], _ count: Int) -> Int {
        var score = 100
        // The group a match belongs to starts after the previous ":" separator.
        var groupStart = matches[0]
        var index = matches[0]
        while index >= 0 && text[index] != ":" {
            if text[index] != " " && text[index] != "\t" { groupStart = index }
            index -= 1
        }
        score += matches[0] == groupStart
            ? firstLetterBonus
            : max((matches[0] - groupStart) * leadingLetterPenalty, maxLeadingLetterPenalty)
        score += (text.count - groupStart - count) * unmatchedLetterPenalty

        var sequential = sequentialBonus
        for at in 0..<count {
            let current = matches[at]
            if current <= 0 { continue }
            if at > 0 && current == matches[at - 1] + 1 {
                score += sequential
                // The bonus of a run grows the longer the run is.
                sequential = min(5 * sequentialBonus, sequential + sequential / 3)
            } else {
                sequential = sequentialBonus
            }
            let previous = text[current - 1]
            if previous == "_" || previous == " " { score += separatorBonus }
        }
        return score
    }

    /// How many places matched: one per character of the pattern.
    private static func countMatches(_ matches: [Int], pattern: Int, found: Int) -> Int {
        if found == Int.min { return 0 }
        return min(pattern, matches.count)
    }

    /// Java's Character.toLowerCase() of a code point, its simple lowercase
    /// mapping: the full mapping but for U+0130, which lowers to two code points
    /// and simply to the first.
    private static func toLowerCase(_ point: Unicode.Scalar) -> Unicode.Scalar {
        point.properties.lowercaseMapping.unicodeScalars.first ?? point
    }
}
