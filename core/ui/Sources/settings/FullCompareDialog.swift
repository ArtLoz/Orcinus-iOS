// Port of :core:ui settings/FullCompareDialog.kt of the Android version.

import CoreModel

/// The values of DiffViewCtrl's rows (UnsavedChangesDialog.cpp): one too long
/// for its row is cut short there, and the row opens FullCompareDialog on it.
enum FullCompare {
    /// get_short_string()'s max_len.
    private static let maxLength = 30

    /// DiffViewCtrl::get_short_string(): a value of several lines, or of 30
    /// characters or more, is cut at its first line or its 30th character, and
    /// "..." follows; one that starts with "#" (a colour) stays whole.
    static func shortValue(_ value: String) -> String {
        if value.isEmpty || value.unicodeScalars.first == "#" || (!value.unicodeScalars.contains("\n") && value.utf16.count < maxLength) {
            return value
        }
        let newline = value.indexOf("\n")
        return value.take((0..<maxLength).contains(newline) ? newline : maxLength) + "..."
    }

    /// DiffViewCtrl::Append()'s is_long: the row cut either value short.
    static func isLong(_ oldValue: String, _ newValue: String) -> Bool {
        shortValue(oldValue) != oldValue || shortValue(newValue) != newValue
    }

    /// FullCompareDialog's add_value(): the lines of `value` that `other` has not,
    /// or its words when it is one line, each where it first stands in `value`.
    static func marks(_ value: String, _ other: String) -> [ClosedRange<Int>] {
        tokens(value).subtracting(tokens(other)).compactMap { token in
            let at = value.indexOf(String(decoding: token, as: UTF16.self))
            return at >= 0 ? ClosedRange(at..<at + token.count) : nil
        }
    }

    /// FullCompareDialog's get_set_from_val().
    private static func tokens(_ value: String) -> LinkedHashSet<[UInt16]> {
        // A token is its UTF-16 units: Kotlin's strings are equal when their units
        // are, where Swift's are when canonically equivalent ("é" and "e\u{301}").
        let units = Array(value.utf16)
        let lines = units.contains(lineFeed) ? units : units.map { $0 == space ? lineFeed : $0 }
        return LinkedHashSet(lines.split(separator: lineFeed, omittingEmptySubsequences: false).map(Array.init).filter { !$0.isEmpty })
    }

    private static let lineFeed = UInt16(UInt8(ascii: "\n"))
    private static let space = UInt16(UInt8(ascii: " "))
}

// Left for the screens: the composables FullCompareDialog and its FullValue.
