// Port of :feature:sidebar ExtruderCards.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// Sidebar::priv's left and right ExtruderGroup of a Bambu Lab printer with two
/// extruders (extruder_dual_sizer): side by side, each with its title, the AMS
/// installed on the nozzle, the nozzle's diameter and its flow. The desktop
/// card shows an edit button over its AMS row while the pointer hovers it;
/// here the row itself is the button, and AMSCountPopupWindow is a sheet.
struct DualExtruderCards: View {
    private let cards: [ExtruderCard]
    private let enabled: Bool
    /// combo_diameter of the card of the extruder (Sidebar::priv::switch_diameter(false)).
    private let onDiameter: (_ extruder: Int, _ diameter: String) -> Void
    /// combo_flow of the card of the extruder (TabPrinter::set_extruder_volume_type()).
    private let onFlow: (_ extruder: Int, _ volumeType: Int) -> Void
    /// AMSCountPopupWindow::SetAMSCount() of the extruder.
    private let onAmsCount: (_ extruder: Int, _ ams4: Int, _ ams1: Int) -> Void
    @State private var editingAms: Int?

    init(
        cards: [ExtruderCard],
        enabled: Bool,
        onDiameter: @escaping (_ extruder: Int, _ diameter: String) -> Void,
        onFlow: @escaping (_ extruder: Int, _ volumeType: Int) -> Void,
        onAmsCount: @escaping (_ extruder: Int, _ ams4: Int, _ ams1: Int) -> Void
    ) {
        self.cards = cards
        self.enabled = enabled
        self.onDiameter = onDiameter
        self.onFlow = onFlow
        self.onAmsCount = onAmsCount
    }

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(cards, id: \.extruder) { card in
                ExtruderCardBox(
                    card: card,
                    enabled: enabled,
                    onDiameter: { if $0 != card.diameter { onDiameter(card.extruder, $0) } },
                    onFlow: { if $0 != card.flowType { onFlow(card.extruder, $0) } },
                    onEditAms: { editingAms = card.extruder }
                )
                // Modifier.weight(1f).fillMaxHeight()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        // Modifier.height(IntrinsicSize.Min)
        .fixedSize(horizontal: false, vertical: true)
        .orcaSheet(
            value: editingAms.flatMap { extruder in cards.first { $0.extruder == extruder } },
            onDismissRequest: { editingAms = nil },
            dialogWidth: OrcaDialogWidth.small
        ) { editing in
            AmsCountSheet(
                card: editing,
                other: cards.first { $0.extruder != editing.extruder },
                enabled: enabled,
                onAmsCount: { onAmsCount(editing.extruder, $0, $1) }
            )
        }
    }
}

private struct ExtruderCardBox: View {
    let card: ExtruderCard
    let enabled: Bool
    let onDiameter: (String) -> Void
    let onFlow: (Int) -> Void
    let onEditAms: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 6) {
            // The card's title (hover_label): which nozzle it is.
            Text(catalog.translate(card.title))
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
                .lineLimit(1)
                .truncationMode(.tail)
            AmsRow(card: card, enabled: enabled, onEditAms: onEditAms)
            // combo_diameter: the printer variant the nozzle is, or its own diameter.
            OrcaComboBox(
                items: card.diameters,
                selected: card.diameter,
                label: { $0 },
                onSelect: onDiameter,
                enabled: enabled && !card.diameters.isEmpty
            )
            // combo_flow, which a printer without flow variants does not show.
            if card.flowShown { FlowComboBox(card: card, enabled: enabled, onFlow: onFlow) }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(theme.shapes.compact.strokeBorder(colors.border, lineWidth: 1))
    }
}

/// ExtruderGroup's AMS row: "AMS" and the AMS installed on the nozzle, one
/// picture of each kind with how many there are, or "Not installed".
private struct AmsRow: View {
    let card: ExtruderCard
    let enabled: Bool
    let onEditAms: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onEditAms) {
            HStack(alignment: .center, spacing: 4) {
                Text(catalog.translate("AMS"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                HStack(alignment: .center, spacing: 0) {
                    if card.ams4 == 0, card.ams1 == 0 {
                        Text(catalog.translate("Not installed"))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else {
                        if card.ams4 > 0 { AmsCount(picture: .ams4Tray, count: card.ams4) }
                        if card.ams1 > 0 { AmsCount(picture: .ams1Tray, count: card.ams1) }
                    }
                }
                // Modifier.weight(1f): what the row leaves, as Compose measures a weighted child last.
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
                OrcaIconView(.edit, tint: enabled ? colors.textSide : colors.textDisabled, size: theme.dimensions.iconSmall)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
        .disabled(!enabled)
        // onClickLabel: what VoiceOver says the button does.
        .accessibilityHint(catalog.translate("Set the number of AMS installed on the nozzle."))
    }
}

private struct AmsCount: View {
    let picture: OrcaIconName
    let count: Int
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        OrcaIconView(picture, size: 22)
        Text(verbatim: "×\(count)")
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.body12)
            .padding(.trailing, 4)
    }
}

/// combo_flow: the nozzle volume types the extruder offers, by their labels.
private struct FlowComboBox: View {
    let card: ExtruderCard
    let enabled: Bool
    let onFlow: (Int) -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        if let selected = card.flowTypes.first(where: { $0.value == card.flowType }) ?? card.flowTypes.first {
            OrcaComboBox(
                items: card.flowTypes,
                selected: selected,
                label: { catalog.translate($0.label) },
                onSelect: { onFlow($0.value) },
                enabled: enabled
            )
        }
    }
}

/// The card of a printer that is not a dual one (single_extruder), whose
/// nozzle the row above reads out: its flow, when the printer has flow variants.
struct NozzleFlowRow: View {
    private let card: ExtruderCard
    private let enabled: Bool
    private let onFlow: (_ extruder: Int, _ volumeType: Int) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(card: ExtruderCard, enabled: Bool, onFlow: @escaping (_ extruder: Int, _ volumeType: Int) -> Void) {
        self.card = card
        self.enabled = enabled
        self.onFlow = onFlow
    }

    var body: some View {
        // Modifier.weight(1f) and weight(1.6f)
        WeightedRow(weights: [1, 1.6]) {
            Text(catalog.translate("Flow", context: "Nozzle Flow"))
                .foregroundStyle(theme.colors.textLabel)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            FlowComboBox(card: card, enabled: enabled, onFlow: { if $0 != card.flowType { onFlow(card.extruder, $0) } })
        }
    }
}

/// AMSCountPopupWindow: how many AMS of four slots and of one slot are
/// installed on the nozzle. Every change is set at once, as the popup's spin
/// inputs set it; the other nozzle's AMS leave four of four slots and eight
/// of one slot in all.
private struct AmsCountSheet: View {
    let card: ExtruderCard
    let other: ExtruderCard?
    let enabled: Bool
    let onAmsCount: (_ ams4: Int, _ ams1: Int) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 10) {
            Text(catalog.translate(card.title))
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
            Text(catalog.translate("Set the number of AMS installed on the nozzle."))
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
            AmsCountRow(
                picture: .ams4Tray,
                label: catalog.translate("AMS(4 slots)"),
                value: card.ams4,
                range: 0...max(maxAms4 - (other?.ams4 ?? 0), 0),
                enabled: enabled,
                onChange: { onAmsCount($0, card.ams1) }
            )
            AmsCountRow(
                picture: .ams1Tray,
                label: catalog.translate("AMS(1 slot)"),
                value: card.ams1,
                range: 0...max(maxAms1 - (other?.ams1 ?? 0), 0),
                enabled: enabled,
                onChange: { onAmsCount(card.ams4, $0) }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

private struct AmsCountRow: View {
    let picture: OrcaIconName
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    let enabled: Bool
    let onChange: (Int) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            OrcaIconView(picture, size: 44)
            Text(label)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaSpinInput(
                min(max(value, range.lowerBound), range.upperBound),
                onValueChange: { if $0 != value { onChange($0) } },
                range: range,
                decreaseDescription: label,
                increaseDescription: label,
                enabled: enabled
            )
            .frame(width: 120)
        }
    }
}

/// AMSCountPopupWindow's spin inputs: 4 AMS of four slots and 8 of one slot between the two nozzles.
private let maxAms4 = 4
private let maxAms1 = 8
