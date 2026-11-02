// Port of :render:scene MeshTree.kt of the Android version.

import NativeBridge

/// The triangles of a large mesh in a tree of boxes, as OrcaSlicer's
/// MeshRaycaster keeps them in an AABB tree, so a ray tries the few triangles
/// near it instead of every one: a tap on a model of millions of triangles
/// takes microseconds rather than seconds.
internal final class MeshTree: @unchecked Sendable {
    /// iOS: unowned, as the mesh holds its tree: Swift counts references, where
    /// Kotlin's collector frees the two together.
    private unowned let mesh: MeshData
    /// iOS: memory of their own, which the tree frees as it goes, as Kotlin's
    /// direct buffers are freed when they are collected.
    private let nodes: UnsafeMutableRawPointer
    private let order: UnsafeMutablePointer<UInt32>

    private init(mesh: MeshData, nodes: UnsafeMutableRawPointer, order: UnsafeMutablePointer<UInt32>) {
        self.mesh = mesh
        self.nodes = nodes
        self.order = order
    }

    deinit {
        nodes.deallocate()
        order.deallocate()
    }

    /// The nearest triangle the ray from [origin] along [direction] enters ahead of it: the parameter and the triangle.
    func firstHit(_ origin: Vec3, _ direction: Vec3) -> (first: Double, second: Int)? {
        var hit = [Double](repeating: 0.0, count: 2)
        let found = mesh.vertices.withUnsafeBufferPointer { corners in
            NativeMeshes.firstHit(corners.baseAddress!, mesh.cornerCount / 3, nodes, order, ray(origin, direction), &hit)
        }
        if !found { return nil }
        return (hit[0], Int(hit[1]))
    }

    /// The parameters of every triangle the ray enters ahead of [origin], in no order.
    func allHits(_ origin: Vec3, _ direction: Vec3) -> [Double] {
        mesh.vertices.withUnsafeBufferPointer { corners in
            NativeMeshes.allHits(corners.baseAddress!, mesh.cornerCount / 3, nodes, order, ray(origin, direction))
        }
    }

    private func ray(_ origin: Vec3, _ direction: Vec3) -> [Double] {
        [origin.x, origin.y, origin.z, direction.x, direction.y, direction.z]
    }

    /// Below this many triangles trying every one is as quick.
    static let minTriangles = 4096

    static func of(_ mesh: MeshData) -> MeshTree {
        let triangles = mesh.cornerCount / 3
        let nodes = UnsafeMutableRawPointer.allocate(byteCount: NativeMeshes.nodeCount(triangles) * nodeBytes, alignment: nodeAlignment)
        let order = UnsafeMutablePointer<UInt32>.allocate(capacity: triangles)
        mesh.vertices.withUnsafeBufferPointer { corners in NativeMeshes.build(corners.baseAddress!, triangles, nodes, order) }
        return MeshTree(mesh: mesh, nodes: nodes, order: order)
    }

    /// TreeNode: two corners of floats and two indices.
    private static let nodeBytes = 32

    /// iOS: TreeNode's floats and indices are four bytes each.
    private static let nodeAlignment = 4
}
