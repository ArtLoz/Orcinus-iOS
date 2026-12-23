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

    /// The belt view of data that was read and not yet loaded; nil unless it is belt G-code (GCodeViewer::is_belt_view()).
    public var belt: NativeToolpathsBelt? {
        let belt = orcinus.bridge.toolpaths.belt(handle)
        return belt.belt ? NativeToolpathsBelt(belt) : nil
    }

    /// The masses of the center of mass markers of data that was read and not yet loaded; nil for a file of none.
    public var masses: NativeToolpathsMasses? {
        let masses = NativeToolpathsMasses(orcinus.bridge.toolpaths.masses(handle))
        return masses.kinds.isEmpty ? nil : masses
    }
}

public enum NativeToolpaths {
    /// Reads a toolpaths file; throws when it cannot be read. A belt G-code
    /// shows its designed (upright) view when [designed], else its raw
    /// machine-frame G-code.
    public static func read(path: String, designed: Bool) throws(NativeEngineError) -> NativeToolpathsData {
        let result = orcinus.bridge.toolpaths.read(std.string(path), designed)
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

    /// GCodeViewer::render_translucent_toolpaths(): the toolpaths of the translucent filaments [render] left out.
    public func renderTranslucent(view: [Float], projection: [Float]) {
        orcinus.bridge.toolpaths.render_translucent(handle, Self.matrix(view), Self.matrix(projection))
    }

    /// Viewer::has_translucent_toolpaths(): the last [render] left out some toolpaths for [renderTranslucent].
    public var hasTranslucent: Bool {
        orcinus.bridge.toolpaths.has_translucent(handle)
    }

    // What the viewer shows. On the GL thread: the changes upload textures.

    /// The preview's preferences: translucent filaments, and the layers below the top one dimmed to [brightness] (0 to 1).
    public func setDisplay(translucent: Bool, dim: Bool, brightness: Float) {
        orcinus.bridge.toolpaths.set_display(handle, translucent, dim, brightness)
    }

    /// GCodeViewer::set_clipping_plane(): the plane a, b, c, d as the shaders take it.
    public func setClippingPlane(_ plane: [Float]) {
        orcinus.bridge.toolpaths.set_clipping_plane(handle, Self.plane(plane))
    }

    /// GCodeViewer::load_as_gcode()'s m_paths_bounding_box: min x, y, z then max x, y, z of the
    /// extrusions of the editor's roles; the minimum is above the maximum when there are none.
    public func pathsBoundingBox() -> [Float] {
        let bounds = orcinus.bridge.toolpaths.paths_bounding_box(handle)
        return (0..<6).map { bounds[$0] }
    }

    /// GCodeViewer::shadow_casters_signature(): changes whenever the toolpaths casting shadows do,
    /// with [pathsBounds], the clipping plane and the budget of [setSegmentBudget].
    public func shadowCastersSignature(pathsBounds: [Float], clippingPlane: [Float], budget: Int) -> Int64 {
        orcinus.bridge.toolpaths.shadow_casters_signature(handle, Self.bounds(pathsBounds), Self.plane(clippingPlane), Int32(clamping: budget))
    }

    /// The depth of the toolpaths seen from the light, column-major matrices, into the bound shadow map.
    public func renderShadowCasters(view: [Float], projection: [Float], lightPosition: [Float]) {
        orcinus.bridge.toolpaths.render_shadow_casters(handle, Self.matrix(view), Self.matrix(projection), Self.direction(lightPosition))
    }

    /// Viewer::set_shadow_map(): the map the toolpaths sample in [textureUnit]; an [intensity] of 0 samples none.
    public func setShadowMap(textureUnit: Int, lightViewProjection: [Float], intensity: Float, texelSize: Float) {
        orcinus.bridge.toolpaths.set_shadow_map(handle, Int32(clamping: textureUnit), Self.matrix(lightViewProjection), intensity, texelSize)
    }

    /// Viewer::set_tone(): 1 and 1 change nothing.
    public func setTone(exposure: Float, saturation: Float) {
        orcinus.bridge.toolpaths.set_tone(handle, exposure, saturation)
    }

    /// Viewer::set_light_top_dir(): the direction to the top light in eye space, x, y, z.
    public func setLightTopDir(_ direction: [Float]) {
        orcinus.bridge.toolpaths.set_light_top_dir(handle, Self.direction(direction))
    }

    /// Viewer::set_gloss(): the untinted highlight of the filaments.
    public func setGloss(_ gloss: Bool) {
        orcinus.bridge.toolpaths.set_gloss(handle, gloss)
    }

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

    private static func bounds(_ values: [Float]) -> orcinus.bridge.toolpaths.Bounds {
        var bounds = orcinus.bridge.toolpaths.Bounds()
        for index in 0..<min(values.count, 6) {
            bounds[index] = values[index]
        }
        return bounds
    }

    private static func plane(_ values: [Float]) -> orcinus.bridge.toolpaths.Plane {
        var plane = orcinus.bridge.toolpaths.Plane()
        for index in 0..<min(values.count, 4) {
            plane[index] = values[index]
        }
        return plane
    }

    private static func direction(_ values: [Float]) -> orcinus.bridge.toolpaths.Direction {
        var direction = orcinus.bridge.toolpaths.Direction()
        for index in 0..<min(values.count, 3) {
            direction[index] = values[index]
        }
        return direction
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

/// Made by the native bridge; see Belt in toolpaths_file.hpp.
public struct NativeToolpathsBelt: Sendable {
    public let angle: Float
    /// The designed view maps the toolpaths (apply_belt).
    public let designed: Bool
    /// The tool marker's axis in the designed view, x, y, z.
    public let nozzleAxis: [Float]
    /// m_belt_layer_zs: the print Z of every layer.
    public let layerZs: [Float]

    fileprivate init(_ cxx: orcinus.bridge.toolpaths.BeltView) {
        angle = cxx.angle
        designed = cxx.designed
        nozzleAxis = Array(cxx.nozzle_axis)
        layerZs = Array(cxx.layer_zs)
    }
}

/// Made by the native bridge; see Mass in toolpaths_file.hpp.
public struct NativeToolpathsMasses: Sendable {
    /// CenterOfMass::MarkerKind of every mass: the plate, an object, its supports or a body.
    public let kinds: [Int32]
    public let assembly: [Bool]
    /// Whether it has a box, and the box's min x, y, z then max x, y, z.
    public let boxDefined: [Bool]
    public let boxes: [Double]
    /// The layers of every mass, then of every layer the mass, volume, moment, second and cross sums.
    public let layerCounts: [Int32]
    public let sums: [Double]

    fileprivate init(_ cxx: orcinus.bridge.toolpaths.Masses) {
        kinds = Array(cxx.kinds)
        assembly = cxx.assembly.map { $0 != 0 }
        boxDefined = cxx.box_defined.map { $0 != 0 }
        boxes = Array(cxx.boxes)
        layerCounts = Array(cxx.layer_counts)
        sums = Array(cxx.sums)
    }
}

/// Made by the native bridge: what the viewer shows after the commands so far.
public struct NativeToolpathsSnapshot: Sendable {
    public let viewType: Int32
    /// The belt view's print Z of every layer replaces the toolpaths' heights (ToolpathsLayer.snapshot()).
    public var layersZs: [Float]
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
    /// ARGB per tool.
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
