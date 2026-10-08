// Port of :feature:prepare LayerEditingPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderScene
import SwiftUI

/// What the variable layer height's window and bar do.
final class LayerEditingActions: @unchecked Sendable {
    /// The toolbar's "Variable layer height": the bar opens on the selected object, or closes.
    let toggle: () -> Void
    /// Done
    let close: () -> Void
    /// A finger on the bar at a height, sliding along it, and letting go.
    let press: (Double) -> Void
    let move: (Double) -> Void
    let release: () -> Void
    let setAction: (LayerHeightEdit) -> Void
    let setBandWidth: (Double) -> Void
    let setAdaptiveQuality: (Double) -> Void
    let adaptive: () -> Void
    let setSmoothRadius: (Int) -> Void
    let setKeepMin: (Bool) -> Void
    let smooth: () -> Void
    let reset: () -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        press: @escaping (Double) -> Void,
        move: @escaping (Double) -> Void,
        release: @escaping () -> Void,
        setAction: @escaping (LayerHeightEdit) -> Void,
        setBandWidth: @escaping (Double) -> Void,
        setAdaptiveQuality: @escaping (Double) -> Void,
        adaptive: @escaping () -> Void,
        setSmoothRadius: @escaping (Int) -> Void,
        setKeepMin: @escaping (Bool) -> Void,
        smooth: @escaping () -> Void,
        reset: @escaping () -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.press = press
        self.move = move
        self.release = release
        self.setAction = setAction
        self.setBandWidth = setBandWidth
        self.setAdaptiveQuality = setAdaptiveQuality
        self.adaptive = adaptive
        self.setSmoothRadius = setSmoothRadius
        self.setKeepMin = setKeepMin
        self.smooth = smooth
        self.reset = reset
    }

    static let none = LayerEditingActions(
        toggle: {}, close: {}, press: { _ in }, move: { _ in }, release: {}, setAction: { _ in }, setBandWidth: { _ in },
        setAdaptiveQuality: { _ in }, adaptive: {}, setSmoothRadius: { _ in }, setKeepMin: { _ in }, smooth: {}, reset: {}
    )
}

extension LayerEditingMode {
    /// What the 3D view and the bar show of [LayerEditingMode]: nothing until the engine described the object.
    func view() -> LayerEditingView? {
        editing.map {
            LayerEditingView(
                mesh: mesh,
                layers: $0.layers,
                profile: $0.profile,
                objectMaxZ: $0.objectMaxZ,
                layerHeight: $0.layerHeight,
                minLayerHeight: $0.minLayerHeight,
                maxLayerHeight: $0.maxLayerHeight,
                objectPrintZHeight: $0.objectPrintZHeight,
                cursorZ: cursorZ,
                bandWidth: tools.bandWidth
            )
        }
    }
}

/// LayersEditing::render_variable_layer_height_dialog(): Adaptive with its
/// quality, Smooth with its radius and "Keep min", Reset while the profile is
/// not the plain one, and Done. The desktop window lists what the mouse does
/// on the bar — the left button adds detail, the right one removes it, and
/// with Shift they reset to the base height and smooth, while the wheel sizes
/// the band they edit; a finger has one press, so the window chooses what it
/// does and sizes the band with a slider.
struct LayerEditingPanel: View {
    private let mode: LayerEditingMode
    private let actions: LayerEditingActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(mode: LayerEditingMode, actions: LayerEditingActions) {
        self.mode = mode
        self.actions = actions
    }

    var body: some View {
        let colors = theme.colors
        let tools = mode.tools
        let ready = mode.editing != nil
        let choices: [(action: LayerHeightEdit, label: String)] = [
            (.decrease, "Add detail"),
            (.increase, "Remove detail"),
            (.reduce, "Reset to base"),
            (.smooth, "Smoothing"),
        ]
        PaintingPanelFrame(title: catalog.translate("Variable layer height"), done: catalog.translate("Done"), onDone: actions.close) {
            FlowRow(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(choices, id: \.action) { choice in
                    OrcaButton(
                        catalog.translate(choice.label),
                        onClick: { actions.setAction(choice.action) },
                        style: choice.action == tools.action ? .confirm : .regular,
                        size: .compact
                    )
                }
            }
            .padding(.vertical, 4)
            PaintingSlider(
                label: catalog.translate("Increase/decrease edit area"),
                value: Float(tools.bandWidth),
                range: Float(LayerEditingTools.minBandWidth)...Float(LayerEditingTools.maxBandWidth),
                text: localeFixed(tools.bandWidth, 1, locale) + " " + catalog.translate("mm"),
                onChange: { actions.setBandWidth(Double($0)) }
            )
            LayerToolRow(
                button: catalog.translate("Adaptive"),
                onButton: actions.adaptive,
                enabled: ready,
                label: catalog.translate("Quality / Speed"),
                value: Float(tools.adaptiveQuality),
                range: 0...1,
                steps: 0,
                text: localeFixed(tools.adaptiveQuality, 2, locale),
                onChange: { actions.setAdaptiveQuality(Double($0)) }
            )
            LayerToolRow(
                button: catalog.translate("Smooth"),
                onButton: actions.smooth,
                enabled: ready,
                label: catalog.translate("Radius"),
                value: Float(tools.smoothRadius),
                range: Float(LayerEditingTools.minSmoothRadius)...Float(LayerEditingTools.maxSmoothRadius),
                steps: LayerEditingTools.maxSmoothRadius - LayerEditingTools.minSmoothRadius - 1,
                text: String(tools.smoothRadius),
                onChange: { actions.setSmoothRadius(mathRound($0)) }
            )
            PaintingCheck(text: catalog.translate("Keep min"), checked: tools.keepMin, onChange: actions.setKeepMin)
            OrcaButton(
                catalog.translate("Reset"),
                onClick: actions.reset,
                style: .regular,
                size: .compact,
                // imgui.disabled_begin(check_object_layers_fixed())
                enabled: mode.editing?.fixed == false
            )
            .padding(.top, 4)
            if !ready {
                Text(catalog.translate("Loading..."))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
            }
        }
    }
}

/// A row of the window: its button, then the slider it works with, as the desktop window lines them up.
private struct LayerToolRow: View {
    let button: String
    let onButton: () -> Void
    let enabled: Bool
    let label: String
    let value: Float
    let range: ClosedRange<Float>
    let steps: Int
    let text: String
    let onChange: (Float) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shown = Binding(get: { min(max(value, range.lowerBound), range.upperBound) }, set: { onChange($0) })
        HStack(alignment: .center, spacing: 0) {
            OrcaButton(button, onClick: onButton, size: .compact, enabled: enabled)
                .orcaButtonFillsWidth()
                .frame(width: buttonWidth)
            Text(label)
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.horizontal, 8)
            Group {
                // Slider's steps: the positions between its ends.
                if steps > 0 {
                    Slider(value: shown, in: range, step: (range.upperBound - range.lowerBound) / Float(steps + 1))
                } else {
                    Slider(value: shown, in: range)
                }
            }
            // Modifier.weight(1f): the width the row leaves once its other children
            // have theirs, as Compose measures a weighted child last, and at least
            // the 48 points of Material's minimum interactive size.
            .frame(minWidth: theme.dimensions.minimumTouchTarget, maxWidth: .infinity)
            .layoutPriority(-1)
            Text(text)
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.leading, 8)
        }
        .padding(.top, 4)
    }
}

/// Java's Math.round(float): the nearest whole number, halves up.
private func mathRound(_ value: Float) -> Int { (value + 0.5).rounded(.down).toInt() }

/// The buttons of the rows share a width, so their sliders line up, as the window's alignment does.
private let buttonWidth: CGFloat = 104
