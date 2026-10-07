// Port of :core:ui settings/GcodePlaceholderTree.kt of the Android version.

import CoreModel

/// The list of EditGCodeDialog (ParamsModel and ParamsNode): the groups,
/// subgroups and placeholders the engine listed, what a search leaves of them,
/// and how a placeholder goes into the G-code.
public final class GcodePlaceholderTree: Sendable {
    public let nodes: [GcodePlaceholder]

    private let children: LinkedHashMap<Int, [Int]>

    /// The groups the dialog opens with expanded.
    public let initiallyExpanded: Set<Int>

    public init(_ nodes: [GcodePlaceholder]) {
        self.nodes = nodes
        children = LinkedHashMap(grouping: nodes.indices) { nodes[$0].parent }
        initiallyExpanded = Set(nodes.indices.filter { nodes[$0].expanded })
    }

    /// A row of the list: the node, how deep it sits, and the part of its text a search matched.
    public struct Row: Hashable, Sendable {
        public var index: Int
        public var depth: Int
        public var highlight: ClosedRange<Int>?

        public init(index: Int, depth: Int, highlight: ClosedRange<Int>?) {
            self.index = index
            self.depth = depth
            self.highlight = highlight
        }
    }

    /// The rows the list shows. Without a query, the children of the `expanded`
    /// groups; with one, ParamsModel::RefreshSearch(): the placeholders whose
    /// text holds the query and the groups that hold one of them, all expanded.
    public func rows(_ expanded: Set<Int>, _ query: String) -> [Row] {
        let search = query.lowercased()
        let matches = search.isEmpty ? nil : self.search(search)
        var rows: [Row] = []
        func visit(_ index: Int, _ depth: Int) {
            if let matches, matches.index(forKey: index) == nil { return }
            rows.append(Row(index: index, depth: depth, highlight: matches?[index] ?? nil))
            if matches != nil || expanded.contains(index) {
                (children[index] ?? []).forEach { visit($0, depth + 1) }
            }
        }
        (children[-1] ?? []).forEach { visit($0, 0) }
        return rows
    }

    public func isGroup(_ index: Int) -> Bool {
        nodes[index].type == GcodePlaceholderType.group
    }

    /// Whether the node is in the "Presets" group, whose definitions win over
    /// the placeholders of the same name (EditGCodeDialog::selection_changed).
    public func inPresets(_ index: Int) -> Bool {
        var top = index
        while nodes[top].parent >= 0 { top = nodes[top].parent }
        return nodes[top].label.first?.msgid == Self.presets
    }

    /// ParamsNode::RefreshSearch(): the enabled nodes, with the highlighted part
    /// of a matching placeholder. A group is enabled when one of its children is.
    private func search(_ search: String) -> LinkedHashMap<Int, ClosedRange<Int>?> {
        var enabled = LinkedHashMap<Int, ClosedRange<Int>?>()
        func refresh(_ index: Int) -> Bool {
            let anyChild = (children[index] ?? []).map(refresh).contains(true)
            if anyChild {
                enabled.updateValue(nil, forKey: index)
                return true
            }
            let node = nodes[index]
            let position = node.text.indexOf(search)
            if node.type != GcodePlaceholderType.group && position >= 0 {
                enabled.updateValue(ClosedRange(position..<position + search.utf16.count), forKey: index)
                return true
            }
            return false
        }
        (children[-1] ?? []).forEach { _ = refresh($0) }
        return enabled
    }

    /// The msgid of the group of the presets' settings.
    public static let presets = "Presets"

    /// EditGCodeDialog::add_selected_value_to_gcode(): the placeholder's
    /// text goes where the cursor is, on a new line when the cursor is at
    /// the end of the G-code. The cursor then stands between the brackets
    /// of a vector, or selects the index "current_extruder" of a filament
    /// vector.
    public static func insert(_ gcode: TextFieldValue, _ value: String) -> TextFieldValue {
        if value.isEmpty { return gcode }
        let text = gcode.text
        let selection = gcode.selection
        let atEnd = selection.collapsed && selection.start == text.utf16.count
        let written = atEnd ? "\n" + value : value
        let start = selection.min
        let result = text.substring(0, start) + written + text.substring(selection.max)
        let newPos = start + written.utf16.count
        // "[" and "]" are one UTF-16 unit each, so the last code points are the last units.
        let points = Array(value.unicodeScalars)
        let cursor =
            if points.last != "]" {
                TextRange(newPos)
            } else if points.count >= 2 && points[points.count - 2] == "[" {
                TextRange(newPos - 1)
            } else {
                TextRange(newPos - currentExtruder.utf16.count - 1, newPos - 1)
            }
        return TextFieldValue(result, cursor)
    }

    private static let currentExtruder = "current_extruder"
}

// What GcodePlaceholderTree.kt takes from Compose: the text field's value it
// edits, its selection in the UTF-16 offsets Kotlin's strings use.

/// Compose's TextRange: the start and end of a selection, which may run backwards.
public struct TextRange: Hashable, Sendable {
    public let start: Int
    public let end: Int

    public init(_ start: Int, _ end: Int) {
        precondition(start >= 0 && end >= 0, "start and end cannot be negative. [start: \(start), end: \(end)]")
        self.start = start
        self.end = end
    }

    /// A cursor at `index`.
    public init(_ index: Int) {
        self.init(index, index)
    }

    public var min: Int { Swift.min(start, end) }
    public var max: Int { Swift.max(start, end) }
    public var collapsed: Bool { start == end }

    /// The range within `minimumValue` and `maximumValue`.
    public func coerceIn(_ minimumValue: Int, _ maximumValue: Int) -> TextRange {
        TextRange(Swift.min(Swift.max(start, minimumValue), maximumValue), Swift.min(Swift.max(end, minimumValue), maximumValue))
    }
}

/// Compose's TextFieldValue: a text and its selection, which stays within the text.
public struct TextFieldValue: Hashable, Sendable {
    public let text: String
    public let selection: TextRange

    public init(_ text: String = "", _ selection: TextRange = TextRange(0)) {
        self.text = text
        self.selection = selection.coerceIn(0, text.utf16.count)
    }
}
