import CoreModel
import SlicingAPI

public typealias SliceProgressObserver = @Sendable (_ progress: SliceProgress) -> Void

public final class SliceModelUseCase: Sendable {
    private let engine: any SlicerEngine

    public init(engine: any SlicerEngine) {
        self.engine = engine
    }

    public func callAsFunction(
        _ request: SliceRequest,
        _ progressObserver: @escaping SliceProgressObserver
    ) async -> SliceOutcome {
        let validationMessage = validate(request)
        if let validationMessage {
            return .failure(
                SliceOutcome.Failure(
                    jobId: request.jobId,
                    code: .invalidRequest,
                    message: validationMessage,
                    recoverable: true
                )
            )
        }

        return await engine.slice(
            request: request,
            progressListener: progressObserver
        )
    }

    private func validate(_ request: SliceRequest) -> String? {
        let files = request.objects.compactMap { placed -> String? in
            if case .localFile(let file) = placed.model { file.path.value } else { nil }
        }
        return if request.objects.isEmpty {
            "There is nothing to slice"
        } else if files.contains(where: { $0.isBlank }) {
            "Model path is empty"
        } else if request.output.value.isBlank {
            "Output path is empty"
        } else if files.contains(request.output.value) {
            "Input and output paths must differ"
        } else if request.printerProfile.value.isBlank {
            "Printer profile is empty"
        } else if request.filamentProfile.value.isBlank {
            "Filament profile is empty"
        } else if request.processProfile.value.isBlank {
            "Process profile is empty"
        } else {
            nil
        }
    }
}
