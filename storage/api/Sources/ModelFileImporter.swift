// Port of :storage:api ModelFileImporter.kt of the Android version.

import CoreModel

public protocol ModelFileImporter: Sendable {
    func importModel(reference: ExternalDocumentReference) async -> ModelImportOutcome

    /// The documents the user picked at once, which all stay in app storage together.
    func importModels(references: [ExternalDocumentReference]) async -> [ModelImportOutcome]
}

public extension ModelFileImporter {
    func importModels(references: [ExternalDocumentReference]) async -> [ModelImportOutcome] {
        var outcomes: [ModelImportOutcome] = []
        for reference in references {
            outcomes.append(await importModel(reference: reference))
        }
        return outcomes
    }
}
