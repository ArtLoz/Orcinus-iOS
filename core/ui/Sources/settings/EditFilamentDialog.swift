// Port of :core:ui settings/EditFilamentDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// OrcaSlicer's EditFilamentPresetDialog: what a filament of the user's own is
/// made of — its vendor, type and serial — and the presets under it, by the
/// printer each of them is for. A preset can be opened on the filament tab or
/// deleted, "+ Add Preset" makes one for another printer, and "Delete" deletes
/// the whole filament; the desktop dialog shows the presets as a tree, a phone
/// as a list. The presets are asked for again whenever `revision` changes.
///
/// Shown while `filamentId` is set: on a phone a cover of the whole screen, on
/// a larger window a sheet of 640 × 640 points in its middle, with Cancel in
/// its bar and Delete and OK under the list; on a larger window a swipe down,
/// or a tap beside it, is `onDismiss`. `above` is what the caller shows over
/// the dialog, such as AddFilamentPresetDialog and the question OrcaSlicer
/// asks while it deletes: iOS presents an alert or a sheet over this one only
/// from within it.
public struct EditFilamentDialog<Above: ViewModifier>: ViewModifier {
    let filamentId: String?
    let loadPresets: @MainActor (String) async -> FilamentPresetsOutcome
    let onEditPreset: (String) -> Void
    let onDeletePreset: (String) -> Void
    let onDismiss: () -> Void
    let revision: Int
    let onAddPreset: () -> Void
    let onDeleteFilament: () -> Void
    let above: Above

    public init(
        filamentId: String?,
        loadPresets: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onEditPreset: @escaping (String) -> Void,
        onDeletePreset: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        revision: Int = 0,
        onAddPreset: @escaping () -> Void = {},
        onDeleteFilament: @escaping () -> Void = {},
        above: Above
    ) {
        self.filamentId = filamentId
        self.loadPresets = loadPresets
        self.onEditPreset = onEditPreset
        self.onDeletePreset = onDeletePreset
        self.onDismiss = onDismiss
        self.revision = revision
        self.onAddPreset = onAddPreset
        self.onDeleteFilament = onDeleteFilament
        self.above = above
    }

    public func body(content: Content) -> some View {
        // EditFilamentPresetDialog::EditFilamentPresetDialog(): SetMinSize(FromDIP(600), -1), and
        // its preset tree up to 400 high (update_preset_tree()).
        content.orcaFullScreenDialog(value: filamentId, onDismissRequest: onDismiss, width: 640, height: 640) { filamentId in
            EditFilamentContent(
                filamentId: filamentId,
                loadPresets: loadPresets,
                onEditPreset: onEditPreset,
                onDeletePreset: onDeletePreset,
                onDismiss: onDismiss,
                revision: revision,
                onAddPreset: onAddPreset,
                onDeleteFilament: onDeleteFilament
            )
            // remember(filamentId): another filament starts again.
            .id(filamentId)
            .modifier(above)
        }
    }
}

extension EditFilamentDialog where Above == EmptyModifier {
    public init(
        filamentId: String?,
        loadPresets: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onEditPreset: @escaping (String) -> Void,
        onDeletePreset: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        revision: Int = 0,
        onAddPreset: @escaping () -> Void = {},
        onDeleteFilament: @escaping () -> Void = {}
    ) {
        self.init(
            filamentId: filamentId,
            loadPresets: loadPresets,
            onEditPreset: onEditPreset,
            onDeletePreset: onDeletePreset,
            onDismiss: onDismiss,
            revision: revision,
            onAddPreset: onAddPreset,
            onDeleteFilament: onDeleteFilament,
            above: EmptyModifier()
        )
    }
}

extension View {
    /// EditFilamentDialog while `filamentId` is set.
    public func editFilamentDialog(
        filamentId: String?,
        loadPresets: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onEditPreset: @escaping (String) -> Void,
        onDeletePreset: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        revision: Int = 0,
        onAddPreset: @escaping () -> Void = {},
        onDeleteFilament: @escaping () -> Void = {}
    ) -> some View {
        modifier(
            EditFilamentDialog(
                filamentId: filamentId,
                loadPresets: loadPresets,
                onEditPreset: onEditPreset,
                onDeletePreset: onDeletePreset,
                onDismiss: onDismiss,
                revision: revision,
                onAddPreset: onAddPreset,
                onDeleteFilament: onDeleteFilament
            )
        )
    }

    /// EditFilamentDialog while `filamentId` is set, with what the caller shows over it.
    public func editFilamentDialog<Above: ViewModifier>(
        filamentId: String?,
        loadPresets: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onEditPreset: @escaping (String) -> Void,
        onDeletePreset: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        revision: Int = 0,
        onAddPreset: @escaping () -> Void = {},
        onDeleteFilament: @escaping () -> Void = {},
        above: Above
    ) -> some View {
        modifier(
            EditFilamentDialog(
                filamentId: filamentId,
                loadPresets: loadPresets,
                onEditPreset: onEditPreset,
                onDeletePreset: onDeletePreset,
                onDismiss: onDismiss,
                revision: revision,
                onAddPreset: onAddPreset,
                onDeleteFilament: onDeleteFilament,
                above: above
            )
        )
    }
}

/// LaunchedEffect(filamentId, revision)
private struct PresetsKey: Hashable {
    let filamentId: String
    let revision: Int
}

private struct EditFilamentContent: View {
    let filamentId: String
    let loadPresets: @MainActor (String) async -> FilamentPresetsOutcome
    let onEditPreset: (String) -> Void
    let onDeletePreset: (String) -> Void
    let onDismiss: () -> Void
    let revision: Int
    let onAddPreset: () -> Void
    let onDeleteFilament: () -> Void
    @State private var outcome: FilamentPresetsOutcome?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let filament: FilamentPresetList? = if case .success(let success) = outcome { success.filament } else { nil }
        let presets = filament?.presets ?? []
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Edit Filament"),
                okEnabled: true,
                onCancel: onDismiss,
                onOk: onDismiss,
                showOk: false
            )
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(catalog.translate("Basic Information"))
                        InfoRow(label: catalog.translate("Vendor"), value: filament?.vendor ?? "")
                        InfoRow(label: catalog.translate("Type"), value: filament?.type ?? "")
                        InfoRow(label: catalog.translate("Serial"), value: filament?.serial ?? "")
                        SectionTitle(catalog.translate("Filament presets under this filament"))
                        // EditFilamentPresetDialog::create_add_filament_btn()
                        OrcaButton(catalog.translate("+ Add Preset"), onClick: onAddPreset, style: .regular, enabled: filament != nil)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                    }
                    .id("basic")
                    switch outcome {
                    case nil:
                        ProgressView()
                            .tint(colors.accent)
                            .padding(16)
                            .id("loading")
                    case .failure(let current)?:
                        Text(current.message)
                            .foregroundStyle(colors.error)
                            .font(theme.typography.body13)
                            .padding(16)
                            .id("problem")
                    case .success?:
                        EmptyView()
                    }
                    ForEach(presets, id: \.rowKey) { choice in
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .center, spacing: 0) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(choice.printer)
                                        .foregroundStyle(colors.text)
                                        .font(theme.typography.body13)
                                    Text(choice.preset)
                                        .foregroundStyle(colors.textSide)
                                        .font(theme.typography.body12)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                OrcaIconButton(.edit, contentDescription: catalog.translate("Edit Preset"), onClick: { onEditPreset(choice.preset) })
                                OrcaIconButton(.delete, contentDescription: catalog.translate("Delete Preset"), onClick: { onDeletePreset(choice.preset) })
                            }
                            .padding(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 4))
                            Rectangle()
                                .fill(colors.separator)
                                .frame(height: 1)
                        }
                    }
                    if filament != nil && presets.count == 1 {
                        Text(catalog.translate("Note: If the only preset under this filament is deleted, the filament will be deleted after exiting the dialog."))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                            .padding(16)
                            .id("note")
                    }
                    if filament != nil && presets.isEmpty {
                        Text(CoreUIStrings.filamentNoPresets)
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body13)
                            .padding(16)
                            .id("empty")
                    }
                }
            }
            .frame(maxHeight: .infinity)
            // EditFilamentPresetDialog::create_dialog_buttons(): "Delete" on the left, "OK".
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
            HStack(alignment: .center, spacing: 0) {
                OrcaButton(catalog.translate("Delete"), onClick: onDeleteFilament, style: .alert, enabled: filament != nil)
                Spacer(minLength: 0)
                OrcaButton(catalog.translate("OK"), onClick: onDismiss)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .task(id: PresetsKey(filamentId: filamentId, revision: revision)) {
            let answer = await loadPresets(filamentId)
            if Task.isCancelled { return }
            outcome = answer
        }
    }
}

extension FilamentPresetChoice {
    /// "preset:<printer>:<preset>", the key of the list's row.
    fileprivate var rowKey: String { "preset:\(printer):\(preset)" }
}

/// CreatePresetForPrinterDialog: a preset of the filament for another printer,
/// copied from a filament preset of the same type that printer can print with.
/// Choosing a printer offers its presets, the first one chosen.
///
/// Shown while `filamentId` is set: on a phone a cover of the whole screen, on
/// a larger window a sheet of 480 × 320 points in its middle, with Cancel and
/// OK in its bar; on a larger window a swipe down, or a tap beside it, is
/// `onDismiss`. The lists of its combo boxes are bottom sheets over it on a
/// phone, and drop down from their combo boxes on a larger window. `above` is
/// what the caller shows over the dialog, such as the question OrcaSlicer asks
/// while it adds the preset.
public struct AddFilamentPresetDialog<Above: ViewModifier>: ViewModifier {
    let filamentId: String?
    let loadSources: @MainActor (String) async -> FilamentPresetsOutcome
    let onAdd: (_ printer: String, _ preset: String) -> Void
    let onDismiss: () -> Void
    let above: Above

    public init(
        filamentId: String?,
        loadSources: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onAdd: @escaping (_ printer: String, _ preset: String) -> Void,
        onDismiss: @escaping () -> Void,
        above: Above
    ) {
        self.filamentId = filamentId
        self.loadSources = loadSources
        self.onAdd = onAdd
        self.onDismiss = onDismiss
        self.above = above
    }

    public func body(content: Content) -> some View {
        // CreatePresetForPrinterDialog: as large as its two combo boxes under their labels.
        content.orcaFullScreenDialog(value: filamentId, onDismissRequest: onDismiss, width: 480, height: 320) { filamentId in
            AddFilamentPresetContent(filamentId: filamentId, loadSources: loadSources, onAdd: onAdd, onDismiss: onDismiss)
                .modifier(above)
        }
    }
}

extension AddFilamentPresetDialog where Above == EmptyModifier {
    public init(
        filamentId: String?,
        loadSources: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onAdd: @escaping (_ printer: String, _ preset: String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.init(filamentId: filamentId, loadSources: loadSources, onAdd: onAdd, onDismiss: onDismiss, above: EmptyModifier())
    }
}

extension View {
    /// AddFilamentPresetDialog while `filamentId` is set.
    public func addFilamentPresetDialog(
        filamentId: String?,
        loadSources: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onAdd: @escaping (_ printer: String, _ preset: String) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(AddFilamentPresetDialog(filamentId: filamentId, loadSources: loadSources, onAdd: onAdd, onDismiss: onDismiss))
    }

    /// AddFilamentPresetDialog while `filamentId` is set, with what the caller shows over it.
    public func addFilamentPresetDialog<Above: ViewModifier>(
        filamentId: String?,
        loadSources: @escaping @MainActor (String) async -> FilamentPresetsOutcome,
        onAdd: @escaping (_ printer: String, _ preset: String) -> Void,
        onDismiss: @escaping () -> Void,
        above: Above
    ) -> some View {
        modifier(AddFilamentPresetDialog(filamentId: filamentId, loadSources: loadSources, onAdd: onAdd, onDismiss: onDismiss, above: above))
    }
}

private struct AddFilamentPresetContent: View {
    let filamentId: String
    let loadSources: @MainActor (String) async -> FilamentPresetsOutcome
    let onAdd: (_ printer: String, _ preset: String) -> Void
    let onDismiss: () -> Void
    // remember(filamentId): the sources, asked for again for another filament.
    @State private var outcome: FilamentPresetsOutcome?
    @State private var printer = ""
    @State private var preset = ""
    @State private var choosingPrinter = false
    @State private var choosingPreset = false
    // The combo boxes the lists drop down from on a large window.
    @State private var printerAnchor = rememberOrcaPickerAnchor()
    @State private var presetAnchor = rememberOrcaPickerAnchor()
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let sources: [FilamentPresetChoice] = if case .success(let success) = outcome { success.filament.presets } else { [] }
        let printers = Array(LinkedHashSet(sources.map(\.printer)))
        let presets = sources.filter { $0.printer == printer }.map(\.preset)
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Add Preset"),
                okEnabled: !printer.isEmpty && !preset.isEmpty,
                onCancel: onDismiss,
                onOk: { onAdd(printer, preset) }
            )
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(catalog.translate("Add preset for new printer"))
                switch outcome {
                case nil:
                    ProgressView()
                        .tint(colors.accent)
                        .padding(16)
                case .failure(let current)?:
                    Text(current.message)
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                        .padding(16)
                case .success?:
                    EmptyView()
                }
                Text(catalog.translate("Printer"))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
                    .padding(.leading, 4)
                OrcaComboField(printer, enabled: !printers.isEmpty, onClick: { choosingPrinter = true })
                    .orcaPickerAnchor(printerAnchor)
                Text(catalog.translate("Copy preset from filament"))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
                    .padding(.leading, 4)
                    .padding(.top, 8)
                OrcaComboField(preset, enabled: !presets.isEmpty, onClick: { choosingPreset = true })
                    .orcaPickerAnchor(presetAnchor)
            }
            .padding(.horizontal, 12)
        }
        .task(id: filamentId) {
            outcome = nil
            let answer = await loadSources(filamentId)
            if Task.isCancelled { return }
            outcome = answer
        }
        // The lists open in the dialog's window, so on a large window they drop
        // down from their combo boxes inside it.
        .choiceListSheet(
            isPresented: choosingPrinter,
            title: catalog.translate("Printer"),
            items: printers,
            onDismiss: { choosingPrinter = false },
            onChoose: { picked in
                choosingPrinter = false
                printer = picked
                // The filament combo box lists the printer's presets with the first one selected.
                preset = sources.first { $0.printer == picked }?.preset ?? ""
            },
            anchor: printerAnchor
        )
        .background {
            // The second list hangs on a view of its own, which keeps the two sheets' presentations apart.
            Color.clear.choiceListSheet(
                isPresented: choosingPreset,
                title: catalog.translate("Copy preset from filament"),
                items: presets,
                onDismiss: { choosingPreset = false },
                onChoose: { picked in
                    choosingPreset = false
                    preset = picked
                },
                anchor: presetAnchor
            )
        }
    }
}

/// A line of the filament's basic information: its label and the value.
private struct InfoRow: View {
    let label: String
    let value: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(value)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body13)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}
