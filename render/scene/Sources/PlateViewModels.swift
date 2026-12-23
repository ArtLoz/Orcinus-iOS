// Port of :render:scene PlateView.kt of the Android version: its models and
// helpers. PlateView.swift has the view and PlateViewController.swift its controller.

import CoreGraphics
import CoreModel
import Foundation

/// The scale gizmo of a volume selected alone: the transformation of the
/// reference system (Selection::get_bounding_box_in_reference_system()'s
/// trafo — none, the copy's, or the volume's own in the world) and the
/// volume's box there; the copy's transformation and the volume's own in it,
/// which the scale a drag reaches is told by (GLGizmoScale3D::get_tooltip()).
public struct VolumeScaleFrame: Hashable, Sendable {
    public var reference: Transform3
    public var box: VolumeBox
    public var instance: Transform3
    public var volume: Transform3

    public init(
        reference: Transform3,
        box: VolumeBox,
        instance: Transform3 = Transform3.identity,
        volume: Transform3 = Transform3.identity
    ) {
        self.reference = reference
        self.box = box
        self.instance = instance
        self.volume = volume
    }
}

/// A gizmo's value as a finger drags its grabber, and the finger's place in the view's pixels.
internal struct GizmoHint: Hashable, Sendable {
    var text: String
    var position: CGPoint

    init(text: String, position: CGPoint) {
        self.text = text
        self.position = position
    }
}

/// The axes' names in the gizmos' tooltips.
internal let axisNames = ["X", "Y", "Z"]

internal let defaultFilamentColor = ColorRgba(red: Float(0xF2) / 255, green: Float(0x75) / 255, blue: Float(0x4E) / 255)

/// The View menu's settings of the view (OrcaSlicer.conf): [perspective]
/// (use_perspective_camera), [autoPerspective] (auto_perspective), [axes]
/// (show_axes), [gridlines] (show_plate_gridlines) and [outline]
/// (show_outline, which the preview has not).
public struct PlateViewOptions: Hashable, Sendable {
    public var perspective: Bool
    public var autoPerspective: Bool
    public var axes: Bool
    public var gridlines: Bool
    public var outline: Bool
    /// GLCanvas3D::_is_realistic_view_enabled(): opengl_realistic_mode, which
    /// the Preview page takes with opengl_realistic_preview alone.
    public var realistic: Bool
    /// opengl_realistic_phong: the realistic view's volumes take the phong shader.
    public var phong: Bool
    /// opengl_realistic_shadows: the realistic view's shadows, none in the assembly view.
    public var shadows: ShadowMode
    /// opengl_phong_ssao: the realistic view's SSAO pass.
    public var ssao: Bool
    /// opengl_realistic_gloss: the realistic view's glossy toolpaths.
    public var gloss: Bool
    /// Plater::is_show_xray(): the canvas menu's "X-Ray", which draws the volumes see-through.
    public var xray: Bool

    public init(
        perspective: Bool = true,
        autoPerspective: Bool = false,
        axes: Bool = true,
        gridlines: Bool = true,
        outline: Bool = false,
        realistic: Bool = false,
        phong: Bool = true,
        shadows: ShadowMode = .off,
        ssao: Bool = false,
        gloss: Bool = true,
        xray: Bool = false
    ) {
        self.perspective = perspective
        self.autoPerspective = autoPerspective
        self.axes = axes
        self.gridlines = gridlines
        self.outline = outline
        self.realistic = realistic
        self.phong = phong
        self.shadows = shadows
        self.ssao = ssao
        self.gloss = gloss
        self.xray = xray
    }
}

/// The camera's position and forward direction, in world coordinates, and whether it looks in perspective.
public struct CameraEye: Hashable, Sendable {
    public var position: Vector3
    public var forward: Vector3
    public var perspective: Bool

    public init(position: Vector3, forward: Vector3, perspective: Bool) {
        self.position = position
        self.forward = forward
        self.perspective = perspective
    }
}

/// A point of a surface, with the surface's normal there, in world coordinates.
public struct SurfaceHit: Hashable, Sendable {
    public var position: Vector3
    public var normal: Vector3

    public init(position: Vector3, normal: Vector3) {
        self.position = position
        self.normal = normal
    }
}

/// A painting tool open on the object [mesh] names (GLGizmoPainterBase): what
/// it paints, and the angle from which the support tool highlights overhangs
/// (m_highlight_by_angle_threshold_deg).
public struct PaintingView: Hashable, Sendable {
    public var mesh: ScenePath
    public var kind: PaintKind
    public var overhangAngle: Double
    /// "Vertical" (m_vertical_only): a stroke keeps to the screen column where it met the model.
    public var verticalOnly: Bool
    /// "Section view" of the painted copy; null for none.
    public var section: PaintSectionView?
    /// "Horizontal" (m_horizontal_only): a stroke keeps to the screen row where it met the model.
    public var horizontalOnly: Bool
    /// The brush cursor drawn where a finger paints; null for a tool without one.
    public var cursor: PaintCursor?

    public init(
        mesh: ScenePath,
        kind: PaintKind,
        overhangAngle: Double = 0.0,
        verticalOnly: Bool = false,
        section: PaintSectionView? = nil,
        horizontalOnly: Bool = false,
        cursor: PaintCursor? = nil
    ) {
        self.mesh = mesh
        self.kind = kind
        self.overhangAngle = overhangAngle
        self.verticalOnly = verticalOnly
        self.section = section
        self.horizontalOnly = horizontalOnly
        self.cursor = cursor
    }
}

/// A painting tool's or the brim ears tool's "Section view" (ObjectClipper):
/// how far its plane has gone through the copy, 0 to 1, 0 clipping nothing;
/// the canvas section's normal, which it faces along; the point the plane passes at
/// 0.5 and how far it goes either side ([center] and [radius]: the copy's
/// offset and the radius of its box); the cut the engine made, null for none;
/// and whether the plane is level, coming down from the top
/// (set_position_by_ratio()'s vertical_normal), rather than facing the camera.
public struct PaintSectionView: Hashable, Sendable {
    public var position: Double
    /// The canvas section's normal, null until the view aimed it.
    public var normal: Vector3?
    public var center: Vector3
    public var radius: Double
    public var cut: ScenePath?
    public var level: Bool

    public init(position: Double, normal: Vector3?, center: Vector3, radius: Double, cut: ScenePath?, level: Bool = false) {
        self.position = position
        self.normal = normal
        self.center = center
        self.radius = radius
        self.cut = cut
        self.level = level
    }
}

/// The canvas section view (GLCanvas3D::SectionView) as the 3D view draws it:
/// [ratio] 0 to 1, [normal] null until the view aims it, [aims] counting "Set
/// viewing angle", whether it is the [assembly] view's own, [plane] where the
/// page placed it over the plate's objects (the assembly view places its own
/// over the spread volumes) and null while it clips nothing, and [cut] the
/// engine's cut faces of the objects.
public struct CanvasSectionView: Hashable, Sendable {
    public var ratio: Double
    public var normal: Vector3?
    public var aims: Int
    public var assembly: Bool
    public var plane: ClippingPlane?
    public var cut: ScenePath?

    public init(ratio: Double, normal: Vector3?, aims: Int, assembly: Bool = false, plane: ClippingPlane? = nil, cut: ScenePath? = nil) {
        self.ratio = ratio
        self.normal = normal
        self.aims = aims
        self.assembly = assembly
        self.plane = plane
        self.cut = cut
    }
}

/// Geometry::convex_hull() of points of the screen: Andrew's monotone chain, counterclockwise.
internal func convexHull(_ points: [(first: Double, second: Double)]) -> [(first: Double, second: Double)] {
    // distinct(): the first of equal points, which Kotlin's Pair tells by Double.equals(), by the bits, every NaN alike.
    var seen = Set<[UInt64]>()
    let distinct = points.filter { point in
        seen.insert([point.first, point.second].map { $0.isNaN ? Double.nan.bitPattern : $0.bitPattern }).inserted
    }
    let sorted = distinct.stableSorted { a, b in a.first != b.first ? a.first < b.first : a.second < b.second }
    if sorted.count < 3 { return sorted }
    func cross(_ o: (first: Double, second: Double), _ a: (first: Double, second: Double), _ b: (first: Double, second: Double)) -> Double {
        (a.first - o.first) * (b.second - o.second) - (a.second - o.second) * (b.first - o.first)
    }
    var lower: [(first: Double, second: Double)] = []
    for point in sorted {
        while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], point) <= 0 { lower.removeLast() }
        lower.append(point)
    }
    var upper: [(first: Double, second: Double)] = []
    for point in sorted.reversed() {
        while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], point) <= 0 { upper.removeLast() }
        upper.append(point)
    }
    return Array(lower.dropLast()) + Array(upper.dropLast())
}

/// Polygon::centroid(): the centre of the area of [polygon]; null for none.
internal func polygonCentroid(_ polygon: [(first: Double, second: Double)]) -> (first: Double, second: Double)? {
    if polygon.isEmpty { return nil }
    var area = 0.0
    var x = 0.0
    var y = 0.0
    for index in polygon.indices {
        let (x0, y0) = polygon[index]
        let (x1, y1) = polygon[(index + 1) % polygon.count]
        let cross = x0 * y1 - x1 * y0
        area += cross
        x += (x0 + x1) * cross
        y += (y0 + y1) * cross
    }
    if abs(area) < 1e-12 { return polygon[0] }
    return (x / (3.0 * area), y / (3.0 * area))
}
