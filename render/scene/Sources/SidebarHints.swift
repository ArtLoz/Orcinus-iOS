// Port of :render:scene SidebarHints.kt of the Android version.

import CoreModel
import Foundation

/// The rows of the move, rotate and scale windows, as GLCanvas3D::m_sidebar_field begins.
public enum SidebarField: Hashable, Sendable, CaseIterable { case position, rotation, absoluteRotation, scale, size }

/// GLCanvas3D::m_sidebar_field: the field of [axis] in the row [field] of the
/// move, rotate or scale window that is being edited
/// (GizmoObjectManipulation's handle_sidebar_focus_event()). [reference] is
/// the reference system of the window's coordinates: null for the world's,
/// the copy's placement for object coordinates, or the volume's for part
/// coordinates ([local]); [uniformScale] the scale window's "Uniform scale".
public struct SidebarHint: Hashable, Sendable {
    public var field: SidebarField
    public var axis: Int
    public var reference: Transform3?
    public var local: Bool
    public var uniformScale: Bool

    public init(
        field: SidebarField,
        axis: Int,
        reference: Transform3? = nil,
        local: Bool = false,
        uniformScale: Bool = false
    ) {
        self.field = field
        self.axis = axis
        self.reference = reference
        self.local = local
        self.uniformScale = uniformScale
    }
}

/// Selection::render_sidebar_position_hints(), render_sidebar_rotation_hints()
/// and render_sidebar_scale_hints() of [hint] about [center] turned by
/// [orient]: arrows along the field's axis, a pair of curved arrows about it,
/// or a pair of arrows either way along it, in the axis's colour (orange for
/// a uniform scale, every axis then), for gouraud_light over the cleared depth.
internal func sidebarHintMeshes(_ hint: SidebarHint, _ center: Vec3, _ orient: Affine3, _ uniformScale: Bool) -> [GizmoMesh] {
    let base = Affine3().withTranslation(center) * orient
    func rotation(x: Double = 0.0, y: Double = 0.0, z: Double = 0.0) -> Affine3 {
        Affine3.assemble(Vec3.zero, Vec3(x: x, y: y, z: z), Vec3(x: 1.0, y: 1.0, z: 1.0))
    }
    // The arrows point along their Y axis; these turn it to each axis.
    let toAxis = [rotation(z: -0.5 * Double.pi), Affine3(), rotation(x: 0.5 * Double.pi)]
    switch hint.field {
    case .position:
        return [
            GizmoMesh(key: "sidebar_arrow", mesh: SidebarHintMeshes.arrow, world: base * toAxis[hint.axis], color: GizmoColors.axes[hint.axis], emission: emission),
        ]
    case .rotation, .absoluteRotation:
        let model = base * [rotation(y: 0.5 * Double.pi), rotation(x: -0.5 * Double.pi), Affine3()][hint.axis]
        let color = GizmoColors.axes[hint.axis]
        return [
            GizmoMesh(key: "sidebar_curved_arrow", mesh: SidebarHintMeshes.curvedArrow, world: model, color: color, emission: emission),
            GizmoMesh(key: "sidebar_curved_arrow", mesh: SidebarHintMeshes.curvedArrow, world: model * rotation(z: Double.pi), color: color, emission: emission),
        ]
    case .scale, .size:
        return (0..<3).filter { $0 == hint.axis || uniformScale }.flatMap { axis -> [GizmoMesh] in
            let model = base * toAxis[axis]
            let color = uniformScale ? uniformScaleColor : GizmoColors.axes[axis]
            return [
                GizmoMesh(
                    key: "sidebar_arrow",
                    mesh: SidebarHintMeshes.arrow,
                    world: model * Affine3().withTranslation(Vec3(x: 0.0, y: scaleArrowOffset, z: 0.0)),
                    color: color,
                    emission: emission
                ),
                GizmoMesh(
                    key: "sidebar_arrow",
                    mesh: SidebarHintMeshes.arrow,
                    world: model * Affine3.assemble(Vec3(x: 0.0, y: -scaleArrowOffset, z: 0.0), Vec3(x: 0.0, y: 0.0, z: Double.pi), Vec3(x: 1.0, y: 1.0, z: 1.0)),
                    color: color,
                    emission: emission
                ),
            ]
        }
    }
}

/// render_sidebar_hints(): gouraud_light's emission_factor.
private let emission: Float = 0.05

/// render_sidebar_scale_hint(): each arrow 5 mm off the centre.
private let scaleArrowOffset = 5.0

/// Selection.cpp: UNIFORM_SCALE_COLOR, ColorRGBA::ORANGE().
private let uniformScaleColor = ColorRgba(red: 0.923, green: 0.504, blue: 0.264, alpha: 1)

/// Selection's m_arrow and m_curved_arrow.
internal enum SidebarHintMeshes {
    /// straight_arrow(10, 5, 5, 10, 1).
    static let arrow: MeshData = straightArrow(tipWidth: 10, tipHeight: 5, stemWidth: 5, stemHeight: 10, thickness: 1)

    /// circular_arrow(16, 10, 5, 10, 5, 1).
    static let curvedArrow: MeshData =
        circularArrow(resolution: 16, radius: 10, tipHeight: 5, tipWidth: 10, stemWidth: 5, thickness: 1)

    /// GLModel.cpp: straight_arrow(), up the Y axis from the origin.
    private static func straightArrow(tipWidth: Float, tipHeight: Float, stemWidth: Float, stemHeight: Float, thickness: Float) -> MeshData {
        let data = Geometry()
        let halfThickness = 0.5 * thickness
        let halfStemWidth = 0.5 * stemWidth
        let halfTipWidth = 0.5 * tipWidth
        let totalHeight = tipHeight + stemHeight

        // top face vertices
        for z in [halfThickness, -halfThickness] {
            let normal: [Float] = [0, 0, z > 0 ? 1 : -1]
            data.vertex(halfStemWidth, 0, z, normal)
            data.vertex(halfStemWidth, stemHeight, z, normal)
            data.vertex(halfTipWidth, stemHeight, z, normal)
            data.vertex(0, totalHeight, z, normal)
            data.vertex(-halfTipWidth, stemHeight, z, normal)
            data.vertex(-halfStemWidth, stemHeight, z, normal)
            data.vertex(-halfStemWidth, 0, z, normal)
        }
        // top face triangles
        data.triangles(0, 1, 6, 6, 1, 5, 4, 5, 3, 5, 1, 3, 1, 2, 3)
        // bottom face triangles
        data.triangles(7, 13, 8, 13, 12, 8, 12, 11, 10, 8, 12, 10, 9, 8, 10)

        // side faces vertices
        func side(_ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float, _ normal: [Float]) {
            data.vertex(x1, y1, -halfThickness, normal)
            data.vertex(x2, y2, -halfThickness, normal)
            data.vertex(x1, y1, halfThickness, normal)
            data.vertex(x2, y2, halfThickness, normal)
        }
        side(halfStemWidth, 0, halfStemWidth, stemHeight, [1, 0, 0])
        side(halfStemWidth, stemHeight, halfTipWidth, stemHeight, [0, -1, 0])
        side(halfTipWidth, stemHeight, 0, totalHeight, normalized(tipHeight, halfTipWidth))
        side(0, totalHeight, -halfTipWidth, stemHeight, normalized(-tipHeight, halfTipWidth))
        side(-halfTipWidth, stemHeight, -halfStemWidth, stemHeight, [0, -1, 0])
        side(-halfStemWidth, stemHeight, -halfStemWidth, 0, [-1, 0, 0])
        side(-halfStemWidth, 0, halfStemWidth, 0, [0, -1, 0])

        // side face triangles
        for i in 0..<7 {
            let ii = i * 4
            data.triangles(14 + ii, 15 + ii, 17 + ii, 14 + ii, 17 + ii, 16 + ii)
        }
        return data.mesh()
    }

    /// GLModel.cpp: circular_arrow(), a quarter turn about Z at [radius] from the origin, its tip at the Y axis.
    private static func circularArrow(resolution: Int, radius: Float, tipHeight: Float, tipWidth: Float, stemWidth: Float, thickness: Float) -> MeshData {
        let data = Geometry()
        let halfThickness = 0.5 * thickness
        let halfStemWidth = 0.5 * stemWidth
        let halfTipWidth = 0.5 * tipWidth
        let outerRadius = radius + halfStemWidth
        let innerRadius = radius - halfStemWidth
        let stepAngle = 0.5 * Float(Double.pi) / Float(resolution)

        // tip
        // top and bottom face vertices
        for z in [halfThickness, -halfThickness] {
            let normal: [Float] = [0, 0, z > 0 ? 1 : -1]
            data.vertex(0, outerRadius, z, normal)
            data.vertex(0, radius + halfTipWidth, z, normal)
            data.vertex(-tipHeight, radius, z, normal)
            data.vertex(0, radius - halfTipWidth, z, normal)
            data.vertex(0, innerRadius, z, normal)
        }
        // top face triangles
        data.triangles(0, 1, 2, 0, 2, 4, 4, 2, 3)
        // bottom face triangles
        data.triangles(5, 7, 6, 5, 9, 7, 9, 8, 7)

        // side faces vertices
        func side(_ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float, _ normal: [Float]) {
            data.vertex(x1, y1, -halfThickness, normal)
            data.vertex(x2, y2, -halfThickness, normal)
            data.vertex(x1, y1, halfThickness, normal)
            data.vertex(x2, y2, halfThickness, normal)
        }
        side(0, outerRadius, 0, radius + halfTipWidth, [1, 0, 0])
        side(0, radius + halfTipWidth, -tipHeight, radius, normalized(-halfTipWidth, tipHeight))
        side(-tipHeight, radius, 0, radius - halfTipWidth, normalized(-halfTipWidth, -tipHeight))
        side(0, radius - halfTipWidth, 0, innerRadius, [1, 0, 0])

        // side face triangles
        for i in 0..<4 {
            let ii = i * 4
            data.triangles(10 + ii, 11 + ii, 13 + ii, 10 + ii, 13 + ii, 12 + ii)
        }

        // stem
        // top and bottom face vertices
        for z in [halfThickness, -halfThickness] {
            let normal: [Float] = [0, 0, z > 0 ? 1 : -1]
            for r in [innerRadius, outerRadius] {
                for i in 0...resolution {
                    let angle = Float(i) * stepAngle
                    data.vertex(r * sinF(angle), r * cosF(angle), z, normal)
                }
            }
        }
        // top face triangles
        for i in 0..<resolution {
            data.triangles(26 + i, 27 + i, 27 + resolution + i, 27 + i, 28 + resolution + i, 27 + resolution + i)
        }
        // bottom face triangles
        for i in 0..<resolution {
            data.triangles(28 + 2 * resolution + i, 29 + 3 * resolution + i, 29 + 2 * resolution + i)
            data.triangles(29 + 2 * resolution + i, 29 + 3 * resolution + i, 30 + 3 * resolution + i)
        }

        // side faces vertices and triangles
        for z in [-halfThickness, halfThickness] {
            for i in 0...resolution {
                let angle = Float(i) * stepAngle
                let c = cosF(angle)
                let s = sinF(angle)
                data.vertex(innerRadius * s, innerRadius * c, z, [-s, -c, 0])
            }
        }
        var firstId = 26 + 4 * (resolution + 1)
        for i in 0..<resolution {
            let ii = firstId + i
            data.triangles(ii, ii + 1, ii + resolution + 2, ii, ii + resolution + 2, ii + resolution + 1)
        }

        data.vertex(innerRadius, 0, -halfThickness, [0, -1, 0])
        data.vertex(outerRadius, 0, -halfThickness, [0, -1, 0])
        data.vertex(innerRadius, 0, halfThickness, [0, -1, 0])
        data.vertex(outerRadius, 0, halfThickness, [0, -1, 0])
        firstId = 26 + 6 * (resolution + 1)
        data.triangles(firstId, firstId + 1, firstId + 3, firstId, firstId + 3, firstId + 2)

        for z in [-halfThickness, halfThickness] {
            for i in stride(from: resolution, through: 0, by: -1) {
                let angle = Float(i) * stepAngle
                let c = cosF(angle)
                let s = sinF(angle)
                data.vertex(outerRadius * s, outerRadius * c, z, [s, c, 0])
            }
        }
        firstId = 30 + 6 * (resolution + 1)
        for i in 0..<resolution {
            let ii = firstId + i
            data.triangles(ii, ii + 1, ii + resolution + 2, ii, ii + resolution + 2, ii + resolution + 1)
        }
        return data.mesh()
    }

    private static func normalized(_ x: Float, _ y: Float) -> [Float] {
        // kotlin.math.hypot(Float, Float), in double precision.
        let length = Float(hypot(Double(x), Double(y)))
        return [x / length, y / length, 0]
    }

    /// kotlin.math.sin(Float) and cos(Float), in double precision.
    private static func sinF(_ angle: Float) -> Float { Float(sin(Double(angle))) }

    private static func cosF(_ angle: Float) -> Float { Float(cos(Double(angle))) }

    /// GLModel::Geometry of the P3N3 layout.
    private final class Geometry {
        private var positions: [Float] = []
        private var normals: [Float] = []
        private var indices: [Int] = []

        func vertex(_ x: Float, _ y: Float, _ z: Float, _ normal: [Float]) {
            positions += [x, y, z]
            normals += normal
        }

        func triangles(_ corners: Int...) {
            indices += corners
        }

        // The arrows' own indices are in range: no IOException comes of them.
        func mesh() -> MeshData { try! MeshFiles.fromVertexNormals(positions, normals, indices) }
    }
}
