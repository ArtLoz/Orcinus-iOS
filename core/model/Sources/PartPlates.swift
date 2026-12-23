// Port of :core:model PartPlates.kt of the Android version.

import Foundation

/// A plate of the project besides the objects that stand on it (PartPlate): its
/// own settings (PartPlate::config, with the project's wipe_tower_x and
/// wipe_tower_y at its index), the codes on its layers (Model::plates_custom_gcodes
/// at its index) and the G-code it was last sliced into (its Print and
/// GCodeResult), which applies while nothing it was sliced from changed ([basis]).
public struct PartPlate: Hashable, Sendable {
    /// PartPlate::m_name; empty for a plate the user did not name.
    public var name: String
    /// PartPlate::m_locked: arranging and orienting every plate leave its objects alone.
    public var locked: Bool
    public var settings: ModelSettings
    public var layerGcodes: [LayerGcode]
    public var result: PlateSliceResult?
    /// What [result] was sliced from, which Print::apply() finds unchanged when the plate is selected again.
    public var basis: SliceBasis?
    /// The calibration the plate's print carries (Print::set_calib_params):
    /// the Calibration menu sets it, and a file loaded onto the plate clears it
    /// (Plater::priv::load_files).
    public var calibration: CalibrationParams?

    public init(
        name: String = "",
        locked: Bool = false,
        settings: ModelSettings = ModelSettings(),
        layerGcodes: [LayerGcode] = [],
        result: PlateSliceResult? = nil,
        basis: SliceBasis? = nil,
        calibration: CalibrationParams? = nil
    ) {
        self.name = name
        self.locked = locked
        self.settings = settings
        self.layerGcodes = layerGcodes
        self.result = result
        self.basis = basis
        self.calibration = calibration
    }
}

/// What the G-code of a plate is sliced from besides the plate itself: the
/// objects as the engine loads them (whatever plate judged their fit), the
/// presets and their values, the filaments' colours, which the G-code export
/// writes (Print's steps_gcode), the project's flushing volumes, which the
/// wipe tower takes, and the nozzles of the sidebar's extruder cards
/// (nozzle_volume_type, extruder_ams_count), which the filament grouping reads.
public struct SliceBasis: Hashable, Sendable {
    public var objects: [PlacedModel]
    public var profiles: SlicingProfileSelection?
    public var presetValues: [[String]?]
    public var filamentColors: [String]
    public var flushVolumes: [String?]
    public var extruderCards: [ExtruderCard]

    public init(
        objects: [PlacedModel],
        profiles: SlicingProfileSelection?,
        presetValues: [[String]?],
        filamentColors: [String] = [],
        flushVolumes: [String?] = [],
        extruderCards: [ExtruderCard] = []
    ) {
        self.objects = objects
        self.profiles = profiles
        self.presetValues = presetValues
        self.filamentColors = filamentColors
        self.flushVolumes = flushVolumes
        self.extruderCards = extruderCards
    }
}

/// The current plate and the number of plates, as the engine was told them (PlateInspector.selectPlate).
public struct EnginePlate: Hashable, Sendable {
    public var index: Int
    public var count: Int

    public init(index: Int = 0, count: Int = 1) {
        self.index = index
        self.count = count
    }
}

/// PartPlateList's layout of the plates for a printer's printable area: every
/// plate is as wide and deep as the area in whole millimetres (reset_size), with
/// a fifth of that between plates (LOGICAL_PART_PLATE_GAP). The first plate
/// stands at the origin, the next ones to its right, row after row towards the
/// front, in rows of [columns] plates (compute_colum_count). A belt printer
/// with an infinite Y axis opens its plates along Y for the containment tests
/// ([openY], PartPlate::belt_open_y()).
public final class PlateGrid: @unchecked Sendable {
    private let openY: Bool
    private let minX: Double
    private let minY: Double
    private let maxX: Double
    private let maxY: Double

    /// m_plate_width and m_plate_depth.
    public let width: Int
    public let depth: Int

    /// plate_stride_x() and plate_stride_y().
    public let strideX: Double
    public let strideY: Double

    public init(printableArea: [Point2], openY: Bool = false) {
        self.openY = openY
        minX = printableArea.map { $0.x }.min() ?? 0.0
        minY = printableArea.map { $0.y }.min() ?? 0.0
        maxX = printableArea.map { $0.x }.max() ?? 0.0
        maxY = printableArea.map { $0.y }.max() ?? 0.0
        width = Int(maxX - minX)
        depth = Int(maxY - minY)
        strideX = Double(width) * (1.0 + Self.logicalPartPlateGap)
        strideY = Double(depth) * (1.0 + Self.logicalPartPlateGap)
    }

    /// compute_shape_position(): where the plate at [index] stands while the plates stand in [columns].
    public func origin(_ index: Int, _ columns: Int) -> Point2 {
        Point2(x: Double(index % columns) * strideX, y: Double(-(index / columns)) * strideY)
    }

    /// The origin of the plate at [index] of [count] plates.
    public func originOf(_ index: Int, _ count: Int) -> Point2 { origin(index, Self.columns(count)) }

    /// PartPlate::get_center_origin() of the plate at [index] of [count] plates: the centre of its printable area.
    public func centerOf(_ index: Int, _ count: Int) -> Point2 {
        let origin = originOf(index, count)
        return Point2(x: origin.x + (minX + maxX) / 2, y: origin.y + (minY + maxY) / 2)
    }

    /// compute_origin_for_unprintable(): where the objects of no plate go with [count] plates.
    public func unprintableOrigin(_ count: Int) -> Point2 {
        let columns = Self.columns(count)
        let max = columns * columns
        return count == max ? origin(max + columns - 1, columns + 1) : origin(count, columns)
    }

    /// PartPlate::get_build_volume() of the plate at [origin]: its printable
    /// area up to [height], grown by BuildVolume::SceneEpsilon, as min and max corners.
    public func box(_ origin: Point2, _ height: Double) -> (Vector3, Vector3) {
        (
            Vector3(x: minX + origin.x - Self.sceneEpsilon, y: minY + origin.y - Self.sceneEpsilon, z: -Self.sceneEpsilon),
            Vector3(x: maxX + origin.x + Self.sceneEpsilon, y: maxY + origin.y + Self.sceneEpsilon, z: height + Self.sceneEpsilon)
        )
    }

    /// Whether the copy [inspection] describes crosses the plate at [origin] (PartPlate::intersect_instance).
    public func intersects(_ inspection: ModelInspection, _ origin: Point2, _ height: Double) -> Bool {
        let (min, max) = box(origin, height)
        let center = inspection.boxCenter
        let half = inspection.dimensions
        // BoundingBox3Base::intersects()
        return min.x < center.x + half.widthMillimeters / 2 && max.x > center.x - half.widthMillimeters / 2 &&
            min.y < center.y + half.depthMillimeters / 2 && max.y > center.y - half.depthMillimeters / 2 &&
            min.z < center.z + half.heightMillimeters / 2 && max.z > center.z - half.heightMillimeters / 2
    }

    /// Whether the copy lies inside the plate at [origin] whole
    /// (PartPlate::check_outside()): of a copy sinking below the plate only the
    /// part above it counts, as ModelInstance::calc_print_volume_state() takes
    /// it against the rectangular plate. A plate open along Y (open_belt_y())
    /// takes any Y but in the build volume's own test of a sinking copy.
    public func contains(_ inspection: ModelInspection, _ origin: Point2, _ height: Double) -> Bool {
        let (volumeMin, max) = box(origin, height)
        let (plateMin, plateMax) = openY
            ? (Vector3(x: volumeMin.x, y: -Self.openY, z: volumeMin.z), Vector3(x: max.x, y: Self.openY, z: max.z))
            : (volumeMin, max)
        let center = inspection.boxCenter
        let half = inspection.dimensions
        let min = Vector3(x: center.x - half.widthMillimeters / 2, y: center.y - half.depthMillimeters / 2, z: center.z - half.heightMillimeters / 2)
        let top = Vector3(x: center.x + half.widthMillimeters / 2, y: center.y + half.depthMillimeters / 2, z: center.z + half.heightMillimeters / 2)
        // Not considering outside if sinking.
        let bottom = top.z > plateMin.z ? plateMin.z + min.z : plateMin.z
        if min.z < -Self.sinkingZThreshold {
            let crosses = plateMin.x < top.x && plateMax.x > min.x && plateMin.y < top.y && plateMax.y > min.y && bottom < top.z && plateMax.z > min.z
            // BuildVolume::object_state() without the plate's bottom.
            let insideVolume = min.x >= volumeMin.x && top.x <= max.x && min.y >= volumeMin.y && top.y <= max.y
            return crosses && insideVolume && top.z <= max.z
        }
        let insideXy = min.x >= plateMin.x && top.x <= plateMax.x && min.y >= plateMin.y && top.y <= plateMax.y
        return insideXy && min.z >= bottom && top.z <= plateMax.z
    }

    /// PartPlateList::MAX_PLATES_COUNT
    public static let maxPlates = 36

    private static let logicalPartPlateGap = 1.0 / 5.0
    private static let sceneEpsilon = 1e-4

    /// open_belt_y(): how far an open plate reaches along Y either way.
    private static let openY = 1e5

    /// SINKING_Z_THRESHOLD of libslic3r, as a distance below the plate.
    private static let sinkingZThreshold = 0.001

    /// compute_colum_count(): as close to a square as the plates fill.
    public static func columns(_ count: Int) -> Int {
        let value = sqrt(Float(count))
        // kotlin.math.round() rounds half to even.
        let rounded = value.rounded(.toNearestOrEven)
        return value > rounded ? Int(rounded) + 1 : Int(rounded)
    }
}

extension PlateState {
    /// The layout of the plates for the printer the plate was described for; null until then.
    public var plateGrid: PlateGrid? { plate.map { PlateGrid(printableArea: $0.geometry.printableArea, openY: $0.geometry.beltOpenY) } }

    /// Where every plate stands, in their order; the first alone at the origin until the plate is described.
    public func plateOrigins() -> [Point2] {
        guard let grid = plateGrid else { return Array(repeating: Point2(x: 0.0, y: 0.0), count: plates.count) }
        return plates.indices.map { grid.originOf($0, plates.count) }
    }

    /// Where the current plate stands.
    public var plateOrigin: Point2 {
        let origins = plateOrigins()
        return origins.indices.contains(currentPlate) ? origins[currentPlate] : Point2(x: 0.0, y: 0.0)
    }

    /// The plates arranging and orienting leave alone, by index.
    public func lockedPlates() -> Set<Int> { Set(plates.indices.filter { plates[$0].locked }) }

    /// The plates with the current one as the plate holds it now: [PlateState]
    /// keeps the current plate's settings, layer codes and G-code in its own fields.
    public func partPlates() -> [PartPlate] {
        plates.enumerated().map { (index, plate) -> PartPlate in
            guard index == currentPlate else { return plate }
            var current = plate
            current.settings = plateSettings
            current.layerGcodes = layerGcodes
            current.result = result
            return current
        }
    }

    /// PartPlateList::is_all_slice_results_ready_for_print(): every plate a
    /// printable copy stands on is sliced, and some plate is; a plate whose copies
    /// are all unprintable needs no G-code.
    public func allSliceResultsReady() -> Bool {
        let plates = partPlates()
        let copies = self.copies()
        var ready = false
        for index in plates.indices {
            let onPlate = copies.filter { plateOf($0) == index }
            // is_slice_result_ready_for_print(): a G-code the plate may print.
            let printable = plates[index].result?.printReady == true
            if onPlate.contains(where: { $0.printable }) && !printable { return false }
            if printable { ready = true }
        }
        return ready
    }

    /// PartPlateList::get_nonempty_plate_list(): the plates a copy stands on, by index.
    public func nonemptyPlates() -> [Int] { plates.indices.filter { index in copies().contains { plateOf($0) == index } } }

    /// PartPlateList::find_instance_belongs() and notify_instance_update(): the
    /// plate a copy stands on, the first it crosses; null for one on none.
    public func plateOf(_ instance: PlateInstance) -> Int? {
        guard let grid = plateGrid else { return 0 }
        guard let height = plate?.geometry.printableHeight else { return 0 }
        return plateOrigins().firstIndex { grid.intersects(instance.inspection, $0, height) }
    }

    /// PartPlate::contain_instance_totally() of the object's first copy: the plate
    /// the object list shows the object under, the one its first copy stands on
    /// whole; null for "Outside".
    public func listPlateOf(_ plateObject: PlateObject) -> Int? {
        guard let first = plateObject.instances.first else { return nil }
        guard let plate = plateOf(first) else { return nil }
        guard let grid = plateGrid else { return plate }
        guard let height = self.plate?.geometry.printableHeight else { return plate }
        return grid.contains(first.inspection, plateOrigins()[plate], height) ? plate : nil
    }
}

/// What PlateSettingsDialog chooses for a plate (PartPlate::config): its bed
/// type (curr_bed_type), print sequence ("by layer", "by object") and spiral
/// vase mode, each null for "Same as Global", and the filament sequence of the
/// first layer and of the layer ranges after it, null for "Auto".
public struct PlateSettingsChoice: Hashable, Sendable {
    public var bedType: String?
    public var printSequence: String?
    public var spiralMode: Bool?
    public var firstLayerSequence: [Int]?
    public var otherLayersSequence: [LayerSequence]?

    public init(
        bedType: String? = nil,
        printSequence: String? = nil,
        spiralMode: Bool? = nil,
        firstLayerSequence: [Int]? = nil,
        otherLayersSequence: [LayerSequence]? = nil
    ) {
        self.bedType = bedType
        self.printSequence = printSequence
        self.spiralMode = spiralMode
        self.firstLayerSequence = firstLayerSequence
        self.otherLayersSequence = otherLayersSequence
    }
}

/// A range of layers with the order its filaments print in (LayerPrintSequence):
/// from layer [begin] to [end], both counted from 1, [END_LAYER] for the last one.
public struct LayerSequence: Hashable, Sendable {
    public var begin: Int
    public var end: Int
    public var filaments: [Int]

    public init(begin: Int, end: Int, filaments: [Int]) {
        self.begin = begin
        self.end = end
        self.filaments = filaments
    }

    /// PlateSettingsDialog's MIN_LAYER_VALUE: the ranges start from the second layer.
    public static let firstLayer = 2

    /// MAX_LAYER_VALUE: "End".
    public static let endLayer = Int(Int32.max) - 1
}

extension ModelSettings {
    /// The dialog's choices as the plate's settings hold them (PartPlate's getters).
    public func plateSettingsChoice() -> PlateSettingsChoice {
        func ints(_ key: String) -> [Int]? {
            values[key]?.components(separatedBy: ",").compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let others = ints(otherLayersSequence).flatMap { flat -> [LayerSequence]? in
            // get_other_layers_print_sequence(): the ranges share the flat list evenly.
            guard let ranges = values[otherLayersSequenceNums].flatMap({ Int($0) }), ranges > 0 else { return nil }
            let size = flat.count / ranges
            if size < 2 { return nil }
            return stride(from: 0, to: flat.count, by: size)
                .map { Array(flat[$0..<min($0 + size, flat.count)]) }
                .prefix(ranges)
                .map { LayerSequence(begin: $0[0], end: $0[1], filaments: Array($0.dropFirst(2))) }
        }
        return PlateSettingsChoice(
            bedType: values[bedType],
            printSequence: values[printSequence],
            spiralMode: values[spiralMode].map { $0 == "1" || $0 == "true" },
            firstLayerSequence: ints(firstLayerSequence),
            otherLayersSequence: others
        )
    }

    /// The settings with the dialog's [choice]: set_bed_type(), set_print_seq(),
    /// set_first_layer_print_sequence() and set_other_layers_print_sequence()
    /// write a value or erase the key for "Same as Global" and "Auto".
    public func withPlateSettingsChoice(_ choice: PlateSettingsChoice) -> ModelSettings {
        var updated = values
        func put(_ key: String, _ value: String?) {
            if let value { updated[key] = value } else { updated.removeValue(forKey: key) }
        }
        put(bedType, choice.bedType)
        put(printSequence, choice.printSequence)
        put(spiralMode, choice.spiralMode.map { $0 ? "1" : "0" })
        put(firstLayerSequence, choice.firstLayerSequence.flatMap { $0.isEmpty || $0 == [0] ? nil : $0 }?.map { String($0) }.joined(separator: ","))
        let others = choice.otherLayersSequence.flatMap { $0.isEmpty ? nil : $0 }
        put(otherLayersSequence, others?.flatMap { [$0.begin, $0.end] + $0.filaments }.map { String($0) }.joined(separator: ","))
        put(otherLayersSequenceNums, others.map { String($0.count) })
        return ModelSettings(updated)
    }

    /// PartPlate::update_first_layer_print_sequence_when_delete_filament(): the
    /// plate's filament orders without [filament] (from 1), every filament after it
    /// one lower; a first layer on "Auto" stays so.
    public func withFilamentDeletedFromSequences(_ filament: Int) -> ModelSettings {
        func without(_ order: [Int]) -> [Int] { order.filter { $0 != filament }.map { $0 > filament ? $0 - 1 : $0 } }
        return withSequences(filament: { without($0) }, otherLayers: { without($0) })
    }

    /// PartPlate::update_first_layer_print_sequence() of [count] filaments: an
    /// order longer than that loses the filaments beyond it, and a shorter one
    /// gets the filaments after its length, as Orca appends them.
    public func withSequencesForFilamentCount(_ count: Int) -> ModelSettings {
        func appended(_ order: [Int]) -> [Int] { order + Array(stride(from: order.count + 1, through: count, by: 1)) }
        return withSequences(
            filament: { order in
                if order.count > count { return order.filter { $0 <= count } }
                if order.count < count { return appended(order) }
                return order
            },
            // The ranges check both, one after the other.
            otherLayers: { order in
                let kept = order.count > count ? order.filter { $0 <= count } : order
                return kept.count < count ? appended(kept) : kept
            }
        )
    }

    /// The first layer's order through [filament] unless it is "Auto" (empty or
    /// 0), and every range's order through [otherLayers]; the other settings stay.
    private func withSequences(filament: ([Int]) -> [Int], otherLayers: ([Int]) -> [Int]) -> ModelSettings {
        let choice = plateSettingsChoice()
        var updated = values
        if let order = choice.firstLayerSequence, !(order.isEmpty || order.first == 0) {
            updated[firstLayerSequence] = filament(order).map { String($0) }.joined(separator: ",")
        }
        if let ranges = choice.otherLayersSequence, !ranges.isEmpty {
            updated[otherLayersSequence] = ranges.flatMap { [$0.begin, $0.end] + otherLayers($0.filaments) }.map { String($0) }.joined(separator: ",")
        }
        return updated == values ? self : ModelSettings(updated)
    }
}

private let bedType = "curr_bed_type"
private let printSequence = "print_sequence"
private let spiralMode = "spiral_mode"
private let firstLayerSequence = "first_layer_print_sequence"
private let otherLayersSequence = "other_layers_print_sequence"
private let otherLayersSequenceNums = "other_layers_print_sequence_nums"
