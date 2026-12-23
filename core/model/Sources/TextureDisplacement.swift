// Port of :core:model TextureDisplacement.kt of the Android version.

/// TextureProjectionMethod: how a layer's texture is mapped onto the mesh, in the engine's order.
public enum TextureProjection: Hashable, Sendable, CaseIterable { case triplanar, cylindrical, spherical, lscm, viewProjected, modelUv }

/// TextureTileMethod: how the texture repeats past its tile, in the engine's order.
public enum TextureTileMethod: Hashable, Sendable, CaseIterable { case `repeat`, mirroredRepeat }

/// TextureBlendMode: how a layer folds into the relief of the layers before it, in the engine's order.
public enum TextureBlend: Hashable, Sendable, CaseIterable { case add, subtract, multiply, divide, override }

/// GLGizmoTextureDisplacement's settings of one texture layer
/// (TextureDisplacementLayer): the `slot` whose paint mask it displaces (the
/// stack folds the layers in slot order), its name, and how its height map is
/// mapped and how far it moves the surface, in millimetres and degrees.
public struct TextureLayerSettings: Hashable, Sendable {
    public var slot: Int
    public var name: String
    public var depth: Double
    public var tileSize: Double
    public var rotation: Double
    public var midlevel: Double
    public var smoothing: Double
    public var edgeFade: Bool
    public var edgeFadeAmount: Double
    public var invert: Bool
    public var tile: Bool
    public var tileMethod: TextureTileMethod
    public var projection: TextureProjection
    public var blend: TextureBlend
    /// view_project_projective: placed by the projection frame; false goes back to the view's axes ("Clear").
    public var viewProjective: Bool
    /// color_enabled ("Colors"): the painted area prints in the image's colours as well as its relief.
    public var color: Bool
    /// offset: where the texture lies, in uv, as "Adjust placement" drags it.
    public var offsetU: Double
    public var offsetV: Double

    public init(
        slot: Int,
        name: String = "",
        depth: Double = 0.4,
        tileSize: Double = 12.5,
        rotation: Double = 0.0,
        midlevel: Double = 0.0,
        smoothing: Double = 0.0,
        edgeFade: Bool = false,
        edgeFadeAmount: Double = 0.5,
        invert: Bool = false,
        tile: Bool = true,
        tileMethod: TextureTileMethod = .repeat,
        projection: TextureProjection = .triplanar,
        blend: TextureBlend = .add,
        viewProjective: Bool = false,
        color: Bool = false,
        offsetU: Double = 0.0,
        offsetV: Double = 0.0
    ) {
        self.slot = slot
        self.name = name
        self.depth = depth
        self.tileSize = tileSize
        self.rotation = rotation
        self.midlevel = midlevel
        self.smoothing = smoothing
        self.edgeFade = edgeFade
        self.edgeFadeAmount = edgeFadeAmount
        self.invert = invert
        self.tile = tile
        self.tileMethod = tileMethod
        self.projection = projection
        self.blend = blend
        self.viewProjective = viewProjective
        self.color = color
        self.offsetU = offsetU
        self.offsetV = offsetV
    }
}

/// TextureDisplacementOptions of the stack: Pro mode's "Result" (whether the
/// relief runs to the border of the paint, the smoothing with its strength in
/// 0..1, its passes and the outer ring), which pipeline bakes, where the panel
/// was left (`panelMode` 0 Standard, 1 Pro, and the `activeSlot`), and the
/// colouring layers' "Mix filaments", "Mixed colors" and "Denoise".
public struct TextureStackOptions: Hashable, Sendable {
    public var displaceBorder: Bool
    public var smoothEnabled: Bool
    public var smoothStrength: Double
    public var smoothIterations: Int
    public var smoothSkipBorder: Bool
    public var pipelineV2: Bool
    public var panelMode: Int
    public var activeSlot: Int
    public var colorMix: Bool
    public var colorMixCount: Int
    public var colorDespeckle: Int

    public init(
        displaceBorder: Bool = true,
        smoothEnabled: Bool = false,
        smoothStrength: Double = 0.3,
        smoothIterations: Int = 2,
        smoothSkipBorder: Bool = true,
        pipelineV2: Bool = true,
        panelMode: Int = 0,
        activeSlot: Int = 0,
        colorMix: Bool = true,
        colorMixCount: Int = 8,
        colorDespeckle: Int = 2
    ) {
        self.displaceBorder = displaceBorder
        self.smoothEnabled = smoothEnabled
        self.smoothStrength = smoothStrength
        self.smoothIterations = smoothIterations
        self.smoothSkipBorder = smoothSkipBorder
        self.pipelineV2 = pipelineV2
        self.panelMode = panelMode
        self.activeSlot = activeSlot
        self.colorMix = colorMix
        self.colorMixCount = colorMixCount
        self.colorDespeckle = colorDespeckle
    }

    public var pro: Bool { panelMode != 0 }
}

/// TextureAdjustments of the image-adjustment panel: brightness and contrast
/// in -1..1, sharpness and blur in 0..1, hue in degrees.
public struct TextureImageAdjust: Hashable, Sendable {
    public var brightness: Double
    public var contrast: Double
    public var sharpness: Double
    public var blur: Double
    public var hue: Double

    public init(brightness: Double = 0.0, contrast: Double = 0.0, sharpness: Double = 0.0, blur: Double = 0.0, hue: Double = 0.0) {
        self.brightness = brightness
        self.contrast = contrast
        self.sharpness = sharpness
        self.blur = blur
        self.hue = hue
    }

    public var identity: Bool { self == TextureImageAdjust() }
}

/// The camera as the 3D view drew its last frame: its view and projection
/// matrices, column-major, and its viewport (x, y, width, height in pixels).
public struct TextureCamera: Hashable, Sendable {
    public var view: [Double]
    public var projection: [Double]
    public var viewport: [Double]

    public init(view: [Double], projection: [Double], viewport: [Double]) {
        self.view = view
        self.projection = projection
        self.viewport = viewport
    }
}

/// A texture layer as the tool shows it: its settings, its height map as a
/// PNG file (nil when it has none), whether some model part is painted with
/// it, whether its image has colours, where "Adjust placement" anchors its
/// handle (nil while nothing is painted with it), and its image's width over
/// its height (layer_texture_aspect()).
public struct TextureLayerState: Hashable, Sendable {
    public var settings: TextureLayerSettings
    public var image: ScenePath?
    public var painted: Bool
    public var hasColor: Bool
    public var anchor: TextureAnchor?
    public var aspect: Double

    public init(
        settings: TextureLayerSettings,
        image: ScenePath? = nil,
        painted: Bool = false,
        hasColor: Bool = false,
        anchor: TextureAnchor? = nil,
        aspect: Double = 1.0
    ) {
        self.settings = settings
        self.image = image
        self.painted = painted
        self.hasColor = hasColor
        self.anchor = anchor
        self.aspect = aspect
    }
}

/// update_adjust_anchor() of a layer, in the first model part's own
/// coordinates: the plane a drag is measured against (adjust_plane_point(),
/// the paint's centroid lifted clear of the surface), the paint's u and v
/// axes (adjust_tangent_basis()) and its mean normal.
public struct TextureAnchor: Hashable, Sendable {
    public var plane: Vector3
    public var u: Vector3
    public var v: Vector3
    public var normal: Vector3

    public init(plane: Vector3, u: Vector3, v: Vector3, normal: Vector3) {
        self.plane = plane
        self.u = u
        self.v = v
        self.normal = normal
    }
}

/// The texture displacement of an object: the layer stack of its first model
/// part, in slot order; the default pipeline's resolution (`refineMm`, 0 for
/// automatic) and triangle budget (`budgetK` thousands, -1 for automatic) with
/// what the engine recommends; and the triangles of the painted parts (or of
/// every part while nothing is painted). After an edit, `facets` and
/// `partFacets` are the object's painted files written anew.
public struct TextureDisplacementState: Hashable, Sendable {
    public var layers: [TextureLayerState]
    public var refineMm: Double
    public var budgetK: Int
    public var recommendedRefineMm: Double
    public var recommendedBudgetK: Int
    public var baseTriangles: Int
    public var facets: PaintedFacets
    public var partFacets: [PaintedFacets]
    public var options: TextureStackOptions
    /// The mean edge length of the first model part's mesh, which Remesh and Subdivide start from.
    public var meanEdgeMm: Double
    /// painted_area_mm2(): the area the refinement covers.
    public var paintedAreaMm2: Double
    /// The first model part carries a UV channel of its own (Model UV).
    public var hasModelUv: Bool
    /// What the edit told (show_error()).
    public var notices: [SettingsDialog]
    /// any_layer_colors(): some layer colours what it paints.
    public var colors: Bool
    /// The colour card's printable colours of the palette, the filaments it is made of, and the most "Mixed colors".
    public var printableColors: Int
    public var colorFilaments: Int
    public var maxMixes: Int
    /// The volume of the first model part (ModelObject::volumes), and the half size of "Adjust placement"'s panel there.
    public var ownerVolume: Int
    public var handleHalf: Double

    public init(
        layers: [TextureLayerState] = [],
        refineMm: Double = 0.0,
        budgetK: Int = -1,
        recommendedRefineMm: Double = 0.0,
        recommendedBudgetK: Int = 0,
        baseTriangles: Int = 0,
        facets: PaintedFacets = PaintedFacets(),
        partFacets: [PaintedFacets] = [],
        options: TextureStackOptions = TextureStackOptions(),
        meanEdgeMm: Double = 0.0,
        paintedAreaMm2: Double = 0.0,
        hasModelUv: Bool = false,
        notices: [SettingsDialog] = [],
        colors: Bool = false,
        printableColors: Int = 0,
        colorFilaments: Int = 0,
        maxMixes: Int = 1,
        ownerVolume: Int = 0,
        handleHalf: Double = 1.0
    ) {
        self.layers = layers
        self.refineMm = refineMm
        self.budgetK = budgetK
        self.recommendedRefineMm = recommendedRefineMm
        self.recommendedBudgetK = recommendedBudgetK
        self.baseTriangles = baseTriangles
        self.facets = facets
        self.partFacets = partFacets
        self.options = options
        self.meanEdgeMm = meanEdgeMm
        self.paintedAreaMm2 = paintedAreaMm2
        self.hasModelUv = hasModelUv
        self.notices = notices
        self.colors = colors
        self.printableColors = printableColors
        self.colorFilaments = colorFilaments
        self.maxMixes = maxMixes
        self.ownerVolume = ownerVolume
        self.handleHalf = handleHalf
    }
}

public enum TextureDisplacementOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var state: TextureDisplacementState

        public init(state: TextureDisplacementState) {
            self.state = state
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What an edit of the layer stack does, as the gizmo's controls do it.
public enum TextureLayerEdit: Hashable, Sendable {
    /// add_texture_layer(): a layer in the first free slot, on `texture` or the library's first.
    case add(Add)
    public struct Add: Hashable, Sendable {
        public var texture: String?

        public init(texture: String? = nil) {
            self.texture = texture
        }
    }

    /// remove_texture_layer(): the layer and its paint on every part go.
    case remove(Remove)
    public struct Remove: Hashable, Sendable {
        public var slot: Int

        public init(slot: Int) {
            self.slot = slot
        }
    }

    /// swap_layer_slots() (Move up / Move down): two layers and their paint change places.
    case swap(Swap)
    public struct Swap: Hashable, Sendable {
        public var slot: Int
        public var otherSlot: Int

        public init(slot: Int, otherSlot: Int) {
            self.slot = slot
            self.otherSlot = otherSlot
        }
    }

    /// set_layer_texture(): the layer takes the texture at `texture`.
    case setTexture(SetTexture)
    public struct SetTexture: Hashable, Sendable {
        public var slot: Int
        public var texture: String

        public init(slot: Int, texture: String) {
            self.slot = slot
            self.texture = texture
        }
    }

    /// A layer's settings, its slot among them.
    case setSettings(SetSettings)
    public struct SetSettings: Hashable, Sendable {
        public var settings: TextureLayerSettings

        public init(settings: TextureLayerSettings) {
            self.settings = settings
        }
    }

    /// The default pipeline's resolution (0 for automatic) and budget (-1 for automatic).
    case setQuality(SetQuality)
    public struct SetQuality: Hashable, Sendable {
        public var refineMm: Double
        public var budgetK: Int

        public init(refineMm: Double, budgetK: Int) {
            self.refineMm = refineMm
            self.budgetK = budgetK
        }
    }

    /// store_panel_state() and Pro mode's "Result"; Standard pins what it hides.
    case setOptions(SetOptions)
    public struct SetOptions: Hashable, Sendable {
        public var options: TextureStackOptions

        public init(options: TextureStackOptions) {
            self.options = options
        }
    }

    /// select_whole_model(): every face of every model part painted with the layer at `slot`.
    case selectWholeModel(SelectWholeModel)
    public struct SelectWholeModel: Hashable, Sendable {
        public var slot: Int

        public init(slot: Int) {
            self.slot = slot
        }
    }

    /// The view projection of the layer at `slot`, seen by `camera` from the
    /// copy at `instance`: `settings` of the layer first, when given; `capture`
    /// takes the view's axes (capture_view_projection()); `visibleOnly` paints
    /// the visible faces (select_visible_faces()); a `frameRect` (x, y, width,
    /// height in the viewport's pixels from its top left) is
    /// apply_projection_frame().
    case projectView(ProjectView)
    public struct ProjectView: Hashable, Sendable {
        public var slot: Int
        public var camera: TextureCamera
        public var instance: Int
        public var settings: TextureLayerSettings?
        public var capture: Bool
        public var visibleOnly: Bool
        public var frameRect: [Double]?

        public init(
            slot: Int,
            camera: TextureCamera,
            instance: Int,
            settings: TextureLayerSettings? = nil,
            capture: Bool = false,
            visibleOnly: Bool = false,
            frameRect: [Double]? = nil
        ) {
            self.slot = slot
            self.camera = camera
            self.instance = instance
            self.settings = settings
            self.capture = capture
            self.visibleOnly = visibleOnly
            self.frameRect = frameRect
        }
    }

    /// commit_image_adjust(): the adjusted image saved among the user's textures, the layer at `slot` on it.
    case adjustImage(AdjustImage)
    public struct AdjustImage: Hashable, Sendable {
        public var slot: Int
        public var adjust: TextureImageAdjust

        public init(slot: Int, adjust: TextureImageAdjust) {
            self.slot = slot
            self.adjust = adjust
        }
    }

    /// move_texture_layer(): the layer at `slot` dragged to the place `to` in
    /// the stack's order (an insertion index), the layers between shifting
    /// over by one.
    case move(Move)
    public struct Move: Hashable, Sendable {
        public var slot: Int
        public var to: Int

        public init(slot: Int, to: Int) {
            self.slot = slot
            self.to = to
        }
    }

    /// One of the UV editor's commands on the layer at `slot`, mapped with
    /// Unwrap: on the `island` the pane picked last and its `selection`; a
    /// gesture's `offsetU` and `offsetV` in unwrap millimetres, `rotation` in
    /// degrees and `scale` factor; the unwrapped `vertices` moved to
    /// `vertexUvs` (raw uvs, two each); the `value` of the seam angle or of
    /// "Connect islands" (1 on); a finger's `ray` on the copy at `instance`,
    /// with the seam path's start vertex `anchor`.
    case uv(Uv)
    public struct Uv: Hashable, Sendable {
        public var slot: Int
        public var command: TextureUvCommand
        public var island: Int
        public var selection: [Int]
        public var offsetU: Double
        public var offsetV: Double
        public var rotation: Double
        public var scale: Double
        public var vertices: [Int]
        public var vertexUvs: [Double]
        public var value: Double
        public var ray: PaintRay?
        public var instance: Int
        public var anchor: Int

        public init(
            slot: Int,
            command: TextureUvCommand,
            island: Int = -1,
            selection: [Int] = [],
            offsetU: Double = 0.0,
            offsetV: Double = 0.0,
            rotation: Double = 0.0,
            scale: Double = 1.0,
            vertices: [Int] = [],
            vertexUvs: [Double] = [],
            value: Double = 0.0,
            ray: PaintRay? = nil,
            instance: Int = 0,
            anchor: Int = -1
        ) {
            self.slot = slot
            self.command = command
            self.island = island
            self.selection = selection
            self.offsetU = offsetU
            self.offsetV = offsetV
            self.rotation = rotation
            self.scale = scale
            self.vertices = vertices
            self.vertexUvs = vertexUvs
            self.value = value
            self.ray = ray
            self.instance = instance
            self.anchor = anchor
        }
    }
}

/// The UV editor's commands (UVEditorCanvas::Command and the gizmo's
/// run_uv_command(), on_island_edited(), on_uv_vertex_edited(),
/// toggle_seam_at() and mark_seam_path()), in the engine's order: Unwrap; a
/// finished move, turn or scale of islands; a finished move of vertices or
/// edges; Average scale, Cut, Join and Unjoin; the seam angle and "Connect
/// islands"; Clear seams and Clear UV edits; and a finger on the model while
/// marking seams, edge by edge or along a path.
public enum TextureUvCommand: Hashable, Sendable, CaseIterable {
    case unwrap
    case moveIslands
    case editVertices
    case averageScale
    case cut
    case join
    case unjoin
    case seamAngle
    case connectIslands
    case clearSeams
    case clearUvEdits
    case toggleSeam
    case seamPath
}

/// The View row's views that are not the "Normal" geometry: the shaded relief, the test grid and the stretch heatmap.
public enum TextureViewKind: Hashable, Sendable, CaseIterable { case fast, checker, distortion }

/// What the tool runs in the background: the bake, Pro mode's Remesh,
/// Subdivide (uniform or adaptive) and "Smooth baked mesh now", or the
/// image-adjustment panel's preview of its image. A bake's `adjustSlot`, when
/// not -1, is the layer the open image-adjustment panel shows `adjust` on.
public enum TextureJob: Hashable, Sendable {
    /// `layer`, `options`, `refineMm` and `budgetK`: the "Normal" view of the
    /// active layer, the stack's options and the quality as their sliders show
    /// them before they are kept ("Auto"); nil for what is kept.
    case bake(Bake)
    public struct Bake: Hashable, Sendable {
        public var adjustSlot: Int
        public var adjust: TextureImageAdjust
        public var layer: TextureLayerSettings?
        public var options: TextureStackOptions?
        public var refineMm: Double?
        public var budgetK: Int?

        public init(
            adjustSlot: Int = -1,
            adjust: TextureImageAdjust = TextureImageAdjust(),
            layer: TextureLayerSettings? = nil,
            options: TextureStackOptions? = nil,
            refineMm: Double? = nil,
            budgetK: Int? = nil
        ) {
            self.adjustSlot = adjustSlot
            self.adjust = adjust
            self.layer = layer
            self.options = options
            self.refineMm = refineMm
            self.budgetK = budgetK
        }
    }

    /// remesh_model(): `sharpDeg` 0 keeps no edge.
    case remesh(Remesh)
    public struct Remesh: Hashable, Sendable {
        public var edgeMm: Double
        public var sharpDeg: Double

        public init(edgeMm: Double, sharpDeg: Double) {
            self.edgeMm = edgeMm
            self.sharpDeg = sharpDeg
        }
    }

    /// subdivide_model()
    case subdivide(Subdivide)
    public struct Subdivide: Hashable, Sendable {
        public var count: Int

        public init(count: Int) {
            self.count = count
        }
    }

    /// subdivide_model_adaptive(), its budget in thousands of triangles added; `colorMm` where colours meet, 0 for none.
    case subdivideAdaptive(SubdivideAdaptive)
    public struct SubdivideAdaptive: Hashable, Sendable {
        public var targetMm: Double
        public var detailMm: Double
        public var minEdgeMm: Double
        public var borderMm: Double
        public var feature: Bool
        public var budgetK: Int
        public var colorMm: Double

        public init(
            targetMm: Double,
            detailMm: Double,
            minEdgeMm: Double,
            borderMm: Double,
            feature: Bool,
            budgetK: Int,
            colorMm: Double = 0.0
        ) {
            self.targetMm = targetMm
            self.detailMm = detailMm
            self.minEdgeMm = minEdgeMm
            self.borderMm = borderMm
            self.feature = feature
            self.budgetK = budgetK
            self.colorMm = colorMm
        }
    }

    /// smooth_model()
    case smooth

    /// The image-adjustment panel's preview of the layer at `slot`.
    case adjustImage(AdjustImage)
    public struct AdjustImage: Hashable, Sendable {
        public var slot: Int
        public var adjust: TextureImageAdjust

        public init(slot: Int, adjust: TextureImageAdjust) {
            self.slot = slot
            self.adjust = adjust
        }
    }

    /// rebuild_shaded_preview_mesh() ("Fast") or rebuild_uvcheck_mesh()
    /// ("Checker", "Distortion") of the layer at `slot`, with `layer` as a
    /// slider shows it before it is kept: the view's mesh as its only mesh.
    case view(View)
    public struct View: Hashable, Sendable {
        public var kind: TextureViewKind
        public var slot: Int
        public var layer: TextureLayerSettings?

        public init(kind: TextureViewKind, slot: Int, layer: TextureLayerSettings? = nil) {
            self.kind = kind
            self.slot = slot
            self.layer = layer
        }
    }

    /// update_uv_editor() of the layer at `slot`: the UV editor's file as the
    /// only mesh and the height map under its islands as the image while the
    /// `pane` is open, else only the seams on the model. The pane holds the
    /// islands of the unwrap `generation`; a finger's `pick` on the copy at
    /// `instance` finds the mesh vertex there; the edges of `anchor` are drawn.
    case uvEditor(UvEditor)
    public struct UvEditor: Hashable, Sendable {
        public var slot: Int
        public var pane: Bool
        public var generation: Int64
        public var pick: PaintRay?
        public var instance: Int
        public var anchor: Int

        public init(
            slot: Int,
            pane: Bool,
            generation: Int64 = 0,
            pick: PaintRay? = nil,
            instance: Int = 0,
            anchor: Int = -1
        ) {
            self.slot = slot
            self.pane = pane
            self.generation = generation
            self.pick = pick
            self.instance = instance
            self.anchor = anchor
        }
    }
}

/// The "Normal" view: each painted model part displaced as Bake would, a mesh file per volume (ModelObject::volumes).
public enum TextureDisplacementPreviewOutcome: Hashable, Sendable {
    /// `triangles`: of a subdivision's preview; `image`: the image-adjustment
    /// panel's picture; `colors`: the triangles of each colour a colouring
    /// layer prints in (group_preview_by_color()).
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var meshes: [ScenePath]
        public var volumes: [Int]
        public var triangles: Int
        public var image: ScenePath?
        public var colors: [TexturePreviewColor]

        public init(meshes: [ScenePath], volumes: [Int], triangles: Int = -1, image: ScenePath? = nil, colors: [TexturePreviewColor] = []) {
            self.meshes = meshes
            self.volumes = volumes
            self.triangles = triangles
            self.image = image
            self.colors = colors
        }
    }

    case cancelled

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// The triangles of the `volume`'s preview that print in `color` ("#RRGGBB"), as the `mesh` file.
public struct TexturePreviewColor: Hashable, Sendable {
    public var volume: Int
    public var mesh: ScenePath
    public var color: String

    public init(volume: Int, mesh: ScenePath, color: String) {
        self.volume = volume
        self.mesh = mesh
        self.color = color
    }
}

/// A texture of TextureLibrary: shipped, or the user's own (`user`).
public struct TextureLibraryEntry: Hashable, Sendable {
    public var name: String
    public var path: String
    public var user: Bool

    public init(name: String, path: String, user: Bool) {
        self.name = name
        self.path = path
        self.user = user
    }
}

/// import_texture_to_library()
public enum TextureImportOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var entry: TextureLibraryEntry

        public init(entry: TextureLibraryEntry) {
            self.entry = entry
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}
