// Port of :render:scene ThumbnailRenderer.kt of the Android version.

import CoreModel
import Foundation
import OpenGLES

/// The thumbnails OrcaSlicer writes into G-code for the printer's screen
/// (GLCanvas3D::render_thumbnail with the orthographic camera the plater asks
/// for when it exports G-code): the printable model parts that stand on the
/// plate, seen from the default isometric view zoomed to them, drawn with
/// OrcaSlicer's thumbnail shader on a transparent background into a
/// multisampled framebuffer, and read back as RGBA, the bottom row first.
///
/// The desktop app renders them with the context of its 3D view; slicing does
/// not need the plate on screen, so this renderer makes an offscreen context of
/// its own on a thread of its own for every set of thumbnails.
public final class ThumbnailRenderer: Sendable {
    private let assets: Bundle
    private let dispatcher = DispatchQueue(label: "orca-thumbnails")

    /// Android's `context` gives the assets; here they are the package's own.
    /// Made on the main thread, it starts following the app into and out of
    /// the background (GLForeground), as drawing needs.
    public init() {
        assets = .module
        if Thread.isMainThread {
            MainActor.assumeIsolated { GLForeground.start() }
        } else {
            Task { @MainActor in GLForeground.start() }
        }
    }

    /// Renders [objects] standing on [plate], which stands at [origin] among
    /// the plates, in the colours of their filaments ([filamentColors],
    /// "#RRGGBB" by filament) at every one of [sizes] as [picture] asks, and
    /// writes each picture to the file [fileFor] names.
    public func render(
        objects: [PlateObject],
        plate: PlateDescription,
        origin: Point2,
        filamentColors: [String],
        sizes: [ThumbnailSize],
        picture: PlatePicture,
        fileFor: @escaping @Sendable (ThumbnailSize) -> ScenePath,
        /// The volumes the 3D view draws are the ones the thumbnails are drawn
        /// with: with smooth normals in the realistic view with "Smooth normals"
        /// (GLModel::init_from(its)).
        smoothNormals: Bool = false
    ) async throws -> [ThumbnailImage] {
        // Only while the app is in the foreground: iOS ends an app that draws in the background.
        try await withContext(dispatcher) { try GLForeground.draw {
            let plateBox = ThumbnailRenderer.buildVolume(plate, origin)
            let volumes = try self.visibleVolumes(objects, plate, plateBox, filamentColors, picture.printableOnly, smoothNormals)
            let context = try OffscreenContext()
            defer { context.close() }
            // GLCanvas3D::render_thumbnail(): the pick picture is drawn with the flat shader.
            let program = try GlProgram(self.assets, picture == .pick ? ThumbnailRenderer.flatShader : ThumbnailRenderer.thumbnailShader)
            // associate(): the last volume of a key.
            var arrays: [String: GlVertexArray] = [:]
            for volume in volumes {
                arrays[volume.scene.key] = GlVertexArray(
                    data: volume.scene.mesh.vertices,
                    layout: [(GlProgram.position, 3), (GlProgram.normal, 3)],
                    mode: GLenum(GL_TRIANGLES)
                )
            }
            defer {
                arrays.values.forEach { $0.release() }
                program.release()
            }
            return try sizes.compactMap { size in
                guard let pixels = self.renderFramebuffer(size, program, volumes, arrays, plateBox, picture) else { return nil }
                let path = fileFor(size)
                try Data(pixels).write(to: URL(fileURLWithPath: path.value))
                return ThumbnailImage(size: size, path: path)
            }
        } }
    }

    /// Plater::update_obj_preview_thumbnail(): [plateObject] alone, its first
    /// copy's volumes (render_thumbnail_internal() without the plate's box),
    /// seen from [view] by the orthographic camera zoomed to them, in the
    /// colours of their filaments ([filamentColors], "#RRGGBB" by filament),
    /// on a transparent background, written to [file] at [size]; null when it
    /// could not be drawn.
    public func renderObject(
        plateObject: PlateObject,
        filamentColors: [String],
        view: CameraView,
        size: ThumbnailSize,
        file: ScenePath,
        /// As [render]'s.
        smoothNormals: Bool = false
    ) async throws -> ThumbnailImage? {
        try await withContext(dispatcher) { try GLForeground.draw {
            let volumes = try self.objectVolumes(plateObject, filamentColors, smoothNormals)
            if volumes.isEmpty { return nil }
            let context = try OffscreenContext()
            defer { context.close() }
            let program = try GlProgram(self.assets, ThumbnailRenderer.thumbnailShader)
            var arrays: [String: GlVertexArray] = [:]
            for volume in volumes {
                arrays[volume.scene.key] = GlVertexArray(
                    data: volume.scene.mesh.vertices,
                    layout: [(GlProgram.position, 3), (GlProgram.normal, 3)],
                    mode: GLenum(GL_TRIANGLES)
                )
            }
            defer {
                arrays.values.forEach { $0.release() }
                program.release()
            }
            guard let pixels = self.renderFramebuffer(size, program, volumes, arrays, nil, .plate, view) else { return nil }
            try Data(pixels).write(to: URL(fileURLWithPath: file.value))
            return ThumbnailImage(size: size, path: file)
        } }
    }

    /// GLVolumeCollection::load_object_volume() of the object's first copy: its
    /// own mesh, its model parts and the filaments painted on it, each in the
    /// colour of its filament.
    private func objectVolumes(_ plateObject: PlateObject, _ filamentColors: [String], _ smoothNormals: Bool) throws -> [ThumbnailVolume] {
        let colors = filamentColors.map { parseFilamentColor($0) }
        let defaultColor = ColorRgba(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        func colorOf(_ extruder: Int) -> ColorRgba { colors.getOrNull(extruder - 1).flatMap { $0 } ?? defaultColor }
        guard let instance = plateObject.instances.first else { return [] }
        let meshes = MeshCache()
        meshes.smoothNormals = smoothNormals
        let copy = ThumbnailVolume(
            try SceneLoader.loadObject(0, plateObject, instance, colorOf(plateObject.extruderNumber), meshes),
            plateObject.extruderNumber,
            1
        )
        let parts = try plateObject.parts.filter { $0.type == .part }.map { part in
            let extruder = part.settings.extruderNumber > 0 ? part.settings.extruderNumber : plateObject.extruderNumber
            return ThumbnailVolume(try SceneLoader.loadPart(0, part, instance, colorOf(extruder), meshes), extruder, 1)
        }
        let painted = try plateObject.paintedMeshes.filter { $0.kind == .color }.map { mesh in
            let part = plateObject.parts.getOrNull(mesh.volume - 1)
            return ThumbnailVolume(try SceneLoader.loadPaintedMesh(0, mesh, instance, colorOf(mesh.state), meshes, part), mesh.state, 1)
        }
        return [copy] + painted + parts
    }

    /// A volume of the picture: its scene object, the filament it prints with
    /// (GLVolume::extruder_id) and the loaded_id of its copy
    /// (GLVolume::model_object_ID).
    private final class ThumbnailVolume {
        let scene: SceneObject
        let extruder: Int
        let labelId: Int

        init(_ scene: SceneObject, _ extruder: Int, _ labelId: Int) {
            self.scene = scene
            self.extruder = extruder
            self.labelId = labelId
        }
    }

    /// GLCanvas3D::render_thumbnail_internal() with use_plate_box: the model
    /// parts of the printable copies whose bounding box lies inside the plate's
    /// build volume and above the plate, without modifiers and the wipe tower
    /// (ThumbnailsParams parts_only), each in the colour of its filament. The
    /// engine numbers the copies of the plate's objects in their order
    /// (load_plate()), which the pick picture's colours are.
    private func visibleVolumes(
        _ objects: [PlateObject],
        _ plate: PlateDescription,
        _ buildVolume: Box3,
        _ filamentColors: [String],
        _ printableOnly: Bool,
        _ smoothNormals: Bool
    ) throws -> [ThumbnailVolume] {
        let colors = filamentColors.map { parseFilamentColor($0) }
        let defaultColor = plate.filamentColor
        func colorOf(_ extruder: Int) -> ColorRgba { colors.getOrNull(extruder - 1).flatMap { $0 } ?? defaultColor }
        let plateBox = Box3(min: Vec3(x: buildVolume.min.x, y: buildVolume.min.y, z: -1e10), max: buildVolume.max)
        let meshes = MeshCache()
        meshes.smoothNormals = smoothNormals
        var label = 0
        return try objects.flatMap { plateObject in
            try plateObject.instances.compactMap { instance -> (PlateInstance, Int)? in
                label += 1
                return instance.printable || !printableOnly ? (instance, label) : nil
            }
            .flatMap { instance, labelId in
                let copy = ThumbnailVolume(
                    try SceneLoader.loadObject(0, plateObject, instance, colorOf(plateObject.extruderNumber), meshes),
                    plateObject.extruderNumber,
                    labelId
                )
                let parts = try plateObject.parts
                    .filter { $0.type == .part }
                    .map { part in
                        let extruder = part.settings.extruderNumber > 0 ? part.settings.extruderNumber : plateObject.extruderNumber
                        return ThumbnailVolume(try SceneLoader.loadPart(0, part, instance, colorOf(extruder), meshes), extruder, labelId)
                    }
                // GLVolume::simple_render() draws a painted volume in the colour
                // of every filament it is painted with.
                let painted = try plateObject.paintedMeshes.filter { $0.kind == .color }.map { mesh in
                    let part = plateObject.parts.getOrNull(mesh.volume - 1)
                    return ThumbnailVolume(try SceneLoader.loadPaintedMesh(0, mesh, instance, colorOf(mesh.state), meshes, part), mesh.state, labelId)
                }
                let contained = { (volume: ThumbnailVolume) -> Bool in
                    let hull = ThumbnailRenderer.hullBox(volume.scene)
                    return plateBox.contains(hull) && hull.max.z > 0.0
                }
                return [copy].filter(contained) + (contained(copy) ? painted : []) + parts.filter(contained)
            }
        }
    }

    /// GLCanvas3D::render_thumbnail_framebuffer(): the picture of one size, or null when the framebuffer cannot be made.
    private func renderFramebuffer(
        _ size: ThumbnailSize,
        _ program: GlProgram,
        _ volumes: [ThumbnailVolume],
        _ arrays: [String: GlVertexArray],
        _ plateBuildVolume: Box3?,
        _ picture: PlatePicture,
        _ view: CameraView = .iso
    ) -> [UInt8]? {
        let w = size.width
        let h = size.height
        if w <= 0 || h <= 0 { return nil }
        var maxSamples: GLint = 0
        glGetIntegerv(GLenum(GL_MAX_SAMPLES), &maxSamples)
        let numSamples = Int(maxSamples) / 2
        // The pick picture's colours are ids, which multisampling would blend.
        let multisample = numSamples > 0 && picture != .pick

        // iOS: the framebuffer bound before, which Android's 0 stands for.
        var previous: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &previous)
        var renderFbo: GLuint = 0
        glGenFramebuffers(1, &renderFbo)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), renderFbo)
        var renderTex: GLuint = 0
        var renderTexBuffer: GLuint = 0
        if multisample {
            glGenRenderbuffers(1, &renderTexBuffer)
            glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderTexBuffer)
            glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), GLsizei(numSamples), GLenum(GL_RGBA8), GLsizei(w), GLsizei(h))
            glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), renderTexBuffer)
        } else {
            renderTex = colorTexture(w, h)
            glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_TEXTURE_2D), renderTex, 0)
        }
        var renderDepth: GLuint = 0
        glGenRenderbuffers(1, &renderDepth)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderDepth)
        if multisample {
            glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), GLsizei(numSamples), GLenum(GL_DEPTH_COMPONENT24), GLsizei(w), GLsizei(h))
        } else {
            glRenderbufferStorage(GLenum(GL_RENDERBUFFER), GLenum(GL_DEPTH_COMPONENT24), GLsizei(w), GLsizei(h))
        }
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_ATTACHMENT), GLenum(GL_RENDERBUFFER), renderDepth)
        var drawBuffers = [GLenum(GL_COLOR_ATTACHMENT0)]
        glDrawBuffers(1, &drawBuffers)

        var pixels: [UInt8]?
        if glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE) {
            renderInternal(w, h, program, volumes, arrays, plateBuildVolume, picture, view)
            var read = [UInt8](repeating: 0, count: w * h * 4)
            if multisample {
                var resolveFbo: GLuint = 0
                glGenFramebuffers(1, &resolveFbo)
                glBindFramebuffer(GLenum(GL_FRAMEBUFFER), resolveFbo)
                var resolveTex = colorTexture(w, h)
                glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_TEXTURE_2D), resolveTex, 0)
                glDrawBuffers(1, &drawBuffers)
                if glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE) {
                    glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), renderFbo)
                    glBindFramebuffer(GLenum(GL_DRAW_FRAMEBUFFER), resolveFbo)
                    glBlitFramebuffer(0, 0, GLint(w), GLint(h), 0, 0, GLint(w), GLint(h), GLbitfield(GL_COLOR_BUFFER_BIT), GLenum(GL_LINEAR))
                    glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), resolveFbo)
                    glReadPixels(0, 0, GLsizei(w), GLsizei(h), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &read)
                    pixels = read
                }
                glDeleteTextures(1, &resolveTex)
                glDeleteFramebuffers(1, &resolveFbo)
            } else {
                glReadPixels(0, 0, GLsizei(w), GLsizei(h), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &read)
                pixels = read
            }
        }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), GLuint(previous))
        glDeleteRenderbuffers(1, &renderDepth)
        if renderTexBuffer != 0 { glDeleteRenderbuffers(1, &renderTexBuffer) }
        if renderTex != 0 { glDeleteTextures(1, &renderTex) }
        glDeleteFramebuffers(1, &renderFbo)
        return pixels
    }

    /// GLCanvas3D::render_thumbnail_internal(): the camera zoomed to the visible
    /// volumes, or over the whole plate from the top, the projection tightened
    /// around the plate, and every volume drawn with the thumbnail shader, or
    /// for picking in the colour of its copy's id.
    private func renderInternal(
        _ w: Int,
        _ h: Int,
        _ program: GlProgram,
        _ volumes: [ThumbnailVolume],
        _ arrays: [String: GlVertexArray],
        _ plateBuildVolume: Box3?,
        _ picture: PlatePicture,
        _ view: CameraView
    ) {
        let bounds = volumes.map(\.scene.bounds)
        var volumesBox = bounds.isEmpty ? Box3(min: Vec3.zero, max: Vec3.zero) : bounds.dropFirst().reduce(bounds[0]) { $0.merge($1) }
        volumesBox = Box3(min: Vec3(x: volumesBox.min.x, y: volumesBox.min.y, z: -ThumbnailRenderer.sceneEpsilon), max: volumesBox.max)
        let width = volumesBox.max.x - volumesBox.min.x
        let depth = volumesBox.max.y - volumesBox.min.y
        let height = volumesBox.max.z - volumesBox.min.z
        // Kotlin's Double times 0.01f and 0.02f, the Floats' values, as OrcaSlicer's.
        let margin = Double(Float(0.01))
        let heightMargin = Double(Float(0.02))
        volumesBox = Box3(
            min: Vec3(x: volumesBox.min.x - width * margin, y: volumesBox.min.y - depth * margin, z: volumesBox.min.z - height * heightMargin),
            max: Vec3(x: volumesBox.max.x + width * margin, y: volumesBox.max.y + depth * margin, z: volumesBox.max.z + height * heightMargin)
        )

        let camera = OrcaCamera()
        camera.orthographic = true
        // use_plate_box: the plate's build volume is the scene's box.
        camera.sceneBox = plateBuildVolume
        camera.setViewport(w, h)
        glViewport(0, 0, GLsizei(w), GLsizei(h))
        if let plateBuildVolume, picture == .top || picture == .pick {
            // ViewAngleType::Top_Plate: the plate's centre seen from as high as
            // the build volume, zoomed for the plate to fill the picture.
            let min = plateBuildVolume.min
            let max = plateBuildVolume.max
            let center = Vec3(x: (max.x + min.x) / 2, y: (max.y + min.y) / 2, z: 0.0)
            let distanceZ = max.z - min.z
            let scaleX = Double(w) / (max.x - min.x)
            let scaleY = Double(h) / (max.y - min.y)
            camera.lookAt(center + Vec3.unitZ * distanceZ, center, Vec3.unitY)
            camera.setZoom(Swift.min(scaleX, scaleY))
        } else {
            camera.selectView(view)
            camera.zoomToBox(volumesBox)
        }
        // As Kotlin has it, the view before applyProjection() may move the camera; OrcaSlicer's
        // const Transform3d& sees the move. Reported to Android: top and pick pictures lose what
        // stands higher than the printable height less 100 mm.
        let viewMatrix = camera.viewMatrix
        camera.applyProjection(plateBuildVolume ?? volumesBox)
        let projection = (0..<16).map { Float(camera.projectionMatrix[$0]) }

        glClearColor(0, 0, 0, 0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT))
        glEnable(GLenum(GL_DEPTH_TEST))
        if picture == .pick {
            renderPicking(program, volumes, arrays, viewMatrix, projection)
            glDisable(GLenum(GL_DEPTH_TEST))
            return
        }
        // The 3D view's state the desktop app renders with: blending for its
        // colours, back faces culled; without light, no blending, for the
        // alpha to keep the filament.
        let banLight = picture == .noLight
        if banLight {
            glDisable(GLenum(GL_BLEND))
        } else {
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        }
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))

        program.use()
        program.setFloat("emission_factor", 0.1)
        program.setBoolean("ban_light", banLight)
        program.setMatrix4("projection_matrix", projection)
        for thumbnailVolume in volumes {
            let volume = thumbnailVolume.scene
            guard let array = arrays[volume.key] else { continue }
            let adjusted = VolumeColors.adjustForRendering(volume.color)
            var color = adjusted
            if banLight { color.alpha = Float(255 - (thumbnailVolume.extruder - 1)) / 255 }
            program.setVec4("uniform_color", color.red, color.green, color.blue, color.alpha)
            program.setMatrix4("volume_world_matrix", volume.world.toFloatArray())
            program.setMatrix4("view_model_matrix", (viewMatrix * volume.world).toFloatArray())
            program.setMatrix3("view_normal_matrix", normalMatrix(viewMatrix, volume.world))
            // GLVolume::is_left_handed(): a mirrored volume turns its faces.
            let leftHanded = volume.world.isLeftHanded
            if leftHanded { glFrontFace(GLenum(GL_CW)) }
            // The painted triangles lie on the volume's own surface, drawn over it.
            if volume.overlay {
                glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
                glPolygonOffset(-1, -1)
            }
            array.draw()
            if volume.overlay { glDisable(GLenum(GL_POLYGON_OFFSET_FILL)) }
            if leftHanded { glFrontFace(GLenum(GL_CCW)) }
        }
        glDisable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// Object picking mode of render_thumbnail_internal(): every volume in the
    /// colour of its copy's id, red its lowest byte, opaque, without blending
    /// and with back faces drawn, to show broken geometry.
    private func renderPicking(
        _ program: GlProgram,
        _ volumes: [ThumbnailVolume],
        _ arrays: [String: GlVertexArray],
        _ view: Affine3,
        _ projection: [Float]
    ) {
        program.use()
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_CULL_FACE))
        program.setMatrix4("projection_matrix", projection)
        for thumbnailVolume in volumes {
            let volume = thumbnailVolume.scene
            guard let array = arrays[volume.key] else { continue }
            let id = thumbnailVolume.labelId
            program.setVec4("uniform_color", Float(id & 0xFF) / 255, Float((id >> 8) & 0xFF) / 255, Float((id >> 16) & 0xFF) / 255, 1)
            program.setMatrix4("view_model_matrix", (view * volume.world).toFloatArray())
            array.draw()
        }
        glEnable(GLenum(GL_CULL_FACE))
    }

    private func colorTexture(_ w: Int, _ h: Int) -> GLuint {
        var texture: GLuint = 0
        glGenTextures(1, &texture)
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGBA8, GLsizei(w), GLsizei(h), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), nil)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        return texture
    }

    /// An EGL context of its own, current on the calling thread until closed:
    /// an EAGLContext on iOS, which needs no display, configuration or surface.
    private final class OffscreenContext {
        private let context: EAGLContext

        init() throws {
            guard let context = EAGLContext(api: .openGLES3) else {
                throw IllegalStateException("The OpenGL ES 3 context cannot be created")
            }
            self.context = context
            guard EAGLContext.setCurrent(context) else {
                throw IllegalStateException("The offscreen context cannot be made current")
            }
        }

        // The context goes with the object; nothing stays current on the thread.
        func close() {
            EAGLContext.setCurrent(nil)
        }
    }

    private static let thumbnailShader = "thumbnail"
    private static let flatShader = "flat"

    // BuildVolume::SceneEpsilon
    private static let sceneEpsilon = 1e-4

    /// PartPlate::get_build_volume() of the plate at [origin], grown by
    /// BuildVolume::SceneEpsilon as render_thumbnail_internal() grows it.
    private static func buildVolume(_ plate: PlateDescription, _ origin: Point2) -> Box3 {
        let geometry = plate.geometry
        let area = Box3.of(geometry.printableArea.map { Vec3(x: $0.x + origin.x, y: $0.y + origin.y, z: 0.0) })
        let epsilon = Vec3(x: sceneEpsilon, y: sceneEpsilon, z: sceneEpsilon)
        return Box3(min: area.min - epsilon, max: Vec3(x: area.max.x, y: area.max.y, z: geometry.printableHeight) + epsilon)
    }

    /// GLVolume::transformed_convex_hull_bounding_box(): the bounds of the volume's vertices in the world.
    private static func hullBox(_ volume: SceneObject) -> Box3 {
        let vertices = volume.mesh.vertices
        var min = Vec3(x: Double.greatestFiniteMagnitude, y: Double.greatestFiniteMagnitude, z: Double.greatestFiniteMagnitude)
        var max = Vec3(x: -Double.greatestFiniteMagnitude, y: -Double.greatestFiniteMagnitude, z: -Double.greatestFiniteMagnitude)
        for corner in 0..<volume.mesh.cornerCount {
            let offset = corner * MeshFiles.floatsPerCorner
            let point = volume.world.transformPoint(
                Vec3(x: Double(vertices[offset]), y: Double(vertices[offset + 1]), z: Double(vertices[offset + 2]))
            )
            min = Vec3(x: Swift.min(min.x, point.x), y: Swift.min(min.y, point.y), z: Swift.min(min.z, point.z))
            max = Vec3(x: Swift.max(max.x, point.x), y: Swift.max(max.y, point.y), z: Swift.max(max.z, point.z))
        }
        return Box3(min: min, max: max)
    }
}

// The companion's Box3.contains().
private extension Box3 {
    func contains(_ other: Box3) -> Bool {
        other.min.x >= min.x && other.min.y >= min.y && other.min.z >= min.z &&
            other.max.x <= max.x && other.max.y <= max.y && other.max.z <= max.z
    }
}

/// kotlinx's withContext(dispatcher) on the renderer's own thread: [block]
/// runs there, one call at a time, and its result comes back unless the
/// caller was cancelled before or meanwhile, as a coroutine's would not.
private func withContext<T: Sendable>(_ dispatcher: DispatchQueue, _ block: @escaping @Sendable () throws -> T) async throws -> T {
    try Task.checkCancellation()
    let result = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, any Error>) in
        dispatcher.async {
            continuation.resume(with: Result { try block() })
        }
    }
    try Task.checkCancellation()
    return result
}
