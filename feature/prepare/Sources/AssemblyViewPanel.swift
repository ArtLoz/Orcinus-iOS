// Port of :feature:prepare AssemblyViewPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderScene
import SwiftUI

/// What the assembly view's controls do (AssembleView).
final class AssemblyViewActions: @unchecked Sendable {
    /// The toolbar's "Assembly View".
    let open: () -> Void
    /// "Return", and the phone's Back.
    let back: () -> Void
    let setExplosionRatio: (Double) -> Void
    /// The menu's "Hide" (false) and "Show" (true) of the selected copies.
    let setVisible: (Bool) -> Void
    /// A filament button (Plater::fill_color()): the selection prints with that filament.
    let fillColor: (Int) -> Void
    /// A gizmo placed the copy at an index of the scene in the assembly.
    let place: (_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) -> Void
    /// "Section View", "Reset direction", and the plane the view put the section at.
    let setSectionPosition: (Double) -> Void
    let resetSectionDirection: () -> Void
    let sectionPlane: (_ normal: Vector3, _ offset: Double) -> Void
    /// "Selection Mode": "Part" (true) or "Object".
    let setPartSelection: (Bool) -> Void
    /// A tap in "Part" mode on the volume drawn as a mesh of the copy at an index of the scene.
    let selectVolume: (_ index: Int, _ key: String) -> Void

    init(
        open: @escaping () -> Void,
        back: @escaping () -> Void,
        setExplosionRatio: @escaping (Double) -> Void,
        setVisible: @escaping (Bool) -> Void,
        fillColor: @escaping (Int) -> Void,
        place: @escaping (_ index: Int, _ assemble: Transform3, _ manipulation: Manipulation) -> Void,
        setSectionPosition: @escaping (Double) -> Void,
        resetSectionDirection: @escaping () -> Void,
        sectionPlane: @escaping (_ normal: Vector3, _ offset: Double) -> Void,
        setPartSelection: @escaping (Bool) -> Void,
        selectVolume: @escaping (_ index: Int, _ key: String) -> Void
    ) {
        self.open = open
        self.back = back
        self.setExplosionRatio = setExplosionRatio
        self.setVisible = setVisible
        self.fillColor = fillColor
        self.place = place
        self.setSectionPosition = setSectionPosition
        self.resetSectionDirection = resetSectionDirection
        self.sectionPlane = sectionPlane
        self.setPartSelection = setPartSelection
        self.selectVolume = selectVolume
    }

    static let none = AssemblyViewActions(
        open: {}, back: {}, setExplosionRatio: { _ in }, setVisible: { _ in }, fillColor: { _ in }, place: { _, _, _ in },
        setSectionPosition: { _ in }, resetSectionDirection: {}, sectionPlane: { _, _ in }, setPartSelection: { _ in }, selectVolume: { _, _ in }
    )
}

/// The assembly view's toolbars: "Return" to the 3D view
/// (GLCanvas3D::_render_return_toolbar()), then the gizmos
/// GLGizmosManager::get_selectable_idxs() offers it: Move, Rotate, Measure,
/// Assemble and Color Painting. Those the app does not have there yet stay
/// disabled.
struct AssemblyViewToolbar: View {
    private let state: PrepareUiState
    private let actions: AssemblyViewActions
    private let onToggleGizmo: (PlateGizmo) -> Void
    private let onToggleMeasure: () -> Void
    private let onToggleAssembly: () -> Void
    private let onTogglePainting: (PaintKind) -> Void

    init(
        state: PrepareUiState,
        actions: AssemblyViewActions,
        onToggleGizmo: @escaping (PlateGizmo) -> Void,
        onToggleMeasure: @escaping () -> Void,
        onToggleAssembly: @escaping () -> Void,
        onTogglePainting: @escaping (PaintKind) -> Void
    ) {
        self.state = state
        self.actions = actions
        self.onToggleGizmo = onToggleGizmo
        self.onToggleMeasure = onToggleMeasure
        self.onToggleAssembly = onToggleAssembly
        self.onTogglePainting = onTogglePainting
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            AssemblyReturnButton(onClick: actions.back)
            OrcaCanvasToolbar {
                gizmo(.toolbarMove, PrepareStrings.gizmoMove, .move)
                gizmo(.toolbarRotate, PrepareStrings.gizmoRotate, .rotate)
                OrcaCanvasTool(
                    .toolbarMeasure,
                    contentDescription: PrepareStrings.gizmoMeasure,
                    onClick: onToggleMeasure,
                    enabled: state.canMeasure,
                    selected: state.measure != nil && state.measure?.assembly == nil
                )
                OrcaCanvasTool(
                    .toolbarAssembly,
                    contentDescription: PrepareStrings.gizmoAssembly,
                    onClick: onToggleAssembly,
                    enabled: state.canAssemble,
                    selected: state.measure?.assembly != nil
                )
                OrcaCanvasTool(
                    .mmuSegmentation,
                    contentDescription: PrepareStrings.gizmoColorPainting,
                    onClick: { onTogglePainting(.color) },
                    enabled: state.canPaint,
                    selected: state.painting?.kind == .color
                )
            }
        }
    }

    private func gizmo(_ icon: OrcaIconName, _ name: String, _ gizmo: PlateGizmo) -> some View {
        OrcaCanvasTool(icon, contentDescription: name, onClick: { onToggleGizmo(gizmo) }, enabled: state.canManipulate, selected: state.gizmo == gizmo)
    }
}

/// GLCanvas3D::_render_paint_toolbar(): a button of every filament of the
/// plate in its colour, with its number and its displayed type split at the
/// first space, which gives the selection that filament (Plater::fill_color()).
/// The row scrolls where the filaments are more than the screen is wide.
struct AssemblyPaintToolbar: View {
    private let state: PrepareUiState
    private let onFill: (Int) -> Void
    @Environment(\.orcaTheme) private var theme

    init(state: PrepareUiState, onFill: @escaping (Int) -> Void) {
        self.state = state
        self.onFill = onFill
    }

    var body: some View {
        if !state.filamentColors.isEmpty {
            // As wide as the buttons, and scrolling once they do not fit, as Compose's horizontalScroll().
            ViewThatFits(in: .horizontal) {
                buttons
                ScrollView(.horizontal, showsIndicators: false) {
                    buttons
                }
            }
            .orcaSurface(theme.colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
        }
    }

    private var buttons: some View {
        HStack(spacing: 4) {
            ForEach(state.filamentColors.indices, id: \.self) { index in
                let color = state.filamentColors[index]
                let type = state.filamentDisplayTypes.getOrNull(index) ?? ""
                let space = type.indexOf(" ")
                let first = space >= 0 ? type.substring(0, space) : type
                let second = space >= 0 ? type.substring(space + 1) : ""
                // The text is white over a filament darker than a grey of 80.
                let gray = 0.299 * color.red * 255 + 0.587 * color.green * 255 + 0.114 * color.blue * 255
                let ink = gray < 80 ? Color.white : Color.black
                Button { onFill(index + 1) } label: {
                    VStack(alignment: .center, spacing: 0) {
                        Text(String(index + 1))
                            .foregroundStyle(ink)
                            // body12 in bold, Head12.
                            .font(theme.typography.head12)
                        Text(first)
                            .foregroundStyle(ink)
                            .font(theme.typography.body10)
                            .orcaFirstLine(alignment: .center)
                        if !second.isEmpty {
                            Text(second)
                                .foregroundStyle(ink)
                                .font(theme.typography.body10)
                                .orcaFirstLine(alignment: .center)
                        }
                    }
                    .frame(width: 64, height: 48)
                    .background(Color(.sRGB, red: Double(color.red), green: Double(color.green), blue: Double(color.blue), opacity: Double(color.alpha)))
                    .clipShape(theme.shapes.control)
                }
                .buttonStyle(.clickable(in: theme.shapes.control))
            }
        }
        .padding(4)
    }
}

/// _render_return_toolbar(): "Return" after its arrow, a pill in the toolbar's colours.
private struct AssemblyReturnButton: View {
    let onClick: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                OrcaIcon.image(.assembleReturn)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 10, height: 20)
                    .foregroundStyle(colors.onCanvasPanel)
                    .accessibilityHidden(true)
                Color.clear.frame(width: 6, height: 0)
                Text(catalog.translate("Return"))
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body14)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .orcaSurface(colors.canvasPanel, in: Capsule(style: .circular), elevation: 2)
        }
        .buttonStyle(.clickable(in: Capsule(style: .circular)))
    }
}

/// GLCanvas3D::_render_assemble_control() and _render_assemble_info() at the
/// bottom of the assembly view: "Explosion Ratio", which spreads the volumes as
/// the slider moves, and while something is selected, the volume and the size
/// of the selection's box ([selection]), in millimetres as they are.
///
/// Compose's `modifier` goes: the caller places the panel with SwiftUI's
/// modifiers. The panel is as wide as it is offered, a phone's width at most.
struct AssemblyViewPanel: View {
    private let mode: AssemblyViewMode
    private let selection: Vector3?
    private let actions: AssemblyViewActions
    /// The colour painting tool is open, which _render_assemble_control() gives way to.
    private let painting: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(mode: AssemblyViewMode, selection: Vector3?, actions: AssemblyViewActions, painting: Bool = false) {
        self.mode = mode
        self.selection = selection
        self.actions = actions
        self.painting = painting
    }

    var body: some View {
        if !(painting && selection == nil) {
            OrcaGizmoPanel {
                VStack(alignment: .leading, spacing: 0) {
                    if !painting {
                        controls
                    }
                    if let selection {
                        Text(catalog.translate("Assembly Info"))
                            .foregroundStyle(theme.colors.onCanvasPanel)
                            .font(theme.typography.head14)
                            .padding(.top, painting ? 0 : 8)
                            .padding(.bottom, 4)
                        AssemblyInfoRow(caption: catalog.translate("Volume:"), value: formatFixed(selection.x * selection.y * selection.z, 2))
                        AssemblyInfoRow(
                            caption: catalog.translate("Size:"),
                            value: formatFixed(selection.x, 2) + " x " + formatFixed(selection.y, 2) + " x " + formatFixed(selection.z, 2)
                        )
                    }
                }
                // Modifier.widthIn(max = ASSEMBLY_PANEL_WIDTH).fillMaxWidth() of the panel: the content
                // fills the width offered, which ASSEMBLY_PANEL_WIDTH bounds within the panel's padding.
                .frame(idealWidth: assemblyPanelWidth - 2 * gizmoPanelPadding, maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        let colors = theme.colors
        // "Section View", which gives way to "Reset direction" once the volumes are clipped.
        HStack(alignment: .center, spacing: 0) {
            if mode.sectionPosition == 0.0 {
                Text(catalog.translate("Section View"))
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body12)
                    .padding(.trailing, 8)
            } else {
                OrcaButton(catalog.translate("Reset direction"), onClick: actions.resetSectionDirection, style: .regular, size: .compact)
                    .padding(.trailing, 8)
            }
            Slider(value: Binding(get: { Float(mode.sectionPosition) }, set: { actions.setSectionPosition(Double($0)) }), in: 0...1)
                // Modifier.weight(1f): the width the row leaves once its other children
                // have theirs, as Compose measures a weighted child last, and at least
                // the 48 points of Material's minimum interactive size.
                .frame(minWidth: theme.dimensions.minimumTouchTarget, maxWidth: .infinity)
                .layoutPriority(-1)
            Text(formatFixed(mode.sectionPosition, 2))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.leading, 8)
        }
        PaintingSlider(
            label: catalog.translate("Explosion Ratio"),
            value: Float(mode.explosionRatio),
            range: 1...3,
            text: formatFixed(mode.explosionRatio, 2),
            onChange: { actions.setExplosionRatio(Double($0)) }
        )
        // "Selection Mode": Object or Part.
        HStack(alignment: .center, spacing: 0) {
            Text(catalog.translate("Selection Mode") + ":")
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.trailing, 8)
            let objectLabel = catalog.translate("Object")
            let partLabel = catalog.translate("Part")
            OrcaComboBox(
                items: [false, true],
                selected: mode.partSelection,
                label: { part in part ? partLabel : objectLabel },
                onSelect: actions.setPartSelection
            )
            .frame(width: selectionModeWidth)
        }
    }
}

/// The combo's width, as wide as "Object" two and a half times with its arrow (item_width).
private let selectionModeWidth: CGFloat = 140

private struct AssemblyInfoRow: View {
    let caption: String
    let value: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(caption)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(width: assemblyCaptionWidth, alignment: .leading)
            Text(value)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
        }
    }
}

/// MenuFactory::assemble_object_menu() for the copy at [index], held at
/// [position]: "Hide" or "Show" of the selection, "Delete", and its filament
/// (append_menu_item_change_extruder()).
///
/// Its items, which the screen opens where the finger held the copy, with
/// orcaContextMenu(expanded:position:onDismissRequest:) on the 3D view: the
/// position and the dismissal are the menu's there, and iOS closes the menu
/// itself once an item is chosen. No items while the copy or the assembly
/// view is gone.
struct AssemblyObjectMenu: OrcaMenuComponent {
    private let state: PrepareUiState
    private let index: Int
    private let onDelete: (Int) -> Void
    private let onSetFilament: (_ index: Int, _ filament: Int) -> Void
    private let actions: AssemblyViewActions
    private let catalog: OrcaCatalog

    init(
        state: PrepareUiState,
        index: Int,
        onDelete: @escaping (Int) -> Void,
        onSetFilament: @escaping (_ index: Int, _ filament: Int) -> Void,
        actions: AssemblyViewActions,
        catalog: OrcaCatalog
    ) {
        self.state = state
        self.index = index
        self.onDelete = onDelete
        self.onSetFilament = onSetFilament
        self.actions = actions
        self.catalog = catalog
    }

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        let copy = state.sceneCopies.getOrNull(index)
        let mode = state.assemblyView
        if let copy, let mode {
            // append_menu_item_set_visible(): "Hide" while a selected volume shows.
            let shown = state.selectedObjects.compactMap { state.sceneCopies.getOrNull($0)?.id }.contains { !mode.hidden.contains($0) }
            OrcaMenuItem(catalog.translate(shown ? "Hide" : "Show"), onClick: { actions.setVisible(!shown) })
            // append_menu_item_delete(): Plater::can_delete().
            OrcaMenuItem(catalog.translate("Delete"), onClick: { onDelete(index) }, enabled: state.canEditPlate)
            OrcaMenuSeparator()
            ChangeExtruderItem(
                filaments: zip(state.filamentNames, state.filamentColors).map { name, color in
                    (name, Color(.sRGB, red: Double(color.red), green: Double(color.green), blue: Double(color.blue), opacity: Double(color.alpha)))
                },
                current: copy.plateObject.extruderNumber,
                enabled: state.canEditPlate,
                onPick: { filament in onSetFilament(index, filament) },
                catalog: catalog
            )
        }
    }
}

/// append_menu_item_change_extruder() for one selected object: "Change
/// filament" with "Default" and every filament of the plate, the object's own
/// marked "(current)" and disabled. Nothing while the plate has one filament.
private struct ChangeExtruderItem: OrcaMenuComponent {
    let filaments: [(name: String, color: Color)]
    let current: Int
    let enabled: Bool
    let onPick: (Int) -> Void
    let catalog: OrcaCatalog

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        if filaments.count > 1 {
            OrcaSubmenu(catalog.translate("Change filament"), enabled: enabled) {
                for filament in 0...filaments.count {
                    let active = filament == current
                    // The icon of "Default" is the first filament's.
                    let (name, color) = filaments[max(filament - 1, 0)]
                    let text = filament == 0 ? catalog.translate("Default") : name
                    OrcaMenuItem(
                        active ? text + " (" + catalog.translate("current") + ")" : text,
                        onClick: { onPick(filament) },
                        enabled: enabled && !active,
                        leading: .filamentSlot(max(filament, 1), color)
                    )
                }
            }
        }
    }
}

/// The bottom panel of the assembly view is a phone's width at most.
private let assemblyPanelWidth: CGFloat = 420

/// OrcaGizmoPanel's padding on either side, which the panel's width takes in.
private let gizmoPanelPadding: CGFloat = 12

/// _render_assemble_info()'s caption column: "Total Volume:" and three spaces.
private let assemblyCaptionWidth: CGFloat = 72
