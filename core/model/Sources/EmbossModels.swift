// Port of :core:model EmbossModels.kt of the Android version.

/// What a volume was embossed from: ModelVolume::is_text() or is_svg().
public enum EmbossKind: Hashable, Sendable, CaseIterable { case text, svg }

/// ModelVolume::text_configuration and emboss_shape of a volume, which the
/// engine keeps in `file` for the volume to be embossed anew and stored in a
/// project; `kind` tells the text from the SVG.
public struct EmbossData: Hashable, Sendable {
    public var file: ScenePath
    public var kind: EmbossKind

    public init(file: ScenePath, kind: EmbossKind) {
        self.file = file
        self.kind = kind
    }
}

/// A face of a font file, as the font list of the text tool shows it: the
/// names of its naming table, its weight and whether it is italic; `index`
/// is the face in a collection (.ttc).
public struct FontFace: Hashable, Sendable {
    public var path: String
    public var index: Int
    public var family: String
    public var subfamily: String
    public var weight: Int
    public var italic: Bool
    /// FontFile::Info::ascent in font units, which the advanced options scale their ranges by.
    public var ascent: Int

    public init(path: String, index: Int, family: String, subfamily: String, weight: Int, italic: Bool, ascent: Int = 0) {
        self.path = path
        self.index = index
        self.family = family
        self.subfamily = subfamily
        self.weight = weight
        self.italic = italic
        self.ascent = ascent
    }
}

/// A family of fonts, as the font list of the text tool names it (a face name
/// of wxFontEnumerator), with its faces, the regular one first.
public struct TextFontFamily: Hashable, Sendable {
    public var name: String
    public var faces: [FontFace]

    public init(name: String, faces: [FontFace]) {
        self.name = name
        self.faces = faces
    }
}

/// FontProp::HorizontalAlign
public enum TextHorizontalAlign: Hashable, Sendable, CaseIterable { case left, center, right }

/// FontProp::VerticalAlign
public enum TextVerticalAlign: Hashable, Sendable, CaseIterable { case top, center, bottom }

/// StyleManager::Style: the style of an embossed text (EmbossStyle with its
/// FontProp, the font a file), how deep it is embossed and onto what
/// (EmbossProjection), and its turn about the surface's normal (`angle`,
/// counterclockwise in radians) and its distance from the surface. A nil
/// value is one FontProp leaves unset.
public struct TextStyle: Hashable, Sendable {
    public var name: String
    public var fontPath: String
    public var sizeInMm: Double
    public var perGlyph: Bool
    public var horizontalAlign: TextHorizontalAlign
    public var verticalAlign: TextVerticalAlign
    public var charGap: Int?
    public var lineGap: Int?
    public var boldness: Double?
    public var skew: Double?
    public var collectionNumber: Int?
    /// FontProp::family, face_name, style and weight, by which another computer finds the font.
    public var family: String
    public var faceName: String
    public var style: String
    public var weight: String
    public var depth: Double
    public var useSurface: Bool
    public var angle: Double?
    public var distance: Double?

    public init(
        name: String,
        fontPath: String,
        sizeInMm: Double = 10.0,
        perGlyph: Bool = false,
        horizontalAlign: TextHorizontalAlign = .center,
        verticalAlign: TextVerticalAlign = .center,
        charGap: Int? = nil,
        lineGap: Int? = nil,
        boldness: Double? = nil,
        skew: Double? = nil,
        collectionNumber: Int? = nil,
        family: String = "",
        faceName: String = "",
        style: String = "",
        weight: String = "",
        depth: Double = 1.0,
        useSurface: Bool = false,
        angle: Double? = nil,
        distance: Double? = nil
    ) {
        self.name = name
        self.fontPath = fontPath
        self.sizeInMm = sizeInMm
        self.perGlyph = perGlyph
        self.horizontalAlign = horizontalAlign
        self.verticalAlign = verticalAlign
        self.charGap = charGap
        self.lineGap = lineGap
        self.boldness = boldness
        self.skew = skew
        self.collectionNumber = collectionNumber
        self.family = family
        self.faceName = faceName
        self.style = style
        self.weight = weight
        self.depth = depth
        self.useSurface = useSurface
        self.angle = angle
        self.distance = distance
    }
}

/// Where a new text or SVG goes: onto the surface of the copy `instanceIndex`
/// of the object at `objectIndex` where a ray from the screen hit it
/// (`position` and `normal` in world coordinates), beside the copy without a
/// hit, or for `objectIndex` -1 as an object of its own standing at `bedPoint`
/// on the bed (the plate's middle when nil or off it).
public struct EmbossPlacement: Hashable, Sendable {
    public var objectIndex: Int
    public var instanceIndex: Int
    public var position: Vector3?
    public var normal: Vector3?
    public var bedPoint: Point2?

    public init(objectIndex: Int, instanceIndex: Int = 0, position: Vector3? = nil, normal: Vector3? = nil, bedPoint: Point2? = nil) {
        self.objectIndex = objectIndex
        self.instanceIndex = instanceIndex
        self.position = position
        self.normal = normal
        self.bedPoint = bedPoint
    }

    /// An object of its own on the plate.
    public static func onBed(_ bedPoint: Point2?) -> EmbossPlacement { EmbossPlacement(objectIndex: -1, bedPoint: bedPoint) }
}

/// What a text or SVG volume is, as its tool's window shows it: the text with
/// its style (whose angle and distance are measured from where the volume
/// stands), or the SVG's file name, whether that file is still there, and the
/// size of its shape; its type, whether it is the object's only part, and the
/// scale of its height and depth in the world.
public struct EmbossVolume: Hashable, Sendable {
    public var kind: EmbossKind
    public var text: String
    public var style: TextStyle
    public var svgName: String
    public var svgReloadable: Bool
    public var width: Double
    public var height: Double
    public var type: VolumeType
    public var onlyPart: Bool
    public var scaleHeight: Double
    public var scaleDepth: Double
    /// GLGizmoSVG::calculate_scale(): how much the world scales the SVG's width; 1 for none.
    public var scaleWidth: Double
    /// EmbossShape::fix_3mf_tr: what a 3MF file baked into the volume's transformation; nil for none.
    public var fix: Transform3?

    public init(
        kind: EmbossKind,
        text: String,
        style: TextStyle,
        svgName: String,
        svgReloadable: Bool,
        width: Double,
        height: Double,
        type: VolumeType,
        onlyPart: Bool,
        scaleHeight: Double,
        scaleDepth: Double,
        scaleWidth: Double = 1.0,
        fix: Transform3? = nil
    ) {
        self.kind = kind
        self.text = text
        self.style = style
        self.svgName = svgName
        self.svgReloadable = svgReloadable
        self.width = width
        self.height = height
        self.type = type
        self.onlyPart = onlyPart
        self.scaleHeight = scaleHeight
        self.scaleDepth = scaleDepth
        self.scaleWidth = scaleWidth
        self.fix = fix
    }
}

/// What the object list asks of the canvas's text or SVG tool: "Edit text" or
/// "Edit SVG" of a volume, or a text or SVG added to an object as a volume of
/// a type, which the canvas places on it as the desktop app places one without
/// a mouse position (start_create_volume_without_position()); with no `Add.mesh`
/// an object of its own, which the canvas places under the centre of the view
/// (start_create_object_job() of the screen's centre).
public enum EmbossRequest: Hashable, Sendable {
    case edit(Edit)
    case add(Add)

    public struct Edit: Hashable, Sendable {
        public var volume: ObjectPartId

        public init(volume: ObjectPartId) {
            self.volume = volume
        }
    }

    public struct Add: Hashable, Sendable {
        public var kind: EmbossKind
        public var mesh: ScenePath?
        public var type: VolumeType

        public init(kind: EmbossKind, mesh: ScenePath?, type: VolumeType) {
            self.kind = kind
            self.mesh = mesh
            self.type = type
        }
    }
}

/// How the text tool turns and moves a text (SurfaceDrag.cpp): about its own Z
/// axis by `rotate`, counterclockwise in radians (do_local_z_rotate()), along it
/// by `move` millimetres (do_local_z_move()), and towards the camera at
/// `cameraPosition`, which looks along `cameraForward`, in perspective or not
/// (face_selected_volume_to_camera()), keeping its up when `keepUp` is set.
public struct EmbossTransform: Hashable, Sendable {
    public var rotate: Double
    public var move: Double
    public var cameraPosition: Vector3?
    public var cameraForward: Vector3?
    public var perspective: Bool
    public var keepUp: Bool
    /// GLGizmoSVG::draw_size(): the SVG's width and height scaled by these ratios (Selection::scale()); nil for none.
    public var scale: Vector3?
    /// GLGizmoSVG::draw_mirroring(): mirrored along X or Y; nil for none.
    public var mirror: Axis?

    public init(
        rotate: Double = 0.0,
        move: Double = 0.0,
        cameraPosition: Vector3? = nil,
        cameraForward: Vector3? = nil,
        perspective: Bool = true,
        keepUp: Bool = false,
        scale: Vector3? = nil,
        mirror: Axis? = nil
    ) {
        self.rotate = rotate
        self.move = move
        self.cameraPosition = cameraPosition
        self.cameraForward = cameraForward
        self.perspective = perspective
        self.keepUp = keepUp
        self.scale = scale
        self.mirror = mirror
    }
}

/// A warning about an SVG's shapes: its message, whose last placeholder lists `unsupported` joined by ", ".
public struct SvgWarning: Hashable, Sendable {
    public var text: OrcaText
    public var unsupported: [OrcaText]

    public init(text: OrcaText, unsupported: [OrcaText] = []) {
        self.text = text
        self.unsupported = unsupported
    }
}

/// The SVG window's preview (GLGizmoSVG::draw_preview()): the shape drawn into
/// `picture`, a PNG of `width` x `height`; the path of the file it came from,
/// empty once forgotten; the warnings about its shapes; the count of the points
/// of its shapes.
public struct SvgPreview: Hashable, Sendable {
    public var picture: ScenePath
    public var width: Int
    public var height: Int
    public var svgPath: String
    public var warnings: [SvgWarning]
    public var points: Int64

    public init(picture: ScenePath, width: Int, height: Int, svgPath: String, warnings: [SvgWarning], points: Int64) {
        self.picture = picture
        self.width = width
        self.height = height
        self.svgPath = svgPath
        self.warnings = warnings
        self.points = points
    }
}

public enum SvgPreviewOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var preview: SvgPreview

        public init(preview: SvgPreview) {
            self.preview = preview
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// The SVG window's file menu: "Forget the file path", "Bake" and "Save as".
public enum SvgFileEdit: Hashable, Sendable, CaseIterable { case forgetPath, bake, saveAs }

/// The text tool's styles the app configuration keeps (StyleManager's styles),
/// with the index of the active one it names; nil for none.
public struct StoredTextStyles: Hashable, Sendable {
    public var styles: [TextStyle]
    public var active: Int?

    public init(styles: [TextStyle], active: Int?) {
        self.styles = styles
        self.active = active
    }
}

public enum TextStylesOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var stored: StoredTextStyles

        public init(stored: StoredTextStyles) {
            self.stored = stored
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum EmbossVolumeOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var volume: EmbossVolume

        public init(volume: EmbossVolume) {
            self.volume = volume
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}
