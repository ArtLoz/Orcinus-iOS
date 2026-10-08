// Port of :render:gcode ToolpathsLayer.kt of the Android version.

import CoreConcurrency
import CoreModel
import Foundation
import NativeBridge
import RenderScene

/// The toolpaths of a slice, drawn by OrcaSlicer's libvgcode over the plate as
/// the desktop Preview page draws G-code. Made by [load], which reads the file
/// off the main thread; the plate view it is given draws and releases it.
///
/// What the viewer shows is changed through this layer, as the desktop legend
/// and sliders change GCodeViewer: the requests are kept here and applied to
/// the viewer on the GL thread before it draws, since libvgcode uploads
/// textures when they change, and [view] reports the result. Kept here, they
/// also survive a new GL context, which gets a new viewer.
public final class ToolpathsLayer: PlateLayer, @unchecked Sendable {
    /// Kotlin's synchronized(this) and @Synchronized, which are reentrant.
    private let lock = NSRecursiveLock()
    private let path: ScenePath
    private var data: NativeToolpathsData?
    public let bounds: LayerBounds
    /// The slice's figures for the legend.
    public let statistics: ToolpathsStatistics
    /// What the page keeps from the G-code before, and keeps for the next one.
    private let memory: ToolpathsMemory

    private var viewer: NativeToolpathsViewer?
    private var onChanged: (@Sendable () -> Void)?

    // Requested, and what the current viewer has; the viewer's settings start as the G-code before left them.
    private var viewType: ToolpathsViewType
    private var timeMode: ToolpathsTimeMode
    private var layerRange: (first: Int, second: Int)?
    private var visibleMoves: (first: Int, second: Int)?
    private var roleVisibility: [ToolpathsRole: Bool]
    private var optionVisibility: [ToolpathsOption: Bool]
    /// GCodeViewer::reset_visible() waits for the feature types the viewer has.
    private var resetVisible = false
    /// What GCodeViewer::load() and update_layers_slider() do once for this G-code.
    private var loaded = false
    private var dirty = true
    private var appliedViewType: ToolpathsViewType?
    private var appliedTimeMode: ToolpathsTimeMode?
    private var appliedLayerRange: (first: Int, second: Int)?
    private var appliedVisibleMoves: (first: Int, second: Int)?

    /// What the viewer shows, once it has drawn.
    public let view = StateFlow<ToolpathsView?>(nil)

    private init(path: ScenePath, data: NativeToolpathsData, bounds: LayerBounds, statistics: ToolpathsStatistics, memory: ToolpathsMemory) {
        self.path = path
        self.data = data
        self.bounds = bounds
        self.statistics = statistics
        self.memory = memory
        viewType = memory.viewType ?? .featureType
        timeMode = memory.timeMode
        roleVisibility = memory.roleVisibility
        optionVisibility = memory.optionVisibility
    }

    public func setOnChanged(_ listener: (@Sendable () -> Void)?) {
        lock.withLock { onChanged = listener }
    }

    /// GCodeViewer::set_view_type() from the legend's combo box, and
    /// reset_visible(): the feature types show again for their own view.
    public func setViewType(_ type: ToolpathsViewType) {
        request {
            viewType = type
            if type == .featureType { resetVisible = true }
        }
    }

    /// The legend's "Show stealth mode" and "Show normal mode" (Viewer::set_time_mode()).
    public func setTimeMode(_ mode: ToolpathsTimeMode) {
        request { timeMode = mode }
    }

    /// GCodeViewer::load_as_gcode(): the stealth mode the G-code before was
    /// shown in gives way to the normal one when this G-code tells no other
    /// time ([otherTimeShown] false).
    public func keepTimeMode(_ otherTimeShown: Bool) {
        request { if !otherTimeShown { timeMode = .normal } }
    }

    /// GCodeViewer::set_layers_z_range(): the visible layers; every move of the top one shows.
    public func setLayerRange(_ lower: Int, _ upper: Int) {
        request {
            layerRange = (min(lower, upper), max(lower, upper))
            visibleMoves = nil
        }
    }

    /// GCodeViewer::update_sequential_view_current() from the moves slider: the top layer's moves up to [index] show.
    public func setLastVisibleMove(_ index: Int) {
        request {
            let moves = view.value?.moves ?? []
            if !moves.isEmpty { visibleMoves = (moves[0], moves[min(max(index, 0), moves.count - 1)]) }
        }
    }

    /// The legend's toggle of a feature type.
    public func setRoleVisible(_ role: ToolpathsRole, _ visible: Bool) {
        request { roleVisibility[role] = visible }
    }

    /// The legend's toggle of a move option.
    public func setOptionVisible(_ option: ToolpathsOption, _ visible: Bool) {
        request { optionVisibility[option] = visible }
    }

    private func request(_ change: () -> Void) {
        let listener = lock.withLock {
            change()
            dirty = true
            return onChanged
        }
        listener?()
    }

    /// GCodeViewer::export_toolpaths_to_obj(): the extrusions the viewer shows
    /// now, in their colours, written to [path] with the materials beside it
    /// (".mtl"); false before the viewer has drawn, or when it cannot be written.
    public func exportToObj(_ path: String) -> Bool {
        lock.withLock {
            guard let viewer else { return false }
            try? FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
            return viewer.exportToObj(path)
        }
    }

    /// m_show_marker of the G-code this layer shows.
    private var markerShown = false
    private var speedProfile: ActualSpeedProfile?

    public func onContextCreated() {
        // The viewer's GL objects died with the old context; its data is read again.
        lock.withLock { destroyViewer() }
    }

    public func draw(_ view: [Float], _ projection: [Float]) {
        lock.withLock {
            if viewer == nil {
                if data == nil { data = try? NativeToolpaths.read(path: path.value) }
                guard let data else { return }
                guard let created = NativeToolpathsViewer() else { return }
                viewer = created
                created.load(data)
                self.data = nil
                dirty = true
            }
            if dirty {
                applyRequests()
                dirty = false
            }
            viewer?.render(view: view, projection: projection)
        }
    }

    private func applyRequests() {
        guard let viewer else { return }
        if !loaded {
            loaded = true
            let first = viewer.snapshot()
            // GCodeViewer::load(): a print of several filaments shows in their
            // colours (ColorPrint) and a print of one by the feature type, once
            // the count of filaments changes; within the same count the user's
            // view type stays.
            memory.lock.withLock {
                let count = first.usedExtruders.count > 1 ? 2 : 1
                if memory.lastExtruderCountDefaultApplied != count {
                    viewType = count == 2 ? .colorPrint : .featureType
                    memory.lastExtruderCountDefaultApplied = count
                }
                // update_layers_slider(): the span stays at its heights while the top height does.
                if layerRange == nil { layerRange = spanAfterReload(memory.span, first.layersZs) }
            }
        }
        if appliedViewType != viewType {
            viewer.setViewType(viewType.ordinal)
            appliedViewType = viewType
        }
        if appliedTimeMode != timeMode {
            viewer.setTimeMode(timeMode.ordinal)
            appliedTimeMode = timeMode
        }
        var snapshot = viewer.snapshot()
        if resetVisible {
            resetVisible = false
            for role in snapshot.roles {
                if let known = ToolpathsRole.allCases.getOrNull(Int(role)) { roleVisibility[known] = true }
            }
        }
        var toggled = false
        for (index, role) in snapshot.roles.enumerated() {
            guard let wanted = ToolpathsRole.allCases.getOrNull(Int(role)).flatMap({ roleVisibility[$0] }) else { continue }
            if wanted != snapshot.roleVisible[index] {
                viewer.toggleExtrusionRoleVisibility(Int(role))
                toggled = true
            }
        }
        for (index, option) in snapshot.options.enumerated() {
            guard let wanted = ToolpathsOption.allCases.getOrNull(Int(option)).flatMap({ optionVisibility[$0] }) else { continue }
            if wanted != snapshot.optionVisible[index] {
                viewer.toggleOptionVisibility(Int(option))
                toggled = true
            }
        }
        if let layers = layerRange, !samePair(layers, appliedLayerRange) {
            let last = max(snapshot.layersZs.count - 1, 0)
            viewer.setLayersViewRange(min(max(layers.first, 0), last), min(max(layers.second, 0), last))
            appliedLayerRange = layers
            appliedVisibleMoves = nil
            toggled = true
        }
        if let moves = visibleMoves, !samePair(moves, appliedVisibleMoves) || toggled {
            viewer.setViewVisibleRange(moves.first, moves.second)
            appliedVisibleMoves = moves
        }
        snapshot = viewer.snapshot()
        remember(snapshot)
        // GCodeViewer::render(): m_show_marker stays on from the first time the
        // visible moves end before the last, until the G-code is loaded again.
        markerShown = markerShown || !snapshot.atEnd
        // The widget keeps the data it was last given (set_actual_speed_data()).
        if let profile = snapshot.actualSpeedProfile() { speedProfile = profile }
        var shown = snapshot.toView(markerShown)
        shown.speedProfile = speedProfile
        view.update { $0 = shown }
    }

    /// What the next G-code starts from: the viewer's settings and the slider's span now.
    private func remember(_ snapshot: NativeToolpathsSnapshot) {
        memory.lock.withLock {
            memory.viewType = viewType
            memory.timeMode = timeMode
            memory.roleVisibility = roleVisibility
            memory.optionVisibility = optionVisibility
            let zs = snapshot.layersZs
            if !zs.isEmpty {
                let lower = min(max(Int(snapshot.layersRange.getOrNull(0) ?? 0), 0), zs.count - 1)
                let upper = min(max(Int(snapshot.layersRange.getOrNull(1) ?? Int32(zs.count - 1)), 0), zs.count - 1)
                memory.span = LayerSpan(lowZ: zs[lower], highZ: zs[upper], lowerAtMin: lower == 0, higherAtMax: upper == zs.count - 1, maxZ: zs[zs.count - 1])
            }
        }
    }

    public func release() {
        lock.withLock {
            destroyViewer()
            data = nil
        }
    }

    private func destroyViewer() {
        // The viewer frees its GL objects as it goes, on the thread that calls this.
        viewer = nil
        appliedViewType = nil
        appliedTimeMode = nil
        appliedLayerRange = nil
        appliedVisibleMoves = nil
        dirty = true
    }

    /// Reads the toolpaths the engine wrote to [path], which start from what
    /// [memory] kept of the G-code before; null when the file cannot be read.
    public static func load(_ path: ScenePath, _ memory: ToolpathsMemory = ToolpathsMemory()) async -> ToolpathsLayer? {
        // The read finishes even when the caller is cancelled, so the data is freed here, not lost.
        let layer = await Task.detached { () -> ToolpathsLayer? in
            guard let data = try? NativeToolpaths.read(path: path.value) else { return nil }
            let box = data.bounds
            return ToolpathsLayer(
                path: path,
                data: data,
                bounds: LayerBounds(
                    min: Vector3(x: Double(box[0]), y: Double(box[1]), z: Double(box[2])),
                    max: Vector3(x: Double(box[3]), y: Double(box[4]), z: Double(box[5]))
                ),
                statistics: data.statistics.toStatistics(),
                memory: memory
            )
        }.value
        // Kotlin's ensureActive(): a cancelled load frees what it read.
        if Task.isCancelled {
            layer?.release()
            return nil
        }
        return layer
    }
}

/// Kotlin's == of two Pair<Int, Int>?.
private func samePair(_ a: (first: Int, second: Int), _ b: (first: Int, second: Int)?) -> Bool {
    guard let b else { return false }
    return a.first == b.first && a.second == b.second
}

private extension NativeToolpathsStatistics {
    func toStatistics() -> ToolpathsStatistics {
        func usage(_ offset: Int, _ values: [Double]) -> FilamentUsage { FilamentUsage(meters: values[offset], grams: values[offset + 1]) }
        return ToolpathsStatistics(
            time: time.first ?? 0,
            stealthTime: time.getOrNull(1) ?? 0,
            prepareTime: prepareTime.first ?? 0,
            stealthPrepareTime: prepareTime.getOrNull(1) ?? 0,
            filamentPerRole: LinkedHashMap(
                roles.enumerated().compactMap { index, role in
                    ToolpathsRole.allCases.getOrNull(Int(role)).map { ($0, usage(index * 2, roleFilament)) }
                }
            ),
            modelFilament: usage(0, filament),
            supportFilament: usage(2, filament),
            flushedFilament: usage(4, filament),
            wipeTowerFilament: usage(6, filament),
            totalUsedFilament: totalUsedFilament,
            totalWeight: totalWeight,
            totalCost: totalCost,
            totalTravelDistance: totalTravelDistance,
            totalTravelMoves: Int(totalTravelMoves),
            totalSeamDistance: totalSeamDistance,
            totalFilamentChanges: Int(totalFilamentChanges),
            totalExtruderChanges: Int(totalExtruderChanges),
            totalToolChangeTime: totalToolChangeTime,
            moves: LinkedHashMap(
                ToolpathsMoveType.allCases
                    .filter { $0.ordinal < moveCounts.count }
                    .map { type in
                        let at = type.ordinal
                        return (type, MoveStatistics(count: Int(moveCounts[at]), time: moveTimes[at * 2], distance: moveDistances[at], stealthTime: moveTimes[at * 2 + 1]))
                    }
            ),
            filamentPerExtruder: LinkedHashMap(
                extruders.indices.filter { ($0 + 1) * 8 <= extruderFilament.count }.map { index in
                    func column(_ at: Int) -> FilamentUsage? {
                        extruderListed[index] & (1 << at) != 0 ? usage(index * 8 + at * 2, extruderFilament) : nil
                    }
                    return (Int(extruders[index]), ExtruderFilament(model: column(0), support: column(1), flushed: column(2), wipeTower: column(3)))
                }
            )
        )
    }
}

private extension NativeToolpathsSnapshot {
    func toView(_ markerShown: Bool) -> ToolpathsView {
        // GCodeViewer::render_legend()'s append_range(): highest value first.
        let range: [RangeLegend] = if rangeValues.isEmpty || rangePalette.isEmpty {
            []
        } else if rangeValues.count == 1 {
            [RangeLegend(value: rangeValues[0], color: Int(rangePalette[0]))]
        } else if rangeValues.count == 2 {
            [RangeLegend(value: rangeValues[1], color: Int(rangePalette[rangePalette.count - 1])), RangeLegend(value: rangeValues[0], color: Int(rangePalette[0]))]
        } else {
            (0..<min(rangeValues.count, rangePalette.count)).reversed().map { RangeLegend(value: rangeValues[$0], color: Int(rangePalette[$0])) }
        }
        let visibleLast = visibleRange.getOrNull(1) ?? 0
        let lastVisibleMove = max(moves.lastIndex { $0 <= visibleLast } ?? -1, 0)
        return ToolpathsView(
            viewType: ToolpathsViewType.allCases.getOrNull(Int(viewType)) ?? .featureType,
            layerZs: layersZs,
            lowerLayer: Int(layersRange.getOrNull(0) ?? 0),
            upperLayer: Int(layersRange.getOrNull(1) ?? 0),
            roles: roles.indices.compactMap { index in
                ToolpathsRole.allCases.getOrNull(Int(roles[index])).map {
                    RoleLegend(role: $0, color: Int(roleColors[index]), visible: roleVisible[index], time: roleTimes[index])
                }
            },
            options: options.indices.compactMap { index in
                ToolpathsOption.allCases.getOrNull(Int(options[index])).map {
                    OptionLegend(option: $0, color: Int(optionColors[index]), visible: optionVisible[index])
                }
            },
            travelsTime: travelsTime,
            estimatedTime: estimatedTime,
            range: range,
            moves: moves.map { Int($0) },
            lastVisibleMove: lastVisibleMove,
            toolColors: toolColors.map { Int($0) },
            usedExtruders: usedExtruders.map { Int($0) },
            currentLine: Int(currentLine),
            marker: markerShown && markerPosition.count == 3
                ? Vector3(x: Double(markerPosition[0]), y: Double(markerPosition[1]), z: Double(markerPosition[2]))
                : nil,
            vertex: markerShown ? vertex() : nil,
            timeMode: ToolpathsTimeMode.allCases.getOrNull(Int(timeMode)) ?? .normal,
            layerTimes: layerTimes,
            canExportToolpaths: visibleExtrusion
        )
    }

    func vertex() -> ToolpathsVertex? {
        if vertexValues.count < vertexValueCount || vertexKinds.count < vertexKindCount { return nil }
        let values = vertexValues
        return ToolpathsVertex(
            position: Vector3(x: Double(values[0]), y: Double(values[1]), z: Double(values[2])),
            type: ToolpathsMoveType.allCases.getOrNull(Int(vertexKinds[0])) ?? .noop,
            role: ToolpathsRole.allCases.getOrNull(Int(vertexKinds[1])),
            extrusion: vertexKinds[2] != 0,
            width: values[3],
            height: values[4],
            feedrate: values[5],
            acceleration: values[6],
            jerk: values[7],
            volumetricRate: values[8],
            fanSpeed: values[9],
            temperature: values[10],
            pressureAdvance: values[11],
            layerDuration: values[12],
            layer: Int(vertexKinds[3]),
            extruder: Int(vertexKinds[4]),
            color: Int(vertexKinds[5]),
            estimatedTime: values[13],
            time: values[14]
        )
    }

    /// Kotlin's NativeToolpathsSnapshot.speedProfile(), renamed beside the
    /// speedProfile it reads: Swift's names of a property and a method collide.
    func actualSpeedProfile() -> ActualSpeedProfile? {
        if speedProfile.isEmpty || speedRange.count < 2 { return nil }
        return ActualSpeedProfile(
            points: (0..<(speedProfile.count / 3)).map {
                ActualSpeedPoint(position: speedProfile[$0 * 3], speed: speedProfile[$0 * 3 + 1], internal: speedProfile[$0 * 3 + 2] != 0)
            },
            lowest: speedRange[0],
            highest: speedRange[1],
            levels: speedLevels.indices.map { (speedLevels[$0], Int(speedLevelColors.getOrNull($0) ?? 0)) }
        )
    }
}

private let vertexValueCount = 15
private let vertexKindCount = 6
