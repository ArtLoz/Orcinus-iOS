// Port of :feature:sidebar GradientCurveEditor.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI
import UIKit

/// GradientCurveEditor of OrcaSlicer 2.5: the first component's share over the
/// model's height ([curve], whose y is that share) and the second's, the
/// mirror of it, on a 10 % grid with the blend band's limits dashed. The
/// selected curve is drawn thick with its anchors, which a finger drags; a
/// touch on its line puts an anchor there and drags it; a touch on the other
/// curve selects that one; a long press on an inner anchor removes it, as the
/// desktop's right click does. [onChange] gets the curve whenever the desktop
/// editor raises wxEVT_GRADIENT_CURVE_CHANGED: an anchor added, straightened,
/// removed, or released after a drag.
///
/// iOS: a recognizer of UIKit takes the touches that hit a curve or an anchor
/// and leaves the others to the sheet's scroll view, as Compose's
/// pointerInput() consumes only those.
struct GradientCurveEditor: View {
    private let curve: [GradientPoint]
    private let colorLow: Color
    private let colorHigh: Color
    private let onChange: ([GradientPoint]) -> Void
    @State private var editing: CurveEditing
    /// 11.sp, which grows with the text size of the system.
    @ScaledMetric(relativeTo: .body) private var labelSize: CGFloat = 11
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.self) private var environment

    init(curve: [GradientPoint], colorLow: Color, colorHigh: Color, onChange: @escaping ([GradientPoint]) -> Void) {
        self.curve = curve
        self.colorLow = colorLow
        self.colorHigh = colorHigh
        self.onChange = onChange
        _editing = State(initialValue: CurveEditing(curve: curve))
    }

    var body: some View {
        let colors = theme.colors
        // rememberUpdatedState(onChange)
        let _ = (editing.onChange = onChange)
        let _ = (editing.pixels = displayScale)
        let points = editing.points
        let selected = editing.selected
        let yTitle = catalog.translate("Material Ratio")
        let xTitle = catalog.translate("Model Height")
        let background = colors.window.resolve(in: environment)
        let low = colorLow.resolve(in: environment)
        let high = colorHigh.resolve(in: environment)
        let grid = colors.border
        let axis = colors.textSide
        Canvas { context, size in
            // The widths in pixels, which Kotlin draws in, as points.
            let pixel = 1 / displayScale
            let rect = plotRect(size)
            // draw_mixed_gradient_plot(): the 10 x 10 grid.
            for i in 0...gridDivisions {
                let x = rect.minX + rect.width * CGFloat(i) / CGFloat(gridDivisions)
                let y = rect.minY + rect.height * CGFloat(i) / CGFloat(gridDivisions)
                context.stroke(line(CGPoint(x: x, y: rect.minY), CGPoint(x: x, y: rect.maxY)), with: .color(grid), lineWidth: pixel)
                context.stroke(line(CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)), with: .color(grid), lineWidth: pixel)
            }
            let unbounded = CGSize(width: CGFloat.infinity, height: .infinity)
            let label = Font.system(size: labelSize)
            let yTitleText = context.resolve(Text(yTitle).font(label).foregroundStyle(colors.textSide))
            let xTitleText = context.resolve(Text(xTitle).font(label).foregroundStyle(colors.textSide))
            let percentText = context.resolve(Text("100%").font(label.weight(.semibold)).foregroundStyle(colors.text))
            let yTitleSize = yTitleText.measure(in: unbounded)
            let xTitleSize = xTitleText.measure(in: unbounded)
            let percentSize = percentText.measure(in: unbounded)
            let arrowHalf: CGFloat = 5
            let arrowLen: CGFloat = 10
            let axisStroke = 2 * pixel
            // The y axis up to its title, with its arrow.
            let yTitleY = max(0, rect.minY - yTitleSize.height - 1 - percentSize.height - 2)
            context.stroke(line(CGPoint(x: rect.minX, y: yTitleY + arrowLen), CGPoint(x: rect.minX, y: rect.maxY)), with: .color(axis), lineWidth: axisStroke)
            context.fill(
                triangle(
                    CGPoint(x: rect.minX, y: yTitleY),
                    CGPoint(x: rect.minX - arrowHalf, y: yTitleY + arrowLen),
                    CGPoint(x: rect.minX + arrowHalf, y: yTitleY + arrowLen)
                ),
                with: .color(axis)
            )
            // The x axis, its arrow kept clear of its title.
            let xAxisY = rect.maxY
            let arrowMax = size.width - xTitleSize.width - 4 - 6 - arrowLen
            let arrowTail = max(rect.maxX + arrowLen, min(rect.maxX + 10, arrowMax))
            let arrowTip = arrowTail + arrowLen
            context.stroke(line(CGPoint(x: rect.minX, y: xAxisY), CGPoint(x: arrowTail, y: xAxisY)), with: .color(axis), lineWidth: axisStroke)
            context.fill(
                triangle(CGPoint(x: arrowTip, y: xAxisY), CGPoint(x: arrowTail, y: xAxisY - arrowHalf), CGPoint(x: arrowTail, y: xAxisY + arrowHalf)),
                with: .color(axis)
            )
            // "Material Ratio" with "100%" under it, "100%" at the end of the x axis, then "Model Height".
            let labelLeft = rect.minX + 10
            context.draw(yTitleText, at: CGPoint(x: labelLeft, y: yTitleY), anchor: .topLeading)
            context.draw(percentText, at: CGPoint(x: labelLeft, y: yTitleY + yTitleSize.height + 1), anchor: .topLeading)
            context.draw(percentText, at: CGPoint(x: rect.maxX - percentSize.width, y: xAxisY), anchor: .topLeading)
            context.draw(xTitleText, at: CGPoint(x: arrowTip + 4, y: xAxisY - xTitleSize.height / 2), anchor: .topLeading)
            // The blend band's limits, kGradientMinRatio and kGradientMaxRatio.
            let dash = luminance(background) > 0.5 ? Color(.sRGB, red: 38.0 / 255, green: 46.0 / 255, blue: 48.0 / 255) : .white
            for ratio in [GradientCurve.minRatio, 1.0 - GradientCurve.minRatio] {
                let y = rect.minY + CGFloat(floor((1.0 - ratio) * Double(rect.height * displayScale) + 1e-6)) * pixel
                dashedLine(context, dash, CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y))
            }
            // The other curve first, the selected one over it, outlined when it is near the background's colour.
            for curveIndex in [1 - selected, selected] {
                var color = curveIndex == 0 ? low : high
                // A transparent filament would be invisible.
                if color.opacity == 0 { color.opacity = 150.0 / 255 }
                let stroke = curveIndex == selected ? strokeSelected : strokeUnselected
                let path = curvePath(points, curveIndex, rect, displayScale)
                if distance(color, background) < backgroundSimilar {
                    context.stroke(path, with: .color(axis.opacity(0.5)), style: StrokeStyle(lineWidth: stroke + outlineExtra, lineCap: .round))
                }
                context.stroke(path, with: .color(Color(color)), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
            }
            // The selected curve's anchors.
            for point in points {
                let center = dataToPx(rect, point.x, GradientCurve.visual(selected, point.y))
                let circle = Path(ellipseIn: CGRect(x: center.x - pointRadius, y: center.y - pointRadius, width: 2 * pointRadius, height: 2 * pointRadius))
                context.fill(circle, with: .color(.white))
                context.stroke(circle, with: .color(axis), lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(260.0 / 200.0, contentMode: .fit)
        .contentShape(Rectangle())
        .gesture(CurveTouches(editing: editing))
        // LaunchedEffect(curve)
        .onChange(of: curve, initial: true) { editing.follow(curve) }
    }
}

/// The curve as the finger edits it, and what a touch does with it: the state
/// of the composable and the body of its awaitEachGesture.
@MainActor
@Observable
private final class CurveEditing {
    /// The curve as the finger edits it; a curve from outside (a turned direction) replaces it.
    private(set) var points: [GradientPoint]
    private(set) var selected = 0
    @ObservationIgnored private var emitted: [GradientPoint]
    @ObservationIgnored var onChange: ([GradientPoint]) -> Void = { _ in }
    @ObservationIgnored var pixels: CGFloat = 1

    /// What a finger that went down does until it lifts.
    enum Touch {
        /// The anchor waits for a long press, a release or a drag.
        case holding(Int)
        case dragging(Int, moved: Bool)
        /// The touch did its work; the rest of it does nothing.
        case spent
    }

    init(curve: [GradientPoint]) {
        points = curve
        emitted = curve
    }

    func follow(_ curve: [GradientPoint]) {
        if curve != emitted {
            points = curve
            emitted = curve
        }
    }

    private func change() {
        emitted = points
        onChange(points)
    }

    /// The finger goes down at `at`; nil when it hits nothing, and the touch is not the editor's.
    func down(_ at: CGPoint, _ size: CGSize) -> Touch? {
        let rect = plotRect(size)
        // 1) An anchor of the selected curve: its bent tangents go, and it follows the finger.
        let index = hitAnchor(points, selected, rect, at, anchorTouchRadius)
        if index >= 0 {
            let anchor = points[index]
            points = GradientCurve.straightened(points, index)
            if anchor.tangentIn.isFinite || anchor.tangentOut.isFinite { change() }
            return .holding(index)
        }
        // 2) The line of a curve.
        guard let hit = hitCurve(points, selected, rect, at, curveTouchRadius, pixels) else { return nil }
        // 3) The other curve becomes the selected one.
        if hit.curve != selected {
            selected = hit.curve
            return .spent
        }
        // 4) An anchor on the selected curve where it runs, dragged from there on.
        guard let inserted = GradientCurve.inserted(points, hit.segment, Double(pxToData(rect, at).x)) else { return .spent }
        points = inserted.first
        change()
        return .dragging(inserted.second, moved: false)
    }

    /// on_right_down(): a long press on an inner anchor without moving removes it.
    func held(_ index: Int) {
        if index > 0, index < points.count - 1 {
            points = GradientCurve.removed(points, index)
            change()
        }
    }

    /// on_motion(): the anchor follows the finger.
    func drag(_ index: Int, _ at: CGPoint, _ size: CGSize) {
        let data = pxToData(plotRect(size), at)
        points = GradientCurve.moved(points, index, Double(data.x), GradientCurve.visual(selected, Double(data.y)))
    }

    /// on_left_up(): the curve once released.
    func dropped() { change() }
}

/// The touches on the editor's curves.
private struct CurveTouches: UIGestureRecognizerRepresentable {
    let editing: CurveEditing

    func makeUIGestureRecognizer(context: Context) -> CurveTouchRecognizer { CurveTouchRecognizer(editing: editing) }
}

/// Begins as soon as a finger goes down on a curve or an anchor, so the scroll
/// view around the editor does not take it, and fails at once elsewhere.
private final class CurveTouchRecognizer: UIGestureRecognizer {
    private let editing: CurveEditing
    private var finger: UITouch?
    private var start = CGPoint.zero
    private var touch = CurveEditing.Touch.spent
    private var longPress: Task<Void, Never>?

    init(editing: CurveEditing) {
        self.editing = editing
        super.init(target: nil, action: nil)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let down = touches.first, let view else { return }
        let at = down.location(in: view)
        guard let touch = editing.down(at, view.bounds.size) else {
            state = .failed
            return
        }
        finger = down
        start = at
        self.touch = touch
        state = .began
        if case .holding(let index) = touch {
            longPress = Task { [weak self] in
                try? await Task.sleep(for: longPressDuration)
                guard !Task.isCancelled, let self, case .holding = self.touch else { return }
                self.touch = .spent
                self.editing.held(index)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger), let view else { return }
        let at = finger.location(in: view)
        switch touch {
        case .holding(let index):
            if hypot(at.x - start.x, at.y - start.y) > touchSlop {
                longPress?.cancel()
                touch = .dragging(index, moved: false)
            }
        case .dragging(let index, _):
            if at != finger.previousLocation(in: view) {
                editing.drag(index, at, view.bounds.size)
                touch = .dragging(index, moved: true)
            }
        case .spent: break
        }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        if case .dragging(_, let moved) = touch, moved { editing.dropped() }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        state = .cancelled
    }

    override func reset() {
        super.reset()
        longPress?.cancel()
        longPress = nil
        finger = nil
        touch = .spent
    }
}

/// mixed_gradient_plot_rect(): the square plot, its right and bottom margins holding the axes' arrows and titles.
private func plotRect(_ size: CGSize) -> CGRect {
    let x = size.width * plotLeft
    let y = size.height * plotTop
    let side = max(1, min(size.width * plotRight - x, size.height * plotBottom - y))
    return CGRect(x: x, y: y, width: side, height: side)
}

/// data_to_px_f(): y up.
private func dataToPx(_ rect: CGRect, _ x: Double, _ y: Double) -> CGPoint {
    CGPoint(x: rect.minX + CGFloat(x) * rect.width, y: rect.minY + CGFloat(1.0 - y) * rect.height)
}

/// px_to_data(), clamped into the plot.
private func pxToData(_ rect: CGRect, _ position: CGPoint) -> CGPoint {
    CGPoint(
        x: min(max((position.x - rect.minX) / max(1, rect.width), 0), 1),
        y: min(max(1 - (position.y - rect.minY) / max(1, rect.height), 0), 1)
    )
}

/// Two samples a pixel.
private func samples(_ rect: CGRect, _ pixels: CGFloat) -> Int { max(128, Int((rect.width * pixels * 2).rounded())) }

/// The curve as on_paint() draws it: the selected component's share, sampled across the plot.
private func curvePath(_ points: [GradientPoint], _ curve: Int, _ rect: CGRect, _ pixels: CGFloat) -> Path {
    var path = Path()
    if points.count < 2 { return path }
    let count = samples(rect, pixels)
    for s in 0...count {
        let x = Double(s) / Double(count)
        let p = dataToPx(rect, x, GradientCurve.visual(curve, GradientCurve.sample(points, x)))
        if s == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    return path
}

/// hit_test(): the anchor of the selected curve nearest the touch within [radius], -1 for none.
private func hitAnchor(_ points: [GradientPoint], _ selected: Int, _ rect: CGRect, _ at: CGPoint, _ radius: CGFloat) -> Int {
    var best = -1
    var bestDistance = radius
    for (index, point) in points.enumerated() {
        let anchor = dataToPx(rect, point.x, GradientCurve.visual(selected, point.y))
        let distance = hypot(anchor.x - at.x, anchor.y - at.y)
        if distance <= bestDistance {
            best = index
            bestDistance = distance
        }
    }
    return best
}

/// hit_test_curve(): the curve whose line passes within [radius] of the
/// touch, the selected one first, with the segment that covers its height.
private func hitCurve(
    _ points: [GradientPoint],
    _ selected: Int,
    _ rect: CGRect,
    _ at: CGPoint,
    _ radius: CGFloat,
    _ pixels: CGFloat
) -> (curve: Int, segment: Int)? {
    if points.count < 2 { return nil }
    func hits(_ curve: Int) -> Bool {
        let count = samples(rect, pixels)
        var previous = CGPoint.zero
        for s in 0...count {
            let x = Double(s) / Double(count)
            let current = dataToPx(rect, x, GradientCurve.visual(curve, GradientCurve.sample(points, x)))
            if s > 0, distanceToSegment(at, previous, current) <= radius { return true }
            previous = current
        }
        return false
    }
    let curve: Int
    if hits(selected) {
        curve = selected
    } else if hits(1 - selected) {
        curve = 1 - selected
    } else {
        return nil
    }
    return (curve, GradientCurve.segmentAt(points, Double(pxToData(rect, at).x)))
}

private func distanceToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
    let d = CGPoint(x: b.x - a.x, y: b.y - a.y)
    let l2 = d.x * d.x + d.y * d.y
    if l2 == 0 { return hypot(p.x - a.x, p.y - a.y) }
    let t = min(max(((p.x - a.x) * d.x + (p.y - a.y) * d.y) / l2, 0), 1)
    return hypot(p.x - (a.x + t * d.x), p.y - (a.y + t * d.y))
}

private func line(_ a: CGPoint, _ b: CGPoint) -> Path {
    Path { path in
        path.move(to: a)
        path.addLine(to: b)
    }
}

private func triangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Path {
    Path { path in
        path.move(to: a)
        path.addLine(to: b)
        path.addLine(to: c)
        path.closeSubpath()
    }
}

/// add_dashes(): 1 dp dashes 2 dp apart, a whole number of them across the line.
private func dashedLine(_ context: GraphicsContext, _ color: Color, _ a: CGPoint, _ b: CGPoint) {
    let dash: CGFloat = 1
    let period = dash + 2
    let count = max(1, Int((hypot(b.x - a.x, b.y - a.y) / period).rounded()))
    func at(_ share: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * share, y: a.y + (b.y - a.y) * share) }
    for j in 0..<count {
        context.stroke(line(at(CGFloat(j) / CGFloat(count)), at((CGFloat(j) + dash / period) / CGFloat(count))), with: .color(color), lineWidth: 1)
    }
}

private func luminance(_ color: Color.Resolved) -> Float { 0.299 * color.red + 0.587 * color.green + 0.114 * color.blue }

/// How far apart two colours look, in RGB units, for the outline of a curve near the background's colour.
private func distance(_ a: Color.Resolved, _ b: Color.Resolved) -> Float {
    let dr = (a.red - b.red) * 255
    let dg = (a.green - b.green) * 255
    let db = (a.blue - b.blue) * 255
    return (dr * dr + dg * dg + db * db).squareRoot()
}

// Layout of FilamentBitmapUtils.cpp's gradient plot, and GradientCurveEditor's strokes (DIP).
private let plotLeft: CGFloat = 0.0316
private let plotRight: CGFloat = 0.6766
private let plotTop: CGFloat = 0.1529
private let plotBottom: CGFloat = 0.8474
private let gridDivisions = 10
private let strokeUnselected: CGFloat = 2
private let strokeSelected: CGFloat = 4
private let pointRadius: CGFloat = 5
private let outlineExtra: CGFloat = 2
private let backgroundSimilar: Float = 24

private let anchorTouchRadius: CGFloat = 18
private let curveTouchRadius: CGFloat = 14

/// iOS: UILongPressGestureRecognizer's defaults, for viewConfiguration's longPressTimeoutMillis and touchSlop.
private let longPressDuration: Duration = .milliseconds(500)
private let touchSlop: CGFloat = 10
