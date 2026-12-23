// Port of :feature:preview ToolpathsLegend.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderGCode
import SwiftUI

/// The view types, in the order of OrcaSlicer's legend (GCodeViewer::update_by_mode()).
internal let legendViewTypes: [ToolpathsViewType] = [
    .summary,
    .featureType,
    .colorPrint,
    .speed,
    .actualSpeed,
    .acceleration,
    .jerk,
    .height,
    .width,
    .volumetricFlowRate,
    .actualVolumetricFlowRate,
    .layerTimeLinear,
    .layerTimeLogarithmic,
    .fanSpeed,
    .temperature,
    .pressureAdvance,
]

/// The preview's legend as a bottom sheet, with OrcaSlicer's content
/// (GCodeViewer::render_legend()): collapsed, the print's time, filament, and
/// layers; expanded, the view types, what the view colours with its time,
/// share, and filament, the move options, and the estimation. Lines of feature
/// types and options show or hide them. [imperial] units (use_inches) write
/// lengths in inches and weights in ounces.
///
/// iOS: the page gives the height of the navigation bar's inset (the home
/// indicator's) and of the screen, which the Android version reads from its
/// window (WindowInsets.navigationBars, LocalConfiguration). The handle and the
/// header stay above the legend as it scrolls, where they move the sheet
/// whether it is collapsed or expanded (scaffoldSheetDragArea()), as Compose's
/// sheet takes a drag at the top of its scrolled content.
internal struct ToolpathsSheet: View {
    private let view: ToolpathsView
    private let statistics: ToolpathsStatistics
    private let imperial: Bool
    private let onViewTypeChange: (ToolpathsViewType) -> Void
    private let onRoleVisibleChange: (ToolpathsRole, Bool) -> Void
    private let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void
    private let gcodeWindow: Bool
    private let onGcodeWindowChange: (Bool) -> Void
    private let layerGcodes: [LayerGcode]
    private let onTimeModeChange: (ToolpathsTimeMode) -> Void
    private let gcodeSettings: GcodeSettingsIds?
    private let header: AnyView
    private let navigationBar: CGFloat
    private let screenHeight: CGFloat
    @State private var contentHeight: CGFloat = 0
    @State private var topHeight: CGFloat = 0

    init(
        view: ToolpathsView,
        statistics: ToolpathsStatistics,
        imperial: Bool,
        onViewTypeChange: @escaping (ToolpathsViewType) -> Void,
        onRoleVisibleChange: @escaping (ToolpathsRole, Bool) -> Void,
        onOptionVisibleChange: @escaping (ToolpathsOption, Bool) -> Void,
        /// show_gcode_window, which the legend's button toggles (GUI_App::toggle_show_gcode_window()).
        gcodeWindow: Bool = true,
        onGcodeWindowChange: @escaping (Bool) -> Void = { _ in },
        /// The plate's codes on the layers, which the "Custom G-code" section lists.
        layerGcodes: [LayerGcode] = [],
        onTimeModeChange: @escaping (ToolpathsTimeMode) -> Void = { _ in },
        /// The presets a G-code file the preview shows on its own names, which the "Settings" section lists; null for none.
        gcodeSettings: GcodeSettingsIds? = nil,
        /// What stands under the handle, over the summary: the print actions.
        header: AnyView = AnyView(EmptyView()),
        navigationBar: CGFloat = 0,
        screenHeight: CGFloat = 0
    ) {
        self.view = view
        self.statistics = statistics
        self.imperial = imperial
        self.onViewTypeChange = onViewTypeChange
        self.onRoleVisibleChange = onRoleVisibleChange
        self.onOptionVisibleChange = onOptionVisibleChange
        self.gcodeWindow = gcodeWindow
        self.onGcodeWindowChange = onGcodeWindowChange
        self.layerGcodes = layerGcodes
        self.onTimeModeChange = onTimeModeChange
        self.gcodeSettings = gcodeSettings
        self.header = header
        self.navigationBar = navigationBar
        self.screenHeight = screenHeight
    }

    var body: some View {
        let totalTime = legendTotalTime(view, statistics)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                OrcaSheetHandle()
                    .frame(maxWidth: .infinity)
                header
            }
            .scaffoldSheetDragArea()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LegendSummary(view: view, statistics: statistics, imperial: imperial, totalTime: totalTime)
                    // Collapsed, the sheet ends here, above the navigation bar.
                    Color.clear.frame(height: summaryBottom + navigationBar)
                    LegendContent(
                        view: view,
                        statistics: statistics,
                        imperial: imperial,
                        totalTime: totalTime,
                        onViewTypeChange: onViewTypeChange,
                        onRoleVisibleChange: onRoleVisibleChange,
                        onOptionVisibleChange: onOptionVisibleChange,
                        gcodeWindow: gcodeWindow,
                        onGcodeWindowChange: onGcodeWindowChange,
                        layerGcodes: layerGcodes,
                        onTimeModeChange: onTimeModeChange,
                        gcodeSettings: gcodeSettings
                    )
                    Color.clear.frame(height: 16 + navigationBar)
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Expanded, the sheet leaves the model in sight above it.
            .frame(height: min(contentHeight, max(screenHeight * CGFloat(maxSheetFraction) - topHeight, 0)))
        }
    }
}

/// The legend of a wide canvas as a panel over it at the side, as OrcaSlicer
/// floats its legend over the canvas (GCodeViewer::render_legend()) with the
/// print's estimate in it: [actions] at the top, as the print and export
/// buttons that stand at the top on desktop, the print's time, filament and
/// layers under them, which fold the legend away or show it, and the legend's
/// content below, which scrolls when it is taller than the canvas leaves.
///
/// iOS: the page places the panel, as Kotlin's `modifier` does. VoiceOver reads
/// the summary as one button, which folds the legend or shows it; SwiftUI has
/// no expanded state for it, which Compose's collapse and expand actions give.
internal struct ToolpathsLegendPanel: View {
    private let view: ToolpathsView
    private let statistics: ToolpathsStatistics
    private let imperial: Bool
    private let onViewTypeChange: (ToolpathsViewType) -> Void
    private let onRoleVisibleChange: (ToolpathsRole, Bool) -> Void
    private let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void
    private let expanded: Bool
    private let onExpandedChange: (Bool) -> Void
    private let gcodeWindow: Bool
    private let onGcodeWindowChange: (Bool) -> Void
    private let layerGcodes: [LayerGcode]
    private let onTimeModeChange: (ToolpathsTimeMode) -> Void
    private let gcodeSettings: GcodeSettingsIds?
    private let actions: AnyView
    // The height of the content under the summary, which its scroll view takes while the panel leaves it the room.
    @State private var contentHeight: CGFloat = 0
    @Environment(\.orcaTheme) private var theme

    init(
        view: ToolpathsView,
        statistics: ToolpathsStatistics,
        imperial: Bool,
        onViewTypeChange: @escaping (ToolpathsViewType) -> Void,
        onRoleVisibleChange: @escaping (ToolpathsRole, Bool) -> Void,
        onOptionVisibleChange: @escaping (ToolpathsOption, Bool) -> Void,
        expanded: Bool,
        onExpandedChange: @escaping (Bool) -> Void,
        gcodeWindow: Bool = true,
        onGcodeWindowChange: @escaping (Bool) -> Void = { _ in },
        layerGcodes: [LayerGcode] = [],
        onTimeModeChange: @escaping (ToolpathsTimeMode) -> Void = { _ in },
        gcodeSettings: GcodeSettingsIds? = nil,
        actions: AnyView = AnyView(EmptyView())
    ) {
        self.view = view
        self.statistics = statistics
        self.imperial = imperial
        self.onViewTypeChange = onViewTypeChange
        self.onRoleVisibleChange = onRoleVisibleChange
        self.onOptionVisibleChange = onOptionVisibleChange
        self.expanded = expanded
        self.onExpandedChange = onExpandedChange
        self.gcodeWindow = gcodeWindow
        self.onGcodeWindowChange = onGcodeWindowChange
        self.layerGcodes = layerGcodes
        self.onTimeModeChange = onTimeModeChange
        self.gcodeSettings = gcodeSettings
        self.actions = actions
    }

    var body: some View {
        let totalTime = legendTotalTime(view, statistics)
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            actions
            Button(action: { onExpandedChange(!expanded) }) {
                HStack(alignment: .center, spacing: 0) {
                    // weight(1f): the summary takes what the icon leaves.
                    LegendSummary(view: view, statistics: statistics, imperial: imperial, totalTime: totalTime)
                    OrcaIconView(.dropDown, tint: colors.textSide, size: theme.dimensions.icon)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .padding(.trailing, 12)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.clickable)
            if expanded {
                // weight(1f, fill = false).verticalScroll(): as tall as the content, at most the room the panel leaves.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        LegendContent(
                            view: view,
                            statistics: statistics,
                            imperial: imperial,
                            totalTime: totalTime,
                            onViewTypeChange: onViewTypeChange,
                            onRoleVisibleChange: onRoleVisibleChange,
                            onOptionVisibleChange: onOptionVisibleChange,
                            gcodeWindow: gcodeWindow,
                            onGcodeWindowChange: onGcodeWindowChange,
                            layerGcodes: layerGcodes,
                            onTimeModeChange: onTimeModeChange,
                            gcodeSettings: gcodeSettings
                        )
                        Color.clear.frame(height: 12)
                    }
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: contentHeight)
            }
        }
        .frame(maxWidth: legendPanelWidth)
        // The sheet's content colour, which the panel's texts take as the sheet's do.
        .foregroundStyle(colors.text)
        .orcaSurface(colors.window.opacity(legendPanelAlpha), in: legendPanelShape, elevation: 2)
    }
}

/// render_legend() takes the estimated time of the time mode, or the viewer's own.
private func legendTotalTime(_ view: ToolpathsView, _ statistics: ToolpathsStatistics) -> Float {
    let modeTime = statistics.timeIn(view.timeMode)
    return modeTime > 0 ? modeTime : view.estimatedTime
}

/// The print's time, filament and layers, which the collapsed legend shows.
private struct LegendSummary: View {
    let view: ToolpathsView
    let statistics: ToolpathsStatistics
    let imperial: Bool
    let totalTime: Float

    var body: some View {
        OrcaSummaryRow([
            OrcaSummaryItem(icon: .monitorItemPrediction, value: LegendFormat.shortTime(totalTime), caption: PreviewStrings.summaryTime),
            OrcaSummaryItem(
                icon: .filament,
                value: LegendFormat.spacedMeters(statistics.totalUsedFilament / 1_000.0, imperial: imperial),
                caption: LegendFormat.compactWeight(statistics.totalWeight, imperial: imperial)
            ),
            OrcaSummaryItem(icon: .paramLayerHeight, value: String(view.layerZs.count), caption: PreviewStrings.summaryLayers),
        ])
    }
}

/// The view types, what the view colours, the estimation and the options: the legend under its summary.
///
/// iOS: its views stand in the column of the sheet or the panel it is drawn in, as the Android version's do.
private struct LegendContent: View {
    let view: ToolpathsView
    let statistics: ToolpathsStatistics
    let imperial: Bool
    let totalTime: Float
    let onViewTypeChange: (ToolpathsViewType) -> Void
    let onRoleVisibleChange: (ToolpathsRole, Bool) -> Void
    let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void
    let gcodeWindow: Bool
    let onGcodeWindowChange: (Bool) -> Void
    let layerGcodes: [LayerGcode]
    let onTimeModeChange: (ToolpathsTimeMode) -> Void
    let gcodeSettings: GcodeSettingsIds?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            OrcaChoiceChips(
                legendViewTypes.map { viewTypeName($0) },
                selected: max(legendViewTypes.firstIndex(of: view.viewType) ?? -1, 0),
                onSelect: { onViewTypeChange(legendViewTypes[$0]) }
            )
            .frame(maxWidth: .infinity)
            // The legend's G-code button beside the view types, lit while the window shows.
            OrcaIconButton(
                .imCode,
                contentDescription: PreviewStrings.gcodeWindow,
                onClick: { onGcodeWindowChange(!gcodeWindow) },
                tint: gcodeWindow ? colors.accent : colors.textSide
            )
            .padding(.trailing, 8)
        }
        switch view.viewType {
        case .featureType:
            FeatureTypes(view: view, statistics: statistics, totalTime: totalTime, imperial: imperial, onRoleVisibleChange: onRoleVisibleChange, onOptionVisibleChange: onOptionVisibleChange)
        case .summary:
            Summary(statistics: statistics, timeMode: view.timeMode, imperial: imperial)
        case .colorPrint:
            ColorPrint(view: view, statistics: statistics, imperial: imperial)
        case .tool:
            EmptyView()
        default:
            ColorRange(view: view, onOptionVisibleChange: onOptionVisibleChange)
        }
        if let gcodeSettings, view.viewType == .featureType || view.viewType == .tool {
            Settings(view: view, settings: gcodeSettings)
        }
        CustomGcodes(view: view, codes: layerGcodes)
        Estimation(view: view, statistics: statistics, imperial: imperial, onTimeModeChange: onTimeModeChange)
        if view.viewType == .colorPrint {
            Options(view: view, onOptionVisibleChange: onOptionVisibleChange)
        }
    }
}

/// The legend panel's width at most: a phone's sheet, for which the legend's rows are made.
private let legendPanelWidth: CGFloat = 360

/// render_legend()'s window: rounded 8 and SetNextWindowBgAlpha(0.8f), a little less see-through for its buttons.
private let legendPanelShape = RoundedRectangle(cornerRadius: 8, style: .circular)
private let legendPanelAlpha = 0.92

/// The collapsed sheet's height, its handle and summary included; the page peeks at this.
internal let sheetPeekHeight: CGFloat = 76

/// Space below the summary that completes [SheetPeekHeight]: the handle takes 20 dp and the summary 36 dp.
private let summaryBottom: CGFloat = 20

private let maxSheetFraction: Float = 0.7

private struct FeatureTypes: View {
    let view: ToolpathsView
    let statistics: ToolpathsStatistics
    let totalTime: Float
    let imperial: Bool
    let onRoleVisibleChange: (ToolpathsRole, Bool) -> Void
    let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void

    private func share(_ time: Float) -> Float { totalTime > 0 ? time / totalTime : 0 }
    private func detail(_ time: Float) -> String? {
        time > 0 ? "\(LegendFormat.shortTime(time)) · \(LegendFormat.percent(share(time)))%" : nil
    }

    var body: some View {
        OrcaLegendSection(viewTypeName(.featureType)) {
            ForEach(view.roles.indices, id: \.self) { index in
                let role = view.roles[index]
                let used = statistics.filamentPerRole[role.role] ?? RenderGCode.FilamentUsage(meters: 0.0, grams: 0.0)
                OrcaLegendItem(
                    color: rgb(role.color),
                    title: roleName(role.role),
                    detail: detail(role.time),
                    share: share(role.time),
                    usage: LegendFormat.meters(used.meters, imperial: imperial),
                    // used_filament_per_role() gives ounces in imperial units, which
                    // format_compact_weight() divides by oz_to_g once more; as OrcaSlicer shows them.
                    usageDetail: LegendFormat.compactWeight(imperial ? used.grams / ImperialUnits.ozToG : used.grams, imperial: imperial),
                    visible: role.visible,
                    onToggle: { onRoleVisibleChange(role.role, !role.visible) }
                )
            }
        }
        OrcaLegendSection(PreviewStrings.headerOptions) {
            ForEach(view.options.indices, id: \.self) { index in
                let option = view.options[index]
                if let name = optionName(option.option) {
                    if option.option == .travels {
                        // The travel line: time and share, distance and number of moves.
                        OrcaLegendItem(
                            color: rgb(option.color),
                            title: name,
                            detail: detail(view.travelsTime),
                            share: share(view.travelsTime),
                            usage: LegendFormat.distance(statistics.totalTravelDistance, imperial: imperial),
                            usageDetail: LegendFormat.compactCount(Int64(statistics.totalTravelMoves)),
                            visible: option.visible,
                            onToggle: { onOptionVisibleChange(option.option, !option.visible) }
                        )
                    } else {
                        optionLine(option, name)
                    }
                }
            }
        }
    }

    /// append_option_item()'s option_stats(), in the time mode shown.
    private func optionLine(_ option: OptionLegend, _ name: String) -> OrcaLegendItem {
        let moves = moveTypeOf(option.option).flatMap { statistics.moves[$0] }
        let seconds = option.option == .toolChanges ? statistics.totalToolChangeTime : moves?.timeIn(view.timeMode) ?? 0
        let distance: Float? = switch option.option {
        case .seams: statistics.totalSeamDistance > 0 ? statistics.totalSeamDistance : moves?.distance ?? 0
        case .wipes, .retractions, .unretractions: moves?.distance ?? 0
        default: nil
        }
        let count = LegendFormat.compactCount(Int64(moves?.count ?? 0))
        return OrcaLegendItem(
            color: rgb(option.color),
            title: name,
            detail: detail(seconds),
            share: share(seconds),
            usage: distance.map { LegendFormat.distance($0, imperial: imperial) } ?? count,
            usageDetail: distance != nil ? count : nil,
            visible: option.visible,
            onToggle: { onOptionVisibleChange(option.option, !option.visible) }
        )
    }
}

private struct ColorRange: View {
    let view: ToolpathsView
    let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void

    var body: some View {
        let (title, decimals): (String, Int) = switch view.viewType {
        case .height: (PreviewStrings.titleHeight, 2)
        case .width: (PreviewStrings.titleWidth, 2)
        case .speed: (PreviewStrings.titleSpeed, 0)
        case .actualSpeed: (PreviewStrings.titleActualSpeed, 0)
        case .acceleration: (PreviewStrings.titleAcceleration, 0)
        case .jerk: (PreviewStrings.titleJerk, 1)
        case .fanSpeed: (PreviewStrings.titleFanSpeed, 0)
        case .temperature: (PreviewStrings.titleTemperature, 0)
        case .pressureAdvance: (PreviewStrings.viewPressureAdvance, 3)
        case .volumetricFlowRate: (PreviewStrings.titleFlow, 2)
        case .actualVolumetricFlowRate: (PreviewStrings.titleActualFlow, 2)
        case .layerTimeLinear: (PreviewStrings.viewLayerTime, 1)
        case .layerTimeLogarithmic: (PreviewStrings.viewLayerTimeLog, 1)
        default: ("", 0)
        }
        OrcaLegendSection(title) {
            // append_range(): a swatch and its value for every step of the palette,
            // the highest first, the values of ColorRange::get_values().
            if !view.range.isEmpty {
                OrcaColorSteps(view.range.map { (rgb($0.color), LegendFormat.decimal($0.value, decimals)) })
            }
        }
        if [ToolpathsViewType.speed, .actualSpeed, .acceleration, .jerk].contains(view.viewType) {
            // Speeds offer the travel moves below their range.
            if let travel = view.options.first(where: { $0.option == .travels }) {
                OrcaLegendSection(PreviewStrings.headerOptions) {
                    OptionItem(option: travel, name: PreviewStrings.optionTravel, onOptionVisibleChange: onOptionVisibleChange)
                }
            }
        }
    }
}

/// render_legend()'s Summary, its total time that of the time mode shown (time_mode.time).
private struct Summary: View {
    let statistics: ToolpathsStatistics
    let timeMode: ToolpathsTimeMode
    let imperial: Bool

    var body: some View {
        OrcaLegendSection(viewTypeName(.summary)) {
            OrcaLegendValue(
                PreviewStrings.total,
                value: "\(LegendFormat.spacedMeters(statistics.totalUsedFilament / 1_000.0, imperial: imperial)) / \(LegendFormat.compactWeight(statistics.totalWeight, imperial: imperial))"
            )
            OrcaLegendValue(PreviewStrings.cost, value: LegendFormat.cost(statistics.totalCost))
            OrcaLegendValue(PreviewStrings.totalTime, value: LegendFormat.shortTime(statistics.timeIn(timeMode)))
        }
    }
}

private struct ColorPrint: View {
    let view: ToolpathsView
    let statistics: ToolpathsStatistics
    let imperial: Bool

    var body: some View {
        // render_legend(): the columns any used extruder has filament listed in,
        // each extruder's filament in them, and their sum when there is more than the model's.
        let columns: [(String, (ExtruderFilament) -> RenderGCode.FilamentUsage?)] = [
            (PreviewStrings.headerModel, { $0.model }),
            (PreviewStrings.headerSupport, { $0.support }),
            (PreviewStrings.headerFlushed, { $0.flushed }),
            (PreviewStrings.headerTower, { $0.wipeTower }),
        ].filter { _, of in view.usedExtruders.contains { extruder in statistics.filamentPerExtruder[extruder].flatMap(of) != nil } }
        let none = RenderGCode.FilamentUsage(meters: 0.0, grams: 0.0)
        let usages = view.usedExtruders.map { extruder in
            columns.map { _, of in statistics.filamentPerExtruder[extruder].flatMap(of) ?? none }
        }
        let titles = columns.map(\.0)
        OrcaLegendSection(viewTypeName(.colorPrint)) {
            ForEach(view.usedExtruders.indices, id: \.self) { index in
                let extruder = view.usedExtruders[index]
                // ARGB, as GCodeViewer::shown_filament_color() gives it.
                filamentRow(view.toolColors.getOrNull(extruder).map(argb) ?? composeGray, String(extruder + 1), usages[index], columns.count, titles)
            }
            // The sum of all rows, for more than one extruder.
            if view.usedExtruders.count > 1 {
                let sums = columns.indices.map { column in
                    RenderGCode.FilamentUsage(
                        meters: usages.reduce(0.0) { $0 + $1[column].meters },
                        grams: usages.reduce(0.0) { $0 + $1[column].grams }
                    )
                }
                filamentRow(Color.clear, PreviewStrings.headerTotal, sums, columns.count, titles)
            }
            OrcaLegendValue(PreviewStrings.filamentChangeTimes, value: LegendFormat.compactCount(Int64(statistics.totalFilamentChanges)))
            OrcaLegendValue(PreviewStrings.toolChanges, value: LegendFormat.compactCount(Int64(statistics.totalExtruderChanges)))
            OrcaLegendValue(PreviewStrings.cost, value: LegendFormat.cost(statistics.totalCost))
        }
    }

    private func filamentRow(_ color: Color, _ title: String, _ usage: [RenderGCode.FilamentUsage], _ columns: Int, _ titles: [String]) -> OrcaLegendItem {
        let total = RenderGCode.FilamentUsage(meters: usage.reduce(0.0) { $0 + $1.meters }, grams: usage.reduce(0.0) { $0 + $1.grams })
        return OrcaLegendItem(
            color: color,
            title: title,
            // With more than the model's column, each column's filament, then their total.
            detail: columns > 1
                ? usage.enumerated().map { index, part in "\(titles[index]) \(LegendFormat.spacedMeters(part.meters, imperial: imperial))" }.joined(separator: " · ")
                : nil,
            share: nil,
            usage: LegendFormat.spacedMeters(total.meters, imperial: imperial),
            usageDetail: LegendFormat.compactWeight(total.grams, imperial: imperial),
            visible: nil,
            onToggle: nil
        )
    }
}

private struct Options: View {
    let view: ToolpathsView
    let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void

    var body: some View {
        OrcaLegendSection(PreviewStrings.headerOptions) {
            ForEach(view.options.indices, id: \.self) { index in
                let option = view.options[index]
                if let name = optionName(option.option) {
                    OptionItem(option: option, name: name, onOptionVisibleChange: onOptionVisibleChange)
                }
            }
        }
    }
}

private struct OptionItem: View {
    let option: OptionLegend
    let name: String
    let onOptionVisibleChange: (ToolpathsOption, Bool) -> Void

    var body: some View {
        OrcaLegendItem(
            color: rgb(option.color),
            title: name,
            detail: nil,
            share: nil,
            usage: nil,
            usageDetail: nil,
            visible: option.visible,
            onToggle: { onOptionVisibleChange(option.option, !option.visible) }
        )
    }
}

/// render_legend()'s "Custom G-code" section: every code of the plate, its
/// kind, its layer (find_close_layer_idx(), from 1) and the time the print
/// takes before that layer in the time mode shown.

/// render_legend()'s settings section, which shows for a G-code file the
/// preview shows on its own (m_only_gcode_in_preview): the printer, process and
/// filament presets the G-code names, each filament of the used extruders.
private struct Settings: View {
    let view: ToolpathsView
    let settings: GcodeSettingsIds
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let hasFilamentSettings = !settings.filaments.isEmpty && settings.filaments.allSatisfy { !$0.isEmpty }
        if !(settings.print.isEmpty && settings.printer.isEmpty && !hasFilamentSettings) {
            OrcaLegendSection(catalog.translate("Settings")) {
                if !settings.printer.isEmpty { OrcaLegendValue(catalog.translate("Printer") + ":", value: settings.printer) }
                if !settings.print.isEmpty { OrcaLegendValue(catalog.translate("Print settings") + ":", value: settings.print) }
                ForEach(view.usedExtruders.indices, id: \.self) { index in
                    let extruder = view.usedExtruders[index]
                    let filament = settings.filaments.getOrNull(extruder) ?? ""
                    if !filament.isEmpty {
                        let label = catalog.translate("Filament") + (view.usedExtruders.count == 1 ? ":" : " \(extruder + 1)")
                        OrcaLegendValue(label, value: filament)
                    }
                }
            }
        }
    }
}

private struct CustomGcodes: View {
    let view: ToolpathsView
    let codes: [LayerGcode]
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        if !codes.isEmpty {
            OrcaLegendSection(catalog.translate("Custom G-code")) {
                OrcaLegendValue(catalog.translate("Layer"), value: catalog.translate("Time"))
                ForEach(codes.indices, id: \.self) { index in
                    let code = codes[index]
                    // Kotlin compares the Float height and the Double printZ as Doubles.
                    let layer = view.layerZs.firstIndex { abs(Double($0) - code.printZ) < Double(layerEpsilon) } ?? -1
                    let before = view.layerTimes.prefix(max(layer, 0)).reduce(0, +)
                    let kind = switch code.type {
                    case .pausePrint: "Pause"
                    case .template: "Template"
                    case .toolChange: "Tool Change"
                    case .custom: "Custom"
                    default: "Unknown"
                    }
                    OrcaLegendValue("\(catalog.translate(kind)) · \(layer + 1)", value: LegendFormat.shortTime(before))
                }
            }
        }
    }
}

/// find_close_layer_idx()'s epsilon, for the heights the G-code writes.
private let layerEpsilon: Float = 1e-4

extension ToolpathsStatistics {
    /// The print's time in [mode] (PrintEstimatedStatistics::modes).
    fileprivate func timeIn(_ mode: ToolpathsTimeMode) -> Float { mode == .stealth ? stealthTime : time }

    /// can_show_mode_button(): the G-code tells more than one time (the modes'
    /// times above 0 that short_time() writes apart).
    fileprivate func hasOtherTimeMode() -> Bool {
        Set([time, stealthTime].filter { $0 > 0 }.map(LegendFormat.shortTime)).count > 1
    }

    /// GCodeViewer::load_as_gcode(): whether the time mode shown may stay for this G-code.
    internal func keepsTimeMode() -> Bool { hasOtherTimeMode() }
}

private struct Estimation: View {
    let view: ToolpathsView
    let statistics: ToolpathsStatistics
    let imperial: Bool
    let onTimeModeChange: (ToolpathsTimeMode) -> Void
    @Environment(\.orcaCatalog) private var catalog

    private func length(_ millimeters: Double, _ grams: Double) -> String {
        "\(LegendFormat.spacedMeters(millimeters / 1_000.0, imperial: imperial)) · \(LegendFormat.compactWeight(grams, imperial: imperial))"
    }

    var body: some View {
        let featureType = view.viewType == .featureType
        let stealth = view.timeMode == .stealth
        let time = statistics.timeIn(view.timeMode)
        let prepareTime = stealth ? statistics.stealthPrepareTime : statistics.prepareTime
        let modes = statistics.hasOtherTimeMode()
        // The title names the normal mode while another one can be shown.
        let title = (featureType ? PreviewStrings.totalEstimation : PreviewStrings.timeEstimation) +
            (modes && !stealth ? " [\(catalog.translate("Normal mode"))]" : "")
        OrcaLegendSection(title) {
            if featureType {
                OrcaLegendValue(PreviewStrings.totalFilament, value: length(statistics.totalUsedFilament, statistics.totalWeight))
                // The model's filament: the total without support, flushed, and tower filament.
                let excluded = [statistics.supportFilament, statistics.flushedFilament, statistics.wipeTowerFilament]
                OrcaLegendValue(
                    PreviewStrings.modelFilament,
                    value: length(
                        statistics.totalUsedFilament - excluded.reduce(0.0) { $0 + $1.meters } * 1_000.0,
                        statistics.totalWeight - excluded.reduce(0.0) { $0 + $1.grams }
                    )
                )
                OrcaLegendValue(PreviewStrings.cost, value: LegendFormat.cost(statistics.totalCost))
            }
            if prepareTime != 0 {
                OrcaLegendValue(PreviewStrings.prepareTime, value: LegendFormat.shortTime(prepareTime))
            }
            OrcaLegendValue(PreviewStrings.modelPrintingTime, value: LegendFormat.shortTime(time - prepareTime))
            OrcaLegendValue(PreviewStrings.totalTime, value: LegendFormat.shortTime(time), emphasized: true)
            // show_mode_button()
            if modes {
                OrcaButton(
                    catalog.translate(stealth ? "Show normal mode" : "Show stealth mode"),
                    onClick: { onTimeModeChange(stealth ? .normal : .stealth) },
                    style: .regular,
                    size: .compact
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
        }
    }
}

private func rgb(_ color: Int) -> Color {
    Color(.sRGB, red: Double((color >> 16) & 0xFF) / 255, green: Double((color >> 8) & 0xFF) / 255, blue: Double(color & 0xFF) / 255, opacity: 1)
}

/// Compose's Color(Int) of an ARGB colour.
private func argb(_ color: Int) -> Color {
    Color(
        .sRGB,
        red: Double((color >> 16) & 0xFF) / 255,
        green: Double((color >> 8) & 0xFF) / 255,
        blue: Double(color & 0xFF) / 255,
        opacity: Double((color >> 24) & 0xFF) / 255
    )
}

/// Compose's Color.Gray, 0xFF888888.
private let composeGray = Color(.sRGB, red: 0x88 / 255.0, green: 0x88 / 255.0, blue: 0x88 / 255.0, opacity: 1)

/// The move type an option shows, for its statistics.
private func moveTypeOf(_ option: ToolpathsOption) -> ToolpathsMoveType? {
    switch option {
    case .wipes: .wipe
    case .retractions: .retract
    case .unretractions: .unretract
    case .seams: .seam
    case .toolChanges: .toolChange
    default: nil
    }
}

/// get_view_type_string().
internal func viewTypeName(_ type: ToolpathsViewType) -> String {
    switch type {
    case .summary: PreviewStrings.viewSummary
    case .featureType: PreviewStrings.viewFeatureType
    case .colorPrint: PreviewStrings.viewColorPrint
    case .speed: PreviewStrings.viewSpeed
    case .actualSpeed: PreviewStrings.viewActualSpeed
    case .acceleration: PreviewStrings.viewAcceleration
    case .jerk: PreviewStrings.viewJerk
    case .height: PreviewStrings.viewHeight
    case .width: PreviewStrings.viewWidth
    case .volumetricFlowRate: PreviewStrings.viewFlow
    case .actualVolumetricFlowRate: PreviewStrings.viewActualFlow
    case .layerTimeLinear: PreviewStrings.viewLayerTime
    case .layerTimeLogarithmic: PreviewStrings.viewLayerTimeLog
    case .fanSpeed: PreviewStrings.viewFanSpeed
    case .temperature: PreviewStrings.viewTemperature
    case .pressureAdvance: PreviewStrings.viewPressureAdvance
    case .tool: PreviewStrings.viewColorPrint
    }
}

/// ExtrusionEntity::role_to_string().
internal func roleName(_ role: ToolpathsRole) -> String {
    switch role {
    case .none: PreviewStrings.roleNone
    case .perimeter: PreviewStrings.roleInnerWall
    case .externalPerimeter: PreviewStrings.roleOuterWall
    case .overhangPerimeter: PreviewStrings.roleOverhangWall
    case .internalInfill: PreviewStrings.roleSparseInfill
    case .solidInfill: PreviewStrings.roleInternalSolidInfill
    case .topSolidInfill: PreviewStrings.roleTopSurface
    case .ironing: PreviewStrings.roleIroning
    case .bridgeInfill: PreviewStrings.roleBridge
    case .gapFill: PreviewStrings.roleGapInfill
    case .skirt: PreviewStrings.roleSkirt
    case .supportMaterial: PreviewStrings.roleSupport
    case .supportMaterialInterface: PreviewStrings.roleSupportInterface
    case .wipeTower: PreviewStrings.rolePrimeTower
    case .custom: PreviewStrings.roleCustom
    case .bottomSurface: PreviewStrings.roleBottomSurface
    case .internalBridgeInfill: PreviewStrings.roleInternalBridge
    case .brim: PreviewStrings.roleBrim
    case .supportTransition: PreviewStrings.roleSupportTransition
    case .mixed: PreviewStrings.roleMultiple
    }
}

/// The options append_option_item() names; the others have no line in the legend.
private func optionName(_ option: ToolpathsOption) -> String? {
    switch option {
    case .travels: PreviewStrings.optionTravel
    case .wipes: PreviewStrings.optionWipe
    case .retractions: PreviewStrings.optionRetract
    case .unretractions: PreviewStrings.optionUnretract
    case .seams: PreviewStrings.optionSeams
    case .toolChanges: PreviewStrings.optionFilamentChanges
    default: nil
    }
}
