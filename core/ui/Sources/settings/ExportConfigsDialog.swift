// Port of :core:ui settings/ExportConfigsDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// OrcaSlicer's ExportConfigsDialog, which its Export Preset Bundle opens: what
/// to write — a printer with everything it prints with, a filament, or the
/// presets of one kind as an archive — and which printers or filaments go into
/// it. The folder is asked for afterwards, as the desktop app asks for it when
/// the dialog is accepted.
///
/// Shown while `isPresented`: on a phone a cover of the whole screen, on a
/// larger window a sheet of 640 × 680 points in its middle, with Cancel and OK
/// in its bar; on a larger window a swipe down, or a tap beside it, closes it.
public struct ExportConfigsDialog: ViewModifier {
    let isPresented: Bool
    let loadOptions: @MainActor (ConfigExportKind) async -> ConfigExportOptionsOutcome
    let onExport: (ConfigExportKind, [String]) -> Void
    let onDismiss: () -> Void

    public init(
        isPresented: Bool,
        loadOptions: @escaping @MainActor (ConfigExportKind) async -> ConfigExportOptionsOutcome,
        onExport: @escaping (ConfigExportKind, [String]) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.isPresented = isPresented
        self.loadOptions = loadOptions
        self.onExport = onExport
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        // ExportConfigsDialog::ExportConfigsDialog(): SetSize(FromDIP(600), FromDIP(600)), with room for touch.
        content.orcaFullScreenDialog(isPresented: isPresented, onDismissRequest: onDismiss, width: 640, height: 680) {
            ExportConfigsContent(loadOptions: loadOptions, onExport: onExport, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// ExportConfigsDialog while `isPresented`.
    public func exportConfigsDialog(
        isPresented: Bool,
        loadOptions: @escaping @MainActor (ConfigExportKind) async -> ConfigExportOptionsOutcome,
        onExport: @escaping (ConfigExportKind, [String]) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(ExportConfigsDialog(isPresented: isPresented, loadOptions: loadOptions, onExport: onExport, onDismiss: onDismiss))
    }
}

private struct ExportConfigsContent: View {
    let loadOptions: @MainActor (ConfigExportKind) async -> ConfigExportOptionsOutcome
    let onExport: (ConfigExportKind, [String]) -> Void
    let onDismiss: () -> Void
    @State private var kind = ConfigExportKind.printerBundle
    @State private var outcome: ConfigExportOptionsOutcome?
    // The check boxes start empty, as the dialog opens them: remember(entries),
    // the indices of the checked ones.
    @State private var chosen = Remembered(Set<Int>())
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let entries: [ConfigExportEntry] = if case .success(let success)? = outcome { success.entries } else { [] }
        let keys: [AnyHashable?] = [entries]
        let _ = redraws
        let checked = chosen.value(keys)
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Export Preset Bundle"),
                // has_check_box_selected(): "Please select at least one printer or filament."
                okEnabled: !checked.isEmpty,
                onCancel: onDismiss,
                onOk: { onExport(kind, entries.indices.filter { checked.contains($0) }.map { entries[$0].name }) }
            )
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text(catalog.translate("Please select a preset type you want to export"))
                        .foregroundStyle(colors.text)
                        // Body13 in bold is Head13.
                        .font(theme.typography.head13)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .id("type")
                    ForEach(ConfigExportKind.allCases, id: \.self) { option in
                        Button { kind = option } label: {
                            HStack(alignment: .center, spacing: 0) {
                                OrcaRadioButton(selected: option == kind, onClick: nil)
                                Text(catalog.translate(option.label))
                                    .foregroundStyle(colors.text)
                                    .font(theme.typography.body13)
                                    .padding(.leading, 4)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.clickable)
                        .accessibilityAddTraits(option == kind ? .isSelected : [])
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Rectangle()
                            .fill(colors.separator)
                            .frame(height: 1)
                            .padding(.vertical, 8)
                        if case .success(let success)? = outcome, !success.note.isEmpty {
                            Text(catalog.translate(success.note))
                                .foregroundStyle(colors.textSide)
                                .font(theme.typography.body12)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 4)
                        }
                    }
                    .id("note")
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
                    case .success(let success)?:
                        if success.entries.isEmpty {
                            Text(CoreUIStrings.configExportEmpty)
                                .foregroundStyle(colors.textSide)
                                .font(theme.typography.body13)
                                .padding(16)
                                .id("empty")
                        }
                    }
                    ForEach(entries.indices, id: \.self) { index in
                        let entry = entries[index]
                        let on = checked.contains(index)
                        Toggle(
                            isOn: Binding(
                                get: { on },
                                set: { value in
                                    var changed = checked
                                    if value { changed.insert(index) } else { changed.remove(index) }
                                    chosen.set(changed, keys)
                                    redraws += 1
                                }
                            )
                        ) {
                            HStack(alignment: .center, spacing: 0) {
                                OrcaCheckBox(checked: on, onCheckedChange: nil)
                                Text(entry.name)
                                    .foregroundStyle(colors.text)
                                    .font(theme.typography.body13)
                                    .padding(.leading, 4)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(String(entry.count))
                                    .foregroundStyle(colors.textSide)
                                    .font(theme.typography.body12)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                        }
                        .toggleStyle(RowToggleStyle())
                    }
                }
            }
        }
        .task(id: kind) {
            outcome = nil
            let options = await loadOptions(kind)
            if Task.isCancelled { return }
            outcome = options
        }
    }
}

extension ConfigExportKind {
    /// The label of the radio button, as the dialog names the export.
    fileprivate var label: String {
        switch self {
        case .printerBundle: "Printer config bundle(.orca_printer)"
        case .filamentBundle: "Filament bundle(.orca_filament)"
        case .printerPresets: "Printer presets(.zip)"
        case .filamentPresets: "Filament presets(.zip)"
        case .processPresets: "Process presets(.zip)"
        }
    }
}
