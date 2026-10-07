// Port of :render:scene MeshBooleanGizmo.kt of the Android version.

import CoreModel

/// GLGizmoMeshBoolean while it is open on the copy `copy`: the volumes it took
/// as the source and the tool, by their mesh files, which on_render() frames
/// in white and in Orca's green; a finger on a volume of the copy picks it
/// (gizmo_event()).
public struct MeshBooleanView: Hashable, Sendable {
    public var copy: PlateInstanceId
    public var source: String?
    public var tool: String?

    public init(copy: PlateInstanceId, source: String? = nil, tool: String? = nil) {
        self.copy = copy
        self.source = source
        self.tool = tool
    }
}
