// Port of :core:model SectionView.kt of the Android version.

/// GLCanvas3D::SectionView of OrcaSlicer 2.5: the canvas-wide section, which
/// the Prepare and Preview pages share and the assembly view keeps one of its
/// own. `ratio` is how far the plane has swept through the objects' bounding
/// sphere from the camera's side (0 off, 1 the far side), `lastRatio` the
/// ratio it had before it was switched off, and `normal` the plane's normal,
/// nil until it is first aimed. The camera is the 3D view's, so aiming asks
/// the view for its direction: `aims` counts "Set viewing angle".
public struct SectionView: Hashable, Sendable {
    public var ratio: Double
    public var lastRatio: Double
    public var normal: Vector3?
    public var aims: Int

    public init(ratio: Double = 0.0, lastRatio: Double = 0.0, normal: Vector3? = nil, aims: Int = 0) {
        self.ratio = ratio
        self.lastRatio = lastRatio
        self.normal = normal
        self.aims = aims
    }

    /// is_section_view_active().
    public var active: Bool { ratio > 0.0 }

    /// set_section_view_ratio(): clamped to 0..1; switched off, it keeps the
    /// ratio it had. Only the first cut faces the camera (a nil `normal`,
    /// which the view then aims); later ones keep their angle.
    public func withRatio(_ value: Double) -> SectionView {
        // coerceIn(0.0, 1.0)
        let clamped = value < 0.0 ? 0.0 : value > 1.0 ? 1.0 : value
        if clamped == ratio { return self }
        var copy = self
        copy.ratio = clamped
        copy.lastRatio = clamped == 0.0 ? ratio : lastRatio
        return copy
    }

    /// toggle_section_view(): off, or back at the ratio it had, else halfway.
    public func toggled() -> SectionView { withRatio(active ? 0.0 : lastRatio > 0.0 ? lastRatio : 0.5) }

    /// align_section_view_to_camera(): the view aims the plane along the camera's direction anew.
    public func aimedAgain() -> SectionView {
        var copy = self
        copy.aims = aims + 1
        return copy
    }

    /// _get_section_view_plane(): the plane sweeping the sphere about `center`
    /// of `radius` from the camera's side (0) to the far side (1), as
    /// ObjectClipper does; nil while it clips nothing.
    public func plane(_ center: Vector3, _ radius: Double) -> ClippingPlane? {
        guard let normal, active && radius > 0.0 else { return nil }
        let dot = normal.x * center.x + normal.y * center.y + normal.z * center.z
        return ClippingPlane(normal: normal, offset: dot + radius - 2.0 * radius * ratio)
    }
}

extension PlateState {
    /// volumes_bounding_box(true): the box of the copies on the current plate, as
    /// its centre and the radius of its sphere; nil on an empty plate.
    public func sectionViewSphere() -> (first: Vector3, second: Double)? {
        let boxes = copies().filter { plateOf($0) == currentPlate }.map { copy in
            let size = copy.inspection.dimensions
            let center = copy.inspection.boxCenter
            return (
                first: Vector3(
                    x: center.x - size.widthMillimeters / 2,
                    y: center.y - size.depthMillimeters / 2,
                    z: center.z - size.heightMillimeters / 2
                ),
                second: Vector3(
                    x: center.x + size.widthMillimeters / 2,
                    y: center.y + size.depthMillimeters / 2,
                    z: center.z + size.heightMillimeters / 2
                )
            )
        }
        if boxes.isEmpty { return nil }
        let min = Vector3(x: boxes.map(\.first.x).min()!, y: boxes.map(\.first.y).min()!, z: boxes.map(\.first.z).min()!)
        let max = Vector3(x: boxes.map(\.second.x).max()!, y: boxes.map(\.second.y).max()!, z: boxes.map(\.second.z).max()!)
        let center = Vector3(x: (min.x + max.x) / 2, y: (min.y + max.y) / 2, z: (min.z + max.z) / 2)
        let dx = max.x - min.x
        let dy = max.y - min.y
        let dz = max.z - min.z
        return (center, 0.5 * (dx * dx + dy * dy + dz * dz).squareRoot())
    }
}
