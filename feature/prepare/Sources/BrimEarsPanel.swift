// Port of :feature:prepare BrimEarsPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderScene
import SwiftUI

/// What the brim ears tool's window and the 3D view do with it (GLGizmoBrimEars).
final class BrimEarsActions: @unchecked Sendable {
    /// The toolbar's "Brim Ears".
    let toggle: () -> Void
    /// "Done".
    let close: () -> Void
    /// A finger on the 3D view.
    let touch: (BrimEarsTouch) -> Void
    let setDiameter: (Double) -> Void
    /// The head diameter typed in its box, which new ears take.
    let typeDiameter: (Double) -> Void
    let setMaxAngle: (Double) -> Void
    let setDetectionRadius: (Double) -> Void
    let generate: () -> Void
    let removeSelected: () -> Void
    let removeAll: () -> Void
    /// The warning's "Set the brim type of this object to "painted"".
    let setPainted: () -> Void
    /// "Section view".
    let setSection: (Double) -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        touch: @escaping (BrimEarsTouch) -> Void,
        setDiameter: @escaping (Double) -> Void,
        typeDiameter: @escaping (Double) -> Void,
        setMaxAngle: @escaping (Double) -> Void,
        setDetectionRadius: @escaping (Double) -> Void,
        generate: @escaping () -> Void,
        removeSelected: @escaping () -> Void,
        removeAll: @escaping () -> Void,
        setPainted: @escaping () -> Void,
        setSection: @escaping (Double) -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.touch = touch
        self.setDiameter = setDiameter
        self.typeDiameter = typeDiameter
        self.setMaxAngle = setMaxAngle
        self.setDetectionRadius = setDetectionRadius
        self.generate = generate
        self.removeSelected = removeSelected
        self.removeAll = removeAll
        self.setPainted = setPainted
        self.setSection = setSection
    }

    static let none = BrimEarsActions(
        toggle: {}, close: {}, touch: { _ in }, setDiameter: { _ in }, typeDiameter: { _ in }, setMaxAngle: { _ in },
        setDetectionRadius: { _ in }, generate: {}, removeSelected: {}, removeAll: {}, setPainted: {}, setSection: { _ in }
    )
}

/// GLGizmoBrimEars::on_render_input_window(): "Head diameter", "Max angle"
/// and "Detection radius", "Create" with "Auto-generate", "Remove" with
/// "Selected" and "All", "Section view", "Done", and the warnings that the object's brim is
/// not painted (with the link that makes it so) and of the ears that touch
/// nothing. A finger places an ear where it lets go on the copy, selects an
/// ear with a tap, drags it, and removes it with a long press (the right
/// click); a slider applies once the finger lets it go, and the box beside
/// it (BBLDragFloat) takes a typed value.
struct BrimEarsPanel: View {
    private let mode: BrimEarsMode
    private let ears: Int
    private let actions: BrimEarsActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(mode: BrimEarsMode, ears: Int, actions: BrimEarsActions) {
        self.mode = mode
        self.ears = ears
        self.actions = actions
    }

    var body: some View {
        let colors = theme.colors
        let setup = mode.setup
        // bbl_slider_float_style(..., 0, static_cast<int>(m_detection_radius_max)), and the box up to m_detection_radius_max.
        let detectionMax = setup?.detectionRadiusMax ?? 100.0
        let invalid = mode.invalid.count { $0 < ears }
        PaintingPanelFrame(title: catalog.translate("Brim Ears"), done: catalog.translate("Done"), onDone: actions.close) {
            // The slider's change applies to the selected ears once let go (apply_radius_change()); the
            // box sets the diameter alone (BBLDragFloat("##head_diameter_input", ..., 0.0f, 0.0f)).
            SliderBox(
                label: catalog.translate("Head diameter"),
                value: mode.headDiameter.map { Float($0) },
                range: headDiameterMin...headDiameterMax,
                onSlide: { actions.setDiameter(Double($0)) },
                onType: { if $0 > 0.0 { actions.typeDiameter($0) } },
                enabled: setup != nil
            )
            // BBLDragFloat("##max_angle_input", ..., 0.0f, 180.0f)
            SliderBox(
                label: catalog.translate("Max angle"),
                value: Float(mode.maxAngle),
                range: 0...180,
                onSlide: { actions.setMaxAngle(Double($0)) },
                onType: { actions.setMaxAngle(min(max($0, 0.0), 180.0)) },
                enabled: setup != nil
            )
            SliderBox(
                label: catalog.translate("Detection radius"),
                value: Float(mode.detectionRadius),
                range: 0...max(Float(detectionMax.toInt()), 1),
                onSlide: { actions.setDetectionRadius(Double($0)) },
                onType: { actions.setDetectionRadius(min(max($0, 0.0), detectionMax)) },
                enabled: setup != nil
            )
            TextRow(label: catalog.translate("Create")) {
                OrcaButton(catalog.translate("Auto-generate"), onClick: actions.generate, size: .compact, enabled: setup != nil)
            }
            TextRow(label: catalog.translate("Remove")) {
                OrcaButton(
                    catalog.translate("Selected"),
                    onClick: actions.removeSelected,
                    style: .regular,
                    size: .compact,
                    enabled: mode.selected.contains { $0 < ears }
                )
                OrcaButton(catalog.translate("All"), onClick: actions.removeAll, style: .regular, size: .compact, enabled: ears > 0)
                    .padding(.leading, 8)
            }
            // set_position_by_ratio() as the slider moves, or of the value typed in the box.
            SliderBox(
                label: catalog.translate("Section view"),
                value: Float(mode.sectionPosition),
                range: 0...1,
                onSlide: { actions.setSection(Double($0)) },
                onType: actions.setSection,
                format: "%.2f",
                live: true
            )
            if let setup, !setup.painted {
                Text(catalog.translate("Warning: The brim type is not set to \"painted\", the brim ears will not take effect!"))
                    .foregroundStyle(colors.warning)
                    .font(theme.typography.body12)
                    .padding(.top, 8)
                HStack(alignment: .center, spacing: 0) {
                    Button(action: actions.setPainted) {
                        Text(catalog.translate("Set the brim type of this object to \"painted\""))
                            // body12 in bold, Head12.
                            .font(theme.typography.head12)
                            .underline()
                            .foregroundStyle(colOrcaLink)
                    }
                    .buttonStyle(.clickable(in: theme.shapes.control))
                    .padding(.leading, 16)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if invalid > 0 {
                Text(catalog.translate("Warning") + ": " + String(invalid) + " " + catalog.translate("invalid brim ears"))
                    .foregroundStyle(colors.warning)
                    .font(theme.typography.body12)
                    .padding(.top, 8)
            }
        }
    }
}

/// bbl_slider_float_style() with its label before it and the BBLDragFloat box
/// after it: the slider's value goes to [onSlide] as it moves ([live]) or once
/// let go, a value typed in the box to [onType].
private struct SliderBox: View {
    let label: String
    let value: Float?
    let range: ClosedRange<Float>
    let onSlide: (Float) -> Void
    let onType: (Double) -> Void
    var enabled = true
    var format = "%.1f"
    var live = false
    @State private var held: Float?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shown = held ?? value ?? range.lowerBound
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(enabled ? colors.onCanvasPanel : colors.textDimmed)
                .font(theme.typography.body12)
                .frame(width: sliderLabelWidth, alignment: .leading)
            Slider(
                value: Binding(
                    get: { min(max(shown, range.lowerBound), range.upperBound) },
                    set: { if live { onSlide($0) } else { held = $0 } }
                ),
                in: range,
                onEditingChanged: { editing in
                    if editing { return }
                    if let held { onSlide(held) }
                    held = nil
                }
            )
            .disabled(!enabled)
            // Modifier.weight(1f): the width the row leaves once its other children
            // have theirs, as Compose measures a weighted child last, and at least
            // the 48 points of Material's minimum interactive size.
            .frame(minWidth: theme.dimensions.minimumTouchTarget, maxWidth: .infinity)
            .layoutPriority(-1)
            PositionField(value: Double(shown), onValue: { if enabled { onType($0) } }, format: format)
                .frame(width: PositionFieldWidth)
                .padding(.leading, 6)
        }
        .padding(.vertical, 2)
    }
}

private let sliderLabelWidth: CGFloat = 96

/// bbl_slider_float_style("##head_diameter", ..., 5, 20): the head diameter's range.
private let headDiameterMin: Float = 5
private let headDiameterMax: Float = 20

/// ImGuiWrapper::COL_ORCA, the link's colour.
private let colOrcaLink = Color(.sRGB, red: 0, green: 150.0 / 255, blue: 136.0 / 255)
