// Port of :feature:preview ToolpathsControls.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderGCode
import SwiftUI

private let movePlayerHeight: CGFloat = 52
private let controlsMargin: CGFloat = 12

/// The room the page's sidebar button and the 3D navigator's top keep above the position's properties.
private let detailsTop: CGFloat = 64

/// The widest the G-code window and the position's properties get on a wide canvas.
private let gcodeWindowMaxWidth: CGFloat = 440
private let detailsMaxWidth: CGFloat = 440

/// The desktop slider's colour of a code that is no filament change (IMSlider::draw_ticks).
private let codeMarkColor = Color(.sRGB, red: 255.0 / 255, green: 111.0 / 255, blue: 0)

/// The codes on the layers the slider shows and edits, with what the menu offers.
@MainActor
internal final class LayerGcodeUi {
    let codes: [LayerGcode]
    let rules: LayerGcodeRules
    let filamentColors: [Color]
    let actions: LayerGcodeActions
    /// IMSlider::set_menu_enable(): the slider's menu opens.
    let menuEnabled: Bool

    init(
        codes: [LayerGcode],
        rules: LayerGcodeRules,
        filamentColors: [Color],
        actions: LayerGcodeActions,
        menuEnabled: Bool = true
    ) {
        self.codes = codes
        self.rules = rules
        self.filamentColors = filamentColors
        self.actions = actions
        self.menuEnabled = menuEnabled
    }
}

/// The preview's floating controls over the toolpaths: the layer range on a
/// rail at the right edge and the moves of the top layer in a player above the
/// legend's sheet, which takes [bottomInset] at the bottom. They show what
/// OrcaSlicer's layer and moves sliders show. On a [wide] canvas the windows
/// keep to their desktop widths. A [legend] beside the canvas stands at the
/// left from [legendTop], the layer rail under what takes [topInset] at the
/// top right; both keep clear of the windows and the player at the bottom.
///
/// iOS: the page fills what it is given, as Kotlin's `modifier` makes it; the
/// slots of the windows and of the legend are views, which the controls place
/// and size as Kotlin's slot lambdas take their Modifier.
internal struct ToolpathsControls: View {
    private let layer: ToolpathsLayer
    private let view: ToolpathsView
    private let bottomInset: CGFloat
    private let layerGcodes: LayerGcodeUi?
    private let gcodeWindow: AnyView?
    private let positionWindow: AnyView?
    private let positionDetails: AnyView?
    private let wide: Bool
    private let topInset: CGFloat
    private let legend: AnyView?
    private let legendTop: CGFloat
    // The layer slider stands above the windows, which stand above the move slider;
    // the position's properties stand over the canvas above them.
    @State private var windowsHeight: CGFloat = 0
    // The windows stand in the middle; the layer slider and the legend keep above them only where they reach under them.
    @State private var areaWidth: CGFloat = 0
    @State private var windowsWidth: CGFloat = 0
    @State private var sliderWidth: CGFloat = 0
    @State private var legendWidth: CGFloat = 0
    @State private var oneLayer = false
    // The layer whose menu is open (and whether by the lower handle), the layer whose G-code is being edited, and the jump dialog.
    @State private var menuLayer: Int?
    @State private var menuLower = false
    @State private var customLayer: Int?
    @State private var jumping = false
    // IMSlider::switch_one_layer_mode() remembers the layer it showed.
    @State private var oneLayerValue = -1
    // IMSlider::m_selection: the handle the keys move, the higher one unless the lower was taken last.
    @State private var lowerSelected = false
    // The layer the moves slider starts at the beginning of, once the layer shows.
    @State private var movesFromStart: Int?
    @Environment(\.orcaCatalog) private var catalog

    init(
        layer: ToolpathsLayer,
        view: ToolpathsView,
        bottomInset: CGFloat,
        layerGcodes: LayerGcodeUi? = nil,
        /// The G-code window over the move slider; null while it is hidden.
        gcodeWindow: AnyView? = nil,
        /// The tool's position window right over the move slider, and its properties above the windows; null while hidden.
        positionWindow: AnyView? = nil,
        positionDetails: AnyView? = nil,
        wide: Bool = false,
        topInset: CGFloat = 0,
        legend: AnyView? = nil,
        legendTop: CGFloat = 0
    ) {
        self.layer = layer
        self.view = view
        self.bottomInset = bottomInset
        self.layerGcodes = layerGcodes
        self.gcodeWindow = gcodeWindow
        self.positionWindow = positionWindow
        self.positionDetails = positionDetails
        self.wide = wide
        self.topInset = topInset
        self.legend = legend
        self.legendTop = legendTop
    }

    private var last: Int { max(view.layerZs.count - 1, 0) }

    // IMSlider::get_tick_from_value(): a code stands on the first layer at its height or above.
    private func layerOf(_ code: LayerGcode) -> Int? {
        // Kotlin compares the Float height and the Double printZ as Doubles.
        view.layerZs.firstIndex { Double($0) >= code.printZ - Double(heightEpsilon) }
    }

    private func zOf(_ layer: Int) -> Double { Double(view.layerZs.getOrNull(layer) ?? 0) }

    // IMSlider::do_go_to_layer(): the handle the menu was opened by goes to the layer.
    private func jumpTo(_ target: Int) {
        let value = min(max(target, 0), last)
        if oneLayer {
            layer.setLayerRange(value, value)
        } else if menuLower {
            layer.setLayerRange(value, max(view.upperLayer, value))
        } else {
            layer.setLayerRange(min(view.lowerLayer, value), value)
        }
    }

    // IMSlider::switch_one_layer_mode()
    private func switchOneLayer(_ enabled: Bool) {
        let last = self.last
        if enabled {
            // The remembered layer when the whole model shows, the upper layer otherwise.
            let value = if !(0...last).contains(oneLayerValue) {
                last / 2
            } else if view.upperLayer == last {
                oneLayerValue
            } else {
                view.upperLayer
            }
            oneLayerValue = value
            layer.setLayerRange(value, value)
        } else {
            oneLayerValue = view.upperLayer
            layer.setLayerRange(0, last)
        }
        oneLayer = enabled
    }

    /// What the sliders do with OrcaSlicer's keys (ShortcutHandler); true when they did something with it.
    private func shortcut(_ action: ShortcutAction) -> Bool {
        let last = self.last
        switch action {
        case .layerStep(let step):
            // m_layers_slider's active thumb; the moves slider shows every move of the new top layer.
            if oneLayer || !lowerSelected {
                let higher = min(max(view.upperLayer + step.steps, 0), last)
                layer.setLayerRange(oneLayer ? higher : min(view.lowerLayer, higher), higher)
            } else {
                let lower = min(max(view.lowerLayer + step.steps, 0), last)
                layer.setLayerRange(lower, max(view.upperLayer, lower))
            }
        case .moveStep(let step):
            let moves = view.moves.count - 1
            let position = view.lastVisibleMove
            // At the moves' start the layer below shows whole; at their end the layer above, from its start.
            if step.steps < 0 && position == 0 && view.upperLayer > 0 {
                let higher = view.upperLayer - 1
                layer.setLayerRange(oneLayer ? higher : min(view.lowerLayer, higher), higher)
            } else if step.steps > 0 && position >= moves && view.upperLayer < last {
                let higher = view.upperLayer + 1
                movesFromStart = higher
                layer.setLayerRange(oneLayer ? higher : view.lowerLayer, higher)
            } else {
                layer.setLastVisibleMove(min(max(position + step.steps, 0), max(moves, 0)))
            }
        case .movesTo(let movesTo):
            layer.setLastVisibleMove(movesTo.end ? view.moves.count - 1 : 0)
        case .toggleOneLayer:
            switchOneLayer(!oneLayer)
        case .goToLayer:
            if layerGcodes != nil && !view.layerZs.isEmpty { jumping = true } else { return false }
        case .goToLayerPercent(let goTo):
            // The Speed Dial's go_to_layer(): the upper thumb at the percentage of the range (the lower too in
            // one-layer mode), the moves slider at its end; nothing without layers.
            if last <= 0 { return false }
            // Math.round() rounds a half up.
            let target = Int((min(max(goTo.percent, 0.0), 100.0) / 100.0 * Double(last) + 0.5).rounded(.down))
            layer.setLayerRange(oneLayer ? target : min(view.lowerLayer, target), target)
        default:
            return false
        }
        return true
    }

    var body: some View {
        let last = self.last
        let gcodes = layerGcodes
        let menu = gcodes != nil ? menuLayer.flatMap { (0...last).contains($0) ? $0 : nil } : nil
        let custom = gcodes != nil ? customLayer.flatMap { (0...last).contains($0) ? $0 : nil } : nil
        controls
            // IMSlider::SetSelectionSpan(): a span of several layers leaves the one-layer mode.
            .onChange(of: LayerSpanKey(layer: ObjectIdentifier(layer), lower: view.lowerLayer, upper: view.upperLayer), initial: true) {
                if oneLayer && view.lowerLayer < view.upperLayer { oneLayer = false }
            }
            // LaunchedEffect(view.upperLayer, view.moves)
            .onChange(of: MovesKey(upper: view.upperLayer, moves: view.moves), initial: true) {
                if movesFromStart == view.upperLayer {
                    movesFromStart = nil
                    layer.setLastVisibleMove(0)
                }
            }
            .shortcutHandler { shortcut($0) }
            // Kotlin's `val gcodes = layerGcodes ?: return`: the slider's menu and its dialogs.
            .layerGcodeSheet(
                layerNumber: menu.map { $0 + 1 },
                printZ: menu.map(zOf) ?? 0,
                code: menu.flatMap { layer in gcodes?.codes.first { layerOf($0) == layer } },
                rules: gcodes?.rules ?? LayerGcodeRules(),
                filamentColors: gcodes?.filamentColors ?? [],
                actions: gcodes?.actions ?? .none,
                onEditCustom: { customLayer = menu },
                onJumpToLayer: { jumping = true },
                onDismiss: { menuLayer = nil }
            )
            .customGcodeDialog(
                initial: custom.map { layer in gcodes?.codes.first { layerOf($0) == layer && $0.type == .custom }?.extra ?? "" },
                onDismiss: { customLayer = nil },
                onConfirm: { text in
                    customLayer = nil
                    if let custom { gcodes?.actions.setCustom(zOf(custom), text) }
                }
            )
            .jumpToLayerDialog(
                layerCount: gcodes != nil && jumping ? view.layerZs.count : nil,
                onDismiss: { jumping = false },
                onJump: { layer in
                    jumping = false
                    jumpTo(layer)
                }
            )
    }

    @ViewBuilder private var controls: some View {
        let layer = self.layer
        let view = self.view
        let windowed = gcodeWindow != nil || positionWindow != nil
        let windowSpace = windowed ? windowsHeight + controlsMargin : 0
        // The windows stand in the middle; the layer slider and the legend keep above them only where they reach under them.
        let windowsStart = (areaWidth - windowsWidth) / 2
        let sliderSpace = windowsStart + windowsWidth + controlsMargin > areaWidth - sliderWidth ? windowSpace : 0
        let legendSpace = legendWidth + controlsMargin > windowsStart ? windowSpace : 0
        let windowsBottom = bottomInset + movePlayerHeight + controlsMargin * 2
        let codes = layerGcodes?.codes ?? []
        let marks = codes.compactMap { code -> LayerMark? in
            guard let at = layerOf(code) else { return nil }
            let color = code.type == .toolChange ? layerGcodes?.filamentColors.getOrNull(code.extruder - 1) ?? codeMarkColor : codeMarkColor
            return LayerMark(layer: at, color: color)
        }
        // toMap(): a later code on a layer wins.
        let codeLabels = Dictionary(codes.compactMap { code in layerOf(code).map { ($0, layerGcodeLabel(code.type, catalog)) } }, uniquingKeysWith: { _, later in later })
        // IMSlider::draw_colored_band(): with a filament change among the codes, the
        // first filament's colour from the bottom, and each change's from its layer up.
        let bands: [LayerMark] = if codes.contains(where: { $0.type == .toolChange }) {
            (layerGcodes?.filamentColors.first.map { [LayerMark(layer: 0, color: $0)] } ?? []) +
                codes.filter { $0.type == .toolChange }.compactMap { code -> LayerMark? in
                    guard let at = layerOf(code) else { return nil }
                    return layerGcodes?.filamentColors.getOrNull(code.extruder - 1).map { LayerMark(layer: at, color: $0) }
                }
        } else {
            []
        }
        // IMSlider::draw_tick_on_mouse_position(): the time the print takes up to a layer.
        // runningFold(0f, Float::plus).drop(1)
        let elapsed = view.layerTimes.reduce(into: [Float]()) { sums, time in sums.append((sums.last ?? 0) + time) }

        ZStack {
            if !view.layerZs.isEmpty {
                OrcaLayerRangeSlider(
                    layerCount: view.layerZs.count,
                    lower: view.lowerLayer,
                    higher: view.upperLayer,
                    oneLayer: oneLayer,
                    onRangeChange: { layer.setLayerRange($0, $1) },
                    onOneLayerChange: { switchOneLayer($0) },
                    label: { index in
                        let height = PreviewStrings.layerLabel(index + 1, formatFixed(Double(view.layerZs.getOrNull(index) ?? 0), 2))
                        // The hover tooltip's time, which a phone writes beside the height.
                        let text = elapsed.getOrNull(index).map { "\(height) · \(LegendFormat.shortTime($0))" } ?? height
                        return codeLabels[index].map { "\(text) · \($0)" } ?? text
                    },
                    contentDescription: PreviewStrings.layerSlider,
                    stepUpDescription: PreviewStrings.layerUp,
                    stepDownDescription: PreviewStrings.layerDown,
                    oneLayerDescription: PreviewStrings.oneLayerMode,
                    marks: marks,
                    bands: bands,
                    onLayerMenu: layerGcodes.flatMap { $0.menuEnabled ? $0 : nil }.map { _ in
                        { layer, lower in
                            menuLayer = layer
                            menuLower = lower
                        }
                    },
                    layerMenuDescription: PreviewStrings.layerCodes,
                    lowerSelected: lowerSelected,
                    onSelectionChange: { lowerSelected = $0 }
                )
                .frame(maxHeight: .infinity)
                .padding(.top, controlsMargin + topInset)
                .padding(.trailing, controlsMargin - 4)
                .padding(.bottom, bottomInset + movePlayerHeight + controlsMargin * 2 + sliderSpace)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sliderWidth = $0 }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if let legend {
                legend
                    .padding(.leading, controlsMargin)
                    .padding(.top, legendTop)
                    .padding(.bottom, bottomInset + movePlayerHeight + controlsMargin * 2 + legendSpace)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { legendWidth = $0 }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if windowed {
                VStack(alignment: .center, spacing: 8) {
                    // GCodeWindow::render(): as wide as its lines of at most 55 characters.
                    gcodeWindow?.frame(maxWidth: wide ? gcodeWindowMaxWidth : .infinity)
                    // render_position_window(): at the bottom, in the middle.
                    positionWindow
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    windowsWidth = size.width
                    windowsHeight = size.height
                }
                .padding(.horizontal, controlsMargin)
                .padding(.bottom, windowsBottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            if let positionDetails {
                // Below the sidebar's button, scrolling when it is taller than the room left.
                ViewThatFits(in: .vertical) {
                    positionDetails
                    ScrollView { positionDetails }
                        .defaultScrollAnchor(.bottom)
                }
                .frame(maxWidth: wide ? detailsMaxWidth : .infinity)
                .padding(.horizontal, controlsMargin)
                .padding(.top, detailsTop)
                .padding(.bottom, windowsBottom + windowSpace)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            if view.moves.count > 1 {
                OrcaMovePlayer(
                    moveCount: view.moves.count,
                    position: view.lastVisibleMove,
                    onPositionChange: { layer.setLastVisibleMove($0) },
                    label: PreviewStrings.moveLabel(view.lastVisibleMove + 1, view.moves.count),
                    contentDescription: PreviewStrings.moveSlider,
                    playDescription: PreviewStrings.movePlay,
                    previousDescription: PreviewStrings.movePrevious,
                    nextDescription: PreviewStrings.moveNext
                )
                .frame(maxWidth: .infinity)
                .padding(.horizontal, controlsMargin)
                .padding(.bottom, bottomInset + controlsMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { areaWidth = $0 }
    }
}

/// The keys of Kotlin's LaunchedEffect(layer, view.lowerLayer, view.upperLayer).
private struct LayerSpanKey: Equatable {
    let layer: ObjectIdentifier
    let lower: Int
    let upper: Int
}

/// The keys of Kotlin's LaunchedEffect(view.upperLayer, view.moves).
private struct MovesKey: Equatable {
    let upper: Int
    let moves: [Int]
}

/// How far a code's height may be from its layer's, which the G-code rounds.
private let heightEpsilon: Float = 1e-4
