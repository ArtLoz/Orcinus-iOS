// Port of :core:ui settings/ExtruderSyncDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// Tab::m_extruder_sync: the copy button beside the extruder switch, which
/// copies the values changed for the switch's selection to the other
/// extruders, or to a filament's other nozzle variants (Tab::sync_excluder()).
/// Its tooltip says what it does, or, while it is disabled, why (the tooltip of
/// the box around it).
struct ExtruderSyncButton: View {
    let ui: SettingsTabUi
    let enabled: Bool
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        OrcaIconButton(
            .extruderSync,
            contentDescription: catalog.translate(
                enabled
                    ? "Synchronize the modification of parameters to the corresponding parameters of another extruder."
                    : "Synchronization of different extruder drives or nozzle volume types is not supported."
            ),
            onClick: {
                let kind = ui.state.kind
                ui.scope.launch { @MainActor in
                    // Fewer than two columns: sync_excluder() returns before its dialog.
                    if case .success(let success) = await ui.actions.extruderSync(kind), success.sync.columns.count >= 2 {
                        ui.extruderSync = success.sync
                    } else {
                        ui.extruderSync = nil
                    }
                }
            },
            enabled: enabled,
            // The icon keeps OrcaSlicer's colours.
            tint: nil
        )
    }
}

/// UnsavedChangesDialog with SyncExtruderParams: the values the copy would
/// change, one column per extruder (or nozzle variant), the source's
/// highlighted, and a box, ticked at first, in every column whose value differs
/// from the source's. The boxes of a column, a page, a group and an option tick
/// every box under them. Yes copies the ticked values (get_sync_selection());
/// with nothing to copy, it says so instead ("No modifications need to be
/// copied.").
///
/// Shown while `sync` is set, as a sheet with No and Yes in its bar, which a
/// swipe does not close; with nothing to copy, as an alert.
struct ExtruderSyncDialog: ViewModifier {
    let sync: ExtruderSync?
    let onCopy: ([ExtruderCopy]) -> Void
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content
            // MessageDialog(plater, _L("No modifications need to be copied."), _L("Copy parameters"), wxICON_INFORMATION | wxOK)
            .dialogAlert(catalog.translate("Copy parameters"), value: sync.flatMap { $0.rows.isEmpty ? $0 : nil }) { _ in
                Button(catalog.translate("OK"), action: onDismiss)
            } message: { _ in
                Text(catalog.translate("No modifications need to be copied."))
            }
            .dialogSheet(value: sync.flatMap { $0.rows.isEmpty ? nil : $0 }, onDismissRequest: onDismiss) { sync in
                ExtruderSyncContent(sync: sync, onCopy: onCopy, onDismiss: onDismiss)
            }
    }
}

extension View {
    /// ExtruderSyncDialog while `sync` is set.
    func extruderSyncDialog(sync: ExtruderSync?, onCopy: @escaping ([ExtruderCopy]) -> Void, onDismiss: @escaping () -> Void) -> some View {
        modifier(ExtruderSyncDialog(sync: sync, onCopy: onCopy, onDismiss: onDismiss))
    }
}

private struct ExtruderSyncContent: View {
    let sync: ExtruderSync
    let onCopy: ([ExtruderCopy]) -> Void
    let onDismiss: () -> Void
    // m_sync_checks: the boxes left unticked, by copyId(); every box starts ticked.
    @State private var unticked: [String] = []
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        DialogSheet(
            catalog.format(sync.title),
            dismiss: DialogButton(catalog.translate("No"), action: onDismiss),
            confirm: DialogButton(catalog.translate("Yes")) {
                onCopy(
                    sync.rows.flatMap { row in
                        row.boxes(sync.source).filter { !unticked.contains($0.id) }.map { ExtruderCopy(key: row.key, index: $0.index) }
                    }
                )
            }
        ) {
            Text(catalog.format(sync.header))
                .font(theme.typography.body14)
                .padding(.bottom, 8)
            ExtruderSyncTable(sync: sync, unticked: unticked, onUntick: { unticked = $0 })
        }
        .interactiveDismissDisabled()
        // rememberSaveable(sync)
        .onChange(of: sync) { unticked = [] }
    }
}

/// A box of the dialog: the option's value at `index` of column `column` takes the source's.
private struct SyncBox {
    let id: String
    let column: Int
    let index: Int
}

extension ExtruderSyncRow {
    /// The boxes of a row: a target whose value differs from the source's.
    fileprivate func boxes(_ source: Int) -> [SyncBox] {
        cells.enumerated().compactMap { column, cell in
            column != source && cell.copies ? SyncBox(id: "\(key)#\(cell.index)", column: column, index: cell.index) : nil
        }
    }
}

/// A line of the table: the header, a page, a group, or an option of the copy.
private struct SyncLine {
    let label: String
    let style: Font
    let level: Int
    let ids: [String]
    var row: ExtruderSyncRow?
}

/// The labels a line's text keeps to, and the width of a value column.
private let syncLabelWidth: CGFloat = 168
private let syncValueWidth: CGFloat = 112

private let syncLevelIndent: CGFloat = 6

/// UnsavedChangesDialog::update_list(params): the labels stay on the left, and
/// the columns of the extruders scroll beside them.
private struct ExtruderSyncTable: View {
    let sync: ExtruderSync
    let unticked: [String]
    let onUntick: ([String]) -> Void
    /// Every line is as high as a check box takes, so the columns stay aligned; it grows with the text.
    @ScaledMetric(relativeTo: .body) private var syncRowHeight: CGFloat = 48
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let lines = lines
        ScrollingColumn(maxHeight: 360) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lines.indices, id: \.self) { index in
                        let line = lines[index]
                        HStack(alignment: .center, spacing: 0) {
                            AllCheckBox(ids: line.ids, unticked: unticked, onUntick: onUntick, label: line.label)
                            Text(line.label)
                                .foregroundStyle(line.level == 1 ? colors.textSide : colors.text)
                                .font(line.style)
                                .lineLimit(2)
                                .accessibilityAddTraits(line.row == nil ? .isHeader : [])
                        }
                        .padding(.leading, syncLevelIndent * CGFloat(line.level))
                        .frame(height: syncRowHeight)
                    }
                }
                .frame(width: syncLabelWidth, alignment: .leading)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(sync.columns.indices, id: \.self) { column in
                            VStack(alignment: .leading, spacing: 0) {
                                ColumnHeader(sync: sync, column: column, unticked: unticked, onUntick: onUntick)
                                    .frame(height: syncRowHeight)
                                ForEach(lines.indices.dropFirst(), id: \.self) { index in
                                    ValueCell(sync: sync, line: lines[index], column: column, unticked: unticked, onUntick: onUntick)
                                        .frame(height: syncRowHeight)
                                }
                            }
                            .frame(width: syncValueWidth, alignment: .leading)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
            .padding(.bottom, 4)
        }
    }

    /// The rows come in the order of the tab, a page's and a group's together.
    private var lines: [SyncLine] {
        let typography = theme.typography
        let ids: ([ExtruderSyncRow]) -> [String] = { rows in rows.flatMap { $0.boxes(sync.source).map(\.id) } }
        var lines = [SyncLine(label: catalog.translate("Settings"), style: typography.body13, level: 0, ids: ids(sync.rows))]
        for (category, categoryRows) in LinkedHashMap(grouping: sync.rows, by: \.category) {
            lines.append(SyncLine(label: catalog.format(category), style: typography.head13, level: 0, ids: ids(categoryRows)))
            for (group, groupRows) in LinkedHashMap(grouping: categoryRows, by: \.group) {
                lines.append(SyncLine(label: catalog.format(group), style: typography.head13, level: 1, ids: ids(groupRows)))
                for row in groupRows {
                    lines.append(SyncLine(label: catalog.format(row.label), style: typography.body13, level: 2, ids: ids([row]), row: row))
                }
            }
        }
        return lines
    }
}

/// The column's title, the source's highlighted, with a box over its copies when there is
/// more than one target.
private struct ColumnHeader: View {
    let sync: ExtruderSync
    let column: Int
    let unticked: [String]
    let onUntick: ([String]) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let source = column == sync.source
        let title = sync.columns[column]
        HStack(alignment: .center, spacing: 0) {
            if sync.columns.count > 2 && !source {
                AllCheckBox(
                    ids: sync.rows.flatMap { row in row.boxes(sync.source).filter { $0.column == column }.map(\.id) },
                    unticked: unticked,
                    onUntick: onUntick,
                    label: title
                )
            }
            Text(title)
                .foregroundStyle(source ? theme.colors.labelModified : theme.colors.text)
                .font(theme.typography.body13)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// What a line shows in a column: an option's value there with its box; a page or a group shows nothing.
private struct ValueCell: View {
    let sync: ExtruderSync
    let line: SyncLine
    let column: Int
    let unticked: [String]
    let onUntick: ([String]) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let source = column == sync.source
        HStack(alignment: .center, spacing: 0) {
            if let row = line.row, let cell = row.cells.getOrNull(column) {
                // The source has no box; a target that already has the value keeps the box's space.
                if !source {
                    if cell.copies {
                        let id = "\(row.key)#\(cell.index)"
                        OrcaCheckBox(
                            checked: !unticked.contains(id),
                            onCheckedChange: { tick in onUntick(tick ? unticked.filter { $0 != id } : unticked + [id]) }
                        )
                        .accessibilityLabel("\(line.label), \(sync.columns[column])")
                    } else {
                        CheckBoxSpace()
                    }
                }
                // A column without a value of this option stays empty.
                if cell.index >= 0 {
                    Text(catalog.format(cell.value))
                        .foregroundStyle(source ? theme.colors.labelModified : theme.colors.textSide)
                        .font(theme.typography.body13)
                        .lineLimit(2)
                }
            }
        }
    }
}
