// Port of :render:scene SequentialClearance.kt of the Android version.

import CoreModel

/// GLCanvas3D::SequentialPrintClearance: the copies' clearance [outlines],
/// their union as triangles ([fill]), and the height limits of the copies
/// printed before the last as triangles at their heights ([heightLimitFill]).
/// A failing validation draws them with the fill ([renderFill]); a drag of the
/// copies draws the outlines and the height limits alone, greyed
/// (set_sequential_print_clearance_render_fill(false)).
public struct PlateClearance: Hashable, Sendable {
    public var outlines: [[Point2]]
    public var fill: [Point2]
    public var heightLimitFill: [Vector3]
    public var renderFill: Bool

    public init(outlines: [[Point2]], fill: [Point2], heightLimitFill: [Vector3], renderFill: Bool = true) {
        self.outlines = outlines
        self.fill = fill
        self.heightLimitFill = heightLimitFill
        self.renderFill = renderFill
    }
}

/// The extruder's clearance heights of a plate printed by object
/// (extruder_clearance_height_to_lid and extruder_clearance_height_to_rod),
/// which PartPlate::render_height_limit() draws over the current plate and
/// GLCanvas3D::update_sequential_clearance() limits the copies' heights to.
public struct ExtruderClearance: Hashable, Sendable {
    public var heightToLid: Double
    public var heightToRod: Double

    public init(heightToLid: Double, heightToRod: Double) {
        self.heightToLid = heightToLid
        self.heightToRod = heightToRod
    }
}

/// SequentialPrintClearance::set_polygons(): the outlines as line segments a
/// little over the plate (GLModel::init_from(polygons, 0.025)), the fill a
/// little less (0.0125) against z-fighting, and the height limits where they
/// are; x, y and z per point.
internal final class SceneClearance: @unchecked Sendable {
    let renderFill: Bool
    let lines: [Float]
    let fill: [Float]
    let heightLimits: [Float]

    init(_ clearance: PlateClearance) {
        renderFill = clearance.renderFill
        lines = clearance.outlines.flatMap { outline in
            outline.indices.flatMap { i -> [Float] in
                let a = outline[i]
                let b = outline[(i + 1) % outline.count]
                return [Float(a.x), Float(a.y), SceneClearance.perimeterZ, Float(b.x), Float(b.y), SceneClearance.perimeterZ]
            }
        }
        fill = clearance.fill.flatMap { [Float($0.x), Float($0.y), SceneClearance.fillZ] }
        heightLimits = clearance.heightLimitFill.flatMap { [Float($0.x), Float($0.y), Float($0.z)] }
    }

    private static let perimeterZ: Float = 0.025
    private static let fillZ: Float = 0.0125
}

internal enum SequentialClearances {
    /// GLCanvas3D::update_sequential_clearance() while a finger drags copies of
    /// a plate printed by object: every copy's outline ([copies], by its index
    /// in the scene) at its offset where it stands now ([offsets]), but those
    /// whose outline's box does not overlap the current plate's box ([plate]);
    /// and, ordered as the desktop app orders
    /// them, the outline of every copy but the last up to the height its
    /// extruder clears: to the lid, or to the rod when a copy after it shares
    /// rows of the plate, or for the last the printable height, where the copy
    /// stands taller.
    static func of(
        _ copies: [CopyClearance],
        _ offsets: LinkedHashMap<Int, Point2>,
        _ plate: Box3,
        _ clearance: ExtruderClearance,
        _ printableHeight: Double
    ) -> PlateClearance {
        var polygons: [[Point2]] = []
        var boxes: [HeightInfo] = []
        for (index, copy) in copies.enumerated() {
            guard let offset = offsets[index] else { continue }
            if copy.outline.isEmpty { continue }
            let hull = copy.outline.map { Point2(x: $0.x + offset.x, y: $0.y + offset.y) }
            let info = HeightInfo(
                top: copy.top,
                minX: hull.map(\.x).min()!,
                minY: hull.map(\.y).min()!,
                maxX: hull.map(\.x).max()!,
                maxY: hull.map(\.y).max()!,
                hull: hull
            )
            // skip the object for not current plate
            if !(plate.max.x < info.minX || plate.min.x > info.maxX || plate.max.y < info.minY || plate.min.y > info.maxY) {
                boxes.append(info)
                polygons.append(hull)
            }
        }

        // sort the print instance
        insertionSort(&boxes) { l, r in
            let interMin = max(l.minY, r.minY)
            let interMax = min(l.maxY, r.maxY)
            return interMax - interMin > 0 ? (l.minX < r.minX) || ((l.minX == r.minX) && (l.minY < r.minY)) : l.minY < r.minY
        }

        var heightLimits: [Vector3] = []
        for k in boxes.indices {
            let box = boxes[k]
            var height = k == boxes.count - 1 ? printableHeight : clearance.heightToLid
            for i in (k + 1)..<boxes.count {
                let next = boxes[i]
                // length = max_y - min_y > 0 means intersection exists
                if min(box.maxY, next.maxY) - max(box.minY, next.minY) > 0 {
                    height = clearance.heightToRod
                    break
                }
            }
            if height < box.top {
                // triangulate_expolygon_3d() of the convex outline, a fan from its first point.
                for corner in 1..<max(1, box.hull.count - 1) {
                    for point in [box.hull[0], box.hull[corner], box.hull[corner + 1]] { heightLimits.append(Vector3(x: point.x, y: point.y, z: height)) }
                }
            }
        }
        return PlateClearance(outlines: polygons, fill: [], heightLimitFill: heightLimits, renderFill: false)
    }

    /// A copy's top, the box of its outline and the outline (height_info).
    private final class HeightInfo {
        let top: Double
        let minX: Double
        let minY: Double
        let maxX: Double
        let maxY: Double
        let hull: [Point2]

        init(top: Double, minX: Double, minY: Double, maxX: Double, maxY: Double, hull: [Point2]) {
            self.top = top
            self.minX = minX
            self.minY = minY
            self.maxX = maxX
            self.maxY = maxY
            self.hull = hull
        }
    }

    /// std::sort() of so few copies, an insertion sort: one that goes before
    /// the first goes first, any other after the last it does not go before.
    /// The order the desktop app compares them by is not a strict weak order,
    /// which the JVM's sort may refuse.
    private static func insertionSort<T>(_ list: inout [T], _ before: (T, T) -> Bool) {
        for i in 1..<max(1, list.count) {
            let value = list[i]
            if before(value, list[0]) {
                for j in stride(from: i, through: 1, by: -1) { list[j] = list[j - 1] }
                list[0] = value
            } else {
                var j = i
                while before(value, list[j - 1]) {
                    list[j] = list[j - 1]
                    j -= 1
                }
                list[j] = value
            }
        }
    }
}
