// Port of :core:ui settings/UnsavedChangesDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What the unsaved-changes dialog asks of the app (UnsavedChangesDialog's
/// buttons), each with the ids of the changes whose box was left unticked: a
/// Transfer moves only the ticked ones, a Save reverts the others first.
public final class PresetChangeActions: @unchecked Sendable {
    public let resolve: (PresetChangeAction, [String]) -> Void
    public let save: (PresetSave, [String]) -> Void
    public let cancel: () -> Void

    public init(
        resolve: @escaping (PresetChangeAction, [String]) -> Void,
        save: @escaping (PresetSave, [String]) -> Void,
        cancel: @escaping () -> Void
    ) {
        self.resolve = resolve
        self.save = save
        self.cancel = cancel
    }
}

/// The dialog of the preset choice that waits, if one does: the app keeps it in
/// the plate, so whichever screen changes a preset shows it.
///
/// UnsavedChangesDialog's sheet, shown while `change` is set.
public struct PresetChangeDialog: ViewModifier {
    let change: PendingPresetChange?
    let presets: Presets?
    let actions: PresetChangeActions
    let settings: SettingsActions

    public init(change: PendingPresetChange?, presets: Presets?, actions: PresetChangeActions, settings: SettingsActions) {
        self.change = change
        self.presets = presets
        self.actions = actions
        self.settings = settings
    }

    public func body(content: Content) -> some View {
        let kind = change?.kind
        content.unsavedChangesDialog(
            change: change,
            presetName: change.map { change in change.presetName.ifEmpty(presets?.selectedLabel(change.kind) ?? "") } ?? "",
            checkName: { name in await settings.checkPresetName(kind ?? .print, name) },
            onTransfer: { unticked in actions.resolve(.transfer, unticked) },
            onDiscard: { actions.resolve(.discard, []) },
            onSave: actions.save,
            onCancel: actions.cancel
        )
    }
}

extension View {
    /// PresetChangeDialog while `change` is set.
    public func presetChangeDialog(change: PendingPresetChange?, presets: Presets?, actions: PresetChangeActions, settings: SettingsActions) -> some View {
        modifier(PresetChangeDialog(change: change, presets: presets, actions: actions, settings: settings))
    }
}

extension Presets {
    /// The preset of a kind the app has selected, as its combo box shows it.
    public func selectedLabel(_ kind: PresetKind) -> String {
        let items = switch kind {
        case .filament: filaments
        case .printer: printers
        // The settings of an object and of the plate override the process preset.
        default: processes
        }
        return items.first { $0.selected }?.label ?? ""
    }
}

/// OrcaSlicer's UnsavedChangesDialog: the preset that is left behind, or one
/// that depends on it, was modified, and the changes are saved under a name,
/// moved to the preset that is selected, or lost. Cancel selects nothing, unless
/// the dependent preset suits the new one. Every change is listed with the value
/// before and after it, under the page and group of its setting, each with a box
/// (m_option_checks) that keeps it in the Save or the Transfer; the boxes of the
/// preset, a page and a group tick every change under them.
///
/// A sheet, shown while `change` is set, that a swipe does not close, as the
/// Android dialog takes no tap outside it: Cancel at the start of its bar,
/// Discard at its end, and Save and Transfer under the changes. "Use Modified
/// Value" is iOS's alert over it, the name of the preset a sheet over it.
public struct UnsavedChangesDialog: ViewModifier {
    let change: PendingPresetChange?
    let presetName: String
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onTransfer: (_ unticked: [String]) -> Void
    let onDiscard: () -> Void
    let onSave: (PresetSave, _ unticked: [String]) -> Void
    let onCancel: () -> Void

    public init(
        change: PendingPresetChange?,
        presetName: String,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onTransfer: @escaping (_ unticked: [String]) -> Void,
        onDiscard: @escaping () -> Void,
        onSave: @escaping (PresetSave, _ unticked: [String]) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.change = change
        self.presetName = presetName
        self.checkName = checkName
        self.onTransfer = onTransfer
        self.onDiscard = onDiscard
        self.onSave = onSave
        self.onCancel = onCancel
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: change, onDismissRequest: onCancel) { change in
            UnsavedChangesContent(
                change: change,
                presetName: presetName,
                checkName: checkName,
                onTransfer: onTransfer,
                onDiscard: onDiscard,
                onSave: onSave,
                onCancel: onCancel
            )
        }
    }
}

extension View {
    /// UnsavedChangesDialog while `change` is set.
    public func unsavedChangesDialog(
        change: PendingPresetChange?,
        presetName: String,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onTransfer: @escaping (_ unticked: [String]) -> Void,
        onDiscard: @escaping () -> Void,
        onSave: @escaping (PresetSave, _ unticked: [String]) -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        modifier(
            UnsavedChangesDialog(
                change: change,
                presetName: presetName,
                checkName: checkName,
                onTransfer: onTransfer,
                onDiscard: onDiscard,
                onSave: onSave,
                onCancel: onCancel
            )
        )
    }
}

private struct UnsavedChangesContent: View {
    let change: PendingPresetChange
    let presetName: String
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onTransfer: (_ unticked: [String]) -> Void
    let onDiscard: () -> Void
    let onSave: (PresetSave, _ unticked: [String]) -> Void
    let onCancel: () -> Void
    @State private var saving = false
    @State private var droppingVariants = false
    // The changes whose box is unticked; every box starts ticked (check->SetValue(true)).
    @State private var unticked: [String] = []
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        // Tab::may_discard_current_dirty_preset() with no_transfer_variant: the
        // message box only informs, and the Transfer goes on however it closes.
        let proceed = {
            droppingVariants = false
            onTransfer(unticked)
        }
        let copy = catalog.translate("Copy", context: "PresetName")
        DialogSheet(
            catalog.translate("Transfer or discard changes"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onCancel),
            confirm: DialogButton(catalog.translate("Discard"), action: onDiscard)
        ) {
            Text(catalog.format(OrcaText(msgid: "You have changed some settings of preset \"%1%\".", args: [presetName])))
                .font(theme.typography.body14)
            Text(
                catalog.translate(
                    change.canTransfer
                        ? "\nYou can save or discard the preset values you have modified, or choose to transfer the values you have modified to the new preset."
                        : "\nYou can save or discard the preset values you have modified."
                )
            )
            .foregroundStyle(colors.textSide)
            .font(theme.typography.body13)
            .padding(.bottom, 8)
            ScrollingColumn(maxHeight: 320) {
                presetChangeItems([(change.kind, change.changes)], unticked: unticked, onUntick: { unticked = $0 })
            }
            OrcaLink(catalog.translate("Help")) {
                if let url = URL(string: transferDiscardHelp) { openURL(url) }
            }
            VStack(alignment: .trailing, spacing: 8) {
                // UnsavedChangesDialog::save(): only a preset that cannot be overwritten asks a name.
                OrcaButton(
                    catalog.translate("Save"),
                    onClick: { if change.saveCanOverwrite { onSave(PresetSave(name: change.saveName), unticked) } else { saving = true } },
                    style: .regular
                )
                if change.canTransfer {
                    OrcaButton(
                        catalog.translate("Transfer"),
                        // Tab::may_discard_current_dirty_preset(): the warning is for a selected change of the variants.
                        onClick: {
                            if change.transferDropped.contains(where: { !unticked.contains($0) }) { droppingVariants = true } else { onTransfer(unticked) }
                        },
                        style: .regular
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 8)
        }
        .interactiveDismissDisabled()
        // rememberSaveable(change.changes)
        .onChange(of: change.changes) { unticked = [] }
        .dialogAlert(catalog.translate("Use Modified Value"), isPresented: droppingVariants) {
            Button(catalog.translate("OK"), action: proceed)
        } message: {
            Text(
                catalog.translate(
                    "Switching to a printer with different extruder types or numbers will discard or reset changes to extruder or multi-nozzle-related parameters."
                )
            )
        }
        .savePresetDialog(
            isPresented: saving,
            kind: change.kind,
            suggestedName: change.saveNameCopySuffix ? "\(change.saveName) - \(copy)" : change.saveName,
            checkName: checkName,
            onSave: { save in
                saving = false
                onSave(save, unticked)
            },
            onDismiss: { saving = false }
        )
    }
}

/// The HyperLink "Help" of UnsavedChangesDialog::build() for a preset that is switched.
private let transferDiscardHelp = "https://www.orcaslicer.com/wiki/transfer_discard_changes"

/// The change of the extruder count, which has no box: the per-extruder values follow it.
private let extrudersCount = "extruders_count"

/// How far each level of the list (the preset, a page, a group, a change) stands in from the one above.
private let levelIndent: CGFloat = 8

/// UnsavedChangesDialog::update_list(): under the table's "Settings" header,
/// whose box ticks every change, the changes of each preset in `presets` (the
/// one that is switched, or every modified one for a project), the presets'
/// types in presetTypeOrder, each under its type, page and group, each
/// level with a box over every change under it, and every change with its own
/// box, identified by `box`. Pages and groups are grouped by name, not by
/// adjacency, in the order they first come.
///
/// LazyListScope.presetChangeItems(): the rows, each with Kotlin's key as its
/// id, for the dialog's ScrollingColumn.
@MainActor
func presetChangeItems(
    _ presets: [(PresetKind, [PresetChange])],
    unticked: [String],
    onUntick: @escaping ([String]) -> Void,
    box: @escaping (PresetKind, PresetChange) -> String = { _, change in change.id }
) -> some View {
    PresetChangeItems(presets: presets, unticked: unticked, onUntick: onUntick, box: box)
}

/// A row of the list, under Kotlin's key.
private struct PresetChangeItem: Identifiable {
    enum Row {
        case header(label: String, ids: [String], level: Int, style: Font, color: Color?)
        /// A change, and its box's id; nil for the extruder count, which has none.
        case change(PresetChange, box: String?)
    }

    let id: String
    let row: Row
}

private struct PresetChangeItems: View {
    let presets: [(PresetKind, [PresetChange])]
    let unticked: [String]
    let onUntick: ([String]) -> Void
    let box: (PresetKind, PresetChange) -> String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        ForEach(items) { item in
            switch item.row {
            case .header(let label, let ids, let level, let style, let color):
                ChangeHeaderRow(label: label, ids: ids, unticked: unticked, onUntick: onUntick, level: level, style: style, color: color)
            case .change(let change, let id):
                PresetChangeRow(change: change, place: false) {
                    if let id {
                        OrcaCheckBox(
                            checked: !unticked.contains(id),
                            onCheckedChange: { tick in onUntick(tick ? unticked.filter { $0 != id } : unticked + [id]) }
                        )
                        .accessibilityLabel(catalog.format(change.label))
                    } else {
                        CheckBoxSpace()
                    }
                }
                .padding(.leading, levelIndent * 3)
            }
        }
    }

    private var items: [PresetChangeItem] {
        let colors = theme.colors
        let typography = theme.typography
        let ordered = presets.stableSorted { presetTypeOrder.firstIndex(of: $0.0) ?? presetTypeOrder.count }
        let ids: (PresetKind, [PresetChange]) -> [String] = { kind, changes in
            changes.filter { $0.id != extrudersCount }.map { box(kind, $0) }
        }
        // The header's tick-all box (header_checks, column -1).
        var items = [
            PresetChangeItem(
                id: "settings",
                row: .header(
                    label: catalog.translate("Settings"),
                    ids: ordered.flatMap { kind, changes in ids(kind, changes) },
                    level: 0,
                    style: typography.head13,
                    color: colors.textSide
                )
            ),
        ]
        for (kind, changes) in ordered {
            var sections: LinkedHashMap<[OrcaText], LinkedHashMap<[OrcaText], [PresetChange]>> = [:]
            for preset in changes { sections[preset.category, default: [:]][preset.group, default: []].append(preset) }
            // emit_type_header(): the preset's type, whose box ticks every change of it; other types get none.
            if let label = typeHeader(kind) {
                items.append(
                    PresetChangeItem(
                        id: "type:\(kind)",
                        row: .header(label: catalog.translate(label), ids: ids(kind, changes), level: 0, style: typography.head14, color: nil)
                    )
                )
            }
            for (section, (category, groups)) in sections.enumerated() {
                items.append(
                    PresetChangeItem(
                        id: "category:\(kind):\(section)",
                        row: .header(
                            label: catalog.format(category),
                            ids: ids(kind, groups.flatMap { $0.value }),
                            level: 1,
                            style: typography.head13,
                            color: nil
                        )
                    )
                )
                for (group, (name, rows)) in groups.enumerated() {
                    items.append(
                        PresetChangeItem(
                            id: "group:\(kind):\(section):\(group)",
                            row: .header(label: catalog.format(name), ids: ids(kind, rows), level: 2, style: typography.head13, color: colors.textSide)
                        )
                    )
                    for row in rows {
                        items.append(PresetChangeItem(id: "change:\(kind):\(row.id)", row: .change(row, box: row.id == extrudersCount ? nil : box(kind, row))))
                    }
                }
            }
        }
        return items
    }
}

/// PRESET_TYPE_ORDER of UnsavedChangesDialog.cpp, by which the list sorts the presets' types.
private let presetTypeOrder: [PresetKind] = [.printer, .filament, .print]

/// emit_type_header()'s labels; nil for a preset of another type, which gets no header.
private func typeHeader(_ kind: PresetKind) -> String? {
    switch kind {
    case .print: "Process settings"
    case .filament: "Material settings"
    case .printer: "Printer settings"
    default: nil
    }
}

/// A preset type, a page or a group, with its box over the changes `ids` under it.
/// Without a `color` it is in the theme's text colour.
private struct ChangeHeaderRow: View {
    let label: String
    let ids: [String]
    let unticked: [String]
    let onUntick: ([String]) -> Void
    let level: Int
    let style: Font
    let color: Color?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            AllCheckBox(ids: ids, unticked: unticked, onUntick: onUntick, label: label)
            Text(label)
                .foregroundStyle(color ?? theme.colors.text)
                .font(style)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.leading, levelIndent * CGFloat(level))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// UnsavedChangesDialog::add_all_check(): a box over several boxes, ticked when
/// they all are, half when some are, which ticks them all, or unticks them all
/// when they all were. A box over a single one would only repeat it, so it keeps
/// only its space (all->Show(cells.size() > 1)).
///
/// `label` names the box to VoiceOver.
struct AllCheckBox: View {
    let ids: [String]
    let unticked: [String]
    let onUntick: ([String]) -> Void
    let label: String

    var body: some View {
        if ids.count <= 1 {
            CheckBoxSpace()
        } else {
            let ticked = ids.count { !unticked.contains($0) }
            OrcaCheckBox(
                checked: ticked == ids.count ? true : ticked == 0 ? false : nil,
                onCheckedChange: { tick in
                    onUntick(tick ? unticked.filter { !ids.contains($0) } : Array(LinkedHashSet(unticked + ids)))
                }
            )
            .accessibilityLabel(label)
        }
    }
}

/// The space of a check box that is not shown (wxRESERVE_SPACE_EVEN_IF_HIDDEN).
struct CheckBoxSpace: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Color.clear
            .frame(width: theme.dimensions.checkBox, height: theme.dimensions.checkBox)
            .orcaMinimumTouchTarget()
            .accessibilityHidden(true)
    }
}

/// One changed value: where its setting sits (`place`), and the value before
/// and after, after `leading`, the change's box in UnsavedChangesDialog. A value
/// too long for the row is cut short (DiffViewCtrl::Append()), and the row opens
/// FullCompareDialog on it, as the desktop tree's right click does.
struct PresetChangeRow<Leading: View>: View {
    let change: PresetChange
    let place: Bool
    let leading: Leading
    @State private var comparing = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(change: PresetChange, place: Bool = true, @ViewBuilder leading: () -> Leading) {
        self.change = change
        self.place = place
        self.leading = leading()
    }

    var body: some View {
        let colors = theme.colors
        let label = catalog.format(change.label)
        let oldValue = catalog.format(change.oldValue)
        let newValue = catalog.format(change.newValue)
        let long = FullCompare.isLong(oldValue, newValue)
        let row = VStack(alignment: .leading, spacing: 0) {
            if place {
                Text([catalog.format(change.category), catalog.format(change.group)].filter { !$0.isEmpty }.joined(separator: " • "))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
            }
            Text(label)
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
            Text(FullCompare.shortValue(oldValue) + "  →  " + FullCompare.shortValue(newValue))
                .foregroundStyle(colors.labelModified)
                .font(theme.typography.body13)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
                .padding(.top, 6)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        HStack(alignment: .center, spacing: 0) {
            leading
            if long {
                Button { comparing = true } label: { row }
                    .buttonStyle(.orcaPlain)
                    .accessibilityHint(CoreUIStrings.fullCompare)
            } else {
                row
            }
        }
        // The headers of UnsavedChangesDialog's value columns.
        .fullCompareDialog(
            optionName: comparing ? label : nil,
            oldValue: oldValue,
            newValue: newValue,
            oldHeader: catalog.translate("Old Value"),
            newHeader: catalog.translate("New Value"),
            onDismiss: { comparing = false }
        )
    }
}

extension PresetChangeRow where Leading == EmptyView {
    init(change: PresetChange, place: Bool = true) {
        self.init(change: change, place: place) { EmptyView() }
    }
}
