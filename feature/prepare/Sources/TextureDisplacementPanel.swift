// Port of :feature:prepare TextureDisplacementPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Foundation
import ImageIO
import RenderScene
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What the texture displacement tool's window does with it (GLGizmoTextureDisplacement).
final class TextureActions: @unchecked Sendable {
    /// The library sheet for the layer at a slot, -1 for a new layer, nil to close it.
    let pick: (Int?) -> Void
    let choose: (_ path: String) -> Void
    /// "Import": the image the document picker gave, nil for a pick cancelled.
    ///
    /// iOS: the library sheet shows the picker itself, as iOS presents nothing
    /// over a sheet but from within it; Kotlin's action launches the screen's.
    let `import`: (_ document: String?) -> Void
    let removeUserTexture: (_ path: String) -> Void
    let select: (_ slot: Int) -> Void
    let remove: (_ slot: Int) -> Void
    let move: (_ slot: Int, _ up: Bool) -> Void
    /// A layer's settings, kept with the object once committed.
    let setLayer: (TextureLayerSettings, _ commit: Bool) -> Void
    /// A slider let go: the layer's settings as they are now, kept with the object.
    let commitLayer: (_ slot: Int) -> Void
    let setQuality: (_ refineMm: Double, _ budgetK: Int, _ commit: Bool) -> Void
    /// A quality slider let go: the quality as it is now, kept with the object.
    let commitQuality: () -> Void
    let togglePreview: () -> Void
    let bake: () -> Void
    let stop: () -> Void
    /// The header's Standard / Pro.
    let setPro: (Bool) -> Void
    /// "Select whole model"
    let selectWholeModel: () -> Void
    /// Pro mode's "Result", kept with the object once committed.
    let setOptions: (TextureStackOptions, _ commit: Bool) -> Void
    let commitOptions: () -> Void
    /// Pro mode's subdivision and remesh controls; the subdivision's preview follows them once committed.
    let setMesh: (TextureMeshControls, _ commit: Bool) -> Void
    let commitMesh: () -> Void
    /// "Preview subdivision" / "Hide preview".
    let toggleSubdivision: () -> Void
    let subdivide: () -> Void
    let remesh: () -> Void
    /// "Smooth baked mesh now"
    let smooth: () -> Void
    /// The active layer's Mapping; "From view" captures the view of the camera as it is chosen.
    let setMapping: (TextureProjection, TextureCamera?) -> Void
    /// "Capture current view"
    let captureView: (TextureCamera) -> Void
    /// "Project only on visible", which paints what the camera sees once on.
    let setProjectOnlyVisible: (Bool, TextureCamera?) -> Void
    /// "Projection frame", its opacity, "Apply projection frame" and the frame's "Clear".
    let toggleFrame: () -> Void
    let setFrame: (TextureProjectionFrame) -> Void
    let applyFrame: (TextureCamera) -> Void
    let clearFrame: () -> Void
    /// The image-adjustment panel of a layer: opened, its sliders, Cancel and "Save as copy".
    let openAdjust: (_ slot: Int) -> Void
    let setAdjust: (TextureImageAdjust, _ commit: Bool) -> Void
    let commitAdjust: () -> Void
    let closeAdjust: () -> Void
    let saveAdjust: () -> Void
    /// A layer dragged in the list to the place `to` in the stack's order (move_texture_layer()).
    let moveTo: (_ slot: Int, _ to: Int) -> Void
    /// The View row's "Auto" and "Wireframe".
    let setAutoUpdate: (Bool) -> Void
    let toggleWireframe: () -> Void
    /// "Adjust placement", and the placement its handle on the model leaves the texture in.
    let toggleAdjustPlacement: () -> Void
    let adjustPlacement: (TextureAdjustTouch) -> Void
    /// The finger that painted let go.
    let endStroke: () -> Void
    /// The View row's "Fast", "Checker" and "Distortion": picked, or picked again to put away.
    let setView: (TextureViewKind) -> Void
    /// "Open UV editor"
    let openUvEditor: () -> Void
    /// The UV editor's pane.
    let uv: TextureUvActions

    init(
        pick: @escaping (Int?) -> Void = { _ in },
        choose: @escaping (_ path: String) -> Void = { _ in },
        import: @escaping (_ document: String?) -> Void = { _ in },
        removeUserTexture: @escaping (_ path: String) -> Void = { _ in },
        select: @escaping (_ slot: Int) -> Void = { _ in },
        remove: @escaping (_ slot: Int) -> Void = { _ in },
        move: @escaping (_ slot: Int, _ up: Bool) -> Void = { _, _ in },
        setLayer: @escaping (TextureLayerSettings, _ commit: Bool) -> Void = { _, _ in },
        commitLayer: @escaping (_ slot: Int) -> Void = { _ in },
        setQuality: @escaping (_ refineMm: Double, _ budgetK: Int, _ commit: Bool) -> Void = { _, _, _ in },
        commitQuality: @escaping () -> Void = {},
        togglePreview: @escaping () -> Void = {},
        bake: @escaping () -> Void = {},
        stop: @escaping () -> Void = {},
        setPro: @escaping (Bool) -> Void = { _ in },
        selectWholeModel: @escaping () -> Void = {},
        setOptions: @escaping (TextureStackOptions, _ commit: Bool) -> Void = { _, _ in },
        commitOptions: @escaping () -> Void = {},
        setMesh: @escaping (TextureMeshControls, _ commit: Bool) -> Void = { _, _ in },
        commitMesh: @escaping () -> Void = {},
        toggleSubdivision: @escaping () -> Void = {},
        subdivide: @escaping () -> Void = {},
        remesh: @escaping () -> Void = {},
        smooth: @escaping () -> Void = {},
        setMapping: @escaping (TextureProjection, TextureCamera?) -> Void = { _, _ in },
        captureView: @escaping (TextureCamera) -> Void = { _ in },
        setProjectOnlyVisible: @escaping (Bool, TextureCamera?) -> Void = { _, _ in },
        toggleFrame: @escaping () -> Void = {},
        setFrame: @escaping (TextureProjectionFrame) -> Void = { _ in },
        applyFrame: @escaping (TextureCamera) -> Void = { _ in },
        clearFrame: @escaping () -> Void = {},
        openAdjust: @escaping (_ slot: Int) -> Void = { _ in },
        setAdjust: @escaping (TextureImageAdjust, _ commit: Bool) -> Void = { _, _ in },
        commitAdjust: @escaping () -> Void = {},
        closeAdjust: @escaping () -> Void = {},
        saveAdjust: @escaping () -> Void = {},
        moveTo: @escaping (_ slot: Int, _ to: Int) -> Void = { _, _ in },
        setAutoUpdate: @escaping (Bool) -> Void = { _ in },
        toggleWireframe: @escaping () -> Void = {},
        toggleAdjustPlacement: @escaping () -> Void = {},
        adjustPlacement: @escaping (TextureAdjustTouch) -> Void = { _ in },
        endStroke: @escaping () -> Void = {},
        setView: @escaping (TextureViewKind) -> Void = { _ in },
        openUvEditor: @escaping () -> Void = {},
        uv: TextureUvActions = TextureUvActions()
    ) {
        self.pick = pick
        self.choose = choose
        self.import = `import`
        self.removeUserTexture = removeUserTexture
        self.select = select
        self.remove = remove
        self.move = move
        self.setLayer = setLayer
        self.commitLayer = commitLayer
        self.setQuality = setQuality
        self.commitQuality = commitQuality
        self.togglePreview = togglePreview
        self.bake = bake
        self.stop = stop
        self.setPro = setPro
        self.selectWholeModel = selectWholeModel
        self.setOptions = setOptions
        self.commitOptions = commitOptions
        self.setMesh = setMesh
        self.commitMesh = commitMesh
        self.toggleSubdivision = toggleSubdivision
        self.subdivide = subdivide
        self.remesh = remesh
        self.smooth = smooth
        self.setMapping = setMapping
        self.captureView = captureView
        self.setProjectOnlyVisible = setProjectOnlyVisible
        self.toggleFrame = toggleFrame
        self.setFrame = setFrame
        self.applyFrame = applyFrame
        self.clearFrame = clearFrame
        self.openAdjust = openAdjust
        self.setAdjust = setAdjust
        self.commitAdjust = commitAdjust
        self.closeAdjust = closeAdjust
        self.saveAdjust = saveAdjust
        self.moveTo = moveTo
        self.setAutoUpdate = setAutoUpdate
        self.toggleWireframe = toggleWireframe
        self.toggleAdjustPlacement = toggleAdjustPlacement
        self.adjustPlacement = adjustPlacement
        self.endStroke = endStroke
        self.setView = setView
        self.openUvEditor = openUvEditor
        self.uv = uv
    }

    static let none = TextureActions()
}

/// GLGizmoTextureDisplacement's window: Standard or Pro; whether the finger
/// paints the active layer or erases it, with the brush (circle or sphere),
/// faces or a connected area, "Select whole model" and "Erase whole model";
/// the texture layers, each with its texture, how far it is painted, Move up /
/// Move down and Remove, a long press and drag to put it elsewhere in the
/// stack, and "+ Add layer"; the active layer's settings with its colours,
/// its mapping (the view projection and its frame), "Adjust placement" and
/// "Adjust image"; the View row ("Normal", "Fast", "Checker", "Distortion",
/// "Wireframe" and "Auto"); in Pro
/// mode the mesh preparation (Subdivision, Remeshing)
/// and the stack's Result; the default pipeline's quality; and Bake with its
/// progress, Stop and what it will make. Settings apply once a slider is let
/// go, as the gizmo bakes them. `camera` is the 3D view's, which the view
/// projection is seen from.
struct TextureDisplacementPanel: View {
    private let painting: PaintingMode
    private let actions: TextureActions
    private let paintingActions: PaintingActions
    private let camera: () -> TextureCamera?
    /// Why "Checker" or "Distortion" shows nothing, said once one is tapped.
    @State private var viewNote: String?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(
        painting: PaintingMode,
        actions: TextureActions,
        paintingActions: PaintingActions,
        camera: @escaping () -> TextureCamera? = { nil }
    ) {
        self.painting = painting
        self.actions = actions
        self.paintingActions = paintingActions
        self.camera = camera
    }

    var body: some View {
        if let texture = painting.texture {
            let busy = texture.busy
            PaintingPanelFrame(
                title: catalog.translate("Texture displacement"),
                done: catalog.translate("Done"),
                onDone: paintingActions.close,
                // Paint with the window folded, then Bake (or stop it) without unfolding it.
                folded: {
                    if texture.progress != nil {
                        OrcaButton(catalog.translate("Stop"), onClick: actions.stop, style: .regular, size: .compact)
                    } else {
                        OrcaButton(
                            catalog.translate("Bake", context: "Texture Displacement"),
                            onClick: actions.bake,
                            style: .regular,
                            size: .compact,
                            enabled: !busy && texture.painted
                        )
                    }
                },
                content: {
                    // Standard / Pro is a mode, not an option.
                    PaintingChoices(
                        items: [(false, catalog.translate("Standard", context: "Mode")), (true, catalog.translate("Pro"))],
                        selected: texture.options.pro,
                        onSelect: { if !busy { actions.setPro($0) } }
                    )
                    paint(texture)
                    layers(texture)
                    views(texture)
                    // Mesh preparation: Pro only. Standard pins all of it and runs it from Bake.
                    if texture.options.pro { MeshPreparation(texture: texture, enabled: !busy, actions: actions) }
                    Quality(texture: texture, enabled: !busy, actions: actions)
                    bake(texture)
                    BakeNote(texture: texture)
                }
            )
            .textureLibrarySheet(slot: texture.picking, library: texture.library, actions: actions)
        }
    }

    /// The library sheet for the layer at `slot`, -1 for a new layer.
    private func pick(_ slot: Int) { actions.pick(slot) }

    @ViewBuilder
    private func paint(_ texture: TextureToolMode) -> some View {
        let busy = texture.busy
        let active = texture.active
        Heading(catalog.translate("Paint"))
        if active == nil {
            Dimmed(catalog.translate("add a layer to paint"))
        }
        PaintingChoices(
            items: [(PaintState.enforcer, catalog.translate("Paint")), (PaintState.none, catalog.translate("Erase"))],
            selected: painting.state,
            onSelect: paintingActions.setState
        )
        PaintingChoices(
            items: [
                (PaintTool.circle, catalog.translate("Circle")),
                (PaintTool.brush, catalog.translate("Sphere")),
                (PaintTool.triangle, catalog.translate("Face")),
                (PaintTool.fill, catalog.translate("Connected area")),
            ],
            selected: painting.tool,
            onSelect: paintingActions.setTool
        )
        switch painting.tool {
        case .fill:
            PaintingSlider(
                label: catalog.translate("Smart fill angle"),
                value: Float(painting.fillAngle),
                range: 0...90,
                text: localeFormat("%.0f°", painting.fillAngle, locale),
                onChange: { paintingActions.setFillAngle(Double($0)) }
            )
        case .triangle:
            Dimmed(catalog.translate("Click a triangle to paint it"))
        default:
            PaintingSlider(
                label: catalog.translate("Brush size"),
                value: Float(painting.radius),
                range: Float(painting.radiusMin)...8,
                text: localeFormat("%.2f", painting.radius, locale),
                onChange: { paintingActions.setRadius(Double($0)) }
            )
        }
        HStack(alignment: .center, spacing: 8) {
            // Whole model: paint every face with the active layer, or clear its paint from all of them.
            OrcaButton(
                catalog.translate("Select whole model"),
                onClick: actions.selectWholeModel,
                style: .regular,
                size: .compact,
                enabled: !busy && active != nil
            )
            OrcaButton(
                catalog.translate("Erase whole model"),
                onClick: paintingActions.clear,
                style: .regular,
                size: .compact,
                enabled: !busy && active?.painted == true
            )
        }
    }

    @ViewBuilder
    private func layers(_ texture: TextureToolMode) -> some View {
        let busy = texture.busy
        Heading(catalog.translate("Texture layers"))
        LayerList(texture: texture, enabled: !busy, actions: actions, onPick: pick)
        OrcaButton(
            "+  " + catalog.translate("Add layer"),
            onClick: { pick(-1) },
            style: .regular,
            size: .compact,
            enabled: !busy && texture.layers.count < maxLayers
        )
        if let active = texture.active {
            LayerSettings(
                texture: texture,
                layer: active,
                base: texture.layers.first?.settings.slot == active.settings.slot,
                enabled: !busy,
                actions: actions,
                camera: camera
            )
        }
    }

    /// The View row: the real geometry ("Normal"), the relief only shaded on ("Fast"), a test grid
    /// through the unwrap ("Checker") and its stretch ("Distortion"), the mesh's edges over what is on
    /// screen ("Wireframe", independent of the view), and whether the view follows a slider as it moves ("Auto").
    @ViewBuilder
    private func views(_ texture: TextureToolMode) -> some View {
        let busy = texture.busy
        // Checker and Distortion both draw the unwrap, so they mean something only for a layer mapped with
        // Unwrap (LSCM): faded otherwise, and a tap says why rather than showing nothing.
        let uvViewNa: String? = if texture.active == nil {
            catalog.translate("Add a layer first.")
        } else if !texture.unwrapLayer {
            catalog.translate("Only for a layer mapped with Unwrap (LSCM) - set the active layer's Mapping to Unwrap to use this view.")
        } else {
            nil
        }
        Heading(catalog.translate("View"))
        FlowRow(horizontalSpacing: 8, verticalSpacing: 4) {
            viewButton(
                catalog.translate("Normal"),
                on: texture.normalView,
                enabled: (!busy || texture.normalView) && (texture.painted || texture.normalView),
                onClick: actions.togglePreview
            )
            viewButton(
                catalog.translate("Fast"),
                on: texture.shadedView == .fast,
                enabled: (!busy || texture.shadedView == .fast) && texture.active != nil,
                onClick: { actions.setView(.fast) }
            )
            ForEach([TextureViewKind.checker, .distortion], id: \.self) { kind in
                viewButton(
                    catalog.translate(kind == .checker ? "Checker" : "Distortion"),
                    on: texture.shadedView == kind,
                    enabled: !busy || texture.shadedView == kind,
                    onClick: { if let uvViewNa { viewNote = uvViewNa } else { actions.setView(kind) } }
                )
                .opacity(uvViewNa != nil ? 0.45 : 1)
            }
            viewButton(catalog.translate("Wireframe"), on: texture.wireframe, enabled: true, onClick: actions.toggleWireframe)
        }
        // remember(uvViewNa)
        .onChange(of: uvViewNa) { viewNote = nil }
        if let viewNote { Dimmed(viewNote) }
        PaintingCheck(text: catalog.translate("Auto"), checked: texture.autoUpdate) { actions.setAutoUpdate($0) }
    }

    private func viewButton(_ text: String, on: Bool, enabled: Bool, onClick: @escaping () -> Void) -> some View {
        OrcaButton(text, onClick: onClick, style: on ? .confirm : .regular, size: .compact, enabled: enabled)
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private func bake(_ texture: TextureToolMode) -> some View {
        let colors = theme.colors
        if let progress = texture.progress {
            OrcaLinearProgress(progress: Float(progress) / 100, color: colors.accent, trackColor: colors.border)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
        HStack(alignment: .center, spacing: 8) {
            if texture.progress != nil {
                Text(catalog.translate(texture.baking ? "Baking..." : "Preparing..."))
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // weight(1f): measured after the button, which keeps its width.
                    .layoutPriority(-1)
                OrcaButton(catalog.translate("Stop"), onClick: actions.stop, style: .regular, size: .compact)
            } else {
                if !texture.painted {
                    Dimmed(catalog.translate("Nothing is painted yet."))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(-1)
                }
                OrcaButton(
                    catalog.translate("Bake", context: "Texture Displacement"),
                    onClick: actions.bake,
                    size: .compact,
                    enabled: !texture.busy && texture.painted
                )
            }
        }
        .padding(.top, 8)
    }
}

private struct Heading: View {
    private let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.onCanvasPanel)
            .font(theme.typography.head12)
            .padding(.top, 8)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Dimmed: View {
    private let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.textDimmed)
            .font(theme.typography.body12)
    }
}

/// The layer list: each layer a row. A long press picks a row up and a drag
/// carries it; dropped on another layer it takes that layer's place and the
/// layers between shift over by one (move_texture_layer()), so it lands above
/// the layer when it moves up and below it when it moves down - a line on that
/// side shows where. The arrows move it the same way.
private struct LayerList: View {
    let texture: TextureToolMode
    let enabled: Bool
    let actions: TextureActions
    let onPick: (_ slot: Int) -> Void
    // The row picked up, by its place in the list, and how far the finger has carried it.
    @State private var dragged: Int?
    @State private var carried: CGFloat = 0
    /// Where each row stands in the list and how tall it is, as laid out.
    @State private var places: [Int: CGRect] = [:]
    @Environment(\.orcaTheme) private var theme

    /// The layer under the middle of the row carried, the one it is dropped on.
    private func targetOf(_ from: Int) -> Int? {
        guard let place = places[from] else { return nil }
        let middle = place.midY + carried
        return texture.layers.indices.first { index in
            guard let row = places[index] else { return false }
            return middle >= row.minY && middle < row.maxY
        }
    }

    var body: some View {
        let layers = texture.layers
        let target = dragged.flatMap(targetOf)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(layers.enumerated()), id: \.offset) { index, layer in
                let lifted = dragged == index
                let dropLine = dropLine(index, target)
                LayerRow(
                    layer: layer,
                    active: layer.settings.slot == texture.activeSlot,
                    first: index == 0,
                    last: index == layers.count - 1,
                    enabled: enabled,
                    actions: actions,
                    onPick: onPick
                )
                .opacity(lifted ? 0.65 : 1)
                .offset(y: lifted ? carried : 0)
                .overlay(alignment: dropLine > 0 ? .bottom : .top) {
                    if dropLine != 0 {
                        theme.colors.accent
                            .frame(height: dropLineWidth)
                            .offset(y: dropLine > 0 ? dropLineWidth : -dropLineWidth)
                            .allowsHitTesting(false)
                    }
                }
                // Outside the row's offset: its place in the list, and the finger's movement, whatever carries it.
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(layerListSpace)) } action: { places[index] = $0 }
                .gesture(
                    RowHold(
                        enabled: enabled,
                        onBegan: {
                            dragged = index
                            carried = 0
                        },
                        onChanged: { if dragged == index { carried = $0 } },
                        onEnded: { completed in
                            if dragged != index { return }
                            let to = targetOf(index)
                            let moved = carried != 0
                            dragged = nil
                            carried = 0
                            if !completed { return }
                            // Lifted where it was held: the row's click.
                            if !moved { return actions.select(layer.settings.slot) }
                            // Dropped on another layer: move_to = its index, plus one when moving down.
                            if let to, to != index { actions.moveTo(layer.settings.slot, to + (index < to ? 1 : 0)) }
                        }
                    )
                )
                .zIndex(lifted ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(.named(layerListSpace))
        // pointerInput(enabled): a drag going on is dropped where it is.
        .onChange(of: enabled) {
            dragged = nil
            carried = 0
        }
    }

    /// The line on the side the carried layer lands: below the target when it moves down, above when up.
    private func dropLine(_ index: Int, _ target: Int?) -> Int {
        guard let from = dragged, target == index, target != from else { return 0 }
        return from < index ? 1 : -1
    }
}

private let layerListSpace = "textureLayers"
private let dropLineWidth: CGFloat = 2

/// A layer of the stack: its texture, name and depth (or "not painted"), and its buttons; a tap makes it the one painted.
private struct LayerRow: View {
    let layer: TextureLayerState
    let active: Bool
    let first: Bool
    let last: Bool
    let enabled: Bool
    let actions: TextureActions
    let onPick: (_ slot: Int) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        let colors = theme.colors
        let slot = layer.settings.slot
        HStack(alignment: .center, spacing: 0) {
            Button { onPick(slot) } label: { Thumbnail(path: layer.image?.value, size: 32) }
                .buttonStyle(.clickable)
                .disabled(!enabled)
                .accessibilityLabel(catalog.translate("Choose a texture"))
            HStack(alignment: .center, spacing: 0) {
                Text(layerName(layer.settings, catalog))
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body12)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // weight(1f): measured after the depth, which keeps its width.
                    .layoutPriority(-1)
                Text(layer.painted ? localeFormat("%.3f mm", layer.settings.depth, locale) : catalog.translate("not painted"))
                    .foregroundStyle(colors.textDimmed)
                    .font(theme.typography.body12)
            }
            .layoutPriority(-1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { if enabled { actions.select(slot) } }
            OrcaIconButton(
                .textureDisplacementMoveUp,
                contentDescription: catalog.translate("Move up"),
                onClick: { actions.move(slot, true) },
                enabled: enabled && !first,
                tint: colors.onCanvasPanel
            )
            OrcaIconButton(
                .textureDisplacementMoveDown,
                contentDescription: catalog.translate("Move down"),
                onClick: { actions.move(slot, false) },
                enabled: enabled && !last,
                tint: colors.onCanvasPanel
            )
            OrcaIconButton(
                .cross,
                contentDescription: catalog.translate("Remove"),
                onClick: { actions.remove(slot) },
                enabled: enabled,
                tint: colors.onCanvasPanel
            )
        }
        .padding(4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(RowTap(enabled: enabled) { actions.select(slot) })
        .overlay {
            theme.shapes.control
                .strokeBorder(active ? colors.accent : colors.border, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .padding(.vertical, 2)
    }
}

/// The active layer's card: how the texture is mapped and how far it moves the surface, and its image's adjustment.
private struct LayerSettings: View {
    let texture: TextureToolMode
    let layer: TextureLayerState
    let base: Bool
    let enabled: Bool
    let actions: TextureActions
    let camera: () -> TextureCamera?
    @Environment(\.orcaCatalog) private var catalog

    private var settings: TextureLayerSettings { layer.settings }

    private func set(commit: Bool = false, _ change: (inout TextureLayerSettings) -> Void) {
        var changed = settings
        change(&changed)
        actions.setLayer(changed, commit)
    }

    /// A tap on a slider sets and lets go in one frame: what is kept is read from the state, not from this frame.
    private func commit() { actions.commitLayer(settings.slot) }

    var body: some View {
        Heading(layerName(settings, catalog))
        // "Adjust image": brightness, contrast, sharpness, blur and hue, shown on the image as they are set.
        if let adjusting = texture.adjusting, adjusting.slot == settings.slot {
            ImageAdjustment(adjusting: adjusting, hasColor: layer.hasColor, actions: actions)
        } else {
            OrcaButton(
                catalog.translate("Adjust image"),
                onClick: { actions.openAdjust(settings.slot) },
                style: .regular,
                size: .compact,
                enabled: enabled && layer.image != nil
            )
        }
        relief
        color
        mapping
        blend
        placement
    }

    @ViewBuilder
    private var relief: some View {
        LayerSlider(
            label: catalog.translate("Depth"),
            value: settings.depth,
            range: 0.01...10.0,
            format: "%.3f mm",
            enabled: enabled,
            onChange: { depth in set { $0.depth = depth } },
            onFinished: commit
        )
        // Mapped by the model's own UV layout there is no millimetre scale to set: the layout is the placement.
        LayerSlider(
            label: catalog.translate("Tile size"),
            value: settings.tileSize,
            range: 0.2...200.0,
            format: "%.2f mm",
            enabled: enabled && settings.projection != .modelUv,
            onChange: { tileSize in set { $0.tileSize = tileSize } },
            onFinished: commit
        )
        LayerSlider(
            label: catalog.translate("Rotation"),
            value: settings.rotation,
            range: 0.0...360.0,
            format: "%.0f°",
            enabled: enabled,
            onChange: { rotation in set { $0.rotation = rotation } },
            onFinished: commit
        )
        LayerSlider(
            label: catalog.translate("Midlevel"),
            value: settings.midlevel,
            range: 0.0...10.0,
            format: "%.2f",
            enabled: enabled,
            onChange: { midlevel in set { $0.midlevel = midlevel } },
            onFinished: commit
        )
        if settings.midlevel > 0.0 && settings.depth > 1.0 {
            Warning(text: catalog.translate("Deep inward displacement may self-intersect."))
        }
        LayerSlider(
            label: catalog.translate("Smoothing"),
            value: settings.smoothing,
            range: 0.0...1.0,
            format: "%.2f",
            enabled: enabled,
            onChange: { smoothing in set { $0.smoothing = smoothing } },
            onFinished: commit
        )
        PaintingCheck(text: catalog.translate("Edge fade"), checked: settings.edgeFade) { on in set(commit: true) { $0.edgeFade = on } }
        if settings.edgeFade {
            // The edge fade's reach, a slider of its own without a label ("##edge_amount").
            LayerSlider(
                label: "",
                value: settings.edgeFadeAmount,
                range: 0.02...1.0,
                format: "%.2f",
                enabled: enabled,
                onChange: { amount in set { $0.edgeFadeAmount = amount } },
                onFinished: commit
            )
        }
        PaintingCheck(text: catalog.translate("Invert"), checked: settings.invert) { on in set(commit: true) { $0.invert = on } }
    }

    @ViewBuilder
    private var color: some View {
        // "Colors": only a texture that has colour has any to give - offered, but faded, with the reason, on a grey one.
        PaintingCheck(text: catalog.translate("Colors"), checked: settings.color && layer.hasColor) { on in
            if enabled && layer.hasColor { set(commit: true) { $0.color = on } }
        }
        .opacity(layer.hasColor ? 1 : 0.4)
        if !layer.hasColor {
            Dimmed(catalog.translate("This texture is a grayscale height map, so it has no colors to apply. Import a color image to use this."))
        } else if settings.color {
            // The rest of colour belongs to the whole stack, so it shows under the layer that turned colour on.
            ColorMixing(texture: texture, enabled: enabled, actions: actions)
        }
    }

    /// One choice per TextureProjectionMethod, in the enum's order; only a model with a UV channel can be mapped by it.
    private var projections: [(first: TextureProjection, second: String)] {
        var projections: [(first: TextureProjection, second: String)] = [
            (.triplanar, catalog.translate("Triplanar (blended)")),
            (.cylindrical, catalog.translate("Cylindrical")),
            (.spherical, catalog.translate("Spherical")),
            (.lscm, catalog.translate("Unwrap (LSCM)")),
            (.viewProjected, catalog.translate("From view")),
        ]
        if texture.hasModelUv || settings.projection == .modelUv { projections.append((.modelUv, catalog.translate("Model UV"))) }
        return projections
    }

    @ViewBuilder
    private var mapping: some View {
        Dimmed(catalog.translate("Mapping", context: "Texture Displacement"))
        PaintingChoices(
            items: projections,
            selected: settings.projection,
            onSelect: { if enabled && $0 != settings.projection { actions.setMapping($0, camera()) } }
        )
        if settings.projection == .lscm {
            // Unwrap and everything that edits it live in the UV editor's pane, next to the islands they change.
            HStack(alignment: .center, spacing: 8) {
                OrcaButton(
                    catalog.translate("Open UV editor"),
                    onClick: actions.openUvEditor,
                    style: .regular,
                    size: .compact,
                    enabled: enabled
                )
                let islands = texture.uvIslands
                Dimmed(
                    islands < 0
                        ? catalog.translate("Not unwrapped yet")
                        : catalog.format(OrcaText(msgid: "%1% island", args: [String(islands)], msgidPlural: "%1% islands", count: Int64(islands)))
                )
            }
        }
        if settings.projection == .viewProjected {
            ViewProjection(texture: texture, settings: settings, enabled: enabled, actions: actions, camera: camera)
        }
        PaintingCheck(text: catalog.translate("Tile"), checked: settings.tile) { on in set(commit: true) { $0.tile = on } }
        if settings.tile {
            PaintingChoices(
                items: [
                    (TextureTileMethod.repeat, catalog.translate("Repeat")),
                    (TextureTileMethod.mirroredRepeat, catalog.translate("Mirrored repeat")),
                ],
                selected: settings.tileMethod,
                onSelect: { method in set(commit: true) { $0.tileMethod = method } }
            )
        }
    }

    @ViewBuilder
    private var blend: some View {
        Dimmed(catalog.translate("Blend"))
        if base {
            Dimmed(catalog.translate("The base layer has nothing beneath it to combine with, so it always adds."))
        } else {
            PaintingChoices(
                items: [
                    (TextureBlend.add, catalog.translate("Add", context: "Texture Displacement")),
                    (TextureBlend.override, catalog.translate("Override", context: "Texture Displacement")),
                    (TextureBlend.subtract, catalog.translate("Subtract", context: "Texture Displacement")),
                    (TextureBlend.multiply, catalog.translate("Multiply", context: "Texture Displacement")),
                    (TextureBlend.divide, catalog.translate("Divide")),
                ],
                selected: settings.blend,
                onSelect: { blend in set(commit: true) { $0.blend = blend } }
            )
        }
    }

    /// Placement on the model: a handle on the active layer's paint moves the texture; two fingers on it scale and turn it.
    @ViewBuilder
    private var placement: some View {
        OrcaButton(
            catalog.translate("Adjust placement"),
            onClick: actions.toggleAdjustPlacement,
            style: texture.adjustPlacement ? .confirm : .regular,
            size: .compact,
            enabled: enabled || texture.adjustPlacement
        )
        .accessibilityAddTraits(texture.adjustPlacement ? .isSelected : [])
        if texture.adjustPlacement { Dimmed(catalog.translate("Adjust placement - drag the handle on the model to move the texture")) }
        if texture.adjustNeedsPaint { Warning(text: catalog.translate("Paint something with this layer first.")) }
    }
}

/// The colour card of a colouring layer: "Mix filaments", how many "Mixed
/// colors" a bake may add (as many as there are filament slots left) with the
/// printable colours they make, and "Denoise". Each is the stack's.
private struct ColorMixing: View {
    let texture: TextureToolMode
    let enabled: Bool
    let actions: TextureActions
    @Environment(\.orcaCatalog) private var catalog

    private func set(commit: Bool = false, _ change: (inout TextureStackOptions) -> Void) {
        var changed = texture.options
        change(&changed)
        actions.setOptions(changed, commit)
    }

    var body: some View {
        let options = texture.options
        PaintingCheck(text: catalog.translate("Mix filaments"), checked: options.colorMix) { on in
            if enabled { set(commit: true) { $0.colorMix = on } }
        }
        if options.colorMix {
            let most = max(texture.maxMixes, 1)
            PaintingSlider(
                label: catalog.translate("Mixed colors"),
                value: Float(min(max(options.colorMixCount, 1), most)),
                range: 1...Float(max(2, most)),
                text: String(options.colorMixCount),
                onChange: { count in set { $0.colorMixCount = min(max(Double(count).roundToInt(), 1), most) } },
                enabled: enabled,
                onFinished: actions.commitOptions
            )
            let filaments = texture.colorFilaments
            let printable = texture.printableColors
            // TRN The %2% part of "%1% printable colors %2%"; %1% is the number of filaments.
            let fromFilaments = catalog.format(
                OrcaText(msgid: "from %1% filament", args: [String(filaments)], msgidPlural: "from %1% filaments", count: Int64(filaments))
            )
            Dimmed(
                catalog.format(
                    OrcaText(
                        msgid: "%1% printable color %2%",
                        args: [String(printable), fromFilaments],
                        msgidPlural: "%1% printable colors %2%",
                        count: Int64(printable)
                    )
                )
            )
        }
        PaintingSlider(
            label: catalog.translate("Denoise"),
            value: Float(options.colorDespeckle),
            range: 0...6,
            text: String(options.colorDespeckle),
            onChange: { despeckle in set { $0.colorDespeckle = Double(despeckle).roundToInt() } },
            enabled: enabled,
            onFinished: actions.commitOptions
        )
    }
}

/// The "From view" mapping: "Capture current view", "Project only on
/// visible", the projection frame with its opacity and "Apply projection
/// frame", and the frame's placement with its "Clear".
private struct ViewProjection: View {
    let texture: TextureToolMode
    let settings: TextureLayerSettings
    let enabled: Bool
    let actions: TextureActions
    let camera: () -> TextureCamera?
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        OrcaButton(
            catalog.translate("Capture current view"),
            onClick: { if let camera = camera() { actions.captureView(camera) } },
            style: .regular,
            size: .compact,
            enabled: enabled
        )
        PaintingCheck(text: catalog.translate("Project only on visible"), checked: texture.projectOnlyVisible) { on in
            if enabled { actions.setProjectOnlyVisible(on, camera()) }
        }
        let frame = texture.frame
        PaintingCheck(text: catalog.translate("Projection frame"), checked: frame != nil) { _ in actions.toggleFrame() }
        if let frame {
            PaintingSlider(
                label: catalog.translate("Opacity"),
                value: Float(frame.opacity),
                range: 20...255,
                text: String(frame.opacity),
                onChange: { opacity in
                    var changed = frame
                    changed.opacity = Double(opacity).roundToInt()
                    actions.setFrame(changed)
                }
            )
            OrcaButton(
                catalog.translate("Apply projection frame"),
                onClick: { if let camera = camera() { actions.applyFrame(camera) } },
                style: .regular,
                size: .compact,
                enabled: enabled && frame.rect != nil
            )
        }
        if settings.viewProjective {
            HStack(alignment: .center, spacing: 8) {
                Dimmed(catalog.translate("Placed by projection frame."))
                OrcaButton(catalog.translate("Clear"), onClick: actions.clearFrame, style: .regular, size: .compact, enabled: enabled)
            }
        }
    }
}

/// render_image_adjust_window(): the layer's image as the sliders adjust it,
/// the sliders, and Cancel or "Save as copy". The model follows on release
/// while its "Normal" view shows.
private struct ImageAdjustment: View {
    let adjusting: TextureImageAdjusting
    let hasColor: Bool
    let actions: TextureActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    private func set(_ change: (inout TextureImageAdjust) -> Void) {
        var changed = adjusting.adjust
        change(&changed)
        actions.setAdjust(changed, false)
    }

    var body: some View {
        let adjust = adjusting.adjust
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Adjust image"))
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.head12)
                .accessibilityAddTraits(.isHeader)
            Thumbnail(path: adjusting.image?.value, size: 160, contentScale: .fit)
                .frame(maxWidth: .infinity)
            LayerSlider(
                label: catalog.translate("Brightness"),
                value: adjust.brightness,
                range: -1.0...1.0,
                format: "%.2f",
                enabled: true,
                onChange: { brightness in set { $0.brightness = brightness } },
                onFinished: actions.commitAdjust
            )
            LayerSlider(
                label: catalog.translate("Contrast"),
                value: adjust.contrast,
                range: -1.0...1.0,
                format: "%.2f",
                enabled: true,
                onChange: { contrast in set { $0.contrast = contrast } },
                onFinished: actions.commitAdjust
            )
            LayerSlider(
                label: catalog.translate("Sharpness"),
                value: adjust.sharpness,
                range: 0.0...1.0,
                format: "%.2f",
                enabled: true,
                onChange: { sharpness in set { $0.sharpness = sharpness } },
                onFinished: actions.commitAdjust
            )
            LayerSlider(
                label: catalog.translate("Blur"),
                value: adjust.blur,
                range: 0.0...1.0,
                format: "%.2f",
                enabled: true,
                onChange: { blur in set { $0.blur = blur } },
                onFinished: actions.commitAdjust
            )
            // Grey has no hue to turn: disabled with the reason given.
            LayerSlider(
                label: catalog.translate("Hue"),
                value: adjust.hue,
                range: -180.0...180.0,
                format: "%.0f°",
                enabled: hasColor,
                onChange: { hue in set { $0.hue = hue } },
                onFinished: actions.commitAdjust
            )
            if !hasColor { Dimmed(catalog.translate("This texture is grayscale, so it has no hue to shift.")) }
            Dimmed(
                catalog.translate(
                    "The model updates when you release a slider. Save as copy writes the adjusted image to your texture library and points this layer at it."
                )
            )
            HStack(alignment: .center, spacing: 8) {
                OrcaButton(catalog.translate("Reset"), onClick: { actions.setAdjust(TextureImageAdjust(), true) }, style: .regular, size: .compact)
                OrcaButton(catalog.translate("Cancel"), onClick: actions.closeAdjust, style: .regular, size: .compact)
                // Nothing to save until a slider has actually moved.
                OrcaButton(catalog.translate("Save as copy"), onClick: actions.saveAdjust, size: .compact, enabled: !adjust.identity)
            }
            .padding(.top, 4)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            theme.shapes.control
                .strokeBorder(theme.colors.border, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

/// Pro mode's mesh preparation: Subdivision (the painted area only, following
/// the texture's detail, or the whole model in steps) with its preview,
/// Remeshing, and the stack's Result.
private struct MeshPreparation: View {
    let texture: TextureToolMode
    let enabled: Bool
    let actions: TextureActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    private func set(commit: Bool = false, _ change: (inout TextureMeshControls) -> Void) {
        var changed = texture.mesh
        change(&changed)
        actions.setMesh(changed, commit)
    }

    private func setOptions(commit: Bool = false, _ change: (inout TextureStackOptions) -> Void) {
        var changed = texture.options
        change(&changed)
        actions.setOptions(changed, commit)
    }

    var body: some View {
        subdivision
        remeshing
        result
    }

    @ViewBuilder
    private var subdivision: some View {
        let mesh = texture.mesh
        Heading(catalog.translate("Subdivision"))
        PaintingCheck(text: catalog.translate("Only painted area (adaptive)"), checked: mesh.adaptive) { on in set(commit: true) { $0.adaptive = on } }
        if mesh.adaptive {
            adaptive
        } else {
            PaintingSlider(
                label: catalog.translate("Steps"),
                value: Float(mesh.count),
                range: 0...5,
                text: String(mesh.count),
                onChange: { count in set { $0.count = Double(count).roundToInt() } },
                enabled: enabled,
                onFinished: actions.commitMesh
            )
        }
        // Subdivide is a no-op with nothing to commit: 0 uniform passes, or an adaptive target that is not set.
        let ready = mesh.adaptive ? mesh.targetMm > 0.0 : mesh.count >= 1
        HStack(alignment: .center, spacing: 8) {
            OrcaButton(
                catalog.translate(texture.subdivision != nil ? "Hide preview" : "Preview subdivision"),
                onClick: actions.toggleSubdivision,
                style: texture.subdivision != nil ? .confirm : .regular,
                size: .compact,
                enabled: enabled
            )
            OrcaButton(catalog.translate("Subdivide"), onClick: actions.subdivide, style: .regular, size: .compact, enabled: enabled && ready)
        }
    }

    @ViewBuilder
    private var adaptive: some View {
        let mesh = texture.mesh
        PaintingCheck(text: catalog.translate("Follow texture detail"), checked: mesh.feature) { on in set(commit: true) { $0.feature = on } }
        // The edge-length target is a baseline in both modes.
        LayerSlider(
            label: catalog.translate(mesh.feature ? "Max edge" : "Target edge"),
            value: mesh.targetMm,
            range: 0.001...20.0,
            format: "%.3f mm",
            enabled: enabled,
            onChange: { target in set { $0.targetMm = target } },
            onFinished: actions.commitMesh,
            log: true
        )
        if mesh.feature {
            LayerSlider(
                label: catalog.translate("Detail"),
                value: mesh.detailMm,
                range: 0.001...1.0,
                format: "%.3f mm",
                enabled: enabled,
                onChange: { detail in set { $0.detailMm = detail } },
                onFinished: actions.commitMesh,
                log: true
            )
            LayerSlider(
                label: catalog.translate("Min edge"),
                value: mesh.minEdgeMm,
                range: 0.001...20.0,
                format: "%.3f mm",
                enabled: enabled,
                onChange: { minEdge in set { $0.minEdgeMm = minEdge } },
                onFinished: actions.commitMesh,
                log: true
            )
        }
        LayerSlider(
            label: catalog.translate("Edge detail"),
            value: mesh.borderMm,
            range: 0.0...5.0,
            format: "%.3f mm",
            enabled: enabled,
            onChange: { border in set { $0.borderMm = border } },
            onFinished: actions.commitMesh
        )
        // Triangle size where two colours meet: only while a layer colours.
        if texture.colors {
            LayerSlider(
                label: catalog.translate("Color detail"),
                value: mesh.colorMm,
                range: 0.0...5.0,
                format: "%.3f mm",
                enabled: enabled,
                onChange: { color in set { $0.colorMm = color } },
                onFinished: actions.commitMesh
            )
        }
        Dimmed(catalog.translate("Triangle budget: set with Triangles, below."))
        if let triangles = texture.subdivision?.triangles, triangles > 0 {
            Text(
                catalog.format(
                    OrcaText(msgid: "Preview: %1% triangle", args: [String(triangles)], msgidPlural: "Preview: %1% triangles", count: Int64(triangles))
                )
            )
            .foregroundStyle(theme.colors.onCanvasPanel)
            .font(theme.typography.body12)
        }
    }

    /// Remesh: even out uneven triangle sizes.
    @ViewBuilder
    private var remeshing: some View {
        let mesh = texture.mesh
        Heading(catalog.translate("Remeshing"))
        LayerSlider(
            label: catalog.translate("Target edge"),
            value: mesh.remeshEdgeMm,
            range: 0.1...20.0,
            format: "%.2f mm",
            enabled: enabled,
            onChange: { edge in set { $0.remeshEdgeMm = edge } },
            onFinished: actions.commitMesh,
            log: true
        )
        PaintingCheck(text: catalog.translate("Keep sharp edges"), checked: mesh.keepSharpEdges) { on in set(commit: true) { $0.keepSharpEdges = on } }
        LayerSlider(
            label: "",
            value: mesh.sharpAngleDeg,
            range: 5.0...90.0,
            format: "%.0f°",
            enabled: enabled && mesh.keepSharpEdges,
            onChange: { angle in set { $0.sharpAngleDeg = angle } },
            onFinished: actions.commitMesh
        )
        OrcaButton(catalog.translate("Remesh"), onClick: actions.remesh, style: .regular, size: .compact, enabled: enabled)
    }

    /// Settings for the whole stack rather than one layer.
    @ViewBuilder
    private var result: some View {
        let options = texture.options
        Heading(catalog.translate("Result"))
        PaintingCheck(text: catalog.translate("Displace up to the border"), checked: options.displaceBorder) { on in
            setOptions(commit: true) { $0.displaceBorder = on }
        }
        PaintingCheck(text: catalog.translate("Smooth result"), checked: options.smoothEnabled) { on in
            setOptions(commit: true) { $0.smoothEnabled = on }
        }
        if options.smoothEnabled {
            LayerSlider(
                label: catalog.translate("Strength", context: "Texture Displacement"),
                value: options.smoothStrength * 100.0,
                range: 1.0...100.0,
                format: "%.0f %%",
                enabled: enabled,
                onChange: { strength in setOptions { $0.smoothStrength = min(max(strength / 100.0, 0.01), 1.0) } },
                onFinished: actions.commitOptions
            )
            PaintingSlider(
                label: catalog.translate("Passes"),
                value: Float(options.smoothIterations),
                range: 1...10,
                text: String(options.smoothIterations),
                onChange: { passes in setOptions { $0.smoothIterations = Double(passes).roundToInt() } },
                enabled: enabled,
                onFinished: actions.commitOptions
            )
            PaintingCheck(text: catalog.translate("Ignore outer ring"), checked: options.smoothSkipBorder) { on in
                setOptions(commit: true) { $0.smoothSkipBorder = on }
            }
            // For geometry already baked, where there is no displacement left to fold the smoothing into.
            OrcaButton(catalog.translate("Smooth baked mesh now"), onClick: actions.smooth, style: .regular, size: .compact, enabled: enabled)
        }
    }
}

private struct LayerSlider: View {
    let label: String
    let value: Double
    let range: ClosedRange<Double>
    let format: String
    let enabled: Bool
    let onChange: (Double) -> Void
    let onFinished: () -> Void
    var log = false
    @Environment(\.textLocale) private var locale

    var body: some View {
        // ImGuiSliderFlags_Logarithmic: both ends of a wide range stay usable.
        let logarithmic = log && range.lowerBound > 0.0
        let ratio = range.upperBound / range.lowerBound
        let position = logarithmic
            ? Float(Foundation.log(min(max(value, range.lowerBound), range.upperBound) / range.lowerBound) / Foundation.log(ratio))
            : Float(value)
        PaintingSlider(
            label: label,
            value: position,
            range: logarithmic ? 0...1 : Float(range.lowerBound)...Float(range.upperBound),
            text: localeFormat(format, value, locale),
            onChange: { onChange(logarithmic ? range.lowerBound * pow(ratio, Double($0)) : Double($0)) },
            enabled: enabled,
            onFinished: onFinished
        )
    }
}

/// String.format(textLocale(), format, value) of a `format` with one "%.Nf".
private func localeFormat(_ format: String, _ value: Double, _ locale: Locale) -> String {
    guard let specifier = format.firstMatch(of: /%\.(\d)f/), let decimals = Int(specifier.output.1) else { return format }
    let text = format.replacingCharacters(in: specifier.range, with: localeFixed(value, decimals, locale))
    return text.replacingOccurrences(of: "%%", with: "%")
}

/// "Quality": automatic, the resolution following the size of the model and
/// the budget left to the engine; else the resolution and the budget set. The
/// classic pipeline sets the triangles the refinement may add instead. A
/// budget clearly too small for the resolution over what is painted is told.
private struct Quality: View {
    let texture: TextureToolMode
    let enabled: Bool
    let actions: TextureActions
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let auto = texture.refineMm <= 0.0
        Heading(catalog.translate("Quality") + (auto ? " (" + catalog.translate("Auto") + ")" : ""))
        if !texture.options.pipelineV2 {
            let mesh = texture.mesh
            LayerSlider(
                label: catalog.translate("Triangles"),
                value: Double(mesh.budgetK),
                range: 10.0...2000.0,
                format: "+%.0f k",
                enabled: enabled,
                onChange: { budget in
                    var changed = mesh
                    changed.budgetK = budget.roundToInt()
                    actions.setMesh(changed, false)
                },
                onFinished: actions.commitMesh,
                log: true
            )
        } else {
            refinement(auto)
        }
    }

    @ViewBuilder
    private func refinement(_ auto: Bool) -> some View {
        PaintingCheck(text: catalog.translate("Auto"), checked: auto) { on in
            if on {
                actions.setQuality(0.0, -1, true)
            } else {
                let edge = texture.recommendedRefineMm > 0.0 ? texture.recommendedRefineMm : 0.3
                let budget = texture.recommendedBudgetK > 0 ? texture.recommendedBudgetK : 750
                actions.setQuality(edge, budget, true)
            }
        }
        let budgetK = texture.budgetK < 0 ? texture.recommendedBudgetK : texture.budgetK
        if !auto {
            LayerSlider(
                label: catalog.translate("Resolution"),
                value: texture.refineMm,
                range: 0.05...5.0,
                format: "%.2f mm",
                enabled: enabled,
                onChange: { actions.setQuality($0, texture.budgetK, false) },
                onFinished: actions.commitQuality
            )
            LayerSlider(
                label: catalog.translate("Budget"),
                value: Double(budgetK),
                range: 0.0...4000.0,
                format: "%.0f k",
                enabled: enabled,
                onChange: { actions.setQuality(texture.refineMm, $0.toInt(), false) },
                onFinished: actions.commitQuality
            )
        }
        // estimated_refined_triangles(): only when clearly over, as the estimate runs high.
        let edge = auto ? texture.recommendedRefineMm : texture.refineMm
        let budget = Int64(max(budgetK, 0)) * 1000
        let needed = edge > 0.0 ? toLong(4.0 * texture.paintedAreaMm2 / (edge * edge)) : 0
        if budget > 0 && needed > budget * 5 / 4 {
            Warning(
                text: catalog.format(
                    OrcaText(
                        msgid: "Needs about %1% triangles, budget %2% - the bake will simplify back down and lose detail.",
                        args: [triangleCount(needed), triangleCount(budget)]
                    )
                )
            )
        }
    }
}

/// Kotlin's toLong(): toward zero, NaN as 0, and beyond a Long its MIN_VALUE
/// or MAX_VALUE, where Swift's Int64() traps.
private func toLong(_ value: Double) -> Int64 {
    if value.isNaN { return 0 }
    if value >= Double(Int64.max) { return Int64.max }
    if value <= Double(Int64.min) { return Int64.min }
    return Int64(value)
}

/// Thousands under a million: a 119 k budget shown as "0.1 M" says nothing.
private func triangleCount(_ n: Int64) -> String {
    n >= 1_000_000 ? formatFixed(Double(n) / 1_000_000.0, 1) + " M" : "\((n + 500) / 1000) k"
}

/// What Bake will produce, and which layers it will skip.
private struct BakeNote: View {
    let texture: TextureToolMode
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        Dimmed(note)
    }

    private var note: String {
        let baseFacets = Int64(texture.baseTriangles)
        let baseK = (baseFacets + 500) / 1000
        let baseCount = baseK > 0 ? catalog.format(OrcaText(msgid: "%1% k", args: [String(baseK)])) : String(baseFacets)
        let baseN = baseK > 0 ? baseK * 1000 : baseFacets
        let budgetK = Int64(texture.mesh.budgetK)
        var note = if texture.options.pipelineV2 {
            catalog.format(
                OrcaText(
                    msgid: "Model: %1% triangle - the bake refines to the resolution above, up to its budget",
                    args: [baseCount],
                    msgidPlural: "Model: %1% triangles - the bake refines to the resolution above, up to its budget",
                    count: baseN
                )
            )
        } else if texture.options.pro {
            catalog.format(
                OrcaText(
                    msgid: "Bake moves existing vertices - the model stays at %1% triangle",
                    args: [baseCount],
                    msgidPlural: "Bake moves existing vertices - the model stays at %1% triangles",
                    count: baseN
                )
            )
        } else {
            catalog.format(
                OrcaText(
                    msgid: "Bake result up to ~%1% k triangle",
                    args: [String(baseK + budgetK)],
                    msgidPlural: "Bake result up to ~%1% k triangles",
                    count: (baseK + budgetK) * 1000
                )
            )
        }
        if texture.painted {
            let skipped = texture.layers.filter { !$0.painted }.map { layerName($0.settings, catalog) }
            if skipped.count > 2 {
                note += ", " + catalog.format(
                    OrcaText(
                        msgid: "%1% layer not painted, skipped",
                        args: [String(skipped.count)],
                        msgidPlural: "%1% layers not painted, skipped",
                        count: Int64(skipped.count)
                    )
                )
            } else if !skipped.isEmpty {
                note += ", " + catalog.format(
                    OrcaText(
                        msgid: "%1% not painted, skipped",
                        args: [skipped.joined(separator: ", ")],
                        msgidPlural: "%1% not painted, skipped",
                        count: Int64(skipped.count)
                    )
                )
            }
        }
        return note
    }
}

/// render_texture_library_popup(): the shipped textures and the user's own
/// ("My textures"), each by its picture, with "Import" for an image of one's
/// own and "Remove" under each of the user's.
///
/// iOS: shown while `slot` is set; a swipe down, or a tap beside the dialog,
/// is `actions.pick(nil)`.
private struct TextureLibrarySheet: ViewModifier {
    let slot: Int?
    let library: [TextureLibraryEntry]
    let actions: TextureActions

    func body(content: Content) -> some View {
        content.orcaSheet(value: slot, onDismissRequest: { actions.pick(nil) }, skipPartiallyExpanded: true) { _ in
            TextureLibraryContent(library: library, actions: actions)
        }
    }
}

extension View {
    /// TextureLibrarySheet while `slot` is set.
    ///
    /// iOS: the UV editor shows it too, whose layer's picture opens the library: on Android the
    /// panel alone has it, which is closed meanwhile (docs/android-bugs.md, 28).
    func textureLibrarySheet(
        slot: Int?,
        library: [TextureLibraryEntry],
        actions: TextureActions
    ) -> some View {
        modifier(TextureLibrarySheet(slot: slot, library: library, actions: actions))
    }
}

private struct TextureLibraryContent: View {
    let library: [TextureLibraryEntry]
    let actions: TextureActions
    @State private var importing = false
    @Environment(\.documentReference) private var documentReference
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(catalog.translate("Choose a texture"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .accessibilityAddTraits(.isHeader)
                ForEach([false, true], id: \.self) { user in
                    let entries = library.filter { $0.user == user }
                    if !entries.isEmpty || user {
                        Text(catalog.translate(user ? "My textures" : "Built-in"))
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                            .accessibilityAddTraits(.isHeader)
                        FlowRow(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(entries, id: \.path) { entry in texture(entry) }
                        }
                    }
                }
                Text(catalog.translate("PNG, JPG or BMP - converted to a height map on import. Hover one of yours to remove it."))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
                OrcaButton(catalog.translate("Import"), onClick: { importing = true }, style: .regular)
                    .padding(.bottom, 12)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        // import_custom_texture(): "Images (*.png;*.jpg;*.jpeg;*.bmp)".
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.png, .jpeg, .bmp],
            onCompletion: { result in actions.import((try? result.get()).map { documentReference($0).value }) }
        )
    }

    private func texture(_ entry: TextureLibraryEntry) -> some View {
        VStack(alignment: .center, spacing: 0) {
            Button { actions.choose(entry.path) } label: {
                VStack(alignment: .center, spacing: 0) {
                    Thumbnail(path: entry.path, size: 64)
                    Text(entry.name)
                        .foregroundStyle(theme.colors.text)
                        .font(theme.typography.body12)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(width: 72)
            }
            .buttonStyle(.clickable)
            if entry.user {
                Button { actions.removeUserTexture(entry.path) } label: {
                    Text(catalog.translate("Remove"))
                        .foregroundStyle(theme.colors.textSide)
                        .font(theme.typography.body12)
                }
                .buttonStyle(.clickable)
            }
        }
        .frame(width: 72)
    }
}

/// TextureProjectorFrame: a see-through window over the 3D view showing the
/// active layer's texture, dragged by its body and sized by its corner. Opened
/// centred over the view at about half its size; its rectangle is in the
/// view's pixels, which is where "Apply projection frame" projects through.
struct TextureProjectionFrameOverlay: View {
    private let frame: TextureProjectionFrame
    private let image: String?
    private let onFrame: (TextureProjectionFrame) -> Void
    /// The view's size, which the frame shown keeps within, as Compose's size() does.
    @State private var view = CGSize.zero
    @State private var drag: FrameDrag?
    @Environment(\.displayScale) private var density
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    /// A drag of the frame going on: where it began, how far it has gone, and the rectangle it has made.
    private struct FrameDrag {
        let start: CGPoint
        var translation: CGSize
        var rect: [Double]
    }

    init(frame: TextureProjectionFrame, image: String?, onFrame: @escaping (TextureProjectionFrame) -> Void) {
        self.frame = frame
        self.image = image
        self.onFrame = onFrame
    }

    var body: some View {
        // The 3D view beside the frame keeps its touches.
        Color.clear
            .allowsHitTesting(false)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                view = size
                if frame.rect == nil && size.width > 0 && size.height > 0 {
                    let viewWidth = size.width * density
                    let viewHeight = size.height * density
                    let width = max(160.0, viewWidth / 2.0)
                    let height = max(160.0, viewHeight / 2.0)
                    show([(viewWidth - width) / 2.0, (viewHeight - height) / 2.0, width, height])
                }
            }
            .overlay(alignment: .topLeading) {
                if let rect = frame.rect, rect.count == 4 { window(rect) }
            }
    }

    private func show(_ rect: [Double]) {
        var changed = frame
        changed.rect = rect
        onFrame(changed)
    }

    private func window(_ rect: [Double]) -> some View {
        let least = handleSize * density * 2.0
        return ZStack(alignment: .bottomTrailing) {
            Thumbnail(path: image, size: nil, contentScale: .fillBounds)
                .opacity(Double(frame.opacity) / 255)
            // The corner the frame is sized by.
            theme.colors.accent
                .frame(width: handleSize, height: handleSize)
                .contentShape(Rectangle())
                .gesture(dragged { [$0[0], $0[1], max(least, $0[2] + $1.width), max(least, $0[3] + $1.height)] })
        }
        .frame(width: min(rect[2] / density, view.width), height: min(rect[3] / density, view.height))
        .overlay {
            Rectangle()
                .strokeBorder(theme.colors.accent, lineWidth: 2)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .gesture(dragged { [$0[0] + $1.width, $0[1] + $1.height, $0[2], $0[3]] })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(catalog.translate("Projection frame"))
        .offset(x: rect[0].rounded() / density, y: rect[1].rounded() / density)
    }

    /// detectDragGestures(): `change` gives the rectangle an amount of the
    /// finger's movement, in pixels, makes of the one before.
    ///
    /// iOS: the finger's own movement, in the window: the frame follows it. The
    /// rectangle is kept through the drag, as events may come faster than the
    /// state they change.
    private func dragged(_ change: @escaping (_ rect: [Double], _ amount: CGSize) -> [Double]) -> some Gesture {
        DragGesture(minimumDistance: touchSlop, coordinateSpace: .global)
            .onChanged { value in
                // The slop is no movement of the frame's, as awaitTouchSlop() keeps it back.
                var going = drag.flatMap { $0.start == value.startLocation ? $0 : nil }
                    ?? FrameDrag(start: value.startLocation, translation: value.translation, rect: frame.rect ?? [])
                if going.rect.count != 4 { return }
                let amount = CGSize(
                    width: (value.translation.width - going.translation.width) * density,
                    height: (value.translation.height - going.translation.height) * density
                )
                going.rect = change(going.rect, amount)
                going.translation = value.translation
                drag = going
                show(going.rect)
            }
            .onEnded { _ in drag = nil }
    }
}

private let handleSize: CGFloat = 28

/// ViewConfiguration's touchSlop: 8 dp.
private let touchSlop: CGFloat = 8

/// The ContentScales a texture's picture is drawn with.
enum ThumbnailContentScale { case crop, fit, fillBounds }

/// A texture's picture, read in the background and scaled down to the
/// thumbnail's size; without a `size`, as large as it is offered.
struct Thumbnail: View {
    private let path: String?
    private let size: CGFloat?
    private let contentScale: ThumbnailContentScale
    @State private var image: CGImage?
    @Environment(\.orcaTheme) private var theme

    init(path: String?, size: CGFloat?, contentScale: ThumbnailContentScale = .crop) {
        self.path = path
        self.size = size
        self.contentScale = contentScale
    }

    var body: some View {
        theme.shapes.control
            .fill(theme.colors.border)
            .overlay {
                if let image {
                    let picture = Image(decorative: image, scale: 1).resizable()
                    switch contentScale {
                    case .crop: picture.scaledToFill()
                    case .fit: picture.scaledToFit()
                    case .fillBounds: picture
                    }
                }
            }
            .frame(width: size, height: size)
            .clipped()
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            // produceState(null, path): the picture read last until the next one is.
            .task(id: path) {
                guard let path else {
                    image = nil
                    return
                }
                let read = await Task.detached { decodeThumbnail(path) }.value
                if !Task.isCancelled { image = read }
            }
    }
}

/// BitmapFactory.decodeFile() with inSampleSize: the picture halved while both
/// its sides keep thumbnailPixels; nil for a file that is no image.
private func decodeThumbnail(_ path: String) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
          let bounds = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = bounds[kCGImagePropertyPixelWidth] as? Int,
          let height = bounds[kCGImagePropertyPixelHeight] as? Int else { return nil }
    var sample = 1
    while width / (sample * 2) >= thumbnailPixels && height / (sample * 2) >= thumbnailPixels { sample *= 2 }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: false,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: max(width, height) / sample,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

func layerName(_ settings: TextureLayerSettings, _ catalog: OrcaCatalog) -> String {
    settings.name.ifEmpty(catalog.format(OrcaText(msgid: "Layer %1%", args: [String(settings.slot + 1)])))
}

/// TEXTURE_DISPLACEMENT_MAX_LAYERS
private let maxLayers = 8

private let thumbnailPixels = 128

// MARK: - iOS

/// The long press: iOS's own (UILongPressGestureRecognizer's 0.5 s), as
/// Compose's ViewConfiguration takes Android's.
private let longPressTimeout: TimeInterval = 0.5

/// clickable() of a layer's row: UIKit's tap, as the object list's rows take
/// theirs: SwiftUI's own tap and long press on one row in a scroll view keep
/// the touches from each other.
private struct RowTap: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let onTap: () -> Void

    func makeUIGestureRecognizer(context: Context) -> RowTapRecognizer {
        RowTapRecognizer()
    }

    func updateUIGestureRecognizer(_ recognizer: RowTapRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: RowTapRecognizer, context: Context) {
        if recognizer.state == .ended { onTap() }
    }
}

/// A tap whose finger is up before the press is long, which is RowHold's.
private final class RowTapRecognizer: UITapGestureRecognizer {
    private var down: TimeInterval = 0

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        down = event.timestamp
        super.touchesBegan(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if event.timestamp - down >= longPressTimeout { state = .failed } else { super.touchesEnded(touches, with: event) }
    }
}

/// detectDragGesturesAfterLongPress() of a layer's row: UIKit's long press,
/// which fails when the finger moves past the touch slop before it is long
/// (the window scrolls), and then reports how far down the finger is from
/// where it held the row, until it lifts (`completed`) or the system takes the
/// touch.
private struct RowHold: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let onBegan: () -> Void
    let onChanged: (_ moved: CGFloat) -> Void
    let onEnded: (_ completed: Bool) -> Void

    final class Coordinator {
        var start: CGFloat = 0
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = longPressTimeout
        recognizer.allowableMovement = touchSlop
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let y = context.converter.localLocation.y
        switch recognizer.state {
        case .began:
            context.coordinator.start = y
            onBegan()
        case .changed: onChanged(y - context.coordinator.start)
        case .ended: onEnded(true)
        case .cancelled, .failed: onEnded(false)
        default: break
        }
    }
}
