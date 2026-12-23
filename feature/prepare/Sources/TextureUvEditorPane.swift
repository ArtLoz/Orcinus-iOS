// Port of :feature:prepare TextureUvEditorPane.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Foundation
import ImageIO
import Observation
import RenderScene
import SwiftUI
import UIKit

/// What the UV editor's pane does with its controls and gestures (UVEditorCanvas::Command, its gestures and its callbacks).
final class TextureUvActions: @unchecked Sendable {
    /// The pane's close button (Command::PaneClosed).
    let close: () -> Void
    /// The pane over the lower part of the view, or over all of it.
    let expand: () -> Void
    /// Unwrap, Average scale, Cut, Join, Unjoin, Clear seams, Clear UV edits, the seam angle and "Connect islands" (value).
    let command: (TextureUvCommand, _ value: Double) -> Void
    /// Command::SetBackground: 0 the height map, 1 the checker, 2 the distortion.
    let setBackground: (Int) -> Void
    /// Command::SetSelectMode: 0 islands, 1 vertices, 2 edges.
    let setSelectMode: (Int) -> Void
    let setMarkSeams: (Bool) -> Void
    let setSeamPath: (Bool) -> Void
    let toggleSnap: () -> Void
    /// Command::SelectionChanged: the selected islands and the one picked last.
    let select: (_ selection: [Int], _ primary: Int) -> Void
    /// An island gesture as it goes (`finished` once the fingers let go).
    let drag: (TextureUvDrag, _ finished: Bool) -> Void
    /// A vertex or edge move let go: the unwrapped vertices and their raw uvs, two each.
    let editVertices: (_ vertices: [Int], _ uvs: [Double]) -> Void
    /// Command::PickTexture: the library for the active layer.
    let pickTexture: () -> Void

    init(
        close: @escaping () -> Void = {},
        expand: @escaping () -> Void = {},
        command: @escaping (TextureUvCommand, _ value: Double) -> Void = { _, _ in },
        setBackground: @escaping (Int) -> Void = { _ in },
        setSelectMode: @escaping (Int) -> Void = { _ in },
        setMarkSeams: @escaping (Bool) -> Void = { _ in },
        setSeamPath: @escaping (Bool) -> Void = { _ in },
        toggleSnap: @escaping () -> Void = {},
        select: @escaping (_ selection: [Int], _ primary: Int) -> Void = { _, _ in },
        drag: @escaping (TextureUvDrag, _ finished: Bool) -> Void = { _, _ in },
        editVertices: @escaping (_ vertices: [Int], _ uvs: [Double]) -> Void = { _, _ in },
        pickTexture: @escaping () -> Void = {}
    ) {
        self.close = close
        self.expand = expand
        self.command = command
        self.setBackground = setBackground
        self.setSelectMode = setSelectMode
        self.setMarkSeams = setMarkSeams
        self.setSeamPath = setSeamPath
        self.toggleSnap = toggleSnap
        self.select = select
        self.drag = drag
        self.editVertices = editVertices
        self.pickTexture = pickTexture
    }
}

// The arithmetic of the pane (UVEditorCanvas and the gizmo's island placement), shared with the model's views.

extension TextureUvFile {
    /// island_group_of(), as the engine resolved it per island.
    fileprivate func groupOf(_ island: Int) -> Int { (0..<islandCount).contains(island) ? groups[island] : island }
}

/// build_island_move_set(): what an island gesture moves - for a move, the
/// selection with every island joined to it and the island picked; for a
/// turn or a scale, the island alone.
func textureUvMoveSet(_ pane: TextureUvFile, _ primary: Int, _ selection: [Int], _ move: Bool) -> Set<Int> {
    if !move { return [primary] }
    var set: Set<Int> = []
    for seed in selection.isEmpty ? [primary] : selection {
        if seed < 0 { continue }
        set.insert(seed)
        let group = pane.groupOf(seed)
        for c in 0..<pane.islandCount where pane.groupOf(c) == group { set.insert(c) }
    }
    if primary >= 0 { set.insert(primary) }
    return set
}

/// uv_editor_island_transforms() of `island`: its hand placement
/// (island_transform_matrix(), with `drag` applied as on_island_edited() would
/// apply it) and then the layer's tiling and rotation and offset, as a 2 x 3
/// affine, row-major (m00 m01 m02 m10 m11 m12).
func textureUvTransform(_ pane: TextureUvFile, _ island: Int, _ settings: TextureLayerSettings, _ drag: TextureUvDrag?, _ moved: Set<Int>) -> [Float] {
    let p = island * TextureUvFile.placementFloats
    let cx = Double(pane.placements[p])
    let cy = Double(pane.placements[p + 1])
    var ox = Double(pane.placements[p + 2])
    var oy = Double(pane.placements[p + 3])
    var rotation = Double(pane.placements[p + 4])
    var scale = Double(pane.placements[p + 5])
    if let drag, moved.contains(island) {
        ox += drag.offsetU
        oy += drag.offsetV
        if island == drag.island {
            rotation += drag.rotation
            scale = min(max(scale * drag.scale, 0.001), 1000.0)
        }
    }
    // uv -> centre + R*S*(uv - centre) + offset.
    let rad = rotation * Double.pi / 180.0
    let cs = cos(rad) * scale
    let sn = sin(rad) * scale
    let tx = cx + ox - (cs * cx - sn * cy)
    let ty = cy + oy - (sn * cx + cs * cy)
    // Then the layer's own scale (1 / tile size) and rotation, and its offset.
    let uvScale = settings.tileSize > 1e-6 ? 1.0 / settings.tileSize : 1.0
    let r = settings.rotation * Double.pi / 180.0
    let ucs = cos(r) * uvScale
    let usn = sin(r) * uvScale
    return [
        Float(ucs * cs - usn * sn),
        Float(-ucs * sn - usn * cs),
        Float(ucs * tx - usn * ty + settings.offsetU),
        Float(usn * cs + ucs * sn),
        Float(-usn * sn + ucs * cs),
        Float(usn * tx + ucs * ty + settings.offsetV),
    ]
}

/// on_island_edited()'s live island delta: the picked island's transform with
/// the gesture over the one the fast view's mesh was made with
/// (F_current * F_baked^-1), row-major.
func textureUvDragDelta(_ pane: TextureUvFile, _ settings: TextureLayerSettings, _ drag: TextureUvDrag) -> [Float]? {
    if !(0..<pane.islandCount).contains(drag.island) { return nil }
    let moved = textureUvMoveSet(pane, drag.island, drag.selection, drag.rotation == 0.0 && drag.scale == 1.0)
    let current = textureUvTransform(pane, drag.island, settings, drag, moved)
    let baked = textureUvTransform(pane, drag.island, settings, nil, [])
    let det = baked[0] * baked[4] - baked[1] * baked[3]
    if abs(det) < 1e-12 { return nil }
    // The inverse of the baked affine.
    let i00 = baked[4] / det
    let i01 = -baked[1] / det
    let i10 = -baked[3] / det
    let i11 = baked[0] / det
    let i02 = -(i00 * baked[2] + i01 * baked[5])
    let i12 = -(i10 * baked[2] + i11 * baked[5])
    return [
        current[0] * i00 + current[1] * i10,
        current[0] * i01 + current[1] * i11,
        current[0] * i02 + current[1] * i12 + current[2],
        current[3] * i00 + current[4] * i10,
        current[3] * i01 + current[4] * i11,
        current[3] * i02 + current[4] * i12 + current[5],
    ]
}

/// uv_delta_to_unwrap(): a delta in texture uv back into the unwrap's millimetres (unwrap = tiling * R^-1(delta)).
private func uvDeltaToUnwrap(_ du: Float, _ dv: Float, _ settings: TextureLayerSettings) -> (first: Double, second: Double) {
    let tiling = abs(settings.tileSize) > 1e-6 ? settings.tileSize : 1.0
    let rad = settings.rotation * Double.pi / 180.0
    let cs = cos(rad)
    let sn = sin(rad)
    return ((Double(du) * cs + Double(dv) * sn) * tiling, (-Double(du) * sn + Double(dv) * cs) * tiling)
}

/// A translated message's lead: the part a phone's pane shows of a desktop line that goes on about keys and the mouse.
private func lead(_ text: String) -> String { text.substringBefore("  |  ") }

/// The name of a tool from its desktop tooltip, "Name - what it does".
private func toolName(_ text: String) -> String { text.substringBefore(" - ") }

/// UVEditorCanvas::Gesture, as a finger works it.
private enum UvGesture { case none, pan, moveIsland, turnIsland, moveVertex, moveEdge }

/// UVEditorPanel for a touch screen: a header with the active layer (a tap on
/// it opens the texture library), its tile, Unwrap (marked while out of
/// date), and the pane's size and close; the seam angle and "Connect
/// islands"; a strip of the background (height map, checker, distortion),
/// the selection mode, the seam marking, the island tools, Clear UV edits,
/// Snap and the framing; the canvas (UVEditorCanvas); and the status line
/// with the unwrap's islands and faces. A tool that cannot be used now is
/// faded, and a tap on it says why in the status line.
struct TextureUvEditorPane: View {
    private let texture: TextureToolMode
    private let actions: TextureUvActions
    /// Why a faded tool cannot be used, said in the status line once it is tapped.
    @State private var hint: String?
    @State private var frameRequests = 0
    /// The seam angle under the finger, and the engine's it was moved from: remember(angle).
    @State private var movedAngle: (from: Float, shown: Float)?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(texture: TextureToolMode, actions: TextureUvActions) {
        self.texture = texture
        self.actions = actions
    }

    var body: some View {
        if let editor = texture.uvEditor {
            let pane = editor.pane
            let layer = texture.unwrapLayer ? texture.active : nil
            let hasLayer = pane?.hasLayer == true && layer != nil
            let hasIslands = hasLayer && editor.hasIslands
            let noLayer = hasLayer
                ? nil
                : catalog.translate("The pane follows the active texture layer, and that layer has to be mapped with Unwrap (LSCM). Add a layer and set its Mapping to Unwrap.")
            VStack(alignment: .leading, spacing: 0) {
                header(editor, layer, noLayer)
                settings(pane, hasLayer, noLayer)
                tools(editor, hasIslands, noLayer)
                // ---- the canvas and the status line: what the finger does, and the unwrap's summary ----
                UvCanvas(
                    editor: editor,
                    pane: hasIslands ? pane : nil,
                    settings: layer?.settings,
                    background: background,
                    frameRequests: frameRequests,
                    actions: actions,
                    note: hint ?? idle(hasLayer, hasIslands),
                    stats: stats(pane),
                    onInteract: { hint = nil }
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(theme.colors.canvasPanel)
        }
    }

    private var background: Int {
        switch texture.shadedView {
        case .checker: 1
        case .distortion: 2
        default: 0
        }
    }

    private func idle(_ hasLayer: Bool, _ hasIslands: Bool) -> String? {
        if hasIslands { return nil }
        return catalog.translate(
            hasLayer ? "Paint the area on the model, then press Unwrap" : "Pick Unwrap as a texture layer's mapping to edit its UVs here"
        )
    }

    private func stats(_ pane: TextureUvFile?) -> String? {
        guard let pane, pane.unwrapped else { return nil }
        let islands = OrcaText(msgid: "%d island", args: [String(pane.islandCount)], msgidPlural: "%d islands", count: Int64(pane.islandCount))
        let faces = OrcaText(msgid: "%s face", args: [String(pane.faceCount)], msgidPlural: "%s faces", count: Int64(pane.faceCount))
        return catalog.format(islands) + ", " + catalog.format(faces)
    }

    private func tool(_ label: String, on: Bool, unavailable: String?, onClick: @escaping () -> Void) -> some View {
        OrcaButton(
            label,
            onClick: {
                if let unavailable {
                    hint = unavailable
                } else {
                    hint = nil
                    onClick()
                }
            },
            style: on ? .confirm : .regular,
            size: .compact
        )
        .opacity(unavailable != nil ? 0.45 : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // ---- header: the layer being edited and Unwrap ----
    private func header(_ editor: TextureUvEditorMode, _ layer: TextureLayerState?, _ noLayer: String?) -> some View {
        let colors = theme.colors
        let stale = editor.pane?.stale == true
        return HStack(alignment: .center, spacing: 6) {
            Button {
                if let noLayer { hint = noLayer } else { actions.pickTexture() }
            } label: {
                HStack(alignment: .center, spacing: 6) {
                    Thumbnail(path: layer?.image?.value, size: 28)
                    Text(layer.map { layerName($0.settings, catalog) } ?? catalog.translate("No layer mapped with Unwrap"))
                        .foregroundStyle(colors.onCanvasPanel)
                        .font(theme.typography.head12)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // weight(1f): measured after the rest, which keeps its width.
            .layoutPriority(-1)
            if let layer {
                Text(catalog.format(OrcaText(msgid: "%.1f mm tile", args: [localeFixed(layer.settings.tileSize, 1, locale)])))
                    .foregroundStyle(colors.textDimmed)
                    .font(theme.typography.body12)
            }
            // The unwrap is out of date: the paint, the seams or the seam angle changed since it was made.
            tool(catalog.translate("Unwrap") + (stale ? " •" : ""), on: stale, unavailable: noLayer) {
                actions.command(.unwrap, 0.0)
            }
            OrcaIconButton(
                .dropDown,
                contentDescription: editor.expanded ? PrepareStrings.paintingCollapse : PrepareStrings.paintingExpand,
                onClick: actions.expand,
                tint: colors.onCanvasPanel
            )
            .rotationEffect(.degrees(editor.expanded ? 0 : 180))
            OrcaIconButton(.notificationClose, contentDescription: catalog.translate("Close"), onClick: actions.close, tint: nil)
        }
    }

    // ---- settings: what the next Unwrap will do ----
    private func settings(_ pane: TextureUvFile?, _ hasLayer: Bool, _ noLayer: String?) -> some View {
        let angle = pane?.seamAngle ?? 40
        let shown = movedAngle.flatMap { $0.from == angle ? $0.shown : nil } ?? angle
        return HStack(alignment: .center, spacing: 0) {
            PaintingSlider(
                label: catalog.translate("Seam angle"),
                value: shown,
                range: 5...90,
                text: "\(shown.rounded().toInt())°",
                onChange: { movedAngle = (angle, $0.rounded()) },
                enabled: hasLayer,
                onFinished: {
                    if shown.rounded() != angle.rounded() { actions.command(.seamAngle, Double(shown)) }
                }
            )
            .frame(maxWidth: .infinity)
            .onChange(of: angle) { movedAngle = nil }
            PaintingCheck(text: catalog.translate("Connect islands"), checked: pane?.connectIslands ?? true) { on in
                if hasLayer { actions.command(.connectIslands, on ? 1.0 : 0.0) } else { hint = noLayer }
            }
            .frame(width: connectWidth)
        }
    }

    // ---- the tool strip ----
    private func tools(_ editor: TextureUvEditorMode, _ hasIslands: Bool, _ noLayer: String?) -> some View {
        let pane = editor.pane
        let notUnwrapped = noLayer ?? (hasIslands ? nil : catalog.translate("Press Unwrap first - there are no islands to work on yet."))
        let noIsland = notUnwrapped
            ?? (editor.selectMode != 0 || editor.primary < 0 ? catalog.translate("Click an island on the canvas first, in Island mode.") : nil)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 4) {
                Group {
                    let backgrounds = [
                        "Height map - show the layer's texture under the islands",
                        "Checker - a test grid; squares stay square where the unwrap does not stretch",
                        "Distortion - color each island by how much the unwrap stretches it",
                    ]
                    ForEach(backgrounds.indices, id: \.self) { index in
                        tool(toolName(catalog.translate(backgrounds[index])), on: background == index, unavailable: noLayer) { actions.setBackground(index) }
                    }
                    ToolDivider()
                    let modes = [
                        "Island - work on whole islands. Click one to select it, then drag to move it, right-drag to rotate it, or press R to rotate and S to scale with the mouse (click or Enter to confirm, Esc to cancel).",
                        "Vertex - drag vertices to reshape an island by hand; Shift adds to the selection, Ctrl toggles one in or out of it.",
                        "Edge - drag edges to reshape an island by hand; Shift adds to the selection, Ctrl toggles one in or out of it.",
                    ]
                    ForEach(modes.indices, id: \.self) { index in
                        tool(toolName(catalog.translate(modes[index])), on: editor.selectMode == index, unavailable: notUnwrapped) { actions.setSelectMode(index) }
                    }
                    ToolDivider()
                }
                Group {
                    tool(
                        toolName(
                            catalog.translate(
                                "Mark seams - click edges on the model to cut the unwrap along them. The edge under the cursor is highlighted yellow; click to mark it red, click a red edge again to unmark it. Painting is paused while this is on."
                            )
                        ),
                        on: editor.markSeams,
                        unavailable: noLayer
                    ) { actions.setMarkSeams(!editor.markSeams) }
                    tool(
                        toolName(
                            catalog.translate(
                                "Path - instead of clicking every edge, click a start point and then an end point: the whole shortest path between them is seamed at once. Available while marking seams."
                            )
                        ),
                        on: editor.seamPath,
                        unavailable: noLayer
                            ?? (editor.markSeams ? nil : catalog.translate("Turn Mark seams on first - Path is a quicker way of marking them."))
                    ) { actions.setSeamPath(!editor.seamPath) }
                    tool(
                        toolName(catalog.translate("Clear seams - remove every seam marked on this layer")),
                        on: false,
                        unavailable: noLayer ?? (pane?.hasSeams == true ? nil : catalog.translate("No seams are marked on this layer."))
                    ) { actions.command(.clearSeams, 0.0) }
                    ToolDivider()
                }
                Group {
                    tool(toolName(catalog.translate("Average scale - give every island the same texel density")), on: false, unavailable: notUnwrapped) {
                        actions.command(.averageScale, 0.0)
                    }
                    tool(toolName(catalog.translate("Cut - split the selected island across its long axis")), on: false, unavailable: noIsland) {
                        actions.command(.cut, 0.0)
                    }
                    tool(
                        toolName(catalog.translate("Join - unfold the selected island onto its nearest neighbour along their shared edge")),
                        on: false,
                        unavailable: noIsland
                    ) { actions.command(.join, 0.0) }
                    tool(toolName(catalog.translate("Unjoin - send the selected island back to its own packed position")), on: false, unavailable: noIsland) {
                        actions.command(.unjoin, 0.0)
                    }
                    ToolDivider()
                }
                Group {
                    tool(
                        toolName(
                            catalog.translate("Clear UV edits - discard all manual vertex/edge moves and return the unwrap to its automatic shape")
                        ),
                        on: false,
                        unavailable: noLayer
                            ?? (pane?.hasUvEdits == true ? nil : catalog.translate("No islands have been reshaped by hand, so there is nothing to discard."))
                    ) { actions.command(.clearUvEdits, 0.0) }
                    tool(
                        toolName(catalog.translate("Snap - stick islands together when dragging one against another")),
                        on: editor.snap,
                        unavailable: notUnwrapped
                    ) { actions.toggleSnap() }
                    tool(
                        catalog.translate(
                            "Frame all islands, fitting every one of them in view (Home or F).\nElsewhere on the canvas: scroll to zoom around the cursor, and middle-drag - or drag empty space - to pan."
                        ).substringBefore(","),
                        on: false,
                        unavailable: notUnwrapped
                    ) { frameRequests += 1 }
                }
            }
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The room "Connect islands" takes beside the seam angle.
private let connectWidth: CGFloat = 150

private struct ToolDivider: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        theme.colors.border
            .frame(width: 1, height: 24)
            .padding(.horizontal, 2)
    }
}

/// UVEditorCanvas: the islands over the texture they sample, which a finger
/// picks, moves, and with two fingers turns and scales (an island held under
/// the first finger) or zooms and pans the canvas (elsewhere); in Vertex and
/// Edge mode the finger picks and drags the islands' vertices and outline
/// edges. A tap picks one, holding it a moment adds it to the selection or
/// takes it out (Ctrl click), a tap on empty space clears the selection.
///
/// iOS: a trackpad's pinch and twist do what two fingers do there, and a
/// wheel or a trackpad's scroll zooms about the pointer, as the canvas's
/// on_mouse() does.
private struct UvCanvas: View {
    let editor: TextureUvEditorMode
    let pane: TextureUvFile?
    let settings: TextureLayerSettings?
    let background: Int
    let frameRequests: Int
    let actions: TextureUvActions
    let note: String?
    let stats: String?
    let onInteract: () -> Void
    @State private var canvas = UvCanvasState()
    @State private var canvasSize = CGSize.zero
    @State private var heightImage: CGImage?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let geometry = pane != nil ? editor.geometry : nil
        let unwrap = canvas.unwrap(geometry)
        let current = Snapshot(editor: editor, pane: pane, settings: settings, transforms: canvas.transforms(pane, settings, editor.drag), unwrap: unwrap)
        let frame = UvFrame(
            state: current,
            // A vertex dragged moved the uvs in place, which redraw tells.
            redraw: unwrap?.redraw ?? 0,
            image: background == 1 ? checkerImage : heightImage,
            background: background,
            panX: canvas.panX,
            panY: canvas.panY,
            zoom: canvas.zoom,
            gesture: canvas.gesture,
            dialDegrees: canvas.dialDegrees,
            selVertices: unwrap?.selVertices ?? [],
            selEdges: unwrap?.selEdges ?? [],
            pixel: 1 / displayScale
        )
        VStack(spacing: 0) {
            Canvas { context, size in frame.draw(&context, size, canvas) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .overlay { UvTouches(canvas: canvas, current: current, actions: actions, onInteract: onInteract) }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { canvasSize = $0 }
            HStack(alignment: .center, spacing: 0) {
                Text(status(unwrap))
                    .foregroundStyle(theme.colors.textDimmed)
                    .font(theme.typography.body12)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // weight(1f): measured after the unwrap's summary.
                    .layoutPriority(-1)
                if let stats {
                    Text(stats)
                        .foregroundStyle(theme.colors.textDimmed)
                        .font(theme.typography.body12)
                        .padding(.leading, 6)
                }
            }
            .padding(.top, 4)
        }
        // produceState(null, editor.background): the image read last until the next one is.
        .task(id: editor.background) {
            guard let path = editor.background?.value else {
                heightImage = nil
                return
            }
            let image = await Task.detached { decodeImage(path) }.value
            if !Task.isCancelled { heightImage = image }
        }
        // fit_view_to_content(): framed when a patch first appears (not when one is unwrapped anew), and on Frame.
        .onChange(of: FrameKey(shown: geometry != nil, requests: frameRequests, size: canvasSize), initial: true) {
            if canvasSize == .zero { return }
            let (lo, hi) = current.framedBounds()
            let aspect = Float(canvasSize.width) / max(1, Float(canvasSize.height))
            let halfX = 0.5 * (hi.x - lo.x)
            let halfY = 0.5 * (hi.y - lo.y)
            canvas.panX = 0.5 * (lo.x + hi.x)
            canvas.panY = 0.5 * (lo.y + hi.y)
            canvas.zoom = max(1.1 * max(halfX / max(aspect, 1), halfY * min(aspect, 1)), 0.05)
        }
    }

    /// The status line (update_status()), by the gesture and the selection.
    private func status(_ unwrap: UvUnwrap?) -> String {
        if let note { return note }
        switch canvas.gesture {
        case .moveIsland:
            return lead(catalog.translate("Moving island  |  release to drop, Esc to cancel"))
        case .turnIsland:
            let degrees = String(canvas.dialDegrees.rounded().toInt())
            return lead(catalog.format(OrcaText(msgid: "Rotating island: %d°  |  Shift = snap 15°, click to confirm, Esc to cancel", args: [degrees])))
        case .moveVertex:
            return lead(catalog.translate("Moving vertex  |  release to drop"))
        case .moveEdge:
            return lead(catalog.translate("Moving edge  |  release to drop"))
        case .pan:
            return catalog.translate("Panning")
        case .none:
            return idleStatus(unwrap)
        }
    }

    private func idleStatus(_ unwrap: UvUnwrap?) -> String {
        let vertices = unwrap?.selVertices.count ?? 0
        let edges = unwrap?.selEdges.count ?? 0
        let selected = editor.selection.count
        let text = switch editor.selectMode {
        case 1:
            if vertices > 1 {
                counted(
                    "%d vertex selected  |  drag = move together, Shift/Ctrl click = add/remove",
                    "%d vertices selected  |  drag = move together, Shift/Ctrl click = add/remove",
                    vertices
                )
            } else {
                lead(catalog.translate("Vertex mode: drag a vertex to reshape  |  Shift/Ctrl click = multi-select, wheel = zoom, Home = frame"))
            }
        case 2:
            if edges > 1 {
                counted(
                    "%d edge selected  |  drag = move together, Shift/Ctrl click = add/remove",
                    "%d edges selected  |  drag = move together, Shift/Ctrl click = add/remove",
                    edges
                )
            } else {
                lead(catalog.translate("Edge mode: drag an island edge to reshape  |  Shift/Ctrl click = multi-select, wheel = zoom, Home = frame"))
            }
        default:
            if selected > 1 {
                counted(
                    "%d island selected  |  drag = move together, Shift/Ctrl click = add/remove, R/S = rotate/scale primary",
                    "%d islands selected  |  drag = move together, Shift/Ctrl click = add/remove, R/S = rotate/scale primary",
                    selected
                )
            } else if editor.primary >= 0 {
                lead(
                    catalog.format(
                        OrcaText(
                            msgid: "Island %d selected  |  drag = move, R = rotate, S = scale, Shift/Ctrl click = multi-select, Home = frame",
                            args: [String(editor.primary + 1)]
                        )
                    )
                )
            } else {
                lead(
                    catalog.translate("Click an island to select  |  Shift/Ctrl click = multi-select, wheel = zoom, middle-drag = pan, Home = frame all")
                )
            }
        }
        return text + (editor.snap ? catalog.translate("  |  snap ON") : "")
    }

    private func counted(_ msgid: String, _ msgidPlural: String, _ count: Int) -> String {
        lead(catalog.format(OrcaText(msgid: msgid, args: [String(count)], msgidPlural: msgidPlural, count: Int64(count))))
    }
}

/// The keys of the framing's LaunchedEffect.
private struct FrameKey: Equatable {
    let shown: Bool
    let requests: Int
    let size: CGSize
}

/// BitmapFactory.decodeFile(), nil for a file that is no image.
private func decodeImage(_ path: String) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
}

/// What the canvas remembers.
@MainActor
@Observable
private final class UvCanvasState {
    // m_pan and m_zoom: the uv point at the centre and the half extent across the shorter edge.
    var panX: Float = 0.5
    var panY: Float = 0.5
    var zoom: Float = 0.75
    var gesture = UvGesture.none
    var dialDegrees: Float = 0

    // The remember(key) values, which the body asks for: made again when their keys change.
    @ObservationIgnored private var unwrap: UvUnwrap?
    @ObservationIgnored private var placed: (pane: TextureUvFile, settings: TextureLayerSettings, drag: TextureUvDrag?, transforms: [Float])?
    @ObservationIgnored private var mirrored: (image: CGImage, tile: CGImage)?

    /// remember(geometry)
    func unwrap(_ geometry: TextureUvGeometry?) -> UvUnwrap? {
        if unwrap?.islands.geometry !== geometry { unwrap = geometry.map(UvUnwrap.init) }
        return unwrap
    }

    /// remember(pane, settings, drag): every island's transform, six floats each.
    func transforms(_ pane: TextureUvFile?, _ settings: TextureLayerSettings?, _ drag: TextureUvDrag?) -> [Float] {
        guard let pane, let settings else { return [] }
        if let placed, placed.pane === pane, placed.settings == settings, placed.drag == drag { return placed.transforms }
        let moved = drag.map { textureUvMoveSet(pane, $0.island, $0.selection, $0.rotation == 0.0 && $0.scale == 1.0) } ?? []
        let transforms = (0..<pane.islandCount).flatMap { textureUvTransform(pane, $0, settings, drag, moved) }
        placed = (pane, settings, drag, transforms)
        return transforms
    }

    /// The image with its mirror images, two by two: a tile of Shader.TileMode.MIRROR.
    func mirrored(_ image: CGImage) -> CGImage {
        if let mirrored, mirrored.image === image { return mirrored.tile }
        let tile = mirroredTile(image) ?? image
        mirrored = (image, tile)
        return tile
    }
}

/// What the canvas remembers of an unwrap (its remember(geometry) values).
@MainActor
@Observable
private final class UvUnwrap {
    /// The islands of the unwrap, bucketed for picking and drawing (set_islands()).
    @ObservationIgnored let islands: UvIslands
    /// The uvs a vertex edit moves live, two each.
    @ObservationIgnored var uvs: [Float]
    var redraw = 0
    var selVertices: [Int] = []
    var selEdges: [Pair<Int, Int>] = []

    init(_ geometry: TextureUvGeometry) {
        islands = UvIslands(geometry)
        uvs = geometry.uvs
    }
}

/// A finger in an event, as Compose's PointerInputChange, in the canvas's points.
private struct UvFinger {
    let id: ObjectIdentifier
    var position: SIMD2<Float>
    var previousPosition: SIMD2<Float>
    var pressed = true
    var previousPressed = false

    /// Down before the event and after it.
    var held: Bool { pressed && previousPressed }
}

/// The canvas's pointerInput(geometry, editor.selectMode) { awaitEachGesture { } }.
///
/// iOS: the gesture's coroutine turned inside out: what it holds between two
/// events is `Held`, and UIKit's touches come in one event at a time.
@MainActor
private final class UvGestures {
    private let canvas: UvCanvasState
    /// rememberUpdatedState()
    private var current: Snapshot
    private var actions: TextureUvActions
    private var onInteract: () -> Void
    private var held: Held?

    /// A gesture from the first finger down to the last one up.
    private struct Held {
        let state: Snapshot
        let mode: Int
        let hitIsland: Int
        let hitVertex: Int
        let hitEdge: Pair<Int, Int>?
        let firstTime: Int64
        var lastUv: SIMD2<Float>
        var lastTime: Int64
        var travelled: Float = 0
        var islandDrag: TextureUvDrag?
        var vertexMoved = false
        var twoFingers = false
    }

    init(_ canvas: UvCanvasState, _ current: Snapshot, _ actions: TextureUvActions, _ onInteract: @escaping () -> Void) {
        self.canvas = canvas
        self.current = current
        self.actions = actions
        self.onInteract = onInteract
    }

    func update(_ current: Snapshot, _ actions: TextureUvActions, _ onInteract: @escaping () -> Void) {
        // pointerInput's keys: a gesture going on under others is dropped where it is.
        if self.current.unwrap !== current.unwrap || self.current.editor.selectMode != current.editor.selectMode { held = nil }
        self.current = current
        self.actions = actions
        self.onInteract = onInteract
    }

    private func view(_ size: CGSize) -> UvView {
        UvView(width: Float(size.width), height: Float(size.height), panX: canvas.panX, panY: canvas.panY, zoom: canvas.zoom)
    }

    /// The gesture begun at `position`: what the finger came down on.
    private func begin(_ position: SIMD2<Float>, _ time: Int64, _ size: CGSize) {
        onInteract()
        let view = view(size)
        let state = current
        let start = view.toUv(position)
        let mode = state.editor.selectMode
        // What the finger came down on, picked as island_at(), vertex_at() and edge_at() pick.
        held = Held(
            state: state,
            mode: mode,
            hitIsland: mode == 0 ? state.islandAt(start.x, start.y) : -1,
            hitVertex: mode == 1 ? state.vertexAt(start.x, start.y, view.uvPerPx * snapPx) : -1,
            hitEdge: mode == 2 ? state.edgeAt(start.x, start.y, view.uvPerPx * snapPx) : nil,
            firstTime: time,
            lastUv: start,
            lastTime: time
        )
    }

    /// An event of the canvas's fingers.
    func handle(_ fingers: [UvFinger], _ time: Int64, _ size: CGSize) {
        guard held != nil else {
            // awaitFirstDown()
            if let first = fingers.first, fingers.allSatisfy({ $0.pressed && !$0.previousPressed }) { begin(first.position, time, size) }
            return
        }
        held?.lastTime = time
        let down = fingers.filter(\.pressed)
        if down.isEmpty {
            finish(size)
        } else if down.count >= 2 {
            twoFingers(calculateRotation(fingers), calculateZoom(fingers), calculatePan(fingers), calculateCentroid(fingers), size)
        } else {
            oneFinger(down[0], size)
        }
    }

    private func twoFingers(_ turn: Float, _ scale: Float, _ pan: SIMD2<Float>, _ centroid: SIMD2<Float>?, _ size: CGSize) {
        guard var held else { return }
        defer { self.held = held }
        held.twoFingers = true
        let selection = held.state.editor.selection
        // An island held under the first finger, already selected, turns and scales; elsewhere the canvas zooms.
        let islandDragNow = held.islandDrag
            ?? (held.hitIsland >= 0 && selection.contains(held.hitIsland) ? TextureUvDrag(island: held.hitIsland, selection: selection) : nil)
        if var next = islandDragNow, held.mode == 0 {
            // Turned and scaled about its own centre, the island alone (RotateIsland and ScaleIslandModal).
            next.rotation += Double(turn)
            next.scale *= Double(scale)
            held.islandDrag = next
            canvas.gesture = .turnIsland
            canvas.dialDegrees = held.state.rotationOf(next.island) + Float(next.rotation)
            actions.drag(next, false)
        } else if let centroid {
            // Zoom about the fingers, not the view centre; then follow them.
            canvas.gesture = .pan
            zoom(1 / scale, centroid, size)
            let k = view(size).uvPerPx
            canvas.panX -= pan.x * k
            canvas.panY -= pan.y * k
        }
    }

    /// m_zoom times `factor`, with the uv under `position` kept there.
    private func zoom(_ factor: Float, _ position: SIMD2<Float>, _ size: CGSize) {
        let before = view(size).toUv(position)
        canvas.zoom = min(max(canvas.zoom * factor, 0.001), 5000)
        let after = view(size).toUv(position)
        canvas.panX += before.x - after.x
        canvas.panY += before.y - after.y
    }

    private func oneFinger(_ change: UvFinger, _ size: CGSize) {
        guard var held else { return }
        defer { self.held = held }
        let delta = change.position - change.previousPosition
        held.travelled += length(delta)
        if held.twoFingers || held.travelled < touchSlop && canvas.gesture == .none { return }
        let v = view(size)
        let now = v.toUv(change.position)
        let du = now.x - held.lastUv.x
        let dv = now.y - held.lastUv.y
        if held.mode == 0 && held.hitIsland >= 0 {
            if canvas.gesture == .none {
                // A plain drag keeps the selection when the island is in it, else it is the island alone.
                let chosen = held.state.editor.selection
                let selection = chosen.contains(held.hitIsland) ? chosen : [held.hitIsland]
                actions.select(selection, held.hitIsland)
                held.islandDrag = TextureUvDrag(island: held.hitIsland, selection: selection)
                canvas.gesture = .moveIsland
            }
            if let s = current.settings, var next = held.islandDrag {
                let moved = uvDeltaToUnwrap(du, dv, s)
                next.offsetU += moved.first
                next.offsetV += moved.second
                held.islandDrag = next
                actions.drag(next, false)
            }
        } else if held.mode == 1 && held.hitVertex >= 0, let unwrap = held.state.unwrap {
            if canvas.gesture == .none {
                if !unwrap.selVertices.contains(held.hitVertex) { unwrap.selVertices = [held.hitVertex] }
                canvas.gesture = .moveVertex
            }
            for vertex in unwrap.selVertices { held.state.moveVertexRaw(vertex, du, dv) }
            held.vertexMoved = true
            unwrap.redraw += 1
        } else if held.mode == 2, let hitEdge = held.hitEdge, let unwrap = held.state.unwrap {
            if canvas.gesture == .none {
                if !unwrap.selEdges.contains(hitEdge) { unwrap.selEdges = [hitEdge] }
                canvas.gesture = .moveEdge
            }
            for vertex in endpoints(unwrap.selEdges) { held.state.moveVertexRaw(vertex, du, dv) }
            held.vertexMoved = true
            unwrap.redraw += 1
        } else {
            canvas.gesture = .pan
            canvas.panX -= delta.x * v.uvPerPx
            canvas.panY -= delta.y * v.uvPerPx
        }
        held.lastUv = now
    }

    /// end_gesture()
    private func finish(_ size: CGSize) {
        guard let held else { return }
        self.held = nil
        let gesture = canvas.gesture
        switch gesture {
        case .moveIsland, .turnIsland:
            if var result = held.islandDrag {
                // end_gesture(): a move sticks to a neighbour it was dropped against.
                if gesture == .moveIsland && current.editor.snap, let s = current.settings,
                   let stick = current.snapCorrection(result, view(size).uvPerPx * snapPx) {
                    let moved = uvDeltaToUnwrap(stick.x, stick.y, s)
                    result.offsetU += moved.first
                    result.offsetV += moved.second
                }
                actions.drag(result, true)
            }
        case .moveVertex, .moveEdge:
            if held.vertexMoved, let unwrap = current.unwrap {
                let moving = gesture == .moveVertex ? unwrap.selVertices : endpoints(unwrap.selEdges)
                actions.editVertices(moving, moving.flatMap { [Double(unwrap.uvs[$0 * 2]), Double(unwrap.uvs[$0 * 2 + 1])] })
            }
        case .none:
            // A tap: plain replaces, held toggles (Ctrl click); on empty space it clears.
            if !held.twoFingers { tap(held, toggle: held.lastTime - held.firstTime >= longPressTimeoutMillis) }
        case .pan:
            break
        }
        canvas.gesture = .none
    }

    private func tap(_ held: Held, toggle: Bool) {
        switch held.mode {
        case 0:
            let selection = held.state.editor.selection
            let hit = held.hitIsland
            if hit < 0 {
                if !toggle { actions.select([], -1) }
            } else if toggle, let at = selection.firstIndex(of: hit) {
                var rest = selection
                rest.remove(at: at)
                actions.select(rest, rest.last ?? -1)
            } else if toggle {
                actions.select(selection + [hit], hit)
            } else if selection.contains(hit) {
                actions.select(selection, hit)
            } else {
                actions.select([hit], hit)
            }
        case 1:
            guard let unwrap = held.state.unwrap else { return }
            Self.pick(held.hitVertex < 0 ? nil : held.hitVertex, toggle, &unwrap.selVertices)
        default:
            guard let unwrap = held.state.unwrap else { return }
            Self.pick(held.hitEdge, toggle, &unwrap.selEdges)
        }
    }

    /// A tap on a vertex or an edge, or on none.
    private static func pick<T: Equatable>(_ hit: T?, _ toggle: Bool, _ selection: inout [T]) {
        guard let hit else {
            if !toggle { selection = [] }
            return
        }
        if toggle, let at = selection.firstIndex(of: hit) {
            selection.remove(at: at)
        } else if toggle {
            selection.append(hit)
        } else if !selection.contains(hit) {
            selection = [hit]
        }
    }

    /// The vertices of the edges, each once.
    private func endpoints(_ edges: [Pair<Int, Int>]) -> [Int] {
        var seen: Set<Int> = []
        return edges.flatMap { [$0.first, $0.second] }.filter { seen.insert($0).inserted }
    }

    // iOS: a trackpad's pinch and twist, a gesture of two fingers at the pointer, while no finger is down.

    func trackpadBegan(_ position: SIMD2<Float>, _ size: CGSize) {
        if held != nil { return }
        begin(position, 0, size)
        held?.twoFingers = true
    }

    func trackpadChanged(_ turn: Float, _ scale: Float, _ position: SIMD2<Float>, _ size: CGSize) {
        twoFingers(turn, scale, .zero, position, size)
    }

    func trackpadEnded(_ size: CGSize) {
        finish(size)
    }

    /// on_mouse()'s wheel: a tenth closer or farther a notch, about the pointer.
    func wheel(_ notches: Float, _ position: SIMD2<Float>, _ size: CGSize) {
        zoom(pow(0.9, notches), position, size)
    }
}

/// Compose's ViewConfiguration.touchSlop: 8 dp, here points.
private let touchSlop: Float = 8

/// Compose's ViewConfiguration.longPressTimeoutMillis: Android's 400 ms, as the plate view keeps it.
private let longPressTimeoutMillis: Int64 = 400

/// PointerEvent.calculateCentroid(): the middle of the fingers held, nil for none.
private func calculateCentroid(_ fingers: [UvFinger], useCurrent: Bool = true) -> SIMD2<Float>? {
    let held = fingers.filter(\.held)
    if held.isEmpty { return nil }
    return held.reduce(.zero) { $0 + (useCurrent ? $1.position : $1.previousPosition) } / Float(held.count)
}

/// PointerEvent.calculateCentroidSize(): how far the fingers held are from their middle on average.
private func calculateCentroidSize(_ fingers: [UvFinger], useCurrent: Bool) -> Float {
    guard let centroid = calculateCentroid(fingers, useCurrent: useCurrent) else { return 0 }
    let held = fingers.filter(\.held)
    return held.reduce(0) { $0 + length((useCurrent ? $1.position : $1.previousPosition) - centroid) } / Float(held.count)
}

/// PointerEvent.calculateZoom()
private func calculateZoom(_ fingers: [UvFinger]) -> Float {
    let currentSize = calculateCentroidSize(fingers, useCurrent: true)
    let previousSize = calculateCentroidSize(fingers, useCurrent: false)
    return currentSize == 0 || previousSize == 0 ? 1 : currentSize / previousSize
}

/// PointerEvent.calculatePan()
private func calculatePan(_ fingers: [UvFinger]) -> SIMD2<Float> {
    guard let current = calculateCentroid(fingers), let previous = calculateCentroid(fingers, useCurrent: false) else { return .zero }
    return current - previous
}

/// PointerEvent.calculateRotation(): in degrees, clockwise on the screen.
private func calculateRotation(_ fingers: [UvFinger]) -> Float {
    let held = fingers.filter(\.held)
    guard held.count >= 2, let current = calculateCentroid(fingers), let previous = calculateCentroid(fingers, useCurrent: false) else { return 0 }
    func angle(_ offset: SIMD2<Float>) -> Float { offset == .zero ? 0 : -atan2(offset.x, offset.y) * 180 / Float.pi }
    var rotation: Float = 0
    var rotationWeight: Float = 0
    for finger in held {
        let previousOffset = finger.previousPosition - previous
        let currentOffset = finger.position - current
        var turn = angle(currentOffset) - angle(previousOffset)
        if turn > 180 { turn -= 360 } else if turn < -180 { turn += 360 }
        let weight = length(currentOffset + previousOffset) / 2
        rotation += turn * weight
        rotationWeight += weight
    }
    return rotationWeight == 0 ? 0 : rotation / rotationWeight
}

/// Offset.getDistance()
private func length(_ offset: SIMD2<Float>) -> Float { hypot(offset.x, offset.y) }

/// The view over the canvas that takes its touches, for UvGestures.
private struct UvTouches: UIViewRepresentable {
    let canvas: UvCanvasState
    let current: Snapshot
    let actions: TextureUvActions
    let onInteract: () -> Void

    func makeUIView(context: Context) -> UvTouchView {
        UvTouchView(UvGestures(canvas, current, actions, onInteract))
    }

    func updateUIView(_ view: UvTouchView, context: Context) {
        view.gestures.update(current, actions, onInteract)
    }
}

/// The canvas's touches as Compose gives them to pointerInput, as the plate
/// view's touch view does: the Apple Pencil and a mouse's button touch as a
/// finger does. The wheel and a trackpad's pinch and twist, which touch
/// nothing, come to recognizers of their own.
private final class UvTouchView: UIView, UIGestureRecognizerDelegate {
    let gestures: UvGestures
    /// The fingers down, in the order they went down.
    private var fingers: [UvFinger] = []
    /// Where the scroll had gone at its last turn, in points.
    private var scrollTranslation: CGFloat = 0
    /// How far a trackpad's pinch and twist had gone at their last change, and how many of the two go on.
    private var pinchScale: CGFloat = 1
    private var twistRotation: CGFloat = 0
    private var trackpadGestures = 0

    init(_ gestures: UvGestures) {
        self.gestures = gestures
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        let wheel = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
        wheel.allowedScrollTypesMask = .all
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        let twist = UIRotationGestureRecognizer(target: self, action: #selector(twisted(_:)))
        pinch.delegate = self
        twist.delegate = self
        for recognizer in [wheel, pinch, twist] as [UIGestureRecognizer] {
            recognizer.allowedTouchTypes = []
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            addGestureRecognizer(recognizer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// A trackpad pinches and twists at once.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other.view === self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let position = position(touch.location(in: self))
            fingers.append(UvFinger(id: ObjectIdentifier(touch), position: position, previousPosition: position))
            send(touch.timestamp)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        var timestamp: TimeInterval?
        for touch in touches {
            guard let index = fingers.firstIndex(where: { $0.id == ObjectIdentifier(touch) }) else { continue }
            fingers[index].position = position(touch.location(in: self))
            timestamp = max(timestamp ?? 0, touch.timestamp)
        }
        if let timestamp { send(timestamp) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard let index = fingers.firstIndex(where: { $0.id == ObjectIdentifier(touch) }) else { continue }
            fingers[index].position = position(touch.location(in: self))
            fingers[index].pressed = false
            send(touch.timestamp)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancel(Set(touches.map { ObjectIdentifier($0) }), touches.map(\.timestamp).max() ?? ProcessInfo.processInfo.systemUptime)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Out of the window, no touch comes back to the view.
        if window == nil { cancel(Set(fingers.map(\.id)), ProcessInfo.processInfo.systemUptime) }
    }

    /// Compose ends a cancelled pointer as one let go.
    private func cancel(_ ids: Set<ObjectIdentifier>, _ timestamp: TimeInterval) {
        let cancelled = fingers.indices.filter { ids.contains(fingers[$0].id) }
        if cancelled.isEmpty { return }
        for index in cancelled { fingers[index].pressed = false }
        send(timestamp)
    }

    private func position(_ point: CGPoint) -> SIMD2<Float> { SIMD2(Float(point.x), Float(point.y)) }

    private func send(_ timestamp: TimeInterval) {
        gestures.handle(fingers, Int64((timestamp * 1000).rounded(.down)), bounds.size)
        fingers.removeAll { !$0.pressed }
        for index in fingers.indices {
            fingers[index].previousPosition = fingers[index].position
            fingers[index].previousPressed = true
        }
    }

    @objc private func pinched(_ recognizer: UIPinchGestureRecognizer) {
        if recognizer.state == .began { pinchScale = 1 }
        let factor = recognizer.scale / pinchScale
        trackpad(recognizer, 0, factor > 0 && factor.isFinite ? Float(factor) : 1)
        pinchScale = recognizer.scale
    }

    /// Clockwise on the screen, as UIKit measures it.
    @objc private func twisted(_ recognizer: UIRotationGestureRecognizer) {
        if recognizer.state == .began { twistRotation = 0 }
        trackpad(recognizer, Float((recognizer.rotation - twistRotation) * 180 / .pi), 1)
        twistRotation = recognizer.rotation
    }

    private func trackpad(_ recognizer: UIGestureRecognizer, _ turn: Float, _ scale: Float) {
        let at = position(recognizer.location(in: self))
        switch recognizer.state {
        case .began:
            if fingers.isEmpty && trackpadGestures == 0 { gestures.trackpadBegan(at, bounds.size) }
            trackpadGestures += 1
        case .changed:
            if fingers.isEmpty { gestures.trackpadChanged(turn, scale, at, bounds.size) }
        case .ended, .cancelled:
            trackpadGestures = max(0, trackpadGestures - 1)
            if fingers.isEmpty && trackpadGestures == 0 { gestures.trackpadEnded(bounds.size) }
        default:
            break
        }
    }

    /// The wheel turned, or a trackpad scrolled: ten points of UIKit's scroll are a notch, as the plate view counts them.
    @objc private func scrolled(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            if recognizer.state == .began { scrollTranslation = 0 }
            let scroll = recognizer.translation(in: self).y
            gestures.wheel(Float((scroll - scrollTranslation) / 10), position(recognizer.location(in: self)), bounds.size)
            scrollTranslation = scroll
        default:
            scrollTranslation = 0
        }
    }
}

/// The canvas's frame, as the DrawScope's block draws it.
@MainActor
private struct UvFrame {
    let state: Snapshot
    let redraw: Int
    let image: CGImage?
    let background: Int
    let panX: Float
    let panY: Float
    let zoom: Float
    let gesture: UvGesture
    let dialDegrees: Float
    let selVertices: [Int]
    let selEdges: [Pair<Int, Int>]
    /// A pixel of the screen, in points: Android's hairlines and its lengths of no density.
    let pixel: CGFloat

    func draw(_ context: inout GraphicsContext, _ size: CGSize, _ canvas: UvCanvasState) {
        let whole = Path(CGRect(origin: .zero, size: size))
        let view = UvView(width: Float(size.width), height: Float(size.height), panX: panX, panY: panY, zoom: zoom)
        context.fill(whole, with: .color(uvColorBg))
        // The texture under the islands, repeated exactly the way the height sampler does.
        if let image { drawTexture(context, view, image, canvas) }
        let count = state.transforms.isEmpty ? 0 : state.unwrap?.islands.count ?? 0
        let selection = Set(state.editor.selection)
        if count > 0 {
            // Dim the texture everywhere but inside the islands.
            var outside = context
            var islands = Path()
            for c in 0..<count { islands.addPath(state.islandFill(view, c)) }
            outside.clip(to: islands, options: .inverse)
            outside.fill(whole, with: .color(uvColorOutside))
        }
        // The grid: a line per tile, subdivided when zoomed in.
        drawGrid(context, view)
        // The texture's first tile, always - a landmark when the islands are tiles away.
        strokeSegments(context, view, [[0, 0], [1, 0], [1, 0], [1, 1], [1, 1], [0, 1], [0, 1], [0, 0]], 1.5, uvColorTileOutline, 1)
        if count == 0 { return }
        for c in 0..<count {
            // Unselected islands get no fill, so the texture shows unaltered; the distortion heatmap
            // colours them, the selection a teal wash.
            let color: Color? = if selection.contains(c) {
                uvColorSelFill
            } else if background == 2 {
                state.pane?.distortionColor(c)
            } else {
                nil
            }
            if let color { context.fill(state.islandFill(view, c), with: .color(color)) }
        }
        // Interior edges, each with a dark copy one pixel down and right.
        for c in 0..<count {
            let wires = state.islandWires(view, c)
            context.stroke(wires.offsetBy(dx: 1, dy: 1), with: .color(uvColorWireShadow), lineWidth: pixel)
            context.stroke(wires, with: .color(selection.contains(c) ? uvColorSelWire : uvColorWire), lineWidth: pixel)
        }
        // The outlines: plain, then the selection, so a highlighted outline is never overdrawn.
        let plain = (0..<count).filter { !selection.contains($0) }.flatMap(state.outlineOf)
        let chosen = (0..<count).filter(selection.contains).flatMap(state.outlineOf)
        strokeSegments(context, view, plain, 1.5, uvColorBoundary, 1.25)
        strokeSegments(context, view, chosen, 3, uvColorSelBoundary, 1.75)
        // The rotation protractor while an island turns.
        if gesture == .turnIsland && state.editor.primary >= 0 {
            drawDial(context, view, state.centroidOf(state.editor.primary), dialDegrees)
        }
        // Vertex and Edge mode: the selection as teal handles.
        if state.editor.selectMode == 1 {
            for vertex in selVertices { drawHandle(context, view, vertex, 8) }
        } else if state.editor.selectMode == 2 {
            strokeSegments(context, view, selEdges.flatMap { [state.uvOf($0.first), state.uvOf($0.second)] }, 4, uvColorSelBoundary, 2)
            for edge in selEdges {
                drawHandle(context, view, edge.first, 6)
                drawHandle(context, view, edge.second, 6)
            }
        }
    }

    /// The BitmapShader's rectangle: the image's tile, a square of uv 1, over the framed tiles or, not tiled, the first alone.
    private func drawTexture(_ context: GraphicsContext, _ view: UvView, _ image: CGImage, _ canvas: UvCanvasState) {
        let tile = state.settings?.tile ?? true
        let (lo, hi) = tile ? state.framedBounds() : (.zero, .one)
        let mirror = tile && state.settings?.tileMethod == .mirroredRepeat
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        var tiled = context
        tiled.concatenate(view.matrix().scaledBy(x: 1 / width, y: 1 / height))
        let rect = CGRect(
            x: CGFloat(lo.x) * width,
            y: CGFloat(lo.y) * height,
            width: CGFloat(hi.x - lo.x) * width,
            height: CGFloat(hi.y - lo.y) * height
        )
        tiled.fill(Path(rect), with: .tiledImage(Image(decorative: mirror ? canvas.mirrored(image) : image, scale: 1)))
    }

    /// A vertex's square handle on a dark halo.
    private func drawHandle(_ context: GraphicsContext, _ view: UvView, _ vertex: Int, _ side: CGFloat) {
        guard let at = view.point(state.uvOf(vertex)) else { return }
        func square(_ half: CGFloat) -> Path { Path(CGRect(x: at.x - half, y: at.y - half, width: 2 * half, height: 2 * half)) }
        context.fill(square(side / 2 + 2 * pixel), with: .color(uvColorHalo))
        context.fill(square(side / 2), with: .color(uvColorSelBoundary))
    }
}

/// A gesture's view of the canvas: the map between the pane's pixels and the texture's uv (v down the screen).
///
/// iOS: its pixels are points, which Kotlin multiplies its lengths by the density for.
private struct UvView {
    let width: Float
    let height: Float
    let panX: Float
    let panY: Float
    let halfW: Float
    let halfH: Float
    let zoom: Float
    /// uv units per pixel.
    let uvPerPx: Float

    init(width: Float, height: Float, panX: Float, panY: Float, zoom: Float) {
        self.width = width
        self.height = height
        self.panX = panX
        self.panY = panY
        self.zoom = zoom
        let aspect = width / max(1, height)
        halfW = zoom * max(aspect, 1)
        halfH = zoom * max(1 / aspect, 1)
        uvPerPx = 2 * zoom / max(1, min(width, height))
    }

    func toUv(_ px: SIMD2<Float>) -> SIMD2<Float> {
        SIMD2(panX + (2 * px.x / max(1, width) - 1) * halfW, panY + (2 * px.y / max(1, height) - 1) * halfH)
    }

    func x(_ u: Float) -> Float { (u - panX) / halfW * width / 2 + width / 2 }

    func y(_ v: Float) -> Float { (v - panY) / halfH * height / 2 + height / 2 }

    /// iOS: nil for a uv that is no number, which CGPath ends the app for and Android's canvas leaves out.
    func point(_ uv: SIMD2<Float>) -> CGPoint? {
        let x = x(uv.x)
        let y = y(uv.y)
        return x.isFinite && y.isFinite ? CGPoint(x: CGFloat(x), y: CGFloat(y)) : nil
    }

    /// uv to pixels, as an android Matrix.
    func matrix() -> CGAffineTransform {
        let k = CGFloat(width / (2 * halfW))
        return CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: CGFloat(width) / 2 - CGFloat(panX) * k, ty: CGFloat(height) / 2 - CGFloat(panY) * k)
    }
}

/// UVEditorCanvas's per-island buckets of an unwrap: its triangles, outline and raw bounds (set_islands()).
private final class UvIslands {
    let geometry: TextureUvGeometry
    let count: Int
    let triangles: [[Int]]
    let outlines: [[Int]]
    let boundary: [[Int]]
    /// The edges inside each island, two vertices an edge (rebuild_island_models()'s "Interior edges only").
    let wires: [[Int]]

    init(_ geometry: TextureUvGeometry) {
        self.geometry = geometry
        let count = (geometry.islands.max() ?? -1) + 1
        self.count = count
        func island(_ vertex: Int) -> Int { geometry.islands.getOrNull(vertex) ?? -1 }
        var tris = [[Int]](repeating: [], count: count)
        var inner = [[Int]](repeating: [], count: count)
        var lines = [[Int]](repeating: [], count: count)
        var verts = [[Int]](repeating: [], count: count)
        var outlined: Set<Int> = []
        var drawn: Set<SIMD2<Int32>> = []
        func key(_ a: Int, _ b: Int) -> SIMD2<Int32> { SIMD2(Int32(truncatingIfNeeded: min(a, b)), Int32(truncatingIfNeeded: max(a, b))) }
        let e = geometry.edges
        for i in 0..<e.count / 2 {
            let a = e[i * 2]
            let b = e[i * 2 + 1]
            let c = island(a)
            if c < 0 { continue }
            lines[c] += [a, b]
            for vertex in [a, b] where outlined.insert(vertex).inserted { verts[c].append(vertex) }
            // Under the outline, no wire shows.
            drawn.insert(key(a, b))
        }
        let t = geometry.triangles
        for i in 0..<t.count / 3 {
            let c = island(t[i * 3])
            if c < 0 { continue }
            tris[c].append(i)
            for corner in 0..<3 {
                let a = t[i * 3 + corner]
                let b = t[i * 3 + (corner + 1) % 3]
                if drawn.insert(key(a, b)).inserted { inner[c] += [a, b] }
            }
        }
        triangles = tris
        outlines = lines
        boundary = verts
        wires = inner
    }
}

/// What the canvas draws and picks from, as one gesture or frame sees it.
@MainActor
private final class Snapshot {
    let editor: TextureUvEditorMode
    let pane: TextureUvFile?
    let settings: TextureLayerSettings?
    let transforms: [Float]
    /// The islands, and the uvs as a vertex edit leaves them.
    let unwrap: UvUnwrap?

    init(editor: TextureUvEditorMode, pane: TextureUvFile?, settings: TextureLayerSettings?, transforms: [Float], unwrap: UvUnwrap?) {
        self.editor = editor
        self.pane = pane
        self.settings = settings
        self.transforms = transforms
        self.unwrap = unwrap
    }

    private func islandOf(_ vertex: Int) -> Int { unwrap?.islands.geometry.islands.getOrNull(vertex) ?? -1 }

    /// island_uv(): a raw unwrap coordinate through its island's transform.
    func uvOf(_ vertex: Int) -> SIMD2<Float> {
        guard let unwrap else { return .zero }
        let c = islandOf(vertex)
        let x = unwrap.uvs[vertex * 2]
        let y = unwrap.uvs[vertex * 2 + 1]
        if c < 0 || c * 6 + 5 >= transforms.count { return SIMD2(x, y) }
        let m = c * 6
        return SIMD2(transforms[m] * x + transforms[m + 1] * y + transforms[m + 2], transforms[m + 3] * x + transforms[m + 4] * y + transforms[m + 5])
    }

    private var vertexCount: Int { unwrap.map { $0.uvs.count / 2 } ?? 0 }

    /// content_bounds() snapped out to whole tiles while the backdrop tiles (framed_bounds()).
    func framedBounds() -> (lo: SIMD2<Float>, hi: SIMD2<Float>) {
        var lo = SIMD2<Float>(0, 0)
        var hi = SIMD2<Float>(1, 1)
        for i in 0..<vertexCount {
            let p = uvOf(i)
            // iOS: the view stays on the numbers of an unwrap that has others.
            if !p.x.isFinite || !p.y.isFinite { continue }
            lo = pointwiseMin(lo, p)
            hi = pointwiseMax(hi, p)
        }
        if settings?.tile != false {
            lo = lo.rounded(.down)
            hi = hi.rounded(.up)
        }
        return (lo, hi)
    }

    /// island_at(): the island under the point, the selected one where islands overlap.
    func islandAt(_ u: Float, _ v: Float) -> Int {
        guard let buckets = unwrap?.islands else { return -1 }
        let t = buckets.geometry.triangles
        var found = -1
        for c in 0..<buckets.count {
            for i in buckets.triangles[c] {
                if !inTriangle(u, v, uvOf(t[i * 3]), uvOf(t[i * 3 + 1]), uvOf(t[i * 3 + 2])) { continue }
                if editor.selection.contains(c) { return c }
                found = c
                break
            }
        }
        return found
    }

    /// vertex_at(): the nearest unwrapped vertex within `threshold`.
    func vertexAt(_ u: Float, _ v: Float, _ threshold: Float) -> Int {
        var best = -1
        var bestD = threshold * threshold
        for i in 0..<vertexCount {
            let p = uvOf(i)
            let d = (p.x - u) * (p.x - u) + (p.y - v) * (p.y - v)
            if d < bestD {
                bestD = d
                best = i
            }
        }
        return best
    }

    /// edge_at(): the nearest island outline edge within `threshold`.
    func edgeAt(_ u: Float, _ v: Float, _ threshold: Float) -> Pair<Int, Int>? {
        guard let e = unwrap?.islands.geometry.edges else { return nil }
        var best: Pair<Int, Int>?
        var bestD = threshold * threshold
        for i in 0..<e.count / 2 {
            let a = uvOf(e[i * 2])
            let ab = uvOf(e[i * 2 + 1]) - a
            let l2 = ab.x * ab.x + ab.y * ab.y
            let t = l2 > 1e-12 ? min(max(((u - a.x) * ab.x + (v - a.y) * ab.y) / l2, 0), 1) : 0
            let dx = u - (a.x + ab.x * t)
            let dy = v - (a.y + ab.y * t)
            let d = dx * dx + dy * dy
            if d < bestD {
                bestD = d
                best = Pair(e[i * 2], e[i * 2 + 1])
            }
        }
        return best
    }

    /// move_vertex_raw(): a uv delta back into the vertex's raw unwrap through its island's linear map.
    func moveVertexRaw(_ vertex: Int, _ du: Float, _ dv: Float) {
        guard let unwrap, vertex >= 0, vertex * 2 + 1 < unwrap.uvs.count else { return }
        let c = islandOf(vertex)
        var rx = du
        var ry = dv
        if c >= 0 && c * 6 + 5 < transforms.count {
            let m = c * 6
            let det = transforms[m] * transforms[m + 4] - transforms[m + 1] * transforms[m + 3]
            if abs(det) > 1e-12 {
                rx = (transforms[m + 4] * du - transforms[m + 1] * dv) / det
                ry = (-transforms[m + 3] * du + transforms[m] * dv) / det
            }
        }
        unwrap.uvs[vertex * 2] += rx
        unwrap.uvs[vertex * 2 + 1] += ry
    }

    /// The island's centroid on the canvas (island_centroid()).
    func centroidOf(_ island: Int) -> SIMD2<Float> {
        var sum = SIMD2<Float>.zero
        var n = 0
        for i in 0..<vertexCount where islandOf(i) == island {
            sum += uvOf(i)
            n += 1
        }
        return n > 0 ? sum / Float(n) : .zero
    }

    /// island_rotation_deg(): the island's rotation, from its transform's first column.
    func rotationOf(_ island: Int) -> Float {
        let m = island * 6
        if m + 3 >= transforms.count { return 0 }
        return Float(Double(atan2(transforms[m + 3], transforms[m])) * 180.0 / Double.pi)
    }

    /// snap_correction(): what brings the dragged island's nearest outline vertex onto another island's, in uv.
    func snapCorrection(_ drag: TextureUvDrag, _ threshold: Float) -> SIMD2<Float>? {
        guard let buckets = unwrap?.islands, (0..<buckets.count).contains(drag.island) else { return nil }
        var bestD = threshold * threshold
        var best: SIMD2<Float>?
        for mine in buckets.boundary[drag.island] {
            let a = uvOf(mine)
            for other in 0..<buckets.count where other != drag.island {
                for theirs in buckets.boundary[other] {
                    let by = uvOf(theirs) - a
                    let d = by.x * by.x + by.y * by.y
                    if d < bestD {
                        bestD = d
                        best = by
                    }
                }
            }
        }
        return best
    }

    /// The island's outline edges on the canvas, two uv points each.
    func outlineOf(_ island: Int) -> [SIMD2<Float>] { unwrap?.islands.outlines.getOrNull(island)?.map(uvOf) ?? [] }

    /// The island's triangles.
    /// iOS: all turned the same way round, so a path of them fills their union, where islands lie mirrored on others too.
    func islandFill(_ view: UvView, _ island: Int) -> Path {
        guard let buckets = unwrap?.islands else { return Path() }
        let t = buckets.geometry.triangles
        return Path { path in
            for i in buckets.triangles[island] {
                guard let a = view.point(uvOf(t[i * 3])), let b = view.point(uvOf(t[i * 3 + 1])), let c = view.point(uvOf(t[i * 3 + 2])) else { continue }
                let clockwise = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) >= 0
                path.addLines(clockwise ? [a, b, c] : [a, c, b])
                path.closeSubpath()
            }
        }
    }

    /// The island's triangle edges, but for its outline.
    /// iOS: each once. Kotlin draws an edge with both its triangles, which the wires' colours make up for.
    func islandWires(_ view: UvView, _ island: Int) -> Path {
        segments(view, unwrap?.islands.wires.getOrNull(island)?.map(uvOf) ?? [])
    }
}

extension TextureUvFile {
    /// The island's distortion colour (compute_uv_editor_distortion_colors()).
    fileprivate func distortionColor(_ island: Int) -> Color? {
        let d = island * 4
        if d + 3 >= distortion.count { return nil }
        func part(_ at: Int) -> Double { distortion[d + at] > 0 ? Double(min(distortion[d + at], 1)) : 0 }
        return uvColor(part(3), part(0), part(1), part(2))
    }
}

/// point_in_triangle()
private func inTriangle(_ u: Float, _ v: Float, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Bool {
    let d1 = (u - b.x) * (a.y - b.y) - (a.x - b.x) * (v - b.y)
    let d2 = (u - c.x) * (b.y - c.y) - (b.x - c.x) * (v - c.y)
    let d3 = (u - a.x) * (c.y - a.y) - (c.x - a.x) * (v - a.y)
    let negative = d1 < 0 || d2 < 0 || d3 < 0
    let positive = d1 > 0 || d2 > 0 || d3 > 0
    return !(negative && positive)
}

/// rebuild_grid(): a line per tile, halved until a few cross the view, doubled while they crowd it.
@MainActor
private func drawGrid(_ context: GraphicsContext, _ view: UvView) {
    let span = 2 * view.zoom
    var step: Float = 1
    while step > 0.01 && span / step > 40 { step *= 2 }
    while span / step < 4 { step *= 0.5 }
    let loX = view.panX - view.halfW - step
    let hiX = view.panX + view.halfW + step
    let loY = view.panY - view.halfH - step
    let hiY = view.panY + view.halfH + step
    let firstX = (loX / step).rounded(.down).toInt()
    let lastX = (hiX / step).rounded(.up).toInt()
    let firstY = (loY / step).rounded(.down).toInt()
    let lastY = (hiY / step).rounded(.up).toInt()
    if lastX - firstX > 4000 || lastY - firstY > 4000 { return }
    var lines: [SIMD2<Float>] = []
    for i in stride(from: firstX, through: lastX, by: 1) { lines += [SIMD2(Float(i) * step, loY), SIMD2(Float(i) * step, hiY)] }
    for i in stride(from: firstY, through: lastY, by: 1) { lines += [SIMD2(loX, Float(i) * step), SIMD2(hiX, Float(i) * step)] }
    context.stroke(segments(view, lines), with: .color(uvColorGrid), lineWidth: 1)
}

/// A path of the segments, two uv points each.
private func segments(_ view: UvView, _ uv: [SIMD2<Float>]) -> Path {
    Path { path in
        for i in 0..<uv.count / 2 {
            guard let a = view.point(uv[i * 2]), let b = view.point(uv[i * 2 + 1]) else { continue }
            path.move(to: a)
            path.addLine(to: b)
        }
    }
}

/// draw_stroke(): segments `width` pixels wide on a dark halo `halo` wider each side, square capped.
@MainActor
private func strokeSegments(_ context: GraphicsContext, _ view: UvView, _ uv: [SIMD2<Float>], _ width: CGFloat, _ color: Color, _ halo: CGFloat) {
    if uv.isEmpty { return }
    let path = segments(view, uv)
    context.stroke(path, with: .color(uvColorHalo), style: StrokeStyle(lineWidth: width + 2 * halo, lineCap: .square))
    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .square))
}

/// rebuild_rotation_dial(): a ring with a tick every 15 degrees and a needle at the island's angle.
@MainActor
private func drawDial(_ context: GraphicsContext, _ view: UvView, _ centre: SIMD2<Float>, _ degrees: Float) {
    guard let at = view.point(centre), degrees.isFinite else { return }
    let radius: CGFloat = 90
    func on(_ degrees: Double, _ r: CGFloat) -> CGPoint {
        let a = degrees * Double.pi / 180
        return CGPoint(x: at.x + r * CGFloat(cos(a)), y: at.y + r * CGFloat(sin(a)))
    }
    let dial = Path { path in
        path.addEllipse(in: CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius))
        for d in stride(from: 0, to: 360, by: 15) {
            let cardinal = d % 90 == 0
            path.move(to: on(Double(d), radius * (cardinal ? 0.80 : 0.90)))
            path.addLine(to: on(Double(d), radius * (cardinal ? 1.08 : 1.0)))
        }
        path.move(to: at)
        path.addLine(to: on(Double(degrees), radius * 1.12))
    }
    context.stroke(dial, with: .color(uvColorDial), lineWidth: 2)
}

/// update_uv_editor()'s checker background: 8 squares a tile, in softened greys.
private let checkerImage: CGImage? = {
    let tex = 512
    let cell = tex / 8
    let pixels = (0..<tex * tex).flatMap { i -> [UInt8] in
        let g: UInt8 = (i % tex / cell + i / tex / cell) & 1 == 1 ? 205 : 70
        return [g, g, g, 255]
    }
    return CGDataProvider(data: Data(pixels) as CFData).flatMap { provider in
        CGImage(
            width: tex,
            height: tex,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: tex * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}()

/// The image beside its mirror image, over the two upside down.
private func mirroredTile(_ image: CGImage) -> CGImage? {
    let width = image.width
    let height = image.height
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
              data: nil, width: 2 * width, height: 2 * height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          )
    else { return nil }
    // The image's own quarter is the upper left one, as the context's y goes up; the others mirror it across the middle.
    let rect = CGRect(x: -width, y: 0, width: width, height: height)
    context.translateBy(x: CGFloat(width), y: CGFloat(height))
    for (x, y) in [(1, 1), (-1, 1), (1, -1), (-1, -1)] as [(CGFloat, CGFloat)] {
        context.saveGState()
        context.scaleBy(x: x, y: y)
        context.draw(image, in: rect)
        context.restoreGState()
    }
    return context.makeImage()
}

/// SNAP_PIXELS: how close a vertex, an edge or a neighbour's outline has to come before it is picked or stuck to.
private let snapPx: Float = 28

/// android.graphics.Color.argb()
private func uvColor(_ alpha: Double, _ red: Double, _ green: Double, _ blue: Double) -> Color {
    Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
}

/// The opacity of a colour of `alpha` drawn twice, as Kotlin's wires are by the two triangles of an edge.
private func twice(_ alpha: Double) -> Double { 1 - (1 - alpha) * (1 - alpha) }

// UVEditorCanvas's colours.
private let uvColorBg = uvColor(1, 0.16, 0.16, 0.16)
private let uvColorOutside = uvColor(0.72, 0.16, 0.16, 0.16)
private let uvColorGrid = uvColor(0.08, 1, 1, 1)
private let uvColorHalo = uvColor(1, 0.06, 0.06, 0.07)
private let uvColorTileOutline = uvColor(1, 0.70, 0.70, 0.72)
private let uvColorWire = uvColor(twice(0.30), 1, 1, 1)
private let uvColorWireShadow = uvColor(twice(0.35), 0, 0, 0)
private let uvColorBoundary = uvColor(1, 0.93, 0.93, 0.94)
private let uvColorSelFill = uvColor(0.24, 0.15, 0.85, 0.75)
private let uvColorSelWire = uvColor(twice(0.55), 0.55, 1, 0.92)
private let uvColorSelBoundary = uvColor(1, 0.16, 0.90, 0.78)
private let uvColorDial = uvColor(0.9, 1, 0.85, 0.2)
