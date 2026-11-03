import SwiftUI

private let trackThickness: CGFloat = 16
private let trackTouchWidth: CGFloat = 48
private let trackInset: CGFloat = 10
private let handleLength: CGFloat = 34
private let handleDraggedLength: CGFloat = 42
private let handleThickness: CGFloat = 4
private let handleGap: CGFloat = 6
private let innerCorner: CGFloat = 2
private let controlButtonSize: CGFloat = 32
private let controlGap: CGFloat = 8
private let pillHeight: CGFloat = 26
private let panelShape = RoundedRectangle(cornerRadius: 22, style: .circular)

/// Time between moves while the move player plays.
private let playbackStepMillis = 40

private extension OrcaColors {
    /// A translucent floating surface over the 3D canvas.
    var canvasPanelColor: Color { window.opacity(0.92) }
}

private enum RangeThumb: Hashable {
    case lower
    case higher
}

/// A code on a layer (IMSlider's tick), drawn across the track in its colour.
public struct LayerMark: Hashable, Sendable {
    public var layer: Int
    public var color: Color

    public init(layer: Int, color: Color) {
        self.layer = layer
        self.color = color
    }
}

/// The layer range of the G-code preview as a vertical slider drawn straight
/// over the canvas, in the style of Material 3 sliders: a thick rounded track
/// whose selected part is filled with the accent and cut by the bar handles of
/// the lower and higher visible layer, each labelled in a pill beside it. Small
/// buttons above and below step the last moved handle by one layer, and the one
/// below them switches to a single layer. A finger anywhere on the track takes
/// the nearer handle; a finger on a pill moves its handle by the distance it
/// travels, so the label stays readable. Layers run from 0 to `layerCount` - 1.
///
/// VoiceOver reads the track as an adjustable element named by
/// `contentDescription`, whose swipes up and down step the last moved handle.
public struct OrcaLayerRangeSlider: View {
    private let layerCount: Int
    private let lower: Int
    private let higher: Int
    private let oneLayer: Bool
    private let onRangeChange: (_ lower: Int, _ higher: Int) -> Void
    private let onOneLayerChange: (Bool) -> Void
    private let label: (_ layer: Int) -> String
    private let contentDescription: String
    private let stepUpDescription: String
    private let stepDownDescription: String
    private let oneLayerDescription: String
    private let marks: [LayerMark]
    private let bands: [LayerMark]
    private let onLayerMenu: ((_ layer: Int, _ lowerHandle: Bool) -> Void)?
    private let layerMenuDescription: String
    private let lowerSelected: Bool?
    private let onSelectionChange: (_ lowerSelected: Bool) -> Void
    @State private var ownActive = RangeThumb.higher
    // The handle a finger on the track or on a pill moves, and where the pill's handle started.
    @GestureState private var trackDrag: RangeThumb?
    @GestureState private var pillDrag: PillDrag?
    @State private var sliderHeight: CGFloat = 0
    @Environment(\.orcaTheme) private var theme

    /// - Parameters:
    ///   - marks: The codes on the layers, marked on the track.
    ///   - bands: IMSlider::draw_colored_band(): the colour the print takes from
    ///     each layer up, drawn in a band beside the track; none without one.
    ///   - onLayerMenu: Opens the menu of the layer the last moved handle is on,
    ///     which the desktop slider opens with a right click on the handle, and
    ///     tells whether that is the lower handle; nil shows no button.
    ///   - lowerSelected: IMSlider::m_selection held by the caller, which the keys
    ///     move too: the lower handle when true; nil keeps it here.
    ///     `onSelectionChange` tells which handle the finger or the mouse took last.
    public init(
        layerCount: Int,
        lower: Int,
        higher: Int,
        oneLayer: Bool,
        onRangeChange: @escaping (_ lower: Int, _ higher: Int) -> Void,
        onOneLayerChange: @escaping (Bool) -> Void,
        label: @escaping (_ layer: Int) -> String,
        contentDescription: String,
        stepUpDescription: String,
        stepDownDescription: String,
        oneLayerDescription: String,
        marks: [LayerMark] = [],
        bands: [LayerMark] = [],
        onLayerMenu: ((_ layer: Int, _ lowerHandle: Bool) -> Void)? = nil,
        layerMenuDescription: String = "",
        lowerSelected: Bool? = nil,
        onSelectionChange: @escaping (_ lowerSelected: Bool) -> Void = { _ in }
    ) {
        self.layerCount = layerCount
        self.lower = lower
        self.higher = higher
        self.oneLayer = oneLayer
        self.onRangeChange = onRangeChange
        self.onOneLayerChange = onOneLayerChange
        self.label = label
        self.contentDescription = contentDescription
        self.stepUpDescription = stepUpDescription
        self.stepDownDescription = stepDownDescription
        self.oneLayerDescription = oneLayerDescription
        self.marks = marks
        self.bands = bands
        self.onLayerMenu = onLayerMenu
        self.layerMenuDescription = layerMenuDescription
        self.lowerSelected = lowerSelected
        self.onSelectionChange = onSelectionChange
    }

    private var last: Int { max(layerCount - 1, 0) }

    private var active: RangeThumb {
        switch lowerSelected {
        case nil: ownActive
        case true?: .lower
        case false?: .higher
        }
    }

    /// The handle a finger or the mouse took, here and for the caller. The
    /// Android version selects on every press; a press on the handle already
    /// selected changes nothing there either.
    private func select(_ thumb: RangeThumb) {
        guard active != thumb || ownActive != thumb else { return }
        ownActive = thumb
        onSelectionChange(thumb == .lower)
    }

    private var menuSpace: CGFloat { onLayerMenu != nil ? controlGap + controlButtonSize : 0 }

    private var dragging: RangeThumb? { pillDrag?.thumb ?? trackDrag }

    private var stepped: RangeThumb { oneLayer ? .higher : active }

    private var steppedValue: Int { stepped == .higher ? higher : lower }

    private func change(_ thumb: RangeThumb, _ value: Int) {
        let layer = min(max(value, 0), last)
        if oneLayer {
            onRangeChange(layer, layer)
        } else if thumb == .higher {
            // A handle pushed past the other takes it along.
            onRangeChange(min(lower, layer), layer)
        } else {
            onRangeChange(layer, max(higher, layer))
        }
    }

    /// IMSlider::on_mouse_wheel(): a notch moves the selected handle a layer, five with Ctrl or Shift.
    private func wheel(_ steps: Int) {
        let thumb = oneLayer ? RangeThumb.higher : active
        change(thumb, (thumb == .higher ? higher : lower) + steps)
    }

    public var body: some View {
        let colors = theme.colors
        let thumbs: [RangeThumb] = oneLayer ? [.higher] : [.higher, .lower]
        HStack(alignment: .top, spacing: 0) {
            // The pills float beside the track at the heights of their handles.
            PillColumn(thumbs: thumbs, last: last, lower: lower, higher: higher, oneLayer: oneLayer, menuSpace: menuSpace) {
                ForEach(thumbs, id: \.self) { thumb in
                    pill(thumb)
                }
            }
            VStack(spacing: 0) {
                ControlButton(icon: OrcaGlyphs.chevronUp, description: stepUpDescription, enabled: steppedValue < last) {
                    change(stepped, steppedValue + 1)
                }
                GeometryReader { proxy in
                    LayerTrack(
                        higherLength: dragging == .higher ? handleDraggedLength : handleLength,
                        lowerLength: dragging == .lower ? handleDraggedLength : handleLength,
                        last: last,
                        lower: lower,
                        higher: higher,
                        oneLayer: oneLayer,
                        stepped: stepped,
                        marks: marks,
                        bands: bands,
                        colors: colors
                    )
                    .animation(.composeSpring, value: dragging)
                    .contentShape(Rectangle())
                    .gesture(trackGesture(height: proxy.size.height))
                }
                .padding(.vertical, controlGap)
                .accessibilityElement()
                .accessibilityLabel(contentDescription)
                .accessibilityValue(oneLayer ? "\(higher + 1)" : "\(lower + 1)–\(higher + 1)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment where steppedValue < last: change(stepped, steppedValue + 1)
                    case .decrement where steppedValue > 0: change(stepped, steppedValue - 1)
                    default: break
                    }
                }
                ControlButton(icon: OrcaGlyphs.chevronDown, description: stepDownDescription, enabled: steppedValue > 0) {
                    change(stepped, steppedValue - 1)
                }
                Color.clear.frame(height: controlGap)
                ControlButton(
                    icon: oneLayer ? OrcaGlyphs.singleLayer : OrcaGlyphs.layers,
                    description: oneLayerDescription,
                    enabled: true,
                    selected: oneLayer
                ) {
                    onOneLayerChange(!oneLayer)
                }
                if let onLayerMenu {
                    Color.clear.frame(height: controlGap)
                    ControlButton(icon: OrcaGlyphs.plus, description: layerMenuDescription, enabled: layerCount > 0) {
                        onLayerMenu(steppedValue, stepped == .lower)
                    }
                }
            }
            .frame(width: trackTouchWidth)
            .frame(maxHeight: .infinity)
            // Over the track and the pills alone: the room beside the pills leaves the canvas's windows below it a finger.
            .wheelSteps(wheel)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sliderHeight = $0 }
    }

    private func pill(_ thumb: RangeThumb) -> some View {
        let colors = theme.colors
        let value = thumb == .higher ? higher : lower
        let emphasized = thumb == stepped || dragging == thumb
        let pill = Capsule(style: .circular)
        // Bold body12 is head12.
        return Text(label(value))
            .font(emphasized ? theme.typography.head12 : theme.typography.body12)
            .foregroundStyle(dragging == thumb ? colors.onAccent : emphasized ? colors.text : colors.textSide)
            .orcaFirstLine()
            .padding(.horizontal, 10)
            .frame(height: pillHeight)
            .orcaSurface(dragging == thumb ? colors.accent : colors.canvasPanelColor, in: pill, elevation: emphasized ? 3 : 1)
            .contentShape(pill)
            .wheelSteps(wheel)
            .gesture(pillGesture(thumb))
            .padding(.trailing, 2)
    }

    /// A pill moves its handle by the distance the finger travels, measured
    /// on the screen as the pill moves with it.
    private func pillGesture(_ thumb: RangeThumb) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($pillDrag) { _, state, _ in
                if state == nil {
                    state = PillDrag(thumb: thumb, start: thumb == .higher ? higher : lower)
                }
            }
            .onChanged { value in
                let start = pillDrag?.start ?? (thumb == .higher ? higher : lower)
                select(thumb)
                let travel = max(pillTrackBottom - pillTrackTop, 1)
                change(thumb, (CGFloat(start) - value.translation.height * CGFloat(last) / travel).roundToInt())
            }
    }

    // Where the pills take the track to run, in the slider's height. The
    // bottom is the Android version's sum, kept as it is: it counts three gaps
    // where two lie below the track, so it is 8 points short of the track's.
    private var pillTrackTop: CGFloat { controlButtonSize + controlGap + trackInset }

    private var pillTrackBottom: CGFloat { sliderHeight - controlGap * 3 - controlButtonSize * 2 - menuSpace - trackInset }

    /// A finger anywhere on the track takes the nearer handle.
    private func trackGesture(height: CGFloat) -> some Gesture {
        let top = trackInset
        let span = max(height - 2 * top, 1)
        let last = last
        let valueAt = { (y: CGFloat) -> Int in ((1 - min(max((y - top) / span, 0), 1)) * CGFloat(last)).roundToInt() }
        let yAt = { (value: Int) -> CGFloat in top + span * (1 - (last > 0 ? CGFloat(value) / CGFloat(last) : 0)) }
        let thumbAt = { (y: CGFloat) -> RangeThumb in
            if oneLayer { return .higher }
            return abs(y - yAt(higher)) <= abs(y - yAt(lower)) ? .higher : .lower
        }
        return DragGesture(minimumDistance: 0)
            .updating($trackDrag) { value, state, _ in
                if state == nil { state = thumbAt(value.startLocation.y) }
            }
            .onChanged { value in
                let thumb = trackDrag ?? thumbAt(value.startLocation.y)
                select(thumb)
                change(thumb, valueAt(value.location.y))
            }
    }
}

/// The handle a pill moves, and its layer when the finger came down.
private struct PillDrag: Equatable {
    let thumb: RangeThumb
    let start: Int
}

/// BoxWithConstraints in the Android version: the pills beside the track, each
/// at the height of its handle, at most as wide as the widest. Close handles
/// keep their pills apart.
private struct PillColumn: Layout {
    let thumbs: [RangeThumb]
    let last: Int
    let lower: Int
    let higher: Int
    let oneLayer: Bool
    let menuSpace: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return CGSize(width: width, height: proposal.height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let trackTop = controlButtonSize + controlGap + trackInset
        // As the Android version counts it, three gaps where two lie below the
        // track: a pill stands up to 8 points above its handle, as on Android.
        let trackBottom = bounds.height - controlGap * 3 - controlButtonSize * 2 - menuSpace - trackInset
        let travel = max(trackBottom - trackTop, 1)
        func yOf(_ value: Int) -> CGFloat { trackTop + travel * (1 - (last > 0 ? CGFloat(value) / CGFloat(last) : 0)) }
        let gap: CGFloat = 2
        for (subview, thumb) in zip(subviews, thumbs) {
            let value = thumb == .higher ? higher : lower
            let center: CGFloat =
                if oneLayer { yOf(value) }
                else if thumb == .higher { min(yOf(value), yOf(lower) - pillHeight - gap) }
                else { max(yOf(value), yOf(higher) + pillHeight + gap) }
            subview.place(at: CGPoint(x: bounds.maxX, y: bounds.minY + center - pillHeight / 2), anchor: .topTrailing, proposal: .unspecified)
        }
    }
}

/// The layer slider's track as the Android version's Canvas draws it: the
/// pieces of the track, the handles, the colour bands and the codes. The
/// handles' lengths animate.
private struct LayerTrack: View, Animatable {
    var higherLength: CGFloat
    var lowerLength: CGFloat
    let last: Int
    let lower: Int
    let higher: Int
    let oneLayer: Bool
    let stepped: RangeThumb
    let marks: [LayerMark]
    let bands: [LayerMark]
    let colors: OrcaColors

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(higherLength, lowerLength) }
        set {
            higherLength = newValue.first
            lowerLength = newValue.second
        }
    }

    var body: some View {
        let higherLength = higherLength
        let lowerLength = lowerLength
        let last = last
        let lower = lower
        let higher = higher
        let oneLayer = oneLayer
        let stepped = stepped
        let marks = marks
        // bands.sortedBy { it.layer }, stable as Kotlin's.
        let bands = bands.enumerated().sorted { ($0.element.layer, $0.offset) < ($1.element.layer, $1.offset) }.map(\.element)
        let accent = colors.accent
        let inactive = colors.textSide.opacity(0.35)
        Canvas { context, size in
            let top = trackInset
            let height = max(size.height - 2 * top, 1)
            func yAt(_ value: Int) -> CGFloat { top + height * (1 - (last > 0 ? CGFloat(value) / CGFloat(last) : 0)) }
            let x = size.width / 2
            let thickness = trackThickness
            let outer = thickness / 2
            let inner = innerCorner

            // A piece of the track from `from` to `to`, fully rounded where the track ends. As in
            // Material 3 sliders, a piece no longer than its rounded end is left out.
            func segment(_ from: CGFloat, _ to: CGFloat, _ color: Color, roundTop: Bool, roundBottom: Bool) {
                let topRadius = roundTop ? outer : inner
                let bottomRadius = roundBottom ? outer : inner
                if to - from <= max(topRadius, bottomRadius) { return }
                let shape = UnevenRoundedRectangle(
                    topLeadingRadius: topRadius,
                    bottomLeadingRadius: bottomRadius,
                    bottomTrailingRadius: bottomRadius,
                    topTrailingRadius: topRadius,
                    style: .circular
                )
                context.fill(shape.path(in: CGRect(x: x - thickness / 2, y: from, width: thickness, height: to - from)), with: .color(color))
            }

            func handle(_ y: CGFloat, _ length: CGFloat, _ color: Color) {
                let barThickness = handleThickness
                let bar = CGRect(x: x - length / 2, y: y - barThickness / 2, width: length, height: barThickness)
                context.fill(RoundedRectangle(cornerRadius: barThickness / 2, style: .circular).path(in: bar), with: .color(color))
            }

            let trackStart = top - outer
            let trackEnd = top + height + outer
            let higherY = yAt(higher)
            if oneLayer {
                segment(trackStart, higherY - handleGap, inactive, roundTop: true, roundBottom: false)
                segment(higherY + handleGap, trackEnd, inactive, roundTop: false, roundBottom: true)
                handle(higherY, higherLength, accent)
            } else {
                let lowerY = yAt(lower)
                segment(trackStart, higherY - handleGap, inactive, roundTop: true, roundBottom: false)
                segment(higherY + handleGap, lowerY - handleGap, accent, roundTop: false, roundBottom: false)
                segment(lowerY + handleGap, trackEnd, inactive, roundTop: false, roundBottom: true)
                let secondary = accent.opacity(0.6)
                handle(lowerY, lowerLength, stepped == .lower ? accent : secondary)
                handle(higherY, higherLength, stepped == .higher ? accent : secondary)
            }
            // IMSlider::draw_colored_band(): from each band's layer up, its colour, the next band on top.
            let bandWidth: CGFloat = 3
            let bandX = x - thickness / 2 - bandWidth - 3
            for band in bands {
                let from = yAt(min(max(band.layer, 0), last)) + (band.layer <= 0 ? outer : 0)
                let rect = CGRect(x: bandX, y: trackStart, width: bandWidth, height: from - trackStart)
                context.fill(RoundedRectangle(cornerRadius: bandWidth / 2, style: .circular).path(in: rect), with: .color(band.color))
            }
            // IMSlider::draw_ticks(): a line across the track at every code.
            for mark in marks {
                let y = yAt(min(max(mark.layer, 0), last))
                var line = Path()
                line.move(to: CGPoint(x: x - thickness, y: y))
                line.addLine(to: CGPoint(x: x + thickness, y: y))
                context.stroke(line, with: .color(mark.color), lineWidth: 2)
            }
        }
    }
}

extension View {
    /// IMSlider::on_mouse_wheel(): a notch of the wheel over the slider is a
    /// step, up or right for a notch away from the user, five steps with Ctrl
    /// or Shift held ("Move slider 5x faster").
    ///
    /// iOS: a pan of the wheel or the trackpad alone (UIPanGestureRecognizer's
    /// scroll types), which a finger never starts; it calls the `onSteps` of
    /// the slider's last update, as pointerInput(key) restarts with the
    /// slider's values.
    fileprivate func wheelSteps(_ onSteps: @escaping (Int) -> Void) -> some View {
        #if os(iOS)
        gesture(WheelSteps(onSteps: onSteps))
        #else
        self
        #endif
    }
}

#if os(iOS)
/// The wheel of wheelSteps(_:).
private struct WheelSteps: UIGestureRecognizerRepresentable {
    let onSteps: (Int) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.allowedScrollTypesMask = .all
        recognizer.allowedTouchTypes = []
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        // A wheel turned away from the user scrolls up, which UIKit gives as a positive y.
        let wheel = recognizer.translation(in: recognizer.view).y
        recognizer.setTranslation(.zero, in: recognizer.view)
        // A scroll that has not moved yet is no step.
        if wheel == 0 { return }
        let keys = recognizer.modifierFlags
        let steps = (wheel > 0 ? 1 : -1) * (keys.contains(.control) || keys.contains(.shift) ? fastWheelSteps : 1)
        onSteps(steps)
    }
}
#endif

/// "Move slider 5x faster"
private let fastWheelSteps = 5

/// A round button above or below the layer slider's track.
private struct ControlButton: View {
    let icon: OrcaGlyph
    let description: String
    let enabled: Bool
    var selected = false
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let tint = selected ? colors.onAccent : enabled ? colors.text : colors.textDisabled
        Button(action: onClick) {
            icon
                .fill(tint)
                .frame(width: 18, height: 18)
                .frame(width: controlButtonSize, height: controlButtonSize)
                .orcaSurface(selected ? colors.accent : colors.canvasPanelColor, in: Circle(), elevation: 2)
        }
        .buttonStyle(.clickable(in: Circle()))
        .disabled(!enabled)
        .accessibilityLabel(description)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The moves of the top visible layer in a floating panel: a button that plays
/// them one after another, buttons that step by one move, and the slider of the
/// layer slider's style between them, a thick rounded track filled with the
/// accent up to the bar handle, followed by the move number. A finger anywhere
/// on the track moves the handle to it. `position` runs from 0 to `moveCount` - 1.
///
/// VoiceOver reads the track as an adjustable element named by
/// `contentDescription`, whose value is `label` and whose swipes step a move.
public struct OrcaMovePlayer: View {
    private let moveCount: Int
    private let position: Int
    private let onPositionChange: (Int) -> Void
    private let label: String
    private let contentDescription: String
    private let playDescription: String
    private let previousDescription: String
    private let nextDescription: String
    @State private var playing = false
    @GestureState private var dragging = false
    @Environment(\.orcaTheme) private var theme

    public init(
        moveCount: Int,
        position: Int,
        onPositionChange: @escaping (Int) -> Void,
        label: String,
        contentDescription: String,
        playDescription: String,
        previousDescription: String,
        nextDescription: String
    ) {
        self.moveCount = moveCount
        self.position = position
        self.onPositionChange = onPositionChange
        self.label = label
        self.contentDescription = contentDescription
        self.playDescription = playDescription
        self.previousDescription = previousDescription
        self.nextDescription = nextDescription
    }

    private var last: Int { max(moveCount - 1, 0) }

    public var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            PlayerButton(icon: playing ? OrcaGlyphs.pause : OrcaGlyphs.play, description: playDescription, highlighted: true) {
                playing.toggle()
            }
            PlayerButton(icon: OrcaGlyphs.minus, description: previousDescription) {
                playing = false
                onPositionChange(max(position - 1, 0))
            }
            GeometryReader { proxy in
                MoveTrack(handleLength: dragging ? handleDraggedLength : handleLength, last: last, position: position, colors: colors)
                    .animation(.composeSpring, value: dragging)
                    .contentShape(Rectangle())
                    .gesture(trackGesture(width: proxy.size.width))
            }
            .accessibilityElement()
            .accessibilityLabel(contentDescription)
            .accessibilityValue(label)
            .accessibilityAdjustableAction { direction in
                playing = false
                switch direction {
                case .increment: onPositionChange(min(position + 1, last))
                case .decrement: onPositionChange(max(position - 1, 0))
                default: break
                }
            }
            PlayerButton(icon: OrcaGlyphs.plus, description: nextDescription) {
                playing = false
                onPositionChange(min(position + 1, last))
            }
            Text(label)
                .font(theme.typography.body12)
                .foregroundStyle(colors.textSide)
                .orcaFirstLine()
                .padding(.leading, 2)
                .padding(.trailing, 8)
        }
        .padding(.horizontal, 6)
        .frame(height: 52)
        .orcaSurface(colors.canvasPanelColor, in: panelShape, elevation: 6)
        // IMSlider::on_mouse_wheel() of the horizontal slider.
        .wheelSteps { steps in
            playing = false
            onPositionChange(min(max(position + steps, 0), last))
        }
        .task(id: Playback(playing: playing, moveCount: moveCount)) {
            await play()
        }
    }

    /// LaunchedEffect(playing, moveCount): the moves one after another from the
    /// next one, or from the first after the last, until the last.
    private func play() async {
        guard playing else { return }
        var next = position >= last ? 0 : position + 1
        while next <= last {
            onPositionChange(next)
            do {
                try await Task.sleep(for: .milliseconds(playbackStepMillis))
            } catch {
                return
            }
            next += 1
        }
        playing = false
    }

    /// A finger anywhere on the track moves the handle to it.
    private func trackGesture(width: CGFloat) -> some Gesture {
        let start = trackInset
        let span = max(width - 2 * start, 1)
        let last = last
        return DragGesture(minimumDistance: 0)
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { value in
                if playing { playing = false }
                onPositionChange((min(max((value.location.x - start) / span, 0), 1) * CGFloat(last)).roundToInt())
            }
    }
}

/// The keys the move player's playback restarts on.
private struct Playback: Equatable {
    let playing: Bool
    let moveCount: Int
}

/// The move player's track as the Android version's Canvas draws it; the
/// handle's length animates.
private struct MoveTrack: View, Animatable {
    var handleLength: CGFloat
    let last: Int
    let position: Int
    let colors: OrcaColors

    nonisolated var animatableData: CGFloat {
        get { handleLength }
        set { handleLength = newValue }
    }

    var body: some View {
        let length = handleLength
        let last = last
        let position = position
        let accent = colors.accent
        let inactive = colors.textSide.opacity(0.35)
        Canvas { context, size in
            let start = trackInset
            let span = max(size.width - 2 * start, 1)
            let y = size.height / 2
            let thickness = trackThickness
            let outer = thickness / 2
            let inner = innerCorner
            let x = start + span * (last > 0 ? CGFloat(position) / CGFloat(last) : 1)

            // A piece of the track from `from` to `to`, fully rounded where the track ends. As in
            // Material 3 sliders, a piece no longer than its rounded end is left out.
            func segment(_ from: CGFloat, _ to: CGFloat, _ color: Color, roundStart: Bool, roundEnd: Bool) {
                let startRadius = roundStart ? outer : inner
                let endRadius = roundEnd ? outer : inner
                if to - from <= max(startRadius, endRadius) { return }
                let shape = UnevenRoundedRectangle(
                    topLeadingRadius: startRadius,
                    bottomLeadingRadius: startRadius,
                    bottomTrailingRadius: endRadius,
                    topTrailingRadius: endRadius,
                    style: .circular
                )
                context.fill(shape.path(in: CGRect(x: from, y: y - thickness / 2, width: to - from, height: thickness)), with: .color(color))
            }

            segment(start - outer, x - handleGap, accent, roundStart: true, roundEnd: false)
            segment(x + handleGap, start + span + outer, inactive, roundStart: false, roundEnd: true)
            let barThickness = handleThickness
            let bar = CGRect(x: x - barThickness / 2, y: y - length / 2, width: barThickness, height: length)
            context.fill(RoundedRectangle(cornerRadius: barThickness / 2, style: .circular).path(in: bar), with: .color(accent))
        }
    }
}

/// A round button of the move player.
private struct PlayerButton: View {
    let icon: OrcaGlyph
    let description: String
    var highlighted = false
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            icon
                .fill(highlighted ? colors.onAccent : colors.text)
                .frame(width: 18, height: 18)
                .frame(width: 32, height: 32)
                .background(highlighted ? colors.accent : Color.clear, in: Circle())
                .frame(width: 40, height: 40)
        }
        .buttonStyle(.clickable(in: Circle()))
        .accessibilityLabel(description)
    }
}

private extension CGFloat {
    /// Kotlin's roundToInt(): to the nearest whole number, halves up.
    func roundToInt() -> Int {
        Int((self + 0.5).rounded(.down))
    }
}
