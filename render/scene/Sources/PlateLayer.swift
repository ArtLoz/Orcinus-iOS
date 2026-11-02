// Port of :render:scene PlateLayer.kt of the Android version.

import CoreModel

/// Something the plate view draws in its OpenGL ES context after the bed, as
/// OrcaSlicer's preview draws the G-code toolpaths (GLCanvas3D::_render_gcode()).
///
/// The view owns a layer it is given: [onContextCreated], [draw] and [release]
/// come from its GL thread, or from the main thread once that thread has ended,
/// and a layer the view no longer shows is released. A released layer may be
/// drawn again, when the view comes back, and then prepares itself anew.
public protocol PlateLayer: AnyObject, Sendable {
    /// The space the layer draws in, so the camera's clipping planes keep it.
    var bounds: LayerBounds { get }

    /// A new GL context: what the layer made in an earlier one is gone. The view has made nothing in it yet.
    func onContextCreated()

    /// Draws with the camera's column-major view and projection matrices.
    func draw(_ view: [Float], _ projection: [Float])

    /// Frees what the layer holds.
    func release()

    /// [listener] asks the view to draw again after the layer changed; it may be called from any thread.
    func setOnChanged(_ listener: (@Sendable () -> Void)?)

    /// A finger or a mouse button holds the view ([held]), or no longer does:
    /// a layer that draws in part while the view moves draws whole once it is
    /// let go. Called on the main thread.
    func setHeld(_ held: Bool)
}

extension PlateLayer {
    public func setOnChanged(_ listener: (@Sendable () -> Void)?) {}

    public func setHeld(_ held: Bool) {}
}

/// An axis-aligned box in world coordinates, in millimetres.
public struct LayerBounds: Hashable, Sendable {
    public var min: Vector3
    public var max: Vector3

    public init(min: Vector3, max: Vector3) {
        self.min = min
        self.max = max
    }
}
