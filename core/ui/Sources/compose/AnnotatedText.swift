// Compose's buildAnnotatedString { append(text); addStyle(style, start, end) }
// for the Android version's views that mark parts of a text: the start and end
// are UTF-16 indices of the text, as Kotlin's strings count them.

import SwiftUI

/// A style over the UTF-16 units `range` of a text: Compose's addStyle(style, start, end).
public struct TextSpan {
    let range: Range<Int>
    let style: AttributeContainer

    public init(_ range: Range<Int>, _ style: AttributeContainer) {
        self.range = range
        self.style = style
    }
}

/// `text` with the styles of `spans`, a later span over an earlier one, as
/// Compose merges them. A code point takes the styles of the spans that hold
/// one of its UTF-16 units, so a span that starts or ends inside a surrogate
/// pair styles the whole code point, where Compose styles half of it.
public func annotatedString(_ text: String, _ spans: [TextSpan]) -> AttributedString {
    if spans.isEmpty { return AttributedString(text) }
    var result = AttributedString()
    var run = ""
    var runSpans: [Int] = []
    func flush() {
        if run.isEmpty { return }
        var piece = AttributedString(run)
        for index in runSpans { piece.mergeAttributes(spans[index].style) }
        result += piece
        run = ""
    }
    var offset = 0
    for scalar in text.unicodeScalars {
        let units = offset..<offset + scalar.utf16.count
        let applying = spans.indices.filter { spans[$0].range.overlaps(units) }
        if applying != runSpans {
            flush()
            runSpans = applying
        }
        run.unicodeScalars.append(scalar)
        offset = units.upperBound
    }
    flush()
    return result
}
