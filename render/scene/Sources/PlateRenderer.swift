// Port of :render:scene PlateRenderer.kt of the Android version.

import CoreGraphics
import CoreModel
import Foundation
import OpenGLES
import Synchronization

/// What one frame shows from where: computed on the main thread from the camera.

/// Marker::init()'s colour alpha and m_model_z_offset.
private let markerAlpha: Float = 0.5
private let markerZOffset = 0.5

/// GCodeViewer::render_shells()' emission_factor.
private let shellEmission: Float = 0.1

final class SceneFrame: @unchecked Sendable {
    let view: Affine3
    let projection: [Float]
    let nearZ: Float
    let farZ: Float
    let lookingDownward: Bool
    /// Background RGBA.
    let background: [Float]
    let dark: Bool
    /// Device pixels per desktop pixel, which OrcaSlicer's line widths are given in.
    let pixelScale: Float
    /// Index of the object the tools work on; null when none or several are selected.
    let selectedIndex: Int?
    /// Indexes of every selected object, which the scene draws as selected.
    let selectedIndexes: Set<Int>
    /// Selection::Volume: the meshes of the selected copy drawn as selected,
    /// its one selected volume; null while whole copies are selected.
    let selectedVolumes: Set<String>?
    /// show_axes and show_plate_gridlines of the View menu.
    let showAxes: Bool
    let showGridlines: Bool
    /// The active gizmo on the selected object.
    let gizmo: GizmoFrame?
    /// The support painting tool's overhang highlight (slope.normal_z of
    /// GLGizmoPainterBase::render_triangles): facets whose world normal points
    /// further down are tinted; null while it is closed.
    let slopeNormalZ: Float?
    /// The canvas's "Overhangs" (GLVolumeCollection::m_slope.isGlobalActive):
    /// slope.normal_z of every model part but the wipe tower; null while hidden.
    let overhangNormalZ: Float?
    /// The canvas's "Outline" (show_outline): the selected volumes are drawn with their silhouettes.
    let outline: Bool
    /// The realistic view with "Phong shading" (opengl_realistic_mode and opengl_realistic_phong): the volumes take the phong shader.
    let phong: Bool
    /// The realistic view with "Shadows" (opengl_phong_basic_plate_shadows) on the Prepare page: the objects cast shadows on the plate.
    let shadows: Bool
    /// The sequential printing's clearances while the plate's validation fails (GLCanvas3D::_render_sequential_clearance()).
    let clearance: SceneClearance?
    /// The height range the object list edits (Selection::render_sidebar_layers_hints()).
    let layerRangeHint: LayerRangeHint?
    /// The realistic view with "SSAO ambient occlusion" (opengl_phong_ssao): the frame goes through the SSAO pass.
    let ssao: Bool
    /// The cut gizmo's colour clip plane (GLVolumeCollection::set_color_clip_plane):
    /// -normal and offset; the objects are drawn in the colour of the upper part
    /// above it and of the lower part below it. Null while no cut is open.
    let colorClipPlane: [Float]?
    /// The colours above and below the colour clip plane (set_color_clip_plane_colors()).
    let colorClipColors: [[Float]]
    /// The clipping plane of the objects (GLGizmosManager::get_clipping_plane()):
    /// -normal and offset, which hide the side the normal points to; null clips nothing.
    let clippingPlane: [Float]?
    /// The variable layer height while it is on.
    let layerEditing: SceneLayerEditing?
    /// GLGizmosManager::is_running() for a tool that hides the selection's box: the measuring tool.
    let selectionHidden: Bool
    /// The assembly view's canvas (GLCanvas3D::CanvasAssembleView): no bed or
    /// plates under the volumes, and the selection's box in yellow (Selection::render()).
    let assembly: Bool
    /// GLCanvas3D::_render()'s no_partplate: a painting tool is open, so
    /// neither the bed nor the plates are drawn under the objects.
    let platesHidden: Bool
    /// The objects [clippingPlane] clips: those of this index alone (a painting
    /// tool's section of the copy it paints); null clips every object.
    let clippedIndex: Int?
    /// The cut of the "Section View" of the assembly view (ModelObjectsClipper)
    /// or of a painting tool (ObjectClipper::render_cut()), GL_TRIANGLES corners.
    let section: [Float]?
    /// Volumes a tool frames as the selection is framed (Selection::render_bounding_box() with its colour).
    let framedVolumes: [FramedVolume]
    /// GLVolumeCollection::m_show_sinking_contours: the outlines where sinking model parts cross the plate.
    let sinkingContours: Bool
    /// GLVolume::force_sinking_contours of the selected volumes: their outlines drawn over everything.
    let forceSinkingContours: Bool
    /// Selection::render_sidebar_hints() of the field of the move, rotate or scale window being edited.
    let sidebarHints: [GizmoMesh]
    /// Selection::render() and render_synchronized_volumes(): the boxes of the selection; none while a tool runs.
    let selectionBrackets: [SelectionBracket]
    /// PartPlate::render_height_limit() over the current plate while it prints by object; null for none.
    let heightLimits: ExtruderClearance?
    /// The plate type of the current plate (PartPlate::get_bed_type()), whose pictures a Bambu Lab plate shows.
    let bedType: String?
    /// _render_platelist()'s render_cali: the 3D view shows the calibration lines, the preview does not.
    let calibrationLogo: Bool

    init(
        view: Affine3,
        projection: [Float],
        nearZ: Float,
        farZ: Float,
        lookingDownward: Bool,
        background: [Float],
        dark: Bool,
        pixelScale: Float,
        selectedIndex: Int?,
        selectedIndexes: Set<Int> = [],
        selectedVolumes: Set<String>? = nil,
        showAxes: Bool = true,
        showGridlines: Bool = true,
        gizmo: GizmoFrame?,
        slopeNormalZ: Float? = nil,
        overhangNormalZ: Float? = nil,
        outline: Bool = false,
        phong: Bool = false,
        shadows: Bool = false,
        clearance: SceneClearance? = nil,
        layerRangeHint: LayerRangeHint? = nil,
        ssao: Bool = false,
        colorClipPlane: [Float]? = nil,
        colorClipColors: [[Float]] = [[0, 1, 1, 1], [1, 0, 1, 1]],
        clippingPlane: [Float]? = nil,
        layerEditing: SceneLayerEditing? = nil,
        selectionHidden: Bool = false,
        assembly: Bool = false,
        platesHidden: Bool = false,
        clippedIndex: Int? = nil,
        section: [Float]? = nil,
        framedVolumes: [FramedVolume] = [],
        sinkingContours: Bool = false,
        forceSinkingContours: Bool = false,
        sidebarHints: [GizmoMesh] = [],
        selectionBrackets: [SelectionBracket] = [],
        heightLimits: ExtruderClearance? = nil,
        bedType: String? = nil,
        calibrationLogo: Bool = false
    ) {
        self.view = view
        self.projection = projection
        self.nearZ = nearZ
        self.farZ = farZ
        self.lookingDownward = lookingDownward
        self.background = background
        self.dark = dark
        self.pixelScale = pixelScale
        self.selectedIndex = selectedIndex
        self.selectedIndexes = selectedIndexes
        self.selectedVolumes = selectedVolumes
        self.showAxes = showAxes
        self.showGridlines = showGridlines
        self.gizmo = gizmo
        self.slopeNormalZ = slopeNormalZ
        self.overhangNormalZ = overhangNormalZ
        self.outline = outline
        self.phong = phong
        self.shadows = shadows
        self.clearance = clearance
        self.layerRangeHint = layerRangeHint
        self.ssao = ssao
        self.colorClipPlane = colorClipPlane
        self.colorClipColors = colorClipColors
        self.clippingPlane = clippingPlane
        self.layerEditing = layerEditing
        self.selectionHidden = selectionHidden
        self.assembly = assembly
        self.platesHidden = platesHidden
        self.clippedIndex = clippedIndex
        self.section = section
        self.framedVolumes = framedVolumes
        self.sinkingContours = sinkingContours
        self.forceSinkingContours = forceSinkingContours
        self.sidebarHints = sidebarHints
        self.selectionBrackets = selectionBrackets
        self.heightLimits = heightLimits
        self.bedType = bedType
        self.calibrationLogo = calibrationLogo
    }
}

extension SceneFrame {
    /// Whether [sceneObject] is drawn selected: its copy is, and it is the selected volume when one is selected alone.
    func selects(_ sceneObject: SceneObject) -> Bool {
        selectedIndexes.contains(sceneObject.index) && selectedVolumes?.contains(sceneObject.key) != false
    }
}

/// A volume's box in the world, framed in [color] (RGB).
final class FramedVolume: @unchecked Sendable {
    let box: Box3
    let color: [Float]

    init(box: Box3, color: [Float]) {
        self.box = box
        self.color = color
    }
}

/// GLGizmoMeshBoolean::on_render(): the source's frame, ColorRGB(1, 1, 1).
let meshBooleanSource: [Float] = [1, 1, 1]

/// GLGizmoMeshBoolean::on_render(): the tool's frame, ColorRGB(0, 150 / 255, 136 / 255).
let meshBooleanTool: [Float] = [0, 150 / 255, 136 / 255]

/// GLCanvas3D::m_layers_editing while it is on: what it edits ([view]), the
/// copies of its object by their index in the scene, and where its bar stands,
/// in the view's pixels; null while the page shows none.
struct SceneLayerEditing: Hashable, Sendable {
    var view: LayerEditingView
    var indexes: Set<Int>
    var bar: CGRect?

    init(view: LayerEditingView, indexes: Set<Int>, bar: CGRect?) {
        self.view = view
        self.indexes = indexes
        self.bar = bar
    }

    /// Whether the variable layer height shader draws [sceneObject]: a model part of a copy of the object (render_volumes()).
    func draws(_ sceneObject: SceneObject) -> Bool {
        indexes.contains(sceneObject.index) && !sceneObject.modifier
    }
}

/// Where the plates stand, in their order, and which one is current
/// (PartPlateList): every plate is the printer's plate moved to its origin.
final class ScenePlates: @unchecked Sendable {
    let origins: [Vec3]
    let current: Int
    let names: [String]

    init(origins: [Vec3], current: Int, names: [String] = []) {
        self.origins = origins
        self.current = current
        self.names = names
    }

    var currentOrigin: Vec3 {
        origins.getOrNull(current) ?? Vec3.zero
    }

    static let single = ScenePlates(origins: [Vec3.zero], current: 0)
}

/// Draws the plates and their objects the way OrcaSlicer's 3D canvas does
/// (GLCanvas3D::render for the 3D view): the bed model under the current plate,
/// every plate's background, excluded area, grid and number, the current one's
/// texture, then the objects, with OrcaSlicer's own shaders and colours. Scene
/// data and frames arrive from the main thread; everything else happens on the
/// GL thread.

/// ModelObjectsClipper::render_cut()'s colour of the assembly view's section.
private let assemblySectionColor = ColorRgba(red: 0.25, green: 0.25, blue: 0.25, alpha: 1)

final class PlateRenderer: GLRenderer, @unchecked Sendable {
    private let assets: Bundle
    private let lock = NSLock()
    private var pendingBed: SceneBed?
    private var bedChanged = false
    private var pendingObjects: [SceneObject] = []
    private var objectsChanged = false
    private var pendingLayer: (any PlateLayer)?
    private var layerChanged = false
    private var layer: (any PlateLayer)?

    // @Volatile
    private let frame = Mutex<SceneFrame?>(nil)

    // @Volatile
    private let plates = Mutex<ScenePlates>(ScenePlates.single)

    private var programs: Programs?
    private var gpuBed: GpuBed?
    /// The volumes' meshes on the GPU by key, with the mesh each was made from: a mesh read again goes up again.
    private var gpuObjects: [String: (MeshData, GlVertexArray)] = [:]
    /// The edges of the triangles of the meshes drawn as a wireframe, by mesh.
    private var gpuWireframes: [String: GlVertexArray] = [:]
    private var objects: [SceneObject] = []
    /// GCodeViewer::m_shells: their meshes on the GPU by key, as the objects' are.
    private var gpuShells: [String: (MeshData, GlVertexArray)] = [:]
    private var shells: [SceneObject] = []
    private var pendingShells: [SceneObject] = []
    private var shellsChanged = false
    /// GCodeViewer::SequentialView::Marker: the hotend's mesh, on the GPU, and where it stands.
    private var pendingMarkerMesh: MeshData?
    private var pendingMarkerPosition: Vec3?
    private var markerChanged = false
    private var gpuMarker: (MeshData, GlVertexArray)?
    private var markerPosition: Vec3?
    /// Selection::m_box of every bracket drawn in the last frame, by its box and auto drop.
    private var bracketArrays: [BracketKey: GlVertexArray] = [:]
    private var grabberCone: GlVertexArray?
    private var grabberCube: GlVertexArray?
    private var grabberSphere: GlVertexArray?
    /// The cut gizmo's connector shapes, by mesh file.
    private var gizmoMeshes: [String: (MeshData, GlVertexArray)] = [:]
    /// The build volume of the current plate while the objects are drawn.
    private var printVolume: PrintVolume?
    /// PartPlateList::m_idx_textures, made as the plates need them.
    private var labelTextures: [Int: GlTexture] = [:]
    private var lineWidthRange: [Float] = [0, 0]

    /// opengl_fxaa_enabled: the frame goes through GLCanvas3D::_render_fxaa_pass().
    var fxaa: Bool {
        get { fxaaState.load(ordering: .sequentiallyConsistent) }
        set { fxaaState.store(newValue, ordering: .sequentiallyConsistent) }
    }

    private let fxaaState = Atomic<Bool>(false)

    /// When the last frame started (System.nanoTime), which the FPS cap paces from.
    var lastFrameStart: Int64 {
        lastFrameStartState.load(ordering: .sequentiallyConsistent)
    }

    private let lastFrameStartState = Atomic<Int64>(0)

    /// GLCanvas3D::m_render_stats: hears the frames per second each time they are measured.
    var onFps: (@Sendable (Int) -> Void)? {
        get { onFpsState.withLock { $0 } }
        set { onFpsState.withLock { $0 = newValue } }
    }

    private let onFpsState = Mutex<(@Sendable (Int) -> Void)?>(nil)

    // RenderStats: the start of the second being measured and its frames.
    private var measuringStart: Int64 = 0
    private var fpsOut = -1
    private var fpsRunning = 0

    private var viewportWidth = 0
    private var viewportHeight = 0
    /// The samples of the surface's buffer, which the frame drawn for FXAA takes too.
    private var surfaceSamples = 0
    private var offscreen: GlOffscreenFrame?
    /// GLVolume::render_with_outline()'s depth texture, kept for the next frames rather than made for every volume.
    private var outlineDepth: GlDepthTarget?
    /// GLCanvas3D::m_background: the quad over the whole view that the FXAA pass and the shadows draw.
    /// Kotlin's screenQuad, whose name Swift leaves to screenQuad().
    private var screenQuadArray: GlVertexArray?
    /// SequentialPrintClearance's models: the perimeter, the fill and the height limits of the clearance they were made of.
    private var clearanceArrays: (SceneClearance, [GlVertexArray])?
    /// GLCanvas3D::m_plate_shadow_mask, with the build volume it was made for (m_plate_shadow_mask_key).
    private var shadowMask: (PrintVolume, GlVertexArray)?
    /// LayersEditing::m_layers_texture and m_z_texture_id, with what it was generated from.
    private var layerTexture: LayerHeightTexture?
    private var layerTextureId: GLuint = 0
    private var layerTextureOf: LayerEditingView?
    /// LayersEditing::m_profile.background: the bar's quad, with where it stands.
    private var layerBar: ([Float], GlVertexArray)?
    /// GLVolume::m_sinking_contours of the volumes by copy and mesh.
    private var sinkingContours: [VolumeKey: SinkingContour] = [:]

    /// iOS: the view has no surface before its first frame, whose size
    /// onSurfaceChanged() takes; GLSurfaceView calls it after every new context.
    private var surfacePending = true

    /// A volume's sinking contour as it was made from [mesh] ([band] null when
    /// it was not sinking), for the linear part and height ([linear]) and the
    /// offset ([origin]) the volume then had: moved over the plate alone, it is
    /// shifted rather than made again (SinkingContours::update()).
    private final class SinkingContour {
        let mesh: MeshData
        let linear: [Double]
        let origin: Vec3
        let band: GlVertexArray?

        init(_ mesh: MeshData, _ linear: [Double], _ origin: Vec3, _ band: GlVertexArray?) {
            self.mesh = mesh
            self.linear = linear
            self.origin = origin
            self.band = band
        }
    }

    /// Kotlin's Pair<Box3, Boolean> key of [bracketArrays].
    private struct BracketKey: Hashable {
        let box: Box3
        let autoDrop: Bool
    }

    /// Kotlin's Pair<Int, String> key of [sinkingContours]: a volume's copy and mesh.
    private struct VolumeKey: Hashable {
        let index: Int
        let key: String
    }

    /// `assets`: the bundle of the shaders, Android's AssetManager.
    init(assets: Bundle = .module) {
        self.assets = assets
    }

    func setBed(_ bed: SceneBed?) {
        lock.withLock {
            pendingBed = bed
            bedChanged = true
        }
    }

    func setObjects(_ objects: [SceneObject]) {
        lock.withLock {
            pendingObjects = objects
            objectsChanged = true
        }
    }

    func setLayer(_ layer: (any PlateLayer)?) {
        lock.withLock {
            pendingLayer = layer
            layerChanged = true
        }
    }

    func setShells(_ shells: [SceneObject]) {
        lock.withLock {
            pendingShells = shells
            shellsChanged = true
        }
    }

    func setToolMarker(_ mesh: MeshData?, _ position: Vec3?) {
        lock.withLock {
            pendingMarkerMesh = mesh
            pendingMarkerPosition = position
            markerChanged = true
        }
    }

    /// Frees the layers once the GL thread has ended: the context and its objects went with it.
    func releaseLayers() {
        lock.withLock {
            layer?.release()
            if pendingLayer !== layer { pendingLayer?.release() }
        }
    }

    func setFrame(_ frame: SceneFrame) {
        self.frame.withLock { $0 = frame }
    }

    func setPlates(_ plates: ScenePlates) {
        self.plates.withLock { $0 = plates }
    }

    // Android's onSurfaceCreated().
    func contextCreated() {
        // A new context: names from an earlier one are gone. The layer forgets
        // its own before anything here takes their numbers.
        layer?.onContextCreated()
        do {
            programs = try Programs(assets)
        } catch {
            // An exception of onSurfaceCreated() ends Android's GL thread, and the app.
            fatalError(String(describing: error))
        }
        gpuBed = nil
        gpuObjects.removeAll()
        gpuWireframes.removeAll()
        gpuShells.removeAll()
        gpuMarker = nil
        bracketArrays.removeAll()
        grabberCone = nil
        grabberCube = nil
        grabberSphere = nil
        gizmoMeshes.removeAll()
        labelTextures.removeAll()
        offscreen = nil
        outlineDepth = nil
        screenQuadArray = nil
        shadowMask = nil
        clearanceArrays = nil
        layerTextureId = 0
        layerTextureOf = nil
        layerBar = nil
        sinkingContours.removeAll()
        // iOS: the surface's samples are read in onSurfaceChanged(), once its framebuffer is there.
        surfacePending = true
        lock.withLock {
            bedChanged = true
            objectsChanged = true
            shellsChanged = true
            markerChanged = true
        }
        glGetFloatv(GLenum(GL_ALIASED_LINE_WIDTH_RANGE), &lineWidthRange)
    }

    // Android's onSurfaceChanged() whenever the size changes, then onDrawFrame().
    // `framebuffer` is bound, and stands for Android's surface: the offscreen
    // frame and the outline's depth find it bound and draw on it again.
    func draw(framebuffer: GLuint, width: Int, height: Int) {
        if surfacePending || width != viewportWidth || height != viewportHeight {
            surfacePending = false
            onSurfaceChanged(width, height)
        }
        onDrawFrame()
    }

    private func onSurfaceChanged(_ width: Int, _ height: Int) {
        glViewport(0, 0, GLsizei(width), GLsizei(height))
        viewportWidth = width
        viewportHeight = height
        // onSurfaceCreated() on Android, where the surface is there: its samples.
        var samples: GLint = 0
        var maxSamples: GLint = 0
        glGetIntegerv(GLenum(GL_SAMPLES), &samples)
        glGetIntegerv(GLenum(GL_MAX_SAMPLES), &maxSamples)
        surfaceSamples = Int(min(samples, maxSamples))
    }

    private func onDrawFrame() {
        lastFrameStartState.store(Int64(DispatchTime.now().uptimeNanoseconds), ordering: .sequentiallyConsistent)
        uploadChanges()
        let frame = self.frame.withLock { $0 }
        guard let frame, let programs else {
            glClearColor(0, 0, 0, 0)
            glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
            return
        }
        // SSAO and FXAA read the whole frame, so it is drawn off screen first; OpenGL ES
        // cannot copy the surface's multisampled buffer, or its depth, as desktop OpenGL does.
        let target = fxaa || frame.ssao ? offscreenFrame() : nil
        target?.bind()
        if let layerEditing = frame.layerEditing { updateLayerTexture(layerEditing) }
        renderScene(programs, frame)
        if let target {
            // GLCanvas3D::render(): the SSAO pass, then the FXAA pass.
            if frame.ssao {
                target.resolve(depth: true)
                target.bind()
                renderSsao(programs, frame, target)
            }
            target.resolve()
            if fxaa { renderFxaa(programs.fxaa, target) } else { renderFrame(programs.flatTexture, target) }
        }
        // GLCanvas3D::_render_overlays(): the variable layer height's bar.
        if let layerEditing = frame.layerEditing { renderLayerBar(programs.variableLayerHeight, layerEditing) }
        measureFps()
    }

    /// The frame drawn off screen at the view's size, made again when the view changes size.
    private func offscreenFrame() -> GlOffscreenFrame? {
        let current = offscreen
        if let current, current.width == viewportWidth && current.height == viewportHeight { return current.complete ? current : nil }
        current?.release()
        if viewportWidth <= 0 || viewportHeight <= 0 { return nil }
        let made = GlOffscreenFrame(width: viewportWidth, height: viewportHeight, samples: surfaceSamples)
        offscreen = made
        return made.complete ? made : nil
    }

    /// GLCanvas3D::m_background: the quad over the whole view.
    private func screenQuad() -> GlVertexArray {
        if let screenQuadArray { return screenQuadArray }
        let made = GlVertexArray(
            data: GlVertexArray.floatBuffer(
                [
                    -1, -1, 0, 0, 0, 1, -1, 0, 1, 0, 1, 1, 0, 1, 1,
                    -1, -1, 0, 0, 0, 1, 1, 0, 1, 1, -1, 1, 0, 0, 1,
                ]
            ),
            layout: [(GlProgram.position, 3), (GlProgram.texCoord, 2)],
            mode: GLenum(GL_TRIANGLES)
        )
        screenQuadArray = made
        return made
    }

    /// GLCanvas3D::_render_ssao_pass(): the frame's colour and depth as they
    /// are, the stencil marking the plate where it is seen, and the frame
    /// drawn again through the ssao shader everywhere else.
    private func renderSsao(_ programs: Programs, _ frame: SceneFrame, _ target: GlOffscreenFrame) {
        glDisable(GLenum(GL_BLEND))
        // Build stencil mask for bed/plate and apply SSAO only outside this mask.
        glEnable(GLenum(GL_STENCIL_TEST))
        glStencilMask(0xFF)
        glClearStencil(0)
        glClear(GLbitfield(GL_STENCIL_BUFFER_BIT))
        glStencilFunc(GLenum(GL_ALWAYS), 1, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_REPLACE))
        // Mark only visible plate pixels (do not exclude objects in front of plate).
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthMask(GLboolean(GL_FALSE))
        glDepthFunc(GLenum(GL_LEQUAL))
        glColorMask(GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE))
        if let mask = plateMask() {
            programs.flat.use()
            programs.flat.setMatrix4("projection_matrix", frame.projection)
            programs.flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
            mask.draw()
        }
        glColorMask(GLboolean(GL_TRUE), GLboolean(GL_TRUE), GLboolean(GL_TRUE), GLboolean(GL_TRUE))
        glDisable(GLenum(GL_DEPTH_TEST))
        glStencilMask(0x00)
        glStencilFunc(GLenum(GL_NOTEQUAL), 1, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_KEEP))

        let program = programs.ssao
        program.use()
        program.setMatrix4("view_model_matrix", PlateRenderer.identity)
        program.setMatrix4("projection_matrix", PlateRenderer.identity)
        program.setInt("color_texture", 0)
        program.setInt("depth_texture", 1)
        program.setVec2("inv_tex_size", 1 / Float(target.width), 1 / Float(target.height))
        program.setFloat("z_near", frame.nearZ)
        program.setFloat("z_far", frame.farZ)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), target.texture)
        glActiveTexture(GLenum(GL_TEXTURE1))
        glBindTexture(GLenum(GL_TEXTURE_2D), target.depthTexture)
        screenQuad().draw()
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)

        glDisable(GLenum(GL_STENCIL_TEST))
        glStencilMask(0xFF)
        glDepthMask(GLboolean(GL_TRUE))
        glDepthFunc(GLenum(GL_LESS))
    }

    /// The frame drawn off screen, put on the view as it is when no FXAA pass draws it.
    private func renderFrame(_ program: GlProgram, _ target: GlOffscreenFrame) {
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_BLEND))
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        program.use()
        program.setMatrix4("view_model_matrix", PlateRenderer.identity)
        program.setMatrix4("projection_matrix", PlateRenderer.identity)
        program.setInt("uniform_texture", 0)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), target.texture)
        screenQuad().draw()
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    }

    /// The current plate's build volume at z = 0, which the shadows and the
    /// SSAO pass mark in the stencil (m_plate_shadow_mask, made again for
    /// another build volume as its key tells).

    /// _render_cast_shadows_on_plate()'s mask of the plate: the build volume's
    /// rectangle, or its circle as a fan of 64 triangles; no mask, and so no
    /// shadow, for another shape.
    private func plateMask() -> GlVertexArray? {
        guard let volume = currentPrintVolume() else { return nil }
        if let shadowMask, shadowMask.0 == volume { return shadowMask.1 }
        shadowMask?.1.release()
        shadowMask = nil
        guard let triangles = volume.maskTriangles() else { return nil }
        let mask = GlVertexArray(data: GlVertexArray.floatBuffer(triangles), layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
        shadowMask = (volume, mask)
        return mask
    }

    /// GLCanvas3D::_render_objects()' print volume of the current plate: its
    /// rectangle grown by BuildVolume::SceneEpsilon, its circle, or no bounds
    /// for another shape.
    private func currentPrintVolume() -> PrintVolume? {
        guard let scene = gpuBed?.scene else { return nil }
        let origin = plates.withLock { $0 }.currentOrigin
        let circle = scene.circle
        if scene.shape == .rectangle {
            return PrintVolume(
                type: 0,
                xyData: [
                    Float(scene.buildVolume.min.x + origin.x - PlateRenderer.sceneEpsilon),
                    Float(scene.buildVolume.min.y + origin.y - PlateRenderer.sceneEpsilon),
                    Float(scene.buildVolume.max.x + origin.x + PlateRenderer.sceneEpsilon),
                    Float(scene.buildVolume.max.y + origin.y + PlateRenderer.sceneEpsilon),
                ],
                zData: [0, Float(scene.buildVolume.max.z)]
            )
        } else if scene.shape == .circle, let circle {
            return PrintVolume(
                type: 1,
                xyData: [Float(circle.center.x + origin.x), Float(circle.center.y + origin.y), Float(circle.radius + PlateRenderer.sceneEpsilon), 0],
                zData: [0, Float(scene.buildVolume.max.z + PlateRenderer.sceneEpsilon)]
            )
        } else {
            return PrintVolume(
                type: scene.shape.ordinal,
                xyData: [-Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude],
                zData: [-Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude]
            )
        }
    }

    /// GLCanvas3D::_render_fxaa_pass(): the frame drawn over the view through the fxaa shader.
    private func renderFxaa(_ program: GlProgram, _ target: GlOffscreenFrame) {
        let quad = screenQuad()
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_BLEND))
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        program.use()
        program.setMatrix4("view_model_matrix", PlateRenderer.identity)
        program.setMatrix4("projection_matrix", PlateRenderer.identity)
        program.setInt("uniform_texture", 0)
        program.setVec2("inv_tex_size", 1 / Float(target.width), 1 / Float(target.height))
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), target.texture)
        quad.draw()
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    }

    /// RenderStats::get_fps_and_reset_if_needed() and increment_fps_counter(), in their order.
    private func measureFps() {
        let now = Int64(DispatchTime.now().uptimeNanoseconds)
        let elapsedMs = (now - measuringStart) / 1_000_000
        if elapsedMs > 1_000 || fpsOut == -1 {
            measuringStart = now
            fpsOut = elapsedMs > 0 ? (1_000.0 * Double(fpsRunning) / Double(elapsedMs)).toInt() : 0
            fpsRunning = 0
            onFps?(fpsOut)
        }
        fpsRunning += 1
    }

    private func renderScene(_ programs: Programs, _ frame: SceneFrame) {

        // GLCanvas3D::_render_background() draws one colour for the 3D view.
        glClearColor(frame.background[0], frame.background[1], frame.background[2], frame.background[3])
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT))

        let bottom = !frame.lookingDownward
        let plates = self.plates.withLock { $0 }
        if let bed = gpuBed, !(frame.assembly || frame.platesHidden) {
            // Bed3D::render_internal(): the axes first.
            if frame.showAxes { renderAxes(programs.flat, bed, frame) }
            glEnable(GLenum(GL_DEPTH_TEST))
            // Bed3D stands under the current plate (Plater::set_bed_position); render_custom()
            // draws the default bed for want of a model.
            if !bottom {
                if bed.model != nil {
                    renderBedModel(programs.hotbed, bed, frame, plates.currentOrigin)
                } else if bed.scene.defaultBed {
                    renderDefaultBed(programs.flat, bed, frame, plates.currentOrigin)
                }
            }
            // PartPlateList::render()
            for (index, origin) in plates.origins.enumerated() {
                renderPlate(programs, bed, frame, bottom, origin, index, selected: index == plates.current, name: plates.names.getOrNull(index))
            }
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        if frame.shadows { renderCastShadows(programs.flat, frame) }
        // GLCanvas3D::_render() for the preview: the G-code after the bed,
        // GCodeViewer::render() drawing its shells before the toolpaths.
        renderShells(programs.gouraudLight, frame)
        layer?.draw(view: frame.view.toFloatArray(), projection: frame.projection)
        renderToolMarker(programs.gouraudLight, frame)
        // GLCanvas3D::_render_objects(): "phong" in the realistic view with Phong shading, "gouraud" otherwise.
        renderObjects(frame.phong ? programs.phong : programs.gouraud, frame)
        if let section = frame.section {
            // render_painter_assemble_view() and ObjectClipper::render_cut(): the cut in dark grey, in the scene's depth.
            glEnable(GLenum(GL_DEPTH_TEST))
            programs.flat.use()
            programs.flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
            programs.flat.setMatrix4("projection_matrix", frame.projection)
            drawFace(programs.flat, GizmoFace(triangles: section, color: assemblySectionColor))
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        renderWireframes(programs.flat, frame)
        renderSelection(programs.flat, frame)
        if let clearance = frame.clearance { renderClearance(programs.flat, clearance, frame) }
        // _render_selection_sidebar_hints(): before the gizmos, which may clear the depth.
        if let layerRangeHint = frame.layerRangeHint { renderLayerRangeHint(programs.flat, layerRangeHint, frame) }
        if !frame.sidebarHints.isEmpty { renderSidebarHints(programs.gouraudLight, frame) }
        if let gizmo = frame.gizmo { renderGizmo(programs, gizmo, frame) }
    }

    /// Selection::render_sidebar_hints(): gouraud_light over the cleared depth.
    private func renderSidebarHints(_ light: GlProgram, _ frame: SceneFrame) {
        glClear(GLbitfield(GL_DEPTH_BUFFER_BIT))
        glEnable(GLenum(GL_DEPTH_TEST))
        light.use()
        light.setMatrix4("projection_matrix", frame.projection)
        for placed in frame.sidebarHints {
            let array: GlVertexArray
            if let uploaded = gizmoMeshes[placed.key], uploaded.0 === placed.mesh {
                array = uploaded.1
            } else {
                array = PlateRenderer.meshArray(placed.mesh)
                gizmoMeshes.updateValue((placed.mesh, array), forKey: placed.key)?.1.release()
            }
            light.setFloat("emission_factor", placed.emission ?? 0)
            light.setVec4("uniform_color", placed.color.red, placed.color.green, placed.color.blue, placed.color.alpha)
            light.setMatrix4("view_model_matrix", (frame.view * placed.world).toFloatArray())
            light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, placed.world))
            array.draw()
        }
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    private func uploadChanges() {
        let bed: SceneBed?
        let newObjects: [SceneObject]?
        let newShells: [SceneObject]?
        var newMarker: MeshData? = nil
        let markerMoved: Bool
        // synchronized(lock)
        lock.lock()
        newShells = shellsChanged ? pendingShells : nil
        shellsChanged = false
        markerMoved = markerChanged
        if markerChanged {
            newMarker = pendingMarkerMesh
            markerPosition = pendingMarkerPosition
            markerChanged = false
        }
        bed = bedChanged ? pendingBed : nil
        let replaceBed = bedChanged
        bedChanged = false
        newObjects = objectsChanged ? pendingObjects : nil
        objectsChanged = false
        if layerChanged {
            if layer !== pendingLayer { layer?.release() }
            layer = pendingLayer
            layerChanged = false
        }
        if replaceBed {
            gpuBed?.release()
            gpuBed = bed.map(GpuBed.init)
        }
        lock.unlock()
        if let newObjects {
            let keys = Set(newObjects.map(\.key))
            for key in gpuObjects.keys.filter({ !keys.contains($0) }) { gpuObjects.removeValue(forKey: key)?.1.release() }
            for sceneObject in newObjects {
                let uploaded = gpuObjects[sceneObject.key]
                if uploaded?.0 !== sceneObject.mesh {
                    uploaded?.1.release()
                    gpuObjects[sceneObject.key] = (sceneObject.mesh, PlateRenderer.meshArray(sceneObject.mesh))
                }
            }
            let volumes = Set(newObjects.map { VolumeKey(index: $0.index, key: $0.key) })
            for key in sinkingContours.keys.filter({ !volumes.contains($0) }) { sinkingContours.removeValue(forKey: key)?.band?.release() }
            // associateBy(): the last volume of a key.
            var wired: [String: SceneObject] = [:]
            for sceneObject in newObjects where sceneObject.wireframe { wired[sceneObject.key] = sceneObject }
            for key in gpuWireframes.keys.filter({ wired[$0] == nil }) { gpuWireframes.removeValue(forKey: key)?.release() }
            for (key, sceneObject) in wired where gpuWireframes[key] == nil {
                gpuWireframes[key] = GlVertexArray(
                    data: GlVertexArray.floatBuffer(triangleEdges(sceneObject.mesh)),
                    layout: [(GlProgram.position, 3)],
                    mode: GLenum(GL_LINES)
                )
            }
            objects = newObjects
        }
        if let newShells {
            let keys = Set(newShells.map(\.key))
            for key in gpuShells.keys.filter({ !keys.contains($0) }) { gpuShells.removeValue(forKey: key)?.1.release() }
            for shell in newShells {
                let uploaded = gpuShells[shell.key]
                if uploaded?.0 !== shell.mesh {
                    uploaded?.1.release()
                    gpuShells[shell.key] = (shell.mesh, PlateRenderer.meshArray(shell.mesh))
                }
            }
            shells = newShells
        }
        if markerMoved && gpuMarker?.0 !== newMarker {
            gpuMarker?.1.release()
            gpuMarker = newMarker.map { ($0, PlateRenderer.meshArray($0)) }
        }
    }

    /// GCodeViewer::SequentialView::Marker::render(): the hotend in white at
    /// half alpha with gouraud_light, blended, turned upside down and lifted by
    /// its height and m_model_z_offset over the current vertex.
    private func renderToolMarker(_ light: GlProgram, _ frame: SceneFrame) {
        guard let marker = gpuMarker else { return }
        let (mesh, array) = marker
        guard let position = markerPosition else { return }
        let height = mesh.bounds.max.z - mesh.bounds.min.z
        let world = Affine3.assemble(
            Vec3(x: position.x, y: position.y, z: position.z + markerZOffset + height),
            Vec3(x: Double.pi, y: 0.0, z: 0.0),
            Vec3(x: 1.0, y: 1.0, z: 1.0)
        )
        glEnable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        light.use()
        light.setFloat("emission_factor", 0)
        light.setMatrix4("projection_matrix", frame.projection)
        light.setVec4("uniform_color", 1, 1, 1, markerAlpha)
        light.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
        light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, world))
        array.draw()
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// GCodeViewer::render_shells(): gouraud_light with emission 0.1, blended
    /// without writing the depth (GLVolumeCollection::render() of the
    /// transparent volumes, the farthest first), so the toolpaths drawn after
    /// them show through.
    private func renderShells(_ light: GlProgram, _ frame: SceneFrame) {
        if shells.isEmpty { return }
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthMask(GLboolean(GL_FALSE))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        light.use()
        light.setFloat("emission_factor", shellEmission)
        light.setMatrix4("projection_matrix", frame.projection)
        // volumes_to_render(): by the top of their boxes in the camera's frame.
        for shell in shells.stableSorted(by: { $0.mesh.bounds.transformed(frame.view * $0.world).max.z }) {
            guard let mesh = gpuShells[shell.key]?.1 else { continue }
            light.setVec4("uniform_color", shell.color.red, shell.color.green, shell.color.blue, shell.color.alpha)
            light.setMatrix4("view_model_matrix", (frame.view * shell.world).toFloatArray())
            light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, shell.world))
            let leftHanded = shell.world.isLeftHanded
            if leftHanded { glFrontFace(GLenum(GL_CW)) }
            mesh.draw()
            if leftHanded { glFrontFace(GLenum(GL_CCW)) }
        }
        light.setFloat("emission_factor", 0)
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_CULL_FACE))
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// Bed3D::render_model().
    private func renderBedModel(_ program: GlProgram, _ bed: GpuBed, _ frame: SceneFrame, _ origin: Vec3) {
        guard let model = bed.model else { return }
        let world = Affine3().translated(bed.scene.modelOffset + origin)
        program.use()
        program.setFloat("emission_factor", 0)
        program.setMatrix4("volume_world_matrix", world.toFloatArray())
        program.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
        program.setMatrix4("projection_matrix", frame.projection)
        program.setMatrix3("view_normal_matrix", normalMatrix(frame.view, world))
        program.setInt("print_volume.type", -1)
        let color = frame.dark ? PlateRenderer.bedModelColorDark : PlateRenderer.bedModelColor
        program.setVec4("uniform_color", color[0], color[1], color[2], color[3])
        model.draw()
    }

    /// Bed3D::render_default(): the printable area at the plate's ground in
    /// the bed model's colour, blended without writing the depth.
    private func renderDefaultBed(_ flat: GlProgram, _ bed: GpuBed, _ frame: SceneFrame, _ origin: Vec3) {
        flat.use()
        flat.setMatrix4("view_model_matrix", (frame.view * Affine3().translated(Vec3(x: origin.x, y: origin.y, z: Double(groundZ - logoZ)))).toFloatArray())
        flat.setMatrix4("projection_matrix", frame.projection)
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glDepthMask(GLboolean(GL_FALSE))
        let color = frame.dark ? PlateRenderer.bedModelColorDark : PlateRenderer.bedModelColor
        // ORCA shift color a darker tone to fix difference between flat / gouraud_light shader
        flat.setVec4("uniform_color", color[0] * 0.8, color[1] * 0.8, color[2] * 0.8, color[3])
        bed.plateTriangles.draw()
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_BLEND))
    }

    /// PartPlate::render() for the plate at [index], standing at [origin]: the
    /// background of a plate other than the current one, the excluded area, the
    /// grid, the current plate's texture, and the plate's number.
    private func renderPlate(
        _ programs: Programs, _ bed: GpuBed, _ frame: SceneFrame, _ bottom: Bool, _ origin: Vec3, _ index: Int, selected: Bool, name: String?
    ) {
        let view = (frame.view * Affine3().translated(origin)).toFloatArray()
        let flat = programs.flat
        flat.use()
        flat.setMatrix4("view_model_matrix", view)
        flat.setMatrix4("projection_matrix", frame.projection)
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        if !bottom {
            glDepthMask(GLboolean(GL_FALSE))
            // render_background(): the current plate has none.
            if !selected {
                let background = frame.dark ? PlateRenderer.unselectDarkColor : PlateRenderer.unselectColor
                flat.setVec4("uniform_color", background[0], background[1], background[2], background[3])
                bed.plateTriangles.draw()
            }
            // render_exclude_area()
            let exclude = selected ? PlateRenderer.excludeAreaColor : PlateRenderer.excludeAreaUnselectedColor
            flat.setVec4("uniform_color", exclude[0], exclude[1], exclude[2], exclude[3])
            bed.excludeTriangles.draw()
            glDepthMask(GLboolean(GL_TRUE))
        }

        // render_height_limit(), HEIGHT_LIMIT_BOTH for the current plate (PartPlateList::render()).
        if selected, let heightLimits = frame.heightLimits {
            let (lower, upper) = bed.heightLimits(heightLimits)
            glLineWidth(lineWidth(3 * frame.pixelScale))
            let bottomColor = PlateRenderer.heightLimitBottomColor
            flat.setVec4("uniform_color", bottomColor[0], bottomColor[1], bottomColor[2], bottomColor[3])
            lower.draw()
            let topColor = PlateRenderer.heightLimitTopColor
            flat.setVec4("uniform_color", topColor[0], topColor[1], topColor[2], topColor[3])
            upper.draw()
            glLineWidth(1)
        }

        // render_grid(), while show_plate_gridlines is on
        if frame.showGridlines {
            let lineColor =
                if bottom {
                    PlateRenderer.lineBottomColor
                } else if selected && frame.dark {
                    PlateRenderer.lineTopSelectedDarkColor
                } else if selected {
                    PlateRenderer.lineTopSelectedColor
                } else if frame.dark {
                    PlateRenderer.lineTopDarkColor
                } else {
                    PlateRenderer.lineTopColor
                }
            flat.setVec4("uniform_color", lineColor[0], lineColor[1], lineColor[2], lineColor[3])
            glLineWidth(lineWidth(1 * frame.pixelScale))
            bed.thinGridLines.draw()
            glLineWidth(lineWidth(2 * frame.pixelScale))
            bed.boldGridLines.draw()
            glLineWidth(1)
        }
        glDisable(GLenum(GL_BLEND))

        // render_logo() and render_logo_texture(), for the current plate
        if !bottom && selected, let texture = bed.texture {
            let printbed = programs.printbed
            printbed.use()
            printbed.setMatrix4("view_model_matrix", view)
            printbed.setMatrix4("projection_matrix", frame.projection)
            printbed.setBoolean("transparent_background", false)
            printbed.setBoolean("svg_source", false)
            printbed.setInt("in_texture", 0)
            glDepthMask(GLboolean(GL_FALSE))
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            glActiveTexture(GLenum(GL_TEXTURE0))
            glBindTexture(GLenum(GL_TEXTURE_2D), texture.id)
            bed.plateTriangles.draw()
            glBindTexture(GLenum(GL_TEXTURE_2D), 0)
            glDisable(GLenum(GL_BLEND))
            glDepthMask(GLboolean(GL_TRUE))
        }
        // render_logo() of a Bambu Lab plate: the parts of its plate type's picture, the
        // calibration lines in the 3D view, and the extruders' own areas, each by render_logo_texture().
        let logos =
            if !bottom && selected {
                bed.logos.filter { logo in
                    switch logo.kind {
                    case .bedType: logo.bedType == frame.bedType
                    case .calibration: frame.calibrationLogo
                    case .extruderArea: true
                    }
                }.stableSorted(by: { PlateRenderer.logoOrder.firstIndex(of: $0.kind) ?? -1 })
            } else {
                [GpuLogo]()
            }
        if !logos.isEmpty {
            let printbed = programs.printbed
            printbed.use()
            printbed.setMatrix4("view_model_matrix", view)
            printbed.setMatrix4("projection_matrix", frame.projection)
            printbed.setBoolean("transparent_background", false)
            printbed.setBoolean("svg_source", false)
            printbed.setInt("in_texture", 0)
            glDepthMask(GLboolean(GL_FALSE))
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            glActiveTexture(GLenum(GL_TEXTURE0))
            for logo in logos {
                glBindTexture(GLenum(GL_TEXTURE_2D), logo.texture.id)
                logo.triangles.draw()
            }
            glBindTexture(GLenum(GL_TEXTURE_2D), 0)
            glDisable(GLenum(GL_BLEND))
            glDepthMask(GLboolean(GL_TRUE))
        }

        // render_only_numbers()
        if index < PlateRenderer.maxPlateCount {
            let label: GlTexture
            if let made = labelTextures[index] {
                label = made
            } else {
                let image = PlateLabels.image(index)
                label = GlTexture(width: image.width, height: image.height, rgba: image.rgba)
                labelTextures[index] = label
            }
            let printbed = programs.printbed
            printbed.use()
            printbed.setMatrix4("view_model_matrix", view)
            printbed.setMatrix4("projection_matrix", frame.projection)
            printbed.setBoolean("transparent_background", bottom)
            printbed.setBoolean("svg_source", false)
            printbed.setInt("in_texture", 0)
            glDepthMask(GLboolean(GL_FALSE))
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            glActiveTexture(GLenum(GL_TEXTURE0))
            glBindTexture(GLenum(GL_TEXTURE_2D), label.id)
            bed.labelQuad.draw()
            // render_plate_name_texture()
            if let name {
                let (nameTexture, quad) = bed.nameLabel(name)
                glBindTexture(GLenum(GL_TEXTURE_2D), nameTexture.id)
                quad.draw()
            }
            glBindTexture(GLenum(GL_TEXTURE_2D), 0)
            glDisable(GLenum(GL_BLEND))
            glDepthMask(GLboolean(GL_TRUE))
        }
    }

    /// Bed3D::Axes::render(): a cylinder along each axis from the origin, in the
    /// axis's colour, drawn flat as OrcaSlicer draws them.
    private func renderAxes(_ program: GlProgram, _ bed: GpuBed, _ frame: SceneFrame) {
        let origin = Vec3(x: 0.0, y: 0.0, z: Double(groundZ))
        glEnable(GLenum(GL_DEPTH_TEST))
        program.use()
        program.setMatrix4("projection_matrix", frame.projection)
        for (color, rotation) in [
            (PlateRenderer.axisXColor, Vec3(x: 0.0, y: 0.5 * Double.pi, z: 0.0)),
            (PlateRenderer.axisYColor, Vec3(x: -0.5 * Double.pi, y: 0.0, z: 0.0)),
            (PlateRenderer.axisZColor, Vec3.zero),
        ] {
            let transform = Affine3.assemble(origin, rotation, Vec3(x: 1.0, y: 1.0, z: 1.0))
            program.setMatrix4("view_model_matrix", (frame.view * transform).toFloatArray())
            program.setVec4("uniform_color", color[0], color[1], color[2], color[3])
            bed.axis.draw()
        }
    }

    /// GLCanvas3D::_render_cast_shadows_on_plate(): the stencil marks the
    /// current plate's build volume, then every printable model part flattened
    /// onto it along a light that turns with the view, and the marked pixels
    /// are darkened over the whole view.
    private func renderCastShadows(_ program: GlProgram, _ frame: SceneFrame) {
        let volumes = objects.filter { $0.printable && !$0.modifier && !$0.overlay && $0.index != wipeTowerIndex }
        if volumes.isEmpty { return }

        // Fixed light direction (pointing downward at an angle), defined in eye space and turned to world space
        // with the inverse view rotation.
        let light = PlateRenderer.lightDirEye
        let toLight = (frame.view.linearRow(0) * light.x + frame.view.linearRow(1) * light.y + frame.view.linearRow(2) * light.z).normalized()
        let ray = -toLight
        if abs(ray.z) < 1e-6 { return }
        // Shadow projection matrix - flattens geometry onto Z=0 plane along light direction, with a bias against acne.
        let shadowProjection = Affine3.fromRows(
            [1.0, 0.0, -ray.x / ray.z, 0.0],
            [0.0, 1.0, -ray.y / ray.z, 0.0],
            [0.0, 0.0, 0.0, 0.01]
        )

        // PASS 0: the stencil mask of the build plate (value = 1).
        glEnable(GLenum(GL_STENCIL_TEST))
        glStencilMask(0xFF)
        glClearStencil(0)
        glClear(GLbitfield(GL_STENCIL_BUFFER_BIT))
        glStencilFunc(GLenum(GL_ALWAYS), 1, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_REPLACE))
        glColorMask(GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE))
        glDisable(GLenum(GL_DEPTH_TEST))
        program.use()
        program.setMatrix4("projection_matrix", frame.projection)
        program.setMatrix4("view_model_matrix", frame.view.toFloatArray())
        plateMask()?.draw()

        // PASS 1: the objects' shadows projected onto the plate (stencil 1 becomes 2).
        glStencilFunc(GLenum(GL_EQUAL), 1, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_INCR))
        glDepthMask(GLboolean(GL_FALSE))
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthFunc(GLenum(GL_ALWAYS))
        glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
        glPolygonOffset(-2, -2)
        glDisable(GLenum(GL_CULL_FACE))
        for volume in volumes {
            guard let mesh = gpuObjects[volume.key]?.1 else { continue }
            program.setMatrix4("view_model_matrix", (frame.view * shadowProjection * volume.world).toFloatArray())
            mesh.draw()
        }

        // PASS 2: the shadow colour where the stencil is 2.
        glColorMask(GLboolean(GL_TRUE), GLboolean(GL_TRUE), GLboolean(GL_TRUE), GLboolean(GL_TRUE))
        glStencilFunc(GLenum(GL_EQUAL), 2, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_KEEP))
        glStencilMask(0x00)
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        program.setMatrix4("view_model_matrix", PlateRenderer.identity)
        program.setMatrix4("projection_matrix", PlateRenderer.identity)
        program.setVec4("uniform_color", 0, 0, 0, PlateRenderer.shadowAlpha)
        screenQuad().draw()

        // The state as it was.
        glDepthMask(GLboolean(GL_TRUE))
        glDepthFunc(GLenum(GL_LESS))
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_STENCIL_TEST))
        glStencilMask(0xFF)
    }

    /// SequentialPrintClearance::render(): with its fill as a failing validation shows it, greyed without it while a drag shows it.
    private func renderClearance(_ program: GlProgram, _ clearance: SceneClearance, _ frame: SceneFrame) {
        let arrays: [GlVertexArray]
        if let made = clearanceArrays, made.0 === clearance {
            arrays = made.1
        } else {
            clearanceArrays?.1.forEach { $0.release() }
            arrays = [(clearance.lines, GLenum(GL_LINES)), (clearance.fill, GLenum(GL_TRIANGLES)), (clearance.heightLimits, GLenum(GL_TRIANGLES))]
                .map { points, mode in GlVertexArray(data: GlVertexArray.floatBuffer(points), layout: [(GlProgram.position, 3)], mode: mode) }
            clearanceArrays = (clearance, arrays)
        }
        let perimeter = arrays[0]
        let fill = arrays[1]
        let heightLimit = arrays[2]
        program.use()
        program.setMatrix4("view_model_matrix", frame.view.toFloatArray())
        program.setMatrix4("projection_matrix", frame.projection)
        glEnable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_CULL_FACE))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glLineWidth(lineWidth(frame.pixelScale))
        let color = clearance.renderFill ? PlateRenderer.clearanceFillColor : PlateRenderer.clearanceNoFillColor
        program.setVec4("uniform_color", color[0], color[1], color[2], color[3])
        perimeter.draw()
        // The fill keeps the colour set_polygons() gave its geometry.
        program.setVec4("uniform_color", 0.8, 0.8, 1, 0.5)
        fill.draw()
        program.setVec4("uniform_color", color[0], color[1], color[2], color[3])
        heightLimit.draw()
        glLineWidth(1)
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// GLCanvas3D::_render_objects() and GLVolumeCollection::render() for opaque volumes.
    private func renderObjects(_ program: GlProgram, _ frame: SceneFrame) {
        if objects.isEmpty { return }
        glEnable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        // GLVolumeCollection::render(): the sinking contours of the volumes not moved, in the scene's depth;
        // those of the moved ones over everything once the volumes are drawn.
        let layerEditing = frame.layerEditing
        let shown = layerEditing.map { editing in objects.filter { !editing.draws($0) } } ?? objects
        var forcedContours: [SceneObject] = []
        var contours: [SceneObject] = []
        for volume in shown where frame.sinkingContours && drawsSinkingContour(volume) {
            if frame.forceSinkingContours && frame.selects(volume) { forcedContours.append(volume) } else { contours.append(volume) }
        }
        if let programs { renderSinkingContours(programs.flat, frame, contours, over: false) }
        program.use()
        // opengl_phong_ssao, which the phong shader leaves to the SSAO pass.
        if frame.phong { program.setBoolean("enable_ssao", frame.ssao) }
        program.setFloat("z_far", frame.farZ)
        program.setFloat("z_near", frame.nearZ)
        program.setMatrix4("projection_matrix", frame.projection)
        program.setVec2("z_range", -Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
        // ClippingPlane::ClipsNothing(), or the plane the cut gizmo shows its section at.
        if let clippingPlane = frame.clippingPlane {
            program.setVec4("clipping_plane", clippingPlane[0], clippingPlane[1], clippingPlane[2], clippingPlane[3])
        } else {
            program.setVec4("clipping_plane", 0, 0, 1, Float.greatestFiniteMagnitude)
        }
        // GLGizmoCut3D::apply_color_clip_plane_colors() for the planar cut.
        let colorClipPlane = frame.colorClipPlane
        program.setBoolean("use_color_clip_plane", colorClipPlane != nil)
        if let colorClipPlane {
            program.setVec4("color_clip_plane", colorClipPlane[0], colorClipPlane[1], colorClipPlane[2], colorClipPlane[3])
            let upper = frame.colorClipColors[0]
            let lower = frame.colorClipColors[1]
            program.setVec4("uniform_color_clip_plane_1", upper[0], upper[1], upper[2], upper[3])
            program.setVec4("uniform_color_clip_plane_2", lower[0], lower[1], lower[2], lower[3])
        }
        program.setBoolean("is_outline", false)
        program.setBoolean("slope.actived", false)
        printVolume = currentPrintVolume()
        // GLCanvas3D::_render_objects() with the variable layer height on:
        // the model parts of its object are drawn by render_volumes().
        // GLVolumeCollection::render(): the opaque volumes first, then the
        // transparent ones blended over them, with the depth buffer kept.
        for sceneObject in shown.filter({ !$0.transparent }).filter({ !$0.overlay }) {
            drawVolume(program, frame, sceneObject)
        }
        if let layerEditing {
            if let programs { renderLayerVolumes(programs.variableLayerHeight, frame, layerEditing) }
            program.use()
        }
        // The painted triangles lie on the object's own surface, so they are
        // drawn with a bias that keeps them in front of it.
        let painted = shown.filter { $0.overlay && !$0.transparent }
        if !painted.isEmpty {
            glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
            glPolygonOffset(-1, -1)
            for sceneObject in painted {
                drawVolume(program, frame, sceneObject)
            }
            glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
        }
        let transparent = shown.filter(\.transparent)
        if !transparent.isEmpty {
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            glDepthMask(GLboolean(GL_FALSE))
            for sceneObject in transparent {
                // The faint paint of a volume the assembly view hides keeps its bias.
                if sceneObject.overlay {
                    glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
                    glPolygonOffset(-1, -1)
                }
                drawVolume(program, frame, sceneObject)
                if sceneObject.overlay { glDisable(GLenum(GL_POLYGON_OFFSET_FILL)) }
            }
            glDepthMask(GLboolean(GL_TRUE))
            glDisable(GLenum(GL_BLEND))
        }
        if let programs { renderSinkingContours(programs.flat, frame, forcedContours, over: true) }
        glDisable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// A model part that may be sinking (SinkingContours::update() of a volume of the model).
    private func drawsSinkingContour(_ volume: SceneObject) -> Bool {
        !volume.modifier && !volume.overlay && !volume.hidden && volume.index != wipeTowerIndex && maySink(volume.bounds)
    }

    /// GLVolume::render_sinking_contours() of [volumes] with the flat shader in white, [over] everything with GL_ALWAYS.
    private func renderSinkingContours(_ flat: GlProgram, _ frame: SceneFrame, _ volumes: [SceneObject], over: Bool) {
        let bands = volumes.compactMap(sinkingContour)
        if bands.isEmpty { return }
        flat.use()
        flat.setMatrix4("projection_matrix", frame.projection)
        flat.setVec4("uniform_color", 1, 1, 1, 1)
        if over { glDepthFunc(GLenum(GL_ALWAYS)) }
        for (band, shift) in bands {
            flat.setMatrix4("view_model_matrix", frame.view.translated(shift).toFloatArray())
            band.draw()
        }
        if over { glDepthFunc(GLenum(GL_LESS)) }
    }

    /// SinkingContours::update(): the volume's band and how far it moved since, made again once it turned, scaled or rose.
    private func sinkingContour(_ volume: SceneObject) -> (GlVertexArray, Vec3)? {
        let key = VolumeKey(index: volume.index, key: volume.key)
        let elements = volume.world.elements()
        let linear = Array(elements[0...11]) + [elements[14]]
        let origin = volume.world.translation()
        let kept = sinkingContours[key].flatMap { $0.mesh === volume.mesh && $0.linear == linear ? $0 : nil }
        let contour: SinkingContour
        if let kept {
            contour = kept
        } else {
            let band = sinkingContourBand(volume.mesh.vertices, volume.mesh.cornerCount, volume.world)
            contour = SinkingContour(
                volume.mesh,
                linear,
                origin,
                band.isEmpty ? nil : GlVertexArray(data: GlVertexArray.floatBuffer(band), layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
            )
            sinkingContours.updateValue(contour, forKey: key)?.band?.release()
        }
        guard let band = contour.band else { return nil }
        return (band, origin - contour.origin)
    }

    /// LayersEditing::generate_layer_height_texture(), when the layers changed,
    /// and the texture as render_volumes() loads it: both levels of detail.
    private func updateLayerTexture(_ editing: SceneLayerEditing) {
        let view = editing.view
        if layerTextureId != 0 && layerTextureOf == view { return }
        let texture: LayerHeightTexture
        if let made = layerTexture {
            texture = made
        } else {
            texture = LayerHeightTexture()
            layerTexture = texture
        }
        let generated = layerTextureOf.map {
            $0.layers == view.layers && $0.layerHeight == view.layerHeight && $0.minLayerHeight == view.minLayerHeight &&
                $0.maxLayerHeight == view.maxLayerHeight && $0.objectPrintZHeight == view.objectPrintZHeight
        } == true
        if !generated {
            texture.generate(view.layers, view.layerHeight, view.minLayerHeight, view.maxLayerHeight, view.objectPrintZHeight)
        }
        if layerTextureId == 0 {
            // LayersEditing::init()
            glGenTextures(1, &layerTextureId)
            glBindTexture(GLenum(GL_TEXTURE_2D), layerTextureId)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR_MIPMAP_NEAREST)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAX_LEVEL), 1)
        } else if generated {
            // Only the cursor or the band moved: the texture stays.
            layerTextureOf = view
            return
        }
        glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 1)
        glBindTexture(GLenum(GL_TEXTURE_2D), layerTextureId)
        texture.data.withUnsafeBytes { data in
            glTexImage2D(
                GLenum(GL_TEXTURE_2D), 0, GL_RGBA, GLsizei(texture.width), GLsizei(texture.height), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE),
                data.baseAddress
            )
            glTexImage2D(
                GLenum(GL_TEXTURE_2D), 1, GL_RGBA, GLsizei(texture.width / 2), GLsizei(texture.height / 2), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE),
                data.baseAddress.map { $0 + texture.secondLevel }
            )
        }
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        layerTextureOf = view
    }

    /// The uniforms of the variable_layer_height shader that the object and the bar share.
    private func setLayerUniforms(_ program: GlProgram, _ view: LayerEditingView) {
        guard let texture = layerTexture else { return }
        let maxZ = Float(view.objectMaxZ)
        program.setFloat("z_to_texture_row", Float(texture.cells - 1) / (Float(texture.width) * maxZ))
        program.setFloat("z_texture_row_to_normalized", 1 / Float(texture.height))
        // The finger off the bar puts the cursor far below the object (get_cursor_z_relative()).
        program.setFloat("z_cursor", view.cursorZ.map { Float($0) } ?? (maxZ * PlateRenderer.outsideBar))
        program.setFloat("z_cursor_band_width", Float(view.bandWidth))
        program.setInt("z_texture", 0)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), layerTextureId)
    }

    /// LayersEditing::render_volumes(): the object's model parts in the colours of their layers.
    private func renderLayerVolumes(_ program: GlProgram, _ frame: SceneFrame, _ editing: SceneLayerEditing) {
        if layerTextureId == 0 { return }
        program.use()
        setLayerUniforms(program, editing.view)
        program.setMatrix4("projection_matrix", frame.projection)
        for sceneObject in objects {
            if !editing.draws(sceneObject) || sceneObject.overlay { continue }
            guard let mesh = gpuObjects[sceneObject.key]?.1 else { continue }
            program.setMatrix4("volume_world_matrix", sceneObject.world.toFloatArray())
            program.setFloat("object_max_z", 0)
            program.setMatrix4("view_model_matrix", (frame.view * sceneObject.world).toFloatArray())
            program.setMatrix3("view_normal_matrix", normalMatrix(frame.view, sceneObject.world))
            let leftHanded = sceneObject.world.isLeftHanded
            if leftHanded { glFrontFace(GLenum(GL_CW)) }
            mesh.draw()
            if leftHanded { glFrontFace(GLenum(GL_CCW)) }
        }
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    }

    /// LayersEditing::render_active_object_annotations(): the bar where the
    /// page placed it, the layers' colours along it from the bed at its bottom
    /// to the object's top at its top.
    private func renderLayerBar(_ program: GlProgram, _ editing: SceneLayerEditing) {
        guard let bar = editing.bar else { return }
        if layerTextureId == 0 || viewportWidth <= 0 || viewportHeight <= 0 || editing.view.objectMaxZ <= 0.0 { return }
        let l = 2 * Float(bar.minX) / Float(viewportWidth) - 1
        let r = 2 * Float(bar.maxX) / Float(viewportWidth) - 1
        let t = 1 - 2 * Float(bar.minY) / Float(viewportHeight)
        let b = 1 - 2 * Float(bar.maxY) / Float(viewportHeight)
        let corners = [l, b, r, t]
        let quad: GlVertexArray
        if let made = layerBar, made.0 == corners {
            quad = made.1
        } else {
            layerBar?.1.release()
            quad = GlVertexArray(
                data: GlVertexArray.floatBuffer(
                    [
                        l, b, 0, 0, 0, 1, 0, 0, r, b, 0, 0, 0, 1, 1, 0, r, t, 0, 0, 0, 1, 1, 1,
                        r, t, 0, 0, 0, 1, 1, 1, l, t, 0, 0, 0, 1, 0, 1, l, b, 0, 0, 0, 1, 0, 0,
                    ]
                ),
                layout: [(GlProgram.position, 3), (GlProgram.normal, 3), (GlProgram.texCoord, 2)],
                mode: GLenum(GL_TRIANGLES)
            )
            layerBar = (corners, quad)
        }
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_BLEND))
        program.use()
        setLayerUniforms(program, editing.view)
        program.setFloat("object_max_z", Float(editing.view.objectMaxZ))
        program.setMatrix4("view_model_matrix", PlateRenderer.identity)
        program.setMatrix4("projection_matrix", PlateRenderer.identity)
        program.setMatrix3("view_normal_matrix", PlateRenderer.identity3)
        quad.draw()
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    }

    /// GLGizmoSimplify::on_render() with "Show wireframe": the edges of the
    /// decimated mesh drawn over it in white, where they are not hidden.
    private func renderWireframes(_ program: GlProgram, _ frame: SceneFrame) {
        let wired = objects.filter(\.wireframe)
        if wired.isEmpty { return }
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthFunc(GLenum(GL_LEQUAL))
        program.use()
        program.setMatrix4("projection_matrix", frame.projection)
        program.setVec4("uniform_color", 1, 1, 1, 1)
        glLineWidth(lineWidth(1 * frame.pixelScale))
        for sceneObject in wired {
            guard let lines = gpuWireframes[sceneObject.key] else { continue }
            program.setMatrix4("view_model_matrix", (frame.view * sceneObject.world).toFloatArray())
            lines.draw()
        }
        glLineWidth(1)
        glDepthFunc(GLenum(GL_LESS))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// GLVolume::render(): one volume with the shader's uniforms for it.
    private func drawVolume(_ program: GlProgram, _ frame: SceneFrame, _ sceneObject: SceneObject) {
        guard let mesh = gpuObjects[sceneObject.key]?.1 else { return }
        // GLGizmoPainterBase::render_triangles(): the plane clips the painted copy alone.
        if let index = frame.clippedIndex {
            let plane = sceneObject.index == index ? frame.clippingPlane : nil
            if let plane {
                program.setVec4("clipping_plane", plane[0], plane[1], plane[2], plane[3])
            } else {
                program.setVec4("clipping_plane", 0, 0, 1, Float.greatestFiniteMagnitude)
            }
        }
        // GLVolumeCollection::render(): a volume across the current plate's
        // boundary is darkened outside it; the others are drawn as they are.
        let volume = sceneObject.partlyInside ? printVolume : nil
        if let volume {
            program.setInt("print_volume.type", volume.type)
            program.setVec4("print_volume.xy_data", volume.xyData[0], volume.xyData[1], volume.xyData[2], volume.xyData[3])
            program.setVec2("print_volume.z_data", volume.zData[0], volume.zData[1])
        } else {
            program.setInt("print_volume.type", -1)
        }
        // GLVolume::set_render_color(): a volume the assembly view hides is MODEL_HIDDEN_COL whatever else it is.
        let color =
            if sceneObject.hidden {
                VolumeColors.hidden
            } else {
                VolumeColors.render(
                    sceneObject.color,
                    selected: frame.selects(sceneObject) && !sceneObject.paintedByTool,
                    printable: sceneObject.printable
                )
            }
        // GLGizmoPainterBase::render_triangles(): the slope of the object the
        // support painting tool draws; GLVolumeCollection::render(): the
        // canvas's overhangs on every other model part but the wipe tower.
        let slope =
            if sceneObject.paintedByTool {
                frame.slopeNormalZ
            } else {
                !sceneObject.modifier && sceneObject.index != wipeTowerIndex ? frame.overhangNormalZ : nil
            }
        program.setBoolean("slope.actived", slope != nil)
        if let slope { program.setFloat("slope.normal_z", slope) }
        program.setVec4("uniform_color", color.red, color.green, color.blue, color.alpha)
        program.setMatrix4("volume_world_matrix", sceneObject.world.toFloatArray())
        program.setMatrix4("view_model_matrix", (frame.view * sceneObject.world).toFloatArray())
        program.setMatrix3("view_normal_matrix", normalMatrix(frame.view, sceneObject.world))
        program.setMatrix3("slope.volume_world_normal_matrix", normalMatrix(Affine3(), sceneObject.world))
        // GLVolume::render(): a mirrored volume turns its faces.
        let leftHanded = sceneObject.world.isLeftHanded
        if leftHanded { glFrontFace(GLenum(GL_CW)) }
        // GLVolumeCollection::render(): a selected volume with "Outline" on.
        let depth = frame.outline && frame.selects(sceneObject) && !sceneObject.paintedByTool ? depthTarget() : nil
        if let depth { renderWithOutline(program, mesh, depth) } else { mesh.draw() }
        if leftHanded { glFrontFace(GLenum(GL_CCW)) }
    }

    /// GLVolume::render_with_outline(): the volume drawn into a depth texture
    /// alone, then drawn as usual with that texture, where the gouraud shader
    /// darkens or lightens its silhouette.
    private func renderWithOutline(_ program: GlProgram, _ mesh: GlVertexArray, _ depth: GlDepthTarget) {
        // The frame is drawn on the surface, or off screen for FXAA.
        var target: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &target)
        depth.bind()
        mesh.draw()
        depth.unbind(GLuint(target))
        program.setBoolean("is_outline", true)
        program.setVec2("screen_size", Float(depth.width), Float(depth.height))
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), depth.texture)
        program.setInt("depth_tex", 0)
        mesh.draw()
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        program.setBoolean("is_outline", false)
    }

    /// The depth texture of the outline at the view's size, made again when the view changes size; null where it cannot be.
    private func depthTarget() -> GlDepthTarget? {
        let current = outlineDepth
        if let current, current.width == viewportWidth && current.height == viewportHeight { return current.complete ? current : nil }
        current?.release()
        if viewportWidth <= 0 || viewportHeight <= 0 { return nil }
        let made = GlDepthTarget(width: viewportWidth, height: viewportHeight)
        outlineDepth = made
        return made.complete ? made : nil
    }

    /// Selection::render() and render_synchronized_volumes(): brackets at the
    /// corners of the selection's boxes, with arrows under them when auto drop
    /// is off; then the frames a tool draws as the selection is framed.
    private func renderSelection(_ program: GlProgram, _ frame: SceneFrame) {
        var drawn = Set<BracketKey>()
        // GLCanvas3D::_render_selection(): not while a tool runs.
        if frame.colorClipPlane == nil && !frame.selectionHidden {
            for bracket in frame.selectionBrackets {
                let key = BracketKey(box: bracket.box, autoDrop: bracket.autoDrop)
                drawn.insert(key)
                let lines: GlVertexArray
                if let made = bracketArrays[key] {
                    lines = made
                } else {
                    lines = GlVertexArray(
                        data: GlVertexArray.floatBuffer(PlateRenderer.boundingBoxBrackets(bracket.box, bracket.autoDrop)),
                        layout: [(GlProgram.position, 3)],
                        mode: GLenum(GL_LINES)
                    )
                    bracketArrays[key] = lines
                }
                renderSelectionOf(program, frame, bracket, lines)
            }
        }
        for key in bracketArrays.keys.filter({ !drawn.contains($0) }) { bracketArrays.removeValue(forKey: key)?.release() }
        for framed in frame.framedVolumes {
            let lines = GlVertexArray(
                data: GlVertexArray.floatBuffer(PlateRenderer.boundingBoxBrackets(framed.box, true)),
                layout: [(GlProgram.position, 3)],
                mode: GLenum(GL_LINES)
            )
            glEnable(GLenum(GL_DEPTH_TEST))
            program.use()
            program.setMatrix4("view_model_matrix", frame.view.toFloatArray())
            program.setMatrix4("projection_matrix", frame.projection)
            program.setVec4("uniform_color", framed.color[0], framed.color[1], framed.color[2], 1)
            glLineWidth(lineWidth(2 * frame.pixelScale))
            lines.draw()
            glLineWidth(1)
            glDisable(GLenum(GL_DEPTH_TEST))
            lines.release()
        }
    }

    /// Selection::render_bounding_box(): the box's brackets, drawn through its transformation.
    private func renderSelectionOf(_ program: GlProgram, _ frame: SceneFrame, _ bracket: SelectionBracket, _ lines: GlVertexArray) {
        glEnable(GLenum(GL_DEPTH_TEST))
        program.use()
        program.setMatrix4("view_model_matrix", (frame.view * bracket.transform).toFloatArray())
        program.setMatrix4("projection_matrix", frame.projection)
        // ColorRGB::YELLOW() or WHITE().
        program.setVec4("uniform_color", 1, 1, bracket.yellow ? 0 : 1, 1)
        glLineWidth(lineWidth(2 * frame.pixelScale))
        lines.draw()
        glLineWidth(1)
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// GLGizmosManager::render_current_gizmo(): over the scene, with a cleared
    /// depth buffer. Lines use the flat shader, grabbers gouraud_light as
    /// GLGizmoBase::render_grabbers() does.
    private func renderGizmo(_ programs: Programs, _ gizmo: GizmoFrame, _ frame: SceneFrame) {
        let flat = programs.flat
        if !gizmo.sceneMeshes.isEmpty {
            // GLGizmoCut3D::render_connectors(): in the scene's depth, as render_model() draws them.
            glEnable(GLenum(GL_DEPTH_TEST))
            let light = programs.gouraudLight
            light.use()
            light.setFloat("emission_factor", gizmo.emission)
            light.setMatrix4("projection_matrix", frame.projection)
            for placed in gizmo.sceneMeshes {
                let array: GlVertexArray
                if let uploaded = gizmoMeshes[placed.key], uploaded.0 === placed.mesh {
                    array = uploaded.1
                } else {
                    array = PlateRenderer.meshArray(placed.mesh)
                    gizmoMeshes.updateValue((placed.mesh, array), forKey: placed.key)?.1.release()
                }
                light.setFloat("emission_factor", placed.emission ?? gizmo.emission)
                light.setVec4("uniform_color", placed.color.red, placed.color.green, placed.color.blue, placed.color.alpha)
                light.setMatrix4("view_model_matrix", (frame.view * placed.world).toFloatArray())
                light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, placed.world))
                // PartSelection::render(): a modifier blended.
                let blend = placed.color.alpha < 1
                if blend {
                    glEnable(GLenum(GL_BLEND))
                    glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
                }
                array.draw()
                if blend { glDisable(GLenum(GL_BLEND)) }
            }
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        if !gizmo.overlay.isEmpty {
            // GLGizmoCut3D::render_clipper_cut(): from both sides, over the scene
            // without depth unless the connectors' window is open.
            if gizmo.overlayDepth { glEnable(GLenum(GL_DEPTH_TEST)) }
            flat.use()
            flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
            flat.setMatrix4("projection_matrix", frame.projection)
            for face in gizmo.overlay { drawFace(flat, face) }
            if gizmo.overlayDepth { glDisable(GLenum(GL_DEPTH_TEST)) }
        }
        if !gizmo.sceneFaces.isEmpty {
            // GLGizmoCut3D::render_cut_plane(): blended, in the scene's depth, from both sides.
            glEnable(GLenum(GL_DEPTH_TEST))
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            flat.use()
            flat.setMatrix4("view_model_matrix", (frame.view * gizmo.sceneFacesWorld).toFloatArray())
            flat.setMatrix4("projection_matrix", frame.projection)
            for face in gizmo.sceneFaces { drawFace(flat, face) }
            glDisable(GLenum(GL_BLEND))
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        if !gizmo.sceneLines.isEmpty {
            // GLGizmoPainterBase::render_cursor_height_range(): in the scene's depth.
            glEnable(GLenum(GL_DEPTH_TEST))
            flat.use()
            flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
            flat.setMatrix4("projection_matrix", frame.projection)
            for lines in gizmo.sceneLines {
                if lines.segments.isEmpty { continue }
                let array = GlVertexArray(data: GlVertexArray.floatBuffer(lines.segments), layout: [(GlProgram.position, 3)], mode: GLenum(GL_LINES))
                flat.setVec4("uniform_color", lines.color.red, lines.color.green, lines.color.blue, lines.color.alpha)
                glLineWidth(lineWidth(lines.width))
                array.draw()
                array.release()
            }
            glLineWidth(1)
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        glClear(GLbitfield(GL_DEPTH_BUFFER_BIT))
        glEnable(GLenum(GL_DEPTH_TEST))

        if !gizmo.meshes.isEmpty {
            // GLGizmoMeasure::on_render(): gouraud_light over the cleared depth, without culling.
            let light = programs.gouraudLight
            light.use()
            light.setMatrix4("projection_matrix", frame.projection)
            for placed in gizmo.meshes {
                let array: GlVertexArray
                if let uploaded = gizmoMeshes[placed.key], uploaded.0 === placed.mesh {
                    array = uploaded.1
                } else {
                    array = PlateRenderer.meshArray(placed.mesh)
                    gizmoMeshes.updateValue((placed.mesh, array), forKey: placed.key)?.1.release()
                }
                light.setFloat("emission_factor", placed.emission ?? gizmo.emission)
                light.setVec4("uniform_color", placed.color.red, placed.color.green, placed.color.blue, placed.color.alpha)
                light.setMatrix4("view_model_matrix", (frame.view * placed.world).toFloatArray())
                light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, placed.world))
                array.draw()
            }
        }

        if !gizmo.faces.isEmpty {
            // GLGizmoFlatten::on_render(): blended faces with the instance matrix, back faces culled.
            flat.use()
            flat.setMatrix4("view_model_matrix", (frame.view * gizmo.facesWorld).toFloatArray())
            flat.setMatrix4("projection_matrix", frame.projection)
            glEnable(GLenum(GL_BLEND))
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            glEnable(GLenum(GL_CULL_FACE))
            for face in gizmo.faces {
                let array = GlVertexArray(data: GlVertexArray.floatBuffer(face.triangles), layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
                flat.setVec4("uniform_color", face.color.red, face.color.green, face.color.blue, face.color.alpha)
                array.draw()
                array.release()
            }
            glDisable(GLenum(GL_CULL_FACE))
            glDisable(GLenum(GL_BLEND))
        }
        flat.use()
        flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
        flat.setMatrix4("projection_matrix", frame.projection)
        for lines in gizmo.lines {
            if lines.segments.isEmpty { continue }
            let array = GlVertexArray(data: GlVertexArray.floatBuffer(lines.segments), layout: [(GlProgram.position, 3)], mode: GLenum(GL_LINES))
            flat.setVec4("uniform_color", lines.color.red, lines.color.green, lines.color.blue, lines.color.alpha)
            glLineWidth(lineWidth(lines.width))
            array.draw()
            array.release()
        }
        glLineWidth(1)

        let cone = grabberCone ?? PlateRenderer.meshArray(GrabberMeshes.cone)
        grabberCone = cone
        let cube = grabberCube ?? PlateRenderer.meshArray(GrabberMeshes.cube)
        grabberCube = cube
        let sphere = grabberSphere ?? PlateRenderer.meshArray(GrabberMeshes.sphere)
        grabberSphere = sphere
        let light = programs.gouraudLight
        light.use()
        light.setFloat("emission_factor", gizmo.emission)
        light.setMatrix4("projection_matrix", frame.projection)
        for grabber in gizmo.grabbers {
            light.setVec4("uniform_color", grabber.color.red, grabber.color.green, grabber.color.blue, grabber.color.alpha)
            light.setMatrix4("view_model_matrix", (frame.view * grabber.world).toFloatArray())
            light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, grabber.world))
            switch grabber.shape {
            case .cone: cone.draw()
            case .cube: cube.draw()
            case .sphere: sphere.draw()
            }
        }
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// Selection::render_sidebar_layers_hints(): the range's planes around its copies, blended in the scene's depth.
    private func renderLayerRangeHint(_ flat: GlProgram, _ hint: LayerRangeHint, _ frame: SceneFrame) {
        let volumes = objects.filter { hint.indexes.contains($0.index) }
        if volumes.isEmpty { return }
        let box = volumes.dropFirst().reduce(volumes[0].bounds) { $0.merge($1.bounds) }
        glEnable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        flat.use()
        flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
        flat.setMatrix4("projection_matrix", frame.projection)
        for face in layerRangePlanes(hint, box, frame.lookingDownward) { drawFace(flat, face) }
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// One face of a gizmo in its colour with the flat shader in use.
    private func drawFace(_ flat: GlProgram, _ face: GizmoFace) {
        let array = GlVertexArray(data: GlVertexArray.floatBuffer(face.triangles), layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
        flat.setVec4("uniform_color", face.color.red, face.color.green, face.color.blue, face.color.alpha)
        array.draw()
        array.release()
    }

    private func lineWidth(_ width: Float) -> Float {
        // coerceIn(): the range's ends at least 1.
        min(max(width, max(lineWidthRange[0], 1)), max(lineWidthRange[1], 1))
    }

    private final class Programs {
        let flat: GlProgram
        let flatTexture: GlProgram
        let fxaa: GlProgram
        let gouraud: GlProgram
        let gouraudLight: GlProgram
        let hotbed: GlProgram
        let phong: GlProgram
        let ssao: GlProgram
        let printbed: GlProgram
        let variableLayerHeight: GlProgram

        init(_ assets: Bundle) throws {
            flat = try GlProgram(assets, "flat")
            flatTexture = try GlProgram(assets, "flat_texture")
            fxaa = try GlProgram(assets, "fxaa")
            gouraud = try GlProgram(assets, "gouraud")
            gouraudLight = try GlProgram(assets, "gouraud_light")
            hotbed = try GlProgram(assets, "hotbed")
            phong = try GlProgram(assets, "phong")
            ssao = try GlProgram(assets, "ssao")
            printbed = try GlProgram(assets, "printbed")
            variableLayerHeight = try GlProgram(assets, "variable_layer_height")
        }
    }

    /// A picture of a Bambu Lab plate on the GPU (PartPlateList::BedTextureInfo::TexturePart).
    private final class GpuLogo {
        let kind: BedLogoKind
        let bedType: String
        let texture: GlTexture
        let triangles: GlVertexArray

        init(_ kind: BedLogoKind, _ bedType: String, _ texture: GlTexture, _ triangles: GlVertexArray) {
            self.kind = kind
            self.bedType = bedType
            self.texture = texture
            self.triangles = triangles
        }
    }

    private final class GpuBed {
        let scene: SceneBed
        let model: GlVertexArray?
        let texture: GlTexture?
        let plateTriangles: GlVertexArray
        let excludeTriangles: GlVertexArray
        let thinGridLines: GlVertexArray
        let boldGridLines: GlVertexArray
        let labelQuad: GlVertexArray

        /// Bed3D::Axes::m_arrow: smooth_cylinder(16, stem length / 75, stem length).
        let axis: GlVertexArray

        /// The pictures of a Bambu Lab plate, each its texture, which plate types may share, and rectangle.
        private let logoTextures: [ObjectIdentifier: GlTexture]
        let logos: [GpuLogo]

        init(_ scene: SceneBed) {
            self.scene = scene
            model = scene.model.map(PlateRenderer.meshArray)
            texture = scene.texture.map { GlTexture(width: $0.width, height: $0.height, rgba: $0.rgba) }
            plateTriangles = GlVertexArray(
                data: scene.plateTriangles, layout: [(GlProgram.position, 3), (GlProgram.texCoord, 2)], mode: GLenum(GL_TRIANGLES)
            )
            excludeTriangles = GlVertexArray(data: scene.excludeTriangles, layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
            thinGridLines = GlVertexArray(data: scene.thinGridLines, layout: [(GlProgram.position, 3)], mode: GLenum(GL_LINES))
            boldGridLines = GlVertexArray(data: scene.boldGridLines, layout: [(GlProgram.position, 3)], mode: GLenum(GL_LINES))
            labelQuad = GlVertexArray(
                data: PlateLabels.quad(scene.buildVolume), layout: [(GlProgram.position, 3), (GlProgram.texCoord, 2)], mode: GLenum(GL_TRIANGLES)
            )
            axis = GlVertexArray(
                data: GlVertexArray.floatBuffer(
                    smoothCylinder(PlateRenderer.axisResolution, Float(scene.axisLength / 75.0), Float(scene.axisLength))
                ),
                layout: [(GlProgram.position, 3)],
                mode: GLenum(GL_TRIANGLES)
            )
            // distinct(): the same picture, as the same object, once.
            var logoTextures: [ObjectIdentifier: GlTexture] = [:]
            for image in scene.logos.map(\.image) where logoTextures[ObjectIdentifier(image)] == nil {
                logoTextures[ObjectIdentifier(image)] = GlTexture(width: image.width, height: image.height, rgba: image.rgba)
            }
            self.logoTextures = logoTextures
            logos = scene.logos.map { logo in
                GpuLogo(
                    logo.kind,
                    logo.bedType,
                    logoTextures[ObjectIdentifier(logo.image)]!,
                    GlVertexArray(data: logo.triangles, layout: [(GlProgram.position, 3), (GlProgram.texCoord, 2)], mode: GLenum(GL_TRIANGLES))
                )
            }
        }

        /// PartPlate's m_height_limit_common and m_height_limit_bottom together, and m_height_limit_top, for the heights they were made at.
        private var heightLimitArrays: (ExtruderClearance, GlVertexArray, GlVertexArray)?

        func heightLimits(_ clearance: ExtruderClearance) -> (GlVertexArray, GlVertexArray) {
            if let made = heightLimitArrays, made.0 == clearance { return (made.1, made.2) }
            if let made = heightLimitArrays {
                made.1.release()
                made.2.release()
            }
            let (lower, upper) = heightLimitLines(scene.printableArea, clearance)
            let arrays = [lower, upper].map { GlVertexArray(data: GlVertexArray.floatBuffer($0), layout: [(GlProgram.position, 3)], mode: GLenum(GL_LINES)) }
            heightLimitArrays = (clearance, arrays[0], arrays[1])
            return (arrays[0], arrays[1])
        }

        /// The names written over the plates, with the squares they are drawn on, by name.
        private var names: [String: (GlTexture, GlVertexArray)] = [:]

        func nameLabel(_ name: String) -> (GlTexture, GlVertexArray) {
            if let label = names[name] { return label }
            let image = PlateLabels.nameImage(name)
            let label = (
                GlTexture(width: image.width, height: image.height, rgba: image.rgba),
                GlVertexArray(
                    data: PlateLabels.nameQuad(scene.buildVolume, image),
                    layout: [(GlProgram.position, 3), (GlProgram.texCoord, 2)],
                    mode: GLenum(GL_TRIANGLES)
                )
            )
            names[name] = label
            return label
        }

        func release() {
            model?.release()
            texture?.release()
            logoTextures.values.forEach { $0.release() }
            logos.forEach { logo in logo.triangles.release() }
            if let made = heightLimitArrays {
                made.1.release()
                made.2.release()
            }
            heightLimitArrays = nil
            labelQuad.release()
            axis.release()
            for (nameTexture, quad) in names.values {
                nameTexture.release()
                quad.release()
            }
            names.removeAll()
            plateTriangles.release()
            excludeTriangles.release()
            thinGridLines.release()
            boldGridLines.release()
        }
    }

    // SequentialPrintClearance::render(): FILL_COLOR while the clearance is drawn with its fill, NO_FILL_COLOR without.
    private static let clearanceFillColor: [Float] = [0.7, 0.7, 1, 0.5]
    private static let clearanceNoFillColor: [Float] = [0.75, 0.75, 0.75, 0.75]

    // PartPlate::HEIGHT_LIMIT_BOTTOM_COLOR and HEIGHT_LIMIT_TOP_COLOR
    private static let heightLimitBottomColor: [Float] = [0.4, 0.4, 1, 1]
    private static let heightLimitTopColor: [Float] = [0.6, 0.6, 1, 1]

    // PartPlate::render_logo(): the plate type's picture, then the calibration lines, then the extruders' own areas.
    private static let logoOrder: [BedLogoKind] = [.bedType, .calibration, .extruderArea]

    // GLCanvas3D::_render_cast_shadows_on_plate(): the light, normalized (-0.6, 0.6, 1) in eye space, and the shadows' alpha.
    private static let lightDirEye = Vec3(x: -0.4574957, y: 0.4574957, z: 0.7624929).normalized()
    private static let shadowAlpha: Float = 0.4

    // ColorRGB::X(), Y() and Z(), the colours of Bed3D's axes.
    private static let axisXColor: [Float] = [255 / 255, 60 / 255, 91 / 255, 1]
    private static let axisYColor: [Float] = [100 / 255, 200 / 255, 24 / 255, 1]
    private static let axisZColor: [Float] = [47 / 255, 136 / 255, 233 / 255, 1]
    private static let axisResolution = 16

    // Transform3d::Identity(), column-major.
    private static let identity: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
    private static let identity3: [Float] = [1, 0, 0, 0, 1, 0, 0, 0, 1]
    // LayersEditing::get_cursor_z_relative() off the bar.
    private static let outsideBar: Float = -1000
    // UPPER_PART_COLOR and LOWER_PART_COLOR of GLGizmoCut.cpp: ColorRGBA::CYAN() and MAGENTA().
    private static let upperPartColor: [Float] = [0, 1, 1, 1]
    private static let lowerPartColor: [Float] = [1, 0, 1, 1]
    // Bed3D::DEFAULT_MODEL_COLOR and DEFAULT_MODEL_COLOR_DARK
    private static let bedModelColor: [Float] = [0.3255, 0.337, 0.337, 1]
    private static let bedModelColorDark: [Float] = [0.255, 0.255, 0.283, 1]
    // PartPlate::render_exclude_area() for the selected plate and the others
    private static let excludeAreaColor: [Float] = [0.9, 0.86, 0.82, 0.7]
    private static let excludeAreaUnselectedColor: [Float] = [0.6, 0.6, 0.6, 0.3]
    // PartPlate::UNSELECT_COLOR and UNSELECT_DARK_COLOR
    private static let unselectColor: [Float] = [0.82, 0.82, 0.82, 1]
    private static let unselectDarkColor: [Float] = [0.384, 0.384, 0.412, 1]
    // PartPlate::LINE_TOP_SEL_COLOR, LINE_TOP_SEL_DARK_COLOR, LINE_TOP_COLOR, LINE_TOP_DARK_COLOR, LINE_BOTTOM_COLOR
    private static let lineTopSelectedColor: [Float] = [0.5294, 0.5451, 0.5333, 1]
    private static let lineTopSelectedDarkColor: [Float] = [0.298, 0.298, 0.3333, 1]
    private static let lineTopColor: [Float] = [0.89, 0.89, 0.89, 1]
    private static let lineTopDarkColor: [Float] = [0.431, 0.431, 0.463, 1]
    private static let lineBottomColor: [Float] = [0.8, 0.8, 0.8, 0.4]
    // MAX_PLATE_COUNT of PartPlate.hpp: the numbers there are textures for
    private static let maxPlateCount = 36
    // BuildVolume::SceneEpsilon
    private static let sceneEpsilon = 1e-4

    // Selection::render_bounding_box(): the auto drop arrows, in millimetres at a scale factor of 1 as on Windows.
    private static let arrowHead = 2.0
    private static let arrowGap = 1.0
    private static let arrowHeight = 5.0

    /// Selection::render_bounding_box(): at every corner, three edges a fifth
    /// of the box long. Without [autoDrop], an arrow points down from each
    /// bottom corner, its wings towards the middle of the footprint.
    private static func boundingBoxBrackets(_ box: Box3, _ autoDrop: Bool) -> [Float] {
        let min = box.min
        let max = box.max
        let size = box.size() * 0.2
        var lines: [Float] = []
        lines.reserveCapacity(48 * 3)
        for corner in box.corners() {
            let sx = corner.x == min.x ? size.x : -size.x
            let sy = corner.y == min.y ? size.y : -size.y
            let sz = corner.z == min.z ? size.z : -size.z
            for end in [
                Vec3(x: corner.x + sx, y: corner.y, z: corner.z),
                Vec3(x: corner.x, y: corner.y + sy, z: corner.z),
                Vec3(x: corner.x, y: corner.y, z: corner.z + sz),
            ] {
                lines.append(Float(corner.x))
                lines.append(Float(corner.y))
                lines.append(Float(corner.z))
                lines.append(Float(end.x))
                lines.append(Float(end.y))
                lines.append(Float(end.z))
            }
        }
        if !autoDrop {
            for corner in [min, Vec3(x: max.x, y: min.y, z: min.z), Vec3(x: max.x, y: max.y, z: min.z), Vec3(x: min.x, y: max.y, z: min.z)] {
                let tip = Vec3(x: corner.x, y: corner.y, z: corner.z - arrowGap)
                let base = Vec3(x: tip.x, y: tip.y, z: tip.z - arrowHeight)
                let dirX = corner.x == min.x ? arrowHead : -arrowHead
                let dirY = corner.y == min.y ? arrowHead : -arrowHead
                for point in [
                    base, tip,
                    tip, Vec3(x: tip.x + dirX, y: tip.y, z: tip.z - arrowHead),
                    tip, Vec3(x: tip.x, y: tip.y + dirY, z: tip.z - arrowHead),
                ] {
                    lines.append(Float(point.x))
                    lines.append(Float(point.y))
                    lines.append(Float(point.z))
                }
            }
        }
        return lines
    }

    private static func meshArray(_ mesh: MeshData) -> GlVertexArray {
        GlVertexArray(
            data: mesh.vertices,
            layout: [(GlProgram.position, 3), (GlProgram.normal, 3)],
            mode: GLenum(GL_TRIANGLES)
        )
    }
}

/// PartPlate::calc_height_limit() of the plate's contour [shape]: lines from a
/// little over the plate up to the extruder's rod at every corner, and the
/// contour at the rod's height (m_height_limit_common and m_height_limit_bottom,
/// drawn in one colour); the contour at the lid's height, and lines from the
/// rod up to the lid at every corner (m_height_limit_top). x, y and z of both
/// ends of every line.
func heightLimitLines(_ shape: [Point2], _ clearance: ExtruderClearance) -> ([Float], [Float]) {
    let firstZ = 0.02
    var lower: [Float] = []
    var upper: [Float] = []
    func line(_ lines: inout [Float], _ a: Point2, _ az: Double, _ b: Point2, _ bz: Double) {
        lines += [a.x, a.y, az, b.x, b.y, bz].map { Float($0) }
    }
    for point in shape { line(&lower, point, firstZ, point, clearance.heightToRod) }
    for i in shape.indices { line(&lower, shape[i], clearance.heightToRod, shape[(i + 1) % shape.count], clearance.heightToRod) }
    for i in shape.indices { line(&upper, shape[i], clearance.heightToLid, shape[(i + 1) % shape.count], clearance.heightToLid) }
    for point in shape { line(&upper, point, clearance.heightToRod, point, clearance.heightToLid) }
    return (lower, upper)
}

/// view_normal_matrix: the view's rotation times the inverse transpose of the model's linear part.
func normalMatrix(_ view: Affine3, _ world: Affine3) -> [Float] {
    let inverse = world.inverse()
    let linear = view.linearToFloatArray()
    var result = [Float](repeating: 0, count: 9)
    // (inverse)^T at column c, row r is inverse[c, r].
    for column in 0..<3 {
        for row in 0..<3 {
            var sum = 0.0
            for k in 0..<3 { sum += Double(linear[k * 3 + row]) * inverse[column, k] }
            result[column * 3 + row] = Float(sum)
        }
    }
    return result
}

/// GLVolumeCollection::PrintVolume: the shader's print_volume, BuildVolume_Type
/// with its xy_data (a rectangle's corners, or a circle's centre and radius)
/// and z_data (the heights).
struct PrintVolume: Hashable, Sendable {
    var type: Int
    var xyData: [Float]
    var zData: [Float]

    init(type: Int, xyData: [Float], zData: [Float]) {
        self.type = type
        self.xyData = xyData
        self.zData = zData
    }

    /// The plate's mask of _render_cast_shadows_on_plate(), GL_TRIANGLES corners; null for no mask.
    func maskTriangles() -> [Float]? {
        switch type {
        case 0:
            // The bounding volume without the epsilon the shader adds.
            let x0 = xyData[0] + Self.epsilon
            let y0 = xyData[1] + Self.epsilon
            let x1 = xyData[2] - Self.epsilon
            let y1 = xyData[3] - Self.epsilon
            return [x0, y0, 0, x1, y0, 0, x1, y1, 0, x0, y0, 0, x1, y1, 0, x0, y1, 0]
        case 1:
            let cx = xyData[0]
            let cy = xyData[1]
            let r = xyData[2] - Self.epsilon
            var out = [Float](repeating: 0, count: Self.segments * 9)
            for i in 0..<Self.segments {
                let a1 = 2.0 * Double.pi * Double(i) / Double(Self.segments)
                let a2 = 2.0 * Double.pi * Double((i + 1) % Self.segments) / Double(Self.segments)
                let base = i * 9
                out[base] = cx
                out[base + 1] = cy
                out[base + 3] = cx + r * Float(cos(a1))
                out[base + 4] = cy + r * Float(sin(a1))
                out[base + 6] = cx + r * Float(cos(a2))
                out[base + 7] = cy + r * Float(sin(a2))
            }
            return out
        default:
            return nil
        }
    }

    private static let segments = 64
    private static let epsilon: Float = 1e-4
}
