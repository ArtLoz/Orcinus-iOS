// Port of :network:printhost PrintHostUploader.kt of the Android version.

import CoreModel
import Foundation

/// PrintHost::upload of the desktop app: the G-code is sent to the printer's
/// host, and the host is asked to start printing it when the user wants that.
///
/// OrcaSlicer builds these requests with libcurl in its GUI layer, which the
/// engine does not hold, so the requests are built here from the same fields:
/// OctoPrint posts to api/files/local, Moonraker to server/files/upload and then
/// to printer/print/start, and Creality's firmware (CrealityPrint) takes the file
/// at upload/<name> and starts it over its WebSocket, feeding every filament
/// from the slot of its material boxes the user chose; an MKS board takes the
/// file over http and prints it with G-code on its TCP console. Most hosts are
/// tested before the file goes, as their upload() does, and a failed test is
/// the upload's error.
public final class PrintHostUploader: Sendable {
    private let http: any HttpClient
    private let webSocket: any WebSocketClient
    private let console: any ConsoleClient
    /// MKS::start_print(): the board does not take G-code right after an upload.
    private let mksStartDelayMillis: Int64
    /// ESP3D::start_print(): the same pause, since the board locks its serial during the transfer.
    private let esp3dStartDelayMillis: Int64
    private let simplyPrint: SimplyPrint
    private let printer3dOs: C3DPrinterOS
    private let flashforge: Flashforge
    private let elegoo: ElegooLink

    public init(
        http: any HttpClient = UrlConnectionHttpClient(),
        webSocket: any WebSocketClient = URLSessionWebSocketClient(),
        console: any ConsoleClient = TcpConsole(),
        /// MKS::start_print(): the board does not take G-code right after an upload.
        mksStartDelayMillis: Int64 = PrintHostUploader.mksStartDelayMillis,
        /// ESP3D::start_print(): the same pause, since the board locks its serial during the transfer.
        esp3dStartDelayMillis: Int64 = PrintHostUploader.esp3dStartDelayMillis,
        /// Flashforge's serial console waits this long before it saves the file.
        flashforgeSaveDelayMillis: Int64 = PrintHostUploader.flashforgeSaveDelayMillis,
        /// A Centauri is given this long before its status is asked and the print started.
        elegooStartDelayMillis: Int64 = PrintHostUploader.elegooStartDelayMillis,
        /// simplyprint_oauth.json: where SimplyPrint's login is kept; none keeps no login.
        simplyPrintCredentials: File? = nil,
        /// 3dprinteros_api_cred.json: where 3DPrinterOS's session is kept.
        printer3dOsCredentials: File? = nil,
        /// TokenAuthDialog's pause before it asks the cloud for the session again.
        printer3dOsRetryMillis: Int64 = PrintHostUploader.printer3dOsRetryMillis
    ) {
        self.http = http
        self.webSocket = webSocket
        self.console = console
        self.mksStartDelayMillis = mksStartDelayMillis
        self.esp3dStartDelayMillis = esp3dStartDelayMillis
        simplyPrint = SimplyPrint(http: http, credentials: simplyPrintCredentials)
        printer3dOs = C3DPrinterOS(http: http, credentials: printer3dOsCredentials, retryDelayMillis: printer3dOsRetryMillis)
        flashforge = Flashforge(http: http, console: console, saveDelayMillis: flashforgeSaveDelayMillis)
        elegoo = ElegooLink(http: http, webSocket: webSocket, startDelayMillis: elegooStartDelayMillis)
    }

    /// The hosts' set_auth(): OctoPrint and the hosts built on it, Moonraker,
    /// Repetier, CrealityPrint and Obico trust the printer's HTTPS CA file
    /// (printhost_cafile) when it has one.
    private func httpFor(_ printer: PhysicalPrinter) -> any HttpClient {
        if !printer.caFile.isEmpty, let type = printer.hostType, Self.caFileHosts.contains(type) { return http.withCaFile(printer.caFile) }
        return http
    }

    /// [printer] is where it goes, [gcode] what is sent, [name] the upload path
    /// of PrintHostSendDialog ("folder/plate.gcode"; each host takes its folder
    /// and its file name as Orca's does), and [startPrint] whether printing
    /// starts at once.
    public func upload(
        printer: PhysicalPrinter,
        gcode: File,
        name: String,
        startPrint: Bool,
        /// What a printer with material boxes is told besides (CrealityPrintHostSendDialog).
        options: PrintOptions = PrintOptions(),
        /// Http::on_progress: how much of the file has gone out.
        onProgress: HttpProgress? = nil
    ) async -> PrintHostUploadOutcome {
        guard let type = printer.hostType else { return .failure(.init(message: "The printer has no host the app can send to")) }
        if printer.host.isBlank { return .failure(.init(message: "The printer has no address")) }
        if !gcode.isFile { return .failure(.init(message: "The G-code file is gone")) }
        // upload_path.filename(): the hosts that store the file by its name alone.
        let fileName = Self.fileNameOf(name)
        switch type {
        case .octoprint:
            return await uploadToOctoPrint(printer, Self.octoprintVersion, gcode, name, startPrint, onProgress, plateIndex: options.plateIndex)
        case .moonraker:
            return await uploadToMoonraker(printer, gcode, fileName, startPrint, options.storage, onProgress, plateIndex: options.plateIndex)
        case .crealityPrint:
            return await uploadToCreality(printer, gcode, name, startPrint, options, onProgress)
        case .prusaLink:
            return await uploadToPrusaLink(printer, gcode, name, startPrint, options.storage, onProgress, connect: false)
        case .prusaConnect:
            return await uploadToPrusaLink(printer, gcode, name, startPrint, options.storage, onProgress, connect: true)
        case .mks:
            return await uploadToMks(printer, gcode, name, startPrint, onProgress)
        case .duet:
            return await uploadToDuet(printer, gcode, name, startPrint, onProgress)
        case .repetier:
            return await uploadToRepetier(printer, gcode, fileName, startPrint, options.group, onProgress)
        // AstroBox::upload(): OctoPrint's request, after its own test, without a plate.
        case .astrobox:
            return await uploadToOctoPrint(printer, Self.astroboxVersion, gcode, name, startPrint, onProgress)
        case .esp3d:
            return await uploadToEsp3d(printer, gcode, name, startPrint, onProgress)
        case .flashair:
            return await uploadToFlashAir(printer, gcode, name, onProgress)
        case .flashforge:
            return await flashforge.upload(printer, gcode, fileName, startPrint, options.flashforge)
        // ElegooLink: OctoPrint's upload_inner_with_host() for a printer other than a Centauri.
        case .elegooLink:
            if printer.elegooKind == .other {
                return await uploadToOctoPrint(printer, Self.elegooVersion, gcode, name, startPrint, onProgress, plateIndex: options.plateIndex)
            }
            return await elegoo.upload(printer, gcode, fileName, startPrint && printer.canStartPrint, options.elegoo, onProgress)
        case .obico:
            return await uploadToObico(printer, gcode, name, startPrint, onProgress)
        case .simplyprint:
            return await simplyPrint.upload(gcode, fileName, onProgress)
        case .printer3dOs:
            return await printer3dOs.upload(printer, gcode, fileName, startPrint, options.printer3dOs, onProgress, use3mf: options.use3mf)
        }
    }

    /// PrintHost::test(): the host is asked what it is, so the dialog can say
    /// whether the address and the key are right before anything is sent.
    /// OctoPrint answers api/version, Moonraker server/info, and Creality's
    /// firmware info; each answer also has to look like that host's answer.
    public func test(printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        guard let type = printer.hostType else { return .failure(.init(message: "The printer has no host the app can send to")) }
        if printer.host.isBlank { return .failure(.init(message: "The printer has no address")) }
        switch type {
        case .octoprint: return await versionTest(printer, Self.octoprintVersion).outcome
        case .moonraker: return await moonrakerTest(printer)
        case .crealityPrint: return await crealityTest(printer)
        // PrusaLink::test(): PrusaLink or an OctoPrint firmware; the login
        // goes as a key or as a digest. PrusaConnect answers the same.
        case .prusaLink, .prusaConnect: return await versionTest(printer, Self.prusalinkVersion).outcome
        // MKS::test(): the board's console answers M105.
        case .mks:
            return await console.run(host: printer.host, port: Self.mksConsolePort, messages: [SerialMessage(message: "M105")]).fold(
                onSuccess: { .success(.init(description: "")) },
                onFailure: { .failure(.init(message: $0.message.orEmpty)) }
            )
        case .astrobox: return await versionTest(printer, Self.astroboxVersion).outcome
        // Duet::test(): connecting is the test, and the board is let go again.
        case .duet:
            let connected = await duetConnect(printer)
            guard let connection = connected.connection else { return testFailure(connected.error) }
            await duetDisconnect(printer, connection)
            return .success(.init(description: connection.name))
        case .repetier: return await repetierTest(printer)
        // ESP3D::test(): any answer to M105 means the board is there.
        case .esp3d:
            return await http.get(url: Self.makeUrl(printer.host, "command?plain=" + Self.urlEncoded("M105")), headers: [:]).fold(
                onSuccess: { _ in .success(.init(description: "")) },
                onFailure: { testFailure($0) }
            )
        case .flashair: return await flashAirTest(printer)
        case .flashforge: return await flashforge.test(printer)
        // ElegooLink::test(): OctoPrint's test, whose version text any Elegoo firmware passes, or a Centauri's own.
        case .elegooLink:
            if printer.elegooKind == .other { return await versionTest(printer, Self.elegooVersion).outcome }
            return await elegoo.test(printer)
        case .obico: return await obicoTest(printer)
        case .simplyprint: return await simplyPrint.test()
        case .printer3dOs: return await printer3dOs.test(printer)
        }
    }

    /// The Test button's login of a cloud host that logs in outside the app:
    /// SimplyPrint's OAuthDialog, which [openPage] opens the login page of.
    ///
    /// iOS: SimplyPrint's callback server throws what Kotlin's throws (its
    /// port taken, the browser gone while it answers).
    public func cloudLogin(printer: PhysicalPrinter, openPage: @escaping @Sendable (String) -> Void) async throws -> CloudLoginOutcome {
        switch printer.hostType {
        case .simplyprint: try await simplyPrint.login(openPage)
        case .printer3dOs: await printer3dOs.login(printer, openPage)
        default: .failure(.init(message: ""))
        }
    }

    /// 3DPrinterOS's session check and the lists of its UploadOptionsDialog.
    public func printer3dOsLists(printer: PhysicalPrinter) async -> Printer3dOsListsOutcome { await printer3dOs.lists(printer) }

    /// is_logged_in(): whether the cloud host keeps a login, which the dialog offers to log out of.
    public func isLoggedIn(printer: PhysicalPrinter) -> Bool {
        switch printer.hostType {
        case .simplyprint: simplyPrint.isLoggedIn()
        case .printer3dOs: printer3dOs.isLoggedIn()
        default: false
        }
    }

    /// log_out()
    public func logOut(printer: PhysicalPrinter) {
        if printer.hostType == .simplyprint { simplyPrint.logOut() }
        if printer.hostType == .printer3dOs { printer3dOs.logOut() }
    }

    /// ElegooLink::get_sn() when [lookUp] is false: the serial number of a
    /// Centauri Carbon 2 the app already knows; with [lookUp], as
    /// get_print_host_webui() does, it is asked of the printer when unknown.
    /// Empty for any other printer.
    public func serialNumber(printer: PhysicalPrinter, lookUp: Bool) async -> String {
        if printer.hostType != .elegooLink { return "" }
        return lookUp ? await elegoo.serialNumber(printer) : elegoo.knownSerialNumber(printer)
    }

    /// Flashforge::fetch_material_slots(): the slots of a Flashforge printer's
    /// material station, which the send dialog maps the filaments to.
    public func flashforgeSlots(printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome { await flashforge.materialSlots(printer) }

    /// Repetier::get_printers(): the printers of the server, by the slug the
    /// upload goes to (printhost_port), which the dialog's Refresh button lists.
    public func printers(printer: PhysicalPrinter) async -> HostPrintersOutcome {
        let http = httpFor(printer)
        if printer.hostType == .obico { return await obicoPrinters(printer) }
        if printer.hostType != .repetier { return .success(.init(printers: [])) }
        let body: String
        switch await http.get(url: Self.makeUrl(printer.host, "printer/list"), headers: authHeaders(printer)) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(.init(message: english(formatError(error))))
        }
        guard let answer = (try? Json.parseToJsonElement(body)) as? JsonObject else {
            return .failure(.init(message: "Parsing of host response failed.\nMessage body: \"\(body)\""))
        }
        // iOS: an "error" that is no text is none, where Kotlin's jsonPrimitive throws.
        if let refused = (try? answer["error"]?.jsonPrimitive)?.contentOrNull { return .failure(.init(message: refused)) }
        do {
            let printers = try answer.getValue("data").jsonArray.map { try $0.jsonObject.getValue("slug").jsonPrimitive.content }
            return .success(.init(printers: printers))
        } catch {
            return .failure(.init(message: "Enumeration of host printers failed.\nMessage body: \"\(body)\""))
        }
    }

    /// Repetier::get_groups(): the model groups of the server's printer, "#"
    /// for its default group; none for another host or when the server does
    /// not answer.
    public func groups(printer: PhysicalPrinter) async -> [String] {
        if printer.hostType != .repetier { return [] }
        let http = httpFor(printer)
        guard let body = await http.postFields(
            url: Self.makeUrl(printer.host, "printer/api/" + printer.port),
            headers: authHeaders(printer),
            fields: ["a": "listModelGroups"]
        ).getOrNull() else { return [] }
        return (try? Json.parseToJsonElement(body).jsonObject.getValue("groupNames").jsonArray.map { try $0.jsonPrimitive.content }) ?? []
    }

    /// PrintHost::get_storage(): where the file can go. PrusaLink lists its
    /// storages (api/v1/storage) that are not read only and have free space,
    /// and fails the upload when it lists none (or cannot be reached at all);
    /// Moonraker lists its roots that can be written (server/files/roots). The
    /// other hosts have none, PrusaConnect among them (PrusaConnect::get_storage()).
    public func storage(printer: PhysicalPrinter) async -> HostStorageOutcome {
        switch printer.hostType {
        case .prusaLink: await prusaLinkStorage(printer)
        case .moonraker: await moonrakerRoots(printer)
        default: .success(.init(paths: [], names: []))
        }
    }

    private func prusaLinkStorage(_ printer: PhysicalPrinter) async -> HostStorageOutcome {
        let http = httpFor(printer)
        let headers = keyHeaders(printer).merging(["Accept-Language": Self.language()])
        let answer = await http.get(url: Self.makeUrl(printer.host, "api/v1/storage"), headers: headers, auth: login(printer))
        var errorMessage = ""
        // A printer that answers with an error may not have the endpoint, which is no error;
        // one that does not answer at all is.
        var res = true
        var storages: [PrusaLinkStorage] = []
        switch answer {
        case .success(let body):
            do {
                guard let list = try Json.parseToJsonElement(body).jsonObject["storage_list"]?.jsonArray else { throw IllegalStateException("no storage_list") }
                for item in list {
                    let entry = try item.jsonObject
                    guard let path = try entry["path"]?.jsonPrimitive.contentOrNull else { continue }
                    if try entry["available"]?.jsonPrimitive.booleanOrNull == false { continue }
                    // PrusaLink 0.7.0RC2 keeps read_only under "ro".
                    let readOnly = try entry["read_only"]?.jsonPrimitive.booleanOrNull ?? entry["ro"]?.jsonPrimitive.booleanOrNull ?? false
                    let space = try entry["free_space"]?.jsonPrimitive.contentOrNull.flatMap { Int64($0) } ?? 1
                    storages.append(PrusaLinkStorage(path: path, name: try entry["name"]?.jsonPrimitive.contentOrNull ?? "", readOnly: readOnly, freeSpace: space))
                }
            } catch {
                res = false
            }
        case .failure(let error):
            errorMessage = "\n\n" + (error.message ?? noAnswer)
            res = !(error is HttpStatusException)
        }
        let usable = storages.filter { !$0.readOnly && $0.freeSpace > 0 }
        if res && usable.isEmpty {
            if !storages.isEmpty {
                errorMessage = "\n\nStorages found: \n" + storages.map { ($0.readOnly ? "\($0.path) : read only" : "\($0.path) : no free space") + "\n" }.joined()
            }
            return .failure(.init(message: "Upload has failed. There is no suitable storage found at \(printer.host).\(errorMessage)"))
        }
        return .success(.init(paths: usable.map(\.path), names: usable.map(\.name)))
    }

    private struct PrusaLinkStorage {
        let path: String
        let name: String
        let readOnly: Bool
        let freeSpace: Int64
    }

    /// Moonraker::get_storage(): the roots whose permissions let a file in.
    private func moonrakerRoots(_ printer: PhysicalPrinter) async -> HostStorageOutcome {
        let http = httpFor(printer)
        guard let body = await http.get(url: Self.makeUrl(printer.host, "server/files/roots"), headers: authHeaders(printer)).getOrNull() else {
            return .success(.init(paths: [], names: []))
        }
        let roots: [String] = (try? {
            let result = try Json.parseToJsonElement(body).jsonObject["result"]?.jsonArray
            return try (result.map(Array.init) ?? []).compactMap { item -> String? in
                let entry = try item.jsonObject
                let root = try entry["name"]?.jsonPrimitive.contentOrNull ?? ""
                let permissions = try entry["permissions"]?.jsonPrimitive.contentOrNull ?? ""
                return !root.isEmpty && permissions.contains("w") ? root : nil
            }
        }()) ?? []
        return .success(.init(paths: roots, names: roots))
    }

    /// OctoPrint::validate_version_text() and its overrides: [valid] judges the "text" of api/version, [name] is the host's own.
    private struct VersionRule: Sendable {
        let name: String
        let valid: @Sendable (String?) -> Bool
    }

    /// What versionTest() found: the test's outcome and, when it passed, the answer.
    private struct VersionAnswer {
        let outcome: PrintHostTestOutcome
        var answer: JsonObject?
    }

    /// OctoPrint::test() and the hosts that took its API: api/version has to
    /// carry an "api" field and a text that names the host. An answer without
    /// "api" fails without a message, as Orca's does.
    private func versionTest(_ printer: PhysicalPrinter, _ rule: VersionRule) async -> VersionAnswer {
        let body: String
        switch await httpFor(printer).get(url: Self.makeUrl(printer.host, "api/version"), headers: keyHeaders(printer), auth: login(printer)) {
        case .success(let answer): body = answer
        case .failure(let error): return VersionAnswer(outcome: testFailure(error))
        }
        guard let version = Self.parseObject(body) else { return VersionAnswer(outcome: testFailure(orcaError(Self.unreadable))) }
        if version["api"] == nil { return VersionAnswer(outcome: .failure(.init(message: ""))) }
        let text = Self.string(version, "text")
        if !rule.valid(text) { return VersionAnswer(outcome: testFailure(orcaError(Self.mismatched, text ?? rule.name))) }
        return VersionAnswer(outcome: .success(.init(description: text ?? "")), answer: version)
    }

    /// Moonraker::test(): server/info has to carry result.klippy_state; the
    /// state itself does not matter.
    private func moonrakerTest(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        let body: String
        switch await httpFor(printer).get(url: Self.makeUrl(printer.host, "server/info"), headers: authHeaders(printer)) {
        case .success(let answer): body = answer
        case .failure(let error): return testFailure(error)
        }
        let answer: JsonElement
        do {
            answer = try Json.parseToJsonElement(body)
        } catch {
            return testFailure(orcaError("Could not parse Moonraker server response: %s", error.message.orEmpty))
        }
        guard let state = ((answer as? JsonObject)?["result"] as? JsonObject).flatMap({ Self.string($0, "klippy_state") }) else {
            return testFailure(orcaError("The host responded but it doesn't look like Moonraker (missing result.klippy_state)."))
        }
        return .success(.init(description: state))
    }

    /// CrealityPrint::test(): info within five seconds, whose model also says
    /// whether the printer prints from material boxes.
    private func crealityTest(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        let body: String
        switch await httpFor(printer).withTimeouts(connectMillis: UrlConnectionHttpClient.defaultTimeoutConnectMillis, maxMillis: Self.crealityTestMaxMillis)
            .get(url: Self.makeUrl(printer.host, "info"), headers: bearer(printer)) {
        case .success(let answer): body = answer
        case .failure(let error): return testFailure(error)
        }
        return .success(.init(description: Self.parseObject(body).flatMap { Self.string($0, "model") } ?? ""))
    }

    /// Repetier::test(): printer/info, whose "software" is the reliable name
    /// (validate_repetier()), since a Repetier server can be rebranded.
    private func repetierTest(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        let body: String
        switch await httpFor(printer).get(url: Self.makeUrl(printer.host, "printer/info"), headers: authHeaders(printer)) {
        case .success(let answer): body = answer
        case .failure(let error): return testFailure(error)
        }
        guard let info = Self.parseObject(body) else { return testFailure(orcaError(Self.unreadable)) }
        let software = Self.string(info, "software")
        let named = Self.string(info, "name")
        let ours = if let software { software == "Repetier-Server" } else { named == nil || named!.hasPrefix("Repetier") }
        if !ours { return testFailure(orcaError(Self.mismatched, software ?? named ?? "Repetier")) }
        return .success(.init(description: software ?? named ?? ""))
    }

    /// FlashAir::test(): op 118 answers 1 while uploads are allowed.
    private func flashAirTest(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        let body: String
        switch await http.get(url: Self.makeUrl(printer.host, "command.cgi?op=118"), headers: [:]) {
        case .success(let answer): body = answer
        case .failure(let error): return testFailure(error)
        }
        return body.hasPrefix("1") ? .success(.init(description: "")) : testFailure(orcaError("Upload not enabled on FlashAir card."))
    }

    /// CrealityPrintHostSendDialog::init(): the printer's model, which
    /// query_model() tests the printer for, and for a printer of the K2
    /// platform the slots of its material boxes and what is loaded in each
    /// (query_boxes_info()). An inactive CFS box is left out; the spool holder
    /// always prints. Boxes the printer does not report leave no slots, as the
    /// dialog then maps nothing.
    public func printerSlots(printer: PhysicalPrinter) async -> PrinterSlotsOutcome {
        if printer.hostType != .crealityPrint { return .success(.init(slots: [])) }
        let tested = await crealityTest(printer)
        let model = if case .success(let success) = tested { success.description } else { "" }
        if crealityMultiColorModels[model] == nil { return .success(.init(slots: [], model: model)) }
        let query = buildJsonObject {
            $0.put("method", "get")
            $0.putJsonObject("params") { $0.put("boxsInfo", 1) }
        }.toString()
        guard let answer = await webSocket.exchange(url: Self.crealitySocket(printer.host), messages: [query], expect: "boxsInfo").getOrNull() ?? nil else {
            return .success(.init(slots: [], model: model))
        }
        do {
            return .success(.init(slots: try Self.parseSlots(answer), model: model))
        } catch {
            // SerializationException and IllegalArgumentException.
            return .success(.init(slots: [], model: model))
        }
    }

    /// CrealityPrint::upload(): the printer is tested first, which also says
    /// what it is, since a K2 prints from its material boxes and takes the file
    /// without a folder; the file is posted to upload/<name>, and the print is
    /// started over the WebSocket.
    private func uploadToCreality(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ options: PrintOptions,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        let http = httpFor(printer)
        let tested = await crealityTest(printer)
        let model: String
        switch tested {
        case .failure(let failure): return failure.asUpload()
        case .success(let success): model = success.description
        }
        let multiColor = crealityMultiColorModels[model] != nil
        // safe_filename(): the printer stores no spaces.
        let stored = Self.fileNameOf(name).replacingOccurrences(of: " ", with: "_")
        let upload = await http.postMultipart(
            url: Self.makeUrl(printer.host, "upload/" + Self.urlEncoded(stored)),
            headers: bearer(printer),
            fields: multiColor ? [:] : ["path": Self.parentOf(name)],
            fileField: "file",
            fileName: stored,
            file: gcode,
            onProgress: onProgress
        )
        if case .failure(let error) = upload { return uploadFailure(error) }
        if !startPrint { return .success(.init(path: stored)) }
        let started = await webSocket.exchange(url: Self.crealitySocket(printer.host), messages: Self.crealityStart(stored, multiColor, options))
        return started.fold(onSuccess: { _ in .success(.init(path: stored)) }, onFailure: { .failure(.init(message: $0.message ?? noAnswer)) })
    }

    /// OctoPrint::upload_inner_with_host(): the host is tested ([rule]), then
    /// one request carries the file and whether to print.
    private func uploadToOctoPrint(
        _ printer: PhysicalPrinter,
        _ rule: VersionRule,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ onProgress: HttpProgress?,
        /// The 1-based plate of a .gcode.3mf, 0 for G-code.
        plateIndex: Int = 0
    ) async -> PrintHostUploadOutcome {
        if case .failure(let failure) = await versionTest(printer, rule).outcome { return failure.asUpload() }
        // The folder of the upload path, and the file's name; a .gcode.3mf names its plate.
        var fields: LinkedHashMap<String, String> = ["print": String(startPrint), "path": Self.parentOf(name)]
        if plateIndex > 0 { fields["plateindex"] = String(plateIndex) }
        let response = await httpFor(printer).postMultipart(
            url: Self.makeUrl(printer.host, "api/files/local"),
            headers: authHeaders(printer),
            fields: fields,
            fileField: "file",
            fileName: Self.fileNameOf(name),
            file: gcode,
            onProgress: onProgress
        )
        return response.fold(onSuccess: { _ in .success(.init(path: name)) }, onFailure: uploadFailure)
    }

    /// Moonraker::upload(): the host is tested, the file goes to the gcodes
    /// root, and the host answers with the path it stored it under, which
    /// starts the print.
    private func uploadToMoonraker(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        /// The root the dialog chose; empty for "gcodes".
        _ storage: String,
        _ onProgress: HttpProgress?,
        /// The 1-based plate of a .gcode.3mf, 0 for G-code.
        plateIndex: Int = 0
    ) async -> PrintHostUploadOutcome {
        if case .failure(let failure) = await moonrakerTest(printer) { return failure.asUpload() }
        let http = httpFor(printer)
        var fields: LinkedHashMap<String, String> = ["root": storage.ifEmpty(Self.moonrakerRoot)]
        if plateIndex > 0 { fields["plateindex"] = String(plateIndex) }
        let body: String
        switch await http.postMultipart(
            url: Self.makeUrl(printer.host, "server/files/upload"),
            headers: authHeaders(printer),
            fields: fields,
            fileField: "file",
            fileName: name,
            file: gcode,
            onProgress: onProgress
        ) {
        case .success(let answer): body = answer
        case .failure(let error): return uploadFailure(error)
        }
        // The server confirms the storage-relative path in result.item.path;
        // an answer without it keeps the name the file was sent under.
        let stored = ((Self.parseObject(body)?["result"] as? JsonObject)?["item"] as? JsonObject).flatMap { Self.string($0, "path") } ?? name
        if !startPrint { return .success(.init(path: stored)) }

        let started = await http.postJson(
            url: Self.makeUrl(printer.host, "printer/print/start"),
            headers: authHeaders(printer),
            body: buildJsonObject { $0.put("filename", stored) }.toString()
        )
        return started.fold(onSuccess: { _ in .success(.init(path: stored)) }, onFailure: uploadFailure)
    }

    /// PrusaLink::upload_inner_with_host(): the host is tested first
    /// (test_with_method_check()); PrusaLink 0.7 and newer take the file with
    /// PUT into api/v1/files, older ones and OctoPrint firmwares with the POST
    /// of api/files; the host says which in capabilities.upload-by-put.
    /// PrusaConnect ([connect]) posts to_print instead of print, in the
    /// language of the app (PrusaConnect::set_http_post_header_args()).
    private func uploadToPrusaLink(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        /// The storage the dialog chose; empty for "/local".
        _ storage: String,
        _ onProgress: HttpProgress?,
        connect: Bool
    ) async -> PrintHostUploadOutcome {
        let http = httpFor(printer)
        let tested = await versionTest(printer, Self.prusalinkVersion)
        if case .failure(let failure) = tested.outcome { return failure.asUpload() }
        let usePut = ((tested.answer?["capabilities"] as? JsonObject)?["upload-by-put"] as? JsonPrimitive)?.booleanOrNull ?? false
        // upload_inner_with_host(): the storage the file goes into.
        let files = (usePut ? "api/v1/files" : "api/files") + storage.ifEmpty("/local")
        if !usePut {
            // post_inner() with set_http_post_header_args() of PrusaLink or of PrusaConnect.
            var fields: LinkedHashMap<String, String> = [:]
            if connect {
                if startPrint { fields["to_print"] = "True" }
            } else {
                fields["print"] = String(startPrint)
            }
            fields["path"] = Self.parentOf(name)
            let response = await http.postMultipart(
                url: Self.makeUrl(printer.host, files),
                headers: keyHeaders(printer).merging(connect ? ["Accept-Language": Self.language()] : [:]),
                fields: fields,
                fileField: "file",
                fileName: Self.fileNameOf(name),
                file: gcode,
                onProgress: onProgress,
                auth: login(printer)
            )
            return response.fold(onSuccess: { _ in .success(.init(path: name)) }, onFailure: uploadFailure)
        }
        // put_inner(): the name is escaped into the url, and the headers say
        // what to do with the file.
        var headers = keyHeaders(printer)
        headers["Content-Type"] = "text/x.gcode"
        headers["Overwrite"] = "?1"
        // PrusaLink takes any string as true, so the header is set only to print.
        if startPrint { headers["Print-After-Upload"] = "?1" }
        let answer = await http.sendFile(
            // put_inner(): every element of the path escaped on its own.
            url: Self.makeUrl(printer.host, files + "/" + Self.escapePathByElement(name)),
            method: "PUT",
            headers: headers,
            file: gcode,
            onProgress: onProgress,
            auth: login(printer)
        )
        return answer.fold(onSuccess: { _ in .success(.init(path: name)) }, onFailure: uploadFailure)
    }

    /// Obico::test(): the server's api/v1/version/ with the token as a bearer;
    /// without a token there is nothing to test, and the dialog logs in.
    private func obicoTest(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        let http = httpFor(printer)
        if printer.apiKey.isEmpty { return .failure(.init(message: "")) }
        return await http.get(url: ObicoHost.url(host: printer.host, path: "api/v1/version/"), headers: obicoAuth(printer)).fold(
            onSuccess: { _ in .success(.init(description: "")) },
            onFailure: { testFailure($0) }
        )
    }

    /// Obico::get_printers(): the account's printers as "Name [id]". A request
    /// that fails leaves the list empty, as the desktop dialog does; an answer
    /// it cannot read is reported.
    private func obicoPrinters(_ printer: PhysicalPrinter) async -> HostPrintersOutcome {
        let http = httpFor(printer)
        guard let body = await http.get(url: ObicoHost.url(host: printer.host, path: "api/v1/printers/"), headers: obicoAuth(printer)).getOrNull() else {
            return .success(.init(printers: []))
        }
        guard let answer = try? Json.parseToJsonElement(body) else {
            return .failure(.init(message: "Parsing of host response failed.\nMessage body: \"\(body)\""))
        }
        // iOS: an "error" that is no text is none, where Kotlin's jsonPrimitive throws.
        if let refused = (try? (answer as? JsonObject)?["error"]?.jsonPrimitive)?.contentOrNull { return .failure(.init(message: refused)) }
        do {
            let printers = try answer.jsonArray.map { item in
                let entry = try item.jsonObject
                return try entry.getValue("name").jsonPrimitive.content + " [" + entry.getValue("id").jsonPrimitive.content + "]"
            }
            return .success(.init(printers: printers))
        } catch {
            return .failure(.init(message: "Enumeration of host printers failed.\nMessage body: \"\(body)\""))
        }
    }

    /// Obico::upload(): the token is tested first, then the file is posted to
    /// g_code_files with the printer chosen (printhost_port, as the dialog
    /// keeps it) and whether to print.
    private func uploadToObico(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        let http = httpFor(printer)
        if case .failure(let failure) = await obicoTest(printer) { return failure.asUpload() }
        let answer = await http.postMultipart(
            url: ObicoHost.url(host: printer.host, path: "api/v1/g_code_files/"),
            headers: obicoAuth(printer),
            fields: ["print": String(startPrint), "path": Self.parentOf(name), "printer_id": printer.port, "filename": Self.fileNameOf(name)],
            fileField: "file",
            fileName: Self.fileNameOf(name),
            file: gcode,
            onProgress: onProgress
        )
        return answer.fold(onSuccess: { _ in .success(.init(path: name)) }, onFailure: uploadFailure)
    }

    /// Obico::set_auth(): the token as a bearer.
    private func obicoAuth(_ printer: PhysicalPrinter) -> LinkedHashMap<String, String> { ["Authorization": "Bearer \(printer.apiKey)"] }

    /// MKS::upload(): the file is the whole body of a post to upload, and the
    /// board answers err 0 when it took it; M23 and M24 on its console, a while
    /// later, print it.
    private func uploadToMks(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        // get_upload_url(): the address is taken as it is, behind http://.
        let body: String
        switch await http.sendFile(url: "http://\(printer.host)/upload?X-Filename=" + Self.urlEncoded(name), method: "POST", headers: [:], file: gcode, onProgress: onProgress) {
        case .success(let answer): body = answer
        case .failure(let error): return uploadFailure(error)
        }
        // get_err_code_from_body()
        guard let error = Self.errorCode(body).getOrNull() else { return uploadFailure(orcaError(Self.unreadable)) }
        if error != 0 { return uploadFailure(orcaError(Self.unknownError)) }
        if !startPrint { return .success(.init(path: name)) }
        guard await delay(mksStartDelayMillis) else { return .failure(.init(message: "Canceled")) }
        let started = await console.run(host: printer.host, port: Self.mksConsolePort, messages: [SerialMessage(message: "M23 \(name)"), SerialMessage(message: "M24")])
        // console.error_message(), as it is.
        return started.fold(onSuccess: { .success(.init(path: name)) }, onFailure: { .failure(.init(message: $0.message.orEmpty)) })
    }

    /// Duet::upload(): the board is connected to first (rr_connect with the
    /// password, or a DuetSoftwareFramework host that answers machine/status),
    /// the file goes into 0:/gcodes, M32 starts the print, and the board is
    /// let go again.
    private func uploadToDuet(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        let connected = await duetConnect(printer)
        guard let connection = connected.connection else { return uploadFailure(connected.error) }
        // try { } finally { duetDisconnect() }: Swift's defer cannot wait.
        let outcome = await duetUpload(printer, connection, gcode, name, startPrint, onProgress)
        await duetDisconnect(printer, connection)
        return outcome
    }

    private func duetUpload(
        _ printer: PhysicalPrinter,
        _ connection: DuetConnection,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        let dsf = connection == .dsf
        // get_upload_url(): the whole upload path, escaped.
        let answer: HttpAnswer
        switch dsf
            ? await http.sendFileAnswer(url: Self.makeUrl(printer.host, "machine/file/gcodes/" + Self.urlEncoded(name)), method: "PUT", headers: [:], file: gcode, onProgress: onProgress)
            : await http.sendFileAnswer(
                url: Self.makeUrl(printer.host, "rr_upload?name=0:/gcodes/" + Self.urlEncoded(name) + "&time=" + Self.timestamp()),
                method: "POST",
                headers: [:],
                file: gcode,
                onProgress: onProgress
            ) {
        case .success(let sent): answer = sent
        case .failure(let error): return uploadFailure(error)
        }
        // A DSF host answers 201 Created; the rr board err 0 (get_err_code_from_body()).
        let error: Int
        if dsf {
            error = answer.status == Self.httpCreated ? 0 : 1
        } else {
            switch Self.errorCode(answer.body) {
            case .success(let code): error = code
            case .failure(let failure): return .failure(.init(message: failure.message.orEmpty))
            }
        }
        if error != 0 { return uploadFailure(orcaError(Self.unknownError)) }
        if !startPrint { return .success(.init(path: name)) }
        // start_print(): M32 with the file of the gcodes folder.
        let started = dsf
            ? await http.sendBytes(url: Self.makeUrl(printer.host, "machine/code"), method: "POST", headers: [:], body: Data("M32 \"0:/gcodes/\(name)\"".utf8))
            : await http.get(url: Self.makeUrl(printer.host, "rr_gcode?gcode=M32%20\"0:/gcodes/" + Self.urlEncoded(name) + "\""), headers: [:])
        return started.fold(onSuccess: { _ in .success(.init(path: name)) }, onFailure: uploadFailure)
    }

    /// What Duet::connect() made of the board: the connection, or why there is none.
    private struct DuetConnected {
        let connection: DuetConnection?
        var error: [OrcaText] = []
    }

    /// Duet::connect(): rr_connect with the password, whose err says what went
    /// wrong, or the DSF host when the board does not answer it.
    private func duetConnect(_ printer: PhysicalPrinter) async -> DuetConnected {
        // Duet::Duet(): the password is the key field's (printhost_apikey).
        let password = printer.apiKey.ifEmpty(Self.duetDefaultPassword)
        let answer = await http.get(url: Self.makeUrl(printer.host, "rr_connect?password=" + Self.urlEncoded(password) + "&time=" + Self.timestamp()), headers: [:])
        guard case .success(let body) = answer else {
            return await http.get(url: Self.makeUrl(printer.host, "machine/status"), headers: [:]).fold(
                onSuccess: { _ in DuetConnected(connection: .dsf) },
                onFailure: { DuetConnected(connection: nil, error: formatError($0)) }
            )
        }
        let code: Int
        switch Self.errorCode(body) {
        case .success(let read): code = read
        case .failure(let error): return DuetConnected(connection: nil, error: [OrcaText(msgid: error.message.orEmpty)])
        }
        return switch code {
        case 0: DuetConnected(connection: .rr)
        case 1: DuetConnected(connection: nil, error: orcaError("Wrong password"))
        case 2: DuetConnected(connection: nil, error: orcaError("Could not get resources to create a new connection"))
        default: DuetConnected(connection: nil, error: orcaError(Self.unknownError))
        }
    }

    /// Duet::disconnect(): the rr board keeps one session at a time; a DSF host has none.
    private func duetDisconnect(_ printer: PhysicalPrinter, _ connection: DuetConnection) async {
        if connection != .rr { return }
        _ = await http.get(url: Self.makeUrl(printer.host, "rr_disconnect"), headers: [:])
    }

    /// Repetier::upload(): the server is tested, then the file is posted to the
    /// job of the printer when it is to be printed, and to its models otherwise.
    private func uploadToRepetier(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        /// The dialog's group; "#" (its "Default") and none send no group.
        _ group: String,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        if case .failure(let failure) = await repetierTest(printer) { return failure.asUpload() }
        let port = printer.port
        let path = startPrint ? "printer/job/" + port : "printer/model/" + port
        var fields: LinkedHashMap<String, String> = [:]
        if !group.isEmpty && group != Self.repetierDefaultGroup { fields["group"] = group }
        if startPrint {
            fields["name"] = name
            // See PrusaSlicer #7807: the server prints it only with this.
            fields["autostart"] = "true"
        }
        fields["a"] = "upload"
        let answer = await httpFor(printer).postMultipart(
            url: Self.makeUrl(printer.host, path),
            headers: authHeaders(printer),
            fields: fields,
            fileField: "filename",
            fileName: name,
            file: gcode,
            onProgress: onProgress
        )
        return answer.fold(onSuccess: { _ in .success(.init(path: name)) }, onFailure: uploadFailure)
    }

    /// ESP3D::upload(): the file goes to the board's serial upload under its
    /// 8.3 name, then, after a pause, M23 and M24 print it. The board is not
    /// tested first. The progress stays a byte short of the whole file until
    /// the board answers, so the upload does not look done before M24.
    private func uploadToEsp3d(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        let short = Self.shortName(name)
        let answer = await http.postMultipart(
            url: Self.makeUrl(printer.host, "upload_serial"),
            headers: ["Connection": "keep-alive"],
            fields: [:],
            fileField: "file",
            fileName: short,
            file: gcode,
            onProgress: onProgress.map { report -> HttpProgress in { sent, total in report(max(sent - 1, 0), total) } }
        )
        if case .failure(let error) = answer { return uploadFailure(error) }
        if !startPrint { return .success(.init(path: short)) }
        guard await delay(esp3dStartDelayMillis) else { return .failure(.init(message: "Canceled")) }
        // start_print(): the error of M23 or M24 as curl gives it, empty for an HTTP status.
        if case .failure(let error) = await http.get(url: Self.makeUrl(printer.host, "command?plain=" + Self.urlEncoded("M23 \(short)")), headers: [:]) {
            return .failure(.init(message: Self.curlError(error)))
        }
        let start = await http.get(url: Self.makeUrl(printer.host, "command?plain=" + Self.urlEncoded("M24")), headers: [:])
        return start.fold(onSuccess: { _ in .success(.init(path: short)) }, onFailure: { .failure(.init(message: Self.curlError($0))) })
    }

    /// FlashAir::upload(): the card is tested, told the file's time and to
    /// protect itself from writes of its own, and where the file goes; then
    /// the file is posted. Every answer has to say SUCCESS. The card only
    /// stores; it never prints.
    private func uploadToFlashAir(_ printer: PhysicalPrinter, _ gcode: File, _ name: String, _ onProgress: HttpProgress?) async -> PrintHostUploadOutcome {
        if case .failure(let failure) = await flashAirTest(printer) { return failure.asUpload() }
        // The folder of the upload path with a leading slash, which uploads to the root need.
        let parent = Self.parentOf(name)
        let folder = parent.hasPrefix("/") ? parent : "/\(parent)"
        for step in ["upload.cgi?WRITEPROTECT=ON&FTIME=" + Self.fatTime(), "upload.cgi?UPDIR=\(folder)"] {
            let body: String
            switch await http.get(url: Self.makeUrl(printer.host, step), headers: [:]) {
            case .success(let answer): body = answer
            case .failure(let error): return uploadFailure(error)
            }
            if !body.containsIgnoringCase(Self.flashairSuccess) { return uploadFailure(orcaError(Self.unknownError)) }
        }
        let body: String
        switch await http.postMultipart(
            url: Self.makeUrl(printer.host, "upload.cgi"),
            headers: [:],
            fields: [:],
            fileField: "file",
            fileName: Self.fileNameOf(name),
            file: gcode,
            onProgress: onProgress
        ) {
        case .success(let answer): body = answer
        case .failure(let error): return uploadFailure(error)
        }
        return body.containsIgnoringCase(Self.flashairSuccess) ? .success(.init(path: name)) : uploadFailure(orcaError(Self.unknownError))
    }

    /// Duet::connect(): which of the two hosts answered.
    private enum DuetConnection: Hashable, Sendable, CaseIterable {
        case rr
        case dsf

        /// Kotlin's name, which the test reports.
        var name: String {
            switch self {
            case .rr: "RR"
            case .dsf: "DSF"
            }
        }
    }

    /// PrusaLink::set_auth(): atUserPassword answers the host's digest challenge instead of giving the key.
    private func login(_ printer: PhysicalPrinter) -> HttpAuth? {
        if let type = printer.hostType, Self.prusaHosts.contains(type), printer.usesUserPassword { return HttpAuth(user: printer.user, password: printer.password) }
        return nil
    }

    /// set_auth() of the hosts that give the key: PrusaLink only with atKeyPassword.
    private func keyHeaders(_ printer: PhysicalPrinter) -> LinkedHashMap<String, String> {
        if let type = printer.hostType, Self.prusaHosts.contains(type), printer.usesUserPassword { return [:] }
        return authHeaders(printer)
    }

    /// CrealityPrint::set_auth(): the key as a bearer token.
    private func bearer(_ printer: PhysicalPrinter) -> LinkedHashMap<String, String> {
        printer.apiKey.isBlank ? [:] : ["Authorization": "Bearer \(printer.apiKey)"]
    }

    /// OctoPrint::set_auth() and Moonraker::set_auth(): the key the host expects.
    private func authHeaders(_ printer: PhysicalPrinter) -> LinkedHashMap<String, String> {
        printer.apiKey.isBlank ? [:] : ["X-Api-Key": printer.apiKey]
    }

    private static let unreadable = "Could not parse server response."
    private static let mismatched = "Mismatched type of print host: %s"
    private static let unknownError = "Unknown error occurred"

    private static let octoprintVersion = VersionRule(name: "OctoPrint") { $0 == nil || $0!.hasPrefix("OctoPrint") }
    private static let astroboxVersion = VersionRule(name: "AstroBox") { $0 == nil || $0!.hasPrefix("AstroBox") }

    /// PrusaLink::validate_version_text(): a version text is required.
    private static let prusalinkVersion = VersionRule(name: "OctoPrint") { $0 != nil && ($0!.hasPrefix("PrusaLink") || $0!.hasPrefix("OctoPrint")) }

    /// ElegooLink::validate_version_text(): any text.
    private static let elegooVersion = VersionRule(name: "ElegooLink") { _ in true }

    private static let prusaHosts: Set<PrintHostType> = [.prusaLink, .prusaConnect]

    /// CrealityPrint::test()'s timeout_max(5).
    static let crealityTestMaxMillis = 5_000

    /// DuetSoftwareFramework answers a stored file with 201 Created.
    private static let httpCreated = 201

    /// What every answer of a FlashAir card says when it did what it was asked.
    private static let flashairSuccess = "SUCCESS"

    /// MKS::MKS(): the port of the board's G-code console.
    static let mksConsolePort = 8080

    /// MKS::start_print()'s pause after an upload.
    public static let mksStartDelayMillis: Int64 = 1_500

    /// ESP3D::start_print()'s pause before M23.
    public static let esp3dStartDelayMillis: Int64 = 1_500

    /// Duet::get_connect_url(): the board's own default.
    static let duetDefaultPassword = "reprap"

    // iOS: the defaults of the public init, which may name nothing internal:
    // Flashforge.SAVE_DELAY_MILLIS, ElegooLink.START_DELAY_MILLIS and
    // C3DPrinterOS.RETRY_DELAY_MILLIS of their internal classes.
    public static let flashforgeSaveDelayMillis = Flashforge.saveDelayMillis
    public static let elegooStartDelayMillis = ElegooLink.startDelayMillis
    public static let printer3dOsRetryMillis = C3DPrinterOS.retryDelayMillis

    /// Locale.getDefault().language.take(2): the language PrusaLink and PrusaConnect are asked in.
    static func language() -> String { (Locale.current.language.languageCode?.identifier ?? "").take(2) }

    /// Duet::timestamp_str(): the board wants the local time of the request.
    static func timestamp() -> String {
        let now = LocalDateTime.now()
        return String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d",
            locale: Locale(identifier: "en_US_POSIX"),
            now.year,
            now.monthValue,
            now.dayOfMonth,
            now.hour,
            now.minute,
            now.second
        )
    }

    /// FlashAir::timestamp_str(): the local time as a FAT date and time,
    /// "%#x" — the years since 1980, month, day, hours, minutes and seconds
    /// halved.
    static func fatTime(_ now: LocalDateTime = LocalDateTime.now()) -> String {
        let time = (Int64(now.year - 1980) << 25) |
            (Int64(now.monthValue) << 21) |
            (Int64(now.dayOfMonth) << 16) |
            (Int64(now.hour) << 11) |
            (Int64(now.minute) << 5) |
            (Int64(now.second) >> 1)
        // java.lang.Long.toHexString(): the bits of a negative one as unsigned.
        return time == 0 ? "0" : "0x" + String(UInt64(bitPattern: time), radix: 16)
    }

    /// ESP3D::get_short_name(): the board's file system keeps 8.3 names, so
    /// the stem of the upload path is cut to 8 characters and its last
    /// extension to 3.
    static func shortName(_ path: String) -> String {
        let name = fileNameOf(path)
        let dot = name.lastIndexOf(".")
        let plain = dot < 0 || name == "." || name == ".."
        let stem = (plain ? name : name.substring(0, dot)).take(8)
        let ext = (plain ? "" : name.substring(dot + 1)).take(3)
        return ext.isEmpty ? stem : "\(stem).\(ext)"
    }

    /// get_err_code_from_body(): the err of the board's JSON answer, 0 without one.
    static func errorCode(_ body: String) -> Result<Int, any Error> {
        Result {
            let answer = try Json.parseToJsonElement(body)
            guard let err = (answer as? JsonObject)?["err"] as? JsonPrimitive else { return 0 }
            if let code = err.intOrNull { return code }
            // content.toInt(), which fails for anything but a whole number.
            guard let code = Int32(err.content) else { throw IllegalArgumentException("For input string: \"\(err.content)\"") }
            return Int(code)
        }
    }

    /// The error string curl gives on_error(): empty for an answer with an HTTP status.
    private static func curlError(_ error: any Error) -> String { error is HttpStatusException ? "" : error.message.orEmpty }

    /// Moonraker's storage root for G-code, as the desktop app uploads into.
    static let moonrakerRoot = "gcodes"

    /// The port Creality's firmware answers the slicer on.
    static let crealitySocketPort = 9999

    /// ws_connect(): the printer's own address, on the WebSocket port.
    static func crealitySocket(_ host: String) -> String {
        let address = host.removePrefix("http://").removePrefix("https://").substringBefore("/").substringBefore(":")
        return "ws://\(address):\(crealitySocketPort)/"
    }

    /// CrealityPrint::start_print(): a K2 is told which slot feeds every
    /// filament (colorMatch) and then to print (multiColorPrint); a print
    /// from the spool holder, and a printer without boxes, only opens the
    /// file.
    static func crealityStart(_ stored: String, _ multiColor: Bool, _ options: PrintOptions) -> [String] {
        if !multiColor {
            return [
                buildJsonObject {
                    $0.put("method", "set")
                    $0.putJsonObject("params") { $0.put("opGcodeFile", "printprt:/usr/data/printer_data/gcodes/\(stored)") }
                }.toString(),
            ]
        }
        let path = "/mnt/UDISK/printer_data/gcodes/\(stored)"
        let selfTest = options.selfTest ? 1 : 0
        // A filament fed from the spool holder prints alone; the printer
        // then opens the file without a colour match.
        if options.slots.contains(where: \.isSpoolHolder) {
            return [
                buildJsonObject {
                    $0.put("method", "set")
                    $0.putJsonObject("params") {
                        $0.put("opGcodeFile", "printprt:\(path)")
                        $0.put("enableSelfTest", selfTest)
                    }
                }.toString(),
            ]
        }
        let colorMatch = buildJsonObject {
            $0.put("method", "set")
            $0.putJsonObject("params") {
                $0.putJsonObject("colorMatch") {
                    $0.put("path", path)
                    $0.putJsonArray("list") { list in
                        for (index, slot) in options.slots.enumerated() {
                            list.addJsonObject {
                                // The G-code's own tool (T1A for the first
                                // filament), which the firmware matches by.
                                $0.put("id", "T1" + charPlus("A", index))
                                $0.put("type", slot.type)
                                $0.put("color", slot.color)
                                $0.put("boxId", slot.boxId)
                                $0.put("materialId", slot.materialId)
                            }
                        }
                    }
                }
            }
        }.toString()
        let print = buildJsonObject {
            $0.put("method", "set")
            $0.putJsonObject("params") {
                $0.putJsonObject("multiColorPrint") {
                    $0.put("gcode", path)
                    $0.put("enableSelfTest", selfTest)
                }
            }
        }.toString()
        return [colorMatch, print]
    }

    /// The slots of CrealityPrintHostSendDialog, from the printer's boxsInfo answer.
    static func parseSlots(_ answer: String) throws -> [PrinterSlot] {
        guard let boxes = try Json.parseToJsonElement(answer).jsonObject["boxsInfo"]?.jsonObject["materialBoxs"]?.jsonArray else { return [] }
        return try boxes.flatMap { element -> [PrinterSlot] in
            let box = try element.jsonObject
            guard let boxId = try int(box, "id") else { return [] }
            let type = try int(box, "type") ?? 0
            // Skip inactive CFS boxes (type 0 with state != 1); the spool
            // holder (type 1) is always there.
            if type == 0, try int(box, "state") ?? 0 != 1 { return [] }
            let materials = try box["materials"]?.jsonArray
            return try (materials.map { Array($0) } ?? []).compactMap { material -> PrinterSlot? in
                let slot = try material.jsonObject
                guard let slotId = try int(slot, "id") else { return nil }
                // Creality writes "#0RRGGBB"; the slicer's colours are "#RRGGBB".
                let written = try slot["color"]?.jsonPrimitive.contentOrNull ?? "#FFFFFF"
                let color = written.utf16.count == 8 && written.hasPrefix("#") ? "#" + written.substring(2) : written
                return PrinterSlot(
                    toolId: "T\(boxId)" + charPlus("A", slotId),
                    type: try slot["type"]?.jsonPrimitive.contentOrNull ?? "",
                    color: color,
                    boxId: boxId,
                    materialId: slotId
                )
            }
        }
    }

    private static func int(_ object: JsonObject, _ key: String) throws -> Int? { try object[key]?.jsonPrimitive.intOrNull }

    /// ptree::get_optional<std::string>(): a value that is not an object or an array, as text.
    private static func string(_ object: JsonObject, _ key: String) -> String? {
        guard let primitive = object[key] as? JsonPrimitive, !(primitive is JsonNull) else { return nil }
        return primitive.content
    }

    /// pt::read_json() of an answer that has to be an object; null when it is not.
    private static func parseObject(_ body: String) -> JsonObject? { (try? Json.parseToJsonElement(body)) as? JsonObject }

    /// Http::url_encode(): the name as one segment of the path.
    static func urlEncoded(_ name: String) -> String { urlEncoderEncode(name).replacingOccurrences(of: "+", with: "%20") }

    /// boost::filesystem::path::filename() of an upload path.
    static func fileNameOf(_ path: String) -> String { path.substringAfterLast("/") }

    /// boost::filesystem::path::parent_path(): "" without a folder, "/" for a file at the root.
    static func parentOf(_ path: String) -> String {
        switch path.lastIndexOf("/") {
        case -1: ""
        case 0: "/"
        case let slash: path.substring(0, slash)
        }
    }

    /// escape_path_by_element() of PrusaLink's PUT: every folder and the file escaped on its own.
    static func escapePathByElement(_ path: String) -> String {
        path.split(separator: "/", omittingEmptySubsequences: true).map { urlEncoded(String($0)) }.joined(separator: "/")
    }

    /// Repetier's name of a printer's default model group, which Orca shows as "Default".
    static let repetierDefaultGroup = "#"

    /// The hosts whose requests take Http::ca_file(m_cafile); ElegooLink's other printers go through OctoPrint.
    private static let caFileHosts: Set<PrintHostType> = [
        .octoprint,
        .prusaLink,
        .prusaConnect,
        .astrobox,
        .repetier,
        .moonraker,
        .crealityPrint,
        .obico,
        .elegooLink,
    ]

    /// OctoPrint::make_url(): a host without a scheme is reached over http.
    static func makeUrl(_ host: String, _ path: String) -> String {
        let base = host.hasPrefix("http://") || host.hasPrefix("https://") ? host : "http://\(host)"
        return base.hasSuffix("/") ? base + path : "\(base)/\(path)"
    }
}
