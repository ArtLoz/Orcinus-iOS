import CoreModel
import Domain
import SlicingAPI
import Testing

@Suite struct SliceModelUseCaseTests {
    @Test func emptyModelPathIsRejectedBeforeCallingEngine() async throws {
        let engine = FakeEngine()
        let outcome = await SliceModelUseCase(engine: engine)(request(modelPath: ""), { _ in })

        let failure = try #require(outcome.failure)
        #expect(failure.code == .invalidRequest)
        #expect(failure.jobId == Self.jobId)
        #expect(!engine.sliceCalled)
    }

    @Test func aRequestWithoutObjectsIsRejectedBeforeCallingEngine() async throws {
        let engine = FakeEngine()
        var empty = request()
        empty.objects = []
        let outcome = await SliceModelUseCase(engine: engine)(empty, { _ in })

        #expect(try #require(outcome.failure).code == .invalidRequest)
        #expect(!engine.sliceCalled)
    }

    @Test func inputAndOutputPathsMustDiffer() async throws {
        let engine = FakeEngine()
        let outcome = await SliceModelUseCase(engine: engine)(
            request(
                modelPath: "/models/cube.stl",
                outputPath: "/models/cube.stl"
            ),
            { _ in }
        )

        let failure = try #require(outcome.failure)
        #expect(failure.code == .invalidRequest)
        #expect(!engine.sliceCalled)
    }

    @Test func validRequestAndProgressListenerAreDelegatedToEngine() async {
        let engine = FakeEngine()
        let progress = ProgressLog()
        let outcome = await SliceModelUseCase(engine: engine)(
            request(),
            progress.add
        )

        #expect(outcome == engine.outcome)
        #expect(engine.sliceCalled)
        #expect(progress.all == engine.progress)
    }

    @Test func cancelUseCaseTargetsASingleJob() async {
        let engine = FakeEngine()

        #expect(await CancelSliceUseCase(engine: engine)(Self.jobId))
        #expect(engine.cancelledJobId == Self.jobId)
    }

    // Kotlin's engine throws from status(), which GetEngineStatusUseCase catches
    // as a status that is not ready. The Swift port's status() cannot throw: an
    // engine whose start-up fails reports it in the status it returns, as
    // NativeSlicerEngine does, and the use case hands that status on.
    @Test func engineStartUpFailureIsReportedAsNotReady() async {
        let engine = FailingEngine()

        let status = await GetEngineStatusUseCase(engine: engine)()

        #expect(!status.ready)
        #expect(status.message == "profiles missing")
    }

    private func request(
        modelPath: String = "/models/cube.stl",
        outputPath: String = "/output/cube.gcode"
    ) -> SliceRequest {
        SliceRequest(
            jobId: Self.jobId,
            objects: [
                PlacedModel(
                    .localFile(ModelSource.LocalFile(path: ModelPath(modelPath))), ScenePath("/scene/objects/cube.mesh"),
                    Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })
                ),
            ],
            output: OutputPath(outputPath),
            printerProfile: ProfileId("printer"),
            filamentProfile: ProfileId("filament"),
            processProfile: ProfileId("process")
        )
    }

    // The companion object.

    fileprivate static let jobId = SliceJobId("job-1")
}

/// Not final: the Kotlin test's `object : SlicerEngine by FakeEngine()` is a subclass of it.
private class FakeEngine: SlicerEngine, @unchecked Sendable {
    var sliceCalled = false
    var lastRequest: SliceRequest?
    var cancelledJobId: SliceJobId?
    let progress = [
        SliceProgress(
            jobId: SliceModelUseCaseTests.jobId,
            fraction: 1,
            stage: .completed
        ),
    ]
    let outcome = SliceOutcome.success(
        SliceOutcome.Success(
            jobId: SliceModelUseCaseTests.jobId,
            gcodePath: OutputPath("/output/cube.gcode"),
            statistics: SliceStatistics(layerCount: 100, estimatedPrintTimeSeconds: 3600, filamentMillimeters: 1200.0)
        )
    )

    func status() async -> EngineStatus { EngineStatus(version: EngineVersion("fake"), ready: true) }

    func thumbnailSizes(profiles: SlicingProfileSelection) async -> ThumbnailSizesOutcome { .success(ThumbnailSizesOutcome.Success(sizes: [])) }

    func slice(
        request: SliceRequest,
        progressListener: @escaping SliceProgressListener
    ) async -> SliceOutcome {
        sliceCalled = true
        lastRequest = request
        progress.forEach(progressListener)
        return outcome
    }

    func cancel(jobId: SliceJobId) async -> Bool {
        cancelledJobId = jobId
        return true
    }
}

/// The engine whose start-up failed with "profiles missing".
private final class FailingEngine: FakeEngine, @unchecked Sendable {
    override func status() async -> EngineStatus { EngineStatus(version: EngineVersion("unavailable"), ready: false, message: "profiles missing") }
}

/// The progress the observer heard: the Kotlin test's mutable list.
private final class ProgressLog: @unchecked Sendable {
    private(set) var all: [SliceProgress] = []

    func add(_ progress: SliceProgress) {
        all.append(progress)
    }
}

private extension SliceOutcome {
    /// assertIs<SliceOutcome.Failure>().
    var failure: SliceOutcome.Failure? {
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
