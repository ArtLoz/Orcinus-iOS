// Port of :render:scene SelectionBox.kt of the Android version.

import CoreModel
import Foundation

/// A box Selection::render_bounding_box() frames: [box] in the coordinates
/// [transform] turns into the world's, with arrows under it while the copy's
/// auto drop is off, white, or yellow ([yellow]) in the assembly view and for
/// the same volume in the other copies (render_synchronized_volumes()).
internal final class SelectionBracket: @unchecked Sendable {
    let box: Box3
    let transform: Affine3
    let autoDrop: Bool
    let yellow: Bool

    init(box: Box3, transform: Affine3, autoDrop: Bool, yellow: Bool) {
        self.box = box
        self.transform = transform
        self.autoDrop = autoDrop
        self.yellow = yellow
    }
}

/// The extents of meshes along the axes of a transformation, from every point
/// of the mesh once for each linear part (TriangleMesh::transformed_bounding_box()
/// of the convex hull, whose points reach as far): a move only shifts them.
internal final class MeshExtents: @unchecked Sendable {
    /// LinkedHashMap's key of a mesh, by identity, and a linear part, whose
    /// doubles compare as Kotlin's do.
    private struct Key: Hashable {
        let mesh: MeshData
        let linear: [UInt64]

        init(_ mesh: MeshData, _ linear: [Double]) {
            self.mesh = mesh
            // Double.equals(): by the bits, every NaN alike.
            self.linear = linear.map { $0.isNaN ? Double.nan.bitPattern : $0.bitPattern }
        }

        static func == (lhs: Key, rhs: Key) -> Bool { lhs.mesh === rhs.mesh && lhs.linear == rhs.linear }

        func hash(into hasher: inout Hasher) {
            hasher.combine(ObjectIdentifier(mesh))
            hasher.combine(linear)
        }
    }

    /// LinkedHashMap(16, 0.75f, true) with removeEldestEntry(): the boxes in
    /// the order they were last read, the eldest forgotten past MAX_BOXES.
    private var boxes: [Key: Box3] = [:]
    private var accessOrder: [Key] = []

    /// The box of [mesh]'s points through [transform].
    func of(_ mesh: MeshData, _ transform: Affine3) -> Box3 {
        let linear = (0..<3).flatMap { row in (0..<3).map { column in transform[row, column] } }
        let key = Key(mesh, linear)
        let box: Box3
        if let cached = boxes[key] {
            accessOrder.removeAll { $0 == key }
            accessOrder.append(key)
            box = cached
        } else {
            box = {
                if mesh.cornerCount == 0 { return Box3(min: Vec3.zero, max: Vec3.zero) }
                let linearPart = transform.withTranslation(Vec3.zero)
                let vertices = mesh.vertices
                var minX = Double.greatestFiniteMagnitude
                var minY = Double.greatestFiniteMagnitude
                var minZ = Double.greatestFiniteMagnitude
                var maxX = -Double.greatestFiniteMagnitude
                var maxY = -Double.greatestFiniteMagnitude
                var maxZ = -Double.greatestFiniteMagnitude
                for corner in 0..<mesh.cornerCount {
                    let offset = corner * MeshFiles.floatsPerCorner
                    let point = linearPart.transformPoint(
                        Vec3(x: Double(vertices[offset]), y: Double(vertices[offset + 1]), z: Double(vertices[offset + 2]))
                    )
                    minX = min(minX, point.x)
                    minY = min(minY, point.y)
                    minZ = min(minZ, point.z)
                    maxX = max(maxX, point.x)
                    maxY = max(maxY, point.y)
                    maxZ = max(maxZ, point.z)
                }
                return Box3(min: Vec3(x: minX, y: minY, z: minZ), max: Vec3(x: maxX, y: maxY, z: maxZ))
            }()
            boxes[key] = box
            accessOrder.append(key)
            if boxes.count > MeshExtents.maxBoxes {
                boxes.removeValue(forKey: accessOrder.removeFirst())
            }
        }
        let shift = transform.translation()
        return Box3(min: box.min + shift, max: box.max + shift)
    }

    /// Forgets the meshes no longer in the scene.
    func retain(_ meshes: [MeshData]) {
        let kept = Set(meshes.map(ObjectIdentifier.init))
        boxes = boxes.filter { kept.contains(ObjectIdentifier($0.key.mesh)) }
        accessOrder.removeAll { !kept.contains(ObjectIdentifier($0.mesh)) }
    }

    private static let maxBoxes = 256
}

internal enum SelectionBoxes {
    /// Selection::get_bounding_box_in_reference_system(): the box of the
    /// [volumes]' points along the axes of [reference] without its scale (the
    /// world's for none), and the rotation that turns it into the world. A
    /// volume alone in its own coordinates ([centre], its origin in the world)
    /// is boxed about that origin, as far as it reaches either way, for a
    /// volume not centred on it, as a text aligned to the right.
    static func inReference(_ volumes: [SceneObject], _ reference: Affine3?, _ extents: MeshExtents, centre: Vec3? = nil) -> (first: Box3, second: Affine3) {
        let basis = reference.map(rotationOf) ?? Affine3()
        let toBasis = basis.inverse()
        let boxes = volumes.map { extents.of($0.mesh, toBasis * $0.world) }
        // Kotlin's reduce(), which an empty list fails.
        precondition(!boxes.isEmpty, "Empty collection can't be reduced.")
        let box = boxes.dropFirst().reduce(boxes[0]) { $0.merge($1) }
        guard let centre else { return (box, basis) }
        let axes = [basis.transformVector(Vec3.unitX), basis.transformVector(Vec3.unitY), basis.transformVector(Vec3.unitZ)]
        let c = axes.map { $0.dot(centre) }
        let min = [box.min.x, box.min.y, box.min.z]
        let max = [box.max.x, box.max.y, box.max.z]
        let half = (0..<3).map { Swift.max(abs(c[$0] - min[$0]), abs(c[$0] - max[$0])) }
        return (
            Box3(min: Vec3(x: c[0] - half[0], y: c[1] - half[1], z: c[2] - half[2]), max: Vec3(x: c[0] + half[0], y: c[1] + half[1], z: c[2] + half[2])),
            basis
        )
    }

    /// Transformation::reset_scaling_factor() without the offset: the rotation of [transform].
    static func rotationOf(_ transform: Affine3) -> Affine3 {
        Affine3(Transform3(columns: transform.elements()).rotationPart().columns)
    }
}
