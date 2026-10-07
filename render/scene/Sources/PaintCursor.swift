// Port of :render:scene PaintCursor.kt of the Android version.

import CoreModel
import Foundation
import SwiftUI

/// The cursor a painting tool draws at the finger (GLGizmoPainterBase::render_cursor()), by its cursor type.
public enum PaintCursorShape: Hashable, Sendable, CaseIterable { case circle, sphere, heightRange }

/// A painting tool's brush cursor: its `shape`, m_cursor_radius and
/// m_cursor_height in millimetres, and whether the stroke paints as the right
/// mouse button would (blocking, or taking fuzzy skin off), which colours it red.
public struct PaintCursor: Hashable, Sendable {
    public var shape: PaintCursorShape
    public var radius: Double
    public var height: Double
    public var rightButton: Bool

    public init(shape: PaintCursorShape, radius: Double, height: Double, rightButton: Bool) {
        self.shape = shape
        self.radius = radius
        self.height = height
        self.rightButton = rightButton
    }
}

/// render_cursor_circle(): the circle of `radius` device pixels about
/// `center`, drawn as `steps` arcs of which every other one shows.
struct PaintCursorCircle: Hashable, Sendable {
    var center: CGPoint
    var radius: Float
    var steps: Int
    var rightButton: Bool

    init(center: CGPoint, radius: Float, steps: Int, rightButton: Bool) {
        self.center = center
        self.radius = radius
        self.steps = steps
        self.rightButton = rightButton
    }
}

/// get_cursor_sphere_left_button_color() and get_cursor_sphere_right_button_color().
private let leftButton = ColorRgba(red: 0, green: 0, blue: 1, alpha: 0.25)
private let rightButton = ColorRgba(red: 1, green: 0, blue: 0, alpha: 0.25)

extension PaintCursor {
    /// The cursor's colour while a finger paints, as the mouse button held down colours it.
    func color() -> ColorRgba { rightButton ? RenderScene.rightButton : RenderScene.leftButton }
}

/// render_cursor_circle(): as many steps as the camera's zoom (`zoom`, desktop
/// pixels per millimetre) asks for, of which the odd ones are left out.
func circleCursorSteps(_ zoom: Double) -> Int { max(2 * (4 + (252.0 * (zoom - 1.0) / (250.0 - 1.0)).toInt()), 2) }

/// The dashed circle of a painting tool's cursor, over the 3D view while a finger paints with it.
struct PaintCursorOverlay: View {
    private let controller: PlateViewController
    // collectAsState(): the flow's value from the first frame on, then every new one.
    @State private var circle: PaintCursorCircle?
    @Environment(\.displayScale) private var displayScale

    init(_ controller: PlateViewController) {
        self.controller = controller
        _circle = State(initialValue: controller.paintCircle.value)
    }

    var body: some View {
        Color.clear
            .overlay {
                if let shown = circle {
                    // Compose draws in pixels, which the circle is in: the canvas is scaled to them.
                    let width = circleLine * displayScale
                    let button = shown.rightButton ? rightButton : leftButton
                    let color = Color(.sRGB, red: Double(button.red), green: Double(button.green), blue: Double(button.blue), opacity: Double(button.alpha))
                    Canvas { context, _ in
                        context.scaleBy(x: 1 / displayScale, y: 1 / displayScale)
                        let sweep = 360 / Float(shown.steps)
                        for step in stride(from: 0, to: shown.steps, by: 2) {
                            var arc = Path()
                            arc.addArc(
                                center: shown.center,
                                radius: CGFloat(shown.radius),
                                startAngle: .degrees(Double(Float(step) * sweep)),
                                endAngle: .degrees(Double(Float(step) * sweep + sweep)),
                                clockwise: false
                            )
                            context.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: width))
                        }
                    }
                }
            }
            // The circle takes no touches: they go to the 3D view under it.
            .allowsHitTesting(false)
            .task(id: ObjectIdentifier(controller.paintCircle)) {
                for await value in controller.paintCircle.values() {
                    circle = value
                }
            }
    }
}

/// glLineWidth(1.5f) of the circle.
private let circleLine: CGFloat = 1.5

/// render_cursor_sphere(): the sphere of the cursor's radius about `hit` in
/// the world, blended into the scene's depth.
func sphereCursorFrame(_ cursor: PaintCursor, _ hit: Vec3) -> GizmoFrame {
    GizmoFrame(
        lines: [],
        grabbers: [],
        sceneFaces: [GizmoFace(GrabberMeshes.sphere.cornerPositions(), cursor.color())],
        sceneFacesWorld: Affine3.assemble(hit, Vec3.zero, Vec3(x: cursor.radius, y: cursor.radius, z: cursor.radius))
    )
}

/// render_cursor_height_range(): where every volume of the object crosses the
/// height the finger meets the model at, and the cursor's height above it,
/// both kept within `box` (bounding_box(), of the object's parts) and
/// drawn only strictly inside it (update_contours()), in white lines of
/// width 2 in the scene's depth. `volumes` are the meshes placed in the world.
func heightRangeCursorFrame(_ cursor: PaintCursor, _ hit: Vec3, _ box: Box3, _ volumes: [(first: MeshData, second: Affine3)], _ pixelScale: Float) -> GizmoFrame {
    let minZ = box.min.z
    let maxZ = box.max.z
    let cursorZ = min(max(hit.z, minZ), maxZ)
    let zs = [cursorZ, min(max(cursorZ + cursor.height, minZ), maxZ)]
    var segments: [Float] = []
    for z in zs {
        if !(minZ < z && z < maxZ) { continue }
        for (mesh, world) in volumes { contourAt(mesh, world, z, &segments) }
    }
    return GizmoFrame(
        lines: [],
        grabbers: [],
        sceneLines: [GizmoLines(segments: segments, color: ColorRgba(red: 1, green: 1, blue: 1, alpha: 1), width: 2 * pixelScale)]
    )
}

/// slice_mesh() of `mesh` placed by `world` at the height `z`: the segment
/// where each triangle crosses it, GL_LINES in the world. A corner at `z`
/// counts as above, so no triangle only touches it.
private func contourAt(_ mesh: MeshData, _ world: Affine3, _ z: Double, _ out: inout [Float]) {
    let stride = MeshFiles.floatsPerCorner
    let vertices = mesh.vertices
    var corners = [Vec3?](repeating: nil, count: 3)
    for triangle in 0..<mesh.cornerCount / 3 {
        for corner in 0..<3 {
            let at = (triangle * 3 + corner) * stride
            corners[corner] = world.transformPoint(Vec3(x: Double(vertices[at]), y: Double(vertices[at + 1]), z: Double(vertices[at + 2])))
        }
        // A triangle crossing the plane crosses it on two of its edges.
        for edge in 0..<3 {
            let a = corners[edge]!
            let b = corners[(edge + 1) % 3]!
            let aBelow = a.z < z
            if aBelow == (b.z < z) { continue }
            let low = aBelow ? a : b
            let high = aBelow ? b : a
            let t = (z - low.z) / (high.z - low.z)
            out.append(Float(low.x + (high.x - low.x) * t))
            out.append(Float(low.y + (high.y - low.y) * t))
            out.append(Float(z))
        }
    }
}
