// Port of :render:scene OrcaCamera.kt of the Android version.

import CoreModel
import Foundation

// Java's Math.toDegrees(x) is x * (180 / Double.pi), and Math.toRadians(x) x * (Double.pi / 180).

/// OrcaSlicer's scene camera (src/slic3r/GUI/Camera.cpp), ported line by line.
/// The camera orbits a target at a fixed distance and zooms by scaling the
/// view frustum rather than by moving, so framing and gestures behave as on
/// desktop. The 3D view uses the perspective projection, OrcaSlicer's default;
/// the G-code thumbnails the orthographic one.
internal final class OrcaCamera: @unchecked Sendable {
    /// Camera::EType::Ortho; the perspective projection otherwise.
    var orthographic = false

    /// Degrees above the plate: 90 looks straight down.
    private(set) var zenit = 45.0
    private(set) var zoom = 1.0
    private(set) var distance = OrcaCamera.defaultDistance
    private(set) var target = Vec3.zero
    private(set) var viewMatrix = Affine3()
    private var viewRotation = Quaternion.identity

    private(set) var viewportWidth = 1
    private(set) var viewportHeight = 1

    /// Everything the view may show; limits how far out the camera zooms.
    var sceneBox: Box3?

    private(set) var nearZ = 0.0
    private(set) var farZ = 0.0

    /// Column-major projection from the last applyProjection().
    private(set) var projectionMatrix = [Double](repeating: 0.0, count: 16)

    init() {
        setDefaultOrientation()
    }

    func setViewport(_ width: Int, _ height: Int) {
        viewportWidth = max(width, 1)
        viewportHeight = max(height, 1)
    }

    func dirRight() -> Vec3 { viewMatrix.linearRow(0) }

    func dirUp() -> Vec3 { viewMatrix.linearRow(1) }

    func dirForward() -> Vec3 { -viewMatrix.linearRow(2) }

    func position() -> Vec3 { viewMatrix.inverse().translation() }

    func isLookingDownward() -> Bool { dirForward().dot(Vec3.unitZ) < 0.0 }

    func translate(_ displacement: Vec3) {
        if !displacement.isZero() {
            viewMatrix = viewMatrix.translated(-displacement)
            updateTarget()
        }
    }

    func setTarget(_ newTarget: Vec3) {
        updateTarget()
        let displacement = newTarget - target
        if !displacement.isZero() {
            target = newTarget
            viewMatrix = viewMatrix.translated(-displacement)
        }
    }

    func setZoom(_ value: Double) {
        var clamped = value
        // Don't allow to zoom too far outside the scene.
        let zoomMin = minZoom()
        if zoomMin > 0.0 { clamped = max(clamped, zoomMin) }
        // Don't allow to zoom too close to the scene.
        zoom = min(clamped, OrcaCamera.maxZoom)
    }

    /// What Camera::load_camera_view() takes from another camera, as each canvas
    /// keeps the shared camera's view while another canvas shows: its target,
    /// zoom, scene box, view and zenit. The type and the distance stay the
    /// camera's own.
    final class View: @unchecked Sendable {
        let target: Vec3
        let zoom: Double
        let sceneBox: Box3?
        let viewMatrix: Affine3
        let viewRotation: Quaternion
        let zenit: Double

        init(target: Vec3, zoom: Double, sceneBox: Box3?, viewMatrix: Affine3, viewRotation: Quaternion, zenit: Double) {
            self.target = target
            self.zoom = zoom
            self.sceneBox = sceneBox
            self.viewMatrix = viewMatrix
            self.viewRotation = viewRotation
            self.zenit = zenit
        }
    }

    func view() -> View {
        View(target: target, zoom: zoom, sceneBox: sceneBox, viewMatrix: viewMatrix, viewRotation: viewRotation, zenit: zenit)
    }

    /// The camera's view as numbers, which a page keeps through the activity's recreation (a turn, a resized window).
    func saveState() -> [Double] {
        [target.x, target.y, target.z, zoom, distance, zenit, viewRotation.w, viewRotation.x, viewRotation.y, viewRotation.z] +
            viewMatrix.elements()
    }

    /// The view [saveState] gave; false for numbers it did not give.
    func restoreState(_ state: [Double]) -> Bool {
        if state.count != OrcaCamera.savedStateSize { return false }
        target = Vec3(x: state[0], y: state[1], z: state[2])
        zoom = state[3]
        distance = state[4]
        zenit = state[5]
        viewRotation = Quaternion(w: state[6], x: state[7], y: state[8], z: state[9])
        viewMatrix = Affine3(Array(state[10..<OrcaCamera.savedStateSize]))
        return true
    }

    /// Camera::load_camera_view()
    func loadView(_ view: View) {
        target = view.target
        zoom = view.zoom
        sceneBox = view.sceneBox
        viewMatrix = view.viewMatrix
        viewRotation = view.viewRotation
        zenit = view.zenit
    }

    func selectPlateView() { selectView(CameraView.plate) }

    /// Camera::select_view(): the camera looks at its target from [view], as far away as it is.
    func selectView(_ view: CameraView) {
        switch view {
        case .iso: setDefaultOrientation()
        case .left: lookAt(target - Vec3.unitX * distance, target, Vec3.unitZ)
        case .right: lookAt(target + Vec3.unitX * distance, target, Vec3.unitZ)
        case .top: lookAt(target + Vec3.unitZ * distance, target, Vec3.unitY)
        case .bottom: lookAt(target - Vec3.unitZ * distance, target, -Vec3.unitY)
        case .front: lookAt(target - Vec3.unitY * distance, target, Vec3.unitZ)
        case .rear: lookAt(target + Vec3.unitY * distance, target, Vec3.unitZ)
        case .topFront, .plate:
            lookAt(target - Vec3.unitY * (0.707 * distance) + Vec3.unitZ * (0.707 * distance), target, Vec3.unitY + Vec3.unitZ)
        }
    }

    /// PartPlateList::select_plate_view(): the plate view of [center], from as far as the camera is.
    func selectPlateView(_ center: Vec3) {
        lookAt(Vec3(x: center.x, y: center.y, z: distance), center, Vec3.unitY)
        selectPlateView()
    }

    func zoomToBox(_ box: Box3, _ marginFactor: Double = OrcaCamera.defaultZoomToBoxMarginFactor) {
        let factor = calcZoomToBoundingBoxFactor(box, marginFactor)
        if factor > 0.0 {
            zoom = factor
            setTarget(box.center())
        }
    }

    func rotateOnSphereWithTarget(_ deltaAzimuthRad: Double, _ deltaZenitRad: Double, _ applyLimits: Bool, _ rotationTarget: Vec3) {
        var deltaZenit = deltaZenitRad
        zenit += deltaZenit * (180 / Double.pi)
        if applyLimits {
            if zenit > 90.0 {
                deltaZenit -= (zenit - 90.0) * (Double.pi / 180)
                zenit = 90.0
            } else if zenit < -90.0 {
                deltaZenit -= (zenit + 90.0) * (Double.pi / 180)
                zenit = -90.0
            }
        }

        let translation = viewMatrix.translation() + viewRotation.rotate(rotationTarget)
        let rotZ = Quaternion.angleAxis(deltaAzimuthRad, Vec3.unitZ)
        viewRotation = (viewRotation * (rotZ * Quaternion.angleAxis(deltaZenit, rotZ.conjugate().rotate(dirRight())))).normalized()
        viewMatrix = Affine3.fromPositionOrientation(viewRotation.rotate(-rotationTarget) + translation, viewRotation)
    }

    /// Camera::rotate_on_sphere(): about the camera's own target.
    func rotateOnSphere(_ deltaAzimuthRad: Double, _ deltaZenitRad: Double, _ applyLimits: Bool) {
        rotateOnSphereWithTarget(deltaAzimuthRad, deltaZenitRad, applyLimits, target)
    }

    /// Camera::rotate_local_around_target(): the free camera's virtual track ball.
    func rotateLocalAroundTarget(_ rotationRad: Vec3) {
        let angle = rotationRad.norm()
        if abs(angle) > OrcaCamera.epsilon {
            let translation = viewMatrix.translation() + viewRotation.rotate(target)
            let axis = viewRotation.conjugate().rotate(rotationRad.normalized())
            viewRotation = (viewRotation * Quaternion.angleAxis(angle, axis)).normalized()
            viewMatrix = Affine3.fromPositionOrientation(viewRotation.rotate(-target) + translation, viewRotation)
            updateZenit()
        }
    }

    /// Camera::get_view_rotation(), as the rows of its matrix.
    func viewRotationRows() -> [Vec3] { viewRotation.toRotationRows() }

    /// Camera::set_rotation(): the camera turned to the rotation of the rows [rows] about its target.
    func setRotation(_ rows: [Vec3]) {
        let translation = viewMatrix.translation() + viewRotation.rotate(target)
        viewRotation = Quaternion.fromRotationRows(rows).normalized()
        viewMatrix = Affine3.fromPositionOrientation(viewRotation.rotate(-target) + translation, viewRotation)
        updateZenit()
    }

    /// Camera::recover_from_free_camera(): the right vector back parallel to the plate.
    func recoverFromFreeCamera() {
        if abs(dirRight().z) > OrcaCamera.epsilon { lookAt(position(), target, Vec3.unitZ) }
    }

    /// Computes the projection matrix with the frustum's z range tightened around [box].
    func applyProjection(_ box: Box3) {
        let (near, far) = calcTightFrustumZsAround(box)
        nearZ = near
        farZ = far

        let inverseZoom = 1.0 / zoom
        var w = 0.5 * Double(viewportWidth) * inverseZoom
        var h = 0.5 * Double(viewportHeight) * inverseZoom
        if orthographic {
            projectionMatrix = OrcaCamera.ortho(-w, w, -h, h, nearZ, farZ)
            return
        }
        // Scale the near plane to keep width and height constant on the plane at z = distance.
        let scale = nearZ / distance
        w *= scale
        h *= scale
        projectionMatrix = OrcaCamera.perspective(-w, w, -h, h, nearZ, farZ)
    }

    func minZoom() -> Double { sceneBox.map { 0.2 * calcZoomToBoundingBoxFactor($0) } ?? -1.0 }

    /// GLCanvas3D::mouse_ray(): the line through the near and the far plane
    /// under a point of the viewport, in pixels from the top left.
    func mouseRay(_ x: Double, _ y: Double) -> Line3? {
        guard let inverse = Matrix4.inverse(Matrix4.multiply(projectionMatrix, viewMatrix.elements())) else { return nil }
        func unproject(_ depth: Double) -> Vec3? {
            // igl::unproject() with the window y flipped, as _mouse_to_3d() does.
            let ndcX = 2.0 * x / Double(viewportWidth) - 1.0
            let ndcY = 2.0 * (Double(viewportHeight) - y) / Double(viewportHeight) - 1.0
            let ndcZ = 2.0 * depth - 1.0
            let w = inverse[3] * ndcX + inverse[7] * ndcY + inverse[11] * ndcZ + inverse[15]
            if w == 0.0 { return nil }
            return Vec3(
                x: (inverse[0] * ndcX + inverse[4] * ndcY + inverse[8] * ndcZ + inverse[12]) / w,
                y: (inverse[1] * ndcX + inverse[5] * ndcY + inverse[9] * ndcZ + inverse[13]) / w,
                z: (inverse[2] * ndcX + inverse[6] * ndcY + inverse[10] * ndcZ + inverse[14]) / w
            )
        }
        guard let a = unproject(0.0) else { return nil }
        guard let b = unproject(1.0) else { return nil }
        return Line3(a: a, b: b)
    }

    /// The point of the viewport, in pixels from the top left, that [point]
    /// projects to; null behind the eye, and null when it has no place on the
    /// screen: a measurement can come with NaN coordinates, which OrcaSlicer
    /// hands to ImGui as they are, while SwiftUI cannot place them.
    func project(_ point: Vec3) -> (first: Double, second: Double)? {
        let m = Matrix4.multiply(projectionMatrix, viewMatrix.elements())
        let w = m[3] * point.x + m[7] * point.y + m[11] * point.z + m[15]
        if !(w > 0.0) { return nil }
        let ndcX = (m[0] * point.x + m[4] * point.y + m[8] * point.z + m[12]) / w
        let ndcY = (m[1] * point.x + m[5] * point.y + m[9] * point.z + m[13]) / w
        let x = (ndcX + 1.0) * 0.5 * Double(viewportWidth)
        let y = Double(viewportHeight) - (ndcY + 1.0) * 0.5 * Double(viewportHeight)
        return x.isFinite && y.isFinite ? (x, y) : nil
    }

    /// Camera::look_at()
    internal func lookAt(_ position: Vec3, _ lookTarget: Vec3, _ up: Vec3) {
        let unitZ = (position - lookTarget).normalized()
        let unitX = up.cross(unitZ).normalized()
        let unitY = unitZ.cross(unitX).normalized()

        target = lookTarget
        distance = (position - lookTarget).norm()
        let newPosition = target + unitZ * distance

        viewMatrix = Affine3.fromRows(
            [unitX.x, unitX.y, unitX.z, -unitX.dot(newPosition)],
            [unitY.x, unitY.y, unitY.z, -unitY.dot(newPosition)],
            [unitZ.x, unitZ.y, unitZ.z, -unitZ.dot(newPosition)]
        )
        viewRotation = Quaternion.fromRotationRows([viewMatrix.linearRow(0), viewMatrix.linearRow(1), viewMatrix.linearRow(2)]).normalized()
        updateZenit()
    }

    private func setDefaultOrientation() {
        zenit = 45.0
        let thetaRad = -zenit * (Double.pi / 180)
        let phiRad = 45.0 * (Double.pi / 180)
        let sinTheta = sin(thetaRad)
        let cameraPosition = target + Vec3(x: sinTheta * sin(phiRad), y: sinTheta * cos(phiRad), z: cos(thetaRad)) * distance
        viewRotation = (Quaternion.angleAxis(thetaRad, Vec3.unitX) * Quaternion.angleAxis(phiRad, Vec3.unitZ)).normalized()
        viewMatrix = Affine3.fromPositionOrientation(viewRotation.rotate(-cameraPosition), viewRotation)
    }

    private func setDistance(_ value: Double) {
        if value < OrcaCamera.epsilon || value > 1.0e6 { return }
        if distance != value {
            viewMatrix = viewMatrix.translated(dirForward() * (value - distance))
            distance = value
            updateTarget()
        }
    }

    private func updateZenit() {
        zenit = (0.5 * Double.pi - acos(min(max(-dirForward().dot(Vec3.unitZ), -1.0), 1.0))) * (180 / Double.pi)
    }

    private func updateTarget() {
        let newTarget = position() + dirForward() * distance
        if !(newTarget - target).isZero() { target = newTarget }
    }

    private func calcTightFrustumZsAround(_ box: Box3) -> (first: Double, second: Double) {
        // box in eye space
        let eyeBox = box.transformed(viewMatrix)
        var near = -eyeBox.max.z
        var far = -eyeBox.min.z

        // apply margin
        near -= OrcaCamera.frustumZMargin
        far += OrcaCamera.frustumZMargin

        // ensure min size
        if far - near < OrcaCamera.frustumMinZRange {
            let midZ = 0.5 * (near + far)
            let halfSize = 0.5 * OrcaCamera.frustumMinZRange
            near = midZ - halfSize
            far = midZ + halfSize
        }

        if near < OrcaCamera.frustumMinNearZ {
            let delta = OrcaCamera.frustumMinNearZ - near
            setDistance(distance + delta)
            near += delta
            far += delta
        }
        return (near, far)
    }

    private func calcZoomToBoundingBoxFactor(_ box: Box3, _ marginFactor: Double = OrcaCamera.defaultZoomToBoxMarginFactor) -> Double {
        if box.maxSize() == 0.0 { return -1.0 }

        // project the box vertices on a plane perpendicular to the camera forward axis
        // then calculates the vertices coordinate on this plane along the camera xy axes
        let right = dirRight()
        let up = dirUp()
        let forward = dirForward()
        let center = box.center()

        var minX = Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        for vertex in box.corners() {
            let offset = vertex - center
            let onPlane = offset - forward * offset.dot(forward)
            let x = onPlane.dot(right)
            let y = onPlane.dot(up)
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, x)
            maxY = max(maxY, y)
        }

        let dx = (maxX - minX) * marginFactor
        let dy = (maxY - minY) * marginFactor
        if dx <= 0.0 || dy <= 0.0 { return -1.0 }
        return min(Double(viewportWidth) / dx, Double(viewportHeight) / dy)
    }

    static let defaultDistance = 1000.0
    static let defaultZoomToBoxMarginFactor = 1.025
    static let maxZoom = 250.0
    private static let frustumMinZRange = 50.0
    private static let frustumMinNearZ = 100.0
    private static let frustumZMargin = 10.0
    private static let epsilon = 1e-4
    private static let savedStateSize = 26

    /// Camera::apply_projection() for the orthographic type, column-major.
    private static func ortho(_ left: Double, _ right: Double, _ bottom: Double, _ top: Double, _ near: Double, _ far: Double) -> [Double] {
        let inverseDx = 1.0 / (right - left)
        let inverseDy = 1.0 / (top - bottom)
        let inverseDz = 1.0 / (far - near)
        return [
            2.0 * inverseDx, 0.0, 0.0, 0.0,
            0.0, 2.0 * inverseDy, 0.0, 0.0,
            0.0, 0.0, -2.0 * inverseDz, 0.0,
            -(left + right) * inverseDx, -(bottom + top) * inverseDy, -(near + far) * inverseDz, 1.0,
        ]
    }

    /// Camera::apply_projection() for the perspective type, column-major.
    private static func perspective(_ left: Double, _ right: Double, _ bottom: Double, _ top: Double, _ near: Double, _ far: Double) -> [Double] {
        let inverseDx = 1.0 / (right - left)
        let inverseDy = 1.0 / (top - bottom)
        let inverseDz = 1.0 / (far - near)
        return [
            2.0 * near * inverseDx, 0.0, 0.0, 0.0,
            0.0, 2.0 * near * inverseDy, 0.0, 0.0,
            (left + right) * inverseDx, (bottom + top) * inverseDy, -(near + far) * inverseDz, -1.0,
            0.0, 0.0, -2.0 * near * far * inverseDz, 0.0,
        ]
    }
}
