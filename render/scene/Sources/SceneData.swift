// Port of :render:scene SceneData.kt of the Android version.

import Accelerate
import CoreModel
import Foundation
import ImageIO
import Synchronization

// Heights OrcaSlicer draws the plate at, keeping its layers apart
// (src/slic3r/GUI/PartPlate.cpp and 3DBed.cpp).
/// The scene index of the wipe tower, which is no object of the plate: the view
/// reports it as the selection when the tower is picked.
public let wipeTowerIndex = -1

/// Orca: the tower's preview is drawn half transparent (load_wipe_tower_preview).
private let wipeTowerAlpha: Float = 0.66

/// GLCanvas3D::reload_scene(): the belt purge prism's alpha.
private let beltPurgeTowerAlpha: Float = 0.66

/// The colour of a stripe whose filament the plate does not list.
private let wipeTowerFallback = ColorRgba(red: 1, green: 1, blue: 1)

/// load_wipe_tower_preview(): a tower this shallow is not drawn, and a flat one is given a sliver of height.
private let wipeTowerMinDepth = 0.01
private let wipeTowerMinHeight = 0.1

/// The triangles of a box over the eight corners boxPositions() writes, wound outwards.
private let boxTriangles: [Int] = [
    0, 2, 1, 0, 3, 2,
    4, 5, 6, 4, 6, 7,
    0, 1, 5, 0, 5, 4,
    1, 2, 6, 1, 6, 5,
    2, 3, 7, 2, 7, 6,
    3, 0, 4, 3, 4, 7,
]

internal let groundZ: Float = -0.03
internal let groundZGridline: Float = -0.26
internal let logoZ: Float = groundZ + 0.02
internal let bedModelZ: Float = -0.41 + groundZ

internal final class TextureImage: @unchecked Sendable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width
        self.height = height
        self.rgba = rgba
    }
}

/// A picture of a Bambu Lab plate (PartPlateList::BedTextureInfo::TexturePart):
/// what it shows, the plate type of a plate type's picture, its image and its
/// rectangle as triangles at the logo height (TexturePart::update_buffer()):
/// x, y, z, u, v per vertex.
internal final class SceneBedLogo: @unchecked Sendable {
    let kind: BedLogoKind
    let bedType: String
    let image: TextureImage
    let triangles: [Float]

    init(kind: BedLogoKind, bedType: String, image: TextureImage, triangles: [Float]) {
        self.kind = kind
        self.bedType = bedType
        self.image = image
        self.triangles = triangles
    }
}

/// A zone PartPlate::calc_imex_zones() lays on a plate in [mode]: its kind and
/// its triangles at the plate's ground, x, y, z per vertex, as
/// init_model_from_poly() builds them.
internal final class SceneImexZone: @unchecked Sendable {
    let mode: String
    let kind: ImexZoneKind
    let triangles: [Float]

    init(mode: String, kind: ImexZoneKind, triangles: [Float]) {
        self.mode = mode
        self.kind = kind
        self.triangles = triangles
    }
}

/// PartPlate::update_exclusion_volume_preview_models() of a plate at its
/// origin: the floors of the collision volumes from the bed
/// (m_exclusion_volume_floor_triangles, a little over the plate), the ribbons
/// of those above it (m_exclusion_volume_border_triangles, a little higher),
/// every owned volume's border with its extruder
/// (m_extruder_exclusion_volume_borders, higher still), as triangles, x, y, z
/// per vertex; and the [volumes], whose prisms rise to the height a plate needs.
internal final class SceneExclusionVolumes: @unchecked Sendable {
    let floor: [Float]
    let ribbons: [Float]
    let owners: [(first: Int, second: [Float])]
    let volumes: [ExclusionVolume]

    init(floor: [Float], ribbons: [Float], owners: [(first: Int, second: [Float])], volumes: [ExclusionVolume]) {
        self.floor = floor
        self.ribbons = ribbons
        self.owners = owners
        self.volumes = volumes
    }
}

/// The plate, loaded from the engine's description and files, ready for the GPU.
internal final class SceneBed: @unchecked Sendable {
    /// Printable area triangles at the logo height: x, y, z, u, v per vertex, as init_model_from_poly() maps the texture.
    let plateTriangles: [Float]
    /// x, y, z per vertex.
    let excludeTriangles: [Float]
    let thinGridLines: [Float]
    let boldGridLines: [Float]
    let model: MeshData?
    let texture: TextureImage?
    /// Printable area with the printable height: BuildVolume::bounding_volume().
    let buildVolume: Box3
    /// BuildVolume::type(), and the circle of a circular bed.
    let shape: BuildVolumeShape
    let circle: PlateCircle?
    /// PartPlate::m_shape of the first plate: the printable area's contour, which the height limits stand on.
    let printableArea: [Point2]
    /// Bed3D::render_default(): no bed model, so the printable area is drawn grey under the current plate.
    let defaultBed: Bool
    /// The pictures of a Bambu Lab plate (PartPlate::render_logo()), which take the [texture]'s place.
    let logos: [SceneBedLogo]
    /// The IDEX/IQEX zones of every mode a plate can print in, and the theme they are drawn in (imex_viz_theme).
    let imexZones: [SceneImexZone]
    let imexTheme: ImexVizTheme
    /// The printer's toolhead collision volumes, which every plate shows; null for none.
    let exclusionVolumes: SceneExclusionVolumes?
    /// Bed3D::render_gravity_arrow(): the way the layers lean on a tilted plate; null for a level one.
    let gravityUp: Vec3?

    /// Bed3D::update_model_offset(): the model's origin at the plate centre, below the texture.
    let modelOffset: Vec3

    /// The plate at z = 0, which the plate view frames (GLCanvas3D::zoom_to_plate).
    let plateBox: Box3

    /// Bed3D::Axes: the stem length, a tenth of the build volume's largest size.
    let axisLength: Double

    /// Bed3D's extended bounding box: the plate, its model and the end of the axes (calc_extended_bounding_box()).
    let extendedBox: Box3

    init(
        plateTriangles: [Float],
        excludeTriangles: [Float],
        thinGridLines: [Float],
        boldGridLines: [Float],
        model: MeshData?,
        texture: TextureImage?,
        buildVolume: Box3,
        shape: BuildVolumeShape = .rectangle,
        circle: PlateCircle? = nil,
        printableArea: [Point2] = [],
        defaultBed: Bool = false,
        logos: [SceneBedLogo] = [],
        imexZones: [SceneImexZone] = [],
        imexTheme: ImexVizTheme = .standard,
        exclusionVolumes: SceneExclusionVolumes? = nil,
        gravityUp: Vec3? = nil
    ) {
        self.plateTriangles = plateTriangles
        self.excludeTriangles = excludeTriangles
        self.thinGridLines = thinGridLines
        self.boldGridLines = boldGridLines
        self.model = model
        self.texture = texture
        self.buildVolume = buildVolume
        self.shape = shape
        self.circle = circle
        self.printableArea = printableArea
        self.defaultBed = defaultBed
        self.logos = logos
        self.imexZones = imexZones
        self.imexTheme = imexTheme
        self.exclusionVolumes = exclusionVolumes
        self.gravityUp = gravityUp
        let modelOffset = Vec3(x: buildVolume.center().x, y: buildVolume.center().y, z: Double(bedModelZ))
        self.modelOffset = modelOffset
        let plateBox = Box3(min: Vec3(x: buildVolume.min.x, y: buildVolume.min.y, z: 0.0), max: Vec3(x: buildVolume.max.x, y: buildVolume.max.y, z: 0.0))
        self.plateBox = plateBox
        let axisLength = 0.1 * buildVolume.maxSize()
        self.axisLength = axisLength
        let axesEnd = Vec3(x: axisLength, y: axisLength, z: Double(groundZ) + axisLength)
        extendedBox = (
            model.map(\.bounds).map { bounds in
                plateBox.merge(Box3(min: bounds.min + modelOffset, max: bounds.max + modelOffset))
            } ?? plateBox
        ).merge(Box3(min: axesEnd, max: axesEnd))
    }
}

internal final class SceneObject: @unchecked Sendable {
    /// Position of the object in the list the view was given.
    let index: Int
    /// The mesh file, which identifies the object's geometry.
    let key: String
    let mesh: MeshData
    let world: Affine3
    let color: ColorRgba
    /// Centre of the engine's bounding sphere in object coordinates, so it follows the object.
    private let objectSphereCenter: Vec3
    let sphereRadius: Double
    /// ModelInstance::auto_drop: a manipulation rests the object on the plate.
    let autoDrop: Bool
    /// ModelInstance::printable: an object that is not printed is drawn in OrcaSlicer's unprintable colour.
    let printable: Bool
    /// GLVolume::is_transparent(): drawn after the opaque volumes, blended (GLVolumeCollection::render).
    let transparent: Bool
    /// The triangles painted with a filament, which lie on the object's own
    /// surface: they are drawn with a depth bias so the paint wins over it.
    let overlay: Bool
    /// GLGizmoSimplify's "Show wireframe": the edges of its triangles are drawn over it.
    let wireframe: Bool
    /// GLVolume::partly_inside: the copy lies across the current plate's boundary.
    let partlyInside: Bool
    /// Drawn as an open painting tool draws the object it paints
    /// (GLGizmoPainterBase::render_triangles): in its own colours, not the
    /// selection's, with the overhangs the support tool highlights.
    let paintedByTool: Bool
    /// GLVolume::is_modifier: a part that is not a model part (a modifier, a negative volume, a support blocker or enforcer).
    let modifier: Bool
    /// In the assembly view, how far the volume moves in the world for every
    /// unit the explosion ratio grows (GLVolume::world_matrix()'s offsets).
    let explosion: Vec3
    /// GLVolume::visible off: the assembly view's "Hide" draws the volume in MODEL_HIDDEN_COL.
    let hidden: Bool
    /// Of painted triangles ([overlay]): the key of the volume whose surface they lie on, which they move with.
    let paintedOn: String?

    let bounds: Box3

    init(
        index: Int,
        key: String,
        mesh: MeshData,
        world: Affine3,
        color: ColorRgba,
        sphereCenter: Vec3,
        sphereRadius: Double,
        autoDrop: Bool = true,
        printable: Bool = true,
        transparent: Bool = false,
        overlay: Bool = false,
        wireframe: Bool = false,
        partlyInside: Bool = false,
        paintedByTool: Bool = false,
        modifier: Bool = false,
        explosion: Vec3 = Vec3.zero,
        hidden: Bool = false,
        paintedOn: String? = nil
    ) {
        self.index = index
        self.key = key
        self.mesh = mesh
        self.world = world
        self.color = color
        objectSphereCenter = sphereCenter
        self.sphereRadius = sphereRadius
        self.autoDrop = autoDrop
        self.printable = printable
        self.transparent = transparent
        self.overlay = overlay
        self.wireframe = wireframe
        self.partlyInside = partlyInside
        self.paintedByTool = paintedByTool
        self.modifier = modifier
        self.explosion = explosion
        self.hidden = hidden
        self.paintedOn = paintedOn
        bounds = mesh.bounds.transformed(world)
    }

    func withWorld(_ world: Affine3) -> SceneObject {
        SceneObject(
            index: index, key: key, mesh: mesh, world: world, color: color, sphereCenter: objectSphereCenter, sphereRadius: sphereRadius,
            autoDrop: autoDrop, printable: printable, transparent: transparent, overlay: overlay, wireframe: wireframe,
            partlyInside: partlyInside, paintedByTool: paintedByTool, modifier: modifier,
            explosion: explosion, hidden: hidden, paintedOn: paintedOn
        )
    }

    func withWireframe(_ wireframe: Bool) -> SceneObject {
        SceneObject(
            index: index, key: key, mesh: mesh, world: world, color: color, sphereCenter: objectSphereCenter, sphereRadius: sphereRadius,
            autoDrop: autoDrop, printable: printable, transparent: transparent, overlay: overlay, wireframe: wireframe,
            partlyInside: partlyInside, paintedByTool: paintedByTool, modifier: modifier,
            explosion: explosion, hidden: hidden, paintedOn: paintedOn
        )
    }

    /// GLCanvas3D::reload_scene()'s auto-generated belt purge prism
    /// (belt_purge_tower_object): a real sliced object, drawn semi-transparent
    /// in its filament's colour (force_transparent) so it reads as a purge tower
    /// rather than a solid part.
    func asBeltPurgeTower() -> SceneObject {
        var purgeColor = color
        purgeColor.alpha = beltPurgeTowerAlpha
        return SceneObject(
            index: index, key: key, mesh: mesh, world: world, color: purgeColor, sphereCenter: objectSphereCenter, sphereRadius: sphereRadius,
            autoDrop: autoDrop, printable: printable, transparent: true, overlay: overlay, wireframe: wireframe,
            partlyInside: partlyInside, paintedByTool: paintedByTool, modifier: modifier,
            explosion: explosion, hidden: hidden, paintedOn: paintedOn
        )
    }

    /// The object as the painting tool draws it, in [color].
    func paintedByTool(_ color: ColorRgba) -> SceneObject {
        SceneObject(
            index: index, key: key, mesh: mesh, world: world, color: color, sphereCenter: objectSphereCenter, sphereRadius: sphereRadius,
            autoDrop: autoDrop, printable: printable, transparent: transparent, overlay: overlay, wireframe: wireframe,
            partlyInside: partlyInside, paintedByTool: true, modifier: modifier,
            explosion: explosion, hidden: hidden, paintedOn: paintedOn
        )
    }

    /// The volume as the assembly view draws it: at [world] with an explosion
    /// ratio of 1, spread by [explosion], and never across a plate's boundary.
    /// "Hide" makes it [hidden], or [faint] where paint covers it, whose
    /// colours GLVolume::render() keeps at the hidden alpha.
    func inAssembly(_ world: Affine3, _ explosion: Vec3, _ hidden: Bool, _ faint: Bool) -> SceneObject {
        var faintColor = color
        faintColor.alpha = VolumeColors.hidden.alpha
        return SceneObject(
            index: index, key: key, mesh: mesh, world: world, color: faint ? faintColor : color, sphereCenter: objectSphereCenter,
            sphereRadius: sphereRadius, autoDrop: autoDrop, printable: printable,
            transparent: transparent || hidden || faint, overlay: overlay, wireframe: wireframe, partlyInside: false, paintedByTool: paintedByTool,
            modifier: modifier, explosion: explosion, hidden: hidden, paintedOn: paintedOn
        )
    }

    /// GLVolume::world_matrix() once the explosion ratio grew by [ratio].
    func exploded(_ ratio: Double) -> SceneObject {
        ratio == 0.0 || explosion.isZero() ? self : withWorld(world.withTranslation(world.translation() + explosion * ratio))
    }

    /// The bounding sphere's centre in world coordinates.
    func sphereCenter() -> Vec3 { world.transformPoint(objectSphereCenter) }

    /// ModelObject::get_instance_min_z(): the lowest point of the mesh in world coordinates.
    func minZ() -> Double {
        let row = world.linearRow(2)
        let offset = world.translation().z
        var lowest = Double.greatestFiniteMagnitude
        mesh.forEachOuterPoint { x, y, z in
            let height = row.x * Double(x) + row.y * Double(y) + row.z * Double(z) + offset
            if height < lowest { lowest = height }
        }
        return lowest
    }

    /// The nearest point where [ray] enters the mesh, in world coordinates,
    /// as the scene raycaster finds the volume under the mouse.
    /// Whether a corner of the mesh, through [clip] (the camera's projection
    /// times its view), falls inside [left]..[right] by [top]..[bottom] of a
    /// viewport [width] by [height] pixels, counted from the top left.
    func hasCornerInside(_ clip: [Double], _ width: Int, _ height: Int, _ left: Double, _ top: Double, _ right: Double, _ bottom: Double) -> Bool {
        let m = Matrix4.multiply(clip, world.elements())
        // iOS: the corners are read here as forEachCorner() reads them: a Swift
        // closure cannot return from the function, as Kotlin's inline one does.
        let vertices = mesh.vertices
        let stride = MeshFiles.floatsPerCorner
        for corner in 0..<mesh.cornerCount {
            let offset = corner * stride
            let x = Double(vertices[offset])
            let y = Double(vertices[offset + 1])
            let z = Double(vertices[offset + 2])
            let w = m[3] * x + m[7] * y + m[11] * z + m[15]
            if w <= 0.0 { continue }
            let screenX = ((m[0] * x + m[4] * y + m[8] * z + m[12]) / w + 1.0) * 0.5 * Double(width)
            let screenY = Double(height) - ((m[1] * x + m[5] * y + m[9] * z + m[13]) / w + 1.0) * 0.5 * Double(height)
            if screenX >= left && screenX <= right && screenY >= top && screenY <= bottom { return true }
        }
        return false
    }

    func raycast(_ ray: Line3) -> Vec3? {
        let toObject = world.inverse()
        let origin = toObject.transformPoint(ray.a)
        let direction = toObject.transformPoint(ray.b) - origin
        guard let (nearest, _) = firstHit(origin, direction) else { return nil }
        return world.transformPoint(origin + direction * nearest)
    }

    /// The nearest triangle the ray from [origin] along [direction] enters ahead
    /// of it, in the mesh's coordinates: the parameter along [direction] and the
    /// triangle, the first of the triangles as near.
    private func firstHit(_ origin: Vec3, _ direction: Vec3) -> (first: Double, second: Int)? {
        if let tree = mesh.tree { return tree.firstHit(origin, direction) }
        var nearest = Double.greatestFiniteMagnitude
        var nearestTriangle = -1
        let vertices = mesh.vertices
        let stride = MeshFiles.floatsPerCorner
        for corner in Swift.stride(from: 0, to: mesh.cornerCount, by: 3) {
            guard let t = rayTriangle(
                origin,
                direction,
                vertexAt(vertices, corner * stride),
                vertexAt(vertices, (corner + 1) * stride),
                vertexAt(vertices, (corner + 2) * stride)
            ) else { continue }
            if t < nearest {
                nearest = t
                nearestTriangle = corner / 3
            }
        }
        return nearestTriangle < 0 ? nil : (nearest, nearestTriangle)
    }

    /// MeshRaycaster::unproject_on_mesh(): the nearest point where [ray] meets
    /// the mesh above the bed (with [sinkingLimit]) and not [clipped], in world
    /// coordinates; none when an odd number of such hits is left, the nearest
    /// then being from inside the mesh. Hits as near as AABBMesh's are one.
    func unproject(_ ray: Line3, sinkingLimit: Bool, clipped: (Vec3) -> Bool) -> Vec3? {
        let toObject = world.inverse()
        let origin = toObject.transformPoint(ray.a)
        let direction = toObject.transformPoint(ray.b) - origin
        var hits: [Double] = []
        if let tree = mesh.tree {
            hits.append(contentsOf: tree.allHits(origin, direction))
        } else {
            let vertices = mesh.vertices
            let stride = MeshFiles.floatsPerCorner
            for corner in Swift.stride(from: 0, to: mesh.cornerCount, by: 3) {
                if let t = rayTriangle(
                    origin,
                    direction,
                    vertexAt(vertices, corner * stride),
                    vertexAt(vertices, (corner + 1) * stride),
                    vertexAt(vertices, (corner + 2) * stride)
                ) {
                    hits.append(t)
                }
            }
        }
        hits.sort()
        let distinct = hits.indices.filter { index in index == 0 || hits[index] - hits[index - 1] >= hitEpsilon }.map { hits[$0] }
        let points = distinct.map { world.transformPoint(origin + direction * $0) }
        let first = points.firstIndex { point in (!sinkingLimit || point.z >= sinkingZThreshold) && !clipped(point) } ?? -1
        if first < 0 || (points.count - first) % 2 != 0 { return nil }
        return points[first]
    }

    /// The nearest point where [ray] enters the mesh and the normal of the
    /// triangle there, in world coordinates (RaycastManager's hit, whose normal
    /// is that of the triangle transformed into the world).
    func raycastHit(_ ray: Line3) -> (first: Vec3, second: Vec3)? {
        let toObject = world.inverse()
        let origin = toObject.transformPoint(ray.a)
        let direction = toObject.transformPoint(ray.b) - origin
        guard let (nearest, triangle) = firstHit(origin, direction) else { return nil }
        let stride = MeshFiles.floatsPerCorner
        let v0 = vertexAt(mesh.vertices, triangle * 3 * stride)
        let v1 = vertexAt(mesh.vertices, (triangle * 3 + 1) * stride)
        let v2 = vertexAt(mesh.vertices, (triangle * 3 + 2) * stride)
        // NOTE: Anisotropic scale of transformation cause change of normal
        let w0 = world.transformPoint(v0)
        let normal = (world.transformPoint(v1) - w0).cross(world.transformPoint(v2) - w0).normalized()
        return (world.transformPoint(origin + direction * nearest), normal)
    }

    /// The points of the mesh's convex hull in world coordinates, which CameraUtils::create_hull2d() projects.
    func worldPoints() -> [Vec3] {
        var points: [Vec3] = []
        mesh.forEachOuterPoint { x, y, z in points.append(world.transformPoint(Vec3(x: Double(x), y: Double(y), z: Double(z)))) }
        return points
    }

    private func vertexAt(_ vertices: [Float], _ offset: Int) -> Vec3 {
        Vec3(x: Double(vertices[offset]), y: Double(vertices[offset + 1]), z: Double(vertices[offset + 2]))
    }
}

/// Moller-Trumbore: the parameter along [direction] where the ray from [origin] enters the triangle, or null.
internal func rayTriangle(_ origin: Vec3, _ direction: Vec3, _ v0: Vec3, _ v1: Vec3, _ v2: Vec3) -> Double? {
    let e1 = v1 - v0
    let e2 = v2 - v0
    let p = direction.cross(e2)
    let determinant = e1.dot(p)
    if determinant > -rayEpsilon && determinant < rayEpsilon { return nil }
    let inverse = 1.0 / determinant
    let t0 = origin - v0
    let u = t0.dot(p) * inverse
    if u < 0.0 || u > 1.0 { return nil }
    let q = t0.cross(e1)
    let v = direction.dot(q) * inverse
    if v < 0.0 || u + v > 1.0 { return nil }
    let t = e2.dot(q) * inverse
    return t > 0.0 ? t : nil
}

private let rayEpsilon = 1e-12

/// How OrcaSlicer colours a volume for rendering (3DScene.cpp).
internal enum VolumeColors {
    private static let fullyTransparentMaterialThreshold: Float = 0.1
    private static let fullBlackThreshold: Float = 0.2

    /// GLVolume::MODEL_HIDDEN_COL, which the assembly view's "Hide" draws a volume in.
    static let hidden = ColorRgba(red: 0, green: 0, blue: 0, alpha: 0.3)

    /// GLVolume::UNPRINTABLE_COLOR, which an object that is not printed is drawn in.
    private static let unprintable = ColorRgba(red: 0, green: 0, blue: 0, alpha: 0.5)

    /// The colours of the parts of an object (GLVolume of 3DScene.cpp).
    private static let modelModifier = ColorRgba(red: 1, green: 1, blue: 0, alpha: 0.6)
    private static let modelNegative = ColorRgba(red: 0.3, green: 0.3, blue: 0.3, alpha: 0.4)
    private static let supportEnforcer = ColorRgba(red: 0.3, green: 0.3, blue: 1, alpha: 0.4)
    private static let supportBlocker = ColorRgba(red: 1, green: 0.3, blue: 0.3, alpha: 0.4)

    // Precise Seam modifier colors. Center, Left and Right are deliberately close shades of one orange:
    // all three are strong modifiers, and distinct hues per mode would turn the scene into a rainbow.
    // The object list icons tell the modes apart.
    private static let preciseSeamCenter = ColorRgba(red: 1.0, green: 0.627, blue: 0.082, alpha: 0.6) // FFA015 - orange
    private static let preciseSeamLeft = ColorRgba(red: 1.0, green: 0.753, blue: 0.0, alpha: 0.6) // FFC000 - golden
    private static let preciseSeamRight = ColorRgba(red: 1.0, green: 0.514, blue: 0.0, alpha: 0.6) // FF8300 - dark orange
    private static let preciseSeamEnforced = ColorRgba(red: 0.412, green: 0.820, blue: 0.412, alpha: 0.6) // 69D169 - green
    private static let preciseSeamNeutral = ColorRgba(red: 0.655, green: 0.655, blue: 0.655, alpha: 0.6) // A7A7A7 - gray
    private static let preciseSeamBlocked = ColorRgba(red: 0.820, green: 0.412, blue: 0.412, alpha: 0.6) // D16969 - red

    /// color_from_model_volume(): a part prints in the filament's colour, the others in their own.
    static func of(_ type: VolumeType, _ color: ColorRgba) -> ColorRgba {
        switch type {
        case .part: color
        case .negative: modelNegative
        case .modifier: modelModifier
        case .supportBlocker: supportBlocker
        case .supportEnforcer: supportEnforcer
        case .preciseSeamCenter: preciseSeamCenter
        case .preciseSeamLeft: preciseSeamLeft
        case .preciseSeamRight: preciseSeamRight
        case .preciseSeamEnforced: preciseSeamEnforced
        case .preciseSeamNeutral: preciseSeamNeutral
        case .preciseSeamBlocked: preciseSeamBlocked
        }
    }

    /// GLVolume::set_render_color(): the filament colour, brightened when selected.
    static func render(_ color: ColorRgba, selected: Bool, printable: Bool = true) -> ColorRgba {
        if !printable {
            return selected ? brighten(unprintable) : unprintable
        }
        let base = adjustForRendering(color)
        return selected ? brighten(base) : base
    }

    /// adjust_color_for_rendering(): a clear colour keeps its hue, at the least
    /// opacity that still shows it; black is lifted so that the shading shows,
    /// the more the more translucent, as a dark translucent surface shows
    /// nothing through itself.
    static func adjustForRendering(_ color: ColorRgba) -> ColorRgba {
        let alpha = max(color.alpha, fullyTransparentMaterialThreshold)
        if color.red < fullBlackThreshold && color.green < fullBlackThreshold && color.blue < fullBlackThreshold {
            let grey = fullBlackThreshold + 0.3 * (1 - alpha)
            return ColorRgba(red: grey, green: grey, blue: grey, alpha: alpha)
        }
        return ColorRgba(red: color.red, green: color.green, blue: color.blue, alpha: alpha)
    }

    /// GLVolumeCollection::render()'s translucent_filament: a visible model
    /// part whose filament colour is partly transparent, which the transparent
    /// pass draws as its print would show, in premultiplied colour.
    static func translucentFilament(_ sceneObject: SceneObject) -> Bool {
        !sceneObject.hidden && !sceneObject.modifier && !sceneObject.overlay && sceneObject.color.alpha < 1
    }

    /// GLVolume::brighten_color(): lightness raised by 0.25 in HSL.
    static func brighten(_ color: ColorRgba) -> ColorRgba {
        let r = color.red
        let g = color.green
        let b = color.blue
        let max = Swift.max(r, g, b)
        let min = Swift.min(r, g, b)
        let lightness = (max + min) / 2
        var hue: Float = 0
        var saturation: Float = 0
        if max != min {
            let delta = max - min
            saturation = lightness > 0.5 ? delta / (2 - max - min) : delta / (max + min)
            let sector: Float
            switch max {
            case r: sector = (g - b) / delta + (g < b ? 6 : 0)
            case g: sector = (b - r) / delta + 2
            default: sector = (r - g) / delta + 4
            }
            hue = sector / 6
        }
        let l = Swift.min(lightness + 0.25, 1)
        if saturation == 0 { return ColorRgba(red: l, green: l, blue: l, alpha: color.alpha) }
        let q = l < 0.5 ? l * (1 + saturation) : l + saturation - l * saturation
        let p = 2 * l - q
        return ColorRgba(
            red: hueToRgb(p, q, hue + 1 / 3),
            green: hueToRgb(p, q, hue),
            blue: hueToRgb(p, q, hue - 1 / 3),
            alpha: color.alpha
        )
    }

    private static func hueToRgb(_ p: Float, _ q: Float, _ hue: Float) -> Float {
        var t = hue
        if t < 0 { t += 1 }
        if t > 1 { t -= 1 }
        if t < 1 / 6 { return p + (q - p) * 6 * t }
        if t < 1 / 2 { return q }
        if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
        return p
    }
}

/// Meshes already read, by file: moving an object changes its placement, not
/// its mesh. With [hulls], large meshes come with their convex hulls, which the
/// plate view measures them with.
///
/// iOS: with [drawn], the meshes are only drawn, and their corners are not kept once the GPU has them.
internal final class MeshCache: @unchecked Sendable {
    private let hulls: Bool
    private let drawn: Bool
    private let meshes = Mutex<[String: MeshData]>([:])

    init(hulls: Bool = false, drawn: Bool = false) {
        self.hulls = hulls
        self.drawn = drawn
    }

    private let smoothNormalsField = Atomic<Bool>(false)

    /// The realistic view's smooth normals; another value reads every mesh again.
    var smoothNormals: Bool {
        get { smoothNormalsField.load(ordering: .sequentiallyConsistent) }
        set {
            if smoothNormalsField.load(ordering: .sequentiallyConsistent) != newValue { meshes.withLock { $0.removeAll() } }
            smoothNormalsField.store(newValue, ordering: .sequentiallyConsistent)
        }
    }

    /// ConcurrentMap.getOrPut(): a mesh two threads read at once is read twice, and the first one kept.
    /// iOS: with [painted], the triangles without the paint of those meshes.
    subscript(path: String, painted: [String] = []) -> MeshData {
        get throws {
            let key = MeshCache.key(path, painted)
            if let mesh = meshes.withLock({ $0[key] }) { return mesh }
            let smooth = smoothNormals
            let read = { @Sendable [hulls] in
                painted.isEmpty
                    ? try MeshFiles.read(URL(filePath: path), smooth, hulls)
                    : try MeshFiles.readUnpainted(URL(filePath: path), painted.map { URL(filePath: $0) }, smooth)
            }
            let mesh = drawn ? MeshData(drawn: try read(), read) : try read()
            return meshes.withLock { meshes in
                if let existing = meshes[key] { return existing }
                meshes[key] = mesh
                return mesh
            }
        }
    }

    /// What [retain] knows a mesh by: its file, and those of the paint it is without.
    static func key(_ path: String, _ painted: [String] = []) -> String {
        ([path] + painted).joined(separator: "\n")
    }

    /// Forgets the meshes of objects no longer in the scene.
    func retain(_ paths: Set<String>) {
        meshes.withLock { meshes in meshes = meshes.filter { paths.contains($0.key) } }
    }
}

/// Reads what the engine wrote for the 3D view. Runs off the main thread.
internal enum SceneLoader {
    static func loadBed(_ plate: PlateDescription, _ smoothNormals: Bool = false) throws -> SceneBed {
        let geometry = plate.geometry
        // A picture two plate types share is read once.
        var logoImages: [String: TextureImage?] = [:]
        return SceneBed(
            plateTriangles: texturedTriangles(geometry.plateTriangles),
            excludeTriangles: flatPoints(geometry.excludeTriangles, groundZ),
            thinGridLines: flatPoints(geometry.thinGridLines, groundZGridline),
            boldGridLines: flatPoints(geometry.boldGridLines, groundZGridline),
            model: try geometry.bedModel.map { try MeshFiles.read(URL(filePath: $0.value), smoothNormals) },
            texture: geometry.bedTexture.flatMap { decodeTexture(URL(filePath: $0.value)) },
            buildVolume: { (box: Box3) in Box3(min: box.min, max: Vec3(x: box.max.x, y: box.max.y, z: geometry.printableHeight)) }(
                Box3.of(geometry.printableArea.map { Vec3(x: $0.x, y: $0.y, z: 0.0) })
            ),
            shape: geometry.buildVolumeShape,
            circle: geometry.circle,
            printableArea: geometry.printableArea,
            defaultBed: geometry.defaultBed,
            logos: geometry.bedLogos.compactMap { logo in
                // TexturePart::update_buffer(): the rectangle, mapped as init_model_from_poly() maps it.
                let corners = [
                    Point2(x: logo.x, y: logo.y),
                    Point2(x: logo.x + logo.width, y: logo.y),
                    Point2(x: logo.x + logo.width, y: logo.y + logo.height),
                    Point2(x: logo.x, y: logo.y + logo.height),
                ]
                let triangles = [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]
                // MutableMap.getOrPut(): a picture that could not be read is tried again.
                let image: TextureImage?
                if let cached = logoImages[logo.texture.value], let cached {
                    image = cached
                } else {
                    image = decodeTexture(URL(filePath: logo.texture.value))
                    logoImages[logo.texture.value] = .some(image)
                }
                return image.map { SceneBedLogo(kind: logo.kind, bedType: logo.bedType, image: $0, triangles: texturedTriangles(triangles)) }
            },
            imexZones: geometry.imexZones.map { zone in SceneImexZone(mode: zone.mode, kind: zone.kind, triangles: flatPoints(zone.triangles, groundZ)) },
            imexTheme: geometry.imexTheme,
            exclusionVolumes: exclusionVolumes(geometry.exclusionVolumes),
            gravityUp: geometry.gravityUp.map { Vec3(x: $0.x, y: $0.y, z: $0.z) }
        )
    }

    /// The printer's collision volumes as the plates draw them, null for none.
    ///
    /// iOS: Kotlin's expression in loadBed(), which the compiler takes too long to check there.
    private static func exclusionVolumes(_ volumes: [ExclusionVolume]) -> SceneExclusionVolumes? {
        if volumes.isEmpty { return nil }
        // init_model_from_polygons() of the floor regions at GROUND_Z + 0.01, the
        // border regions at GROUND_Z + 0.018, and the nozzles' borders at GROUND_Z + 0.026.
        return SceneExclusionVolumes(
            floor: flatPoints(volumes.filter(\.floor).flatMap(\.cap), groundZ + 0.01),
            ribbons: flatPoints(volumes.flatMap(\.ribbon), groundZ + 0.018),
            owners: volumes.filter { !$0.ownerBorder.isEmpty }.map { (first: $0.extruder, second: flatPoints($0.ownerBorder, groundZ + 0.026)) },
            volumes: volumes
        )
    }

    /// One copy of an object as the scene draws it: the object's mesh with the
    /// copy's transformation, which every copy of an object shares
    /// (ModelObject::instances).
    /// One part of an object as the scene draws it: its mesh, inside the copy.
    /// iOS: without the triangles of the [painted] meshes, as loadObject().
    static func loadPart(
        _ index: Int, _ part: ObjectPart, _ instance: PlateInstance, _ color: ColorRgba, _ meshes: MeshCache, painted: [String] = []
    ) throws -> SceneObject {
        let world = Affine3(instance.inspection.placement.columns) * Affine3(part.placement.columns)
        let mesh = try meshes[part.mesh.value, painted]
        return SceneObject(
            index: index,
            key: part.mesh.value,
            mesh: mesh,
            world: world,
            color: VolumeColors.of(part.type, color),
            sphereCenter: mesh.bounds.center(),
            sphereRadius: 0.5 * mesh.bounds.maxSize(),
            autoDrop: instance.autoDrop,
            printable: instance.printable,
            partlyInside: instance.inspection.fit == .partlyOutside,
            modifier: part.type != .part
        )
    }

    static func loadObject(
        _ index: Int, _ plateObject: PlateObject, _ instance: PlateInstance, _ color: ColorRgba, _ meshes: MeshCache, painted: [String] = []
    ) throws -> SceneObject {
        let inspection = instance.inspection
        let world = Affine3(inspection.placement.columns)
        let sphere = inspection.boundingSphere
        return SceneObject(
            index: index,
            key: inspection.mesh.value,
            mesh: try meshes[inspection.mesh.value, painted],
            world: world,
            color: color,
            sphereCenter: world.inverse().transformPoint(Vec3(x: sphere.center.x, y: sphere.center.y, z: sphere.center.z)),
            sphereRadius: sphere.radius,
            autoDrop: instance.autoDrop,
            printable: instance.printable,
            partlyInside: inspection.fit == .partlyOutside
        )
    }

    /// The triangles of an object painted with one filament
    /// (GLGizmoMmuSegmentation): the engine writes them as a mesh of their own,
    /// which the view draws over the object in that filament's colour.
    static func loadPaintedMesh(
        _ index: Int,
        _ painted: PaintedMesh,
        _ instance: PlateInstance,
        _ color: ColorRgba,
        _ meshes: MeshCache,
        /// The part the triangles lie on; null for the object's own mesh.
        _ part: ObjectPart? = nil
    ) throws -> SceneObject {
        let placement = Affine3(instance.inspection.placement.columns)
        let world = part.map { placement * Affine3($0.placement.columns) } ?? placement
        let mesh = try meshes[painted.mesh.value]
        return SceneObject(
            index: index,
            key: painted.mesh.value,
            mesh: mesh,
            world: world,
            color: color,
            sphereCenter: mesh.bounds.center(),
            sphereRadius: 0.5 * mesh.bounds.maxSize(),
            autoDrop: instance.autoDrop,
            printable: instance.printable,
            overlay: true,
            partlyInside: instance.inspection.fit == .partlyOutside,
            paintedOn: part?.mesh.value ?? instance.inspection.mesh.value
        )
    }

    /// GLVolumeCollection::load_wipe_tower_preview(): the tower is a box as wide
    /// and deep as the engine reports, standing on the plate at its front left
    /// corner, turned by wipe_tower_rotation_angle and drawn half transparent.
    /// The desktop app stripes it with the colour of every filament printed on
    /// the plate; one volume takes the colour of the first, since the scene
    /// moves a volume as a whole.
    /// The wipe tower's volumes, which move together. GLVolumeCollection::
    /// load_wipe_tower_preview(): before the plate is sliced, a box as deep as
    /// the tower in a stripe per filament the plate prints with, front to
    /// back, each in its filament's colour (the first's for a filament without
    /// one); load_real_wipe_tower_preview(): once it is sliced, the tower the
    /// slice built, with its ribs and brim, in the first filament's colour.
    static func loadWipeTower(
        _ tower: WipeTower,
        _ colors: [ColorRgba],
        _ built: ScenePath? = nil,
        _ origin: Point2 = Point2(x: 0.0, y: 0.0),
        _ smoothNormals: Bool = false
    ) throws -> [SceneObject] {
        if built == nil && tower.depth < wipeTowerMinDepth { return [] }
        let height = tower.height == 0.0 ? wipeTowerMinHeight : tower.height
        let world = Affine3.assemble(
            Vec3(x: tower.x + origin.x, y: tower.y + origin.y, z: 0.0),
            Vec3(x: 0.0, y: 0.0, z: tower.rotation * (Double.pi / 180)),
            Vec3(x: 1.0, y: 1.0, z: 1.0)
        )
        let colorOf = { (filament: Int) -> ColorRgba in colors.getOrNull(filament - 1) ?? colors.first ?? wipeTowerFallback }
        let volume = { (key: String, mesh: MeshData, color: ColorRgba) -> SceneObject in
            var color = color
            color.alpha = wipeTowerAlpha
            return SceneObject(
                index: wipeTowerIndex,
                key: key,
                mesh: mesh,
                world: world,
                color: color,
                sphereCenter: mesh.bounds.center(),
                sphereRadius: 0.5 * mesh.bounds.maxSize(),
                transparent: true
            )
        }
        if let built, let mesh = try? MeshFiles.read(URL(filePath: built.value), smoothNormals) {
            return [volume(built.value, mesh, colorOf(tower.filaments.first ?? 1))]
        }
        let stripes = tower.filaments.count
        return try tower.filaments.enumerated().map { stripe, filament in
            let depth = tower.depth / Double(stripes)
            let mesh = try MeshFiles.fromIndexed(
                boxPositions(tower.width, depth, height, front: tower.depth * Double(stripe) / Double(stripes)),
                boxTriangles,
                smooth: smoothNormals
            )
            return volume("wipe-tower:\(tower.width):\(tower.depth):\(height):\(stripe)/\(stripes)", mesh, colorOf(filament))
        }
    }

    /// make_cube(): a box standing at the origin, or moved back by [front].
    private static func boxPositions(_ width: Double, _ depth: Double, _ height: Double, front: Double = 0.0) -> [Float] {
        let x = Float(width)
        let y0 = Float(front)
        let y1 = Float(front + depth)
        let z = Float(height)
        return [
            0, y0, 0, x, y0, 0, x, y1, 0, 0, y1, 0,
            0, y0, z, x, y0, z, x, y1, z, 0, y1, z,
        ]
    }

    /// GlVertexArray.floatBuffer() of the points: a Swift array is the buffer.
    private static func flatPoints(_ points: [Point2], _ z: Float) -> [Float] {
        (0..<points.count * 3).map { index in
            let point = points[index / 3]
            switch index % 3 {
            case 0: return Float(point.x)
            case 1: return Float(point.y)
            default: return z
            }
        }
    }

    /// init_model_from_poly() in 3DBed.cpp: texture coordinates span the
    /// triangles' bounding box, with v running downwards so the texture's top
    /// row lies at the back of the plate.
    private static func texturedTriangles(_ points: [Point2]) -> [Float] {
        if points.isEmpty { return [] }
        let minX = points.map(\.x).min()!
        let minY = points.map(\.y).min()!
        let sizeX = points.map(\.x).max()! - minX
        let sizeY = points.map(\.y).max()! - minY
        if sizeX <= 0.0 || sizeY <= 0.0 { return [] }
        return (0..<points.count * 5).map { index in
            let point = points[index / 5]
            switch index % 5 {
            case 0: return Float(point.x)
            case 1: return Float(point.y)
            case 2: return logoZ
            case 3: return Float((point.x - minX) / sizeX)
            default: return Float(-(point.y - minY) / sizeY)
            }
        }
    }

    /// Decodes without premultiplying: OrcaSlicer's printbed shader blends straight alpha.
    /// iOS: ImageIO decodes, and vImage converts to RGBA bytes with straight alpha, rows from the top,
    /// as Android's ARGB_8888 bitmap copies its pixels.
    private static func decodeTexture(_ file: URL) -> TextureImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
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
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        rgba.withUnsafeMutableBytes { pixels in
            guard let destination = pixels.baseAddress, let data = buffer.data else { return }
            for row in 0..<height {
                memcpy(destination + row * width * 4, data + row * buffer.rowBytes, width * 4)
            }
        }
        return TextureImage(width: width, height: height, rgba: rgba)
    }
}

/// Model.hpp: a volume this far below the plate counts as sinking.
private let sinkingZThreshold = -0.001

/// AABBMesh::query_ray_hits(): hits closer than this along the ray are the same.
private let hitEpsilon = 1e-9
