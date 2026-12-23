// Port of the fakes, objects and constants of :domain PlateUseCasesTest.kt of
// the Android version, with the file's private extensions. Kotlin nests them in
// the test class; here they are nested in the suite, internal rather than
// private, so the suite's other files see them and no other suite meets them.

import CoreConcurrency
import CoreModel
@testable import Domain
import Foundation
import SlicingAPI
import StorageAPI
import Synchronization
import Testing

extension PlateUseCasesTests {
    /// An app configuration with AppConfig::set_defaults()'s values the app reads, and [values] over them.
    final class FakeAppConfig: AppConfigStore, @unchecked Sendable {
        let values: LinkedHashMap<String, String>

        init(_ values: LinkedHashMap<String, String>) {
            self.values = ([AppConfigKeys.projectLoadBehaviour: AppConfigKeys.askWhenRelevant] as LinkedHashMap).merging(values)
        }

        func appConfigValues(keys: [String], section: String) async -> AppConfigOutcome {
            .success(AppConfigOutcome.Success(values: LinkedHashMap(keys.map { ($0, values[$0] ?? "") })))
        }

        func setAppConfigValue(key: String, value: String, section: String) async -> AppConfigOutcome {
            .success(AppConfigOutcome.Success(values: [key: value]))
        }
    }

    final class FakeDocuments: DocumentExport, @unchecked Sendable {
        private let succeeds: Bool
        private let name: String?

        init(succeeds: Bool = true, name: String? = nil) {
            self.succeeds = succeeds
            self.name = name
        }

        var copied: [Pair<String, ExternalDocumentReference>] = []

        func copyTo(path: String, document: ExternalDocumentReference) async -> Bool {
            copied.append(Pair(path, document))
            return succeeds
        }

        func copyNumberedTo(path: String, document: ExternalDocumentReference) async -> Bool { await copyTo(path: path, document: document) }

        func displayName(document: ExternalDocumentReference) async -> String? { name }
    }

    /// The engine's settings editor, which starts a height range with [DEFAULTS].
    final class RangeDefaultsEditor: NoSettingsEditor, @unchecked Sendable {
        /// get_default_layer_config() of an object printing with layers of 0.2 mm.
        static let defaults = ModelSettings(["layer_height": "0.2", "extruder": "0"])

        override func defaultLayerConfig(objectSettings: ModelSettings) async -> ModelSettingsOutcome {
            .success(ModelSettingsOutcome.Success(settings: Self.defaults))
        }
    }

    /// The engine's settings editor, which answers a paste with [result].
    final class PastingEditor: NoSettingsEditor, @unchecked Sendable {
        private let result: ModelSettings

        init(_ result: ModelSettings) {
            self.result = result
        }

        var pasted: [Triple<ModelSettings, ModelSettings, ModelSettings?>] = []

        override func pasteModelSettings(clipboard: ModelSettings, target: ModelSettings, parent: ModelSettings?) async -> ModelSettingsOutcome {
            pasted.append(Triple(clipboard, target, parent))
            return .success(ModelSettingsOutcome.Success(settings: result))
        }
    }

    /// The flushing volumes stay as they are.
    static let noFlushUpdates: FlushVolumesUpdater = { _, _ in }

    // Kotlin runs the block without a dispatcher, from a test that does not
    // suspend, and fails if it suspends; a Swift test is async and awaits it.
    func runSuspend<T>(_ block: () async throws -> T) async rethrows -> T {
        try await block()
    }

    final class FakeRepository: PlateRepository, @unchecked Sendable {
        private let flow: StateFlow<PlateState>
        let state: StateFlow<PlateState>

        init(_ initial: PlateState) {
            flow = StateFlow(initial)
            state = flow
        }

        func update(_ transform: (inout PlateState) -> Void) { flow.update(transform) }
    }

    final class FakeInspector: PlateInspector, @unchecked Sendable {
        private let outcome: ModelInspectionOutcome?
        /// The wipe tower the engine describes.
        private let tower: WipeTower
        /// The placed object for a placement; null leaves the call suspended.
        // It may throw, as Kotlin's error() does: see place().
        private let placed: ((Transform3) throws -> ModelInspection)?
        /// The placed objects for a job; null leaves the call suspended.
        private let placedObjects: (([PlacedModel]) -> [[ModelInspection]])?
        /// When set, the answer to a job, once completed.
        private let arranged: CompletableDeferred<PlateInspectionOutcome>?

        init(
            outcome: ModelInspectionOutcome? = nil,
            tower: WipeTower = WipeTower(),
            placed: ((Transform3) throws -> ModelInspection)? = { placement in
                PlateUseCasesTests.copy(PlateUseCasesTests.inspection) { $0.placement = placement }
            },
            placedObjects: (([PlacedModel]) -> [[ModelInspection]])? = { plate in
                plate.map { placed in
                    placed.instances.map { instance in
                        PlateUseCasesTests.copy(PlateUseCasesTests.inspection) {
                            $0.mesh = placed.mesh
                            $0.placement = instance.placement
                        }
                    }
                }
            },
            arranged: CompletableDeferred<PlateInspectionOutcome>? = nil
        ) {
            self.outcome = outcome
            self.tower = tower
            self.placed = placed
            self.placedObjects = placedObjects
            self.arranged = arranged
        }

        /// What the painting tool was opened and painted with.
        var paintedFacets: PaintedFacets?
        var paintKind: PaintKind?
        var stroke: PaintStroke?

        func beginPainting(
            plateObject: PlacedModel,
            kind: PaintKind,
            profiles: SlicingProfileSelection,
            meshPrefix: ScenePath,
            placement: PaintPlacement
        ) async -> PaintingOutcome {
            paintedFacets = plateObject.painted
            paintKind = kind
            return .success(PaintingOutcome.Success(surface: painted(meshPrefix)))
        }

        func paint(stroke: PaintStroke, meshPrefix: ScenePath) async -> PaintingOutcome {
            self.stroke = stroke
            return .success(PaintingOutcome.Success(surface: painted(meshPrefix)))
        }

        func fuzzySkinDisabled(plateObject: PlacedModel, profiles: SlicingProfileSelection) async -> Bool { false }

        /// What the tool closes with, and the volume a stroke paints.
        var ended = PaintedSurface(facets: PaintedFacets("painted"))
        var paintedVolume = 0

        /// The filament remaps asked for.
        var remaps: [[Int]] = []

        func remapPainting(remap: [Int], meshPrefix: ScenePath) async -> PaintingOutcome {
            remaps.append(remap)
            return .success(PaintingOutcome.Success(surface: painted(meshPrefix)))
        }

        func endPainting() async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: ended)) }

        /// The tool's own Undo, which takes every painted triangle off.
        var undone = 0

        func undoPainting(meshPrefix: ScenePath) async -> PaintingOutcome {
            undone += 1
            return .success(PaintingOutcome.Success(surface: PaintedSurface(canRedo: true)))
        }

        func redoPainting(meshPrefix: ScenePath) async -> PaintingOutcome { .success(PaintingOutcome.Success(surface: painted(meshPrefix))) }

        /// "Erase all", which takes every painted triangle off and can be undone.
        func clearPainting(meshPrefix: ScenePath) async -> PaintingOutcome {
            .success(PaintingOutcome.Success(surface: PaintedSurface(canUndo: true)))
        }

        /// The gap fill's areas, null when the tool was left.
        var gapAreas: [Double?] = []

        func setGapFill(gapArea: Double?, meshPrefix: ScenePath) async -> PaintingOutcome {
            gapAreas.append(gapArea)
            return .success(PaintingOutcome.Success(surface: painted(meshPrefix)))
        }

        func fillGaps(meshPrefix: ScenePath) async -> PaintingOutcome {
            .success(PaintingOutcome.Success(surface: PaintedSurface(canUndo: true)))
        }

        private func painted(_ meshPrefix: ScenePath) -> PaintedSurface {
            PaintedSurface(
                hit: true,
                states: [2],
                meshes: [ScenePath("\(meshPrefix.value)-2.mesh")],
                volumes: [paintedVolume]
            )
        }

        /// What the last flushing volumes request carried.
        var flushPlate: [PlacedModel]?
        var flushSettings: ModelSettings?

        func describeFlushVolumes(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> FlushVolumesOutcome {
            flushPlate = plate
            flushSettings = plateSettings
            return .success(FlushVolumesOutcome.Success(volumes: FlushVolumes(filaments: 2)))
        }

        /// What the last update of the flushing volumes asked for, and what it answers.
        var flushUpdate: Pair<FlushVolumesChange, Int>?
        var flushUpdateOutcome: FlushVolumesOutcome = .success(FlushVolumesOutcome.Success(volumes: FlushVolumes()))

        func updateFlushVolumes(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings,
            change: FlushVolumesChange,
            index: Int
        ) async -> FlushVolumesOutcome {
            flushUpdate = Pair(change, index)
            flushSettings = plateSettings
            return flushUpdateOutcome
        }

        func describeWipeTower(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plateSettings: ModelSettings
        ) async -> WipeTowerOutcome { .success(WipeTowerOutcome.Success(tower: tower)) }

        var inspected: [ModelSource] = []
        var placements: [Transform3] = []
        var plate: [PlacedModel] = []
        var previous: Transform3?
        var autoDrop: Bool?
        var manipulation: Manipulation?
        var plateManipulation: PlateManipulation?
        var profiles: SlicingProfileSelection?
        var described: [SlicingProfileSelection] = []

        func describePlate(profiles: SlicingProfileSelection, directory: ScenePath) async -> PlateDescriptionOutcome {
            described.append(profiles)
            return .success(PlateDescriptionOutcome.Success(description: PlateUseCasesTests.plate))
        }

        func inspect(model: ModelSource, profiles: SlicingProfileSelection, mesh: ScenePath, plate: [PlacedModel]) async -> ModelInspectionOutcome {
            inspected.append(model)
            self.profiles = profiles
            self.plate = plate
            return outcome ?? .success(ModelInspectionOutcome.Success(inspection: PlateUseCasesTests.copy(PlateUseCasesTests.inspection) { $0.mesh = mesh }))
        }

        /// A request to load model files: the first, and all of them.
        struct Load: Hashable, Sendable {
            var source: ModelPath
            var prefix: ScenePath
            var answers: LinkedHashMap<String, Bool>
            var load: ModelLoad
            var chosen: Bool
            var sources: [ModelPath]
            var askMulti: Bool

            // sources nil stands for Kotlin's default, listOf(source), which a Swift default cannot refer to.
            init(
                source: ModelPath,
                prefix: ScenePath,
                answers: LinkedHashMap<String, Bool>,
                load: ModelLoad = .geometry,
                chosen: Bool = false,
                sources: [ModelPath]? = nil,
                askMulti: Bool = false
            ) {
                self.source = source
                self.prefix = prefix
                self.answers = answers
                self.load = load
                self.chosen = chosen
                self.sources = sources ?? [source]
                self.askMulti = askMulti
            }
        }

        var loads: [Load] = []

        /// What the load of a model file answers, for the answers it was given; by default one object.
        var load: (LinkedHashMap<String, Bool>) -> ModelLoadOutcome = { _ in
            .success(ModelLoadOutcome.Success(objects: [PlateUseCasesTests.loaded], notices: []))
        }

        /// What a load tells its progress dialog before it answers, and what it does meanwhile.
        var loadProgress: [LoadProgress] = []
        var whileLoading: () -> Void = {}

        /// The progress dialog's Cancel reached the engine: the load running answers Cancelled.
        var loadCancelled = false

        func cancelLoad() {
            loadCancelled = true
        }

        /// StepMeshDialog's values a load asks with before it is answered; null for a file that does not ask.
        var stepMeshAsked: StepMeshOptions?
        var stepMeshes: [StepMeshOptions?] = []
        var stepFileReleased = false

        func stepTriangleCount(source: ModelPath, linearDeflection: Double, angleDeflection: Double) async -> Int64 { 1234 }

        func stopStepTriangleCount() async {}

        func releaseStepFile() async {
            stepFileReleased = true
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
        ) async -> ModelLoadOutcome {
            loads.append(Load(source: sources.first!, prefix: prefix, answers: answers, load: load, chosen: chosen, sources: sources, askMulti: askMulti))
            let stepMesh = stepMeshes[0]
            self.stepMeshes.append(stepMesh)
            self.profiles = profiles
            self.plate = plate
            loadCancelled = false
            loadProgress.forEach { progress($0.percent, $0.file) }
            whileLoading()
            if loadCancelled { return .cancelled(ModelLoadOutcome.Cancelled()) }
            // A STEP file waits for StepMeshDialog until it is answered.
            if let asked = stepMeshAsked, stepMesh == nil { return .stepMesh(ModelLoadOutcome.StepMesh(options: asked, notices: [])) }
            return self.load(answers)
        }

        /// A request to edit an object of the plate.
        struct Edit: Hashable, Sendable {
            var index: Int
            var edit: ObjectEdit
            var volume: Int?
            var answers: LinkedHashMap<String, Bool>
            var cut: ObjectCut?

            init(index: Int, edit: ObjectEdit, volume: Int?, answers: LinkedHashMap<String, Bool>, cut: ObjectCut? = nil) {
                self.index = index
                self.edit = edit
                self.volume = volume
                self.answers = answers
                self.cut = cut
            }
        }

        var edits: [Edit] = []

        /// What an edit answers, for the answers it was given; by default the object as LOADED.
        var editOutcome: (LinkedHashMap<String, Bool>) -> ModelLoadOutcome = { _ in
            .success(ModelLoadOutcome.Success(objects: [PlateUseCasesTests.loaded], notices: []))
        }

        func edit(
            plate: [PlacedModel],
            index: Int,
            edit: ObjectEdit,
            volume: Int?,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            cut: ObjectCut?
        ) async -> ModelLoadOutcome {
            edits.append(Edit(index: index, edit: edit, volume: volume, answers: answers, cut: cut))
            self.plate = plate
            return editOutcome(answers)
        }

        /// The objects the last edit of several changed (edit_objects()), and the volumes of one.
        var editedObjects: [Int] = []
        var editedVolumes: [Int] = []

        func editObjects(
            plate: [PlacedModel],
            indexes: [Int],
            edit: ObjectEdit,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            answers: LinkedHashMap<String, Bool>,
            volumes: [Int]
        ) async -> ModelLoadOutcome {
            edits.append(Edit(index: -1, edit: edit, volume: nil, answers: answers))
            editedObjects = indexes
            editedVolumes = volumes
            self.plate = plate
            return editOutcome(answers)
        }

        func beginCut(plateObject: PlacedModel, instance: Int, profiles: SlicingProfileSelection) async -> CutObjectOutcome {
            .success(CutObjectOutcome.Success(min: Vector3(x: -10.0, y: -10.0, z: 0.0), max: Vector3(x: 10.0, y: 10.0, z: 20.0)))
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
        ) async -> CutPlaneOutcome {
            .success(
                CutPlaneOutcome.Success(
                    plane: CutPlaneDescription(
                        min: Vector3(x: -10.0, y: -10.0, z: -10.0),
                        max: Vector3(x: 10.0, y: 10.0, z: 10.0),
                        validContour: true,
                        contour: nil
                    )
                )
            )
        }

        func selectCutPart(parts: CutPartSelection, origin: Vector3, direction: Vector3, meshPrefix: ScenePath) async -> CutPartsOutcome {
            .failure(CutPartsOutcome.Failure(message: "not used"))
        }

        func endCut() async {}

        struct Copy: Hashable, Sendable {
            var sources: [PlacedModel]
            var count: Int
            var placement: CopyPlacement

            init(sources: [PlacedModel], count: Int, placement: CopyPlacement) {
                self.sources = sources
                self.count = count
                self.placement = placement
            }
        }

        var copies: [Copy] = []

        /// A new object per source and round, named after its place in the answer.
        var copyOutcome: ([PlacedModel], Int) -> ModelLoadOutcome = { sources, count in
            .success(
                ModelLoadOutcome.Success(
                    objects: (0..<(sources.count * count)).map { index in
                        PlateUseCasesTests.copy(PlateUseCasesTests.loaded) { loaded in
                            loaded.instances = [
                                PlateInstance(inspection: PlateUseCasesTests.copy(PlateUseCasesTests.inspection) { $0.mesh = ScenePath("/scene/objects/copy-\(index).mesh") }),
                            ]
                        }
                    },
                    notices: []
                )
            )
        }

        func copy(
            plate: [PlacedModel],
            sources: [PlacedModel],
            count: Int,
            placement: CopyPlacement,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome {
            copies.append(Copy(sources: sources, count: count, placement: placement))
            self.plate = plate
            return copyOutcome(sources, count)
        }

        var primitives: [Pair<String, String>] = []
        var primitiveSizes: [[Double]] = []

        func addPrimitive(
            plate: [PlacedModel],
            shape: String,
            name: String,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            size: [Double]
        ) async -> ModelLoadOutcome {
            primitives.append(Pair(shape, name))
            primitiveSizes.append(size)
            return .success(ModelLoadOutcome.Success(objects: [PlateUseCasesTests.copy(PlateUseCasesTests.loaded) { $0.name = name }], notices: []))
        }

        func handyModel(file: String) async -> ModelPath? { ModelPath("/resources/handy_models/\(file)") }

        /// What preparing a calibration answers.
        var calibration: (CalibrationParams) -> ModelLoadOutcome = { _ in .failure(ModelLoadOutcome.Failure(message: "not used")) }

        func prepareCalibration(params: CalibrationParams, profiles: SlicingProfileSelection, prefix: ScenePath) async -> ModelLoadOutcome {
            calibration(params)
        }

        /// What preparing the flow ratio test answers.
        var flowRate: (FlowRateCalibration) -> ModelLoadOutcome = { _ in .failure(ModelLoadOutcome.Failure(message: "not used")) }

        func prepareFlowRateCalibration(test: FlowRateCalibration, profiles: SlicingProfileSelection, prefix: ScenePath) async -> ModelLoadOutcome {
            flowRate(test)
        }

        func describeCalibrationPrinter(profiles: SlicingProfileSelection) async -> CalibrationPrinterOutcome {
            .failure(CalibrationPrinterOutcome.Failure(message: "not used"))
        }

        var exports: [Triple<Int, MeshFormat, ScenePath>] = []
        var export: MeshExportOutcome = .success(MeshExportOutcome.Success(warning: nil))

        func saveProject(
            path: ScenePath,
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            plates: [ProjectPlate],
            projectInfo: ScenePath?,
            currentPlate: Int,
            sliced: SlicedPlates
        ) async -> ProjectSaveOutcome {
            savedSlices.append(sliced)
            return saveProject(path, plate, plates)
        }

        /// Which plates' G-code every saved file carried.
        var savedSlices: [SlicedPlates] = []

        /// What saving a project answers; by default it is saved.
        var saveProject: (ScenePath, [PlacedModel], [ProjectPlate]) -> ProjectSaveOutcome = { _, _, _ in .success }

        func exportMesh(
            plate: [PlacedModel],
            index: Int,
            format: MeshFormat,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> MeshExportOutcome {
            exports.append(Triple(index, format, path))
            return export
        }

        struct Simplification: Hashable, Sendable {
            var index: Int
            var volume: Int
            var config: SimplifyConfig
            var path: ScenePath

            init(index: Int, volume: Int, config: SimplifyConfig, path: ScenePath) {
                self.index = index
                self.volume = volume
                self.config = config
                self.path = path
            }
        }

        var simplifications: [Simplification] = []
        var simplified: SimplifyOutcome = .success(SimplifyOutcome.Success(triangles: 6, original: 12))

        func simplifyVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            config: SimplifyConfig,
            profiles: SlicingProfileSelection,
            path: ScenePath
        ) async -> SimplifyOutcome {
            simplifications.append(Simplification(index: index, volume: volume, config: config, path: path))
            return simplified
        }

        var appliedSimplifications: [Simplification] = []

        var typeChanges: [Triple<Int, Int, VolumeType>] = []
        var typeChange: ModelLoadOutcome = .success(ModelLoadOutcome.Success(objects: [PlateUseCasesTests.loaded], notices: [], selectedVolume: 2))

        func setVolumeType(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome {
            typeChanges.append(Triple(index, volume, type))
            return typeChange
        }

        func applySimplify(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            config: SimplifyConfig,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome {
            appliedSimplifications.append(Simplification(index: index, volume: volume, config: config, path: prefix))
            return replacement
        }

        struct Replacement: Hashable, Sendable {
            var index: Int
            var volume: Int
            var source: ModelPath

            init(index: Int, volume: Int, source: ModelPath) {
                self.index = index
                self.volume = volume
                self.source = source
            }
        }

        struct VolumeLoad: Hashable, Sendable {
            var plate: [PlacedModel]
            var index: Int
            var source: ModelPath
            var name: String
            var type: VolumeType

            init(plate: [PlacedModel], index: Int, source: ModelPath, name: String, type: VolumeType) {
                self.plate = plate
                self.index = index
                self.source = source
                self.name = name
                self.type = type
            }
        }

        struct Reload: Hashable, Sendable {
            var index: Int
            var volumes: [Int]
            var source: ModelPath

            init(index: Int, volumes: [Int], source: ModelPath) {
                self.index = index
                self.volumes = volumes
                self.source = source
            }
        }

        struct BooleanCall: Hashable, Sendable {
            var index: Int
            var source: Int
            var tool: Int
            var operation: MeshBooleanOperation
            var deleteInput: Bool

            init(index: Int, source: Int, tool: Int, operation: MeshBooleanOperation, deleteInput: Bool) {
                self.index = index
                self.source = source
                self.tool = tool
                self.operation = operation
                self.deleteInput = deleteInput
            }
        }

        var booleanCalls: [BooleanCall] = []

        struct PlaceCall: Hashable, Sendable {
            var index: Int
            var volume: Int
            var matrix: Transform3
            var manipulation: VolumeManipulation
            var inAssembly: Bool

            init(index: Int, volume: Int, matrix: Transform3, manipulation: VolumeManipulation, inAssembly: Bool = false) {
                self.index = index
                self.volume = volume
                self.matrix = matrix
                self.manipulation = manipulation
                self.inAssembly = inAssembly
            }
        }

        var placeCalls: [PlaceCall] = []

        /// The answer to placeVolume().
        var placedVolume: ModelLoadOutcome = .success(ModelLoadOutcome.Success(objects: [], notices: []))

        func placeVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            matrix: Transform3,
            manipulation: VolumeManipulation,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            inAssembly: Bool
        ) async -> ModelLoadOutcome {
            placeCalls.append(PlaceCall(index: index, volume: volume, matrix: matrix, manipulation: manipulation, inAssembly: inAssembly))
            return placedVolume
        }

        /// The answers to meshBoolean(), one per call.
        var booleans: [ModelLoadOutcome] = []

        func meshBoolean(
            plate: [PlacedModel],
            index: Int,
            source: Int,
            tool: Int,
            operation: MeshBooleanOperation,
            deleteInput: Bool,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome {
            booleanCalls.append(BooleanCall(index: index, source: source, tool: tool, operation: operation, deleteInput: deleteInput))
            return booleans.removeFirst()
        }

        var reloads: [Reload] = []
        var reload: ModelLoadOutcome = .success(ModelLoadOutcome.Success(objects: [], notices: []))

        func reloadVolumes(
            plate: [PlacedModel],
            index: Int,
            volumes: [Int],
            source: ModelPath,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome {
            reloads.append(Reload(index: index, volumes: volumes, source: source))
            return reload
        }

        var loadedVolumes: [VolumeLoad] = []

        /// The answers to loadVolume(), one per call.
        var volumeLoads: [ModelLoadOutcome] = []

        func loadVolume(
            plate: [PlacedModel],
            index: Int,
            source: ModelPath,
            name: String,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            stepMesh: StepMeshOptions?
        ) async -> ModelLoadOutcome {
            loadedVolumes.append(VolumeLoad(plate: plate, index: index, source: source, name: name, type: type))
            return volumeLoads.removeFirst()
        }

        var replacements: [Replacement] = []
        var replacement: ModelLoadOutcome = .success(ModelLoadOutcome.Success(objects: [PlateUseCasesTests.loaded], notices: []))

        func replaceVolume(
            plate: [PlacedModel],
            index: Int,
            volume: Int,
            source: ModelPath,
            profiles: SlicingProfileSelection,
            prefix: ScenePath,
            stepMesh: StepMeshOptions?
        ) async -> ModelLoadOutcome {
            replacements.append(Replacement(index: index, volume: volume, source: source))
            return replacement
        }

        struct Paste: Hashable, Sendable {
            var index: Int
            var instance: Int
            var source: PlacedModel
            var volumes: [Int]
            var sameInputFile: Bool

            init(index: Int, instance: Int, source: PlacedModel, volumes: [Int], sameInputFile: Bool) {
                self.index = index
                self.instance = instance
                self.source = source
                self.volumes = volumes
                self.sameInputFile = sameInputFile
            }
        }

        var pasted: Paste?

        func pasteVolumes(
            plate: [PlacedModel],
            index: Int,
            instance: Int,
            source: PlacedModel,
            volumes: [Int],
            sameInputFile: Bool,
            profiles: SlicingProfileSelection,
            prefix: ScenePath
        ) async -> ModelLoadOutcome {
            pasted = Paste(index: index, instance: instance, source: source, volumes: volumes, sameInputFile: sameInputFile)
            self.plate = plate
            return .success(ModelLoadOutcome.Success(objects: [PlateUseCasesTests.loaded], notices: [], selectedVolume: 1))
        }

        func place(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            previous: Transform3,
            placement: Transform3,
            autoDrop: Bool,
            manipulation: Manipulation,
            instance: Int
        ) async -> ModelInspectionOutcome {
            inspected.append(plateObject.model)
            placements.append(placement)
            self.previous = previous
            self.autoDrop = autoDrop
            self.manipulation = manipulation
            guard let place = placed else {
                await PlateUseCasesTests.suspendUntilCancelled()
                // Kotlin's call never returns: its coroutine is cancelled.
                return .failure(ModelInspectionOutcome.Failure(message: "cancelled"))
            }
            // Kotlin's error() throws out of the port, and the use case's catch
            // (PlacePlateObjectUseCase) makes a Failure of its message; Swift's
            // ports do not throw, so the fake answers with that Failure.
            do {
                return .success(ModelInspectionOutcome.Success(inspection: PlateUseCasesTests.copy(try place(placement)) { $0.mesh = plateObject.mesh }))
            } catch {
                return .failure(ModelInspectionOutcome.Failure(message: (error as? IllegalStateException)?.message ?? "\(error)"))
            }
        }

        func placeObjects(
            plate: [PlacedModel],
            profiles: SlicingProfileSelection,
            manipulation: PlateManipulation
        ) async -> PlateInspectionOutcome {
            self.plate = plate
            plateManipulation = manipulation
            // Kotlin's await() throws once the job is cancelled.
            if let arranged { return await arranged.value ?? .cancelled }
            guard let place = placedObjects else {
                await PlateUseCasesTests.suspendUntilCancelled()
                return .cancelled
            }
            return .success(PlateInspectionOutcome.Success(inspections: place(plate)))
        }

        /// What adding a part answers, and the sizes the parts were asked for.
        var addedPart: ModelInspectionOutcome = .failure(ModelInspectionOutcome.Failure(message: "not used"))
        var partSizes: [[Double]] = []

        func addPart(
            plateObject: PlacedModel,
            shape: String,
            type: VolumeType,
            profiles: SlicingProfileSelection,
            mesh: ScenePath,
            size: [Double]
        ) async -> ModelInspectionOutcome {
            partSizes.append(size)
            return addedPart
        }

        func flatteningPlanes(
            plateObject: PlacedModel,
            profiles: SlicingProfileSelection,
            placement: Transform3
        ) async -> FlatteningPlanesOutcome { .failure(FlatteningPlanesOutcome.Failure(message: "not used")) }
    }

    final class FakeSceneFiles: SceneFiles, @unchecked Sendable {
        var importPrefixes: [ScenePath] = []
        var deletedImports: [ScenePath] = []

        func newImportPrefix() -> ScenePath {
            let prefix = ScenePath("/scene/objects/import-\(importPrefixes.count)")
            importPrefixes.append(prefix)
            return prefix
        }

        func deleteImport(prefix: ScenePath) {
            deletedImports.append(prefix)
        }

        func newPaintedMeshes() -> ScenePath { ScenePath("/scene/objects/painted") }
        func newCutMeshes() -> ScenePath { ScenePath("/scene/objects/cut") }
        var created: [ScenePath] = []
        var deleted: [ScenePath] = []
        var clearedObjects = false

        func plateDirectory() -> ScenePath { ScenePath("/scene/plate") }

        func newObjectMesh() -> ScenePath {
            let mesh = ScenePath("/scene/objects/\(created.count).mesh")
            created.append(mesh)
            return mesh
        }

        func deleteObjectMesh(mesh: ScenePath) {
            deleted.append(mesh)
        }

        func deleteAllObjectMeshes() {
            clearedObjects = true
        }

        var toolpaths: [ScenePath] = []
        var keptToolpaths: ScenePath? = ScenePath("never cleaned")

        func newToolpaths() -> ScenePath {
            let file = ScenePath("/scene/toolpaths/\(toolpaths.count).toolpaths")
            toolpaths.append(file)
            return file
        }

        func wipeTowerMeshOf(toolpaths: ScenePath) -> ScenePath { ScenePath(toolpaths.value + ".tower.mesh") }

        func sliceInfoOf(toolpaths: ScenePath) -> ScenePath { ScenePath(toolpaths.value + ".slice.json") }

        func thumbnailOf(toolpaths: ScenePath, size: ThumbnailSize) -> ScenePath {
            ScenePath("\(toolpaths.value).\(size.width)x\(size.height).rgba")
        }

        func deleteToolpathsExcept(keep: some Collection<ScenePath>) {
            // Kotlin's singleOrNull().
            keptToolpaths = keep.count == 1 ? keep.first : nil
        }

        func svgPreview() -> ScenePath { ScenePath("svg-preview.png") }

        func newSavedSvg(name: String) -> ScenePath { ScenePath("saved/\(name)") }
    }

    /// The backup folder: [backup] left by an earlier run, and what the use case did with it.
    final class FakeBackupFiles: ProjectBackupFiles, @unchecked Sendable {
        private let backup: ProjectBackup?

        init(_ backup: ProjectBackup?) {
            self.backup = backup
        }

        var commits: [BackupOrigin] = []
        var removedProject = false
        var removedAll = false

        func pendingFile() -> ScenePath { ScenePath("/backup/.3mf.part") }

        func commit(origin: BackupOrigin) -> Bool {
            commits.append(origin)
            return true
        }

        func read() -> ProjectBackup? { backup }

        func removeProject() {
            removedProject = true
        }

        func removeAll() {
            removedAll = true
        }
    }

    final class FakeEngine: SlicerEngine, @unchecked Sendable {
        private let status: EngineStatus
        private let onSlice: (SliceRequest, SliceProgressListener) -> Void
        private let outcome: (SliceRequest) -> SliceOutcome
        private let thumbnails: ThumbnailSizesOutcome

        init(
            status: EngineStatus = EngineStatus(version: EngineVersion("orca"), ready: true),
            onSlice: @escaping (SliceRequest, SliceProgressListener) -> Void = { _, _ in },
            outcome: @escaping (SliceRequest) -> SliceOutcome = {
                .success(
                    SliceOutcome.Success(jobId: $0.jobId, gcodePath: OutputPath("/gcode/out.gcode"), statistics: PlateUseCasesTests.statistics, toolpaths: $0.toolpaths)
                )
            },
            thumbnails: ThumbnailSizesOutcome = .success(ThumbnailSizesOutcome.Success(sizes: []))
        ) {
            self.status = status
            self.onSlice = onSlice
            self.outcome = outcome
            self.thumbnails = thumbnails
        }

        var request: SliceRequest?
        var cancelled: SliceJobId?

        func status() async -> EngineStatus { status }

        func slice(request: SliceRequest, progressListener: @escaping SliceProgressListener) async -> SliceOutcome {
            self.request = request
            onSlice(request, progressListener)
            return outcome(request)
        }

        func cancel(jobId: SliceJobId) async -> Bool {
            cancelled = jobId
            return true
        }

        func thumbnailSizes(profiles: SlicingProfileSelection) async -> ThumbnailSizesOutcome { thumbnails }
    }

    /// The documents of an import and an export, which the app copies.
    final class FakeConfigFiles: ConfigFiles, @unchecked Sendable {
        private let copied: String?
        private let written: Int

        init(_ copied: String?, written: Int = 0) {
            self.copied = copied
            self.written = written
        }

        var copiedOut: Pair<[String], ExternalDocumentReference>?

        func copyIn(reference: ExternalDocumentReference) async -> String? { copied }

        func exportDirectory() -> String { "/configs" }

        func copyOut(files: [String], folder: ExternalDocumentReference) async -> Int {
            copiedOut = Pair(files, folder)
            return written
        }
    }

    /// The engine's settings editor, which records the settings changed.
    final class ChangeRecordingEditor: NoSettingsEditor, @unchecked Sendable {
        var changes: [Triple<PresetKind, String, String>] = []

        override func changeSetting(
            kind: PresetKind,
            page: String,
            id: String,
            text: String,
            answers: LinkedHashMap<String, Bool>,
            model: ModelSettingsRequest
        ) async -> PresetSettingsOutcome {
            changes.append(Triple(kind, id, text))
            return .failure(PresetSettingsOutcome.Failure(message: "recorded"))
        }
    }

    /// The engine's settings editor, which records what the transfers asked of it.
    final class RecordingSettingsEditor: NoSettingsEditor, @unchecked Sendable {
        private let imported: ConfigTransferOutcome
        private let exported: ConfigTransferOutcome

        init(
            imported: ConfigTransferOutcome = .failure(ConfigTransferOutcome.Failure(message: "no import")),
            exported: ConfigTransferOutcome = .failure(ConfigTransferOutcome.Failure(message: "no export"))
        ) {
            self.imported = imported
            self.exported = exported
        }

        var importedPaths: [String] = []
        var importedAnswers: LinkedHashMap<String, ConfigOverwriteAnswer> = [:]
        var exportedDirectory: String?
        var exportedNames: Pair<ConfigExportKind, [String]>?

        override func importPresets(paths: [String], answers: LinkedHashMap<String, ConfigOverwriteAnswer>) async -> ConfigTransferOutcome {
            importedPaths = paths
            importedAnswers = answers
            return imported
        }

        override func exportConfigs(kind: ConfigExportKind, names: [String], directory: String) async -> ConfigTransferOutcome {
            exportedDirectory = directory
            exportedNames = Pair(kind, names)
            return exported
        }
    }

    /// The process tab is covered by ProcessSettingsTest.
    /// The plate of the last run.
    final class FakePlateCache: PlateCache, @unchecked Sendable {
        private let kept: CachedPlate?

        init(_ kept: CachedPlate?) {
            self.kept = kept
        }

        var written: Pair<String, PlateDescription>?

        func read() -> CachedPlate? { kept }

        func write(printer: String, description: PlateDescription) {
            written = Pair(printer, description)
        }

        func clear() {}
    }

    /// The plate of the last run, which the tests neither keep nor read.
    final class NoPlateCache: PlateCache, @unchecked Sendable {
        func read() -> CachedPlate? { nil }

        func write(printer: String, description: PlateDescription) {}

        func clear() {}
    }

    // Kotlin's object, which other editors delegate to: they subclass it.
    class NoSettingsEditor: PresetSettingsEditor, @unchecked Sendable {
        func settingsTab(kind: PresetKind) async -> SettingsTabOutcome { .failure(SettingsTabOutcome.Failure(message: "not used")) }

        func settings(kind: PresetKind, page: String, answers: LinkedHashMap<String, Bool>, model: ModelSettingsRequest) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        func changeSetting(
            kind: PresetKind,
            page: String,
            id: String,
            text: String,
            answers: LinkedHashMap<String, Bool>,
            model: ModelSettingsRequest
        ) async -> PresetSettingsOutcome { .failure(PresetSettingsOutcome.Failure(message: "not used")) }

        func resetSettings(
            kind: PresetKind,
            page: String,
            ids: [String],
            answers: LinkedHashMap<String, Bool>,
            model: ModelSettingsRequest
        ) async -> PresetSettingsOutcome { .failure(PresetSettingsOutcome.Failure(message: "not used")) }

        func pasteModelSettings(clipboard: ModelSettings, target: ModelSettings, parent: ModelSettings?) async -> ModelSettingsOutcome {
            .failure(ModelSettingsOutcome.Failure(message: "not used"))
        }

        func defaultLayerConfig(objectSettings: ModelSettings) async -> ModelSettingsOutcome { .failure(ModelSettingsOutcome.Failure(message: "not used")) }

        func setSettingOverride(kind: PresetKind, page: String, id: String, enabled: Bool, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        func setCompatiblePresets(
            kind: PresetKind,
            page: String,
            key: String,
            presets: [String],
            answers: LinkedHashMap<String, Bool>
        ) async -> PresetSettingsOutcome { .failure(PresetSettingsOutcome.Failure(message: "not used")) }

        func compatiblePresetChoices(kind: PresetKind, key: String) async -> PresetNamesOutcome { .failure(PresetNamesOutcome.Failure(message: "not used")) }

        func searchCatalog() async -> SearchCatalogOutcome { .failure(SearchCatalogOutcome.Failure(message: "no catalogue")) }

        func printerConnection() async -> PrinterConnectionOutcome { .failure(PrinterConnectionOutcome.Failure(message: "no printer")) }

        func savePrinterConnection(settings: ModelSettings, name: String) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "no printer"))
        }

        func importPresets(paths: [String], answers: LinkedHashMap<String, ConfigOverwriteAnswer>) async -> ConfigTransferOutcome {
            .failure(ConfigTransferOutcome.Failure(message: "no import"))
        }

        func configExportOptions(kind: ConfigExportKind) async -> ConfigExportOptionsOutcome {
            .failure(ConfigExportOptionsOutcome.Failure(message: "no export"))
        }

        func exportConfigs(kind: ConfigExportKind, names: [String], directory: String) async -> ConfigTransferOutcome {
            .failure(ConfigTransferOutcome.Failure(message: "no export"))
        }

        func presetBundles() async -> PresetBundlesOutcome { .failure(PresetBundlesOutcome.Failure(message: "no bundles")) }

        func deletePresetBundle(id: String) async -> PresetBundlesOutcome { .failure(PresetBundlesOutcome.Failure(message: "no bundles")) }

        func comparePresets(left: ComparedPresets, right: ComparedPresets, showAll: Bool) async -> PresetComparisonOutcome {
            .failure(PresetComparisonOutcome.Failure(message: "no comparison"))
        }

        func gcodePlaceholders(kind: PresetKind, key: String) async -> GcodePlaceholdersOutcome {
            .failure(GcodePlaceholdersOutcome.Failure(message: "no placeholders"))
        }

        func gcodePlaceholder(key: String, presets: Bool) async -> GcodePlaceholderInfo {
            GcodePlaceholderInfo(label: [], type: "", description: [], undefined: true)
        }

        func editCustomGcode(kind: PresetKind, page: String, key: String, value: String, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        func setRammingParameters(kind: PresetKind, page: String, parameters: String, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        func bedShape() async -> BedShapeOutcome { .failure(BedShapeOutcome.Failure(message: "no bed shape")) }

        func setBedShape(shape: BedShape, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "no bed shape"))
        }

        func setSettingsMode(kind: PresetKind, mode: SettingsMode, model: ModelSettingsRequest) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        func setSettingsVariant(
            kind: PresetKind,
            page: String,
            variant: Int,
            answers: LinkedHashMap<String, Bool>,
            model: ModelSettingsRequest
        ) async -> PresetSettingsOutcome { .failure(PresetSettingsOutcome.Failure(message: "not used")) }

        func settingTooltip(kind: PresetKind, id: String) async -> [OrcaText] { [] }

        func checkPresetName(kind: PresetKind, name: String) async -> PresetNameOutcome { .failure(PresetNameOutcome.Failure(message: "not used")) }

        func savePreset(kind: PresetKind, name: String, detach: Bool, saveToProject: Bool, unticked: [String]) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        func deletePreset(kind: PresetKind, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
            .failure(PresetSettingsOutcome.Failure(message: "not used"))
        }

        // The interface's own bodies, which Kotlin's object keeps: implemented
        // here so that an editor of its kind can override them too.

        func loadBedShape(path: ModelPath) async -> BedShapeOutcome {
            .failure(BedShapeOutcome.Failure(message: "Loading a bed shape is not supported"))
        }

        func bedPreview(points: [Point2]) async -> BedPreview { BedPreview() }

        func filamentTemperatureWarning() async -> FilamentTemperatureWarning? { nil }

        func suppressFilamentTemperatureWarning(preset: String) async {}
    }

    final class FakePresetManager: PresetManager, @unchecked Sendable {
        private let presets: PresetsOutcome
        private let selected: (PresetChoice) -> PresetsOutcome
        private let setup: PresetsOutcome

        init(
            presets: PresetsOutcome = .success(PresetsOutcome.Success(presets: PlateUseCasesTests.presets)),
            selected: @escaping (PresetChoice) -> PresetsOutcome = { _ in .success(PresetsOutcome.Success(presets: PlateUseCasesTests.presets)) },
            setup: PresetsOutcome = .success(PresetsOutcome.Success(presets: PlateUseCasesTests.presets))
        ) {
            self.presets = presets
            self.selected = selected
            self.setup = setup
        }

        var choices: [PresetChoice] = []
        var appliedSetup: Pair<[String], [String]>?
        var appliedDefaults = false

        func presets() async -> PresetsOutcome { presets }

        /// The filaments of the plate, which these tests do not change.
        var filamentCalls: [String] = []

        func createFilamentOptions(type: String, baseFilament: String) async -> CreateFilamentOptionsOutcome {
            .failure(CreateFilamentOptionsOutcome.Failure(message: "not used"))
        }

        func createFilament(request: CreateFilamentRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            .failure(PresetCreationOutcome.Failure(message: "not used"))
        }

        func customFilaments() async -> CustomFilamentsOutcome { .failure(CustomFilamentsOutcome.Failure(message: "not used")) }

        func filamentPresets(filamentId: String) async -> FilamentPresetsOutcome { .failure(FilamentPresetsOutcome.Failure(message: "not used")) }

        func deleteFilamentPreset(preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            .failure(PresetCreationOutcome.Failure(message: "not used"))
        }

        func createPrinterOptions(request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome {
            .failure(CreatePrinterOptionsOutcome.Failure(message: "not used"))
        }

        func checkPrinterPage(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            .failure(PresetCreationOutcome.Failure(message: "not used"))
        }

        func createPrinter(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            .failure(PresetCreationOutcome.Failure(message: "not used"))
        }

        func addFilament(color: String?, preset: String?) async -> PresetsOutcome {
            filamentCalls.append("add")
            return presets
        }

        func removeFilament(index: Int) async -> PresetsOutcome {
            filamentCalls.append("remove:\(index)")
            return presets
        }

        func selectFilament(index: Int, name: ProfileId, action: PresetChangeAction) async -> PresetsOutcome {
            filamentCalls.append("select:\(index):\(name.value)")
            return presets
        }

        func setFilamentColor(index: Int, colors: [String], gradient: Bool) async -> PresetsOutcome {
            filamentCalls.append("color:\(index):\(colors.joined(separator: " ")):\(gradient)")
            return presets
        }

        func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome {
            choices.append(choice)
            return selected(choice)
        }

        /// DiffPresetDialog's Transfer: what it moved, in the order it moved it.
        var transfers: [PresetTransfer] = []

        func transferPresetOptions(kind: PresetKind, from: String, to: String, options: [String]) async -> PresetsOutcome {
            let transfer = PresetTransfer(kind: kind, from: from, to: to, options: options)
            transfers.append(transfer)
            let choice: PresetChoice = switch kind {
            case .printer: .printer(PresetChoice.Printer(preset: ProfileId(to)))
            case .filament: .filament(PresetChoice.Filament(preset: ProfileId(to)))
            default: .process(PresetChoice.Process(preset: ProfileId(to)))
            }
            return selected(choice)
        }

        func setupPrinters() async -> SetupPrintersOutcome { .failure(SetupPrintersOutcome.Failure(message: "not used")) }

        func setupFilaments(models: [String]) async -> SetupFilamentsOutcome { .failure(SetupFilamentsOutcome.Failure(message: "not used")) }

        func applySetup(models: [String], filaments: [String], keepChanges: Bool, unticked: LinkedHashMap<PresetKind, [String]>) async -> PresetsOutcome {
            appliedSetup = Pair(models, filaments)
            return setup
        }

        func applyDefaultSetup() async -> PresetsOutcome {
            appliedDefaults = true
            return setup
        }
    }
}

// The companion object.
extension PlateUseCasesTests {
    static let profiles = SlicingProfileSelection(printer: ProfileId("printer"), filament: ProfileId("filament"), process: ProfileId("process"))
    static let presets = Presets(
        selection: profiles,
        setupRequired: false,
        printers: [],
        filaments: [],
        processes: [],
        nozzleDiameters: ["0.4"],
        nozzleDiameter: "0.4"
    )
    static let part = ObjectPart(
        shape: "Cube",
        type: .part,
        mesh: ScenePath("/scene/objects/part.mesh"),
        placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })
    )
    static let twoFilaments = copy(presets) {
        $0.selection = copy(profiles) { $0.filaments = [ProfileId("filament"), ProfileId("other filament")] }
    }
    static let otherPrinter = copy(presets) {
        $0.selection = SlicingProfileSelection(printer: ProfileId("other printer"), filament: ProfileId("filament"), process: ProfileId("other process"))
    }
    static let statistics = SliceStatistics(layerCount: 100, estimatedPrintTimeSeconds: 731, filamentMillimeters: 1209.0)
    static let inspection = ModelInspection(
        facetCount: 12,
        dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
        boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
        mesh: ScenePath("/scene/objects/cube.mesh"),
        placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
        fit: .inside,
        boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
        rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
        unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
    )
    // Kotlin's CUBE is a PlateObject.CalibrationCube; its copy() is the
    // PlateObject's withParts() and withInstances() here.
    static let cube = PlateObject.calibrationCube(PlateObject.CalibrationCube(instances: [PlateInstance(inspection: inspection)]))

    /// The settings of the one plate of a plate state, as arranging sends them for its wipe tower.
    static let onePlate = [ModelSettings()]

    /// An engine that edits no layer heights; the tests change the plate alone.
    static let noLayerEditor: any LayerHeightEditor = NoLayerEditor()

    // NO_LAYER_EDITOR's object.
    final class NoLayerEditor: LayerHeightEditor {
        private let none = LayerEditingOutcome.failure(LayerEditingOutcome.Failure(message: "No engine"))

        func begin(plate: [PlacedModel], index: Int, profiles: SlicingProfileSelection, plateSettings: ModelSettings) async -> LayerEditingOutcome { none }

        func edit(action: LayerHeightEdit, z: Double, strength: Double, bandWidth: Double) async -> LayerEditingOutcome { none }

        func adaptive(quality: Double) async -> LayerEditingOutcome { none }

        func smooth(radius: Int, keepMin: Bool) async -> LayerEditingOutcome { none }

        func reset() async -> LayerEditingOutcome { none }

        func accept() async -> LayerEditingOutcome { none }

        func end() async {}
    }

    static let plate = PlateDescription(
        geometry: PlateGeometry(
            printableArea: [Point2(x: 0.0, y: 0.0), Point2(x: 350.0, y: 0.0), Point2(x: 350.0, y: 350.0), Point2(x: 0.0, y: 350.0)],
            printableHeight: 350.0,
            plateTriangles: [],
            excludeTriangles: [],
            thinGridLines: [],
            boldGridLines: [],
            bedModel: nil,
            bedTexture: nil
        ),
        filamentColor: ColorRgba(red: 0.95, green: 0.46, blue: 0.31)
    )
    static let reference = ExternalDocumentReference("content://model")
    static let loaded = LoadedObject(
        name: "a",
        source: ModelPath("/scene/objects/import-0-0-source.mesh"),
        frame: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
        parts: [
            ObjectPart(
                shape: "",
                type: .part,
                mesh: ScenePath("/scene/objects/import-0-0-part-1.mesh"),
                placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
                source: ModelPath("/scene/objects/import-0-0-part-1.mesh"),
                name: "b"
            ),
        ],
        settings: ModelSettings(),
        volume: ObjectVolume(name: "a body", settings: ModelSettings(["extruder": "2"])),
        instances: [PlateInstance(inspection: copy(inspection) { $0.mesh = ScenePath("/scene/objects/import-0-0.mesh") })]
    )
    static let notice = SettingsDialog(
        id: "zero_volume", icon: .info, title: [], text: [OrcaText(msgid: "Objects with zero volume removed")], question: false, yes: nil, no: nil
    )
    static let question = SettingsDialog(
        id: "multipart_object", icon: .warning, title: [], text: [OrcaText(msgid: "several objects")], question: true, yes: nil, no: nil
    )
}

// The file's private extensions, internal here so the suite's other files
// see them. Kotlin's PlateObject.placing, the first copy's, is left out: in
// Swift it would hide CoreModel's (any copy's) from every suite of the
// module; every object these tests check it of has one copy, where the two agree.

extension PlateObject {
    /// The one copy of a test object, which every test but the instance ones has.
    var inspection: ModelInspection { instances.first!.inspection }

    var autoDrop: Bool { instances.first!.autoDrop }

    var printable: Bool { instances.first!.printable }

    /// The object with its one copy placed anew.
    func withInspection(_ inspection: ModelInspection) -> PlateObject {
        var copy = instances.first!
        copy.inspection = inspection
        return withInstance(0, copy)
    }
}

/// The tests name the one copy of an object by its mesh file.
extension PlacePlateObjectUseCase {
    func callAsFunction(_ mesh: ScenePath, _ placement: Transform3, _ manipulation: Manipulation = .move) {
        self(PlateInstanceId(mesh: mesh), placement, manipulation)
    }
}

extension SetPlateObjectAutoDropUseCase {
    func callAsFunction(_ mesh: ScenePath, _ autoDrop: Bool) { self(PlateInstanceId(mesh: mesh), autoDrop) }
}

extension SetPlateObjectPrintableUseCase {
    func callAsFunction(_ mesh: ScenePath, _ printable: Bool) { self(PlateInstanceId(mesh: mesh), printable) }
}

// What Kotlin's language and kotlinx.coroutines give the tests and Swift does
// not, nested in the suite so that no other suite of the module meets them.
extension PlateUseCasesTests {
    /// Kotlin's `x.copy(a = b)` of a data class within an expression: `copy(x) { $0.a = b }`.
    static func copy<T>(_ value: T, _ change: (inout T) -> Void) -> T {
        var copy = value
        change(&copy)
        return copy
    }

    func copy<T>(_ value: T, _ change: (inout T) -> Void) -> T { Self.copy(value, change) }

    /// Kotlin's single(): the one element, or a failed test when there is not exactly one.
    func single<C: Collection>(_ elements: C, sourceLocation: SourceLocation = #_sourceLocation) throws -> C.Element {
        try #require(elements.count == 1 ? elements.first : nil, "Expected one element, got \(elements.count)", sourceLocation: sourceLocation)
    }

    /// Kotlin's `x as PlateObject.ImportedModel`: the model, or a failed test.
    func asImportedModel(_ plateObject: PlateObject?, sourceLocation: SourceLocation = #_sourceLocation) throws -> PlateObject.ImportedModel {
        let model: PlateObject.ImportedModel? = if case .importedModel(let model)? = plateObject { model } else { nil }
        return try #require(model, "Expected an imported model, got \(String(describing: plateObject))", sourceLocation: sourceLocation)
    }

    /// Kotlin's `x is PlateObject.CalibrationCube`.
    func isCalibrationCube(_ plateObject: PlateObject?) -> Bool {
        if case .calibrationCube? = plateObject { true } else { false }
    }

    /// Kotlin's Pair, which the fakes record calls with and `a to b` builds.
    struct Pair<First, Second> {
        var first: First
        var second: Second

        init(_ first: First, _ second: Second) {
            self.first = first
            self.second = second
        }
    }

    /// Kotlin's Triple.
    struct Triple<First, Second, Third> {
        var first: First
        var second: Second
        var third: Third

        init(_ first: First, _ second: Second, _ third: Third) {
            self.first = first
            self.second = second
            self.third = third
        }
    }

    /// kotlinx.coroutines' CompletableDeferred, which a fake's answer waits on until the test completes it.
    final class CompletableDeferred<Value: Sendable>: Sendable {
        private struct State {
            var value: Value?
            var waiters: [Int: CheckedContinuation<Value?, Never>] = [:]
            var nextWaiter = 0
        }

        private let state: Mutex<State>

        init() {
            state = Mutex(State())
        }

        /// Completed with [value] already.
        init(_ value: Value) {
            state = Mutex(State(value: value))
        }

        /// Completes it, and the awaits go on with [value]; false when it was completed already.
        @discardableResult
        func complete(_ value: Value) -> Bool {
            let waiters = state.withLock { state -> [CheckedContinuation<Value?, Never>]? in
                if state.value != nil { return nil }
                state.value = value
                defer { state.waiters = [:] }
                return Array(state.waiters.values)
            }
            guard let waiters else { return false }
            for waiter in waiters {
                waiter.resume(returning: value)
            }
            return true
        }

        /// await(): the value once it is completed; nil when the task waiting
        /// is cancelled, where Kotlin's await() throws CancellationException.
        var value: Value? {
            get async {
                let id = state.withLock { state -> Int in
                    defer { state.nextWaiter += 1 }
                    return state.nextWaiter
                }
                return await withTaskCancellationHandler {
                    await withCheckedContinuation { continuation in
                        let ready = state.withLock { state -> Value?? in
                            if let value = state.value { return .some(value) }
                            if Task.isCancelled { return .some(nil) }
                            state.waiters[id] = continuation
                            return nil
                        }
                        if let ready {
                            continuation.resume(returning: ready)
                        }
                    }
                } onCancel: {
                    state.withLock { $0.waiters.removeValue(forKey: id) }?.resume(returning: nil)
                }
            }
        }
    }

    /// Kotlin's `suspendCancellableCoroutine { }` that nothing resumes: returns once the task is cancelled.
    static func suspendUntilCancelled() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    /// What a collector that never ends did once its task got to it: Unconfined
    /// runs Kotlin's collector within the change, a Swift one runs after it, and
    /// scope.idle() does not wait for it. Returns once [condition] holds, or
    /// after [timeout], when the test's own check fails.
    func waitUntil(timeout: Duration = .seconds(10), _ condition: () -> Bool) async {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !condition() && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }

    /// Kotlin's `object : ModelFileImporter { override suspend fun importModel(reference) = … }`.
    final class ModelFileImporterOf: ModelFileImporter, @unchecked Sendable {
        private let importModel: (ExternalDocumentReference) -> ModelImportOutcome

        init(_ importModel: @escaping (ExternalDocumentReference) -> ModelImportOutcome) {
            self.importModel = importModel
        }

        func importModel(reference: ExternalDocumentReference) async -> ModelImportOutcome { importModel(reference) }
    }

    /// Kotlin's `object : PresetManager by base { override … }`: every call goes to
    /// [base], as Kotlin's delegation sends it, and a subclass overrides what the
    /// object overrides. A local subclass cannot capture the test's variables:
    /// it keeps what it records itself.
    class PresetManagerBy: PresetManager, @unchecked Sendable {
        let base: any PresetManager

        init(_ base: any PresetManager) {
            self.base = base
        }

        func presets() async -> PresetsOutcome { await base.presets() }

        func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome {
            await base.selectPreset(choice: choice, answers: answers)
        }

        func dirtyPresets() async -> DirtyPresetsOutcome { await base.dirtyPresets() }

        func discardPresetChanges() async -> PresetsOutcome { await base.discardPresetChanges() }

        func selectBedType(value: String) async -> PresetsOutcome { await base.selectBedType(value: value) }

        func selectNozzleVolumeType(extruder: Int, volumeType: Int) async -> PresetsOutcome {
            await base.selectNozzleVolumeType(extruder: extruder, volumeType: volumeType)
        }

        func setExtruderAmsCount(extruder: Int, ams4: Int, ams1: Int) async -> PresetsOutcome {
            await base.setExtruderAmsCount(extruder: extruder, ams4: ams4, ams1: ams1)
        }

        func resetProjectPresets(kept: LinkedHashMap<PresetKind, [String]>?) async -> PresetsOutcome { await base.resetProjectPresets(kept: kept) }

        func updateSavedPresets() async { await base.updateSavedPresets() }

        func transferPresetOptions(kind: PresetKind, from: String, to: String, options: [String]) async -> PresetsOutcome {
            await base.transferPresetOptions(kind: kind, from: from, to: to, options: options)
        }

        func createFilamentOptions(type: String, baseFilament: String) async -> CreateFilamentOptionsOutcome {
            await base.createFilamentOptions(type: type, baseFilament: baseFilament)
        }

        func createFilament(request: CreateFilamentRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            await base.createFilament(request: request, answers: answers)
        }

        func createPrinterOptions(request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome {
            await base.createPrinterOptions(request: request)
        }

        func checkPrinterPage(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            await base.checkPrinterPage(request: request, answers: answers)
        }

        func createPrinter(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            await base.createPrinter(request: request, answers: answers)
        }

        func customFilaments() async -> CustomFilamentsOutcome { await base.customFilaments() }

        func filamentPresets(filamentId: String) async -> FilamentPresetsOutcome { await base.filamentPresets(filamentId: filamentId) }

        func deleteFilamentPreset(preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            await base.deleteFilamentPreset(preset: preset, answers: answers)
        }

        func deleteFilament(filamentId: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            await base.deleteFilament(filamentId: filamentId, answers: answers)
        }

        func filamentPresetSources(filamentId: String) async -> FilamentPresetsOutcome { await base.filamentPresetSources(filamentId: filamentId) }

        func addFilamentPreset(filamentId: String, printer: String, preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
            await base.addFilamentPreset(filamentId: filamentId, printer: printer, preset: preset, answers: answers)
        }

        func addFilament(color: String?, preset: String?) async -> PresetsOutcome { await base.addFilament(color: color, preset: preset) }

        func removeFilament(index: Int) async -> PresetsOutcome { await base.removeFilament(index: index) }

        func selectFilament(index: Int, name: ProfileId, action: PresetChangeAction) async -> PresetsOutcome {
            await base.selectFilament(index: index, name: name, action: action)
        }

        func setFilamentColor(index: Int, colors: [String], gradient: Bool) async -> PresetsOutcome {
            await base.setFilamentColor(index: index, colors: colors, gradient: gradient)
        }

        func addMixedFilament(mix: MixedFilament) async -> PresetsOutcome { await base.addMixedFilament(mix: mix) }

        func editMixedFilament(slot: Int, mix: MixedFilament) async -> PresetsOutcome { await base.editMixedFilament(slot: slot, mix: mix) }

        func previewMixedFilament(mix: MixedFilament) async -> MixedFilamentPreview? { await base.previewMixedFilament(mix: mix) }

        func decomposeColor(slot: Int, target: String, preferredType: String) async -> ColorDecomposition? {
            await base.decomposeColor(slot: slot, target: target, preferredType: preferredType)
        }

        func filamentColorCodes(index: Int) async -> FilamentColorCodesOutcome { await base.filamentColorCodes(index: index) }

        func standardRecipes(colors: [String], mode: ColorDecomposeMode) async -> [StandardRecipe?]? {
            await base.standardRecipes(colors: colors, mode: mode)
        }

        func finishFilamentEdit() async { await base.finishFilamentEdit() }

        func takeConfigCorrupted() async -> Bool { await base.takeConfigCorrupted() }

        func setupPrinters() async -> SetupPrintersOutcome { await base.setupPrinters() }

        func setupFilaments(models: [String]) async -> SetupFilamentsOutcome { await base.setupFilaments(models: models) }

        func applySetup(models: [String], filaments: [String], keepChanges: Bool, unticked: LinkedHashMap<PresetKind, [String]>) async -> PresetsOutcome {
            await base.applySetup(models: models, filaments: filaments, keepChanges: keepChanges, unticked: unticked)
        }

        func setupChangesInstallation(models: [String], filaments: [String]) async -> Bool {
            await base.setupChangesInstallation(models: models, filaments: filaments)
        }

        func applyDefaultSetup() async -> PresetsOutcome { await base.applyDefaultSetup() }
    }

    /// Kotlin's `object : SceneFiles by base { override … }`, as PresetManagerBy.
    class SceneFilesBy: SceneFiles, @unchecked Sendable {
        let base: any SceneFiles

        init(_ base: any SceneFiles) {
            self.base = base
        }

        func plateDirectory() -> ScenePath { base.plateDirectory() }

        func newObjectMesh() -> ScenePath { base.newObjectMesh() }

        func newPaintedMeshes() -> ScenePath { base.newPaintedMeshes() }

        func newCutMeshes() -> ScenePath { base.newCutMeshes() }

        func newImportPrefix() -> ScenePath { base.newImportPrefix() }

        func deleteImport(prefix: ScenePath) { base.deleteImport(prefix: prefix) }

        func deleteObjectMesh(mesh: ScenePath) { base.deleteObjectMesh(mesh: mesh) }

        func deleteAllObjectMeshes() { base.deleteAllObjectMeshes() }

        func sizeOf(path: ScenePath) -> Int64 { base.sizeOf(path: path) }

        func openPainting(path: ScenePath) -> FileHandle? { base.openPainting(path: path) }

        func newToolpaths() -> ScenePath { base.newToolpaths() }

        func wipeTowerMeshOf(toolpaths: ScenePath) -> ScenePath { base.wipeTowerMeshOf(toolpaths: toolpaths) }

        func sliceInfoOf(toolpaths: ScenePath) -> ScenePath { base.sliceInfoOf(toolpaths: toolpaths) }

        func thumbnailOf(toolpaths: ScenePath, size: ThumbnailSize) -> ScenePath { base.thumbnailOf(toolpaths: toolpaths, size: size) }

        func deleteToolpathsExcept(keep: some Collection<ScenePath>) { base.deleteToolpathsExcept(keep: keep) }

        func svgPreview() -> ScenePath { base.svgPreview() }

        func newSavedSvg(name: String) -> ScenePath { base.newSavedSvg(name: name) }
    }
}

extension PlateUseCasesTests.Pair: Equatable where First: Equatable, Second: Equatable {}
extension PlateUseCasesTests.Pair: Hashable where First: Hashable, Second: Hashable {}
extension PlateUseCasesTests.Pair: Sendable where First: Sendable, Second: Sendable {}
extension PlateUseCasesTests.Triple: Equatable where First: Equatable, Second: Equatable, Third: Equatable {}
extension PlateUseCasesTests.Triple: Hashable where First: Hashable, Second: Hashable, Third: Hashable {}
extension PlateUseCasesTests.Triple: Sendable where First: Sendable, Second: Sendable, Third: Sendable {}
