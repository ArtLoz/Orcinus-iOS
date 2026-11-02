internal import CxxStdlib
internal import OrcaEngine

// The Android version's :render:scene NativeMeshes.kt with its JNI bridge
// scene_bridge.cpp: the 3D view's native helpers, mesh_tree.hpp and
// convex_hull.hpp of upstream/android, which OrcaEngine.framework carries as
// liborcinus_scene.so carries them on Android.
//
// iOS: Kotlin hands the C++ direct buffers, whose addresses the JNI bridge
// takes; Swift hands it the memory of its arrays, which the caller holds for
// the call (withUnsafeBufferPointer()).

/// liborcinus_scene.so, as scene_bridge.cpp exposes it: mesh_tree.hpp over the caller's memory, and convex_hull.hpp.
public enum NativeMeshes {
    public static func nodeCount(_ triangles: Int) -> Int {
        orcinus.scene.tree_node_count(triangles)
    }

    /// iOS: [nodes] is nodeCount() nodes of 32 bytes (TreeNode), [order] a triangle index each.
    public static func build(_ corners: UnsafePointer<Float>, _ triangles: Int, _ nodes: UnsafeMutableRawPointer, _ order: UnsafeMutablePointer<UInt32>) {
        orcinus.scene.build_tree(corners, triangles, nodes.assumingMemoryBound(to: orcinus.scene.TreeNode.self), order)
    }

    /// [ray]: origin then direction; [hit] receives the parameter and the triangle.
    public static func firstHit(
        _ corners: UnsafePointer<Float>,
        _ triangles: Int,
        _ nodes: UnsafeRawPointer,
        _ order: UnsafePointer<UInt32>,
        _ ray: [Double],
        _ hit: inout [Double]
    ) -> Bool {
        var t = 0.0
        var triangle: UInt32 = 0
        if !orcinus.scene.first_hit(corners, nodes.assumingMemoryBound(to: orcinus.scene.TreeNode.self), order, triangles, toRay(ray), &t, &triangle) {
            return false
        }
        hit[0] = t
        hit[1] = Double(triangle)
        return true
    }

    public static func allHits(_ corners: UnsafePointer<Float>, _ triangles: Int, _ nodes: UnsafeRawPointer, _ order: UnsafePointer<UInt32>, _ ray: [Double]) -> [Double] {
        // iOS: std::vector<double>, by the name the toolpaths viewer gives it.
        var hits = orcinus.bridge.toolpaths.DoubleList()
        orcinus.scene.all_hits(corners, nodes.assumingMemoryBound(to: orcinus.scene.TreeNode.self), order, triangles, toRay(ray), &hits)
        return Array(hits)
    }

    /// The vertices of the convex hull of [positions] (x, y, z each), x, y, z each; empty when qhull finds no hull.
    public static func convexHull(_ positions: [Float]) -> [Float] {
        let hull = positions.withUnsafeBufferPointer { points in orcinus.scene.convex_hull_points(points.baseAddress, points.count / 3) }
        return Array(hull)
    }

    /// to_ray() of scene_bridge.cpp: origin then direction.
    private static func toRay(_ values: [Double]) -> orcinus.scene.Ray {
        var ray = orcinus.scene.Ray()
        ray.origin = (values[0], values[1], values[2])
        ray.direction = (values[3], values[4], values[5])
        return ray
    }
}
