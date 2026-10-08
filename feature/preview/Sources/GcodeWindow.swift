// Port of :feature:preview GcodeWindow.kt of the Android version.

import CoreDesignSystem
import CoreModel
import RenderGCode
import SwiftUI

/// A line of the G-code window (GCodeWindow::Line), with its number.
internal struct GcodeWindowLine: Hashable, Sendable {
    var id: Int
    var command: String
    var parameters: String
    var comment: String

    init(id: Int, command: String, parameters: String, comment: String) {
        self.id = id
        self.command = command
        self.parameters = parameters
        self.comment = comment
    }

    /// GCodeWindow::render()'s update_lines(): a line longer than 55
    /// characters, its break included, keeps 52 and "..."; the comment is
    /// what follows its last ';', the command the first word before it, the
    /// parameters the other words, each after a space. The window shows a
    /// line on one row, so its break is left out.
    static func parse(_ id: Int, _ text: String) -> GcodeWindowLine {
        // Kotlin's length and substring() count UTF-16 units.
        let line = text.utf16.count > maxLine ? text.substring(0, maxLine - 3) + "..." : text
        let parts = boostSplit(line, ";")
        var command = parts[0]
        let comment = parts.count > 1 ? ";" + parts[parts.count - 1] : ""
        var parameters = ""
        if !command.isEmpty {
            let words = boostSplit(command, " ")
            command = words[0]
            parameters = words.dropFirst().map { " " + $0 }.joined()
        }
        return GcodeWindowLine(id: id, command: trimBreak(command), parameters: trimBreak(parameters), comment: trimBreak(comment))
    }

    /// boost::split() with token_compress_on: separators side by side make one.
    private static func boostSplit(_ text: String, _ separator: Unicode.Scalar) -> [String] {
        // Kotlin's split(Char) cuts at every separator, keeping the empty tokens.
        let tokens = text.unicodeScalars.split(separator: separator, omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
        return tokens.enumerated().filter { index, token in index == 0 || index == tokens.count - 1 || !token.isEmpty }.map(\.element)
    }

    /// Kotlin's trimEnd('\n', '\r'), by code point: Swift reads "\r\n" as one character.
    private static func trimBreak(_ text: String) -> String {
        var scalars = text.unicodeScalars
        while let last = scalars.last, last == "\n" || last == "\r" { scalars.removeLast() }
        return String(scalars)
    }

    private static let maxLine = 55
}

/// GCodeWindow::render(): the [lines] lines around [current], half of them
/// before it, kept inside the [count] lines of the file.
///
/// iOS: Kotlin's IntRange `first..last` as `first..<last + 1`. Kotlin's range
/// may be empty with its first above its last, which a Swift range cannot,
/// so an empty one is `first..<first`.
internal func gcodeWindowRange(current: Int, lines: Int, count: Int) -> Range<Int> {
    let half = lines / 2
    var start = current >= half ? current - half : 0
    var end = start + lines - 1
    if end >= count {
        end = count - 1
        start = end - lines + 1
    }
    // Lines are numbered from 1.
    let first = max(start, 1)
    return first..<max(end + 1, first)
}

/// GCodeViewer::SequentialView::GCodeWindow: the lines of the G-code around
/// the current move, numbered, the current one framed, the command, its
/// parameters and the comment in their colours. The desktop window fills the
/// canvas's height on its right; here it holds [GcodeWindowLines] lines over
/// the move slider.
internal struct GcodeWindow: View {
    private let lines: GcodeLines
    private let current: Int
    @State private var shown: [GcodeWindowLine] = []
    // 11.sp in FontFamily.Monospace, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 11
    @Environment(\.orcaTheme) private var theme

    init(lines: GcodeLines, current: Int) {
        self.lines = lines
        self.current = current
    }

    var body: some View {
        let range = gcodeWindowRange(current: current, lines: gcodeWindowLines, count: lines.count)
        let colors = theme.colors
        // The colours of GCodeWindow::render(), the command's darker on a light window.
        let command = colors.isDark ? Color(.sRGB, red: 0.8, green: 0.8, blue: 0.0) : Color(.sRGB, red: 0.55, green: 0.55, blue: 0.0)
        let idWidth = String(range.upperBound - 1).count
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown, id: \.id) { line in
                lineText(line, idWidth: idWidth, command: command)
                    .font(.system(size: fontSize, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: gcodeLineHeight)
                    .overlay {
                        if line.id == current { Rectangle().strokeBorder(orangeDark, lineWidth: 1) }
                    }
            }
        }
        // The page's Modifier.fillMaxWidth(), which SwiftUI applies inside the window's surface.
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.vertical, windowPadding)
        .padding(.horizontal, 8)
        .frame(height: gcodeWindowHeight, alignment: .top)
        .orcaSurface(colors.window.opacity(0.8), in: RoundedRectangle(cornerRadius: 8, style: .circular))
        .task(id: WindowKey(lines: ObjectIdentifier(lines), range: range)) {
            let lines = self.lines
            // Kotlin's withContext(Dispatchers.IO): the file is read off the main thread.
            let read = await Task.detached {
                lines.read(range.lowerBound, range.upperBound - 1).enumerated().map { index, text in
                    GcodeWindowLine.parse(range.lowerBound + index, text)
                }
            }.value
            if Task.isCancelled { return }
            shown = read
        }
    }

    private func lineText(_ line: GcodeWindowLine, idWidth: Int, command: Color) -> Text {
        let colors = theme.colors
        let id = String(line.id)
        // padStart(idWidth)
        var text = Text(String(repeating: " ", count: max(idWidth - id.count, 0)) + id).foregroundStyle(orangeLight)
        if !line.command.isEmpty || !line.comment.isEmpty { text = text + Text(" ") }
        return text +
            Text(line.command).foregroundStyle(command) +
            Text(line.parameters).foregroundStyle(colors.text) +
            Text(line.comment).foregroundStyle(colors.textDimmed)
    }
}

/// What the window reads its lines again for: Compose's produceState keys.
private struct WindowKey: Equatable {
    let lines: ObjectIdentifier
    let range: Range<Int>
}

/// The lines the window holds: the current one in the middle.
internal let gcodeWindowLines = 5
// Kotlin's LineHeight, which keeps G-code in its name beside SwiftUI's lineHeight(_:) modifier.
private let gcodeLineHeight: CGFloat = 16
private let windowPadding: CGFloat = 6

/// The window's height, which the layer slider keeps clear of.
internal let gcodeWindowHeight = gcodeLineHeight * CGFloat(gcodeWindowLines) + windowPadding * 2

/// ImGuiWrapper::COL_ORANGE_LIGHT (ColorRGBA::ORANGE()) of the line numbers, COL_ORANGE_DARK of the current line's frame.
private let orangeLight = Color(.sRGB, red: 0.923, green: 0.504, blue: 0.264)
private let orangeDark = Color(.sRGB, red: 0.757, green: 0.404, blue: 0.216)
