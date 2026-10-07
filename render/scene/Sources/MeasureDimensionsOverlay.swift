// Port of :render:scene MeasureDimensionsOverlay.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Foundation
import SwiftUI

/// GLGizmoMeasure::render_dimensioning() over the view: its lines, arcs and
/// arrowheads, and its labels, a small window each whose bottom left corner
/// stands at the label's point. A distance reads in `units`, in inches when
/// `imperial`, and offers "Edit to scale" (`editDescription`) where the
/// dimensioning allows it. The fingers pass through everything but that
/// button to the view.
struct MeasureDimensionsOverlay: View {
    private let dimensions: MeasureDimensions
    private let imperial: Bool
    private let units: String
    private let editDescription: String
    private let dark: Bool
    private let onEditDistance: (Double) -> Void
    // Compose draws and places in pixels, which the dimensions are in.
    @Environment(\.displayScale) private var displayScale

    init(
        dimensions: MeasureDimensions,
        imperial: Bool,
        units: String,
        editDescription: String,
        dark: Bool,
        onEditDistance: @escaping (Double) -> Void
    ) {
        self.dimensions = dimensions
        self.imperial = imperial
        self.units = units
        self.editDescription = editDescription
        self.dark = dark
        self.onEditDistance = onEditDistance
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.scaleBy(x: 1 / displayScale, y: 1 / displayScale)
                for segment in dimensions.segments {
                    var line = Path()
                    line.move(to: CGPoint(x: CGFloat(segment.x1), y: CGFloat(segment.y1)))
                    line.addLine(to: CGPoint(x: CGFloat(segment.x2), y: CGFloat(segment.y2)))
                    context.stroke(line, with: .color(segment.color.toColor()), style: StrokeStyle(lineWidth: CGFloat(segment.width)))
                }
                for arrow in dimensions.arrows {
                    let points = arrow.points
                    var path = Path()
                    path.move(to: CGPoint(x: CGFloat(points[0]), y: CGFloat(points[1])))
                    path.addLine(to: CGPoint(x: CGFloat(points[2]), y: CGFloat(points[3])))
                    path.addLine(to: CGPoint(x: CGFloat(points[4]), y: CGFloat(points[5])))
                    path.closeSubpath()
                    context.fill(path, with: .color(Color.white))
                }
            }
            .allowsHitTesting(false)
            let labels = dimensions.labels
            DimensionLabelsLayout(labels: labels, scale: displayScale) {
                ForEach(labels.indices, id: \.self) { index in
                    DimensionLabelWindow(labels[index], imperial, units, editDescription, dark, onEditDistance)
                }
            }
        }
    }
}

/// The Layout of the labels: every label measured free of the view's minimum
/// size, and placed in pixels where set_next_window_pos() puts its window.
private struct DimensionLabelsLayout: Layout {
    let labels: [DimensionLabel]
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let free = ProposedViewSize(width: bounds.width, height: bounds.height)
        for (index, subview) in subviews.enumerated() {
            // The placeable's height in whole pixels, as Compose measures it.
            let height = Float((subview.sizeThatFits(free).height * scale).rounded(.up))
            // set_next_window_pos(x, y, ImGuiCond_Always, 0.0f, 1.0f)
            let x = Double(labels[index].x).roundToInt()
            let y = Double(labels[index].y - height).roundToInt()
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(x) / scale, y: bounds.minY + CGFloat(y) / scale), anchor: .topLeading, proposal: free)
        }
    }
}

private struct DimensionLabelWindow: View {
    private let label: DimensionLabel
    private let imperial: Bool
    private let units: String
    private let editDescription: String
    private let dark: Bool
    private let onEditDistance: (Double) -> Void
    @Environment(\.orcaTheme) private var theme

    init(
        _ label: DimensionLabel,
        _ imperial: Bool,
        _ units: String,
        _ editDescription: String,
        _ dark: Bool,
        _ onEditDistance: @escaping (Double) -> Void
    ) {
        self.label = label
        self.imperial = imperial
        self.units = units
        self.editDescription = editDescription
        self.dark = dark
        self.onEditDistance = onEditDistance
    }

    var body: some View {
        let text = if label.angle {
            // format_double(Geometry::rad2deg(angle)) + "°"
            String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), label.value) + "°"
        } else {
            // curr_value_str + " " + units
            String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), imperial ? label.value * mmToIn : label.value) + " " + units
        }
        HStack(alignment: .center, spacing: 0) {
            Text(text)
                .font(theme.typography.body13)
                .foregroundStyle(dark ? darkText : lightText)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(labelBackground)
                // The label takes no touches: they go to the view under it.
                .allowsHitTesting(false)
            if label.editable {
                Button {
                    onEditDistance(label.value)
                } label: {
                    OrcaIconView(OrcaIconName.editButton, size: CGFloat(editIconSize))
                        .frame(width: CGFloat(editTouchSize), height: CGFloat(editTouchSize))
                        .contentShape(Rectangle())
                }
                // Compose's clickable() answers a press, as the plain style does.
                .buttonStyle(.plain)
                .accessibilityLabel(editDescription)
            }
        }
    }
}

private extension ColorRgba {
    func toColor() -> Color { Color(.sRGB, red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(alpha)) }
}

/// The label's backdrop: ImGuiWrapper::to_ImU32({1.0f, 1.0f, 1.0f, 0.5f}).
private let labelBackground = Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.5)

/// push_common_window_style()'s ImGuiCol_Text in the dark and the light mode.
private let darkText = Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.88)
private let lightText = Color(.sRGB, red: 38 / 255, green: 46 / 255, blue: 48 / 255)

/// GizmoObjectManipulation::mm_to_in
private let mmToIn = 0.0393700787

/// The edit button: the icon OrcaSlicer's image button draws, in a touch target a finger hits.
private let editIconSize = 18
private let editTouchSize = 36
