import CoreModel
import Foundation
import SlicingAPI
import SlicingNative
import Testing

/// PlateInspector on the engine the app links, with the 20 mm cube of
/// OrcaSlicer's own tests.
extension NativeSlicerEngineTests {
    @Test func describesThePlateOfThePrinterTheCubeSlicesWith() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        let directory = Self.work.appending(path: "plate", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let outcome = await engine.describePlate(profiles: presets.selection, directory: ScenePath(directory.path(percentEncoded: false)))

        guard case .success(let success) = outcome else {
            Issue.record("The plate was not described: \(outcome)")
            return
        }
        let geometry = success.description.geometry
        print("Plate of \(presets.selection.printer.value): \(geometry.printableArea), \(geometry.printableHeight) mm high, \(geometry.buildVolumeShape)")
        #expect(geometry.printableArea.count >= 4)
        #expect(geometry.printableHeight > 0)
        #expect(geometry.buildVolumeShape == .rectangle)
        #expect(geometry.circle == nil)
        #expect(!geometry.plateTriangles.isEmpty && geometry.plateTriangles.count % 3 == 0)
        #expect(!geometry.thinGridLines.isEmpty && geometry.thinGridLines.count % 2 == 0)
        // The first filament's "#RRGGBB" colour, opaque.
        #expect(success.description.filamentColor.alpha == 1)
    }

    @Test func inspectsAndLoadsTheCubesOfOrcasTests() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        let mesh = Self.work.appending(path: "inspected-cube.mesh").path(percentEncoded: false)

        // inspect_model() reads STL files, or the meshes a load wrote.
        let stl = ModelPath(Self.repository.appending(path: "upstream/OrcaSlicer/tests/data/test_stl/ASCII/20mmbox-LF.stl").path(percentEncoded: false))
        let inspected = await engine.inspect(model: .localFile(.init(path: stl)), profiles: presets.selection, mesh: ScenePath(mesh), plate: [])

        guard case .success(let success) = inspected else {
            Issue.record("The cube was not inspected: \(inspected)")
            return
        }
        let inspection = success.inspection
        #expect(inspection.facetCount == 12)
        #expect(abs(inspection.dimensions.widthMillimeters - 20) < 1e-6)
        #expect(abs(inspection.dimensions.depthMillimeters - 20) < 1e-6)
        #expect(abs(inspection.dimensions.heightMillimeters - 20) < 1e-6)
        #expect(abs(inspection.volume - 8_000) < 1e-3)
        #expect(inspection.openEdges == 0)
        #expect(inspection.fit == .inside)
        #expect(inspection.mesh == ScenePath(mesh))
        #expect(FileManager.default.fileExists(atPath: mesh))
        // On the plate: the bottom of the cube at height 0, its centre 10 mm above it.
        #expect(abs(inspection.boxCenter.z - 10) < 1e-6)

        let progress = LoadProgressLog()
        let loaded = await engine.load(
            sources: [Self.cubeFile],
            profiles: presets.selection,
            plate: [],
            prefix: ScenePath(Self.work.appending(path: "loaded-cube").path(percentEncoded: false)),
            progress: { progress.append($0, $1) }
        )

        let object = try #require(Self.loadedObject(loaded))
        #expect(!object.name.isEmpty)
        #expect(object.parts.isEmpty)
        #expect(object.instances.count == 1)
        #expect(object.instances.first?.inspection.facetCount == 12)
        #expect(object.instances.first?.inspection.fit == .inside)
        #expect(FileManager.default.fileExists(atPath: object.source.value))
        // load_files()'s progress dialog starts at the file it reads, and tells each change once.
        #expect(progress.reports.first?.percent == 0)
        #expect(progress.reports.first?.file == "20mm_cube.obj")
        #expect(progress.isEachReportNew)
    }

    @Test func theCancelOfTheLoadsProgressDialogStopsTheLoad() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        let prefix = ScenePath(Self.work.appending(path: "cancelled-cube").path(percentEncoded: false))

        let cancelled = await engine.load(sources: [Self.cubeFile], profiles: presets.selection, plate: [], prefix: prefix) { _, _ in
            engine.cancelLoad()
        }
        #expect(cancelled == .cancelled(.init()))

        // The next load starts without the Cancel of the one before.
        let loaded = await engine.load(sources: [Self.cubeFile], profiles: presets.selection, plate: [], prefix: prefix)
        #expect(Self.loadedObject(loaded) != nil)
    }

    @Test func savesAProjectThatLoadsBack() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        let loaded = await engine.load(
            sources: [Self.cubeFile],
            profiles: presets.selection,
            plate: [],
            prefix: ScenePath(Self.work.appending(path: "project-cube").path(percentEncoded: false))
        )
        let cube = Self.placed(try #require(Self.loadedObject(loaded)))
        let project = Self.work.appending(path: "cube.3mf").path(percentEncoded: false)

        let saved = await engine.saveProject(
            path: ScenePath(project),
            plate: [cube],
            profiles: presets.selection,
            plates: [ProjectPlate(name: "Cube plate", settings: ModelSettings(["curr_bed_type": "Textured PEI Plate"]))]
        )
        #expect(saved == .success)
        #expect(FileManager.default.fileExists(atPath: project))

        let reloaded = await engine.load(
            sources: [ModelPath(project)],
            profiles: presets.selection,
            plate: [],
            prefix: ScenePath(Self.work.appending(path: "reloaded-cube").path(percentEncoded: false))
        )
        guard case .success(let success) = reloaded else {
            Issue.record("The project did not load back: \(reloaded)")
            return
        }
        // Its objects alone ("Import geometry only"), which leaves the presets as they are.
        #expect(success.project == nil)
        #expect(success.objects.count == 1)
        let object = try #require(success.objects.first)
        #expect(object.name == cube.name)
        #expect(object.instances.count == 1)
        #expect(object.instances.first?.inspection.facetCount == 12)
        let size = try #require(object.instances.first?.inspection.dimensions)
        #expect(abs(size.widthMillimeters - 20) < 1e-3 && abs(size.depthMillimeters - 20) < 1e-3 && abs(size.heightMillimeters - 20) < 1e-3)
    }

    @Test func validatesAPlateTheCubeFits() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        await engine.selectPlate(index: 0, count: 1)
        let loaded = await engine.load(
            sources: [Self.cubeFile],
            profiles: presets.selection,
            plate: [],
            prefix: ScenePath(Self.work.appending(path: "validated-cube").path(percentEncoded: false))
        )
        let cube = Self.placed(try #require(Self.loadedObject(loaded)))

        let validation = try #require(await engine.validatePlate(plate: [cube], profiles: presets.selection, plateSettings: ModelSettings()))

        #expect(validation.error == nil)
        #expect(validation.printObjects.map(\.objectIndex) == [0])
        #expect(validation.printObjects.first?.printZMin == 0)
    }

    /// iOS alone (docs/android-bugs.md, 44): the place of the prime tower reaches the print of every plate.
    @Test func thePrimeTowerOfAnyPlateIsJudgedWhereThePlateHasIt() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        for plate in 0..<2 {
            await engine.selectPlate(index: plate, count: 2)
            let loaded = await engine.load(
                sources: [Self.cubeFile],
                profiles: presets.selection,
                plate: [],
                prefix: ScenePath(Self.work.appending(path: "tower-cube-\(plate)").path(percentEncoded: false))
            )
            let cube = Self.placed(try #require(Self.loadedObject(loaded)))
            // Smooth timelapse prints a tower with a single filament too.
            func judged(x: String) async throws -> PlateValidation {
                let tower = ModelSettings(["enable_prime_tower": "1", "timelapse_type": "1", "wipe_tower_x": x, "wipe_tower_y": "20.000"])
                return try #require(await engine.validatePlate(plate: [cube], profiles: presets.selection, plateSettings: tower))
            }

            #expect(try await judged(x: "20.000").error == nil, "plate \(plate + 1)")
            #expect(try await judged(x: "-50.000").error != nil, "plate \(plate + 1)")
        }
        await engine.selectPlate(index: 0, count: 1)
    }

    /// iOS alone (docs/android-bugs.md, 45): a project of a printer whose vendor is not installed keeps its process.
    @Test func aProjectOfAnAbsentPrinterKeepsItsPresets() async throws {
        let engine = Self.engine
        let before = try #require(await Self.readyPresets())
        let project = Self.repository.appending(path: "slicing/native/Tests/data/cube-of-absent-printer.3mf")
        let loaded = await engine.load(
            sources: [ModelPath(project.path(percentEncoded: false))],
            profiles: before.selection,
            plate: [],
            prefix: ScenePath(Self.work.appending(path: "absent-printer").path(percentEncoded: false)),
            load: .project
        )
        #expect(Self.loadedObject(loaded) != nil)
        let opened = try #require(Self.presets(await engine.presets()))
        #expect(opened.selection.printer == ProfileId("Bambu Lab A1 0.4 nozzle(cube-of-absent-printer.3mf)"))
        #expect(opened.selection.process == ProfileId("0.20mm Standard @BBL A1(cube-of-absent-printer.3mf)"))
        #expect(opened.selection.filament == ProfileId("Bambu PLA Basic @BBL A1(cube-of-absent-printer.3mf)"))

        // A request for the presets from before the project, as the app's scene still asks while it opens.
        let directory = Self.work.appending(path: "absent-printer-plate", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        _ = await engine.describePlate(profiles: before.selection, directory: ScenePath(directory.path(percentEncoded: false)))
        let after = try #require(Self.presets(await engine.presets()))
        #expect(after.selection == opened.selection)

        // The other tests' presets again.
        _ = await engine.resetProjectPresets()
        _ = await engine.selectPreset(choice: .printer(.init(preset: before.selection.printer)))
        _ = await engine.selectPreset(choice: .process(.init(preset: before.selection.process)))
        let restored = try #require(Self.presets(await engine.selectPreset(choice: .filament(.init(preset: before.selection.filament)))))
        #expect(restored.selection == before.selection)
    }

    @Test func placesAndDescribesTheCubeOnThePlate() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())
        let loaded = await engine.load(
            sources: [Self.cubeFile],
            profiles: presets.selection,
            plate: [],
            prefix: ScenePath(Self.work.appending(path: "placed-cube").path(percentEncoded: false))
        )
        let cube = Self.placed(try #require(Self.loadedObject(loaded)))

        let placed = await engine.placeObjects(plate: [cube], profiles: presets.selection, manipulation: .updatePrintVolume)
        guard case .success(let success) = placed else {
            Issue.record("The cube was not placed: \(placed)")
            return
        }
        #expect(success.inspections.map(\.count) == [1])
        #expect(success.inspections.first?.first?.fit == .inside)

        // ArrangeJob of the plate, which tells its progress as the job numbered 1.
        let jobs = PlateJobLog()
        let arranged = await engine.placeObjects(
            plate: [cube],
            profiles: presets.selection,
            manipulation: .arrangePlate(.init(settings: ArrangeSettings())),
            job: 1
        ) { jobs.append($0) }
        guard case .success(let arrangement) = arranged else {
            Issue.record("The plate was not arranged: \(arranged)")
            return
        }
        #expect(arrangement.plates == 1)
        #expect(arrangement.inspections.map(\.count) == [1])
        #expect(!jobs.reports.isEmpty && jobs.reports.allSatisfy { $0.job == .arrange })
        #expect(jobs.reports.last?.percent == 100)

        // GLCanvas3D::do_move(): 30 mm to the right.
        let previous = cube.instances[0].placement
        var moved = previous.columns
        moved[12] += 30
        let move = await engine.place(
            plateObject: cube,
            profiles: presets.selection,
            previous: previous,
            placement: Transform3(columns: moved),
            autoDrop: true,
            manipulation: .move,
            instance: 0
        )
        guard case .success(let movedCube) = move else {
            Issue.record("The cube was not moved: \(move)")
            return
        }
        #expect(movedCube.inspection.placement == Transform3(columns: moved))
        #expect(movedCube.synchronized.isEmpty)

        // Selection::paste_objects_from_clipboard(): the copy takes the empty cell nearest to the cube.
        let copied = await engine.copy(
            plate: [cube],
            sources: [cube],
            count: 1,
            placement: .paste,
            profiles: presets.selection,
            prefix: ScenePath(Self.work.appending(path: "copied-cube").path(percentEncoded: false))
        )
        let copy = try #require(Self.loadedObject(copied))
        #expect(copy.instances.first?.inspection.fit == .inside)
        #expect(copy.instances.first?.inspection.placement != previous)

        let volume = await engine.describeVolume(plateObject: cube, profiles: presets.selection, placement: cube.instances[0].placement, volume: 0)
        guard case .success(let description) = volume else {
            Issue.record("The cube's volume was not described: \(volume)")
            return
        }
        #expect(description.description.facets == 12)
        #expect(abs(description.description.volume - 8_000) < 1e-3)
        #expect(abs(description.description.world.size.x - 20) < 1e-6)

        let planes = await engine.flatteningPlanes(plateObject: cube, profiles: presets.selection, placement: cube.instances[0].placement)
        guard case .success(let faces) = planes else {
            Issue.record("The cube's faces were not found: \(planes)")
            return
        }
        // A cube can lie on its six faces.
        #expect(faces.planes.count == 6)

        let stl = Self.work.appending(path: "cube-export.stl").path(percentEncoded: false)
        let exported = await engine.exportMesh(plate: [cube], index: 0, format: .stl, profiles: presets.selection, path: ScenePath(stl))
        #expect(exported == .success(.init()))
        #expect(FileManager.default.fileExists(atPath: stl))

        let tower = await engine.describeWipeTower(plate: [cube], profiles: presets.selection, plateSettings: ModelSettings())
        guard case .success(let wipeTower) = tower else {
            Issue.record("The wipe tower was not described: \(tower)")
            return
        }
        // One filament prints no wipe tower.
        #expect(!wipeTower.tower.shown)

        // -cos() of the support threshold angle: overhangs face down.
        let normalZ = try #require(await engine.overhangNormalZ(profiles: presets.selection))
        #expect(normalZ < 0 && normalZ > -1)
    }

    @Test func addsAShapeAndFindsOrcasHandyModels() async throws {
        let engine = Self.engine
        let presets = try #require(await Self.readyPresets())

        let added = await engine.addPrimitive(
            plate: [],
            shape: "Cylinder",
            name: "Cylinder",
            profiles: presets.selection,
            prefix: ScenePath(Self.work.appending(path: "cylinder").path(percentEncoded: false))
        )
        let cylinder = try #require(Self.loadedObject(added))
        #expect(cylinder.name == "Cylinder")
        #expect(cylinder.instances.first?.inspection.fit == .inside)

        let benchy = try #require(await engine.handyModel(file: "3DBenchy.drc"))
        #expect(benchy.value.hasSuffix("handy_models/3DBenchy.drc"))
        #expect(await engine.handyModel(file: "Nothing.stl") == nil)
        // A file beside the handy models is none of them.
        #expect(await engine.handyModel(file: "../profiles/Anker.json") == nil)
    }

    /// OrcaSlicer's 20 mm cube of its tests.
    static var cubeFile: ModelPath {
        ModelPath(repository.appending(path: "upstream/OrcaSlicer/tests/data/20mm_cube.obj").path(percentEncoded: false))
    }

    /// The selected presets, with OrcaSlicer's default printer installed when
    /// nothing is set up yet, as the first test of the suite installs it.
    /// The one object a load brought.
    static func loadedObject(_ outcome: ModelLoadOutcome) -> LoadedObject? {
        guard case .success(let success) = outcome, success.objects.count == 1 else {
            Issue.record("The load did not bring one object: \(outcome)")
            return nil
        }
        return success.objects[0]
    }

    /// A loaded object as the plate hands it to the engine (PlateObject.placed() of the Android version's domain).
    static func placed(_ object: LoadedObject) -> PlacedModel {
        PlacedModel(
            model: .localFile(.init(path: object.source)),
            mesh: object.instances.first?.inspection.mesh ?? ScenePath(""),
            instances: object.instances.map { instance in
                PlacedInstance(
                    placement: instance.inspection.placement,
                    autoDrop: instance.autoDrop,
                    printable: instance.printable,
                    assemble: instance.assemble,
                    offsetToAssembly: instance.offsetToAssembly
                )
            },
            settings: object.settings,
            parts: object.parts,
            layerRanges: object.layerRanges,
            painted: object.painted,
            frame: object.frame,
            volume: object.volume,
            name: object.name,
            layerHeightProfile: object.layerHeightProfile,
            cutId: object.cutId,
            brimPoints: object.brimPoints,
            originTranslation: object.originTranslation
        )
    }
}

private final class LoadProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [(percent: Int, file: String)] = []

    var reports: [(percent: Int, file: String)] {
        lock.withLock { log }
    }

    /// No report repeats the one before it.
    var isEachReportNew: Bool {
        let reports = reports
        return zip(reports, reports.dropFirst()).allSatisfy { $0.percent != $1.percent || $0.file != $1.file }
    }

    func append(_ percent: Int, _ file: String) {
        lock.withLock { log.append((percent, file)) }
    }
}

private final class PlateJobLog: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [PlateJobProgress] = []

    var reports: [PlateJobProgress] {
        lock.withLock { log }
    }

    func append(_ progress: PlateJobProgress) {
        lock.withLock { log.append(progress) }
    }
}
