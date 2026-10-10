// Port of :core:ui preset/PresetListSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// An entry under the list: what it can do besides choosing a preset.
private struct SheetAction: View {
    let text: String
    let icon: OrcaIconName
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Rectangle()
            .fill(colors.separator)
            .frame(height: 1)
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                OrcaIconView(icon, tint: colors.textSide, size: theme.dimensions.icon)
                Text(text)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.leading, 12)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
    }
}

private enum SheetRow: Identifiable {
    case group(Group)
    case subgroup(Subgroup)
    case entry(Entry)

    var id: String { key }

    var key: String {
        switch self {
        case .group(let row): row.key
        case .subgroup(let row): row.key
        case .entry(let row): row.key
        }
    }

    struct Group {
        let group: PresetGroup
        var key: String { "group:\(group.name)" }
    }

    struct Subgroup {
        let group: PresetGroup
        let name: String
        let msgid: Bool
        var key: String { "subgroup:\(group.name):\(name)" }
    }

    struct Entry {
        let item: PresetListItem
        var key: String { "entry:\(item.group.name):\(item.name)" }
    }
}

/// The drop-down list of an OrcaSlicer preset combo box: its sections ("User
/// presets", "System presets"), the submenus of their entries, and the selected
/// entry marked. A long list can be searched. `action` is the list's last
/// entry, such as "Select/Remove printers (system presets)". A phone shows it as
/// a bottom sheet; a larger window drops it down from the combo box of
/// `anchor`, as the desktop's PresetComboBox does.
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, a long list at all of it, under `title`; on a larger window iOS's
/// popover from the combo box of `anchor`, or without one a dialog in its
/// middle under `title`. A swipe down, or a tap beside it, is `onDismiss`.
public struct PresetListSheet: ViewModifier {
    let isPresented: Bool
    let title: String
    let items: [PresetListItem]
    let onDismiss: () -> Void
    let onChoose: (PresetListItem) -> Void
    let action: String?
    let onAction: () -> Void
    let secondAction: String?
    let onSecondAction: () -> Void
    let anchor: OrcaPickerAnchor?

    public init(
        isPresented: Bool,
        title: String,
        items: [PresetListItem],
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (PresetListItem) -> Void,
        action: String? = nil,
        onAction: @escaping () -> Void = {},
        /// A second entry under it, as the printer list has two.
        secondAction: String? = nil,
        onSecondAction: @escaping () -> Void = {},
        /// The combo box the list belongs to.
        anchor: OrcaPickerAnchor? = nil
    ) {
        self.isPresented = isPresented
        self.title = title
        self.items = items
        self.onDismiss = onDismiss
        self.onChoose = onChoose
        self.action = action
        self.onAction = onAction
        self.secondAction = secondAction
        self.onSecondAction = onSecondAction
        self.anchor = anchor
    }

    public func body(content: Content) -> some View {
        content.orcaPickerSheet(
            isPresented: isPresented,
            anchor: anchor,
            onDismissRequest: onDismiss,
            title: title,
            skipPartiallyExpanded: items.count > searchThreshold
        ) {
            PresetListContent(
                items: items,
                onChoose: onChoose,
                action: action,
                onAction: onAction,
                secondAction: secondAction,
                onSecondAction: onSecondAction
            )
        }
    }
}

extension View {
    /// PresetListSheet while `isPresented`.
    public func presetListSheet(
        isPresented: Bool,
        title: String,
        items: [PresetListItem],
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (PresetListItem) -> Void,
        action: String? = nil,
        onAction: @escaping () -> Void = {},
        secondAction: String? = nil,
        onSecondAction: @escaping () -> Void = {},
        anchor: OrcaPickerAnchor? = nil
    ) -> some View {
        modifier(
            PresetListSheet(
                isPresented: isPresented,
                title: title,
                items: items,
                onDismiss: onDismiss,
                onChoose: onChoose,
                action: action,
                onAction: onAction,
                secondAction: secondAction,
                onSecondAction: onSecondAction,
                anchor: anchor
            )
        )
    }
}

private struct PresetListContent: View {
    let items: [PresetListItem]
    let onChoose: (PresetListItem) -> Void
    let action: String?
    let onAction: () -> Void
    let secondAction: String?
    let onSecondAction: () -> Void
    @State private var search = ""
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let rows = sheetRows(items, search)
        VStack(alignment: .leading, spacing: 0) {
            if items.count > searchThreshold {
                SearchField(value: search, onValueChange: { search = $0 })
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { row in
                            switch row {
                            case .group(let row):
                                Text(groupName(row.group))
                                    .foregroundStyle(colors.accent)
                                    .font(theme.typography.head13)
                                    .padding(.leading, 16)
                                    .padding(.trailing, 16)
                                    .padding(.top, 12)
                                    .padding(.bottom, 4)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityAddTraits(.isHeader)
                            case .subgroup(let row):
                                Text(row.msgid ? catalog.translate(row.name) : row.name.ifEmpty(CoreUIStrings.unspecified))
                                    .foregroundStyle(colors.textSide)
                                    .font(theme.typography.head12)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(colors.sidebarBackground)
                            // An unsupported preset is listed but cannot be chosen (DD_ITEM_STYLE_DISABLED).
                            case .entry(let row):
                                PresetRow(item: row.item, enabled: row.item.group != .unsupported, onClick: { onChoose(row.item) })
                            }
                        }
                    }
                }
                .onAppear {
                    // rememberLazyListState(initialFirstVisibleItemIndex): the list opens on the row before the selected entry.
                    let selected = rows.firstIndex { if case .entry(let row) = $0 { row.item.selected } else { false } } ?? -1
                    let first = max(selected - 1, 0)
                    if rows.indices.contains(first) { scroll.scrollTo(rows[first].id, anchor: .top) }
                }
            }
            if let action { SheetAction(text: action, icon: .edit, onClick: onAction) }
            if let secondAction { SheetAction(text: secondAction, icon: .add, onClick: onSecondAction) }
        }
    }

    private func groupName(_ group: PresetGroup) -> String {
        switch group {
        case .project: CoreUIStrings.projectPresets
        case .user: CoreUIStrings.userPresets
        case .bundle: CoreUIStrings.bundlePresets
        case .system: CoreUIStrings.systemPresets
        case .unsupported: CoreUIStrings.unsupportedPresets
        }
    }
}

private struct PresetRow: View {
    let item: PresetListItem
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                if let color = parseColor(item.color) { FilamentColorSquare(color: color) }
                Text(item.label)
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .font(item.selected ? theme.typography.head14 : theme.typography.body14)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if item.selected {
                    OrcaIconView(.checked, tint: colors.accent, size: theme.dimensions.icon)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
            .background(item.selected ? colors.accentSelected : colors.window)
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityAddTraits(item.selected ? .isSelected : [])
    }
}

/// PresetComboBox::get_bmp(preset): the square of a filament's default colour
/// before its name, a very light one with a grey border.
private struct FilamentColorSquare: View {
    let color: Color
    @Environment(\.self) private var environment

    var body: some View {
        let resolved = color.resolve(in: environment)
        let light = resolved.red > lightChannel && resolved.green > lightChannel && resolved.blue > lightChannel
        color
            .frame(width: 16, height: 16)
            .overlay {
                if light { Rectangle().strokeBorder(Color(.sRGB, red: 0x80 / 255.0, green: 0x80 / 255.0, blue: 0x80 / 255.0), lineWidth: 1) }
            }
            .padding(.trailing, 8)
    }
}

/// A channel above 224 of 255 (clr.Red() > 224 in get_bmp()).
private let lightChannel: Float = 224 / 255

/// The sections in the combo box's order; within one, the entries of a submenu
/// together, submenus in the order their first entries come.
private func sheetRows(_ items: [PresetListItem], _ search: String) -> [SheetRow] {
    let query = search.trim()
    let shown = items.filter { query.isEmpty || $0.label.containsIgnoreCase(query) || $0.name.containsIgnoreCase(query) }
    return LinkedHashMap(grouping: shown, by: { $0.group }).flatMap { group, entries -> [SheetRow] in
        [SheetRow.group(SheetRow.Group(group: group))] + LinkedHashMap(grouping: entries, by: { $0.subgroup }).flatMap { subgroup, members -> [SheetRow] in
            let msgid = members.first!.subgroupMsgid
            let header: [SheetRow] = subgroup.isEmpty && group != .bundle ? [] : [.subgroup(SheetRow.Subgroup(group: group, name: subgroup, msgid: msgid))]
            return header + members.map { .entry(SheetRow.Entry(item: $0)) }
        }
    }
}

private struct SearchField: View {
    let value: String
    let onValueChange: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            OrcaIconView(.search, tint: colors.textSide, size: theme.dimensions.iconSmall)
            ZStack(alignment: .leading) {
                if value.isEmpty {
                    Text(CoreUIStrings.search)
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body14)
                        .accessibilityHidden(true)
                }
                TextField(
                    text: Binding(get: { value }, set: { onValueChange($0) }),
                    prompt: Text(verbatim: "")
                ) { Text(CoreUIStrings.search) }
                .font(theme.typography.body14)
                .foregroundStyle(colors.text)
                .tint(colors.accent)
                .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !value.isEmpty {
                OrcaIconButton(.cross, contentDescription: CoreUIStrings.clearSearch, onClick: { onValueChange("") })
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 40)
        .background(colors.buttonBackground, in: RoundedRectangle(cornerRadius: 20, style: .circular))
    }
}

/// Lists longer than this can be searched and open at full height.
private let searchThreshold = 12
