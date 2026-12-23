// Port of :render:scene TextureAdjustGizmo.kt of the Android version.

import CoreModel
import Foundation

/// GLGizmoTextureDisplacement's "Adjust placement" while it is on: the handle
/// of the active layer's texture, lying in the tangent plane of its paint
/// patch. `world` places the first model part (the copy's placement, times
/// the part's own); `plane` is adjust_plane_point() and `u`, `v`, `normal`
/// adjust_tangent_basis() and the patch's normal, all in that part's
/// coordinates; `handleHalf` is the panel's half size (bbox_size * 0.04 + 1).
/// The layer's `tileSize`, `rotation` (degrees), `offsetU`, `offsetV` and its
/// image's `aspect` say where the handle stands.
public struct TextureAdjustView: Hashable, Sendable {
    public var world: Transform3
    public var plane: Vector3
    public var u: Vector3
    public var v: Vector3
    public var normal: Vector3
    public var handleHalf: Double
    public var tileSize: Double
    public var rotation: Double
    public var offsetU: Double
    public var offsetV: Double
    public var aspect: Double

    public init(
        world: Transform3,
        plane: Vector3,
        u: Vector3,
        v: Vector3,
        normal: Vector3,
        handleHalf: Double,
        tileSize: Double,
        rotation: Double,
        offsetU: Double,
        offsetV: Double,
        aspect: Double
    ) {
        self.world = world
        self.plane = plane
        self.u = u
        self.v = v
        self.normal = normal
        self.handleHalf = handleHalf
        self.tileSize = tileSize
        self.rotation = rotation
        self.offsetU = offsetU
        self.offsetV = offsetV
        self.aspect = aspect
    }
}

/// The layer's placement as the handle leaves it: a finger dragging the panel
/// or an arrow moves the offset (on_mouse_adjust_texture()), two fingers
/// pinch the tile size and twist the rotation; `finished` once they let go.
public struct TextureAdjustTouch: Hashable, Sendable {
    public var offsetU: Double
    public var offsetV: Double
    public var tileSize: Double
    public var rotation: Double
    public var finished: Bool

    public init(offsetU: Double, offsetV: Double, tileSize: Double, rotation: Double, finished: Bool) {
        self.offsetU = offsetU
        self.offsetV = offsetV
        self.tileSize = tileSize
        self.rotation = rotation
        self.finished = finished
    }
}

/// AdjustHandle: the pan panel, or an arrow that keeps the drag to one axis.
enum TextureAdjustHandle: Hashable, Sendable, CaseIterable { case pan, axisU, axisV }

/// A drag of the handle: what was grabbed, the offset and the anchor-relative
/// planar point under the finger when it started (m_adjust_drag_start_*),
/// and the placement it has made so far; `pinched` once two fingers scaled or
/// turned it, after which one finger left moves it no more.
final class TextureAdjustDrag {
    let handle: TextureAdjustHandle
    let startOffsetU: Double
    let startOffsetV: Double
    let startPlanar: (first: Double, second: Double)?
    var touch: TextureAdjustTouch
    var moved = false
    var pinched = false

    init(
        handle: TextureAdjustHandle,
        startOffsetU: Double,
        startOffsetV: Double,
        startPlanar: (first: Double, second: Double)?,
        touch: TextureAdjustTouch
    ) {
        self.handle = handle
        self.startOffsetU = startOffsetU
        self.startOffsetV = startOffsetV
        self.startPlanar = startPlanar
        self.touch = touch
    }
}

enum TextureAdjustGizmo {
    /// The slider ranges of "Tile size" a pinch keeps to.
    private static let minTile = 0.2
    private static let maxTile = 200.0

    // render_adjust_texture_gizmo(): ColorRGBA::ORANGE(), and YELLOW() for what is dragged; the panel at 0.45 alpha.
    private static let orange = ColorRgba(red: 0.923, green: 0.504, blue: 0.264, alpha: 1)
    private static let yellow = ColorRgba(red: 1, green: 1, blue: 0, alpha: 1)
    private static let panelAlpha: Float = 0.45

    static func world(_ view: TextureAdjustView) -> Affine3 { Affine3(view.world.columns) }

    /// arrow_length
    private static func arrowLength(_ view: TextureAdjustView) -> Double { view.handleHalf * 2.2 }

    /// adjust_handle_center(): the handle travels with the layer's offset - the
    /// offset turned back into millimetres in the patch's plane (the non-square
    /// v scaling undone first, then the rotation and the tile size), so it sits
    /// on the anchor exactly when the offset is zero and follows a drag 1:1.
    /// `offsetU` and `offsetV` are the view's own unless they are given.
    static func handleCenter(_ view: TextureAdjustView, _ offsetU: Double? = nil, _ offsetV: Double? = nil) -> Vec3 {
        let offsetU = offsetU ?? view.offsetU
        let offsetV = offsetV ?? view.offsetV
        let rad = view.rotation * Double.pi / 180.0
        let cs = cos(rad)
        let sn = sin(rad)
        let ox = offsetU
        let oy = view.aspect > 0.0 ? offsetV / view.aspect : offsetV
        let unrotatedX = ox * cs + oy * sn
        let unrotatedY = -ox * sn + oy * cs
        let planarX = -unrotatedX * view.tileSize
        let planarY = -unrotatedY * view.tileSize
        return view.plane.vec3() + view.u.vec3() * planarX + view.v.vec3() * planarY
    }

    /// ray_plane_hit() and project_planar(): where the ray meets the plane the
    /// drag is measured against (fixed at the anchor, so the handle's own motion
    /// cannot feed back into it), as a point of the patch's u and v axes; nil
    /// when it runs along the plane or meets it behind the eye.
    static func planarAt(_ view: TextureAdjustView, _ ray: Line3) -> (first: Double, second: Double)? {
        let toLocal = world(view).inverse()
        let origin = toLocal.transformPoint(ray.a)
        let direction = toLocal.transformPoint(ray.b) - origin
        let normal = view.normal.vec3()
        let denominator = direction.dot(normal)
        if abs(denominator) < 1e-12 { return nil }
        let t = (view.plane.vec3() - origin).dot(normal) / denominator
        if t < 0.0 { return nil }
        let hit = origin + direction * t
        return (hit.dot(view.u.vec3()), hit.dot(view.v.vec3()))
    }

    /// on_mouse_adjust_texture()'s LeftDown: an arrow within `tolerance` pixels
    /// of its shaft first (their tips reach past the panel), then the panel's
    /// loose circle; nil off the handle. `project` places a world point on the
    /// screen.
    static func pick(
        _ view: TextureAdjustView,
        _ x: Double,
        _ y: Double,
        _ tolerance: Double,
        _ project: (Vec3) -> (first: Double, second: Double)?
    ) -> TextureAdjustHandle? {
        let world = world(view)
        let center = handleCenter(view)
        guard let centerScreen = project(world.transformPoint(center)) else { return nil }
        let uTip = project(world.transformPoint(center + view.u.vec3() * arrowLength(view)))
        let vTip = project(world.transformPoint(center + view.v.vec3() * arrowLength(view)))
        let corner = project(world.transformPoint(center + (view.u.vec3() + view.v.vec3()) * view.handleHalf))
        let toU = uTip.map { distanceToSegment(x, y, centerScreen, $0) } ?? Double.greatestFiniteMagnitude
        let toV = vTip.map { distanceToSegment(x, y, centerScreen, $0) } ?? Double.greatestFiniteMagnitude
        let panelRadius = corner.map { hypot($0.first - centerScreen.first, $0.second - centerScreen.second) } ?? 0.0
        let toPanel = hypot(x - centerScreen.first, y - centerScreen.second)
        if toU <= tolerance && toU <= toV { return .axisU }
        if toV <= tolerance { return .axisV }
        // A fingertip takes the panel from as far as it takes a grabber.
        if toPanel <= max(panelRadius, tolerance) { return .pan }
        return nil
    }

    /// on_mouse_adjust_texture()'s Dragging: the planar delta from where the
    /// drag started, kept to one axis by an arrow, through the tile size and
    /// the rotation and the v scaling apply_uv_transform() applies, taken off
    /// the offset the drag started from.
    static func offsetFor(
        _ view: TextureAdjustView,
        _ drag: TextureAdjustDrag,
        _ planar: (first: Double, second: Double)
    ) -> (first: Double, second: Double) {
        guard let start = drag.startPlanar else { return (drag.startOffsetU, drag.startOffsetV) }
        var dx = planar.first - start.first
        var dy = planar.second - start.second
        switch drag.handle {
        case .axisU: dy = 0.0
        case .axisV: dx = 0.0
        case .pan: break
        }
        let scale = view.tileSize > 1e-6 ? 1.0 / view.tileSize : 1.0
        let sx = dx * scale
        let sy = dy * scale
        let rad = view.rotation * Double.pi / 180.0
        let cs = cos(rad)
        let sn = sin(rad)
        let rotatedX = sx * cs - sy * sn
        let rotatedY = (sx * sn + sy * cs) * view.aspect
        return (drag.startOffsetU - rotatedX, drag.startOffsetV - rotatedY)
    }

    /// Two fingers on the handle: spreading them by `factor` scales the tile
    /// as "Tile size" does, within its range, and turning them by `turn`
    /// radians on the screen turns the texture with them, as "Rotation" does -
    /// a larger rotation turns the pattern the other way on the screen.
    static func pinched(_ touch: TextureAdjustTouch, _ factor: Double, _ turn: Double) -> TextureAdjustTouch {
        let tile = min(max(touch.tileSize * factor, minTile), maxTile)
        var rotation = (touch.rotation - turn * 180.0 / Double.pi).truncatingRemainder(dividingBy: 360.0)
        if rotation < 0.0 { rotation += 360.0 }
        var pinched = touch
        pinched.tileSize = tile
        pinched.rotation = rotation
        return pinched
    }

    /// render_adjust_texture_gizmo(): the pan panel, a square in the patch's
    /// tangent plane, and the U and V arrows along its axes, drawn over the
    /// model, what is dragged in yellow.
    static func frame(_ view: TextureAdjustView, _ dragged: TextureAdjustHandle?, _ pixelScale: Float) -> GizmoFrame {
        let world = world(view)
        let center = handleCenter(view)
        let u = view.u.vec3()
        let v = view.v.vec3()
        let half = view.handleHalf
        let corners = [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)].map { a, b in center + u * (a * half) + v * (b * half) }
        // The panel from both sides: the patch's u, v and normal need not be right-handed.
        var panel: [Float] = []
        panel.reserveCapacity(36)
        for index in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2] {
            let point = corners[index]
            panel.append(Float(point.x))
            panel.append(Float(point.y))
            panel.append(Float(point.z))
        }
        var panelColor = dragged == .pan ? yellow : orange
        panelColor.alpha = panelAlpha
        let length = arrowLength(view)
        func arrow(_ axis: Vec3, _ other: Vec3, _ active: Bool) -> GizmoLines {
            // A shaft along local +X and a small V-shaped head: (0,0)-(1,0), (1,0)-(0.82,±0.08).
            let points = [
                (Vec3(x: 0.0, y: 0.0, z: 0.0), Vec3(x: 1.0, y: 0.0, z: 0.0)),
                (Vec3(x: 1.0, y: 0.0, z: 0.0), Vec3(x: 0.82, y: 0.08, z: 0.0)),
                (Vec3(x: 1.0, y: 0.0, z: 0.0), Vec3(x: 0.82, y: -0.08, z: 0.0)),
            ]
            var segments: [Float] = []
            segments.reserveCapacity(points.count * 6)
            for (a, b) in points {
                for p in [a, b] {
                    let local = center + axis * (p.x * length) + other * (p.y * length)
                    let placed = world.transformPoint(local)
                    segments.append(Float(placed.x))
                    segments.append(Float(placed.y))
                    segments.append(Float(placed.z))
                }
            }
            return GizmoLines(segments: segments, color: active ? yellow : orange, width: 2 * pixelScale)
        }
        return GizmoFrame(
            lines: [
                arrow(u, v, dragged == .axisU),
                arrow(v, u, dragged == .axisV),
            ],
            grabbers: [],
            faces: [GizmoFace(panel, panelColor)],
            facesWorld: world
        )
    }

    /// Point-to-segment distance on the screen, for the arrow shafts.
    private static func distanceToSegment(
        _ x: Double,
        _ y: Double,
        _ a: (first: Double, second: Double),
        _ b: (first: Double, second: Double)
    ) -> Double {
        let abx = b.first - a.first
        let aby = b.second - a.second
        let length2 = abx * abx + aby * aby
        let t = length2 > 1e-9 ? min(max(((x - a.first) * abx + (y - a.second) * aby) / length2, 0.0), 1.0) : 0.0
        return hypot(x - (a.first + abx * t), y - (a.second + aby * t))
    }
}

extension Vector3 {
    fileprivate func vec3() -> Vec3 { Vec3(x: x, y: y, z: z) }
}
