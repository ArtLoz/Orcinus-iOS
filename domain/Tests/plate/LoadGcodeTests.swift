// Port of :domain plate/LoadGcodeTest.kt of the Android version.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import StorageAPI
import Testing

@Suite struct LoadGcodeTests {
    @Test func aGCodeFileOpensOnItsOwnInThePreviewNamedAfterItWithItsGCodeAsThePlatesResult() async throws {
        let loads = Recorded<GcodeLoad>()
        let repository = Repository(PlateState())
        let started = Recorded<PreviewOnly>()
        let useCase = self.useCase(repository, loads, newProject: { previewOnly in
            started.values.append(previewOnly)
            repository.update { $0.previewOnly = previewOnly }
            return true
        })

        await useCase.load(Self.benchy)

        #expect(started.values == [PreviewOnly(kind: .gcode, fileName: "benchy.gcode", document: Self.benchy)])
        // load_gcode(): the file on the first of one plate, its plate type the project's.
        #expect(loads.values == [GcodeLoad(gcode: OutputPath("/gcode/benchy.gcode"), plateIndex: 0, plateCount: 1, applyBedType: true)])
        let state = repository.state.value
        let result = try #require(state.result)
        #expect(result.gcode == OutputPath("/gcode/benchy.gcode"))
        #expect(result.toolpaths == ScenePath("/toolpaths/0"))
        #expect(result.sliceInfo == ScenePath("/toolpaths/0.slice.json"))
        #expect(result.outputName == "benchy.gcode")
        #expect(result.settingsIds == Self.settings)
        #expect(state.project.name == "benchy")
        #expect(state.importing == false)
        #expect(state.plateNotices.isEmpty)
    }

    @Test func aFileWithoutValidGCodeShowsTheDesktopsMessageAndLeavesThePlateWithoutGCode() async throws {
        let repository = Repository(PlateState())
        let useCase = self.useCase(repository, Recorded(), valid: false)

        await useCase.load(Self.benchy)

        let state = repository.state.value
        #expect(state.result == nil)
        #expect(state.project.name == nil)
        let notice = try #require(single(state.plateNotices))
        #expect(notice.id == "gcode_invalid")
        #expect(notice.text.last?.msgid == "The selected file:\n%1%\ndoes not contain valid G-code.")
    }

    @Test func theGCodeFileThePreviewShowsOpensNoSecondTimeAndAFileThatIsNoGcodeFileNotAtAll() async {
        let loads = Recorded<GcodeLoad>()
        let shown = PlateState(previewOnly: PreviewOnly(kind: .gcode, fileName: "benchy.gcode", document: Self.benchy))
        let useCase = self.useCase(Repository(shown), loads, newProject: { _ in fatalError("no new project") })

        await useCase.load(Self.benchy)
        await useCase.load(ExternalDocumentReference("content://other.g"), ImportedModelFile(path: ModelPath("/imports/other.g"), displayName: "other.g"))

        #expect(loads.values.isEmpty)
    }

    @Test func anExportedFilesPlatesTakeTheirGCodeEachReadWhereItsPlateStands() async throws {
        let loads = Recorded<GcodeLoad>()
        let repository = Repository(PlateState(importing: true, plates: [PartPlate(), PartPlate(), PartPlate()], currentPlate: 1))
        let useCase = self.useCase(repository, loads)

        await useCase.loadExportedPlates([nil, OutputPath("/scene/p-plate-2.gcode"), OutputPath("/scene/p-plate-3.gcode")], "part.gcode.3mf")

        #expect(
            loads.values == [
                GcodeLoad(gcode: OutputPath("/scene/p-plate-2.gcode"), plateIndex: 1, plateCount: 3, applyBedType: false),
                GcodeLoad(gcode: OutputPath("/scene/p-plate-3.gcode"), plateIndex: 2, plateCount: 3, applyBedType: false),
            ]
        )
        let plates = repository.state.value.partPlates()
        try #require(plates.count >= 3)
        #expect(plates[0].result == nil)
        #expect(plates[1].result?.gcode == OutputPath("/scene/p-plate-2.gcode"))
        #expect(plates[1].result?.outputName == "part_plate_2.gcode")
        #expect(plates[2].result?.outputName == "part_plate_3.gcode")
        #expect(repository.state.value.importing == false)
    }

    private struct GcodeLoad: Equatable {
        let gcode: OutputPath
        let plateIndex: Int
        let plateCount: Int
        let applyBedType: Bool
    }

    /// Kotlin's MutableList, which the test and its fakes share.
    private final class Recorded<Element>: @unchecked Sendable {
        var values: [Element] = []
    }

    private final class Repository: PlateRepository, @unchecked Sendable {
        let state: StateFlow<PlateState>

        init(_ initial: PlateState) {
            state = StateFlow(initial)
        }

        func update(_ transform: (inout PlateState) -> Void) {
            state.update(transform)
        }
    }

    private func useCase(
        _ repository: any PlateRepository,
        _ loads: Recorded<GcodeLoad>,
        valid: Bool = true,
        newProject: @escaping @Sendable (PreviewOnly) async -> Bool = { _ in true }
    ) -> LoadGcodeUseCase {
        LoadGcodeUseCase(
            importModel: ImportModelUseCase(importer: Importer()),
            inspector: GcodeInspector(loads, valid),
            presetManager: UnusedPresetManager(),
            platePresets: { _, _ in fatalError("the plate type stays") },
            outputs: { name in OutputPath("/gcode/\(name).gcode") },
            sceneFiles: SceneFilesFake(),
            repository: repository,
            applicationScope: AppScope(immediate: true),
            newProject: newProject,
            keepFile: { _, _ in true }
        )
    }

    private final class Importer: ModelFileImporter, @unchecked Sendable {
        func importModel(reference: ExternalDocumentReference) async -> ModelImportOutcome {
            .success(ModelImportOutcome.Success(model: ImportedModelFile(path: ModelPath("/imports/benchy.gcode"), displayName: "benchy.gcode")))
        }
    }

    /// The engine's load_gcode(), which answers at once; nothing else is asked of it.
    private final class GcodeInspector: UnusedInspector, @unchecked Sendable {
        private let loads: Recorded<GcodeLoad>
        private let valid: Bool

        init(_ loads: Recorded<GcodeLoad>, _ valid: Bool) {
            self.loads = loads
            self.valid = valid
        }

        override func loadGcode(
            gcode: OutputPath,
            toolpaths: ScenePath,
            sliceInfo: ScenePath?,
            plateIndex: Int,
            plateCount: Int,
            applyBedType: Bool
        ) async -> GcodeLoadOutcome {
            loads.values.append(GcodeLoad(gcode: gcode, plateIndex: plateIndex, plateCount: plateCount, applyBedType: applyBedType))
            return .success(
                GcodeLoadOutcome.Success(
                    statistics: SliceStatistics(layerCount: valid ? 100 : 0, estimatedPrintTimeSeconds: 600, filamentMillimeters: 1500.0),
                    toolpaths: valid ? toolpaths : nil,
                    sliceInfo: valid ? sliceInfo : nil,
                    settingsIds: LoadGcodeTests.settings,
                    valid: valid
                )
            )
        }
    }

    private final class SceneFilesFake: SceneFiles, @unchecked Sendable {
        private var toolpaths = 0

        func plateDirectory() -> ScenePath { ScenePath("/plate") }
        func newObjectMesh() -> ScenePath { ScenePath("/objects/mesh") }
        func newPaintedMeshes() -> ScenePath { ScenePath("/objects/painted") }
        func newCutMeshes() -> ScenePath { ScenePath("/objects/cut") }
        func newImportPrefix() -> ScenePath { ScenePath("/objects/import") }
        func deleteImport(prefix: ScenePath) {}
        func deleteObjectMesh(mesh: ScenePath) {}
        func deleteAllObjectMeshes() {}
        func newToolpaths() -> ScenePath {
            defer { toolpaths += 1 }
            return ScenePath("/toolpaths/\(toolpaths)")
        }
        func wipeTowerMeshOf(toolpaths: ScenePath) -> ScenePath { ScenePath(toolpaths.value + ".tower.mesh") }
        func sliceInfoOf(toolpaths: ScenePath) -> ScenePath { ScenePath(toolpaths.value + ".slice.json") }
        func thumbnailOf(toolpaths: ScenePath, size: ThumbnailSize) -> ScenePath { ScenePath(toolpaths.value + ".rgba") }
        func deleteToolpathsExcept(keep: some Collection<ScenePath>) {}
        func svgPreview() -> ScenePath { ScenePath("/svg/preview.png") }
        func newSavedSvg(name: String) -> ScenePath { ScenePath("/svg/\(name)") }
    }

    /// Kotlin's single(): the only element; nil, which `try #require` fails on, for none or several.
    private func single<Element>(_ elements: [Element]) -> Element? { elements.count == 1 ? elements[0] : nil }

    // The companion object.

    /// An engine none of whose requests the use case is to make: Kotlin's
    /// unused(PlateInspector::class.java), a Proxy whose every call fails.
    private class UnusedInspector: PlateInspector, @unchecked Sendable {
        func selectPlate(index: Int, count: Int) async { fatalError("unexpected selectPlate") }

        func describePlate(
            profiles: SlicingProfileSelection,
            directory: ScenePath
        ) async -> PlateDescriptionOutcome { fatalError("unexpected describePlate") }

        func overhangNormalZ(profiles: SlicingProfileSelection) async -> Float? { fatalError("unexpected overhangNormalZ") }

        func validatePlate(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> PlateValidation? { fatalError("unexpected validatePlate") }

        func inspect(
            model: ModelSource,
            profiles: SlicingProfileSelection,
            mesh: ScenePath,
            plate: [PlacedModel]
        ) async -> ModelInspectionOutcome { fatalError("unexpected inspect") }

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
        ) async -> ModelLoadOutcome { fatalError("unexpected load") }

        func cancelLoad() { fatalError("unexpected cancelLoad") }

        func loadGcode(
            gcode: OutputPath,
            toolpaths: ScenePath,
            sliceInfo: ScenePath?,
            plateIndex: Int,
            plateCount: Int,
            applyBedType: Bool
        ) async -> GcodeLoadOutcome { fatalError("unexpected loadGcode") }

        func saveProject(
            path: ScenePath,
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plates: [ProjectPlate],
            projectInfo: ScenePath?,
            currentPlate: Int,
            sliced: SlicedPlates
        ) async -> ProjectSaveOutcome { fatalError("unexpected saveProject") }

        func exportMesh(
            plate: [PlacedModel],
            index: Int,
            format: MeshFormat,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> MeshExportOutcome { fatalError("unexpected exportMesh") }

        func exportMeshes(
            plate: [PlacedModel],
            copies: [SelectedCopy],
            multi: Bool,
            format: MeshFormat,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> MeshExportOutcome { fatalError("unexpected exportMeshes") }

        func simplifyVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            config: SimplifyConfig,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> SimplifyOutcome { fatalError("unexpected simplifyVolume") }

        func setVolumeType(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected setVolumeType") }

        func applySimplify(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            config: SimplifyConfig,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected applySimplify") }

        func replaceVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            source: ModelPath,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            stepMesh: StepMeshOptions?
        ) async -> ModelLoadOutcome { fatalError("unexpected replaceVolume") }

        func placeVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            matrix: Transform3,
            manipulation: VolumeManipulation,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            inAssembly: Bool
        ) async -> ModelLoadOutcome { fatalError("unexpected placeVolume") }

        func meshBoolean(
            plate: [PlacedModel],
            index: Int,
            source: Int,
            tool: Int,
            operation: MeshBooleanOperation,
            deleteInput: Bool,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected meshBoolean") }

        func moveVolume(
            plate: [PlacedModel],
            index: Int,
            from: Int,
            to: Int,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected moveVolume") }

        func reloadVolumes(
            plate: [PlacedModel],
            index: Int,
            volumes: [Int],
            source: ModelPath,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected reloadVolumes") }

        func loadVolume(
            plate: [PlacedModel],
            index: Int,
            source: ModelPath,
            name: String,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            stepMesh: StepMeshOptions?
        ) async -> ModelLoadOutcome { fatalError("unexpected loadVolume") }

        func stepTriangleCount(
            source: ModelPath,
            linearDeflection: Double,
            angleDeflection: Double
        ) async -> Int64 { fatalError("unexpected stepTriangleCount") }

        func stopStepTriangleCount() async { fatalError("unexpected stopStepTriangleCount") }

        func releaseStepFile() async { fatalError("unexpected releaseStepFile") }

        func texturePainting(
            source: ModelPath,
            request: TexturePaintingRequest,
            prefix: ScenePath,
            progress: @escaping @Sendable (_ percent: Int) -> Void
        ) async -> TexturePaintingOutcome { fatalError("unexpected texturePainting") }

        func cancelTexturePainting() { fatalError("unexpected cancelTexturePainting") }

        func releaseTextures() async { fatalError("unexpected releaseTextures") }

        func addPrimitive(
            plate: [PlacedModel],
            shape: String,
            name: String,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            size: [Double]
        ) async -> ModelLoadOutcome { fatalError("unexpected addPrimitive") }

        func handyModel(file: String) async -> ModelPath? { fatalError("unexpected handyModel") }

        func prepareCalibration(
            params: CalibrationParams,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected prepareCalibration") }

        func describeCalibrationPrinter(
            profiles: SlicingProfileSelection
        ) async -> CalibrationPrinterOutcome { fatalError("unexpected describeCalibrationPrinter") }

        func prepareFlowRateCalibration(
            test: FlowRateCalibration,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected prepareFlowRateCalibration") }

        func pasteVolumes(
            plate: [PlacedModel],
            index: Int,
            instance: Int,
            source: PlacedModel,
            volumes: [Int],
            sameInputFile: Bool,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected pasteVolumes") }

        func copy(
            plate: [PlacedModel],
            sources: [PlacedModel],
            count: Int,
            placement: CopyPlacement,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome { fatalError("unexpected copy") }

        func edit(
            plate: [PlacedModel],
            index: Int,
            edit: ObjectEdit,
            volume: Int?,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            cut: ObjectCut?
        ) async -> ModelLoadOutcome { fatalError("unexpected edit") }

        func editObjects(
            plate: [PlacedModel],
            indexes: [Int],
            edit: ObjectEdit,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            volumes: [Int]
        ) async -> ModelLoadOutcome { fatalError("unexpected editObjects") }

        func beginCut(
            plateObject: PlacedModel,
            instance: Int,
            profiles: SlicingProfileSelection
        ) async -> CutObjectOutcome { fatalError("unexpected beginCut") }

        func describeCutPlane(
            plane: Transform3,
            connectors: [CutConnector],
            snapSpace: Double,
            snapBulge: Double,
            groove: CutGroove?,
            preview: Bool,
            parts: CutPartSelection?,
            meshPrefix: ScenePath
        ) async -> CutPlaneOutcome { fatalError("unexpected describeCutPlane") }

        func selectCutPart(
            parts: CutPartSelection,
            origin: Vector3,
            direction: Vector3,
            meshPrefix: ScenePath
        ) async -> CutPartsOutcome { fatalError("unexpected selectCutPart") }

        func endCut() async { fatalError("unexpected endCut") }

        func place(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            previous: Transform3,
            placement: Transform3,
            autoDrop: Bool,
            manipulation: Manipulation,
            instance: Int
        ) async -> ModelInspectionOutcome { fatalError("unexpected place") }

        func describeWipeTower(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> WipeTowerOutcome { fatalError("unexpected describeWipeTower") }

        func describeFlushVolumes(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> FlushVolumesOutcome { fatalError("unexpected describeFlushVolumes") }

        func updateFlushVolumes(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings,
            change: FlushVolumesChange,
            index: Int
        ) async -> FlushVolumesOutcome { fatalError("unexpected updateFlushVolumes") }

        func beginPainting(
            plateObject: PlacedModel,
            kind: PaintKind,
            profiles: SlicingProfileSelection,
            meshPrefix: ScenePath,
            placement: PaintPlacement
        ) async -> PaintingOutcome { fatalError("unexpected beginPainting") }

        func paintedColors(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            meshPrefix: ScenePath
        ) async -> PaintingOutcome { fatalError("unexpected paintedColors") }

        func renumberPaintedFilaments(
            plateObject: PlacedModel,
            filamentCount: Int,
            deletedFilament: Int,
            replaceFilament: Int,
            profiles: SlicingProfileSelection,
            outputPrefix: ScenePath
        ) async -> PaintingOutcome { fatalError("unexpected renumberPaintedFilaments") }

        func paint(stroke: PaintStroke, meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected paint") }

        func fuzzySkinDisabled(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection
        ) async -> Bool { fatalError("unexpected fuzzySkinDisabled") }

        func assemblySection(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            normal: Vector3,
            offset: Double,
            explosionRatio: Double,
            meshPath: ScenePath
        ) async -> ScenePath? { fatalError("unexpected assemblySection") }

        func paintingSection(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3,
            plane: ClippingPlane,
            meshPath: ScenePath
        ) async -> ScenePath? { fatalError("unexpected paintingSection") }

        func undoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected undoPainting") }

        func redoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected redoPainting") }

        func clearPainting(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected clearPainting") }

        func remapPainting(remap: [Int], meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected remapPainting") }

        func setGapFill(gapArea: Double?, meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected setGapFill") }

        func fillGaps(meshPrefix: ScenePath) async -> PaintingOutcome { fatalError("unexpected fillGaps") }

        func endPainting() async -> PaintingOutcome { fatalError("unexpected endPainting") }

        func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation
        ) async -> PlateInspectionOutcome { fatalError("unexpected placeObjects") }

        func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation,
            job: Int64,
            progress: @escaping @Sendable (PlateJobProgress) -> Void
        ) async -> PlateInspectionOutcome { fatalError("unexpected placeObjects") }

        func cancelPlacement(job: Int64) { fatalError("unexpected cancelPlacement") }

        func addPart(
            plateObject: PlacedModel,
            shape: String,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            mesh: ScenePath,
            size: [Double]
        ) async -> ModelInspectionOutcome { fatalError("unexpected addPart") }

        func flatteningPlanes(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3
        ) async -> FlatteningPlanesOutcome { fatalError("unexpected flatteningPlanes") }

        func describeVolume(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3,
            volume: Int
        ) async -> VolumeDescriptionOutcome { fatalError("unexpected describeVolume") }
    }

    /// unused(PresetManager::class.java).
    private final class UnusedPresetManager: PresetManager, @unchecked Sendable {
        func presets() async -> PresetsOutcome { fatalError("unexpected presets") }

        func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome { fatalError("unexpected selectPreset") }

        func dirtyPresets() async -> DirtyPresetsOutcome { fatalError("unexpected dirtyPresets") }

        func discardPresetChanges() async -> PresetsOutcome { fatalError("unexpected discardPresetChanges") }

        func selectBedType(value: String) async -> PresetsOutcome { fatalError("unexpected selectBedType") }

        func selectNozzleVolumeType(extruder: Int, volumeType: Int) async -> PresetsOutcome { fatalError("unexpected selectNozzleVolumeType") }

        func setExtruderAmsCount(extruder: Int, ams4: Int, ams1: Int) async -> PresetsOutcome { fatalError("unexpected setExtruderAmsCount") }

        func resetProjectPresets(kept: LinkedHashMap<PresetKind, [String]>?) async -> PresetsOutcome { fatalError("unexpected resetProjectPresets") }

        func updateSavedPresets() async { fatalError("unexpected updateSavedPresets") }

        func transferPresetOptions(
            kind: PresetKind,
            from: String,
            to: String,
            options: [String]
        ) async -> PresetsOutcome { fatalError("unexpected transferPresetOptions") }

        func createFilamentOptions(
            type: String,
            baseFilament: String
        ) async -> CreateFilamentOptionsOutcome { fatalError("unexpected createFilamentOptions") }

        func createFilament(
            request: CreateFilamentRequest,
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetCreationOutcome { fatalError("unexpected createFilament") }

        func createPrinterOptions(
            request: CreatePrinterRequest
        ) async -> CreatePrinterOptionsOutcome { fatalError("unexpected createPrinterOptions") }

        func checkPrinterPage(
            request: CreatePrinterRequest,
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetCreationOutcome { fatalError("unexpected checkPrinterPage") }

        func createPrinter(
            request: CreatePrinterRequest,
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetCreationOutcome { fatalError("unexpected createPrinter") }

        func customFilaments() async -> CustomFilamentsOutcome { fatalError("unexpected customFilaments") }

        func filamentPresets(filamentId: String) async -> FilamentPresetsOutcome { fatalError("unexpected filamentPresets") }

        func deleteFilamentPreset(
            preset: String,
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetCreationOutcome { fatalError("unexpected deleteFilamentPreset") }

        func deleteFilament(
            filamentId: String,
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetCreationOutcome { fatalError("unexpected deleteFilament") }

        func filamentPresetSources(filamentId: String) async -> FilamentPresetsOutcome { fatalError("unexpected filamentPresetSources") }

        func addFilamentPreset(
            filamentId: String,
            printer: String,
            preset: String,
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetCreationOutcome { fatalError("unexpected addFilamentPreset") }

        func addFilament(color: String?, preset: String?) async -> PresetsOutcome { fatalError("unexpected addFilament") }

        func removeFilament(index: Int) async -> PresetsOutcome { fatalError("unexpected removeFilament") }

        func selectFilament(
            index: Int,
            name: ProfileId,
            action: PresetChangeAction
        ) async -> PresetsOutcome { fatalError("unexpected selectFilament") }

        func setFilamentColor(index: Int, colors: [String], gradient: Bool) async -> PresetsOutcome { fatalError("unexpected setFilamentColor") }

        func addMixedFilament(mix: MixedFilament) async -> PresetsOutcome { fatalError("unexpected addMixedFilament") }

        func editMixedFilament(slot: Int, mix: MixedFilament) async -> PresetsOutcome { fatalError("unexpected editMixedFilament") }

        func previewMixedFilament(mix: MixedFilament) async -> MixedFilamentPreview? { fatalError("unexpected previewMixedFilament") }

        func decomposeColor(slot: Int, target: String, preferredType: String) async -> ColorDecomposition? { fatalError("unexpected decomposeColor") }

        func filamentColorCodes(index: Int) async -> FilamentColorCodesOutcome { fatalError("unexpected filamentColorCodes") }

        func standardRecipes(colors: [String], mode: ColorDecomposeMode) async -> [StandardRecipe?]? { fatalError("unexpected standardRecipes") }

        func finishFilamentEdit() async { fatalError("unexpected finishFilamentEdit") }

        func takeConfigCorrupted() async -> Bool { fatalError("unexpected takeConfigCorrupted") }

        func setupPrinters() async -> SetupPrintersOutcome { fatalError("unexpected setupPrinters") }

        func setupFilaments(models: [String]) async -> SetupFilamentsOutcome { fatalError("unexpected setupFilaments") }

        func applySetup(models: [String], filaments: [String], keepChanges: Bool, unticked: LinkedHashMap<PresetKind, [String]>) async -> PresetsOutcome { fatalError("unexpected applySetup") }

        func setupChangesInstallation(models: [String], filaments: [String]) async -> Bool { fatalError("unexpected setupChangesInstallation") }

        func applyDefaultSetup() async -> PresetsOutcome { fatalError("unexpected applyDefaultSetup") }
    }

    private static let benchy = ExternalDocumentReference("content://benchy.gcode")
    private static let settings = GcodeSettingsIds(
        printer: "Creality K2 Plus 0.4 nozzle",
        print: "0.20mm Standard @Creality K2 Plus 0.4 nozzle",
        filaments: ["Generic PLA @K2 Plus-all"]
    )
}
