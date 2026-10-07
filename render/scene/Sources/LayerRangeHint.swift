// Port of :render:scene LayerRangeHint.kt of the Android version.

import CoreModel

/// The height range the object list edits (GLCanvas3D::m_sidebar_field of a
/// range): from [bottom] to [top] of the copies at [indexes], with the field
/// of the range that has the focus ([field]).
public struct LayerRangeHint: Hashable, Sendable {
    public var bottom: Double
    public var top: Double
    public var field: LayerRangeEditor
    public var indexes: Set<Int>

    public init(bottom: Double, top: Double, field: LayerRangeEditor, indexes: Set<Int>) {
        self.bottom = bottom
        self.top = top
        self.field = field
        self.indexes = indexes
    }
}

/// Selection::render_sidebar_layers_hints(): a plane at either height, 10 mm
/// wider than [box] on every side; the plane of the focused field is solid,
/// the other see-through. The far one comes first, as the desktop app orders
/// them for the transparency.
internal func layerRangePlanes(_ hint: LayerRangeHint, _ box: Box3, lookingDownward: Bool) -> [GizmoFace] {
    let x1 = Float(box.min.x) - margin
    let y1 = Float(box.min.y) - margin
    let x2 = Float(box.max.x) + margin
    let y2 = Float(box.max.y) + margin
    func plane(_ height: Double, _ solid: Bool) -> GizmoFace {
        let z = Float(height)
        return GizmoFace(
            triangles: [x1, y1, z, x2, y1, z, x2, y2, z, x2, y2, z, x1, y2, z, x1, y1, z],
            color: solid ? solidPlaneColor : transparentPlaneColor
        )
    }
    let bottom = plane(hint.bottom, hint.field == .minZ)
    let top = plane(hint.top, hint.field == .maxZ)
    return lookingDownward ? [bottom, top] : [top, bottom]
}

private let margin: Float = 10

// SOLID_PLANE_COLOR and TRANSPARENT_PLANE_COLOR of Selection.cpp.
private let solidPlaneColor = ColorRgba(red: 0, green: 174 / 255, blue: 66 / 255, alpha: 1)
private let transparentPlaneColor = ColorRgba(red: 0.8, green: 0.8, blue: 0.8, alpha: 0.5)
