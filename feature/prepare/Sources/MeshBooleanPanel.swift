// Port of :feature:prepare MeshBooleanPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// What the mesh boolean tool's window does (GLGizmoMeshBoolean).
final class MeshBooleanActions: @unchecked Sendable {
    /// The toolbar's "Mesh Boolean".
    let toggle: () -> Void
    /// "Done".
    let close: () -> Void
    /// A finger on a volume of the copy: its mesh file.
    let pick: (String) -> Void
    let setOperation: (MeshBooleanOperation) -> Void
    /// The "Select" button of the source's row (SelectSource), or of the tool's.
    let selectTool: (Bool) -> Void
    /// The "×" beside a picked volume: the source's, or the tool's.
    let clear: (_ tool: Bool) -> Void
    /// "Delete input" of the operation shown.
    let setDeleteInput: (Bool) -> Void
    /// The button of the operation.
    let apply: () -> Void

    init(
        toggle: @escaping () -> Void,
        close: @escaping () -> Void,
        pick: @escaping (String) -> Void,
        setOperation: @escaping (MeshBooleanOperation) -> Void,
        selectTool: @escaping (Bool) -> Void,
        clear: @escaping (_ tool: Bool) -> Void,
        setDeleteInput: @escaping (Bool) -> Void,
        apply: @escaping () -> Void
    ) {
        self.toggle = toggle
        self.close = close
        self.pick = pick
        self.setOperation = setOperation
        self.selectTool = selectTool
        self.clear = clear
        self.setDeleteInput = setDeleteInput
        self.apply = apply
    }

    static let none = MeshBooleanActions(
        toggle: {}, close: {}, pick: { _ in }, setOperation: { _ in }, selectTool: { _ in }, clear: { _ in }, setDeleteInput: { _ in }, apply: {}
    )
}

/// GLGizmoMeshBoolean::on_render_input_window(): "Union", "Difference" and
/// "Intersection"; the rows of the two volumes ("Part 1" and "Part 2", or
/// "Subtract from" and "Subtract with"), whose "Select" a finger then picks a
/// volume of the copy for, with the picked one's name and "×"; "Delete input"
/// but for the union; and the operation's button, while both are picked.
struct MeshBooleanPanel: View {
    private let mode: MeshBooleanMode
    private let plateObject: PlateObject?
    private let actions: MeshBooleanActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(mode: MeshBooleanMode, plateObject: PlateObject?, actions: MeshBooleanActions) {
        self.mode = mode
        self.plateObject = plateObject
        self.actions = actions
    }

    var body: some View {
        let operations = MeshBooleanOperation.allCases
        let difference = mode.operation == .difference
        PaintingPanelFrame(title: catalog.translate("Mesh Boolean"), done: catalog.translate("Done"), onDone: actions.close) {
            OrcaSegmentedSwitch(
                [catalog.translate("Union"), catalog.translate("Difference"), catalog.translate("Intersection")],
                selectedIndex: operations.firstIndex(of: mode.operation) ?? -1,
                onSelect: { actions.setOperation(operations[$0]) }
            )
            // Modifier.fillMaxWidth() of the switch: its track runs the window's width, the options at its start.
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.colors.separator, in: RoundedRectangle(cornerRadius: 12, style: .circular))
            VolumeRow(
                caption: catalog.translate(difference ? "Subtract from" : "Part 1"),
                selecting: !mode.selectingTool,
                name: mode.source.flatMap { plateObject?.volumeName(at: $0, catalog: catalog) },
                onSelect: { actions.selectTool(false) },
                onClear: { actions.clear(false) }
            )
            VolumeRow(
                caption: catalog.translate(difference ? "Subtract with" : "Part 2"),
                selecting: mode.selectingTool,
                name: mode.tool.flatMap { plateObject?.volumeName(at: $0, catalog: catalog) },
                onSelect: { actions.selectTool(true) },
                onClear: { actions.clear(true) }
            )
            if mode.operation != .union {
                HStack(alignment: .center, spacing: 0) {
                    OrcaCheckBox(checked: mode.deleteInput, onCheckedChange: actions.setDeleteInput)
                    Text(catalog.translate("Delete input"))
                        .foregroundStyle(theme.colors.onCanvasPanel)
                        .font(theme.typography.body13)
                }
            }
            let operation = switch mode.operation {
            case .union: "Union"
            case .difference: "Difference"
            case .intersection: "Intersection"
            }
            OrcaButton(
                catalog.translate(operation),
                onClick: actions.apply,
                size: .compact,
                enabled: mode.source != nil && mode.tool != nil
            )
            .padding(.top, 8)
        }
    }
}

/// A row of the window: its caption, "Select" or "1 selected", and the picked volume's name with "×".
private struct VolumeRow: View {
    let caption: String
    let selecting: Bool
    let name: String?
    let onSelect: () -> Void
    let onClear: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            Text(caption)
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body13)
                .frame(width: captionWidth, alignment: .leading)
            OrcaButton(
                catalog.translate(name != nil ? "1 selected" : "Select"),
                onClick: onSelect,
                style: selecting ? .confirm : .regular,
                size: .compact
            )
            if let name {
                Text(name)
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body13)
                    .lineLimit(1)
                    .padding(.leading, 8)
                    // weight(1f, fill = false): what the row leaves once its buttons have their width.
                    .layoutPriority(-1)
                OrcaIconButton(.imTextSearchClose, contentDescription: catalog.translate("Delete"), onClick: onClear, tint: colors.onCanvasPanel)
            }
        }
        .padding(.top, 8)
    }
}

private let captionWidth: CGFloat = 96
