// Port of :core:model LayerEditingModels.kt of the Android version.

/// LayerHeightEditActionType: what a press on the variable layer height bar does to the band of layers around it.
public enum LayerHeightEdit: Hashable, Sendable, CaseIterable {
    /// "Remove detail": thicker layers.
    case increase

    /// "Add detail": thinner layers.
    case decrease

    /// "Reset to base": the layers go back toward the plain layer height.
    case reduce

    /// "Smoothing"
    case smooth
}

/// GLCanvas3D::LayersEditing of an object: its layer height [profile] (z and
/// layer height pairs), the [layers] it makes (generate_object_layers(): the
/// bottom and top of every layer from the bed up), the object's height
/// ([objectMaxZ]), the slicing parameters the bar and the colours of the
/// layers scale with, and whether the profile is the plain one Reset has
/// nothing to undo ([fixed], check_object_layers_fixed()).
public struct LayerEditing: Hashable, Sendable {
    public var profile: [Double]
    public var layers: [Double]
    public var objectMaxZ: Double
    public var layerHeight: Double
    public var minLayerHeight: Double
    public var maxLayerHeight: Double
    public var objectPrintZHeight: Double
    public var fixed: Bool

    public init(
        profile: [Double],
        layers: [Double],
        objectMaxZ: Double,
        layerHeight: Double,
        minLayerHeight: Double,
        maxLayerHeight: Double,
        objectPrintZHeight: Double,
        fixed: Bool
    ) {
        self.profile = profile
        self.layers = layers
        self.objectMaxZ = objectMaxZ
        self.layerHeight = layerHeight
        self.minLayerHeight = minLayerHeight
        self.maxLayerHeight = maxLayerHeight
        self.objectPrintZHeight = objectPrintZHeight
        self.fixed = fixed
    }
}

public enum LayerEditingOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var editing: LayerEditing

        public init(editing: LayerEditing) {
            self.editing = editing
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}
