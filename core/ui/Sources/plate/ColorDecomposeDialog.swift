// Port of :core:ui plate/ColorDecomposeDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// ColorDecomposeDialog of OrcaSlicer 2.5 ("Decompose Color"): the target
/// colour and the one the chosen recipe gives; the type the recipes go by,
/// among the project's filaments and the standard recommendations; and a card
/// per mode that has one (the material list of the project, CMYW, RYBW), each
/// with its components and their shares, the chosen one checked. OK waits for
/// a card, and the filament limit can stop it with its warning.
///
/// Shown while `value` is set, the filament or the row whose colour it
/// decomposes, which `load` and `onConfirm` get too: `load` gives the dialog's
/// results for a type, empty for the one it opens with; `filamentCount` counts
/// the filaments there are (the plate's when nil) and `newPhysical` the base
/// colours a result adds (the engine's count when nil), against `maxFilaments`.
/// `onConfirm` gets the dialog's results and the chosen one.
public struct ColorDecomposeDialog<Value: Equatable>: ViewModifier {
    let value: Value?
    let load: @MainActor (Value, _ preferredType: String) async -> ColorDecomposition?
    let maxFilaments: Int
    let onConfirm: (Value, ColorDecomposition, ColorDecomposeResult) -> Void
    let onDismiss: () -> Void
    let filamentCount: Int?
    let newPhysical: ((ColorDecomposition, ColorDecomposeResult) -> Int)?

    public init(
        value: Value?,
        load: @escaping @MainActor (Value, _ preferredType: String) async -> ColorDecomposition?,
        maxFilaments: Int,
        onConfirm: @escaping (Value, ColorDecomposition, ColorDecomposeResult) -> Void,
        onDismiss: @escaping () -> Void,
        filamentCount: Int? = nil,
        newPhysical: ((ColorDecomposition, ColorDecomposeResult) -> Int)? = nil
    ) {
        self.value = value
        self.load = load
        self.maxFilaments = maxFilaments
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self.filamentCount = filamentCount
        self.newPhysical = newPhysical
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: value, onDismissRequest: onDismiss, skipPartiallyExpanded: true) { value in
            ColorDecomposeContent(
                load: { type in await load(value, type) },
                maxFilaments: maxFilaments,
                onConfirm: { onConfirm(value, $0, $1) },
                onDismiss: onDismiss,
                filamentCount: filamentCount,
                newPhysical: newPhysical
            )
        }
    }
}

extension View {
    /// ColorDecomposeDialog while `value` is set.
    public func colorDecomposeDialog<Value: Equatable>(
        value: Value?,
        load: @escaping @MainActor (Value, _ preferredType: String) async -> ColorDecomposition?,
        maxFilaments: Int,
        onConfirm: @escaping (Value, ColorDecomposition, ColorDecomposeResult) -> Void,
        onDismiss: @escaping () -> Void,
        filamentCount: Int? = nil,
        newPhysical: ((ColorDecomposition, ColorDecomposeResult) -> Int)? = nil
    ) -> some View {
        modifier(ColorDecomposeDialog(
            value: value,
            load: load,
            maxFilaments: maxFilaments,
            onConfirm: onConfirm,
            onDismiss: onDismiss,
            filamentCount: filamentCount,
            newPhysical: newPhysical
        ))
    }
}

private struct ColorDecomposeContent: View {
    let load: @MainActor (_ preferredType: String) async -> ColorDecomposition?
    let maxFilaments: Int
    let onConfirm: (ColorDecomposition, ColorDecomposeResult) -> Void
    let onDismiss: () -> Void
    let filamentCount: Int?
    let newPhysical: ((ColorDecomposition, ColorDecomposeResult) -> Int)?
    @State private var requested = ""
    @State private var state: ColorDecomposeDialogState?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(catalog.translate("Decompose Color"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
                if let current = state {
                    loaded(current)
                } else {
                    ProgressView()
                        .tint(colors.accent)
                        .padding(24)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: requested) {
            let decomposition = await load(requested)
            if Task.isCancelled { return }
            guard let decomposition else {
                if state == nil { onDismiss() }
                return
            }
            // The type combo's event: update_card_visibility(), then compute_decomposition().
            if var next = state {
                next.decomposition = decomposition
                state = next.shown()
            } else {
                state = ColorDecomposeDialogState.opened(decomposition)
            }
        }
    }

    @ViewBuilder
    private func loaded(_ current: ColorDecomposeDialogState) -> some View {
        let colors = theme.colors
        let decomposition = current.decomposition
        let result = current.result
        // create_filament_selector()
        TypeSelector(decomposition: decomposition, onSelect: { requested = $0 })
        // create_target_color_section() and update_matched_color_display()
        Text(catalog.translate("Target Color"))
            .foregroundStyle(colors.text)
            .font(theme.typography.head14)
        let matched = result?.matchedColor.ifEmpty(decomposition.target) ?? decomposition.target
        HStack(alignment: .center, spacing: 10) {
            Swatch(hex: decomposition.target, size: 28)
            Text(rgbText(decomposition.target))
                .font(theme.typography.body13)
            Text(verbatim: "→")
                .font(theme.typography.body13)
                .accessibilityHidden(true)
            Swatch(hex: matched, size: 28)
            Text(rgbText(matched))
                .font(theme.typography.head13)
        }
        .foregroundStyle(colors.text)
        Rectangle()
            .fill(colors.border)
            .frame(height: 1)
        // create_mode_selection_section()
        Text(catalog.translate("Select Color Decomposition"))
            .foregroundStyle(colors.text)
            .font(theme.typography.head14)
        let visible = current.visible
        if visible.isEmpty {
            Text(catalog.translate("At least two filaments of the same material type are required for decomposition"))
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
        } else {
            modes(current, visible)
        }
        // update_filament_limit_warning()
        let count = filamentCount ?? decomposition.filamentCount
        let added = result.map { newPhysical?(decomposition, $0) ?? $0.newPhysical } ?? 0
        if current.limitExceeded(count, maxFilaments, added) {
            HStack(alignment: .top, spacing: 6) {
                OrcaIconView(.objWarning, size: 16)
                Text(limitWarning(current.selected, maxFilaments))
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
            }
        }
        // create_button_panel()
        HStack(spacing: 12) {
            Spacer(minLength: 0)
            OrcaButton(catalog.translate("Cancel"), onClick: onDismiss, style: .regular)
            OrcaButton(
                catalog.translate("OK"),
                onClick: { if let result { onConfirm(decomposition, result) } },
                enabled: result != nil && current.canConfirm(count, maxFilaments, added)
            )
        }
        .padding(.bottom, 12)
    }

    /// The cards by their groups, all in a line while they fit; else the
    /// standard modes under the arbitrary one, and on a narrow screen one card
    /// under the other.
    private func modes(_ current: ColorDecomposeDialogState, _ visible: [ColorDecomposeMode]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                arbitraryMode(current, visible)
                standardMode(current, visible, HStackLayout(alignment: .top, spacing: 12))
            }
            VStack(alignment: .leading, spacing: 12) {
                arbitraryMode(current, visible)
                standardMode(current, visible, HStackLayout(alignment: .top, spacing: 12))
            }
            VStack(alignment: .leading, spacing: 12) {
                arbitraryMode(current, visible)
                standardMode(current, visible, VStackLayout(alignment: .leading, spacing: 12))
            }
        }
    }

    @ViewBuilder
    private func arbitraryMode(_ current: ColorDecomposeDialogState, _ visible: [ColorDecomposeMode]) -> some View {
        if visible.contains(.materialList) {
            ModeColumn(label: catalog.translate("Arbitrary Mode")) {
                ModeCard(state: current, mode: .materialList, title: catalog.translate("Material List")) { state = current.select($0) }
            }
        }
    }

    @ViewBuilder
    private func standardMode(_ current: ColorDecomposeDialogState, _ visible: [ColorDecomposeMode], _ layout: some Layout) -> some View {
        if visible.contains(.cmyw) || visible.contains(.rybw) {
            ModeColumn(label: catalog.translate("Standard Mode")) {
                layout {
                    ModeCard(state: current, mode: .cmyw, title: "CMYW") { state = current.select($0) }
                    ModeCard(state: current, mode: .rybw, title: "RYBW") { state = current.select($0) }
                }
            }
        }
    }

    /// update_filament_limit_warning()'s text for the chosen mode.
    private func limitWarning(_ mode: ColorDecomposeMode, _ maxFilaments: Int) -> String {
        catalog.format(
            mode == .materialList
                ? OrcaText(
                    msgid: "The material list supports at most %1% color. After Material List decomposition, the material count would exceed %1%. "
                        + "Please delete unused filaments on the main screen before decomposing.",
                    args: [String(maxFilaments)],
                    msgidPlural: "The material list supports at most %1% colors. After Material List decomposition, the material count would exceed %1%. "
                        + "Please delete unused filaments on the main screen before decomposing.",
                    count: Int64(maxFilaments)
                )
                : OrcaText(
                    msgid: "The material list supports at most %1% color. After %2% decomposition, the material count would exceed %1%. "
                        + "Please delete unused filaments on the main screen before decomposing.",
                    args: [String(maxFilaments), mode == .cmyw ? "CMYW" : "RYBW"],
                    msgidPlural: "The material list supports at most %1% colors. After %2% decomposition, the material count would exceed %1%. "
                        + "Please delete unused filaments on the main screen before decomposing.",
                    count: Int64(maxFilaments)
                )
        )
    }
}

/// The type combo box: the project's filaments by type and the standard
/// recommendations, under their titles, which cannot be chosen.
private struct TypeSelector: View {
    let decomposition: ColorDecomposition
    let onSelect: (String) -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let items = ColorDecomposeDialogState.typeItems(decomposition.names, decomposition.types)
        let selected = items.first { !$0.title && $0.type == decomposition.preferredType }
        OrcaComboField(selected?.label ?? "", menu: {
            for item in items {
                if item.title {
                    OrcaMenuItem(catalog.translate(item.label), onClick: {}, enabled: false)
                } else {
                    OrcaMenuCheckItem(item.label, checked: item == selected, onClick: {
                        if item.type != decomposition.preferredType { onSelect(item.type) }
                    })
                }
            }
        }, leading: {})
    }
}

/// A group of mode cards under its label ("Arbitrary Mode", "Standard Mode").
private struct ModeColumn<Cards: View>: View {
    let label: String
    @ViewBuilder let cards: Cards
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
            cards
        }
    }
}

/// create_mode_card() and update_mode_card_content(): the mode's title and
/// check box, and its components with their shares joined by "+"; a tap
/// anywhere chooses it (select_mode()).
private struct ModeCard: View {
    let state: ColorDecomposeDialogState
    let mode: ColorDecomposeMode
    let title: String
    let onSelect: (ColorDecomposeMode) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if state.visible.contains(mode) {
            let colors = theme.colors
            let selected = state.selected == mode
            let shape = RoundedRectangle(cornerRadius: 8, style: .circular)
            Button { onSelect(mode) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(title)
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body14)
                        OrcaCheckBox(checked: selected, onCheckedChange: nil)
                            .accessibilityHidden(true)
                    }
                    Rectangle()
                        .fill(colors.border)
                        .frame(height: 1)
                        .padding(.vertical, 8)
                    HStack(alignment: .top, spacing: 0) {
                        let components = state.decomposition.result(mode)?.components ?? []
                        ForEach(components.indices, id: \.self) { index in
                            if index > 0 {
                                Text(verbatim: "+")
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .accessibilityHidden(true)
                            }
                            VStack(spacing: 4) {
                                Swatch(hex: components[index].color, size: 24)
                                Text(verbatim: "\(components[index].ratio)%")
                            }
                        }
                    }
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    // A share is never cut short by a rounded width.
                    .fixedSize()
                }
                .padding(12)
                .frame(minWidth: 128, alignment: .leading)
                .background(colors.buttonBackground, in: shape)
                .overlay(shape.strokeBorder(selected ? colors.accent : colors.border, lineWidth: selected ? 2 : 1))
            }
            .buttonStyle(.clickable(in: shape))
            // As wide as its swatches: the divider under the title fills the card, not the row.
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

/// create_color_swatch(): the colour, with a border that keeps a white or black one in sight.
private struct Swatch: View {
    let hex: String
    let size: CGFloat
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(opaqueColor(hex) ?? .black)
            .strokeBorder(theme.colors.border, lineWidth: 1)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// parseFilamentColor() without the alpha, which the dialogs of this file and TextureImportDialog do not show.
internal func opaqueColor(_ hex: String) -> Color? {
    parseFilamentColor(hex).map { Color(.sRGB, red: Double($0.red), green: Double($0.green), blue: Double($0.blue), opacity: 1) }
}

/// "RGB: %d, %d, %d" of a "#RRGGBB" colour.
private func rgbText(_ hex: String) -> String {
    let digits = hex.hasPrefix("#") ? hex.substring(1) : hex
    if digits.utf16.count < 6 { return "RGB: 0, 0, 0" }
    let channel = { (at: Int) in Int(digits.substring(at, at + 2), radix: 16) ?? 0 }
    return "RGB: \(channel(0)), \(channel(2)), \(channel(4))"
}
