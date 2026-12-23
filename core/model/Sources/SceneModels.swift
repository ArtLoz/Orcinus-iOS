// Port of :core:model SceneModels.kt of the Android version.

// What the 3D view draws, as OrcaSlicer computes it. Coordinates are
// millimetres in OrcaSlicer's scene: X to the right and Y to the back of the
// plate, Z up.

/// A file the engine wrote for the 3D view.
public struct ScenePath: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct Point2: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct Vector3: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public subscript(axis: Int) -> Double {
        switch axis {
        case 0: x
        case 1: y
        default: z
        }
    }
}

/// A sphere around an object, as OrcaSlicer's Selection::get_bounding_sphere().
public struct BoundingSphere: Hashable, Sendable {
    public var center: Vector3
    public var radius: Double

    public init(center: Vector3, radius: Double) {
        self.center = center
        self.radius = radius
    }
}

/// How OrcaSlicer commits a change of an object's placement.
public enum Manipulation: Hashable, Sendable {
    /// GLCanvas3D::do_move(): an object above the plate drops onto it.
    case move

    /// GLCanvas3D::do_rotate(): an object that was not sunk into the plate rests on it.
    case rotate

    /// GLCanvas3D::do_scale(): as a rotation.
    case scale

    /// The rotation window's reset to no rotation, keeping position and scale.
    case resetRotation

    /// GLGizmoFlatten: the face with `normal`, in object coordinates, turns down and the object rests on the plate.
    case layOnFace(LayOnFace)

    /// ObjectList::toggle_auto_drop() turning auto drop on: ModelObject::ensure_on_bed().
    case ensureOnBed

    /// GLCanvas3D::mirror_selection(): the copy mirrored along `axis` about the
    /// centre of its bounding box, then resting on the plate as after a rotation.
    case mirror(Mirror)

    /// Selection::center(): the copy over the centre of the plate.
    case center

    /// Selection::drop(): the copy down or up to the plate, whether it drops by itself or not.
    case drop

    /// Plater::changed_object() after a volume left the object: it rests on the
    /// plate again unless it is sunk (ModelObject::ensure_on_bed(true)), and
    /// is measured anew.
    case objectChanged

    public struct LayOnFace: Hashable, Sendable {
        public var normal: Vector3

        public init(normal: Vector3) {
            self.normal = normal
        }
    }

    public struct Mirror: Hashable, Sendable {
        public var axis: Axis

        public init(axis: Axis) {
            self.axis = axis
        }
    }
}

/// Slic3r::Axis.
public enum Axis: Hashable, Sendable, CaseIterable { case x, y, z }

/// How OrcaSlicer's jobs place several objects of the plate at once. The
/// copies on the `lockedPlates` (PartPlate::is_locked, by plate index) stay
/// where they are.
public enum PlateManipulation: Hashable, Sendable {
    /// OrientJob from the toolbar: the objects with the `selected` mesh files, or
    /// every object when none is selected, turn to the orientation with the least
    /// support area and rest on the plate.
    case autoOrient(AutoOrient)

    /// ArrangeJob from the arrange options (prepare_all): every object arranged
    /// on the plates with `settings`, plates added for what they do not hold.
    case arrange(Arrange)

    /// Plater::on_config_change() for another printer: every object stays where
    /// it is, and whether it fits is judged against that printer's build volume.
    case updatePrintVolume

    /// ArrangeJob from a menu (prepare_partplate), as the clone dialog starts it:
    /// the copies on the plate or over its edge arranged with `settings`; the
    /// ones off it stay where they are.
    case arrangePlate(ArrangePlate)

    /// FillBedJob with instances ("Fill bed with instances"): copies of the
    /// object with the `mesh` file, modelled on its copy `instance` (nil for the
    /// whole object), added while the free area of the plate holds more; then
    /// the plate arranged as `ArrangePlate` arranges it.
    case fillBed(FillBed)

    public struct AutoOrient: Hashable, Sendable {
        public var selected: Set<ScenePath>
        public var lockedPlates: Set<Int>

        public init(selected: Set<ScenePath> = [], lockedPlates: Set<Int> = []) {
            self.selected = selected
            self.lockedPlates = lockedPlates
        }
    }

    public struct Arrange: Hashable, Sendable {
        public var settings: ArrangeSettings
        public var lockedPlates: Set<Int>
        public var plateSettings: [ModelSettings]

        public init(settings: ArrangeSettings, lockedPlates: Set<Int> = [], plateSettings: [ModelSettings] = []) {
            self.settings = settings
            self.lockedPlates = lockedPlates
            self.plateSettings = plateSettings
        }
    }

    public struct ArrangePlate: Hashable, Sendable {
        public var settings: ArrangeSettings
        public var lockedPlates: Set<Int>
        public var plateSettings: [ModelSettings]

        public init(settings: ArrangeSettings, lockedPlates: Set<Int> = [], plateSettings: [ModelSettings] = []) {
            self.settings = settings
            self.lockedPlates = lockedPlates
            self.plateSettings = plateSettings
        }
    }

    public struct FillBed: Hashable, Sendable {
        public var mesh: ScenePath
        public var instance: Int?
        public var settings: ArrangeSettings
        public var lockedPlates: Set<Int>
        public var plateSettings: [ModelSettings]

        public init(
            mesh: ScenePath,
            instance: Int?,
            settings: ArrangeSettings,
            lockedPlates: Set<Int> = [],
            plateSettings: [ModelSettings] = []
        ) {
            self.mesh = mesh
            self.instance = instance
            self.settings = settings
            self.lockedPlates = lockedPlates
            self.plateSettings = plateSettings
        }
    }

    public var lockedPlates: Set<Int> {
        switch self {
        case .autoOrient(let autoOrient): autoOrient.lockedPlates
        case .arrange(let arrange): arrange.lockedPlates
        case .updatePrintVolume: []
        case .arrangePlate(let arrangePlate): arrangePlate.lockedPlates
        case .fillBed(let fillBed): fillBed.lockedPlates
        }
    }

    /// The settings of every plate (PartPlate's config), whose wipe_tower_x and
    /// wipe_tower_y place the wipe towers arranging keeps clear of
    /// (ArrangeJob::prepare_wipe_tower()); none for no towers.
    public var plateSettings: [ModelSettings] {
        switch self {
        case .autoOrient: []
        case .arrange(let arrange): arrange.plateSettings
        case .updatePrintVolume: []
        case .arrangePlate(let arrangePlate): arrangePlate.plateSettings
        case .fillBed(let fillBed): fillBed.plateSettings
        }
    }
}

/// Where copied objects go (CopyPlacement in the engine).
public enum CopyPlacement: Hashable, Sendable, CaseIterable {
    /// Selection::copy_to_clipboard(), ObjectList::instances_to_separated_object(): where their sources stand.
    case keep

    /// Selection::paste_objects_from_clipboard(): the empty cell of the plate
    /// nearest to each source, several sources keeping their layout.
    case paste
}

/// OrcaSlicer's arrange options (GLCanvas3D::ArrangeSettings), with its defaults.
public struct ArrangeSettings: Hashable, Sendable {
    /// Spacing between objects in millimetres; 0 means auto spacing.
    public var distance: Double
    public var enableRotation: Bool
    public var allowMultiMaterialsOnSamePlate: Bool
    /// Only when rotation is not allowed.
    public var alignToYAxis: Bool
    /// "Avoid extrusion calibration region": a Bambu Lab printer that scans its
    /// first layer keeps the region it calibrates extrusion in free.
    public var avoidExtrusionCaliRegion: Bool

    public init(
        distance: Double = 0.0,
        enableRotation: Bool = false,
        allowMultiMaterialsOnSamePlate: Bool = true,
        alignToYAxis: Bool = false,
        avoidExtrusionCaliRegion: Bool = true
    ) {
        self.distance = distance
        self.enableRotation = enableRotation
        self.allowMultiMaterialsOnSamePlate = allowMultiMaterialsOnSamePlate
        self.alignToYAxis = alignToYAxis
        self.avoidExtrusionCaliRegion = avoidExtrusionCaliRegion
    }
}

/// The jobs that place several objects at once (ArrangeJob, OrientJob and FillBedJob).
public enum PlateJob: Hashable, Sendable, CaseIterable { case arrange, orient, fillBed }

/// Job::Ctl::update_status() of a running `job`: its `percent`, and the name of
/// the object it got to, empty at its start. A bed fill goes on as an
/// arrangement, as FillBedJob::finalize() starts one.
public struct PlateJobProgress: Hashable, Sendable {
    public var job: PlateJob
    public var percent: Int
    public var name: String

    public init(job: PlateJob, percent: Int = 0, name: String = "") {
        self.job = job
        self.percent = percent
        self.name = name
    }
}

/// A face an object can lie on, as OrcaSlicer's "Lay on face" offers it: a flat
/// region of its convex hull, shrunk and rounded for display. Object coordinates.
public struct FlatteningPlane: Hashable, Sendable {
    /// Outward normal.
    public var normal: Vector3
    /// A convex polygon, counter-clockwise seen from outside.
    public var polygon: [Vector3]

    public init(normal: Vector3, polygon: [Vector3]) {
        self.normal = normal
        self.polygon = polygon
    }
}

/// ECoordinatesType: the axes a gizmo window works along.
public enum CoordinateSystem: Hashable, Sendable, CaseIterable {
    /// World coordinates
    case world

    /// Object coordinates: the copy's.
    case instance

    /// Part coordinates: the volume's own.
    case local
}

/// One box of a volume selected alone
/// (Selection::get_bounding_box_in_reference_system()): its size along the
/// axes of the reference system, and its centre in the world.
public struct VolumeBox: Hashable, Sendable {
    public var size: Vector3
    public var center: Vector3

    public init(size: Vector3, center: Vector3) {
        self.size = size
        self.center = center
    }
}

/// A volume selected alone (Selection::Volume) as the engine measures it where
/// its copy stands: the smallest sphere around it in the world
/// (Selection::get_bounding_sphere()), which the rotation gizmo turns it about,
/// and its boxes in the world's axes, in its copy's and in its own
/// (ECoordinatesType World, Instance and Local).
public struct VolumeDescription: Hashable, Sendable {
    public var sphere: BoundingSphere
    public var world: VolumeBox
    public var instance: VolumeBox
    public var local: VolumeBox
    /// Plater::show_object_info() of the volume: its mesh's volume in cubic
    /// millimetres, scaled where it stands, its triangles and its open edges.
    public var volume: Double
    public var facets: Int64
    public var openEdges: Int64

    public init(
        sphere: BoundingSphere,
        world: VolumeBox,
        instance: VolumeBox,
        local: VolumeBox,
        volume: Double = 0.0,
        facets: Int64 = 0,
        openEdges: Int64 = 0
    ) {
        self.sphere = sphere
        self.world = world
        self.instance = instance
        self.local = local
        self.volume = volume
        self.facets = facets
        self.openEdges = openEdges
    }

    /// As the engine writes it: the sphere's centre and radius, then each box's
    /// size and centre, then the volume, the triangles and the open edges.
    public func values() -> [Double] {
        [sphere.center.x, sphere.center.y, sphere.center.z, sphere.radius] +
            [world, instance, local].flatMap { box -> [Double] in [box.size.x, box.size.y, box.size.z, box.center.x, box.center.y, box.center.z] } +
            [volume, Double(facets), Double(openEdges)]
    }

    /// The numbers of `values`.
    public static let size = 25

    public static func of(_ values: [Double]) -> VolumeDescription {
        precondition(values.count == size, "A volume is described by \(size) numbers")
        func vector(_ at: Int) -> Vector3 { Vector3(x: values[at], y: values[at + 1], z: values[at + 2]) }
        func box(_ at: Int) -> VolumeBox { VolumeBox(size: vector(at), center: vector(at + 3)) }
        return VolumeDescription(
            sphere: BoundingSphere(center: vector(0), radius: values[3]),
            world: box(4),
            instance: box(10),
            local: box(16),
            volume: values[22],
            facets: Int64(values[23]),
            openEdges: Int64(values[24])
        )
    }
}

public enum VolumeDescriptionOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var description: VolumeDescription

        public init(description: VolumeDescription) {
            self.description = description
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum FlatteningPlanesOutcome: Hashable, Sendable {
    /// Largest faces first.
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var planes: [FlatteningPlane]

        public init(planes: [FlatteningPlane]) {
            self.planes = planes
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A colour with components from 0 to 1, as OrcaSlicer's ColorRGBA.
public struct ColorRgba: Hashable, Sendable {
    public var red: Float
    public var green: Float
    public var blue: Float
    public var alpha: Float

    public init(red: Float, green: Float, blue: Float, alpha: Float = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
}

/// A filament colour as OrcaSlicer's presets hold it, "#RRGGBB" or with its
/// opacity "#RRGGBBAA" (decode_color()); nil when the text is none.
public func parseFilamentColor(_ value: String) -> ColorRgba? {
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    if hex.utf16.count < 6 { return nil }
    guard let rgb = String(hex.utf16.prefix(6)).flatMap({ Int64($0, radix: 16) }) else { return nil }
    let alpha = hex.utf16.count >= 8 ? String(hex.utf16.dropFirst(6).prefix(2)).flatMap { Int($0, radix: 16) } ?? 0xFF : 0xFF
    return ColorRgba(
        red: Float((rgb >> 16) & 0xFF) / 255,
        green: Float((rgb >> 8) & 0xFF) / 255,
        blue: Float(rgb & 0xFF) / 255,
        alpha: Float(alpha) / 255
    )
}

/// A 4 x 4 affine transformation, stored column by column as OrcaSlicer's Transform3d.
public struct Transform3: Hashable, Sendable {
    public var columns: [Double]

    public init(columns: [Double]) {
        precondition(columns.count == 16, "A transformation has 16 elements")
        self.columns = columns
    }

    public static let identity = Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })
}

/// The plate of the selected printer as OrcaSlicer draws it (Bed3D and
/// PartPlate). Triangles list three points each and lines two points each.
public struct PlateGeometry: Hashable, Sendable {
    /// Printable area contour, counter-clockwise.
    public var printableArea: [Point2]
    public var printableHeight: Double
    public var plateTriangles: [Point2]
    public var excludeTriangles: [Point2]
    /// Grid lines and the plate contour.
    public var thinGridLines: [Point2]
    /// Every fifth grid line.
    public var boldGridLines: [Point2]
    /// Mesh of the printer's bed model; nil when it has none.
    public var bedModel: ScenePath?
    /// RGBA PNG of the bed texture; nil when it has none.
    public var bedTexture: ScenePath?
    /// BuildVolume::type() of the printable area.
    public var buildVolumeShape: BuildVolumeShape
    /// BuildVolume::circle() of a circular one; nil for another shape.
    public var circle: PlateCircle?
    /// Bed3D::render_custom() of a bed no system profile has a model of, and
    /// without a model of its own: render_default() draws the printable area
    /// grey under the current plate.
    public var defaultBed: Bool
    /// PartPlateList::render_bedtype_logo of a Bambu Lab printer: the current
    /// plate shows the `bedLogos` of its plate type rather than `bedTexture`.
    public var bedTypeLogo: Bool
    public var bedLogos: [BedLogo]
    /// PartPlate::calc_imex_zones() of an IDEX/IQEX printer: the zones of every
    /// mode a plate can print in but Primary, from the plate's origin; a plate
    /// draws the ones of its effective mode, in `imexTheme`'s colours.
    public var imexZones: [ImexZone]
    public var imexTheme: ImexVizTheme
    /// GCodeViewer::resolve_imex_marker_plan() of every mode a plate can print
    /// in whose plan has carriages: the preview's secondary carriage markers.
    public var imexMarkerPlans: [ImexMarkerPlan]
    /// PartPlate::calc_imex_ghosts()' secondary heads of every mode, which the copies of a plate in it are ghosted for.
    public var imexGhostHeads: [ImexGhostHead]
    /// PartPlate::update_exclusion_volume_preview_models() of the printer's
    /// toolhead collision volumes on a plate: every extruder's, but the first's
    /// alone in the Shared mode; none for a printer without them.
    public var exclusionVolumes: [ExclusionVolume]
    /// The colour of every extruder's `ExclusionVolume.ownerBorder`
    /// (preview_colors) with the project's filament map; empty while the
    /// nozzles do not own their volumes.
    public var exclusionColors: [ColorRgba]
    /// PartPlate::belt_open_y(): a belt printer with an infinite Y axis
    /// (belt_printer_infinite_y), whose plates are open along Y for the
    /// containment tests; the drawn plate keeps its shape.
    public var beltOpenY: Bool
    /// Bed3D::render_gravity_arrow(): the way the layers lean on a plate the
    /// printer tilts (build_plate_tilt_up_direction()); nil for a level plate.
    public var gravityUp: Vector3?

    public init(
        printableArea: [Point2],
        printableHeight: Double,
        plateTriangles: [Point2],
        excludeTriangles: [Point2],
        thinGridLines: [Point2],
        boldGridLines: [Point2],
        bedModel: ScenePath?,
        bedTexture: ScenePath?,
        buildVolumeShape: BuildVolumeShape = .rectangle,
        circle: PlateCircle? = nil,
        defaultBed: Bool = false,
        bedTypeLogo: Bool = false,
        bedLogos: [BedLogo] = [],
        imexZones: [ImexZone] = [],
        imexTheme: ImexVizTheme = .standard,
        imexMarkerPlans: [ImexMarkerPlan] = [],
        imexGhostHeads: [ImexGhostHead] = [],
        exclusionVolumes: [ExclusionVolume] = [],
        exclusionColors: [ColorRgba] = [],
        beltOpenY: Bool = false,
        gravityUp: Vector3? = nil
    ) {
        self.printableArea = printableArea
        self.printableHeight = printableHeight
        self.plateTriangles = plateTriangles
        self.excludeTriangles = excludeTriangles
        self.thinGridLines = thinGridLines
        self.boldGridLines = boldGridLines
        self.bedModel = bedModel
        self.bedTexture = bedTexture
        self.buildVolumeShape = buildVolumeShape
        self.circle = circle
        self.defaultBed = defaultBed
        self.bedTypeLogo = bedTypeLogo
        self.bedLogos = bedLogos
        self.imexZones = imexZones
        self.imexTheme = imexTheme
        self.imexMarkerPlans = imexMarkerPlans
        self.imexGhostHeads = imexGhostHeads
        self.exclusionVolumes = exclusionVolumes
        self.exclusionColors = exclusionColors
        self.beltOpenY = beltOpenY
        self.gravityUp = gravityUp
    }
}

/// A picture PartPlate::render_logo() lays on a Bambu Lab printer's current
/// plate: what it shows, the plate type (`bedType`, curr_bed_type's value) a
/// part of a plate type's picture is of, its RGBA PNG, and its rectangle from
/// the plate's origin in millimetres.
public struct BedLogo: Hashable, Sendable {
    public var kind: BedLogoKind
    public var bedType: String
    public var texture: ScenePath
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(kind: BedLogoKind, bedType: String, texture: ScenePath, x: Double, y: Double, width: Double, height: Double) {
        self.kind = kind
        self.bedType = bedType
        self.texture = texture
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// What a `BedLogo` shows.
public enum BedLogoKind: Hashable, Sendable, CaseIterable {
    /// A part of the plate type's picture (PartPlateList::bed_texture_info).
    case bedType

    /// An extruder's own area on a plate of two extruders (extruder_only_area_info), whatever the plate type.
    case extruderArea

    /// The calibration lines (cali_texture_info), which the 3D view alone shows.
    case calibration
}

/// BuildVolume_Type, in its order: the shape of the printable area.
public enum BuildVolumeShape: Hashable, Sendable, CaseIterable { case rectangle, circle, convex, custom }

/// The circle of a circular bed, in millimetres on the first plate.
public struct PlateCircle: Hashable, Sendable {
    public var center: Point2
    public var radius: Double

    public init(center: Point2, radius: Double) {
        self.center = center
        self.radius = radius
    }
}

public struct PlateDescription: Hashable, Sendable {
    public var geometry: PlateGeometry
    /// Colour of the first filament, which OrcaSlicer paints objects with.
    public var filamentColor: ColorRgba
    /// Mesh of the printer's hotend, the preview's tool marker (GCodeViewer::init()); nil when it has none.
    public var hotendModel: ScenePath?

    public init(geometry: PlateGeometry, filamentColor: ColorRgba, hotendModel: ScenePath? = nil) {
        self.geometry = geometry
        self.filamentColor = filamentColor
        self.hotendModel = hotendModel
    }
}

/// The wipe tower of the plate, which OrcaSlicer draws as a volume of its own
/// (GLVolumeCollection::load_wipe_tower_preview): a box striped with the colours
/// of the filaments printed on the plate, standing where wipe_tower_x and
/// wipe_tower_y of the project put it.
public struct WipeTower: Hashable, Sendable {
    /// Whether the plate prints one: the process preset asks for it and several filaments are printed.
    public var shown: Bool
    /// Its front left corner on the plate.
    public var x: Double
    public var y: Double
    public var width: Double
    public var depth: Double
    /// As tall as the tallest object of the plate.
    public var height: Double
    /// wipe_tower_rotation_angle, in degrees.
    public var rotation: Double
    public var brimWidth: Double
    /// The filaments printed on the plate, 1-based: the tower is striped with their colours.
    public var filaments: [Int]
    /// enable_prime_tower of the edited process preset, which the object menu's Flush Options need.
    public var primeTower: Bool
    /// The flush options the edited process preset enables, which an object follows unless it sets them.
    public var flushInto: Set<FlushOption>

    public init(
        shown: Bool = false,
        x: Double = 0.0,
        y: Double = 0.0,
        width: Double = 0.0,
        depth: Double = 0.0,
        height: Double = 0.0,
        rotation: Double = 0.0,
        brimWidth: Double = 0.0,
        filaments: [Int] = [],
        primeTower: Bool = false,
        flushInto: Set<FlushOption> = []
    ) {
        self.shown = shown
        self.x = x
        self.y = y
        self.width = width
        self.depth = depth
        self.height = height
        self.rotation = rotation
        self.brimWidth = brimWidth
        self.filaments = filaments
        self.primeTower = primeTower
        self.flushInto = flushInto
    }
}

/// The object menu's Flush Options (MenuFactory::append_menu_items_flush_options,
/// FREQ_SETTINGS_BUNDLE_FFF["Flush options"]): where the filament flushed at a
/// change goes besides the wipe tower, with the option's key and its menu text.
public enum FlushOption: Hashable, Sendable, CaseIterable {
    case infill
    case objects
    case support

    public var key: String {
        switch self {
        case .infill: "flush_into_infill"
        case .objects: "flush_into_objects"
        case .support: "flush_into_support"
        }
    }

    public var label: String {
        switch self {
        case .infill: "Flush into objects' infill"
        case .objects: "Flush into this object"
        case .support: "Flush into objects' support"
        }
    }
}

extension PlateObject {
    /// Whether the object flushes into `option`: the value it sets itself, or the
    /// process preset's (`process`) when it sets none, as the desktop menu reads it.
    public func flushesInto(_ option: FlushOption, process: Set<FlushOption>) -> Bool {
        settings.values[option.key].map { $0 == "1" || $0.lowercased() == "true" } ?? process.contains(option)
    }
}

/// The flushing volumes of the plate (WipingDialog): how much filament goes into
/// the wipe tower when the print changes from one filament to another. The
/// volumes stand in a matrix per nozzle, one row per filament printed from.
public struct FlushVolumes: Hashable, Sendable {
    public var filaments: Int
    public var nozzles: Int
    /// nozzles * filaments * filaments, row by row: from the row's filament to the column's.
    public var matrix: [Double]
    /// The volumes OrcaSlicer works out from the filament colours, in the same shape.
    public var automatic: [Double]
    /// flush_multiplier, one per nozzle.
    public var multipliers: [Double]
    /// is_flush_config_modified(): the plate's volumes are not the calculated ones.
    public var modified: Bool

    public init(
        filaments: Int = 0,
        nozzles: Int = 1,
        matrix: [Double] = [],
        automatic: [Double] = [],
        multipliers: [Double] = [],
        modified: Bool = false
    ) {
        self.filaments = filaments
        self.nozzles = nozzles
        self.matrix = matrix
        self.automatic = automatic
        self.multipliers = multipliers
        self.modified = modified
    }

    /// The volume flushed from filament `from` into filament `to`, both 0-based, of `nozzle`.
    public func volume(_ nozzle: Int, from: Int, to: Int) -> Double {
        let index = nozzle * filaments * filaments + from * filaments + to
        return matrix.indices.contains(index) ? matrix[index] : 0.0
    }

    /// The same cell of the calculated volumes.
    public func calculated(_ nozzle: Int, from: Int, to: Int) -> Double {
        let index = nozzle * filaments * filaments + from * filaments + to
        return automatic.indices.contains(index) ? automatic[index] : 0.0
    }
}

public enum FlushVolumesOutcome: Hashable, Sendable {
    /// `updated`: for an update of the volumes, the project's matrix or multipliers changed.
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var volumes: FlushVolumes
        public var updated: Bool

        public init(volumes: FlushVolumes, updated: Bool = false) {
            self.volumes = volumes
            self.updated = updated
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What changed about the filaments of the plate, after which OrcaSlicer works
/// its flushing volumes out again (Sidebar::auto_calc_flushing_volumes).
public enum FlushVolumesChange: Hashable, Sendable, CaseIterable {
    /// Sidebar::add_custom_filament(): the filament at the index was added.
    case filamentAdded

    /// Sidebar::delete_filament(): the filament at the index was taken out.
    case filamentRemoved

    /// The colour of the filament at the index changed.
    case colorChanged

    /// The filament at the index prints with another preset.
    case filamentChanged

    /// Another printer was selected.
    case printerChanged

    /// long_retractions_when_cut of the printer or filament_long_retractions_when_cut of a filament changed.
    case longRetractionChanged
}

/// The facets painted on a volume by OrcaSlicer's painting gizmos, of every
/// kind (PaintKind): ModelVolume's mmu_segmentation_facets, supported_facets,
/// seam_facets and fuzzy_skin_facets. The engine writes them to a file, since
/// the painting of a detailed model runs to megabytes that do not fit a call
/// between the app and the engine's process; the app keeps the file as the
/// engine hands it over and sends it back for painting and for slicing.
/// Paintings the app kept before hold the facets themselves.
public struct PaintedFacets: Hashable, Sendable {
    public var value: String

    public init(_ value: String = "") {
        self.value = value
    }

    public var isEmpty: Bool { value.isEmpty }

    /// The file the facets are written to; nil for none, or for facets kept inline.
    public var file: ScenePath? { value.hasPrefix("/") ? ScenePath(value) : nil }
}

/// PainterGizmoType: what a painting tool paints on a volume, each kind into facets of its own.
public enum PaintKind: Hashable, Sendable, CaseIterable {
    /// GLGizmoFdmSupports: where supports are enforced or blocked.
    case supports

    /// GLGizmoSeam: where the seam is enforced or blocked.
    case seam

    /// GLGizmoMmuSegmentation: the filaments of the plate.
    case color

    /// GLGizmoFuzzySkin: where the walls get fuzzy skin.
    case fuzzySkin

    /// GLGizmoTextureDisplacement: where a texture layer displaces the surface (`PaintPlacement.textureSlot`'s mask).
    case textureDisplacement
}

/// The tools the painting gizmos paint with (GLGizmoPainterBase's ToolType and CursorType).
public enum PaintTool: Hashable, Sendable, CaseIterable {
    /// A round brush that follows the finger and paints within a sphere around it.
    case brush

    /// Smart fill: the facets that lie flat enough against the touched one.
    case fill

    /// Bucket fill: the whole surface up to its sharp edges.
    case bucket

    /// A round brush that paints what the camera sees under it, through the model.
    case circle

    /// The gap fill, which paints no strokes: the small patches of the painting merge into the state around them.
    case gapFill

    /// Triangles: the one triangle of the painting under the finger.
    case triangle

    /// Height range: every facet from the height the finger meets the model at up the cursor's height.
    case heightRange
}

/// EnforcerBlockerType: the states a stroke paints; a filament's number paints colour.
public enum PaintState {
    /// Takes the paint off again.
    public static let none = 0

    /// Supports or the seam are enforced there; fuzzy skin is added.
    public static let enforcer = 1

    /// Supports or the seam are blocked there.
    public static let blocker = 2
}

/// One touch of a finger on the model being painted.
public struct PaintStroke: Hashable, Sendable {
    /// The finger's ray in world coordinates, as the 3D view casts it.
    public var origin: Vector3
    public var direction: Vector3
    /// The state to paint (`PaintState`); for colour, the filament, 1-based.
    public var state: Int
    /// The rays of the finger's path on the screen from here back to where its
    /// last touch was, that one last (get_projected_mouse_positions()), which
    /// the stroke paints along once the last touch met the model.
    public var path: [PaintRay]
    /// The brush's radius in millimetres.
    public var radius: Double
    public var tool: PaintTool
    /// The height range's height in millimetres (m_cursor_height).
    public var cursorHeight: Double
    /// The angle the fills keep to (m_smart_fill_angle), in degrees.
    public var angle: Double
    /// "On highlighted overhangs only": the facets overhanging more than this
    /// angle are the only ones painted, in degrees; 0 paints anywhere.
    public var overhangAngle: Double
    /// The first touch of a stroke, before which the tool keeps what its Undo returns to.
    public var startsStroke: Bool
    /// The tool's "Section view": the finger meets and paints the model on its near side alone; nil clips nothing.
    public var clipping: ClippingPlane?
    /// MeshRaycaster::unproject_on_mesh()'s sinking_limit: the model under the plate is passed by, but in the assembly view.
    public var sinkingLimit: Bool

    public init(
        origin: Vector3,
        direction: Vector3,
        state: Int,
        path: [PaintRay] = [],
        radius: Double = 2.0,
        tool: PaintTool = .brush,
        cursorHeight: Double = 0.2,
        angle: Double = 30.0,
        overhangAngle: Double = 0.0,
        startsStroke: Bool = false,
        clipping: ClippingPlane? = nil,
        sinkingLimit: Bool = true
    ) {
        self.origin = origin
        self.direction = direction
        self.state = state
        self.path = path
        self.radius = radius
        self.tool = tool
        self.cursorHeight = cursorHeight
        self.angle = angle
        self.overhangAngle = overhangAngle
        self.startsStroke = startsStroke
        self.clipping = clipping
        self.sinkingLimit = sinkingLimit
    }
}

/// A ray of the finger in world coordinates, as the 3D view casts it.
public struct PaintRay: Hashable, Sendable {
    public var origin: Vector3
    public var direction: Vector3

    public init(origin: Vector3, direction: Vector3) {
        self.origin = origin
        self.direction = direction
    }
}

extension PaintStroke {
    /// The rays of `PaintStroke.path` as the engine takes them: an origin and a direction, six numbers each.
    public func pathValues() -> [Double] {
        path.flatMap { [$0.origin.x, $0.origin.y, $0.origin.z, $0.direction.x, $0.direction.y, $0.direction.z] }
    }
}

/// The rays of `values`, six numbers each.
public func paintRaysOf(_ values: [Double]) -> [PaintRay] {
    (0..<values.count / 6).map { ray in
        let at = ray * 6
        return PaintRay(
            origin: Vector3(x: values[at], y: values[at + 1], z: values[at + 2]),
            direction: Vector3(x: values[at + 3], y: values[at + 4], z: values[at + 5])
        )
    }
}

/// ClippingPlane: its unit `normal` and `offset` in world coordinates; a point
/// p with normal · p > offset is clipped (ClippingPlane::is_point_clipped()).
public struct ClippingPlane: Hashable, Sendable {
    public var normal: Vector3
    public var offset: Double

    public init(normal: Vector3, offset: Double) {
        self.normal = normal
        self.offset = offset
    }
}

extension Optional where Wrapped == ClippingPlane {
    /// The normal and the offset, as the engine takes them; ClippingPlane::ClipsNothing() for none.
    public func values() -> [Double] {
        self.map { [$0.normal.x, $0.normal.y, $0.normal.z, $0.offset] } ?? [0.0, 0.0, 1.0, Double.greatestFiniteMagnitude]
    }
}

/// The plane of `values`; nil for ClippingPlane::ClipsNothing().
public func clippingPlaneOf(_ values: [Double]) -> ClippingPlane? {
    values.count == 4 && values[3] != Double.greatestFiniteMagnitude
        ? ClippingPlane(normal: Vector3(x: values[0], y: values[1], z: values[2]), offset: values[3])
        : nil
}

/// The copy a painting tool paints and where it stands (GLGizmoPainterBase's
/// trafo matrices): the selected `instance` in the 3D view, or in the assembly
/// view at its assemble transformation, spread by the `explosionRatio`.
public struct PaintPlacement: Hashable, Sendable {
    public var instance: Int
    public var assemblyView: Bool
    public var explosionRatio: Double
    /// The texture layer whose mask PaintKind.textureDisplacement paints (TextureLayerSettings.slot).
    public var textureSlot: Int

    public init(instance: Int = 0, assemblyView: Bool = false, explosionRatio: Double = 1.0, textureSlot: Int = 0) {
        self.instance = instance
        self.assemblyView = assemblyView
        self.explosionRatio = explosionRatio
        self.textureSlot = textureSlot
    }
}

/// What the painting tool shows after a stroke.
public struct PaintedSurface: Hashable, Sendable {
    /// Whether the stroke met the model at all.
    public var hit: Bool
    /// The states the model is painted with (`PaintState`; for colour, the filaments); none while nothing is.
    public var states: [Int]
    /// The mesh of the triangles painted with each of them, in the same order.
    public var meshes: [ScenePath]
    /// The volume each mesh lies on, in the same order (`PaintedMesh.volume`).
    public var volumes: [Int]
    /// The painted facets of the object's own mesh and of each part, reported when the tool closes.
    public var facets: PaintedFacets
    public var partFacets: [PaintedFacets]
    /// Whether the tool can undo or redo a stroke (the gizmo's own undo/redo stack).
    public var canUndo: Bool
    public var canRedo: Bool

    public init(
        hit: Bool = false,
        states: [Int] = [],
        meshes: [ScenePath] = [],
        volumes: [Int] = [],
        facets: PaintedFacets = PaintedFacets(),
        partFacets: [PaintedFacets] = [],
        canUndo: Bool = false,
        canRedo: Bool = false
    ) {
        self.hit = hit
        self.states = states
        self.meshes = meshes
        self.volumes = volumes
        self.facets = facets
        self.partFacets = partFacets
        self.canUndo = canUndo
        self.canRedo = canRedo
    }
}

public enum PaintingOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var surface: PaintedSurface

        public init(surface: PaintedSurface) {
            self.surface = surface
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum WipeTowerOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var tower: WipeTower

        public init(tower: WipeTower) {
            self.tower = tower
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// GUI::ensure_belt_purge_tower(): what keeping the auto-generated belt purge
/// prisms in sync changed. The prisms at `removed` (indices of the plate's
/// objects, highest first) leave the plate and the `added` ones join the end of
/// its list after them; `signatures` are the inputs each plate's prism was made
/// from (BeltPurgeSignature), which the next call takes.
public enum BeltPurgeTowerOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var removed: [Int]
        public var added: [LoadedObject]
        public var signatures: [Int64]

        public init(removed: [Int], added: [LoadedObject], signatures: [Int64]) {
            self.removed = removed
            self.added = added
            self.signatures = signatures
        }

        /// The model was mutated (ensure_belt_purge_tower()'s true).
        public var changed: Bool { !removed.isEmpty || !added.isEmpty }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

extension ModelSettings {
    /// belt_purge_tower_object: the object is the auto-generated belt purge prism.
    public var beltPurgeTowerObject: Bool { values["belt_purge_tower_object"] == "1" }
}

public enum PlateDescriptionOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var description: PlateDescription

        public init(description: PlateDescription) {
            self.description = description
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A message of Print::validate() (StringObjectException), in the app's
/// language: the object of the plate it is about, by its index among the
/// objects validated (-1 for none), the copy of it (-1 for the object as a
/// whole), and `option`, the setting to look at (opt_key; empty for none).

/// What a warning of the plate's filaments is about: EWarning::MixUsePLAAndPETG,
/// MixtureFilamentIncompatible, NozzleFilamentIncompatible and FlushingVolumeZero.
public enum PlateNoticeKind: Hashable, Sendable, CaseIterable { case mixPlaPetg, mixtureIncompatible, nozzleIncompatible, flushingVolumeZero }

/// A warning of the plate's filaments with OrcaSlicer's text, translated.
public struct PlateNotice: Hashable, Sendable {
    public var kind: PlateNoticeKind
    public var text: String

    public init(kind: PlateNoticeKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

public struct PlateValidationMessage: Hashable, Sendable {
    public var text: String
    public var objectIndex: Int
    public var instanceIndex: Int
    public var option: String

    public init(text: String, objectIndex: Int = -1, instanceIndex: Int = -1, option: String = "") {
        self.text = text
        self.objectIndex = objectIndex
        self.instanceIndex = instanceIndex
        self.option = option
    }
}

/// Plater::priv::update_background_process(): the current plate applied to its
/// print and validated. The `error` blocks slicing, and `warnings` do not
/// (process_validation_warnings()); while there is an error the
/// plate shows the sequential printing's clearances
/// (GLCanvas3D::SequentialPrintClearance): the copies' `clearance` outlines,
/// their union as triangles (`clearanceFill`, on the plate), and the outlines
/// at the height a copy printed before the last may reach, as triangles
/// (`heightLimitFill`). `sequence` numbers every copy of the plate in its print
/// order, object by object, -1 for one not printed, while the plate prints by
/// object or in the object list's order; empty otherwise. `printObjects` are
/// the objects the print holds, which the preview draws as its shells.
public struct PlateValidation: Hashable, Sendable {
    public var error: PlateValidationMessage?
    public var warnings: [PlateValidationMessage]
    /// GLCanvas3D::reload_scene()'s warnings of the plate's filaments, which the 3D editor shows.
    public var notices: [PlateNotice]
    public var clearance: [[Point2]]
    public var clearanceFill: [Point2]
    public var heightLimitFill: [Vector3]
    public var sequence: [Int]
    public var printObjects: [PrintedObject]
    /// GLCanvas3D::update_sequential_clearance()'s outlines while the plate
    /// prints by object, one for every copy validated, object by object; empty
    /// while it prints by layer.
    public var copyClearances: [CopyClearance]
    /// PartPlate::has_imex_multimaterial_conflict(): the plate prints in a
    /// parallel IDEX/IQEX mode with filaments the slicer refuses there, which
    /// the warning badge on its mode icon shows.
    public var imexConflict: Bool
    /// PartPlate::max_broad_phase_intersecting_object_height() of every plate,
    /// by its index: the top of the tallest printable copy whose outline meets
    /// a footprint of the bed's excluded regions, up to which the prisms of its
    /// collision volumes rise (0 for none).
    public var exclusionHeights: [Double]
    /// The parts of the copies inside an excluded region that applies to them
    /// (PartPlate::m_exclusion_volume_intersection_triangles of every plate),
    /// as triangles in the scene's coordinates, which the 3D view draws red.
    public var exclusionIntersections: [Vector3]
    /// GLVolumeCollection::check_outside_state() on a printer with one
    /// extruder: the copies of the current plate a collision volume turns
    /// Colliding, as a copy across the plate's boundary is.
    public var exclusionColliding: [CopyIndex]
    /// `PlateGeometry.exclusionColors` with the current plate's own filament map.
    public var exclusionColors: [ColorRgba]

    public init(
        error: PlateValidationMessage? = nil,
        warnings: [PlateValidationMessage] = [],
        notices: [PlateNotice] = [],
        clearance: [[Point2]] = [],
        clearanceFill: [Point2] = [],
        heightLimitFill: [Vector3] = [],
        sequence: [Int] = [],
        printObjects: [PrintedObject] = [],
        copyClearances: [CopyClearance] = [],
        imexConflict: Bool = false,
        exclusionHeights: [Double] = [],
        exclusionIntersections: [Vector3] = [],
        exclusionColliding: [CopyIndex] = [],
        exclusionColors: [ColorRgba] = []
    ) {
        self.error = error
        self.warnings = warnings
        self.notices = notices
        self.clearance = clearance
        self.clearanceFill = clearanceFill
        self.heightLimitFill = heightLimitFill
        self.sequence = sequence
        self.printObjects = printObjects
        self.copyClearances = copyClearances
        self.imexConflict = imexConflict
        self.exclusionHeights = exclusionHeights
        self.exclusionIntersections = exclusionIntersections
        self.exclusionColliding = exclusionColliding
        self.exclusionColors = exclusionColors
    }
}

/// An object the print holds (PrintObject), by its index among the objects
/// validated, and the height it stands at above the plate
/// (SlicingParameters::object_print_z_min), which a raft raises.
public struct PrintedObject: Hashable, Sendable {
    public var objectIndex: Int
    public var printZMin: Double

    public init(objectIndex: Int, printZMin: Double) {
        self.objectIndex = objectIndex
        self.printZMin = printZMin
    }
}

/// A copy's clearance as a drag of the plate's copies shows it while the plate
/// prints by object: its object's hull at the first copy grown by half the
/// extruder's clearance radius and the skirt (m_hull_2d_cache), turned as the
/// copy is turned against that first copy, about the copy's offset
/// (`outline`); and the copy's top (`top`, get_instance_max_z()).
public struct CopyClearance: Hashable, Sendable {
    public var outline: [Point2]
    public var top: Double

    public init(outline: [Point2], top: Double) {
        self.outline = outline
        self.top = top
    }
}
