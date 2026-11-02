// iOS: no Kotlin counterpart. The Android version checks mesh_tree.hpp and
// convex_hull.hpp with their own C++ suite (mesh_tree_tests.cpp); these check
// the Swift that reaches them through NativeBridge (NativeMeshes): the rays it
// hands over, the hits it hands back, and the hull a large mesh is read with.

import Foundation
import Testing
@testable import RenderScene

@Suite struct MeshTreeTests {
    @Test func theTreeFindsTheHitsThatTryingEveryTriangleFinds() throws {
        let mesh = try sphere(around: 96, rings: 48)
        #expect(mesh.cornerCount / 3 >= MeshTree.minTriangles)
        let tree = try #require(mesh.tree)
        #expect(mesh.tree === tree, "The tree is built once")

        var generator = SplitMix(seed: 7)
        for _ in 0..<200 {
            // From a point around the sphere towards a point near its middle, and some past it.
            let origin = Vec3(x: generator.next(-60, 60), y: generator.next(-60, 60), z: generator.next(-20, 100))
            let toward = Vec3(x: generator.next(-45, 45), y: generator.next(-45, 45), z: generator.next(-5, 85))
            let direction = toward - origin
            let expected = bruteForce(mesh, origin, direction)
            let found = tree.firstHit(origin, direction)
            #expect(found?.second == expected.first?.second)
            if let found, let nearest = expected.first {
                #expect(abs(found.first - nearest.first) <= 1e-12)
            }
            let all = tree.allHits(origin, direction).sorted()
            #expect(all.count == expected.all.count)
            for (actual, wanted) in zip(all, expected.all) { #expect(abs(actual - wanted) <= 1e-12) }
        }
    }

    @Test func aSmallMeshHasNoTree() throws {
        let mesh = try sphere(around: 16, rings: 8)
        #expect(mesh.tree == nil)
    }

    @Test func aLargeMeshIsReadWithItsConvexHull() throws {
        let around = 96, rings = 48
        let (positions, indices) = sphereIndexed(around: around, rings: rings)
        let file = meshFile(positions, indices.map { Int32($0) })

        let mesh = try MeshFiles.read(file, false, true)
        let hull = try #require(mesh.hull)
        // The hull's points are the sphere's own vertices, as many as qhull keeps, and reach as far.
        let vertices = Set(stride(from: 0, to: positions.count, by: 3).map { [positions[$0], positions[$0 + 1], positions[$0 + 2]] })
        #expect(hull.count % 3 == 0 && hull.count > 0 && hull.count <= positions.count)
        for point in stride(from: 0, to: hull.count, by: 3) {
            #expect(vertices.contains([hull[point], hull[point + 1], hull[point + 2]]))
        }
        var outer: [Float] = []
        mesh.forEachOuterPoint { x, y, z in outer.append(contentsOf: [x, y, z]) }
        #expect(outer == hull)
        let lowest = stride(from: 2, to: hull.count, by: 3).map { hull[$0] }.min()
        #expect(lowest.map(Double.init) == mesh.bounds.min.z)
        // Without asking for it, or for a small mesh, there is none.
        #expect(try MeshFiles.read(file).hull == nil)
        let (small, smallIndices) = sphereIndexed(around: 16, rings: 8)
        #expect(try MeshFiles.read(meshFile(small, smallIndices.map { Int32($0) }), false, true).hull == nil)
    }

    /// The nearest triangle (the first of the nearest) and every hit's parameter, trying every triangle.
    private func bruteForce(_ mesh: MeshData, _ origin: Vec3, _ direction: Vec3) -> (first: (first: Double, second: Int)?, all: [Double]) {
        var nearest: (first: Double, second: Int)?
        var all: [Double] = []
        let v = mesh.vertices
        func corner(_ index: Int) -> Vec3 {
            let at = index * MeshFiles.floatsPerCorner
            return Vec3(x: Double(v[at]), y: Double(v[at + 1]), z: Double(v[at + 2]))
        }
        for triangle in 0..<mesh.cornerCount / 3 {
            guard let t = rayTriangle(origin, direction, corner(triangle * 3), corner(triangle * 3 + 1), corner(triangle * 3 + 2)) else { continue }
            all.append(t)
            if nearest == nil || t < nearest!.first { nearest = (t, triangle) }
        }
        return (nearest, all.sorted())
    }

    private func sphere(around: Int, rings: Int) throws -> MeshData {
        let (positions, indices) = sphereIndexed(around: around, rings: rings)
        return try MeshFiles.fromIndexed(positions, indices)
    }

    /// A UV sphere of radius 40 standing on z = 0.
    private func sphereIndexed(around: Int, rings: Int) -> (positions: [Float], indices: [Int]) {
        var positions: [Float] = [0, 0, 80]
        for ring in 1..<rings {
            let theta = Double.pi * Double(ring) / Double(rings)
            for k in 0..<around {
                let phi = 2 * Double.pi * Double(k) / Double(around)
                positions += [Float(40 * sin(theta) * cos(phi)), Float(40 * sin(theta) * sin(phi)), Float(40 * cos(theta) + 40)]
            }
        }
        positions += [0, 0, 0]
        let south = positions.count / 3 - 1
        func at(_ ring: Int, _ k: Int) -> Int { 1 + ring * around + k % around }
        var indices: [Int] = []
        for k in 0..<around { indices += [0, at(0, k), at(0, k + 1)] }
        for ring in 0..<(rings - 2) {
            for k in 0..<around {
                indices += [at(ring, k), at(ring + 1, k), at(ring + 1, k + 1)]
                indices += [at(ring, k), at(ring + 1, k + 1), at(ring, k + 1)]
            }
        }
        for k in 0..<around { indices += [south, at(rings - 2, k + 1), at(rings - 2, k)] }
        return (positions, indices)
    }

    private func meshFile(_ vertices: [Float], _ indices: [Int32]) -> Data {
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

/// A small generator of the same numbers on every run.
private struct SplitMix {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next(_ low: Double, _ high: Double) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return low + (high - low) * Double(z >> 11) / Double(1 << 53)
    }
}
