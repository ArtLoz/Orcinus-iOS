// Port of :render:scene MeshData.kt of the Android version.

import Foundation

/// Triangles ready for the GPU the way OrcaSlicer's GLModel::init_from() lays
/// them out: every corner has its own vertex with the face normal, so faces are
/// shaded flat. [vertices] holds x, y, z, nx, ny, nz per corner.
internal final class MeshData: @unchecked Sendable {
    let vertices: [Float]
    let cornerCount: Int
    /// Bounds of the mesh in its own coordinates.
    let bounds: Box3

    init(vertices: [Float], cornerCount: Int, bounds: Box3) {
        self.vertices = vertices
        self.cornerCount = cornerCount
        self.bounds = bounds
    }
}

/// java.io.IOException, which a mesh that cannot be read throws.
internal struct IOException: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// The three edges of every triangle of [mesh] as GL_LINES segments: x, y, z per end.
internal func triangleEdges(_ mesh: MeshData) -> [Float] {
    let vertices = mesh.vertices
    let triangles = mesh.cornerCount / 3
    var edges = [Float](repeating: 0, count: triangles * 18)
    var out = 0
    for triangle in 0..<triangles {
        for edge in 0..<3 {
            for end in 0..<2 {
                let corner = (triangle * 3 + (edge + end) % 3) * MeshFiles.floatsPerCorner
                edges[out] = vertices[corner]
                edges[out + 1] = vertices[corner + 1]
                edges[out + 2] = vertices[corner + 2]
                out += 3
            }
        }
    }
    return edges
}

extension MeshData {
    /// The corners of [this] as GL_TRIANGLES points: x, y, z per corner.
    func cornerPositions() -> [Float] {
        var positions = [Float](repeating: 0, count: cornerCount * 3)
        for corner in 0..<cornerCount {
            for axis in 0..<3 { positions[corner * 3 + axis] = vertices[corner * MeshFiles.floatsPerCorner + axis] }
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
    /// normals rather than the faces' own.
    /// iOS: the file is mapped, as Android maps it, and a file that cannot be read throws Foundation's error.
    static func read(_ file: URL, _ smooth: Bool = false) throws -> MeshData {
        let buffer = try Data(contentsOf: file, options: .alwaysMapped)
        return try read(buffer, smooth)
    }

    /// iOS: [buffer] is the bytes from the buffer's position to its limit, little-endian.
    static func read(_ buffer: Data, _ smooth: Bool = false) throws -> MeshData {
        try buffer.withUnsafeBytes { (data: UnsafeRawBufferPointer) throws -> MeshData in
            if data.count < headerBytes { throw IOException("Mesh file is truncated") }
            if !data.prefix(4).elementsEqual(magic) { throw IOException("Not a mesh file") }
            let version = Int(int32(data, 4))
            if version != Self.version { throw IOException("Unsupported mesh file version \(version)") }
            let vertexCount = Int(int32(data, 8))
            let triangleCount = Int(int32(data, 12))
            if vertexCount < 0 || triangleCount < 0 { throw IOException("Mesh file is corrupt") }
            let expected = headerBytes + 12 * vertexCount + 12 * triangleCount
            if data.count < expected { throw IOException("Mesh file is truncated") }

            let positions = (0..<vertexCount * 3).map { float(data, headerBytes + 4 * $0) }
            let indicesStart = headerBytes + 12 * vertexCount
            let indices = (0..<triangleCount * 3).map { Int(int32(data, indicesStart + 4 * $0)) }
            return try build(positions, indices, vertexCount, triangleCount, smooth)
        }
    }

    /// A mesh built in code, as indexed_triangle_set: x, y, z per vertex and three vertex indices per triangle.
    static func fromIndexed(_ positions: [Float], _ indices: [Int], smooth: Bool = false) throws -> MeshData {
        try build(positions, indices, positions.count / 3, indices.count / 3, smooth)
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
    /// with the face's normal, or in the realistic view with "Smooth normals"
    /// ([smooth]) the corner's normal of igl::per_corner_normals() at 5 degrees.
    private static func build(_ positions: [Float], _ indices: [Int], _ vertexCount: Int, _ triangleCount: Int, _ smooth: Bool) throws -> MeshData {
        for index in 0..<triangleCount * 3 {
            let vertex = indices[index]
            if vertex < 0 || vertex >= vertexCount { throw IOException("Mesh file is corrupt") }
        }
        let smoothNormals = smooth ? cornerNormals(positions, indices, vertexCount, triangleCount, smoothCornerThresholdDegrees) : nil
        let cornerCount = triangleCount * 3
        var vertices: [Float] = []
        vertices.reserveCapacity(cornerCount * floatsPerCorner)
        var minX = Float.greatestFiniteMagnitude
        var minY = Float.greatestFiniteMagnitude
        var minZ = Float.greatestFiniteMagnitude
        var maxX = -Float.greatestFiniteMagnitude
        var maxY = -Float.greatestFiniteMagnitude
        var maxZ = -Float.greatestFiniteMagnitude
        var corner = [Int](repeating: 0, count: 3)
        for triangle in 0..<triangleCount {
            for k in 0..<3 {
                let index = indices[triangle * 3 + k]
                if index < 0 || index >= vertexCount { throw IOException("Mesh file is corrupt") }
                corner[k] = index * 3
            }
            let x0 = positions[corner[0]]
            let y0 = positions[corner[0] + 1]
            let z0 = positions[corner[0] + 2]
            let x1 = positions[corner[1]]
            let y1 = positions[corner[1] + 1]
            let z1 = positions[corner[1] + 2]
            let x2 = positions[corner[2]]
            let y2 = positions[corner[2] + 1]
            let z2 = positions[corner[2] + 2]
            // face_normal_normalized(): (v1 - v0) x (v2 - v1), normalized.
            let ax = x1 - x0
            let ay = y1 - y0
            let az = z1 - z0
            let bx = x2 - x1
            let by = y2 - y1
            let bz = z2 - z1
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
                let x = positions[corner[k]]
                let y = positions[corner[k] + 1]
                let z = positions[corner[k] + 2]
                if let smoothNormals {
                    let normal = (triangle * 3 + k) * 3
                    vertices.append(contentsOf: [x, y, z, smoothNormals[normal], smoothNormals[normal + 1], smoothNormals[normal + 2]])
                } else {
                    vertices.append(contentsOf: [x, y, z, nx, ny, nz])
                }
                if x < minX { minX = x }
                if y < minY { minY = y }
                if z < minZ { minZ = z }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
                if z > maxZ { maxZ = z }
            }
        }
        let bounds = if cornerCount == 0 {
            Box3(min: Vec3.zero, max: Vec3.zero)
        } else {
            Box3(min: Vec3(x: Double(minX), y: Double(minY), z: Double(minZ)), max: Vec3(x: Double(maxX), y: Double(maxY), z: Double(maxZ)))
        }
        return MeshData(vertices: vertices, cornerCount: cornerCount, bounds: bounds)
    }

    /// igl::per_corner_normals(V, F, corner_threshold_degrees, CN): every
    /// corner's normal is the area-weighted average of the unit normals of the
    /// faces around its vertex that turn from its own face by less than the
    /// threshold, in double precision as GLModel hands it the mesh.
    private static func cornerNormals(_ positions: [Float], _ indices: [Int], _ vertexCount: Int, _ triangleCount: Int, _ thresholdDegrees: Double) -> [Float] {
        // unit normals and face areas
        var faceNormals = [Double](repeating: 0.0, count: triangleCount * 3)
        var faceAreas = [Double](repeating: 0.0, count: triangleCount)
        for face in 0..<triangleCount {
            let v0 = indices[face * 3] * 3
            let v1 = indices[face * 3 + 1] * 3
            let v2 = indices[face * 3 + 2] * 3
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
        for corner in 0..<triangleCount * 3 { starts[indices[corner] + 1] += 1 }
        for vertex in 0..<vertexCount { starts[vertex + 1] += starts[vertex] }
        var filled = Array(starts[0..<vertexCount])
        var faces = [Int](repeating: 0, count: triangleCount * 3)
        for corner in 0..<triangleCount * 3 {
            faces[filled[indices[corner]]] = corner / 3
            filled[indices[corner]] += 1
        }

        let cosThreshold = cos(thresholdDegrees * Double.pi / 180)
        var normals = [Float](repeating: 0, count: triangleCount * 9)
        for face in 0..<triangleCount {
            let fx = faceNormals[face * 3]
            let fy = faceNormals[face * 3 + 1]
            let fz = faceNormals[face * 3 + 2]
            for corner in 0..<3 {
                let vertex = indices[face * 3 + corner]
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

    /// FloatBuffer.get() of a little-endian buffer at [offset].
    private static func float(_ data: UnsafeRawBufferPointer, _ offset: Int) -> Float {
        Float(bitPattern: UInt32(littleEndian: data.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
    }
}
