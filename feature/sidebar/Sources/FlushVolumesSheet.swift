// Port of :feature:sidebar FlushVolumesSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// OrcaSlicer's WipingDialog: how much filament goes into the wipe tower when
/// the print changes from one filament to another, a volume per pair. The
/// desktop dialog is a table with a row and a column per filament; a phone shows
/// the same table, scrolled sideways when the plate has many filaments, with the
/// filament of every row and column marked by its colour.
///
/// iOS: a sheet, shown while `volumes` is set, as tall as the table, with its
/// title and OK in the sheet's bar; Re-calculate stays under the table. A
/// swipe down is `onDismiss`.
struct FlushVolumesSheet: ViewModifier {
    let volumes: FlushVolumes?
    /// The colour of every filament of the plate, as the sidebar shows them.
    let colors: [Color]
    let onDismiss: () -> Void
    let onApply: (_ matrix: [Double], _ multipliers: [Double]) -> Void

    init(
        volumes: FlushVolumes?,
        colors: [Color],
        onDismiss: @escaping () -> Void,
        onApply: @escaping (_ matrix: [Double], _ multipliers: [Double]) -> Void
    ) {
        self.volumes = volumes
        self.colors = colors
        self.onDismiss = onDismiss
        self.onApply = onApply
    }

    func body(content: Content) -> some View {
        content.dialogSheet(value: volumes, onDismissRequest: onDismiss) { volumes in
            FlushVolumesContent(volumes: volumes, colors: colors, onApply: onApply)
        }
    }
}

extension View {
    /// FlushVolumesSheet while `volumes` is set.
    func flushVolumesSheet(
        volumes: FlushVolumes?,
        colors: [Color],
        onDismiss: @escaping () -> Void,
        onApply: @escaping (_ matrix: [Double], _ multipliers: [Double]) -> Void
    ) -> some View {
        modifier(FlushVolumesSheet(volumes: volumes, colors: colors, onDismiss: onDismiss, onApply: onApply))
    }
}

private struct FlushVolumesContent: View {
    let volumes: FlushVolumes
    let colors: [Color]
    let onApply: (_ matrix: [Double], _ multipliers: [Double]) -> Void
    // The edited table, as text while it is being typed into.
    @State private var cells: [String]
    @State private var multipliers: [String]
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(volumes: FlushVolumes, colors: [Color], onApply: @escaping (_ matrix: [Double], _ multipliers: [Double]) -> Void) {
        self.volumes = volumes
        self.colors = colors
        self.onApply = onApply
        _cells = State(initialValue: volumes.matrix.map(formatVolume))
        _multipliers = State(initialValue: volumes.multipliers.map(formatMultiplier))
    }

    private func apply() {
        let matrix = cells.map { $0.replacingOccurrences(of: ",", with: ".").toDoubleOrNull() ?? 0.0 }
        let factors = multipliers.map { $0.replacingOccurrences(of: ",", with: ".").toDoubleOrNull().map { coerceIn($0, minMultiplier, maxMultiplier) } ?? 1.0 }
        onApply(matrix, factors)
    }

    var body: some View {
        // Kotlin's `theme`: OrcaTheme.colors, beside the filaments' `colors`.
        let themeColors = theme.colors
        let filaments = volumes.filaments
        // A printer with one nozzle has a single table, as the desktop dialog shows.
        let nozzle = 0
        DialogSheet(
            catalog.translate("Flushing volumes"),
            dismiss: nil,
            confirm: DialogButton(catalog.translate("OK"), action: apply)
        ) {
            Text(catalog.translate("Flushing volume (mm³) for each filament pair."))
                .foregroundStyle(themeColors.textSide)
                .font(theme.typography.body12)
            Text(String(format: catalog.translate("Suggestion: Flushing Volume in range [%d, %d]"), locale: locale, 0, suggestedMax))
                .foregroundStyle(themeColors.textSide)
                .font(theme.typography.body12)
                .padding(.bottom, 8)

            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Multiplier"))
                    .foregroundStyle(themeColors.text)
                    .font(theme.typography.body14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaTextField(
                    multipliers.getOrNull(nozzle) ?? "1.00",
                    onValueChange: { typed in multipliers = replaced(multipliers, nozzle, typed) }
                )
                .keyboardType(.decimalPad)
                .submitLabel(.done)
                .frame(width: 120)
            }
            .padding(.bottom, 8)

            // The table: a column per filament printed into, a row per filament
            // printed from, as the desktop dialog lays it out.
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 0) {
                        Color.clear.frame(width: headerWidth, height: 0)
                        ForEach(0..<filaments, id: \.self) { to in FilamentHeader(to, colors) }
                    }
                    ForEach(0..<filaments, id: \.self) { from in
                        HStack(alignment: .center, spacing: 0) {
                            // Compose's width(72.dp) of the header is held to the 40 dp of its box.
                            FilamentHeader(from, colors, width: headerWidth)
                                .frame(width: headerWidth, alignment: .leading)
                            ForEach(0..<filaments, id: \.self) { to in
                                let at = nozzle * filaments * filaments + from * filaments + to
                                if from == to {
                                    // A filament is never flushed into itself.
                                    Text("—")
                                        .foregroundStyle(themeColors.textDisabled)
                                        .font(theme.typography.body14)
                                        .multilineTextAlignment(.center)
                                        .frame(width: cellWidth)
                                } else {
                                    OrcaTextField(
                                        cells.getOrNull(at) ?? "0",
                                        onValueChange: { typed in cells = replaced(cells, at, typed) }
                                    )
                                    .keyboardType(.numberPad)
                                    .submitLabel(.next)
                                    .padding(.horizontal, 2)
                                    .frame(width: cellWidth)
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

            HStack(spacing: 8) {
                // The desktop dialog works the volumes out from the filament
                // colours again (CalcFlushingVolumes). The table holds the
                // volumes themselves; the multiplier is applied when the print
                // changes filament, not here.
                OrcaButton(catalog.translate("Re-calculate"), onClick: { cells = volumes.automatic.map(formatVolume) }, style: .regular)
                    .orcaButtonFillsWidth()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        // remember(volumes): the table of other volumes starts again.
        .onChange(of: volumes) {
            cells = volumes.matrix.map(formatVolume)
            multipliers = volumes.multipliers.map(formatMultiplier)
        }
    }
}

/// The filament of a row or a column: its number over its colour.
private struct FilamentHeader: View {
    let index: Int
    let colors: [Color]
    /// iOS: the header's width, Compose's CELL_WIDTH, which a narrower box holds it to.
    let width: CGFloat
    @Environment(\.orcaTheme) private var theme

    init(_ index: Int, _ colors: [Color], width: CGFloat = cellWidth) {
        self.index = index
        self.colors = colors
        self.width = width
    }

    var body: some View {
        OrcaFilamentSlot(index + 1, color: colors.getOrNull(index) ?? theme.colors.accent)
            .frame(width: 22, height: 22)
            .frame(width: width)
            .frame(minHeight: 28)
    }
}

private func replaced(_ list: [String], _ at: Int, _ value: String) -> [String] {
    list.enumerated().map { index, existing in index == at ? value : existing }
}

/// A volume as the desktop dialog shows it: whole cubic millimetres.
private func formatVolume(_ value: Double) -> String { String(value.roundToInt()) }

/// String.format(Locale.US, "%.2f", value), as Java rounds it.
private func formatMultiplier(_ value: Double) -> String { formatFixed(value, 2) }

/// The range the desktop dialog suggests for a volume.
private let suggestedMax = 700

/// The multiplier the desktop dialog allows (g_min_flush_multiplier, g_max_flush_multiplier).
private let minMultiplier = 0.0
private let maxMultiplier = 3.0

private let cellWidth: CGFloat = 72
private let headerWidth: CGFloat = 40

/// Kotlin's coerceIn(): `value` within `minimum` and `maximum`; NaN as it is.
private func coerceIn(_ value: Double, _ minimum: Double, _ maximum: Double) -> Double {
    if value < minimum { return minimum }
    if value > maximum { return maximum }
    return value
}
