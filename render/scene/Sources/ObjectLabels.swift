// Port of :render:scene ObjectLabels.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What the label of a copy reads (GLCanvas3D::Labels): the object's name, with
/// the copy's number when the object has several, and while the plate prints
/// by object, the copy's place in the print order ("Sequence#: 2").
public struct PlateLabel: Hashable, Sendable {
    public var name: String
    public var printOrder: String?

    public init(name: String, printOrder: String? = nil) {
        self.name = name
        self.printOrder = printOrder
    }
}

/// Where a copy's label stands: the projection of the centre of the copy's box, in pixels from the view's top left.
final class LabelPlacement: Hashable, @unchecked Sendable {
    let index: Int
    let x: Float
    let y: Float
    let selected: Bool

    init(index: Int, x: Float, y: Float, selected: Bool) {
        self.index = index
        self.x = x
        self.y = y
        self.selected = selected
    }

    // A class of Kotlin compares by reference, as the view's StateFlow of the placements does.
    static func == (lhs: LabelPlacement, rhs: LabelPlacement) -> Bool { lhs === rhs }

    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// GLCanvas3D::Labels::render(): a small window centred on every labelled copy,
/// the selected ones on top and the others from the farthest to the nearest,
/// which lets the fingers through to the view.
struct ObjectLabels: View {
    let placements: [LabelPlacement]
    let labels: LinkedHashMap<Int, PlateLabel>
    /// Compose's density: the placements are in pixels.
    @Environment(\.displayScale) private var density

    init(placements: [LabelPlacement], labels: LinkedHashMap<Int, PlateLabel>) {
        self.placements = placements
        self.labels = labels
    }

    var body: some View {
        let shown = placements.filter { labels[$0.index] != nil }
        PlacedLabels(shown: shown, density: density) {
            ForEach(shown.indices, id: \.self) { index in
                ObjectLabel(label: labels[shown[index].index]!, selected: shown[index].selected)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The Layout of ObjectLabels(): every label at its own size, as large as the
/// view, and placed in its pixels.
private struct PlacedLabels: Layout {
    let shown: [LabelPlacement]
    let density: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // layout(constraints.maxWidth, constraints.maxHeight)
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, placeable) in subviews.enumerated() {
            let size = placeable.sizeThatFits(.unspecified)
            // set_next_window_pos(x, y, ImGuiCond_Always, 0.5f, 0.5f): centred on the point.
            let placement = shown[index]
            let x = (Double(placement.x) - Double(size.width * density) / 2).roundToInt()
            let y = (Double(placement.y) - Double(size.height * density) / 2).roundToInt()
            placeable.place(
                at: CGPoint(x: bounds.minX + CGFloat(x) / density, y: bounds.minY + CGFloat(y) / density),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }
}

private struct ObjectLabel: View {
    let label: PlateLabel
    let selected: Bool
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .center, spacing: 0) {
            Text(label.name)
            if let order = label.printOrder {
                // ImGui::Separator()
                Rectangle()
                    .fill(separator)
                    .frame(height: 1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                Text(order)
            }
        }
        .font(theme.typography.body13)
        .foregroundStyle(text)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(windowBackground)
        // RenderScene.border: the colour below, which View's border() hides here.
        .border(selected ? selectedBorder : RenderScene.border, width: selected ? 3 : 1.5)
        // width(IntrinsicSize.Max)
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// ImGuiWrapper::COL_WINDOW_BACKGROUND, the windows' background.
private let windowBackground = Color(.sRGB, red: 0.1, green: 0.1, blue: 0.1, opacity: 0.8)

/// ImGui's text colour.
private let text = Color.white

/// The border of a label: COL_ORANGE_DARK for a selected copy, light grey otherwise.
private let selectedBorder = Color(.sRGB, red: 0.757, green: 0.404, blue: 0.216)
private let border = Color(.sRGB, red: 0.75, green: 0.75, blue: 0.75)

/// ImGuiCol_Separator: COL_BLUE_LIGHT.
private let separator = Color(.sRGB, red: 0.122, green: 0.557, blue: 0.918)
