// No Kotlin test covers the renderers: these draw them with the simulator's
// OpenGL ES and read the pictures back.

import CoreGraphics
import CoreModel
import Foundation
import ImageIO
import OpenGLES
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import RenderScene

// One test at a time: the thumbnail test draws in its own context, which
// GLTestLock does not cover.
/// PlateRenderer and ThumbnailRenderer drawing the default printer's 250 mm
/// bed with a 20 mm cube on it, as SceneData describes them, checked where
/// the bed and the cube are. Every picture is kept as a PNG in the test's
/// temporary folder, whose path the test prints.
@Suite(.serialized) struct PlateRendererTests {
    /// The plain 3D view into a framebuffer of one sample; the realistic view
    /// (Phong shading, shadows, SSAO and FXAA, the cube selected with its
    /// outline and brackets, a second plate with the plates' names) into a
    /// multisampled one, as OrcaGLView's.
    @Test(arguments: [false, true])
    func drawsTheBedAndTheCube(realistic: Bool) throws {
        let name = realistic ? "plate-realistic" : "plate"
        let directory = try Fixture.directory(name)
        let scene = try Fixture.Scene(directory)
        let frame = SceneFrame(
            view: scene.camera.viewMatrix,
            projection: scene.camera.projectionMatrix.map { Float($0) },
            nearZ: Float(scene.camera.nearZ),
            farZ: Float(scene.camera.farZ),
            lookingDownward: scene.camera.isLookingDownward(),
            background: Fixture.background,
            dark: false,
            pixelScale: 3,
            selectedIndex: realistic ? 0 : nil,
            selectedIndexes: realistic ? [0] : [],
            gizmo: nil,
            outline: realistic,
            realistic: realistic,
            phong: realistic,
            shadows: realistic ? .static : .off,
            ssao: realistic,
            ssaoSetting: realistic,
            gloss: realistic,
            selectionBrackets: realistic ? [SelectionBracket(box: scene.volume.bounds, transform: Affine3(), autoDrop: true, yellow: false)] : []
        )
        let plates = realistic ? ScenePlates(origins: [Vec3.zero, Vec3(x: 300, y: 0, z: 0)], current: 0, names: ["First", "Second"]) : nil
        let pixels = try Fixture.draw(scene, frame, plates: plates, fxaa: realistic, samples: realistic ? 4 : 0)
        try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "\(name).png"))

        // The middle of the plate: Bed3D::render_default()'s grey, between the grid's lines.
        let middle = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project(Vec3(x: 125, y: 125, z: 0)))
        #expect(Fixture.near(middle, Fixture.defaultBed, 4), "the plate's middle is \(middle)")
        // The middle of the cube's top: the filament's orange, lit, brightened when selected.
        let top = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project(Vec3(x: 70, y: 180, z: 20)))
        // With the outline on too, in the realistic view (Android bug 23, fixed on iOS).
        #expect(top.r > top.g && top.g > top.b && top.r - top.b > 40, "the cube's top is \(top)")
        // Nothing in the top left corner, behind the plate: the background. The SSAO pass leaves out
        // the plate alone (_render_ssao_pass()), and its shader takes the colour for the normals
        // nothing gives it, so the realistic view's background comes out lighter, as OrcaSlicer's.
        let corner = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: (30, 20))
        let background = Fixture.background.map { Int(($0 * 255).rounded()) }
        if realistic {
            #expect(corner.r == corner.g && corner.g == corner.b && corner.r >= background[0], "the corner is \(corner)")
        } else {
            #expect(Fixture.near(corner, background, 2), "the corner is \(corner)")
        }
    }

    /// The variable layer height: the cube in the colours of its layers, and
    /// the bar at the view's right edge, over a dark background.
    @Test func drawsTheVariableLayerHeight() throws {
        let directory = try Fixture.directory("layer-height")
        let scene = try Fixture.Scene(directory)
        let layers = (0..<100).flatMap { [Double($0) * 0.2, Double($0 + 1) * 0.2] }
        let editing = LayerEditingView(
            mesh: ScenePath(directory.appending(path: "cube.mesh").path),
            layers: layers,
            profile: [0, 0.2, 20, 0.2],
            objectMaxZ: 20,
            layerHeight: 0.2,
            minLayerHeight: 0.07,
            maxLayerHeight: 0.3,
            objectPrintZHeight: 20,
            cursorZ: nil,
            bandWidth: 2
        )
        let bar = CGRect(x: Fixture.width - 210, y: 0, width: 210, height: Fixture.height)
        let frame = SceneFrame(
            view: scene.camera.viewMatrix,
            projection: scene.camera.projectionMatrix.map { Float($0) },
            nearZ: Float(scene.camera.nearZ),
            farZ: Float(scene.camera.farZ),
            lookingDownward: scene.camera.isLookingDownward(),
            background: [0.1, 0.1, 0.1, 1],
            dark: true,
            pixelScale: 3,
            selectedIndex: 0,
            selectedIndexes: [0],
            gizmo: nil,
            layerEditing: SceneLayerEditing(view: editing, indexes: [0], bar: bar)
        )
        let pixels = try Fixture.draw(scene, frame, plates: nil, fxaa: false, samples: 0)
        try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "layer-height.png"))

        // generate_layer_height_texture(): 0.2 mm layers are between the palette's lightest colours,
        // striped darker towards the layers' ends, on the dark background (25).
        let top = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project(Vec3(x: 70, y: 180, z: 20)))
        #expect(abs(top.r - top.b) < 40 && top.g > 60, "the cube's top is \(top)")
        let barMiddle = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: (Double(bar.midX), Double(bar.midY)))
        #expect(barMiddle.r > 60 && barMiddle.g > 60 && barMiddle.b > 60, "the bar's middle is \(barMiddle)")
    }

    /// Everything else a frame can hold, at once: a gizmo with all its parts,
    /// the sidebar's hints, the sequential clearance and the height limits, a
    /// layer range, a section, framed volumes, the cut's colour clip and
    /// clipping planes, the overhangs, a wireframe, painted and transparent
    /// volumes, the preview's shells and tool marker, in the dark theme, on
    /// plates drawn from below. Drawn without a GL error, and kept to be looked at.
    @Test(arguments: [false, true])
    func drawsEveryPartOfAFrame(fromBelow: Bool) throws {
        let name = fromBelow ? "everything-below" : "everything"
        let directory = try Fixture.directory(name)
        let scene = try Fixture.Scene(directory)
        if fromBelow {
            scene.camera.selectView(.bottom)
            scene.camera.applyProjection(scene.bed.extendedBox.merge(scene.volume.bounds))
        }
        let cube = try Fixture.cube(in: directory, at: Vec3(x: 180, y: 80, z: 10))
        let instance = cube.instances[0]
        let meshes = MeshCache()
        let red = ColorRgba(red: 1, green: 0, blue: 0)
        let blue = ColorRgba(red: 0, green: 0, blue: 1, alpha: 0.5)
        let painted = try SceneLoader.loadPaintedMesh(0, PaintedMesh(state: 2, mesh: ScenePath(directory.appending(path: "cube.mesh").path)), instance, red, meshes)
        let faint = try SceneLoader.loadObject(1, cube, instance, Fixture.cubeColor, meshes)
            .inAssembly(Affine3().withTranslation(Vec3(x: 180, y: 140, z: 10)), Vec3.zero, false, true)
        let shell = try SceneLoader.loadObject(2, cube, instance, ColorRgba(red: 0.5, green: 0.8, blue: 0.5, alpha: 0.5), meshes)
        let mesh = scene.volume.mesh
        let face = GizmoFace([100, 100, 5, 140, 100, 5, 140, 140, 5], blue)
        let lines = GizmoLines(segments: [0, 0, 1, 250, 250, 1], color: red, width: 3)
        let placed = GizmoMesh("gizmo", mesh, Affine3().withTranslation(Vec3(x: 125, y: 40, z: 10)), blue, emission: 0.2)
        let gizmo = GizmoFrame(
            lines: [lines],
            grabbers: GrabberShape.allCases.enumerated().map { index, shape in
                GizmoGrabber(Affine3().withTranslation(Vec3(x: 40 + 20 * Double(index), y: 220, z: 5)), red, shape)
            },
            faces: [face],
            overlay: [face],
            overlayDepth: true,
            sceneMeshes: [placed],
            sceneFaces: [face],
            sceneLines: [lines],
            meshes: [placed]
        )
        let frame = SceneFrame(
            view: scene.camera.viewMatrix,
            projection: scene.camera.projectionMatrix.map { Float($0) },
            nearZ: Float(scene.camera.nearZ),
            farZ: Float(scene.camera.farZ),
            lookingDownward: scene.camera.isLookingDownward(),
            background: [0.2, 0.2, 0.22, 1],
            dark: true,
            pixelScale: 3,
            selectedIndex: 0,
            selectedIndexes: [0],
            gizmo: gizmo,
            overhangNormalZ: -0.7,
            outline: true,
            clearance: SceneClearance(
                PlateClearance(
                    outlines: [[Point2(x: 160, y: 60), Point2(x: 200, y: 60), Point2(x: 200, y: 100), Point2(x: 160, y: 100)]],
                    fill: [Point2(x: 160, y: 60), Point2(x: 200, y: 60), Point2(x: 200, y: 100)],
                    heightLimitFill: [Vector3(x: 160, y: 60, z: 25), Vector3(x: 200, y: 60, z: 25), Vector3(x: 200, y: 100, z: 25)],
                    renderFill: true
                )
            ),
            layerRangeHint: LayerRangeHint(bottom: 5, top: 15, field: .minZ, indexes: [0]),
            colorClipPlane: [0, 0, -1, 10],
            clippingPlane: [0, 0, -1, 18],
            clippedIndex: 0,
            section: [60, 170, 18, 80, 170, 18, 80, 190, 18],
            framedVolumes: [FramedVolume(box: faint.bounds, color: meshBooleanTool)],
            sinkingContours: true,
            forceSinkingContours: true,
            sidebarHints: [placed],
            selectionBrackets: [SelectionBracket(box: scene.volume.bounds, transform: Affine3(), autoDrop: false, yellow: true)],
            heightLimits: ExtruderClearance(heightToLid: 120, heightToRod: 25),
            bedType: "Textured PEI Plate",
            calibrationLogo: true
        )
        let pixels = try Fixture.draw(scene, frame, plates: nil, fxaa: false, samples: 4) { renderer in
            renderer.setObjects([scene.volume.withWireframe(true), painted, faint])
            renderer.setShells([shell])
            renderer.setToolMarker(mesh, Vec3(x: 125, y: 125, z: 10))
        }
        try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "\(name).png"))
    }

    /// The canvas's "Overhangs" and the support painting's highlight: the underside of a cube
    /// that hangs in the air is tinted red, along the way up of a tilted plate too.
    /// iOS only: Android gives the shaders no way up (Android bug 39).
    @Test func tintsTheOverhangs() throws {
        let directory = try Fixture.directory("overhangs")
        let scene = try Fixture.Scene(directory)
        scene.camera.selectView(.bottom)
        scene.camera.applyProjection(scene.bed.extendedBox.merge(scene.volume.bounds))
        let cube = try Fixture.cube(in: directory, at: Vec3(x: 180, y: 80, z: 30))
        let raised = try SceneLoader.loadObject(0, cube, cube.instances[0], Fixture.cubeColor, MeshCache())
        func underside(_ normalZ: Float?) throws -> (r: Int, g: Int, b: Int, a: Int) {
            let frame = SceneFrame(
                view: scene.camera.viewMatrix,
                projection: scene.camera.projectionMatrix.map { Float($0) },
                nearZ: Float(scene.camera.nearZ),
                farZ: Float(scene.camera.farZ),
                lookingDownward: scene.camera.isLookingDownward(),
                background: Fixture.background,
                dark: false,
                pixelScale: 3,
                selectedIndex: nil,
                selectedIndexes: [],
                gizmo: nil,
                overhangNormalZ: normalZ,
                platesHidden: true
            )
            let pixels = try Fixture.draw(scene, frame, plates: nil, fxaa: false, samples: 0) { $0.setObjects([raised]) }
            try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "overhangs-\(normalZ != nil).png"))
            return try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project(Vec3(x: 180, y: 80, z: 20)))
        }
        let plain = try underside(nil)
        let tinted = try underside(-0.7)
        // Half the cube's orange, half gouraud.fs's LightRed (0.78, 0, 0): less green, no more of it than a half.
        #expect(tinted.g < plain.g * 2 / 3 && tinted.r > tinted.g * 2, "\(plain) became \(tinted)")
    }

    /// GLVolume::simple_render(): the preview's shell of a painted cube shows the paint in its own
    /// colour, and the rest in the cube's, each as see-through as an unpainted shell. The second time,
    /// as with a new GL context, the corners come from the files again.
    /// iOS only: Android draws the whole shell in the cube's colour (Android bug 47).
    @Test func paintedShellsShowTheirPaint() throws {
        let directory = try Fixture.directory("shells")
        let scene = try Fixture.Scene(directory)
        let white = ColorRgba(red: 1, green: 1, blue: 1)
        let green = ColorRgba(red: 0, green: 0.6, blue: 0.1)
        let cube = try Fixture.cube(in: directory, at: Vec3(x: 180, y: 80, z: 10))
        let top = directory.appending(path: "top.mesh")
        try Fixture.writeMesh([4, 5, 6, 4, 6, 7], to: top)
        let painted = cube.withPainted(cube.painted, [PaintedMesh(state: 2, mesh: ScenePath(top.path))])
        let meshes = MeshCache(drawn: true)
        func pixels(_ name: String, _ plateObject: PlateObject, _ colors: [ColorRgba]) throws -> [(r: Int, g: Int, b: Int, a: Int)] {
            let shells = PlateShells(objects: [(first: plateObject, second: 0)], alpha: 0.5)
            let loaded = try ShellLoader.load(shells, colors, white, meshes)
            #expect(loaded.allSatisfy { $0.mesh.vertices.isEmpty })
            let pixels = try Fixture.draw(scene, Fixture.frame(scene), plates: nil, fxaa: false, samples: 0) {
                $0.setObjects([])
                $0.setShells(loaded)
            }
            try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "shells-\(name).png"))
            return try [Vec3(x: 180, y: 80, z: 20), Vec3(x: 180, y: 70, z: 10)].map { try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project($0)) }
        }
        let allWhite = try pixels("white", cube, [white])
        let allGreen = try pixels("green", cube, [green])
        #expect(allWhite[0] != allGreen[0] && allWhite[1] != allGreen[1])
        for time in 1...2 {
            let both = try pixels("painted-\(time)", painted, [white, green])
            #expect(both[0] == allGreen[0], "top: \(both[0]) instead of \(allGreen[0])")
            #expect(both[1] == allWhite[1], "side: \(both[1]) instead of \(allWhite[1])")
        }
        // Painted all over, the cube leaves nothing in its own colour.
        let whole = directory.appending(path: "whole.mesh")
        try Data(contentsOf: URL(filePath: cube.mesh.value)).write(to: whole)
        let covered = cube.withPainted(cube.painted, [PaintedMesh(state: 2, mesh: ScenePath(whole.path))])
        let shells = try ShellLoader.load(PlateShells(objects: [(first: covered, second: 0)], alpha: 0.5), [white, green], white, meshes)
        #expect(shells.map(\.key) == [whole.path])
        // The preview keeps the meshes of what it shows, and no others.
        #expect(ShellLoader.meshKeys(PlateShells(objects: [(first: painted, second: 0)], alpha: 0.5)) == [MeshCache.key(painted.mesh.value, [top.path]), top.path])
    }

    /// _render_shadows(): the cube darkens the plate beside it, under the plate's own light and
    /// under the camera's, and nothing else; the realistic view alone has shadows.
    @Test(arguments: [ShadowMode.static, .orbit])
    func theCubeShadowsThePlate(mode: ShadowMode) throws {
        let directory = try Fixture.directory("shadows-\(mode.value)")
        let scene = try Fixture.Scene(directory)
        let plain = try Fixture.draw(scene, Fixture.frame(scene, realistic: true), plates: nil, fxaa: false, samples: 0)
        let shadowed = try Fixture.draw(scene, Fixture.frame(scene, realistic: true, shadows: mode), plates: nil, fxaa: false, samples: 0)
        try Fixture.save(shadowed, Fixture.width, Fixture.height, directory.appending(path: "shadows.png"))

        let changed = Fixture.changes(plain, shadowed, by: 4)
        #expect(changed.darker > 300, "\(changed)")
        // The static light stands still in the world, so it lights the cube's own faces otherwise too.
        if mode == .orbit { #expect(changed.lighter < changed.darker / 20, "\(changed)") }
        #expect(changed.darker < Fixture.width * Fixture.height / 10, "\(changed)")
        // The far corner of the plate, which the cube's shadow does not reach.
        let far = scene.camera.project(Vec3(x: 236, y: 14, z: 0))
        let before = try Fixture.pixel(plain, Fixture.width, Fixture.height, at: far)
        let after = try Fixture.pixel(shadowed, Fixture.width, Fixture.height, at: far)
        #expect(Fixture.near(after, [before.r, before.g, before.b], 3), "\(before) became \(after)")

        let unrealistic = try Fixture.draw(scene, Fixture.frame(scene), plates: nil, fxaa: false, samples: 0)
        let withMode = try Fixture.draw(scene, Fixture.frame(scene, shadows: mode), plates: nil, fxaa: false, samples: 0)
        #expect(unrealistic == withMode)
    }

    /// The X-ray view, a center of mass marker, the ghosts, zones and markers of an IDEX printer's
    /// plate, its collision volumes and their intersections, and a leaning plate's arrow: each
    /// changes the picture where it stands, and leaves the rest of the plate as it was.
    @Test(arguments: Extra.allCases)
    func drawsTheExtra(extra: Extra) throws {
        let directory = try Fixture.directory("extra-\(extra)")
        let scene = try Fixture.Scene(directory)
        if extra == .gravityArrow {
            // The plate's corner with the axes, which the arrow is drawn with.
            let corner = Box3(min: Vec3(x: -60, y: -60, z: 0), max: Vec3(x: 60, y: 60, z: 60))
            scene.camera.zoomToBox(corner)
            scene.camera.applyProjection(scene.bed.extendedBox.merge(scene.volume.bounds))
        }
        var frame = Fixture.frame(scene, axes: extra == .gravityArrow)
        let plain = try Fixture.draw(scene, frame, plates: nil, fxaa: false, samples: 0)
        var plates: ScenePlates?
        var at = Vec3(x: 70, y: 180, z: 20)
        var plate = Fixture.plate()
        var prepare: (PlateRenderer) -> Void = { _ in }
        switch extra {
        case .xray:
            frame = Fixture.frame(scene, xray: true)
        case .centerOfMass:
            at = Vec3(x: 70, y: 180, z: 10)
            frame = Fixture.frame(scene, centerOfMass: [SceneMassMarker(center: at, kind: .object, radius: 6)])
        case .ghosts:
            at = Vec3(x: 170, y: 180, z: 20)
            let ghosts = SceneImexGhosts(
                heads: [SceneImexGhostHead(head: 1, transform: Affine3().withTranslation(Vec3(x: 100, y: 0, z: 0)), color: ColorRgba(red: 0, green: 0.4, blue: 1, alpha: 0.55))],
                copies: [0]
            )
            prepare = { $0.setImexGhosts(ghosts) }
        case .zones:
            at = Vec3(x: 205, y: 65, z: 0)
            plate.geometry.imexZones = [ImexZone(mode: "copy", kind: .copy, triangles: Fixture.square(180, 40, 230, 90))]
            plates = ScenePlates(origins: [Vec3.zero], current: 0, imexModes: ["copy"])
        case .carriages:
            at = Vec3(x: 190, y: 60, z: 10)
            let carriage = ImexCarriage(head: 1, mirrorX: false, mirrorY: false, xTerm: 100, yTerm: 0, boxOffsetX: 0, boxOffsetY: 0)
            let plan = ImexMarkerPlan(
                mode: "copy", primaryHead: 0, primaryBoxOffsetX: 0, primaryBoxOffsetY: 0, boxWidthX: 30, boxWidthY: 30, carriages: [carriage]
            )
            let mesh = scene.volume.mesh
            prepare = {
                $0.setToolMarker(
                    mesh, Vec3(x: 90, y: 60, z: 10), ImexMarkers(plan: plan, colors: [Fixture.cubeColor, ColorRgba(red: 1, green: 1, blue: 0)], toolheadBoxes: true)
                )
            }
        case .exclusion:
            at = Vec3(x: 200, y: 60, z: 30)
            let outline = [Point2(x: 180, y: 40), Point2(x: 220, y: 40), Point2(x: 220, y: 80), Point2(x: 180, y: 80)]
            plate.geometry.exclusionVolumes = [ExclusionVolume(extruder: 0, zMin: 0, zMax: 60, outline: outline, cap: Fixture.square(180, 40, 220, 80))]
            prepare = { $0.setExclusion(PlateExclusion(heights: [30], colors: [ColorRgba(red: 1, green: 0, blue: 0)])) }
        case .intersections:
            let corners = Fixture.square(62, 172, 78, 188).map { Vector3(x: $0.x, y: $0.y, z: 20.5) }
            prepare = { $0.setExclusion(PlateExclusion(intersections: corners)) }
        case .gravityArrow:
            plate.geometry.gravityUp = Vector3(x: 0.6, y: 0, z: 0.8)
        }
        let pixels = try Fixture.draw(try scene.on(plate), frame, plates: plates, fxaa: false, samples: 0, prepare: prepare)
        try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "\(extra).png"))

        let changed = Fixture.changes(plain, pixels, by: 4)
        #expect(changed.lighter + changed.darker > 100, "\(changed)")
        #expect(changed.lighter + changed.darker < Fixture.width * Fixture.height / 8, "\(changed)")
        if extra == .gravityArrow { return }
        let before = try Fixture.pixel(plain, Fixture.width, Fixture.height, at: scene.camera.project(at))
        let after = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project(at))
        #expect(!Fixture.near(after, [before.r, before.g, before.b], 4), "\(before) stayed \(after)")
        let middle = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: scene.camera.project(Vec3(x: 125, y: 125, z: 0)))
        #expect(Fixture.near(middle, Fixture.defaultBed, 4), "the plate's middle is \(middle)")
    }

    enum Extra: CaseIterable, Sendable {
        case xray, centerOfMass, ghosts, zones, carriages, exclusion, intersections, gravityArrow
    }

    /// The texture tool's views: "Fast" (0) stands in the part's place, so of the cube the file's
    /// top alone shows; "Checker" (1) lies over the part.
    @Test(arguments: [0, 1])
    func drawsTheTextureView(view: Int) throws {
        let directory = try Fixture.directory("texture-view-\(view)")
        let scene = try Fixture.Scene(directory)
        let plain = try Fixture.draw(scene, Fixture.frame(scene), plates: nil, fxaa: false, samples: 0)
        let identity: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        // The cube's top, a little over it: position, the normal's channels and the uv of each corner.
        let top = Fixture.square(-10, -10, 10, 10).flatMap { corner -> [Float] in
            [Float(corner.x), Float(corner.y), 10.05, 0, 0, 1, Float(corner.x) / 5, Float(corner.y) / 5]
        }
        let file = TextureViewFile(
            inObject: identity, view: view, useVertexUv: true, projectionMode: 0, center: [0, 0, 0], axis: [0, 0, 1], aspect: 1,
            paletteRgb: [], paletteLab: [], paletteA: [], paletteB: [], pureOnly: false, preferPureDe: 0,
            heightImage: "", colorImage: "", vertices: top, faceCharts: [-1, -1]
        )
        let grey = TextureImage(width: 2, height: 2, rgba: [0, 0, 0, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 255])
        let loaded = LoadedTextureView(path: "view", file: file, height: grey, color: nil)
        let shown = TextureView(volumeKeys: [scene.volume.key], view: ScenePath("view"))
        let pixels = try Fixture.draw(scene, Fixture.frame(scene), plates: nil, fxaa: false, samples: 0) { $0.setTextureView(shown, loaded) }
        try Fixture.save(pixels, Fixture.width, Fixture.height, directory.appending(path: "texture-view.png"))

        let changed = Fixture.changes(plain, pixels, by: 4)
        #expect(changed.lighter + changed.darker > 300, "\(changed)")
        // The cube's front, which faces the camera: the plate behind it with "Fast", the cube with "Checker".
        let front = scene.camera.project(Vec3(x: 70, y: 170, z: 6))
        let before = try Fixture.pixel(plain, Fixture.width, Fixture.height, at: front)
        let after = try Fixture.pixel(pixels, Fixture.width, Fixture.height, at: front)
        #expect(Fixture.near(after, [before.r, before.g, before.b], 4) == (view == 1), "\(before) became \(after)")
    }

    /// The G-code's thumbnail of 512 x 512: the cube from the isometric view,
    /// zoomed to it, on a transparent background.
    @Test func drawsTheThumbnailOfTheCube() async throws {
        let directory = try Fixture.directory("thumbnail")
        let cube = try Fixture.cube(in: directory, at: Vec3(x: 125, y: 125, z: 10))
        let file = ScenePath(directory.appending(path: "thumbnail-512x512.rgba").path)
        let size = ThumbnailSize(width: 512, height: 512)

        let images = try await ThumbnailRenderer().render(
            objects: [cube],
            plate: Fixture.plate(),
            origin: Point2(x: 0, y: 0),
            filamentColors: [Fixture.filamentColor],
            sizes: [size],
            picture: .gcode,
            fileFor: { _ in file }
        )

        #expect(images == [ThumbnailImage(size: size, path: file)])
        let pixels = [UInt8](try Data(contentsOf: URL(fileURLWithPath: file.value)))
        let expected: Int = 512 * 512 * 4
        try #require(pixels.count == expected)
        try Fixture.save(pixels, 512, 512, directory.appending(path: "thumbnail.png"))
        let middle = try Fixture.pixel(pixels, 512, 512, at: (256, 256))
        #expect(middle.a == 255 && middle.r > middle.g && middle.g > middle.b && middle.r - middle.b > 40, "the middle is \(middle)")
        let corner = try Fixture.pixel(pixels, 512, 512, at: (2, 2))
        #expect(corner.a == 0, "the corner is \(corner)")
    }
}

/// The plate view's SwiftUI overlays drawn by ImageRenderer at a scale of 2,
/// kept beside the frames.
@Suite struct PlateOverlaysTests {
    /// The variable layer height bar over a grey page: the black line at the plain
    /// layer height, the blue profile thinner in the middle, and the tooltip in the
    /// theme's window colour at the finger's height left of the bar.
    @Test @MainActor func drawsTheLayerHeightBar() throws {
        let directory = try Fixture.directory("layer-height-bar")
        let editing = LayerEditingView(
            mesh: ScenePath("cube.mesh"),
            layers: [],
            profile: [0, 0.2, 10, 0.1, 20, 0.2],
            objectMaxZ: 20,
            layerHeight: 0.2,
            minLayerHeight: 0.07,
            maxLayerHeight: 0.3,
            objectPrintZHeight: 20,
            cursorZ: 15,
            bandWidth: 2
        )
        let camera = PlateViewCamera()
        let view = HStack(spacing: 0) {
            Spacer()
            LayerHeightBar(camera: camera, editing: editing, onPress: { _ in }, onMove: { _ in }, onRelease: {})
        }
        .frame(width: 200, height: 400)
        .background(Color(white: 0.5))
        .environment(\.displayScale, 2)
        let pixels = try Fixture.snapshot(view, directory.appending(path: "layer-height-bar.png"))

        // The bar is 70 points wide at the right; the profile's scale is 70 / (1.12 * 0.3) per millimetre.
        let scale = 70 / (1.12 * 0.3)
        let baseline = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (2 * (130 + 0.2 * scale), 2 * 100), topRowFirst: true)
        #expect(baseline.r < 60 && baseline.g < 60 && baseline.b < 60, "the baseline is \(baseline)")
        let tip = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (2 * (130 + 0.1 * scale), 2 * 200), topRowFirst: true)
        #expect(tip.b > 150 && tip.r < 100 && tip.g < 100, "the profile's middle is \(tip)")
        // layerHeightAt(15): 0.15, written left of the bar a quarter of the way down.
        let left = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (2 * 110, 2 * 100), topRowFirst: true)
        #expect(abs(left.r - 128) > 40, "the tooltip's place is \(left)")
    }

    /// The labels of two copies, each its window centred where it stands; the
    /// selected one with the print order under a separator.
    @Test @MainActor func drawsTheObjectLabels() throws {
        let directory = try Fixture.directory("object-labels")
        let labels: LinkedHashMap<Int, PlateLabel> = [0: PlateLabel(name: "Cube"), 1: PlateLabel(name: "Cube (2)", printOrder: "Sequence#: 2")]
        let placements = [
            LabelPlacement(index: 0, x: 200, y: 150, selected: false),
            LabelPlacement(index: 1, x: 600, y: 400, selected: true),
            LabelPlacement(index: 2, x: 700, y: 100, selected: false),
        ]
        let view = ObjectLabels(placements: placements, labels: labels)
            .frame(width: 400, height: 300)
            .environment(\.displayScale, 2)
        let pixels = try Fixture.snapshot(view, directory.appending(path: "object-labels.png"))

        for placement in placements.prefix(2) {
            let middle = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (Double(placement.x), Double(placement.y)), topRowFirst: true)
            #expect(middle.a > 0, "the label of copy \(placement.index) is missing")
        }
        // A copy without a label has none.
        let unlabelled = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (700, 100), topRowFirst: true)
        #expect(unlabelled.a == 0)
    }

    /// The center of mass details beside their marker, kept on the view: over the page's
    /// controls with centerOfMassDetailsHost(), under them without it.
    @Test(arguments: [false, true]) @MainActor func showsTheCenterOfMassDetailsOverThePage(hosted: Bool) throws {
        let directory = try Fixture.directory("center-of-mass-details-\(hosted)")
        let surface = PlateSurfaceView(samples: 0)
        let details = CenterOfMassDetails(kind: .object, assembly: false, sum: MassSum(mass: 1), boxMin: nil, boxMax: nil)
        // The marker at the view's right edge: the window, 100 points wide, keeps to the view.
        surface.controller.centerOfMassShown.update { $0 = CenterOfMassShown(details: details, x: 700, y: 300) }
        let page = ZStack {
            CenterOfMassDetailsWindow(surface.controller) { _, _ in AnyView(Color.green.frame(width: 100, height: 40)) }
            // The page's control, over the lower half of the view.
            VStack(spacing: 0) {
                Color.clear
                Color.blue
            }
        }
        .frame(width: 400, height: 300)
        .environment(\.displayScale, 2)
        let pixels = hosted
            ? try Fixture.snapshot(page.centerOfMassDetailsHost(), directory.appending(path: "details.png"))
            : try Fixture.snapshot(page, directory.appending(path: "details.png"))

        // Centred on the marker's height: 130 to 170 points, half of it under the control.
        let above = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (2 * 390, 2 * 140), topRowFirst: true)
        #expect(above.g > above.b, "above the control it is \(above)")
        let covered = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (2 * 390, 2 * 160), topRowFirst: true)
        #expect((covered.g > covered.b) == hosted, "at the control it is \(covered)")
        let left = try Fixture.pixel(pixels.rgba, pixels.width, pixels.height, at: (2 * 290, 2 * 140), topRowFirst: true)
        #expect(left.a == 0, "left of the window it is \(left)")
    }
}

/// What the tests draw and how they look at it.
private enum Fixture {
    static let width = 1024
    static let height = 768
    static let background: [Float] = [0.94, 0.94, 0.94, 1]
    static let filamentColor = "#E5731A"
    static let cubeColor = ColorRgba(red: 0xE5 / 255.0, green: 0x73 / 255.0, blue: 0x1A / 255.0)
    /// Bed3D::DEFAULT_MODEL_COLOR at 0.8, as render_default() draws it, in bytes.
    static let defaultBed = [66, 69, 69]

    /// The bed, the cube at (70, 180) and the plate view's default camera
    /// (PlateViewController.defaultView()): the plate from the front and
    /// above, framed.
    struct Scene {
        let bed: SceneBed
        let volume: SceneObject
        let camera: OrcaCamera

        private init(bed: SceneBed, volume: SceneObject, camera: OrcaCamera) {
            self.bed = bed
            self.volume = volume
            self.camera = camera
        }

        /// The scene on another plate.
        func on(_ plate: PlateDescription) throws -> Scene {
            Scene(bed: try SceneLoader.loadBed(plate), volume: volume, camera: camera)
        }

        init(_ directory: URL) throws {
            bed = try SceneLoader.loadBed(Fixture.plate())
            let cube = try Fixture.cube(in: directory, at: Vec3(x: 70, y: 180, z: 10))
            volume = try SceneLoader.loadObject(0, cube, cube.instances[0], Fixture.cubeColor, MeshCache())
            camera = OrcaCamera()
            camera.setViewport(Fixture.width, Fixture.height)
            camera.selectPlateView(bed.plateBox.center())
            camera.zoomToBox(bed.plateBox)
            let box = bed.extendedBox.merge(volume.bounds)
            camera.sceneBox = box
            camera.applyProjection(box)
        }
    }

    /// A plain frame of `scene`, with what a test adds to it.
    static func frame(
        _ scene: Scene,
        realistic: Bool = false,
        shadows: ShadowMode = .off,
        xray: Bool = false,
        centerOfMass: [SceneMassMarker] = [],
        axes: Bool = false
    ) -> SceneFrame {
        SceneFrame(
            view: scene.camera.viewMatrix,
            projection: scene.camera.projectionMatrix.map { Float($0) },
            nearZ: Float(scene.camera.nearZ),
            farZ: Float(scene.camera.farZ),
            lookingDownward: scene.camera.isLookingDownward(),
            background: background,
            dark: false,
            pixelScale: 3,
            selectedIndex: nil,
            selectedIndexes: [],
            showAxes: axes,
            gizmo: nil,
            realistic: realistic,
            phong: realistic,
            shadows: shadows,
            xray: xray,
            centerOfMass: centerOfMass
        )
    }

    /// The two triangles of a rectangle, from its lowest corner to its highest.
    static func square(_ left: Double, _ bottom: Double, _ right: Double, _ top: Double) -> [Point2] {
        let corners = [Point2(x: left, y: bottom), Point2(x: right, y: bottom), Point2(x: right, y: top), Point2(x: left, y: top)]
        return [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]
    }

    /// How many pixels are lighter and darker in `after` than in `before`, by more than `tolerance`
    /// in the sum of their channels; a pixel of another hue counts as either.
    static func changes(_ before: [UInt8], _ after: [UInt8], by tolerance: Int) -> (lighter: Int, darker: Int) {
        var lighter = 0
        var darker = 0
        for offset in stride(from: 0, to: before.count, by: 4) {
            var sum = 0
            var most = 0
            for channel in 0..<3 {
                let change = Int(after[offset + channel]) - Int(before[offset + channel])
                sum += change
                most = max(most, abs(change))
            }
            if most <= tolerance { continue }
            if sum > 0 { lighter += 1 } else { darker += 1 }
        }
        return (lighter, darker)
    }

    /// The test's own folder in the temporary one.
    static func directory(_ name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "PlateRendererTests/\(name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// The default printer's plate as the engine describes it (describe_plate()):
    /// 250 mm square and as tall, a 10 mm grid with every fifth line bold and
    /// the contour among the thin lines, without a model or texture of its
    /// own, so Bed3D draws its default bed.
    static func plate() -> PlateDescription {
        let size = 250.0
        let corners = [Point2(x: 0, y: 0), Point2(x: size, y: 0), Point2(x: size, y: size), Point2(x: 0, y: size)]
        var thin: [Point2] = []
        var bold: [Point2] = []
        for step in 0...25 {
            let at = Double(step) * 10
            let lines = [Point2(x: at, y: 0), Point2(x: at, y: size), Point2(x: 0, y: at), Point2(x: size, y: at)]
            if step % 5 == 0 { bold += lines } else { thin += lines }
        }
        for index in 0..<4 { thin += [corners[index], corners[(index + 1) % 4]] }
        return PlateDescription(
            geometry: PlateGeometry(
                printableArea: corners,
                printableHeight: size,
                plateTriangles: [corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]],
                excludeTriangles: [],
                thinGridLines: thin,
                boldGridLines: bold,
                bedModel: nil,
                bedTexture: nil,
                defaultBed: true
            ),
            filamentColor: ColorRgba(red: 0.5, green: 0.5, blue: 0.5)
        )
    }

    /// The engine's 20 mm calibration cube standing at `position` (its
    /// middle), its mesh written as the engine writes meshes (mesh_file_magic
    /// "OMSH", version 1, the counts, the positions and the triangles).
    static func cube(in directory: URL, at position: Vec3) throws -> PlateObject {
        let mesh = directory.appending(path: "cube.mesh")
        try writeMesh([0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7], to: mesh)
        let center = Vector3(x: position.x, y: position.y, z: position.z)
        let dimensions = ModelDimensions(widthMillimeters: 20, depthMillimeters: 20, heightMillimeters: 20)
        let inspection = ModelInspection(
            facetCount: 12,
            dimensions: dimensions,
            boxCenter: center,
            mesh: ScenePath(mesh.path),
            placement: Transform3(columns: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, position.x, position.y, position.z, 1]),
            fit: .inside,
            boundingSphere: BoundingSphere(center: center, radius: 10 * 3.0.squareRoot()),
            rotationDegrees: Vector3(x: 0, y: 0, z: 0),
            unscaledDimensions: dimensions
        )
        return .calibrationCube(PlateObject.CalibrationCube(instances: [PlateInstance(inspection: inspection)]))
    }

    /// A mesh file of [triangles] between the corners of the 20 mm cube.
    static func writeMesh(_ triangles: [Int32], to file: URL) throws {
        let positions: [Float] = [-10, -10, -10, 10, -10, -10, 10, 10, -10, -10, 10, -10, -10, -10, 10, 10, -10, 10, 10, 10, 10, -10, 10, 10]
        var data = Data("OMSH".utf8)
        for value: Int32 in [1, 8, Int32(triangles.count / 3)] { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        for value in positions { withUnsafeBytes(of: value.bitPattern.littleEndian) { data.append(contentsOf: $0) } }
        for value in triangles { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        try data.write(to: file)
    }

    /// The frame drawn by a PlateRenderer of a context of its own into a framebuffer
    /// of RGBA8 and DEPTH24_STENCIL8: its pixels, the bottom row first. `prepare`
    /// hands the renderer what else the scene holds.
    static func draw(
        _ scene: Scene,
        _ frame: SceneFrame,
        plates: ScenePlates?,
        fxaa: Bool,
        samples: Int,
        prepare: (PlateRenderer) -> Void = { _ in }
    ) throws -> [UInt8] {
        try GLTestLock.withLock { try drawAlone(scene, frame, plates: plates, fxaa: fxaa, samples: samples, prepare: prepare) }
    }

    private static func drawAlone(
        _ scene: Scene,
        _ frame: SceneFrame,
        plates: ScenePlates?,
        fxaa: Bool,
        samples: Int,
        prepare: (PlateRenderer) -> Void
    ) throws -> [UInt8] {
        let context = try #require(EAGLContext(api: .openGLES3))
        try #require(EAGLContext.setCurrent(context))
        defer { EAGLContext.setCurrent(nil) }
        let target = try Framebuffer(width: width, height: height, samples: samples)
        defer { target.release() }

        let renderer = PlateRenderer()
        renderer.contextCreated()
        renderer.fxaa = fxaa
        renderer.setBed(scene.bed)
        renderer.setObjects([scene.volume])
        if let plates { renderer.setPlates(plates) }
        renderer.setFrame(frame)
        prepare(renderer)
        while glGetError() != GLenum(GL_NO_ERROR) {}
        // As OrcaGLView draws a frame.
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), target.framebuffer)
        glViewport(0, 0, GLsizei(width), GLsizei(height))
        renderer.draw(framebuffer: target.framebuffer, width: width, height: height)
        let error = glGetError()
        #expect(error == GLenum(GL_NO_ERROR), "GL error 0x\(String(error, radix: 16))")
        return target.read()
    }

    /// `view` drawn by ImageRenderer at a scale of 2, written as a PNG to `url`: its
    /// RGBA pixels, premultiplied, the top row first.
    @MainActor static func snapshot(_ view: some View, _ url: URL) throws -> (rgba: [UInt8], width: Int, height: Int) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        try write(image, url)
        var rgba = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = rgba.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        try #require(drawn)
        return (rgba, image.width, image.height)
    }

    /// The pixel at `point`, in pixels from the top left, of RGBA `pixels` with the bottom row first.
    static func pixel(
        _ pixels: [UInt8], _ width: Int, _ height: Int, at point: (Double, Double)?, topRowFirst: Bool = false
    ) throws -> (r: Int, g: Int, b: Int, a: Int) {
        let (x, y) = try #require(point)
        let column = Int(x)
        let row = topRowFirst ? Int(y) : height - 1 - Int(y)
        try #require((0..<width).contains(column) && (0..<height).contains(row))
        let offset = (row * width + column) * 4
        return (Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]), Int(pixels[offset + 3]))
    }

    static func near(_ pixel: (r: Int, g: Int, b: Int, a: Int), _ rgb: [Int], _ tolerance: Int) -> Bool {
        abs(pixel.r - rgb[0]) <= tolerance && abs(pixel.g - rgb[1]) <= tolerance && abs(pixel.b - rgb[2]) <= tolerance
    }

    /// RGBA `pixels` with the bottom row first, written as a PNG to `url`, whose path the test prints.
    static func save(_ pixels: [UInt8], _ width: Int, _ height: Int, _ url: URL) throws {
        let row = width * 4
        var flipped = [UInt8](repeating: 0, count: pixels.count)
        for y in 0..<height {
            flipped[((height - 1 - y) * row)..<((height - y) * row)] = pixels[(y * row)..<((y + 1) * row)]
        }
        let provider = try #require(CGDataProvider(data: Data(flipped) as CFData))
        let image = try #require(
            CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: row,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        try write(image, url)
    }

    /// `image` written as a PNG to `url`, whose path the test prints.
    static func write(_ image: CGImage, _ url: URL) throws {
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        print("PlateRendererTests: \(url.path)")
    }

    /// A framebuffer of RGBA8 and DEPTH24_STENCIL8 renderbuffers, multisampled with `samples`
    /// and then resolved into one of a single sample to be read.
    final class Framebuffer {
        let framebuffer: GLuint
        private let width: Int
        private let height: Int
        private var resolve: GLuint = 0
        private var renderbuffers: [GLuint] = [0, 0, 0]

        init(width: Int, height: Int, samples: Int) throws {
            self.width = width
            self.height = height
            var name: GLuint = 0
            glGenFramebuffers(1, &name)
            framebuffer = name
            glGenRenderbuffers(3, &renderbuffers)
            glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)
            glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderbuffers[0])
            glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), GLsizei(samples), GLenum(GL_RGBA8), GLsizei(width), GLsizei(height))
            glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), renderbuffers[0])
            glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderbuffers[1])
            glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), GLsizei(samples), GLenum(GL_DEPTH24_STENCIL8), GLsizei(width), GLsizei(height))
            glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_STENCIL_ATTACHMENT), GLenum(GL_RENDERBUFFER), renderbuffers[1])
            try #require(glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE))
            if samples > 0 {
                glGenFramebuffers(1, &resolve)
                glBindFramebuffer(GLenum(GL_FRAMEBUFFER), resolve)
                glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderbuffers[2])
                glRenderbufferStorage(GLenum(GL_RENDERBUFFER), GLenum(GL_RGBA8), GLsizei(width), GLsizei(height))
                glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), renderbuffers[2])
                try #require(glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE))
            }
            glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)
        }

        /// The colours, resolved first when multisampled, the bottom row first.
        func read() -> [UInt8] {
            if resolve != 0 {
                glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), framebuffer)
                glBindFramebuffer(GLenum(GL_DRAW_FRAMEBUFFER), resolve)
                glBlitFramebuffer(
                    0, 0, GLint(width), GLint(height), 0, 0, GLint(width), GLint(height), GLbitfield(GL_COLOR_BUFFER_BIT), GLenum(GL_NEAREST)
                )
                glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), resolve)
            } else {
                glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), framebuffer)
            }
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            glReadPixels(0, 0, GLsizei(width), GLsizei(height), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &pixels)
            return pixels
        }

        func release() {
            var framebuffers = [framebuffer, resolve]
            glDeleteFramebuffers(2, &framebuffers)
            glDeleteRenderbuffers(3, &renderbuffers)
        }
    }
}
