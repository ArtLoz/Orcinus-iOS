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
/// OrcaSlicer's layer and moves sliders show.
///
/// iOS: the page fills what it is given, as Kotlin's `modifier` makes it; the
/// slots of the windows are views, which the page sizes as Kotlin's slot
/// lambdas take their Modifier.
internal struct ToolpathsControls: View {
    private let layer: ToolpathsLayer
    private let view: ToolpathsView
    private let bottomInset: CGFloat
    private let layerGcodes: LayerGcodeUi?
    private let gcodeWindow: AnyView?
    private let positionWindow: AnyView?
    private let positionDetails: AnyView?
    // The layer slider stands above the windows, which stand above the move slider;
    // the position's properties stand over the canvas above them.
    @State private var windowsHeight: CGFloat = 0
    @State private var oneLayer = false
    // The layer whose menu is open (and whether by the lower handle), the layer whose G-code is being edited, and the jump dialog.
    @State private var menuLayer: Int?
    @State private var menuLower = false
    @State private var customLayer: Int?
    @State private var jumping = false
    // IMSlider::switch_one_layer_mode() remembers the layer it showed.
    @State private var oneLayerValue = -1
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
        positionDetails: AnyView? = nil
    ) {
        self.layer = layer
        self.view = view
        self.bottomInset = bottomInset
        self.layerGcodes = layerGcodes
        self.gcodeWindow = gcodeWindow
        self.positionWindow = positionWindow
        self.positionDetails = positionDetails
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
        let windowsBottom = bottomInset + movePlayerHeight + controlsMargin * 2
        let last = self.last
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
                    onOneLayerChange: { enabled in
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
                    },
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
                    layerMenuDescription: PreviewStrings.layerCodes
                )
                .frame(maxHeight: .infinity)
                .padding(.top, controlsMargin)
                .padding(.trailing, controlsMargin - 4)
                .padding(.bottom, bottomInset + movePlayerHeight + controlsMargin * 2 + windowSpace)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if windowed {
                VStack(alignment: .center, spacing: 8) {
                    gcodeWindow?.frame(maxWidth: .infinity)
                    // render_position_window(): at the bottom, in the middle.
                    positionWindow
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { windowsHeight = $0 }
                .padding(.horizontal, controlsMargin)
                .padding(.bottom, windowsBottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            if let positionDetails {
                // Below the sidebar's button, scrolling when it is taller than the room left.
                ViewThatFits(in: .vertical) {
                    positionDetails
                    ScrollView { positionDetails }
                        .defaultScrollAnchor(.bottom)
                }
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
    }
}

/// The keys of Kotlin's LaunchedEffect(layer, view.lowerLayer, view.upperLayer).
private struct LayerSpanKey: Equatable {
    let layer: ObjectIdentifier
    let lower: Int
    let upper: Int
}

/// How far a code's height may be from its layer's, which the G-code rounds.
private let heightEpsilon: Float = 1e-4
