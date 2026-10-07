import CoreModel
import Foundation
@testable import StorageApple
import StorageAPI
import Testing

@Suite struct AppCertificateFilesTests {
    @Test func aDocumentIsCopiedUnderItsNameIntoFilesCertificates() async throws {
        let sandbox = try Sandbox()
        let certificates = AppCertificateFiles(directories: sandbox.directories)
        let picked = reference(try sandbox.document("Downloads/printer-ca.crt", "-----BEGIN CERTIFICATE-----"))

        let path = try #require(await certificates.keep(document: picked))

        let file = URL(filePath: path)
        #expect(file.lastPathComponent == "printer-ca.crt")
        #expect(plainPath(file.deletingLastPathComponent().deletingLastPathComponent()) == plainPath(sandbox.directories.files.appending(path: "certificates")))
        #expect(try text(file) == "-----BEGIN CERTIFICATE-----")
        #expect(await certificates.keep(document: reference(sandbox.documents.appending(path: "gone.crt"))) == nil)
    }
}
