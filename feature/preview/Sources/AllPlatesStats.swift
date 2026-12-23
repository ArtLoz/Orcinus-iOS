// Port of :feature:preview AllPlatesStats.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import SwiftUI

/// The all plates stats item of the preview's plate bar
/// (GLCanvas3D::_render_imgui_select_plate_toolbar): before the plates are
/// sliced, "Slice all" or the plate being sliced over how many plates are
/// done, with a bar of the progress; red when a plate cannot be sliced; and
/// "All Plates" "Stats" once they all are. OrcaSlicer draws a picture behind
/// the texts, which a strip under the thumb has no room for.
internal struct AllPlatesItem: View {
    private let stats: AllPlatesStats
    private let enabled: Bool
    private let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    init(stats: AllPlatesStats, enabled: Bool, onClick: @escaping () -> Void) {
        self.stats = stats
        self.enabled = enabled
        self.onClick = onClick
    }

    var body: some View {
        let colors = theme.colors
        let (top, bottom): (String, String) = switch stats.state {
        case .sliced: (catalog.translate("All Plates"), catalog.translate("Stats"))
        case .failed: (catalog.translate("Failed"), "\(stats.sliced) / \(stats.total)")
        default: (stats.slicingPlate.map { catalog.translate("Slicing") + ": " + String($0) } ?? catalog.translate("Slice all"), "\(stats.sliced) / \(stats.total)")
        }
        Button(action: onClick) {
            VStack(alignment: .center, spacing: 0) {
                Text(top)
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body10)
                    .lineLimit(1)
                Text(bottom)
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body10)
                    .lineLimit(1)
                if stats.state != .sliced {
                    let bar = stats.state == .failed ? colors.alert : colors.accent
                    let done = stats.state == .failed ? 1 : min(max(stats.progress, 0), 1)
                    ZStack(alignment: .leading) {
                        colors.textDisabled
                        bar.frame(width: 56 * CGFloat(done))
                    }
                    .frame(width: 56, height: 3)
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .circular))
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .frame(minWidth: 72)
            .frame(height: theme.dimensions.minimumTouchTarget - 8)
            .background(stats.selected ? colors.accentSelected : Color.clear, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(stats.selected ? colors.accent : Color.clear, lineWidth: 1))
            .contentShape(theme.shapes.control)
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
        // A plate that cannot be sliced keeps the item from slicing them all.
        .disabled(!(enabled && stats.state != .failed))
        // Role.Tab of a plate bar whose plates are buttons too (PlateStrip), and the semantics' selected.
        .accessibilityAddTraits(stats.selected ? .isSelected : [])
        .padding(.horizontal, 2)
        .padding(.vertical, 4)
    }
}

/// GLCanvas3D::_render_imgui_select_plate_toolbar()'s marks of a plate's slice
/// state, which OrcaSlicer draws over the plate's thumbnail and the app under
/// its number: dimmed while it is not sliced, the dimming lifting from the top
/// as its slice goes on, a dark red veil with the red "!" when it failed, and
/// plain once it is sliced. The "!" stands in the corner, clear of the number.
///
/// iOS: Kotlin's BoxScope extension fills the plate's item (matchParentSize()).
internal struct PlateSliceMark: View {
    private let slice: PlateSlice
    @Environment(\.orcaTheme) private var theme

    init(slice: PlateSlice) {
        self.slice = slice
    }

    var body: some View {
        let dark = theme.colors.isDark
        // plate_bg and plate_dim
        let background = dark ? rgba(255, 255, 255, 10) : rgba(0, 0, 0, 10)
        let dim = dark ? rgba(30, 30, 30, 100) : rgba(0, 0, 0, 50)
        let area = theme.shapes.control
        switch slice.state {
        case .unsliced:
            area.fill(dim)
        case .slicing:
            ZStack(alignment: .bottom) {
                background
                GeometryReader { proxy in
                    dim
                        .frame(height: proxy.size.height * CGFloat(1 - min(max(slice.progress, 0), 1)))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .clipShape(area)
        case .failed:
            ZStack(alignment: .topTrailing) {
                area.fill(rgba(64, 1, 1, 64))
                let mark = dark ? rgba(60, 44, 48, 255) : rgba(202, 186, 186, 255)
                Canvas { context, size in
                    // The circle is 28 of the exclamation mark's units across.
                    let unit = min(size.width, size.height) / 28
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2
                    context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(rgba(225, 74, 74, 255)))
                    context.fill(
                        Path(roundedRect: CGRect(x: center.x - 2 * unit, y: center.y - 10 * unit, width: 4 * unit, height: 14 * unit), cornerRadius: 2 * unit),
                        with: .color(mark)
                    )
                    context.fill(Path(ellipseIn: CGRect(x: center.x - 2 * unit, y: center.y + 8 * unit - 2 * unit, width: 4 * unit, height: 4 * unit)), with: .color(mark))
                }
                .frame(width: 14, height: 14)
                .padding(2)
            }
        case .sliced:
            area.fill(background)
        }
    }
}

/// GCodeViewer::render_all_plates_stats(), which the preview shows instead of
/// the plate once the all plates stats item is picked and every plate with
/// objects is sliced: what the plates use of every filament they print with
/// for the objects, their support, the flushing and the wipe tower — the
/// columns only a filament uses — with their total, then the time and cost of
/// all of them.
internal struct AllPlatesStatsPanel: View {
    private let statistics: [SliceStatistics]
    private let filamentColors: [Color]
    private let imperial: Bool
    private let stealth: Bool
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    init(
        statistics: [SliceStatistics],
        filamentColors: [Color],
        imperial: Bool,
        /// The viewer's time mode is the stealth one, whose time of every plate is summed.
        stealth: Bool = false
    ) {
        self.statistics = statistics
        self.filamentColors = filamentColors
        self.imperial = imperial
        self.stealth = stealth
    }

    var body: some View {
        let colors = theme.colors
        // The filaments of every plate, in order, each summed over the plates.
        let byFilament = LinkedHashMap(grouping: statistics.flatMap(\.filaments), by: \.filament)
        let usages = byFilament.keys.sorted().map { filament in
            let plates = byFilament[filament] ?? []
            return FilamentUsage(
                filament: filament,
                model: plates.reduce(FilamentAmount.none) { sum, it in sum + it.model },
                support: plates.reduce(FilamentAmount.none) { sum, it in sum + it.support },
                flushed: plates.reduce(FilamentAmount.none) { sum, it in sum + it.flushed },
                wipeTower: plates.reduce(FilamentAmount.none) { sum, it in sum + it.wipeTower }
            )
        }
        let used = { (amount: (FilamentUsage) -> FilamentAmount) in usages.contains { amount($0).meters != 0.0 || amount($0).grams != 0.0 } }
        let columns: [(String, (FilamentUsage) -> FilamentAmount)] = [
            used(\.model) ? ("Model", \.model) : nil,
            used(\.support) ? ("Support", \.support) : nil,
            used(\.flushed) ? ("Flushed", \.flushed) : nil,
            used(\.wipeTower) ? ("Tower", \.wipeTower) : nil,
        ].compactMap { $0 }
        // The model's column alone writes its figures on one line; a Total follows the others.
        let beyondModel = columns.contains { $0.0 != "Model" }
        let cell = { (amount: FilamentAmount) in
            LegendFormat.spacedMeters(amount.meters, imperial: imperial) + (beyondModel ? "\n" : "    ") + LegendFormat.compactWeight(amount.grams, imperial: imperial)
        }

        let row = HStack(alignment: .top, spacing: 0) {
            // The filament column, with the swatch of each filament.
            TableColumn(title: catalog.translate("Filament"), cells: usages.map { String($0.filament) }) { index in
                (filamentColors.getOrNull(usages[index].filament - 1) ?? colors.accent)
                    .frame(width: 10, height: 10)
                    .padding(.trailing, 6)
            }
            ForEach(columns.indices, id: \.self) { index in
                let (title, amount) = columns[index]
                TableColumn(title: catalog.translate(title), cells: usages.map { cell(amount($0)) })
            }
            if beyondModel {
                TableColumn(
                    title: catalog.translate("Total"),
                    cells: usages.map { usage in cell(columns.reduce(FilamentAmount.none) { sum, column in sum + column.1(usage) }) }
                )
            }
        }
        .padding(.horizontal, 12)
        let time = Float(statistics.reduce(Int64(0)) { $0 + (stealth ? $1.stealthPrintTimeSeconds : $1.estimatedPrintTimeSeconds) })
        let table = VStack(alignment: .leading, spacing: 0) {
            // Compose's horizontalScroll: as wide as the table, scrolling once the canvas is narrower.
            ViewThatFits(in: .horizontal) {
                row
                ScrollView(.horizontal, showsIndicators: false) { row }
            }
            Text(catalog.translate("Total estimation"))
                .foregroundStyle(colors.onCanvasPanel)
                // Body14 in bold is Head14.
                .font(theme.typography.head14)
                .padding(.horizontal, 12)
                .padding(.top, 12)
            SummaryLine(label: catalog.translate("Total time") + ":", value: LegendFormat.shortTime(time))
            SummaryLine(label: catalog.translate("Total cost") + ":", value: LegendFormat.cost(statistics.reduce(0.0) { $0 + $1.cost }))
        }
        .padding(.vertical, 10)

        // Compose's verticalScroll: as tall as the table, scrolling once the canvas is lower.
        ViewThatFits(in: .vertical) {
            table
            ScrollView { table }
        }
        .background(colors.canvasPanel)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .circular))
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(colors.canvas)
    }
}

/// A column of the table: its bold header over a separator, and a cell for every filament.
private struct TableColumn<Leading: View>: View {
    let title: String
    let cells: [String]
    let leading: ((_ index: Int) -> Leading)?
    @Environment(\.orcaTheme) private var theme

    init(title: String, cells: [String], @ViewBuilder leading: @escaping (_ index: Int) -> Leading) {
        self.title = title
        self.cells = cells
        self.leading = leading
    }

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .foregroundStyle(colors.onCanvasPanel)
                // Body13 in bold is Head13.
                .font(theme.typography.head13)
            Rectangle()
                .fill(colors.onCanvasPanel.opacity(0.6))
                .frame(height: 1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            ForEach(cells.indices, id: \.self) { index in
                HStack(alignment: .center, spacing: 0) {
                    leading?(index)
                    Text(cells[index])
                        .foregroundStyle(colors.onCanvasPanel)
                        .font(theme.typography.body13)
                }
                .padding(.vertical, 3)
            }
        }
        // As wide as its widest text, which the separator spans.
        .fixedSize(horizontal: true, vertical: false)
        .padding(.trailing, 16)
    }
}

extension TableColumn where Leading == EmptyView {
    init(title: String, cells: [String]) {
        self.title = title
        self.cells = cells
        self.leading = nil
    }
}

private struct SummaryLine: View {
    let label: String
    let value: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(label)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body13)
            Text(value)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body13)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
    }
}

/// Compose's Color(red, green, blue, alpha) of 0 to 255.
private func rgba(_ red: Int, _ green: Int, _ blue: Int, _ alpha: Int) -> Color {
    Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: Double(alpha) / 255)
}
