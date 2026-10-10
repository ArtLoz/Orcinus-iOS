// Port of :core:ui settings/DiffPresetDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What DiffPresetDialog asks of the app.
public final class PresetComparisonActions: @unchecked Sendable {
    /// DiffPresetDialog::update_tree(): the presets of either side, and what they differ in.
    public let compare: @MainActor (_ left: ComparedPresets, _ right: ComparedPresets, _ showAll: Bool) async -> PresetComparisonOutcome
    /// Its Transfer button: the chosen values move into the right presets.
    public let transfer: ([PresetTransfer]) -> Void

    public init(
        compare: @escaping @MainActor (_ left: ComparedPresets, _ right: ComparedPresets, _ showAll: Bool) async -> PresetComparisonOutcome,
        transfer: @escaping ([PresetTransfer]) -> Void
    ) {
        self.compare = compare
        self.transfer = transfer
    }

    public static let none = PresetComparisonActions(
        compare: { _, _, _ in .failure(PresetComparisonOutcome.Failure(message: "")) },
        transfer: { _ in }
    )
}

/// OrcaSlicer's DiffPresetDialog, which the compare button of the process panel
/// opens: the printer, the filament and the process, each with a preset on the
/// left and one on the right, and the settings they differ in under the page and
/// the group each setting sits in. With "Transfer values from left to right" the
/// settings are picked and their values move into the right presets.
///
/// The desktop dialog is a tree with a column per value; on a phone the two
/// values of a setting sit under its name, and the tree's rows are a list's.
///
/// Shown while `isPresented`: on a phone a cover of the whole screen, on a
/// larger window a sheet of 900 × 760 points in its middle, with Cancel and,
/// while values can be picked, Transfer in its bar; on a larger window a swipe
/// down, or a tap beside it, closes it. The preset lists are bottom sheets
/// over it on a phone, and drop down from their combo boxes on a larger window.
public struct DiffPresetDialog: ViewModifier {
    let isPresented: Bool
    let actions: PresetComparisonActions
    let onDismiss: () -> Void

    public init(isPresented: Bool, actions: PresetComparisonActions, onDismiss: @escaping () -> Void) {
        self.isPresented = isPresented
        self.actions = actions
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        // DiffPresetDialog::DiffPresetDialog(): SetMinSize(80 em, 30 em), growing with its tree.
        content.orcaFullScreenDialog(isPresented: isPresented, onDismissRequest: onDismiss, width: 900, height: 760) {
            DiffPresetContent(actions: actions, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// DiffPresetDialog while `isPresented`.
    public func diffPresetDialog(isPresented: Bool, actions: PresetComparisonActions, onDismiss: @escaping () -> Void) -> some View {
        modifier(DiffPresetDialog(isPresented: isPresented, actions: actions, onDismiss: onDismiss))
    }
}

/// What the comparison is asked for.
private struct Compared: Equatable {
    let left: ComparedPresets
    let right: ComparedPresets
    let showAll: Bool
}

/// The open preset list: the kind of the combo box, and whether it is the left one.
private struct Choosing: Hashable {
    let kind: PresetKind
    let isLeft: Bool
}

private struct DiffPresetContent: View {
    let actions: PresetComparisonActions
    let onDismiss: () -> Void
    @State private var left = ComparedPresets()
    @State private var right = ComparedPresets()
    @State private var showAll = false
    @State private var useForTransfer = false
    @State private var outcome: PresetComparisonOutcome?
    // Which preset list is open: the kind of the combo box, and whether it is the left one.
    @State private var choosing: Choosing?
    // m_tree->Clear(): every row is picked again whenever the tree is built.
    @State private var picked = Remembered(PickedOptions())
    @State private var redraws = 0
    // The combo boxes the preset lists drop down from on a large window, by kind and side.
    @State private var anchors = PickerAnchors<Choosing>()
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let compared: [PresetKindComparison] = if case .success(let success)? = outcome { success.kinds } else { [] }
        let rows = diffRows(compared, catalog)
        let keys: [AnyHashable?] = [rows]
        let _ = redraws
        let picks = picked.value(keys)
        let pick: (PresetKind, [String], Bool) -> Void = { kind, ids, on in
            var changed = picks
            changed.pick(kind, ids, on)
            picked.set(changed, keys)
            redraws += 1
        }
        let different = compared.contains { !$0.changes.isEmpty }
        // enable_transfer(): the values only move into a preset the app has not
        // modified, or into the very preset it edits.
        let canTransfer = compared.allSatisfy { !$0.editedDirty || $0.edited == $0.right }
        let choosingRow = choosing.flatMap { choosing in compared.first { $0.kind == choosing.kind } }
        let anchorOf: (PresetKind, Bool) -> OrcaPickerAnchor = { kind, isLeft in anchors(Choosing(kind: kind, isLeft: isLeft)) }
        // A window wider than a phone has room for the tree's value columns beside the option's name.
        let columns = layout != .compact

        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Compare presets"),
                okEnabled: canTransfer && rows.contains { row in
                    if case .option(let option) = row { picks.isPicked(option.kind, option.change.id) } else { false }
                },
                onCancel: onDismiss,
                onOk: {
                    actions.transfer(
                        transferOrder.compactMap { kind in compared.first { $0.kind == kind }?.transfer(picks) }
                    )
                    onDismiss()
                },
                okText: catalog.translate("Transfer"),
                // m_buttons: the Transfer button shows with the check box.
                showOk: useForTransfer && different
            )
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    InfoLine(text: catalog.translate("Select presets to compare"))
                        .id("top")
                    switch outcome {
                    case nil:
                        ProgressView()
                            .tint(colors.accent)
                            .padding(16)
                            .id("loading")
                    case .failure(let failure)?:
                        Text(failure.message)
                            .foregroundStyle(colors.error)
                            .font(theme.typography.body13)
                            .padding(16)
                            .id("problem")
                    case .success?:
                        EmptyView()
                    }
                    ForEach(compared, id: \.kind) { kind in
                        ComparedPresetsRow(
                            compared: kind,
                            anchorOf: { isLeft in anchorOf(kind.kind, isLeft) },
                            onChoose: { isLeft in choosing = Choosing(kind: kind.kind, isLeft: isLeft) },
                            // The equal button: the right box selects the left preset.
                            onCopy: { right = right.with(kind.kind, kind.left) }
                        )
                    }
                    if !compared.isEmpty {
                        CheckLine(
                            text: catalog.translate("Show all presets (including incompatible)"),
                            checked: showAll,
                            onCheckedChange: { showAll = $0 }
                        )
                        .id("show-all")
                    }
                    // m_edit_sizer shows while the tree has something to transfer.
                    if different {
                        CheckLine(
                            text: catalog.translate("Transfer values from left to right"),
                            checked: useForTransfer,
                            onCheckedChange: { useForTransfer = $0 }
                        )
                        .id("transfer")
                    }
                    // update_bottom_info(): why nothing is compared, while no tree shows.
                    if let bottom = compared.last(where: { !$0.problem.isEmpty })?.problem, !different {
                        InfoLine(text: catalog.translate(bottom))
                            .id("bottom")
                    }
                    if different && useForTransfer && !canTransfer {
                        InfoLine(text: catalog.translate("You can only transfer to current active profile because it has been modified."))
                            .id("blocked")
                    }
                    ForEach(rows, id: \.key) { row in
                        switch row {
                        case .option(let option):
                            ComparedValueRow(
                                change: option.change,
                                columns: columns,
                                checked: picks.isPicked(option.kind, option.change.id),
                                onCheckedChange: useForTransfer ? { checked in pick(option.kind, [option.change.id], checked) } : nil
                            )
                        case .branch(let branch):
                            TreeRow(
                                text: branch.text,
                                level: branch.level,
                                icon: branch.icon,
                                checked: branch.ids.contains { picks.isPicked(branch.kind, $0) },
                                onCheckedChange: useForTransfer ? { checked in pick(branch.kind, branch.ids, checked) } : nil
                            )
                        }
                    }
                }
            }
        }
        .task(id: Compared(left: left, right: right, showAll: showAll)) {
            let compared = await actions.compare(left, right, showAll)
            if Task.isCancelled { return }
            outcome = compared
        }
        // The list opens in the dialog's window, so on a large window it drops
        // down from its combo box inside it.
        .presetListSheet(
            isPresented: choosingRow != nil,
            title: catalog.translate(choosing?.kind.title ?? ""),
            items: choosing.flatMap { choosing in choosingRow.map { choosing.isLeft ? $0.leftPresets : $0.rightPresets } } ?? [],
            onDismiss: { choosing = nil },
            onChoose: { item in
                guard let chosen = choosing else { return }
                choosing = nil
                if chosen.isLeft { left = left.with(chosen.kind, item.name) } else { right = right.with(chosen.kind, item.name) }
            },
            anchor: choosing.map { anchorOf($0.kind, $0.isLeft) }
        )
    }
}

/// A row of the dialog's tree, as the list shows them one after another.
private enum DiffRow: Hashable {
    /// A row that holds others: the two presets, a page of the tab, or an option group.
    case branch(Branch)

    /// One setting the presets differ in.
    case option(Option)

    var key: String {
        switch self {
        case .branch(let branch): branch.key
        case .option(let option): option.key
        }
    }

    struct Branch: Hashable {
        var key: String
        var kind: PresetKind
        var text: String
        var level: Int
        var ids: [String]
        var icon: OrcaIconName?

        init(key: String, kind: PresetKind, text: String, level: Int, ids: [String], icon: OrcaIconName? = nil) {
            self.key = key
            self.kind = kind
            self.text = text
            self.level = level
            self.ids = ids
            self.icon = icon
        }
    }

    struct Option: Hashable {
        var key: String
        var kind: PresetKind
        var change: PresetChange
    }
}

/// DiffModel: the presets of a kind, then the page, the option group and the
/// setting of every value they differ in, each row under the one it belongs to.
private func diffRows(_ compared: [PresetKindComparison], _ catalog: OrcaCatalog) -> [DiffRow] {
    var rows: [DiffRow] = []
    for kind in compared {
        if kind.changes.isEmpty { continue }
        let places = kind.changes.map { change in (catalog.format(change.category), catalog.format(change.group), change) }
        rows.append(
            .branch(
                DiffRow.Branch(
                    key: "tree:\(kind.kind)",
                    kind: kind.kind,
                    text: "\"\(kind.left)\" vs \"\(kind.right)\"",
                    level: 0,
                    ids: kind.changes.map(\.id),
                    icon: kind.kind.icon
                )
            )
        )
        for (category, inCategory) in LinkedHashMap(grouping: places, by: { $0.0 }) {
            rows.append(
                .branch(DiffRow.Branch(key: "tree:\(kind.kind):\(category)", kind: kind.kind, text: category, level: 1, ids: inCategory.map { $0.2.id }))
            )
            for (group, inGroup) in LinkedHashMap(grouping: inCategory, by: { $0.1 }) {
                rows.append(
                    .branch(DiffRow.Branch(key: "tree:\(kind.kind):\(category):\(group)", kind: kind.kind, text: group, level: 2, ids: inGroup.map { $0.2.id }))
                )
                for (_, _, change) in inGroup {
                    rows.append(.option(DiffRow.Option(key: "tree:\(kind.kind):\(change.id)", kind: kind.kind, change: change)))
                }
            }
        }
    }
    return rows
}

extension PresetKind {
    /// The tab of a preset kind, as its combo boxes are named after it.
    fileprivate var title: String {
        switch self {
        case .printer: "Printer"
        case .filament: "Filament"
        default: "Process"
        }
    }

    /// The icon of a preset kind (DiffModel::get_icon_name).
    fileprivate var icon: OrcaIconName {
        switch self {
        case .printer: .printer
        case .filament: .filament
        default: .process
        }
    }
}

/// The presets of one kind the dialog selects, with the equal button between them.
private struct ComparedPresetsRow: View {
    let compared: PresetKindComparison
    let anchorOf: (_ isLeft: Bool) -> OrcaPickerAnchor
    let onChoose: (Bool) -> Void
    let onCopy: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate(compared.kind.title))
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
                .padding(.leading, 4)
                .padding(.bottom, 2)
            HStack(alignment: .center, spacing: 0) {
                OrcaComboField(compared.leftPresets.labelOf(compared.left), onClick: { onChoose(true) })
                    .frame(maxWidth: .infinity)
                    .orcaPickerAnchor(anchorOf(true))
                OrcaIconButton(
                    !compared.problem.isEmpty ? .question : compared.changes.isEmpty ? .equal : .notEqual,
                    contentDescription: CoreUIStrings.presetCompareCopy,
                    onClick: onCopy
                )
                OrcaComboField(compared.rightPresets.labelOf(compared.right), onClick: { onChoose(false) })
                    .frame(maxWidth: .infinity)
                    .orcaPickerAnchor(anchorOf(false))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

/// A row of the tree that holds others: the presets, a page, or an option group.
private struct TreeRow: View {
    let text: String
    let level: Int
    let icon: OrcaIconName?
    let checked: Bool
    let onCheckedChange: ((Bool) -> Void)?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if let onCheckedChange {
                OrcaCheckBox(checked: checked, onCheckedChange: onCheckedChange)
            }
            if let icon {
                OrcaIconView(icon, size: theme.dimensions.iconSmall)
                    .padding(.trailing, 6)
            }
            Text(text)
                .foregroundStyle(theme.colors.text)
                // Body13 in bold is Head13.
                .font(theme.typography.head13)
        }
        .padding(EdgeInsets(top: 6, leading: CGFloat(12 + level * 12), bottom: 2, trailing: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One setting the presets differ in: its name, and the value each preset holds,
/// under the name on a phone and in `columns` beside it otherwise, as the
/// desktop tree's "Left Preset Value" and "Right Preset Value" columns. A value
/// too long for its column is cut short (DiffViewCtrl::Append()), and the row
/// opens FullCompareDialog on it (DiffViewCtrl::context_menu()).
private struct ComparedValueRow: View {
    let change: PresetChange
    let columns: Bool
    let checked: Bool
    let onCheckedChange: ((Bool) -> Void)?
    @State private var comparing = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let label = catalog.format(change.label)
        let left = catalog.format(change.oldValue)
        let right = catalog.format(change.newValue)
        let long = FullCompare.isLong(left, right)
        let row = HStack(alignment: .center, spacing: 0) {
            if let onCheckedChange {
                OrcaCheckBox(checked: checked, onCheckedChange: onCheckedChange)
            }
            if columns {
                HStack(alignment: .center, spacing: 8) {
                    Text(label)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    values(left, right)
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(label)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                    HStack(alignment: .top, spacing: 8) {
                        values(left, right)
                    }
                    .padding(.top, 2)
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 36)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        Group {
            if long {
                row
                    .onTapGesture { comparing = true }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(CoreUIStrings.fullCompare)
            } else {
                row
            }
        }
        .fullCompareDialog(
            optionName: comparing ? label : nil,
            oldValue: left,
            newValue: right,
            oldHeader: catalog.translate("Left Preset Value"),
            newHeader: catalog.translate("Right Preset Value"),
            onDismiss: { comparing = false }
        )
        Rectangle()
            .fill(colors.separator)
            .frame(height: 1)
    }

    /// The "Left Preset Value" and "Right Preset Value" columns.
    @ViewBuilder
    private func values(_ left: String, _ right: String) -> some View {
        let colors = theme.colors
        Text(FullCompare.shortValue(left))
            .foregroundStyle(colors.textLabel)
            .font(theme.typography.body12)
            .frame(maxWidth: .infinity, alignment: .leading)
        Text(FullCompare.shortValue(right))
            .foregroundStyle(colors.labelModified)
            .font(theme.typography.body12)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The lines the dialog says what it can and cannot compare in (m_top_info_line).
private struct InfoLine: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.text)
            // Body13 in bold is Head13.
            .font(theme.typography.head13)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }
}

/// A check box with its label, as the dialog puts them under the presets. The
/// whole line answers to a touch, as the label of a wxCheckBox does to a click.
private struct CheckLine: View {
    let text: String
    let checked: Bool
    let onCheckedChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onCheckedChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(text)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body13)
                    .padding(.leading, 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(RowToggleStyle())
    }
}

/// The toggle column of the tree: every row is picked while the tree stands, and
/// a row that holds others picks or drops all of them (update_children), while
/// it is on itself as long as one of them is (update_parents).
private struct PickedOptions {
    private var dropped: [String: Bool] = [:]

    func isPicked(_ kind: PresetKind, _ id: String) -> Bool { dropped["\(kind)\u{0}\(id)"] != true }

    mutating func pick(_ kind: PresetKind, _ ids: [String], _ picked: Bool) {
        for id in ids {
            dropped["\(kind)\u{0}\(id)"] = !picked
        }
    }
}

extension PresetKindComparison {
    /// DiffViewCtrl::options(): the settings of this kind the tree has picked.
    fileprivate func transfer(_ picked: PickedOptions) -> PresetTransfer {
        PresetTransfer(kind: kind, from: left, to: right, options: changes.filter { picked.isPicked(kind, $0.id) }.map(\.id))
    }
}

extension ComparedPresets {
    /// The preset the combo box of `kind` selects on this side.
    fileprivate func with(_ kind: PresetKind, _ name: String) -> ComparedPresets {
        var presets = self
        switch kind {
        case .printer: presets.printer = name
        case .filament: presets.filament = name
        default: presets.print = name
        }
        return presets
    }
}

extension Array where Element == PresetListItem {
    /// The text a preset combo box shows for a preset (PresetComboBox).
    fileprivate func labelOf(_ name: String) -> String { first { $0.name == name }?.label ?? name }
}

/// PresetBundle::types_list(): the order the transfer moves the values in.
private let transferOrder: [PresetKind] = [.printer, .print, .filament]
