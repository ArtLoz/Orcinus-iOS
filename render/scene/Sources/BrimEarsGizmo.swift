// Port of :render:scene BrimEarsGizmo.kt of the Android version.

import CoreModel
import Foundation

/// The brim ears tool while it is open on the copy `copy` (GLGizmoBrimEars):
/// its ears and the ear the finger would place (`hover`, on the model where the
/// finger is), which the view draws as render_points() does, and its "Section
/// view" (`section`; nil for none), which clips the copy but not the ears; a
/// finger on the copy places ears, and on an ear selects, drags or removes it.
public struct BrimEarsView: Hashable, Sendable {
    public var copy: PlateInstanceId
    public var ears: [BrimEarView]
    public var hover: BrimEarView?
    public var section: PaintSectionView?

    public init(copy: PlateInstanceId, ears: [BrimEarView], hover: BrimEarView? = nil, section: PaintSectionView? = nil) {
        self.copy = copy
        self.ears = ears
        self.hover = hover
        self.section = section
    }
}

/// An ear as render_points() draws it: its centre in the world, its radius, and its state.
public struct BrimEarView: Hashable, Sendable {
    public var center: Vector3
    public var radius: Double
    public var state: BrimEarState

    public init(center: Vector3, radius: Double, state: BrimEarState) {
        self.center = center
        self.radius = radius
        self.state = state
    }
}

/// render_points()'s colours: an ear, a selected one, one that touches
/// nothing (is_error), the ear the mouse would place (is_hover), and the ear
/// the finger holds (m_hover_id).
public enum BrimEarState: Hashable, Sendable, CaseIterable { case normal, selected, error, hover, held }

/// What a finger does with the brim ears tool open, along a ray in world coordinates.
public enum BrimEarsTouch: Hashable, Sendable {
    /// The finger is on the copy: gizmo_event(Moving) shows the ear it would place.
    case explore(Explore)
    public struct Explore: Hashable, Sendable {
        public var origin: Vector3
        public var direction: Vector3

        public init(origin: Vector3, direction: Vector3) {
            self.origin = origin
            self.direction = direction
        }
    }

    /// The finger let go on the copy: gizmo_event(LeftDown) places an ear under it.
    case place(Place)
    public struct Place: Hashable, Sendable {
        public var origin: Vector3
        public var direction: Vector3

        public init(origin: Vector3, direction: Vector3) {
            self.origin = origin
            self.direction = direction
        }
    }

    /// Another finger came, so this one places nothing.
    case leave

    /// A tap on the ear at `index`: on_start_dragging() selects it alone.
    case select(Select)
    public struct Select: Hashable, Sendable {
        public var index: Int

        public init(index: Int) {
            self.index = index
        }
    }

    /// The ear at `index` dragged along the ray (on_dragging()).
    case drag(Drag)
    public struct Drag: Hashable, Sendable {
        public var index: Int
        public var origin: Vector3
        public var direction: Vector3

        public init(index: Int, origin: Vector3, direction: Vector3) {
            self.index = index
            self.origin = origin
            self.direction = direction
        }
    }

    /// The finger let the dragged ear go (on_stop_dragging()).
    case dropped(Dropped)
    public struct Dropped: Hashable, Sendable {
        public var index: Int

        public init(index: Int) {
            self.index = index
        }
    }

    /// A long press on the ear at `index`, as the right click: it goes.
    case delete(Delete)
    public struct Delete: Hashable, Sendable {
        public var index: Int

        public init(index: Int) {
            self.index = index
        }
    }
}

/// GLGizmoBrimEars.cpp's colours, and the cyan of the ear under the mouse.
enum BrimEarColors {
    static let def = ColorRgba(red: 0.7, green: 0.7, blue: 0.7, alpha: 1)
    static let selected = ColorRgba(red: 0, green: 0.5, blue: 0.5, alpha: 1)
    static let err = ColorRgba(red: 1, green: 0.3, blue: 0.3, alpha: 0.5)
    static let hover = ColorRgba(red: 0.7, green: 0.7, blue: 0.7, alpha: 0.5)
    static let held = ColorRgba(red: 0, green: 1, blue: 1, alpha: 1)

    static func of(_ state: BrimEarState) -> ColorRgba {
        switch state {
        case .normal: def
        case .selected: selected
        case .error: err
        case .hover: hover
        case .held: held
        }
    }
}

/// GLGizmoBrimEars's m_cylinder: smooth_cylinder(16, 1, 1).
private let brimEarCylinder: MeshData = smoothCylinderMesh(16, 1, 1)

/// render_points(): every ear a disc of its radius and 0.2 mm high, standing
/// up whatever the copy's rotation, in gouraud_light with emission 0.5 and
/// the scene's depth.
func brimEarsFrame(_ view: BrimEarsView) -> GizmoFrame {
    let meshes = (view.ears + [view.hover].compactMap { $0 }).map { ear in
        let world = Affine3().translated(ear.center.vec()) *
            Affine3([ear.radius, 0.0, 0.0, 0.0, 0.0, ear.radius, 0.0, 0.0, 0.0, 0.0, earHeight, 0.0, 0.0, 0.0, 0.0, 1.0])
        return GizmoMesh(earKey, brimEarCylinder, world, BrimEarColors.of(ear.state), emission: 0.5)
    }
    return GizmoFrame(lines: [], grabbers: [], sceneMeshes: meshes)
}

/// The ear a ray picks (its grabber), the nearest along the ray: the ray
/// crosses its disc within `slop` millimetres of its edge.
func brimEarAt(_ view: BrimEarsView, _ ray: Line3, _ slop: Double) -> Int? {
    let direction = ray.unitVector()
    if abs(direction.z) < 1e-9 { return nil }
    return view.ears.enumerated().compactMap { index, ear -> (first: Int, second: Double)? in
        let along = (ear.center.z + earHeight / 2 - ray.a.z) / direction.z
        if along < 0.0 { return nil }
        let crossing = ray.a + direction * along
        return hypot(crossing.x - ear.center.x, crossing.y - ear.center.y) <= ear.radius + slop ? (index, along) : nil
    }.min { $0.second < $1.second }?.first
}

/// render_points()'s scale of the cylinder's height.
private let earHeight = 0.2
private let earKey = "brim-ear"
