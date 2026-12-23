// Port of :network:printhost Flashforge.kt of the Android version.
//
// iOS: FlashforgeDiscovery broadcasts from a socket of its own, as on
// Android, which iOS allows only with Apple's multicast entitlement
// (com.apple.developer.networking.multicast), and sends the same message to
// every address of the network, which needs the user's permission for the local
// network alone. A round whose every send is refused fails the discovery at
// once with the reason, where Kotlin goes on waiting for answers no printer was
// asked for.

import CoreModel
import Foundation

/// OrcaSlicer's Flashforge host (Flashforge.cpp), which reaches a printer in
/// one of two ways. With the printer's serial number and check code it talks to
/// the local API on port 8898: detail tells how the printer is and what its
/// material station holds, uploadGcode takes the file with the send dialog's
/// choices. Otherwise it talks to the serial console on port 8899, the way
/// FlashPrint does: ~M601 opens it, ~M28 announces the file, the file follows
/// in pieces of 4 KB, ~M29 saves it, and ~M23 prints it.
final class Flashforge: Sendable {
    private let http: any HttpClient
    private let console: any ConsoleClient
    /// The pause before ~M29, which the printer needs after the last piece.
    private let saveDelayMillis: Int64

    init(http: any HttpClient, console: any ConsoleClient, saveDelayMillis: Int64 = Flashforge.saveDelayMillis) {
        self.http = http
        self.console = console
        self.saveDelayMillis = saveDelayMillis
    }

    /// Flashforge::test(): the local API's detail, or the serial console's ~M601.
    func test(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome {
        if printer.usesFlashforgeLocalApi {
            return await localApi(printer, "detail").fold(
                onSuccess: { _ in .success(.init(description: "")) },
                onFailure: { .failure(.init(message: $0.message.orEmpty)) }
            )
        }
        return await console.run(host: printer.host, port: Self.consolePort, messages: [Self.control]).fold(
            onSuccess: { .success(.init(description: "")) },
            onFailure: { .failure(.init(message: $0.message.orEmpty)) }
        )
    }

    /// Flashforge::upload().
    func upload(_ printer: PhysicalPrinter, _ gcode: File, _ name: String, _ startPrint: Bool, _ options: FlashforgeOptions?) async -> PrintHostUploadOutcome {
        if printer.usesFlashforgeLocalApi {
            await uploadLocalApi(printer, gcode, name, startPrint, options ?? FlashforgeOptions())
        } else {
            await uploadSerial(printer, gcode, name, startPrint)
        }
    }

    /// Flashforge::fetch_material_slots(): the slots of the printer's material
    /// station (matlStationInfo.slotInfos of detail), and whether it reports
    /// one: hasMatlStation, a slot count or any slot at all.
    func materialSlots(_ printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome {
        if printer.serialNumber.isEmpty || printer.apiKey.isEmpty {
            return .failure(.init(message: "Flashforge local API requires both serial number and access code."))
        }
        let body: String
        switch await localApi(printer, "detail") {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(.init(message: error.message.orEmpty))
        }
        guard let parsed = Self.parseJson(body) as? JsonObject else { return .failure(.init(message: Self.invalidJson)) }
        let detail = parsed["detail"] as? JsonObject ?? parsed
        let station = (detail["matlStationInfo"] ?? detail["MatlStationInfo"]) as? JsonObject
        let slotInfos = (station?["slotInfos"] ?? station?["SlotInfos"]).flatMap { try? $0.jsonArray }.map(Array.init) ?? []
        var reports = (Self.jsonInt(detail["hasMatlStation"]) ?? Self.jsonInt(detail["HasMatlStation"])).map { $0 != 0 } ?? false
        if let count = Self.jsonInt(station?["slotCnt"]) ?? Self.jsonInt(station?["SlotCnt"]) { reports = reports || count > 0 }
        if !slotInfos.isEmpty { reports = true }
        let slots = slotInfos.enumerated().map { index, element in
            let slot = element as? JsonObject ?? JsonObject([])
            return FlashforgeMaterialSlot(
                slotId: (slot["slotId"] as? JsonPrimitive)?.intOrNull ?? (index + 1),
                hasFilament: (slot["hasFilament"] as? JsonPrimitive)?.booleanOrNull ?? false,
                materialName: ((slot["materialName"] as? JsonPrimitive).flatMap { $0.isString ? $0 : nil })?.content ?? "",
                materialColor: ((slot["materialColor"] as? JsonPrimitive).flatMap { $0.isString ? $0 : nil })?.content ?? ""
            )
        }
        return .success(.init(slots: slots, supportsMaterialStation: reports))
    }

    /// Flashforge::upload() over the serial console.
    private func uploadSerial(_ printer: PhysicalPrinter, _ gcode: File, _ name: String, _ startPrint: Bool) async -> PrintHostUploadOutcome {
        // connect(): the console is opened and told which firmware it talks to.
        let connect = printer.gcodeFlavor == "klipper" ? Self.connectKlipper : Self.connectLegacy
        _ = await console.run(host: printer.host, port: Self.consolePort, messages: [Self.control, Self.deviceInfo, connect, Self.status])
        let stored = Self.sanitizeFilename(name, gcode.extension.isEmpty ? ".gcode" : ".\(gcode.extension)")
        // The file goes as raw bytes, a buffer at a time as it is read: the whole
        // file and its pieces in the heap ran the Android version out of memory
        // (Crashlytics bc7e5385). ISO 8859-1 carries every byte through a String
        // unchanged. A read error ends the pieces and fails the upload, as the
        // IOException the Kotlin sequence throws fails the console's run.
        var readError: (any Error)?
        let sent: Result<Void, any Error>
        do {
            let input = try FileHandle(forReadingFrom: gcode.url)
            defer { try? input.close() }
            var header: SerialMessage? = SerialMessage(message: "~M28 \(gcode.length()) 0:/user/\(stored)")
            let messages = AnyIterator<SerialMessage> {
                if let first = header {
                    header = nil
                    return first
                }
                do {
                    let piece = try input.readFully(Self.bufferSize)
                    return piece.isEmpty ? nil : SerialMessage(message: isoLatin1(piece), type: .data)
                } catch {
                    readError = error
                    return nil
                }
            }
            sent = await console.run(host: printer.host, port: Self.consolePort, messages: messages)
        } catch {
            sent = .failure(error)
        }
        if case .failure(let error) = sent { return .failure(.init(message: error.message.orEmpty)) }
        if let readError { return .failure(.init(message: readError.message.orEmpty)) }
        if case .failure(let error) = await console.run(host: printer.host, port: Self.consolePort, messages: [Self.saveFile], queueDelayMillis: saveDelayMillis) {
            return .failure(.init(message: error.message.orEmpty))
        }
        if !startPrint { return .success(.init(path: stored)) }
        // start_print()
        return await console.run(host: printer.host, port: Self.consolePort, messages: [SerialMessage(message: "~M23 0:/user/\(stored)")]).fold(
            onSuccess: { .success(.init(path: stored)) },
            onFailure: { .failure(.init(message: $0.message.orEmpty)) }
        )
    }

    /// Flashforge::upload_local_api(): uploadGcode, with the dialog's choices as headers.
    private func uploadLocalApi(
        _ printer: PhysicalPrinter,
        _ gcode: File,
        _ name: String,
        _ startPrint: Bool,
        _ options: FlashforgeOptions
    ) async -> PrintHostUploadOutcome {
        let stored = Self.sanitizeFilename(name, gcode.extension.isEmpty ? ".gcode" : ".\(gcode.extension)")
        let headers: LinkedHashMap<String, String> = [
            "serialNumber": printer.serialNumber,
            "checkCode": printer.apiKey,
            "fileSize": String(gcode.length()),
            "printNow": String(startPrint),
            "levelingBeforePrint": String(options.levelingBeforePrint),
            "flowCalibration": String(options.flowCalibration),
            "firstLayerInspection": "false",
            "timeLapseVideo": String(options.timeLapseVideo),
            "useMatlStation": String(options.useMaterialStation),
            "gcodeToolCnt": String(options.useMaterialStation ? options.mappings.count : 0),
            "materialMappings": Data(Self.materialMappings(options).utf8).base64EncodedString(),
        ]
        let body: String
        switch await http.postMultipart(
            url: Self.localApiUrl(printer.host, "uploadGcode"),
            headers: headers,
            fields: [:],
            fileField: "gcodeFile",
            fileName: stored,
            file: gcode
        ) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(.init(message: error.message.orEmpty))
        }
        if let refused = Self.validateLocalApiResponse(body) { return .failure(.init(message: refused)) }
        return .success(.init(path: stored))
    }

    /// request_local_api_json(): the printer's serial number and check code, posted to [path].
    private func localApi(_ printer: PhysicalPrinter, _ path: String) async -> Result<String, any Error> {
        let request = buildJsonObject {
            $0.put("serialNumber", printer.serialNumber)
            $0.put("checkCode", printer.apiKey)
        }.toString()
        let body: String
        switch await http.postJson(url: Self.localApiUrl(printer.host, path), headers: [:], body: request) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(error)
        }
        if let refused = Self.validateLocalApiResponse(body) { return .failure(IOException(refused)) }
        return .success(body)
    }

    static let consolePort = 8899
    static let localApiPort = 8898
    static let bufferSize = 4096
    static let saveDelayMillis: Int64 = 3_000
    static let invalidJson = "Flashforge returned an invalid JSON response."

    static let control = SerialMessage(message: "~M601 S1\r\n")
    static let connectKlipper = SerialMessage(message: "~M640\r\n")
    static let connectLegacy = SerialMessage(message: "~M650\r\n")
    static let deviceInfo = SerialMessage(message: "~M115\r\n")
    static let status = SerialMessage(message: "~M119\r\n")
    static let saveFile = SerialMessage(message: "~M29\r\n")

    /// make_http_url(): the address without its scheme, path or port, on the local API's port.
    static func localApiUrl(_ host: String, _ path: String) -> String { "http://\(hostName(host)):\(localApiPort)/\(path)" }

    /// extract_host_name(): a bare host up to its first slash, or the host of a URL.
    static func hostName(_ host: String) -> String {
        if !host.contains("://") { return host.substringBefore("/") }
        return uriHost(host) ?? host
    }

    /// sanitize_flashforge_filename(): the file's own name, where every byte
    /// but ASCII letters, digits, '.', '_' and '-' becomes '_'.
    static func sanitizeFilename(_ name: String, _ fallbackExtension: String = "") -> String {
        let base = name.substringAfterLast("/").substringAfterLast("\\")
        if base.isEmpty { return "print\(fallbackExtension)" }
        return String(base.utf8.map { byte -> Character in
            switch byte {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, UInt8(ascii: "."), UInt8(ascii: "_"), UInt8(ascii: "-"): Character(Unicode.Scalar(byte))
            default: "_"
            }
        })
    }

    /// validate_local_api_response(): an object whose code (or err) is 0;
    /// otherwise the printer's message. Null when the answer is good.
    static func validateLocalApiResponse(_ body: String) -> String? {
        guard let parsed = parseJson(body) as? JsonObject else { return invalidJson }
        guard let code = jsonInt(parsed["code"]) ?? jsonInt(parsed["err"]) else { return nil }
        if code == 0 { return nil }
        let message = ["message", "msg"].lazy.compactMap { key in
            (parsed[key] as? JsonPrimitive).flatMap { $0.isString ? $0.content : nil }
        }.first
        return "Flashforge local API error \(code): \((message?.isEmpty ?? true) ? "Request failed" : message!)"
    }

    /// extendedInfo()'s materialMappings: the JSON of the mappings, with its
    /// keys in nlohmann::json's own order, sorted.
    static func materialMappings(_ options: FlashforgeOptions) -> String {
        buildJsonArray { array in
            if options.useMaterialStation {
                for mapping in options.mappings {
                    array.addJsonObject {
                        $0.put("materialName", mapping.materialName)
                        $0.put("slotId", mapping.slotId)
                        $0.put("slotMaterialColor", mapping.slotMaterialColor)
                        $0.put("toolId", mapping.toolId)
                        $0.put("toolMaterialColor", mapping.toolMaterialColor)
                    }
                }
            }
        }.toString()
    }

    /// try_parse_json_int(): a number, a boolean or a string holding an integer.
    static func jsonInt(_ value: JsonElement?) -> Int? {
        guard let primitive = value as? JsonPrimitive else { return nil }
        if !primitive.isString {
            if let number = primitive.intOrNull { return number }
            if let flag = primitive.booleanOrNull { return flag ? 1 : 0 }
            return nil
        }
        let text = primitive.content.trim()
        guard !text.isEmpty, let number = Int64(text) else { return nil }
        // Kotlin's toInt() of the Long keeps its low 32 bits.
        return Int(Int32(truncatingIfNeeded: number))
    }

    private static func parseJson(_ body: String) -> JsonElement? { try? Json.parseToJsonElement(body) }

    /// FLASHFORGE_DISCOVERY_MESSAGE, which the printers answer on port 48899.
    static let discoveryMessage: [UInt8] = [0x77, 0x77, 0x77, 0x2e, 0x75, 0x73, 0x72, 0x22, 0x65, 0x36, 0xc0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    static let discoveryPort = 48899
    static let discoveryListenPort = 18007

    /// parse_discovery_response(): the printer's name in the first 32 bytes
    /// and its serial number at 0x92, up to their first zero byte.
    static func parseDiscoveryResponse(_ response: [UInt8], _ ipAddress: String) -> FlashforgeDiscoveredPrinter? {
        if response.count < responseSize { return nil }
        let name = nullTerminated(response, 0, 32)
        let serial = nullTerminated(response, serialOffset, 32)
        if name.isEmpty && serial.isEmpty { return nil }
        return FlashforgeDiscoveredPrinter(name: name, serialNumber: serial, ipAddress: ipAddress)
    }

    private static func nullTerminated(_ data: [UInt8], _ from: Int, _ length: Int) -> String {
        isoLatin1(data[from..<(from + length)]).substringBefore("\u{0}").trim()
    }

    private static let responseSize = 0xC4
    private static let serialOffset = 0x92
}

/// String(bytes, ISO_8859_1): every byte the character of its value.
private extension FileHandle {
    /// Fills a buffer of [count] bytes from the file as far as it goes; empty at its end.
    func readFully(_ count: Int) throws -> Data {
        var filled = Data()
        while filled.count < count {
            guard let read = try read(upToCount: count - filled.count), !read.isEmpty else { break }
            filled.append(read)
        }
        return filled
    }
}

func isoLatin1<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    var text = ""
    text.unicodeScalars.append(contentsOf: bytes.map { Unicode.Scalar($0) })
    return text
}

/// java.net.URI(text).host: the host of a URL, nil when it has none.
func uriHost(_ text: String) -> String? {
    guard let host = URLComponents(string: text)?.host, !host.isEmpty else { return nil }
    // URI writes an IPv6 host in its brackets.
    return host.contains(":") ? "[\(host)]" : host
}

/// Flashforge::discover_printers(): the discovery message is broadcast to the
/// networks of the machine (and the usual home ones) from port 18007, and the
/// printers answer there. A round ends after 10 seconds, or 1.5 seconds after
/// the last answer once one came; up to three rounds run until one finds a
/// printer.
public final class FlashforgeDiscovery: Sendable {
    private let timeoutMillis: Int64
    private let idleTimeoutMillis: Int64
    private let maxRetries: Int

    public init(timeoutMillis: Int64 = 10_000, idleTimeoutMillis: Int64 = 1_500, maxRetries: Int = 3) {
        self.timeoutMillis = timeoutMillis
        self.idleTimeoutMillis = idleTimeoutMillis
        self.maxRetries = maxRetries
    }

    public func discover() async -> FlashforgeDiscoveryOutcome {
        await onIoThread { [self] flag in
            // iOS: without the entitlement no broadcast goes, a datagram to one address does.
            let addresses = broadcastAddresses() + NetworkInterface.localNetworks().flatMap(\.neighbours)
            var byIp: [String: FlashforgeDiscoveredPrinter] = [:]
            do {
                for _ in 0..<max(maxRetries, 1) {
                    let socket = try DatagramChannel.open(ipv4: true)
                    defer { socket.close() }
                    try socket.setBroadcast()
                    try socket.setReuseAddress()
                    try socket.bind(port: Flashforge.discoveryListenPort)
                    var refusals: [any Error] = []
                    for address in addresses {
                        do {
                            try socket.send(Flashforge.discoveryMessage, address, Flashforge.discoveryPort)
                        } catch {
                            refusals.append(error)
                        }
                    }
                    // iOS: a round that could send nothing waits for no answer.
                    if refusals.count == addresses.count, let refused = refusals.first {
                        return .failure(.init(message: Self.refusal(refused)))
                    }
                    try socket.configureNonBlocking()
                    let start = currentTimeMillis()
                    var lastReply = start
                    while true {
                        let now = currentTimeMillis()
                        if now - start >= timeoutMillis { break }
                        if !byIp.isEmpty && now - lastReply >= idleTimeoutMillis { break }
                        // delay(POLL_MILLIS) between empty reads: a poll of the same length.
                        guard let (response, from) = try socket.receive(capacity: 512) else {
                            _ = DatagramChannel.select([socket], timeoutMillis: Self.pollMillis)
                            if flag.isCancelled { break }
                            continue
                        }
                        let ip = from.hostAddress
                        if let printer = Flashforge.parseDiscoveryResponse(response, ip) {
                            byIp[ip] = printer
                            lastReply = currentTimeMillis()
                        }
                        // ensureActive()
                        if flag.isCancelled { break }
                    }
                    if !byIp.isEmpty || flag.isCancelled { break }
                }
            } catch {
                return .failure(.init(message: error.message.orEmpty))
            }
            // sortedMapOf(): by the address; then by the name and the address.
            let printers = byIp.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }.compactMap { byIp[$0] }
                .stableSorted { lhs, rhs in
                    if lhs.name != rhs.name { return lhs.name.utf16.lexicographicallyPrecedes(rhs.name.utf16) }
                    return lhs.ipAddress.utf16.lexicographicallyPrecedes(rhs.ipAddress.utf16)
                }
            if printers.isEmpty { return .failure(.init(message: "No Flashforge printers were discovered on the local network.")) }
            return .success(.init(printers: printers))
        }
    }

    /// iOS: why the broadcast did not go, with what an app needs for it.
    private static func refusal(_ error: any Error) -> String {
        let reason = "The discovery broadcast could not be sent: \(error.message.orEmpty)."
        return sendRefused(error) ? reason + " Allow the app the local network in Settings, Privacy & Security." : reason
    }

    /// get_discovery_broadcast_addresses(): 255.255.255.255, 192.168.0.255,
    /// 192.168.1.255 and the .255 of every IPv4 address of the machine.
    private func broadcastAddresses() -> [InetAddress] {
        var addresses: Set<String> = ["255.255.255.255", "192.168.0.255", "192.168.1.255"]
        for address in NetworkInterface.getNetworkInterfaces().flatMap(\.inetAddresses) where address.isIPv4 && address.address[0] != 127 {
            let bytes = address.address
            addresses.insert("\(bytes[0]).\(bytes[1]).\(bytes[2]).255")
        }
        // sortedSetOf(): in String's order.
        return addresses.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }.compactMap(InetAddress.getByName)
    }

    private static let pollMillis = 50
}
