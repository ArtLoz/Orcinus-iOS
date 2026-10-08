// Port of :core:ui settings/UnsavedChangesDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What the unsaved-changes dialog asks of the app (UnsavedChangesDialog's buttons).
public final class PresetChangeActions: @unchecked Sendable {
    public let resolve: (PresetChangeAction) -> Void
    public let save: (PresetSave) -> Void
    public let cancel: () -> Void

    public init(resolve: @escaping (PresetChangeAction) -> Void, save: @escaping (PresetSave) -> Void, cancel: @escaping () -> Void) {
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
            onTransfer: { actions.resolve(.transfer) },
            onDiscard: { actions.resolve(.discard) },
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
/// before and after it, in the page and group of its setting.
///
/// A sheet, shown while `change` is set, that a swipe does not close, as the
/// Android dialog takes no tap outside it: Cancel at the start of its bar,
/// Discard at its end, and Save and Transfer under the changes. "Use Modified
/// Value" is iOS's alert over it, the name of the preset a sheet over it.
public struct UnsavedChangesDialog: ViewModifier {
    let change: PendingPresetChange?
    let presetName: String
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onTransfer: () -> Void
    let onDiscard: () -> Void
    let onSave: (PresetSave) -> Void
    let onCancel: () -> Void

    public init(
        change: PendingPresetChange?,
        presetName: String,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onTransfer: @escaping () -> Void,
        onDiscard: @escaping () -> Void,
        onSave: @escaping (PresetSave) -> Void,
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
        onTransfer: @escaping () -> Void,
        onDiscard: @escaping () -> Void,
        onSave: @escaping (PresetSave) -> Void,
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
    let onTransfer: () -> Void
    let onDiscard: () -> Void
    let onSave: (PresetSave) -> Void
    let onCancel: () -> Void
    @State private var saving = false
    @State private var droppingVariants = false
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        // Tab::may_discard_current_dirty_preset() with no_transfer_variant: the
        // message box only informs, and the Transfer goes on however it closes.
        let proceed = {
            droppingVariants = false
            onTransfer()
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
                ForEach(change.changes.indices, id: \.self) { index in
                    PresetChangeRow(change: change.changes[index])
                }
            }
            OrcaLink(catalog.translate("Help")) {
                if let url = URL(string: transferDiscardHelp) { openURL(url) }
            }
            VStack(alignment: .trailing, spacing: 8) {
                // UnsavedChangesDialog::save(): only a preset that cannot be overwritten asks a name.
                OrcaButton(
                    catalog.translate("Save"),
                    onClick: { if change.saveCanOverwrite { onSave(PresetSave(name: change.saveName)) } else { saving = true } },
                    style: .regular
                )
                if change.canTransfer {
                    OrcaButton(
                        catalog.translate("Transfer"),
                        onClick: { if change.transferDropsVariants { droppingVariants = true } else { onTransfer() } },
                        style: .regular
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 8)
        }
        .interactiveDismissDisabled()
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
                onSave(save)
            },
            onDismiss: { saving = false }
        )
    }
}

/// The HyperLink "Help" of UnsavedChangesDialog::build() for a preset that is switched.
private let transferDiscardHelp = "https://www.orcaslicer.com/wiki/transfer_discard_changes"

/// One changed value: where its setting sits, and the value before and after.
/// A value too long for the row is cut short (DiffViewCtrl::Append()), and the
/// row opens FullCompareDialog on it, as the desktop tree's right click does.
struct PresetChangeRow: View {
    let change: PresetChange
    @State private var comparing = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(change: PresetChange) {
        self.change = change
    }

    var body: some View {
        let colors = theme.colors
        let label = catalog.format(change.label)
        let oldValue = catalog.format(change.oldValue)
        let newValue = catalog.format(change.newValue)
        let long = FullCompare.isLong(oldValue, newValue)
        let row = VStack(alignment: .leading, spacing: 0) {
            Text([catalog.format(change.category), catalog.format(change.group)].filter { !$0.isEmpty }.joined(separator: " • "))
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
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
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        Group {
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
