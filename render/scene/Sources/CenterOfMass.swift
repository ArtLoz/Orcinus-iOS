// Port of :render:scene CenterOfMass.kt of the Android version.

import CoreModel
import Foundation

/// One copy's share of GLCanvas3D::CenterOfMass::model_markers(): the copy at
/// [index] of the scene, its object's own mesh ([objectKey]), whose volume
/// stands at the copy's transformation as it is now, also while a finger drags
/// it, the meshes of its model parts ([partKeys]), whose boxes the object's
/// size shows, what its object weighs in its own coordinates, and the plate it
/// stands on (PartPlateList::find_instance()), null for none.
internal final class SceneCopyMass: @unchecked Sendable {
    let index: Int
    let objectKey: String
    let partKeys: Set<String>
    let mass: ObjectMass
    let plate: Int?

    init(index: Int, objectKey: String, partKeys: Set<String>, mass: ObjectMass, plate: Int?) {
        self.index = index
        self.objectKey = objectKey
        self.partKeys = partKeys
        self.mass = mass
        self.plate = plate
    }
}

/// CenterOfMass::Marker: a marker's mass and the box of what it stands for, and of an object, whether it is an assembly.
internal final class CenterOfMassMarker: @unchecked Sendable {
    let sum: MassSum
    let box: Box3?
    let assembly: Bool

    init(_ sum: MassSum, _ box: Box3?, _ assembly: Bool = false) {
        self.sum = sum
        self.box = box
        self.assembly = assembly
    }

    var center: Vec3 { Vec3(x: sum.moment.x / sum.mass, y: sum.moment.y / sum.mass, z: sum.moment.z / sum.mass) }
}

/// CenterOfMass::Markers: the plates', each copy's, its supports' and each body of an assembly's, in [CenterOfMassKind]'s order.
internal typealias CenterOfMassMarkers = [[CenterOfMassMarker]]

/// The marker [index] of [kind] a click picked (CenterOfMass::Pick), with the
/// number of its kind then, in the [set] of the finished print (0) or, in the
/// preview, of what is printed up to the top layer shown (1).
internal struct CenterOfMassPick: Hashable, Sendable {
    var set: Int
    var kind: CenterOfMassKind
    var index: Int
    var count: Int
}

/// What the view shows of a picked marker: its details and where its window stands, in pixels from the view's top left.
internal struct CenterOfMassShown: Hashable, Sendable {
    var details: CenterOfMassDetails
    var x: Float
    var y: Float
}

internal enum CenterOfMass {
    /// marker_radii: on screen, of the plates, the objects, the supports and
    /// the bodies, each smaller than the one before, so that markers at one
    /// place still show; in desktop pixels, which the view scales as the canvas
    /// toolbar scales for the display (marker_scale()).
    static let markerRadii: [Double] = [9.0, 7.0, 6.0, 5.0]

    /// render(): the marker's two colours of alternating octants, by kind.
    static let colors: [[ColorRgba]] = [
        [ColorRgba(red: 0.1, green: 0.1, blue: 0.1, alpha: 1), ColorRgba(red: 1, green: 1, blue: 1, alpha: 1)],
        [
            ColorRgba(red: Float(0x5A) / 255, green: Float(0x9B) / 255, blue: Float(0xD4) / 255, alpha: 1),
            ColorRgba(red: 1, green: 1, blue: 1, alpha: 1),
        ],
        [ColorRgba(red: 0, green: 0.6, blue: 0, alpha: 1), ColorRgba(red: 0.1, green: 0.1, blue: 0.1, alpha: 1)],
        [ColorRgba(red: 0.7, green: 0, blue: 0, alpha: 1), ColorRgba(red: 1, green: 1, blue: 0, alpha: 1)],
    ]

    /// render(): the markers' emission.
    static let emission: Float = 0.1

    /// model_markers(): a marker for every copy that weighs anything, and for
    /// every plate a copy stands on, of what is on it; and for every body of a
    /// copy of an assembly of several bodies. The copies stand as their
    /// [volumes] stand now.
    static func modelMarkers(_ copies: [SceneCopyMass], _ volumes: [SceneObject]) -> CenterOfMassMarkers {
        var objects: [CenterOfMassMarker] = []
        var bodies: [CenterOfMassMarker] = []
        // One per plate, of the instances on it.
        var plates: [Int: (first: MassSum, second: Box3?)] = [:]
        let byCopy = Dictionary(grouping: volumes.filter { !$0.overlay }, by: \.index)
        for copy in copies {
            let own = byCopy[copy.index] ?? []
            guard let instance = own.first(where: { $0.key == copy.objectKey })?.world else { continue }
            // The box of its parts, which the object's size shows.
            // GLVolume::transformed_convex_hull_bounding_box() of each.
            let box = merged(
                own.filter { copy.partKeys.contains($0.key) }.compactMap { volume -> Box3? in
                    let points = volume.worldPoints()
                    return points.isEmpty ? nil : Box3.of(points)
                }
            )
            var sum = MassSum()
            if copy.mass.assembly {
                let parts = copy.mass.solids.filter { $0.mass > 0.0 }.map { body in CenterOfMassMarker(body.sumIn(instance), body.boundingBox(instance)) }
                for part in parts { sum = sum + part.sum }
                if parts.count > 1 { bodies += parts }
            } else {
                // The parts the object info's volume sums.
                for solid in copy.mass.solids { sum = sum + solid.sumIn(instance) }
            }
            if sum.mass > 0.0 {
                if let plate = copy.plate {
                    let (plateSum, plateBox) = plates[plate] ?? (MassSum(), nil)
                    plates[plate] = (plateSum + sum, merged([plateBox, box].compactMap { $0 }))
                }
                objects.append(CenterOfMassMarker(sum, box, copy.mass.assembly))
            }
        }
        // Kotlin's sortedMapOf(): the plates by their index.
        let ordered = plates.sorted { $0.key < $1.key }.map { CenterOfMassMarker($0.value.first, $0.value.second) }
        return [ordered, objects, [], bodies]
    }

    /// render() in the preview: the markers of the finished print, and while the
    /// top layer shown is not the last, of what is printed up to it, of the
    /// plate, every object instance, its supports and every body.
    static func gcodeMarkers(_ view: GcodeCenterOfMass) -> [CenterOfMassMarkers] {
        let printing = view.topLayer + 1 < view.layerCount
        var sets = [CenterOfMassMarkers](repeating: CenterOfMassMarkers(repeating: [], count: CenterOfMassKind.allCases.count), count: 2)
        for mass in view.masses {
            let box: Box3? = if let min = mass.boxMin, let max = mass.boxMax {
                Box3(min: Vec3(x: min.x, y: min.y, z: min.z), max: Vec3(x: max.x, y: max.y, z: max.z))
            } else {
                nil
            }
            let total = mass.total()
            if total.mass > 0.0 { sets[0][mass.kind.ordinal].append(CenterOfMassMarker(total, box, mass.assembly)) }
            if printing && !mass.printedUpToLayer.isEmpty {
                let sum = mass.printedUpToLayer[max(min(view.topLayer, mass.printedUpToLayer.count - 1), 0)]
                if sum.mass > 0.0 { sets[1][mass.kind.ordinal].append(CenterOfMassMarker(sum, box, mass.assembly)) }
            }
        }
        return sets
    }

    /// on_left_down(): the marker whose disc on the screen holds the point, in
    /// the order they cover each other, what is printed so far over the
    /// finished print, smaller kinds over larger ones; [project]
    /// puts a point of the world on the screen and [radius] is a kind's radius in
    /// the world. A finger, wider than a mouse pointer, takes a marker [slop]
    /// pixels off its disc too when none holds the point.
    static func pick(
        _ sets: [CenterOfMassMarkers],
        _ x: Double,
        _ y: Double,
        _ slop: Double,
        _ right: Vec3,
        _ radius: (CenterOfMassKind) -> Double,
        _ project: (Vec3) -> (first: Double, second: Double)?
    ) -> CenterOfMassPick? {
        for reach in slop == 0.0 ? [0.0] : [0.0, slop] {
            for set in sets.indices.reversed() {
                for kind in CenterOfMassKind.allCases.reversed() {
                    let ofKind = sets[set].getOrNull(kind.ordinal) ?? []
                    for (index, marker) in ofKind.enumerated() {
                        let center = marker.center
                        guard let screen = project(center) else { continue }
                        guard let end = project(center + right * radius(kind)) else { continue }
                        let disc = hypot(end.first - screen.first, end.second - screen.second)
                        if hypot(screen.first - x, screen.second - y) <= disc + reach {
                            return CenterOfMassPick(set: set, kind: kind, index: index, count: ofKind.count)
                        }
                    }
                }
            }
        }
        return nil
    }

    /// render_details() of a marker: what its window shows; in the preview
    /// ([gcode]), whether the marker is of the finished print or of what is
    /// printed up to the top layer shown.
    static func details(_ pick: CenterOfMassPick, _ marker: CenterOfMassMarker, _ gcode: GcodeCenterOfMass?) -> CenterOfMassDetails {
        CenterOfMassDetails(
            kind: pick.kind,
            assembly: marker.assembly,
            sum: marker.sum,
            boxMin: marker.box.map { Vector3(x: $0.min.x, y: $0.min.y, z: $0.min.z) },
            boxMax: marker.box.map { Vector3(x: $0.max.x, y: $0.max.y, z: $0.max.z) },
            preview: gcode != nil,
            printedUpToLayer: pick.set == 1 ? gcode.map { $0.topLayer + 1 } : nil
        )
    }

    /// render(): smooth_sphere(32, 1) split into its two sets of alternating
    /// octants; a resolution divisible by 4 puts every triangle within one
    /// octant. The corners keep the sphere's normals.
    static func octants() -> [MeshData] {
        let sphere = smoothSphere(32, 1)
        let stride = MeshFiles.floatsPerCorner
        let vertices = sphere.vertices
        var split: [[Float]] = [[], []]
        for triangle in 0..<sphere.cornerCount / 3 {
            let start = triangle * 3 * stride
            // sumOf() of the three corners along an axis.
            func sum(_ axis: Int) -> Double { (0..<3).reduce(0.0) { $0 + Double(vertices[start + $1 * stride + axis]) } }
            split[sum(0) * sum(1) * sum(2) > 0.0 ? 0 : 1] += vertices[start..<start + 3 * stride]
        }
        return split.map { octant in MeshData(vertices: octant, cornerCount: octant.count / stride, bounds: sphere.bounds) }
    }

    /// Kotlin's reduceOrNull(Box3::merge).
    private static func merged(_ boxes: [Box3]) -> Box3? {
        boxes.first.map { boxes.dropFirst().reduce($0) { $0.merge($1) } }
    }
}

extension CenterOfMassKind {
    /// The kind's place in [CenterOfMassMarkers] and [CenterOfMass]'s tables.
    ///
    /// iOS: Kotlin's Enum.ordinal.
    var ordinal: Int {
        switch self {
        case .plate: 0
        case .object: 1
        case .support: 2
        case .body: 3
        }
    }
}

extension SolidMass {
    /// MassProperties::transformed() and mass_sum(): the sums the solid adds to a marker once [trafo] places it.
    func sumIn(_ trafo: Affine3) -> MassSum {
        // Under an affine map, which scales mass and volume by its determinant.
        let l = (0..<3).map { row in (0..<3).map { column in trafo[row, column] } }
        let first = l[0][0] * (l[1][1] * l[2][2] - l[1][2] * l[2][1])
        let middle = l[0][1] * (l[1][0] * l[2][2] - l[1][2] * l[2][0])
        let last = l[0][2] * (l[1][0] * l[2][1] - l[1][1] * l[2][0])
        let scale = abs(first - middle + last)
        let weight = mass * scale
        let placed = trafo.transformPoint(Vec3(x: center.x, y: center.y, z: center.z))
        let c = [placed.x, placed.y, placed.z]
        // linear * spread * linear^T, then the second moments about the origin, mass (spread + center center^T).
        let ls = (0..<3).map { row in
            (0..<3).map { column in (0..<3).reduce(0.0) { sum, k in sum + l[row][k] * spread[k * 3 + column] } }
        }
        let second = (0..<3).map { row in
            (0..<3).map { column in
                weight * ((0..<3).reduce(0.0) { sum, k in sum + ls[row][k] * l[column][k] } + c[row] * c[column])
            }
        }
        return MassSum(
            mass: weight,
            volume: volume * scale,
            moment: Vector3(x: weight * placed.x, y: weight * placed.y, z: weight * placed.z),
            second: Vector3(x: second[0][0], y: second[1][1], z: second[2][2]),
            cross: Vector3(x: second[0][1], y: second[0][2], z: second[1][2])
        )
    }

    /// SolidBody::bounding_box(): its box once transformed, tight for a transformation that rotates about z only.
    func boundingBox(_ trafo: Affine3) -> Box3? {
        let points = hull.flatMap { point in [zMin, zMax].map { z in trafo.transformPoint(Vec3(x: point.x, y: point.y, z: z)) } }
        return points.isEmpty ? nil : Box3.of(points)
    }
}
