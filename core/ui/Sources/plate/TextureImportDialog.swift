// Port of :core:ui plate/TextureImportDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What TextureImportDialog's controls do, through TextureImportPrompt.
public final class TextureImportActions: @unchecked Sendable {
    public let setColorCount: (Int) -> Void
    public let setSmooth: (Int) -> Void
    public let apply: () -> Void
    public let auto: () -> Void
    public let cancelComputation: () -> Void
    public let setAutoMerge: (Bool) -> Void
    public let setView: (TexturePreviewMode) -> Void
    public let select: (_ row: Int, _ filament: Int) -> Void
    public let addMaterial: (_ row: Int, _ color: String) -> Void
    /// The mesh repair question's answer, nil for its Cancel.
    public let answerRepair: (TextureMeshRepair?) -> Void
    public let dismissFailure: () -> Void
    public let skip: () -> Void
    public let confirm: () -> Void
    public let cancel: () -> Void
    /// The auto-mix popup's choice (set_auto_mix_mode()), and the mapping's reset to before it (reset_auto_mix()).
    public let autoMix: (TextureAutoMixMode) -> Void
    public let resetAutoMix: () -> Void
    /// add_decomposed_mixed_filament(): ColorDecomposeDialog's results for the row's colour, and its OK.
    public let decomposition: @MainActor (_ row: Int, _ preferredType: String) async -> ColorDecomposition?
    public let decompose: (_ row: Int, _ result: ColorDecomposeResult, _ official: [Bool]) -> Void

    public init(
        setColorCount: @escaping (Int) -> Void,
        setSmooth: @escaping (Int) -> Void,
        apply: @escaping () -> Void,
        auto: @escaping () -> Void,
        cancelComputation: @escaping () -> Void,
        setAutoMerge: @escaping (Bool) -> Void,
        setView: @escaping (TexturePreviewMode) -> Void,
        select: @escaping (_ row: Int, _ filament: Int) -> Void,
        addMaterial: @escaping (_ row: Int, _ color: String) -> Void,
        answerRepair: @escaping (TextureMeshRepair?) -> Void,
        dismissFailure: @escaping () -> Void,
        skip: @escaping () -> Void,
        confirm: @escaping () -> Void,
        cancel: @escaping () -> Void,
        autoMix: @escaping (TextureAutoMixMode) -> Void = { _ in },
        resetAutoMix: @escaping () -> Void = {},
        decomposition: @escaping @MainActor (_ row: Int, _ preferredType: String) async -> ColorDecomposition? = { _, _ in nil },
        decompose: @escaping (_ row: Int, _ result: ColorDecomposeResult, _ official: [Bool]) -> Void = { _, _, _ in }
    ) {
        self.setColorCount = setColorCount
        self.setSmooth = setSmooth
        self.apply = apply
        self.auto = auto
        self.cancelComputation = cancelComputation
        self.setAutoMerge = setAutoMerge
        self.setView = setView
        self.select = select
        self.addMaterial = addMaterial
        self.answerRepair = answerRepair
        self.dismissFailure = dismissFailure
        self.skip = skip
        self.confirm = confirm
        self.cancel = cancel
        self.autoMix = autoMix
        self.resetAutoMix = resetAutoMix
        self.decomposition = decomposition
        self.decompose = decompose
    }
}

/// TextureImportDialog ("Import Model"): the model in a 3D preview, which shows
/// the colours of the filaments once its colours were computed and, while
/// "Original" or "Multi-Color" is held, the model's own colours or the
/// painting's; the colour count and smooth level of the computation, with
/// Apply and "Auto"; the filament mapping, a row for each colour with the
/// filament that prints it, chosen from the project's filaments, the ones the
/// dialog adds, or a colour picked ("+ Add Material"); and Confirm or "Skip
/// Matching". `preview` draws the 3D preview of the dialog, whose view it
/// resets when the count it is given changes.
///
/// Shown while `dialog` is set; a swipe down is its cancel.
public struct TextureImportDialog<Preview: View>: ViewModifier {
    let dialog: TextureImportDialogState?
    let actions: TextureImportActions
    let preview: (_ dialog: TextureImportDialogState, _ resets: Int) -> Preview

    public init(
        dialog: TextureImportDialogState?,
        actions: TextureImportActions,
        @ViewBuilder preview: @escaping (_ dialog: TextureImportDialogState, _ resets: Int) -> Preview
    ) {
        self.dialog = dialog
        self.actions = actions
        self.preview = preview
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: dialog, onDismissRequest: actions.cancel, dialogWidth: OrcaDialogWidth.large, skipPartiallyExpanded: true) { dialog in
            TextureImportContent(dialog: dialog, actions: actions, preview: preview)
        }
    }
}

extension View {
    /// TextureImportDialog while `dialog` is set.
    public func textureImportDialog<Preview: View>(
        dialog: TextureImportDialogState?,
        actions: TextureImportActions,
        @ViewBuilder preview: @escaping (_ dialog: TextureImportDialogState, _ resets: Int) -> Preview
    ) -> some View {
        modifier(TextureImportDialog(dialog: dialog, actions: actions, preview: preview))
    }
}

private struct TextureImportContent<Preview: View>: View {
    let dialog: TextureImportDialogState
    let actions: TextureImportActions
    let preview: (_ dialog: TextureImportDialogState, _ resets: Int) -> Preview
    @State private var pickingRow: Int?
    @State private var addingRow: Int?
    @State private var decomposingRow: Int?
    @State private var resets = 0
    /// iOS: what the filament popup opens in its place, once its sheet has
    /// gone: UIKit drops a sheet asked for while another one goes away.
    @State private var afterPicker: (() -> Void)?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(catalog.translate("Import Model"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
                previewBox
                Parameters(dialog: dialog, actions: actions)
                Mapping(dialog: dialog, actions: actions, onPick: { pickingRow = $0 })
                if dialog.phase == .ready && dialog.mapping.filamentsDropped {
                    Text(filamentLimitText(catalog))
                        .foregroundStyle(colors.warning)
                        .font(theme.typography.body13)
                }
                HStack(spacing: 16) {
                    Spacer(minLength: 0)
                    OrcaButton(catalog.translate("Confirm"), onClick: actions.confirm, style: .confirm, enabled: dialog.canConfirm)
                    OrcaButton(catalog.translate("Skip Matching"), onClick: actions.skip, style: .regular)
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .orcaSheet(value: pickingRow, onDismissRequest: { pickingRow = nil }) { row in
            FilamentPicker(
                mapping: dialog.mapping,
                onSelect: { filament in
                    pickingRow = nil
                    actions.select(row, filament)
                },
                onAddMaterial: {
                    afterPicker = { addingRow = row }
                    pickingRow = nil
                },
                onDecompose: {
                    afterPicker = { decomposingRow = row }
                    pickingRow = nil
                }
            )
            .onDisappear {
                afterPicker?()
                afterPicker = nil
            }
        }
        // add_decomposed_mixed_filament(): no source filament; the dialog's own
        // filaments and its rule of which base colours it adds count for the limit.
        .colorDecomposeDialog(
            value: decomposingRow,
            load: { row, type in await actions.decomposition(row, type) },
            maxFilaments: TextureMapping.maxFilaments,
            onConfirm: { row, decomposition, result in
                decomposingRow = nil
                actions.decompose(row, result, decomposition.official)
            },
            onDismiss: { decomposingRow = nil },
            filamentCount: dialog.mapping.entries.count,
            newPhysical: { decomposition, result in dialog.mapping.decomposeNewPhysical(result, decomposition.official) }
        )
        // FilamentSelectPopup's "+ Add Material": the colour picker opens at black, one opaque
        // colour, and the new filament takes it as "#RRGGBB".
        .colorPickerDialog(
            initial: addingRow == nil ? nil : ColorSelection.solid("#000000FF"),
            onConfirm: { selection in
                guard let row = addingRow else { return }
                addingRow = nil
                actions.addMaterial(row, selection.colors[0].take(7))
            },
            onDismiss: { addingRow = nil }
        )
        .repairQuestion(isPresented: dialog.repairQuestion, catalog, answer: actions.answerRepair)
        .dialogAlert(catalog.translate("Error"), isPresented: dialog.failed) {
            Button(catalog.translate("OK"), action: actions.dismissFailure)
        } message: {
            Text(catalog.translate("Computation failed. Please adjust parameters and retry."))
        }
    }

    private var previewBox: some View {
        preview(dialog, resets)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                ViewButtons(dialog: dialog, setView: actions.setView)
                    .padding(8)
            }
            .overlay(alignment: .topTrailing) {
                OrcaIconButton(.refresh, contentDescription: catalog.translate("Reset"), onClick: { resets += 1 })
                    .padding(4)
            }
            .overlay(alignment: .bottom) {
                if dialog.computing { ComputingOverlay(progress: dialog.progress, onCancel: actions.cancelComputation) }
            }
            .frame(height: 300)
            .overlay(Rectangle().strokeBorder(theme.colors.border, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The preview's "Original" and "Multi-Color" buttons: the desktop dialog shows
/// their view while the pointer rests on them, here while a finger holds them;
/// then the filaments' colours again once they were computed.
private struct ViewButtons: View {
    let dialog: TextureImportDialogState
    let setView: (TexturePreviewMode) -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let rest: TexturePreviewMode = dialog.phase == .ready ? .filamentMap : .original
        HStack(spacing: 2) {
            HoldButton(
                label: catalog.translate("Original"),
                description: catalog.translate("Your input texture model"),
                active: dialog.view == .original,
                onHold: { setView($0 ? .original : rest) }
            )
            if dialog.paintedMesh != nil {
                HoldButton(
                    label: catalog.translate("Multi-Color"),
                    description: catalog.translate("Processed multi-color model"),
                    active: dialog.view == .multiColor,
                    onHold: { setView($0 ? .multiColor : rest) }
                )
            }
        }
    }
}

private struct HoldButton: View {
    let label: String
    let description: String
    let active: Bool
    let onHold: (Bool) -> Void
    /// A finger is on the button; iOS lets it go too when something else takes the touch.
    @GestureState private var held = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Text(label)
            .foregroundStyle(active ? colors.onAccent : colors.text)
            .font(theme.typography.body13)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(active ? colors.accent : colors.window, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(active ? colors.accent : colors.border, lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($held) { _, held, _ in held = true })
            .onChange(of: held) { onHold(held) }
            .accessibilityElement()
            .accessibilityLabel(description)
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            // VoiceOver holds nothing: a double tap shows the view, and another one the one it came from.
            .accessibilityAction { onHold(!active) }
    }
}

/// The progress dialog of a computation ("Computing texture colors..."), with its Cancel.
private struct ComputingOverlay: View {
    let progress: Int
    let onCancel: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Computing texture colors...") + " \(progress)%")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaButton(catalog.translate("Cancel"), onClick: onCancel, style: .regular)
            }
            OrcaLinearProgress(progress: Float(progress) / 100, color: colors.accent, trackColor: colors.border)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(colors.window.opacity(0.92))
    }
}

/// build_params_panel(): the colour count with its 4, 8 and 16, the smooth level, "Auto" and Apply.
private struct Parameters: View {
    let dialog: TextureImportDialogState
    let actions: TextureImportActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let enabled = !dialog.computing
        HStack(alignment: .center, spacing: 4) {
            Text(catalog.translate("Color Count"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head14)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach([4, 8, 16], id: \.self) { count in
                OrcaButton(
                    String(count),
                    onClick: { actions.setColorCount(count) },
                    style: dialog.colorCount == count ? .confirm : .regular,
                    enabled: enabled
                )
                .accessibilityAddTraits(dialog.colorCount == count ? .isSelected : [])
            }
        }
        SliderRow(
            value: dialog.colorCount,
            range: 1...TextureMapping.maxFilaments,
            enabled: enabled,
            description: catalog.translate("Color Count"),
            onChange: actions.setColorCount
        )
        Text(catalog.translate("Smooth Level"))
            .foregroundStyle(colors.text)
            .font(theme.typography.head14)
        SliderRow(value: dialog.smooth, range: 0...10, enabled: enabled, description: catalog.translate("Smooth Level"), onChange: actions.setSmooth)
        HStack(spacing: 8) {
            OrcaButton(catalog.translate("Auto"), onClick: actions.auto, style: .regular, enabled: enabled)
            OrcaButton(catalog.translate("Apply"), onClick: actions.apply, style: .regular, enabled: enabled)
        }
        if dialog.paramsDirty {
            Text(catalog.translate("Reminder: parameters changed, click Apply to take effect"))
                .foregroundStyle(colors.warning)
                .font(theme.typography.body13)
        }
    }
}

private struct SliderRow: View {
    let value: Int
    let range: ClosedRange<Int>
    let enabled: Bool
    let description: String
    let onChange: (Int) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Slider(
                value: Binding(
                    get: { Float(value) },
                    set: { slid in
                        let next = Double(slid).roundToInt()
                        if next != value { onChange(next) }
                    }
                ),
                in: Float(range.lowerBound)...Float(range.upperBound),
                step: 1
            ) {
                Text(description)
            }
            .labelsHidden()
            .tint(theme.colors.accent)
            .disabled(!enabled)
            .frame(maxWidth: .infinity)
            OrcaSpinInput(
                value,
                onValueChange: onChange,
                range: range,
                decreaseDescription: description,
                increaseDescription: description,
                enabled: enabled
            )
            .frame(width: 120)
        }
    }
}

/// build_mapping_panel() and rebuild_mapping_rows(): "Auto-merge same filament" and a row for every colour.
private struct Mapping: View {
    let dialog: TextureImportDialogState
    let actions: TextureImportActions
    let onPick: (Int) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let enabled = !dialog.computing
        HStack(alignment: .center, spacing: 0) {
            Text(catalog.translate("Filament Mapping"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head14)
            // m_btn_mix_reset, shown once a one-click mix was applied.
            if dialog.autoMixApplied {
                OrcaIconButton(
                    .revertBtn,
                    contentDescription: catalog.translate("Reset filament mapping to the state before one-click mixing"),
                    onClick: actions.resetAutoMix,
                    enabled: enabled
                )
                .padding(.leading, 4)
            }
            Spacer(minLength: 0)
            AutoMixButton(mode: dialog.autoMixMode, enabled: enabled, onSelect: actions.autoMix)
        }
        Toggle(isOn: Binding(get: { dialog.autoMerge }, set: { actions.setAutoMerge($0) })) {
            HStack(alignment: .center, spacing: 4) {
                OrcaCheckBox(checked: dialog.autoMerge, onCheckedChange: nil, enabled: enabled)
                Text(catalog.translate("Auto-merge same filament"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
            }
        }
        .toggleStyle(RowToggleStyle(nil))
        .disabled(!enabled)
        if dialog.phase == .ready || !dialog.mapping.matches.isEmpty {
            let numbers = dialog.mapping.displayNumbers()
            ForEach(dialog.mapping.matches.indices, id: \.self) { row in
                mappingRow(row, dialog.mapping.matches[row], numbers, enabled: enabled)
            }
        }
    }

    private func mappingRow(_ row: Int, _ match: TextureMatch, _ numbers: [Int], enabled: Bool) -> some View {
        let colors = theme.colors
        return HStack(alignment: .center, spacing: 8) {
            // The source card: the colour and its hex.
            HStack(alignment: .center, spacing: 6) {
                Circle()
                    .fill(hexColor(match.clusterColor))
                    .strokeBorder(colors.border, lineWidth: 1)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
                Text(match.clusterColor)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(width: 130, alignment: .leading)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            Text(verbatim: "→")
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body14)
                .accessibilityHidden(true)
            Button { onPick(row) } label: {
                HStack(alignment: .center, spacing: 0) {
                    FilamentLabel(mapping: dialog.mapping, filament: match.filament, numbers: numbers)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "▾")
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(colors.window, in: theme.shapes.control)
                .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.orcaPlain)
            .disabled(!enabled)
        }
    }
}

/// A filament as a mapping row and the popup show it: its number on its colour and its name, or a mix's components.
private struct FilamentLabel: View {
    let mapping: TextureMapping
    let filament: Int
    let numbers: [Int]
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let entry = mapping.entries.getOrNull(filament)
        if let entry, entry.kind.mixed {
            HStack(alignment: .center, spacing: 4) {
                ForEach(entry.mixedComponents.indices, id: \.self) { at in
                    if at > 0 {
                        Text(verbatim: "+")
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body13)
                    }
                    let component = entry.mixedComponents[at] - 1
                    OrcaFilamentSlot(displayNumber(numbers, component), color: hexColor(mapping.entries.getOrNull(component)?.color ?? "#808080"))
                    Text(verbatim: "\(entry.mixedRatios.getOrNull(at) ?? 0)%")
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                }
            }
        } else {
            HStack(alignment: .center, spacing: 6) {
                OrcaFilamentSlot(displayNumber(numbers, filament), color: hexColor(entry?.color ?? "#808080"))
                Text(filamentName(entry, displayNumber(numbers, filament), catalog))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }
}

/// m_btn_auto_mix and AutoMixSelectPopup: the one-click auto-mix the button
/// names, and its two modes, the current one checked; choosing one applies it.
private struct AutoMixButton: View {
    let mode: TextureAutoMixMode
    let enabled: Bool
    let onSelect: (TextureAutoMixMode) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Menu {
            OrcaMenuContent {
                for choice in TextureAutoMixMode.allCases {
                    OrcaMenuCheckItem(catalog.translate(choice.msgid), checked: choice == mode, onClick: { onSelect(choice) })
                }
            }
        } label: {
            HStack(alignment: .center, spacing: 4) {
                Text(catalog.translate(mode.msgid))
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .font(theme.typography.body13)
                OrcaIconView(.dropDown, tint: colors.textSide, size: theme.dimensions.iconSmall)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            .contentShape(theme.shapes.control)
        }
        .menuStyle(.button)
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityHint(catalog.translate("Choose the one-click auto-mix mode for texture color import"))
    }
}

/// FilamentSelectPopup: the filaments by section, in the order of their
/// numbers, then "Decompose Color" and "+ Add Material", which the filament
/// limit disables.
private struct FilamentPicker: View {
    let mapping: TextureMapping
    let onSelect: (Int) -> Void
    let onAddMaterial: () -> Void
    let onDecompose: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let numbers = mapping.displayNumbers()
        let canAdd = mapping.canAddFilament
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(pickerSections, id: \.kind) { section in
                    let group = mapping.entries.indices.filter { mapping.entries[$0].kind == section.kind }
                    if !group.isEmpty {
                        Text(catalog.translate(section.label))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                            .padding(.top, 6)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group, id: \.self) { index in
                            Button { onSelect(index) } label: {
                                FilamentLabel(mapping: mapping, filament: index, numbers: numbers)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.orcaPlain)
                        }
                    }
                }
                action(catalog.translate("Decompose Color"), enabled: canAdd, onClick: onDecompose)
                action(catalog.translate("+ Add Material"), enabled: canAdd, onClick: onAddMaterial)
                if !canAdd {
                    Text(filamentLimitText(catalog))
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func action(_ text: String, enabled: Bool, onClick: @escaping () -> Void) -> some View {
        Button(action: onClick) {
            Text(text)
                .foregroundStyle(enabled ? theme.colors.accent : theme.colors.textDimmed)
                .font(theme.typography.body14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
    }
}

extension View {
    /// on_mesh_repair_decision_required(): import as it is, repair first (the recommended one), or cancel.
    fileprivate func repairQuestion(isPresented: Bool, _ catalog: OrcaCatalog, answer: @escaping (TextureMeshRepair?) -> Void) -> some View {
        dialogAlert(catalog.translate("Mesh repair"), isPresented: isPresented) {
            Button(catalog.translate("Repair and import")) { answer(.repairAndImport) }
                .keyboardShortcut(.defaultAction)
            Button(catalog.translate("Import without repair")) { answer(.importWithoutRepair) }
            Button(catalog.translate("Cancel"), role: .cancel) { answer(nil) }
        } message: {
            Text(catalog.translate("The mesh has non-manifold geometry or open boundaries. You can import it as-is or repair it before importing."))
        }
    }
}

private func filamentLimitText(_ catalog: OrcaCatalog) -> String {
    catalog.format(OrcaText(
        msgid: "The project supports up to %d filament. Extra filaments will be discarded.",
        args: [String(TextureMapping.maxFilaments)],
        msgidPlural: "The project supports up to %d filaments. Extra filaments will be discarded.",
        count: Int64(TextureMapping.maxFilaments)
    ))
}

/// A filament's name, or "Filament %d" without one.
private func filamentName(_ entry: TextureFilamentEntry?, _ number: Int, _ catalog: OrcaCatalog) -> String {
    if let name = entry?.name, !name.isEmpty { return name }
    return catalog.format(OrcaText(msgid: "Filament %d", args: [String(number)]))
}

private func displayNumber(_ numbers: [Int], _ index: Int) -> Int {
    numbers.getOrNull(index).flatMap { $0 > 0 ? $0 : nil } ?? index + 1
}

/// Compose's Color.Gray for a text that is no colour.
private func hexColor(_ hex: String) -> Color {
    opaqueColor(hex) ?? Color(.sRGB, red: Double(0x88) / 255, green: Double(0x88) / 255, blue: Double(0x88) / 255, opacity: 1)
}

/// The popup's sections, in the order of the filaments' numbers (compute_display_numbers()).
private let pickerSections: [(label: String, kind: TextureFilamentKind)] = [
    ("Project Physical Filaments", .existingPhysical),
    ("New Physical Filaments", .newPhysical),
    ("Project Mixed Filaments", .existingMixed),
    ("New Mixed Filaments", .newMixed),
]
