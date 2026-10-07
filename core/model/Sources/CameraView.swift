// Port of :core:model CameraView.kt of the Android version.

/// The directions Camera::select_view() looks from.
public enum CameraView: Hashable, Sendable, CaseIterable {
    case iso
    case left
    case right
    case top
    case bottom
    case front
    case rear
    case topFront
    case plate
}
