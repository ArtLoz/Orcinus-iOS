// Port of :core:ui settings/EditGcodeDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Observation
import SwiftUI

/// OrcaSlicer's EditGCodeDialog: a custom G-code with the placeholders the
/// slicer fills in, grouped as the desktop dialog groups them. A tap chooses a
/// placeholder and describes it; the add button, or a double tap as the desktop
/// app's double click, writes it into the G-code. A wide screen keeps the list
/// beside the editor as the desktop dialog does; a phone gives the editor the
/// screen and opens the list from its add button. OK writes the G-code into
/// the preset (`onApply`); closing the dialog otherwise leaves it as it was.
///
/// Shown while `key` is set: on a phone a cover of the whole screen, on a
/// larger window a sheet of 1000 × 700 points in its middle, within the
/// window, with Cancel and OK in its bar; on a larger window a swipe down, or
/// a tap beside it, closes it. The list of a narrow dialog is a bottom sheet
/// over it at its full height on a phone, and a dialog over it on a tablet.
public struct EditGcodeDialog: ViewModifier {
    let key: String?
    let loadPlaceholders: @MainActor () async -> GcodePlaceholdersOutcome
    let describePlaceholder: @MainActor (_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo
    let onApply: (String) -> Void
    let onDismiss: () -> Void
    /// The G-code the dialog opens with when it is given one rather than read
    /// from the tab: IMEXModesCtrl's EditGCodeDialog(this, "imex_mode_gcode",
    /// <the row's G-code>); nil for the setting's.
    let initial: String?

    public init(
        key: String?,
        loadPlaceholders: @escaping @MainActor () async -> GcodePlaceholdersOutcome,
        describePlaceholder: @escaping @MainActor (_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo,
        onApply: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        initial: String? = nil
    ) {
        self.key = key
        self.loadPlaceholders = loadPlaceholders
        self.describePlaceholder = describePlaceholder
        self.onApply = onApply
        self.onDismiss = onDismiss
        self.initial = initial
    }

    public func body(content: Content) -> some View {
        // EditGCodeDialog::EditGCodeDialog(): fit_in_display(*this, {100 * em, 70 * em}).
        content.orcaFullScreenDialog(value: key, onDismissRequest: onDismiss, width: 1000, height: 700) { key in
            EditGcodeContent(
                key: key,
                loadPlaceholders: loadPlaceholders,
                describePlaceholder: describePlaceholder,
                onApply: onApply,
                onDismiss: onDismiss,
                initial: initial
            )
        }
    }
}

extension View {
    /// EditGcodeDialog while `key` is set.
    public func editGcodeDialog(
        key: String?,
        loadPlaceholders: @escaping @MainActor () async -> GcodePlaceholdersOutcome,
        describePlaceholder: @escaping @MainActor (_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo,
        onApply: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        initial: String? = nil
    ) -> some View {
        modifier(
            EditGcodeDialog(
                key: key,
                loadPlaceholders: loadPlaceholders,
                describePlaceholder: describePlaceholder,
                onApply: onApply,
                onDismiss: onDismiss,
                initial: initial
            )
        )
    }
}

private struct EditGcodeContent: View {
    let key: String
    let loadPlaceholders: @MainActor () async -> GcodePlaceholdersOutcome
    let describePlaceholder: @MainActor (_ key: String, _ presets: Bool) async -> GcodePlaceholderInfo
    let onApply: (String) -> Void
    let onDismiss: () -> Void
    let initial: String?
    @State private var loaded: GcodePlaceholders?
    @State private var problem: String?
    @State private var gcode = TextFieldValue()
    // remember(placeholders) and remember(tree).
    @State private var tree: GcodePlaceholderTree?
    @State private var browser: PlaceholderBrowserState?
    @FocusState private var editorFocus: Bool
    @State private var listOpen = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let placeholders = loaded
        let insert: (Int) -> Void = { index in
            if let tree {
                gcode = GcodePlaceholderTree.insert(gcode, tree.nodes[index].text)
                listOpen = false
                // m_gcode_editor->SetFocus()
                editorFocus = true
            }
        }
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.format(OrcaText(msgid: "Edit Custom G-code (%1%)", args: [key])),
                okEnabled: placeholders != nil,
                onCancel: onDismiss,
                onOk: { onApply(gcode.text) }
            )
            GeometryReader { geometry in
                let wide = geometry.size.width >= wideLayout
                VStack(alignment: .leading, spacing: 0) {
                    if let problem {
                        Text(problem)
                            .foregroundStyle(colors.error)
                            .font(theme.typography.body13)
                            .padding(12)
                    }
                    if let tree, let browser {
                        if wide {
                            // The desktop dialog's grid: the list, the add button, the editor.
                            Text(catalog.translate("Built-in placeholders (Double click item to add to G-code)") + ":")
                                .foregroundStyle(colors.text)
                                .font(theme.typography.body13)
                                .padding(EdgeInsets(top: 8, leading: 12, bottom: 0, trailing: 12))
                            // weight(1f), the button, weight(2f).
                            let shared = max(geometry.size.width - 8 - theme.dimensions.minimumTouchTarget, 0)
                            HStack(alignment: .center, spacing: 0) {
                                PlaceholderBrowser(tree: tree, browser: browser, onInsert: insert)
                                    .frame(width: shared / 3)
                                AddPlaceholderButton(enabled: browser.selected != nil) { browser.selected.map(insert) }
                                GcodeEditor(value: $gcode, focus: $editorFocus)
                                    .frame(width: shared * 2 / 3)
                            }
                            .frame(maxHeight: .infinity)
                            .padding(.horizontal, 4)
                            PlaceholderDescription(tree: tree, browser: browser, describePlaceholder: describePlaceholder)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                        } else {
                            GcodeEditor(value: $gcode, focus: $editorFocus)
                                .frame(maxHeight: .infinity)
                            HStack(spacing: 0) {
                                Spacer(minLength: 0)
                                OrcaButton(
                                    catalog.translate("Add selected placeholder to G-code"),
                                    onClick: { listOpen = true },
                                    style: .regular,
                                    icon: .addCopies
                                )
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        }
                    } else if problem == nil {
                        ProgressView()
                            .tint(colors.accent)
                            .padding(16)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .task(id: key) {
            switch await loadPlaceholders() {
            case .success(let outcome):
                if Task.isCancelled { return }
                loaded = outcome.placeholders
                let loadedTree = GcodePlaceholderTree(outcome.placeholders.placeholders)
                tree = loadedTree
                browser = PlaceholderBrowserState(loadedTree)
                // m_gcode_editor->SetInsertionPointEnd()
                let value = initial ?? outcome.placeholders.value
                gcode = TextFieldValue(value, TextRange(value.utf16.count))
            case .failure(let outcome):
                if Task.isCancelled { return }
                problem = outcome.message
            }
        }
        // PlaceholderSheet's OrcaSheet.
        .orcaSheet(isPresented: listOpen && tree != nil && browser != nil, onDismissRequest: { listOpen = false }, skipPartiallyExpanded: true) {
            if let tree, let browser {
                PlaceholderSheet(tree: tree, browser: browser, describePlaceholder: describePlaceholder, onInsert: insert)
            }
        }
    }
}

/// The column of an OrcaFullScreenDialog, which fills its window over the
/// window's colour: a navigation stack, with the navigation bar that
/// FullScreenDialogTopBar in the content fills. The content keeps to the safe
/// area, as the column's windowInsetsPadding does. The dialog presents it on
/// a phone's whole screen and in its sheet on a larger window, and gives it
/// its size; it sets no presentation of its own.
struct FullScreenDialog<Content: View>: View {
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let colors = theme.colors
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(colors.window)
        }
        .tint(colors.accent)
    }
}

/// A full-screen dialog's caption with Cancel and OK (DialogButtons): a bar over
/// a phone's screen, and the title bar of the dialog's window on a larger one
/// (OrcaFullScreenDialog), where no system bar is under it to pad.
///
/// The navigation bar of its FullScreenDialog, in the tab bar's colours as the
/// Android bar: the title in up to two lines, Cancel at the start where the
/// Android bar has its close icon, and OK (`okText`) at the end. It draws
/// nothing in the content itself.
struct FullScreenDialogTopBar: View {
    private let title: String
    private let okEnabled: Bool
    private let onCancel: () -> Void
    private let onOk: () -> Void
    private let okText: String?
    private let showOk: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(title: String, okEnabled: Bool, onCancel: @escaping () -> Void, onOk: @escaping () -> Void, okText: String? = nil, showOk: Bool = true) {
        self.title = title
        self.okEnabled = okEnabled
        self.onCancel = onCancel
        self.onOk = onOk
        self.okText = okText
        self.showOk = showOk
    }

    var body: some View {
        let colors = theme.colors
        Color.clear
            .frame(height: 0)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(colors.tabBar, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .foregroundStyle(colors.onTabBar)
                        .font(theme.typography.head15)
                        // The key of the G-code follows a long caption.
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                }
                // The bar is dark in the light theme too, where iOS would write its buttons in the dark text colour.
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) {
                        Text(catalog.translate("Cancel")).foregroundStyle(colors.onTabBar)
                    }
                }
                if showOk {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(action: onOk) {
                            Text(okText ?? catalog.translate("OK")).foregroundStyle(colors.onTabBar.opacity(okEnabled ? 1 : 0.4))
                        }
                        .disabled(!okEnabled)
                    }
                }
            }
    }
}

/// m_gcode_editor: the G-code in the code font.
///
/// iOS's text editor, which keeps the cursor in view itself: the Android
/// version scrolls to it after a placeholder is written in.
private struct GcodeEditor: View {
    /// The value and onValueChange, as a binding: the text view changes the
    /// text and then the selection, and each change takes the value the other
    /// left.
    @Binding var value: TextFieldValue
    let focus: FocusState<Bool>.Binding
    // Body13's size in FontFamily.Monospace, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 13
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        TextEditor(
            text: Binding(get: { value.text }, set: { value = TextFieldValue($0, value.selection) }),
            selection: Binding(
                get: { editorSelection(value) },
                set: { selection in value = TextFieldValue(value.text, editorRange(selection, value.text)) }
            )
        )
        .font(.system(size: fontSize, design: .monospaced))
        .foregroundStyle(colors.text)
        .tint(colors.accent)
        .scrollContentBackground(.hidden)
        .autocorrectionDisabled()
        #if os(iOS)
        .textInputAutocapitalization(.never)
        #endif
        .focused(focus)
        // The text view's own inset leaves the rest of the padding at its sides.
        .padding(.horizontal, editorPadding - 5)
        .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
        .padding(8)
    }
}

/// The selection of the editor as SwiftUI's text view takes it.
private func editorSelection(_ value: TextFieldValue) -> TextSelection? {
    let text = value.text
    let start = String.Index(utf16Offset: value.selection.min, in: text)
    if value.selection.collapsed { return TextSelection(insertionPoint: start) }
    return TextSelection(range: start..<String.Index(utf16Offset: value.selection.max, in: text))
}

/// The UTF-16 range of the text view's selection in `text`.
private func editorRange(_ selection: TextSelection?, _ text: String) -> TextRange {
    guard let selection else { return TextRange(text.utf16.count) }
    switch selection.indices {
    case .selection(let range):
        return TextRange(range.lowerBound.utf16Offset(in: text), range.upperBound.utf16Offset(in: text))
    case .multiSelection(let ranges):
        guard let range = ranges.ranges.first else { return TextRange(text.utf16.count) }
        return TextRange(range.lowerBound.utf16Offset(in: text), range.upperBound.utf16Offset(in: text))
    @unknown default:
        return TextRange(text.utf16.count)
    }
}

/// The add button between the list and the editor ("add_copies").
private struct AddPlaceholderButton: View {
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        OrcaIconButton(
            .addCopies,
            contentDescription: catalog.translate("Add selected placeholder to G-code"),
            onClick: onClick,
            enabled: enabled,
            tint: nil
        )
    }
}

/// What the list keeps while the dialog is open: the expanded groups, the search, the chosen placeholder.
@MainActor
@Observable
private final class PlaceholderBrowserState {
    var expanded: Set<Int>
    var query = ""
    var selected: Int?

    init(_ tree: GcodePlaceholderTree) {
        expanded = tree.initiallyExpanded
    }
}

/// The list as a sheet over the editor of a phone, with the description and the
/// add button under it; a narrow window of a tablet opens it as a dialog.
///
/// On a phone a bottom sheet at the whole screen, the list taking what the
/// description and the button leave; on a larger window a dialog in its
/// middle, the list up to 440 points high. EditGcodeContent presents it.
private struct PlaceholderSheet: View {
    let tree: GcodePlaceholderTree
    let browser: PlaceholderBrowserState
    let describePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    let onInsert: (Int) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Built-in placeholders (Double click item to add to G-code)") + ":")
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body13)
                .padding(.horizontal, 16)
            PlaceholderBrowser(tree: tree, browser: browser, onInsert: onInsert)
                .sheetListHeight(max: 440)
            HStack(alignment: .top, spacing: 0) {
                PlaceholderDescription(tree: tree, browser: browser, describePlaceholder: describePlaceholder)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer()
                    .frame(width: 8)
                OrcaButton(
                    catalog.translate("Add"),
                    onClick: { browser.selected.map(onInsert) },
                    enabled: browser.selected != nil,
                    icon: .addCopies
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

/// m_search_bar and m_params_list: the search, and the groups with their placeholders.
private struct PlaceholderBrowser: View {
    let tree: GcodePlaceholderTree
    let browser: PlaceholderBrowserState
    let onInsert: (Int) -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrcaTextField(
                browser.query,
                onValueChange: { browser.query = $0 },
                trailing: {
                    if browser.query.isEmpty {
                        // The field's end without anything there.
                        Color.clear
                            .frame(width: 8, height: 0)
                    } else {
                        OrcaIconButton(.imTextSearchClose, contentDescription: catalog.translate("Clear"), onClick: { browser.query = "" })
                    }
                },
                hint: catalog.translate("Search G-code placeholders")
            )
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            let rows = tree.rows(browser.expanded, browser.query)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows, id: \.index) { row in
                        PlaceholderRow(tree: tree, browser: browser, row: row, onInsert: onInsert)
                    }
                }
            }
        }
    }
}

private struct PlaceholderRow: View {
    let tree: GcodePlaceholderTree
    let browser: PlaceholderBrowserState
    let row: GcodePlaceholderTree.Row
    let onInsert: (Int) -> Void
    // Body13's size in FontFamily.Monospace, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 13
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let node = tree.nodes[row.index]
        let group = tree.isGroup(row.index)
        let open = browser.expanded.contains(row.index) || !browser.query.isEmpty
        let text = group ? catalog.format(node.label) : node.text
        let line = HStack(alignment: .center, spacing: 0) {
            ZStack {
                if group {
                    OrcaIconView(.hmsArrow, tint: colors.textSide, size: 12)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
            }
            .frame(width: 16, height: 16)
            if let icon = OrcaIcon.image(node.icon) {
                OrcaIconView(image: icon, size: 16)
                    .padding(.leading, 4)
            }
            Text(highlighted(text, row.highlight, colors.accent))
                .foregroundStyle(colors.text)
                .font(group ? theme.typography.head13 : .system(size: fontSize, design: .monospaced))
                .padding(.leading, 6)
        }
        .padding(.leading, 12 + 16 * CGFloat(row.depth))
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .background(browser.selected == row.index ? colors.accentSelected : Color.clear)
        .contentShape(Rectangle())
        // combinedClickable(onClick, onDoubleClick): the row ripples; a placeholder's
        // second tap inserts it, after the first has chosen it.
        if group {
            Button {
                if browser.expanded.contains(row.index) { browser.expanded.remove(row.index) } else { browser.expanded.insert(row.index) }
            } label: { line }
                .buttonStyle(.clickable)
        } else {
            Button { browser.selected = row.index } label: { line }
                .buttonStyle(.clickable)
                .simultaneousGesture(
                    TapGesture(count: 2).onEnded {
                        browser.selected = row.index
                        onInsert(row.index)
                    }
                )
        }
    }

    /// The part of `text` a search matched, in white on the accent colour.
    private func highlighted(_ text: String, _ range: ClosedRange<Int>?, _ accent: Color) -> AttributedString {
        guard let range, range.upperBound < text.utf16.count else { return AttributedString(text) }
        var style = AttributeContainer()
        style.backgroundColor = accent
        style.foregroundColor = Color.white
        return annotatedString(text, [TextSpan(range.lowerBound..<range.upperBound + 1, style)])
    }
}

/// m_param_label and m_param_description: the label and the type of the chosen
/// placeholder, and what its definition says about it.
private struct PlaceholderDescription: View {
    let tree: GcodePlaceholderTree
    let browser: PlaceholderBrowserState
    let describePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    @State private var info: GcodePlaceholderInfo?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let selected = browser.selected
        let described = info
        let label: String = if let selected {
            if let described {
                described.undefined ? "Undef optptr" : "\(catalog.format(described.label).ifEmpty(tree.nodes[selected].key))\n(\(described.type))"
            } else {
                tree.nodes[selected].key
            }
        } else {
            catalog.translate("Select placeholder")
        }
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .foregroundStyle(colors.text)
                .font(theme.typography.head13)
            if let description = described?.description, !description.isEmpty {
                ScrollingColumn(maxHeight: 120) {
                    Text(catalog.format(description))
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                }
                .padding(.top, 6)
            }
        }
        .task(id: selected) {
            info = nil
            if let selected {
                let described = await describePlaceholder(tree.nodes[selected].key, tree.inPresets(selected))
                if Task.isCancelled { return }
                info = described
            }
        }
    }
}

/// Between the editor's frame and its text.
private let editorPadding: CGFloat = 8

/// From this width on the list stays beside the editor, as in the desktop dialog.
private let wideLayout: CGFloat = 720
