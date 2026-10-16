// Port of :network:printhost ElegooLink.kt of the Android version.

import CoreModel
import CryptoKit
import Foundation
import Synchronization

/// OrcaSlicer's ElegooLink host (ElegooLink.cpp) for the Centauri printers:
/// a Centauri or Centauri Carbon (CC) takes the file in pieces of 1 MB at
/// uploadFile/upload and starts it over its WebSocket on port 3030; a Centauri
/// Carbon 2 (CC2) answers system/info with its serial number and takes the file
/// in pieces with PUT at upload, carrying its access code (default 123456).
/// Any other Elegoo printer speaks OctoPrint's API, which the uploader sends.
final class ElegooLink: Sendable {
    private let http: any HttpClient
    private let webSocket: any WebSocketClient
    /// The one-second pauses of loopUpload() and checkResult() around the printer's status.
    private let startDelayMillis: Int64

    init(http: any HttpClient, webSocket: any WebSocketClient, startDelayMillis: Int64 = ElegooLink.startDelayMillis) {
        self.http = http
        self.webSocket = webSocket
        self.startDelayMillis = startDelayMillis
        lookupHttp = http.withTimeouts(connectMillis: Self.lookupConnectMillis, maxMillis: Self.lookupMaxMillis)
    }

    /// ElegooLink::test() for a Centauri: elegoo_test() or elegoo_cc2_test().
    func test(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        switch printer.elegooKind {
        case .cc2:
            await cc2Test(printer).fold(onSuccess: { .success(.init(description: $0)) }, onFailure: { testFailure($0) })
        default:
            await ccTest(printer).fold(onSuccess: { .success(.init(description: "")) }, onFailure: { testFailure($0) })
        }
    }

    /// upload_inner_with_host() for a Centauri: the printer is tested, then the file goes in pieces.
    func upload(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ options: ElegooOptions?,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        if printer.elegooKind == .cc2 {
            if case .failure(let error) = await cc2Test(printer) { return uploadFailure(error) }
            return await uploadCc2(printer, gcode, name, onProgress)
        }
        if case .failure(let error) = await ccTest(printer) { return uploadFailure(error) }
        return await uploadCc(printer, gcode, name, startPrint, options ?? ElegooOptions(), onProgress)
    }

    /// get_sn(): the serial number of a Centauri Carbon 2 the app already knows,
    /// from its last test or page; the Device tab's panel asks for it.
    func knownSerialNumber(_ printer: PhysicalPrinter) -> String {
        printer.elegooKind == .cc2 ? Self.serialNumbers.withLock { $0[cacheKey(printer)] } ?? "" : ""
    }

    /// get_print_host_webui(): the serial number of a Centauri Carbon 2, known
    /// or asked of the printer (system/info, which the panel subscribes to the
    /// printer's topics with).
    func serialNumber(_ printer: PhysicalPrinter) async -> String {
        let known = knownSerialNumber(printer)
        if !known.isEmpty { return known }
        if printer.elegooKind != .cc2 { return "" }
        let token = token(printer)
        guard let body = await lookupHttp.get(
            url: "http://\(Self.hostHeaderValue(printer.host))/system/info?X-Token=" + PrintHostUploader.urlEncoded(token),
            headers: ["X-Token": token, "Accept": "application/json"]
        ).getOrNull() else { return "" }
        let serial = Self.parseCc2Response(body, wantSerialNumber: true).getOrNull() ?? ""
        if !serial.isEmpty { Self.serialNumbers.withLock { $0[cacheKey(printer)] = serial } }
        return serial
    }

    /// elegoo_test(): the printer's page names ELEGOO, in any case.
    private func ccTest(_ printer: PhysicalPrinter) async -> Result<Void, any Error> {
        let body: String
        switch await http.get(url: PrintHostUploader.makeUrl(printer.host, ""), headers: authHeaders(printer)) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(error)
        }
        return body.containsIgnoringCase("ELEGOO") ? .success(()) : .failure(IOException("ElegooLink not detected"))
    }

    /// elegoo_cc2_test(): system/info with the access code, which answers
    /// error_code 0 and the printer's serial number, remembered for its page.
    private func cc2Test(_ printer: PhysicalPrinter) async -> Result<String, any Error> {
        let token = token(printer)
        let body: String
        switch await http.get(
            url: PrintHostUploader.makeUrl(printer.host, "system/info?X-Token=" + PrintHostUploader.urlEncoded(token)),
            headers: ["X-Token": token, "Accept": "application/json"]
        ) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(error)
        }
        // format_error(body, ..., status) of an answer it cannot use is the HTTP status and the body.
        guard let serial = Self.parseCc2Response(body, wantSerialNumber: true).getOrNull() else { return .failure(IOException("HTTP 200: \(body)")) }
        Self.serialNumbers.withLock { $0[cacheKey(printer)] = serial }
        return .success(serial)
    }

    /// loopUpload(): the file in pieces of 1 MB, each a form with its MD5, its
    /// offset, the upload's UUID and the whole size, which the printer answers
    /// with code 000000; then, to print, the printer's status is awaited over
    /// the WebSocket and the print started.
    private func uploadCc(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ options: ElegooOptions,
        _ onProgress: HttpProgress?
    ) async -> PrintHostUploadOutcome {
        let size = gcode.length()
        let uuid = randomUUID()
        let md5: String
        do {
            md5 = try Self.md5Of(gcode).uppercased()
        } catch {
            return .failure(.init(message: error.message.orEmpty))
        }
        let url = PrintHostUploader.makeUrl(printer.host, "uploadFile/upload")
        for (index, part) in Self.pieces(size).enumerated() {
            let before = Int64(index) * Self.piece
            let piece: HttpProgress? = onProgress.map { report -> HttpProgress in { sent, _ in report(before + sent, size) } }
            let body: String
            switch await http.postMultipartPart(
                url: url,
                headers: authHeaders(printer),
                fields: [
                    "Check": "1",
                    "S-File-MD5": md5,
                    "Offset": String(part.lowerBound),
                    "Uuid": uuid,
                    "TotalSize": String(size),
                ],
                fileField: "File",
                fileName: name,
                file: gcode,
                offset: part.lowerBound,
                length: part.upperBound - part.lowerBound + 1,
                onProgress: piece
            ) {
            case .success(let answer): body = answer
            case .failure(let error): return uploadFailure(error)
            }
            if let refused = Self.ccPieceError(body) { return .failure(.init(message: refused)) }
        }
        if !startPrint { return .success(.init(path: name)) }
        let started = await webSocket.converse(url: "ws://\(Self.hostName(printer.host)):\(Self.socketPort)/websocket") { talk -> String? in
            // Kotlin's delay() of a cancelled upload throws; the conversation's catch makes it the error.
            guard await delay(startDelayMillis) else { return "Canceled" }
            if let refused = await checkResult(talk) { return refused }
            guard await delay(startDelayMillis) else { return "Canceled" }
            return await print(talk, options, name)
        }
        let error: String?
        switch started {
        case .success(let answer): error = answer
        case .failure(let failure):
            return .failure(
                .init(
                    message: failure is WebSocketRefused
                        ? "The file has been transferred, but some unknown errors occurred. Please check the device page for the file and try to start printing again."
                        : "\n" + failure.message.orEmpty
                )
            )
        }
        if let error { return .failure(.init(message: error)) }
        return .success(.init(path: name))
    }

    /// checkResult(): the printer's status is asked until it is no longer
    /// checking the file (status 8), for up to 60 seconds. Null when it may
    /// print, otherwise why not.
    private func checkResult(_ talk: any WebSocketConversation) async -> String? {
        let start = currentTimeMillis()
        var needWrite = true
        while currentTimeMillis() - start < Self.checkTimeoutMillis {
            if needWrite {
                talk.send(Self.command(Self.getStatus) { _ in })
                needWrite = false
            }
            guard let response = await talk.receive(timeoutMillis: Self.checkTimeoutMillis - (currentTimeMillis() - start)) else { continue }
            guard let root = (try? Json.parseToJsonElement(response)) as? JsonObject else { return "Start print failed\nError parsing response" }
            guard let status = root["Status"] as? JsonObject else { continue }
            guard let current = status["CurrentStatus"] as? JsonArray else { return nil }
            if !current.contains(where: { ($0 as? JsonPrimitive)?.intOrNull == Self.checkingFile }) { return nil }
            // 8 is the printer checking the file: wait and ask again.
            needWrite = true
            guard await delay(startDelayMillis) else { return "Canceled" }
        }
        return "Start print timeout"
    }

    /// print(): start the file with the dialog's time-lapse, bed leveling and
    /// plate side (1 for the smooth side B, 0 otherwise), and wait up to 30
    /// seconds for the printer's Ack.
    private func print(_ talk: any WebSocketConversation, _ options: ElegooOptions, _ name: String) async -> String? {
        talk.send(
            Self.command(Self.startPrint) {
                $0.put("Filename", "/local/\(name)")
                $0.put("StartLayer", 0)
                $0.put("Calibration_switch", options.heatedBedLeveling ? 1 : 0)
                $0.put("PrintPlatformType", options.bedType == ElegooOptions.bedTypePc ? 1 : 0)
                $0.put("Tlp_Switch", options.timeLapse ? 1 : 0)
            }
        )
        let start = currentTimeMillis()
        while currentTimeMillis() - start < Self.printTimeoutMillis {
            guard let response = await talk.receive(timeoutMillis: Self.printTimeoutMillis - (currentTimeMillis() - start)) else { continue }
            guard let root = (try? Json.parseToJsonElement(response)) as? JsonObject else { return "Start print failed\nError parsing response" }
            guard let data = root["Data"] as? JsonObject else { continue }
            if (data["Cmd"] as? JsonPrimitive)?.intOrNull != Self.startPrint { continue }
            guard let ack = ((data["Data"] as? JsonObject)?["Ack"] as? JsonPrimitive)?.intOrNull else { return "Error code not found" }
            if ack == 0 { return nil }
            return Self.startPrintError(ack) + " " + "Error code: %d".replacingOccurrences(of: "%d", with: String(ack))
        }
        return "Start print timeout"
    }

    /// loopUploadCC2(): the file in pieces of 1 MB, each the whole body of a
    /// PUT with its byte range, the file's name and MD5 and the access code.
    /// The printer only stores it; a Centauri Carbon 2 does not start prints.
    private func uploadCc2(_ printer: PhysicalPrinter, _ gcode: File, _ name: String, _ onProgress: HttpProgress?) async -> PrintHostUploadOutcome {
        let size = gcode.length()
        if size <= 0 { return .failure(.init(message: "The file is empty or could not be read.")) }
        let md5: String
        let input: FileHandle
        do {
            md5 = try Self.md5Of(gcode).lowercased()
            input = try FileHandle(forReadingFrom: gcode.url)
        } catch {
            return .failure(.init(message: error.message.orEmpty))
        }
        defer { try? input.close() }
        let token = token(printer)
        let url = PrintHostUploader.makeUrl(printer.host, "upload")
        // uploadPartCC2(): timeout_connect(30), timeout_max(180) for every piece.
        let http = http.withTimeouts(connectMillis: Self.cc2UploadConnectMillis, maxMillis: Self.cc2UploadMaxMillis)
        for part in Self.pieces(size) {
            let chunk: Data
            do {
                try input.seek(toOffset: UInt64(part.lowerBound))
                chunk = try input.read(upToCount: Int(part.upperBound - part.lowerBound + 1)) ?? Data()
            } catch {
                return .failure(.init(message: error.message.orEmpty))
            }
            // RandomAccessFile.readFully(): a file shorter than it was is an EOFException.
            if chunk.count != Int(part.upperBound - part.lowerBound + 1) { return .failure(.init(message: "")) }
            let body: String
            switch await http.sendBytes(
                url: url,
                method: "PUT",
                headers: [
                    "Accept": "application/json",
                    "Content-Type": "application/octet-stream",
                    "Content-Range": "bytes \(part.lowerBound)-\(part.upperBound)/\(size)",
                    "X-File-Name": name,
                    "X-File-MD5": md5,
                    "X-Token": token,
                ],
                body: chunk
            ) {
            case .success(let answer): body = answer
            case .failure(let error): return uploadFailure(error)
            }
            if Self.parseCc2Response(body, wantSerialNumber: false).isFailure { return .failure(.init(message: "HTTP 200: \(body)")) }
            onProgress?(part.upperBound + 1, size)
        }
        return .success(.init(path: name))
    }

    /// A short timeout for the page's lookup, as get_print_host_webui() gives it (3 s to connect, 5 s in all).
    private let lookupHttp: any HttpClient

    private func token(_ printer: PhysicalPrinter) -> String { printer.apiKey.ifEmpty(Self.defaultToken) }

    private func cacheKey(_ printer: PhysicalPrinter) -> String { Self.hostHeaderValue(printer.host) + ":" + token(printer) }

    /// OctoPrint::set_auth(): the key the host expects.
    private func authHeaders(_ printer: PhysicalPrinter) -> LinkedHashMap<String, String> {
        printer.apiKey.isBlank ? [:] : ["X-Api-Key": printer.apiKey]
    }

    static let piece: Int64 = 1_048_576
    static let socketPort = 3030
    static let defaultToken = "123456"
    static let startDelayMillis: Int64 = 1_000
    private static let checkTimeoutMillis: Int64 = 60_000
    private static let printTimeoutMillis: Int64 = 30_000
    private static let lookupConnectMillis = 3_000
    private static let lookupMaxMillis = 5_000
    private static let cc2UploadConnectMillis = 30_000
    private static let cc2UploadMaxMillis = 180_000
    private static let getStatus = 0
    private static let startPrint = 128
    private static let checkingFile = 8

    /// s_sn_cache: the serial numbers of the Centauri Carbon 2 printers, by address and access code.
    private static let serialNumbers = Mutex<[String: String]>([:])

    /// The byte ranges of the pieces of a file of [size] bytes.
    static func pieces(_ size: Int64) -> [ClosedRange<Int64>] {
        let count = (size + piece - 1) / piece
        if count <= 0 { return [] }
        return (0..<count).map { index in (index * piece)...(min(size, (index + 1) * piece) - 1) }
    }

    /// uploadPart(): a piece the printer refused, with its code and the fields it names; null when taken.
    static func ccPieceError(_ body: String) -> String? {
        guard let root = (try? Json.parseToJsonElement(body)) as? JsonObject else { return "Error parsing response" }
        guard let code = (root["code"] as? JsonPrimitive)?.content else { return "Error parsing response" }
        if code == "000000" { return nil }
        let lines = ((root["messages"] as? JsonArray).map(Array.init) ?? []).compactMap { element -> String? in
            guard let message = element as? JsonObject else { return nil }
            return "\((message["field"] as? JsonPrimitive)?.content ?? ""):\((message["message"] as? JsonPrimitive)?.content ?? "")"
        }
        return "Error code: %1%".replacingOccurrences(of: "%1%", with: code) + "\n" + lines.map { "\($0)\n" }.joined()
    }

    /// parse_cc2_response(): error_code 0, and with [wantSerialNumber] the
    /// printer's system_info.sn; otherwise the printer's message and code.
    static func parseCc2Response(_ body: String, wantSerialNumber: Bool) -> Result<String, any Error> {
        guard let root = (try? Json.parseToJsonElement(body)) as? JsonObject else { return .failure(IOException("Error parsing response")) }
        let code = (root["error_code"] as? JsonPrimitive)?.intOrNull ?? -1
        if code != 0 {
            let message = ((root["message"] as? JsonPrimitive)?.content ?? "").ifEmpty("Printer returned an error")
            return .failure(IOException("\(message) (\(code))"))
        }
        if !wantSerialNumber { return .success("") }
        guard let info = root["system_info"] as? JsonObject else { return .failure(IOException("Missing system_info in response")) }
        let serial = (info["sn"] as? JsonPrimitive)?.content ?? ""
        return serial.isEmpty ? .failure(IOException("Missing printer serial number in response")) : .success(serial)
    }

    /// ElegooLinkStartPrintAck: what the printer's refusal means, as OrcaSlicer's msgid.
    static func startPrintError(_ ack: Int) -> String {
        switch ack {
        case 1: "The printer is busy, Please check the device page for the file and try to start printing again."
        case 2: "The file is lost, please check and try again."
        case 3: "The file is corrupted, please check and try again."
        case 4, 5, 6: "Transmission abnormality, please check and try again."
        case 7: "The file does not match the printer, please check and try again."
        default: "Unknown error"
        }
    }

    /// The SDCP command of print() and checkResult(): the command number
    /// with its data, a request ID, the time in milliseconds, and From 1.
    static func command(_ cmd: Int, _ data: (JsonObjectBuilder) -> Void) -> String {
        buildJsonObject { root in
            root.put("Id", "")
            root.putJsonObject("Data") { body in
                body.put("Cmd", cmd)
                body.putJsonObject("Data", data)
                body.put("RequestID", randomUUID())
                body.put("MainboardID", "")
                body.put("TimeStamp", currentTimeMillis())
                body.put("From", 1)
            }
        }.toString()
    }

    /// Http::get_host_header_value(): the host of an address, with its port when it names one.
    static func hostHeaderValue(_ address: String) -> String {
        let url = address.contains("//") ? address : "http://\(address)"
        var authority = url.substringAfter("//").substringBefore("/").substringBefore("?").substringBefore("#")
        authority = authority.substringAfterLast("@")
        return authority
    }

    /// Http::get_host_from_url(): the host of an address alone.
    static func hostName(_ address: String) -> String {
        let url = address.contains("//") ? address : "http://\(address)"
        return uriHost(url) ?? hostHeaderValue(address).substringBefore(":")
    }

    /// bbl_calc_md5(): the file's MD5 in hex.
    static func md5Of(_ file: File) throws -> String {
        var digest = Insecure.MD5()
        let input = try FileHandle(forReadingFrom: file.url)
        defer { try? input.close() }
        while let piece = try input.read(upToCount: 64 * 1024), !piece.isEmpty {
            digest.update(data: piece)
        }
        return hex(digest.finalize())
    }
}
