// Port of :render:scene MeshFilesTest.kt of the Android version.

import Foundation
import Testing
@testable import RenderScene

@Suite struct MeshFilesTests {
    @Test func trianglesGetOneVertexPerCornerWithTheFaceNormal() throws {
        // Two triangles of the unit square in the XY plane, sharing two vertices.
        let file = meshFile(
            vertices: [0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0],
            indices: [0, 1, 2, 0, 2, 3]
        )

        let mesh = try MeshFiles.read(file)

        #expect(6 == mesh.cornerCount)
        #expect(6 * MeshFiles.floatsPerCorner == mesh.vertices.count)
        // Third corner of the first triangle: (1, 1, 0) facing +Z.
        let corner = Array(mesh.vertices[2 * MeshFiles.floatsPerCorner..<3 * MeshFiles.floatsPerCorner])
        #expect([1, 1, 0, 0, 0, 1] == corner)
        #expect(1.0 == mesh.bounds.max.x)
        #expect(1.0 == mesh.bounds.max.y)
        #expect(0.0 == mesh.bounds.min.z)
    }

    @Test func smoothNormalsAverageTheFacesThatTurnLessThanFiveDegrees() throws {
        // Two triangles folded by 4 degrees along their shared edge x = 1, and a third one at right angles to them.
        let tilt = 4.0 * (Double.pi / 180)
        let vertices: [Float] = [
            0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0,
            Float(1 + cos(tilt)), 0, Float(sin(tilt)),
            1, 0, -1,
        ]
        let indices = [0, 1, 2, 1, 4, 2, 1, 5, 4]

        let mesh = try MeshFiles.fromIndexed(vertices, indices, smooth: true)

        func normal(_ corner: Int) -> [Float] { (0..<3).map { mesh.vertices[corner * MeshFiles.floatsPerCorner + 3 + $0] } }
        // The far corner of the first face has that face alone: +Z.
        #expect([0, 0, 1] == normal(0))
        // On the fold the two faces are averaged, weighted by their (equal) areas; the upright one is not.
        let n = [-sin(tilt) / 2, 0.0, (1 + cos(tilt)) / 2]
        let length = sqrt(n.reduce(0.0) { $0 + $1 * $1 })
        let folded = n.map { Float($0 / length) }
        for (actual, expected) in zip(normal(1), folded) { #expect(abs(expected - actual) <= 1e-6, "expected \(expected), actual \(actual)") }
        // Without smooth normals every corner keeps its face's.
        let flat = try MeshFiles.fromIndexed(vertices, indices)
        #expect([0, 0, 1] == (0..<3).map { flat.vertices[MeshFiles.floatsPerCorner + 3 + $0] })
    }

    @Test func filesThatAreNotMeshesAreRejected() {
        #expect(throws: IOException.self) { try MeshFiles.read(Data("solid cube".utf8)) }
        let truncated = meshFile(vertices: [0, 0, 0], indices: [0, 0, 0]).prefix(20)
        #expect(throws: IOException.self) { try MeshFiles.read(Data(truncated)) }
        #expect(throws: IOException.self) { try MeshFiles.read(meshFile(vertices: [0, 0, 0], indices: [0, 1, 2])) }
    }

    private func meshFile(vertices: [Float], indices: [Int32]) -> Data {
        var buffer = Data()
        buffer.append(contentsOf: Array("OMSH".utf8))
        func putInt(_ value: Int32) { withUnsafeBytes(of: value.littleEndian) { buffer.append(contentsOf: $0) } }
        func putFloat(_ value: Float) { withUnsafeBytes(of: value.bitPattern.littleEndian) { buffer.append(contentsOf: $0) } }
        putInt(1)
        putInt(Int32(vertices.count / 3))
        putInt(Int32(indices.count / 3))
        vertices.forEach(putFloat)
        indices.forEach(putInt)
        return buffer
    }
}
