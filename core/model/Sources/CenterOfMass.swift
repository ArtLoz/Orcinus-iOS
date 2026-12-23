// Port of :core:model CenterOfMass.kt of the Android version.

/// A solid the center of mass markers weigh: MassProperties (TriangleMesh.hpp)
/// weighed with its filament's density, mass in mg and volume in mm³, the
/// center, and the `spread` row by row, the mean over the mass of
/// (x - center)(x - center)^T. A connected body of an assembly (SolidBody of
/// ConnectedBodies.hpp) also has its outline seen from above as a convex
/// `hull` and the height it spans, from `zMin` to `zMax`, which box it
/// (SolidBody::bounding_box()); a part's mesh has neither.
public struct SolidMass: Hashable, Sendable {
    public var mass: Double
    public var volume: Double
    public var center: Vector3
    public var spread: [Double]
    public var hull: [Point2]
    public var zMin: Double
    public var zMax: Double

    public init(
        mass: Double,
        volume: Double,
        center: Vector3,
        spread: [Double],
        hull: [Point2] = [],
        zMin: Double = 0.0,
        zMax: Double = 0.0
    ) {
        self.mass = mass
        self.volume = volume
        self.center = center
        self.spread = spread
        self.hull = hull
        self.zMin = zMin
        self.zMax = zMax
    }
}

/// GLCanvas3D::CenterOfMass::model_markers() of an object in its own
/// coordinates: whether it is an `assembly` (several model parts, or one with
/// negative volumes) and its `solids`, its one part's mesh or the bodies of an
/// assembly that weigh anything, which a copy's markers carry by its
/// transformation.
public struct ObjectMass: Hashable, Sendable {
    public var assembly: Bool
    public var solids: [SolidMass]

    public init(assembly: Bool, solids: [SolidMass]) {
        self.assembly = assembly
        self.solids = solids
    }
}

/// GCodeProcessorResult::ObjectMass::Sum: the mass in mg and volume in mm³ a
/// marker stands for, the sum of m x, and of m x², m y², m z² (`second`) and
/// of m x y, m x z, m y z (`cross`).
public struct MassSum: Hashable, Sendable {
    public var mass: Double
    public var volume: Double
    public var moment: Vector3
    public var second: Vector3
    public var cross: Vector3

    public init(
        mass: Double = 0.0,
        volume: Double = 0.0,
        moment: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0),
        second: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0),
        cross: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0)
    ) {
        self.mass = mass
        self.volume = volume
        self.moment = moment
        self.second = second
        self.cross = cross
    }

    /// Sum::add()
    public static func + (lhs: MassSum, other: MassSum) -> MassSum {
        MassSum(
            mass: lhs.mass + other.mass,
            volume: lhs.volume + other.volume,
            moment: Vector3(x: lhs.moment.x + other.moment.x, y: lhs.moment.y + other.moment.y, z: lhs.moment.z + other.moment.z),
            second: Vector3(x: lhs.second.x + other.second.x, y: lhs.second.y + other.second.y, z: lhs.second.z + other.second.z),
            cross: Vector3(x: lhs.cross.x + other.cross.x, y: lhs.cross.y + other.cross.y, z: lhs.cross.z + other.cross.z)
        )
    }

    /// Marker::center()
    public var center: Vector3 { Vector3(x: moment.x / mass, y: moment.y / mass, z: moment.z / mass) }

    /// render_details(): the moments of inertia about the axes through the
    /// center, from how far the mass spreads along the two others.
    public func inertia() -> Vector3 {
        let c = center
        let sx = max(second.x / mass - c.x * c.x, 0.0)
        let sy = max(second.y / mass - c.y * c.y, 0.0)
        let sz = max(second.z / mass - c.z * c.z, 0.0)
        return Vector3(x: mass * (sy + sz), y: mass * (sx + sz), z: mass * (sx + sy))
    }
}

/// CenterOfMass::MarkerKind, in its order: what a marker stands for.
public enum CenterOfMassKind: Hashable, Sendable, CaseIterable { case plate, object, support, body }

/// What CenterOfMass::render_details() shows of the marker a click picked:
/// its `kind`, whether an object's is of an `assembly`, its `sum`, and the
/// box of what it stands for, nil for none; in the `preview`, whether it is
/// of the finished print or of what is printed up to a layer
/// (`printedUpToLayer`, counted from 1).
public struct CenterOfMassDetails: Hashable, Sendable {
    public var kind: CenterOfMassKind
    public var assembly: Bool
    public var sum: MassSum
    public var boxMin: Vector3?
    public var boxMax: Vector3?
    public var preview: Bool
    public var printedUpToLayer: Int?

    public init(
        kind: CenterOfMassKind,
        assembly: Bool,
        sum: MassSum,
        boxMin: Vector3?,
        boxMax: Vector3?,
        preview: Bool = false,
        printedUpToLayer: Int? = nil
    ) {
        self.kind = kind
        self.assembly = assembly
        self.sum = sum
        self.boxMin = boxMin
        self.boxMax = boxMax
        self.preview = preview
        self.printedUpToLayer = printedUpToLayer
    }
}

/// The canvas's center of mass markers while "Center of mass" shows them
/// (GLCanvas3D::CenterOfMass): what every object weighs, by its mesh, and the
/// plate every copy stands on (PartPlateList::find_instance()), by the copy.
public struct CenterOfMassView: Hashable, Sendable {
    public var objects: LinkedHashMap<ScenePath, ObjectMass>
    public var plates: LinkedHashMap<PlateInstanceId, Int>

    public init(objects: LinkedHashMap<ScenePath, ObjectMass>, plates: LinkedHashMap<PlateInstanceId, Int>) {
        self.objects = objects
        self.plates = plates
    }
}

/// GCodeProcessorResult::ObjectMass of the G-code the preview shows: what is
/// printed up to each layer id, from the first, of the plate, an object
/// instance, its supports or a connected body of an assembly, the box it
/// fills, nil for none, and of an object whether it is an assembly.
public struct PrintedMass: Hashable, Sendable {
    public var kind: CenterOfMassKind
    public var printedUpToLayer: [MassSum]
    public var boxMin: Vector3?
    public var boxMax: Vector3?
    public var assembly: Bool

    public init(
        kind: CenterOfMassKind,
        printedUpToLayer: [MassSum],
        boxMin: Vector3?,
        boxMax: Vector3?,
        assembly: Bool = false
    ) {
        self.kind = kind
        self.printedUpToLayer = printedUpToLayer
        self.boxMin = boxMin
        self.boxMax = boxMax
        self.assembly = assembly
    }

    /// ObjectMass::total(): the finished print's.
    public func total() -> MassSum { printedUpToLayer.last ?? MassSum() }
}

/// The preview's center of mass markers (CenterOfMass::render() of the
/// preview): the G-code's `masses`, the top layer the slider shows
/// (GCodeViewer::get_layers_z_range()[1]) and how many layers there are.
public struct GcodeCenterOfMass: Hashable, Sendable {
    public var masses: [PrintedMass]
    public var topLayer: Int
    public var layerCount: Int

    public init(masses: [PrintedMass], topLayer: Int, layerCount: Int) {
        self.masses = masses
        self.topLayer = topLayer
        self.layerCount = layerCount
    }
}
