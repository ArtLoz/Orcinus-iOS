// Port of :render:scene MinimalSphere.kt of the Android version.

import Foundation

/// CGAL::Min_sphere_of_spheres_d over points, which Selection::get_bounding_sphere()
/// takes around the selection's volumes: the smallest sphere that holds every
/// point, by Welzl's randomised incremental algorithm, a sphere being fixed by
/// at most four points on its surface.
internal enum MinimalSphere {
    /// The centre and the radius of the smallest sphere around [points]; null for none.
    static func of(_ points: [Vec3], _ random: KotlinRandom = KotlinRandom(0)) -> (first: Vec3, second: Double)? {
        if points.isEmpty { return nil }
        let p = random.shuffled(points)
        var center = p[0]
        var radius2 = 0.0
        for i in 1..<p.count {
            if inside(p[i], center, radius2) { continue }
            center = p[i]
            radius2 = 0.0
            for j in 0..<i {
                if inside(p[j], center, radius2) { continue }
                center = (p[i] + p[j]) * 0.5
                radius2 = squared(p[i] - center)
                for k in 0..<j {
                    if inside(p[k], center, radius2) { continue }
                    guard let circle = circle(p[i], p[j], p[k]) else { continue }
                    center = circle
                    radius2 = squared(p[i] - center)
                    for l in 0..<k {
                        if inside(p[l], center, radius2) { continue }
                        guard let sphere = sphere(p[i], p[j], p[k], p[l]) else { continue }
                        center = sphere
                        radius2 = squared(p[i] - center)
                    }
                }
            }
        }
        return (center, sqrt(radius2))
    }

    private static func squared(_ v: Vec3) -> Double { v.dot(v) }

    private static func inside(_ point: Vec3, _ center: Vec3, _ radius2: Double) -> Bool {
        squared(point - center) <= radius2 * (1.0 + 1e-10) + 1e-12
    }

    /// The centre of the circle through three points, in their plane; null for points on a line.
    private static func circle(_ a: Vec3, _ b: Vec3, _ c: Vec3) -> Vec3? {
        let ab = b - a
        let ac = c - a
        let normal = ab.cross(ac)
        let denominator = 2.0 * normal.dot(normal)
        if denominator < 1e-18 { return nil }
        return a + (ac.cross(normal) * ab.dot(ab) + normal.cross(ab) * ac.dot(ac)) / denominator
    }

    /// The centre of the sphere through four points; null for points in a plane.
    private static func sphere(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ d: Vec3) -> Vec3? {
        let ab = b - a
        let ac = c - a
        let ad = d - a
        let determinant = ab.dot(ac.cross(ad))
        if abs(determinant) < 1e-12 { return nil }
        // 2 (p - a) · x' = |p - a|², with x = a + x'.
        let offset = (ac.cross(ad) * ab.dot(ab) + ad.cross(ab) * ac.dot(ac) + ab.cross(ac) * ad.dot(ad)) / (2.0 * determinant)
        return a + offset
    }
}

/// kotlin.random.Random(seed): Kotlin's XorWowRandom, so that the points are
/// shuffled as the Android version shuffles them and a seed draws what it
/// draws there.
internal final class KotlinRandom: @unchecked Sendable {
    private var x: Int32
    private var y: Int32
    private var z: Int32
    private var w: Int32
    private var v: Int32
    private var addend: Int32

    /// Random(seed: Int): XorWowRandom(seed, seed shr 31).
    convenience init(_ seed: Int32) {
        self.init(seed, seed >> 31)
    }

    private init(_ seed1: Int32, _ seed2: Int32) {
        x = seed1
        y = seed2
        z = 0
        w = 0
        v = ~seed1
        addend = (seed1 << 10) ^ Int32(bitPattern: UInt32(bitPattern: seed2) >> 4)
        precondition((x | y | z | w | v) != 0, "Initial state must have at least one non-zero element.")
        // some trivial seeds can produce several values with zeroes in upper bits, so we discard first 64
        for _ in 0..<64 { _ = nextInt() }
    }

    func nextInt() -> Int32 {
        // Equivalent to the xorxow algorithm
        // From Marsaglia, G. 2003. Xorshift RNGs. J. Statis. Soft. 8, 14, p. 5
        var t = x
        t = t ^ Int32(bitPattern: UInt32(bitPattern: t) >> 2)
        x = y
        y = z
        z = w
        let v0 = v
        w = v0
        t = (t ^ (t << 1)) ^ v0 ^ (v0 << 4)
        v = t
        addend = addend &+ 362437
        return t &+ addend
    }

    /// nextBits(): the upper [bitCount] bits of nextInt().
    func nextBits(_ bitCount: Int) -> Int32 {
        let bits = UInt32(bitPattern: nextInt()) >> UInt32(32 - bitCount)
        return Int32(bitPattern: bits) & (Int32(truncatingIfNeeded: -bitCount) >> 31)
    }

    /// nextInt(until): from 0 up to [until], as Random.nextInt(0, until) draws it.
    func nextInt(_ until: Int32) -> Int32 {
        precondition(until > 0, "Random range is empty: [0, \(until)).")
        let n = until
        if n & -n == n {
            let bitCount = 31 - n.leadingZeroBitCount
            return nextBits(bitCount)
        }
        var bits: Int32
        var value: Int32
        repeat {
            bits = Int32(bitPattern: UInt32(bitPattern: nextInt()) >> 1)
            value = bits % n
        } while bits &- value &+ (n &- 1) < 0
        return value
    }

    /// nextDouble(): doubleFromParts(nextBits(26), nextBits(27)).
    func nextDouble() -> Double {
        Double((Int64(nextBits(26)) << 27) + Int64(nextBits(27))) / Double(Int64(1) << 53)
    }

    /// nextDouble(from, until)
    func nextDouble(_ from: Double, _ until: Double) -> Double {
        precondition(until > from, "Random range is empty: [\(from), \(until)).")
        let size = until - from
        let r: Double
        if size.isInfinite && from.isFinite && until.isFinite {
            let r1 = nextDouble() * (until / 2 - from / 2)
            r = from + r1 + r1
        } else {
            r = from + nextDouble() * size
        }
        return r >= until ? until.nextDown : r
    }

    /// Iterable.shuffled(random): MutableList.shuffle(random) of a copy.
    func shuffled<T>(_ elements: [T]) -> [T] {
        var list = elements
        var i = list.count - 1
        while i >= 1 {
            let j = Int(nextInt(Int32(i + 1)))
            list.swapAt(i, j)
            i -= 1
        }
        return list
    }
}
