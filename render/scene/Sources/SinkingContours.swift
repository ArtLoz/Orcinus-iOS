// Port of :render:scene SinkingContours.kt of the Android version.

import Foundation

/// GLVolume::SinkingContours::update(): where the mesh in [vertices]
/// ([cornerCount] corners, MeshFiles.FLOATS_PER_CORNER apart) placed by
/// [world] crosses the plate (slice_mesh() at z = 0), a band HalfWidth either
/// side of the outline of its cut, expanded and shrunk with mitred corners
/// (expand() and shrink() of ClipperUtils), lifted a little to keep off the
/// plate; GL_TRIANGLES in the world, wound to face up. Empty unless the mesh is
/// sinking (GLVolume::is_sinking(): it reaches below SINKING_Z_THRESHOLD and
/// not wholly).
internal func sinkingContourBand(_ vertices: [Float], _ cornerCount: Int, _ world: Affine3) -> [Float] {
    let stride = MeshFiles.floatsPerCorner
    let m = world.elements()
    var points = [Double](repeating: 0.0, count: cornerCount * 3)
    var minZ = Double.greatestFiniteMagnitude
    var maxZ = -Double.greatestFiniteMagnitude
    for corner in 0..<cornerCount {
        let offset = corner * stride
        let x = Double(vertices[offset])
        let y = Double(vertices[offset + 1])
        let z = Double(vertices[offset + 2])
        for axis in 0..<3 { points[corner * 3 + axis] = m[axis] * x + m[4 + axis] * y + m[8 + axis] * z + m[12 + axis] }
        minZ = min(minZ, points[corner * 3 + 2])
        maxZ = max(maxZ, points[corner * 3 + 2])
    }
    if !(minZ < sinkingZThreshold && maxZ >= sinkingZThreshold) { return [] }
    return band(contours(sliceAtZero(points, cornerCount)))
}

/// GLVolume::is_sinking() and !is_below_printbed() as far as [box], which holds
/// the mesh, tells; sinkingContourBand() measures the mesh itself.
internal func maySink(_ box: Box3) -> Bool { box.min.z < sinkingZThreshold && box.max.z >= 0.0 }

/// GLVolume::SinkingContours::HalfWidth, in millimetres.
private let halfWidth = 0.25

/// update(): "add a small positive z to avoid z-fighting".
private let zOffset: Float = 0.015

/// ClipperUtils' DefaultMiterLimit: a corner reaches at most this many half widths from its point.
private let miterLimit = 3.0

/// Model.hpp: SINKING_Z_THRESHOLD.
private let sinkingZThreshold = -0.001

/// The segments, x1, y1, x2, y2 each, where the triangles of [points] cross
/// z = 0. A point at z = 0 counts as above, so no triangle touches the plane
/// without crossing it; where an edge crosses is found from its lower end, so
/// both triangles of an edge find the very same point.
private func sliceAtZero(_ points: [Double], _ cornerCount: Int) -> [[Double]] {
    var segments: [[Double]] = []
    var crossing = [Double](repeating: 0.0, count: 4)
    for triangle in 0..<cornerCount / 3 {
        var found = 0
        for edge in 0..<3 {
            let a = (triangle * 3 + edge) * 3
            let b = (triangle * 3 + (edge + 1) % 3) * 3
            let aBelow = points[a + 2] < 0.0
            if aBelow == (points[b + 2] < 0.0) { continue }
            let low = aBelow ? a : b
            let high = aBelow ? b : a
            let t = -points[low + 2] / (points[high + 2] - points[low + 2])
            if found < 2 {
                crossing[found * 2] = points[low] + (points[high] - points[low]) * t
                crossing[found * 2 + 1] = points[low + 1] + (points[high + 1] - points[low + 1]) * t
            }
            found += 1
        }
        if found == 2 { segments.append(crossing) }
    }
    return segments
}

/// The segments joined end to end into outlines, closed where they come round, as slice_mesh() chains them.
private func contours(_ segments: [[Double]]) -> [(first: [[Double]], second: Bool)] {
    func key(_ x: Double, _ y: Double) -> Int64 {
        // Double.toRawBits(), with Kotlin's Long arithmetic, which wraps.
        Int64(bitPattern: x.bitPattern) &* 31 &+ Int64(bitPattern: y.bitPattern)
    }
    var atPoint: [Int64: [Int]] = [:]
    for (index, segment) in segments.enumerated() {
        atPoint[key(segment[0], segment[1]), default: []].append(index)
        atPoint[key(segment[2], segment[3]), default: []].append(index)
    }
    var used = [Bool](repeating: false, count: segments.count)
    var outlines: [(first: [[Double]], second: Bool)] = []
    /// Follows the unused segments on from [point] of the outline until it closes or ends; whether it closed.
    func follow(_ outline: inout [[Double]], _ start: [Double]) -> Bool {
        var point = outline[outline.count - 1]
        while true {
            guard let next = atPoint[key(point[0], point[1])]?.first(where: { !used[$0] && touches(segments[$0], point) }) else { return false }
            used[next] = true
            let segment = segments[next]
            let forward = segment[0] == point[0] && segment[1] == point[1]
            point = forward ? [segment[2], segment[3]] : [segment[0], segment[1]]
            if point[0] == start[0] && point[1] == start[1] { return true }
            outline.append(point)
        }
    }
    for first in segments.indices {
        if used[first] { continue }
        used[first] = true
        let segment = segments[first]
        let start = [segment[0], segment[1]]
        var outline = [start, [segment[2], segment[3]]]
        if follow(&outline, start) {
            outlines.append((outline, true))
            continue
        }
        // An open outline: on from its other end too.
        outline.reverse()
        _ = follow(&outline, [Double.nan, Double.nan])
        outlines.append((outline, false))
    }
    return outlines.map { outline, closed in
        (outline.indices.filter { index in index == 0 || !samePoint(outline[index], outline[index - 1]) }.map { outline[$0] }, closed)
    }
    .filter { outline, _ in outline.count >= 2 }
}

private func samePoint(_ a: [Double], _ b: [Double]) -> Bool { a[0] == b[0] && a[1] == b[1] }

private func touches(_ segment: [Double], _ point: [Double]) -> Bool {
    (segment[0] == point[0] && segment[1] == point[1]) || (segment[2] == point[0] && segment[3] == point[1])
}

/// diff_ex(expand(polygons, HalfWidth), shrink(polygons, HalfWidth)), triangulated: a mitred band along every outline.
private func band(_ outlines: [(first: [[Double]], second: Bool)]) -> [Float] {
    var triangles: [Float] = []
    func corner(_ x: Double, _ y: Double) {
        triangles.append(Float(x))
        triangles.append(Float(y))
        triangles.append(zOffset)
    }
    func triangle(_ a: [Double], _ b: [Double], _ c: [Double]) {
        // Wound counter-clockwise from above, as triangulate_expolygon_3d() faces them up.
        let area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if area == 0.0 { return }
        let (second, third) = area > 0.0 ? (b, c) : (c, b)
        corner(a[0], a[1])
        corner(second[0], second[1])
        corner(third[0], third[1])
    }
    for (outline, closed) in outlines {
        let count = outline.count
        if closed && count < 3 { continue }
        func normal(_ from: [Double], _ to: [Double]) -> [Double] {
            let length = hypot(to[0] - from[0], to[1] - from[1])
            return [-(to[1] - from[1]) / length, (to[0] - from[0]) / length]
        }
        // Each point's offset either side: along the mean of its edges' normals, as far as keeps the edges HalfWidth away.
        let offsets = (0..<count).map { index -> [Double] in
            let previous: [Double]? = index > 0 ? normal(outline[index - 1], outline[index]) : closed ? normal(outline[count - 1], outline[0]) : nil
            let next: [Double]? = index < count - 1 ? normal(outline[index], outline[index + 1]) : closed ? normal(outline[count - 1], outline[0]) : nil
            let first = previous ?? next!
            let second = next ?? previous!
            let mx = first[0] + second[0]
            let my = first[1] + second[1]
            let length = hypot(mx, my)
            if length < 1e-9 {
                return [second[0] * halfWidth, second[1] * halfWidth]
            } else {
                let cosine = (mx * second[0] + my * second[1]) / length
                let reach = min(halfWidth / cosine, miterLimit * halfWidth)
                return [mx / length * reach, my / length * reach]
            }
        }
        let segments = closed ? count : count - 1
        for index in 0..<segments {
            let next = (index + 1) % count
            let a = outline[index]
            let b = outline[next]
            let outerA = [a[0] + offsets[index][0], a[1] + offsets[index][1]]
            let innerA = [a[0] - offsets[index][0], a[1] - offsets[index][1]]
            let outerB = [b[0] + offsets[next][0], b[1] + offsets[next][1]]
            let innerB = [b[0] - offsets[next][0], b[1] - offsets[next][1]]
            triangle(outerA, innerA, outerB)
            triangle(innerA, innerB, outerB)
        }
    }
    return triangles
}
