// Port of :core:ui settings/FullCompareDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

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

/// FullCompareDialog: the setting whose value a row cut short, with the value
/// before and after it whole under the headers of their columns. What one has
/// that the other has not is bold, and the new value is in the colour of a
/// modified one. The desktop dialog sets the two side by side in read-only
/// fields; a phone sets one over the other, and either can be copied.
///
/// A sheet, shown while `optionName` is set, as an alert can neither scroll
/// the values in their frames nor mark them: the setting in its bar with OK at
/// the end; a swipe down dismisses it too. A long press on a value copies it
/// whole, where Android selects a part of it.
struct FullCompareDialog: ViewModifier {
    let optionName: String?
    let oldValue: String
    let newValue: String
    let oldHeader: String
    let newHeader: String
    let onDismiss: () -> Void

    init(optionName: String?, oldValue: String, newValue: String, oldHeader: String, newHeader: String, onDismiss: @escaping () -> Void) {
        self.optionName = optionName
        self.oldValue = oldValue
        self.newValue = newValue
        self.oldHeader = oldHeader
        self.newHeader = newHeader
        self.onDismiss = onDismiss
    }

    func body(content: Content) -> some View {
        content.dialogSheet(value: optionName, onDismissRequest: onDismiss) { optionName in
            FullCompareContent(
                optionName: optionName,
                oldValue: oldValue,
                newValue: newValue,
                oldHeader: oldHeader,
                newHeader: newHeader,
                onDismiss: onDismiss
            )
        }
    }
}

extension View {
    /// FullCompareDialog while `optionName` is set.
    func fullCompareDialog(
        optionName: String?,
        oldValue: String,
        newValue: String,
        oldHeader: String,
        newHeader: String,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(
            FullCompareDialog(
                optionName: optionName,
                oldValue: oldValue,
                newValue: newValue,
                oldHeader: oldHeader,
                newHeader: newHeader,
                onDismiss: onDismiss
            )
        )
    }
}

private struct FullCompareContent: View {
    let optionName: String
    let oldValue: String
    let newValue: String
    let oldHeader: String
    let newHeader: String
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        DialogSheet(optionName, dismiss: nil, confirm: DialogButton(catalog.translate("OK"), action: onDismiss)) {
            VStack(alignment: .leading, spacing: 6) {
                FullValue(header: oldHeader, value: oldValue, marks: FullCompare.marks(oldValue, newValue), color: colors.text)
                FullValue(header: newHeader, value: newValue, marks: FullCompare.marks(newValue, oldValue), color: colors.labelModified)
            }
        }
    }
}

private struct FullValue: View {
    let header: String
    let value: String
    let marks: [ClosedRange<Int>]
    let color: Color
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // Body13 in bold is Head13.
        var bold = AttributeContainer()
        bold.font = theme.typography.head13
        return Group {
            Text(header)
                .font(theme.typography.head13)
            ScrollingColumn(maxHeight: 240) {
                Text(annotatedString(value, marks.map { TextSpan($0.lowerBound..<$0.upperBound + 1, bold) }))
                    .foregroundStyle(color)
                    .font(theme.typography.body13)
                    .textSelection(.enabled)
                    .padding(8)
            }
            .overlay(theme.shapes.control.strokeBorder(theme.colors.border, lineWidth: 1))
        }
    }
}
