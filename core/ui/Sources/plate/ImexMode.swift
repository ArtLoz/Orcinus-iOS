// Port of :core:ui plate/ImexMode.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// PartPlateList::m_imex_mode_textures: the plate's mode icon of each ImexModeKind, the Primary kind showing "normal".
public func imexModeIcon(_ kind: ImexModeKind) -> OrcaIconName {
    switch kind {
    case .primary: .plateImexNormalMode
    case .copy: .plateImexCopyMode
    case .mirror: .plateImexMirrorMode
    case .custom: .plateImexCustomMode
    }
}

/// How the plate's mode menu labels a mode: _L("Primary") for the reserved one, its own name otherwise.
public func imexModeLabel(_ mode: String, _ catalog: OrcaCatalog) -> String {
    mode == Imex.primary ? catalog.translate("Primary") : mode
}

/// PartPlate's IDEX/IQEX mode icon (PLATE_IMEX_MODE_ID), which shows the mode
/// the current plate prints in (`kind`) and, while it prints in a parallel mode
/// with filaments the slicer refuses there (`conflict`), the warning badge
/// (obj_warning) at its corner. A tap takes the next mode, as a left click on
/// the desktop icon does; the plate settings sheet picks one, as its
/// right-click menu does. A finger held on it shows the plate's own mode and
/// the badge's warning, as the icon's tooltip does: in iOS's popover, which a
/// tap beside it closes. VoiceOver reads them as the icon's value.
public struct ImexModeTool: View {
    private let kind: ImexModeKind
    private let mode: String
    private let conflict: Bool
    private let enabled: Bool
    private let onCycle: () -> Void
    @State private var tooltipShown = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(kind: ImexModeKind, mode: String, conflict: Bool, enabled: Bool, onCycle: @escaping () -> Void) {
        self.kind = kind
        self.mode = mode
        self.conflict = conflict
        self.enabled = enabled
        self.onCycle = onCycle
    }

    public var body: some View {
        let colors = theme.colors
        let size = theme.dimensions.iconLarge
        let label = catalog.translate("IDEX/IQEX Print Mode")
        let value = imexModeLabel(mode, catalog) + (conflict ? "\n\n" + conflictWarning : "")
        // Material's IconButton: a 40 point button in the minimum touch target, which ripples in its circle.
        Button {
            // The finger lifted from the icon it was held on, which shows the tooltip.
            if !tooltipShown { onCycle() }
        } label: {
            OrcaIconView(imexModeIcon(kind), size: size)
                // calc_vertex_for_imex_warn_badge(): the badge at the icon's bottom right corner.
                .overlay(alignment: .bottomTrailing) {
                    if conflict { OrcaIconView(.objWarning, size: size / 2) }
                }
                .frame(width: 40, height: 40)
                .indication(in: Circle())
                .orcaMinimumTouchTarget()
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .simultaneousGesture(LongPressGesture().onEnded { _ in tooltipShown = true })
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .popover(isPresented: $tooltipShown) {
            Text(label + ": " + value)
                .font(theme.typography.body12)
                .foregroundStyle(colors.onCanvasPanel)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: tooltipMaxWidth, alignment: .leading)
                .padding(12)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(colors.canvasPanel)
        }
    }

    private var conflictWarning: String {
        catalog.translate(
            "Warning: this plate uses a parallel IDEX/IQEX mode with multi-material objects. "
                + "Proceed with caution — verify your G-code handles this combination correctly."
        )
    }
}

/// The RichMessageDialog of on_action_slice_plate() and on_action_slice_all():
/// the concerns of the plates in a parallel IDEX/IQEX mode, "Continue
/// slicing?" with Yes and No, and "Don't show these warnings again".
///
/// A sheet, shown while `warning` is set, as an alert has no room for the
/// check box: No and Yes in its bar; as the Android dialog takes no tap
/// outside it, a swipe does not close it.
public struct ImexWarningDialog: ViewModifier {
    let warning: ImexSliceWarning?
    let onAnswer: (_ yes: Bool, _ dontShowAgain: Bool) -> Void

    public init(warning: ImexSliceWarning?, onAnswer: @escaping (_ yes: Bool, _ dontShowAgain: Bool) -> Void) {
        self.warning = warning
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: warning, onDismissRequest: { onAnswer(false, false) }) { warning in
            // remember(warning): another warning's box starts unticked.
            ImexWarningContent(warning: warning, onAnswer: onAnswer)
                .id(warning)
        }
    }
}

extension View {
    /// ImexWarningDialog while `warning` is set.
    public func imexWarningDialog(warning: ImexSliceWarning?, onAnswer: @escaping (_ yes: Bool, _ dontShowAgain: Bool) -> Void) -> some View {
        modifier(ImexWarningDialog(warning: warning, onAnswer: onAnswer))
    }
}

private struct ImexWarningContent: View {
    let warning: ImexSliceWarning
    let onAnswer: (_ yes: Bool, _ dontShowAgain: Bool) -> Void
    @State private var dontShow = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        DialogSheet(
            catalog.translate("IDEX/IQEX Parallel Mode Warning"),
            dismiss: DialogButton(catalog.translate("No")) { onAnswer(false, dontShow) },
            confirm: DialogButton(catalog.translate("Yes")) { onAnswer(true, dontShow) }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text(message)
                Toggle(isOn: $dontShow) {
                    HStack(alignment: .center, spacing: 8) {
                        OrcaCheckBox(checked: dontShow, onCheckedChange: nil)
                        Text(catalog.translate("Don't show these warnings again"))
                    }
                }
                .toggleStyle(RowToggleStyle())
            }
            .font(theme.typography.body14)
        }
        .interactiveDismissDisabled()
    }

    private var message: String {
        var text = ""
        if !warning.all && warning.plates.count == 1 {
            let plate = warning.plates[0]
            text += catalog.format(OrcaText(msgid: "Plate %d has IDEX/IQEX parallel mode active with the following concerns:\n\n", args: [String(plate.plate)]))
            for concern in plate.warnings { text += "\u{2022} \(concern)\n\n" }
        } else {
            text += catalog.translate("The following IDEX/IQEX parallel mode concerns were detected:\n\n")
            for plate in warning.plates {
                text += catalog.format(OrcaText(msgid: "Plate %d:\n", args: [String(plate.plate)]))
                for concern in plate.warnings { text += "  \u{2022} \(concern)\n" }
                text += "\n"
            }
        }
        return text + catalog.translate("Continue slicing?")
    }
}

/// A tap on an IDEX/IQEX ghost: the tooltip GLCanvas3D::_render_imex_ghost_tooltip()
/// shows while the mouse is over one (Plater::format_imex_ghost_tooltip()), its
/// swatch and its label, and for a head of two lanes or more
/// (Plater::on_imex_ghost_click()) the filament picker of
/// IMEXFilamentPickerPopover: the head ("T%d") and the filaments of its lanes,
/// the one it prints with selected; a tap on another routes the head to it on
/// the current plate (`onPick` with the slot, from 1).
///
/// Shown while `tooltip` is set: on a phone a bottom sheet at half the screen or
/// all of it, on a larger window a dialog in its middle, as tall as its lines; a
/// swipe down, or a tap beside the dialog, is `onDismiss`.
public struct ImexGhostSheet: ViewModifier {
    let tooltip: ImexGhostTooltip?
    let enabled: Bool
    let onPick: (_ slot: Int) -> Void
    let onDismiss: () -> Void

    public init(tooltip: ImexGhostTooltip?, enabled: Bool, onPick: @escaping (_ slot: Int) -> Void, onDismiss: @escaping () -> Void) {
        self.tooltip = tooltip
        self.enabled = enabled
        self.onPick = onPick
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: tooltip, onDismissRequest: onDismiss) { tooltip in
            ImexGhostContent(tooltip: tooltip, enabled: enabled, onPick: onPick, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// ImexGhostSheet while `tooltip` is set.
    public func imexGhostSheet(
        tooltip: ImexGhostTooltip?,
        enabled: Bool,
        onPick: @escaping (_ slot: Int) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(ImexGhostSheet(tooltip: tooltip, enabled: enabled, onPick: onPick, onDismiss: onDismiss))
    }
}

private struct ImexGhostContent: View {
    let tooltip: ImexGhostTooltip
    let enabled: Bool
    let onPick: (_ slot: Int) -> Void
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let head = String(tooltip.head + 1)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                // Colour swatch + label on the same row.
                HStack(alignment: .center, spacing: 8) {
                    GhostSwatch(color: tooltip.swatch)
                    Text(label(head))
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                }
                if tooltip.picks {
                    Text(verbatim: "T\(head)")
                        .foregroundStyle(colors.text)
                        .font(theme.typography.head16)
                        .padding(.top, 8)
                    ForEach(tooltip.lanes.indices, id: \.self) { index in
                        let slot = tooltip.lanes[index]
                        let selected = slot == tooltip.selected
                        Button {
                            if !selected { onPick(slot) } else { onDismiss() }
                        } label: {
                            HStack(alignment: .center, spacing: 0) {
                                // The row takes the tap.
                                OrcaRadioButton(selected: selected, onClick: nil, enabled: enabled)
                                    .padding(.trailing, 12)
                                if let color = tooltip.laneColors.getOrNull(index) ?? nil { GhostSwatch(color: color) }
                                Text(catalog.format(OrcaText(msgid: "Filament %d", args: [String(slot)])))
                                    .foregroundStyle(colors.text)
                                    .font(theme.typography.body14)
                                    .padding(.leading, 8)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        }
                        .buttonStyle(.clickable)
                        .disabled(!enabled)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func label(_ head: String) -> String {
        if tooltip.slot < 0 {
            // TRN IDEX/IQEX ghost tooltip. %1% is the number of the physical print head.
            catalog.format(OrcaText(msgid: "T%1% — no filament routed\nAdd an extruder in the Machine tab so this head has a filament slot.", args: [head]))
        } else {
            // TRN IDEX/IQEX ghost tooltip. %1% is the number of the physical print head, %2% the filament it prints.
            catalog.format(OrcaText(msgid: "T%1% -> filament %2%", args: [head, String(tooltip.slot)]))
        }
    }
}

/// The swatch of the ghost tooltip and of the picker's filaments, as tall as the text beside it.
private struct GhostSwatch: View {
    let color: ColorRgba
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .circular)
        shape
            .fill(toColor(color))
            .strokeBorder(theme.colors.border, lineWidth: 1)
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}

/// Compose's Color(red, green, blue, alpha) of a filament's colour.
internal func toColor(_ color: ColorRgba) -> Color {
    Color(.sRGB, red: Double(color.red), green: Double(color.green), blue: Double(color.blue), opacity: Double(color.alpha))
}

/// Material's PlainTooltip is 200 points wide at most.
private let tooltipMaxWidth: CGFloat = 200
