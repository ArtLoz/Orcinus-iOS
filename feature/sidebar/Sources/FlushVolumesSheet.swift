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
        content.modifier(Compose.SheetPresentation(value: volumes, onDismissRequest: onDismiss) { volumes in
            FlushVolumesContent(volumes: volumes, colors: colors, onApply: onApply)
        })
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
        let matrix = cells.map { Compose.doubleOrNull($0.replacingOccurrences(of: ",", with: ".")) ?? 0.0 }
        let factors = multipliers.map { Compose.doubleOrNull($0.replacingOccurrences(of: ",", with: ".")).map { Compose.coerceIn($0, minMultiplier, maxMultiplier) } ?? 1.0 }
        onApply(matrix, factors)
    }

    var body: some View {
        // Kotlin's `theme`: OrcaTheme.colors, beside the filaments' `colors`.
        let themeColors = theme.colors
        let filaments = volumes.filaments
        // A printer with one nozzle has a single table, as the desktop dialog shows.
        let nozzle = 0
        Compose.DialogSheet(
            catalog.translate("Flushing volumes"),
            dismiss: nil,
            confirm: Compose.DialogButton(catalog.translate("OK"), action: apply)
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

/// How the Android version's dialogs show on iOS and what Kotlin's strings
/// give it, as core/ui's compose/ has them for its own views alone
/// (Dialogs.swift, KotlinStrings.swift).
private enum Compose {
    /// A dialog or a bottom sheet: iOS's sheet of `sheet`, shown while `value`
    /// is set, with the value it shows, which it keeps while it goes away. A
    /// swipe down, or a tap outside a form sheet on an iPad, is Compose's
    /// onDismissRequest, after which the sheet stays away until `value` changes.
    struct SheetPresentation<Value: Equatable, Sheet: View>: ViewModifier {
        let value: Value?
        let onDismissRequest: () -> Void
        let sheet: (Value) -> Sheet
        /// The value shown last, which the sheet keeps while it goes away.
        @State private var shown: Value?
        /// The user dismissed the sheet of the value.
        @State private var dismissed = false

        init(value: Value?, onDismissRequest: @escaping () -> Void, @ViewBuilder sheet: @escaping (Value) -> Sheet) {
            self.value = value
            self.onDismissRequest = onDismissRequest
            self.sheet = sheet
        }

        func body(content: Content) -> some View {
            content
                .sheet(
                    isPresented: Binding(
                        get: { value != nil && !dismissed },
                        set: { presented in
                            // Only the user's dismissal sets it: a sheet the caller's state hides goes by itself.
                            if !presented, value != nil, !dismissed {
                                dismissed = true
                                onDismissRequest()
                            }
                        }
                    )
                ) {
                    if let value = value ?? shown { sheet(value) }
                }
                .onChange(of: value, initial: true) {
                    dismissed = false
                    if let value { shown = value }
                }
        }
    }

    /// A button of a dialog's navigation bar, the OrcaButton of Compose's
    /// confirmButton or dismissButton: its text, whether it can be pressed, and
    /// what it does.
    struct DialogButton {
        let text: String
        let enabled: Bool
        let action: () -> Void

        init(_ text: String, enabled: Bool = true, action: @escaping () -> Void) {
            self.text = text
            self.enabled = enabled
            self.action = action
        }
    }

    /// A dialog as iOS shows it: a sheet whose navigation bar holds its title,
    /// the dismiss button (Cancel) at the start and the confirm button (OK) at
    /// the end, over its content in OrcaSlicer's colours, which scrolls once it
    /// is taller than the screen. The sheet is as tall as its content and bars;
    /// on an iPad it is a form sheet, of the form's size.
    struct DialogSheet<Content: View>: View {
        private let title: String
        private let dismiss: DialogButton?
        private let confirm: DialogButton?
        private let content: Content
        @Environment(\.orcaTheme) private var theme
        @State private var contentHeight: CGFloat = 0
        /// The navigation bar above the content and the inset below it.
        @State private var bars: CGFloat = 0

        init(_ title: String, dismiss: DialogButton?, confirm: DialogButton?, @ViewBuilder content: () -> Content) {
            self.title = title
            self.dismiss = dismiss
            self.confirm = confirm
            self.content = content()
        }

        var body: some View {
            let colors = theme.colors
            let detents: Set<PresentationDetent> = contentHeight > 0 ? [.height(contentHeight + bars)] : [.medium]
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content
                    }
                    // textContentColor
                    .foregroundStyle(colors.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .background {
                    // The safe area of the whole sheet: the bar, and the home
                    // indicator or the keyboard where it covers the sheet.
                    Color.clear
                        .ignoresSafeArea()
                        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { bars = $0 }
                }
                .background(colors.window)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if let dismiss {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(dismiss.text, action: dismiss.action)
                                .disabled(!dismiss.enabled)
                        }
                    }
                    if let confirm {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(confirm.text, action: confirm.action)
                                .disabled(!confirm.enabled)
                        }
                    }
                }
            }
            .tint(colors.accent)
            .presentationDetents(detents)
            .presentationSizing(.form)
            .presentationBackground(colors.window)
        }
    }

    /// Kotlin's toDoubleOrNull(): a Java floating-point literal (digits with a
    /// point and an exponent, a hexadecimal one, NaN or Infinity, with a sign
    /// and an f or d after it), the control characters and spaces around it
    /// left out, read as Double.parseDouble() reads it; nil for anything else.
    static func doubleOrNull(_ string: String) -> Double? {
        let scalars = Array(string.unicodeScalars)
        var start = 0
        var end = scalars.count
        while start < end && scalars[start].value <= 0x20 { start += 1 }
        while end > start && scalars[end - 1].value <= 0x20 { end -= 1 }
        var text = ""
        text.unicodeScalars.append(contentsOf: scalars[start..<end])
        guard let match = text.wholeMatch(of: javaFloatLiteral) else { return nil }
        let sign = match.output.1 == "-" ? -1.0 : 1.0
        let literal = String(match.output.2)
        if literal == "NaN" { return .nan }
        if literal == "Infinity" { return sign * .infinity }
        // The type suffix f, F, d or D says nothing of the value.
        let number = literal.last.map { "fFdD".contains($0) } == true ? String(literal.dropLast()) : literal
        return Double(number).map { sign * $0 }
    }

    /// Kotlin's ScreenFloatValueRegEx without the spaces around it: the sign, then
    /// NaN, Infinity, or a decimal or hexadecimal literal with its type suffix.
    /// Java's \p{Digit} is the ASCII digits alone.
    nonisolated(unsafe) static let javaFloatLiteral = /([+-]?)(NaN|Infinity|(?:(?:[0-9]+\.?[0-9]*(?:[eE][+-]?[0-9]+)?|\.[0-9]+(?:[eE][+-]?[0-9]+)?|(?:0[xX][0-9a-fA-F]+\.?|0[xX][0-9a-fA-F]*\.[0-9a-fA-F]+)[pP][+-]?[0-9]+)[fFdD]?))/

    /// Kotlin's coerceIn(): `value` within `minimum` and `maximum`; NaN as it is.
    static func coerceIn(_ value: Double, _ minimum: Double, _ maximum: Double) -> Double {
        if value < minimum { return minimum }
        if value > maximum { return maximum }
        return value
    }
}
