// Port of :render:scene ExclusionVolumes.kt of the Android version.

import CoreModel
import Foundation

/// What the plates show of the printer's toolhead collision volumes beside
/// their geometry (PartPlate::render_exclusion_volume_previews() and
/// PartPlateList::render_exclusion_volume_intersections()): the height every
/// plate's prisms rise to, by the plate's index
/// (max_broad_phase_intersecting_object_height(), 0 for none); whether every
/// volume shows at its full height instead (the View menu's "Show all
/// collision volumes"); the colour of every extruder's border; and the parts of
/// the copies inside the volumes as triangles in the scene's coordinates, which
/// the 3D view draws red after the opaque volumes.
public struct PlateExclusion: Hashable, Sendable {
    public var heights: [Double]
    public var showAll: Bool
    public var colors: [ColorRgba]
    public var intersections: [Vector3]

    public init(heights: [Double] = [], showAll: Bool = false, colors: [ColorRgba] = [], intersections: [Vector3] = []) {
        self.heights = heights
        self.showAll = showAll
        self.colors = colors
        self.intersections = intersections
    }
}

internal enum ExclusionPrisms {
    /// libslic3r.h EPSILON, which the prisms' heights are compared with.
    private static let epsilon = 1e-4

    /// init_exclusion_volume_prism_model() of the active prisms
    /// (update_exclusion_volume_preview_models()): every volume from its base
    /// up to its top, or up to [height] when it is not null and lower, the
    /// quads of its sides and the triangles of its cap, x, y, z per vertex;
    /// a volume left without height is left out.
    static func triangles(_ volumes: [ExclusionVolume], _ height: Double?) -> [Float] {
        var out: [Float] = []
        for volume in volumes {
            let zMin = volume.zMin
            let zMax = height.map { min(volume.zMax, $0) } ?? volume.zMax
            if zMax <= zMin + epsilon || volume.outline.count < 3 { continue }
            let bottom = Float(zMin)
            let top = Float(zMax)
            for i in volume.outline.indices {
                let p0 = volume.outline[i]
                let p1 = volume.outline[(i + 1) % volume.outline.count]
                let corners: [(Float, Float, Float)] = [
                    (Float(p0.x), Float(p0.y), bottom),
                    (Float(p1.x), Float(p1.y), bottom),
                    (Float(p1.x), Float(p1.y), top),
                    (Float(p0.x), Float(p0.y), top),
                ]
                for corner in [0, 1, 2, 0, 2, 3] {
                    out.append(corners[corner].0)
                    out.append(corners[corner].1)
                    out.append(corners[corner].2)
                }
            }
            for point in volume.cap {
                out.append(Float(point.x))
                out.append(Float(point.y))
                out.append(top)
            }
        }
        return out
    }
}
