// No Kotlin test covers PlateViewController: these drive it as the view and
// its gestures do, on a surface in no window, which draws nothing.

import CoreGraphics
import CoreModel
import Foundation
import Testing
@testable import RenderScene

/// The controller of a 250 mm plate with a 20 mm cube in its middle.
@MainActor
@Suite struct PlateViewControllerTests {
    private static let density: Float = 2
    private let surface = PlateSurfaceView(samples: 0)
    private var controller: PlateViewController { surface.controller }
    private let cube: SceneObject

    init() throws {
        let size = 250.0
        let corners = [Point2(x: 0, y: 0), Point2(x: size, y: 0), Point2(x: size, y: size), Point2(x: 0, y: size)]
        let geometry = PlateGeometry(
            printableArea: corners,
            printableHeight: size,
            plateTriangles: [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]],
            excludeTriangles: [],
            thinGridLines: [],
            boldGridLines: [],
            bedModel: nil,
            bedTexture: nil,
            defaultBed: true
        )
        let positions: [Float] = [-10, -10, -10, 10, -10, -10, 10, 10, -10, -10, 10, -10, -10, -10, 10, 10, -10, 10, 10, 10, 10, -10, 10, 10]
        let triangles: [Int32] = [0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7]
        var data = Data("OMSH".utf8)
        for value: Int32 in [1, 8, 12] { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        for value in positions { withUnsafeBytes(of: value.bitPattern.littleEndian) { data.append(contentsOf: $0) } }
        for value in triangles { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let file = FileManager.default.temporaryDirectory.appending(path: "PlateViewControllerTests-\(UUID().uuidString).mesh")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let world = Affine3().withTranslation(Vec3(x: 125, y: 125, z: 10))
        cube = SceneObject(
            index: 0, key: "cube", mesh: try MeshFiles.read(file), world: world, color: ColorRgba(red: 1, green: 0.5, blue: 0),
            sphereCenter: Vec3(x: 125, y: 125, z: 10), sphereRadius: 10 * 3.0.squareRoot()
        )
        surface.controller.setAppearance(.white, false, Self.density)
        surface.controller.setViewport(1000, 800)
        surface.controller.setBed(try SceneLoader.loadBed(PlateDescription(geometry: geometry, filamentColor: ColorRgba(red: 0, green: 1, blue: 0))))
        surface.controller.setObjects([cube], false, source: [])
        surface.controller.setEditable(true)
    }

    /// Where a point of the scene stands on the view, by the matrices the view hands the page.
    private func project(_ x: Double, _ y: Double, _ z: Double) -> (x: Float, y: Float) {
        let camera = controller.matrices()
        func times(_ matrix: [Double], _ v: [Double]) -> [Double] {
            (0..<4).map { row in (0..<4).reduce(0.0) { $0 + matrix[$1 * 4 + row] * v[$1] } }
        }
        let clip = times(camera.projection, times(camera.view, [x, y, z, 1]))
        return (Float((clip[0] / clip[3] + 1) / 2 * camera.viewport[2]), Float((1 - clip[1] / clip[3]) / 2 * camera.viewport[3]))
    }

    private var mass: SceneCopyMass {
        let solid = SolidMass(mass: 10, volume: 8, center: Vector3(x: 0, y: 0, z: 0), spread: [1, 0, 0, 0, 1, 0, 0, 0, 1])
        return SceneCopyMass(index: 0, objectKey: "cube", partKeys: ["cube"], mass: ObjectMass(assembly: false, solids: [solid]), plate: nil)
    }

    /// align_section_view_to_camera(): the first cut and "Set viewing angle" face the camera; a
    /// section with its normal, or the same one again, asks for nothing.
    @Test func theViewAimsTheSection() async {
        var aimed: [Vector3] = []
        controller.onSectionAim = { aimed.append($0) }
        func settled() async { await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } } }

        controller.setCanvasSection(CanvasSectionView(ratio: 0, normal: nil, aims: 0))
        await settled()
        #expect(aimed.isEmpty)
        let first = CanvasSectionView(ratio: 0.3, normal: nil, aims: 0)
        controller.setCanvasSection(first)
        controller.setCanvasSection(first)
        await settled()
        #expect(aimed.count == 1)
        let forward = controller.eye().forward
        #expect(aimed.first == Vector3(x: -forward.x, y: -forward.y, z: -forward.z))
        controller.setCanvasSection(CanvasSectionView(ratio: 0.5, normal: aimed[0], aims: 0))
        await settled()
        #expect(aimed.count == 1)
        controller.setCanvasSection(CanvasSectionView(ratio: 0.5, normal: aimed[0], aims: 1))
        await settled()
        #expect(aimed.count == 2)
    }

    /// get_raycaster_clipping_plane(): a finger takes the cube, but not where the section view cut it away.
    @Test func theSectionViewsPlaneHidesTheCubeFromTheFinger() {
        let top = project(125, 125, 20)
        #expect(controller.press(top.x, top.y, 0))
        controller.endMove(cancelled: true)
        let up = Vector3(x: 0, y: 0, z: 1)
        controller.setCanvasSection(CanvasSectionView(ratio: 1, normal: up, aims: 0, plane: ClippingPlane(normal: up, offset: -1)))
        #expect(!controller.press(top.x, top.y, 0))
        controller.endMove(cancelled: true)
        controller.setCanvasSection(nil)
        #expect(controller.press(top.x, top.y, 0))
        controller.endMove(cancelled: true)
    }

    /// GLCanvas3D::_max_bounding_box(): the preview before the toolpaths has the shells alone, and the
    /// camera's near plane stays in front of the tallest (Android bug 46).
    @Test func theNearPlaneSparesTheShells() {
        controller.setObjects([], false, source: [])
        // Where the front of the box's top stands between the near plane, -1, and the far one, 1.
        func depth() -> Double {
            let camera = controller.matrices()
            func times(_ matrix: [Double], _ v: [Double]) -> [Double] {
                (0..<4).map { row in (0..<4).reduce(0.0) { $0 + matrix[$1 * 4 + row] * v[$1] } }
            }
            let clip = times(camera.projection, times(camera.view, [125, 115, 240, 1]))
            return clip[2] / clip[3]
        }
        #expect(depth() < -1)
        controller.setShells([cube.withWorld(Affine3().withTranslation(Vec3(x: 125, y: 125, z: 230)))])
        #expect((-1...1).contains(depth()), "\(depth())")
        controller.setShells([])
        #expect(depth() < -1)
    }

    /// CenterOfMass::on_left_down() and render_details(): the marker under the finger, its details
    /// two radii right of it, and gone with the marker, which a tool hides.
    @Test func aMarkerShowsItsDetails() throws {
        let center = project(125, 125, 10)
        #expect(controller.centerOfMassAt(center.x, center.y, 16) == nil)
        let copies = [mass]
        controller.setCenterOfMass(copies, nil)
        let pick = try #require(controller.centerOfMassAt(center.x, center.y, 0))
        #expect(pick.kind == .object && pick.index == 0)
        #expect(controller.centerOfMassAt(center.x + 200, center.y, 0) == nil)

        controller.showCenterOfMass(pick)
        let shown = try #require(controller.centerOfMassShown.value)
        #expect(abs(shown.details.sum.mass - 10) < 1e-9)
        #expect(abs(shown.x - (center.x + 2 * 7 * Self.density)) < 0.01 && abs(shown.y - center.y) < 0.01)
        controller.centerOfMassDetailsBounds = CGRect(x: CGFloat(shown.x), y: CGFloat(shown.y), width: 100, height: 50)
        #expect(controller.inCenterOfMassDetails(shown.x + 10, shown.y + 10))
        #expect(!controller.inCenterOfMassDetails(shown.x - 10, shown.y + 10))
        #expect(controller.hideCenterOfMass())
        #expect(controller.centerOfMassShown.value == nil)
        #expect(!controller.hideCenterOfMass() && !controller.inCenterOfMassDetails(shown.x + 10, shown.y + 10))

        controller.showCenterOfMass(pick)
        controller.setPainting(true)
        #expect(controller.centerOfMassShown.value == nil)
        #expect(controller.centerOfMassAt(center.x, center.y, 16) == nil)
    }

    /// _picking_pass_imex_ghosts(): a tap on a ghost names its head; one beside it, none.
    @Test func aTapPicksTheGhost() {
        var heads: [Int] = []
        controller.onImexGhostTap = { heads.append($0) }
        let ghost = project(185, 125, 10)
        #expect(!controller.tapImexGhost(ghost.x, ghost.y))
        controller.setImexGhosts(
            SceneImexGhosts(
                heads: [SceneImexGhostHead(head: 2, transform: Affine3().withTranslation(Vec3(x: 60, y: 0, z: 0)), color: ColorRgba(red: 0, green: 0, blue: 1))],
                copies: [0]
            )
        )
        #expect(controller.tapImexGhost(ghost.x, ghost.y))
        let copy = project(125, 125, 10)
        #expect(!controller.tapImexGhost(copy.x, copy.y))
        #expect(heads == [2])
    }

    /// "Adjust placement": a finger on the handle moves the texture, two fingers scale and turn it,
    /// and the last touch is the finished one; elsewhere the finger takes nothing.
    @Test func theHandleMovesAndPinchesTheTexture() throws {
        var touches: [TextureAdjustTouch] = []
        controller.onTextureAdjust = { touches.append($0) }
        controller.setTextureAdjust(
            TextureAdjustView(
                world: Transform3(columns: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 125, 125, 10, 1]),
                plane: Vector3(x: 0, y: 0, z: 10), u: Vector3(x: 1, y: 0, z: 0), v: Vector3(x: 0, y: 1, z: 0), normal: Vector3(x: 0, y: 0, z: 1),
                handleHalf: 3, tileSize: 10, rotation: 0, offsetU: 0, offsetV: 0, aspect: 1
            )
        )
        #expect(!controller.press(20, 20, 24) && !controller.adjustsTexture)
        let handle = project(125, 125, 20)
        #expect(controller.press(handle.x, handle.y, 24))
        #expect(controller.adjustsTexture && controller.moving)
        let moved = project(130, 125, 20)
        controller.moveTo(moved.x, moved.y)
        #expect(touches.count == 1 && touches.last?.finished == false && touches.last?.offsetU != 0)
        controller.pinchTexture(2, 0)
        let pinched = try #require(touches.last)
        #expect(touches.count == 2 && abs(pinched.tileSize - 20) < 1e-9)
        // A finger left of the two moves the texture no more.
        controller.moveTo(handle.x, handle.y)
        #expect(touches.count == 2)
        controller.endMove()
        #expect(touches.count == 3 && touches.last?.finished == true)
        #expect(!controller.adjustsTexture)
    }

    /// render_markers(): a tracked axis moves the primary's position, a mirrored one turns it about
    /// the midpoint of the zones, on a plate away from the origin too.
    @Test func aCarriageFollowsThePrimary() {
        let copy = ImexCarriage(head: 1, mirrorX: false, mirrorY: false, xTerm: 125, yTerm: 0, boxOffsetX: 0, boxOffsetY: 0)
        #expect(copy.positionFrom(Vec3(x: 310, y: 20, z: 5), Vec3(x: 300, y: 0, z: 0)) == Vec3(x: 435, y: 20, z: 5))
        let mirror = ImexCarriage(head: 1, mirrorX: true, mirrorY: false, xTerm: 250, yTerm: 0, boxOffsetX: 0, boxOffsetY: 0)
        #expect(mirror.positionFrom(Vec3(x: 10, y: 20, z: 5), Vec3.zero) == Vec3(x: 240, y: 20, z: 5))
        #expect(mirror.positionFrom(Vec3(x: 310, y: 20, z: 5), Vec3(x: 300, y: 0, z: 0)) == Vec3(x: 540, y: 20, z: 5))
    }

    /// init_exclusion_volume_prism_model(): the sides and the cap up to the height of a plate's
    /// copies, and no prism for a volume that stands above it.
    @Test func thePrismsRiseToThePlatesHeight() {
        let outline = [Point2(x: 0, y: 0), Point2(x: 10, y: 0), Point2(x: 10, y: 10), Point2(x: 0, y: 10)]
        let cap = [outline[0], outline[1], outline[2], outline[0], outline[2], outline[3]]
        let volume = ExclusionVolume(extruder: 0, zMin: 20, zMax: 60, outline: outline, cap: cap)
        let triangles = ExclusionPrisms.triangles([volume], 40)
        #expect(triangles.count == (4 * 6 + 6) * 3)
        let heights = Set(stride(from: 2, to: triangles.count, by: 3).map { triangles[$0] })
        #expect(heights == [20, 40])
        #expect(ExclusionPrisms.triangles([volume], nil).max() == 60)
        #expect(ExclusionPrisms.triangles([volume], 20).isEmpty)
    }
}
