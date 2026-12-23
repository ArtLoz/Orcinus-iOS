// Port of :render:scene TexturePreview.kt of the Android version.

import CoreModel
import Foundation
import OpenGLES
import SwiftUI
import Synchronization
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A mesh file of the engine and the colours file of its triangles, with the
/// texture file of its images and UVs when it shows its textures.
public struct ColoredMesh: Hashable, Sendable {
    public var mesh: ScenePath
    public var colors: ScenePath
    public var texture: ScenePath?

    public init(mesh: ScenePath, colors: ScenePath, texture: ScenePath? = nil) {
        self.mesh = mesh
        self.colors = colors
        self.texture = texture
    }
}

/// TexturePreviewCanvas of TextureImportDialog: the textured mesh `original`
/// in its own colours or with its textures (render_textured_original()), or
/// the painted mesh `painted` when `showPainted`, each
/// colour of its palette shown as `palette` gives it when set (the filament
/// map), else in its own. Drawn as the dialog's canvas draws it: one light, a
/// perspective camera at the original mesh's centre, turned by dragging,
/// zoomed by pinching and moved by dragging with two fingers; a change of
/// `resets` brings the view back (reset_view()).
///
/// iOS: a mouse and a trackpad work it as they do the dialog's canvas
/// (on_mouse()): the left button turns the model, the others move it, and the
/// wheel zooms, as a trackpad's pinch does. The app leaving the foreground
/// pauses the surface, as the plate view's, since iOS ends an app that draws
/// in the background.
public struct TexturePreview: UIViewRepresentable {
    private let original: ColoredMesh?
    private let painted: ColoredMesh?
    private let showPainted: Bool
    private let palette: [String]?
    private let resets: Int
    private let background: Color

    public init(original: ColoredMesh?, painted: ColoredMesh?, showPainted: Bool, palette: [String]?, resets: Int, background: Color) {
        self.original = original
        self.painted = painted
        self.showPainted = showPainted
        self.palette = palette
        self.resets = resets
        self.background = background
    }

    /// remember { TexturePreviewSurface(context) } with the observer of the app's state.
    @MainActor
    public final class Coordinator {
        fileprivate let surface = TexturePreviewSurface()
        fileprivate var lifecycle: [NSObjectProtocol] = []

        fileprivate init() {}
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeUIView(context: Context) -> UIView {
        let surface = context.coordinator.surface
        let center = NotificationCenter.default
        context.coordinator.lifecycle = [
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak surface] _ in
                MainActor.assumeIsolated { surface?.onResume() }
            },
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak surface] _ in
                MainActor.assumeIsolated { surface?.onPause() }
            },
        ]
        if UIApplication.shared.applicationState != .active { surface.onPause() }
        return surface
    }

    public func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.surface.show(original, painted, showPainted, palette, resets, argb(background.resolve(in: context.environment)))
    }

    /// DisposableEffect(surface) { onDispose { surface.release() } }
    public static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        for registration in coordinator.lifecycle { NotificationCenter.default.removeObserver(registration) }
        coordinator.lifecycle = []
        coordinator.surface.release()
    }

    /// Compose's Color.toArgb().
    private func argb(_ color: Color.Resolved) -> Int {
        func byte(_ component: Float) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
        return byte(color.opacity) << 24 | byte(color.red) << 16 | byte(color.green) << 8 | byte(color.blue)
    }
}

/// The colours file the engine writes beside a mesh (colors_file_magic of texture_import.cpp).
enum MeshColors {
    private static let magic: [UInt8] = [UInt8(ascii: "O"), UInt8(ascii: "C"), UInt8(ascii: "L"), UInt8(ascii: "R")]
    private static let version = 1
    static let none = -1

    /// The palette (0xRRGGBB) and the palette index of every triangle, `none` for one without colour.
    final class Data: Sendable {
        let palette: [Int]
        let faces: [Int]

        init(palette: [Int], faces: [Int]) {
            self.palette = palette
            self.faces = faces
        }
    }

    static func read(_ file: URL) throws -> Data {
        try Foundation.Data(contentsOf: file, options: .alwaysMapped).withUnsafeBytes { (data: UnsafeRawBufferPointer) throws -> Data in
            if data.count < 12 { throw IOException("Colours file is truncated") }
            if !data.prefix(4).elementsEqual(magic) { throw IOException("Not a colours file") }
            if int(data, 4) != version { throw IOException("Unsupported colours file") }
            let paletteSize = int(data, 8)
            if paletteSize < 0 || data.count - 12 < 4 * paletteSize + 4 { throw IOException("Colours file is corrupt") }
            let palette = (0..<paletteSize).map { int(data, 12 + 4 * $0) }
            let facesAt = 12 + 4 * paletteSize + 4
            let faceCount = int(data, facesAt - 4)
            if faceCount < 0 || data.count - facesAt < 4 * faceCount { throw IOException("Colours file is corrupt") }
            let faces = (0..<faceCount).map { int(data, facesAt + 4 * $0) }
            return Data(palette: palette, faces: faces)
        }
    }
}

/// ByteBuffer.getInt() of a little-endian buffer at `offset`.
private func int(_ data: UnsafeRawBufferPointer, _ offset: Int) -> Int {
    Int(Int32(littleEndian: data.loadUnaligned(fromByteOffset: offset, as: Int32.self)))
}

/// ByteBuffer.getFloat() of a little-endian buffer at `offset`.
private func float(_ data: UnsafeRawBufferPointer, _ offset: Int) -> Float {
    Float(bitPattern: UInt32(littleEndian: data.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
}

/// The texture file the engine writes beside the "Original" view's mesh
/// (texture_file_magic of texture_import.cpp), as set_texture_render_data()
/// takes it: the images as RGB rows, and every triangle's texture and the UVs
/// of its three corners.
enum MeshTextures {
    private static let magic: [UInt8] = [UInt8(ascii: "O"), UInt8(ascii: "T"), UInt8(ascii: "E"), UInt8(ascii: "X")]
    private static let version = 1
    private static let faceBytes = 4 + 6 * 4

    /// An image of `width` x `height` RGB pixels, `pixels` nil for one that did not decode.
    final class Image: Sendable {
        let width: Int
        let height: Int
        let pixels: Foundation.Data?

        init(width: Int, height: Int, pixels: Foundation.Data?) {
            self.width = width
            self.height = height
            self.pixels = pixels
        }
    }

    /// The triangles of `texture` in one run of the corners in `Data.order`.
    final class Group: Sendable {
        let texture: Int
        let firstCorner: Int
        let cornerCount: Int

        init(texture: Int, firstCorner: Int, cornerCount: Int) {
            self.texture = texture
            self.firstCorner = firstCorner
            self.cornerCount = cornerCount
        }
    }

    /// The `images`, the UVs of every corner (`uvs`, u and v each), and the
    /// corners in the order `groups` draw them, the triangles of one texture
    /// together, as render_textured_original() groups them (by texture, -1 first).
    final class Data: Sendable {
        let images: [Image]
        let faceCount: Int
        let uvs: [Float]
        let order: [UInt32]
        let groups: [Group]

        init(images: [Image], faceCount: Int, uvs: [Float], order: [UInt32], groups: [Group]) {
            self.images = images
            self.faceCount = faceCount
            self.uvs = uvs
            self.order = order
            self.groups = groups
        }
    }

    static func read(_ file: URL) throws -> Data {
        let mapped = try Foundation.Data(contentsOf: file, options: .alwaysMapped)
        return try mapped.withUnsafeBytes { (data: UnsafeRawBufferPointer) throws -> Data in
            if data.count < 12 { throw IOException("Texture file is truncated") }
            if !data.prefix(4).elementsEqual(magic) { throw IOException("Not a texture file") }
            if int(data, 4) != version { throw IOException("Unsupported texture file") }
            let imageCount = int(data, 8)
            if imageCount < 0 { throw IOException("Texture file is corrupt") }
            var position = 12
            var images: [Image] = []
            for _ in 0..<imageCount {
                if data.count - position < 8 { throw IOException("Texture file is truncated") }
                let width = int(data, position)
                let height = int(data, position + 4)
                position += 8
                if width < 0 || height < 0 { throw IOException("Texture file is corrupt") }
                // iOS: a size beyond 64 bits, which Kotlin's Long wraps around, traps in Swift.
                let (bytes, overflow) = (3 * width).multipliedReportingOverflow(by: height)
                if overflow || bytes > data.count - position { throw IOException("Texture file is corrupt") }
                // The mapped bytes themselves, which glTexImage2D() reads as they are.
                let pixels = bytes == 0 ? nil : mapped[mapped.startIndex + position..<mapped.startIndex + position + bytes]
                position += bytes
                images.append(Image(width: width, height: height, pixels: pixels))
            }
            if data.count - position < 4 { throw IOException("Texture file is truncated") }
            let faceCount = int(data, position)
            position += 4
            if faceCount < 0 || data.count - position < faceBytes * faceCount { throw IOException("Texture file is corrupt") }
            // iOS: read where they lie. Kotlin reads the faces FACES_PER_READ at
            // a time, since Android reads each number of a direct buffer with a native call.
            var uvs = [Float](repeating: 0, count: faceCount * 6)
            var textures = [Int](repeating: 0, count: faceCount)
            for face in 0..<faceCount {
                let at = position + face * faceBytes
                textures[face] = int(data, at)
                for k in 0..<6 { uvs[face * 6 + k] = float(data, at + 4 + 4 * k) }
            }
            // tex_groups: the faces of each texture in their order, the textures in theirs.
            var counts: [Int: Int] = [:]
            for texture in textures { counts[texture, default: 0] += 1 }
            var groups: [Group] = []
            var next: [Int: Int] = [:]
            var corner = 0
            for (texture, count) in counts.sorted(by: { $0.key < $1.key }) {
                groups.append(Group(texture: texture, firstCorner: corner, cornerCount: count * 3))
                next[texture] = corner
                corner += count * 3
            }
            var order = [UInt32](repeating: 0, count: faceCount * 3)
            for face in 0..<faceCount {
                let at = next[textures[face]] ?? 0
                for k in 0..<3 { order[at + k] = UInt32(face * 3 + k) }
                next[textures[face]] = at + 3
            }
            return Data(images: images, faceCount: faceCount, uvs: uvs, order: order, groups: groups)
        }
    }
}

/// ExecutorService.isShutdown of the surface's loader, which its queue shares with the main thread.
private final class Shutdown: Sendable {
    private let state = Mutex(false)

    var isSet: Bool { state.withLock { $0 } }

    func set() {
        state.withLock { $0 = true }
    }
}

/// iOS: OrcaGLView makes the OpenGL ES 3.0 context, with an RGBA 8888 colour
/// and a 24-bit depth buffer, keeps it while paused and draws when asked.
final class TexturePreviewSurface: OrcaGLView, UIGestureRecognizerDelegate {
    private let renderer: TexturePreviewRenderer
    private let loader = DispatchQueue(label: "texture-preview", qos: .userInitiated)
    /// loader.shutdownNow(): what was not read yet is not read.
    private let isShutdown = Shutdown()

    private var original: ColoredMesh?
    private var painted: ColoredMesh?
    private var resets = 0

    init() {
        renderer = TexturePreviewRenderer()
        super.init(renderer: renderer, samples: 0)
        isMultipleTouchEnabled = true
        // requestDisallowInterceptTouchEvent(true): the preview's from the first
        // finger down, so neither the dialog's scrolling nor its swipe away takes it.
        let touch = TexturePreviewTouchRecognizer(target: self, action: #selector(touched(_:)))
        touch.delegate = self
        addGestureRecognizer(touch)
        // Two fingers' pinch, and a trackpad's.
        let scale = UIPinchGestureRecognizer(target: self, action: #selector(scaled(_:)))
        scale.delegate = self
        addGestureRecognizer(scale)
        let wheel = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
        wheel.allowedScrollTypesMask = .all
        wheel.allowedTouchTypes = []
        wheel.delegate = self
        addGestureRecognizer(wheel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ original: ColoredMesh?, _ painted: ColoredMesh?, _ showPainted: Bool, _ palette: [String]?, _ resets: Int, _ background: Int) {
        if original != self.original {
            self.original = original
            load(original) { $0.original = $1 }
        }
        if painted != self.painted {
            self.painted = painted
            load(painted) { $0.painted = $1 }
        }
        let colors = palette?.map(Self.parseColor)
        queueEvent { renderer in
            renderer.showPainted = showPainted
            renderer.palette = colors
            renderer.background = background
        }
        if resets != self.resets {
            self.resets = resets
            queueEvent { $0.resetView() }
        }
        requestRender()
    }

    /// The mesh and its colours read off the GL thread, then handed to the renderer.
    private func load(_ mesh: ColoredMesh?, _ set: @escaping @Sendable (TexturePreviewRenderer, LoadedMesh?) -> Void) {
        guard let mesh else {
            queueEvent { set($0, nil) }
            requestRender()
            return
        }
        loader.async { [renderer, isShutdown, weak self] in
            if isShutdown.isSet { return }
            // A texture file that cannot be read leaves the mesh in its colours.
            let texture = mesh.texture.flatMap { try? MeshTextures.read(URL(filePath: $0.value)) }
            let loaded = try? LoadedMesh(
                MeshFiles.read(URL(filePath: mesh.mesh.value)),
                MeshColors.read(URL(filePath: mesh.colors.value)),
                texture
            )
            renderer.queueEvent { set($0, loaded) }
            // On the main thread, where the view must go if this holds it last.
            DispatchQueue.main.async { self?.requestRender() }
        }
    }

    func release() {
        isShutdown.set()
    }

    /// GLSurfaceView.queueEvent(): `event` runs on the GL thread, before the frame asked for next.
    private nonisolated func queueEvent(_ event: @escaping @Sendable (TexturePreviewRenderer) -> Void) {
        renderer.queueEvent(event)
    }

    // iOS: positions and lengths are in points, which Kotlin divides its pixels by the density for.
    private var lastX: CGFloat = 0
    private var lastY: CGFloat = 0
    /// The fingers down at the last event.
    private var pointers: Set<ObjectIdentifier> = []
    /// How far the pinch had gone at its last change.
    private var lastScale: CGFloat = 1
    /// Where the scroll had gone at its last turn.
    private var lastScroll: CGFloat = 0

    @objc private func scaled(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            if recognizer.state == .began { lastScale = 1 }
            let factor = Float(recognizer.scale / lastScale)
            lastScale = recognizer.scale
            if factor > 0 && factor.isFinite { zoom(factor) }
        default:
            lastScale = 1
        }
    }

    /// TexturePreviewCanvas::on_mouse()'s wheel: a tenth closer or farther a
    /// notch, which is ten points of UIKit's scroll, as the plate view counts them.
    @objc private func scrolled(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            if recognizer.state == .began { lastScroll = 0 }
            let scroll = recognizer.translation(in: self).y
            let notches = (scroll - lastScroll) / 10
            lastScroll = scroll
            zoom(Float(pow(1.1, notches)))
        default:
            lastScroll = 0
        }
    }

    private func zoom(_ factor: Float) {
        queueEvent { $0.zoom = min(max($0.zoom * factor, 0.1), 20) }
        requestRender()
    }

    /// TexturePreviewCanvas::on_mouse(): one finger turns the model, half a
    /// degree a point; two fingers move it and pinch to zoom.
    @objc private func touched(_ recognizer: TexturePreviewTouchRecognizer) {
        let fingers = Set(recognizer.fingers.map { ObjectIdentifier($0) })
        let active = fingers.count
        if active == 0 || recognizer.state == .ended || recognizer.state == .cancelled {
            // ACTION_UP and ACTION_CANCEL.
            pointers = []
            return
        }
        let points = recognizer.fingers.map { $0.location(in: self) }
        let x = points.map(\.x).reduce(0, +) / CGFloat(active)
        let y = points.map(\.y).reduce(0, +) / CGFloat(active)
        // The right and the middle button move the model, as two fingers do.
        let moving = active >= 2 || recognizer.movesView
        if fingers != pointers {
            // ACTION_DOWN, ACTION_POINTER_DOWN and ACTION_POINTER_UP.
            pointers = fingers
            lastX = x
            lastY = y
            return
        }
        // ACTION_MOVE
        let dx = Float(x - lastX)
        let dy = Float(y - lastY)
        lastX = x
        lastY = y
        let width = Float(bounds.width)
        let height = Float(bounds.height)
        if moving {
            queueEvent { renderer in
                if width > 0 { renderer.panX += dx / width * renderer.radius * 2 / renderer.zoom }
                if height > 0 { renderer.panY -= dy / height * renderer.radius * 2 / renderer.zoom }
            }
        } else {
            queueEvent { renderer in
                renderer.rotY += dx * 0.5
                renderer.rotX = min(max(renderer.rotX + dy * 0.5, -89), 89)
            }
        }
        requestRender()
    }

    /// The preview's own recognizers work together; every other one fails to them.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other.view === self
    }

    private static func parseColor(_ color: String) -> Int {
        let digits = color.hasPrefix("#") ? String(color.dropFirst()) : color
        return Int(digits.take(6), radix: 16) ?? 0x808080
    }
}

/// The fingers on the preview from the first one's touch to the last one's
/// lift, as GLSurfaceView.onTouchEvent() is told of them: the recognizer
/// begins with the first, which keeps the touches from the views around it.
private final class TexturePreviewTouchRecognizer: UIGestureRecognizer {
    /// The fingers down.
    private(set) var fingers: [UITouch] = []
    /// The mouse's right or middle button holds the view, not its left one.
    private(set) var movesView = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if fingers.isEmpty { movesView = !event.buttonMask.isEmpty && !event.buttonMask.contains(.primary) }
        fingers.append(contentsOf: touches)
        state = state == .possible ? .began : .changed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        fingers.removeAll(where: touches.contains)
        state = fingers.isEmpty ? .ended : .changed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        fingers.removeAll(where: touches.contains)
        state = fingers.isEmpty ? .cancelled : .changed
    }

    override func reset() {
        super.reset()
        fingers = []
        movesView = false
    }
}

/// A mesh with the palette index of each triangle, and its textures when it
/// shows them; a texture file of another count of triangles is left out, as
/// render_textured_original() draws nothing of UVs that do not fit the mesh.
final class LoadedMesh: Sendable {
    let mesh: MeshData
    let colors: MeshColors.Data
    let texture: MeshTextures.Data?

    init(_ mesh: MeshData, _ colors: MeshColors.Data, _ texture: MeshTextures.Data? = nil) {
        self.mesh = mesh
        self.colors = colors
        self.texture = texture.flatMap { $0.faceCount * 3 == mesh.cornerCount ? $0 : nil }
    }
}

final class TexturePreviewRenderer: GLRenderer, @unchecked Sendable {
    /// GLSurfaceView's mEventQueue, whose events the GL thread runs before a frame.
    private let events = Mutex<[@Sendable (TexturePreviewRenderer) -> Void]>([])

    // Set on the GL thread only.
    var original: LoadedMesh? {
        didSet {
            originalArray?.release()
            originalArray = nil
            if let original { frame(original) }
        }
    }
    var painted: LoadedMesh? {
        didSet {
            paintedArray?.release()
            paintedArray = nil
            if original == nil, let painted { frame(painted) }
        }
    }
    var showPainted = false
    var palette: [Int]?
    var background = 0xFFEE_EEEE

    // TexturePreviewCanvas's camera.
    var zoom: Float = 1
    var rotX: Float = -30
    var rotY: Float = 30
    var panX: Float = 0
    var panY: Float = 0
    var radius: Float = 1
    private var center = Vec3.zero

    private var program: GLuint = 0
    private var originalArray: ColoredArray?
    private var paintedArray: ColoredArray?

    /// The palette the painted mesh's colours were last uploaded with.
    private var paintedColors: [Int]?

    func queueEvent(_ event: @escaping @Sendable (TexturePreviewRenderer) -> Void) {
        events.withLock { $0.append(event) }
    }

    /// reset_view()
    func resetView() {
        zoom = 1
        rotX = -30
        rotY = 30
        panX = 0
        panY = 0
    }

    /// update_bounding_box(): the camera looks at the mesh's centre from three of its radii.
    private func frame(_ loaded: LoadedMesh) {
        let bounds = loaded.mesh.bounds
        center = bounds.center()
        let size = bounds.size()
        let half = Float(sqrt(size.x * size.x + size.y * size.y + size.z * size.z) / 2.0)
        radius = half >= 1e-6 ? half : 1
    }

    /// onSurfaceCreated()
    func contextCreated() {
        program = Self.compileProgram()
        originalArray = nil
        paintedArray = nil
        paintedColors = nil
    }

    /// onDrawFrame(), after the events queued for the GL thread. The viewport is set, as onSurfaceChanged() sets it.
    func draw(framebuffer: GLuint, width: Int, height: Int) {
        let queued = events.withLock { events in
            defer { events = [] }
            return events
        }
        for event in queued { event(self) }

        glClearColor(
            Float((background >> 16) & 0xFF) / 255,
            Float((background >> 8) & 0xFF) / 255,
            Float(background & 0xFF) / 255,
            1
        )
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT))
        guard let array = showPainted && painted != nil ? shownPainted() : shownOriginal() else { return }
        glEnable(GLenum(GL_DEPTH_TEST))

        // TexturePreviewCanvas::render(): a 45 degree perspective at radius * 3 / zoom.
        let aspect = Float(width) / Float(height)
        let distance = radius * 3 / zoom
        let near = distance * 0.01
        let far = distance * 10
        let f = 1 / Float(tan(45.0 / 2.0 * Double.pi / 180.0))
        var projection = [Float](repeating: 0, count: 16)
        projection[0] = f / aspect
        projection[5] = f
        projection[10] = (far + near) / (near - far)
        projection[11] = -1
        projection[14] = 2 * far * near / (near - far)
        func rotation(_ degrees: Float, _ axis: Vec3) -> Affine3 {
            Affine3.fromPositionOrientation(Vec3.zero, Quaternion.angleAxis(Double(degrees) * Double.pi / 180.0, axis))
        }
        let modelView = (
            Affine3()
                .translated(Vec3(x: 0.0, y: 0.0, z: Double(-distance)))
                .translated(Vec3(x: Double(panX), y: Double(panY), z: 0.0))
                * rotation(rotX, Vec3.unitX)
                * rotation(rotY, Vec3.unitY)
        ).translated(-center).toFloatArray()

        glUseProgram(program)
        glUniformMatrix4fv(glGetUniformLocation(program, "projection_matrix"), 1, GLboolean(GL_FALSE), projection)
        glUniformMatrix4fv(glGetUniformLocation(program, "view_model_matrix"), 1, GLboolean(GL_FALSE), modelView)
        glUniform1i(glGetUniformLocation(program, "texture_sampler"), 0)
        array.draw(glGetUniformLocation(program, "use_texture"))
        glUseProgram(0)
    }

    private func shownOriginal() -> ColoredArray? {
        guard let loaded = original else { return nil }
        if let originalArray { return originalArray }
        let array = ColoredArray(loaded, nil)
        originalArray = array
        return array
    }

    private func shownPainted() -> ColoredArray? {
        guard let loaded = painted else { return nil }
        guard let array = paintedArray else {
            let array = ColoredArray(loaded, palette)
            paintedArray = array
            paintedColors = palette
            return array
        }
        if paintedColors != palette {
            array.recolor(loaded, palette)
            paintedColors = palette
        }
        return array
    }

    /// The positions and normals of a mesh in one buffer, the colours of its
    /// corners in another, and with its textures the UVs of its corners in a
    /// third and the corners in the order of their textures in a fourth.
    private final class ColoredArray {
        private var vertexArray: GLuint = 0
        private var buffers: [GLuint] = [0, 0, 0, 0]
        private let cornerCount: Int
        private let groups: [MeshTextures.Group]?
        private var textures: [GLuint]

        init(_ loaded: LoadedMesh, _ palette: [Int]?) {
            cornerCount = loaded.mesh.cornerCount
            groups = loaded.texture?.groups
            textures = [GLuint](repeating: 0, count: loaded.texture?.images.count ?? 0)
            glGenVertexArrays(1, &vertexArray)
            glBindVertexArray(vertexArray)
            glGenBuffers(4, &buffers)
            glBindBuffer(GLenum(GL_ARRAY_BUFFER), buffers[0])
            loaded.mesh.vertices.withUnsafeBytes { vertices in
                glBufferData(GLenum(GL_ARRAY_BUFFER), vertices.count, vertices.baseAddress, GLenum(GL_STATIC_DRAW))
            }
            let stride = GLsizei(MeshFiles.floatsPerCorner * MemoryLayout<Float>.size)
            glEnableVertexAttribArray(TexturePreviewRenderer.position)
            glVertexAttribPointer(TexturePreviewRenderer.position, 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), stride, nil)
            glEnableVertexAttribArray(TexturePreviewRenderer.normal)
            glVertexAttribPointer(
                TexturePreviewRenderer.normal, 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), stride,
                UnsafeRawPointer(bitPattern: 3 * MemoryLayout<Float>.size)
            )
            glBindBuffer(GLenum(GL_ARRAY_BUFFER), buffers[1])
            cornerColors(loaded, palette).withUnsafeBytes { colors in
                glBufferData(GLenum(GL_ARRAY_BUFFER), colors.count, colors.baseAddress, GLenum(GL_DYNAMIC_DRAW))
            }
            glEnableVertexAttribArray(TexturePreviewRenderer.color)
            glVertexAttribPointer(TexturePreviewRenderer.color, 4, GLenum(GL_UNSIGNED_BYTE), GLboolean(GL_TRUE), 4, nil)
            if let texture = loaded.texture {
                glBindBuffer(GLenum(GL_ARRAY_BUFFER), buffers[2])
                texture.uvs.withUnsafeBytes { uvs in
                    glBufferData(GLenum(GL_ARRAY_BUFFER), uvs.count, uvs.baseAddress, GLenum(GL_STATIC_DRAW))
                }
                glEnableVertexAttribArray(TexturePreviewRenderer.texCoord)
                glVertexAttribPointer(
                    TexturePreviewRenderer.texCoord, 2, GLenum(GL_FLOAT), GLboolean(GL_FALSE), GLsizei(2 * MemoryLayout<Float>.size), nil
                )
                glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), buffers[3])
                texture.order.withUnsafeBytes { order in
                    glBufferData(GLenum(GL_ELEMENT_ARRAY_BUFFER), order.count, order.baseAddress, GLenum(GL_STATIC_DRAW))
                }
            }
            glBindVertexArray(0)
            glBindBuffer(GLenum(GL_ARRAY_BUFFER), 0)
            glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), 0)
            if let texture = loaded.texture { upload(texture) }
        }

        /// upload_textures(): every image that decoded becomes a texture that
        /// repeats and is filtered linearly; the rows are packed as the
        /// engine wrote them.
        private func upload(_ texture: MeshTextures.Data) {
            if textures.isEmpty { return }
            glGenTextures(GLsizei(textures.count), &textures)
            glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 1)
            for (index, image) in texture.images.enumerated() {
                guard let pixels = image.pixels, image.width > 0, image.height > 0 else {
                    glDeleteTextures(1, &textures[index])
                    textures[index] = 0
                    continue
                }
                glBindTexture(GLenum(GL_TEXTURE_2D), textures[index])
                glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_REPEAT)
                glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_REPEAT)
                glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
                glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
                pixels.withUnsafeBytes { bytes in
                    glTexImage2D(
                        GLenum(GL_TEXTURE_2D), 0, GL_RGB, GLsizei(image.width), GLsizei(image.height), 0, GLenum(GL_RGB), GLenum(GL_UNSIGNED_BYTE),
                        bytes.baseAddress
                    )
                }
            }
            glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 4)
            glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        }

        func recolor(_ loaded: LoadedMesh, _ palette: [Int]?) {
            glBindBuffer(GLenum(GL_ARRAY_BUFFER), buffers[1])
            cornerColors(loaded, palette).withUnsafeBytes { colors in
                glBufferSubData(GLenum(GL_ARRAY_BUFFER), 0, colors.count, colors.baseAddress)
            }
            glBindBuffer(GLenum(GL_ARRAY_BUFFER), 0)
        }

        /// Large arrays drawn a part at a time, as GlVertexArray draws them;
        /// with textures, the triangles of each texture with it bound, those
        /// of a texture that did not load in their colours (`useTexture` is
        /// the shader's switch), as render_textured_original() draws them.
        func draw(_ useTexture: GLint) {
            glBindVertexArray(vertexArray)
            if let groups {
                glActiveTexture(GLenum(GL_TEXTURE0))
                var drawn = 0
                for group in groups {
                    let texture = textures.getOrNull(group.texture) ?? 0
                    glUniform1i(useTexture, texture != 0 ? 1 : 0)
                    glBindTexture(GLenum(GL_TEXTURE_2D), texture)
                    var first = 0
                    while first < group.cornerCount {
                        if drawn > 0 { glFlush() }
                        let count = min(TexturePreviewRenderer.cornersPerPass, group.cornerCount - first)
                        glDrawElements(
                            GLenum(GL_TRIANGLES), GLsizei(count), GLenum(GL_UNSIGNED_INT),
                            UnsafeRawPointer(bitPattern: (group.firstCorner + first) * MemoryLayout<UInt32>.size)
                        )
                        first += count
                        drawn += count
                    }
                }
                glBindTexture(GLenum(GL_TEXTURE_2D), 0)
            } else {
                glUniform1i(useTexture, 0)
                var first = 0
                while first < cornerCount {
                    if first > 0 { glFlush() }
                    let count = min(TexturePreviewRenderer.cornersPerPass, cornerCount - first)
                    glDrawArrays(GLenum(GL_TRIANGLES), GLint(first), GLsizei(count))
                    first += count
                }
            }
            glBindVertexArray(0)
        }

        func release() {
            glDeleteBuffers(4, &buffers)
            glDeleteVertexArrays(1, &vertexArray)
            if !textures.isEmpty { glDeleteTextures(GLsizei(textures.count), &textures) }
        }

        /// set_filament_color_map(): each triangle in its palette colour, or in
        /// the colour `palette` gives that colour; grey without one (glColor3f(0.7)).
        private func cornerColors(_ loaded: LoadedMesh, _ palette: [Int]?) -> [UInt8] {
            let own = loaded.colors.palette
            let faces = loaded.colors.faces
            let triangles = cornerCount / 3
            var bytes = [UInt8](repeating: 0, count: cornerCount * 4)
            for triangle in 0..<triangles {
                let index = triangle < faces.count ? faces[triangle] : MeshColors.none
                let color: Int = if index < 0 || index >= own.count {
                    TexturePreviewRenderer.noColor
                } else if let palette, index < palette.count {
                    palette[index]
                } else {
                    own[index]
                }
                for corner in 0..<3 {
                    let at = (triangle * 3 + corner) * 4
                    bytes[at] = UInt8(truncatingIfNeeded: color >> 16)
                    bytes[at + 1] = UInt8(truncatingIfNeeded: color >> 8)
                    bytes[at + 2] = UInt8(truncatingIfNeeded: color)
                    bytes[at + 3] = 0xFF
                }
            }
            return bytes
        }
    }

    fileprivate static let position: GLuint = 0
    fileprivate static let normal: GLuint = 1
    fileprivate static let color: GLuint = 2
    fileprivate static let texCoord: GLuint = 3
    fileprivate static let noColor = 0xB3B3B3
    fileprivate static let cornersPerPass = 3 * 262_144

    // TexturePreviewCanvas draws with the fixed pipeline: GL_COLOR_MATERIAL
    // takes the colour for ambient and diffuse, the scene's ambient is 0.2,
    // and LIGHT0 adds 0.3 ambient and 0.8 diffuse from (0.5, 1, 1) in eye space.
    // A textured triangle is lit white (glColor3f(1, 1, 1)), and
    // GL_MODULATE multiplies the texture's colour by that light.
    private static let vertexShader = """
        #version 300 es
        layout(location = 0) in vec3 v_position;
        layout(location = 1) in vec3 v_normal;
        layout(location = 2) in vec4 v_color;
        layout(location = 3) in vec2 v_tex_coord;
        uniform mat4 view_model_matrix;
        uniform mat4 projection_matrix;
        out vec4 color;
        out vec3 light;
        out vec2 tex_coord;
        void main() {
            vec3 normal = normalize(mat3(view_model_matrix) * v_normal);
            float diffuse = max(dot(normal, normalize(vec3(0.5, 1.0, 1.0))), 0.0);
            color = vec4(min(v_color.rgb * (0.5 + 0.8 * diffuse), vec3(1.0)), 1.0);
            light = min(vec3(0.5 + 0.8 * diffuse), vec3(1.0));
            tex_coord = v_tex_coord;
            gl_Position = projection_matrix * view_model_matrix * vec4(v_position, 1.0);
        }

        """
    private static let fragmentShader = """
        #version 300 es
        precision mediump float;
        uniform bool use_texture;
        uniform sampler2D texture_sampler;
        in vec4 color;
        in vec3 light;
        in vec2 tex_coord;
        out vec4 out_color;
        void main() {
            out_color = use_texture ? vec4(light * texture(texture_sampler, tex_coord).rgb, 1.0) : color;
        }

        """

    private static func compileProgram() -> GLuint {
        func compile(_ type: GLenum, _ source: String) -> GLuint {
            let shader = glCreateShader(type)
            source.withCString { text in
                var sources: UnsafePointer<GLchar>? = text
                glShaderSource(shader, 1, &sources, nil)
            }
            glCompileShader(shader)
            var status: GLint = 0
            glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &status)
            if status != GL_TRUE {
                var log = [GLchar](repeating: 0, count: 1024)
                glGetShaderInfoLog(shader, GLsizei(log.count), nil, &log)
                let text = String(decoding: log.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                // An exception of onSurfaceCreated() ends Android's GL thread, and the app.
                fatalError("Compiling the texture preview shader failed: \(text)")
            }
            return shader
        }
        let vertex = compile(GLenum(GL_VERTEX_SHADER), vertexShader)
        let fragment = compile(GLenum(GL_FRAGMENT_SHADER), fragmentShader)
        let program = glCreateProgram()
        glAttachShader(program, vertex)
        glAttachShader(program, fragment)
        glLinkProgram(program)
        glDeleteShader(vertex)
        glDeleteShader(fragment)
        return program
    }
}
