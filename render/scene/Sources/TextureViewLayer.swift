// Port of :render:scene TextureViewLayer.kt of the Android version.

import Accelerate
import CoreModel
import Foundation
import ImageIO
import OpenGLES
import OSLog
import Synchronization

/// What GLGizmoTextureDisplacement draws on the first model part of the
/// object it is open on (render_painter_gizmo()): the View row's "Fast"
/// (render_shaded_preview_mesh(), in the part's place) or "Checker" and
/// "Distortion" (render_uvcheck_mesh(), over its painted area) of the `view`
/// file; the UV editor's islands selected in its pane
/// (render_island_overlay()); and the layer's seams with the start of a seam
/// path (render_seam_overlay()). The part is the volume drawn from one of
/// `volumeKeys` in every copy. The shaders take the active layer as its
/// controls show it, so a slider moves the fast preview at once.
public struct TextureView: Hashable, Sendable {
    public var volumeKeys: Set<String>
    /// The view's file (TextureViewFile); nil shows the part as it is.
    public var view: ScenePath?
    public var depth: Double
    public var tileSize: Double
    public var rotation: Double
    public var offsetU: Double
    public var offsetV: Double
    public var invert: Bool
    public var midlevel: Double
    public var tile: Bool
    public var mirroredRepeat: Bool
    /// Where the part's own coordinates lie in the frame its volume is drawn in
    /// (column-major; the object's own mesh is drawn in the object's), which the
    /// seams and the islands below are in; nil for the same.
    public var inObject: [Float]?
    /// Segments in the part's own coordinates, six floats each: the seams, and the edges of the seam path's start.
    public var seams: [Float]?
    public var ring: [Float]?
    /// Marking seams, or with "Wireframe" on: the seams are drawn over everything.
    public var seamsOnTop: Bool
    /// The islands selected in the UV editor, triangles in the part's own coordinates, nine floats each.
    public var islands: [Float]?
    /// The islands an island drag in the UV editor moves, and how far: a 2 x 3
    /// affine (row-major) the fast preview's uvs of their triangles go through.
    public var draggedIslands: Set<Int>
    public var islandDelta: [Float]?

    public init(
        volumeKeys: Set<String>,
        view: ScenePath? = nil,
        depth: Double = 0.4,
        tileSize: Double = 12.5,
        rotation: Double = 0.0,
        offsetU: Double = 0.0,
        offsetV: Double = 0.0,
        invert: Bool = false,
        midlevel: Double = 0.0,
        tile: Bool = true,
        mirroredRepeat: Bool = false,
        inObject: [Float]? = nil,
        seams: [Float]? = nil,
        ring: [Float]? = nil,
        seamsOnTop: Bool = false,
        islands: [Float]? = nil,
        draggedIslands: Set<Int> = [],
        islandDelta: [Float]? = nil
    ) {
        self.volumeKeys = volumeKeys
        self.view = view
        self.depth = depth
        self.tileSize = tileSize
        self.rotation = rotation
        self.offsetU = offsetU
        self.offsetV = offsetV
        self.invert = invert
        self.midlevel = midlevel
        self.tile = tile
        self.mirroredRepeat = mirroredRepeat
        self.inObject = inObject
        self.seams = seams
        self.ring = ring
        self.seamsOnTop = seamsOnTop
        self.islands = islands
        self.draggedIslands = draggedIslands
        self.islandDelta = islandDelta
    }
}

/// A texture view file and its images, read off the GL thread.
final class LoadedTextureView: Sendable {
    let path: String
    let file: TextureViewFile
    let height: TextureImage?
    let color: TextureImage?

    init(path: String, file: TextureViewFile, height: TextureImage?, color: TextureImage?) {
        self.path = path
        self.file = file
        self.height = height
        self.color = color
    }

    static func load(_ path: ScenePath) -> LoadedTextureView? {
        guard let file = try? TextureViewFile.read(URL(filePath: path.value)) else { return nil }
        return LoadedTextureView(path: path.value, file: file, height: readTextureImage(file.heightImage), color: readTextureImage(file.colorImage))
    }
}

/// An image file as RGBA bytes, unpremultiplied; nil for none.
/// iOS: ImageIO decodes, and vImage converts to RGBA bytes with straight alpha, rows from the top,
/// as Android's ARGB_8888 bitmap copies its pixels.
func readTextureImage(_ path: String) -> TextureImage? {
    if path.isEmpty { return nil }
    guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let format = vImage_CGImageFormat(
              bitsPerComponent: 8,
              bitsPerPixel: 32,
              colorSpace: colorSpace,
              bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
          ),
          let buffer = try? vImage_Buffer(cgImage: image, format: format)
    else { return nil }
    defer { buffer.free() }
    let width = Int(buffer.width)
    let height = Int(buffer.height)
    guard width > 0, height > 0, let pixels = buffer.data else { return nil }
    var rgba = [UInt8](repeating: 0, count: width * height * 4)
    rgba.withUnsafeMutableBytes { bytes in
        for row in 0..<height {
            let from = UnsafeRawBufferPointer(start: pixels + row * buffer.rowBytes, count: width * 4)
            UnsafeMutableRawBufferPointer(rebasing: bytes[row * width * 4..<(row + 1) * width * 4]).copyMemory(from: from)
        }
    }
    return TextureImage(width: width, height: height, rgba: rgba)
}

/// Draws a `TextureView` on the GL thread for PlateRenderer, with OrcaSlicer's
/// texture_displacement_shaded and texture_displacement_uvcheck shaders.
final class TextureViewRenderer: @unchecked Sendable {
    private let assets: Bundle

    // @Volatile
    var view: TextureView? {
        get { viewState.withLock { $0 } }
        set { viewState.withLock { $0 = newValue } }
    }

    // @Volatile
    var loaded: LoadedTextureView? {
        get { loadedState.withLock { $0 } }
        set { loadedState.withLock { $0 = newValue } }
    }

    private let viewState = Mutex<TextureView?>(nil)
    private let loadedState = Mutex<LoadedTextureView?>(nil)

    private var shaded: GlProgram?
    private var uvcheck: GlProgram?
    private var programsTried = false

    // What is on the GPU, with what it was made from.
    private var mesh: GlVertexArray?
    private var meshOf: LoadedTextureView?
    private var meshDragged: Set<Int> = []
    private var heightTexture: GLuint = 0
    private var colorTexture: GLuint = 0
    private var texturesOf: LoadedTextureView?
    private var seams: (first: [Float], second: GlVertexArray)?
    private var ring: (first: [Float], second: GlVertexArray)?
    private var islands: (first: [Float], second: GlVertexArray)?

    init(_ assets: Bundle) {
        self.assets = assets
    }

    /// A new context: the names of the old one are gone.
    func onContextCreated() {
        shaded = nil
        uvcheck = nil
        programsTried = false
        mesh = nil
        meshOf = nil
        heightTexture = 0
        colorTexture = 0
        texturesOf = nil
        seams = nil
        ring = nil
        islands = nil
    }

    /// The view shown: its file loaded for the view it names.
    private func shown() -> (view: TextureView, loaded: LoadedTextureView)? {
        guard let view, let loaded, loaded.path == view.view?.value else { return nil }
        return (view, loaded)
    }

    /// render_painter_gizmo(): the shaded view stands in for the part, which is not drawn under it.
    func hides(_ sceneObject: SceneObject) -> Bool {
        guard let (view, loaded) = shown() else { return false }
        return !sceneObject.overlay && view.volumeKeys.contains(sceneObject.key) && loaded.file.view == 0 && fastReady(loaded)
    }

    /// shaded_preview_ready(): the shader and the height texture are there.
    private func fastReady(_ loaded: LoadedTextureView) -> Bool { loaded.height != nil && programs().shaded != nil }

    private func programs() -> (shaded: GlProgram?, uvcheck: GlProgram?) {
        if !programsTried {
            programsTried = true
            // A driver may refuse the shaded shader's 64-entry palette; the view then shows the part as it is.
            shaded = program("texture_displacement_shaded")
            uvcheck = program("texture_displacement_uvcheck")
        }
        return (shaded, uvcheck)
    }

    private func program(_ name: String) -> GlProgram? {
        do {
            return try GlProgram(assets, name)
        } catch {
            Self.log.warning("\(name, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// render_shaded_preview_mesh() or render_uvcheck_mesh() in every copy of
    /// the part, after the volumes, then render_island_overlay().
    func renderSurface(_ frame: SceneFrame, _ objects: [SceneObject], _ flat: GlProgram) {
        guard let view else { return }
        let copies = objects.filter { view.volumeKeys.contains($0.key) && !$0.overlay }
        if copies.isEmpty { return }
        if let (_, loaded) = shown() {
            upload(loaded, view.draggedIslands)
            if let array = mesh {
                glEnable(GLenum(GL_DEPTH_TEST))
                if loaded.file.view == 0 {
                    if let program = programs().shaded, heightTexture != 0, let height = loaded.height {
                        renderFast(program, frame, copies, view, loaded.file, height, array)
                    }
                } else if let program = programs().uvcheck {
                    renderCheck(program, frame, copies, view, loaded.file, array)
                }
                glDisable(GLenum(GL_DEPTH_TEST))
            }
        }
        guard let islandArray = lines(view.islands, &islands, GLenum(GL_TRIANGLES)) else { return }
        // Above the paint tint (a larger offset), translucent, no depth writes - a marker, not geometry.
        glEnable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
        glPolygonOffset(-2, -2)
        glDepthMask(GLboolean(GL_FALSE))
        flat.use()
        flat.setMatrix4("projection_matrix", frame.projection)
        flat.setVec4("uniform_color", 0.10, 0.55, 0.95, 0.45)
        for copy in copies {
            flat.setMatrix4("view_model_matrix", (frame.view * partWorld(copy, view.inObject)).toFloatArray())
            islandArray.draw()
        }
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// render_seam_overlay(): the marked seams in red and the seam path's
    /// start in green, over everything while seams are being marked or the
    /// wireframe shows, else on the surface.
    func renderSeams(_ frame: SceneFrame, _ objects: [SceneObject], _ flat: GlProgram, _ lineWidth: (Float) -> Float) {
        guard let view else { return }
        let seamArray = lines(view.seams, &seams, GLenum(GL_LINES))
        let ringArray = lines(view.ring, &ring, GLenum(GL_LINES))
        if seamArray == nil && ringArray == nil { return }
        let copies = objects.filter { view.volumeKeys.contains($0.key) && !$0.overlay }
        if view.seamsOnTop {
            glDisable(GLenum(GL_DEPTH_TEST))
        } else {
            glEnable(GLenum(GL_DEPTH_TEST))
            glDepthFunc(GLenum(GL_LEQUAL))
        }
        flat.use()
        flat.setMatrix4("projection_matrix", frame.projection)
        glLineWidth(lineWidth(Self.seamWidth * frame.pixelScale))
        for copy in copies {
            flat.setMatrix4("view_model_matrix", (frame.view * partWorld(copy, view.inObject)).toFloatArray())
            if let seamArray {
                flat.setVec4("uniform_color", 1, 0.15, 0.15, 1)
                seamArray.draw()
            }
            if let ringArray {
                flat.setVec4("uniform_color", 0.2, 1, 0.4, 1)
                ringArray.draw()
            }
        }
        glLineWidth(1)
        glDepthFunc(GLenum(GL_LESS))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// A vertex array of positions, made again when its array changes.
    private func lines(_ values: [Float]?, _ made: inout (first: [Float], second: GlVertexArray)?, _ mode: GLenum) -> GlVertexArray? {
        guard let values, !values.isEmpty else {
            made?.second.release()
            made = nil
            return nil
        }
        if let made, Self.same(made.first, values) { return made.second }
        made?.second.release()
        let array = GlVertexArray(data: GlVertexArray.floatBuffer(values), layout: [(GlProgram.position, 3)], mode: mode)
        made = (values, array)
        return array
    }

    /// Kotlin's === of two arrays: the same storage, which Swift's copies of an array share.
    private static func same(_ a: [Float], _ b: [Float]) -> Bool {
        a.withUnsafeBufferPointer { a in b.withUnsafeBufferPointer { b in a.baseAddress == b.baseAddress && a.count == b.count } }
    }

    /// rebuild_shaded_preview_mesh() and compute_shaded_active_faces(): the
    /// mesh goes up as the file has it, with the dragged islands' triangles
    /// flagged in the normal's second channel; the images go up once per file.
    private func upload(_ loaded: LoadedTextureView, _ dragged: Set<Int>) {
        if meshOf !== loaded || meshDragged != dragged {
            mesh?.release()
            var flagged = loaded.file.vertices
            if loaded.file.view == 0 && !dragged.isEmpty {
                // One value for the whole triangle: the shader moves the triangles whose three corners agree.
                for (face, chart) in loaded.file.faceCharts.enumerated() where dragged.contains(chart) {
                    for corner in 0..<3 { flagged[(face * 3 + corner) * TextureViewFile.floatsPerVertex + 4] = 1 }
                }
            }
            mesh = GlVertexArray(
                data: GlVertexArray.floatBuffer(flagged),
                layout: [(GlProgram.position, 3), (GlProgram.normal, 3), (GlProgram.texCoord, 2)],
                mode: GLenum(GL_TRIANGLES)
            )
            meshOf = loaded
            meshDragged = dragged
        }
        if texturesOf !== loaded {
            releaseTextures()
            heightTexture = loaded.height.map(texture) ?? 0
            colorTexture = loaded.color.map(texture) ?? 0
            texturesOf = loaded
        }
    }

    /// GLTexture::load_from_raw_data() without mipmaps, as the fast preview's height and colour are uploaded.
    private func texture(_ image: TextureImage) -> GLuint {
        var id: GLuint = 0
        glGenTextures(1, &id)
        glBindTexture(GLenum(GL_TEXTURE_2D), id)
        glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 1)
        image.rgba.withUnsafeBytes { pixels in
            glTexImage2D(
                GLenum(GL_TEXTURE_2D), 0, GL_RGBA, GLsizei(image.width), GLsizei(image.height), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE),
                pixels.baseAddress
            )
        }
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        return id
    }

    private func releaseTextures() {
        var names = [heightTexture, colorTexture].filter { $0 != 0 }
        if !names.isEmpty { glDeleteTextures(GLsizei(names.count), &names) }
        heightTexture = 0
        colorTexture = 0
    }

    /// The part's own coordinates to the world in `copy`: the copy's volume, then the part in it.
    private func partWorld(_ copy: SceneObject, _ inObject: [Float]?) -> Affine3 {
        guard let inObject, inObject.count == 16 else { return copy.world }
        return copy.world * Affine3(inObject.map { Double($0) })
    }

    /// The uniforms both shaders share, for one copy of the part.
    private func setCommon(_ program: GlProgram, _ frame: SceneFrame, _ copy: SceneObject, _ view: TextureView, _ file: TextureViewFile) {
        let world = partWorld(copy, file.inObject)
        program.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
        program.setMatrix4("projection_matrix", frame.projection)
        program.setMatrix4("volume_world_matrix", world.toFloatArray())
        if let clip = frame.clippingPlane, frame.clippedIndex == nil || frame.clippedIndex == copy.index {
            program.setVec4("clipping_plane", clip[0], clip[1], clip[2], clip[3])
        } else {
            program.setVec4("clipping_plane", 0, 0, 1, Float.greatestFiniteMagnitude)
        }
        program.setVec2("z_range", -Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
        // The shaders work on world-space normals (they project the texture in world millimetres, as the
        // bake does), so the normal matrix is the view rotation alone - no model part.
        program.setMatrix3("view_normal_matrix", frame.view.linearToFloatArray())
        program.setBoolean("volume_mirrored", world.isLeftHanded)
        // The texture frame is world space anchored at the part's origin (texture_displacement_bake_frame()).
        let anchor = world.translation()
        program.setVec3("tex_anchor", Float(anchor.x), Float(anchor.y), Float(anchor.z))
        program.setFloat("tiling_scale", Float(view.tileSize))
        program.setFloat("rotation_rad", Float(view.rotation * Double.pi / 180.0))
        program.setVec2("uv_offset", Float(view.offsetU), Float(view.offsetV))
        program.setBoolean("use_vertex_uv", file.useVertexUv)
        program.setInt("projection_mode", file.projectionMode)
        program.setVec3("patch_center", file.center[0], file.center[1], file.center[2])
        program.setVec3("patch_axis", file.axis[0], file.axis[1], file.axis[2])
    }

    private func renderFast(
        _ program: GlProgram,
        _ frame: SceneFrame,
        _ copies: [SceneObject],
        _ view: TextureView,
        _ file: TextureViewFile,
        _ height: TextureImage,
        _ mesh: GlVertexArray
    ) {
        program.use()
        // GLModel::render() sets "uniform_color" from the model's colour: GLVolume::NEUTRAL_COLOR.
        program.setVec4("uniform_color", 0.9, 0.9, 0.9, 1)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), heightTexture)
        // Match DecodedHeightTexture::sample()'s tiling; on ES the nearest thing to a zero border is CLAMP_TO_EDGE.
        let wrap = !view.tile ? GL_CLAMP_TO_EDGE : view.mirroredRepeat ? GL_MIRRORED_REPEAT : GL_REPEAT
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), wrap)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), wrap)
        program.setInt("height_tex", 0)
        program.setVec2("height_tex_texel", 1 / Float(height.width), 1 / Float(height.height))
        program.setFloat("depth_mm", Float(view.depth))
        // The uploaded texture's own aspect, which is what the sampler sees.
        program.setFloat("tex_aspect", Float(height.width) / Float(height.height))
        program.setBoolean("invert", view.invert)
        program.setFloat("midlevel", Float(view.midlevel))
        // The palette, in RGB for display and in Lab for the match; count 0 keeps the model's own colour.
        let colored = colorTexture != 0
        let count = colored ? min(file.paletteCount, Self.paletteMaxEntries) : 0
        program.setInt("palette_count", count)
        program.setBoolean("has_color_tex", colored)
        program.setBoolean("pure_only", colored && file.pureOnly)
        program.setFloat("prefer_pure_de", file.preferPureDe)
        for i in 0..<count {
            program.setVec3("palette_rgb[\(i)]", file.paletteRgb[i * 3], file.paletteRgb[i * 3 + 1], file.paletteRgb[i * 3 + 2])
            program.setVec3("palette_lab[\(i)]", file.paletteLab[i * 3], file.paletteLab[i * 3 + 1], file.paletteLab[i * 3 + 2])
            program.setInt("palette_a[\(i)]", file.paletteA[i])
            program.setInt("palette_b[\(i)]", file.paletteB[i])
        }
        if colored {
            program.setInt("color_tex", 1)
            glActiveTexture(GLenum(GL_TEXTURE1))
            glBindTexture(GLenum(GL_TEXTURE_2D), colorTexture)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), wrap)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), wrap)
            glActiveTexture(GLenum(GL_TEXTURE0))
        }
        // The live UV-editor island drag rides this 2x3 affine (identity except mid-drag).
        let d = view.islandDelta.flatMap { $0.count == 6 && !view.draggedIslands.isEmpty ? $0 : nil } ?? Self.identityDelta
        program.setVec4("island_delta_lin", d[0], d[1], d[3], d[4])
        program.setVec2("island_delta_tr", d[2], d[5])
        let eye = frame.view.inverse().translation()
        for copy in copies {
            setCommon(program, frame, copy, view, file)
            let anchor = partWorld(copy, file.inObject).translation()
            program.setVec3("eye_model_pos", Float(eye.x - anchor.x), Float(eye.y - anchor.y), Float(eye.z - anchor.z))
            mesh.draw()
        }
        glActiveTexture(GLenum(GL_TEXTURE1))
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    }

    private func renderCheck(
        _ program: GlProgram,
        _ frame: SceneFrame,
        _ copies: [SceneObject],
        _ view: TextureView,
        _ file: TextureViewFile,
        _ mesh: GlVertexArray
    ) {
        program.use()
        program.setInt("mode", file.view == 2 ? 1 : 0)
        program.setFloat("checker_freq", Self.checkerFreq)
        program.setFloat("tex_aspect", file.aspect)
        // Coincident with the base surface, so pulled toward the camera to win the depth test.
        glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
        glPolygonOffset(-1, -1)
        for copy in copies {
            setCommon(program, frame, copy, view, file)
            mesh.draw()
        }
        glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
    }

    private static let log = Logger(subsystem: "app.orcinus", category: "TextureView")
    /// PALETTE_MAX_ENTRIES: the shader's palette arrays.
    private static let paletteMaxEntries = 64
    /// render_uvcheck_mesh(): squares per texture tile.
    private static let checkerFreq: Float = 4
    /// render_seam_overlay()'s 4 px wide lines where the driver draws them.
    private static let seamWidth: Float = 4
    private static let identityDelta: [Float] = [1, 0, 0, 0, 1, 0]
}
