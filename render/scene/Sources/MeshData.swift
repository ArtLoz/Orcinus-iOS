// Port of :render:scene MeshData.kt of the Android version.

import Foundation
import NativeBridge
import Synchronization

/// Triangles ready for the GPU the way OrcaSlicer's GLModel::init_from() lays
/// them out: every corner has its own vertex with the face normal, so faces are
/// shaded flat. [vertices] holds x, y, z, nx, ny, nz per corner.
///
/// iOS: [vertices] is an array of Swift's, which Kotlin's direct buffer stands
/// for: Swift's arrays live in the app's memory, bound by the device's memory
/// alone, where Android's direct buffers live in the Java heap (see
/// nativeBuffer() of MeshData.kt).
internal final class MeshData: @unchecked Sendable {
    let vertices: [Float]
    let cornerCount: Int
    /// Bounds of the mesh in its own coordinates.
    let bounds: Box3
    /// GLVolume::convex_hull() of a large mesh: the vertices of its convex hull,
    /// x, y, z each, which reach as far as the mesh in every direction; null
    /// for a small mesh, whose corners serve as well.
    let hull: [Float]?
    /// iOS only: of a mesh that is only drawn, where its corners are taken from; null for one that keeps them.
    private let corners: DrawnCorners?

    init(vertices: [Float], cornerCount: Int, bounds: Box3, hull: [Float]? = nil) {
        self.vertices = vertices
        self.cornerCount = cornerCount
        self.bounds = bounds
        self.hull = hull
        corners = nil
    }

    /// iOS only: [mesh] to be drawn and nothing else: it has its bounds, and
    /// gives its corners to the GPU without keeping them. [read] reads it again.
    init(drawn mesh: MeshData, _ read: @escaping @Sendable () throws -> MeshData) {
        vertices = []
        cornerCount = 0
        bounds = mesh.bounds
        hull = nil
        corners = DrawnCorners(mesh.vertices) { try read().vertices }
    }

    /// The corners to draw, laid out as [vertices].
    func takeVertices() -> [Float] {
        corners?.take() ?? vertices
    }

    /// The tree a large mesh's rays find its triangles with, built the first
    /// time it is asked for; null for a small mesh, whose triangles are tried
    /// one by one.
    var tree: MeshTree? {
        treeState.withLock { state -> MeshTree? in
            if let built = state { return built }
            let built = cornerCount / 3 >= MeshTree.minTriangles ? MeshTree.of(self) : nil
            state = .some(built)
            return built
        }
    }

    /// Kotlin's `by lazy`, which builds the tree once, under its lock: nil until it is built.
    private let treeState = Mutex<MeshTree??>(nil)
}

/// The corners of a mesh until the GPU has them: the shells of a large model take
/// tens of megabytes, which the slice needs more.
private final class DrawnCorners: Sendable {
    private let first: Mutex<[Float]?>
    private let read: @Sendable () throws -> [Float]

    init(_ first: [Float], _ read: @escaping @Sendable () throws -> [Float]) {
        self.first = Mutex(first)
        self.read = read
    }

    /// The corners as they were read, and from the file once more when a new GL context asks again.
    func take() -> [Float] {
        let kept = first.withLock { first in
            let kept = first
            first = nil
            return kept
        }
        return kept ?? (try? read()) ?? []
    }
}

/// java.io.IOException, which a mesh that cannot be read throws.
internal struct IOException: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// Every corner's position of the [cornerCount] corners in [vertices].
///
/// iOS: read where the array holds them. Kotlin reads them CORNERS_PER_READ at
/// a time, since Android reads each number of a direct buffer with a native
/// call and a run of them with one; Swift reads its arrays with neither.
internal func forEachCorner(_ vertices: [Float], _ cornerCount: Int, _ action: (_ corner: Int, _ x: Float, _ y: Float, _ z: Float) -> Void) {
    let stride = MeshFiles.floatsPerCorner
    vertices.withUnsafeBufferPointer { source in
        for corner in 0..<cornerCount {
            let at = corner * stride
            action(corner, source[at], source[at + 1], source[at + 2])
        }
    }
}

extension MeshData {
    func forEachCorner(_ action: (_ corner: Int, _ x: Float, _ y: Float, _ z: Float) -> Void) {
        RenderScene.forEachCorner(vertices, cornerCount, action)
    }

    /// The points of the mesh as far out as it reaches: the vertices of its convex
    /// hull, as OrcaSlicer finds a volume's lowest point, boxes, bounding sphere and
    /// outline on the screen from GLVolume::convex_hull(), or every corner of a
    /// mesh without one.
    func forEachOuterPoint(_ action: (_ x: Float, _ y: Float, _ z: Float) -> Void) {
        guard let hull else {
            forEachCorner { _, x, y, z in action(x, y, z) }
            return
        }
        for point in 0..<hull.count / 3 { action(hull[point * 3], hull[point * 3 + 1], hull[point * 3 + 2]) }
    }
}

/// The three edges of every triangle of [mesh] as GL_LINES segments: x, y, z per end.
internal func triangleEdges(_ mesh: MeshData) -> [Float] {
    var edges: [Float] = []
    edges.reserveCapacity(mesh.cornerCount / 3 * 18)
    var triangle = [Float](repeating: 0, count: 9)
    var segments = [Float](repeating: 0, count: 18)
    mesh.forEachCorner { corner, x, y, z in
        let at = corner % 3 * 3
        triangle[at] = x
        triangle[at + 1] = y
        triangle[at + 2] = z
        if corner % 3 == 2 {
            var out = 0
            for edge in 0..<3 {
                for end in 0..<2 {
                    let from = (edge + end) % 3 * 3
                    for axis in 0..<3 {
                        segments[out] = triangle[from + axis]
                        out += 1
                    }
                }
            }
            edges.append(contentsOf: segments)
        }
    }
    return edges
}

// iOS: nativeBuffer() and SHARED_MEMORY_MIN_BYTES have no counterpart. Kotlin
// puts a large buffer in shared memory, outside the Java heap, whose limit a
// model of a few million triangles exceeds; Swift's arrays are bound by the
// device's memory alone already.

extension MeshData {
    /// The corners of [this] as GL_TRIANGLES points: x, y, z per corner.
    func cornerPositions() -> [Float] {
        var positions = [Float](repeating: 0, count: cornerCount * 3)
        forEachCorner { corner, x, y, z in
            positions[corner * 3] = x
            positions[corner * 3 + 1] = y
            positions[corner * 3 + 2] = z
        }
        return positions
    }
}

internal enum MeshFiles {
    private static let magic: [UInt8] = [UInt8(ascii: "O"), UInt8(ascii: "M"), UInt8(ascii: "S"), UInt8(ascii: "H")]
    private static let version = 1
    private static let headerBytes = 16
    static let floatsPerCorner = 6

    /// Reads a mesh file written by the engine (see mesh_file_magic in
    /// orca_engine_adapter.hpp); with [smooth], with the realistic view's smooth
    /// normals rather than the faces' own; with [hull], with the convex hull of
    /// a large mesh, which takes qhull a second or two for millions of vertices.
    /// iOS: the file is mapped, as Android maps it, and a file that cannot be read throws Foundation's error.
    static func read(_ file: URL, _ smooth: Bool = false, _ hull: Bool = false) throws -> MeshData {
        let buffer = try Data(contentsOf: file, options: .alwaysMapped)
        return try read(buffer, smooth, hull)
    }

    /// iOS: [buffer] is the bytes from the buffer's position to its limit, little-endian.
    static func read(_ buffer: Data, _ smooth: Bool = false, _ hull: Bool = false) throws -> MeshData {
        try buffer.withUnsafeBytes { (data: UnsafeRawBufferPointer) throws -> MeshData in
            let (positions, indices, triangleCount) = try contents(data)
            // ModelVolume::calculate_convex_hull(): its_convex_hull() of the vertices.
            let outline = hull && triangleCount >= MeshTree.minTriangles ? NativeMeshes.convexHull(positions) : nil
            return try build(positions, indices, triangleCount, smooth, outline.flatMap { $0.isEmpty ? nil : $0 })
        }
    }

    /// iOS: the checks and the arrays of read(), which readUnpainted() needs too.
    private static func contents(_ data: UnsafeRawBufferPointer) throws -> (positions: [Float], indices: UnsafeRawBufferPointer, triangleCount: Int) {
        if data.count < headerBytes { throw IOException("Mesh file is truncated") }
        if !data.prefix(4).elementsEqual(magic) { throw IOException("Not a mesh file") }
        let version = Int(int32(data, 4))
        if version != Self.version { throw IOException("Unsupported mesh file version \(version)") }
        let vertexCount = Int(int32(data, 8))
        let triangleCount = Int(int32(data, 12))
        if vertexCount < 0 || triangleCount < 0 { throw IOException("Mesh file is corrupt") }
        let expected = headerBytes + 12 * vertexCount + 12 * triangleCount
        if data.count < expected { throw IOException("Mesh file is truncated") }

        // The positions are read whole, which the triangles pick from in any order.
        // iOS: copied as they lie, little-endian as every iOS device is.
        let indicesStart = headerBytes + 12 * vertexCount
        var positions = [Float](repeating: 0, count: vertexCount * 3)
        positions.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(rebasing: data[headerBytes..<indicesStart])) }
        return (positions, UnsafeRawBufferPointer(rebasing: data[indicesStart..<expected]), triangleCount)
    }

    /// iOS only: the triangles of [file] that are none of the [painted] meshes'
    /// (TriangleSelector::get_facets()' state 0, which the engine does not
    /// write). A triangle the brush has split comes whole, with its paint over it.
    static func readUnpainted(_ file: URL, _ painted: [URL], _ smooth: Bool = false) throws -> MeshData {
        var paint = Set<UInt64>()
        for url in painted {
            let mesh = try Data(contentsOf: url, options: .alwaysMapped)
            try forEachTriangle(mesh) { _, hash in paint.insert(hash) }
        }
        let buffer = try Data(contentsOf: file, options: .alwaysMapped)
        var rest: [Int32] = []
        var positions: [Float] = []
        try forEachTriangle(buffer, { positions = $0 }) { triangle, hash in
            if !paint.contains(hash) { rest += [triangle.0, triangle.1, triangle.2] }
        }
        return try rest.withUnsafeBytes { try build(positions, $0, rest.count / 3, smooth) }
    }

    /// Every triangle of a mesh file: its vertex indices, little-endian, and a hash of its corners' positions.
    private static func forEachTriangle(
        _ buffer: Data, _ positions: ([Float]) -> Void = { _ in }, _ action: (_ triangle: (Int32, Int32, Int32), _ hash: UInt64) -> Void
    ) throws {
        try buffer.withUnsafeBytes { data in
            let file = try contents(data)
            positions(file.positions)
            let vertexCount = file.positions.count / 3
            try file.positions.withUnsafeBufferPointer { points in
                for triangle in 0..<file.triangleCount {
                    var hash: UInt64 = 0
                    var corners: (Int32, Int32, Int32) = (0, 0, 0)
                    for k in 0..<3 {
                        let vertex = index(file.indices, triangle * 3 + k)
                        if vertex < 0 || vertex >= vertexCount { throw IOException("Mesh file is corrupt") }
                        for axis in 0..<3 {
                            hash = (hash ^ UInt64(points[vertex * 3 + axis].bitPattern)) &* 0x9E37_79B9_7F4A_7C15
                            hash ^= hash >> 32
                        }
                        let word = Int32(truncatingIfNeeded: vertex).littleEndian
                        if k == 0 { corners.0 = word } else if k == 1 { corners.1 = word } else { corners.2 = word }
                    }
                    action(corners, hash)
                }
            }
        }
    }

    /// A mesh built in code, as indexed_triangle_set: x, y, z per vertex and three vertex indices per triangle.
    static func fromIndexed(_ positions: [Float], _ indices: [Int], smooth: Bool = false) throws -> MeshData {
        // iOS: the indices as the 32-bit numbers of Kotlin's IntArray, which build() reads as it reads a file's.
        let words = indices.map { Int32(clamping: $0).littleEndian }
        return try words.withUnsafeBytes { try build(positions, $0, indices.count / 3, smooth) }
    }

    /// GLModel::Geometry of the EVertexLayout::P3N3 layout, as smooth_sphere()
    /// and its kind make it: x, y, z and the normal of every vertex, and three
    /// vertex indices per triangle.
    static func fromVertexNormals(_ positions: [Float], _ normals: [Float], _ indices: [Int]) throws -> MeshData {
        var vertices: [Float] = []
        vertices.reserveCapacity(indices.count * floatsPerCorner)
        for index in indices {
            if index < 0 || index * 3 + 2 >= positions.count || index * 3 + 2 >= normals.count { throw IOException("Mesh is corrupt") }
            vertices.append(contentsOf: positions[index * 3..<index * 3 + 3])
            vertices.append(contentsOf: normals[index * 3..<index * 3 + 3])
        }
        let corners = (0..<positions.count / 3).map { Vec3(x: Double(positions[$0 * 3]), y: Double(positions[$0 * 3 + 1]), z: Double(positions[$0 * 3 + 2])) }
        let bounds = corners.isEmpty ? Box3(min: Vec3.zero, max: Vec3.zero) : Box3.of(corners)
        return MeshData(vertices: vertices, cornerCount: indices.count, bounds: bounds)
    }

    /// GLModel::init_from(const indexed_triangle_set&): a vertex per corner,
    /// with the face's normal, or with "Smooth normals"
    /// ([smooth]) the corner's normal of igl::per_corner_normals() at 5 degrees.
    ///
    /// iOS: [indices] are little-endian 32-bit numbers, three a triangle, read
    /// where they lie as Kotlin's IntBuffer reads a mapped file's. The corners
    /// are written where the array holds them: Kotlin reads the triangles and
    /// writes the corners TRIANGLES_PER_READ at a time, since Android reads and
    /// writes each number of a direct buffer with a native call.
    private static func build(_ positions: [Float], _ indices: UnsafeRawBufferPointer, _ triangleCount: Int, _ smooth: Bool, _ hull: [Float]? = nil) throws -> MeshData {
        let vertexCount = positions.count / 3
        for corner in 0..<triangleCount * 3 {
            let vertex = index(indices, corner)
            if vertex < 0 || vertex >= vertexCount { throw IOException("Mesh file is corrupt") }
        }
        let smoothNormals = smooth ? cornerNormals(positions, indices, vertexCount, triangleCount, smoothCornerThresholdDegrees) : nil
        let cornerCount = triangleCount * 3
        var minX = Float.greatestFiniteMagnitude
        var minY = Float.greatestFiniteMagnitude
        var minZ = Float.greatestFiniteMagnitude
        var maxX = -Float.greatestFiniteMagnitude
        var maxY = -Float.greatestFiniteMagnitude
        var maxZ = -Float.greatestFiniteMagnitude
        let vertices = [Float](unsafeUninitializedCapacity: cornerCount * floatsPerCorner) { corners, initialized in
            positions.withUnsafeBufferPointer { positions in
                var out = 0
                var at = [Int](repeating: 0, count: 3)
                for triangle in 0..<triangleCount {
                    for k in 0..<3 { at[k] = index(indices, triangle * 3 + k) * 3 }
                    let c0 = at[0]
                    let c1 = at[1]
                    let c2 = at[2]
                    // face_normal_normalized(): (v1 - v0) x (v2 - v1), normalized.
                    let ax = positions[c1] - positions[c0]
                    let ay = positions[c1 + 1] - positions[c0 + 1]
                    let az = positions[c1 + 2] - positions[c0 + 2]
                    let bx = positions[c2] - positions[c1]
                    let by = positions[c2 + 1] - positions[c1 + 1]
                    let bz = positions[c2 + 2] - positions[c1 + 2]
                    var nx = ay * bz - az * by
                    var ny = az * bx - ax * bz
                    var nz = ax * by - ay * bx
                    let length = sqrt(nx * nx + ny * ny + nz * nz)
                    if length > 0 {
                        nx /= length
                        ny /= length
                        nz /= length
                    }
                    for k in 0..<3 {
                        let x = positions[at[k]]
                        let y = positions[at[k] + 1]
                        let z = positions[at[k] + 2]
                        corners[out] = x
                        corners[out + 1] = y
                        corners[out + 2] = z
                        if let smoothNormals {
                            let normal = (triangle * 3 + k) * 3
                            corners[out + 3] = smoothNormals[normal]
                            corners[out + 4] = smoothNormals[normal + 1]
                            corners[out + 5] = smoothNormals[normal + 2]
                        } else {
                            corners[out + 3] = nx
                            corners[out + 4] = ny
                            corners[out + 5] = nz
                        }
                        out += floatsPerCorner
                        if x < minX { minX = x }
                        if y < minY { minY = y }
                        if z < minZ { minZ = z }
                        if x > maxX { maxX = x }
                        if y > maxY { maxY = y }
                        if z > maxZ { maxZ = z }
                    }
                }
                initialized = out
            }
        }
        let bounds = if cornerCount == 0 {
            Box3(min: Vec3.zero, max: Vec3.zero)
        } else {
            Box3(min: Vec3(x: Double(minX), y: Double(minY), z: Double(minZ)), max: Vec3(x: Double(maxX), y: Double(maxY), z: Double(maxZ)))
        }
        return MeshData(vertices: vertices, cornerCount: cornerCount, bounds: bounds, hull: hull)
    }

    /// igl::per_corner_normals(V, F, corner_threshold_degrees, CN): every
    /// corner's normal is the area-weighted average of the unit normals of the
    /// faces around its vertex that turn from its own face by less than the
    /// threshold, in double precision as GLModel hands it the mesh.
    /// iOS: Kotlin's arrays of a large mesh are native buffers, outside the Java heap; Swift's are arrays.
    private static func cornerNormals(_ positions: [Float], _ indices: UnsafeRawBufferPointer, _ vertexCount: Int, _ triangleCount: Int, _ thresholdDegrees: Double) -> [Float] {
        // unit normals and face areas
        var faceNormals = [Double](repeating: 0.0, count: triangleCount * 3)
        var faceAreas = [Double](repeating: 0.0, count: triangleCount)
        for face in 0..<triangleCount {
            let v0 = index(indices, face * 3) * 3
            let v1 = index(indices, face * 3 + 1) * 3
            let v2 = index(indices, face * 3 + 2) * 3
            let ax = Double(positions[v1]) - Double(positions[v0])
            let ay = Double(positions[v1 + 1]) - Double(positions[v0 + 1])
            let az = Double(positions[v1 + 2]) - Double(positions[v0 + 2])
            let bx = Double(positions[v2]) - Double(positions[v0])
            let by = Double(positions[v2 + 1]) - Double(positions[v0 + 1])
            let bz = Double(positions[v2 + 2]) - Double(positions[v0 + 2])
            let nx = ay * bz - az * by
            let ny = az * bx - ax * bz
            let nz = ax * by - ay * bx
            let area = sqrt(nx * nx + ny * ny + nz * nz)
            faceAreas[face] = area
            faceNormals[face * 3] = nx / area
            faceNormals[face * 3 + 1] = ny / area
            faceNormals[face * 3 + 2] = nz / area
        }
        // igl::vertex_triangle_adjacency(): the faces around every vertex, in the faces' order.
        var starts = [Int](repeating: 0, count: vertexCount + 1)
        for corner in 0..<triangleCount * 3 { starts[index(indices, corner) + 1] += 1 }
        for vertex in 0..<vertexCount { starts[vertex + 1] += starts[vertex] }
        var filled = Array(starts[0..<vertexCount])
        var faces = [Int](repeating: 0, count: triangleCount * 3)
        for corner in 0..<triangleCount * 3 {
            let vertex = index(indices, corner)
            let slot = filled[vertex]
            faces[slot] = corner / 3
            filled[vertex] = slot + 1
        }

        let cosThreshold = cos(thresholdDegrees * Double.pi / 180)
        var normals = [Float](repeating: 0, count: triangleCount * 9)
        for face in 0..<triangleCount {
            let fx = faceNormals[face * 3]
            let fy = faceNormals[face * 3 + 1]
            let fz = faceNormals[face * 3 + 2]
            for corner in 0..<3 {
                let vertex = index(indices, face * 3 + corner)
                var sx = 0.0
                var sy = 0.0
                var sz = 0.0
                for k in starts[vertex]..<starts[vertex + 1] {
                    let other = faces[k]
                    let ox = faceNormals[other * 3]
                    let oy = faceNormals[other * 3 + 1]
                    let oz = faceNormals[other * 3 + 2]
                    // if difference in normal is slight then add to average
                    if fx * ox + fy * oy + fz * oz > cosThreshold {
                        sx += ox * faceAreas[other]
                        sy += oy * faceAreas[other]
                        sz += oz * faceAreas[other]
                    }
                }
                // Eigen's normalize() leaves a zero vector as it is.
                let length = sqrt(sx * sx + sy * sy + sz * sz)
                if length > 0.0 {
                    sx /= length
                    sy /= length
                    sz /= length
                }
                let out = (face * 3 + corner) * 3
                normals[out] = Float(sx)
                normals[out + 1] = Float(sy)
                normals[out + 2] = Float(sz)
            }
        }
        return normals
    }

    /// GLModel::init_from(): the corner threshold it gives igl::per_corner_normals().
    private static let smoothCornerThresholdDegrees = 5.0

    /// ByteBuffer.getInt() of a little-endian buffer at [offset].
    private static func int32(_ data: UnsafeRawBufferPointer, _ offset: Int) -> Int32 {
        Int32(littleEndian: data.loadUnaligned(fromByteOffset: offset, as: Int32.self))
    }

    /// IntBuffer.get() of little-endian indices at [index].
    private static func index(_ indices: UnsafeRawBufferPointer, _ index: Int) -> Int {
        Int(Int32(littleEndian: indices.loadUnaligned(fromByteOffset: 4 * index, as: Int32.self)))
    }
}
