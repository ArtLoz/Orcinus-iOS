// Port of :render:scene ImexCarriages.kt of the Android version.

import CoreModel
import Foundation

extension ImexCarriage {
    /// render_markers()' place of a secondary carriage for the primary's [primary]
    /// position on the plate standing at [origin]: a tracked axis translates the
    /// primary by the gap between the two zone centres (pos + term), a mirrored
    /// one reflects it about their midpoint (term - pos). The plan's terms are of
    /// the plate at the origin, where a mirrored term is the sum of two zone
    /// centres, so another plate adds twice its origin to it.
    func positionFrom(_ primary: Vec3, _ origin: Vec3) -> Vec3 {
        let x = mirrorX ? xTerm + 2.0 * origin.x - primary.x : primary.x + xTerm
        let y = mirrorY ? yTerm + 2.0 * origin.y - primary.y : primary.y + yTerm
        return Vec3(x: x, y: y, z: primary.z)
    }
}

/// The ghosts of the current plate as the renderer draws them
/// (PartPlate::m_imex_ghost_volumes): the secondary heads, and the copies of
/// the plate by their index in the scene.
internal final class SceneImexGhosts: @unchecked Sendable {
    let heads: [SceneImexGhostHead]
    let copies: Set<Int>

    init(heads: [SceneImexGhostHead], copies: Set<Int>) {
        self.heads = heads
        self.copies = copies
    }

    /// The volumes calc_imex_ghosts() merges into a copy's ghost: its model parts, not the paint over them.
    func ghosts(_ volume: SceneObject) -> Bool {
        copies.contains(volume.index) && volume.index != wipeTowerIndex && !volume.modifier && !volume.overlay && !volume.hidden
    }
}

/// A secondary head's ghosts: imex_head_transform() on the plate at the origin, and their colour.
internal final class SceneImexGhostHead: @unchecked Sendable {
    let head: Int
    private let transform: Affine3
    let color: ColorRgba

    init(head: Int, transform: Affine3, color: ColorRgba) {
        self.head = head
        self.transform = transform
        self.color = color
    }

    /// update_imex_ghost_transforms(): the ghost of a volume standing at
    /// [world] (the live transformation a drag gives it), on the plate at
    /// [origin]: the head's transformation, moved to that plate, before the
    /// volume's own.
    func world(_ origin: Vec3, _ world: Affine3) -> Affine3 { Affine3().translated(origin) * transform * Affine3().translated(-origin) * world }
}

/// GLCanvas3D::_picking_pass_imex_ghosts()' ray_hits_bbox(): the standard slab
/// test of the ray from [origin] along [direction] against [box]; a hit has its
/// nearest entry before its farthest exit, and the exit in front of the origin.
internal func rayHitsBox(_ origin: Vec3, _ direction: Vec3, _ box: Box3) -> Bool {
    var near = -Double.infinity
    var far = Double.infinity
    let o = [origin.x, origin.y, origin.z]
    let d = [direction.x, direction.y, direction.z]
    let low = [box.min.x, box.min.y, box.min.z]
    let high = [box.max.x, box.max.y, box.max.z]
    for i in 0..<3 {
        if abs(d[i]) < 1e-12 {
            if o[i] < low[i] || o[i] > high[i] { return false }
        } else {
            var t1 = (low[i] - o[i]) / d[i]
            var t2 = (high[i] - o[i]) / d[i]
            if t1 > t2 { swap(&t1, &t2) }
            near = max(near, t1)
            far = min(far, t2)
            if near > far { return false }
        }
    }
    return far >= 0.0
}
