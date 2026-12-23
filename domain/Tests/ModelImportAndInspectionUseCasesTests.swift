import CoreModel
import Domain
import SlicingAPI
import StorageAPI
import Testing

@Suite struct ModelImportAndInspectionUseCasesTests {
    @Test func importDelegatesOpaqueDocumentReferenceToStoragePort() async {
        let reference = ExternalDocumentReference("content://documents/model-42")
        let expected = ModelImportOutcome.success(
            ModelImportOutcome.Success(model: ImportedModelFile(path: ModelPath("/internal/imports/model.stl"), displayName: "model.stl"))
        )
        let importer = RecordingImporter(expected)

        let actual = await ImportModelUseCase(importer: importer)(reference)

        #expect(actual == expected)
        #expect(importer.reference == reference)
    }

    @Test func blankModelPathIsRejectedBeforeInspection() async throws {
        let inspector = RecordingInspector(Self.validInspection)

        let actual = await InspectModelUseCase(inspector: inspector)(.localFile(ModelSource.LocalFile(path: ModelPath(""))), Self.profiles, Self.mesh, [])

        _ = try #require(actual.failure)
        #expect(inspector.model == nil)
    }

    @Test func aModelTheProfilesTheMeshFileAndThePlateAreDelegatedToTheInspectionPort() async {
        let inspector = RecordingInspector(Self.validInspection)
        let model = ModelSource.localFile(ModelSource.LocalFile(path: ModelPath("/internal/imports/model.stl")))
        let plate = [
            PlacedModel(.localFile(ModelSource.LocalFile(path: ModelPath("/internal/imports/other.stl"))), ScenePath("/scene/objects/other.mesh"), Self.identity),
        ]

        let actual = await InspectModelUseCase(inspector: inspector)(model, Self.profiles, Self.mesh, plate)

        #expect(actual == Self.validInspection)
        #expect(inspector.model == model)
        #expect(inspector.profiles == Self.profiles)
        #expect(inspector.mesh == Self.mesh)
        #expect(inspector.plate == plate)
    }

    @Test func aPlacementIsDelegatedToTheInspectionPort() async {
        let inspector = RecordingInspector(Self.validInspection)
        let placement = Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })

        let actual = await PlaceModelUseCase(inspector: inspector)(Self.placed, Self.profiles, placement, placement, true, .rotate)

        #expect(actual == Self.validInspection)
        #expect(inspector.placement == placement)
        #expect(inspector.mesh == Self.mesh)
    }

    @Test func aJobForThePlateIsDelegatedToTheInspectionPort() async throws {
        let inspector = RecordingInspector(Self.validInspection)
        let plate = [PlacedModel(.localFile(ModelSource.LocalFile(path: ModelPath("/imports/model.stl"))), Self.mesh, Self.identity)]

        let actual = await PlaceModelsUseCase(inspector: inspector)(plate, Self.profiles, .autoOrient(PlateManipulation.AutoOrient()))

        _ = try #require(actual.success)
        #expect(inspector.plate == plate)
    }

    @Test func aJobForAnEmptyPlateOrForAPlacementThatIsNotFiniteIsRejectedBeforeTheEngine() async throws {
        let inspector = RecordingInspector(Self.validInspection)
        let broken = Transform3(columns: (0..<16).map { $0 == 12 ? Double.nan : 0.0 })

        let empty = await PlaceModelsUseCase(inspector: inspector)([], Self.profiles, .autoOrient(PlateManipulation.AutoOrient()))
        let infinite = await PlaceModelsUseCase(inspector: inspector)(
            [PlacedModel(.localFile(ModelSource.LocalFile(path: ModelPath("/imports/model.stl"))), Self.mesh, broken)], Self.profiles,
            .autoOrient(PlateManipulation.AutoOrient())
        )

        _ = try #require(empty.failure)
        _ = try #require(infinite.failure)
        #expect(inspector.plate == nil)
    }

    @Test func aPlacementThatIsNotFiniteIsRejectedBeforeTheEngine() async throws {
        let inspector = RecordingInspector(Self.validInspection)
        let placement = Transform3(columns: (0..<16).map { $0 == 12 ? Double.nan : 0.0 })

        let actual = await PlaceModelUseCase(inspector: inspector)(Self.placed, Self.profiles, placement, placement, true, .move)

        _ = try #require(actual.failure)
        #expect(inspector.placement == nil)
    }

    // The companion object.

    private static let profiles = SlicingProfileSelection(printer: ProfileId("printer"), filament: ProfileId("filament"), process: ProfileId("process"))
    private static let mesh = ScenePath("/scene/objects/model.mesh")
    private static let identity = Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })
    private static let placed = PlacedModel(.localFile(ModelSource.LocalFile(path: ModelPath("/imports/model.stl"))), mesh, identity)
    private static let validInspection = ModelInspectionOutcome.success(
        ModelInspectionOutcome.Success(
            inspection: ModelInspection(
                facetCount: 12,
                dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
                boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
                mesh: mesh,
                placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
                fit: .inside,
                boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
                rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
                unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
            )
        )
    )
}

private final class RecordingImporter: ModelFileImporter, @unchecked Sendable {
    private let outcome: ModelImportOutcome
    var reference: ExternalDocumentReference?

    init(_ outcome: ModelImportOutcome) {
        self.outcome = outcome
    }

    func importModel(
        reference: ExternalDocumentReference
    ) async -> ModelImportOutcome {
        self.reference = reference
        return outcome
    }
}

private final class RecordingInspector: PlateInspector, @unchecked Sendable {
    private let outcome: ModelInspectionOutcome

    init(_ outcome: ModelInspectionOutcome) {
        self.outcome = outcome
    }

    func beginPainting(
        plateObject: PlacedModel,
        kind: PaintKind,
        profiles: SlicingProfileSelection,
        meshPrefix: ScenePath,
        placement: PaintPlacement
    ) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }

    func paint(stroke: PaintStroke, meshPrefix: ScenePath) async -> PaintingOutcome {
        .success(PaintingOutcome.Success(surface: PaintedSurface()))
    }

    func fuzzySkinDisabled(plateObject: PlacedModel, profiles: SlicingProfileSelection) async -> Bool { false }

    func endPainting() async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }

    func undoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }

    func redoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }

    func clearPainting(meshPrefix: ScenePath) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }

    func setGapFill(gapArea: Double?, meshPrefix: ScenePath) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }

    func fillGaps(meshPrefix: ScenePath) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: PaintedSurface())) }
    func describeFlushVolumes(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings
    ) async -> FlushVolumesOutcome { .success(FlushVolumesOutcome.Success(volumes: FlushVolumes())) }

    func updateFlushVolumes(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings,
        change: FlushVolumesChange,
        index: Int
    ) async -> FlushVolumesOutcome { .success(FlushVolumesOutcome.Success(volumes: FlushVolumes())) }

    func describeWipeTower(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings
    ) async -> WipeTowerOutcome { .success(WipeTowerOutcome.Success(tower: WipeTower())) }
    var model: ModelSource?
    var profiles: SlicingProfileSelection?
    var mesh: ScenePath?
    var placement: Transform3?
    var plate: [PlacedModel]?

    func describePlate(profiles: SlicingProfileSelection, directory: ScenePath) async -> PlateDescriptionOutcome {
        .failure(PlateDescriptionOutcome.Failure(message: "not used"))
    }

    func inspect(model: ModelSource, profiles: SlicingProfileSelection, mesh: ScenePath, plate: [PlacedModel]) async -> ModelInspectionOutcome {
        self.model = model
        self.profiles = profiles
        self.mesh = mesh
        self.plate = plate
        return outcome
    }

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
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func stepTriangleCount(source: ModelPath, linearDeflection: Double, angleDeflection: Double) async -> Int64 { 0 }

    func stopStepTriangleCount() async {}

    func releaseStepFile() async {}

    func edit(
        plate: [PlacedModel],
        index: Int,
        edit: ObjectEdit,
        volume: Int?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        cut: ObjectCut?
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func beginCut(plateObject: PlacedModel, instance: Int, profiles: SlicingProfileSelection) async -> CutObjectOutcome {
        .failure(CutObjectOutcome.Failure(message: "not used"))
    }

    func describeCutPlane(
        plane: Transform3,
        connectors: [CutConnector],
        snapSpace: Double,
        snapBulge: Double,
        groove: CutGroove?,
        preview: Bool,
        parts: CutPartSelection?,
        meshPrefix: ScenePath
    ) async -> CutPlaneOutcome { .failure(CutPlaneOutcome.Failure(message: "not used")) }

    func selectCutPart(parts: CutPartSelection, origin: Vector3, direction: Vector3, meshPrefix: ScenePath) async -> CutPartsOutcome {
        .failure(CutPartsOutcome.Failure(message: "not used"))
    }

    func endCut() async {}

    func copy(
        plate: [PlacedModel],
        sources: [PlacedModel],
        count: Int,
        placement: CopyPlacement,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func addPrimitive(
        plate: [PlacedModel],
        shape: String,
        name: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        size: [Double]
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func handyModel(file: String) async -> ModelPath? { nil }

    func prepareCalibration(params: CalibrationParams, profiles: SlicingProfileSelection, prefix: ScenePath) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "not used"))
    }

    func prepareFlowRateCalibration(test: FlowRateCalibration, profiles: SlicingProfileSelection, prefix: ScenePath) async -> ModelLoadOutcome {
        .failure(ModelLoadOutcome.Failure(message: "not used"))
    }

    func describeCalibrationPrinter(profiles: SlicingProfileSelection) async -> CalibrationPrinterOutcome {
        .failure(CalibrationPrinterOutcome.Failure(message: "not used"))
    }

    func saveProject(
        path: ScenePath,
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plates: [ProjectPlate],
        projectInfo: ScenePath?,
        currentPlate: Int,
        sliced: SlicedPlates
    ) async -> ProjectSaveOutcome { saveProject(path, plate, plates) }

    /// What saving a project answers; by default it is saved.
    var saveProject: (ScenePath, [PlacedModel], [ProjectPlate]) -> ProjectSaveOutcome = { _, _, _ in .success }

    func exportMesh(
        plate: [PlacedModel],
        index: Int,
        format: MeshFormat,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> MeshExportOutcome { .failure(MeshExportOutcome.Failure(message: "not used")) }

    func replaceVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions?
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func simplifyVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        config: SimplifyConfig,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> SimplifyOutcome { .failure(SimplifyOutcome.Failure(message: "not used")) }

    func setVolumeType(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func applySimplify(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        config: SimplifyConfig,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func pasteVolumes(
        plate: [PlacedModel],
        index: Int,
        instance: Int,
        source: PlacedModel,
        volumes: [Int],
        sameInputFile: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { .failure(ModelLoadOutcome.Failure(message: "not used")) }

    func place(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        previous: Transform3,
        placement: Transform3,
        autoDrop: Bool,
        manipulation: Manipulation,
        instance: Int
    ) async -> ModelInspectionOutcome {
        self.model = plateObject.model
        self.mesh = plateObject.mesh
        self.placement = placement
        return outcome
    }

    func placeObjects(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        manipulation: PlateManipulation
    ) async -> PlateInspectionOutcome {
        self.plate = plate
        // Kotlin's cast to ModelInspectionOutcome.Success, which fails for another outcome.
        guard case .success(let success) = outcome else { preconditionFailure("The inspection is not a success") }
        return .success(
            PlateInspectionOutcome.Success(
                inspections: plate.map { placed in
                    var inspection = success.inspection
                    inspection.mesh = placed.mesh
                    return [inspection]
                }
            )
        )
    }

    func addPart(
        plateObject: PlacedModel,
        shape: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        mesh: ScenePath,
        size: [Double]
    ) async -> ModelInspectionOutcome { .failure(ModelInspectionOutcome.Failure(message: "not used")) }

    func flatteningPlanes(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3
    ) async -> FlatteningPlanesOutcome { .failure(FlatteningPlanesOutcome.Failure(message: "not used")) }
}

private extension ModelInspectionOutcome {
    /// assertIs<ModelInspectionOutcome.Failure>().
    var failure: ModelInspectionOutcome.Failure? {
        if case .failure(let failure) = self { failure } else { nil }
    }
}

private extension PlateInspectionOutcome {
    /// assertIs<PlateInspectionOutcome.Success>().
    var success: PlateInspectionOutcome.Success? {
        if case .success(let success) = self { success } else { nil }
    }

    /// assertIs<PlateInspectionOutcome.Failure>().
    var failure: PlateInspectionOutcome.Failure? {
        if case .failure(let failure) = self { failure } else { nil }
    }
}

private extension PlacedModel {
    /// The tests name the one copy every object in them has, as the app did before
    /// OrcaSlicer's instances were ported.
    init(_ model: ModelSource, _ mesh: ScenePath, _ placement: Transform3, autoDrop: Bool = true) {
        self.init(model: model, mesh: mesh, instances: [PlacedInstance(placement: placement, autoDrop: autoDrop)])
    }
}
