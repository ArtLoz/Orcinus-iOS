// Port of :feature:prepare SimplifyPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// What the Simplify gizmo's window does.
final class SimplifyActions: @unchecked Sendable {
    let setUseCount: (Bool) -> Void
    let setReduction: (Int) -> Void
    let setDecimateRatio: (Float) -> Void
    let setWireframe: (Bool) -> Void
    let apply: () -> Void
    let cancel: () -> Void

    init(
        setUseCount: @escaping (Bool) -> Void,
        setReduction: @escaping (Int) -> Void,
        setDecimateRatio: @escaping (Float) -> Void,
        setWireframe: @escaping (Bool) -> Void,
        apply: @escaping () -> Void,
        cancel: @escaping () -> Void
    ) {
        self.setUseCount = setUseCount
        self.setReduction = setReduction
        self.setDecimateRatio = setDecimateRatio
        self.setWireframe = setWireframe
        self.apply = apply
        self.cancel = cancel
    }

    static let none = SimplifyActions(setUseCount: { _ in }, setReduction: { _ in }, setDecimateRatio: { _ in }, setWireframe: { _ in }, apply: {}, cancel: {})
}

/// The captions of the detail levels, from the finest.
private let reduceCaptions = ["Extra high", "High", "Medium", "Low", "Extra low"]

/// GLGizmoSimplify::on_render_input_window(): the volume's name and triangles,
/// the detail level or the decimate ratio to simplify by, each with its radio
/// button, "Show wireframe", the progress while the engine works the mesh out,
/// and Apply and Cancel. The desktop window's progress bar counts percent; the
/// engine reports none here, so the bar only runs.
///
/// The sliders are iOS's, in the accent colour, with their own thumb and track.
struct SimplifyPanel: View {
    private let plateObject: PlateObject?
    private let mode: SimplifyMode
    private let actions: SimplifyActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(plateObject: PlateObject?, mode: SimplifyMode, actions: SimplifyActions) {
        self.plateObject = plateObject
        self.mode = mode
        self.actions = actions
    }

    var body: some View {
        let colors = theme.colors
        let config = mode.config
        OrcaGizmoPanel {
            VStack(alignment: .leading, spacing: 0) {
                Text(catalog.translate("Simplify"))
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.head14)
                SimplifyInfoRow(label: catalog.translate("Mesh name") + ":", value: plateObject.map { volumeName($0, mode.volume.index) } ?? "")
                SimplifyInfoRow(label: catalog.translate("Triangles") + ":", value: mode.preview.map { String($0.original) } ?? "…")
                Separator()
                // The detail level: the largest error a collapsed edge may have. The
                // whole row picks it, and the slider has the window's width to itself.
                ChoiceRow(selected: !config.useCount, onSelect: { actions.setUseCount(false) }) {
                    Text(catalog.translate("Detail level"))
                        .foregroundStyle(config.useCount ? colors.textSide : colors.onCanvasPanel)
                        .font(theme.typography.body13)
                        // Modifier.weight(1f): what the row leaves, as Compose measures a weighted child last.
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(-1)
                    Text(catalog.translate(reduceCaptions[mode.reduction]))
                        .foregroundStyle(config.useCount ? colors.textSide : colors.accent)
                        .font(theme.typography.body13)
                }
                Slider(
                    value: Binding(get: { Float(mode.reduction) }, set: { actions.setReduction(mathRound($0)) }),
                    in: 0...Float(reduceCaptions.count - 1),
                    // steps = REDUCE_CAPTIONS.size - 2: the positions between the ends.
                    step: Float(reduceCaptions.count - 1) / Float(reduceCaptions.count - 2 + 1)
                )
                .disabled(config.useCount)
                .tint(colors.accent)
                .frame(maxWidth: .infinity)
                // The decimate ratio: the share of the triangles taken away.
                ChoiceRow(selected: config.useCount, onSelect: { actions.setUseCount(true) }) {
                    Text(catalog.translate("Decimate ratio"))
                        .foregroundStyle(config.useCount ? colors.onCanvasPanel : colors.textSide)
                        .font(theme.typography.body13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(-1)
                    PositionField(value: Double(config.decimateRatio), onValue: { actions.setDecimateRatio(Float($0)) })
                        .frame(width: ratioFieldWidth)
                    Text("%")
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                        .padding(.leading, 4)
                }
                Slider(value: Binding(get: { min(max(config.decimateRatio, 0), 100) }, set: { actions.setDecimateRatio($0) }), in: 0...100)
                    .disabled(!config.useCount)
                    .tint(colors.accent)
                    .frame(maxWidth: .infinity)
                let count = max(config.wantedCount, 0)
                Text(catalog.format(OrcaText(msgid: "%1% triangle", args: [String(count)], msgidPlural: "%1% triangles", count: Int64(count))))
                    .foregroundStyle(config.useCount ? colors.onCanvasPanel : colors.textSide)
                    .font(theme.typography.body12)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Toggle(isOn: Binding(get: { mode.wireframe }, set: { actions.setWireframe($0) })) {
                    HStack(alignment: .center, spacing: 0) {
                        OrcaCheckBox(checked: mode.wireframe, onCheckedChange: nil)
                        Text(catalog.translate("Show wireframe"))
                            .foregroundStyle(colors.onCanvasPanel)
                            .font(theme.typography.body13)
                    }
                }
                .toggleStyle(RowToggleStyle())
                Separator()
                HStack(alignment: .center, spacing: 8) {
                    ZStack {
                        if mode.running {
                            IndeterminateLinearProgress(color: colors.accent, trackColor: colors.border)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    OrcaButton(catalog.translate("Apply"), onClick: actions.apply, size: .compact, enabled: mode.canApply)
                    OrcaButton(catalog.translate("Cancel"), onClick: actions.cancel, style: .regular, size: .compact)
                }
            }
            // Modifier.width(PanelWidth) of the panel: its content as wide as the panel within its padding.
            .frame(width: panelWidth - 2 * gizmoPanelPadding, alignment: .leading)
        }
    }
}

/// ModelVolume::name as the window shows it: the object's name for its own mesh when the file named none.
private func volumeName(_ plateObject: PlateObject, _ index: Int) -> String {
    let part = plateObject.volumeAt(index)
    return if let part {
        index == 0 ? part.name.ifEmpty(plateObject.displayName()) : part.name.ifEmpty(part.shape)
    } else {
        plateObject.volume.name.ifEmpty(plateObject.displayName())
    }
}

/// A radio button with what it picks: the whole row is the touch target.
private struct ChoiceRow<Content: View>: View {
    let selected: Bool
    let onSelect: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            OrcaRadioButton(selected: selected, onClick: nil)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .padding(.top, 6)
    }
}

private struct SimplifyInfoRow: View {
    let label: String
    let value: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body13)
                .frame(width: labelWidth, alignment: .leading)
            Text(value)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body13)
                .lineLimit(1)
                .frame(width: valueWidth, alignment: .leading)
        }
        .padding(.top, 4)
    }
}

private struct Separator: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.colors.canvasPanelSeparator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }
}

/// Material 3's indeterminate LinearProgressIndicator as the Android version
/// draws it: a 4 point line with round ends, two bars running along it in
/// `color` over the track in `trackColor`, 4 points and the round ends apart,
/// one cycle of 1.8 seconds after another. It fills the width it is given.
private struct IndeterminateLinearProgress: View {
    let color: Color
    let trackColor: Color

    var body: some View {
        let color = color
        let trackColor = trackColor
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: linearAnimationDuration)
            Canvas { context, size in
                let strokeWidth = size.height
                let y = size.height / 2
                // drawLinearIndicator(): a line between two fractions, its round ends kept inside.
                func line(_ startFraction: CGFloat, _ endFraction: CGFloat, _ lineColor: Color) {
                    guard abs(endFraction - startFraction) > 0 else { return }
                    let cap = strokeWidth / 2
                    let start = min(max(startFraction * size.width, cap), size.width - cap)
                    let end = min(max(endFraction * size.width, cap), size.width - cap)
                    var path = Path()
                    path.move(to: CGPoint(x: start, y: y))
                    path.addLine(to: CGPoint(x: end, y: y))
                    context.stroke(path, with: .color(lineColor), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
                }
                let firstLineHead = keyframe(time, 0, 0.750, (0.2, 0, 0.8, 1))
                let firstLineTail = keyframe(time, 0.333, 0.850, (0.4, 0, 1, 1))
                let secondLineHead = keyframe(time, 1.000, 0.567, (0, 0, 0.65, 1))
                let secondLineTail = keyframe(time, 1.267, 0.533, (0.1, 0, 0.45, 1))
                // LinearIndicatorTrackGapSize, widened by the round ends.
                let gap = (4 + strokeWidth) / size.width
                if firstLineHead < 1 - gap {
                    line(firstLineHead > 0 ? firstLineHead + gap : 0, 1, trackColor)
                }
                if firstLineHead - firstLineTail > 0 {
                    line(firstLineHead, firstLineTail, color)
                }
                if firstLineTail > gap {
                    line(secondLineHead > 0 ? secondLineHead + gap : 0, firstLineTail < 1 ? firstLineTail - gap : 1, trackColor)
                }
                if secondLineHead - secondLineTail > 0 {
                    line(secondLineHead, secondLineTail, color)
                }
                if secondLineTail > gap {
                    line(0, secondLineTail < 1 ? secondLineTail - gap : 1, trackColor)
                }
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The value of one of the indicator's keyframe animations at `time` of the
/// cycle: 0 until `delay`, then 0 to 1 over `duration` along the cubic Bézier
/// `easing` (CubicBezierEasing), then 1.
private func keyframe(_ time: Double, _ delay: Double, _ duration: Double, _ easing: (Double, Double, Double, Double)) -> CGFloat {
    if time <= delay { return 0 }
    if time >= delay + duration { return 1 }
    let fraction = (time - delay) / duration
    let (a, b, c, d) = easing
    func bezier(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        3 * (1 - t) * (1 - t) * t * p1 + 3 * (1 - t) * t * t * p2 + t * t * t
    }
    // The curve's parameter whose x is the fraction, by bisection: x grows with it.
    var low = 0.0
    var high = 1.0
    for _ in 0..<24 {
        let middle = (low + high) / 2
        if bezier(middle, a, c) < fraction { low = middle } else { high = middle }
    }
    return CGFloat(bezier((low + high) / 2, b, d))
}

/// LinearAnimationDuration of Material 3's indicator, in seconds.
private let linearAnimationDuration = 1.8

/// Java's Math.round(float): the nearest whole number, halves up.
private func mathRound(_ value: Float) -> Int { (value + 0.5).rounded(.down).toInt() }

/// OrcaGizmoPanel's padding on either side, which the panel's width takes in.
private let gizmoPanelPadding: CGFloat = 12

private let labelWidth: CGFloat = 104
private let valueWidth: CGFloat = 190
private let ratioFieldWidth: CGFloat = 72

/// Wide enough for the sliders to be dragged with a thumb.
private let panelWidth: CGFloat = 320
