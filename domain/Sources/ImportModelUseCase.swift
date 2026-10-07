import CoreModel
import StorageAPI

public final class ImportModelUseCase: Sendable {
    private let importer: any ModelFileImporter

    public init(importer: any ModelFileImporter) {
        self.importer = importer
    }

    public func callAsFunction(
        _ reference: ExternalDocumentReference
    ) async -> ModelImportOutcome { await importer.importModel(reference: reference) }

    /// The documents the user picked at once.
    public func callAsFunction(
        _ references: [ExternalDocumentReference]
    ) async -> [ModelImportOutcome] { await importer.importModels(references: references) }
}
