// Port of :render:scene ViewNavigator.kt of the Android version.

import CoreModel
import Foundation

// kotlin.math's acos, sin and cos of a Float compute in double precision; so do these.

/// ImGuizmo::ViewManipulate() as OrcaSlicer's fork has it, the 3D navigator
/// (GLCanvas3D::_render_3d_navigator()): a cube seen as the camera sees the
/// plate, with 27 boxes — its faces, edges and corners — each of which turns the
/// camera to look from its side, and which a finger drags to turn the camera.
///
/// The matrices are ImGuizmo's matrix_t: 16 floats, m[i][j] = m16[i * 4 + j],
/// with vectors multiplied from the left, which is the column-major layout of
/// the view matrix OrcaSlicer hands it. The navigator's space has Y up; see
/// [navigatorView].
internal final class ViewNavigator: @unchecked Sendable {
    private var dragging = false
    private var clicking = false
    private var interpolationUp = Vec4.zero
    private var interpolationDir = Vec4.zero
    private var interpolationFrames = 0

    /// The box the finger pressed (overBox), highlighted while it stays down.
    private(set) var pressedBox = -1

    /// What the navigator draws for [view] in a square of [size] pixels at the origin, with the box [highlighted] lit.
    func draw(_ view: [Float], _ size: Float, _ highlighted: Int) -> NavigatorDrawing {
        let (cubeView, res) = cube(view)
        var faces: [NavigatorFace] = []
        var panels: [NavigatorPanel] = []
        var labels: [NavigatorLabel] = []
        for iFace in 0..<6 {
            guard let face = self.face(iFace, cubeView) else { continue }
            faces.append(
                NavigatorFace(
                    corners: [Vec2(x: 0, y: 0), Vec2(x: 0, y: 2), Vec2(x: 2, y: 2), Vec2(x: 2, y: 0)].map { p in
                        Self.worldToPos((face.dx * p.x + face.dy * p.y + face.origin) * (0.5 * face.invert), res, size)
                    },
                    viewNormal: face.viewNormal
                )
            )
            for iPanel in 0..<9 {
                let p = Vec2(x: Self.panelPosition[iPanel].x * 2, y: Self.panelPosition[iPanel].y * 2)
                let s = Vec2(x: Self.panelSize[iPanel].x * 2, y: Self.panelSize[iPanel].y * 2)
                let corners = [
                    face.dx * p.x + face.dy * p.y,
                    face.dx * p.x + face.dy * (p.y + s.y),
                    face.dx * (p.x + s.x) + face.dy * (p.y + s.y),
                    face.dx * (p.x + s.x) + face.dy * p.y,
                ].map { Self.worldToPos(($0 + face.origin) * (0.5 * face.invert), res, size) }
                panels.append(NavigatorPanel(corners: corners, pressed: highlighted >= 0 && face.box(iPanel) == highlighted))
            }
            labels.append(label(iFace, face, res, size))
        }
        // draw axis
        let origin = Vec4(x: -0.5, y: -0.5, z: -0.5)
        let axes = (0..<3).map { i -> NavigatorAxis in
            let dirAxis = Self.directionUnary[i]
            var visible = false
            let mid = origin + dirAxis * 0.5
            let eye = Vec4(x: 0, y: 0, z: 0.5).normalized()
            for j in 1...2 {
                let f = (mid + Self.directionUnary[(i + j) % 3] * 0.5).transformVector(cubeView).normalized()
                if f.dot(eye) > 0 {
                    visible = true
                    break
                }
            }
            return NavigatorAxis(
                axis: i,
                start: Self.worldToPos(origin, res, size),
                end: Self.worldToPos(origin + dirAxis, res, size),
                label: Self.worldToPos(origin + dirAxis * 1.2, res, size),
                visible: visible
            )
        }
        return NavigatorDrawing(faces: faces, panels: panels, labels: labels, axes: axes)
    }

    /// The finger went down at ([x], [y]) in the navigator: the box under it, of
    /// a face turned towards the camera, is clicked unless the finger moves.
    /// False when it is on no box.
    func press(_ view: [Float], _ x: Float, _ y: Float, _ size: Float) -> Bool {
        let (cubeView, res) = cube(view)
        let (rayOrigin, rayVector) = Self.cameraRay(res, x, y, size)
        for iFace in 0..<6 {
            guard let face = self.face(iFace, cubeView) else { continue }
            let n = face.normal
            let facePlan = Self.buildPlan(n * 0.5, n)
            let len = Self.intersectRayPlane(rayOrigin, rayVector, facePlan)
            let posOnPlan = rayOrigin + rayVector * len - n * 0.5
            let localx = Self.directionUnary[face.perpX].dot(posOnPlan) * face.invert + 0.5
            let localy = Self.directionUnary[face.perpY].dot(posOnPlan) * face.invert + 0.5
            for iPanel in 0..<9 {
                let from = Self.panelPosition[iPanel]
                let to = Vec2(x: from.x + Self.panelSize[iPanel].x, y: from.y + Self.panelSize[iPanel].y)
                if localx > from.x && localx < to.x && localy > from.y && localy < to.y {
                    pressedBox = face.box(iPanel)
                    clicking = true
                    dragging = true
                    interpolationFrames = 0
                    return true
                }
            }
        }
        return false
    }

    /// The finger moved by ([dx], [dy]) desktop pixels: a click becomes a drag,
    /// which turns [view] (ImGuizmo's pitch and yaw about the navigator's up);
    /// null when it does not change.
    func drag(_ view: [Float], _ dx: Float, _ dy: Float) -> [Float]? {
        if clicking {
            clicking = false
            pressedBox = -1
        }
        if !dragging || (dx == 0 && dy == 0) { return nil }
        let deltaX = dy * 0.01
        let deltaY = dx * 0.01
        let up = Vec4(x: view[4], y: view[5], z: view[6])
        let dir = Vec4(x: view[8], y: view[9], z: view[10])
        // Calculate the rotation along x-axis
        var rotX = Float(acos(Double(min(max(up.dot(Self.referenceUp), -1), 1))))
        if up.z < 0 { rotX *= -1 }
        let referenceRight = Vec4(x: 1, y: 0, z: 0)
        let referenceForward = Vec4(x: 0, y: 0, z: 1)
        var f2 = referenceForward.transformVector(Self.rotationAxis(referenceRight, rotX))
        // Then calculate the rotation along y-axis
        var rotY = Float(acos(Double(min(max(dir.dot(f2), -1), 1))))
        if dir.x < 0 { rotY *= -1 }
        // Apply deltas
        rotX += deltaX
        rotY += deltaY
        // Clamp
        rotX = min(max(rotX, -0.5 * Self.piF), 0.5 * Self.piF)
        // Calculate new rotation matrix
        let rx = Self.rotationAxis(referenceRight, rotX)
        f2 = Self.referenceUp.transformVector(rx)
        let ry = Self.rotationAxis(f2, rotY)
        return Self.multiply(rx, ry)
    }

    /// The finger went up: a click turns the camera over the next frames; the box clicked, or -1.
    func release() -> Int {
        var clicked = -1
        if clicking {
            // apply new view direction
            let cx = pressedBox / 9
            let cy = (pressedBox - cx * 9) / 3
            let cz = pressedBox % 3
            interpolationDir = Vec4(x: Float(1 - cx), y: Float(1 - cy), z: Float(1 - cz)).normalized()
            interpolationUp = if abs(interpolationDir.dot(Self.referenceUp)) > 1 - 0.01 {
                pressedBox == 10 ? Vec4(x: 1, y: 0, z: 0) : Vec4(x: -1, y: 0, z: 0)
            } else {
                Self.referenceUp
            }
            interpolationFrames = Self.interpolationFrames
            clicked = pressedBox
        }
        clicking = false
        dragging = false
        pressedBox = -1
        return clicked
    }

    /// Whether a click still turns the camera.
    var turning: Bool { interpolationFrames > 0 }

    /// A frame of the turn a click started: [view] a step closer to the box's side.
    func step(_ view: [Float], _ length: Float) -> [Float]? {
        if interpolationFrames <= 0 { return nil }
        interpolationFrames -= 1
        let viewInverse = Self.inverse(view)
        let position = Vec4(x: viewInverse[12], y: viewInverse[13], z: viewInverse[14])
        let viewDir = Vec4(x: viewInverse[8], y: viewInverse[9], z: viewInverse[10])
        let camTarget = position - viewDir * length
        let newDir = viewDir.lerp(interpolationDir, 0.2).normalized()
        let newEye = camTarget + newDir * length
        return Self.lookAt(newEye, camTarget, interpolationUp)
    }

    /// The cube's view (its camera looks at it from where the view looks) and its view-projection.
    private func cube(_ view: [Float]) -> (first: [Float], second: [Float]) {
        let viewInverse = Self.inverse(view)
        let dir = Vec4(x: viewInverse[8], y: viewInverse[9], z: viewInverse[10])
        let up = Vec4(x: viewInverse[4], y: viewInverse[5], z: viewInverse[6])
        let eye = dir * Self.cubeDistance
        let cubeView = Self.lookAt(eye, Vec4.zero, up)
        let cubeProjection = Self.orthographic(-1, 1, -1, 1, 0.01, 1000)
        return (cubeView, Self.multiply(cubeView, cubeProjection))
    }

    /// A face turned towards the cube's camera, with its axes; null for one facing away.
    private func face(_ iFace: Int, _ cubeView: [Float]) -> Face? {
        let normalIndex = iFace % 3
        let perpX = (normalIndex + 1) % 3
        let perpY = (normalIndex + 2) % 3
        let invert: Float = iFace > 2 ? -1 : 1
        let n = Self.directionUnary[normalIndex] * invert
        let viewSpaceNormal = n.transformVector(cubeView).normalized()
        let viewSpacePoint = Vec4.zero.transformPoint(cubeView)
        // back face culling
        if Self.buildPlan(viewSpacePoint, viewSpaceNormal).w > 0 { return nil }
        return Face(normalIndex: normalIndex, perpX: perpX, perpY: perpY, invert: invert, viewNormal: viewSpaceNormal)
    }

    /// The face's label (FaceLabels), whose text maps onto the face as
    /// ViewManipulate() maps its vertices: by where three corners of the text
    /// go on the screen.
    private func label(_ iFace: Int, _ face: Face, _ res: [Float], _ size: Float) -> NavigatorLabel {
        var tdx = Self.directionUnary[face.perpX]
        var tdy = Self.directionUnary[face.perpY]
        var invertX: Float = 1
        var invertY: Float = 1
        switch iFace {
        case 0: // Back
            tdx = Self.directionUnary[2]
            tdy = Self.directionUnary[1]
            invertX = -1
            invertY = -1
        case 3: // Front
            tdx = Self.directionUnary[2]
            tdy = Self.directionUnary[1]
            invertX = -1
        case 1: invertY = -1 // Top
        case 4: // Bottom
            invertX = -1
            invertY = -1
        case 2: invertY = -1 // Right
        case 5: break // Left
        default: break
        }
        let scaleFactor = 2 / size
        // v->pos for a vertex at (x, y) of the text, whose origin is its middle, the text scaled by [scale].
        return NavigatorLabel(face: iFace) { [tdx, tdy, invertX, invertY] x, y, halfWidth, halfHeight, scale in
            let ppx = ((x - halfWidth) * scaleFactor * scale * invertX + 0.5) * 2
            let ppy = ((y - halfHeight) * scaleFactor * scale * invertY + 0.5) * 2
            let pt = tdx * ppx + tdy * ppy
            return Self.worldToPos((pt + face.origin) * (0.5 * face.invert), res, size)
        }
    }

    private final class Face {
        let normalIndex: Int
        let perpX: Int
        let perpY: Int
        let invert: Float
        let viewNormal: Vec4
        let normal: Vec4
        let dx: Vec4
        let dy: Vec4
        let origin: Vec4
        private let indexVectorX: Vec4
        private let indexVectorY: Vec4
        private let boxOrigin: Vec4

        init(normalIndex: Int, perpX: Int, perpY: Int, invert: Float, viewNormal: Vec4) {
            self.normalIndex = normalIndex
            self.perpX = perpX
            self.perpY = perpY
            self.invert = invert
            self.viewNormal = viewNormal
            normal = ViewNavigator.directionUnary[normalIndex] * invert
            dx = ViewNavigator.directionUnary[perpX]
            dy = ViewNavigator.directionUnary[perpY]
            origin = ViewNavigator.directionUnary[normalIndex] - dx - dy
            indexVectorX = ViewNavigator.directionUnary[perpX] * invert
            indexVectorY = ViewNavigator.directionUnary[perpY] * invert
            boxOrigin = ViewNavigator.directionUnary[normalIndex] * -invert - indexVectorX - indexVectorY
        }

        /// boxCoordInt of a panel: the box of the 27 it belongs to.
        func box(_ iPanel: Int) -> Int {
            let boxCoord = boxOrigin + indexVectorX * Float(iPanel % 3) + indexVectorY * Float(iPanel / 3) + Vec4(x: 1, y: 1, z: 1)
            return (boxCoord.x * 9 + boxCoord.y * 3 + boxCoord.z).toInt()
        }
    }

    static let cubeDistance: Float = 3
    static let interpolationFrames = 40
    private static let piF = Float(Double.pi)

    /// The boxes at the middles of the faces: back, top, right, left, bottom, front.
    static let faceBoxes: Set<Int> = [4, 10, 12, 14, 16, 22]

    /// coord_mapping_transform, Geometry::rotation_transform(Vec3d(0.5 * PI, 0, 0.5 * PI)),
    /// by rows: the navigator's X, Y and Z are the plate's Y, Z and X, so its Y is up.
    private static let coordMapping: [[Double]] = [[0.0, 0.0, 1.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0]]

    /// cameraView of GLCanvas3D::_render_3d_navigator(): the camera's view rotation [rows] times coord_mapping_transform.
    static func viewOf(_ rows: [Vec3]) -> [Float] {
        var view = [Float](repeating: 0, count: 16)
        for r in 0..<3 {
            let row = [rows[r].x, rows[r].y, rows[r].z]
            for c in 0..<3 { view[c * 4 + r] = Float((0..<3).reduce(0.0) { sum, k in sum + row[k] * coordMapping[k][c] }) }
        }
        view[15] = 1
        return view
    }

    /// The rotation, by rows, ImGuizmo turned [view] to: "Rotate back" (m * coord_mapping_transform.inverse()).
    static func rotationOf(_ view: [Float]) -> [Vec3] {
        (0..<3).map { r in
            // The inverse of a rotation is its transpose.
            let row = (0..<3).map { c in (0..<3).reduce(0.0) { sum, k in sum + Double(view[k * 4 + r]) * coordMapping[c][k] } }
            return Vec3(x: row[0], y: row[1], z: row[2])
        }
    }

    private static let referenceUp = Vec4(x: 0, y: 1, z: 0)
    private static let directionUnary = [Vec4(x: 1, y: 0, z: 0), Vec4(x: 0, y: 1, z: 0), Vec4(x: 0, y: 0, z: 1)]
    private static let panelPosition = [
        Vec2(x: 0.75, y: 0.75), Vec2(x: 0.25, y: 0.75), Vec2(x: 0, y: 0.75),
        Vec2(x: 0.75, y: 0.25), Vec2(x: 0.25, y: 0.25), Vec2(x: 0, y: 0.25),
        Vec2(x: 0.75, y: 0), Vec2(x: 0.25, y: 0), Vec2(x: 0, y: 0),
    ]
    private static let panelSize = [
        Vec2(x: 0.25, y: 0.25), Vec2(x: 0.5, y: 0.25), Vec2(x: 0.25, y: 0.25),
        Vec2(x: 0.25, y: 0.5), Vec2(x: 0.5, y: 0.5), Vec2(x: 0.25, y: 0.5),
        Vec2(x: 0.25, y: 0.25), Vec2(x: 0.5, y: 0.25), Vec2(x: 0.25, y: 0.25),
    ]

    /// ImGuizmo::LookAt()
    static func lookAt(_ eye: Vec4, _ at: Vec4, _ up: Vec4) -> [Float] {
        let z = (eye - at).normalized()
        var y = up.normalized()
        let x = y.cross(z).normalized()
        y = z.cross(x).normalized()
        return [
            x.x, y.x, z.x, 0,
            x.y, y.y, z.y, 0,
            x.z, y.z, z.z, 0,
            -x.dot(eye), -y.dot(eye), -z.dot(eye), 1,
        ]
    }

    /// ImGuizmo::OrthoGraphic()
    private static func orthographic(_ l: Float, _ r: Float, _ b: Float, _ t: Float, _ zn: Float, _ zf: Float) -> [Float] {
        [
            2 / (r - l), 0, 0, 0,
            0, 2 / (t - b), 0, 0,
            0, 0, 1 / (zf - zn), 0,
            (l + r) / (l - r), (t + b) / (b - t), zn / (zn - zf), 1,
        ]
    }

    /// matrix_t::RotationAxis()
    private static func rotationAxis(_ axis: Vec4, _ angle: Float) -> [Float] {
        let length2 = axis.dot(axis)
        if length2 < 1.1920929e-7 { return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1] }
        let n = axis * (1 / sqrt(length2))
        let s = Float(sin(Double(angle)))
        let c = Float(cos(Double(angle)))
        let k = 1 - c
        let xx = n.x * n.x * k + c
        let yy = n.y * n.y * k + c
        let zz = n.z * n.z * k + c
        let xy = n.x * n.y * k
        let yz = n.y * n.z * k
        let zx = n.z * n.x * k
        let xs = n.x * s
        let ys = n.y * s
        let zs = n.z * s
        return [
            xx, xy + zs, zx - ys, 0,
            xy - zs, yy, yz + xs, 0,
            zx + ys, yz - xs, zz, 0,
            0, 0, 0, 1,
        ]
    }

    /// FPU_MatrixF_x_MatrixF(): a then b.
    static func multiply(_ a: [Float], _ b: [Float]) -> [Float] {
        (0..<16).map { index in
            let i = index / 4
            let j = index % 4
            return a[i * 4] * b[j] + a[i * 4 + 1] * b[4 + j] + a[i * 4 + 2] * b[8 + j] + a[i * 4 + 3] * b[12 + j]
        }
    }

    /// matrix_t::Inverse() of a general matrix, by cofactors.
    static func inverse(_ source: [Float]) -> [Float] {
        var src = [Float](repeating: 0, count: 16)
        for i in 0..<4 {
            src[i] = source[i * 4]
            src[i + 4] = source[i * 4 + 1]
            src[i + 8] = source[i * 4 + 2]
            src[i + 12] = source[i * 4 + 3]
        }
        var m = [Float](repeating: 0, count: 16)
        var tmp: [Float] = [
            src[10] * src[15], src[11] * src[14], src[9] * src[15], src[11] * src[13],
            src[9] * src[14], src[10] * src[13], src[8] * src[15], src[11] * src[12],
            src[8] * src[14], src[10] * src[12], src[8] * src[13], src[9] * src[12],
        ]
        m[0] = (tmp[0] * src[5] + tmp[3] * src[6] + tmp[4] * src[7]) - (tmp[1] * src[5] + tmp[2] * src[6] + tmp[5] * src[7])
        m[1] = (tmp[1] * src[4] + tmp[6] * src[6] + tmp[9] * src[7]) - (tmp[0] * src[4] + tmp[7] * src[6] + tmp[8] * src[7])
        m[2] = (tmp[2] * src[4] + tmp[7] * src[5] + tmp[10] * src[7]) - (tmp[3] * src[4] + tmp[6] * src[5] + tmp[11] * src[7])
        m[3] = (tmp[5] * src[4] + tmp[8] * src[5] + tmp[11] * src[6]) - (tmp[4] * src[4] + tmp[9] * src[5] + tmp[10] * src[6])
        m[4] = (tmp[1] * src[1] + tmp[2] * src[2] + tmp[5] * src[3]) - (tmp[0] * src[1] + tmp[3] * src[2] + tmp[4] * src[3])
        m[5] = (tmp[0] * src[0] + tmp[7] * src[2] + tmp[8] * src[3]) - (tmp[1] * src[0] + tmp[6] * src[2] + tmp[9] * src[3])
        m[6] = (tmp[3] * src[0] + tmp[6] * src[1] + tmp[11] * src[3]) - (tmp[2] * src[0] + tmp[7] * src[1] + tmp[10] * src[3])
        m[7] = (tmp[4] * src[0] + tmp[9] * src[1] + tmp[10] * src[2]) - (tmp[5] * src[0] + tmp[8] * src[1] + tmp[11] * src[2])
        tmp = [
            src[2] * src[7], src[3] * src[6], src[1] * src[7], src[3] * src[5],
            src[1] * src[6], src[2] * src[5], src[0] * src[7], src[3] * src[4],
            src[0] * src[6], src[2] * src[4], src[0] * src[5], src[1] * src[4],
        ]
        m[8] = (tmp[0] * src[13] + tmp[3] * src[14] + tmp[4] * src[15]) - (tmp[1] * src[13] + tmp[2] * src[14] + tmp[5] * src[15])
        m[9] = (tmp[1] * src[12] + tmp[6] * src[14] + tmp[9] * src[15]) - (tmp[0] * src[12] + tmp[7] * src[14] + tmp[8] * src[15])
        m[10] = (tmp[2] * src[12] + tmp[7] * src[13] + tmp[10] * src[15]) - (tmp[3] * src[12] + tmp[6] * src[13] + tmp[11] * src[15])
        m[11] = (tmp[5] * src[12] + tmp[8] * src[13] + tmp[11] * src[14]) - (tmp[4] * src[12] + tmp[9] * src[13] + tmp[10] * src[14])
        m[12] = (tmp[2] * src[10] + tmp[5] * src[11] + tmp[1] * src[9]) - (tmp[4] * src[11] + tmp[0] * src[9] + tmp[3] * src[10])
        m[13] = (tmp[8] * src[11] + tmp[0] * src[8] + tmp[7] * src[10]) - (tmp[6] * src[10] + tmp[9] * src[11] + tmp[1] * src[8])
        m[14] = (tmp[6] * src[9] + tmp[11] * src[11] + tmp[3] * src[8]) - (tmp[10] * src[11] + tmp[2] * src[8] + tmp[7] * src[9])
        m[15] = (tmp[10] * src[10] + tmp[4] * src[8] + tmp[9] * src[9]) - (tmp[8] * src[9] + tmp[11] * src[10] + tmp[5] * src[8])
        let det = src[0] * m[0] + src[1] * m[1] + src[2] * m[2] + src[3] * m[3]
        let invdet = 1 / det
        for j in 0..<16 { m[j] *= invdet }
        return m
    }

    /// worldToPos(): a point of the navigator's space on the screen, within [size] pixels.
    private static func worldToPos(_ worldPos: Vec4, _ mat: [Float], _ size: Float) -> Vec2 {
        let trans = worldPos.transformPoint(mat)
        let x = trans.x * (0.5 / trans.w) + 0.5
        let y = 1 - (trans.y * (0.5 / trans.w) + 0.5)
        return Vec2(x: x * size, y: y * size)
    }

    /// ComputeCameraRay() under ([x], [y]) of the square.
    private static func cameraRay(_ viewProjection: [Float], _ x: Float, _ y: Float, _ size: Float) -> (first: Vec4, second: Vec4) {
        let inverse = Self.inverse(viewProjection)
        let mox = (x / size) * 2 - 1
        let moy = (1 - (y / size)) * 2 - 1
        let zNear: Float = 0
        let zFar: Float = 1 - 1.1920929e-7
        let originRaw = Vec4(x: mox, y: moy, z: zNear, w: 1).transform(inverse)
        let origin = originRaw * (1 / originRaw.w)
        let endRaw = Vec4(x: mox, y: moy, z: zFar, w: 1).transform(inverse)
        let end = endRaw * (1 / endRaw.w)
        return (origin, (end - origin).normalized())
    }

    private static func buildPlan(_ point: Vec4, _ normal: Vec4) -> Vec4 {
        let n = normal.normalized()
        return Vec4(x: n.x, y: n.y, z: n.z, w: n.dot(point))
    }

    private static func intersectRayPlane(_ origin: Vec4, _ vector: Vec4, _ plan: Vec4) -> Float {
        let numer = plan.dot(origin) - plan.w
        let denom = plan.dot(vector)
        if abs(denom) < 1.1920929e-7 { return -1 }
        return -(numer / denom)
    }
}

/// ImGuizmo's vec_t, of which the dot products take three components.
internal struct Vec4: Hashable, Sendable {
    var x: Float
    var y: Float
    var z: Float
    var w: Float

    init(x: Float, y: Float, z: Float, w: Float = 0) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }

    static func + (lhs: Vec4, v: Vec4) -> Vec4 { Vec4(x: lhs.x + v.x, y: lhs.y + v.y, z: lhs.z + v.z, w: lhs.w + v.w) }
    static func - (lhs: Vec4, v: Vec4) -> Vec4 { Vec4(x: lhs.x - v.x, y: lhs.y - v.y, z: lhs.z - v.z, w: lhs.w - v.w) }
    static func * (lhs: Vec4, f: Float) -> Vec4 { Vec4(x: lhs.x * f, y: lhs.y * f, z: lhs.z * f, w: lhs.w * f) }
    func dot(_ v: Vec4) -> Float { x * v.x + y * v.y + z * v.z }
    func cross(_ v: Vec4) -> Vec4 { Vec4(x: y * v.z - z * v.y, y: z * v.x - x * v.z, z: x * v.y - y * v.x) }
    func normalized() -> Vec4 {
        let length = sqrt(dot(self))
        return length > 0 ? Vec4(x: x / length, y: y / length, z: z / length, w: w) : self
    }
    func lerp(_ v: Vec4, _ t: Float) -> Vec4 { Vec4(x: x + (v.x - x) * t, y: y + (v.y - y) * t, z: z + (v.z - z) * t, w: w + (v.w - w) * t) }

    /// vec_t::TransformVector()
    func transformVector(_ m: [Float]) -> Vec4 {
        Vec4(
            x: x * m[0] + y * m[4] + z * m[8],
            y: x * m[1] + y * m[5] + z * m[9],
            z: x * m[2] + y * m[6] + z * m[10],
            w: x * m[3] + y * m[7] + z * m[11]
        )
    }

    /// vec_t::TransformPoint()
    func transformPoint(_ m: [Float]) -> Vec4 {
        Vec4(
            x: x * m[0] + y * m[4] + z * m[8] + m[12],
            y: x * m[1] + y * m[5] + z * m[9] + m[13],
            z: x * m[2] + y * m[6] + z * m[10] + m[14],
            w: x * m[3] + y * m[7] + z * m[11] + m[15]
        )
    }

    /// vec_t::Transform(): with its w.
    func transform(_ m: [Float]) -> Vec4 {
        Vec4(
            x: x * m[0] + y * m[4] + z * m[8] + w * m[12],
            y: x * m[1] + y * m[5] + z * m[9] + w * m[13],
            z: x * m[2] + y * m[6] + z * m[10] + w * m[14],
            w: x * m[3] + y * m[7] + z * m[11] + w * m[15]
        )
    }

    static let zero = Vec4(x: 0, y: 0, z: 0)
}

internal struct Vec2: Hashable, Sendable {
    var x: Float
    var y: Float

    init(x: Float, y: Float) {
        self.x = x
        self.y = y
    }
}

/// A panel of a face on the screen, and whether the finger presses its box.
internal final class NavigatorPanel: @unchecked Sendable {
    let corners: [Vec2]
    let pressed: Bool

    init(corners: [Vec2], pressed: Bool) {
        self.corners = corners
        self.pressed = pressed
    }
}

/// A face turned towards the camera: its corners on the screen and its normal in the cube's view space, which shades it.
internal final class NavigatorFace: @unchecked Sendable {
    let corners: [Vec2]
    let viewNormal: Vec4

    init(corners: [Vec2], viewNormal: Vec4) {
        self.corners = corners
        self.viewNormal = viewNormal
    }
}

/// A face's label: where a point of its text, laid out from its top left, goes on the screen.
internal final class NavigatorLabel: @unchecked Sendable {
    let face: Int
    let map: (_ x: Float, _ y: Float, _ halfWidth: Float, _ halfHeight: Float, _ scale: Float) -> Vec2

    init(face: Int, map: @escaping (_ x: Float, _ y: Float, _ halfWidth: Float, _ halfHeight: Float, _ scale: Float) -> Vec2) {
        self.face = face
        self.map = map
    }
}

/// An axis from the cube's corner, with where its label goes, dimmed when hidden behind the cube.
internal final class NavigatorAxis: @unchecked Sendable {
    let axis: Int
    let start: Vec2
    let end: Vec2
    let label: Vec2
    let visible: Bool

    init(axis: Int, start: Vec2, end: Vec2, label: Vec2, visible: Bool) {
        self.axis = axis
        self.start = start
        self.end = end
        self.label = label
        self.visible = visible
    }
}

internal final class NavigatorDrawing: @unchecked Sendable {
    let faces: [NavigatorFace]
    let panels: [NavigatorPanel]
    let labels: [NavigatorLabel]
    let axes: [NavigatorAxis]

    init(faces: [NavigatorFace], panels: [NavigatorPanel], labels: [NavigatorLabel], axes: [NavigatorAxis]) {
        self.faces = faces
        self.panels = panels
        self.labels = labels
        self.axes = axes
    }
}
