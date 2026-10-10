// Port of :core:ui settings/RammingDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Foundation
import SwiftUI

/// OrcaSlicer's RammingDialog: the speeds a single-extruder multi-material
/// printer pushes the filament out with before it changes to another one, as a
/// curve through points dragged up and down, with the total time and volume
/// and the width and spacing of the ramming line. The desktop app warns what
/// ramming is every time the dialog opens, and so does this one. On a touch
/// screen a switch replaces the Ctrl key the desktop app holds for a constant
/// flow rate. OK writes the parameters the dialog built (`onApply`).
///
/// Shown while `parameters` is set: on a phone a cover of the whole screen,
/// the parameters under the chart; on a larger window a sheet of 900 × 600
/// points in its middle, the parameters beside the chart. Cancel and OK are in
/// its bar, and on a larger window a swipe down, or a tap beside it, closes
/// it. The warning is iOS's alert over it. A drag that starts on the chart
/// moves the point it starts at, and does not scroll the dialog.
public struct RammingDialog: ViewModifier {
    let parameters: String?
    let onApply: (String) -> Void
    let onDismiss: () -> Void

    public init(parameters: String?, onApply: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        self.parameters = parameters
        self.onApply = onApply
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        // RammingDialog fits its panel: the chart scale(480) × scale(360) and the
        // parameters beside it (RammingPanel::RammingPanel()).
        content.orcaFullScreenDialog(value: parameters, onDismissRequest: onDismiss, width: 900, height: 600) { parameters in
            RammingContent(parameters: parameters, onApply: onApply, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// RammingDialog while `parameters` is set.
    public func rammingDialog(parameters: String?, onApply: @escaping (String) -> Void, onDismiss: @escaping () -> Void) -> some View {
        modifier(RammingDialog(parameters: parameters, onApply: onApply, onDismiss: onDismiss))
    }
}

private struct RammingContent: View {
    let parameters: String
    let onApply: (String) -> Void
    let onDismiss: () -> Void
    // remember(parameters)
    @State private var chart: RammingChart
    // The chart changes in place; this makes what shows it read it again.
    @State private var revision = 0
    @State private var uniform = false
    @State private var warned = false
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(parameters: String, onApply: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        self.parameters = parameters
        self.onApply = onApply
        self.onDismiss = onDismiss
        _chart = State(initialValue: RammingChart.parse(parameters))
    }

    var body: some View {
        let _ = revision
        // RammingPanel: the chart and the parameters beside it where there is room.
        let sideBySide = layout != .compact
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Ramming customization"),
                okEnabled: true,
                onCancel: onDismiss,
                onOk: { onApply(chart.parameters()) }
            )
            ScrollView {
                if sideBySide {
                    WeightedRow(weights: [1.5, 1], spacing: 16) {
                        RammingChartView(chart: chart, revision: revision, uniform: uniform, onChanged: { revision += 1 })
                        VStack(alignment: .leading, spacing: 0) {
                            parameterColumn()
                        }
                    }
                    .padding(12)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        RammingChartView(chart: chart, revision: revision, uniform: uniform, onChanged: { revision += 1 })
                        parameterColumn()
                    }
                    .padding(12)
                }
            }
        }
        .onChange(of: parameters) { chart = RammingChart.parse(parameters) }
        .dialogAlert(catalog.translate("Warning"), isPresented: !warned) {
            Button(catalog.translate("OK")) { warned = true }
        } message: {
            Text(catalog.translate(rammingWarning))
        }
    }

    /// The parameters RammingPanel lists in sizer_param.
    @ViewBuilder
    private func parameterColumn() -> some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            Text(CoreUIStrings.rammingConstantFlow)
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaSwitch(checked: uniform, onCheckedChange: { uniform = $0 })
        }
        .padding(.vertical, 8)

        // Total ramming: the time sets the chart's width; the volume only shows.
        let time = (chart.time * 1000).toInt()
        let volume = chart.volume.toInt()
        RammingTitle(text: catalog.translate("Total ramming"))
        RammingSpin(label: catalog.translate("Time"), value: time, range: 0...5000, step: 250, unit: catalog.translate("ms")) {
            chart.setTime($0)
            revision += 1
        }
        RammingSpin(label: catalog.translate("Volume"), value: volume, range: 0...10000, step: 1, unit: catalog.translate("mm³"), enabled: false) { _ in }

        let lineWidth = chart.lineWidth
        let lineSpacing = chart.lineSpacing
        RammingTitle(text: catalog.translate("Ramming line"), top: 16)
        RammingSpin(label: catalog.translate("Width"), value: lineWidth, range: 10...300, step: 1, unit: "%") {
            chart.lineWidth = $0
            revision += 1
        }
        RammingSpin(label: catalog.translate("Spacing"), value: lineSpacing, range: 10...300, step: 1, unit: "%") {
            chart.lineSpacing = $0
            revision += 1
        }
    }
}

/// Compose's Row of children with `weight(...)`, `spacing` apart, at the top:
/// the width less the spacing is shared among the children by their weights,
/// and the row is as tall as its tallest child.
private struct WeightedRow: Layout {
    let weights: [CGFloat]
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = widths(proposal.width, subviews)
        let height = zip(subviews, widths).map { subview, width in subview.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)).height }.max() ?? 0
        return CGSize(width: widths.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(bounds.width, subviews)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }

    /// The children's widths: their shares of `width` by weight, or their own without a width.
    private func widths(_ width: CGFloat?, _ subviews: Subviews) -> [CGFloat] {
        guard let width else { return subviews.map { $0.sizeThatFits(.unspecified).width } }
        let shared = max(width - spacing * CGFloat(max(subviews.count - 1, 0)), 0)
        let total = weights.prefix(subviews.count).reduce(0, +)
        return subviews.indices.map { index in total > 0 && index < weights.count ? shared * weights[index] / total : 0 }
    }
}

private struct RammingTitle: View {
    let text: String
    var top: CGFloat = 8
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.textLabel)
            .font(theme.typography.head14)
            .padding(.top, top)
            .padding(.bottom, 8)
    }
}

/// A row of the dialog's parameters: the label, and its SpinInput.
private struct RammingSpin: View {
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    let step: Int
    let unit: String
    var enabled = true
    let onValueChange: (Int) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .foregroundStyle(theme.colors.textLabel)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaSpinInput(
                value,
                onValueChange: onValueChange,
                range: range,
                decreaseDescription: "\(label) −",
                increaseDescription: "\(label) +",
                step: step,
                unit: unit,
                enabled: enabled
            )
            .frame(width: 180)
        }
        .padding(.bottom, 4)
    }
}

/// Where a drag over the chart is: on a point from its start, or ended, as the
/// finger left the chart or started away from every point.
private enum ChartDrag {
    case dragging(index: Int, previousY: CGFloat)
    case ended
}

/// Chart::draw() and its mouse handling: the curve, filled from below in the
/// colours that grow from green to red with the speed, the points with their
/// speeds above them, and the axes. The chart is laid out in the desktop app's
/// own pixels (RammingChart) and scaled to the screen; a finger drags the point
/// nearest to it, and the drag ends when the finger leaves the chart, as the
/// mouse's does.
private struct RammingChartView: View {
    let chart: RammingChart
    let revision: Int
    let uniform: Bool
    let onChanged: () -> Void
    @State private var width: CGFloat = 0
    @State private var drag: ChartDrag?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let texts = ChartTexts(
            noRamming: catalog.translate("NO RAMMING AT ALL"),
            time: catalog.translate("Time") + " (" + catalog.translate("s") + ")",
            speed: catalog.translate("Volumetric speed") + " (" + catalog.translate("mm³/s") + ")"
        )
        // What the chart shows after its last change.
        let _ = revision
        let snapshot = ChartSnapshot.of(chart)
        let chartColors = ChartColors(area: colors.sidebarTitleBottom, border: colors.border, text: colors.textLabel, button: colors.accent)
        Canvas { context, size in
            let scale = size.width / CGFloat(RammingChart.chartWidth)
            drawChart(context, snapshot, scale, texts, chartColors)
        }
        .aspectRatio(CGFloat(RammingChart.chartWidth) / CGFloat(RammingChart.chartHeight), contentMode: .fit)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let scale = width / CGFloat(RammingChart.chartWidth)
                    guard scale > 0 else { return }
                    switch drag {
                    case nil:
                        // The finger went down: the point nearest to it, or no drag at all.
                        drag = nearestButton(chart, value.startLocation, scale, touchRadius)
                            .map { ChartDrag.dragging(index: $0, previousY: value.startLocation.y) } ?? .ended
                        // A finger that moves before the first event drags already.
                        if value.location != value.startLocation { onDragged(value.location, scale) }
                    case .dragging:
                        onDragged(value.location, scale)
                    case .ended:
                        break
                    }
                }
                .onEnded { _ in drag = nil }
        )
    }

    private func onDragged(_ position: CGPoint, _ scale: CGFloat) {
        guard case .dragging(let index, let previousY) = drag else { return }
        // mouse_left_window(): outside the chart the drag ends.
        let x = position.x / scale
        let y = position.y / scale
        let half = CGFloat(buttonSide) / 2
        if x < CGFloat(RammingChart.rectLeft) + half || x > CGFloat(RammingChart.rectRight) - half ||
            y < CGFloat(RammingChart.rectTop) + half || y > CGFloat(RammingChart.rectBottom) - half {
            drag = .ended
            return
        }
        let deltaY = Float((position.y - previousY) / scale)
        if deltaY != 0 {
            chart.drag(index, Double(deltaY), uniform: uniform)
            onChanged()
        }
        drag = .dragging(index: index, previousY: position.y)
    }
}

private struct ChartColors {
    let area: Color
    let border: Color
    let text: Color
    let button: Color
}

private struct ChartTexts {
    let noRamming: String
    let time: String
    let speed: String
}

/// A draggable point in chart pixels, with the speed it stands for.
private struct ChartButton {
    let x: Int
    let y: Int
    let speed: Double
    let visible: Bool
}

/// The chart as it is drawn: its line, its points, and the time it shows.
private struct ChartSnapshot {
    let line: [Int]
    let buttons: [ChartButton]
    let visibleWidth: Double
    let visibleHeight: Double
    let chart: RammingChart

    static func of(_ chart: RammingChart) -> ChartSnapshot {
        ChartSnapshot(
            line: chart.line,
            buttons: (0..<chart.buttonCount).map { b in
                let (x, y) = chart.button(b)
                let (sx, sy) = chart.mathToScreen(x, y)
                // visible_area.Contains()
                return ChartButton(x: sx, y: sy, speed: y, visible: x >= 0 && x <= chart.visibleWidth && y >= 0 && y <= chart.visibleHeight)
            },
            visibleWidth: chart.visibleWidth,
            visibleHeight: chart.visibleHeight,
            chart: chart
        )
    }
}

private func drawChart(_ context: GraphicsContext, _ snapshot: ChartSnapshot, _ scale: CGFloat, _ texts: ChartTexts, _ colors: ChartColors) {
    let chart = snapshot.chart
    func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: CGFloat(x) * scale, y: CGFloat(y) * scale) }
    func p(_ x: Int, _ y: Int) -> CGPoint { p(Double(x), Double(y)) }
    func line(_ from: CGPoint, _ to: CGPoint, _ color: Color) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        context.stroke(path, with: .color(color), lineWidth: scale)
    }
    func text(_ string: String, _ color: Color = colors.text) -> GraphicsContext.ResolvedText {
        // The default font, not the theme's: TextStyle(fontSize) alone.
        context.resolve(Text(string).font(.system(size: fontPx * scale)).foregroundStyle(color))
    }
    func measure(_ label: GraphicsContext.ResolvedText) -> CGSize {
        label.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
    }
    let left = RammingChart.rectLeft
    let top = RammingChart.rectTop
    let bottom = RammingChart.rectBottom

    let area = CGRect(origin: p(left, top), size: CGSize(width: CGFloat(RammingChart.rectWidth) * scale, height: CGFloat(RammingChart.rectHeight) * scale))
    context.fill(Path(area), with: .color(colors.area))
    context.stroke(Path(area), with: .color(colors.border), lineWidth: scale)

    if snapshot.visibleWidth < 0.499 {
        let label = text(texts.noRamming, noRamming)
        context.draw(label, at: p(left + RammingChart.rectWidth / 2 - RammingChart.legendSide, bottom - RammingChart.rectHeight / 2), anchor: .topLeading)
        return
    }

    let points = snapshot.line
    if points.count > 2 {
        for i in 0..<(points.count - 2) {
            let color = (444 * (Double(bottom - points[i]) / Double(RammingChart.rectHeight))).toInt()
            let column = composeColor(min(222, color), 222 - max(color - 222, 0), 60)
            line(p(left + 1 + i, points[i]), p(left + 1 + i, bottom), column)
        }
        for i in 0..<(points.count - 2) {
            line(p(left + i, points[i]), p(left + i + 1, points[i + 1]), colors.text)
        }
    }

    // draggable buttons
    for button in snapshot.buttons {
        let radius = CGFloat(buttonSide) / 2 * scale
        let center = p(button.x, button.y)
        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(circle, with: .color(colors.button))
        context.stroke(circle, with: .color(colors.text), lineWidth: scale)
    }

    // x-axis
    let tick = buttonSide / 2
    var lastMark: Float = -10000
    // int(visible_area.m_x * 10) / 10.f, of an area that starts at 0.
    var mathX = Float(Int(0 * 10)) / 10
    while Double(mathX) < snapshot.visibleWidth {
        let (x, _) = chart.mathToScreen(Double(mathX), 0.0)
        if Float(x) - lastMark >= Float(RammingChart.legendSide) {
            line(p(x, bottom + tick + 1), p(x, bottom - tick), colors.text)
            let label = text(mathX == 0 ? "0" : formatFixed(Double(mathX), 1))
            let size = measure(label)
            context.draw(label, at: CGPoint(x: CGFloat(x) * scale - size.width / 2, y: (CGFloat(bottom) + 0.8 * 10) * scale), anchor: .topLeading)
            lastMark = Float(x)
        }
        mathX += 0.1
    }

    // y-axis
    lastMark = 10000
    for mathY in 0..<snapshot.visibleHeight.toInt() {
        let (_, y) = chart.mathToScreen(0.0, Double(mathY))
        if lastMark - Float(y) < Float(RammingChart.legendSide) { continue }
        line(p(left - tick, y), p(left + tick + 1, y), colors.text)
        let label = text(String(mathY))
        let size = measure(label)
        context.draw(label, at: CGPoint(x: CGFloat(left - 10) * scale - size.width, y: CGFloat(y) * scale - size.height / 2), anchor: .topLeading)
        lastMark = Float(y)
    }

    // axis labels
    let timeLabel = text(texts.time)
    let timeSize = measure(timeLabel)
    context.draw(
        timeLabel,
        at: CGPoint(
            x: 0.5 * CGFloat(RammingChart.rectRight + left) * scale - timeSize.width / 2,
            y: (CGFloat(bottom) + 0.6 * CGFloat(RammingChart.legendSide)) * scale
        ),
        anchor: .topLeading
    )
    let speedLabel = text(texts.speed)
    let speedSize = measure(speedLabel)
    var rotated = context
    rotated.translateBy(x: speedSize.height / 2, y: 0.5 * CGFloat(bottom + top) * scale)
    rotated.rotate(by: .degrees(-90))
    rotated.draw(speedLabel, at: .zero, anchor: .center)

    // the value above each button
    for button in snapshot.buttons where button.visible {
        let sx = button.x
        let sy = button.y
        let label = text(formatFixed(button.speed, 1))
        let size = measure(label)
        let padding: CGFloat = 4
        let width = size.width / scale
        let height = size.height / scale
        let lowest = CGFloat(left) + padding * 2
        var labelX = CGFloat(sx) - width / 2
        labelX = min(max(labelX, lowest), max(lowest, CGFloat(RammingChart.rectRight) - width - padding * 2))
        var labelY = CGFloat(sy) - CGFloat(buttonSide) / 2 - height - padding * 2
        if labelY - padding * 2 < CGFloat(top) { labelY = CGFloat(sy) + CGFloat(buttonSide) / 2 + padding * 2 }
        let box = Path(
            roundedRect: CGRect(
                x: (labelX - padding) * scale,
                y: (labelY - padding) * scale,
                width: (width + 2 * padding) * scale,
                height: (height + 2 * padding) * scale
            ),
            cornerRadius: 2 * scale
        )
        context.fill(box, with: .color(colors.area.opacity(0.8)))
        context.stroke(box, with: .color(colors.border), lineWidth: scale)
        context.draw(label, at: CGPoint(x: labelX * scale, y: labelY * scale), anchor: .topLeading)
    }
}

/// Compose's Color(red, green, blue) of 0–255 components, which keeps the low eight bits of each.
private func composeColor(_ red: Int, _ green: Int, _ blue: Int) -> Color {
    Color(.sRGB, red: Double(red & 0xFF) / 255, green: Double(green & 0xFF) / 255, blue: Double(blue & 0xFF) / 255, opacity: 1)
}

/// The button nearest to a touch, within the touch radius on screen.
private func nearestButton(_ chart: RammingChart, _ touch: CGPoint, _ scale: CGFloat, _ radius: CGFloat) -> Int? {
    var best: Int?
    var bestDistance = radius
    for b in 0..<chart.buttonCount {
        let (x, y) = chart.button(b)
        let (sx, sy) = chart.mathToScreen(x, y)
        let distance = hypot(CGFloat(sx) * scale - touch.x, CGFloat(sy) * scale - touch.y)
        if distance <= bestDistance {
            best = b
            bestDistance = distance
        }
    }
    return best
}

/// The ramming warning RammingDialog shows every time it opens.
private let rammingWarning = "Ramming denotes the rapid extrusion just before a tool change in a single-extruder MM printer. Its purpose is to " +
    "properly shape the end of the unloaded filament so it does not prevent insertion of the new filament and can itself " +
    "be reinserted later. This phase is important and different materials can require different extrusion speeds to get " +
    "the good shape. For this reason, the extrusion rates during ramming are adjustable.\n\nThis is an expert-level " +
    "setting, incorrect adjustment will likely lead to jams, extruder wheel grinding into filament etc."

/// Chart::side: a draggable point's size, the width of an "m" of the desktop app's font.
private let buttonSide = 10

/// The chart's text in its own pixels.
private let fontPx: CGFloat = 12

/// The desktop app's warning colour for a ramming too short to draw.
private let noRamming = Color(.sRGB, red: Double(0xFF) / 255, green: Double(0x6F) / 255, blue: 0, opacity: 1)

/// How far from a point a finger still takes it.
private let touchRadius: CGFloat = 28
