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

    /// Readies the frame drawn with the camera's column-major view and
    /// projection matrices, before the view asks anything else of it, so the
    /// shadow casters ([shadowCasters], [drawShadowCasters]) are the toolpaths
    /// [draw] then draws. A layer [draw] finds unprepared prepares itself.
    func prepare(_ view: [Float], _ projection: [Float])

    /// Draws with the camera's column-major view and projection matrices.
    func draw(_ view: [Float], _ projection: [Float])

    /// Whether the last [draw] left something see-through out, which
    /// [drawTranslucent] draws over the finished scene, as GLCanvas3D draws
    /// the toolpaths of translucent filaments after the SSAO pass
    /// (_render_gcode_translucent()).
    func hasTranslucent() -> Bool

    /// Draws what [draw] left out, over the scene and in its depth.
    func drawTranslucent(_ view: [Float], _ projection: [Float])

    /// GLCanvas3D::_render_shadows() of the preview: what the layer casts into
    /// the realistic view's shadow map; nil while it has nothing to draw
    /// (GCodeViewer::has_data()), which leaves the shadows to the plate's objects.
    func shadowCasters() -> LayerShadowCasters?

    /// GCodeViewer::render_shadow_casters(): the depth of what the layer casts,
    /// seen from the light with its column-major view and projection matrices
    /// and from [lightPosition] (x, y, z), into the shadow map the view has bound.
    func drawShadowCasters(_ lightView: [Float], _ lightProjection: [Float], _ lightPosition: [Float])

    /// GCodeViewer::set_shadow_map(): the shadow map [draw] and [drawTranslucent]
    /// read in [textureUnit], with the light's column-major view-projection
    /// matrix and the size of a texel; an [intensity] of 0 reads none.
    func setShadowMap(_ textureUnit: Int, _ lightViewProjection: [Float], _ intensity: Float, _ texelSize: Float)

    /// GCodeViewer::set_tone(): the exposure and saturation of what [draw] shades; 1 and 1 change nothing.
    func setTone(_ exposure: Float, _ saturation: Float)

    /// GCodeViewer::set_light_top_dir(): the direction to the top light in eye space, x, y, z.
    func setLightTopDir(_ direction: [Float])

    /// GCodeViewer::set_gloss(): whether what [draw] shades catches an untinted highlight.
    func setGloss(_ gloss: Bool)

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
    public func prepare(_ view: [Float], _ projection: [Float]) {}

    public func hasTranslucent() -> Bool { false }

    public func drawTranslucent(_ view: [Float], _ projection: [Float]) {}

    public func shadowCasters() -> LayerShadowCasters? { nil }

    public func drawShadowCasters(_ lightView: [Float], _ lightProjection: [Float], _ lightPosition: [Float]) {}

    public func setShadowMap(
        _ textureUnit: Int,
        _ lightViewProjection: [Float],
        _ intensity: Float,
        _ texelSize: Float
    ) {}

    public func setTone(_ exposure: Float, _ saturation: Float) {}

    public func setLightTopDir(_ direction: [Float]) {}

    public func setGloss(_ gloss: Bool) {}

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

/// What a [PlateLayer] casts into the realistic view's shadow map, for
/// GLCanvas3D::_render_shadows() to fit the map to.
public final class LayerShadowCasters: @unchecked Sendable {
    /// GCodeViewer::get_paths_bounding_box(): the box of the extrusions, its
    /// minimum above its maximum when there are none.
    public let pathsBounds: LayerBounds
    /// GCodeViewer::get_layers_zs(): the Z of every layer.
    public let layerZs: [Float]
    /// get_layers_z_range(): the lowest and highest layer shown.
    public let layersRange: [Int]
    /// GCodeViewer::shadow_casters_signature(): changes whenever the casters do.
    public let signature: Int64
    /// GCodeViewer::is_belt_view(): the layers are tilted and their Zs are print Zs, which bound none of the toolpaths.
    public let beltView: Bool

    public init(
        pathsBounds: LayerBounds,
        layerZs: [Float],
        layersRange: [Int],
        signature: Int64,
        beltView: Bool = false
    ) {
        self.pathsBounds = pathsBounds
        self.layerZs = layerZs
        self.layersRange = layersRange
        self.signature = signature
        self.beltView = beltView
    }
}
