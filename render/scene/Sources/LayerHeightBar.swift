// Port of :render:scene LayerHeightBar.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Foundation
import SwiftUI

/// GLCanvas3D::LayersEditing of the object with the [mesh] file, as the 3D
/// view shows it: the [layers] its profile makes (the bottom and top of every
/// layer from the bed up), the [profile] itself (z and layer height pairs), the
/// object's height, the slicing parameters the colours scale with, where the
/// finger is on the bar ([cursorZ], null while it is not there) and the band it
/// edits ([bandWidth]).
public struct LayerEditingView: Hashable, Sendable {
    public var mesh: ScenePath
    public var layers: [Double]
    public var profile: [Double]
    public var objectMaxZ: Double
    public var layerHeight: Double
    public var minLayerHeight: Double
    public var maxLayerHeight: Double
    public var objectPrintZHeight: Double
    public var cursorZ: Double?
    public var bandWidth: Double

    public init(
        mesh: ScenePath,
        layers: [Double],
        profile: [Double],
        objectMaxZ: Double,
        layerHeight: Double,
        minLayerHeight: Double,
        maxLayerHeight: Double,
        objectPrintZHeight: Double,
        cursorZ: Double?,
        bandWidth: Double
    ) {
        self.mesh = mesh
        self.layers = layers
        self.profile = profile
        self.objectMaxZ = objectMaxZ
        self.layerHeight = layerHeight
        self.minLayerHeight = minLayerHeight
        self.maxLayerHeight = maxLayerHeight
        self.objectPrintZHeight = objectPrintZHeight
        self.cursorZ = cursorZ
        self.bandWidth = bandWidth
    }
}

/// The variable layer height bar (LayersEditing::render_active_object_annotations()
/// and render_profile()) where the page places it, beside the [PlateView] that
/// [camera] drives: the view draws the layers' colours there, and this draws
/// the profile over them, black at the plain layer height and blue along the
/// profile, and takes the finger. The desktop bar fills the canvas's right edge
/// and a mouse button held on it edits the band of layers under it; a finger
/// does the same, [onPress] at the height it touches, [onMove] as it slides and
/// [onRelease] once it lets go, while the layer height under it shows beside
/// the bar, as the desktop canvas's tooltip shows it.
public struct LayerHeightBar: View {
    private let camera: PlateViewCamera
    private let editing: LayerEditingView
    private let onPress: (_ z: Double) -> Void
    private let onMove: (_ z: Double) -> Void
    private let onRelease: () -> Void
    @State private var height: CGFloat = 0
    /// Where the bar was measured last, which the camera gets again as the bar shows again.
    @State private var slot: CGRect?
    /// Where the finger was last seen while it is down: Compose's pointer of awaitEachGesture.
    @State private var pointer: CGPoint?
    @GestureState private var touching = false
    @Environment(\.orcaTheme) private var theme
    /// Compose's density: the bar works in pixels, as the view's renderer does.
    @Environment(\.displayScale) private var density

    public init(
        camera: PlateViewCamera,
        editing: LayerEditingView,
        onPress: @escaping (_ z: Double) -> Void,
        onMove: @escaping (_ z: Double) -> Void,
        onRelease: @escaping () -> Void
    ) {
        self.camera = camera
        self.editing = editing
        self.onPress = onPress
        self.onMove = onMove
        self.onRelease = onRelease
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            Canvas { context, size in
                let width = size.width
                let barHeight = size.height
                if editing.objectMaxZ <= 0.0 || editing.maxLayerHeight <= 0.0 || barHeight <= 0 { return }
                // Make the vertical bar a bit wider so the layer height curve does not touch the edge of the bar region.
                let scaleX = Double(width) / (1.12 * editing.maxLayerHeight)
                let scaleY = Double(barHeight) / editing.objectMaxZ
                // Baseline
                let axis = CGFloat(editing.layerHeight * scaleX)
                var baseline = Path()
                baseline.move(to: CGPoint(x: axis, y: 0))
                baseline.addLine(to: CGPoint(x: axis, y: barHeight))
                context.stroke(baseline, with: .color(.black), lineWidth: 1)
                // The profile.
                let profile = editing.profile
                if profile.count >= 4 {
                    var path = Path()
                    for index in 0..<(profile.count / 2) {
                        let x = CGFloat(profile[2 * index + 1] * scaleX)
                        let y = barHeight - CGFloat(profile[2 * index] * scaleY)
                        if index == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    context.stroke(path, with: .color(Color(red: 0, green: 0, blue: 1)), lineWidth: 1)
                }
            }
            tooltip
        }
        .frame(width: CGFloat(thicknessBarWidth))
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
            height = frame.height
            // boundsInRoot(): in pixels, as the view's renderer takes it.
            let measured = CGRect(x: frame.minX * density, y: frame.minY * density, width: frame.width * density, height: frame.height * density)
            slot = measured
            camera.layerBarSlot = measured
        }
        .contentShape(Rectangle())
        .gesture(press)
        .onChange(of: touching) { _, touching in
            // A gesture the system took ends without onEnded().
            if !touching { release() }
        }
        // DisposableEffect(camera) { onDispose { … } }. iOS: SwiftUI also takes the bar away
        // while a page covers it (a full-screen page on a phone) and measures it again only
        // once it moves, so the bar gives the camera its slot again as it shows again: without
        // it the layers' colours were gone from the bar after such a page closed.
        .onAppear { if let slot { camera.layerBarSlot = slot } }
        .onDisappear { camera.layerBarSlot = nil }
    }

    /// LayersEditing::get_tooltip(): the layer height at the finger.
    @ViewBuilder private var tooltip: some View {
        let cursor = editing.cursorZ
        let tooltip = cursor.flatMap { layerHeightAt(editing.profile, $0) }
        if let cursor, let tooltip, height > 0 {
            let y = Float(height * density) * (1 - min(max(Float(cursor / editing.objectMaxZ), 0), 1))
            Text(formatFixed(tooltip, 3))
                .font(theme.typography.body12)
                .foregroundStyle(theme.colors.text)
                .fixedSize()
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(theme.colors.window, in: RoundedRectangle(cornerRadius: 4))
                .offset(
                    x: CGFloat(-(Double(thicknessBarWidth) * density).roundToInt()) / density,
                    y: CGFloat(Double(y - tooltipHalfHeight * Float(density)).roundToInt()) / density
                )
        }
    }

    /// The finger on the bar: awaitEachGesture()'s press, moves and release.
    private var press: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { _, touching, _ in touching = true }
            .onChanged { value in
                if let last = pointer {
                    if value.location != last { onMove(zAt(value.location.y)) }
                } else {
                    onPress(zAt(value.startLocation.y))
                    if value.location != value.startLocation { onMove(zAt(value.location.y)) }
                }
                pointer = value.location
            }
            .onEnded { _ in release() }
    }

    private func release() {
        if pointer == nil { return }
        pointer = nil
        onRelease()
    }

    /// GLCanvas3D::_perform_layer_editing_action(): the bar's height at
    /// the finger, from its bottom up to the object's top.
    private func zAt(_ y: CGFloat) -> Double {
        let bottom = Float(height * density)
        return editing.objectMaxZ * Double(min(max((bottom - Float(y * density) - 1) / bottom, 0), 1))
    }
}

/// LayersEditing::get_tooltip(): the layer height of [profile] at [z],
/// interpolated between its points from the top down; null outside it.
func layerHeightAt(_ profile: [Double], _ z: Double) -> Double? {
    if profile.count < 4 { return nil }
    var index = profile.count - 2
    while index >= 2 {
        let zi = profile[index]
        let below = profile[index - 2]
        if below <= z && z <= zi {
            let dz = zi - below
            let height = dz != 0.0 ? profile[index - 1] + (profile[index + 1] - profile[index - 1]) * (z - below) / dz : profile[index + 1]
            return height > 0.0 ? height : nil
        }
        index -= 2
    }
    return nil
}

/// LayersEditing::m_layers_texture: generate_layer_height_texture() of
/// Slicing.cpp, a 1D texture of the layers' colours along the object's height
/// split into the rows of a 2D one, with a second level of detail after the
/// first that has no stripes between the layers.
final class LayerHeightTexture {
    let width = LayerHeightTexture.textureSize
    let height = LayerHeightTexture.textureSize

    /// RGBA of level 0, then of level 1 at half the width and height, as OpenGL reads it.
    private(set) var data = [UInt8](repeating: 0, count: LayerHeightTexture.textureSize * LayerHeightTexture.textureSize * 5)

    /// Where level 1 starts in [data].
    let secondLevel = LayerHeightTexture.textureSize * LayerHeightTexture.textureSize * 4

    /// The cells of level 0 the layers fill.
    private(set) var cells = 0

    /// generate_layer_height_texture() with level_of_detail_2nd_level.
    func generate(_ layers: [Double], _ layerHeight: Double, _ minLayerHeight: Double, _ maxLayerHeight: Double, _ objectPrintZHeight: Double) {
        let rows = height
        let cols = width
        // 2nd LOD level data start
        let data1 = secondLevel
        let ncells = min((cols - 1) * rows, ceil(16.0 * (objectPrintZHeight / minLayerHeight)).toInt())
        let ncells1 = ncells / 2
        let cols1 = cols / 2
        let zToCell = Double(ncells - 1) / objectPrintZHeight
        let cellToZ = objectPrintZHeight / Double(ncells - 1)
        let zToCell1 = Double(ncells1 - 1) / objectPrintZHeight
        // for color scaling
        var hscale = 2.0 * max(maxLayerHeight - layerHeight, layerHeight - minLayerHeight)
        // All layers have the same height. Provide some height scale to avoid division by zero.
        if hscale == 0.0 { hscale = layerHeight }
        var layer = 0
        while layer + 1 < layers.count {
            let lo = layers[layer]
            var hi = layers[layer + 1]
            let mid = 0.5 * (lo + hi)
            let h = hi - lo
            hi = min(hi, objectPrintZHeight)
            let idxf = (0.5 * hscale + (h - layerHeight)) * Double(LayerHeightTexture.palette.count - 1) / hscale
            let idx1 = min(max(floor(idxf).toInt(), 0), LayerHeightTexture.palette.count - 1)
            let idx2 = min(LayerHeightTexture.palette.count - 1, idx1 + 1)
            let t = idxf - Double(idx1)
            let color1 = LayerHeightTexture.palette[idx1]
            let color2 = LayerHeightTexture.palette[idx2]
            var cellFirst = min(max(ceil(lo * zToCell).toInt(), 0), ncells - 1)
            var cellLast = min(max(floor(hi * zToCell).toInt(), 0), ncells - 1)
            for cell in stride(from: cellFirst, through: cellLast, by: 1) {
                let z = cellToZ * Double(cell)
                // Intensity profile to visualize the layers.
                let intensity = cos(Double.pi * 0.7 * (mid - z) / h)
                // Color mapping from layer height to RGB.
                let row = cell / (cols - 1)
                let col = cell - row * (cols - 1)
                put((row * cols + col) * 4, color1, color2, t, intensity, duplicate: col == 0 && row > 0)
            }
            cellFirst = min(max(ceil(lo * zToCell1).toInt(), 0), ncells1 - 1)
            cellLast = min(max(floor(hi * zToCell1).toInt(), 0), ncells1 - 1)
            for cell in stride(from: cellFirst, through: cellLast, by: 1) {
                let row = cell / (cols1 - 1)
                let col = cell - row * (cols1 - 1)
                put(data1 + (row * cols1 + col) * 4, color1, color2, t, 1.0, duplicate: col == 0 && row > 0)
            }
            layer += 2
        }
        cells = ncells
    }

    private func put(_ at: Int, _ color1: [Int], _ color2: [Int], _ t: Double, _ intensity: Double, duplicate: Bool) {
        for channel in 0..<3 {
            let value = intensity * (Double(color1[channel]) + Double(color2[channel] - color1[channel]) * t)
            data[at + channel] = UInt8(min(max(floor(value + 0.5).toInt(), 0), 255))
        }
        data[at + 3] = 255
        // Duplicate the first value in a row as a last value of the preceding row.
        if duplicate {
            for channel in 0..<4 { data[at - 4 + channel] = data[at + channel] }
        }
    }

    private static let textureSize = 1024

    // https://github.com/aschn/gnuplot-colorbrewer
    private static let palette = [
        [0x01A, 0x098, 0x050],
        [0x066, 0x0BD, 0x063],
        [0x0A6, 0x0D9, 0x06A],
        [0x0D9, 0x0F1, 0x0EB],
        [0x0FE, 0x0E6, 0x0EB],
        [0x0FD, 0x0AE, 0x061],
        [0x0F4, 0x06D, 0x043],
        [0x0D7, 0x030, 0x027],
    ]
}

/// GLCanvas3D::LayersEditing::THICKNESS_BAR_WIDTH, in desktop pixels.
let thicknessBarWidth: Float = 70

/// Half the height of the tooltip's line, which it stands centred on.
private let tooltipHalfHeight: Float = 10
