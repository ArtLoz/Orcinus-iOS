internal import CxxStdlib
internal import OrcaEngine

// OrcaSlicer's libvgcode, as engine/bridge/toolpaths_viewer.hpp exposes it:
// the Android version's NativeToolpaths.kt. Kotlin's handles (0 for none)
// are objects here, which free what they hold when they go.

/// A toolpaths file the engine wrote, read off the GL thread, until a viewer
/// takes its moves: the Android version's NativeToolpaths.read() handle.
public final class NativeToolpathsData: @unchecked Sendable {
    fileprivate var handle: UInt
    /// Minimum x, y, z, then maximum x, y, z of every move but no-ops.
    public let bounds: [Float]

    fileprivate init(handle: UInt, bounds: [Float]) {
        self.handle = handle
        self.bounds = bounds
    }

    deinit {
        if handle != 0 {
            orcinus.bridge.toolpaths.destroy_data(handle)
        }
    }

    /// The legend's figures of data that was read and not yet loaded.
    public var statistics: NativeToolpathsStatistics {
        NativeToolpathsStatistics(orcinus.bridge.toolpaths.statistics(handle))
    }
}

public enum NativeToolpaths {
    /// Reads a toolpaths file; throws when it cannot be read.
    public static func read(path: String) throws(NativeEngineError) -> NativeToolpathsData {
        let result = orcinus.bridge.toolpaths.read(std.string(path))
        guard result.data != 0 else {
            throw NativeEngineError(String(result.error))
        }
        let bounds = result.bounds
        return NativeToolpathsData(handle: result.data, bounds: (0..<6).map { bounds[$0] })
    }
}

/// OrcaSlicer's G-code viewer (libvgcode) in the current OpenGL ES context.
/// Created, used and released on the GL thread of that context, or released
/// after that context is gone.
public final class NativeToolpathsViewer {
    private let handle: UInt

    /// GCodeViewer::init(); nil when the context cannot run the viewer.
    public init?() {
        handle = orcinus.bridge.toolpaths.create_viewer()
        if handle == 0 {
            return nil
        }
    }

    deinit {
        orcinus.bridge.toolpaths.destroy_viewer(handle)
    }

    /// GCodeViewer::load_as_gcode(): the viewer takes the data's moves, which the data no longer holds.
    public func load(_ data: NativeToolpathsData) {
        guard data.handle != 0 else { return }
        orcinus.bridge.toolpaths.load(handle, data.handle)
        data.handle = 0
    }

    /// GCodeViewer::render() with column-major view and projection matrices.
    public func render(view: [Float], projection: [Float]) {
        orcinus.bridge.toolpaths.render(handle, Self.matrix(view), Self.matrix(projection))
    }

    // What the viewer shows. On the GL thread: the changes upload textures.

    /// libvgcode::EViewType.
    public func setViewType(_ type: Int) {
        orcinus.bridge.toolpaths.set_view_type(handle, Int32(clamping: type))
    }

    public func setLayersViewRange(_ min: Int, _ max: Int) {
        orcinus.bridge.toolpaths.set_layers_view_range(handle, Int32(clamping: min), Int32(clamping: max))
    }

    /// libvgcode::ETimeMode.
    public func setTimeMode(_ mode: Int) {
        orcinus.bridge.toolpaths.set_time_mode(handle, Int32(clamping: mode))
    }

    /// Vertex ids of the first and last visible move.
    public func setViewVisibleRange(_ first: Int, _ last: Int) {
        orcinus.bridge.toolpaths.set_view_visible_range(handle, Int32(clamping: first), Int32(clamping: last))
    }

    /// At most [budget] of the segments shown are drawn, every n-th of them; 0 draws every one.
    public func setSegmentBudget(_ budget: Int) {
        orcinus.bridge.toolpaths.set_segment_budget(handle, Int32(clamping: budget))
    }

    /// libvgcode::EGCodeExtrusionRole.
    public func toggleExtrusionRoleVisibility(_ role: Int) {
        orcinus.bridge.toolpaths.toggle_extrusion_role_visibility(handle, Int32(clamping: role))
    }

    /// libvgcode::EOptionType.
    public func toggleOptionVisibility(_ option: Int) {
        orcinus.bridge.toolpaths.toggle_option_visibility(handle, Int32(clamping: option))
    }

    public func snapshot() -> NativeToolpathsSnapshot {
        NativeToolpathsSnapshot(orcinus.bridge.toolpaths.snapshot(handle))
    }

    /// GCodeViewer::export_toolpaths_to_obj(): false when the OBJ file or its materials cannot be written.
    public func exportToObj(_ path: String) -> Bool {
        orcinus.bridge.toolpaths.export_to_obj(handle, std.string(path))
    }

    /// What the viewer holds: vertices, layers and the ranges it shows.
    public var description: String {
        String(orcinus.bridge.toolpaths.describe(handle))
    }

    private static func matrix(_ values: [Float]) -> orcinus.bridge.toolpaths.Matrix {
        var matrix = orcinus.bridge.toolpaths.Matrix()
        for index in 0..<min(values.count, 16) {
            matrix[index] = values[index]
        }
        return matrix
    }
}

/// Made by the native bridge; see Statistics in toolpaths_file.hpp.
public struct NativeToolpathsStatistics: Sendable {
    /// Per libvgcode::ETimeMode.
    public let time: [Float]
    public let prepareTime: [Float]
    /// libvgcode::EGCodeExtrusionRole of every used_filament_per_role entry.
    public let roles: [Int32]
    /// Metres and grams per entry of [roles].
    public let roleFilament: [Double]
    /// Metres and grams of the model, support, flushed, and wipe tower filament.
    public let filament: [Double]
    public let totalUsedFilament: Double
    public let totalWeight: Double
    public let totalCost: Double
    public let totalTravelDistance: Float
    public let totalTravelMoves: Int32
    public let totalSeamDistance: Float
    public let totalFilamentChanges: Int32
    public let totalExtruderChanges: Int32
    public let totalToolChangeTime: Float
    /// Per libvgcode::EMoveType.
    public let moveCounts: [Int32]
    /// Per libvgcode::EMoveType, then per time mode.
    public let moveTimes: [Float]
    public let moveDistances: [Float]
    /// The extruders the volume maps list, which of the model, support,
    /// flushed and wipe tower maps list each (bits 1, 2, 4, 8), and for each
    /// extruder metres and grams of the four.
    public let extruders: [Int32]
    public let extruderListed: [Int32]
    public let extruderFilament: [Double]

    fileprivate init(_ cxx: orcinus.bridge.toolpaths.DataStatistics) {
        time = Array(cxx.time)
        prepareTime = Array(cxx.prepare_time)
        roles = Array(cxx.roles)
        roleFilament = Array(cxx.role_filament)
        filament = Array(cxx.filament)
        totalUsedFilament = cxx.total_used_filament
        totalWeight = cxx.total_weight
        totalCost = cxx.total_cost
        totalTravelDistance = cxx.total_travel_distance
        totalTravelMoves = cxx.total_travel_moves
        totalSeamDistance = cxx.total_seam_distance
        totalFilamentChanges = cxx.total_filament_changes
        totalExtruderChanges = cxx.total_extruder_changes
        totalToolChangeTime = cxx.total_tool_change_time
        moveCounts = Array(cxx.move_counts)
        moveTimes = Array(cxx.move_times)
        moveDistances = Array(cxx.move_distances)
        extruders = Array(cxx.extruders)
        extruderListed = Array(cxx.extruder_listed)
        extruderFilament = Array(cxx.extruder_filament)
    }
}

/// Made by the native bridge: what the viewer shows after the commands so far.
public struct NativeToolpathsSnapshot: Sendable {
    public let viewType: Int32
    public let layersZs: [Float]
    /// Lower and upper visible layer.
    public let layersRange: [Int32]
    public let roles: [Int32]
    /// RGB per role.
    public let roleColors: [Int32]
    public let roleVisible: [Bool]
    /// Seconds per role, in the normal time mode.
    public let roleTimes: [Float]
    public let options: [Int32]
    public let optionColors: [Int32]
    public let optionVisible: [Bool]
    public let travelsTime: Float
    public let estimatedTime: Float
    /// The colour range legend of the view type, when it has one.
    public let rangeValues: [Float]
    public let rangePalette: [Int32]
    /// Vertex ids of the first and last visible move.
    public let visibleRange: [Int32]
    /// Vertex id of every move of the top layer, one per G-code line.
    public let moves: [Int32]
    /// G-code line id of every move.
    public let moveLines: [Int32]
    /// RGB per tool.
    public let toolColors: [Int32]
    public let usedExtruders: [Int32]
    /// G-code line id of the current move (get_current_vertex()), 0 for none.
    public let currentLine: Int32
    /// The current vertex's position, empty for none; whether the visible range ends where the full one does.
    public let markerPosition: [Float]
    public let atEnd: Bool
    /// The vertex the position window describes: x, y, z, width, height,
    /// feedrate, acceleration, jerk, volumetric rate, fan speed, temperature,
    /// pressure advance, layer duration, estimated time at it, its own time;
    /// and its move type, extrusion role, whether it extrudes, layer, extruder
    /// and colour. Empty for none.
    public let vertexValues: [Float]
    public let vertexKinds: [Int32]
    /// The actual speed along the current move's line: position, speed and
    /// whether the point is internal (1) for every point, empty for none; the
    /// actual speed range, its levels and their colours (RGB).
    public let speedProfile: [Float]
    public let speedRange: [Float]
    public let speedLevels: [Float]
    public let speedLevelColors: [Int32]
    /// libvgcode::ETimeMode, and the time of every layer in it (get_layers_estimated_times()).
    public let timeMode: Int32
    public let layerTimes: [Float]
    /// GCodeViewer::can_export_toolpaths(): an extrusion among the visible moves.
    public let visibleExtrusion: Bool

    fileprivate init(_ cxx: orcinus.bridge.toolpaths.Snapshot) {
        viewType = cxx.view_type
        layersZs = Array(cxx.layers_zs)
        layersRange = Array(cxx.layers_range)
        roles = Array(cxx.roles)
        roleColors = Array(cxx.role_colors)
        roleVisible = cxx.role_visible.map { $0 != 0 }
        roleTimes = Array(cxx.role_times)
        options = Array(cxx.options)
        optionColors = Array(cxx.option_colors)
        optionVisible = cxx.option_visible.map { $0 != 0 }
        travelsTime = cxx.travels_time
        estimatedTime = cxx.estimated_time
        rangeValues = Array(cxx.range_values)
        rangePalette = Array(cxx.range_palette)
        visibleRange = Array(cxx.visible_range)
        moves = Array(cxx.moves)
        moveLines = Array(cxx.move_lines)
        toolColors = Array(cxx.tool_colors)
        usedExtruders = Array(cxx.used_extruders)
        currentLine = cxx.current_line
        markerPosition = Array(cxx.marker_position)
        atEnd = cxx.at_end
        vertexValues = Array(cxx.vertex_values)
        vertexKinds = Array(cxx.vertex_kinds)
        speedProfile = Array(cxx.speed_profile)
        speedRange = Array(cxx.speed_range)
        speedLevels = Array(cxx.speed_levels)
        speedLevelColors = Array(cxx.speed_level_colors)
        timeMode = cxx.time_mode
        layerTimes = Array(cxx.layer_times)
        visibleExtrusion = cxx.visible_extrusion
    }
}
