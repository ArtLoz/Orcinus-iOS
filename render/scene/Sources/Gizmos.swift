// Port of :render:scene Gizmos.kt of the Android version.

import CoreModel
import Foundation

/// OrcaSlicer's gizmos that the plate view shows on the selected object (GLGizmosManager::EType).
public enum PlateGizmo: Hashable, Sendable, CaseIterable {
    case move
    case rotate
    case scale
    case layOnFace
}

/// A line drawn with glLineStipple(1, 0x0FFF), as OrcaSlicer's gizmos draw
/// their connections: 12 pixels drawn and 4 skipped, `pixel` millimetres each,
/// as GL_LINES segments.
func dashedSegments(_ from: Vec3, _ to: Vec3, _ pixel: Double) -> [Float] {
    let dash = 12.0 * pixel
    let gap = 4.0 * pixel
    let length = (to - from).norm()
    if length == 0.0 || dash <= 0.0 { return [] }
    let direction = (to - from) / length
    var points: [Float] = []
    var start = 0.0
    while start < length {
        let end = min(start + dash, length)
        for point in [from + direction * start, from + direction * end] {
            points.append(Float(point.x))
            points.append(Float(point.y))
            points.append(Float(point.z))
        }
        start = end + gap
    }
    return points
}

/// A gizmo as one frame draws it, in world coordinates.
final class GizmoFrame: @unchecked Sendable {
    let lines: [GizmoLines]
    let grabbers: [GizmoGrabber]
    /// Translucent faces drawn in object coordinates with `facesWorld`.
    let faces: [GizmoFace]
    let facesWorld: Affine3
    /// Drawn first, over the scene without its depth unless `overlayDepth`: the cut gizmo's section and its outline.
    let overlay: [GizmoFace]
    let overlayDepth: Bool
    /// Meshes drawn into the scene with its depth before the rest: the cut gizmo's connectors.
    let sceneMeshes: [GizmoMesh]
    /// Translucent faces drawn into the scene, hidden where the objects stand
    /// in front of them, from both sides, in `sceneFacesWorld`: the cut plane.
    let sceneFaces: [GizmoFace]
    let sceneFacesWorld: Affine3
    /// Lines in the world drawn into the scene, hidden where the objects stand in front of them: a painting tool's height range.
    let sceneLines: [GizmoLines]
    /// gouraud_light's emission_factor for the grabbers.
    let emission: Float
    /// Meshes drawn over the scene after its depth is cleared, from both sides,
    /// each with its own emission: the measuring tool's features.
    let meshes: [GizmoMesh]

    init(
        lines: [GizmoLines],
        grabbers: [GizmoGrabber],
        faces: [GizmoFace] = [],
        facesWorld: Affine3 = Affine3(),
        overlay: [GizmoFace] = [],
        overlayDepth: Bool = false,
        sceneMeshes: [GizmoMesh] = [],
        sceneFaces: [GizmoFace] = [],
        sceneFacesWorld: Affine3 = Affine3(),
        sceneLines: [GizmoLines] = [],
        emission: Float = 0.1,
        meshes: [GizmoMesh] = []
    ) {
        self.lines = lines
        self.grabbers = grabbers
        self.faces = faces
        self.facesWorld = facesWorld
        self.overlay = overlay
        self.overlayDepth = overlayDepth
        self.sceneMeshes = sceneMeshes
        self.sceneFaces = sceneFaces
        self.sceneFacesWorld = sceneFacesWorld
        self.sceneLines = sceneLines
        self.emission = emission
        self.meshes = meshes
    }
}

/// GL_TRIANGLES of one colour, x, y, z per corner.
final class GizmoFace: @unchecked Sendable {
    let triangles: [Float]
    let color: ColorRgba

    init(_ triangles: [Float], _ color: ColorRgba) {
        self.triangles = triangles
        self.color = color
    }
}

/// GL_LINES segments of one colour; `width` is in device pixels.
final class GizmoLines: @unchecked Sendable {
    let segments: [Float]
    let color: ColorRgba
    let width: Float

    init(segments: [Float], color: ColorRgba, width: Float) {
        self.segments = segments
        self.color = color
        self.width = width
    }
}

/// A grabber mesh placed in the world.
final class GizmoGrabber: @unchecked Sendable {
    let world: Affine3
    let color: ColorRgba
    let shape: GrabberShape

    init(_ world: Affine3, _ color: ColorRgba, _ shape: GrabberShape = GrabberShape.cone) {
        self.world = world
        self.color = color
        self.shape = shape
    }
}

enum GrabberShape: Hashable, Sendable, CaseIterable { case cone, cube, sphere }

/// A mesh of a gizmo placed in the world; `key` names it for the GPU. `emission` nil takes the frame's.
final class GizmoMesh: @unchecked Sendable {
    let key: String
    let mesh: MeshData
    let world: Affine3
    let color: ColorRgba
    let emission: Float?

    init(_ key: String, _ mesh: MeshData, _ world: Affine3, _ color: ColorRgba, emission: Float? = nil) {
        self.key = key
        self.mesh = mesh
        self.world = world
        self.color = color
        self.emission = emission
    }
}

enum GizmoColors {
    // ColorRGBA::X(), Y(), Z() in libslic3r/Color.hpp: GLGizmoBase::AXES_COLOR.
    static let axes = [
        ColorRgba(red: 255 / 255, green: 60 / 255, blue: 91 / 255),
        ColorRgba(red: 100 / 255, green: 200 / 255, blue: 24 / 255),
        ColorRgba(red: 47 / 255, green: 136 / 255, blue: 233 / 255),
    ]

    // GLGizmoBase::AXES_HOVER_COLOR
    static let axesHover = [
        axes[0].scaled(1.2, 1.4, 1.4),
        axes[1].scaled(1.2, 1.2, 1.2),
        axes[2].scaled(1.2, 1.2, 1.2),
    ]

    // GLGizmoBase::DEFAULT_DRAG_COLOR
    static let drag = ColorRgba(red: 1, green: 1, blue: 1)

    // The grey of GLGizmoRotate's grabber connection while nothing is dragged.
    static let rotateConnection = ColorRgba(red: 0.6, green: 0.6, blue: 0.6)

    // GLGizmoEmboss and GLGizmoSVG::on_init(): the highlight colour of their rotation ring.
    static let textRotate = ColorRgba(red: 0.6, green: 0.6, blue: 0.6, alpha: 0.3)

    // GLGizmoBase::GRABBER_HOVER_COL, a grabber's own colour while it is held.
    static let grabberHover = ColorRgba(red: 0.863, green: 0.125, blue: 0.063)

    // GLGizmoBase::FLATTEN_COLOR and FLATTEN_HOVER_COLOR
    static let flatten = ColorRgba(red: 0.96, green: 0.93, blue: 0.93, alpha: 0.5)
    static let flattenHover = ColorRgba(red: 1, green: 1, blue: 1, alpha: 0.75)

    // GLGizmoBase::GRABBER_UNIFORM_COL and GRABBER_UNIFORM_HOVER_COL
    static let uniform = ColorRgba(red: 0, green: 1, blue: 1)
    static let uniformHover = ColorRgba(red: 0, green: 0.7, blue: 0.7)

    // GLVolume::NEUTRAL_COLOR: the unpainted facets of the object a painting
    // gizmo of supports, the seam or fuzzy skin draws.
    static let neutral = ColorRgba(red: 0.8, green: 0.8, blue: 0.8)

    // TriangleSelectorGUI::enforcers_color and blockers_color, which the
    // painting gizmos of supports, the seam and fuzzy skin paint with.
    static let enforcers = ColorRgba(red: 0.5, green: 1, blue: 0.5)
    static let blockers = ColorRgba(red: 1, green: 0.5, blue: 0.5)

    // GLGizmoTextureDisplacement::m_paint_overlay_glmodel's green, over the
    // object's neutral grey as the overlay's 0.38 alpha blends it.
    static let textureDisplacement = ColorRgba(
        red: 0.16 * 0.38 + 0.5 * 0.62,
        green: 0.79 * 0.38 + 0.5 * 0.62,
        blue: 0.35 * 0.38 + 0.5 * 0.62
    )
}

// GizmoColors' own extension.
private extension ColorRgba {
    func scaled(_ r: Float, _ g: Float, _ b: Float) -> ColorRgba { ColorRgba(red: red * r, green: green * g, blue: blue * b, alpha: alpha) }
}

/// GLGizmoBase::Grabber meshes: its_make_cone(1, 1, PI / 18), apex up the Z axis, and a unit cube about the origin.
enum GrabberMeshes {
    static let cube: MeshData = {
        // its_make_cube(1, 1, 1) translated by -0.5.
        let corners: [Float] = [1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1]
        let indices = [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 0, 4, 7, 0, 7, 1, 1, 7, 6, 1, 6, 2, 2, 6, 5, 2, 5, 3, 4, 0, 3, 4, 3, 5]
        return try! MeshFiles.fromIndexed(corners.map { $0 - 0.5 }, indices)
    }()

    /// its_make_sphere(1, PI / 12): GLGizmoCut3D's sphere grabber.
    static let sphere: MeshData = {
        let fa = Double.pi / 12.0
        let sectorCount = ceil(2.0 * Double.pi / fa).toInt()
        let stackCount = ceil(Double.pi / fa).toInt()
        let sectorStep = 2.0 * Double.pi / Double(sectorCount)
        let stackStep = Double.pi / Double(stackCount)
        var positions: [Float] = []
        for i in 0...stackCount {
            // from pi/2 to -pi/2
            let stackAngle = 0.5 * Double.pi - stackStep * Double(i)
            let xy = cos(stackAngle)
            let z = sin(stackAngle)
            if i == 0 || i == stackCount {
                positions += [Float(xy), 0, Float(z)]
            } else {
                for j in 0..<sectorCount {
                    let sectorAngle = sectorStep * Double(j)
                    positions += [Float(xy * cos(sectorAngle)), Float(xy * sin(sectorAngle)), Float(z)]
                }
            }
        }
        var indices: [Int] = []
        for i in 0..<stackCount {
            // Beginning of current stack, and of the next one.
            var k1 = i == 0 ? 0 : 1 + (i - 1) * sectorCount
            let k1First = k1
            var k2 = i == 0 ? 1 : k1 + sectorCount
            let k2First = k2
            for j in 0..<sectorCount {
                // 2 triangles per sector excluding first and last stacks
                var k1Next = k1
                var k2Next = k2
                if i != 0 {
                    k1Next = j + 1 == sectorCount ? k1First : k1 + 1
                    indices += [k1, k2, k1Next]
                }
                if i + 1 != stackCount {
                    k2Next = j + 1 == sectorCount ? k2First : k2 + 1
                    indices += [k1Next, k2, k2Next]
                }
                k1 = k1Next
                k2 = k2Next
            }
        }
        return try! MeshFiles.fromIndexed(positions, indices)
    }()

    static let cone: MeshData = {
        let fa = Double.pi / 18.0
        var positions: [Float] = [0, 0, 0, 0, 0, 1]
        var indices: [Int] = []
        var i = 0
        var angle = 0.0
        while angle < 2 * Double.pi {
            positions.append(Float(cos(angle)))
            positions.append(Float(sin(angle)))
            positions.append(0)
            if angle > 0.0 {
                indices += [0, i + 2, i + 1]
                indices += [1, i + 1, i + 2]
            }
            i += 1
            angle += fa
        }
        indices += [0, 2, i + 1]
        indices += [1, i + 1, 2]
        return try! MeshFiles.fromIndexed(positions, indices)
    }()
}

/// GLGizmoMove3D: an arrow per axis beyond the selection's bounding box, joined
/// to its centre by a dashed line. `pixel` is the size in millimetres of one
/// desktop pixel at the camera target, which OrcaSlicer's gizmo sizes are in.
/// The box and the axes are those of the current reference system: `box` in
/// the coordinates `frame` turns into the world's (the world's own, or the
/// copy's rotation for "Object coordinates"), and `crossMark` the copy's
/// placement, whose origin render_cross_mark() marks in object coordinates.
/// `axes` are the grabbers enabled: not Z for the wipe tower (data_changed()).
final class MoveGizmo: @unchecked Sendable {
    private let pixel: Double
    private let frame: Affine3
    private let crossMark: Affine3?
    let axes: [Int]
    private let localCenter: Vec3
    let center: Vec3
    private let halfSize: Vec3

    init(_ box: Box3, pixel: Double, frame: Affine3 = Affine3(), crossMark: Affine3? = nil, axes: [Int] = [0, 1, 2]) {
        self.pixel = pixel
        self.frame = frame
        self.crossMark = crossMark
        self.axes = axes
        localCenter = box.center()
        center = frame.transformPoint(localCenter)
        halfSize = box.size() * 0.5
    }

    /// Where the grabber of `axis` stands.
    func grabberCenter(_ axis: Int) -> Vec3 {
        let space = Self.spaceSize * pixel
        let local = switch axis {
        case 0: localCenter + Vec3(x: halfSize.x + space, y: 0.0, z: 0.0)
        case 1: localCenter + Vec3(x: 0.0, y: halfSize.y + space, z: 0.0)
        default: localCenter + Vec3(x: 0.0, y: 0.0, z: halfSize.z + space)
        }
        return frame.transformPoint(local)
    }

    /// GLGizmoBase::Grabber::render() with the PosZ extension: a cone pointing along the axis.
    func grabberWorld(_ axis: Int) -> Affine3 {
        let `extension` = 0.75 * Self.fixedGrabberSize * pixel
        return Affine3().translated(grabberCenter(axis)) * frame *
            Affine3.assemble(Vec3.zero, Self.grabberAngles[axis], Vec3(x: 0.75 * `extension`, y: 0.75 * `extension`, z: 2.0 * `extension`))
    }

    /// The grabber's tip, for touching it.
    func grabberTip(_ axis: Int) -> Vec3 { grabberWorld(axis).transformPoint(Vec3.unitZ) }

    /// GLGizmoMove3D::on_render(); `dragged` is the axis being dragged.
    func frame(dragged: Int?, pixelScale: Float) -> GizmoFrame {
        GizmoFrame(
            lines: axes.map { axis in
                // glLineWidth(hover ? 2 : 1.5) with a dashed line.
                GizmoLines(
                    segments: dashedSegments(center, grabberCenter(axis), pixel),
                    color: GizmoColors.axes[axis],
                    width: (dragged != nil ? 2 : 1.5) * pixelScale
                )
            } + crossMarkLines(pixelScale),
            grabbers: axes.map { axis in
                GizmoGrabber(grabberWorld(axis), axis == dragged ? GizmoColors.axesHover[axis] : GizmoColors.axes[axis])
            }
        )
    }

    /// GLGizmoBase::render_cross_mark(Vec3f::Zero(), true) in the copy's
    /// coordinates: a line from its origin along each of its axes, 4 of its
    /// millimetres long.
    private func crossMarkLines(_ pixelScale: Float) -> [GizmoLines] {
        guard let placement = crossMark else { return [] }
        let origin = placement.translation()
        return (0..<3).map { axis in
            let local = switch axis {
            case 0: Vec3(x: Self.crossMarkLength, y: 0.0, z: 0.0)
            case 1: Vec3(x: 0.0, y: Self.crossMarkLength, z: 0.0)
            default: Vec3(x: 0.0, y: 0.0, z: Self.crossMarkLength)
            }
            let end = placement.transformPoint(local)
            return GizmoLines(
                segments: [Float(origin.x), Float(origin.y), Float(origin.z), Float(end.x), Float(end.y), Float(end.z)],
                color: GizmoColors.axes[axis],
                width: pixelScale
            )
        }
    }

    // render_cross_mark()'s half_length.
    private static let crossMarkLength = 4.0

    /// GLGizmoMove3D::calc_projection(): how far from `start`, the grabber's
    /// position when the drag began, the point of `ray` nearest to it lies
    /// along the direction from `startCenter`, the box centre then.
    static func projection(_ start: Vec3, _ startCenter: Vec3, _ ray: Line3) -> Double {
        let startingVec = start - startCenter
        if startingVec.norm() == 0.0 { return 0.0 }
        let direction = ray.unitVector()
        let intersection = ray.a + direction * (start - ray.a).dot(direction)
        return (intersection - start).dot(startingVec.normalized())
    }

    // GLGizmoBase::Grabber::FixedGrabberSize, and the space GLGizmoMove3D leaves beyond the box.
    static let fixedGrabberSize = 16.0
    static let spaceSize = 20.0

    // GLGizmoMove3D::on_init(): the X arrow turns about Y, the Y arrow about X.
    private static let grabberAngles = [Vec3(x: 0.0, y: 0.5 * Double.pi, z: 0.0), Vec3(x: -0.5 * Double.pi, y: 0.0, z: 0.0), Vec3.zero]
}

/// GLGizmoRotate3D: a ring per axis around the selection's bounding sphere,
/// each with a grabber. `pixel` is the size in millimetres of one desktop pixel
/// at the camera target. The rings lie along the world's axes, or along those
/// of `orientation` (m_orient_matrix of a ring in local coordinates).
final class RotateGizmo: @unchecked Sendable {
    let center: Vec3
    private let pixel: Double
    private let orientation: Affine3
    // GLGizmoRotate::init_data_from_selection(): Offset is in millimetres.
    let radius: Double

    init(_ center: Vec3, _ sphereRadius: Double, pixel: Double, orientation: Affine3 = Affine3()) {
        self.center = center
        self.pixel = pixel
        self.orientation = orientation
        radius = Self.offset + sphereRadius
    }

    /// GLGizmoRotate::local_transform() in world coordinates: the ring of `axis` lies in its XY plane.
    func ringMatrix(_ axis: Int) -> Affine3 { Affine3().translated(center) * orientation * Self.localRotations[axis] }

    /// The grabber of `axis` turned by `angle`: GLGizmoRotate::on_render().
    func grabberBase(_ axis: Int, _ angle: Double) -> Affine3 {
        let distance = radius * (1.0 + Self.grabberOffset)
        return ringMatrix(axis) *
            Affine3.assemble(Vec3(x: cos(angle) * distance, y: sin(angle) * distance, z: 0.0), Vec3(x: 0.0, y: 0.0, z: angle), Vec3(x: 1.0, y: 1.0, z: 1.0))
    }

    /// The grabber's ends along its cones, for touching it.
    func grabberEnds(_ axis: Int, _ angle: Double) -> (first: Vec3, second: Vec3) {
        let base = grabberBase(axis, angle)
        let reach = 3.5 * `extension`()
        return (base.transformPoint(Vec3(x: 0.0, y: reach, z: 0.0)), base.transformPoint(Vec3(x: 0.0, y: -reach, z: 0.0)))
    }

    /// GLGizmoRotate3D::on_render(): every ring, or only the one being dragged
    /// with its scale, snap radii, reference radius, and the arc of `angle`.
    func frame(dragged: Int?, angle: Double, pixelScale: Float) -> GizmoFrame {
        var lines: [GizmoLines] = []
        var grabbers: [GizmoGrabber] = []
        let width = (dragged != nil ? 2 : 1.5) * pixelScale
        for axis in 0..<3 {
            if dragged != nil && dragged != axis { continue }
            let ring = ringMatrix(axis)
            let axisAngle = dragged == axis ? angle : 0.0
            let color = dragged != nil ? GizmoColors.drag : GizmoColors.axes[axis]
            lines.append(GizmoLines(segments: ring.segments(circle()), color: color, width: width))
            if dragged != nil {
                lines.append(GizmoLines(segments: ring.segments(scale() + snapRadii() + referenceRadius()), color: color, width: width))
                if axisAngle > 0.0 { lines.append(GizmoLines(segments: ring.segments(angleArc(axisAngle)), color: GizmoColors.axes[axis], width: width)) }
            }
            let grabberDistance = radius * (1.0 + Self.grabberOffset)
            let grabberCenter = Vec3(x: cos(axisAngle) * grabberDistance, y: sin(axisAngle) * grabberDistance, z: 0.0)
            lines.append(
                GizmoLines(
                    segments: ring.segments([Vec3.zero, grabberCenter]),
                    color: dragged != nil ? GizmoColors.drag : GizmoColors.rotateConnection,
                    width: width
                )
            )
            grabbers += grabber(axis, axisAngle, dragged == axis ? GizmoColors.axesHover[axis] : GizmoColors.axes[axis])
        }
        return GizmoFrame(lines: lines, grabbers: grabbers)
    }

    /// The rotation ring of the text and SVG tools (m_rotate_gizmo of
    /// GLGizmoEmboss and GLGizmoSVG): the Z ring alone, its grabber at `angle`
    /// from the ring's X (up at rest), in the tools' grey, white while it is
    /// `dragging` with the scale, the snap radii, the reference radius and the
    /// arc of the angle in that grey, and its grabber in the hover colour.
    func textFrame(dragging: Bool, angle: Double, pixelScale: Float) -> GizmoFrame {
        let ring = ringMatrix(Self.z)
        let width = (dragging ? 2 : 1.5) * pixelScale
        let color = dragging ? GizmoColors.drag : GizmoColors.textRotate
        var lines: [GizmoLines] = []
        lines.append(GizmoLines(segments: ring.segments(circle()), color: color, width: width))
        if dragging {
            lines.append(GizmoLines(segments: ring.segments(scale() + snapRadii() + referenceRadius()), color: color, width: width))
            if angle > 0.0 { lines.append(GizmoLines(segments: ring.segments(angleArc(angle)), color: GizmoColors.textRotate, width: width)) }
        }
        let grabberDistance = radius * (1.0 + Self.grabberOffset)
        let grabberCenter = Vec3(x: cos(angle) * grabberDistance, y: sin(angle) * grabberDistance, z: 0.0)
        lines.append(
            GizmoLines(
                segments: ring.segments([Vec3.zero, grabberCenter]),
                color: dragging ? GizmoColors.drag : GizmoColors.rotateConnection,
                width: width
            )
        )
        return GizmoFrame(lines: lines, grabbers: grabber(Self.z, angle, dragging ? GizmoColors.grabberHover : GizmoColors.textRotate))
    }

    /// GLGizmoRotate::on_dragging(): the angle of the point of `ray` in the
    /// ring's plane, measured from the ring's X axis and snapped to the coarse
    /// regions near the centre or the scale at the rim.
    func dragAngle(_ axis: Int, _ ray: Line3) -> Double {
        let position = mousePositionInLocalPlane(axis, ray)
        let length = hypot(position.x, position.y)
        if length == 0.0 { return 0.0 }
        var theta = acos(min(max(position.x / length, -1.0), 1.0))
        if position.y / length < 0.0 { theta = 2.0 * Double.pi - theta }
        let coarseIn = radius / 3.0
        let fineOut = radius + radius * Self.scaleLongTooth
        // Math.round() rounds a half up; rounded() rounds it away from zero, the same for a theta, which is never below 0.
        if length >= coarseIn && length <= 2.0 * coarseIn {
            let step = 2.0 * Double.pi / Double(Self.snapRegionsCount)
            theta = step * (theta / step).rounded()
        } else if length >= radius && length <= fineOut {
            let step = 2.0 * Double.pi / Double(Self.scaleStepsCount)
            theta = step * (theta / step).rounded()
        }
        return theta == 2.0 * Double.pi ? 0.0 : theta
    }

    /// GLGizmoRotate::mouse_position_in_local_plane() in world coordinates.
    private func mousePositionInLocalPlane(_ axis: Int, _ ray: Line3) -> Vec3 {
        let toPlane = Self.planeRotations[axis] * orientation.inverse()
        let toLocal = toPlane * Affine3().translated(-center)
        let a = toLocal.transformPoint(ray.a)
        let b = toLocal.transformPoint(ray.b)
        let vector = b - a
        if abs(vector.z) < Self.epsilon {
            // The ray is parallel to the plane of the ring.
            if abs(vector.y) > 1.0 - Self.epsilon { return Vec3.unitX }
            let world = a.x >= 0.0 ? ray.a - center : ray.b - center
            return toPlane.transformPoint(world)
        }
        return Line3(a: a, b: b).intersectPlane(0.0)
    }

    private func `extension`() -> Double { 0.75 * MoveGizmo.fixedGrabberSize * pixel }

    /// GLGizmoBase::Grabber::render() with the PosY and NegY extensions: a cube with a cone to each side.
    private func grabber(_ axis: Int, _ angle: Double, _ color: ColorRgba) -> [GizmoGrabber] {
        let base = grabberBase(axis, angle)
        let size = MoveGizmo.fixedGrabberSize * pixel
        let `extension` = self.extension()
        let coneScale = Vec3(x: 0.75 * `extension`, y: 0.75 * `extension`, z: 3.0 * `extension`)
        return [
            GizmoGrabber(base * Affine3.assemble(Vec3.zero, Vec3.zero, Vec3(x: size, y: size, z: size)), color, GrabberShape.cube),
            GizmoGrabber(base * Affine3.assemble(Vec3(x: 0.0, y: 2.0 * `extension`, z: 0.0), Vec3(x: -0.5 * Double.pi, y: 0.0, z: 0.0), coneScale), color),
            GizmoGrabber(base * Affine3.assemble(Vec3(x: 0.0, y: -2.0 * `extension`, z: 0.0), Vec3(x: 0.5 * Double.pi, y: 0.0, z: 0.0), coneScale), color),
        ]
    }

    /// render_circle(): a loop of ScaleStepsCount points.
    private func circle() -> [Vec3] {
        (0..<Self.scaleStepsCount).flatMap { i in
            [onRing(Double(i) * Self.scaleStepRad, radius), onRing(Double(i + 1) * Self.scaleStepRad, radius)]
        }
    }

    /// render_scale(): a long tooth every ScaleLongEvery steps.
    private func scale() -> [Vec3] {
        let outLong = radius + radius * Self.scaleLongTooth
        let outShort = radius * (1.0 + 0.5 * Self.scaleLongTooth)
        return (0..<Self.scaleStepsCount).flatMap { i in
            let angle = Double(i) * Self.scaleStepRad
            return [onRing(angle, radius), onRing(angle, i % Self.scaleLongEvery == 0 ? outLong : outShort)]
        }
    }

    /// render_snap_radii()
    private func snapRadii() -> [Vec3] {
        (0..<Self.snapRegionsCount).flatMap { i in
            let angle = Double(i) * 2.0 * Double.pi / Double(Self.snapRegionsCount)
            return [onRing(angle, radius / 3.0), onRing(angle, 2.0 * radius / 3.0)]
        }
    }

    /// render_reference_radius()
    private func referenceRadius() -> [Vec3] { [Vec3.zero, Vec3(x: radius * (1.0 + Self.grabberOffset), y: 0.0, z: 0.0)] }

    /// render_angle_arc()
    private func angleArc(_ angle: Double) -> [Vec3] {
        let step = angle / Double(Self.angleResolution)
        let arcRadius = radius * (1.0 + Self.grabberOffset)
        return (0..<Self.angleResolution).flatMap { i in [onRing(Double(i) * step, arcRadius), onRing(Double(i + 1) * step, arcRadius)] }
    }

    private func onRing(_ angle: Double, _ distance: Double) -> Vec3 { Vec3(x: cos(angle) * distance, y: sin(angle) * distance, z: 0.0) }

    // GLGizmoRotate::Axis::Z
    static let z = 2

    // GLGizmoRotate.cpp
    static let offset = 5.0
    static let angleResolution = 64
    static let scaleStepsCount = 72
    static let scaleStepRad = 2.0 * Double.pi / Double(scaleStepsCount)
    static let scaleLongEvery = 2
    static let scaleLongTooth = 0.1
    static let snapRegionsCount = 8
    static let grabberOffset = 0.15
    private static let epsilon = 1e-4

    private static func rotation(_ x: Double, _ y: Double, _ z: Double) -> Affine3 {
        Affine3.assemble(Vec3.zero, Vec3(x: x, y: y, z: z), Vec3(x: 1.0, y: 1.0, z: 1.0))
    }

    // local_transform(): X turns about Y then Z, Y about Z then Y.
    private static let localRotations = [
        rotation(0.0, 0.5 * Double.pi, 0.0) * rotation(0.0, 0.0, -0.5 * Double.pi),
        rotation(0.0, 0.0, -0.5 * Double.pi) * rotation(0.0, -0.5 * Double.pi, 0.0),
        Affine3(),
    ]

    // mouse_position_in_local_plane(): the inverse turns into the ring's plane.
    private static let planeRotations = [
        rotation(0.0, 0.0, 0.5 * Double.pi) * rotation(0.0, -0.5 * Double.pi, 0.0),
        rotation(0.0, 0.5 * Double.pi, 0.0) * rotation(0.0, 0.0, 0.5 * Double.pi),
        Affine3(),
    ]

    /// Selection::rotate() in world coordinates about `pivot`: the rotation of `angle` radians about `axis` applied to `start`.
    static func rotated(_ start: Affine3, axis: Int, angle: Double, pivot: Vec3) -> Affine3 {
        let rotation = switch axis {
        case 0: Self.rotation(angle, 0.0, 0.0)
        case 1: Self.rotation(0.0, angle, 0.0)
        default: Self.rotation(0.0, 0.0, angle)
        }
        return Affine3().translated(pivot) * rotation * Affine3().translated(-pivot) * start
    }
}

// RotateGizmo's own extension.
private extension Affine3 {
    func segments(_ points: [Vec3]) -> [Float] {
        var values = [Float](repeating: 0, count: points.count * 3)
        for (index, point) in points.enumerated() {
            let world = transformPoint(point)
            values[index * 3] = Float(world.x)
            values[index * 3 + 1] = Float(world.y)
            values[index * 3 + 2] = Float(world.z)
        }
        return values
    }
}

/// GLGizmoScale3D in world coordinates: grabbers at the sides of the bottom of
/// the selection's bounding box for X and Y, on its top for Z, and at the bottom
/// corners for a uniform scale, joined by dashed lines. `pixel` is the size in
/// millimetres of one desktop pixel at the camera target.
final class ScaleGizmo: @unchecked Sendable {
    private let pixel: Double
    private let frame: Affine3
    private let localCenter: Vec3
    let center: Vec3
    private let half: Vec3

    init(_ box: Box3, pixel: Double, frame: Affine3 = Affine3()) {
        self.pixel = pixel
        self.frame = frame
        localCenter = box.center()
        center = frame.transformPoint(localCenter)
        half = box.size() * 0.5
    }

    /// GLGizmoScale3D::update_grabbers_data(): grabber 4, the bottom centre, is
    /// never shown. The box lies along the axes of `frame`, the rotation of the
    /// reference system (m_grabbers_tran).
    func grabberCenter(_ id: Int) -> Vec3 {
        let side = switch id {
        case 0: Vec3(x: -half.x, y: 0.0, z: -half.z)
        case 1: Vec3(x: half.x, y: 0.0, z: -half.z)
        case 2: Vec3(x: 0.0, y: -half.y, z: -half.z)
        case 3: Vec3(x: 0.0, y: half.y, z: -half.z)
        case 4: Vec3(x: 0.0, y: 0.0, z: -half.z)
        case 5: Vec3(x: 0.0, y: 0.0, z: half.z)
        case 6: Vec3(x: -half.x, y: -half.y, z: -half.z)
        case 7: Vec3(x: half.x, y: -half.y, z: -half.z)
        case 8: Vec3(x: half.x, y: half.y, z: -half.z)
        default: Vec3(x: -half.x, y: half.y, z: -half.z)
        }
        return frame.transformPoint(localCenter + side)
    }

    /// The grabbers and their connection; `uniformOnly` leaves the uniform
    /// corner grabbers alone (enable_ununiversal_scale(false)).
    func frame(dragged: Int?, pixelScale: Float, uniformOnly: Bool = false) -> GizmoFrame {
        let width = (dragged != nil ? 2 : 1.5) * pixelScale
        let size = MoveGizmo.fixedGrabberSize * pixel
        // render_grabbers_connection(): the bottom rectangle in the Y and X colours.
        let lines = [(6, 7), (7, 8), (8, 9), (9, 6)].map { from, to in
            GizmoLines(
                segments: dashedSegments(grabberCenter(from), grabberCenter(to), pixel),
                color: from == 6 || from == 7 ? GizmoColors.axes[1] : GizmoColors.axes[0],
                width: width
            )
        }
        let grabbers = Self.grabbers(uniformOnly).map { id in
            let hover = id == dragged
            let color = if id >= 6 {
                hover ? GizmoColors.uniformHover : GizmoColors.uniform
            } else if hover {
                GizmoColors.axesHover[id / 2]
            } else {
                GizmoColors.axes[id / 2]
            }
            return GizmoGrabber(
                Affine3().translated(grabberCenter(id)) * frame * Affine3.assemble(Vec3.zero, Vec3.zero, Vec3(x: size, y: size, z: size)),
                color,
                GrabberShape.cube
            )
        }
        return GizmoFrame(lines: lines, grabbers: grabbers)
    }

    /// Grabbers drawn and touchable: all but the bottom centre.
    static let visibleGrabbers = [0, 1, 2, 3, 5, 6, 7, 8, 9]

    /// The grabbers drawn and touchable, but the corners alone when `uniformOnly`.
    static func grabbers(_ uniformOnly: Bool) -> [Int] { uniformOnly ? visibleGrabbers.filter { $0 >= 6 } : visibleGrabbers }

    /// GLGizmoScale3D::calc_ratio(): how far the drag has moved the grabber,
    /// as a ratio of its distance from the bottom centre when the drag
    /// began. The point is taken where `ray` meets the plane through the
    /// grabber across the box's `up` axis (m_starting.plane_nromal), or for
    /// the top grabber the plane along it facing the view. A ray nearly
    /// along that plane keeps the ratio at 1.
    static func ratio(_ id: Int, _ dragStart: Vec3, _ bottomCenter: Vec3, _ ray: Line3, _ up: Vec3 = Vec3.unitZ) -> Double {
        let startingVec = dragStart - bottomCenter
        let length = startingVec.norm()
        if length == 0.0 { return 0.0 }
        let direction = ray.unitVector()
        var normal = up
        if id == 5 {
            let planeVec = direction.cross(up)
            normal = planeVec.cross(up)
        }
        normal = normal.normalized()
        // Math.toDegrees()
        let angle = acos(min(max(normal.dot(direction), -1.0), 1.0)) * (180.0 / Double.pi)
        if abs(angle) < 95.0 && abs(angle) > 85.0 { return 1.0 }
        // GetIntersectionOfRayAndPlane()
        let t = (normal.dot(dragStart) - normal.dot(ray.a)) / normal.dot(direction)
        let intersection = ray.a + direction * t
        let projection = (intersection - dragStart).dot(startingVec.normalized())
        return (length + projection) / length
    }

    /// Selection::scale() in world coordinates: `scale` per axis about `center` applied to `start`.
    static func scaled(_ start: Affine3, _ scale: Vec3, _ center: Vec3) -> Affine3 {
        Affine3().translated(center) * Affine3.assemble(Vec3.zero, Vec3.zero, scale) * Affine3().translated(-center) * start
    }
}

/// GLGizmoFlatten: the faces the selected object can lie on, which the engine
/// computed, drawn over it; touching one lays the object on it.
final class LayOnFaceGizmo: @unchecked Sendable {
    /// Each face as a triangle fan of its convex polygon, in object coordinates.
    private let faces: [(first: Vector3, second: [Float])]

    init(_ planes: [FlatteningPlane]) {
        faces = planes.map { plane -> (first: Vector3, second: [Float]) in
            let points = plane.polygon
            var triangles = [Float](repeating: 0, count: max(points.count - 2, 0) * 9)
            for i in stride(from: 1, to: points.count - 1, by: 1) {
                for (corner, point) in [points[0], points[i], points[i + 1]].enumerated() {
                    let index = (i - 1) * 9 + corner * 3
                    triangles[index] = Float(point.x)
                    triangles[index + 1] = Float(point.y)
                    triangles[index + 2] = Float(point.z)
                }
            }
            return (plane.normal, triangles)
        }
    }

    /// GLGizmoFlatten::on_render(): `pressed` in the hover colour.
    func frame(_ world: Affine3, pressed: Int?) -> GizmoFrame {
        GizmoFrame(
            lines: [],
            grabbers: [],
            faces: faces.enumerated().map { index, face in
                GizmoFace(face.second, index == pressed ? GizmoColors.flattenHover : GizmoColors.flatten)
            },
            facesWorld: world
        )
    }

    /// The face under `ray` nearest to the eye with the object at `world`, and its normal.
    func faceAt(_ world: Affine3, _ ray: Line3) -> (first: Int, second: Vector3)? {
        let toObject = world.inverse()
        let origin = toObject.transformPoint(ray.a)
        let direction = toObject.transformPoint(ray.b) - origin
        var nearest: (first: Int, second: Double)?
        for (index, face) in faces.enumerated() {
            let triangles = face.second
            for corner in stride(from: 0, to: triangles.count, by: 9) {
                guard let t = rayTriangle(origin, direction, triangles.point(corner), triangles.point(corner + 3), triangles.point(corner + 6)) else { continue }
                if nearest == nil || t < nearest!.second { nearest = (index, t) }
            }
        }
        return nearest.map { nearest in (nearest.first, faces[nearest.first].first) }
    }
}

// LayOnFaceGizmo's own extension.
private extension [Float] {
    func point(_ index: Int) -> Vec3 { Vec3(x: Double(self[index]), y: Double(self[index + 1]), z: Double(self[index + 2])) }
}

/// GLModel's smooth_cylinder(): `resolution` sides around the Z axis from 0 to
/// `height`, with its caps, as the positions of its triangles one after another
/// (the flat shader needs no normals).
func smoothCylinder(_ resolution: Int, _ radius: Float, _ height: Float) -> [Float] {
    let sectorCount = max(4, resolution)
    let sectorStep = 2.0 * Double.pi / Double(sectorCount)
    let base = (0..<sectorCount).map { i in
        Vec3(x: Double(radius) * cos(sectorStep * Double(i)), y: Double(radius) * sin(sectorStep * Double(i)), z: 0.0)
    }
    let h = Vec3(x: 0.0, y: 0.0, z: Double(height))
    var vertices: [Vec3] = []
    var triangles: [Int] = []
    // stem vertices and triangles
    for v in base {
        vertices.append(v)
        vertices.append(v + h)
    }
    for i in 0..<sectorCount {
        let v1 = i * 2
        let v2 = i < sectorCount - 1 ? v1 + 2 : 0
        let v3 = v2 + 1
        let v4 = v1 + 1
        triangles += [v1, v2, v3, v1, v3, v4]
    }
    // bottom cap
    var capCenter = vertices.count
    vertices.append(Vec3.zero)
    vertices += base
    for i in 0..<sectorCount {
        triangles += [capCenter, i < sectorCount - 1 ? capCenter + i + 2 : capCenter + 1, capCenter + i + 1]
    }
    // top cap
    capCenter = vertices.count
    vertices.append(h)
    vertices += base.map { $0 + h }
    for i in 0..<sectorCount {
        triangles += [capCenter, capCenter + i + 1, i < sectorCount - 1 ? capCenter + i + 2 : capCenter + 1]
    }
    var positions = [Float](repeating: 0, count: triangles.count * 3)
    for (index, vertex) in triangles.enumerated() {
        let v = vertices[vertex]
        positions[index * 3] = Float(v.x)
        positions[index * 3 + 1] = Float(v.y)
        positions[index * 3 + 2] = Float(v.z)
    }
    return positions
}
