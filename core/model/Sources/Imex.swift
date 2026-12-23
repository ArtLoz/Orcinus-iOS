// Port of :core:model Imex.kt of the Android version.

/// IDEX/IQEX (IMEX) parallel printing of the plates, as OrcaSlicer's PartPlate
/// keeps it: a plate prints in one of the modes the printer's table names
/// (imex_mode_names), "primary" (`primary`) for one carriage alone, and while
/// it prints in another, the bed is divided into zones the other tools copy or
/// mirror the primary tool's into.
public enum Imex {
    /// kImexPrimaryMode of IMEXHelpers.hpp: the reserved, always present Primary mode.
    public static let primary = "primary"

    /// The plate's own mode in its settings (PartPlate::m_config), which round-trips through the 3MF.
    public static let parallelMode = "imex_parallel_mode"

    /// The plate's head to filament overrides in its settings (PartPlate::m_config):
    /// "phys:slot,..." of the physical heads (from 0) and the filament slots (from 1).
    public static let headFilamentMap = "imex_head_filament_map"
}

/// ImexModeKind of IMEXHelpers.hpp: what a mode does, as the plate's mode icon
/// shows it (plate_imex_normal_mode, plate_imex_copy_mode, ...).
public enum ImexModeKind: Hashable, Sendable, CaseIterable {
    case primary
    case copy
    case mirror
    case custom
}

/// A mode a plate can be set to (imex_plate_mode_choices()), and its icon.
public struct ImexModeChoice: Hashable, Sendable {
    public var name: String
    public var kind: ImexModeKind

    public init(name: String, kind: ImexModeKind) {
        self.name = name
        self.kind = kind
    }
}

/// ImexZoneKind of orca_engine_adapter.hpp: what a zone of PartPlate::render_imex_zones() is.
public enum ImexZoneKind: Hashable, Sendable, CaseIterable {
    /// A Copy tool's zone.
    case copy

    /// A Mirror tool's zone.
    case mirror

    /// A carriage collision strip inside the primary zone.
    case collision

    /// The advisory band of imex_carriage_margin inside a strip.
    case margin
}

/// ImexVizTheme of PrintConfig.hpp: the colours render_imex_zones() draws the zones in (imex_viz_theme).
public enum ImexVizTheme: Hashable, Sendable, CaseIterable {
    case standard
    case deuteranopia
    case tritanopia
    case highContrast
}

/// A zone a plate in `mode` shows (PartPlate::calc_imex_zones()): its kind and
/// its triangles on the plate, from the plate's origin.
public struct ImexZone: Hashable, Sendable {
    public var mode: String
    public var kind: ImexZoneKind
    public var triangles: [Point2]

    public init(mode: String, kind: ImexZoneKind, triangles: [Point2]) {
        self.mode = mode
        self.kind = kind
        self.triangles = triangles
    }
}

extension ModelSettings {
    /// PartPlate::get_imex_mode(): the plate's own mode, Primary when it sets none.
    public func imexMode() -> String { (values[Imex.parallelMode] ?? "").ifEmpty(Imex.primary) }

    /// PartPlate::set_imex_mode(): Primary erases the key, which lets the process
    /// preset's mode reach the slicer; another mode is written.
    public func withImexMode(_ mode: String) -> ModelSettings {
        var changed = values
        if mode.isEmpty || mode == Imex.primary { changed.removeValue(forKey: Imex.parallelMode) } else { changed[Imex.parallelMode] = mode }
        return ModelSettings(changed)
    }

    /// PartPlate::get_effective_imex_mode(): the plate's own mode takes priority
    /// over the process preset's (`processMode`), which a plate on Primary prints in.
    public func effectiveImexMode(_ processMode: String) -> String {
        let own = imexMode()
        return own != Imex.primary ? own : processMode.ifEmpty(Imex.primary)
    }
}

extension Array where Element == ImexModeChoice {
    /// Plater::select_plate_by_hover_id()'s left click on the plate's mode icon:
    /// the mode after the plate's own among the choices, the first once the plate's
    /// is not among them.
    public func nextImexMode(_ current: String) -> String? {
        if isEmpty { return nil }
        let index = firstIndex { $0.name == current } ?? -1
        return self[index < 0 ? 0 : (index + 1) % count].name
    }
}

/// The RichMessageDialog Plater's on_action_slice_plate() and
/// on_action_slice_all() show before they slice: the concerns of the plates in
/// a parallel IDEX/IQEX mode (collect_imex_warnings()), for "Slice all" when
/// `all`, else for the current plate alone.
public struct ImexSliceWarning: Hashable, Sendable {
    public var all: Bool
    public var plates: [ImexPlateWarnings]

    public init(all: Bool, plates: [ImexPlateWarnings]) {
        self.all = all
        self.plates = plates
    }
}

/// The concerns of the plate numbered `plate`, from 1.
public struct ImexPlateWarnings: Hashable, Sendable {
    public var plate: Int
    public var warnings: [String]

    public init(plate: Int, warnings: [String]) {
        self.plate = plate
        self.warnings = warnings
    }
}

/// GCodeViewer::ImexMarkerPlan of a plate in `mode`: where the preview's
/// markers of the secondary carriages (`carriages`) stand from the primary's,
/// whose physical head is `primaryHead`, and the toolhead boxes, `boxWidthX`
/// by `boxWidthY` (imex_nozzle_clearance_x and _y), each offset from its
/// nozzle by its box offsets. The terms are of the plate at the origin.
public struct ImexMarkerPlan: Hashable, Sendable {
    public var mode: String
    public var primaryHead: Int
    public var primaryBoxOffsetX: Double
    public var primaryBoxOffsetY: Double
    public var boxWidthX: Double
    public var boxWidthY: Double
    public var carriages: [ImexCarriage]

    public init(
        mode: String,
        primaryHead: Int,
        primaryBoxOffsetX: Double,
        primaryBoxOffsetY: Double,
        boxWidthX: Double,
        boxWidthY: Double,
        carriages: [ImexCarriage]
    ) {
        self.mode = mode
        self.primaryHead = primaryHead
        self.primaryBoxOffsetX = primaryBoxOffsetX
        self.primaryBoxOffsetY = primaryBoxOffsetY
        self.boxWidthX = boxWidthX
        self.boxWidthY = boxWidthY
        self.carriages = carriages
    }
}

/// ImexMarkerPlan::Carriage: a secondary carriage, its physical `head`, and on
/// each axis whether it mirrors the primary (term - pos) or tracks it
/// (pos + term).
public struct ImexCarriage: Hashable, Sendable {
    public var head: Int
    public var mirrorX: Bool
    public var mirrorY: Bool
    public var xTerm: Double
    public var yTerm: Double
    public var boxOffsetX: Double
    public var boxOffsetY: Double

    public init(head: Int, mirrorX: Bool, mirrorY: Bool, xTerm: Double, yTerm: Double, boxOffsetX: Double, boxOffsetY: Double) {
        self.head = head
        self.mirrorX = mirrorX
        self.mirrorY = mirrorY
        self.xTerm = xTerm
        self.yTerm = yTerm
        self.boxOffsetX = boxOffsetX
        self.boxOffsetY = boxOffsetY
    }
}

/// A ghost PartPlate::calc_imex_ghosts() bakes for every copy of a plate in
/// `mode`: the secondary `head` and imex_head_transform() of it on the plate at
/// the origin, which stands before the copy's own transformation.
public struct ImexGhostHead: Hashable, Sendable {
    public var mode: String
    public var head: Int
    public var transform: Transform3

    public init(mode: String, head: Int, transform: Transform3) {
        self.mode = mode
        self.head = head
        self.transform = transform
    }
}

/// parse_imex_head_filament_map(): the overrides of `value`, the filament slot
/// (from 1) of each physical head (from 0); a token it cannot read is left out.
public func parseImexHeadFilamentMap(_ value: String) -> LinkedHashMap<Int, Int> {
    var result: LinkedHashMap<Int, Int> = [:]
    for raw in value.split(separator: ",", omittingEmptySubsequences: false) {
        let token = String(raw).trim()
        if token.isEmpty { continue }
        let colon = token.indexOf(":")
        if colon < 0 { continue }
        guard let phys = Int32(token.substring(0, colon).trim()).map(Int.init) else { continue }
        guard let slot = Int32(token.substring(colon + 1).trim()).map(Int.init) else { continue }
        // Same absolute sanity cap parse_imex_active_tools applies to its own physical index.
        if (0..<maximumExtruderNumber).contains(phys) && (1...maximumExtruderNumber).contains(slot) { result[phys] = slot }
    }
    return result.toSortedMap()
}

extension ModelSettings {
    /// PartPlate::get_imex_head_filament_map()
    public func imexHeadFilamentMap() -> LinkedHashMap<Int, Int> { values[Imex.headFilamentMap].map { parseImexHeadFilamentMap($0) } ?? [:] }

    /// PartPlate::set_imex_head_filament_map(): no overrides erase the key, others
    /// are written "phys:slot" in the order of the heads.
    public func withImexHeadFilamentMap(_ map: LinkedHashMap<Int, Int>) -> ModelSettings {
        var changed = values
        if map.isEmpty {
            changed.removeValue(forKey: Imex.headFilamentMap)
        } else {
            changed[Imex.headFilamentMap] = map.toSortedMap().map { phys, slot in "\(phys):\(slot)" }.joined(separator: ",")
        }
        return ModelSettings(changed)
    }
}

/// first_filament_for_physical_head(): the first filament slot (from 0) the
/// physical extruder map `pem` routes to `physical`; -1 for none.
public func firstFilamentForPhysicalHead(_ pem: [Int], _ physical: Int) -> Int {
    // degenerate: treat as identity on head 0
    if pem.isEmpty { return physical == 0 ? 0 : -1 }
    return pem.firstIndex(of: physical) ?? -1
}

/// resolve_filament_for_head(): the filament slot (from 0) the plate's
/// override `plateMap` gives `physical`, when the map routes it, otherwise the
/// printer's own routing.
public func resolveFilamentForHead(_ plateMap: LinkedHashMap<Int, Int>, _ pem: [Int], _ physical: Int) -> Int {
    if let slot = plateMap[physical] {
        let zeroBased = slot - 1
        if zeroBased >= 0 && zeroBased < pem.count { return zeroBased }
    }
    return firstFilamentForPhysicalHead(pem, physical)
}

/// PartPlate::get_imex_head_filament_color(): the colour of the filament
/// `physical` prints with, the plate's override respected, among
/// `filamentColors` (project_config's filament_colour); nil where
/// GLVolume::UNPRINTABLE_COLOR stands, no filament reaching the head.
public func imexHeadFilamentColor(
    _ physical: Int,
    _ pem: [Int],
    _ plateMap: LinkedHashMap<Int, Int>,
    _ filamentColors: [String]
) -> ColorRgba? {
    let logical = resolveFilamentForHead(plateMap, pem, physical)
    if logical < 0 { return nil }
    return filamentColors.getOrNull(logical).flatMap { parseFilamentColor($0) }
}

/// MAXIMUM_EXTRUDER_NUMBER of libslic3r.h.
public let maximumExtruderNumber = 64

/// GCodeViewer::render_markers()' IDEX/IQEX carriages beside the tool marker:
/// the plan of the current plate's mode, the colour of the primary and of each
/// carriage in the plan's order (`colors`, primary first), and whether the
/// toolhead boxes show (show_imex_toolhead_boxes).
public struct ImexMarkers: Hashable, Sendable {
    public var plan: ImexMarkerPlan
    public var colors: [ColorRgba]
    public var toolheadBoxes: Bool

    public init(plan: ImexMarkerPlan, colors: [ColorRgba], toolheadBoxes: Bool) {
        self.plan = plan
        self.colors = colors
        self.toolheadBoxes = toolheadBoxes
    }
}

/// The ghosts of the current plate (PartPlate::get_imex_ghost_volumes()): the
/// secondary heads of its mode, the colour of each head's ghosts
/// (update_imex_ghost_colors()), and the copies standing on the plate
/// (obj_to_instance_set).
public struct ImexGhosts: Hashable, Sendable {
    public var heads: [ImexGhostHead]
    public var colors: LinkedHashMap<Int, ColorRgba>
    public var copies: LinkedHashSet<PlateInstanceId>

    public init(heads: [ImexGhostHead], colors: LinkedHashMap<Int, ColorRgba>, copies: LinkedHashSet<PlateInstanceId>) {
        self.heads = heads
        self.colors = colors
        self.copies = copies
    }
}

/// render_markers()' s_carriage_colors: the Okabe-Ito palette, primary first, which the bed zones' orange and sky blue are kept out of.
private let carriageColors = [
    // primary — white
    ColorRgba(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.65),
    // secondary 1 — yellow (#F0E442)
    ColorRgba(red: 0.941, green: 0.894, blue: 0.259, alpha: 0.65),
    // secondary 2 — vermilion (#D55E00)
    ColorRgba(red: 0.835, green: 0.369, blue: 0.000, alpha: 0.65),
    // secondary 3 — reddish purple (#CC79A7)
    ColorRgba(red: 0.800, green: 0.475, blue: 0.655, alpha: 0.65),
]

/// render_markers()' carriage_colors of `plan`: in the Filament view
/// (`byFilament`) a carriage takes its own head's filament colour, as
/// translucent as the palette makes them, so a marker, the ghost of what it
/// prints and the toolpaths under it agree; elsewhere, and for a head no
/// filament reaches, the palette's colour.
public func imexMarkerColors(
    _ plan: ImexMarkerPlan,
    _ pem: [Int],
    _ plateMap: LinkedHashMap<Int, Int>,
    _ filamentColors: [String],
    _ byFilament: Bool
) -> [ColorRgba] {
    func colorFor(_ head: Int, _ paletteIndex: Int) -> ColorRgba {
        let fallback = carriageColors[paletteIndex % carriageColors.count]
        if !byFilament || head < 0 { return fallback }
        guard var color = imexHeadFilamentColor(head, pem, plateMap, filamentColors) else { return fallback }
        color.alpha = fallback.alpha
        return color
    }
    return [colorFor(plan.primaryHead, 0)] + plan.carriages.enumerated().map { index, carriage in colorFor(carriage.head, index + 1) }
}

/// PartPlate's IMEX_GHOST_ALPHA, the opacity update_imex_ghost_colors() stamps with every ghost's colour.
public let imexGhostAlpha: Float = 0.55

/// PartPlate::update_imex_ghost_colors(): the colour of `physical`'s ghosts,
/// its filament's at `imexGhostAlpha`, or GLVolume::UNPRINTABLE_COLOR's when
/// no filament reaches the head.
public func imexGhostColor(
    _ physical: Int,
    _ pem: [Int],
    _ plateMap: LinkedHashMap<Int, Int>,
    _ filamentColors: [String]
) -> ColorRgba {
    var color = imexHeadFilamentColor(physical, pem, plateMap, filamentColors) ?? ColorRgba(red: 0, green: 0, blue: 0, alpha: 0.5)
    color.alpha = imexGhostAlpha
    return color
}

/// Plater::format_imex_ghost_tooltip() and on_imex_ghost_click() of a ghost of
/// the physical `head`: the filament slot (from 1) the head prints with, -1
/// when none is routed to it, and the swatch of the tooltip; the slots of the
/// head's lanes (pem entries naming it, from 1) with their colours, which the
/// filament picker (IMEXFilamentPickerPopover) offers once there are two, and
/// the one it selects.
public struct ImexGhostTooltip: Hashable, Sendable {
    public var head: Int
    public var slot: Int
    public var swatch: ColorRgba
    public var lanes: [Int]
    public var laneColors: [ColorRgba?]
    public var selected: Int

    public init(head: Int, slot: Int, swatch: ColorRgba, lanes: [Int], laneColors: [ColorRgba?], selected: Int) {
        self.head = head
        self.slot = slot
        self.swatch = swatch
        self.lanes = lanes
        self.laneColors = laneColors
        self.selected = selected
    }

    /// on_imex_ghost_click(): a single-lane head's click is a no-op, the tooltip conveyed its status.
    public var picks: Bool { lanes.count >= 2 }
}

/// The tooltip and the picker of `head`'s ghosts on a plate with `plateMap`, `pem` the printer's map.
public func imexGhostTooltip(
    _ head: Int,
    _ pem: [Int],
    _ plateMap: LinkedHashMap<Int, Int>,
    _ filamentColors: [String]
) -> ImexGhostTooltip {
    let logical = resolveFilamentForHead(plateMap, pem, head)
    // The tooltip swatch opaque; GLVolume::UNPRINTABLE_COLOR as it is when no slot resolves to the head.
    var swatch = ColorRgba(red: 0, green: 0, blue: 0, alpha: 0.5)
    if logical >= 0 {
        swatch = imexHeadFilamentColor(head, pem, plateMap, filamentColors) ?? swatch
        swatch.alpha = 1
    }
    // IMEXFilamentPickerPopover::build_row(): the lanes of the head, the override's slot or the first lane selected.
    let lanes = pem.indices.filter { pem[$0] == head }
    let selected = plateMap[head] ?? lanes.first.map { $0 + 1 } ?? -1
    return ImexGhostTooltip(
        head: head,
        slot: logical < 0 ? -1 : logical + 1,
        swatch: swatch,
        lanes: lanes.map { $0 + 1 },
        laneColors: lanes.map { filamentColors.getOrNull($0).flatMap { parseFilamentColor($0) } },
        selected: selected
    )
}

extension LinkedHashMap where Key: Comparable {
    /// Kotlin's toSortedMap(): the entries in the order of their keys.
    func toSortedMap() -> LinkedHashMap<Key, Value> {
        LinkedHashMap(uniqueKeysWithValues: elements.sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
    }
}
