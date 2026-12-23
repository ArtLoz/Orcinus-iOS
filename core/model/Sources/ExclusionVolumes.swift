// Port of :core:model ExclusionVolumes.kt of the Android version.

/// A toolhead collision volume of the printer (bed_exclude_volumes,
/// extruder_bed_exclude_volumes) as PartPlate::update_exclusion_volume_preview_models()
/// draws it on a plate, from the plate's origin: the `extruder` it belongs to,
/// its height range (`zMin` is 0 for a volume without one), its footprint's
/// `outline` (counter-clockwise) and `cap` (its triangles, the floor of a
/// volume from the bed and the top of its prism), the 1.6 mm border `ribbon`
/// of a volume above the bed, and the 0.55 mm `ownerBorder` drawn in its
/// extruder's colour while the nozzles own their volumes (triangles, empty for
/// none).
public struct ExclusionVolume: Hashable, Sendable {
    public var extruder: Int
    public var zMin: Double
    public var zMax: Double
    public var outline: [Point2]
    public var cap: [Point2]
    public var ribbon: [Point2]
    public var ownerBorder: [Point2]

    public init(
        extruder: Int,
        zMin: Double,
        zMax: Double,
        outline: [Point2],
        cap: [Point2],
        ribbon: [Point2] = [],
        ownerBorder: [Point2] = []
    ) {
        self.extruder = extruder
        self.zMin = zMin
        self.zMax = zMax
        self.outline = outline
        self.cap = cap
        self.ribbon = ribbon
        self.ownerBorder = ownerBorder
    }

    /// A volume without a height range or standing on the bed lies on it as a
    /// floor (!has_z_range || z_min <= EPSILON); one above it shows a ribbon.
    public var floor: Bool { zMin <= Self.epsilon }

    // libslic3r.h EPSILON
    private static let epsilon = 1e-4
}

/// The volumes from the arrays the engine and the service pass them in: each
/// one's extruder, its z range (two values) and four corner counts (outline,
/// cap, ribbon and owner border), with every corner one after another in
/// `points`.
public func exclusionVolumesOf(_ extruders: [Int], _ ranges: [Double], _ counts: [Int], _ points: [Point2]) -> [ExclusionVolume] {
    var at = 0
    func take(_ count: Int) -> [Point2] {
        let from = min(at, points.count)
        at += count
        return Array(points[from..<min(at, points.count)])
    }
    return extruders.indices.map { index in
        ExclusionVolume(
            extruder: extruders[index],
            zMin: ranges[index * 2],
            zMax: ranges[index * 2 + 1],
            outline: take(counts[index * 4]),
            cap: take(counts[index * 4 + 1]),
            ribbon: take(counts[index * 4 + 2]),
            ownerBorder: take(counts[index * 4 + 3])
        )
    }
}

extension Array where Element == ExclusionVolume {
    /// The four corner counts of every volume, as `exclusionVolumesOf` reads them.
    public func cornerCounts() -> [Int] {
        flatMap { [$0.outline.count, $0.cap.count, $0.ribbon.count, $0.ownerBorder.count] }
    }

    /// The corners of every volume, one after another, as `exclusionVolumesOf` reads them.
    public func corners() -> [Point2] { flatMap { $0.outline + $0.cap + $0.ribbon + $0.ownerBorder } }
}

/// Colours of r, g, b, a one after another.
public func colorsOf(_ values: [Float]) -> [ColorRgba] {
    (0..<values.count / 4).map { ColorRgba(red: values[$0 * 4], green: values[$0 * 4 + 1], blue: values[$0 * 4 + 2], alpha: values[$0 * 4 + 3]) }
}

extension Array where Element == ColorRgba {
    /// ... and back.
    public func toComponents() -> [Float] { flatMap { [$0.red, $0.green, $0.blue, $0.alpha] } }
}

/// A copy of the plate by its object's index among the objects validated and
/// its own among the object's copies.
public struct CopyIndex: Hashable, Sendable {
    public var objectIndex: Int
    public var instanceIndex: Int

    public init(objectIndex: Int, instanceIndex: Int) {
        self.objectIndex = objectIndex
        self.instanceIndex = instanceIndex
    }
}
