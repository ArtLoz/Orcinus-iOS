// Port of :network:printhost CloudHostsTest.kt of the Android version.

import CoreModel
import Foundation
@testable import NetworkPrintHost
import Synchronization
import Testing

@Suite struct CloudHostsTests {
    @Test func obicoIsReachedWithTheTokenAsABearerAndPrintsOnThePrinterChosen() async throws {
        let http = CloudHttp(answers: ["api/v1/printers/": #"[{"name":"Prusa","id":12},{"name":"Voron","id":13}]"#])
        let uploader = PrintHostUploader(http: http)
        let none = obico(token: "")
        let linked = obico(token: "abc", port: "Voron [13]")

        // Without a token there is nothing to test: the dialog logs in instead.
        #expect(await uploader.test(printer: none) == .failure(.init(message: "")))
        #expect(http.gets.isEmpty)
        #expect(await uploader.test(printer: linked) == .success(.init(description: "")))
        #expect(http.gets.single?.0 == "https://app.obico.io/api/v1/version/")
        #expect(http.gets.single?.1["Authorization"] == "Bearer abc")

        #expect(await uploader.printers(printer: linked) == .success(.init(printers: ["Prusa [12]", "Voron [13]"])))

        let outcome = await uploader.upload(printer: linked, gcode: try gcode(), name: "cube.gcode", startPrint: true)
        #expect(outcome == .success(.init(path: "cube.gcode")))
        let post = try #require(http.posts.single)
        #expect(post.0 == "https://app.obico.io/api/v1/g_code_files/")
        // The desktop sends printhost_port as it keeps it, "Name [id]".
        #expect(post.1 == ["print": "true", "path": "", "printer_id": "Voron [13]", "filename": "cube.gcode"])
    }

    @Test func theDialogBuildsObicosPagesFromTheServerAndThePrinter() {
        #expect(
            ObicoHost.loginUrl(host: "https://app.obico.io")
                == "https://app.obico.io/o/authorize?response_type=token&client_id=OrcaSlicer&hide_navbar=true"
        )
        #expect(ObicoHost.url(host: "obico.local", path: "api/v1/version/") == "http://obico.local/api/v1/version/")
        #expect(ObicoHost.webUi(host: "https://app.obico.io", port: "Voron [13]") == "https://app.obico.io/printers/13/control")
        #expect(ObicoHost.webUi(host: "https://app.obico.io", port: "Voron") == "")
    }

    @Test func simplyPrintsCodeChallengeIsRFC7636s() {
        // RFC 7636, appendix B.
        #expect(SimplyPrint.codeChallenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(SimplyPrint.urlEncode([("import", "tmp:ab-1"), ("filename", "my cube.gcode")]) == "import=tmp%3Aab-1&filename=my%20cube.gcode")
    }

    @Test func simplyPrintRefreshesARefusedTokenAndOpensItsPanelToImportTheUpload() async throws {
        let credentials = try File.createTempFile("simplyprint", ".json")
        defer { credentials.delete() }
        let http = CloudHttp(
            answers: [
                "oauth2/Token": #"{"access_token":"new","refresh_token":"r2"}"#,
                "api/files/TempUpload": #"{"uuid":"ab-1"}"#,
            ]
        )
        let uploader = PrintHostUploader(http: http, simplyPrintCredentials: credentials)
        let printer = PhysicalPrinter(name: "Test", settings: ModelSettings(["host_type": "simplyprint", "print_host": "https://simplyprint.io/panel"]))

        // Without a login there is nothing to test, and the upload says so.
        credentials.delete()
        #expect(await uploader.test(printer: printer) == .failure(.init(message: "")))
        #expect(!uploader.isLoggedIn(printer: printer))

        try credentials.writeText(#"{"access_token":"old","refresh_token":"r1"}"#)
        http.refused = "old"
        #expect(await uploader.test(printer: printer) == .success(.init(description: "")))
        #expect(http.gets.map { $0.1["Authorization"] } == ["Bearer old", "Bearer new"])
        #expect(http.forms.single?.1 == ["grant_type": "refresh_token", "client_id": "simplyprintorcaslicer", "refresh_token": "r1"])
        #expect(try credentials.readText().contains("\"new\""))

        let outcome = await uploader.upload(printer: printer, gcode: try gcode(), name: "cube.gcode", startPrint: false)
        #expect(outcome == .success(.init(path: "cube.gcode", openUrl: "https://simplyprint.io/panel?import=tmp%3Aab-1&filename=cube.gcode")))
        #expect(http.posts.single?.0 == "https://simplyprint.io/api/files/TempUpload")

        uploader.logOut(printer: printer)
        #expect(!credentials.exists())
    }

    @Test(.timeLimit(.minutes(1))) func simplyPrintsLoginWaitsForTheBrowserAtItsCallbackAndKeepsTheTokens() async throws {
        let credentials = try File.createTempFile("simplyprint", ".json")
        credentials.delete()
        defer { credentials.delete() }
        let http = CloudHttp(answers: ["oauth2/Token": #"{"access_token":"a1","refresh_token":"r1"}"#])
        let port = try freePort()
        let simplyPrint = SimplyPrint(http: http, credentials: credentials, callbackPort: port)
        let browser = Mutex<Task<String?, Never>?>(nil)

        let outcome = try await simplyPrint.login { page in
            // The browser comes back with the state of the page it was sent to.
            let state = OAuthCallbackServer.urlParam((try? urlDecoderDecode(page)) ?? page, "state")
            let visit = Task.detached { () -> String? in
                try? await Task.sleep(for: .milliseconds(300))
                return NetworkPrintHostTests.location(of: "http://127.0.0.1:\(port)/callback?code=c0de&state=\(state)")
            }
            browser.withLock { $0 = visit }
        }
        // browser?.join()
        let location = await browser.withLock { $0 }?.value

        #expect(outcome == .success)
        #expect(location == "https://simplyprint.io/login-success")
        let exchange = try #require(http.forms.single)
        #expect(exchange.0 == "https://api.simplyprint.io/oauth2/Token")
        #expect(exchange.1["grant_type"] == "authorization_code")
        #expect(exchange.1["code"] == "c0de")
        #expect(simplyPrint.isLoggedIn())
    }

    @Test func threeDPrinterOSLogsInWithATokenTheBrowserConfirmsAndKeepsTheSession() async throws {
        let credentials = try File.createTempFile("3dprinteros", ".json")
        credentials.delete()
        defer { credentials.delete() }
        let http = CloudHttp(answers: ["generate_login_token": #"{"result":true,"message":"t0k"}"#, "check_session": #"{"result":true}"#])
        // The cloud has no session for the token until the browser confirms it.
        http.queue(
            "login_with_token",
            [#"{"result":true,"message":"wait"}"#, #"{"result":true,"message":{"session":"s1","email":"me@example.com"}}"#]
        )
        let uploader = PrintHostUploader(http: http, printer3dOsCredentials: credentials, printer3dOsRetryMillis: 0)
        let printer = printer3dOs()
        let pages = Mutex<[String]>([])

        #expect(try await uploader.cloudLogin(printer: printer) { page in pages.withLock { $0.append(page) } } == .success)
        #expect(pages.withLock { $0 } == ["https://cloud.3dprinteros.com/noauth/apiglobal_login_with_token/t0k"])
        #expect(
            http.sent.map { "\($0.0) \($0.1)" } == [
                "https://cloud.3dprinteros.com/apiglobal/generate_login_token app_type=plugin&app_name=OrcaSlicer",
                "https://cloud.3dprinteros.com/apiglobal/login_with_token token=t0k",
                "https://cloud.3dprinteros.com/apiglobal/login_with_token token=t0k",
            ]
        )
        #expect(uploader.isLoggedIn(printer: printer))

        // The test sends the session kept and names the account.
        http.clearSent()
        #expect(await uploader.test(printer: printer) == .success(.init(description: "me@example.com")))
        #expect(http.sent.single?.1 == "session=s1")

        uploader.logOut(printer: printer)
        #expect(!credentials.exists())
    }

    @Test func threeDPrinterOSGivesUpOnATokenAfterTenAnswersWithoutASession() async throws {
        let http = CloudHttp(
            answers: ["generate_login_token": #"{"result":true,"message":"t0k"}"#, "login_with_token": #"{"result":true,"message":"wait"}"#]
        )
        let credentials = try File.createTempFile("3dprinteros", ".json")
        credentials.delete()
        defer { credentials.delete() }
        let uploader = PrintHostUploader(http: http, printer3dOsCredentials: credentials, printer3dOsRetryMillis: 0)

        // TokenAuthDialog stops at its tenth answer, which login() cannot read a session from.
        let outcome = try await uploader.cloudLogin(printer: printer3dOs()) { _ in }
        #expect(outcome == .failure(.init(message: "Could not parse server response.")))
        #expect(http.sent.filter { $0.0.hasSuffix("login_with_token") }.count == 10)
        #expect(!credentials.exists())
    }

    @Test func threeDPrinterOSUploadsIntoTheProjectAndPrinterTypeChosenAndOpensItsQuickPrint() async throws {
        let credentials = try File.createTempFile("3dprinteros", ".json")
        defer { credentials.delete() }
        try credentials.writeText(#"{"session":"s1","email":"me@example.com"}"#)
        let http = CloudHttp(
            answers: [
                "check_session": #"{"result":true}"#,
                "get_projects": #"{"result":true,"message":[{"id":"5","name":"Box"}]}"#,
                "get_printer_types": #"{"result":true,"message":[{"id":"9","description":"Creality K2 Plus"},{"id":"10","description":"Creality K1"}]}"#,
                "apiglobal/upload": #"{"result":true,"message":{"file_id":"77"}}"#,
            ]
        )
        let uploader = PrintHostUploader(http: http, printer3dOsCredentials: credentials)
        let printer = printer3dOs(model: "Creality K1")

        guard case .success(let lists) = await uploader.printer3dOsLists(printer: printer) else {
            Issue.record("3DPrinterOS's lists failed")
            return
        }
        #expect(http.sent.last?.1 == "session=s1&description=Creality%20K1&software_version=OrcaSlicer")
        #expect(lists.projects == [CloudProject(id: "5", name: "Box")])
        // Several types: the one of the model is chosen, and the dialog still asks to check it.
        #expect(lists.initialPrinterType(printerModel: printer.printerModel) == 1)
        #expect(lists.asksForPrinterType)
        #expect(lists.choice(project: "Box", printerType: lists.printerTypes[1]) == Printer3dOsChoice(projectId: "5", projectName: "Box", printerTypeId: "10"))
        #expect(lists.choice(project: "Shelf", printerType: lists.printerTypes[0]) == Printer3dOsChoice(projectId: "", projectName: "Shelf", printerTypeId: "9"))

        http.clearSent()
        let outcome = await uploader.upload(
            printer: printer,
            gcode: try gcode(),
            name: "cube.gcode",
            startPrint: true,
            options: PrintOptions(printer3dOs: lists.choice(project: "Shelf", printerType: lists.printerTypes[0]))
        )
        #expect(outcome == .success(.init(path: "cube.gcode", openUrl: "https://cloud.3dprinteros.com/quickprint?file_id=77")))
        #expect(
            http.posts.single?.1 == [
                "session": "s1",
                "upload_type_id": "7",
                "upload_soft_name": "OrcaSlicer",
                "zip": "false",
                "project_name": "Shelf",
                "project_color": "grey",
            ]
        )
        #expect(http.sent.single?.0 == "https://cloud.3dprinteros.com/apiglobal/file_update")
        #expect(http.sent.single?.1 == "session=s1&updates[77][ptype]=9&updates[77][gtype]=OrcaSlicer&updates[77][zip]=false")
    }

    private func printer3dOs(model: String = "") -> PhysicalPrinter {
        PhysicalPrinter(
            name: "Test",
            settings: ModelSettings(["host_type": "3dprinteros", "print_host": "https://cloud.3dprinteros.com", "printer_model": model])
        )
    }

    private func obico(token: String, port: String = "") -> PhysicalPrinter {
        PhysicalPrinter(
            name: "Test",
            settings: ModelSettings(["host_type": "obico", "print_host": "https://app.obico.io", "printhost_apikey": token, "printhost_port": port])
        )
    }

    private func gcode() throws -> File {
        let file = try File.createTempFile("orcinus", ".gcode")
        try file.writeText("G1 X0\n")
        return file
    }
}

private final class CloudHttp: HttpClient, @unchecked Sendable {
    private let answers: LinkedHashMap<String, String>
    private let lock = NSLock()
    private var _gets: [(String, LinkedHashMap<String, String>)] = []
    private var _posts: [(String, LinkedHashMap<String, String>)] = []
    /// The forms 3DPrinterOS posted, and the answers its endpoints give in turn before the usual one.
    private var _sent: [(String, String)] = []
    private var queued: [String: [String]] = [:]
    private var _forms: [(String, LinkedHashMap<String, String>)] = []
    private var _refused: String?

    init(answers: LinkedHashMap<String, String> = [:]) {
        self.answers = answers
    }

    var gets: [(String, LinkedHashMap<String, String>)] { lock.withLock { _gets } }
    var posts: [(String, LinkedHashMap<String, String>)] { lock.withLock { _posts } }
    var sent: [(String, String)] { lock.withLock { _sent } }
    var forms: [(String, LinkedHashMap<String, String>)] { lock.withLock { _forms } }

    /// A token the server no longer takes is answered 401.
    var refused: String? {
        get { lock.withLock { _refused } }
        set { lock.withLock { _refused = newValue } }
    }

    func queue(_ endpoint: String, _ answers: [String]) { lock.withLock { queued[endpoint] = answers } }

    func clearSent() { lock.withLock { _sent.removeAll() } }

    private func answer(_ url: String) -> Result<String, any Error> {
        .success(answers.first { url.hasSuffix($0.key) }?.value ?? "{}")
    }

    func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
        lock.withLock { _gets.append((url, headers)) }
        if let refused, headers["Authorization"] == "Bearer \(refused)" { return .failure(HttpStatusException(status: 401, body: "", message: "HTTP 401")) }
        return answer(url)
    }

    func postMultipart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        lock.withLock { _posts.append((url, fields)) }
        return answer(url)
    }

    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        answer(url)
    }

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error> { answer(url) }

    func postMultipartPart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        offset: Int64,
        length: Int64,
        onProgress: HttpProgress?
    ) async -> Result<String, any Error> {
        answer(url)
    }

    func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error> {
        let next: String? = lock.withLock {
            _sent.append((url, String(decoding: body, as: UTF8.self)))
            guard let key = queued.keys.first(where: { url.hasSuffix($0) }), var waiting = queued[key], !waiting.isEmpty else { return nil }
            let first = waiting.removeFirst()
            queued[key] = waiting
            return first
        }
        if let next { return .success(next) }
        return answer(url)
    }

    func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error> {
        lock.withLock { _forms.append((url, fields)) }
        return answer(url)
    }
}
