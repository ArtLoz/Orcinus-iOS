// Port of :feature:prepare PrepareUiState.kt of the Android version: the cut
// gizmo's state, the file's last declarations (CutMode to CutKind).

import CoreModel
import Foundation
import RenderScene

/// GLGizmoCut3D while it is open on the copy at [instance] of the object with
/// the [mesh] file, cutting with a plane: the plane in world coordinates, the
/// bounding box of the copy's solid parts it started in, what the engine said of
/// the plane, "After cut", and the gizmo's own snapshots of its plane, which
/// Undo and Redo go through while it is open.
public struct CutMode: Hashable, Sendable {
    public var mesh: ScenePath
    public var instance: Int
    /// GLGizmoCut3D::bounding_box(); null until the engine reported it.
    public var boundsMin: Vector3?
    public var boundsMax: Vector3?
    /// The plane (ObjectCut.plane); null until the bounding box is known.
    public var plane: Transform3?
    /// What the engine said of [describedPlane], the plane as it stood when it was asked.
    public var described: CutPlaneDescription?
    public var describedPlane: Transform3?
    public var keepUpper: Bool
    public var keepLower: Bool
    /// "Cut to parts"
    public var keepAsParts: Bool
    public var placeOnCutUpper: Bool
    public var placeOnCutLower: Bool
    /// "Flip" (m_rotate_upper and m_rotate_lower).
    public var flipUpper: Bool
    public var flipLower: Bool
    /// ModelObject::cut_connectors: where the connectors stand on the plane.
    public var connectors: [CutConnector]
    /// m_selected: the indexes of the selected connectors.
    public var selectedConnectors: Set<Int>
    /// m_connectors_editing: the connectors' window is open and a touch on the section adds one.
    public var editingConnectors: Bool
    /// The connector the window adds and sets.
    public var connectorSettings: CutConnectorSettings
    /// m_snap_space_proportion and m_snap_bulge_proportion.
    public var snapSpace: Double
    public var snapBulge: Double
    /// The connectors as they stood when the engine described the plane.
    public var describedConnectors: [CutConnector]?
    /// m_mode: "Planar" or "Dovetail".
    public var kind: CutKind
    /// m_groove with m_groove_count and m_groove_gap, and their initial values, which the resets bring back.
    public var groove: CutGroove
    public var grooveInit: CutGroove
    /// The plane or the grooves are being dragged (m_dragging, m_groove_editing):
    /// the dovetail cut's parts are not worked out meanwhile.
    public var shaping: Bool
    /// The grooves as they stood when the engine described the plane; null for the planar cut.
    public var describedGroove: CutGroove?
    /// m_part_selection: the pieces a long press (a right click) split the
    /// object into at [partsPlane], each going to the upper part or the lower
    /// one; null while the halves fall as the plane has them.
    public var parts: [CutPreviewPart]?
    public var partsPlane: Transform3?
    /// Where the pieces went when the engine described the plane.
    public var describedParts: [Bool]?
    /// "Draw cut line" (Shift + drag): the next drag of a finger lays the plane across its line.
    public var drawingLine: Bool
    /// The copy's offset, which the cut line checks its plane against.
    public var instanceOffset: Vector3
    /// The gizmo's snapshots on the Undo stack (on_save()), each taken before
    /// its action, and once Undo was pressed the state it left last (the
    /// topmost snapshot); [snapshot] is the one shown, or past the last while
    /// the gizmo stands as it does now, which no snapshot holds yet.
    public var snapshots: [CutSnapshot]
    public var snapshot: Int
    /// m_ar_plane_center and m_start_dragging_m: the plane as the last change
    /// that was let go left it, which a snapshot keeps while a grabber is
    /// still dragging it.
    public var archivedPlane: Transform3?

    public init(
        mesh: ScenePath,
        instance: Int,
        boundsMin: Vector3? = nil,
        boundsMax: Vector3? = nil,
        plane: Transform3? = nil,
        described: CutPlaneDescription? = nil,
        describedPlane: Transform3? = nil,
        keepUpper: Bool = true,
        keepLower: Bool = true,
        keepAsParts: Bool = false,
        placeOnCutUpper: Bool = true,
        placeOnCutLower: Bool = false,
        flipUpper: Bool = false,
        flipLower: Bool = false,
        connectors: [CutConnector] = [],
        selectedConnectors: Set<Int> = [],
        editingConnectors: Bool = false,
        connectorSettings: CutConnectorSettings = CutConnectorSettings(),
        snapSpace: Double = CutMode.snapSpace,
        snapBulge: Double = CutMode.snapBulge,
        describedConnectors: [CutConnector]? = nil,
        kind: CutKind = .planar,
        groove: CutGroove = CutGroove(),
        grooveInit: CutGroove = CutGroove(),
        shaping: Bool = false,
        describedGroove: CutGroove? = nil,
        parts: [CutPreviewPart]? = nil,
        partsPlane: Transform3? = nil,
        describedParts: [Bool]? = nil,
        drawingLine: Bool = false,
        instanceOffset: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0),
        snapshots: [CutSnapshot] = [],
        snapshot: Int = 0,
        archivedPlane: Transform3? = nil
    ) {
        self.mesh = mesh
        self.instance = instance
        self.boundsMin = boundsMin
        self.boundsMax = boundsMax
        self.plane = plane
        self.described = described
        self.describedPlane = describedPlane
        self.keepUpper = keepUpper
        self.keepLower = keepLower
        self.keepAsParts = keepAsParts
        self.placeOnCutUpper = placeOnCutUpper
        self.placeOnCutLower = placeOnCutLower
        self.flipUpper = flipUpper
        self.flipLower = flipLower
        self.connectors = connectors
        self.selectedConnectors = selectedConnectors
        self.editingConnectors = editingConnectors
        self.connectorSettings = connectorSettings
        self.snapSpace = snapSpace
        self.snapBulge = snapBulge
        self.describedConnectors = describedConnectors
        self.kind = kind
        self.groove = groove
        self.grooveInit = grooveInit
        self.shaping = shaping
        self.describedGroove = describedGroove
        self.parts = parts
        self.partsPlane = partsPlane
        self.describedParts = describedParts
        self.drawingLine = drawingLine
        self.instanceOffset = instanceOffset
        self.snapshots = snapshots
        self.snapshot = snapshot
        self.archivedPlane = archivedPlane
    }

    /// m_bb_center, where reset_cut_plane() puts the plane.
    public var boundsCenter: Vector3? {
        guard let min = boundsMin else { return nil }
        guard let max = boundsMax else { return nil }
        return Vector3(x: (min.x + max.x) / 2.0, y: (min.y + max.y) / 2.0, z: (min.z + max.z) / 2.0)
    }

    /// m_radius: BoundingBoxf3::radius(), half the diagonal of the bounding box.
    public var radius: Double {
        guard let min = boundsMin else { return 0.0 }
        guard let max = boundsMax else { return 0.0 }
        let x = max.x - min.x
        let y = max.y - min.y
        let z = max.z - min.z
        return 0.5 * sqrt(x * x + y * y + z * z)
    }

    /// is_cut_plane_init: the plane stands where reset_cut_plane() puts it.
    public var planeAtStart: Bool {
        guard let plane else { return true }
        return CutPlanes.isUnrotated(plane) && CutPlanes.center(plane) == boundsCenter
    }

    /// can_perform_cut() of a planar cut: something is kept, the connectors'
    /// window is closed and none of them is invalid.
    public var canPerform: Bool {
        plane != nil && (keepUpper || keepLower) && !editingConnectors &&
            (kind == .dovetail ? grooveValid : connectorsValid && !(parts != nil && partsOneObject))
    }

    /// The pieces as the engine takes them: where they were made and where each goes.
    public var partSelection: CutPartSelection? {
        guard let pieces = parts else { return nil }
        guard let at = partsPlane else { return nil }
        return CutPartSelection(plane: at, selected: pieces.map { $0.upper })
    }

    /// PartSelection::is_one_object(): every solid piece goes to the part the first one goes to.
    public var partsOneObject: Bool {
        guard let pieces = parts else { return true }
        if pieces.count < 2 { return true }
        return pieces.allSatisfy { $0.modifier || $0.upper == pieces[0].upper }
    }

    /// has_valid_groove(), as the engine found it for this very plane and grooves.
    public var grooveValid: Bool { describedPlane == plane && describedGroove == groove && described?.validGroove == true }

    /// The parts the dovetail cut makes, shown in the object's place while nothing is dragged.
    public var previewParts: [CutPreviewPart] {
        if kind == .dovetail && !shaping && describedPlane == plane && describedGroove == groove {
            described?.previewParts ?? []
        } else if kind == .planar {
            parts ?? []
        } else {
            []
        }
    }

    /// m_invalid_connectors_idxs is empty, as the engine found it for these very connectors.
    public var connectorsValid: Bool {
        connectors.isEmpty ||
            (describedConnectors == connectors && describedParts == parts?.map { $0.upper } && (described?.invalidConnectors ?? []).isEmpty)
    }

    /// The invalid connectors, as far as the engine described these very ones.
    public var invalidConnectors: Set<Int> { describedConnectors == connectors ? Set(described?.invalidConnectors ?? []) : [] }

    /// "Add connectors" (or "Edit connectors"): both parts kept, not cut to parts, and pieces going to both.
    public var canEditConnectors: Bool { keepUpper && keepLower && !keepAsParts && kind == .planar && !(parts != nil && partsOneObject) }

    /// render_build_size(): the size of the transformed bounding box.
    public var buildVolume: Vector3? { described.map { Vector3(x: $0.max.x - $0.min.x, y: $0.max.y - $0.min.y, z: $0.max.z - $0.min.z) } }

    public var canUndo: Bool { snapshot > 0 }
    public var canRedo: Bool { snapshot < snapshots.count - 1 }

    /// Plater::TakeSnapshot of a GizmoAction before its action: the gizmo as it
    /// is now joins the stack, and the snapshots undone before are gone, the
    /// one shown with them (UndoRedo::StackImpl::take_snapshot()).
    public func snapshotted() -> CutMode {
        var mode = self
        mode.snapshots = Array(snapshots.prefix(snapshot)) + [current()]
        mode.snapshot = snapshot + 1
        return mode
    }

    /// Undo (StackImpl::undo()): the state the gizmo stands in is captured
    /// first while no snapshot holds it, so Redo comes back to it, and the
    /// snapshot before comes back.
    public func undone() -> CutMode {
        if !canUndo { return self }
        var captured = self
        if snapshot == snapshots.count { captured.snapshots = snapshots + [current()] }
        return captured.restored(snapshot - 1)
    }

    /// Redo: the snapshot after the one shown comes back.
    public func redone() -> CutMode { canRedo ? restored(snapshot + 1) : self }

    /// on_load() of the snapshot at [index].
    public func restored(_ index: Int) -> CutMode {
        let saved = snapshots[index]
        var mode = self
        mode.plane = saved.plane
        mode.archivedPlane = saved.plane
        mode.keepUpper = saved.keepUpper
        mode.keepLower = saved.keepLower
        mode.flipUpper = saved.flipUpper
        mode.flipLower = saved.flipLower
        mode.connectors = saved.connectors
        mode.editingConnectors = saved.editingConnectors
        mode.kind = saved.kind
        mode.groove.depth = saved.groove.depth
        mode.groove.width = saved.groove.width
        mode.groove.flapsAngle = saved.groove.flapsAngle
        mode.groove.angle = saved.groove.angle
        mode.groove.depthTolerance = saved.groove.depthTolerance
        mode.groove.widthTolerance = saved.groove.widthTolerance
        mode.selectedConnectors = []
        mode.connectorSettings = connectorSettings.validated()
        // on_load(): the pieces go (reset_cut_by_contours()).
        mode.parts = nil
        mode.partsPlane = nil
        mode.snapshot = index
        return mode
    }

    public func current() -> CutSnapshot {
        CutSnapshot(
            plane: archivedPlane ?? plane,
            keepUpper: keepUpper,
            keepLower: keepLower,
            flipUpper: flipUpper,
            flipLower: flipLower,
            connectors: connectors,
            editingConnectors: editingConnectors,
            kind: kind,
            groove: groove
        )
    }

    /// init_input_window_data() and validate_connector_settings(): the window
    /// shows what the selected connectors have in common, and with none
    /// selected what it adds, anything left undefined taking its default.
    public func withSelection(_ selected: Set<Int>) -> CutMode {
        let chosen = selected.compactMap { connectors.getOrNull($0) }
        var mode = self
        mode.selectedConnectors = selected
        mode.connectorSettings = chosen.isEmpty ? connectorSettings.validated() : CutConnectorSettings.of(chosen)
        return mode
    }

    // GLGizmoCut3D::m_snap_space_proportion and m_snap_bulge_proportion.
    public static let snapSpace = 0.3
    public static let snapBulge = 0.15
}

/// The connector GLGizmoCut3D's window adds and sets: m_connector_type,
/// m_connector_style, m_connector_shape_id, the depth (m_connector_depth_ratio,
/// in millimetres) and the size across (m_connector_size) with their
/// tolerances, and the turn in radians (m_connector_angle). A value is null
/// where the selected connectors differ (UndefFloat and Undef).
public struct CutConnectorSettings: Hashable, Sendable {
    public var type: CutConnectorType?
    public var style: CutConnectorStyle?
    public var shape: CutConnectorShape?
    public var depth: Double?
    public var depthTolerance: Double?
    public var size: Double?
    public var sizeTolerance: Double?
    public var angle: Double?

    public init(
        type: CutConnectorType? = .plug,
        style: CutConnectorStyle? = .prism,
        shape: CutConnectorShape? = .circle,
        depth: Double? = 3.0,
        depthTolerance: Double? = 0.1,
        size: Double? = 2.5,
        sizeTolerance: Double? = 0.0,
        angle: Double? = 0.0
    ) {
        self.type = type
        self.style = style
        self.shape = shape
        self.depth = depth
        self.depthTolerance = depthTolerance
        self.size = size
        self.sizeTolerance = sizeTolerance
        self.angle = angle
    }

    /// validate_connector_settings()
    public func validated() -> CutConnectorSettings {
        CutConnectorSettings(
            type: type ?? .plug,
            style: style ?? .prism,
            shape: shape ?? .circle,
            depth: depth ?? 3.0,
            depthTolerance: depthTolerance ?? 0.1,
            size: size ?? 2.5,
            sizeTolerance: sizeTolerance ?? 0.0,
            angle: angle ?? 0.0
        )
    }

    /// init_input_window_data(): the values [connectors] share, null where they differ.
    public static func of(_ connectors: [CutConnector]) -> CutConnectorSettings {
        func common<T: Equatable>(_ value: (CutConnector) -> T) -> T? {
            var distinct: [T] = []
            for each in connectors.map(value) where !distinct.contains(each) {
                distinct.append(each)
            }
            return distinct.count == 1 ? distinct[0] : nil
        }
        return CutConnectorSettings(
            type: common { $0.type },
            style: common { $0.style },
            shape: common { $0.shape },
            depth: common { $0.height },
            depthTolerance: common { $0.heightTolerance },
            size: common { 2.0 * $0.radius },
            sizeTolerance: common { 2.0 * $0.radiusTolerance },
            angle: common { $0.zAngle }
        )
    }
}

/// What GLGizmoCut3D::on_save() keeps of the planar cut, with the object's cut connectors.
public struct CutSnapshot: Hashable, Sendable {
    public var plane: Transform3?
    public var keepUpper: Bool
    public var keepLower: Bool
    public var flipUpper: Bool
    public var flipLower: Bool
    public var connectors: [CutConnector]
    public var editingConnectors: Bool
    public var kind: CutKind
    public var groove: CutGroove

    public init(
        plane: Transform3?,
        keepUpper: Bool,
        keepLower: Bool,
        flipUpper: Bool,
        flipLower: Bool,
        connectors: [CutConnector] = [],
        editingConnectors: Bool = false,
        kind: CutKind = .planar,
        groove: CutGroove = CutGroove()
    ) {
        self.plane = plane
        self.keepUpper = keepUpper
        self.keepLower = keepLower
        self.flipUpper = flipUpper
        self.flipLower = flipLower
        self.connectors = connectors
        self.editingConnectors = editingConnectors
        self.kind = kind
        self.groove = groove
    }
}

/// GLGizmoCut3D::CutMode: a plane, or a plane with dovetail grooves.
public enum CutKind: Hashable, Sendable, CaseIterable { case planar, dovetail }
