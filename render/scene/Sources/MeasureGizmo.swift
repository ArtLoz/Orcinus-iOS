// Port of :render:scene MeasureGizmo.kt of the Android version.

import CoreModel
import Foundation

/// The measuring tool while it is open (GLGizmoMeasure): the `copies` it
/// measures, which the view shows alone, as toggle_selected_volume_visibility()
/// leaves only the selected volumes drawn, and of them only the volumes of
/// these meshes when the selection is a part (`volumes`, nil for all);
/// whether a finger selects points (the desktop app's Shift); what is under
/// the finger; and the two selections with what they measure, which the view
/// highlights and dimensions. The distance's label reads `units` and offers
/// "Edit to scale" when `editToScale` is set.
public struct MeasureView: Hashable, Sendable {
    public var copies: Set<PlateInstanceId>
    public var volumes: Set<ScenePath>?
    public var pointSelection: Bool
    public var hover: MeasureHover?
    public var measurement: CoreModel.Measurement
    /// "use_inches": the labels read inches.
    public var imperial: Bool
    public var units: String
    public var editToScale: Bool
    /// What the "Edit to scale" button says to accessibility services.
    public var editToScaleDescription: String
    /// m_editing_distance: the distance's label gives way to the box that edits it.
    public var editingDistance: Bool
    /// The assembly tool face to face, whose dimensioning has no run along the axes.
    public var faceToFace: Bool

    public init(
        copies: Set<PlateInstanceId>,
        volumes: Set<ScenePath>? = nil,
        pointSelection: Bool = false,
        hover: MeasureHover? = nil,
        measurement: CoreModel.Measurement = CoreModel.Measurement(),
        imperial: Bool = false,
        units: String = "mm",
        editToScale: Bool = false,
        editToScaleDescription: String = "",
        editingDistance: Bool = false,
        faceToFace: Bool = false
    ) {
        self.copies = copies
        self.volumes = volumes
        self.pointSelection = pointSelection
        self.hover = hover
        self.measurement = measurement
        self.imperial = imperial
        self.units = units
        self.editToScale = editToScale
        self.editToScaleDescription = editToScaleDescription
        self.editingDistance = editingDistance
        self.faceToFace = faceToFace
    }
}

/// What a finger does with the measuring tool open, along a ray in world coordinates.
public enum MeasureTouch: Hashable, Sendable {
    /// The finger is on the measured volumes: on_render() shows what is under it.
    case explore(Explore)
    public struct Explore: Hashable, Sendable {
        public var origin: Vector3
        public var direction: Vector3
        public var sphereRadius: Double

        public init(origin: Vector3, direction: Vector3, sphereRadius: Double) {
            self.origin = origin
            self.direction = direction
            self.sphereRadius = sphereRadius
        }
    }

    /// The finger let go there: on_mouse() for a left press selects what is under it.
    case select(Select)
    public struct Select: Hashable, Sendable {
        public var origin: Vector3
        public var direction: Vector3
        public var sphereRadius: Double

        public init(origin: Vector3, direction: Vector3, sphereRadius: Double) {
            self.origin = origin
            self.direction = direction
            self.sphereRadius = sphereRadius
        }
    }

    /// Another finger came, so this one selects nothing: nothing is under the mouse any more.
    case leave
}

/// GLGizmoMeasure.hpp's colours.
enum MeasureColors {
    static let selected1st = ColorRgba(red: 0.25, green: 0.75, blue: 0.75, alpha: 1)
    static let selected2nd = ColorRgba(red: 0.75, green: 0.25, blue: 0.75, alpha: 1)
    static let neutral = ColorRgba(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)

    // ColorRGBA::GREEN()
    static let hover = ColorRgba(red: 0, green: 1, blue: 0, alpha: 1)

    // ColorRGBA::WHITE(), LIGHT_GRAY(), RED(), GREEN() and BLUE(), which render_dimensioning() draws with.
    static let white = ColorRgba(red: 1, green: 1, blue: 1, alpha: 1)
    static let lightGray = ColorRgba(red: 0.75, green: 0.75, blue: 0.75, alpha: 1)
    static let red = ColorRgba(red: 1, green: 0, blue: 0, alpha: 1)
    static let green = ColorRgba(red: 0, green: 1, blue: 0, alpha: 1)
    static let blue = ColorRgba(red: 0, green: 0, blue: 1, alpha: 1)
}

/// GLModel.cpp's smooth_sphere(): a sphere of `radius` about the origin with a normal per vertex.
func smoothSphere(_ resolution: Int, _ radius: Float) -> MeshData {
    let sectorCount = max(4, resolution)
    let stackCount = sectorCount
    let sectorStep = Float(2.0 * Double.pi / Double(sectorCount))
    let stackStep = Float(Double.pi / Double(stackCount))
    var positions: [Float] = []
    var normals: [Float] = []
    func vertex(_ x: Float, _ y: Float, _ z: Float) {
        positions += [x, y, z]
        let length = sqrt(x * x + y * y + z * z)
        normals += [x / length, y / length, z / length]
    }
    // vertices
    for i in 0...stackCount {
        // from pi/2 to -pi/2
        let stackAngle = 0.5 * Double.pi - Double(stackStep * Float(i))
        let xy = Double(radius) * cos(stackAngle)
        let z = Double(radius) * sin(stackAngle)
        if i == 0 || i == stackCount {
            vertex(Float(xy), 0, Float(z))
        } else {
            for j in 0..<sectorCount {
                // from 0 to 2pi
                let sectorAngle = Double(sectorStep * Float(j))
                vertex(Float(xy * cos(sectorAngle)), Float(xy * sin(sectorAngle)), Float(z))
            }
        }
    }
    // triangles
    var indices: [Int] = []
    for i in 0..<stackCount {
        // Beginning of current stack.
        var k1 = i == 0 ? 0 : 1 + (i - 1) * sectorCount
        let k1First = k1
        // Beginning of next stack.
        var k2 = i == 0 ? 1 : k1 + sectorCount
        let k2First = k2
        for j in 0..<sectorCount {
            // 2 triangles per sector excluding first and last stacks
            var k1Next = k1
            var k2Next = k2
            if i != 0 {
                k1Next = j + 1 == sectorCount ? k1First : k1 + 1
                indices += [k1, k2, k1Next]
            }
            if i + 1 != stackCount {
                k2Next = j + 1 == sectorCount ? k2First : k2 + 1
                indices += [k1Next, k2, k2Next]
            }
            k1 = k1Next
            k2 = k2Next
        }
    }
    return try! MeshFiles.fromVertexNormals(positions, normals, indices)
}

/// GLModel.cpp's smooth_cylinder(): a cylinder of `radius` up the Z axis to `height`, with its normals.
func smoothCylinderMesh(_ resolution: Int, _ radius: Float, _ height: Float) -> MeshData {
    let sectorCount = max(4, resolution)
    let sectorStep = 2 * Float(Double.pi) / Float(sectorCount)
    // kotlin.math's cos() and sin() of a Float compute in Double.
    let base = (0..<sectorCount).map { i -> [Float] in
        [radius * Float(cos(Double(sectorStep * Float(i)))), radius * Float(sin(Double(sectorStep * Float(i)))), 0]
    }
    var positions: [Float] = []
    var normals: [Float] = []
    var count = 0
    @discardableResult
    func vertex(_ x: Float, _ y: Float, _ z: Float, _ nx: Float, _ ny: Float, _ nz: Float) -> Int {
        positions += [x, y, z]
        normals += [nx, ny, nz]
        let index = count
        count += 1
        return index
    }
    var indices: [Int] = []
    // stem vertices
    for v in base {
        let length = sqrt(v[0] * v[0] + v[1] * v[1])
        vertex(v[0], v[1], 0, v[0] / length, v[1] / length, 0)
        vertex(v[0], v[1], height, v[0] / length, v[1] / length, 0)
    }
    // stem triangles
    for i in 0..<sectorCount {
        let v1 = i * 2
        let v2 = i < sectorCount - 1 ? v1 + 2 : 0
        let v3 = v2 + 1
        let v4 = v1 + 1
        indices += [v1, v2, v3, v1, v3, v4]
    }
    // bottom cap vertices
    var capCenter = vertex(0, 0, 0, 0, 0, -1)
    for v in base { vertex(v[0], v[1], 0, 0, 0, -1) }
    // bottom cap triangles
    for i in 0..<sectorCount {
        indices += [capCenter, i < sectorCount - 1 ? capCenter + i + 2 : capCenter + 1, capCenter + i + 1]
    }
    // top cap vertices
    capCenter = vertex(0, 0, height, 0, 0, 1)
    for v in base { vertex(v[0], v[1], height, 0, 0, 1) }
    // top cap triangles
    for i in 0..<sectorCount {
        indices += [capCenter, capCenter + i + 1, i < sectorCount - 1 ? capCenter + i + 2 : capCenter + 1]
    }
    return try! MeshFiles.fromVertexNormals(positions, normals, indices)
}

/// GLModel.cpp's init_torus_data() with no world transformation: a ring of
/// `radius` about `center` around `modelAxis`, its tube `thickness` thick.
/// Like OrcaSlicer's, the tube's sections start from the ring's direction in
/// the ring's own plane before it is turned to `modelAxis`.
func torusMesh(_ primaryResolution: Int, _ secondaryResolution: Int, _ center: Vec3, _ radius: Double, _ thickness: Double, _ modelAxis: Vec3) -> MeshData {
    let torusSectorCount = max(4, primaryResolution)
    let sectionSectorCount = max(4, secondaryResolution)
    let torusSectorStep = 2.0 * Double.pi / Double(torusSectorCount)
    let sectionSectorStep = 2.0 * Double.pi / Double(sectionSectorCount)
    let toWorld = quaternionFromTwoVectors(Vec3.unitZ, modelAxis)
    var positions: [Float] = []
    var normals: [Float] = []
    // vertices
    for i in 0..<torusSectorCount {
        let sectionAngle = torusSectorStep * Double(i)
        let radiusDir = Vec3(x: cos(sectionAngle), y: sin(sectionAngle), z: 0.0)
        let localSectionCenter = radiusDir * radius
        let worldSectionCenter = center + toWorld.rotate(localSectionCenter)
        let localSectionNormal = localSectionCenter.normalized().cross(Vec3.unitZ).normalized()
        let worldSectionNormal = toWorld.rotate(localSectionNormal).normalized()
        let baseV = radiusDir * thickness
        for j in 0..<sectionSectorCount {
            let v = Quaternion.angleAxis(sectionSectorStep * Double(j), worldSectionNormal).rotate(baseV)
            let position = worldSectionCenter + v
            let normal = v.normalized()
            positions += [Float(position.x), Float(position.y), Float(position.z)]
            normals += [Float(normal.x), Float(normal.y), Float(normal.z)]
        }
    }
    // triangles
    var indices: [Int] = []
    for i in 0..<torusSectorCount {
        let ii = i * sectionSectorCount
        let iiNext = ((i + 1) % torusSectorCount) * sectionSectorCount
        for j in 0..<sectionSectorCount {
            let jNext = (j + 1) % sectionSectorCount
            let i0 = ii + j
            let i1 = iiNext + j
            let i2 = iiNext + jNext
            let i3 = ii + jNext
            indices += [i0, i1, i2, i0, i2, i3]
        }
    }
    return try! MeshFiles.fromVertexNormals(positions, normals, indices)
}

/// The meshes GLGizmoMeasure draws its features with: m_sphere
/// (smooth_sphere(16, 7.5)) and m_cylinder (smooth_cylinder(16, 5, 1)), which
/// the frame scales by INV_ZOOM; a torus per circle; and a plane's triangles.
/// A hovered circle's torus follows the zoom, as on_render() builds it anew
/// every frame; a selected circle's keeps the tube it was made with, as
/// init_circle_glmodel() keeps it while the selection lasts.
final class MeasureMeshes: @unchecked Sendable {
    private(set) lazy var sphere: MeshData = smoothSphere(16, 7.5)
    private(set) lazy var cylinder: MeshData = smoothCylinderMesh(16, 5, 1)
    private var tori: [String: (MeasureFeature, Double, MeshData)] = [:]
    private var planes: [String: (MeasurePlaneMesh, MeshData)] = [:]

    func torus(_ slot: String, _ circle: MeasureFeature, _ thickness: Double) -> MeshData {
        if case let (made, madeThickness, mesh)? = tori[slot] {
            if sameCircle(made, circle) && (slot != hoverSlot || madeThickness == thickness) { return mesh }
        }
        let mesh = torusMesh(64, 16, circle.pt1.vec(), circle.value, thickness, circle.pt2.vec())
        tori[slot] = (circle, thickness, mesh)
        return mesh
    }

    /// init_plane_data(): the triangles the engine lifted off the mesh, with their normals.
    func plane(_ slot: String, _ plane: MeasurePlaneMesh) -> MeshData {
        if case let (made, mesh)? = planes[slot], made === plane { return mesh }
        let vertices = plane.vertices
        let mesh = try! MeshFiles.fromIndexed(vertices, Array(0..<vertices.count / 3))
        planes[slot] = (plane, mesh)
        return mesh
    }

    /// init_circle_glmodel()'s test of the circle it made the torus for.
    private func sameCircle(_ a: MeasureFeature, _ b: MeasureFeature) -> Bool {
        let eps = 1e-2
        return (a.pt1.vec() - b.pt1.vec()).norm() < eps && (a.pt2.vec() - b.pt2.vec()).norm() < eps && abs(a.value - b.value) < eps
    }
}

/// GLGizmoMeasure::on_render(): the feature under the finger and the two
/// selections over the scene, in the colours that tell them apart. `pixel` is
/// GLGizmoBase::INV_ZOOM, which the spheres, cylinders and tori scale with.
func measureFrame(_ view: MeasureView, _ pixel: Double, _ meshes: MeasureMeshes) -> GizmoFrame? {
    let first = view.measurement.first
    let second = view.measurement.second
    let sphere = view.hover?.sphere ?? 0
    // Skip feature detection if hovering on a selected point/center
    let current = sphere == 0 ? view.hover?.feature : nil
    if current == nil && first == nil { return nil }
    let pointSelection = view.pointSelection
    var placed: [GizmoMesh] = []

    func sphereAt(_ position: Vector3, _ color: ColorRgba, _ emission: Float) {
        placed.append(GizmoMesh(sphereKey, meshes.sphere, scaled(Affine3().translated(position.vec()), pixel, pixel, pixel), color, emission: emission))
    }

    // render_feature()
    func render(_ feature: MeasureFeature, _ colors: [ColorRgba], hover: Bool, slot: String) {
        let emission: Float = hover ? 0.5 : 0.25
        switch feature.type {
        case .point: sphereAt(feature.pt1, colors.first!, emission)
        case .circle:
            // render circle
            placed.append(GizmoMesh(torusKey + slot, meshes.torus(slot, feature, 5.0 * pixel), Affine3(), colors.first!, emission: emission))
            // render center
            if colors.count > 1 { sphereAt(feature.pt1, colors.last!, emission) }
        case .edge:
            // render edge
            let from = feature.pt1.vec()
            let to = feature.pt2.vec()
            let edge = Affine3.fromPositionOrientation(from, quaternionFromTwoVectors(Vec3.unitZ, to - from))
            placed.append(GizmoMesh(cylinderKey, meshes.cylinder, scaled(edge, pixel, pixel, (to - from).norm()), colors.first!, emission: emission))
            // render extra point
            if colors.count > 1, let pt3 = feature.pt3 { sphereAt(pt3, colors.last!, emission) }
        case .plane:
            if let mesh = feature.planeMesh {
                placed.append(GizmoMesh(planeKey + slot, meshes.plane(slot, mesh), Affine3(), colors.last!, emission: emission))
            }
        }
    }

    func hoverSelectionColor() -> ColorRgba {
        if (pointSelection && first == nil) || (!pointSelection && (first == nil || current?.sameAs(first?.feature) == true)) {
            MeasureColors.selected1st
        } else {
            MeasureColors.selected2nd
        }
    }

    func hoveringColor() -> ColorRgba { pointSelection ? MeasureColors.hover : hoverSelectionColor() }

    // hovering over a selected feature: its centre, or the feature with a centre
    func selectedColors(_ item: MeasureSelection) -> [ColorRgba] {
        if item.isCenter {
            [MeasureColors.neutral, hoveringColor()]
        } else if item.feature.hasCenter {
            [hoveringColor(), MeasureColors.neutral]
        } else {
            [hoveringColor()]
        }
    }

    if let current {
        // render hovered feature
        let colors: [ColorRgba] = if let first, current.sameAs(first.feature) {
            selectedColors(first)
        } else if let second, current.sameAs(second.feature) {
            selectedColors(second)
        } else {
            switch current.type {
            case .point: [hoverSelectionColor()]
            case .edge, .circle:
                if first?.isCenter == true && current.sameAs(first?.source) {
                    [MeasureColors.selected1st, MeasureColors.neutral]
                } else if second?.isCenter == true && current.sameAs(second?.source) {
                    [MeasureColors.selected2nd, MeasureColors.neutral]
                } else {
                    [hoveringColor(), hoveringColor()]
                }
            case .plane: [hoveringColor()]
            }
        }
        render(current, colors, hover: true, slot: hoverSlot)
    }

    // render 1st and 2nd selected feature
    func renderSelected(_ item: MeasureSelection, _ color: ColorRgba, _ hovered: Bool, _ slot: String) {
        let (feature, colors) = if hovered && (item.isCenter || item.feature.hasCenter) {
            // hovering over a center
            (item.source, [MeasureColors.neutral, color])
        } else if item.feature.hasCenter {
            // hovering over a feature with center
            (item.feature, [color, MeasureColors.neutral])
        } else {
            (item.feature, [color])
        }
        render(feature, colors, hover: hovered, slot: slot)
    }
    if let first, current == nil || !current!.sameAs(first.feature) { renderSelected(first, MeasureColors.selected1st, sphere == 1, "1") }
    if let second, current == nil || !current!.sameAs(second.feature) { renderSelected(second, MeasureColors.selected2nd, sphere == 2, "2") }

    // render point on feature while SHIFT is pressed
    let point = view.hover?.point
    if pointSelection, let current, current.type != .point, let point { sphereAt(point, hoverSelectionColor(), 0.5) }

    return GizmoFrame(lines: [], grabbers: [], meshes: placed)
}

/// Where on the screen the selections' spheres stand (SEL_SPHERE_1_ID and
/// SEL_SPHERE_2_ID): a selected point or centre, or the centre of a selected
/// feature that has one.
func measureSpheres(_ measurement: CoreModel.Measurement) -> [Vec3] {
    [measurement.first, measurement.second].compactMap { $0 }.compactMap { item in
        let feature = item.feature
        return item.isCenter || feature.type == .point || feature.hasCenter ? feature.offset.vec() : nil
    }
}

/// A line of the dimensioning, in pixels from the view's top left; `width` in pixels.
final class DimensionSegment: @unchecked Sendable {
    let x1: Float
    let y1: Float
    let x2: Float
    let y2: Float
    let color: ColorRgba
    let width: Float

    init(_ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float, _ color: ColorRgba, _ width: Float) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
        self.color = color
        self.width = width
    }
}

/// An arrowhead of the dimensioning: a white triangle, its corners in pixels.
final class DimensionArrow: @unchecked Sendable {
    let points: [Float]

    init(_ points: [Float]) {
        self.points = points
    }
}

/// A label of the dimensioning, its bottom left corner at (`x`, `y`): a
/// distance in millimetres, which offers "Edit to scale" when `editable`, or
/// an angle in degrees.
final class DimensionLabel: @unchecked Sendable {
    let x: Float
    let y: Float
    let value: Double
    let angle: Bool
    let editable: Bool

    init(_ x: Float, _ y: Float, _ value: Double, angle: Bool, editable: Bool) {
        self.x = x
        self.y = y
        self.value = value
        self.angle = angle
        self.editable = editable
    }
}

/// GLGizmoMeasure::render_dimensioning() for one frame of the camera.
final class MeasureDimensions: Hashable, @unchecked Sendable {
    let segments: [DimensionSegment]
    let arrows: [DimensionArrow]
    let labels: [DimensionLabel]

    init(_ segments: [DimensionSegment], _ arrows: [DimensionArrow], _ labels: [DimensionLabel]) {
        self.segments = segments
        self.arrows = arrows
        self.labels = labels
    }

    // A class of Kotlin compares by reference, as the view's StateFlow of the dimensions does.
    static func == (lhs: MeasureDimensions, rhs: MeasureDimensions) -> Bool { lhs === rhs }

    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// GLGizmoMeasure::render_dimensioning(): the arcs of an angle, the lines of a
/// distance and of its run along each axis, and their labels, as `project`
/// puts world points on the screen. `density` turns OrcaSlicer's pixels into
/// the screen's; `pixel` is INV_ZOOM, which the arcs' arrowheads scale with.
func measureDimensions(
    _ view: MeasureView,
    _ project: (Vec3) -> (first: Double, second: Double)?,
    _ density: Float,
    _ pixel: Double
) -> MeasureDimensions? {
    guard let first = view.measurement.first else { return nil }
    let second = view.measurement.second
    if second == nil && first.feature.type != .circle { return nil }
    let result = view.measurement.result
    var segments: [DimensionSegment] = []
    var arrows: [DimensionArrow] = []
    var labels: [DimensionLabel] = []
    // TRIANGLE_HEIGHT and TRIANGLE_BASE, the file's constants, are RenderScene.triangleHeight and RenderScene.triangleBase.
    let triangleHeight = RenderScene.triangleHeight * Double(density)
    let triangleBase = RenderScene.triangleBase * Double(density)
    let stemWidth = 2 * density
    let lineWidth = density

    func segment(_ from: Vec3, _ to: Vec3, _ color: ColorRgba, _ width: Float) {
        guard let a = project(from) else { return }
        guard let b = project(to) else { return }
        segments.append(DimensionSegment(Float(a.first), Float(a.second), Float(b.first), Float(b.second), color, width))
    }

    // A white triangle with its tip at (x, y), pointing along (dx, dy).
    func arrow(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double) {
        let baseX = x - dx * triangleHeight
        let baseY = y - dy * triangleHeight
        let nx = -dy * 0.5 * triangleBase
        let ny = dx * 0.5 * triangleBase
        arrows.append(DimensionArrow([Float(x), Float(y), Float(baseX + nx), Float(baseY + ny), Float(baseX - nx), Float(baseY - ny)]))
    }

    func pointPoint(_ v1: Vec3, _ v2: Vec3, _ distance: Double, _ color: ColorRgba, showLabel: Bool = true, showFirstTri: Bool = true) {
        if (v2 - v1).dot(v2 - v1) < 0.000001 || abs(distance) < 0.001 { return }
        // screen coordinates
        guard let a = project(v1) else { return }
        guard let b = project(v2) else { return }
        if a == b { return }
        let length = hypot(b.first - a.first, b.second - a.second)
        let ux = (b.first - a.first) / length
        let uy = (b.second - a.second) / length
        let overlap = length - 2.0 * triangleHeight < 0.0
        // stem
        if overlap {
            segments.append(
                DimensionSegment(
                    Float(a.first - ux * 2.0 * triangleHeight), Float(a.second - uy * 2.0 * triangleHeight),
                    Float(b.first + ux * 2.0 * triangleHeight), Float(b.second + uy * 2.0 * triangleHeight),
                    color, stemWidth
                )
            )
        } else {
            segments.append(DimensionSegment(Float(a.first), Float(a.second), Float(b.first), Float(b.second), color, stemWidth))
        }
        // arrow 1
        if showFirstTri {
            if overlap { arrow(a.first, a.second, ux, uy) } else { arrow(a.first, a.second, -ux, -uy) }
        }
        // arrow 2
        if overlap { arrow(b.first, b.second, -ux, -uy) } else { arrow(b.first, b.second, ux, uy) }
        if showLabel && !view.editingDistance {
            labels.append(DimensionLabel(Float((a.first + b.first) / 2), Float((a.second + b.second) / 2), distance, angle: false, editable: view.editToScale))
        }
    }

    func pointEdge(_ edge: MeasureFeature) {
        guard let vProj = result.distanceInfinite?.to.vec() else { return }
        let e1 = edge.pt1.vec()
        let e2 = edge.pt2.vec()
        let e1e2 = e2 - e1
        let vProje1 = vProj - e1
        let onE1Side = vProje1.dot(e1e2) < -epsilon
        let onE2Side = !onE1Side && vProje1.norm() > e1e2.norm()
        if onE1Side || onE2Side {
            guard let from = project(onE1Side ? e1 : e2) else { return }
            guard let to = project(vProj) else { return }
            if from != to {
                segments.append(DimensionSegment(Float(from.first), Float(from.second), Float(to.first), Float(to.second), MeasureColors.lightGray, lineWidth))
            }
        }
    }

    func arcEdgeEdge(_ radius: Double = 0.0) {
        guard let measured = result.angle else { return }
        let angle = measured.angle
        let center = measured.center.vec()
        let e1 = (first: measured.edge1.first.vec(), second: measured.edge1.second.vec())
        let e2 = (first: measured.edge2.first.vec(), second: measured.edge2.second.vec())
        let calcRadius = measured.radius
        if abs(angle) < epsilon || abs(calcRadius) < epsilon { return }
        let drawRadius = radius > 0.0 ? radius : calcRadius
        let e1Unit = (e1.second - e1.first).normalized()
        let e2Unit = (e2.second - e2.first).normalized()
        let resolution = max(2, (64 * angle / Double.pi).toInt())
        let step = angle / Double(resolution)
        let normal = e1Unit.cross(e2Unit).normalized()
        func onArc(_ at: Double) -> Vec3 { center + Quaternion.angleAxis(at, normal).rotate(e1Unit) * drawRadius }
        // arc
        for i in 0..<resolution { segment(onArc(step * Double(i)), onArc(step * Double(i + 1)), MeasureColors.white, stemWidth) }
        // arrows
        for endpoint in 1...2 {
            let position = onArc(endpoint == 1 ? 0.0 : step * Double(resolution))
            let tangent = normal.cross(position - center).normalized()
            let direction = endpoint == 1 ? -tangent : tangent
            let base = position - direction * (RenderScene.triangleHeight * pixel)
            let side = normal.cross(direction).normalized() * (0.5 * RenderScene.triangleBase * pixel)
            let corners = [position, base + side, base - side].map { project($0) }
            if corners.allSatisfy({ $0 != nil }) { arrows.append(DimensionArrow(corners.flatMap { [Float($0!.first), Float($0!.second)] })) }
        }
        // edge 1 extension
        let e11e12 = e1.second - e1.first
        let e11center = center - e1.first
        let e11centerLength = e11center.norm()
        if e11centerLength > epsilon && e11center.dot(e11e12) < 0.0 {
            segment(center, center + (e1.second - e1.first).normalized() * e11centerLength, MeasureColors.lightGray, lineWidth)
        }
        // edge 2 extension
        let e21centerLength = (center - e2.first).norm()
        if e21centerLength > epsilon {
            let length = measured.coplanar && radius > 0.0 ? e21centerLength : drawRadius
            segment(center, center + (e2.second - e2.first).normalized() * length, MeasureColors.lightGray, lineWidth)
        }
        // label
        if let point = project(onArc(step * 0.5 * Double(resolution))) {
            // Math.toDegrees()
            labels.append(DimensionLabel(Float(point.first), Float(point.second), angle * (180.0 / Double.pi), angle: true, editable: false))
        }
    }

    // arc_edge_plane() and arc_plane_plane(): the arc between the edges the measurement found.
    func arcAlongResult() {
        guard let calcRadius = result.angle?.radius else { return }
        if calcRadius == 0.0 { return }
        arcEdgeEdge(calcRadius)
    }

    var f1 = first.feature
    var f2 = second?.feature ?? MeasureFeature(type: .point, pt1: first.feature.pt1, pt2: Vector3(x: 0.0, y: 0.0, z: 0.0))
    // Order features by type so following conditions are simple.
    if f1.type.ordinal > f2.type.ordinal {
        let swap = f1
        f1 = f2
        f2 = swap
    }
    // If there is an angle to show, draw the arc:
    if f1.type == .edge && f2.type == .edge {
        arcEdgeEdge()
    } else if f1.type == .edge && f2.type == .plane {
        arcAlongResult()
    } else if f1.type == .plane && f2.type == .plane {
        arcAlongResult()
    }

    if let distance = result.distanceInfinite ?? result.distanceStrict {
        // Where needed, draw the extension of the edge to where the dist is measured:
        if f1.type == .point && f2.type == .edge { pointEdge(f2) }
        // Render the arrow between the points that the backend passed:
        let from = distance.from.vec()
        let to = distance.to.vec()
        if second != nil && !view.faceToFace {
            let xTo = Vec3(x: to.x, y: from.y, z: from.z)
            pointPoint(from, xTo, xTo.x - from.x, MeasureColors.red, showLabel: false, showFirstTri: false)
            let yTo = Vec3(x: xTo.x, y: to.y, z: xTo.z)
            pointPoint(xTo, yTo, yTo.y - xTo.y, MeasureColors.green, showLabel: false, showFirstTri: false)
            pointPoint(yTo, to, to.z - yTo.z, MeasureColors.blue, showLabel: false, showFirstTri: false)
        }
        pointPoint(from, to, distance.distance, MeasureColors.white)
    }
    return MeasureDimensions(segments, arrows, labels)
}

extension Vector3 {
    func vec() -> Vec3 { Vec3(x: x, y: y, z: z) }
}

/// `transform` with a scale along its own axes after it.
private func scaled(_ transform: Affine3, _ x: Double, _ y: Double, _ z: Double) -> Affine3 {
    transform * Affine3([x, 0.0, 0.0, 0.0, 0.0, y, 0.0, 0.0, 0.0, 0.0, z, 0.0, 0.0, 0.0, 0.0, 1.0])
}

/// GLGizmoMeasure.hpp's TRIANGLE_BASE and TRIANGLE_HEIGHT, the arrowheads' size in pixels.
private let triangleBase = 10.0
private let triangleHeight = triangleBase * 1.618033

/// libslic3r's EPSILON
private let epsilon = 1e-4

private let hoverSlot = "hover"
private let sphereKey = "measure-sphere"
private let cylinderKey = "measure-cylinder"
private let torusKey = "measure-torus-"
private let planeKey = "measure-plane-"
