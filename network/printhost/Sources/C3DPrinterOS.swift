// Port of :network:printhost C3DPrinterOS.kt of the Android version.

import CoreModel
import Foundation

/// OrcaSlicer's 3DPrinterOS host (3DPrinterOS.cpp): the cloud's apiglobal
/// forms with the session of a login kept in 3dprinteros_api_cred.json
/// ([credentials]) — not the preset's key, which the host never reads. The
/// login is a token the browser confirms while the app asks the cloud for its
/// session (TokenAuthDialog); an upload names the cloud's printer type and,
/// for a project file, its project, and a print opens the cloud's quick print
/// in the browser.
final class C3DPrinterOS: Sendable {
    private let http: any HttpClient
    private let credentials: File?
    private let retryDelayMillis: Int64

    init(http: any HttpClient, credentials: File?, retryDelayMillis: Int64 = C3DPrinterOS.retryDelayMillis) {
        self.http = http
        self.credentials = credentials
        self.retryDelayMillis = retryDelayMillis
    }

    /// is_logged_in(): a session is kept.
    func isLoggedIn() -> Bool { session() != nil }

    /// log_out()
    func logOut() {
        credentials?.delete()
    }

    /// test(): check_session, and the account's email the dialog names ([PrintHostTestOutcome.Success.description]).
    func test(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        let (session, email) = session() ?? ("", "")
        let answer = await sendForm(printer, "apiglobal/check_session", "session=\(session)")
        switch Self.bool(answer, "result") {
        case true?: return .success(.init(description: email))
        case false?: return .failure(.init(message: Self.string(answer, "message") ?? Self.unreadable))
        case nil: return .failure(.init(message: Self.unreadable))
        }
    }

    /// login(): a login token from generate_login_token, the page that confirms
    /// it opened in the browser ([openPage]), and TokenAuthDialog's last answer
    /// read for the session, which is kept with the account's email.
    func login(_ printer: PhysicalPrinter, _ openPage: @Sendable (String) -> Void) async -> CloudLoginOutcome {
        let generated = await sendForm(printer, "apiglobal/generate_login_token", "app_type=plugin&app_name=" + SimplyPrint.escape("OrcaSlicer"))
        let token = Self.bool(generated, "result") == true ? Self.string(generated, "message") ?? "" : ""
        if token.isEmpty { return .failure(.init(message: "Error. Can't get api token for authorization")) }
        openPage(Self.url(printer.host, "noauth/apiglobal_login_with_token/\(token)"))
        let answer = await loginWithToken(printer, token)
        guard let result = Self.bool(answer, "result") else { return .failure(.init(message: Self.unreadable)) }
        if !result { return .failure(.init(message: Self.string(answer, "message") ?? Self.unreadable)) }
        let message = answer["message"] as? JsonObject
        guard let session = Self.string(message, "session"), let email = Self.string(message, "email") else {
            return .failure(.init(message: Self.unreadable))
        }
        return save(session, email) ? .success : .failure(.init(message: "Error saving session to file"))
    }

    /// TokenAuthDialog: login_with_token asked until the cloud answers with a
    /// session, says no, or has been asked ten times, half a second apart; its
    /// last answer. Every error says "HTTP error: <status>", 0 without one.
    private func loginWithToken(_ printer: PhysicalPrinter, _ token: String) async -> JsonObject {
        var attempt = 0
        while true {
            attempt += 1
            let answer = await sendForm(printer, "apiglobal/login_with_token", "token=\(token)", httpErrors: true, maxMillis: Self.loginTokenMaxMillis)
            let hasSession = (answer["message"] as? JsonObject)?.containsKey("session") == true
            if Self.bool(answer, "result") != true || hasSession || attempt >= Self.maxRetries { return answer }
            // Kotlin's delay() ends a cancelled login with its CancellationException.
            guard await delay(retryDelayMillis) else { return answer }
        }
    }

    /// upload()'s first half: the session is checked, and the cloud's projects
    /// and printer types (asked for the ones of the printer's model) are read
    /// for UploadOptionsDialog.
    func lists(_ printer: PhysicalPrinter) async -> Printer3dOsListsOutcome {
        let tested = await test(printer)
        if case .failure(let failure) = tested { return .failure(.init(message: failure.message)) }
        let session = session()?.0 ?? ""
        let projects = await sendForm(printer, "apiglobal/get_projects", "session=\(session)")
        var query = "session=\(session)"
        if !printer.printerModel.isEmpty {
            query += "&description=" + SimplyPrint.escape(printer.printerModel)
            query += "&software_version=" + SimplyPrint.escape("OrcaSlicer")
        }
        let types = await sendForm(printer, "apiglobal/get_printer_types", query)
        do {
            return .success(
                .init(
                    projects: try Self.requireBool(projects, "result")
                        ? try Self.array(projects, "message").map { CloudProject(id: try Self.field($0, "id"), name: try Self.field($0, "name")) }
                        : [],
                    printerTypes: try Self.requireBool(types, "result")
                        ? try Self.array(types, "message").map { CloudPrinterType(id: try Self.field($0, "id"), description: try Self.field($0, "description")) }
                        : []
                )
            )
        } catch {
            return .failure(.init(message: Self.unreadable))
        }
    }

    /// upload()'s second half, after UploadOptionsDialog: the file posted to
    /// apiglobal/upload (into the project chosen, or a new grey one of the
    /// name typed), its printer type set with file_update, and for a print the
    /// cloud's quick print opened.
    func upload(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ choice: Printer3dOsChoice?,
        _ onProgress: HttpProgress?,
        /// use_3mf: the cloud gets a .gcode.3mf, which its quick print does not open.
        use3mf: Bool = false
    ) async -> PrintHostUploadOutcome {
        // 3DPrinterOS::set_auth(): the printer's HTTPS CA file.
        let http = printer.caFile.isEmpty ? self.http : self.http.withCaFile(printer.caFile)
        // The dialog was not shown, or was cancelled.
        guard let choice else { return .failure(.init(message: "Canceled")) }
        let session = session()?.0 ?? ""
        var fields: LinkedHashMap<String, String> = ["session": session, "upload_type_id": "7", "upload_soft_name": "OrcaSlicer", "zip": "false"]
        if !choice.projectId.isEmpty {
            fields["project_id"] = choice.projectId
        } else if !choice.projectName.isEmpty {
            fields["project_name"] = choice.projectName
            fields["project_color"] = "grey"
        }
        let body: String
        switch await http.postMultipart(
            url: Self.url(printer.host, "apiglobal/upload"),
            headers: [:],
            fields: fields,
            fileField: "file",
            fileName: name,
            file: gcode,
            onProgress: onProgress
        ) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(.init(message: error.message.orEmpty))
        }
        guard let answer = Self.parse(body) else { return .failure(.init(message: "Could not parse server response")) }
        let fileId: String
        switch Self.bool(answer, "result") {
        case true?:
            guard let id = Self.string(answer["message"] as? JsonObject, "file_id") else { return .failure(.init(message: "Error during file upload")) }
            fileId = id
        case false?: return .failure(.init(message: Self.string(answer, "message") ?? "Error during file upload"))
        case nil: return .failure(.init(message: "Error during file upload"))
        }
        // set printer type for uploaded gcode; the desktop only logs a failure.
        _ = await sendForm(
            printer,
            "apiglobal/file_update",
            "session=\(session)&updates[\(fileId)][ptype]=\(choice.printerTypeId)&updates[\(fileId)][gtype]=" +
                SimplyPrint.escape("OrcaSlicer") + "&updates[\(fileId)][zip]=false"
        )
        return .success(.init(path: name, openUrl: startPrint && !use3mf ? Self.url(printer.host, "quickprint?file_id=\(fileId)") : nil))
    }

    /// send_form(): the body as a form post; an answer that is not JSON, or an
    /// error, becomes {"result": false, "message": ...}.
    private func sendForm(
        _ printer: PhysicalPrinter,
        _ endpoint: String,
        _ body: String,
        httpErrors: Bool = false,
        /// Http::timeout_max() of the request; 0 for none.
        maxMillis: Int = 0
    ) async -> JsonObject {
        // 3DPrinterOS::set_auth(): the printer's HTTPS CA file.
        var http = printer.caFile.isEmpty ? self.http : self.http.withCaFile(printer.caFile)
        if maxMillis > 0 { http = http.withTimeouts(connectMillis: UrlConnectionHttpClient.defaultTimeoutConnectMillis, maxMillis: maxMillis) }
        let answer = await http.sendBytes(
            url: Self.url(printer.host, endpoint),
            method: "POST",
            headers: ["Content-Type": "application/x-www-form-urlencoded"],
            body: Data(body.utf8)
        )
        let text: String
        switch answer {
        case .success(let received): text = received
        case .failure(let error):
            let status = (error as? HttpStatusException)?.status
            let message = httpErrors ? "HTTP error: \(status ?? 0)" : error.message.orEmpty
            return buildJsonObject {
                $0.put("result", false)
                $0.put("message", message)
            }
        }
        return Self.parse(text) ?? buildJsonObject {
            $0.put("result", false)
            $0.put("message", "Could not parse server response")
        }
    }

    /// load_api_session(): the session and the email, when both are kept.
    private func session() -> (String, String)? {
        guard let file = credentials, file.isFile else { return nil }
        let root = Self.parse((try? file.readText()) ?? "")
        let session = (root?["session"] as? JsonPrimitive)?.content
        let email = (root?["email"] as? JsonPrimitive)?.content
        guard let session, let email else {
            // remove corrupted file to avoid repeated failures
            file.delete()
            return nil
        }
        return (session, email)
    }

    /// save_api_session(): written aside first, then put in place.
    private func save(_ session: String, _ email: String) -> Bool {
        guard let target = credentials else { return false }
        do {
            let temp = File(target.path + ".tmp")
            try temp.writeText(
                buildJsonObject {
                    $0.put("session", session)
                    $0.put("email", email)
                }.toString()
            )
            if !temp.renameTo(target) {
                target.delete()
                if !temp.renameTo(target) { return false }
            }
            return true
        } catch {
            return false
        }
    }

    static let maxRetries = 10
    static let retryDelayMillis: Int64 = 500

    /// TokenAuthDialog's login_with_token: timeout_max(60).
    private static let loginTokenMaxMillis = 60_000
    private static let unreadable = "Could not parse server response."

    /// make_url(): https:// in front of an address without a scheme.
    static func url(_ host: String, _ path: String) -> String {
        if host.hasPrefix("http://") || host.hasPrefix("https://") { return host.hasSuffix("/") ? host + path : "\(host)/\(path)" }
        return "https://\(host)/\(path)"
    }

    private static func parse(_ body: String) -> JsonObject? { (try? Json.parseToJsonElement(body)) as? JsonObject }

    private static func bool(_ object: JsonObject?, _ key: String) -> Bool? {
        (object?[key] as? JsonPrimitive).map { $0.booleanOrNull ?? ($0.content == "true") }
    }

    private static func string(_ object: JsonObject?, _ key: String) -> String? { (object?[key] as? JsonPrimitive)?.content }

    /// ptree's get<bool>(): an answer without it cannot be read.
    private static func requireBool(_ object: JsonObject, _ key: String) throws -> Bool {
        guard let value = bool(object, key) else { throw IllegalStateException(key) }
        return value
    }

    private static func array(_ object: JsonObject?, _ key: String) throws -> [JsonObject] {
        guard let array = object?[key] as? JsonArray else { throw IllegalStateException(key) }
        return try array.map { element in
            guard let item = element as? JsonObject else { throw IllegalStateException(key) }
            return item
        }
    }

    private static func field(_ object: JsonObject, _ key: String) throws -> String {
        guard let value = (object[key] as? JsonPrimitive)?.content else { throw IllegalStateException(key) }
        return value
    }
}
