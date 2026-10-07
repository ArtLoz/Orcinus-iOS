// Port of :core:model BrimEarsModels.kt of the Android version.

/// GLGizmoBrimEars open on a copy: how far the window lets "Detection radius"
/// go (get_detection_radius_max()), how wide a new ear is
/// (get_brim_default_radius(), a diameter), and whether the object's brim type
/// is "painted", without which the ears take no effect.
public struct BrimEarsSetup: Hashable, Sendable {
    public var detectionRadiusMax: Double
    public var defaultHeadDiameter: Double
    public var painted: Bool

    public init(detectionRadiusMax: Double, defaultHeadDiameter: Double, painted: Bool) {
        self.detectionRadiusMax = detectionRadiusMax
        self.defaultHeadDiameter = defaultHeadDiameter
        self.painted = painted
    }
}

public enum BrimEarsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var setup: BrimEarsSetup

        public init(setup: BrimEarsSetup) {
            self.setup = setup
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// Where a ray hits the copy's model parts (`position`, in the object's
/// coordinates; unproject_on_mesh2()), and where an ear placed there stands
/// (`ear`: on the plate under it).
public struct BrimEarHit: Hashable, Sendable {
    public var position: Vector3
    public var ear: Vector3

    public init(position: Vector3, ear: Vector3) {
        self.position = position
        self.ear = ear
    }
}
