// Port of :core:model MeasureModels.kt of the Android version.

/// Measure::SurfaceFeatureType of a feature the measuring tool finds.
public enum MeasureFeatureType: Hashable, Sendable, CaseIterable { case point, edge, circle, plane }

/// The triangles of a plane the measuring tool shows, in world coordinates and
/// lifted off the mesh as init_plane_data() lifts them, nine numbers each. The
/// engine sends them once for a plane; a plane is the same by its feature, not
/// by these.
public final class MeasurePlaneMesh: Hashable, @unchecked Sendable {
    public let vertices: [Float]

    public init(vertices: [Float]) {
        self.vertices = vertices
    }

    // A class of Kotlin compares by reference.
    public static func == (lhs: MeasurePlaneMesh, rhs: MeasurePlaneMesh) -> Bool { lhs === rhs }

    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Measure::SurfaceFeature in world coordinates: a point at `pt1`; an edge
/// from `pt1` to `pt2`, `pt3` the centre of the polygon it is a side of; a
/// circle about `pt1` with the normal `pt2` and the radius `value`; a plane
/// through `pt2` with the normal `pt1`, `value` its index among its volume's
/// planes, with its triangles (`planeMesh`) when the engine sent them.
public struct MeasureFeature: Hashable, Sendable {
    public var type: MeasureFeatureType
    public var pt1: Vector3
    public var pt2: Vector3
    public var pt3: Vector3?
    public var value: Double
    public var planeMesh: MeasurePlaneMesh?

    public init(
        type: MeasureFeatureType,
        pt1: Vector3,
        pt2: Vector3,
        pt3: Vector3? = nil,
        value: Double = 0.0,
        planeMesh: MeasurePlaneMesh? = nil
    ) {
        self.type = type
        self.pt1 = pt1
        self.pt2 = pt2
        self.pt3 = pt3
        self.value = value
        self.planeMesh = planeMesh
    }

    /// SurfaceFeature's operator==, which compares the geometry only.
    public func sameAs(_ other: MeasureFeature?) -> Bool {
        guard let other, type == other.type else { return false }
        return switch type {
        case .point: pt1.isApprox(other.pt1)
        case .edge:
            (pt1.isApprox(other.pt1) && pt2.isApprox(other.pt2)) || (pt1.isApprox(other.pt2) && pt2.isApprox(other.pt1))
        case .plane, .circle:
            pt1.isApprox(other.pt1) && pt2.isApprox(other.pt2) && abs(value - other.value) < measureEpsilon
        }
    }

    /// GLGizmoMeasure::is_feature_with_center()
    public var hasCenter: Bool { type == .circle || (type == .edge && pt3 != nil) }

    /// GLGizmoMeasure::get_feature_offset(): a feature's centre, or a point's position.
    public var offset: Vector3 {
        switch type {
        case .circle, .point: pt1
        case .edge: pt3 ?? Vector3(x: (pt1.x + pt2.x) / 2, y: (pt1.y + pt2.y) / 2, z: (pt1.z + pt2.z) / 2)
        case .plane: Vector3(x: 0.0, y: 0.0, z: 0.0)
        }
    }
}

/// A selection of the measuring tool (GLGizmoMeasure::SelectedFeatures::Item):
/// the `feature` selected, the one it is the centre or a point of (`source`),
/// whether it is a centre, and the object and volume it is on, by their
/// indexes on the plate.
public struct MeasureSelection: Hashable, Sendable {
    public var isCenter: Bool
    public var source: MeasureFeature
    public var feature: MeasureFeature
    public var objectIndex: Int
    public var volumeIndex: Int

    public init(isCenter: Bool, source: MeasureFeature, feature: MeasureFeature, objectIndex: Int, volumeIndex: Int) {
        self.isCenter = isCenter
        self.source = source
        self.feature = feature
        self.objectIndex = objectIndex
        self.volumeIndex = volumeIndex
    }
}

/// Measure::DistAndPoints: a distance and the points it is between.
public struct MeasureDistance: Hashable, Sendable {
    public var distance: Double
    public var from: Vector3
    public var to: Vector3

    public init(distance: Double, from: Vector3, to: Vector3) {
        self.distance = distance
        self.from = from
        self.to = to
    }
}

/// Measure::AngleAndEdges: the angle between two edges or planes, the point
/// its arc is drawn about, the two edges it is drawn along, the arc's radius,
/// and whether the edges lie in one plane.
public struct MeasureAngle: Hashable, Sendable {
    public var angle: Double
    public var center: Vector3
    public var edge1: (first: Vector3, second: Vector3)
    public var edge2: (first: Vector3, second: Vector3)
    public var radius: Double
    public var coplanar: Bool

    public init(
        angle: Double,
        center: Vector3,
        edge1: (first: Vector3, second: Vector3),
        edge2: (first: Vector3, second: Vector3),
        radius: Double,
        coplanar: Bool
    ) {
        self.angle = angle
        self.center = center
        self.edge1 = edge1
        self.edge2 = edge2
        self.radius = radius
        self.coplanar = coplanar
    }

    // Kotlin's Pair compares and hashes by value; a Swift tuple is not
    // Hashable, so both are written out.
    public static func == (lhs: MeasureAngle, rhs: MeasureAngle) -> Bool {
        lhs.angle == rhs.angle && lhs.center == rhs.center && lhs.edge1 == rhs.edge1 && lhs.edge2 == rhs.edge2 &&
            lhs.radius == rhs.radius && lhs.coplanar == rhs.coplanar
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(angle)
        hasher.combine(center)
        hasher.combine(edge1.first)
        hasher.combine(edge1.second)
        hasher.combine(edge2.first)
        hasher.combine(edge2.second)
        hasher.combine(radius)
        hasher.combine(coplanar)
    }
}

/// Measure::MeasurementResult: what the two selections measure, or what a
/// circle alone measures from its centre.
public struct MeasureResult: Hashable, Sendable {
    public var angle: MeasureAngle?
    public var distanceInfinite: MeasureDistance?
    public var distanceStrict: MeasureDistance?
    public var distanceXyz: Vector3?

    public init(
        angle: MeasureAngle? = nil,
        distanceInfinite: MeasureDistance? = nil,
        distanceStrict: MeasureDistance? = nil,
        distanceXyz: Vector3? = nil
    ) {
        self.angle = angle
        self.distanceInfinite = distanceInfinite
        self.distanceStrict = distanceStrict
        self.distanceXyz = distanceXyz
    }
}

/// Measure::AssemblyAction: what the assembly tool can do with the two selections.
public struct MeasureAssembly: Hashable, Sendable {
    public var canSetToParallel: Bool
    public var canSetToCenterCoincidence: Bool
    public var canSetFeature1ReverseRotation: Bool
    public var canSetFeature2ReverseRotation: Bool
    public var canAroundCenterOfFaces: Bool
    public var hasParallelDistance: Bool
    public var parallelDistance: Double

    public init(
        canSetToParallel: Bool = false,
        canSetToCenterCoincidence: Bool = false,
        canSetFeature1ReverseRotation: Bool = false,
        canSetFeature2ReverseRotation: Bool = false,
        canAroundCenterOfFaces: Bool = false,
        hasParallelDistance: Bool = false,
        parallelDistance: Double = 0.0
    ) {
        self.canSetToParallel = canSetToParallel
        self.canSetToCenterCoincidence = canSetToCenterCoincidence
        self.canSetFeature1ReverseRotation = canSetFeature1ReverseRotation
        self.canSetFeature2ReverseRotation = canSetFeature2ReverseRotation
        self.canAroundCenterOfFaces = canAroundCenterOfFaces
        self.hasParallelDistance = hasParallelDistance
        self.parallelDistance = parallelDistance
    }
}

/// The measuring tool after a selection: the two selections, what they
/// measure, what can assemble them and whether their distance along the axes
/// can be set (Measure::can_set_xyz_distance()), how many volumes they are on
/// and whether one object has both (is_two_volume_in_same_model_object()),
/// whether the second selection just became the first (m_show_reset_first_tip),
/// and the feature under the finger.
public struct Measurement: Hashable, Sendable {
    public var first: MeasureSelection?
    public var second: MeasureSelection?
    public var result: MeasureResult
    public var assembly: MeasureAssembly
    public var canSetXyzDistance: Bool
    public var hitVolumes: Int
    public var sameObject: Bool
    public var showResetFirstTip: Bool
    public var hovered: MeasureFeature?
    /// m_selected_wrong_feature_waring_tip: the assembly tool was given a feature its mode does not assemble.
    public var wrongFeatureTip: Bool

    public init(
        first: MeasureSelection? = nil,
        second: MeasureSelection? = nil,
        result: MeasureResult = MeasureResult(),
        assembly: MeasureAssembly = MeasureAssembly(),
        canSetXyzDistance: Bool = false,
        hitVolumes: Int = 0,
        sameObject: Bool = false,
        showResetFirstTip: Bool = false,
        hovered: MeasureFeature? = nil,
        wrongFeatureTip: Bool = false
    ) {
        self.first = first
        self.second = second
        self.result = result
        self.assembly = assembly
        self.canSetXyzDistance = canSetXyzDistance
        self.hitVolumes = hitVolumes
        self.sameObject = sameObject
        self.showResetFirstTip = showResetFirstTip
        self.hovered = hovered
        self.wrongFeatureTip = wrongFeatureTip
    }
}

/// What is under the finger while it explores: the feature, without its
/// triangles when it is the plane told last (`unchanged`); in point selection
/// the point on it; and the selection whose sphere the finger is on (1 or 2, 0
/// for none), which hides the feature.
public struct MeasureHover: Hashable, Sendable {
    public var feature: MeasureFeature?
    public var unchanged: Bool
    public var point: Vector3?
    public var sphere: Int

    public init(feature: MeasureFeature? = nil, unchanged: Bool = false, point: Vector3? = nil, sphere: Int = 0) {
        self.feature = feature
        self.unchanged = unchanged
        self.point = point
        self.sphere = sphere
    }
}

/// A ray of the finger into the measured volumes (world coordinates), whether
/// it selects points (the desktop app's Shift), whether only planes are
/// features (the face-to-face assembly), and how far from a centre or point the
/// ray takes its sphere, in millimetres.
public struct MeasureRay: Hashable, Sendable {
    public var origin: Vector3
    public var direction: Vector3
    public var pointSelection: Bool
    public var onlySelectPlane: Bool
    public var sphereRadius: Double
    /// The assembly tool's mode (EMeasureMode::ONLY_ASSEMBLY), which takes only the features it assembles; nil for the measuring tool.
    public var assemblyMode: AssemblyMode?

    public init(
        origin: Vector3,
        direction: Vector3,
        pointSelection: Bool = false,
        onlySelectPlane: Bool = false,
        sphereRadius: Double = 1.0,
        assemblyMode: AssemblyMode? = nil
    ) {
        self.origin = origin
        self.direction = direction
        self.pointSelection = pointSelection
        self.onlySelectPlane = onlySelectPlane
        self.sphereRadius = sphereRadius
        self.assemblyMode = assemblyMode
    }
}

/// GLGizmoMeasure's AssemblyMode: two faces made to meet, or two points or circles a distance apart.
public enum AssemblyMode: Hashable, Sendable, CaseIterable { case faceFace, pointPoint }

/// What the assembly tool does to the volume of the second selection, its
/// object's copy or, with one object having both, the volume itself: moves
/// it (set_distance()), turns its face against the first ("Parallel"), turns
/// it half round in a face ("Flip by Face 2"), turns it about its face's
/// centre ("Rotate around center"), makes the faces' centres meet ("Center
/// coincidence"), or sets the faces' distance ("Parallel distance").
public enum AssemblyAction: Hashable, Sendable, CaseIterable {
    case distance, parallel, reverseRotation, aroundCenter, centerCoincidence, parallelDistance
}

/// reset_feature1(), reset_feature2() and reset_all_feature().
public enum MeasureReset: Hashable, Sendable, CaseIterable { case all, first, second }

/// A volume the measuring tool measures (a GLVolume of the selection): the
/// copy `instanceIndex` of the object at `objectIndex`, and its volume at
/// `volumeIndex`, or all of the copy's volumes for nil.
public struct MeasuredVolume: Hashable, Sendable {
    public var objectIndex: Int
    public var instanceIndex: Int
    public var volumeIndex: Int?

    public init(objectIndex: Int, instanceIndex: Int, volumeIndex: Int? = nil) {
        self.objectIndex = objectIndex
        self.instanceIndex = instanceIndex
        self.volumeIndex = volumeIndex
    }
}

public enum MeasureOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var measurement: Measurement

        public init(measurement: Measurement) {
            self.measurement = measurement
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What an edit of the measuring and assembly tools leaves ("Edit to scale",
/// the assembly's moves and turns): the tool with its selections following
/// the volumes (`measurement`), and the objects that changed (`objects`,
/// written as an edit of objects writes them) with their indexes on the
/// plate.
public struct MeasureEdit: Hashable, Sendable {
    public var measurement: Measurement
    public var objects: ModelLoadOutcome
    public var objectIndexes: [Int]

    public init(measurement: Measurement, objects: ModelLoadOutcome, objectIndexes: [Int]) {
        self.measurement = measurement
        self.objects = objects
        self.objectIndexes = objectIndexes
    }
}

public enum MeasureEditOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var edit: MeasureEdit

        public init(edit: MeasureEdit) {
            self.edit = edit
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum MeasureHoverOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var hover: MeasureHover

        public init(hover: MeasureHover) {
            self.hover = hover
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// libslic3r's EPSILON, which SurfaceFeature compares a circle's radius and a plane's index by.
private let measureEpsilon = 1e-4

extension Vector3 {
    /// Eigen's isApprox() with the precision of a double.
    fileprivate func isApprox(_ other: Vector3) -> Bool {
        let dx = x - other.x
        let dy = y - other.y
        let dz = z - other.z
        let difference = dx * dx + dy * dy + dz * dz
        let smaller = min(x * x + y * y + z * z, other.x * other.x + other.y * other.y + other.z * other.z)
        return difference <= approxPrecision * approxPrecision * smaller
    }
}

/// NumTraits<double>::dummy_precision()
private let approxPrecision = 1e-12
