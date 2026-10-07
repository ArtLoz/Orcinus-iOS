// Port of :storage:api CertificateFiles.kt of the Android version.

import CoreModel

/// The HTTPS CA file a print host trusts (printhost_cafile), which
/// PhysicalPrinterDialog's Browse button picks. The app keeps a copy of the
/// document under its own name, which the printer preset names by path.
public protocol CertificateFiles: Sendable {
    /// The path of the copy of [document]; null when it could not be read.
    func keep(document: ExternalDocumentReference) async -> String?
}
