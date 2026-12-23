// Port of :render:scene PlateRenderer.kt of the Android version.

import CoreGraphics
import CoreModel
import Foundation
import OpenGLES
import Synchronization

/// The rotation that turns [from] onto [to], as Bed3D::render_gravity_arrow()
/// builds it (rotation axis = cross(from, to), angle = acos(dot(from, to))).
private func rotationBetween(_ from: Vec3, _ to: Vec3) -> Quaternion {
    let target = to.normalized()
    let dot = from.dot(target)
    // Nearly opposite -- rotate 180 degrees around X
    if dot < -0.9999 { return Quaternion.angleAxis(Double.pi, Vec3.unitX) }
    if dot < 0.9999 { return Quaternion.angleAxis(acos(min(max(dot, -1.0), 1.0)), from.cross(target).normalized()) }
    return Quaternion(w: 1.0, x: 0.0, y: 0.0, z: 0.0)
}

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
    /// GLCanvas3D::_is_realistic_view_enabled(): the realistic view, which casts
    /// the shadows of [shadows] and lights the scene by their light, and in
    /// which a translucent filament catches a highlight (translucent_gloss).
    let realistic: Bool
    /// The realistic view with "Phong shading" (opengl_realistic_mode and opengl_realistic_phong): the volumes take the phong shader.
    let phong: Bool
    /// "Shadows" (opengl_realistic_shadows, GLCanvas3D::_shadow_mode()), which the realistic view alone applies.
    let shadows: ShadowMode
    /// The sequential printing's clearances while the plate's validation fails (GLCanvas3D::_render_sequential_clearance()).
    let clearance: SceneClearance?
    /// The height range the object list edits (Selection::render_sidebar_layers_hints()).
    let layerRangeHint: LayerRangeHint?
    /// The realistic view with "SSAO ambient occlusion" (GLCanvas3D::_is_ssao_enabled()): the frame goes through the SSAO pass.
    let ssao: Bool
    /// opengl_phong_ssao as it is, whatever the view: the objects' shaders' enable_ssao.
    let ssaoSetting: Bool
    /// The realistic view with "Glossy toolpaths" (opengl_realistic_gloss): GCodeViewer::set_gloss().
    let gloss: Bool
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
    /// GLCanvas3D::_is_xray_view_active(): the canvas menu's "X-Ray" draws the
    /// volumes see-through in one pass instead of shaded, outside the preview
    /// and while neither a painting tool nor the variable layer height draws them.
    let xray: Bool
    /// CenterOfMass::render(): the center of mass markers, in the order they are drawn; none while they hide.
    let centerOfMass: [SceneMassMarker]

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
        realistic: Bool = false,
        phong: Bool = false,
        shadows: ShadowMode = .off,
        clearance: SceneClearance? = nil,
        layerRangeHint: LayerRangeHint? = nil,
        ssao: Bool = false,
        ssaoSetting: Bool = false,
        gloss: Bool = false,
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
        calibrationLogo: Bool = false,
        xray: Bool = false,
        centerOfMass: [SceneMassMarker] = []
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
        self.realistic = realistic
        self.phong = phong
        self.shadows = shadows
        self.clearance = clearance
        self.layerRangeHint = layerRangeHint
        self.ssao = ssao
        self.ssaoSetting = ssaoSetting
        self.gloss = gloss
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
        self.xray = xray
        self.centerOfMass = centerOfMass
    }
}

/// A center of mass marker as CenterOfMass::render() draws it: a sphere at
/// [center] of [radius] in the world, as large on the screen whatever the
/// zoom, in the colours of its [kind], [alpha] opaque.
final class SceneMassMarker: @unchecked Sendable {
    let center: Vec3
    let kind: CenterOfMassKind
    let radius: Double
    let alpha: Float

    init(center: Vec3, kind: CenterOfMassKind, radius: Double, alpha: Float = 1) {
        self.center = center
        self.kind = kind
        self.radius = radius
        self.alpha = alpha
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
    /// The IDEX/IQEX mode every plate prints in (PartPlate::get_effective_imex_mode()), whose zones it shows.
    let imexModes: [String]

    init(origins: [Vec3], current: Int, names: [String] = [], imexModes: [String] = []) {
        self.origins = origins
        self.current = current
        self.names = names
        self.imexModes = imexModes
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
    private var pendingImexMarkers: ImexMarkers?
    private var pendingMarkerAxis: Vec3?
    private var markerChanged = false
    private var gpuMarker: (MeshData, GlVertexArray)?
    private var markerPosition: Vec3?
    /// Marker::m_nozzle_axis: the nozzle's direction, tilted in a belt print's designed view; null for straight down.
    private var markerAxis: Vec3?
    /// GCodeViewer::m_imex_secondary_markers and the toolhead boxes: the carriages of the current plate's mode.
    private var imexMarkers: ImexMarkers?

    /// PartPlate::get_imex_ghost_volumes() of the current plate; null for none.
    // @Volatile
    private let imexGhosts = Mutex<SceneImexGhosts?>(nil)

    /// The plates' collision volume previews beside their geometry; null for none.
    // @Volatile
    private let exclusion = Mutex<PlateExclusion?>(nil)
    /// PartPlate::m_exclusion_volume_intersection_triangles of every plate on the GPU, with the triangles they were made of.
    private var intersectionArray: ([Vector3], GlVertexArray)?
    /// Selection::m_box of every bracket drawn in the last frame, by its box and auto drop.
    private var bracketArrays: [BracketKey: GlVertexArray] = [:]
    private var grabberCone: GlVertexArray?
    private var grabberCube: GlVertexArray?
    private var grabberSphere: GlVertexArray?
    /// CenterOfMass::m_octants: the marker's two sets of alternating octants.
    private var massOctants: [GlVertexArray]?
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
    /// GLCanvas3D::m_shadow_map_texture_id, m_shadow_map_fbo and m_shadow_map_size: the realistic view's depth shadow map.
    private var shadowMapTexture: GLuint = 0
    private var shadowMapFramebuffer: GLuint = 0
    private var shadowMapSize = 0
    /// m_shadow_map_valid: the map holds this frame's casters.
    private var shadowMapValid = false
    /// m_shadow_map_key: the casters and the light's frustum a static light's map was drawn for, 0 for none.
    private var shadowMapKey: Int64 = 0
    /// m_shadow_light_vp: the light's projection times its view, column-major.
    private var shadowLightVp = PlateRenderer.identity
    /// m_shadow_plate_bounds: the plate area a shadow can reach, min x, min y, max x, max y.
    private var shadowPlateBounds: [Float] = [0, 0, 0, 0]
    /// LayersEditing::m_layers_texture and m_z_texture_id, with what it was generated from.
    private var layerTexture: LayerHeightTexture?
    private var layerTextureId: GLuint = 0
    private var layerTextureOf: LayerEditingView?
    /// LayersEditing::m_profile.background: the bar's quad, with where it stands.
    private var layerBar: ([Float], GlVertexArray)?
    /// GLVolume::m_sinking_contours of the volumes by copy and mesh.
    private var sinkingContours: [VolumeKey: SinkingContour] = [:]
    /// GLGizmoTextureDisplacement's views of the part it textures, its selected islands and its seams.
    private let textureViews: TextureViewRenderer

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
        textureViews = TextureViewRenderer(assets)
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

    func setToolMarker(_ mesh: MeshData?, _ position: Vec3?, _ imex: ImexMarkers? = nil, _ axis: Vec3? = nil) {
        lock.withLock {
            pendingMarkerMesh = mesh
            pendingMarkerPosition = position
            pendingImexMarkers = imex
            pendingMarkerAxis = axis
            markerChanged = true
        }
    }

    func setImexGhosts(_ ghosts: SceneImexGhosts?) {
        imexGhosts.withLock { $0 = ghosts }
    }

    func setExclusion(_ exclusion: PlateExclusion?) {
        self.exclusion.withLock { $0 = exclusion }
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

    /// The texture tool's view of the part it textures, and the view's file as it was read.
    func setTextureView(_ view: TextureView?, _ loaded: LoadedTextureView?) {
        textureViews.view = view
        textureViews.loaded = loaded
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
        massOctants = nil
        gizmoMeshes.removeAll()
        labelTextures.removeAll()
        offscreen = nil
        outlineDepth = nil
        screenQuadArray = nil
        shadowMask = nil
        shadowMapTexture = 0
        shadowMapFramebuffer = 0
        shadowMapSize = 0
        shadowMapValid = false
        shadowMapKey = 0
        clearanceArrays = nil
        intersectionArray = nil
        layerTextureId = 0
        layerTextureOf = nil
        layerBar = nil
        sinkingContours.removeAll()
        textureViews.onContextCreated()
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
        if target == nil {
            renderTranslucent(programs, frame)
            renderCenterOfMass(programs.gouraudLight, frame)
        }
        if let target {
            // GLCanvas3D::render(): the SSAO pass, then the FXAA pass.
            if frame.ssao {
                target.resolve(depth: true)
                target.bind()
                renderSsao(programs, frame, target)
            }
            renderTranslucent(programs, frame)
            // After the occlusion pass, which would shade it as the surface behind it.
            renderCenterOfMass(programs.gouraudLight, frame)
            target.resolve()
            if fxaa { renderFxaa(programs.fxaa, target) } else { renderFrame(programs.flatTexture, target) }
        }
        // GLCanvas3D::_render_overlays(): the variable layer height's bar.
        if let layerEditing = frame.layerEditing { renderLayerBar(programs.variableLayerHeight, layerEditing) }
        measureFps()
    }

    /// GLCanvas3D::_render_gcode_translucent(), after the SSAO pass: what the
    /// layer left see-through, then the tool marker, which renderScene() leaves
    /// for after it, as its depth would hide what is behind it
    /// (GCodeViewer::render_translucent_toolpaths()), with the shadow map
    /// bound as for the opaque toolpaths.
    private func renderTranslucent(_ programs: Programs, _ frame: SceneFrame) {
        guard let layer, layer.hasTranslucent() else { return }
        _ = bindShadowMap(true)
        layer.drawTranslucent(frame.view.toFloatArray(), frame.projection)
        renderToolMarker(programs.gouraudLight, frame)
        _ = bindShadowMap(false)
    }

    /// GLCanvas3D::CenterOfMass::render(): every marker a sphere of alternating
    /// octants in its kind's two colours, seen through the object it lies in;
    /// culling keeps the sphere's far half behind its near one.
    private func renderCenterOfMass(_ light: GlProgram, _ frame: SceneFrame) {
        if frame.centerOfMass.isEmpty { return }
        let octants = massOctants ?? CenterOfMass.octants().map(PlateRenderer.meshArray)
        massOctants = octants
        glDisable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        light.use()
        light.setMatrix4("projection_matrix", frame.projection)
        light.setMatrix3("view_normal_matrix", frame.view.linearToFloatArray())
        light.setFloat("emission_factor", CenterOfMass.emission)
        // The preview's faded markers of the finished print blend over what is behind them.
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        for marker in frame.centerOfMass {
            let world = Affine3.assemble(marker.center, Vec3.zero, Vec3(x: marker.radius, y: marker.radius, z: marker.radius))
            light.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
            for (index, octant) in octants.enumerated() {
                let color = CenterOfMass.colors[marker.kind.ordinal][index]
                light.setVec4("uniform_color", color.red, color.green, color.blue, marker.alpha)
                octant.draw()
            }
        }
        light.setFloat("emission_factor", 0)
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_CULL_FACE))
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
    /// are, and the frame drawn again through the ssao shader, which finds the
    /// surfaces' normals from the depth.
    private func renderSsao(_ programs: Programs, _ frame: SceneFrame, _ target: GlOffscreenFrame) {
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_BLEND))

        let program = programs.ssao
        program.use()
        program.setMatrix4("view_model_matrix", PlateRenderer.identity)
        program.setMatrix4("projection_matrix", PlateRenderer.identity)
        program.setInt("color_texture", 0)
        program.setInt("depth_texture", 1)
        program.setVec2("inv_tex_size", 1 / Float(target.width), 1 / Float(target.height))
        program.setFloat("z_far", frame.farZ)
        // The shader reconstructs the surface normal from the depth buffer, there being no normal
        // target to read: it unprojects a pixel back into view space, then measures the result
        // against world +Z expressed in view space to tell a top surface from a wall.
        if let inverse = Matrix4.inverse(frame.projection.map { Double($0) }) {
            program.setMatrix4("inv_projection_matrix", inverse.map { Float($0) })
        }
        let upView = Vec3(x: frame.view[0, 2], y: frame.view[1, 2], z: frame.view[2, 2]).normalized()
        program.setVec3("up_view", Float(upView.x), Float(upView.y), Float(upView.z))
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), target.texture)
        glActiveTexture(GLenum(GL_TEXTURE1))
        glBindTexture(GLenum(GL_TEXTURE_2D), target.depthTexture)
        screenQuad().draw()
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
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

    /// _render_shadows()' mask of the plate (m_plate_shadow_mask, made again
    /// for another build volume as m_plate_shadow_mask_key tells): the current
    /// plate's build volume at z = 0, its rectangle, or its circle as a fan of
    /// 64 triangles; no mask, and so no shadow on the plate, for another shape.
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
        // GLCanvas3D::_render_scene(): the shadow map is invalidated each frame; the 3D view and
        // the preview rebuild it, so the assembly view never samples a stale map.
        shadowMapValid = false
        // The toolpaths the shadow pass casts are those the layer then draws.
        layer?.prepare(frame.view.toFloatArray(), frame.projection)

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
            renderGravityArrow(programs.flat, bed, frame)
            // PartPlateList::render()
            for (index, origin) in plates.origins.enumerated() {
                renderPlate(
                    programs, bed, frame, bottom, origin, index,
                    selected: index == plates.current,
                    name: plates.names.getOrNull(index),
                    imexMode: plates.imexModes.getOrNull(index)
                )
            }
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        // GLCanvas3D::_render_scene(): the shadows after the plates, in the 3D view and the preview alone.
        if !frame.assembly { renderShadows(programs, frame) }
        // GLCanvas3D::_render() for the preview: the G-code after the bed,
        // GCodeViewer::render() drawing its shells before the toolpaths.
        renderShells(programs.gouraudLight, frame)
        renderGcode(frame)
        // GCodeViewer::render(): the marker writes depth, which would hide the translucent toolpaths behind it.
        if layer?.hasTranslucent() != true { renderToolMarker(programs.gouraudLight, frame) }
        // GLCanvas3D::_render_objects(): "phong" in the realistic view with Phong shading, "gouraud" otherwise.
        renderObjects(frame.phong ? programs.phong : programs.gouraud, frame)
        if let section = frame.section {
            // render_painter_assemble_view() and ObjectClipper::render_cut(): the cut in dark grey, in the scene's depth.
            glEnable(GLenum(GL_DEPTH_TEST))
            programs.flat.use()
            programs.flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
            programs.flat.setMatrix4("projection_matrix", frame.projection)
            drawFace(programs.flat, GizmoFace(section, assemblySectionColor))
            glDisable(GLenum(GL_DEPTH_TEST))
        }
        // GLGizmoTextureDisplacement::render_painter_gizmo(): the shaded view or the checker, the islands
        // selected in the UV editor, then the wireframe, then the seams.
        textureViews.renderSurface(frame, objects, programs.flat)
        renderWireframes(programs.flat, frame)
        textureViews.renderSeams(frame, objects, programs.flat, lineWidth)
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
            imexMarkers = pendingImexMarkers
            markerAxis = pendingMarkerAxis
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
                    data: triangleEdges(sceneObject.mesh),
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

    /// GCodeViewer::render_markers(): the hotend (SequentialView::Marker::render())
    /// in white at half alpha with gouraud_light, blended, turned upside down and
    /// lifted by its height and m_model_z_offset over the current vertex. While
    /// the current plate prints in a parallel IDEX/IQEX mode the hotend is the
    /// primary carriage's, a marker of each secondary carriage stands where the
    /// plan puts it, each in its carriage's colour, and the toolhead boxes
    /// follow them.
    private func renderToolMarker(_ light: GlProgram, _ frame: SceneFrame) {
        guard let marker = gpuMarker else { return }
        let (mesh, array) = marker
        guard let position = markerPosition else { return }
        let imex = imexMarkers.flatMap { $0.plan.carriages.isEmpty ? nil : $0 }
        // The carriage positions: the primary at the current vertex, the secondaries from it.
        let origin = plates.withLock { $0 }.currentOrigin
        let carriages = [position] + (imex?.plan.carriages ?? []).map { $0.positionFrom(position, origin) }
        let height = mesh.bounds.max.z - mesh.bounds.min.z
        glEnable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        light.use()
        light.setFloat("emission_factor", 0)
        light.setMatrix4("projection_matrix", frame.projection)
        // ORCA Tilt the model around the nozzle tip: the nozzle axis of a belt print's designed view.
        let tilt = markerAxis.map { axis in rotationBetween(Vec3.unitZ, axis) }
        for (index, at) in carriages.enumerated() {
            // Marker::default_color() when no parallel mode is active.
            let color = imex?.colors.getOrNull(index) ?? ColorRgba(red: 1, green: 1, blue: 1, alpha: markerAlpha)
            let world: Affine3
            if let tilt {
                world = Affine3.fromPositionOrientation(at, tilt) * Affine3.assemble(
                    Vec3(x: 0.0, y: 0.0, z: markerZOffset + height),
                    Vec3(x: Double.pi, y: 0.0, z: 0.0),
                    Vec3(x: 1.0, y: 1.0, z: 1.0)
                )
            } else {
                world = Affine3.assemble(
                    Vec3(x: at.x, y: at.y, z: at.z + markerZOffset + height),
                    Vec3(x: Double.pi, y: 0.0, z: 0.0),
                    Vec3(x: 1.0, y: 1.0, z: 1.0)
                )
            }
            light.setVec4("uniform_color", color.red, color.green, color.blue, color.alpha)
            light.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
            light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, world))
            array.draw()
        }
        glDisable(GLenum(GL_CULL_FACE))
        // The toolhead footprint boxes, imex_nozzle_clearance_x by imex_nozzle_clearance_y and as
        // tall as the larger of the two, from the nozzle tip up, each moved by its box offsets so
        // the nozzle lands at the edge its carriage could collide from; hidden while "Show IDEX/IQEX
        // Toolhead" is off.
        if let imex, imex.toolheadBoxes && imex.plan.boxWidthX > 0.0 && imex.plan.boxWidthY > 0.0 {
            let plan = imex.plan
            let boxHeight = max(plan.boxWidthX, plan.boxWidthY)
            let cube = grabberCube ?? PlateRenderer.meshArray(GrabberMeshes.cube)
            grabberCube = cube
            let offsets = [(plan.primaryBoxOffsetX, plan.primaryBoxOffsetY)] + plan.carriages.map { ($0.boxOffsetX, $0.boxOffsetY) }
            for (index, at) in carriages.enumerated() {
                let (offsetX, offsetY) = offsets[index]
                guard let color = imex.colors.getOrNull(index) else { continue }
                // its_make_cube(wx, wy, h) stands from its origin; the grabber's cube is centred on it.
                let world = Affine3().translated(Vec3(x: at.x + offsetX, y: at.y + offsetY, z: at.z)) * Affine3.assemble(
                    Vec3(x: plan.boxWidthX / 2.0, y: plan.boxWidthY / 2.0, z: boxHeight / 2.0),
                    Vec3.zero,
                    Vec3(x: plan.boxWidthX, y: plan.boxWidthY, z: boxHeight)
                )
                light.setVec4("uniform_color", color.red, color.green, color.blue, color.alpha)
                light.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
                light.setMatrix3("view_normal_matrix", normalMatrix(frame.view, world))
                cube.draw()
            }
        }
        glDisable(GLenum(GL_BLEND))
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
        _ programs: Programs,
        _ bed: GpuBed,
        _ frame: SceneFrame,
        _ bottom: Bool,
        _ origin: Vec3,
        _ index: Int,
        selected: Bool,
        name: String?,
        imexMode: String? = nil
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
            if let imexMode { renderImexZones(flat, bed, imexMode) }
            renderExclusionVolumePreviews(flat, bed, index, selected)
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

    /// Bed3D::render_gravity_arrow(): on a plate the printer tilts, a plain yellow
    /// line from the axes' origin along the tilted "up" — the way the layers lean,
    /// i.e. the gantry — drawn like the bed axes and shorter than them.
    private func renderGravityArrow(_ program: GlProgram, _ bed: GpuBed, _ frame: SceneFrame) {
        guard let up = bed.scene.gravityUp else { return }
        guard let arrow = bed.gravityArrow else { return }
        // The cylinder model points along +Z: the rotation that aligns it with up.
        let rotation = rotationBetween(Vec3.unitZ, up)
        let world = Affine3.fromPositionOrientation(Vec3(x: 0.0, y: 0.0, z: Double(groundZ)), rotation)
        glEnable(GLenum(GL_DEPTH_TEST))
        program.use()
        program.setMatrix4("projection_matrix", frame.projection)
        program.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
        let color = PlateRenderer.gravityArrowColor
        program.setVec4("uniform_color", color[0], color[1], color[2], color[3])
        arrow.draw()
    }

    /// GLCanvas3D::_render_shadows(): in the realistic view with shadows, the
    /// depth of the shadow casters as the light sees them, into a map fitted
    /// to them and to their shadow on the plate, which the objects and the
    /// toolpaths sample for their own shadows; then the current plate drawn as
    /// a receiver of the same map, darkened where the light is occluded. The
    /// casters are the printable model parts but the wipe tower or, on the
    /// Preview page once sliced, the toolpaths. A static light keeps the map
    /// until its frustum or the casters change.
    private func renderShadows(_ programs: Programs, _ frame: SceneFrame) {
        if !frame.realistic { return }
        let mode = frame.shadows
        if mode == .off { return }

        // The preview canvas holds no volumes of its own for FFF. Once slicing has run its printed
        // geometry is the G-code toolpaths, which both cast into the map here and sample it back in
        // _render_gcode; before slicing there are only shells, and nothing casts at all. View3D
        // uses the volumes. The shells are deliberately never casters: they are a translucent ghost
        // of the whole object, so they would drop the solid shadow of a print that has not been
        // sliced, and at any layer below the last, one that is not there yet.
        let toolpaths = layer?.shadowCasters()
        if toolpaths == nil && objects.isEmpty { return }
        let casters = toolpaths == nil ? objects.filter(castsShadow) : []

        // Orbit: the light used for shading, fixed to the camera. Static: a world light, also used for shading.
        let dirToLight: Vec3
        if mode == .static {
            dirToLight = PlateRenderer.staticLightDir
        } else {
            let light = PlateRenderer.lightDirEye
            dirToLight = (frame.view.linearRow(0) * light.x + frame.view.linearRow(1) * light.y + frame.view.linearRow(2) * light.z).normalized()
        }

        // Bounding box of the printable objects (the shadow casters).
        var objBox: Box3?
        if let toolpaths {
            // Merged corner by corner: BoundingBoxf3(min, max) marks itself undefined at zero
            // Z extent, which a single layer print gives, and the check below would then drop
            // every shadow in the frame.
            let paths = toolpaths.pathsBounds
            if paths.min.x <= paths.max.x && paths.min.y <= paths.max.y && paths.min.z <= paths.max.z {
                objBox = Box3(min: Vec3(x: paths.min.x, y: paths.min.y, z: paths.min.z), max: Vec3(x: paths.max.x, y: paths.max.y, z: paths.max.z))
            }
            // Only the enabled layers are drawn, so fitting the map to the whole print wastes
            // its depth range and makes contact shadows shift as the slider moves. The z = 0
            // shadow is enclosed separately below, so the plate shadow is unaffected. A belt
            // print's layers are tilted and its layer Zs are print Zs, which bound none of its
            // toolpaths in either view, so it keeps the whole print.
            let layerZs = toolpaths.layerZs
            if !layerZs.isEmpty && !toolpaths.beltView, let fitted = objBox {
                let top = min(toolpaths.layersRange.getOrNull(1) ?? layerZs.count - 1, layerZs.count - 1)
                let bottom = min(toolpaths.layersRange.getOrNull(0) ?? 0, top)
                // Layer Z drops back down for each object in a by object print, so take the highest enabled layer.
                let maxZ = Double(layerZs[bottom...top].max() ?? 0)
                objBox = Box3(
                    min: fitted.min,
                    max: Vec3(x: fitted.max.x, y: fitted.max.y, z: max(fitted.min.z, min(fitted.max.z, maxZ)))
                )
            }
        } else {
            for volume in casters { objBox = objBox?.merge(volume.bounds) ?? volume.bounds }
        }
        guard let box = objBox else { return } // no objects to cast shadows

        // Orthographic light-space basis (z points toward the light).
        let up = abs(dirToLight.z) > 0.99 ? Vec3.unitY : Vec3.unitZ
        let zAxis = dirToLight
        let xAxis = up.cross(zAxis).normalized()
        let yAxis = zAxis.cross(xAxis).normalized()

        // Fit the frustum to the object AABB *and* the object's shadow projected onto the plate
        // (clamped to the plate footprint). This keeps the map tight/high-res for short shadows
        // while still covering long shadows at grazing light angles, which previously fell outside
        // the map and were clipped.
        let rayDir = -dirToLight // direction the shadow travels
        let plateBox = currentPlateBox() ?? box

        let largest = Double.greatestFiniteMagnitude
        var lmin = Vec3(x: largest, y: largest, z: largest)
        var lmax = Vec3(x: -largest, y: -largest, z: -largest)
        func enclose(_ p: Vec3) {
            let lp = Vec3(x: xAxis.dot(p), y: yAxis.dot(p), z: zAxis.dot(p))
            lmin = Vec3(x: min(lmin.x, lp.x), y: min(lmin.y, lp.y), z: min(lmin.z, lp.z))
            lmax = Vec3(x: max(lmax.x, lp.x), y: max(lmax.y, lp.y), z: max(lmax.z, lp.z))
        }
        // The plate area a shadow can reach: the casters' footprint and where their corners land on z = 0.
        var reachMinX = largest
        var reachMinY = largest
        var reachMaxX = -largest
        var reachMaxY = -largest
        func reach(_ p: Vec3) {
            reachMinX = min(reachMinX, p.x)
            reachMinY = min(reachMinY, p.y)
            reachMaxX = max(reachMaxX, p.x)
            reachMaxY = max(reachMaxY, p.y)
        }
        for i in 0..<8 {
            let corner = Vec3(
                x: i & 1 != 0 ? box.max.x : box.min.x,
                y: i & 2 != 0 ? box.max.y : box.min.y,
                z: i & 4 != 0 ? box.max.z : box.min.z
            )
            enclose(corner)
            reach(corner)
            // Where this corner's shadow lands on z = 0, clamped to the plate so a grazing angle
            // (t -> infinity) stays bounded.
            if rayDir.z < -1e-6 {
                let t = -corner.z / rayDir.z
                let s = corner + rayDir * t
                let landed = Vec3(
                    x: min(max(s.x, plateBox.min.x), plateBox.max.x),
                    y: min(max(s.y, plateBox.min.y), plateBox.max.y),
                    z: 0.0
                )
                enclose(landed)
                reach(landed)
            }
        }

        // Light "camera" placed just past the nearest enclosed point, looking toward the scene.
        let range = lmax.z - lmin.z
        let margin = max(1.0, 0.05 * range)
        let cx = 0.5 * (lmin.x + lmax.x)
        let cy = 0.5 * (lmin.y + lmax.y)
        let eye = xAxis * cx + yAxis * cy + zAxis * (lmax.z + margin)

        let lightView = Affine3.fromRows(
            [xAxis.x, xAxis.y, xAxis.z, -xAxis.dot(eye)],
            [yAxis.x, yAxis.y, yAxis.z, -yAxis.dot(eye)],
            [zAxis.x, zAxis.y, zAxis.z, -zAxis.dot(eye)]
        )

        // Ortho fit to the light-space extent (symmetric in X/Y around cx,cy; +2% edge padding).
        let halfX = max(0.5 * (lmax.x - lmin.x), 1.0) * 1.02
        let halfY = max(0.5 * (lmax.y - lmin.y), 1.0) * 1.02
        let nearZ = margin * 0.5
        let farZ = range + margin * 1.5
        let lightProjection = Affine3.fromRows(
            [1.0 / halfX, 0.0, 0.0, 0.0],
            [0.0, 1.0 / halfY, 0.0, 0.0],
            [0.0, 0.0, -2.0 / (farZ - nearZ), -(farZ + nearZ) / (farZ - nearZ)]
        )

        let lightVp = lightProjection * lightView
        shadowLightVp = lightVp.toFloatArray()

        // Create / resize the depth texture and FBO
        let size = PlateRenderer.shadowMapTexels

        // Padded by the filter's 2 texel reach, stretched where the light grazes the plate.
        let reachMargin = 3.0 * 2.0 * max(halfX, halfY) / Double(size) / max(0.1, abs(dirToLight.z))
        shadowPlateBounds[0] = Float(reachMinX - reachMargin)
        shadowPlateBounds[1] = Float(reachMinY - reachMargin)
        shadowPlateBounds[2] = Float(reachMaxX + reachMargin)
        shadowPlateBounds[3] = Float(reachMaxY + reachMargin)
        if shadowMapTexture == 0 {
            glGenTextures(1, &shadowMapTexture)
            glBindTexture(GLenum(GL_TEXTURE_2D), shadowMapTexture)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_NEAREST)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_NEAREST)
            // OpenGL ES 3.0 has no GL_CLAMP_TO_BORDER with its border of 1: the map's edge, which
            // the padding above keeps clear of the casters, stays at the cleared far depth instead.
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
            glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
            shadowMapSize = 0
        }
        if shadowMapSize != size {
            // Compared in the shaders, which read it through a sampler2D: no compare mode.
            glBindTexture(GLenum(GL_TEXTURE_2D), shadowMapTexture)
            glTexImage2D(
                GLenum(GL_TEXTURE_2D), 0, GL_DEPTH_COMPONENT24, GLsizei(size), GLsizei(size), 0, GLenum(GL_DEPTH_COMPONENT), GLenum(GL_UNSIGNED_INT), nil
            )
            shadowMapSize = size
        }
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        if shadowMapFramebuffer == 0 { glGenFramebuffers(1, &shadowMapFramebuffer) }

        // A static light keeps the map until its frustum or the casters change.
        var cacheKey: Int64 = 0
        if mode == .static {
            cacheKey = toolpaths?.signature ?? shadowCastersSignature(casters, frame)
            for value in lightVp.elements() { cacheKey = PlateRenderer.hashCombine(cacheKey, value) }
        }
        if cacheKey != 0 && cacheKey == shadowMapKey {
            shadowMapValid = true
        } else {
            shadowMapKey = 0
            // Save OpenGL state that we will modify: the frame may be drawn off screen (GlOffscreenFrame),
            // and iOS's surface is a framebuffer of its own.
            var previousViewport: [GLint] = [0, 0, 0, 0]
            glGetIntegerv(GLenum(GL_VIEWPORT), &previousViewport)
            var previousFramebuffer: GLint = 0
            glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &previousFramebuffer)
            var previousColorMask: [GLboolean] = [0, 0, 0, 0]
            glGetBooleanv(GLenum(GL_COLOR_WRITEMASK), &previousColorMask)
            let previousCull = glIsEnabled(GLenum(GL_CULL_FACE)) != 0
            var previousDepthFunc: GLint = 0
            glGetIntegerv(GLenum(GL_DEPTH_FUNC), &previousDepthFunc)
            var previousDepthMask: GLboolean = 0
            glGetBooleanv(GLenum(GL_DEPTH_WRITEMASK), &previousDepthMask)
            // OrcaSlicer's frame keeps the depth test on; this renderer's passes leave it off.
            let previousDepthTest = glIsEnabled(GLenum(GL_DEPTH_TEST)) != 0
            glBindFramebuffer(GLenum(GL_FRAMEBUFFER), shadowMapFramebuffer)
            glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_ATTACHMENT), GLenum(GL_TEXTURE_2D), shadowMapTexture, 0)
            // glDrawBuffer(GL_NONE), which OpenGL ES sets with glDrawBuffers().
            var noBuffer = GLenum(GL_NONE)
            glDrawBuffers(1, &noBuffer)
            glReadBuffer(GLenum(GL_NONE))

            if glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) != GLenum(GL_FRAMEBUFFER_COMPLETE) {
                glBindFramebuffer(GLenum(GL_FRAMEBUFFER), GLuint(previousFramebuffer))
                shadowMapValid = false
            } else {
                glViewport(0, 0, GLsizei(size), GLsizei(size))
                glColorMask(GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE))
                glEnable(GLenum(GL_DEPTH_TEST))
                glDepthMask(GLboolean(GL_TRUE))
                glDepthFunc(GLenum(GL_LESS))
                glClear(GLbitfield(GL_DEPTH_BUFFER_BIT))
                glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
                glPolygonOffset(4, 4)
                glDisable(GLenum(GL_CULL_FACE))

                if toolpaths != nil {
                    layer?.drawShadowCasters(lightView.toFloatArray(), lightProjection.toFloatArray(), [Float(eye.x), Float(eye.y), Float(eye.z)])
                } else {
                    // Only this branch draws through "flat_clip"; the toolpaths bring their own program.
                    let program = programs.flatClip
                    program.use()
                    program.setMatrix4("projection_matrix", lightProjection.toFloatArray())
                    // Clipped as _render_objects() clips them, so a cut away part casts no shadow.
                    program.setVec2("z_range", -PlateRenderer.unclipped, PlateRenderer.unclipped)
                    for volume in casters {
                        guard let mesh = gpuObjects[volume.key]?.1 else { continue }
                        let plane = clippingPlaneOf(frame, volume)
                        program.setVec4("clipping_plane", plane[0], plane[1], plane[2], plane[3])
                        program.setMatrix4("volume_world_matrix", volume.world.toFloatArray())
                        program.setMatrix4("view_model_matrix", (lightView * volume.world).toFloatArray())
                        mesh.draw()
                    }
                }

                // Restore state
                glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
                glColorMask(previousColorMask[0], previousColorMask[1], previousColorMask[2], previousColorMask[3])
                if previousCull { glEnable(GLenum(GL_CULL_FACE)) } else { glDisable(GLenum(GL_CULL_FACE)) }
                glDepthFunc(GLenum(previousDepthFunc))
                glDepthMask(previousDepthMask)
                if !previousDepthTest { glDisable(GLenum(GL_DEPTH_TEST)) }
                glBindFramebuffer(GLenum(GL_FRAMEBUFFER), GLuint(previousFramebuffer))
                glViewport(previousViewport[0], previousViewport[1], previousViewport[2], previousViewport[3])

                shadowMapValid = true
            }
            if shadowMapValid { shadowMapKey = cacheKey }
        }

        // Unified plate shadow: draw the build-plate footprint and darken it wherever the same
        // depth shadow map (built above) says the light is occluded. This replaces the old planar
        // stencil projection so plate, object and self shadows all come from one technique.
        if !shadowMapValid { return }
        guard let mask = plateMask() else { return }

        // Blend the shadow over the already-drawn plate. Depth test keeps it behind anything
        // already in front; depth writes are off, and a small negative polygon offset lifts it
        // just above the bed to avoid z-fighting.
        var previousDepthMask: GLboolean = 0
        glGetBooleanv(GLenum(GL_DEPTH_WRITEMASK), &previousDepthMask)
        var previousDepthFunc: GLint = 0
        glGetIntegerv(GLenum(GL_DEPTH_FUNC), &previousDepthFunc)
        let previousDepthTest = glIsEnabled(GLenum(GL_DEPTH_TEST)) != 0

        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthMask(GLboolean(GL_FALSE))
        glDepthFunc(GLenum(GL_LEQUAL))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
        glPolygonOffset(-1, -1)

        glActiveTexture(GLenum(GL_TEXTURE0 + PlateRenderer.shadowMapUnit))
        glBindTexture(GLenum(GL_TEXTURE_2D), shadowMapTexture)
        glActiveTexture(GLenum(GL_TEXTURE0))

        let program = programs.printbedShadow
        program.use()
        program.setMatrix4("view_model_matrix", frame.view.toFloatArray())
        program.setMatrix4("projection_matrix", frame.projection)
        program.setInt("shadow_map", Int(PlateRenderer.shadowMapUnit))
        program.setMatrix4("shadow_light_vp", shadowLightVp)
        program.setFloat("shadow_intensity", PlateRenderer.shadowIntensity)
        program.setFloat("shadow_map_texel", 1 / Float(shadowMapSize))
        program.setVec4("shadow_bounds", shadowPlateBounds[0], shadowPlateBounds[1], shadowPlateBounds[2], shadowPlateBounds[3])
        mask.draw()

        glActiveTexture(GLenum(GL_TEXTURE0 + PlateRenderer.shadowMapUnit))
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        glActiveTexture(GLenum(GL_TEXTURE0))

        glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
        glDisable(GLenum(GL_BLEND))
        glDepthFunc(GLenum(previousDepthFunc))
        glDepthMask(previousDepthMask)
        if !previousDepthTest { glDisable(GLenum(GL_DEPTH_TEST)) }
    }

    /// A shadow caster of _render_shadows(): a printable model part, not a modifier nor the wipe tower.
    private func castsShadow(_ volume: SceneObject) -> Bool {
        volume.printable && !volume.modifier && !volume.overlay && volume.index != wipeTowerIndex
    }

    /// The plane renderObjects() clips [volume] with: the frame's, which a
    /// painting tool's section gives its copy alone (drawVolume()), or
    /// ClippingPlane::ClipsNothing().
    private func clippingPlaneOf(_ frame: SceneFrame, _ volume: SceneObject) -> [Float] {
        frame.clippingPlane.flatMap { frame.clippedIndex == nil || frame.clippedIndex == volume.index ? $0 : nil } ?? PlateRenderer.clipsNothing
    }

    /// GLCanvas3D::_shadow_casters_signature() of the model parts: the planes
    /// they are clipped with and the Z range they are drawn in, and each
    /// caster's mesh, its box and its world matrix.
    private func shadowCastersSignature(_ casters: [SceneObject], _ frame: SceneFrame) -> Int64 {
        var hash: Int64 = 1
        let plane = frame.clippingPlane ?? PlateRenderer.clipsNothing
        for value in plane { hash = PlateRenderer.hashCombine(hash, Double(value)) }
        hash = PlateRenderer.hashCombine(hash, frame.clippedIndex.map { Int64($0) } ?? -1)
        // volumes_z_range(): the volumes are drawn in no Z range.
        for value in [-Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude] { hash = PlateRenderer.hashCombine(hash, Double(value)) }
        for volume in casters {
            // System.identityHashCode()
            hash = PlateRenderer.hashCombine(hash, Int64(Int(bitPattern: ObjectIdentifier(volume.mesh))))
            hash = PlateRenderer.hashCombine(hash, Int64(volume.mesh.cornerCount))
            let box = volume.mesh.bounds
            for value in [box.min.x, box.min.y, box.min.z, box.max.x, box.max.y, box.max.z] { hash = PlateRenderer.hashCombine(hash, value) }
            for value in volume.world.elements() { hash = PlateRenderer.hashCombine(hash, value) }
        }
        return hash
    }

    /// The current plate's build volume, bounding_volume() of the bed's BuildVolume; null without a bed.
    private func currentPlateBox() -> Box3? {
        guard let scene = gpuBed?.scene else { return nil }
        let origin = plates.withLock { $0 }.currentOrigin
        return Box3(min: scene.buildVolume.min + origin, max: scene.buildVolume.max + origin)
    }

    /// GLCanvas3D::_render_gcode(): the toolpaths receive the same depth map
    /// they were rendered into by _render_shadows, which is what gives them
    /// object-on-object and self shadows, with the tone, the light and the gloss
    /// of the view.
    private func renderGcode(_ frame: SceneFrame) {
        guard let layer else { return }
        // Intensity 0 short-circuits the lookup in the shader, so this is inert whenever the map is missing.
        if bindShadowMap(true) {
            layer.setShadowMap(Int(PlateRenderer.shadowMapUnit), shadowLightVp, PlateRenderer.shadowIntensity, 1 / Float(shadowMapSize))
        } else {
            layer.setShadowMap(Int(PlateRenderer.shadowMapUnit), PlateRenderer.identity, 0, 0)
        }
        // The lighting term leaves the print dimmer and duller than the legend colours. Saturation
        // pays back the duller half in both modes; brightness only where something takes light off
        // again - realistic view with at least one lossy pass on - else the lift would just clip.
        let lossyPasses = frame.realistic && (frame.shadows != .off || frame.ssaoSetting)
        layer.setTone(lossyPasses ? 1.1 : 1, 1.15)
        layer.setLightTopDir(staticLightDirEye(frame).map { [Float($0.x), Float($0.y), Float($0.z)] } ?? PlateRenderer.lightTopDir)
        layer.setGloss(frame.gloss)
        layer.draw(frame.view.toFloatArray(), frame.projection)
        _ = bindShadowMap(false)
    }

    /// GLCanvas3D::_bind_gcode_shadow_map(): the shadow map bound to its unit, or unbound; false while there is none.
    private func bindShadowMap(_ bind: Bool) -> Bool {
        if !shadowMapValid || shadowMapTexture == 0 || shadowMapSize == 0 { return false }
        glActiveTexture(GLenum(GL_TEXTURE0 + PlateRenderer.shadowMapUnit))
        glBindTexture(GLenum(GL_TEXTURE_2D), bind ? shadowMapTexture : 0)
        glActiveTexture(GLenum(GL_TEXTURE0))
        return true
    }

    /// GLCanvas3D::_static_light_dir_eye(): with static shadows in the realistic
    /// view, the scene is lit from their light, STATIC_LIGHT_DIR in eye space.
    private func staticLightDirEye(_ frame: SceneFrame) -> Vec3? {
        !frame.realistic || frame.shadows != .static ? nil : frame.view.transformVector(PlateRenderer.staticLightDir).normalized()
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
        // The texture tool's shaded view stands in for its part, and its views hide the paint on it.
        let shown = (layerEditing.map { editing in objects.filter { !editing.draws($0) } } ?? objects).filter { !textureViews.hides($0) }
        var forcedContours: [SceneObject] = []
        var contours: [SceneObject] = []
        for volume in shown where frame.sinkingContours && drawsSinkingContour(volume) {
            if frame.forceSinkingContours && frame.selects(volume) { forcedContours.append(volume) } else { contours.append(volume) }
        }
        if let programs { renderSinkingContours(programs.flat, frame, contours, over: false) }
        // Orca: X-Ray replaces both shaded passes with a single one; the collision volumes'
        // intersections still follow it, and the IDEX/IQEX ghosts go through its shader.
        if frame.xray {
            if let programs {
                renderXrayVolumes(programs.xray, frame, shown)
                if !frame.assembly && !frame.platesHidden { renderExclusionVolumeIntersections(programs.flat, frame) }
                if !frame.assembly { renderImexGhostsXray(programs.xray, frame) }
                renderSinkingContours(programs.flat, frame, forcedContours, over: true)
            }
            glDisable(GLenum(GL_CULL_FACE))
            glDisable(GLenum(GL_DEPTH_TEST))
            return
        }
        program.use()
        // GLCanvas3D::_render_objects(): opengl_phong_ssao as it is, which the phong shader leaves to the SSAO pass.
        program.setBoolean("enable_ssao", frame.ssaoSetting)
        // Set on every use: the program is shared, so a canvas that leaves it unset would inherit
        // the last canvas's choice (the Design tab's studio lighting is 1).
        program.setInt("lighting_model", 0)
        program.setBoolean("translucent_gloss", frame.realistic)
        // Object-on-object and self shadows: sample the depth map built in _render_shadows().
        // shadow_intensity == 0 disables the effect entirely (unchanged behavior when off / unsupported).
        let shadowed = shadowMapValid && shadowMapTexture != 0
        if shadowed {
            glActiveTexture(GLenum(GL_TEXTURE0 + PlateRenderer.shadowMapUnit))
            glBindTexture(GLenum(GL_TEXTURE_2D), shadowMapTexture)
            glActiveTexture(GLenum(GL_TEXTURE0))
            program.setInt("shadow_map", Int(PlateRenderer.shadowMapUnit))
            program.setMatrix4("shadow_light_vp", shadowLightVp)
            program.setFloat("shadow_map_texel", 1 / Float(shadowMapSize))
            program.setFloat("shadow_intensity", PlateRenderer.shadowIntensity)
        } else {
            program.setFloat("shadow_intensity", 0)
        }
        let staticLight = staticLightDirEye(frame)
        program.setBoolean("use_static_light", staticLight != nil)
        if let staticLight { program.setVec3("static_light_dir", Float(staticLight.x), Float(staticLight.y), Float(staticLight.z)) }
        program.setFloat("z_far", frame.farZ)
        program.setFloat("z_near", frame.nearZ)
        program.setMatrix4("projection_matrix", frame.projection)
        program.setVec2("z_range", -PlateRenderer.unclipped, PlateRenderer.unclipped)
        // ClippingPlane::ClipsNothing(), or the plane the cut gizmo shows its section at.
        if let clippingPlane = frame.clippingPlane {
            program.setVec4("clipping_plane", clippingPlane[0], clippingPlane[1], clippingPlane[2], clippingPlane[3])
        } else {
            program.setVec4("clipping_plane", 0, 0, 1, PlateRenderer.unclipped)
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
        // transparent ones blended over them, with the depth buffer kept. A
        // part of a translucent filament is transparent by its render colour.
        func drawnTransparent(_ sceneObject: SceneObject) -> Bool { sceneObject.transparent || VolumeColors.translucentFilament(sceneObject) }
        for sceneObject in shown.filter({ !drawnTransparent($0) }).filter({ !$0.overlay }) {
            drawVolume(program, frame, sceneObject)
        }
        if let layerEditing {
            if let programs { renderLayerVolumes(programs.variableLayerHeight, frame, layerEditing) }
            program.use()
        }
        // The painted triangles lie on the object's own surface, so they are
        // drawn with a bias that keeps them in front of it.
        let painted = shown.filter { $0.overlay && !drawnTransparent($0) }
        if !painted.isEmpty {
            glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
            glPolygonOffset(-1, -1)
            for sceneObject in painted {
                drawVolume(program, frame, sceneObject)
            }
            glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
        }
        // GLCanvas3D::_render(): the collision volumes' intersections after the opaque volumes, as the
        // bed shows (not under a painting tool), in the 3D view alone.
        if !frame.assembly && !frame.platesHidden {
            if let programs { renderExclusionVolumeIntersections(programs.flat, frame) }
            program.use()
        }
        // The farthest first: sorted by the nearest depth of their boxes in the view.
        let transparent = shown.filter(drawnTransparent).stableSorted(by: { $0.bounds.transformed(frame.view).max.z })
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
                let translucentFilament = VolumeColors.translucentFilament(sceneObject)
                program.setBoolean("translucent_filament", translucentFilament)
                glBlendFunc(GLenum(translucentFilament ? GL_ONE : GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
                drawVolume(program, frame, sceneObject)
                if sceneObject.overlay { glDisable(GLenum(GL_POLYGON_OFFSET_FILL)) }
            }
            // The program is shared, so it is left as the other users expect.
            program.setBoolean("translucent_filament", false)
            glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
            glDepthMask(GLboolean(GL_TRUE))
            glDisable(GLenum(GL_BLEND))
        }
        // The IDEX/IQEX ghosts are transparent and share the same shader and camera state: they
        // follow the main transparent pass while the shader is still bound. The assembly view's
        // canvas shows the volumes where they stand in the assembly, so none there.
        if !frame.assembly { renderImexGhosts(program, frame) }
        if shadowed {
            glActiveTexture(GLenum(GL_TEXTURE0 + PlateRenderer.shadowMapUnit))
            glBindTexture(GLenum(GL_TEXTURE_2D), 0)
            glActiveTexture(GLenum(GL_TEXTURE0))
        }
        program.setBoolean("use_static_light", false)
        if let programs { renderSinkingContours(programs.flat, frame, forcedContours, over: true) }
        glDisable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_DEPTH_TEST))
    }

    /// GLCanvas3D::_render_xray_volumes(): every volume through the "xray"
    /// shader, with the depth writes off so every surface along a view ray
    /// composites, not just the nearest one, and the back faces kept for the
    /// far wall of a hollow part. The low, near-uniform coverage the shader
    /// emits saturates towards the volume colour whatever the order, so the
    /// volumes are not sorted. The assembly view leaves out its modifiers and
    /// the wipe tower; no outline, which only the object shaders draw.
    private func renderXrayVolumes(_ xray: GlProgram, _ frame: SceneFrame, _ volumes: [SceneObject]) {
        glDepthMask(GLboolean(GL_FALSE))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glDisable(GLenum(GL_CULL_FACE))
        xray.use()
        xray.setMatrix4("projection_matrix", frame.projection)
        xray.setVec2("z_range", -PlateRenderer.unclipped, PlateRenderer.unclipped)
        if let clippingPlane = frame.clippingPlane {
            xray.setVec4("clipping_plane", clippingPlane[0], clippingPlane[1], clippingPlane[2], clippingPlane[3])
        } else {
            xray.setVec4("clipping_plane", 0, 0, 1, PlateRenderer.unclipped)
        }
        for volume in volumes {
            if frame.assembly && (volume.modifier || volume.index == wipeTowerIndex) { continue }
            drawVolume(xray, frame, volume, outline: false)
        }
        glEnable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_BLEND))
        glDepthMask(GLboolean(GL_TRUE))
    }

    /// GLCanvas3D::_render_imex_ghosts_xray(): the ghosts are no volumes of the
    /// scene, so the X-Ray pass does not reach them on its own; they go through
    /// its shader with its blend and depth state and two-sided, which makes a
    /// ghost read as one more see-through body.
    private func renderImexGhostsXray(_ xray: GlProgram, _ frame: SceneFrame) {
        xray.use()
        glDisable(GLenum(GL_CULL_FACE))
        renderImexGhosts(xray, frame, xrayPass: true)
        glEnable(GLenum(GL_CULL_FACE))
    }

    /// GLCanvas3D::_render_imex_ghosts(): the ghosts of the current plate alone,
    /// every model part of a copy on it through each secondary head's
    /// transformation, the copy's live one followed during a drag
    /// (update_imex_ghost_transforms()), in the colour update_imex_ghost_colors()
    /// stamps, blended without writing the depth; outside the build volume's
    /// check and without the slope.
    private func renderImexGhosts(_ program: GlProgram, _ frame: SceneFrame, xrayPass: Bool = false) {
        guard let ghosts = imexGhosts.withLock({ $0 }) else { return }
        if ghosts.heads.isEmpty { return }
        let volumes = objects.filter(ghosts.ghosts)
        if volumes.isEmpty { return }
        let origin = plates.withLock { $0 }.currentOrigin
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glDepthMask(GLboolean(GL_FALSE))
        program.setInt("print_volume.type", -1)
        program.setBoolean("slope.actived", false)
        for volume in volumes {
            guard let mesh = gpuObjects[volume.key]?.1 else { continue }
            for head in ghosts.heads {
                let world = head.world(origin, volume.world)
                // X-Ray derives its own coverage from the view angle and multiplies the colour's alpha into it,
                // so a ghost carrying its translucency as well would composite fainter than the body it mirrors.
                program.setVec4("uniform_color", head.color.red, head.color.green, head.color.blue, xrayPass ? 1 : head.color.alpha)
                program.setMatrix4("volume_world_matrix", world.toFloatArray())
                program.setMatrix4("view_model_matrix", (frame.view * world).toFloatArray())
                program.setMatrix3("view_normal_matrix", normalMatrix(frame.view, world))
                program.setMatrix3("slope.volume_world_normal_matrix", normalMatrix(Affine3(), world))
                // GLVolume::render(): a mirror head's ghost is a mirror image, whose faces turn.
                let leftHanded = world.isLeftHanded
                if leftHanded { glFrontFace(GLenum(GL_CW)) }
                mesh.draw()
                if leftHanded { glFrontFace(GLenum(GL_CCW)) }
            }
        }
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_BLEND))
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

    /// GLVolume::render(): one volume with the shader's uniforms for it, outlined by a shader that can ([outline]).
    private func drawVolume(_ program: GlProgram, _ frame: SceneFrame, _ sceneObject: SceneObject, outline: Bool = true) {
        guard let mesh = gpuObjects[sceneObject.key]?.1 else { return }
        // GLGizmoPainterBase::render_triangles(): the plane clips the painted copy alone.
        if let index = frame.clippedIndex {
            let plane = sceneObject.index == index ? frame.clippingPlane : nil
            if let plane {
                program.setVec4("clipping_plane", plane[0], plane[1], plane[2], plane[3])
            } else {
                program.setVec4("clipping_plane", 0, 0, 1, PlateRenderer.unclipped)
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
        if let slope {
            program.setFloat("slope.normal_z", slope)
            // iOS: Orca sets the way up here as well (build_plate_tilt_up_direction()), which
            // the shaders of 2.5.3 measure the slope along; Android does not, and nothing is
            // tinted there (docs/android-bugs.md, 39).
            let up = gpuBed?.scene.gravityUp ?? Vec3.unitZ
            program.setVec3("slope.up_direction", Float(up.x), Float(up.y), Float(up.z))
        }
        program.setVec4("uniform_color", color.red, color.green, color.blue, color.alpha)
        program.setMatrix4("volume_world_matrix", sceneObject.world.toFloatArray())
        program.setMatrix4("view_model_matrix", (frame.view * sceneObject.world).toFloatArray())
        program.setMatrix3("view_normal_matrix", normalMatrix(frame.view, sceneObject.world))
        program.setMatrix3("slope.volume_world_normal_matrix", normalMatrix(Affine3(), sceneObject.world))
        // GLVolume::render(): a mirrored volume turns its faces.
        let leftHanded = sceneObject.world.isLeftHanded
        if leftHanded { glFrontFace(GLenum(GL_CW)) }
        // GLVolumeCollection::render(): a selected volume with "Outline" on.
        let depth = outline && frame.outline && frame.selects(sceneObject) && !sceneObject.paintedByTool ? depthTarget() : nil
        if let depth { renderWithOutline(program, mesh, depth) } else { mesh.draw() }
        if leftHanded { glFrontFace(GLenum(GL_CCW)) }
    }

    /// GLVolume::render_with_outline(): the volume drawn into a depth texture
    /// alone, then drawn as usual with that texture, where the gouraud shader
    /// darkens or lightens its silhouette.
    private func renderWithOutline(_ program: GlProgram, _ mesh: GlVertexArray, _ depth: GlDepthTarget) {
        // iOS: the volume itself first, as GLVolume::render_with_outline() of 2.5.3 draws it: its
        // shaders draw the silhouette alone in the last pass. Android draws as 2.4.2 did, where that
        // pass drew the volume too, and the selected object is gone (docs/android-bugs.md, 23).
        mesh.draw()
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
        for face in layerRangePlanes(hint, box, lookingDownward: frame.lookingDownward) { drawFace(flat, face) }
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

    /// PartPlate::render_exclusion_volume_previews() of the plate at [index]:
    /// the floors of the collision volumes from the bed, lighter on the
    /// current plate, the ribbons of those above it, every owned volume's
    /// border in its extruder's colour, and the prisms up to the height of the
    /// copies they meet, or of every volume whole with "Show all collision
    /// volumes"; blended without writing the depth.
    private func renderExclusionVolumePreviews(_ flat: GlProgram, _ bed: GpuBed, _ index: Int, _ selected: Bool) {
        guard let previews = bed.exclusion else { return }
        let exclusion = self.exclusion.withLock { $0 }
        let floor = selected ? PlateRenderer.exclusionFloorColor : PlateRenderer.exclusionFloorUnselectedColor
        flat.setVec4("uniform_color", floor[0], floor[1], floor[2], floor[3])
        previews.floor.draw()
        let ribbon = PlateRenderer.exclusionRibbonColor
        flat.setVec4("uniform_color", ribbon[0], ribbon[1], ribbon[2], ribbon[3])
        previews.ribbons.draw()
        for (extruder, border) in previews.owners {
            let color = exclusion?.colors.getOrNull(extruder) ?? PlateRenderer.exclusionFallbackColors[extruder % PlateRenderer.exclusionFallbackColors.count]
            flat.setVec4("uniform_color", color.red, color.green, color.blue, color.alpha)
            border.draw()
        }
        // Automatic previews stay limited to nearby objects. The View toggle lets
        // profile authors inspect the complete configured height on an empty bed.
        let showAll = exclusion?.showAll == true
        let height = exclusion?.heights.getOrNull(index) ?? 0.0
        if !showAll && height <= PlateRenderer.exclusionEpsilon { return }
        guard let prisms = bed.exclusionPrisms(showAll ? nil : height) else { return }
        let prism = PlateRenderer.exclusionPrismColor
        flat.setVec4("uniform_color", prism[0], prism[1], prism[2], prism[3])
        prisms.draw()
    }

    /// PartPlateList::render_exclusion_volume_intersections(): the parts of the
    /// copies inside the collision volumes in red, blended over the scene's
    /// depth without writing it, pulled in front of the surfaces they lie on.
    private func renderExclusionVolumeIntersections(_ flat: GlProgram, _ frame: SceneFrame) {
        guard let triangles = exclusion.withLock({ $0?.intersections }), !triangles.isEmpty else { return }
        let array: GlVertexArray
        if let made = intersectionArray, made.0 == triangles {
            array = made.1
            // iOS: Kotlin tells the list by its identity; Swift compares two arrays in no time while they share
            // their storage, which the array made keeps being the frame's.
            intersectionArray = (triangles, array)
        } else {
            intersectionArray?.1.release()
            var values = [Float](repeating: 0, count: triangles.count * 3)
            for (at, corner) in triangles.enumerated() {
                values[at * 3] = Float(corner.x)
                values[at * 3 + 1] = Float(corner.y)
                values[at * 3 + 2] = Float(corner.z)
            }
            array = GlVertexArray(data: GlVertexArray.floatBuffer(values), layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
            intersectionArray = (triangles, array)
        }
        flat.use()
        flat.setMatrix4("view_model_matrix", frame.view.toFloatArray())
        flat.setMatrix4("projection_matrix", frame.projection)
        let culling = glIsEnabled(GLenum(GL_CULL_FACE)) != 0
        glDisable(GLenum(GL_CULL_FACE))
        glEnable(GLenum(GL_DEPTH_TEST))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glDepthMask(GLboolean(GL_FALSE))
        glEnable(GLenum(GL_POLYGON_OFFSET_FILL))
        glPolygonOffset(-1, -1)
        let color = PlateRenderer.exclusionIntersectionColor
        flat.setVec4("uniform_color", color[0], color[1], color[2], color[3])
        array.draw()
        glDisable(GLenum(GL_POLYGON_OFFSET_FILL))
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_BLEND))
        if culling { glEnable(GLenum(GL_CULL_FACE)) }
    }

    private final class Programs {
        let flat: GlProgram
        let flatClip: GlProgram
        let flatTexture: GlProgram
        let fxaa: GlProgram
        let gouraud: GlProgram
        let gouraudLight: GlProgram
        let hotbed: GlProgram
        let phong: GlProgram
        let ssao: GlProgram
        let printbed: GlProgram
        let printbedShadow: GlProgram
        let variableLayerHeight: GlProgram
        let xray: GlProgram

        init(_ assets: Bundle) throws {
            flat = try GlProgram(assets, "flat")
            flatClip = try GlProgram(assets, "flat_clip")
            flatTexture = try GlProgram(assets, "flat_texture")
            fxaa = try GlProgram(assets, "fxaa")
            gouraud = try GlProgram(assets, "gouraud")
            gouraudLight = try GlProgram(assets, "gouraud_light")
            hotbed = try GlProgram(assets, "hotbed")
            phong = try GlProgram(assets, "phong")
            ssao = try GlProgram(assets, "ssao")
            printbed = try GlProgram(assets, "printbed")
            printbedShadow = try GlProgram(assets, "printbed_shadow")
            variableLayerHeight = try GlProgram(assets, "variable_layer_height")
            xray = try GlProgram(assets, "xray")
        }
    }

    /// PartPlate::render_imex_zones() of a plate in [mode]: the copy and mirror
    /// zones, then the carriage collision strips and their margin bands, each
    /// in its theme's colour (imex_viz_theme), blended without writing the depth.
    private func renderImexZones(_ flat: GlProgram, _ bed: GpuBed, _ mode: String) {
        let zones = bed.imexZones.filter { $0.mode == mode }
        if zones.isEmpty { return }
        let theme = PlateRenderer.imexTheme(bed.scene.imexTheme)
        for (index, kind) in ImexZoneKind.allCases.enumerated() {
            let color = theme[index]
            flat.setVec4("uniform_color", color[0], color[1], color[2], color[3])
            for zone in zones where zone.kind == kind { zone.triangles.draw() }
        }
    }

    /// A zone of an IDEX/IQEX mode on the GPU.
    private final class GpuImexZone {
        let mode: String
        let kind: ImexZoneKind
        let triangles: GlVertexArray

        init(_ mode: String, _ kind: ImexZoneKind, _ triangles: GlVertexArray) {
            self.mode = mode
            self.kind = kind
            self.triangles = triangles
        }
    }

    /// The collision volume previews of a plate on the GPU (SceneExclusionVolumes).
    private final class GpuExclusion {
        let floor: GlVertexArray
        let ribbons: GlVertexArray
        let owners: [(Int, GlVertexArray)]

        init(_ floor: GlVertexArray, _ ribbons: GlVertexArray, _ owners: [(Int, GlVertexArray)]) {
            self.floor = floor
            self.ribbons = ribbons
            self.owners = owners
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

        /// Bed3D::m_gravity_arrow: smooth_cylinder(16, length / 75, length), 0.6 of the axes' length.
        let gravityArrow: GlVertexArray?

        /// The pictures of a Bambu Lab plate, each its texture, which plate types may share, and rectangle.
        private let logoTextures: [ObjectIdentifier: GlTexture]
        let logos: [GpuLogo]

        /// PartPlate's m_imex_copy_zones, m_imex_mirror_zones, m_imex_collision_overlay and m_imex_margin_overlay of every mode.
        let imexZones: [GpuImexZone]

        /// PartPlate's collision volume floors, ribbons and nozzle borders.
        let exclusion: GpuExclusion?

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
            gravityArrow = scene.gravityUp.map { _ in
                let length = Float(0.6 * scene.axisLength)
                return GlVertexArray(
                    data: GlVertexArray.floatBuffer(smoothCylinder(PlateRenderer.axisResolution, length / 75, length)),
                    layout: [(GlProgram.position, 3)],
                    mode: GLenum(GL_TRIANGLES)
                )
            }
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
            imexZones = scene.imexZones.map { zone in
                GpuImexZone(zone.mode, zone.kind, GlVertexArray(data: zone.triangles, layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES)))
            }
            exclusion = scene.exclusionVolumes.map { volumes in
                let array = { (triangles: [Float]) in GlVertexArray(data: triangles, layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES)) }
                return GpuExclusion(array(volumes.floor), array(volumes.ribbons), volumes.owners.map { ($0.first, array($0.second)) })
            }
        }

        /// PartPlate::m_active_exclusion_volume_prisms, by the height they rise to (null for their full height), the oldest first.
        private var prismArrays: [(height: Double?, prisms: GlVertexArray?)] = []

        func exclusionPrisms(_ height: Double?) -> GlVertexArray? {
            guard let volumes = scene.exclusionVolumes?.volumes else { return nil }
            if let made = prismArrays.first(where: { $0.height == height }) { return made.prisms }
            // A few plates' heights at a time: the oldest go first.
            while prismArrays.count >= PlateRenderer.maxPrismArrays { prismArrays.removeFirst().prisms?.release() }
            let triangles = ExclusionPrisms.triangles(volumes, height)
            let prisms = triangles.isEmpty
                ? nil
                : GlVertexArray(data: GlVertexArray.floatBuffer(triangles), layout: [(GlProgram.position, 3)], mode: GLenum(GL_TRIANGLES))
            prismArrays.append((height, prisms))
            return prisms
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
            gravityArrow?.release()
            logoTextures.values.forEach { $0.release() }
            logos.forEach { logo in logo.triangles.release() }
            imexZones.forEach { zone in zone.triangles.release() }
            if let exclusion {
                exclusion.floor.release()
                exclusion.ribbons.release()
                exclusion.owners.forEach { _, border in border.release() }
            }
            prismArrays.forEach { $0.prisms?.release() }
            prismArrays.removeAll()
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

    // GLCanvas3D::_render_shadows(): the orbiting light, normalized (-0.6, 0.6, 1) in eye space.
    private static let lightDirEye = Vec3(x: -0.4574957, y: 0.4574957, z: 0.7624929).normalized()
    // _render_gcode(): the shaders' LIGHT_TOP_DIR, set_light_top_dir()'s value but in static shadows.
    private static let lightTopDir: [Float] = [-0.4574957, 0.4574957, 0.7624929]
    // STATIC_LIGHT_DIR: above the front left of the plate.
    private static let staticLightDir = Vec3(x: -0.4, y: -0.6, z: 1.0).normalized()
    // _render_shadows(): the shadow map's size and texture unit, and how much light a shadow takes off.
    // Kotlin's SHADOW_MAP_SIZE, whose name Swift leaves to the size the map has.
    private static let shadowMapTexels = 2048
    private static let shadowMapUnit: Int32 = 4
    private static let shadowIntensity: Float = 0.35
    // ClippingPlane::ClipsNothing(), as the shaders take it.
    private static let clipsNothing: [Float] = [0, 0, 1, unclipped]

    /// boost::hash_combine(), which the shadow casters' signature folds its values with.
    private static func hashCombine(_ seed: Int64, _ value: Int64) -> Int64 {
        // Kotlin's Long arithmetic, which wraps; ushr of the bits.
        seed ^ (value &+ 0x9e37_79b9 &+ (seed &<< 6) &+ Int64(bitPattern: UInt64(bitPattern: seed) >> 2))
    }

    /// [hashCombine] of Double.toBits().
    private static func hashCombine(_ seed: Int64, _ value: Double) -> Int64 { hashCombine(seed, Int64(bitPattern: value.bitPattern)) }

    // ColorRGB::X(), Y() and Z(), the colours of Bed3D's axes.
    /// iOS: the far end of a volume's clipping plane and Z range where nothing is
    /// clipped, FLT_MAX in Orca. The shaders interpolate the distance to it over a
    /// face, which overflows on the GPU of an iPad and discards the most of a face
    /// larger than a few tiles (the top of a 160 mm cube on an A14); not in the
    /// simulator, which draws on the Mac's.
    static let unclipped: Float = 1e10

    private static let axisXColor: [Float] = [255 / 255, 60 / 255, 91 / 255, 1]
    private static let axisYColor: [Float] = [100 / 255, 200 / 255, 24 / 255, 1]
    private static let axisZColor: [Float] = [47 / 255, 136 / 255, 233 / 255, 1]
    private static let axisResolution = 16

    /// Bed3D::render_gravity_arrow(): yellow.
    private static let gravityArrowColor: [Float] = [1, 0.85, 0, 1]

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

    // PartPlate::render_imex_zones()'s IMEXTheme of each ImexVizTheme: the copy, mirror,
    // danger and margin fills, in the order of ImexZoneKind. Kotlin's IMEX_THEMES map.
    private static func imexTheme(_ theme: ImexVizTheme) -> [[Float]] {
        switch theme {
        // Standard (Okabe-Ito orange + sky blue)
        case .standard:
            [
                [0.337, 0.706, 0.914, 0.22],
                [0.902, 0.624, 0.000, 0.22],
                [0.850, 0.100, 0.100, 0.40],
                [0.300, 0.900, 0.200, 0.20],
            ]
        // Deuteranopia / Protanopia: avoids red-green confusion.
        case .deuteranopia:
            [
                [0.000, 0.447, 0.698, 0.50],
                [0.941, 0.894, 0.259, 0.50],
                [0.200, 0.100, 0.800, 0.65],
                [0.800, 0.475, 0.655, 0.45],
            ]
        // Tritanopia: avoids blue-yellow confusion.
        case .tritanopia:
            [
                [0.835, 0.369, 0.000, 0.50],
                [0.800, 0.475, 0.655, 0.50],
                [0.850, 0.100, 0.100, 0.55],
                [0.000, 0.700, 0.600, 0.45],
            ]
        // High contrast: saturated, higher alpha for low-vision users.
        case .highContrast:
            [
                [0.000, 0.600, 1.000, 0.65],
                [1.000, 0.600, 0.000, 0.65],
                [1.000, 0.000, 0.000, 0.75],
                [0.000, 1.000, 0.200, 0.60],
            ]
        }
    }

    // PartPlate::render_exclusion_volume_previews(): the floor of the selected plate and the
    // others', the ribbon and the prisms; render_exclusion_volume_intersections()'s red.
    private static let exclusionFloorColor: [Float] = [0.86, 0.86, 0.86, 0.70]
    private static let exclusionFloorUnselectedColor: [Float] = [0.60, 0.60, 0.60, 0.30]
    private static let exclusionRibbonColor: [Float] = [0.60, 0.60, 0.60, 0.70]
    private static let exclusionPrismColor: [Float] = [0.52, 0.52, 0.52, 0.38]
    private static let exclusionIntersectionColor: [Float] = [0.68, 0.02, 0.02, 0.58]
    // update_exclusion_volume_preview_models()'s fallback_colors of the nozzles' borders.
    private static let exclusionFallbackColors: [ColorRgba] = [
        ColorRgba(red: 0.18, green: 0.52, blue: 0.95, alpha: 0.92), ColorRgba(red: 0.95, green: 0.35, blue: 0.22, alpha: 0.92),
        ColorRgba(red: 0.25, green: 0.72, blue: 0.38, alpha: 0.92), ColorRgba(red: 0.72, green: 0.34, blue: 0.88, alpha: 0.92),
        ColorRgba(red: 0.95, green: 0.68, blue: 0.16, alpha: 0.92), ColorRgba(red: 0.18, green: 0.76, blue: 0.78, alpha: 0.92),
    ]
    // libslic3r.h EPSILON, above which a plate's prisms have height.
    private static let exclusionEpsilon = 1e-4
    // The prisms of so many heights stay on the GPU.
    private static let maxPrismArrays = 8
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
            data: mesh.takeVertices(),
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

    /// The plate's mask of _render_shadows() (m_plate_shadow_mask), GL_TRIANGLES corners; null for no mask.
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
