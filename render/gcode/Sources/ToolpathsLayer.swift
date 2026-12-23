// Port of :render:gcode ToolpathsLayer.kt of the Android version.

import CoreConcurrency
import CoreModel
import Foundation
import NativeBridge
import RenderScene
import Synchronization

/// The toolpaths of a slice, drawn by OrcaSlicer's libvgcode over the plate as
/// the desktop Preview page draws G-code. Made by [load], which reads the file
/// off the main thread; the plate view it is given draws and releases it.
///
/// What the viewer shows is changed through this layer, as the desktop legend
/// and sliders change GCodeViewer: the requests are kept here and applied to
/// the viewer on the GL thread before it draws, since libvgcode uploads
/// textures when they change, and [view] reports the result. Kept here, they
/// also survive a new GL context, which gets a new viewer. The requests have a
/// lock of their own, apart from the viewer's: loading a large G-code or
/// changing what it shows takes the GL thread seconds, which the main thread
/// asking for the next change must not wait for.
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
    /// The preview's preferences when the G-code was loaded. Guarded by requests.
    private var display: ToolpathsDisplay
    /// A belt G-code shows its designed (upright) view, else its raw machine-frame G-code.
    private let designed: Bool
    /// GCodeViewer::is_belt_view(): the belt view of a belt G-code; nil for any other.
    public let belt: ToolpathsBelt?
    /// GCodeViewer's masses of the center of mass markers (m_plate_mass,
    /// m_object_masses, m_support_masses, m_body_masses), in the toolpaths'
    /// frame; the plate's alone for a G-code file the app opened.
    public let masses: [PrintedMass]

    private var viewer: NativeToolpathsViewer?

    /// Guards what is requested, from onChanged to dirty; the viewer and what it has applied are the GL thread's.
    /// iOS: Kotlin's synchronized(requests), which is reentrant.
    private let requests = NSRecursiveLock()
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
    private var appliedDisplay: ToolpathsDisplay?
    private var clippingPlane: ClippingPlane?

    // The view the last frame was drawn from, and the frame of the whole print once the view keeps still.
    private var drawnView: [Float]?
    private var drawnProjection: [Float]?
    private var drawnClippingPlane: ClippingPlane?
    /// iOS: Handler(Looper.getMainLooper()) with its Runnable settle, which a
    /// work item on the main queue stands for; removeCallbacks() cancels it.
    /// The work item posted last, under its own lock: Handler takes posts from any thread.
    private var pendingSettle: DispatchWorkItem?
    private let settler = NSLock()

    private func settle() {
        requests.withLock { onChanged }?()
    }

    /// A finger holds the view, which keeps drawing in part until it lets go.
    // @Volatile
    private let held = Atomic<Bool>(false)

    /// The last frame drew the print in part.
    // @Volatile
    private let drawnInPart = Atomic<Bool>(false)

    public func setHeld(_ held: Bool) {
        self.held.store(held, ordering: .sequentiallyConsistent)
        removeSettle()
        if !held && drawnInPart.load(ordering: .sequentiallyConsistent) { postSettle(after: 0) }
    }

    /// settler.removeCallbacks(settle).
    private func removeSettle() {
        settler.withLock {
            pendingSettle?.cancel()
            pendingSettle = nil
        }
    }

    /// settler.post(settle) without [millis], postDelayed() with them.
    private func postSettle(after millis: Int) {
        let item = DispatchWorkItem { self.settle() }
        settler.withLock {
            pendingSettle?.cancel()
            pendingSettle = item
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(millis), execute: item)
    }

    /// What the viewer shows, once it has drawn.
    public let view = StateFlow<ToolpathsView?>(nil)

    /// iOS: the first frame is drawn, which a large print takes a second for after [view] is told.
    public let drawn = StateFlow<Bool>(false)

    private init(
        path: ScenePath,
        data: NativeToolpathsData,
        bounds: LayerBounds,
        statistics: ToolpathsStatistics,
        memory: ToolpathsMemory,
        display: ToolpathsDisplay,
        designed: Bool,
        belt: ToolpathsBelt?,
        masses: [PrintedMass] = []
    ) {
        self.path = path
        self.data = data
        self.bounds = bounds
        self.statistics = statistics
        self.memory = memory
        self.display = display
        self.designed = designed
        self.belt = belt
        self.masses = masses
        viewType = memory.viewType ?? .featureType
        timeMode = memory.timeMode
        roleVisibility = memory.roleVisibility
        optionVisibility = memory.optionVisibility
    }

    public func setOnChanged(_ listener: (@Sendable () -> Void)?) {
        requests.withLock { onChanged = listener }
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

    /// The preview's preferences, which the Preferences dialog applies at once
    /// to the loaded preview; the view type it opens with waits for the next
    /// G-code.
    public func setDisplay(_ display: ToolpathsDisplay) {
        request { self.display = display }
    }

    /// The legend's toggle of a feature type.
    public func setRoleVisible(_ role: ToolpathsRole, _ visible: Bool) {
        request { roleVisibility[role] = visible }
    }

    /// The legend's toggle of a move option.
    public func setOptionVisible(_ option: ToolpathsOption, _ visible: Bool) {
        request { optionVisibility[option] = visible }
    }

    /// GCodeViewer::set_clipping_plane() of the canvas's section view, nil for
    /// none: a uniform of the shaders, so it waits for no [applyRequests].
    public func setClippingPlane(_ plane: ClippingPlane?) {
        let listener = requests.withLock { () -> (@Sendable () -> Void)? in
            if plane == clippingPlane { return nil }
            clippingPlane = plane
            return onChanged
        }
        listener?()
    }

    private func request(_ change: () -> Void) {
        let listener = requests.withLock {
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

    /// [prepare] readied the frame [draw] draws next, and whether it moves.
    private var prepared = false
    private var moving = false

    /// The plane the viewer clips with (a, b, c, d), as setClippingPlane() last gave it.
    private var appliedClippingPlane: [Float] = [0, 0, 0, 1]

    /// The segments drawn at most, 0 for all, as setSegmentBudget() last gave it; the shadow casters are the same.
    private var segmentBudget = 0

    /// GCodeViewer::m_paths_bounding_box of the loaded G-code, min x, y, z then max x, y, z.
    private var pathsBounds: [Float]?

    /// The viewer's state after the requests last applied, which the shadow casters are told from.
    private var applied: NativeToolpathsSnapshot?

    public func prepare(_ view: [Float], _ projection: [Float]) {
        lock.withLock {
            prepared = true
            if viewer == nil {
                if data == nil { data = try? NativeToolpaths.read(path: path.value, designed: designed) }
                guard let data else { return }
                guard let created = NativeToolpathsViewer() else { return }
                viewer = created
                created.load(data)
                self.data = nil
                // GCodeViewer::load_as_gcode(): the box of the extrusions, found once.
                pathsBounds = created.pathsBoundingBox()
                requests.withLock { dirty = true }
            }
            guard let viewer else { return }
            let rangesMoved = requests.withLock { () -> Bool in
                let wasDirty = dirty
                dirty = false
                return wasDirty
            } && applyRequests()
            // GCodeViewer::set_clipping_plane(): the normal flipped to match
            // ClippingPlane::distance(), so the side it points to, the camera's, is
            // cut away; none clips nothing.
            let plane = requests.withLock { clippingPlane }
            appliedClippingPlane = plane.map { [-Float($0.normal.x), -Float($0.normal.y), -Float($0.normal.z), Float($0.offset)] } ?? [0, 0, 0, 1]
            viewer.setClippingPlane(appliedClippingPlane)
            // While the camera moves, or the layers, the moves shown or the section do,
            // a print of millions of segments draws MOVING_SEGMENTS at most, which a
            // phone's GPU turns smoothly, where it draws the whole print a frame a second.
            // iOS: not one in so many, but without what the print hides inside itself and
            // with the pieces of a line drawn as one (libvgcode-ios-light-segments.patch).
            moving = held.load(ordering: .sequentiallyConsistent) || rangesMoved || plane != drawnClippingPlane
                || !contentEquals(view, drawnView) || !contentEquals(projection, drawnProjection)
            drawnView = view
            drawnProjection = projection
            drawnClippingPlane = plane
            segmentBudget = moving ? ToolpathsLayer.movingSegments : 0
            viewer.setSegmentBudget(segmentBudget)
        }
    }

    public func draw(_ view: [Float], _ projection: [Float]) {
        lock.withLock {
            if !prepared { prepare(view, projection) }
            prepared = false
            guard let viewer else { return }
            viewer.render(view: view, projection: projection)
            translucentLeft = viewer.hasTranslucent
            if !drawn.value { drawn.update { $0 = true } }
            drawnInPart.store(moving, ordering: .sequentiallyConsistent)
            // While a finger holds the view the whole print waits for it to let go;
            // a change without one, as of the layer slider or the mouse wheel, for
            // the change to stop.
            if moving && !held.load(ordering: .sequentiallyConsistent) {
                removeSettle()
                postSettle(after: ToolpathsLayer.settleMillis)
            }
        }
    }

    /// GCodeViewer::has_data(), and what the toolpaths it has cast for GLCanvas3D::_render_shadows().
    public func shadowCasters() -> LayerShadowCasters? {
        lock.withLock {
            guard let state = applied, let bounds = pathsBounds, let viewer, !state.roles.isEmpty else { return nil }
            return LayerShadowCasters(
                pathsBounds: LayerBounds(
                    min: Vector3(x: Double(bounds[0]), y: Double(bounds[1]), z: Double(bounds[2])),
                    max: Vector3(x: Double(bounds[3]), y: Double(bounds[4]), z: Double(bounds[5]))
                ),
                layerZs: state.layersZs,
                layersRange: state.layersRange.map { Int($0) },
                signature: viewer.shadowCastersSignature(pathsBounds: bounds, clippingPlane: appliedClippingPlane, budget: segmentBudget),
                beltView: belt != nil
            )
        }
    }

    public func drawShadowCasters(_ lightView: [Float], _ lightProjection: [Float], _ lightPosition: [Float]) {
        lock.withLock { viewer?.renderShadowCasters(view: lightView, projection: lightProjection, lightPosition: lightPosition) }
    }

    public func setShadowMap(_ textureUnit: Int, _ lightViewProjection: [Float], _ intensity: Float, _ texelSize: Float) {
        lock.withLock {
            viewer?.setShadowMap(textureUnit: textureUnit, lightViewProjection: lightViewProjection, intensity: intensity, texelSize: texelSize)
        }
    }

    public func setTone(_ exposure: Float, _ saturation: Float) {
        lock.withLock { viewer?.setTone(exposure: exposure, saturation: saturation) }
    }

    public func setLightTopDir(_ direction: [Float]) {
        lock.withLock { viewer?.setLightTopDir(direction) }
    }

    public func setGloss(_ gloss: Bool) {
        lock.withLock { viewer?.setGloss(gloss) }
    }

    /// The last [draw] left out the toolpaths of translucent filaments, which
    /// [drawTranslucent] draws: Kotlin's hasTranslucent, renamed beside the method.
    private var translucentLeft = false

    public func hasTranslucent() -> Bool {
        lock.withLock { translucentLeft }
    }

    public func drawTranslucent(_ view: [Float], _ projection: [Float]) {
        lock.withLock {
            if translucentLeft { viewer?.renderTranslucent(view: view, projection: projection) }
        }
    }

    /// What is requested of the viewer when the GL thread applies it.
    private struct Requested {
        let roles: [ToolpathsRole: Bool]
        let options: [ToolpathsOption: Bool]
        let layerRange: (first: Int, second: Int)?
        let visibleMoves: (first: Int, second: Int)?
    }

    /// Applies what is requested; whether the layers or the moves shown changed.
    private func applyRequests() -> Bool {
        guard let viewer else { return false }
        var rangesMoved = false
        if !loaded {
            loaded = true
            let first = self.snapshot(viewer)
            // GCodeViewer::load(): the view type the preview opens with.
            requests.withLock {
                memory.lock.withLock {
                    applyDefaultViewType(first.usedExtruders.count > 1)
                    // update_layers_slider(): the span stays at its heights while the top height does.
                    if layerRange == nil { layerRange = spanAfterReload(memory.span, first.layersZs) }
                }
            }
        }
        let shownDisplay = requests.withLock { display }
        if appliedDisplay != shownDisplay {
            viewer.setDisplay(
                translucent: shownDisplay.translucentFilaments,
                dim: shownDisplay.dimPreviousLayers,
                brightness: 0.01 * Float(shownDisplay.dimBrightness)
            )
            appliedDisplay = shownDisplay
        }
        let (type, mode) = requests.withLock { (viewType, timeMode) }
        if appliedViewType != type {
            viewer.setViewType(type.ordinal)
            appliedViewType = type
        }
        if appliedTimeMode != mode {
            viewer.setTimeMode(mode.ordinal)
            appliedTimeMode = mode
        }
        var snapshot = self.snapshot(viewer)
        let requested = requests.withLock { () -> Requested in
            if resetVisible {
                resetVisible = false
                for role in snapshot.roles {
                    if let known = ToolpathsRole.allCases.getOrNull(Int(role)) { roleVisibility[known] = true }
                }
            }
            return Requested(roles: roleVisibility, options: optionVisibility, layerRange: layerRange, visibleMoves: visibleMoves)
        }
        var toggled = false
        for (index, role) in snapshot.roles.enumerated() {
            guard let wanted = ToolpathsRole.allCases.getOrNull(Int(role)).flatMap({ requested.roles[$0] }) else { continue }
            if wanted != snapshot.roleVisible[index] {
                viewer.toggleExtrusionRoleVisibility(Int(role))
                toggled = true
            }
        }
        for (index, option) in snapshot.options.enumerated() {
            guard let wanted = ToolpathsOption.allCases.getOrNull(Int(option)).flatMap({ requested.options[$0] }) else { continue }
            if wanted != snapshot.optionVisible[index] {
                viewer.toggleOptionVisibility(Int(option))
                toggled = true
            }
        }
        if let layers = requested.layerRange, !samePair(layers, appliedLayerRange) {
            let last = max(snapshot.layersZs.count - 1, 0)
            viewer.setLayersViewRange(min(max(layers.first, 0), last), min(max(layers.second, 0), last))
            rangesMoved = appliedLayerRange != nil
            appliedLayerRange = layers
            appliedVisibleMoves = nil
            toggled = true
        }
        if let moves = requested.visibleMoves, !samePair(moves, appliedVisibleMoves) || toggled {
            viewer.setViewVisibleRange(moves.first, moves.second)
            rangesMoved = rangesMoved || !samePair(moves, appliedVisibleMoves)
            appliedVisibleMoves = moves
        }
        snapshot = self.snapshot(viewer)
        applied = snapshot
        remember(snapshot)
        // GCodeViewer::render(): m_show_marker stays on from the first time the
        // visible moves end before the last, until the G-code is loaded again.
        markerShown = markerShown || !snapshot.atEnd
        // The widget keeps the data it was last given (set_actual_speed_data()).
        if let profile = snapshot.actualSpeedProfile() { speedProfile = profile }
        var shown = snapshot.toView(markerShown, shownDisplay.translucentFilaments)
        shown.speedProfile = speedProfile
        view.update { $0 = shown }
        return rangesMoved
    }

    /// The viewer's state; a belt G-code's layers are told by their print Z
    /// (GCodeViewer::get_layers_zs() returns m_belt_layer_zs), which the slider
    /// labels and the codes on the layers use, while there is one per layer.
    private func snapshot(_ viewer: NativeToolpathsViewer) -> NativeToolpathsSnapshot {
        var snapshot = viewer.snapshot()
        if let zs = belt?.layerZs, !zs.isEmpty, zs.count == snapshot.layersZs.count { snapshot.layersZs = zs }
        return snapshot
    }

    /// GCodeViewer::apply_default_view_type(), with the requests and the memory
    /// locked: a fixed view type, the one picked last ("last"), or Filament for
    /// a print of several filaments and Line Type for one ("auto"); applied only
    /// when it changes, so a view type picked by hand survives a reslice.
    private func applyDefaultViewType(_ multiMaterial: Bool) {
        let preference = display.defaultViewType
        var key = preference
        let type: ToolpathsViewType
        if preference == "last" {
            type = viewTypeOfConfigName(display.lastViewType) ?? .featureType
        } else if let fixed = viewTypeOfConfigName(preference) {
            type = fixed
        } else {
            // "auto", or an unknown value written by a newer version.
            key = multiMaterial ? "auto_multi_material" : "auto_single_material"
            type = multiMaterial ? .colorPrint : .featureType
        }
        if memory.appliedDefaultViewTypeKey == key { return }
        memory.appliedDefaultViewTypeKey = key
        viewType = type
    }

    /// What the next G-code starts from: the viewer's settings and the slider's span now.
    private func remember(_ snapshot: NativeToolpathsSnapshot) {
        requests.withLock { memory.lock.withLock { rememberLocked(snapshot) } }
    }

    private func rememberLocked(_ snapshot: NativeToolpathsSnapshot) {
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

    public func release() {
        lock.withLock {
            removeSettle()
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
        appliedDisplay = nil
        applied = nil
        pathsBounds = nil
        prepared = false
        translucentLeft = false
        requests.withLock { dirty = true }
    }

    /// The segments drawn while the view moves. iOS: an iPad of 2022 (A14) draws so many
    /// in 20 ms, and four in five of them in 15; Android's 130 000 are about forty frames a
    /// second on a Pixel 8 Pro.
    private static let movingSegments = 400_000

    /// How long the view keeps still before the whole print is drawn.
    private static let settleMillis = 250

    /// Reads the toolpaths the engine wrote to [path], which start from what
    /// [memory] kept of the G-code before; null when the file cannot be read.
    /// A belt G-code shows its designed view while [designed], else its raw
    /// machine-frame G-code (the View menu's "Show raw G-code (belt only)").
    public static func load(
        _ path: ScenePath,
        _ memory: ToolpathsMemory = ToolpathsMemory(),
        display: ToolpathsDisplay = ToolpathsDisplay(),
        designed: Bool = true
    ) async -> ToolpathsLayer? {
        // The read finishes even when the caller is cancelled, so the data is freed here, not lost.
        let layer = await Task.detached { () -> ToolpathsLayer? in
            guard let data = try? NativeToolpaths.read(path: path.value, designed: designed) else { return nil }
            let box = data.bounds
            return ToolpathsLayer(
                path: path,
                data: data,
                bounds: LayerBounds(
                    min: Vector3(x: Double(box[0]), y: Double(box[1]), z: Double(box[2])),
                    max: Vector3(x: Double(box[3]), y: Double(box[4]), z: Double(box[5]))
                ),
                statistics: data.statistics.toStatistics(),
                memory: memory,
                display: display,
                designed: designed,
                belt: data.belt.map { belt in
                    ToolpathsBelt(
                        angle: belt.angle,
                        designedShown: designed && belt.designed,
                        nozzleAxis: Vector3(x: Double(belt.nozzleAxis[0]), y: Double(belt.nozzleAxis[1]), z: Double(belt.nozzleAxis[2])),
                        layerZs: belt.layerZs
                    )
                },
                masses: data.masses?.toMasses() ?? []
            )
        }.value
        // Kotlin's ensureActive(): a cancelled load frees what it read.
        if Task.isCancelled {
            layer?.release()
            return nil
        }
        if let layer { memory.lock.withLock { memory.beltViewShown = layer.belt != nil } }
        return layer
    }
}

/// Kotlin's FloatArray.contentEquals() of [a] and [b] (null for none), which compares the floats by their bits.
private func contentEquals(_ a: [Float], _ b: [Float]?) -> Bool {
    guard let b, a.count == b.count else { return false }
    return zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern }
}

/// Kotlin's == of two Pair<Int, Int>?.
private func samePair(_ a: (first: Int, second: Int), _ b: (first: Int, second: Int)?) -> Bool {
    guard let b else { return false }
    return a.first == b.first && a.second == b.second
}

private extension NativeToolpathsMasses {
    func toMasses() -> [PrintedMass] {
        var layer = 0
        return kinds.indices.map { index in
            let box = index * 6
            let count = Int(layerCounts[index])
            let printedUpToLayer = (0..<count).map { offset -> MassSum in
                let at = (layer + offset) * 11
                return MassSum(
                    mass: sums[at],
                    volume: sums[at + 1],
                    moment: Vector3(x: sums[at + 2], y: sums[at + 3], z: sums[at + 4]),
                    second: Vector3(x: sums[at + 5], y: sums[at + 6], z: sums[at + 7]),
                    cross: Vector3(x: sums[at + 8], y: sums[at + 9], z: sums[at + 10])
                )
            }
            layer += count
            return PrintedMass(
                kind: CenterOfMassKind.allCases[Int(kinds[index])],
                printedUpToLayer: printedUpToLayer,
                boxMin: boxDefined[index] ? Vector3(x: boxes[box], y: boxes[box + 1], z: boxes[box + 2]) : nil,
                boxMax: boxDefined[index] ? Vector3(x: boxes[box + 3], y: boxes[box + 4], z: boxes[box + 5]) : nil,
                assembly: assembly[index]
            )
        }
    }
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
    func toView(_ markerShown: Bool, _ translucentFilaments: Bool) -> ToolpathsView {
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
            // GCodeViewer::shown_filament_color(): opaque unless the filaments are drawn translucent.
            toolColors: toolColors.map { translucentFilaments ? Int(UInt32(bitPattern: $0)) : Int(UInt32(bitPattern: $0)) | opaque },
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

/// The alpha of an opaque ARGB colour.
private let opaque = 0xFF00_0000

private let vertexValueCount = 15
private let vertexKindCount = 6
