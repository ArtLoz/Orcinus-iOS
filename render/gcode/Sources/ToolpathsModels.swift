// Port of :render:gcode ToolpathsModels.kt of the Android version.

import CoreModel

/// libvgcode::EViewType, in its order.
public enum ToolpathsViewType: Hashable, Sendable, CaseIterable {
    case summary
    case featureType
    case colorPrint
    case speed
    case actualSpeed
    case height
    case width
    case volumetricFlowRate
    case actualVolumetricFlowRate
    case layerTimeLinear
    case layerTimeLogarithmic
    case fanSpeed
    case temperature
    case pressureAdvance
    case acceleration
    case jerk
    case tool
}

extension ToolpathsViewType {
    /// view_type_config_map() of GCodeViewer.cpp: the locale independent name a
    /// view type is stored by in OrcaSlicer.conf; nil for Tool, which the legend
    /// does not offer.
    public var configName: String? {
        switch self {
        case .summary: "summary"
        case .featureType: "feature_type"
        case .colorPrint: "color_print"
        case .speed: "speed"
        case .actualSpeed: "actual_speed"
        case .acceleration: "acceleration"
        case .jerk: "jerk"
        case .height: "height"
        case .width: "width"
        case .volumetricFlowRate: "volumetric_flow_rate"
        case .actualVolumetricFlowRate: "actual_volumetric_flow_rate"
        case .layerTimeLinear: "layer_time_linear"
        case .layerTimeLogarithmic: "layer_time_logarithmic"
        case .fanSpeed: "fan_speed"
        case .temperature: "temperature"
        case .pressureAdvance: "pressure_advance"
        case .tool: nil
        }
    }
}

/// GCodeViewer::view_type_from_config_name(): the view type stored by [name]; nil for none.
internal func viewTypeOfConfigName(_ name: String) -> ToolpathsViewType? {
    ToolpathsViewType.allCases.first { $0.configName == name }
}

/// The G-code Preview preferences the viewer follows: the view type the
/// preview opens with (preview_default_view_type, and preview_last_view_type
/// for "last"), and what GCodeViewer::load() gives libvgcode
/// (preview_translucent_filaments, preview_dim_previous_layers and its
/// brightness in percent).
public struct ToolpathsDisplay: Hashable, Sendable {
    public var defaultViewType: String
    public var lastViewType: String
    public var translucentFilaments: Bool
    public var dimPreviousLayers: Bool
    public var dimBrightness: Int

    public init(
        defaultViewType: String = "auto",
        lastViewType: String = "",
        translucentFilaments: Bool = true,
        dimPreviousLayers: Bool = false,
        dimBrightness: Int = 40
    ) {
        self.defaultViewType = defaultViewType
        self.lastViewType = lastViewType
        self.translucentFilaments = translucentFilaments
        self.dimPreviousLayers = dimPreviousLayers
        self.dimBrightness = dimBrightness
    }
}

/// GCodeViewer's belt view of a belt printer's G-code (is_belt_view()): the
/// belt's tilt, whether the toolpaths show in the designed (upright) view, the
/// tool marker's axis there (Marker::set_nozzle_axis()), and the print Z of
/// every layer (m_belt_layer_zs).
public struct ToolpathsBelt: Hashable, Sendable {
    public var angle: Float
    public var designedShown: Bool
    public var nozzleAxis: Vector3
    public var layerZs: [Float]

    public init(angle: Float, designedShown: Bool, nozzleAxis: Vector3, layerZs: [Float]) {
        self.angle = angle
        self.designedShown = designedShown
        self.nozzleAxis = nozzleAxis
        self.layerZs = layerZs
    }
}

/// libvgcode::EGCodeExtrusionRole, in its order.
public enum ToolpathsRole: Hashable, Sendable, CaseIterable {
    case none
    case perimeter
    case externalPerimeter
    case overhangPerimeter
    case internalInfill
    case solidInfill
    case topSolidInfill
    case ironing
    case bridgeInfill
    case gapFill
    case skirt
    case supportMaterial
    case supportMaterialInterface
    case wipeTower
    case custom
    case bottomSurface
    case internalBridgeInfill
    case brim
    case supportTransition
    case mixed
}

/// libvgcode::EOptionType, in its order.
public enum ToolpathsOption: Hashable, Sendable, CaseIterable {
    case travels
    case wipes
    case retractions
    case unretractions
    case seams
    case toolChanges
    case colorChanges
    case pausePrints
    case customGCodes
}

/// libvgcode::EMoveType, in its order.
public enum ToolpathsMoveType: Hashable, Sendable, CaseIterable {
    case noop
    case retract
    case unretract
    case seam
    case toolChange
    case colorChange
    case pausePrint
    case customGCode
    case travel
    case wipe
    case extrude
}

/// Filament in metres and grams.
public struct FilamentUsage: Hashable, Sendable {
    public var meters: Double
    public var grams: Double

    public init(meters: Double, grams: Double) {
        self.meters = meters
        self.grams = grams
    }
}

/// Count, time in seconds and distance in millimetres of the moves of one type
/// (m_move_type_counts, m_move_type_times, m_move_type_distances): the time of
/// the normal mode, and of the stealth mode, 0 without one.
public struct MoveStatistics: Hashable, Sendable {
    public var count: Int
    public var time: Float
    public var distance: Float
    public var stealthTime: Float

    public init(count: Int, time: Float, distance: Float, stealthTime: Float = 0) {
        self.count = count
        self.time = time
        self.distance = distance
        self.stealthTime = stealthTime
    }

    /// m_move_type_times[..][time mode].
    public func timeIn(_ mode: ToolpathsTimeMode) -> Float { mode == .stealth ? stealthTime : time }
}

/// The legend's figures from the slice (GCodeProcessorResult::print_statistics,
/// PrintStatistics, and the moves), in the normal time mode.
public struct ToolpathsStatistics: Hashable, Sendable {
    public var time: Float
    /// The stealth mode's time (silent_mode), 0 without one.
    public var stealthTime: Float
    public var prepareTime: Float
    public var stealthPrepareTime: Float
    public var filamentPerRole: LinkedHashMap<ToolpathsRole, FilamentUsage>
    public var modelFilament: FilamentUsage
    public var supportFilament: FilamentUsage
    public var flushedFilament: FilamentUsage
    public var wipeTowerFilament: FilamentUsage
    /// PrintStatistics::total_used_filament, in millimetres.
    public var totalUsedFilament: Double
    /// Grams.
    public var totalWeight: Double
    public var totalCost: Double
    /// Millimetres.
    public var totalTravelDistance: Float
    public var totalTravelMoves: Int
    public var totalSeamDistance: Float
    public var totalFilamentChanges: Int
    public var totalExtruderChanges: Int
    public var totalToolChangeTime: Float
    public var moves: LinkedHashMap<ToolpathsMoveType, MoveStatistics>
    /// The model, support, flushed and wipe tower filament of every extruder the volume maps list, from 0.
    public var filamentPerExtruder: LinkedHashMap<Int, ExtruderFilament>

    public init(
        time: Float,
        stealthTime: Float = 0,
        prepareTime: Float,
        stealthPrepareTime: Float = 0,
        filamentPerRole: LinkedHashMap<ToolpathsRole, FilamentUsage>,
        modelFilament: FilamentUsage,
        supportFilament: FilamentUsage,
        flushedFilament: FilamentUsage,
        wipeTowerFilament: FilamentUsage,
        totalUsedFilament: Double,
        totalWeight: Double,
        totalCost: Double,
        totalTravelDistance: Float,
        totalTravelMoves: Int,
        totalSeamDistance: Float,
        totalFilamentChanges: Int,
        totalExtruderChanges: Int,
        totalToolChangeTime: Float,
        moves: LinkedHashMap<ToolpathsMoveType, MoveStatistics>,
        filamentPerExtruder: LinkedHashMap<Int, ExtruderFilament> = [:]
    ) {
        self.time = time
        self.stealthTime = stealthTime
        self.prepareTime = prepareTime
        self.stealthPrepareTime = stealthPrepareTime
        self.filamentPerRole = filamentPerRole
        self.modelFilament = modelFilament
        self.supportFilament = supportFilament
        self.flushedFilament = flushedFilament
        self.wipeTowerFilament = wipeTowerFilament
        self.totalUsedFilament = totalUsedFilament
        self.totalWeight = totalWeight
        self.totalCost = totalCost
        self.totalTravelDistance = totalTravelDistance
        self.totalTravelMoves = totalTravelMoves
        self.totalSeamDistance = totalSeamDistance
        self.totalFilamentChanges = totalFilamentChanges
        self.totalExtruderChanges = totalExtruderChanges
        self.totalToolChangeTime = totalToolChangeTime
        self.moves = moves
        self.filamentPerExtruder = filamentPerExtruder
    }
}

/// The filament of an extruder as the ColorPrint legend's columns show it
/// (render_legend()'s model_used_filaments_m and the like); null where the
/// statistics list none of it.
public struct ExtruderFilament: Hashable, Sendable {
    public var model: FilamentUsage?
    public var support: FilamentUsage?
    public var flushed: FilamentUsage?
    public var wipeTower: FilamentUsage?

    public init(model: FilamentUsage?, support: FilamentUsage?, flushed: FilamentUsage?, wipeTower: FilamentUsage?) {
        self.model = model
        self.support = support
        self.flushed = flushed
        self.wipeTower = wipeTower
    }
}

/// A feature type the viewer draws, with its colour (0xRRGGBB) and normal-mode time in seconds.
public struct RoleLegend: Hashable, Sendable {
    public var role: ToolpathsRole
    public var color: Int
    public var visible: Bool
    public var time: Float

    public init(role: ToolpathsRole, color: Int, visible: Bool, time: Float) {
        self.role = role
        self.color = color
        self.visible = visible
        self.time = time
    }
}

/// A move option the viewer can draw, with its colour (0xRRGGBB).
public struct OptionLegend: Hashable, Sendable {
    public var option: ToolpathsOption
    public var color: Int
    public var visible: Bool

    public init(option: ToolpathsOption, color: Int, visible: Bool) {
        self.option = option
        self.color = color
        self.visible = visible
    }
}

/// A value of a colour range legend and its colour (0xRRGGBB).
public struct RangeLegend: Hashable, Sendable {
    public var value: Float
    public var color: Int

    public init(value: Float, color: Int) {
        self.value = value
        self.color = color
    }
}

/// What the viewer shows: the view type, the layers with the visible range,
/// the legend of the view type, and the moves of the top visible layer with
/// the ones that are visible.
public struct ToolpathsView: Hashable, Sendable {
    public var viewType: ToolpathsViewType
    /// Print height of every layer, in millimetres.
    public var layerZs: [Float]
    public var lowerLayer: Int
    public var upperLayer: Int
    public var roles: [RoleLegend]
    public var options: [OptionLegend]
    /// Normal-mode seconds of the travel moves, and of every move.
    public var travelsTime: Float
    public var estimatedTime: Float
    /// Highest value first, as the desktop legend lists a range.
    public var range: [RangeLegend]
    /// Vertex id of every move of the top visible layer, one per G-code line.
    public var moves: [Int]
    /// Index in [moves] of the last visible move.
    public var lastVisibleMove: Int
    /// Colour (0xAARRGGBB) of every tool, and the tools the G-code uses.
    public var toolColors: [Int]
    public var usedExtruders: [Int]
    /// The G-code line of the current move (the viewer's current vertex), from 1; 0 for none.
    public var currentLine: Int
    /// GCodeViewer's tool marker: the current vertex, once the move slider has
    /// left the end of the moves since the G-code was loaded (m_show_marker);
    /// null while it hides.
    public var marker: Vector3?
    /// The move the marker's position window describes; null with the marker hidden.
    public var vertex: ToolpathsVertex?
    /// The actual speed along the current move's G-code line, as last worked out; null before.
    public var speedProfile: ActualSpeedProfile?
    /// libvgcode::ETimeMode the times are in: normal, or stealth.
    public var timeMode: ToolpathsTimeMode
    /// Seconds of every layer in [timeMode] (get_layers_estimated_times()).
    public var layerTimes: [Float]
    /// GCodeViewer::can_export_toolpaths(): an extrusion among the visible moves.
    public var canExportToolpaths: Bool

    public init(
        viewType: ToolpathsViewType,
        layerZs: [Float],
        lowerLayer: Int,
        upperLayer: Int,
        roles: [RoleLegend],
        options: [OptionLegend],
        travelsTime: Float,
        estimatedTime: Float,
        range: [RangeLegend],
        moves: [Int],
        lastVisibleMove: Int,
        toolColors: [Int],
        usedExtruders: [Int],
        currentLine: Int = 0,
        marker: Vector3? = nil,
        vertex: ToolpathsVertex? = nil,
        speedProfile: ActualSpeedProfile? = nil,
        timeMode: ToolpathsTimeMode = .normal,
        layerTimes: [Float] = [],
        canExportToolpaths: Bool = false
    ) {
        self.viewType = viewType
        self.layerZs = layerZs
        self.lowerLayer = lowerLayer
        self.upperLayer = upperLayer
        self.roles = roles
        self.options = options
        self.travelsTime = travelsTime
        self.estimatedTime = estimatedTime
        self.range = range
        self.moves = moves
        self.lastVisibleMove = lastVisibleMove
        self.toolColors = toolColors
        self.usedExtruders = usedExtruders
        self.currentLine = currentLine
        self.marker = marker
        self.vertex = vertex
        self.speedProfile = speedProfile
        self.timeMode = timeMode
        self.layerTimes = layerTimes
        self.canExportToolpaths = canExportToolpaths
    }
}

/// libvgcode::ETimeMode, in its order.
public enum ToolpathsTimeMode: Hashable, Sendable, CaseIterable {
    case normal
    case stealth
}

/// GCodeViewer::SequentialView::ActualSpeedImguiWidget's data: the points of a
/// move's G-code line, the actual speed range of the G-code and its levels,
/// each with its colour (0xRRGGBB).
public struct ActualSpeedProfile: Hashable, Sendable {
    public var points: [ActualSpeedPoint]
    public var lowest: Float
    public var highest: Float
    public var levels: [(first: Float, second: Int)]

    public init(points: [ActualSpeedPoint], lowest: Float, highest: Float, levels: [(first: Float, second: Int)]) {
        self.points = points
        self.lowest = lowest
        self.highest = highest
        self.levels = levels
    }

    // Kotlin's Pairs compare by value, which Swift's tuples do not synthesize.
    public static func == (lhs: ActualSpeedProfile, rhs: ActualSpeedProfile) -> Bool {
        lhs.points == rhs.points && lhs.lowest == rhs.lowest && lhs.highest == rhs.highest
            && lhs.levels.elementsEqual(rhs.levels) { $0 == $1 }
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(points)
        hasher.combine(lowest)
        hasher.combine(highest)
        for level in levels {
            hasher.combine(level.first)
            hasher.combine(level.second)
        }
    }
}

/// A point of the profile: millimetres along the line, the speed there, and whether it is internal.
public struct ActualSpeedPoint: Hashable, Sendable {
    public var position: Float
    public var speed: Float
    public var `internal`: Bool

    public init(position: Float, speed: Float, internal: Bool) {
        self.position = position
        self.speed = speed
        self.internal = `internal`
    }
}

/// libvgcode's PathVertex as Marker::render_position_window() describes it.
public struct ToolpathsVertex: Hashable, Sendable {
    public var position: Vector3
    public var type: ToolpathsMoveType
    /// Its extrusion role; null for one the app does not know.
    public var role: ToolpathsRole?
    public var extrusion: Bool
    public var width: Float
    public var height: Float
    public var feedrate: Float
    public var acceleration: Float
    public var jerk: Float
    public var volumetricRate: Float
    public var fanSpeed: Float
    public var temperature: Float
    public var pressureAdvance: Float
    public var layerDuration: Float
    /// Layer, extruder and colour, from 0.
    public var layer: Int
    public var extruder: Int
    public var color: Int
    /// get_estimated_time_at(), and the move's own time in the time mode.
    public var estimatedTime: Float
    public var time: Float

    public init(
        position: Vector3,
        type: ToolpathsMoveType,
        role: ToolpathsRole?,
        extrusion: Bool,
        width: Float,
        height: Float,
        feedrate: Float,
        acceleration: Float,
        jerk: Float,
        volumetricRate: Float,
        fanSpeed: Float,
        temperature: Float,
        pressureAdvance: Float,
        layerDuration: Float,
        layer: Int,
        extruder: Int,
        color: Int,
        estimatedTime: Float,
        time: Float
    ) {
        self.position = position
        self.type = type
        self.role = role
        self.extrusion = extrusion
        self.width = width
        self.height = height
        self.feedrate = feedrate
        self.acceleration = acceleration
        self.jerk = jerk
        self.volumetricRate = volumetricRate
        self.fanSpeed = fanSpeed
        self.temperature = temperature
        self.pressureAdvance = pressureAdvance
        self.layerDuration = layerDuration
        self.layer = layer
        self.extruder = extruder
        self.color = color
        self.estimatedTime = estimatedTime
        self.time = time
    }
}
