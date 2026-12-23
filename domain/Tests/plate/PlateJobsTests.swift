// Port of :domain plate/PlateJobsTest.kt of the Android version.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import Synchronization
import Testing

@Suite struct PlateJobsTests {
    private let scope = AppScope(immediate: true)

    @Test func aJobShowsItsProgressUntilItEndsAndACancelledOnePlacesNothing() async throws {
        let cube = Self.cubeAt(175.0, 175.0)
        var initial = Self.state([cube], plates: 1)
        initial.problem = PlateProblem(kind: .noArrangeableObjects)
        let repository = FakeRepository(initial)
        let inspector = JobInspector()
        let place = PlacePlateObjectsUseCase(placeModels: PlaceModelsUseCase(inspector: inspector), repository: repository, applicationScope: scope)

        // ArrangeJob::process() and prepare(): "Arranging", "Arranging...", and the plate's info closed.
        place(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))
        let first = try #require(single(inspector.jobs))
        #expect(repository.state.value.plateJob == PlateJobProgress(job: .arrange))
        #expect(repository.state.value.arrangeOngoing == first)
        #expect(repository.state.value.problem == nil)
        let progress = try #require(inspector.progress)
        progress(PlateJobProgress(job: .arrange, percent: 50, name: "cube"))
        #expect(repository.state.value.plateJob == PlateJobProgress(job: .arrange, percent: 50, name: "cube"))

        // Worker::cancel(): the engine is told, and finalize() places nothing; "Arranging..." stays.
        place.cancel()
        #expect(inspector.cancelled == [first])
        inspector.answer.complete(.cancelled)
        // Kotlin's Unconfined job goes on within complete(); this one once it is resumed.
        await scope.idle()
        let cancelled = repository.state.value
        #expect(cancelled.plateJob == nil)
        #expect(cancelled.arrangeOngoing == first)
        let standing = try #require(single(cancelled.objects))
        let standingCopy = try #require(single(standing.instances))
        #expect(standingCopy.inspection == cube.instances[0].inspection)
        #expect(!cancelled.objects.contains { $0.placing })
        place.cancel()
        #expect(inspector.cancelled == [first])

        // A finished arrangement closes "Arranging..." and tells of the objects without area.
        inspector.answer = Deferred()
        place(.arrangePlate(PlateManipulation.ArrangePlate(settings: ArrangeSettings())))
        let second = try #require(inspector.jobs.last)
        #expect(second > first)
        #expect(repository.state.value.arrangeOngoing == second)
        var moved = cube.instances[0].inspection
        moved.boxCenter = Vector3(x: 100.0, y: 100.0, z: 10.0)
        inspector.answer.complete(.success(PlateInspectionOutcome.Success(inspections: [[moved]], zeroSizeObjects: ["flat"])))
        await scope.idle()
        let arranged = repository.state.value
        #expect(arranged.plateJob == nil)
        #expect(arranged.arrangeOngoing == nil)
        #expect(arranged.zeroSizeObjects == ["flat"])
        let placed = try #require(single(arranged.objects))
        let placedCopy = try #require(single(placed.instances))
        #expect(placedCopy.inspection == moved)
        DismissPlateProblemUseCase(repository: repository).zeroSizeObject(0)
        #expect(repository.state.value.zeroSizeObjects.isEmpty)
    }

    @Test func aBedFillGoesOnAsAnArrangementWhichPushesArranging() async throws {
        let repository = FakeRepository(Self.state([Self.cubeAt(175.0, 175.0)], plates: 1))
        let inspector = JobInspector()
        let place = PlacePlateObjectsUseCase(placeModels: PlaceModelsUseCase(inspector: inspector), repository: repository, applicationScope: scope)

        place(.fillBed(PlateManipulation.FillBed(mesh: ScenePath("/scene/objects/cube.mesh"), instance: nil, settings: ArrangeSettings())))
        #expect(repository.state.value.plateJob == PlateJobProgress(job: .fillBed))
        #expect(repository.state.value.arrangeOngoing == nil)
        let progress = try #require(inspector.progress)
        progress(PlateJobProgress(job: .arrange, percent: 0))
        let job = try #require(single(inspector.jobs))
        #expect(repository.state.value.arrangeOngoing == job)
        // Judging the fit for another printer is no job.
        inspector.answer.complete(.cancelled)
        await scope.idle()
        inspector.answer = Deferred()
        repository.update { $0.enginePlate = EnginePlate(index: 0, count: 2) }
        place.judgeOn(EnginePlate(index: 0, count: 1))
        #expect(repository.state.value.objects.allSatisfy { $0.placing })
        #expect(repository.state.value.plateJob == nil)
    }

    @Test func aCopyThatJoinsAPlatePrintingInSpiralVaseModeTakesItsSettings() throws {
        var spiral = Self.state([Self.cubeAt(420.0 + 175.0, 175.0)], plates: 2)
        spiral.plates = [PartPlate(), PartPlate(settings: ModelSettings(["spiral_mode": "1"]))]
        let mesh = try #require(single(spiral.objects)).mesh
        let stood = try #require(single(Self.cubeAt(175.0, 175.0).instances))

        // Moved over from the first plate: the message, and the settings.
        let moved = spiral.joiningPlate(mesh, 0, stood)
        let movedObject = try #require(single(moved.objects))
        #expect(movedObject.settings.values["wall_loops"] == "1")
        #expect(movedObject.settings.values["sparse_infill_density"] == "0%")
        #expect(moved.plateNotices.map(\.id) == ["spiral_mode"])
        // A new object takes them without a word.
        let added = spiral.joiningPlate(mesh, 0, nil)
        let addedObject = try #require(single(added.objects))
        #expect(addedObject.settings.values["wall_loops"] == "1")
        #expect(added.plateNotices.isEmpty)
        // A copy that still crosses the plate it stood on stays with it.
        let crossing = try #require(single(Self.cubeAt(420.0 - 5.0, 175.0).instances))
        #expect(spiral.joiningPlate(mesh, 0, crossing) == spiral)
        // A plate that prints by the process preset changes nothing.
        var plain = spiral
        plain.plates = [PartPlate(), PartPlate()]
        #expect(plain.joiningPlate(mesh, 0, stood) == plain)
    }

    /// The engine's placing jobs: each waits for [answer], telling [progress] meanwhile.
    private final class JobInspector: UnexpectedInspector, @unchecked Sendable {
        var answer = Deferred<PlateInspectionOutcome>()
        var progress: (@Sendable (PlateJobProgress) -> Void)?
        var jobs: [Int64] = []
        var cancelled: [Int64] = []

        override func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation,
            job: Int64,
            progress: @escaping @Sendable (PlateJobProgress) -> Void
        ) async -> PlateInspectionOutcome {
            jobs.append(job)
            self.progress = progress
            return await answer.value
        }

        override func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation
        ) async -> PlateInspectionOutcome { await answer.value }

        override func cancelPlacement(job: Int64) {
            cancelled.append(job)
        }
    }

    private final class FakeRepository: PlateRepository, @unchecked Sendable {
        let state: StateFlow<PlateState>

        init(_ initial: PlateState) {
            state = StateFlow(initial)
        }

        func update(_ transform: (inout PlateState) -> Void) {
            state.update(transform)
        }
    }

    /// Kotlin's CompletableDeferred: `value` is what complete() gave, waited for until then.
    private final class Deferred<Value: Sendable>: Sendable {
        private struct State {
            var value: Value?
            var waiting: [CheckedContinuation<Value, Never>] = []
        }

        private let state = Mutex(State())

        /// False when it was completed already.
        @discardableResult
        func complete(_ value: Value) -> Bool {
            let waiting = state.withLock { state -> [CheckedContinuation<Value, Never>]? in
                if state.value != nil { return nil }
                state.value = value
                defer { state.waiting = [] }
                return state.waiting
            }
            guard let waiting else { return false }
            for continuation in waiting {
                continuation.resume(returning: value)
            }
            return true
        }

        var value: Value {
            get async {
                await withCheckedContinuation { continuation in
                    let value = state.withLock { state -> Value? in
                        if let value = state.value { return value }
                        state.waiting.append(continuation)
                        return nil
                    }
                    if let value { continuation.resume(returning: value) }
                }
            }
        }
    }

    /// Kotlin's single(): the only element; nil, which `try #require` fails on, for none or several.
    private func single<Element>(_ elements: [Element]) -> Element? { elements.count == 1 ? elements[0] : nil }

    // The companion object.

    private static let area = [Point2(x: 0.0, y: 0.0), Point2(x: 350.0, y: 0.0), Point2(x: 350.0, y: 350.0), Point2(x: 0.0, y: 350.0)]
    private static let profiles = SlicingProfileSelection(printer: ProfileId("printer"), filament: ProfileId("filament"), process: ProfileId("process"))

    /// Every call the test does not expect fails: Kotlin's unexpected(), a Proxy of PlateInspector.
    private class UnexpectedInspector: PlateInspector, @unchecked Sendable {
        func selectPlate(index: Int, count: Int) async { fatalError("Unexpected selectPlate") }

        func describePlate(
            profiles: SlicingProfileSelection,
            directory: ScenePath
        ) async -> PlateDescriptionOutcome { fatalError("Unexpected describePlate") }

        func overhangNormalZ(profiles: SlicingProfileSelection) async -> Float? { fatalError("Unexpected overhangNormalZ") }

        func validatePlate(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> PlateValidation? { fatalError("Unexpected validatePlate") }

        func inspect(
            model: ModelSource,
            profiles: SlicingProfileSelection,
            mesh: ScenePath,
            plate: [PlacedModel]
        ) async -> ModelInspectionOutcome { fatalError("Unexpected inspect") }

        func load(
            sources: [ModelPath],
            profiles: SlicingProfileSelection,
            plate: [PlacedModel],
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            load: ModelLoad,
            chosen: Bool,
            stepMeshes: LinkedHashMap<Int, StepMeshOptions>,
            askMulti: Bool,
            textures: LinkedHashMap<Int, TextureImportChoice>,
            progress: @escaping @Sendable (_ percent: Int, _ file: String) -> Void
        ) async -> ModelLoadOutcome { fatalError("Unexpected load") }

        func cancelLoad() { fatalError("Unexpected cancelLoad") }

        func loadGcode(
            gcode: OutputPath,
            toolpaths: ScenePath,
            sliceInfo: ScenePath?,
            plateIndex: Int,
            plateCount: Int,
            applyBedType: Bool
        ) async -> GcodeLoadOutcome { fatalError("Unexpected loadGcode") }

        func saveProject(
            path: ScenePath,
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plates: [ProjectPlate],
            projectInfo: ScenePath?,
            currentPlate: Int,
            sliced: SlicedPlates
        ) async -> ProjectSaveOutcome { fatalError("Unexpected saveProject") }

        func exportMesh(
            plate: [PlacedModel],
            index: Int,
            format: MeshFormat,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> MeshExportOutcome { fatalError("Unexpected exportMesh") }

        func exportMeshes(
            plate: [PlacedModel],
            copies: [SelectedCopy],
            multi: Bool,
            format: MeshFormat,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> MeshExportOutcome { fatalError("Unexpected exportMeshes") }

        func simplifyVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            config: SimplifyConfig,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> SimplifyOutcome { fatalError("Unexpected simplifyVolume") }

        func setVolumeType(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected setVolumeType") }

        func applySimplify(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            config: SimplifyConfig,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected applySimplify") }

        func replaceVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            source: ModelPath,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            stepMesh: StepMeshOptions?
        ) async -> ModelLoadOutcome { fatalError("Unexpected replaceVolume") }

        func placeVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            matrix: Transform3,
            manipulation: VolumeManipulation,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            inAssembly: Bool
        ) async -> ModelLoadOutcome { fatalError("Unexpected placeVolume") }

        func meshBoolean(
            plate: [PlacedModel],
            index: Int,
            source: Int,
            tool: Int,
            operation: MeshBooleanOperation,
            deleteInput: Bool,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected meshBoolean") }

        func moveVolume(
            plate: [PlacedModel],
            index: Int,
            from: Int,
            to: Int,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected moveVolume") }

        func reloadVolumes(
            plate: [PlacedModel],
            index: Int,
            volumes: [Int],
            source: ModelPath,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected reloadVolumes") }

        func loadVolume(
            plate: [PlacedModel],
            index: Int,
            source: ModelPath,
            name: String,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            stepMesh: StepMeshOptions?
        ) async -> ModelLoadOutcome { fatalError("Unexpected loadVolume") }

        func stepTriangleCount(
            source: ModelPath,
            linearDeflection: Double,
            angleDeflection: Double
        ) async -> Int64 { fatalError("Unexpected stepTriangleCount") }

        func stopStepTriangleCount() async { fatalError("Unexpected stopStepTriangleCount") }

        func releaseStepFile() async { fatalError("Unexpected releaseStepFile") }

        func texturePainting(
            source: ModelPath,
            request: TexturePaintingRequest,
            prefix: ScenePath,
            progress: @escaping @Sendable (_ percent: Int) -> Void
        ) async -> TexturePaintingOutcome { fatalError("Unexpected texturePainting") }

        func cancelTexturePainting() { fatalError("Unexpected cancelTexturePainting") }

        func releaseTextures() async { fatalError("Unexpected releaseTextures") }

        func addPrimitive(
            plate: [PlacedModel],
            shape: String,
            name: String,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            size: [Double]
        ) async -> ModelLoadOutcome { fatalError("Unexpected addPrimitive") }

        func handyModel(file: String) async -> ModelPath? { fatalError("Unexpected handyModel") }

        func prepareCalibration(
            params: CalibrationParams,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected prepareCalibration") }

        func describeCalibrationPrinter(
            profiles: SlicingProfileSelection
        ) async -> CalibrationPrinterOutcome { fatalError("Unexpected describeCalibrationPrinter") }

        func prepareFlowRateCalibration(
            test: FlowRateCalibration,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected prepareFlowRateCalibration") }

        func pasteVolumes(
            plate: [PlacedModel],
            index: Int,
            instance: Int,
            source: PlacedModel,
            volumes: [Int],
            sameInputFile: Bool,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected pasteVolumes") }

        func copy(
            plate: [PlacedModel],
            sources: [PlacedModel],
            count: Int,
            placement: CopyPlacement,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("Unexpected copy") }

        func edit(
            plate: [PlacedModel],
            index: Int,
            edit: ObjectEdit,
            volume: Int?,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            cut: ObjectCut?
        ) async -> ModelLoadOutcome { fatalError("Unexpected edit") }

        func editObjects(
            plate: [PlacedModel],
            indexes: [Int],
            edit: ObjectEdit,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            volumes: [Int]
        ) async -> ModelLoadOutcome { fatalError("Unexpected editObjects") }

        func beginCut(
            plateObject: PlacedModel,
            instance: Int,
            profiles: SlicingProfileSelection
        ) async -> CutObjectOutcome { fatalError("Unexpected beginCut") }

        func describeCutPlane(
            plane: Transform3,
            connectors: [CutConnector],
            snapSpace: Double,
            snapBulge: Double,
            groove: CutGroove?,
            preview: Bool,
            parts: CutPartSelection?,
            meshPrefix: ScenePath
        ) async -> CutPlaneOutcome { fatalError("Unexpected describeCutPlane") }

        func selectCutPart(
            parts: CutPartSelection,
            origin: Vector3,
            direction: Vector3,
            meshPrefix: ScenePath
        ) async -> CutPartsOutcome { fatalError("Unexpected selectCutPart") }

        func endCut() async { fatalError("Unexpected endCut") }

        func place(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            previous: Transform3,
            placement: Transform3,
            autoDrop: Bool,
            manipulation: Manipulation,
            instance: Int
        ) async -> ModelInspectionOutcome { fatalError("Unexpected place") }

        func describeWipeTower(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> WipeTowerOutcome { fatalError("Unexpected describeWipeTower") }

        func describeFlushVolumes(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> FlushVolumesOutcome { fatalError("Unexpected describeFlushVolumes") }

        func updateFlushVolumes(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings,
            change: FlushVolumesChange,
            index: Int
        ) async -> FlushVolumesOutcome { fatalError("Unexpected updateFlushVolumes") }

        func beginPainting(
            plateObject: PlacedModel,
            kind: PaintKind,
            profiles: SlicingProfileSelection,
            meshPrefix: ScenePath,
            placement: PaintPlacement
        ) async -> PaintingOutcome { fatalError("Unexpected beginPainting") }

        func paintedColors(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            meshPrefix: ScenePath
        ) async -> PaintingOutcome { fatalError("Unexpected paintedColors") }

        func renumberPaintedFilaments(
            plateObject: PlacedModel,
            filamentCount: Int,
            deletedFilament: Int,
            replaceFilament: Int,
            profiles: SlicingProfileSelection,
            outputPrefix: ScenePath
        ) async -> PaintingOutcome { fatalError("Unexpected renumberPaintedFilaments") }

        func paint(stroke: PaintStroke, meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected paint") }

        func fuzzySkinDisabled(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection
        ) async -> Bool { fatalError("Unexpected fuzzySkinDisabled") }

        func assemblySection(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            normal: Vector3,
            offset: Double,
            explosionRatio: Double,
            meshPath: ScenePath
        ) async -> ScenePath? { fatalError("Unexpected assemblySection") }

        func paintingSection(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3,
            plane: ClippingPlane,
            meshPath: ScenePath
        ) async -> ScenePath? { fatalError("Unexpected paintingSection") }

        func undoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected undoPainting") }

        func redoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected redoPainting") }

        func clearPainting(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected clearPainting") }

        func remapPainting(remap: [Int], meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected remapPainting") }

        func setGapFill(gapArea: Double?, meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected setGapFill") }

        func fillGaps(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("Unexpected fillGaps") }

        func endPainting() async -> PaintingOutcome { fatalError("Unexpected endPainting") }

        func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation
        ) async -> PlateInspectionOutcome { fatalError("Unexpected placeObjects") }

        func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation,
            job: Int64,
            progress: @escaping @Sendable (PlateJobProgress) -> Void
        ) async -> PlateInspectionOutcome { fatalError("Unexpected placeObjects") }

        func cancelPlacement(job: Int64) { fatalError("Unexpected cancelPlacement") }

        func addPart(
            plateObject: PlacedModel,
            shape: String,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            mesh: ScenePath,
            size: [Double]
        ) async -> ModelInspectionOutcome { fatalError("Unexpected addPart") }

        func flatteningPlanes(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3
        ) async -> FlatteningPlanesOutcome { fatalError("Unexpected flatteningPlanes") }

        func describeVolume(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3,
            volume: Int
        ) async -> VolumeDescriptionOutcome { fatalError("Unexpected describeVolume") }
    }

    private static func state(_ objects: [PlateObject], plates: Int) -> PlateState {
        PlateState(
            presets: Presets(
                selection: profiles,
                setupRequired: false,
                printers: [],
                filaments: [],
                processes: [],
                nozzleDiameters: ["0.4"],
                nozzleDiameter: "0.4"
            ),
            plate: PlateDescription(
                geometry: PlateGeometry(
                    printableArea: area,
                    printableHeight: 350.0,
                    plateTriangles: [],
                    excludeTriangles: [],
                    thinGridLines: [],
                    boldGridLines: [],
                    bedModel: nil,
                    bedTexture: nil
                ),
                filamentColor: ColorRgba(red: 1, green: 1, blue: 1)
            ),
            objects: objects,
            plates: Array(repeating: PartPlate(), count: plates),
            enginePlate: EnginePlate(index: 0, count: plates)
        )
    }

    private static func cubeAt(_ x: Double, _ y: Double) -> PlateObject {
        var placement = (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }
        placement[12] = x
        placement[13] = y
        return .calibrationCube(
            PlateObject.CalibrationCube(
                instances: [
                    PlateInstance(
                        inspection: ModelInspection(
                            facetCount: 12,
                            dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
                            boxCenter: Vector3(x: x, y: y, z: 10.0),
                            mesh: ScenePath("/scene/objects/cube.mesh"),
                            placement: Transform3(columns: placement),
                            fit: .inside,
                            boundingSphere: BoundingSphere(center: Vector3(x: x, y: y, z: 10.0), radius: 17.32),
                            rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
                            unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
                        )
                    ),
                ]
            )
        )
    }
}
