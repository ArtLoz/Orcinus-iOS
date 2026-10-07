// Port of :render:scene CutGizmo.kt of the Android version.

import CoreModel
import Foundation

/// GLGizmoCut3D open on a copy, as the plate view shows it: the copy of the
/// object `mesh` names at `instance` of its copies, cut by `plane` (its centre
/// and rotation in world coordinates, as ObjectCut.plane), with the outline of
/// the section in `contour`. `radius` is the radius of the bounding box of the
/// copy's solid parts (m_radius), which the plane and its grabbers are sized
/// by; the plane is drawn in the colour of a cut that cannot be performed
/// unless `canCut`.
public struct CutView: Hashable, Sendable {
    public var mesh: ScenePath
    public var instance: Int
    public var plane: Transform3
    public var radius: Double
    public var contour: ScenePath?
    public var canCut: Bool
    /// The section itself: a touch on the plane inside it does not turn the plane over.
    public var section: ScenePath?
    /// The object's cut connectors on the plane.
    public var connectors: [CutConnectorView]
    /// The connectors' window is open (m_connectors_editing): the plane and its
    /// grabbers go, the copy is clipped on the camera's side to show the
    /// section, and a touch places, picks and moves the connectors.
    public var editingConnectors: Bool
    /// The dovetail cut: the plane with its grooves (in the plane's frame), the
    /// groove's angle, which shows the grabber moving the plane along its Y
    /// axis, and the parts the cut makes, drawn in the object's place.
    public var dovetail: Bool
    public var groovePlane: ScenePath?
    public var grooveAngle: Double
    /// The pieces drawn in the object's place: the parts of the dovetail cut,
    /// or the pieces a long press split the object into (m_part_selection).
    public var previewParts: [CutPreviewPart]
    /// "Draw cut line" (Shift + drag): the next drag of a finger draws the line the plane is laid across.
    public var drawingLine: Bool

    public init(
        mesh: ScenePath,
        instance: Int,
        plane: Transform3,
        radius: Double,
        contour: ScenePath?,
        canCut: Bool,
        section: ScenePath? = nil,
        connectors: [CutConnectorView] = [],
        editingConnectors: Bool = false,
        dovetail: Bool = false,
        groovePlane: ScenePath? = nil,
        grooveAngle: Double = 0.0,
        previewParts: [CutPreviewPart] = [],
        drawingLine: Bool = false
    ) {
        self.mesh = mesh
        self.instance = instance
        self.plane = plane
        self.radius = radius
        self.contour = contour
        self.canCut = canCut
        self.section = section
        self.connectors = connectors
        self.editingConnectors = editingConnectors
        self.dovetail = dovetail
        self.groovePlane = groovePlane
        self.grooveAngle = grooveAngle
        self.previewParts = previewParts
        self.drawingLine = drawingLine
    }
}

/// A connector as render_connectors() draws it: where it stands on the plane,
/// its radius, depth and turn about the normal in radians, its shape at unit
/// size, and whether it is a dowel, a prism, selected or invalid.
public struct CutConnectorView: Hashable, Sendable {
    public var position: Vector3
    public var radius: Double
    public var height: Double
    public var zAngle: Double
    public var mesh: ScenePath?
    public var dowel: Bool
    public var prism: Bool
    public var selected: Bool
    public var invalid: Bool

    public init(
        position: Vector3,
        radius: Double,
        height: Double,
        zAngle: Double,
        mesh: ScenePath?,
        dowel: Bool,
        prism: Bool,
        selected: Bool,
        invalid: Bool
    ) {
        self.position = position
        self.radius = radius
        self.height = height
        self.zAngle = zAngle
        self.mesh = mesh
        self.dowel = dowel
        self.prism = prism
        self.selected = selected
        self.invalid = invalid
    }
}

/// What a finger does to the connectors while their window is open (GLGizmoCut3D::gizmo_event()).
public enum CutConnectorEvent: Hashable, Sendable {
    /// A touch on the section places a connector there.
    case add(Add)
    public struct Add: Hashable, Sendable {
        public var position: Vector3

        public init(position: Vector3) {
            self.position = position
        }
    }

    /// A touch on a connector selects it alone; a long press adds it to the selection or takes it out (`toggle`).
    case select(Select)
    public struct Select: Hashable, Sendable {
        public var index: Int
        public var toggle: Bool

        public init(index: Int, toggle: Bool) {
            self.index = index
            self.toggle = toggle
        }
    }

    /// A connector dragged over the section; `finished` once the finger let go.
    case move(Move)
    public struct Move: Hashable, Sendable {
        public var index: Int
        public var position: Vector3
        public var finished: Bool

        public init(index: Int, position: Vector3, finished: Bool) {
            self.index = index
            self.position = position
            self.finished = finished
        }
    }

    /// A touch elsewhere unselects them all.
    case deselect
}

/// The cut line a finger draws (GLGizmoCut3D::process_cut_line()).
public enum CutLineEvent: Hashable, Sendable {
    /// The finger went down: the line begins.
    case start

    /// The finger let go of the line from `start` to `end`, looked at along `direction`.
    case drawn(Drawn)
    public struct Drawn: Hashable, Sendable {
        public var start: Vector3
        public var end: Vector3
        public var direction: Vector3

        public init(start: Vector3, end: Vector3, direction: Vector3) {
            self.start = start
            self.end = end
            self.direction = direction
        }
    }
}

/// The changes the cut gizmo and its window make to its plane (GLGizmoCut3D).
public enum CutPlanes {
    /// reset_cut_plane(): the plane at `center`, not rotated.
    public static func at(_ center: Vector3) -> Transform3 {
        Transform3(columns: Affine3().translated(Vec3(x: center.x, y: center.y, z: center.z)).elements())
    }

    /// m_plane_center
    public static func center(_ plane: Transform3) -> Vector3 { Vector3(x: plane.columns[12], y: plane.columns[13], z: plane.columns[14]) }

    /// m_cut_normal: the rotated Z axis.
    public static func normal(_ plane: Transform3) -> Vector3 {
        let z = affine(plane).transformVector(Vec3.unitZ).normalized()
        return Vector3(x: z.x, y: z.y, z: z.z)
    }

    public static func withCenter(_ plane: Transform3, _ center: Vector3) -> Transform3 {
        var columns = plane.columns
        columns[12] = center.x
        columns[13] = center.y
        columns[14] = center.z
        return Transform3(columns: columns)
    }

    /// Whether `a` and `b` turn alike (m_rotation_m).
    public static func sameRotation(_ a: Transform3, _ b: Transform3) -> Bool { (0..<11).allSatisfy { abs(a.columns[$0] - b.columns[$0]) < epsilon } }

    /// Whether `plane` is not rotated (m_rotation_m.isApprox(Transform3d::Identity())).
    public static func isUnrotated(_ plane: Transform3) -> Bool { sameRotation(plane, Transform3.identity) }

    /// flip_cut_plane(): the plane turned upside down about its own X axis.
    public static func flipped(_ plane: Transform3) -> Transform3 {
        Transform3(columns: (affine(plane) * Affine3.assemble(Vec3.zero, Vec3(x: Double.pi, y: 0.0, z: 0.0), Vec3(x: 1.0, y: 1.0, z: 1.0))).elements())
    }

    /// set_center_pos(center, true): the plane may move its centre to `center`
    /// while it still meets, within half a millimetre, the transformed bounding
    /// box `min`..`max` the engine gave for `described`, a plane turned alike;
    /// away from it only towards the centre of the bounding box, `boundsCenter`.
    public static func mayMoveTo(
        _ plane: Transform3,
        _ center: Vector3,
        _ described: Transform3,
        _ min: Vector3,
        _ max: Vector3,
        _ boundsCenter: Vector3
    ) -> Bool {
        if !sameRotation(plane, described) { return true }
        // The box the engine gave moves against the plane, along its normal.
        let from = Self.center(described)
        let offset = affine(plane).withTranslation(Vec3.zero).inverse()
            .transformVector(Vec3(x: from.x - center.x, y: from.y - center.y, z: from.z - center.z))
        let limit = 0.5
        if max.z + offset.z > -limit && min.z + offset.z < limit { return true }
        let old = Self.center(plane)
        return distance(boundsCenter, center) < distance(boundsCenter, old)
    }

    private static func distance(_ a: Vector3, _ b: Vector3) -> Double {
        sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z))
    }

    /// process_cut_line(): the plane a line from `start` to `end`, looked at
    /// along `direction`, lays across the object — through the line along the
    /// view, its centre the bounding box's centre `boundsCenter` brought onto
    /// it; nil for a line shorter than 3 mm.
    public static func byLine(_ start: Vector3, _ end: Vector3, _ direction: Vector3, _ boundsCenter: Vector3) -> Transform3? {
        let lineBeg = Vec3(x: start.x, y: start.y, z: start.z)
        let lineEnd = Vec3(x: end.x, y: end.y, z: end.z)
        let lineDir = lineEnd - lineBeg
        if lineDir.norm() < 3.0 { return nil }
        let dir = Vec3(x: direction.x, y: direction.y, z: direction.z).normalized()
        let crossDir = lineDir.cross(dir).normalized()
        if !crossDir.isFinite() { return nil }
        let bbCenter = Vec3(x: boundsCenter.x, y: boundsCenter.y, z: boundsCenter.z)
        let newPlaneCenter = bbCenter + crossDir * crossDir.dot(lineEnd - bbCenter)
        let m = Affine3().translated(newPlaneCenter) * rotationFromTwoVectors(Vec3.unitZ, crossDir)
        return Transform3(columns: m.elements())
    }

    /// process_cut_line()'s check of the new `plane`: the plane's centre from
    /// the copy's `instanceOffset`, turned into the plane's frame and moved by
    /// the centre of the transformed bounding box `min`..`max` the engine gave
    /// for it, lies in that box.
    public static func lineCutFits(_ plane: Transform3, _ instanceOffset: Vector3, _ min: Vector3, _ max: Vector3) -> Bool {
        let m = affine(plane).withTranslation(Vec3.zero)
        let center = Self.center(plane)
        let tbbCenter = Vec3(x: (min.x + max.x) / 2.0, y: (min.y + max.y) / 2.0, z: (min.z + max.z) / 2.0)
        let transCenterPos = m.inverse()
            .transformPoint(Vec3(x: center.x - instanceOffset.x, y: center.y - instanceOffset.y, z: center.z - instanceOffset.z)) + tbbCenter
        return transCenterPos.x >= min.x && transCenterPos.x <= max.x &&
            transCenterPos.y >= min.y && transCenterPos.y <= max.y &&
            transCenterPos.z >= min.z && transCenterPos.z <= max.z
    }

    /// Eigen's Quaterniond::setFromTwoVectors() as a rotation: the shortest
    /// turn of `from` onto `to`; opposite vectors turn half round the X axis.
    private static func rotationFromTwoVectors(_ from: Vec3, _ to: Vec3) -> Affine3 {
        let v0 = from.normalized()
        let v1 = to.normalized()
        let c = v1.dot(v0)
        let w: Double
        let axis: Vec3
        if c < -1.0 + 1e-12 {
            let w2 = (1.0 + max(c, -1.0)) * 0.5
            w = sqrt(w2)
            axis = Vec3.unitX * sqrt(1.0 - w2)
        } else {
            let s = sqrt((1.0 + c) * 2.0)
            axis = v0.cross(v1) * (1.0 / s)
            w = s * 0.5
        }
        let x = axis.x
        let y = axis.y
        let z = axis.z
        // Column-major 4 x 4 of the quaternion's rotation matrix.
        let elements: [Double] = [
            1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y + z * w), 2.0 * (x * z - y * w), 0.0,
            2.0 * (x * y - z * w), 1.0 - 2.0 * (x * x + z * z), 2.0 * (y * z + x * w), 0.0,
            2.0 * (x * z + y * w), 2.0 * (y * z - x * w), 1.0 - 2.0 * (x * x + y * y), 0.0,
            0.0, 0.0, 0.0, 1.0,
        ]
        return Affine3(elements)
    }

    static func affine(_ plane: Transform3) -> Affine3 { Affine3(plane.columns) }

    private static let epsilon = 1e-9
}

/// The grabbers of GLGizmoCut3D's plane (GrabberID): X and Y turn it, Z and the
/// plane itself move it; for the dovetail cut Z_ROTATION turns it about its
/// normal and X_MOVE and Y_MOVE move it along its own axes.
enum CutGrabber: Hashable, Sendable, CaseIterable { case x, y, z, plane, zRotation, xMove, yMove }

/// GLGizmoCut3D's plane and grabbers in world coordinates: `plane` places them,
/// `radius` is m_radius, and `pixel` is the size in millimetres of one desktop
/// pixel at the camera target, which the fixed grabbers are sized in.
final class CutGizmo: @unchecked Sendable {
    let plane: Affine3
    private let pixel: Double
    let center: Vec3
    let rotation: Affine3
    let normal: Vec3

    // update_bb()
    private let connectionLength: Double
    private let grabberRadius: Double
    private let snapCoarseIn: Double
    private let snapCoarseOut: Double
    private let snapFineIn: Double
    private let snapFineOut: Double
    private let planeRadius: Double

    // get_grabber_mean_size() with ENABLE_FIXED_GRABBER, get_half_size() and get_dragging_half_size().
    private let meanSize: Double

    init(_ plane: Affine3, _ radius: Double, _ pixel: Double) {
        self.plane = plane
        self.pixel = pixel
        center = plane.translation()
        rotation = plane.withTranslation(Vec3.zero)
        normal = rotation.transformVector(Vec3.unitZ).normalized()
        connectionLength = 0.5 * radius
        grabberRadius = connectionLength * 0.85
        snapCoarseIn = grabberRadius / 3.0
        snapCoarseOut = snapCoarseIn * 2.0
        snapFineIn = connectionLength * 0.85
        snapFineOut = connectionLength * 1.15
        planeRadius = Self.cutPlaneRadiusKoef * radius
        meanSize = 32.0 * pixel
    }

    private func halfSize(_ dragging: Bool) -> Double { max(meanSize * 0.35, 0.05) * (dragging ? 1.25 : 1.0) }

    /// The sphere grabber at the end of the connection, which moves the plane along its normal.
    func sphereCenter() -> Vec3 { plane.transformPoint(Vec3(x: 0.0, y: 0.0, z: connectionLength)) }

    /// The cones of the X or Y grabber, both sides of the sphere.
    func coneCenters(_ grabber: CutGrabber, _ dragging: Bool = false) -> [Vec3] {
        let offset = 1.25 * halfSize(dragging)
        let cones: [Vec3] = switch grabber {
        case .x: [Vec3(x: 0.0, y: offset, z: connectionLength), Vec3(x: 0.0, y: -offset, z: connectionLength)]
        case .y: [Vec3(x: offset, y: 0.0, z: connectionLength), Vec3(x: -offset, y: 0.0, z: connectionLength)]
        default: []
        }
        return cones.map(plane.transformPoint)
    }

    /// Where `ray` meets the plane once it meets the plane's mesh, as the
    /// plane's raycaster finds it: the square (its_make_frustum_dowel with four
    /// sectors: corners at 45 degrees), or the dovetail's plane with every one
    /// of its grooves (`groovePlane`, its_make_groove_plane()'s triangles in the
    /// plane's coordinates), its middle rectangle while that is not known yet;
    /// nil past its edges.
    func planeHit(_ ray: Line3, _ dovetail: Bool = false, _ groovePlane: [Float]? = nil) -> Vec3? {
        guard let point = planePoint(ray) else { return nil }
        if dovetail, let groovePlane {
            let toPlane = plane.inverse()
            let origin = toPlane.transformPoint(ray.a)
            let direction = toPlane.transformPoint(ray.b) - origin
            let corner = { (index: Int) in
                Vec3(x: Double(groovePlane[index * 3]), y: Double(groovePlane[index * 3 + 1]), z: Double(groovePlane[index * 3 + 2]))
            }
            let met = (0..<groovePlane.count / 9).contains { triangle in
                rayTriangle(origin, direction, corner(triangle * 3), corner(triangle * 3 + 1), corner(triangle * 3 + 2)) != nil
            }
            return met ? point : nil
        }
        let local = plane.inverse().transformPoint(point)
        let halfX = dovetail ? 0.5 * planeRadius : planeRadius / sqrt(2.0)
        let halfY = dovetail ? 0.5 * 1.5 * planeRadius : planeRadius / sqrt(2.0)
        if abs(local.x) > halfX || abs(local.y) > halfY { return nil }
        return point
    }

    /// unproject_on_cut_plane() without the contours: where `ray` meets the plane.
    func planePoint(_ ray: Line3) -> Vec3? {
        let toPlane = plane.inverse()
        let local = Line3(a: toPlane.transformPoint(ray.a), b: toPlane.transformPoint(ray.b))
        if abs((local.b - local.a).z) < 1e-12 { return nil }
        let point = local.intersectPlane(0.0)
        return point.isFinite() ? plane.transformPoint(point) : nil
    }

    /// The dovetail's grabbers (render_cut_plane_grabbers()): where a finger takes them.
    func dovetailGrabbers(_ grooveAngle: Double) -> [(first: CutGrabber, second: Vec3)] {
        let size = halfSize(false)
        let xyConnection = 0.75 * connectionLength
        var grabbers: [(first: CutGrabber, second: Vec3)] = []
        grabbers.append((CutGrabber.zRotation, plane.transformPoint(Vec3(x: 0.0, y: -1.75 * connectionLength, z: 0.0))))
        grabbers.append((CutGrabber.xMove, plane.transformPoint(Vec3(x: xyConnection, y: 0.0, z: 0.0))))
        grabbers.append((CutGrabber.xMove, plane.transformPoint(Vec3(x: size + xyConnection, y: 0.0, z: 0.0))))
        if grooveAngle > 0.0 {
            grabbers.append((CutGrabber.yMove, plane.transformPoint(Vec3(x: 0.0, y: xyConnection, z: 0.0))))
            grabbers.append((CutGrabber.yMove, plane.transformPoint(Vec3(x: 0.0, y: size + xyConnection, z: 0.0))))
        }
        return grabbers
    }

    /// render_cut_plane(), render_cut_plane_grabbers() and render_clipper_cut():
    /// the plane, in the colour of a cut that cannot be performed unless
    /// `canCut`; the connection with the sphere and the cones of the grabbers
    /// not being dragged away; while X or Y turns the plane, the snapping
    /// scale about `dragStart`, the rotation the drag began at, with the arc of
    /// `angle`. `contour` is the outline of the section, drawn over everything.
    func frame(dragged: CutGrabber?, angle: Double, dragStart: Affine3?, canCut: Bool, contour: [Float]?, pixelScale: Float) -> GizmoFrame {
        frame(
            dragged: dragged,
            angle: angle,
            dragStart: dragStart,
            canCut: canCut,
            contour: contour,
            section: nil,
            connectors: [],
            meshes: [:],
            editing: false,
            lookingForward: true,
            hovered: nil,
            pixelScale: pixelScale
        )
    }

    /// on_render() with the connectors: render_connectors(), and while their
    /// window is open the section filled in dark grey with its outline, drawn
    /// into the scene, without the plane and its grabbers. `lookingForward` is
    /// is_looking_forward(), and `hovered` the connector a finger holds. The
    /// pieces `parts` stand in the object's place (PartSelection::render()),
    /// and `line` is the cut line a finger draws (render_cut_line()), which
    /// hides the connectors and the plane.
    func frame(
        dragged: CutGrabber?,
        angle: Double,
        dragStart: Affine3?,
        canCut: Bool,
        contour: [Float]?,
        section: [Float]?,
        connectors: [CutConnectorView],
        meshes: LinkedHashMap<String, MeshData>,
        editing: Bool,
        lookingForward: Bool,
        hovered: Int?,
        dovetail: CutDovetail? = nil,
        parts: [(first: CutPreviewPart, second: MeshData?)] = [],
        line: (first: Vec3, second: Vec3)? = nil,
        pixelScale: Float
    ) -> GizmoFrame {
        let shownConnectors = line != nil ? [] : connectors
        let sceneMeshes = connectorMeshes(shownConnectors, meshes, editing, lookingForward, hovered) + partMeshes(parts, editing, lookingForward)
        if editing {
            return GizmoFrame(
                lines: [],
                grabbers: [],
                overlay: [section.map { GizmoFace($0, Self.sectionColor) }, contour.map { GizmoFace($0, Self.contourColor) }].compactMap { $0 },
                overlayDepth: true,
                sceneMeshes: sceneMeshes,
                emission: 0.2
            )
        }
        return planeFrame(dragged, angle, dragStart, canCut, contour, pixelScale, sceneMeshes, dovetail, line)
    }

    /// PartSelection::render(): the pieces in the colours of the upper and lower
    /// parts, modifiers blended; while the connectors' window is open the solid
    /// pieces on the camera's side are left out (render(&m_cut_normal)).
    private func partMeshes(_ parts: [(first: CutPreviewPart, second: MeshData?)], _ editing: Bool, _ lookingForward: Bool) -> [GizmoMesh] {
        parts.compactMap { part, mesh -> GizmoMesh? in
            guard let mesh else { return nil }
            if !part.modifier && editing && ((lookingForward && part.upper) || (!lookingForward && !part.upper)) { return nil }
            let color = if part.modifier {
                Self.modifierColor
            } else if part.upper {
                Self.upperPartColor
            } else {
                Self.lowerPartColor
            }
            return GizmoMesh(part.mesh.value, mesh, Affine3(), color, emission: 0)
        }
    }

    /// m_clp_normal: the normal towards the camera's side, which the connectors' window clips.
    func clippingNormal(_ lookingForward: Bool) -> Vec3 { lookingForward ? normal : -normal }

    /// render_connectors()
    private func connectorMeshes(
        _ connectors: [CutConnectorView],
        _ meshes: LinkedHashMap<String, MeshData>,
        _ editing: Bool,
        _ lookingForward: Bool,
        _ hovered: Int?
    ) -> [GizmoMesh] {
        let clpNormal = clippingNormal(lookingForward)
        return connectors.enumerated().compactMap { index, connector -> GizmoMesh? in
            guard let key = connector.mesh?.value else { return nil }
            guard let mesh = meshes[key] else { return nil }
            var color = if connector.invalid {
                Self.connectorErrColor
            } else if connector.dowel {
                Self.dowelColor
            } else {
                Self.plagColor
            }
            if !editing {
                color = Self.connectorErrColor
            } else if hovered == index {
                color = if connector.invalid {
                    Self.hoveredErrColor
                } else if connector.dowel {
                    Self.hoveredDowelColor
                } else {
                    Self.hoveredPlagColor
                }
            } else if connector.selected {
                color = connector.dowel ? Self.selectedDowelColor : Self.selectedPlagColor
            }
            var height = connector.height
            var pos = Vec3(x: connector.position.x, y: connector.position.y, z: connector.position.z)
            if connector.dowel && connector.prism {
                if editing {
                    height = 0.05
                    if !lookingForward { pos = pos + clpNormal * 0.05 }
                } else {
                    pos = lookingForward ? pos - clpNormal * height : pos + clpNormal * height
                    height *= 2.0
                }
            } else if !lookingForward {
                pos = pos + clpNormal * 0.05
            }
            let world = Affine3().translated(pos) * rotation *
                Affine3.assemble(Vec3.zero, Vec3(x: 0.0, y: 0.0, z: -connector.zAngle), Vec3(x: connector.radius, y: connector.radius, z: height))
            return GizmoMesh(key, mesh, world, color)
        }
    }

    private func planeFrame(
        _ dragged: CutGrabber?,
        _ angle: Double,
        _ dragStart: Affine3?,
        _ canCut: Bool,
        _ contour: [Float]?,
        _ pixelScale: Float,
        _ sceneMeshes: [GizmoMesh],
        _ dovetail: CutDovetail?,
        _ line: (first: Vec3, second: Vec3)?
    ) -> GizmoFrame {
        var lines: [GizmoLines] = []
        var grabbers: [GizmoGrabber] = []
        let dragging = dragged != nil
        let connectionEnd = sphereCenter()
        let width = 1 * pixelScale
        // render_cut_plane(): the dovetail's plane a little more transparent.
        var planeColor = canCut ? Self.cutPlaneDefColor : Self.cutPlaneErrColor
        if dovetail != nil { planeColor.alpha -= 0.1 }

        // The plane itself hides the rest while it is dragged, and so do the dovetail's own grabbers.
        let noXyDragging = dragged == CutGrabber.plane
        if !noXyDragging && dragged != CutGrabber.zRotation && dragged != CutGrabber.xMove && dragged != CutGrabber.yMove {
            lines.append(GizmoLines(segments: segments([center, connectionEnd]), color: Self.grabberColor, width: width))
            let color = switch dragged {
            case .y?: GizmoColors.axes[1]
            case .x?: GizmoColors.axes[0]
            case .z?: Self.grabberColor
            default: Self.gray
            }
            let size = halfSize(dragging)
            grabbers.append(GizmoGrabber(Affine3.assemble(connectionEnd, Vec3.zero, Vec3(x: size, y: size, z: size)), color, GrabberShape.sphere))
        }
        let noXyGrabber = !dragging
        for grabber in [CutGrabber.x, CutGrabber.y] {
            if !noXyGrabber && dragged != grabber { continue }
            let axis = grabber == CutGrabber.x ? 0 : 1
            let color = GizmoColors.axes[axis]
            let size = halfSize(dragged == grabber)
            let coneScale = Vec3(x: 0.75 * size, y: 0.75 * size, z: 1.8 * size)
            if dragged == grabber {
                lines.append(GizmoLines(segments: segments([center, connectionEnd]), color: color, width: width))
                lines += rotationSnapping(grabber, dragStart ?? rotation, angle, color, pixelScale)
            }
            let offset = 1.25 * size
            let cones = if grabber == CutGrabber.x {
                [
                    (Vec3(x: 0.0, y: offset, z: connectionLength), Vec3(x: -0.5 * Double.pi, y: 0.0, z: 0.0)),
                    (Vec3(x: 0.0, y: -offset, z: connectionLength), Vec3(x: 0.5 * Double.pi, y: 0.0, z: 0.0)),
                ]
            } else {
                [
                    (Vec3(x: offset, y: 0.0, z: connectionLength), Vec3(x: 0.0, y: 0.5 * Double.pi, z: 0.0)),
                    (Vec3(x: -offset, y: 0.0, z: connectionLength), Vec3(x: 0.0, y: -0.5 * Double.pi, z: 0.0)),
                ]
            }
            for (position, turn) in cones {
                grabbers.append(GizmoGrabber(plane * Affine3.assemble(position, turn, coneScale), color))
            }
        }
        if let dovetail { dovetailGrabbers(dragged, angle, dragStart, planeColor, dovetail.grooveAngle, pixelScale, &lines, &grabbers) }
        // render_cut_line()
        if let line { lines.append(GizmoLines(segments: segments([line.first, line.second]), color: Self.grabberColor, width: width)) }

        return GizmoFrame(
            lines: lines,
            grabbers: grabbers,
            overlay: [contour.map { GizmoFace($0, Self.contourColor) }].compactMap { $0 },
            sceneMeshes: sceneMeshes,
            // render_cut_plane(): not while a cut line is drawn (cut_line_processing()).
            sceneFaces: line != nil ? [] : [GizmoFace(dovetail?.planeTriangles ?? planeTriangles(), planeColor)],
            sceneFacesWorld: plane,
            emission: 0.2
        )
    }

    /// render_cut_plane_grabbers() of the dovetail cut: the turn about the normal and the moves along X and Y.
    private func dovetailGrabbers(
        _ dragged: CutGrabber?,
        _ angle: Double,
        _ dragStart: Affine3?,
        _ planeColor: ColorRgba,
        _ grooveAngle: Double,
        _ pixelScale: Float,
        _ lines: inout [GizmoLines],
        _ grabbers: inout [GizmoGrabber]
    ) {
        let dragging = dragged != nil
        let noXyGrabber = !dragging
        let width = 1 * pixelScale
        if noXyGrabber || dragged == CutGrabber.zRotation {
            let size = 0.75 * halfSize(dragging)
            let color = GizmoColors.axes[2]
            let shift = -1.75 * connectionLength
            let sphereColor = dragged == CutGrabber.zRotation ? color : planeColor
            grabbers.append(
                GizmoGrabber(plane * Affine3.assemble(Vec3(x: 0.0, y: shift, z: 0.0), Vec3.zero, Vec3(x: size, y: size, z: size)), sphereColor, GrabberShape.sphere)
            )
            if dragged == CutGrabber.zRotation {
                let coneScale = Vec3(x: 0.75 * size, y: 0.75 * size, z: 1.8 * size)
                lines += rotationSnapping(CutGrabber.zRotation, dragStart ?? rotation, angle, color, pixelScale)
                lines.append(GizmoLines(segments: segments([center, plane.transformPoint(Vec3(x: 0.0, y: shift, z: 0.0))]), color: Self.grabberColor, width: width))
                grabbers.append(GizmoGrabber(plane * Affine3.assemble(Vec3(x: 1.25 * size, y: shift, z: 0.0), Vec3(x: 0.0, y: 0.5 * Double.pi, z: 0.0), coneScale), color))
                grabbers.append(GizmoGrabber(plane * Affine3.assemble(Vec3(x: -1.25 * size, y: shift, z: 0.0), Vec3(x: 0.0, y: -0.5 * Double.pi, z: 0.0), coneScale), color))
            }
        }
        let xyConnection = 0.75 * connectionLength
        for grabber in [CutGrabber.xMove, CutGrabber.yMove] {
            let alongX = grabber == CutGrabber.xMove
            if !alongX && grooveAngle <= 0.0 { continue }
            if !(noXyGrabber || dragged == grabber) { continue }
            let size = halfSize(dragging)
            let color = dragged == grabber ? GizmoColors.axes[alongX ? 0 : 1] : planeColor
            let axis = alongX ? Vec3.unitX : Vec3(x: 0.0, y: 1.0, z: 0.0)
            lines.append(GizmoLines(segments: segments([center, plane.transformPoint(axis * xyConnection)]), color: Self.grabberColor, width: width))
            grabbers.append(GizmoGrabber(plane * Affine3.assemble(axis * xyConnection, Vec3.zero, Vec3(x: size, y: size, z: size)), color, GrabberShape.cube))
            let coneScale = Vec3(x: 0.5 * size, y: 0.5 * size, z: 1.8 * size)
            let turn = alongX ? Vec3(x: 0.0, y: 0.5 * Double.pi, z: 0.0) : Vec3(x: -0.5 * Double.pi, y: 0.0, z: 0.0)
            grabbers.append(GizmoGrabber(plane * Affine3.assemble(axis * (size + xyConnection), turn, coneScale), color))
        }
    }

    /// dragging_grabber_rotation(): the rotation `grabber` turns the plane to
    /// from `start`, the rotation when the drag began, following `ray`, with the
    /// angle it turned by: snapped to the coarse regions near the centre or the
    /// scale at the rim.
    func dragRotation(_ grabber: CutGrabber, _ start: Affine3, _ ray: Line3) -> (first: Affine3, second: Double) {
        let position = mousePositionInLocalPlane(grabber, start, ray)
        let length = hypot(position.x, position.y)
        var theta = length == 0.0 ? 0.0 : acos(min(max(position.x / length, -1.0), 1.0))
        if length != 0.0 && position.y < 0.0 { theta = 2.0 * Double.pi - theta }
        // kotlin.math.round() rounds half to even.
        if length >= snapCoarseIn && length <= snapCoarseOut {
            let step = 2.0 * Double.pi / Double(Self.snapRegionsCount)
            theta = step * (theta / step).rounded(.toNearestOrEven)
        } else if length >= snapFineIn && length <= snapFineOut {
            let step = 2.0 * Double.pi / Double(Self.scaleStepsCount)
            theta = step * (theta / step).rounded(.toNearestOrEven)
        }
        if abs(theta - 2.0 * Double.pi) < 1e-9 { theta = 0.0 }
        if grabber != CutGrabber.y { theta += 0.5 * Double.pi }
        let turn = switch grabber {
        case .x: Vec3(x: theta, y: 0.0, z: 0.0)
        case .y: Vec3(x: 0.0, y: theta, z: 0.0)
        default: Vec3(x: 0.0, y: 0.0, z: theta)
        }
        var angle = theta
        while angle > 2.0 * Double.pi { angle -= 2.0 * Double.pi }
        if angle < 0.0 { angle += 2.0 * Double.pi }
        return (start * Affine3.assemble(Vec3.zero, turn, Vec3(x: 1.0, y: 1.0, z: 1.0)), angle)
    }

    /// mouse_position_in_local_plane(): `ray` in the plane the grabber turns in, about the plane's centre.
    private func mousePositionInLocalPlane(_ grabber: CutGrabber, _ start: Affine3, _ ray: Line3) -> Vec3 {
        let toLocal = Self.localPlanes[grabber]! * start.inverse() * Affine3().translated(-center)
        return Line3(a: toLocal.transformPoint(ray.a), b: toLocal.transformPoint(ray.b)).intersectPlane(0.0)
    }

    /// render_rotation_snapping(): the circle, its scale, the snap radii and the
    /// reference radius in white, with the arc of `angle` in the grabber's colour.
    private func rotationSnapping(_ grabber: CutGrabber, _ start: Affine3, _ angle: Double, _ color: ColorRgba, _ pixelScale: Float) -> [GizmoLines] {
        let frame = Affine3().translated(center) * start * Self.snappingFrames[grabber]!
        let thin = 1 * pixelScale
        let circle = (0..<Self.scaleStepsCount).flatMap { i in
            [onRing(Double(i) * Self.scaleStepRad, grabberRadius), onRing(Double(i + 1) * Self.scaleStepRad, grabberRadius)]
        }
        let outLong = grabberRadius * (1.0 + Self.scaleLongTooth)
        let outShort = grabberRadius * (1.0 + 0.5 * Self.scaleLongTooth)
        let scale = (0..<Self.scaleStepsCount).flatMap { i in
            let a = Double(i) * Self.scaleStepRad
            return [onRing(a, grabberRadius), onRing(a, i % Self.scaleLongEvery == 0 ? outLong : outShort)]
        }
        let snapRadii = (0..<Self.snapRegionsCount).flatMap { i in
            let a = Double(i) * 2.0 * Double.pi / Double(Self.snapRegionsCount)
            return [onRing(a, grabberRadius / 3.0), onRing(a, 2.0 * grabberRadius / 3.0)]
        }
        let reference = [Vec3.zero, Vec3(x: connectionLength, y: 0.0, z: 0.0)]
        let snapping = GizmoLines(segments: segments((circle + scale + snapRadii + reference).map(frame.transformPoint)), color: Self.white, width: thin)
        let step = angle / Double(Self.angleResolution)
        let arc = (0..<Self.angleResolution).flatMap { i in [onRing(Double(i) * step, connectionLength), onRing(Double(i + 1) * step, connectionLength)] }
        return [snapping, GizmoLines(segments: segments(arc.map(frame.transformPoint)), color: color, width: 1.5 * pixelScale)]
    }

    /// its_make_frustum_dowel(1.5 radius, 0.02 of the mean grabber size, 4) in the plane's coordinates.
    private func planeTriangles() -> [Float] {
        let height = 0.02 * meanSize
        let middle = (0..<4).map { j in
            let angle = 2.0 * Double.pi / 4 * Double(j) + 0.25 * Double.pi
            return Vec3(x: planeRadius * cos(angle), y: planeRadius * sin(angle), z: 0.0)
        }
        let top = Vec3(x: 0.0, y: 0.0, z: height)
        let bottom = Vec3(x: 0.0, y: 0.0, z: -height)
        var triangles: [Vec3] = []
        for j in 0..<4 {
            let next = (j + 1) % 4
            triangles += [top, middle[j], middle[next]]
            triangles += [middle[j], bottom, middle[next]]
        }
        return (0..<triangles.count * 3).map { index in
            let point = triangles[index / 3]
            let value = switch index % 3 {
            case 0: point.x
            case 1: point.y
            default: point.z
            }
            return Float(value)
        }
    }

    private func onRing(_ angle: Double, _ distance: Double) -> Vec3 { Vec3(x: cos(angle) * distance, y: sin(angle) * distance, z: 0.0) }

    private func segments(_ points: [Vec3]) -> [Float] {
        (0..<points.count * 3).map { index in
            let point = points[index / 3]
            let value = switch index % 3 {
            case 0: point.x
            case 1: point.y
            default: point.z
            }
            return Float(value)
        }
    }

    // GLGizmoCut.cpp
    private static let grabberColor = ColorRgba(red: 1, green: 1, blue: 0)
    private static let gray = ColorRgba(red: 0.5, green: 0.5, blue: 0.5)
    private static let white = ColorRgba(red: 1, green: 1, blue: 1)
    private static let cutPlaneDefColor = ColorRgba(red: 0.9, green: 0.9, blue: 0.9, alpha: 0.5)
    private static let cutPlaneErrColor = ColorRgba(red: 1, green: 0.8, blue: 0.8, alpha: 0.5)
    private static let upperPartColor = ColorRgba(red: 0, green: 1, blue: 1)
    private static let lowerPartColor = ColorRgba(red: 1, green: 0, blue: 1)
    private static let modifierColor = ColorRgba(red: 0.75, green: 0.75, blue: 0.75, alpha: 0.5)
    // ObjectClipper::render_cut(): the contour in white, the filled cut in dark grey.
    private static let contourColor = ColorRgba(red: 1, green: 1, blue: 1)
    private static let sectionColor = ColorRgba(red: 0.25, green: 0.25, blue: 0.25)
    private static let plagColor = ColorRgba(red: 1, green: 1, blue: 0)
    private static let dowelColor = ColorRgba(red: 0.5, green: 0.5, blue: 0)
    private static let hoveredPlagColor = ColorRgba(red: 0, green: 1, blue: 1)
    private static let hoveredDowelColor = ColorRgba(red: 0, green: 0.5, blue: 0.5)
    private static let selectedPlagColor = ColorRgba(red: 0.5, green: 0.5, blue: 0.5)
    private static let selectedDowelColor = ColorRgba(red: 0.25, green: 0.25, blue: 0.25)
    private static let connectorErrColor = ColorRgba(red: 1, green: 0.3, blue: 0.3, alpha: 0.5)
    private static let hoveredErrColor = ColorRgba(red: 1, green: 0.3, blue: 0.3, alpha: 1)
    private static let cutPlaneRadiusKoef = 1.5
    private static let angleResolution = 64
    private static let scaleStepsCount = 72
    private static let scaleStepRad = 2.0 * Double.pi / Double(scaleStepsCount)
    private static let scaleLongEvery = 2
    private static let scaleLongTooth = 0.1
    private static let snapRegionsCount = 8

    private static func rotation(_ x: Double, _ y: Double, _ z: Double) -> Affine3 {
        Affine3.assemble(Vec3.zero, Vec3(x: x, y: y, z: z), Vec3(x: 1.0, y: 1.0, z: 1.0))
    }

    // mouse_position_in_local_plane(): X turns about Z then Y, Y about Y then Z.
    private static let localPlanes: LinkedHashMap<CutGrabber, Affine3> = [
        CutGrabber.x: rotation(0.0, 0.0, 0.5 * Double.pi) * rotation(0.0, -0.5 * Double.pi, 0.0),
        CutGrabber.y: rotation(0.0, 0.5 * Double.pi, 0.0) * rotation(0.0, 0.0, 0.5 * Double.pi),
        CutGrabber.zRotation: Affine3(),
    ]

    // render_rotation_snapping(): where the scale of X and of Y lies.
    private static let snappingFrames: LinkedHashMap<CutGrabber, Affine3> = [
        CutGrabber.x: rotation(0.0, 0.5 * Double.pi, 0.0) * rotation(0.0, 0.0, -Double.pi),
        CutGrabber.y: rotation(0.0, 0.0, -0.5 * Double.pi) * rotation(0.0, -0.5 * Double.pi, 0.0),
        CutGrabber.zRotation: rotation(0.0, 0.0, -0.5 * Double.pi),
    ]
}

/// The dovetail cut as a frame draws it: the plane with its grooves as
/// GL_TRIANGLES corners in the plane's frame, and the groove's angle.
final class CutDovetail: @unchecked Sendable {
    let planeTriangles: [Float]?
    let grooveAngle: Double

    init(planeTriangles: [Float]?, grooveAngle: Double) {
        self.planeTriangles = planeTriangles
        self.grooveAngle = grooveAngle
    }
}
