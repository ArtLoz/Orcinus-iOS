// Port of :core:ui plate/CenterOfMassDetails.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// GLCanvas3D::CenterOfMass::render_details(): the window of the picked
/// center of mass marker, titled after what it stands for, with its close
/// button (`onClose`), and a table of its weight, its volume, where its center
/// stands in the box of what it stands for and that box's size, and its
/// moments of inertia about the axes through the center; masses in g, volumes
/// in cm³, as boost::format writes them, with a point. VoiceOver's escape
/// closes it, as Esc does (GLCanvas3D::on_char()); iOS has no Back.
public struct CenterOfMassDetailsPanel: View {
    private let details: CenterOfMassDetails
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(details: CenterOfMassDetails, onClose: @escaping () -> Void) {
        self.details = details
        self.onClose = onClose
    }

    public var body: some View {
        let colors = theme.colors
        let rows = rows
        OrcaGizmoPanel {
            HStack(alignment: .center, spacing: 8) {
                // Body14 in bold is Head14.
                Text(title)
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.head14)
                    .accessibilityAddTraits(.isHeader)
                OrcaIconButton(.notificationClose, contentDescription: catalog.translate("Close"), onClick: onClose, tint: nil)
            }
            // In the preview, whether the marker is of the finished print or of what is printed so far.
            if details.preview {
                Text(
                    details.printedUpToLayer.map { catalog.format(OrcaText(msgid: "Printed up to layer %1%", args: [String($0)])) }
                        ?? catalog.translate("Finished print")
                )
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body13)
                .padding(.bottom, 4)
            }
            // ImGui::BeginTable("##center_of_mass_details", 2): the labels in Orca's colour, as wide as the
            // widest, then the values; on a narrow phone a long label or value wraps within its column.
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 4) {
                ForEach(rows.indices, id: \.self) { index in
                    GridRow {
                        WidthAtMost(maxWidth: labelMaxWidth) {
                            Text(rows[index].label)
                                .foregroundStyle(colors.accent)
                        }
                        Text(rows[index].value)
                            .foregroundStyle(colors.onCanvasPanel)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(theme.typography.body13)
        }
        .accessibilityAction(.escape, onClose)
    }

    private var title: String {
        switch details.kind {
        case .plate: catalog.translate("Plate center of mass")
        case .body: catalog.translate("Part center of mass")
        case .support: catalog.translate("Support center of mass")
        case .object: details.assembly ? catalog.translate("Assembly center of mass") : catalog.translate("Object center of mass")
        }
    }

    private var rows: [(label: String, value: String)] {
        let sum = details.sum
        let center = sum.center
        let mm = catalog.translate("mm")
        var rows = [
            (label: catalog.translate("Weight"), value: formatFixed(sum.mass / 1000, 2) + " g"),
            (label: catalog.translate("Volume"), value: formatFixed(sum.volume / 1000, 2) + " cm³"),
        ]
        if let min = details.boxMin, let max = details.boxMax {
            rows.append((catalog.translate("Center in bounding box"), xyz(Vector3(x: center.x - min.x, y: center.y - min.y, z: center.z - min.z), 2, mm)))
            rows.append((catalog.translate("Bounding box size"), xyz(Vector3(x: max.x - min.x, y: max.y - min.y, z: max.z - min.z), 2, mm)))
        }
        let inertia = sum.inertia()
        rows.append((catalog.translate("Moment of inertia"), xyz(Vector3(x: inertia.x / 1000, y: inertia.y / 1000, z: inertia.z / 1000), 0, "g·mm²")))
        return rows
    }
}

/// The widest the labels' column gets before a label wraps.
private let labelMaxWidth: CGFloat = 150

/// render_details()' xyz(): the three values after their axes, and the unit.
private func xyz(_ value: Vector3, _ decimals: Int, _ unit: String) -> String {
    "X: \(formatFixed(value.x, decimals)), Y: \(formatFixed(value.y, decimals)), Z: \(formatFixed(value.z, decimals)) \(unit)"
}
