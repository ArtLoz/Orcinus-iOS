// Port of :feature:prepare MeasurePanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Foundation
import RenderScene
import SwiftUI
import UIKit

/// What the measuring tool's window and the 3D view do with it (GLGizmoMeasure).
final class MeasureActions: @unchecked Sendable {
    /// The toolbar's Measure.
    let toggle: () -> Void
    /// "Done".
    let close: () -> Void
    /// A finger on the 3D view.
    let touch: (MeasureTouch) -> Void
    /// The reset buttons, and "Restart selection".
    let reset: (MeasureReset) -> Void
    /// Back, as the desktop app's Esc.
    let escape: () -> Void
    /// "Select point", as the desktop app's Shift.
    let setPointSelection: (Bool) -> Void
    /// The distance label's "Edit to scale", with the distance it read in millimetres.
    let editDistance: (Double) -> Void
    /// "Scale all": the distance typed, and the one the label read, in the label's units.
    let scale: (_ value: Double, _ current: Double) -> Void
    /// The box's Cancel.
    let cancelScale: () -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        touch: @escaping (MeasureTouch) -> Void,
        reset: @escaping (MeasureReset) -> Void,
        escape: @escaping () -> Void,
        setPointSelection: @escaping (Bool) -> Void,
        editDistance: @escaping (Double) -> Void,
        scale: @escaping (_ value: Double, _ current: Double) -> Void,
        cancelScale: @escaping () -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.touch = touch
        self.reset = reset
        self.escape = escape
        self.setPointSelection = setPointSelection
        self.editDistance = editDistance
        self.scale = scale
        self.cancelScale = cancelScale
    }

    static let none = MeasureActions(
        toggle: {}, close: {}, touch: { _ in }, reset: { _ in }, escape: {}, setPointSelection: { _ in }, editDistance: { _ in },
        scale: { _, _ in }, cancelScale: {}
    )
}

/// GLGizmoMeasure::on_render_input_window(): the two selections with their
/// reset buttons (show_selection_ui()), and what they measure, each with a
/// button that copies it (show_distance_xyz_ui()); the distance along the
/// axes the tool shows in boxes it does not let edit. The desktop app's keys
/// are buttons here: Shift selects points while "Select point" is on, Delete
/// is "Restart selection", and Esc is the phone's Back.
struct MeasurePanel: View {
    private let mode: MeasureMode
    private let actions: MeasureActions
    private let imperial: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(mode: MeasureMode, actions: MeasureActions, imperial: Bool) {
        self.mode = mode
        self.actions = actions
        self.imperial = imperial
    }

    var body: some View {
        let measurement = mode.measurement
        // m_units and the inches of "use_inches".
        let units = " " + catalog.translate(imperial ? "in" : "mm")
        let scale = imperial ? ImperialUnits.mmToIn : 1.0
        let rows = measurementRows(measurement, units, scale, catalog: catalog)
        // add_edit_distance_xyz_box(): disabled while measuring (m_can_set_xyz_distance is false).
        let distance = measurement.second.flatMap { _ in distanceOf(measurement) }.map { Vector3(x: $0.x * scale, y: $0.y * scale, z: $0.z * scale) }
        PaintingPanelFrame(title: catalog.translate("Measure"), done: catalog.translate("Done"), onDone: actions.close) {
            // show_selection_ui()
            let captionWidth = selectionCapLength(catalog.translate("Selection 1"), dynamicTypeSize)
            SelectionRow(
                title: catalog.translate("Selection 1"),
                text: selectionText(measurement.first, units, scale, catalog: catalog),
                color: selected1stColor,
                onReset: measurement.first != nil ? { actions.reset(.first) } : nil,
                titleWidth: captionWidth
            )
            SelectionRow(
                title: catalog.translate("Selection 2"),
                text: selectionText(measurement.second, units, scale, catalog: catalog),
                color: selected2ndColor,
                onReset: measurement.first != nil && measurement.second != nil ? { actions.reset(.second) } : nil,
                titleWidth: captionWidth
            )
            // The window drops the tip once both features are selected again.
            if measurement.showResetFirstTip && measurement.second == nil {
                Text(catalog.translate("Feature 1 has been reset, \nfeature 2 has been feature 1"))
                    .foregroundStyle(theme.colors.onCanvasPanel)
                    .font(theme.typography.body12)
                    .padding(.top, 4)
            }
            TextCheck(text: catalog.translate("Select point"), checked: mode.pointSelection, enabled: true, onChange: actions.setPointSelection)
            if measurement.first != nil {
                OrcaButton(catalog.translate("Restart selection"), onClick: { actions.reset(.all) }, style: .regular, size: .compact)
                    .padding(.top, 6)
            }
            if !rows.isEmpty {
                Separator()
                ForEach(rows.indices, id: \.self) { index in
                    MeasureRow(label: rows[index].label, value: rows[index].value)
                }
            }
            if let distance, norm(distance) > 0.01 {
                AxisRow(axis: "X:", color: axisXColor, value: distance.x)
                AxisRow(axis: "Y:", color: axisYColor, value: distance.y)
                AxisRow(axis: "Z:", color: axisZColor, value: distance.z)
            }
        }
    }
}

/// render_dimensioning()'s "distance_popup": the distance the label read, in
/// its units, to type another; "Scale all" (or Enter) scales the selection so
/// it reads that (perform_scale()), Cancel (or Esc) leaves it.
///
/// A sheet, shown while `distance` is set, with Cancel and "Scale all" in its
/// bar, as an alert has no room for the unit beside its field; a swipe down is
/// Cancel, as a tap outside the Android dialog is.
struct MeasureScaleDialog: ViewModifier {
    private let distance: Double?
    private let imperial: Bool
    private let onScale: (_ value: Double, _ current: Double) -> Void
    private let onCancel: () -> Void

    init(distance: Double?, imperial: Bool, onScale: @escaping (_ value: Double, _ current: Double) -> Void, onCancel: @escaping () -> Void) {
        self.distance = distance
        self.imperial = imperial
        self.onScale = onScale
        self.onCancel = onCancel
    }

    func body(content: Content) -> some View {
        content.dialogSheet(value: distance, onDismissRequest: onCancel) { distance in
            MeasureScaleContent(distance: distance, imperial: imperial, onScale: onScale, onCancel: onCancel)
        }
    }
}

extension View {
    /// MeasureScaleDialog while `distance` is set.
    func measureScaleDialog(
        distance: Double?,
        imperial: Bool,
        onScale: @escaping (_ value: Double, _ current: Double) -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        modifier(MeasureScaleDialog(distance: distance, imperial: imperial, onScale: onScale, onCancel: onCancel))
    }
}

private struct MeasureScaleContent: View {
    let distance: Double
    let imperial: Bool
    let onScale: (_ value: Double, _ current: Double) -> Void
    let onCancel: () -> Void
    @State private var text: String
    @Environment(\.orcaCatalog) private var catalog

    init(distance: Double, imperial: Bool, onScale: @escaping (_ value: Double, _ current: Double) -> Void, onCancel: @escaping () -> Void) {
        self.distance = distance
        self.imperial = imperial
        self.onScale = onScale
        self.onCancel = onCancel
        _text = State(initialValue: formatFixed(imperial ? distance * ImperialUnits.mmToIn : distance, 3))
    }

    var body: some View {
        let current = imperial ? distance * ImperialUnits.mmToIn : distance
        let shown = formatFixed(current, 3)
        // ImGui::InputDouble() keeps the value it was given until it is edited.
        let value = text == shown ? current : text.replacingOccurrences(of: ",", with: ".").toDoubleOrNull()
        let scale = { if let value { onScale(value, current) } }
        DialogSheet(
            catalog.translate("Edit to scale"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onCancel),
            confirm: DialogButton(catalog.translate("Scale all", context: "Verb"), enabled: value != nil, action: scale)
        ) {
            OrcaTextField(text, onValueChange: { text = $0 }, unit: catalog.translate(imperial ? "in" : "mm"))
                .orcaNumberKeyboard(.numbersAndPunctuation)
                .submitLabel(.done)
                .onSubmit(scale)
        }
    }
}

/// show_selection_ui()'s selection_cap_length: the width of [caption], and a
/// fifth more, which the names of the selections stand in.
///
/// The caption is measured in body13, Inter at 13 points as Dynamic Type sizes
/// it, as the rows write it.
@MainActor private func selectionCapLength(_ caption: String, _ dynamicTypeSize: DynamicTypeSize) -> CGFloat {
    _ = OrcaSans.isRegistered
    let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
    let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: 13, compatibleWith: traits)
    let font = UIFont(name: OrcaSans.regular, size: size) ?? .systemFont(ofSize: size)
    return (caption as NSString).size(withAttributes: [.font: font]).width * 1.2
}

/// A selection's row: its name in its colour, what it is, and its reset button.
private struct SelectionRow: View {
    let title: String
    let text: String
    let color: Color
    let onReset: (() -> Void)?
    let titleWidth: CGFloat
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(title)
                .foregroundStyle(color)
                .font(theme.typography.body13)
                .frame(width: titleWidth, alignment: .leading)
            Text(text)
                .foregroundStyle(color)
                .font(theme.typography.body13)
                // Modifier.weight(1f): what the row leaves, as Compose measures a weighted child last.
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            if let onReset {
                OrcaIconButton(.revertBtn, contentDescription: catalog.translate("Reset"), onClick: onReset, tint: nil)
            } else {
                Color.clear.frame(width: resetPlace, height: resetPlace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

/// add_measure_row_to_table(): a measurement, in COL_ORCA, and its copy button.
private struct MeasureRow: View {
    let label: String
    let value: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .foregroundStyle(colOrca)
                    .font(theme.typography.body12)
                Text(value)
                    .foregroundStyle(theme.colors.onCanvasPanel)
                    .font(theme.typography.body13)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(-1)
            let copy = catalog.translate("Copy to clipboard")
            OrcaIconButton(
                .copyMenu,
                contentDescription: copy,
                // The clip's label stays in Android's clipboard; iOS's takes the text alone.
                onClick: { UIPasteboard.general.string = label + ": " + value },
                tint: nil
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A box of the distance along an axis, which the measuring tool shows but does not let edit.
private struct AxisRow: View {
    let axis: String
    let color: Color
    let value: Double
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(axis)
                .foregroundStyle(color)
                .font(theme.typography.body13)
                .frame(width: axisLabelWidth, alignment: .leading)
            Text(formatFixed(value, 2))
                .foregroundStyle(theme.colors.textDimmed)
                .font(theme.typography.body13)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.colors.border.opacity(0.3), in: theme.shapes.control)
                .layoutPriority(-1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

private struct Separator: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.colors.border)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
    }
}

/// format_item_text(): what a selection is, with a circle's diameter or an edge's length.
private func selectionText(_ item: MeasureSelection?, _ units: String, _ scale: Double, catalog: OrcaCatalog) -> String {
    guard let item else { return catalog.translate("None") }
    let feature = item.feature
    var text = if item.source.sameAs(feature) {
        catalog.translate(surfaceFeatureName(feature.type))
    } else if item.isCenter {
        catalog.translate(centerName(item.source.type))
    } else {
        catalog.translate(pointName(item.source.type))
    }
    switch feature.type {
    case .circle:
        text += " (" + catalog.translate("Diameter") + ": " + formatDouble(2.0 * feature.value * scale) + units + ")"
    case .edge:
        let length = norm(Vector3(x: feature.pt2.x - feature.pt1.x, y: feature.pt2.y - feature.pt1.y, z: feature.pt2.z - feature.pt1.z))
        text += " (" + catalog.translate("Length") + ": " + formatDouble(length * scale) + units + ")"
    default:
        break
    }
    return text
}

/// show_distance_xyz_ui()'s rows: the angle and the distances the two selections measure.
private func measurementRows(_ measurement: CoreModel.Measurement, _ units: String, _ scale: Double, catalog: OrcaCatalog) -> [(label: String, value: String)] {
    if measurement.second == nil { return [] }
    let result = measurement.result
    var rows: [(label: String, value: String)] = []
    if let angle = result.angle {
        rows.append((catalog.translate("Angle"), formatDouble(angle.angle * (180 / Double.pi)) + "°"))
    }
    let strict = result.distanceStrict
    let infinite = result.distanceInfinite
    let showStrict = strict != nil && (infinite == nil || abs(strict!.distance - infinite!.distance) > epsilon)
    if let infinite {
        rows.append((catalog.translate(showStrict ? "Perpendicular distance" : "Distance"), formatDouble(infinite.distance * scale) + units))
    }
    if showStrict, let strict {
        rows.append((catalog.translate("Direct distance"), formatDouble(strict.distance * scale) + units))
    }
    if let xyz = result.distanceXyz, norm(xyz) > epsilon {
        // format_vec3()
        rows.append((
            catalog.translate("Distance XYZ"),
            "X: " + formatFixed(xyz.x * scale, 3) + ", Y: " + formatFixed(xyz.y * scale, 3) + ", Z: " + formatFixed(xyz.z * scale, 3)
        ))
    }
    return rows
}

/// update_measurement_result()'s m_distance: along the axes, or between the ends of the distance.
private func distanceOf(_ measurement: CoreModel.Measurement) -> Vector3? {
    let result = measurement.result
    if let xyz = result.distanceXyz, norm(xyz) > epsilon { return xyz }
    guard let distance = result.distanceInfinite ?? result.distanceStrict else { return Vector3(x: 0.0, y: 0.0, z: 0.0) }
    return Vector3(x: distance.to.x - distance.from.x, y: distance.to.y - distance.from.y, z: distance.to.z - distance.from.z)
}

/// surface_feature_type_as_string()
private func surfaceFeatureName(_ type: MeasureFeatureType) -> String {
    switch type {
    case .point: "Vertex"
    case .edge: "Edge"
    case .circle: "Circle"
    case .plane: "Plane"
    }
}

/// point_on_feature_type_as_string()
private func pointName(_ type: MeasureFeatureType) -> String {
    switch type {
    case .point: "Vertex"
    case .edge: "Point on edge"
    case .circle: "Point on circle"
    case .plane: "Point on plane"
    }
}

/// center_on_feature_type_as_string(), which only a circle or an edge with a centre asks.
private func centerName(_ type: MeasureFeatureType) -> String { type == .circle ? "Center of circle" : "Center of edge" }

/// GLGizmoMeasure::format_double()
private func formatDouble(_ value: Double) -> String { formatFixed(value, 3) }

private func norm(_ v: Vector3) -> Double { (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }

/// libslic3r's EPSILON
private let epsilon = 1e-4

/// GLGizmoMeasure.hpp's SELECTED_1ST_COLOR and SELECTED_2ND_COLOR, which the selections' rows are written in.
private let selected1stColor = Color(.sRGB, red: 0.25, green: 0.75, blue: 0.75)
private let selected2ndColor = Color(.sRGB, red: 0.75, green: 0.25, blue: 0.75)

/// ImGuiWrapper::COL_ORCA: ColorRGBA::ORCA().
private let colOrca = Color(.sRGB, red: 0, green: 150.0 / 255, blue: 136.0 / 255)

/// ColorRGBA::X(), Y() and Z(), the axes' colours.
private let axisXColor = Color(.sRGB, red: 255.0 / 255, green: 60.0 / 255, blue: 91.0 / 255)
private let axisYColor = Color(.sRGB, red: 100.0 / 255, green: 200.0 / 255, blue: 24.0 / 255)
private let axisZColor = Color(.sRGB, red: 47.0 / 255, green: 136.0 / 255, blue: 233.0 / 255)

private let axisLabelWidth: CGFloat = 32
private let resetPlace: CGFloat = 40

/// What the assembly tool's window does besides the measuring tool's (GLGizmoAssembly).
final class AssemblyActions: @unchecked Sendable {
    /// The toolbar's Assemble.
    let toggle: () -> Void
    let setMode: (AssemblyMode) -> Void
    let assemble: (AssemblyAction, [Double]) -> Void
    /// "Flip by Face 2".
    let flip: () -> Void

    init(toggle: @escaping () -> Void, setMode: @escaping (AssemblyMode) -> Void, assemble: @escaping (AssemblyAction, [Double]) -> Void, flip: @escaping () -> Void) {
        self.toggle = toggle
        self.setMode = setMode
        self.assemble = assemble
        self.flip = flip
    }

    static let none = AssemblyActions(toggle: {}, setMode: { _ in }, assemble: { _, _ in }, flip: {})
}

/// GLGizmoAssembly::on_render_input_window(): "Mode", the selections as
/// fixed and moving with the mode's tip, face to face "Center coincidence"
/// and "Parallel" (show_face_face_assembly_common()), "Flip by Face 2",
/// "Parallel distance" and "Rotate around center"
/// (show_face_face_assembly_senior()), point to point the direct distance and
/// the distance along the axes, which moves the second volume (the second
/// object only along X and Y, as objects stand on the plate), "Done", and the
/// window's warnings. The desktop app's Shift is "Select point", point to point.
struct AssemblyPanel: View {
    private let mode: MeasureMode
    private let actions: MeasureActions
    private let assembly: AssemblyActions
    private let imperial: Bool
    private let inAssemblyView: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(mode: MeasureMode, actions: MeasureActions, assembly: AssemblyActions, imperial: Bool, inAssemblyView: Bool = false) {
        self.mode = mode
        self.actions = actions
        self.assembly = assembly
        self.imperial = imperial
        self.inAssemblyView = inAssemblyView
    }

    var body: some View {
        if let assemblyMode = mode.assembly {
            let measurement = mode.measurement
            let faceToFace = assemblyMode == .faceFace
            let units = " " + catalog.translate(imperial ? "in" : "mm")
            let scale = imperial ? ImperialUnits.mmToIn : 1.0
            PaintingPanelFrame(title: catalog.translate("Assemble"), done: catalog.translate("Done"), onDone: actions.close) {
                // render_assembly_mode_combo()
                TextRow(label: catalog.translate("Mode")) {
                    OrcaButton(
                        catalog.translate("Face and face assembly"),
                        onClick: { assembly.setMode(.faceFace) },
                        style: faceToFace ? .confirm : .regular,
                        size: .compact
                    )
                    // Compose measures the row's buttons one after the other: the first takes its width first.
                    .layoutPriority(1)
                    OrcaButton(
                        catalog.translate("Point and point assembly"),
                        onClick: { assembly.setMode(.pointPoint) },
                        style: faceToFace ? .regular : .confirm,
                        size: .compact
                    )
                    .padding(.leading, 6)
                }
                // show_selection_ui() of the assembly
                Text(
                    catalog.translate(
                        faceToFace
                            ? "Select 2 faces on objects and\nmake objects assemble together."
                            : "Select 2 points or circles on objects and\nspecify distance between them."
                    )
                )
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.top, 6)
                selections(measurement, faceToFace, units, scale)
                faceToFaceActions(measurement, faceToFace)
                distances(measurement, faceToFace, units, scale)
                warnings(measurement, faceToFace)
            }
        }
    }

    @ViewBuilder
    private func selections(_ measurement: CoreModel.Measurement, _ faceToFace: Bool, _ units: String, _ scale: Double) -> some View {
        let firstCaption = catalog.translate(faceToFace ? "Face 1 (Fixed)" : "Point 1 (Fixed)")
        let secondCaption = catalog.translate(faceToFace ? "Face 2 (Moving)" : "Point 2 (Moving)")
        // selection_cap_length of the assembly: the wider of the two captions.
        let captionWidth = max(selectionCapLength(firstCaption, dynamicTypeSize), selectionCapLength(secondCaption, dynamicTypeSize))
        SelectionRow(
            title: firstCaption,
            text: selectionText(measurement.first, units, scale, catalog: catalog),
            color: selected1stColor,
            onReset: measurement.first != nil ? { actions.reset(.first) } : nil,
            titleWidth: captionWidth
        )
        SelectionRow(
            title: secondCaption,
            text: selectionText(measurement.second, units, scale, catalog: catalog),
            color: selected2ndColor,
            onReset: measurement.first != nil && measurement.second != nil ? { actions.reset(.second) } : nil,
            titleWidth: captionWidth
        )
        if measurement.showResetFirstTip && measurement.second == nil {
            Text(catalog.translate("Feature 1 has been reset, \nfeature 2 has been feature 1"))
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.top, 4)
        }
        // Face to face the features are the planes, which point selection does not pick.
        if !faceToFace {
            TextCheck(text: catalog.translate("Select point"), checked: mode.pointSelection, enabled: true, onChange: actions.setPointSelection)
        }
        if measurement.first != nil {
            OrcaButton(catalog.translate("Restart selection"), onClick: { actions.reset(.all) }, style: .regular, size: .compact)
                .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func faceToFaceActions(_ measurement: CoreModel.Measurement, _ faceToFace: Bool) -> some View {
        let faces = faceToFace && measurement.hitVolumes == 2 &&
            measurement.first?.feature.type == .plane && measurement.second?.feature.type == .plane
        let action = measurement.assembly
        if faces {
            // show_face_face_assembly_common()
            HStack(alignment: .center, spacing: 0) {
                OrcaButton(
                    catalog.translate("Center coincidence"),
                    onClick: { assembly.assemble(.centerCoincidence, []) },
                    style: .confirm,
                    size: .compact,
                    enabled: action.canSetToCenterCoincidence
                )
                OrcaButton(
                    catalog.translate("Parallel"),
                    onClick: { assembly.assemble(.parallel, []) },
                    style: .regular,
                    size: .compact,
                    enabled: action.canSetToParallel
                )
                .padding(.leading, 6)
            }
            .padding(.top, 6)
        }
        Separator()
        if faces {
            // show_face_face_assembly_senior()
            TextCheck(text: catalog.translate("Flip by Face 2"), checked: mode.flipVolume2, enabled: true, onChange: { _ in assembly.flip() })
            if action.hasParallelDistance {
                TextRow(label: catalog.translate("Parallel distance:")) {
                    PositionField(value: action.parallelDistance, onValue: { assembly.assemble(.parallelDistance, [$0]) })
                        .frame(maxWidth: .infinity)
                        .layoutPriority(-1)
                }
            }
            if action.canAroundCenterOfFaces {
                TextRow(label: catalog.translate("Rotate around center:")) {
                    PositionField(value: 0.0, onValue: { degrees in if abs(degrees) > epsilon { assembly.assemble(.aroundCenter, [degrees]) } })
                        .frame(maxWidth: .infinity)
                        .layoutPriority(-1)
                    Text("°")
                        .foregroundStyle(theme.colors.onCanvasPanel)
                        .font(theme.typography.body12)
                        .padding(.leading, 6)
                }
            }
        }
    }

    @ViewBuilder
    private func distances(_ measurement: CoreModel.Measurement, _ faceToFace: Bool, _ units: String, _ scale: Double) -> some View {
        if !faceToFace && measurement.second != nil {
            // show_distance_xyz_ui() of the assembly point to point: the direct distance, and the boxes along the axes.
            let result = measurement.result
            let strict = result.distanceStrict
            let infinite = result.distanceInfinite
            if let strict, infinite == nil || abs(strict.distance - infinite!.distance) > epsilon {
                MeasureRow(label: catalog.translate("Direct distance"), value: formatDouble(strict.distance * scale) + units)
            }
            let distance = distanceOf(measurement).map { Vector3(x: $0.x * scale, y: $0.y * scale, z: $0.z * scale) }
            if let distance, norm(distance) > 0.01 {
                let oneVolume = measurement.hitVolumes == 1
                // add_edit_distance_xyz_box(): a changed box moves the second volume along its axis by the change.
                // As the desktop app, the change is in the label's units, which it moves by in millimetres.
                AxisBox(axis: "X:", color: axisXColor, value: distance.x, enabled: !oneVolume && measurement.canSetXyzDistance) {
                    assembly.assemble(.distance, [$0 - distance.x, 0.0, 0.0])
                }
                AxisBox(axis: "Y:", color: axisYColor, value: distance.y, enabled: !oneVolume && measurement.canSetXyzDistance) {
                    assembly.assemble(.distance, [0.0, $0 - distance.y, 0.0])
                }
                AxisBox(axis: "Z:", color: axisZColor, value: distance.z, enabled: !oneVolume && measurement.sameObject && measurement.canSetXyzDistance) {
                    assembly.assemble(.distance, [0.0, 0.0, $0 - distance.z])
                }
            }
        }
    }

    /// render_input_window_warning()
    @ViewBuilder
    private func warnings(_ measurement: CoreModel.Measurement, _ faceToFace: Bool) -> some View {
        let warnings = {
            var warnings: [String] = []
            if measurement.hitVolumes == 1 { warnings.append(catalog.translate("Warning: please select two different meshes.")) }
            if measurement.wrongFeatureTip {
                warnings.append(catalog.translate(faceToFace ? "Warning: please select Plane's feature." : "Warning: please select Point's or Circle's feature."))
            }
            // not_assembled_warning: of the 3D view's canvas alone (CanvasView3D).
            if measurement.hitVolumes == 2 && !measurement.sameObject && !inAssemblyView {
                warnings.append(
                    catalog.translate("Warning") + ": " +
                        catalog.translate("It is recommended to assemble objects first,\nbecause they are restricted to the bed\nand only parts can be lifted.")
                )
            }
            return warnings
        }()
        if !warnings.isEmpty {
            Separator()
            ForEach(warnings.indices, id: \.self) { index in
                Text(warnings[index])
                    .foregroundStyle(theme.colors.warning)
                    .font(theme.typography.body12)
            }
        }
    }
}

/// A box of the distance along an axis, which the assembly tool lets edit where it can move the volume so.
private struct AxisBox: View {
    let axis: String
    let color: Color
    let value: Double
    let enabled: Bool
    let onValue: (Double) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if !enabled {
            AxisRow(axis: axis, color: color, value: value)
        } else {
            HStack(alignment: .center, spacing: 0) {
                Text(axis)
                    .foregroundStyle(color)
                    .font(theme.typography.body13)
                    .frame(width: axisLabelWidth, alignment: .leading)
                PositionField(value: value, onValue: onValue)
                    .frame(maxWidth: .infinity)
                    .layoutPriority(-1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        }
    }
}
