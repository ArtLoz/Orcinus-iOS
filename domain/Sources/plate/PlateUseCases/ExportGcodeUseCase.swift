// Port of :domain PlateUseCases.kt of the Android version: ExportGcodeUseCase
// and ShareGcodeUseCase, the G-code of the last slice leaving the app.

import CoreModel
import StorageAPI

/// Export G-code of the desktop app's File menu: the G-code of the last slice is
/// written into the document the user picked. The plate must have been sliced,
/// since that is the file that is saved.
public final class ExportGcodeUseCase: Sendable {
    private let documents: any DocumentExport
    private let repository: any PlateRepository

    public init(documents: any DocumentExport, repository: any PlateRepository) {
        self.documents = documents
        self.repository = repository
    }

    /// The name the file is offered under: the slice's Print::output_filename(),
    /// or the G-code file's own name when the slice gave none.
    public func suggestedName() -> String? {
        // java.io.File(path).name: the last name of the path.
        repository.state.value.result.map { result in
            result.outputName.ifEmpty(result.gcode.value.split(separator: "/").last.map(String.init) ?? "")
        }
    }

    /// Plater::export_gcode() and Plater::send_gcode() stop with this message,
    /// when filename_format could not name the G-code; null when it could.
    public func nameError() -> String? {
        guard let error = repository.state.value.result?.outputNameError, !error.isEmpty else { return nil }
        return error
    }

    /// The G-code into [document]; the export's notification names the file it wrote.
    public func callAsFunction(_ document: ExternalDocumentReference) async -> Bool {
        guard let result = repository.state.value.result else { return false }
        // gcode_add_line_number() of BackgroundSlicingProcess::export_gcode().
        let copied = if result.addLineNumber {
            await documents.copyNumberedTo(path: result.gcode.value, document: document)
        } else {
            await documents.copyTo(path: result.gcode.value, document: document)
        }
        if !copied { return false }
        let name = await documents.displayName(document: document) ?? suggestedName() ?? ""
        repository.update { $0.exportFinished = name }
        return true
    }
}

/// Android's share sheet for the G-code of the last slice, offered under the
/// name the slice gave it; null when the plate has none to share.
public final class ShareGcodeUseCase: Sendable {
    private let files: FileShare
    private let repository: any PlateRepository

    public init(files: @escaping FileShare, repository: any PlateRepository) {
        self.files = files
        self.repository = repository
    }

    public func callAsFunction() async -> ExternalDocumentReference? {
        guard let result = repository.state.value.result else { return nil }
        let gcode = result.gcode.value
        // java.io.File(gcode).name: the last name of the path.
        return await files(gcode, result.outputName.ifEmpty(gcode.split(separator: "/").last.map(String.init) ?? ""))
    }
}
