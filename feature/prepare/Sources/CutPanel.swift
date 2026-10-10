// Port of :feature:prepare CutPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderScene
import SwiftUI

/// What the cut gizmo does while it is open (GLGizmoCut3D).
final class CutActions: @unchecked Sendable {
    /// The toolbar's Cut: the gizmo opens on the selected copy, or closes.
    let toggle: () -> Void
    /// A grabber of the 3D view moved or turned the plane; finished once the finger let go.
    let setPlane: (Transform3, Bool) -> Void
    /// A tap on the plane outside the section turns it over.
    let flip: () -> Void
    /// "Cut position": the height of the plane's centre.
    let setPosition: (Double) -> Void
    /// "Reset cutting plane".
    let resetPlane: () -> Void
    let setKeep: (_ upper: Bool, _ keep: Bool) -> Void
    let setPlaceOnCut: (_ upper: Bool, _ place: Bool) -> Void
    let setFlip: (_ upper: Bool, _ flip: Bool) -> Void
    let setCutToParts: (Bool) -> Void
    /// "Perform cut", the connectors' volumes named after the translated "Connector".
    let perform: (_ connectorName: String) -> Void
    let cancel: () -> Void
    let connectors: CutConnectorActions
    /// "Mode"
    let setKind: (CutKind) -> Void
    /// The groove's inputs; finished once a slider is let go.
    let setGroove: (_ finished: Bool, _ change: (CutGroove) -> CutGroove) -> Void
    /// The resets of the groove's inputs, from the current and the initial grooves.
    let resetGroove: ((CutGroove, CutGroove) -> CutGroove) -> Void
    /// The 3D view's millimetres per desktop pixel, which the grooves take their first size from.
    let pixelSize: (Double) -> Void
    /// A long press on the object: the piece under the finger goes to the other part.
    let selectPart: (_ origin: Vector3, _ direction: Vector3) -> Void
    /// "Draw cut line" on or off, and the line a finger draws while it is on.
    let drawLine: (Bool) -> Void
    let line: (CutLineEvent) -> Void
    /// "Reset" of the planar cut: the plane reset and the connectors removed, in one step of Undo.
    let reset: () -> Void
    /// GLGizmoCut3D::shift_cut() of the Up and Down keys: the plane moves along its normal, in millimetres.
    let shift: (Double) -> Void

    init(
        toggle: @escaping () -> Void,
        setPlane: @escaping (Transform3, Bool) -> Void,
        flip: @escaping () -> Void,
        setPosition: @escaping (Double) -> Void,
        resetPlane: @escaping () -> Void,
        setKeep: @escaping (_ upper: Bool, _ keep: Bool) -> Void,
        setPlaceOnCut: @escaping (_ upper: Bool, _ place: Bool) -> Void,
        setFlip: @escaping (_ upper: Bool, _ flip: Bool) -> Void,
        setCutToParts: @escaping (Bool) -> Void,
        perform: @escaping (_ connectorName: String) -> Void,
        cancel: @escaping () -> Void,
        connectors: CutConnectorActions = CutConnectorActions.none,
        setKind: @escaping (CutKind) -> Void = { _ in },
        setGroove: @escaping (_ finished: Bool, _ change: (CutGroove) -> CutGroove) -> Void = { _, _ in },
        resetGroove: @escaping ((CutGroove, CutGroove) -> CutGroove) -> Void = { _ in },
        pixelSize: @escaping (Double) -> Void = { _ in },
        selectPart: @escaping (_ origin: Vector3, _ direction: Vector3) -> Void = { _, _ in },
        drawLine: @escaping (Bool) -> Void = { _ in },
        line: @escaping (CutLineEvent) -> Void = { _ in },
        reset: @escaping () -> Void = {},
        shift: @escaping (Double) -> Void = { _ in }
    ) {
        self.toggle = toggle
        self.setPlane = setPlane
        self.flip = flip
        self.setPosition = setPosition
        self.resetPlane = resetPlane
        self.setKeep = setKeep
        self.setPlaceOnCut = setPlaceOnCut
        self.setFlip = setFlip
        self.setCutToParts = setCutToParts
        self.perform = perform
        self.cancel = cancel
        self.connectors = connectors
        self.setKind = setKind
        self.setGroove = setGroove
        self.resetGroove = resetGroove
        self.pixelSize = pixelSize
        self.selectPart = selectPart
        self.drawLine = drawLine
        self.line = line
        self.reset = reset
        self.shift = shift
    }

    static let none = CutActions(
        toggle: {}, setPlane: { _, _ in }, flip: {}, setPosition: { _ in }, resetPlane: {}, setKeep: { _, _ in },
        setPlaceOnCut: { _, _ in }, setFlip: { _, _ in }, setCutToParts: { _ in }, perform: { _ in }, cancel: {}
    )
}

/// What the connectors' window of the cut gizmo does (render_connectors_input_window()).
final class CutConnectorActions: @unchecked Sendable {
    /// "Add connectors" or "Edit connectors".
    let edit: () -> Void
    let confirm: () -> Void
    let cancel: () -> Void
    /// "Remove connectors"
    let removeAll: () -> Void
    let flipPlane: () -> Void
    /// A finger on the section or on a connector in the 3D view.
    let event: (CutConnectorEvent) -> Void
    /// Ctrl+A and Delete of the desktop, as buttons.
    let selectAll: () -> Void
    let deleteSelected: () -> Void
    let setSettings: ((CutConnectorSettings) -> CutConnectorSettings) -> Void
    /// "Space" and "Bulge" of the snaps.
    let setSnap: (_ space: Double, _ bulge: Double) -> Void
    /// A slider let go.
    let settingsDone: () -> Void
    /// "Rotation", in radians, which takes the snapshot "Edited: Rotation" as its slider begins to change, and its reset.
    let setAngle: (Double) -> Void
    let resetAngle: () -> Void

    init(
        edit: @escaping () -> Void,
        confirm: @escaping () -> Void,
        cancel: @escaping () -> Void,
        removeAll: @escaping () -> Void,
        flipPlane: @escaping () -> Void,
        event: @escaping (CutConnectorEvent) -> Void,
        selectAll: @escaping () -> Void,
        deleteSelected: @escaping () -> Void,
        setSettings: @escaping ((CutConnectorSettings) -> CutConnectorSettings) -> Void,
        setSnap: @escaping (_ space: Double, _ bulge: Double) -> Void,
        settingsDone: @escaping () -> Void = {},
        setAngle: @escaping (Double) -> Void = { _ in },
        resetAngle: @escaping () -> Void = {}
    ) {
        self.edit = edit
        self.confirm = confirm
        self.cancel = cancel
        self.removeAll = removeAll
        self.flipPlane = flipPlane
        self.event = event
        self.selectAll = selectAll
        self.deleteSelected = deleteSelected
        self.setSettings = setSettings
        self.setSnap = setSnap
        self.settingsDone = settingsDone
        self.setAngle = setAngle
        self.resetAngle = resetAngle
    }

    static let none = CutConnectorActions(
        edit: {}, confirm: {}, cancel: {}, removeAll: {}, flipPlane: {}, event: { _ in }, selectAll: {}, deleteSelected: {},
        setSettings: { _ in }, setSnap: { _, _ in }
    )
}

/// GLGizmoCut3D::render_cut_plane_input_window() for the planar cut: the build
/// volume the plane cuts, the cut position with the plane's reset, "After
/// cut" for the upper and the lower part with their colours on the model, "Cut
/// to parts", then "Reset" and "Perform cut", and the warnings of
/// render_input_window_warning(). "Cancel" closes the gizmo from its title.
///
/// The combo boxes open iOS's menus; the sliders are iOS's, in the accent colour.
struct CutPanel: View {
    private let mode: CutMode
    private let actions: CutActions
    private let imperial: Bool
    private let plateSize: Double
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(mode: CutMode, actions: CutActions, imperial: Bool, plateSize: Double = 350.0) {
        self.mode = mode
        self.actions = actions
        self.imperial = imperial
        self.plateSize = plateSize
    }

    var body: some View {
        if mode.editingConnectors {
            CutConnectorsPanel(mode: mode, actions: actions.connectors)
        } else {
            planarWindow
        }
    }

    private var planarWindow: some View {
        let colors = theme.colors
        let hasConnectors = !mode.connectors.isEmpty
        let dovetail = mode.kind == .dovetail
        let connectorName = catalog.translate("Connector")
        return PaintingPanelFrame(title: catalog.translate("Cut"), done: catalog.translate("Cancel"), onDone: actions.cancel) {
            // render_cut_mode_combo(), which connectors keep on the planar cut.
            CutCombo(
                label: catalog.translate("Mode"),
                items: [(CutKind.planar, catalog.translate("Planar")), (CutKind.dovetail, catalog.translate("Dovetail"))],
                selected: mode.kind,
                enabled: !hasConnectors,
                onSelect: actions.setKind
            )
            planeLines
            HorizontalDivider()
            if dovetail {
                CutGrooveInputs(mode: mode, actions: actions, plateSize: plateSize)
            } else {
                OrcaButton(
                    catalog.translate(hasConnectors ? "Edit connectors" : "Add connectors"),
                    onClick: actions.connectors.edit,
                    size: .compact,
                    enabled: mode.canEditConnectors
                )
            }
            HorizontalDivider()
            Text(catalog.translate("After cut") + ": ")
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
            CutPartLine(
                label: catalog.translate("Upper part"),
                marker: upperPartColor,
                keep: mode.keepUpper,
                placeOnCut: mode.placeOnCutUpper,
                flip: mode.flipUpper,
                keepAsParts: mode.keepAsParts,
                hasConnectors: hasConnectors,
                onKeep: { actions.setKeep(true, $0) },
                onPlaceOnCut: { actions.setPlaceOnCut(true, $0) },
                onFlip: { actions.setFlip(true, $0) }
            )
            CutPartLine(
                label: catalog.translate("Lower part"),
                marker: lowerPartColor,
                keep: mode.keepLower,
                placeOnCut: mode.placeOnCutLower,
                flip: mode.flipLower,
                keepAsParts: mode.keepAsParts,
                hasConnectors: hasConnectors,
                onKeep: { actions.setKeep(false, $0) },
                onPlaceOnCut: { actions.setPlaceOnCut(false, $0) },
                onFlip: { actions.setFlip(false, $0) }
            )
            CutCheck(
                text: catalog.translate("Cut to parts"),
                checked: mode.keepAsParts,
                enabled: !hasConnectors && !dovetail && mode.parts == nil,
                onChange: actions.setCutToParts
            )
            HorizontalDivider()
            HStack(alignment: .center, spacing: 8) {
                // "Reset cutting plane and remove connectors", of the planar cut.
                if !dovetail {
                    OrcaButton(catalog.translate("Reset"), onClick: actions.reset, size: .compact, enabled: !mode.planeAtStart || hasConnectors)
                }
                Spacer(minLength: 0)
                OrcaButton(
                    catalog.translate("Perform cut"),
                    onClick: { actions.perform(connectorName) },
                    style: .confirm,
                    size: .compact,
                    enabled: mode.canPerform
                )
            }
            CutWarnings(mode: mode)
        }
    }

    /// render_build_size() and "Cut position" with "Draw cut line".
    @ViewBuilder
    private var planeLines: some View {
        let colors = theme.colors
        // render_build_size(), in inches with imperial units; its sliders stay in millimetres, as they do in OrcaSlicer.
        let koef = displayKoef(imperial)
        let size = mode.buildVolume.map { Vector3(x: $0.x * koef, y: $0.y * koef, z: $0.z * koef) }
        HStack(alignment: .center, spacing: 0) {
            Text(catalog.translate("Build Volume"))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                // Modifier.weight(1f): what the row leaves, as Compose measures a weighted child last.
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            Text(
                size.map {
                    localeFixed($0.x, 2, locale) + " x " + localeFixed($0.y, 2, locale) + " x " + localeFixed($0.z, 2, locale) + " " +
                        catalog.translate(imperial ? "in" : "mm")
                } ?? ""
            )
            .foregroundStyle(colors.onCanvasPanel)
            .font(theme.typography.body12)
        }
        .padding(.vertical, 4)
        // "Cut position" with the Z of the plane's centre and "Reset cutting plane".
        HStack(alignment: .center, spacing: 0) {
            Text(catalog.translate("Cut position"))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            Text("Z:")
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.trailing, 4)
            if let plane = mode.plane {
                // render_move_center_input()
                PositionField(value: CutPlanes.center(plane).z * displayKoef(imperial), onValue: { actions.setPosition($0 * inputKoef(imperial)) })
                    .frame(width: PositionFieldWidth)
            }
            OrcaIconButton(
                .toolbarReset,
                contentDescription: catalog.translate("Reset cutting plane"),
                onClick: actions.resetPlane,
                enabled: !mode.planeAtStart,
                tint: colors.onCanvasPanel
            )
        }
        // The desktop draws the cut line with Shift and a drag (m_shortcuts_cut);
        // here the button makes the next drag of a finger draw it.
        OrcaButton(
            catalog.translate("Draw cut line"),
            onClick: { actions.drawLine(!mode.drawingLine) },
            style: mode.drawingLine ? .confirm : .regular,
            size: .compact
        )
    }
}

/// render_input_window_warning()
private struct CutWarnings: View {
    let mode: CutMode
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let described = mode.described
        let warnings = {
            var warnings: [String] = []
            if !mode.invalidConnectors.isEmpty, let described {
                var text = catalog.translate("Warning") + ": " + catalog.translate("Invalid connectors detected") + ":"
                if described.outsideCutContour > 0 {
                    text += "\n - " + catalog.format(
                        OrcaText(
                            msgid: "%1$d connector is out of cut contour",
                            args: [String(described.outsideCutContour)],
                            msgidPlural: "%1$d connectors are out of cut contour",
                            count: Int64(described.outsideCutContour)
                        )
                    )
                }
                if described.outsideBoundingBox > 0 {
                    text += "\n - " + catalog.format(
                        OrcaText(
                            msgid: "%1$d connector is out of object",
                            args: [String(described.outsideBoundingBox)],
                            msgidPlural: "%1$d connectors are out of object",
                            count: Int64(described.outsideBoundingBox)
                        )
                    )
                }
                if described.overlap { text += "\n - " + catalog.translate("Some connectors are overlapped") }
                warnings.append(text)
            }
            if !mode.keepUpper && !mode.keepLower {
                warnings.append(catalog.translate("Warning") + ": " + catalog.translate("Select at least one object to keep after cutting."))
            }
            if described?.validContour == false {
                warnings.append(catalog.translate("Warning") + ": " + catalog.translate("Cut plane is placed out of object"))
            } else if mode.kind == .dovetail && mode.describedPlane == mode.plane && mode.describedGroove == mode.groove && described?.validGroove == false {
                warnings.append(catalog.translate("Warning") + ": " + catalog.translate("Cut plane with groove is invalid"))
            }
            return warnings
        }()
        ForEach(warnings.indices, id: \.self) { index in
            Text(warnings[index])
                .foregroundStyle(theme.colors.warning)
                .font(theme.typography.body12)
                .padding(.top, 4)
        }
    }
}

/// render_connectors_input_window(): "Connectors" with "Remove connectors" and
/// "Flip cut plane", the type, style and shape, the depth and the size with
/// their tolerances, the rotation, the snaps' bulge and space, then "Confirm
/// connectors" and "Cancel". A touch on the section places a connector; the
/// keyboard's Ctrl+A and Delete are buttons here.
private struct CutConnectorsPanel: View {
    let mode: CutMode
    let actions: CutConnectorActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let settings = mode.connectorSettings
        // render_slider_two_input(): up to a ninth of the bounding box's sides together.
        let meanSize = mode.boundsMin.map { min in
            let max = mode.boundsMax ?? min
            return ((max.x - min.x) + (max.y - min.y) + (max.z - min.z)) / 9.0
        } ?? 10.0
        let mm = catalog.translate("mm")
        PaintingPanelFrame(title: catalog.translate("Connectors"), done: catalog.translate("Confirm connectors"), onDone: actions.confirm) {
            HStack(alignment: .center, spacing: 8) {
                OrcaIconButton(
                    .toolbarReset,
                    contentDescription: catalog.translate("Remove connectors"),
                    onClick: actions.removeAll,
                    enabled: !mode.connectors.isEmpty,
                    tint: colors.onCanvasPanel
                )
                OrcaButton(catalog.translate("Flip cut plane"), onClick: actions.flipPlane, size: .compact, enabled: !mode.connectors.isEmpty)
            }
            Text(catalog.translate("Type"))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
            PaintingChoices(
                items: [
                    (first: CutConnectorType?.some(.plug), second: catalog.translate("Plug")),
                    (first: CutConnectorType?.some(.dowel), second: catalog.translate("Dowel")),
                    (first: CutConnectorType?.some(.snap), second: catalog.translate("Snap")),
                ],
                selected: settings.type,
                onSelect: { type in setSettings { $0.type = type } }
            )
            CutCombo(
                label: catalog.translate("Style"),
                items: [(CutConnectorStyle.prism, catalog.translate("Prism")), (CutConnectorStyle.frustum, catalog.translate("Frustum"))],
                selected: settings.style,
                enabled: settings.type == .plug,
                onSelect: { style in setSettings { $0.style = style } }
            )
            CutCombo(
                label: catalog.translate("Shape"),
                items: [
                    (CutConnectorShape.triangle, catalog.translate("Triangle")),
                    (CutConnectorShape.square, catalog.translate("Square")),
                    (CutConnectorShape.hexagon, catalog.translate("Hexagon")),
                    (CutConnectorShape.circle, catalog.translate("Circle")),
                ],
                selected: settings.shape,
                enabled: settings.type != .snap,
                onSelect: { shape in setSettings { $0.shape = shape } }
            )
            let depthMin = settings.type == .snap ? (settings.size ?? 1.0) : 1.0
            // render_slider_two_input() of the depth and the size takes no snapshot.
            CutSlider(label: catalog.translate("Depth"), value: settings.depth, min: depthMin, max: meanSize, unit: mm, onChange: { value in
                setSettings { $0.depth = value }
            })
            CutSlider(label: catalog.translate("Tolerance"), value: settings.depthTolerance, min: 0.0, max: 0.5 * meanSize, unit: mm, onChange: { value in
                setSettings { $0.depthTolerance = value }
            })
            CutSlider(label: catalog.translate("Size"), value: settings.size, min: 1.0, max: meanSize, unit: mm, onChange: { value in
                setSettings { $0.size = value }
            })
            CutSlider(label: catalog.translate("Tolerance"), value: settings.sizeTolerance, min: 0.0, max: 0.5 * meanSize, unit: mm, onChange: { value in
                setSettings { $0.sizeTolerance = value }
            })
            // render_angle_input(): 0 to 180 degrees, with its reset.
            CutResettable(enabled: settings.angle != 0.0, onReset: actions.resetAngle) {
                CutSlider(
                    label: catalog.translate("Rotation"),
                    value: settings.angle.map { $0 * (180 / Double.pi) },
                    min: 0.0,
                    max: 180.0,
                    unit: "°",
                    decimals: 0,
                    onFinished: actions.settingsDone,
                    onChange: { value in actions.setAngle(value * (Double.pi / 180)) }
                )
            }
            if settings.type == .snap {
                // render_snap_specific_input(): percentages of the radius, each with its reset to the gizmo's first proportion.
                CutResettable(enabled: abs(mode.snapBulge - CutMode.snapBulge) > snapEpsilon, onReset: { actions.setSnap(mode.snapSpace, CutMode.snapBulge) }) {
                    CutSlider(label: catalog.translate("Bulge"), value: mode.snapBulge * 100.0, min: 5.0, max: 100.0 * mode.snapSpace, unit: "%", decimals: 0, onChange: { value in
                        actions.setSnap(mode.snapSpace, value / 100.0)
                    })
                }
                CutResettable(enabled: abs(mode.snapSpace - CutMode.snapSpace) > snapEpsilon, onReset: { actions.setSnap(CutMode.snapSpace, mode.snapBulge) }) {
                    CutSlider(label: catalog.translate("Space"), value: mode.snapSpace * 100.0, min: 10.0, max: 50.0, unit: "%", decimals: 0, onChange: { value in
                        actions.setSnap(value / 100.0, mode.snapBulge)
                    })
                }
            }
            HorizontalDivider()
            HStack(alignment: .center, spacing: 8) {
                OrcaButton(catalog.translate("Select all connectors"), onClick: actions.selectAll, size: .compact, enabled: !mode.connectors.isEmpty)
                OrcaButton(catalog.translate("Remove connector"), onClick: actions.deleteSelected, size: .compact, enabled: !mode.selectedConnectors.isEmpty)
            }
            HStack(alignment: .top, spacing: 0) {
                Spacer(minLength: 0)
                OrcaButton(catalog.translate("Cancel"), onClick: actions.cancel, size: .compact)
            }
            CutWarnings(mode: mode)
        }
    }

    /// actions.setSettings { it.copy(...) }: the connector's settings with `change` made.
    private func setSettings(_ change: @escaping (inout CutConnectorSettings) -> Void) {
        actions.setSettings {
            var settings = $0
            change(&settings)
            return settings
        }
    }
}

/// The dovetail cut's inputs of render_cut_plane_input_window(): "Groove" with
/// its depth and width and their tolerances, the flap and groove angles, then
/// "Multiple" with the count, the gap between the grooves and their spacing,
/// each with its reset.
private struct CutGrooveInputs: View {
    let mode: CutMode
    let actions: CutActions
    let plateSize: Double
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        let colors = theme.colors
        let groove = mode.groove
        let initial = mode.grooveInit
        let meanSize = mode.boundsMin.map { min in
            let max = mode.boundsMax ?? min
            return ((max.x - min.x) + (max.y - min.y) + (max.z - min.z)) / 9.0
        } ?? 10.0
        let mm = catalog.translate("mm")
        let finished = { actions.setGroove(true) { $0 } }
        Text(catalog.translate("Groove") + ": ")
            .foregroundStyle(orangeLight)
            .font(theme.typography.body12)
        // render_groove_two_float_input(): the tolerance up to 30 % of the value, 1.5 mm at most.
        CutResettable(enabled: !(groove.depth == initial.depth && groove.depthTolerance == 0.1), onReset: {
            resetGroove { current, first in
                current.depth = first.depth
                current.depthTolerance = 0.1
            }
        }) {
            CutSlider(label: catalog.translate("Depth"), value: groove.depth, min: 1.0, max: meanSize, unit: mm, onFinished: finished, onChange: { value in
                setGroove { $0.depth = value }
            })
        }
        CutSlider(
            label: catalog.translate("Tolerance"),
            value: groove.depthTolerance,
            min: 0.0,
            max: Swift.min(Swift.min(0.3 * groove.depth, 1.5), 0.5 * meanSize),
            unit: mm,
            onFinished: finished,
            onChange: { value in setGroove { $0.depthTolerance = value } }
        )
        CutResettable(enabled: !(groove.width == initial.width && groove.widthTolerance == 0.1), onReset: {
            resetGroove { current, first in
                current.width = first.width
                current.widthTolerance = 0.1
            }
        }) {
            CutSlider(label: catalog.translate("Width"), value: groove.width, min: 1.0, max: meanSize, unit: mm, onFinished: finished, onChange: { value in
                setGroove { $0.width = value }
            })
        }
        CutSlider(
            label: catalog.translate("Tolerance"),
            value: groove.widthTolerance,
            min: 0.0,
            max: Swift.min(Swift.min(0.3 * groove.width, 1.5), 0.5 * meanSize),
            unit: mm,
            onFinished: finished,
            onChange: { value in setGroove { $0.widthTolerance = value } }
        )
        // render_groove_angle_input()
        CutResettable(enabled: groove.flapsAngle != initial.flapsAngle, onReset: { resetGroove { current, first in current.flapsAngle = first.flapsAngle } }) {
            CutSlider(
                label: catalog.translate("Flap Angle"),
                value: groove.flapsAngle * (180 / Double.pi),
                min: 30.0,
                max: 120.0,
                unit: "°",
                decimals: 0,
                onFinished: finished,
                onChange: { value in setGroove { $0.flapsAngle = value * (Double.pi / 180) } }
            )
        }
        CutResettable(enabled: groove.angle != initial.angle, onReset: { resetGroove { current, first in current.angle = first.angle } }) {
            CutSlider(
                label: catalog.translate("Groove Angle"),
                value: groove.angle * (180 / Double.pi),
                min: 0.0,
                max: 15.0,
                unit: "°",
                decimals: 0,
                onFinished: finished,
                onChange: { value in setGroove { $0.angle = value * (Double.pi / 180) } }
            )
        }
        Text(catalog.translate("Multiple") + ": ")
            .foregroundStyle(orangeLight)
            .font(theme.typography.body12)
            .padding(.top, 4)
        // render_groove_int_input(): 1 to 100, a step of one.
        HStack(alignment: .center, spacing: 8) {
            Text(catalog.translate("Count"))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            OrcaButton("−", onClick: { actions.setGroove(true) { var changed = $0; changed.count -= 1; return changed } }, size: .compact, enabled: groove.count > 1)
            Text(String(groove.count))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
            OrcaButton("+", onClick: { actions.setGroove(true) { var changed = $0; changed.count += 1; return changed } }, size: .compact, enabled: groove.count < 100)
            OrcaIconButton(
                .toolbarReset,
                contentDescription: catalog.translate("Reset"),
                onClick: { resetGroove { current, first in current.count = first.count } },
                enabled: groove.count != initial.count,
                tint: colors.onCanvasPanel
            )
        }
        // render_groove_float_input(): up to the plate over the gaps between the grooves.
        let gapMax = plateSize / Double(Swift.max(groove.count - 1, 1))
        CutResettable(enabled: groove.count != 1 && groove.gap != initial.gap, onReset: { resetGroove { current, first in current.gap = first.gap } }) {
            CutSlider(
                label: catalog.translate("Gap"),
                value: groove.gap,
                min: 1.0,
                max: gapMax,
                unit: mm,
                enabled: groove.count != 1,
                onFinished: finished,
                onChange: { value in setGroove { $0.gap = value } }
            )
        }
        HStack(alignment: .top, spacing: 0) {
            Text(catalog.translate("Spacing"))
                .foregroundStyle(colors.textDimmed)
                .font(theme.typography.body12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            Text(localeFixed(groove.gap + groove.outerWidth(mode.radius), 2, locale) + mm)
                .foregroundStyle(colors.textDimmed)
                .font(theme.typography.body12)
        }
    }

    /// actions.setGroove(false) { it.copy(...) }: a slider's change of the grooves, not finished.
    private func setGroove(_ change: @escaping (inout CutGroove) -> Void) {
        actions.setGroove(false) {
            var groove = $0
            change(&groove)
            return groove
        }
    }

    /// actions.resetGroove { current, first -> current.copy(...) }
    private func resetGroove(_ change: @escaping (_ current: inout CutGroove, _ first: CutGroove) -> Void) {
        actions.resetGroove { current, first in
            var groove = current
            change(&groove, first)
            return groove
        }
    }
}

/// An input of the cut window with its reset button (render_reset_button()).
private struct CutResettable<Content: View>: View {
    let enabled: Bool
    let onReset: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            content
                .frame(maxWidth: .infinity, alignment: .topLeading)
            OrcaIconButton(
                .toolbarReset,
                contentDescription: catalog.translate("Reset"),
                onClick: onReset,
                enabled: enabled,
                tint: theme.colors.onCanvasPanel
            )
        }
    }
}

/// render_combo() of the connectors' window; nothing shows while the selected connectors differ.
private struct CutCombo<T: Hashable>: View {
    let label: String
    let items: [(first: T, second: String)]
    let selected: T?
    let enabled: Bool
    let onSelect: (T) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(width: 96, alignment: .leading)
            OrcaComboBox(
                items: items.map { Optional($0.first) },
                selected: selected,
                label: { item in items.first { $0.first == item }?.second ?? " " },
                onSelect: { item in if let item { onSelect(item) } },
                enabled: enabled
            )
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 2)
    }
}

/// A slider of the connectors' window with its value; an undefined value (UndefFloat) shows none.
private struct CutSlider: View {
    let label: String
    let value: Double?
    let min: Double
    let max: Double
    let unit: String
    var decimals = 2
    var enabled = true
    var onFinished: () -> Void = {}
    let onChange: (Double) -> Void
    @Environment(\.textLocale) private var locale

    var body: some View {
        let top = Swift.max(max, min + 0.01)
        PaintingSlider(
            label: label,
            value: Float(Swift.min(Swift.max(value ?? min, min), top)),
            range: Float(min)...Float(top),
            text: value.map { localeFixed($0, decimals, locale) + " " + unit } ?? " ",
            onChange: { onChange(Double($0)) },
            enabled: enabled,
            onFinished: onFinished
        )
    }
}

/// render_part_action_line(): the part's colour and name, then "Keep", which
/// stays on while the halves become parts; "Place on cut" and "Flip", which
/// rule each other out, only for a part that is kept.
private struct CutPartLine: View {
    let label: String
    let marker: Color
    let keep: Bool
    let placeOnCut: Bool
    let flip: Bool
    let keepAsParts: Bool
    let hasConnectors: Bool
    let onKeep: (Bool) -> Void
    let onPlaceOnCut: (Bool) -> Void
    let onFlip: (Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // The desktop line holds the three check boxes after the name; a phone
        // keeps "Keep" beside the name and the two ways to lay the part below it.
        HStack(alignment: .center, spacing: 0) {
            Rectangle()
                .fill(marker)
                .frame(width: 12, height: 12)
            Text(label)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.leading, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            // With connectors both parts are kept.
            CutCheck(text: catalog.translate("Keep"), checked: hasConnectors ? true : keep, enabled: !hasConnectors && !keepAsParts, onChange: onKeep)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        HStack(alignment: .top, spacing: 12) {
            CutCheck(text: catalog.translate("Place on cut"), checked: placeOnCut, enabled: keep && !keepAsParts, onChange: onPlaceOnCut)
            CutCheck(text: catalog.translate("Flip"), checked: flip, enabled: keep && !keepAsParts, onChange: onFlip)
        }
        .padding(.leading, 18)
    }
}

/// A check box of the cut window with its label, the whole item its touch target.
private struct CutCheck: View {
    let text: String
    let checked: Bool
    let enabled: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil, enabled: enabled)
                Text(text)
                    .foregroundStyle(enabled ? theme.colors.onCanvasPanel : theme.colors.textDimmed)
                    .font(theme.typography.body12)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, 4)
            }
        }
        .toggleStyle(RowToggleStyle())
        .disabled(!enabled)
        .padding(.vertical, 2)
    }
}

/// Material's HorizontalDivider of the cut window: a line in the separator colour.
private struct HorizontalDivider: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.colors.separator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}

/// is_approx()'s EPSILON, which the snaps' resets compare with.
private let snapEpsilon = 1e-4

// ImGuiWrapper::COL_ORANGE_LIGHT: ColorRGBA::ORANGE().
private let orangeLight = Color(.sRGB, red: 0.923, green: 0.504, blue: 0.264)

// UPPER_PART_COLOR and LOWER_PART_COLOR of GLGizmoCut.cpp: ColorRGBA::CYAN() and MAGENTA().
private let upperPartColor = Color(.sRGB, red: 0, green: 1, blue: 1)
private let lowerPartColor = Color(.sRGB, red: 1, green: 0, blue: 1)
