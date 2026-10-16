// Port of :network:printhost ElegooLinkTest.kt of the Android version.

import CoreModel
import Foundation
@testable import NetworkPrintHost
import Testing

@Suite struct ElegooLinkTests {
    @Test func thePrinterModelTellsElegoosThreeProtocolsApart() {
        #expect(ElegooKind.of(printerModel: "Elegoo Centauri Carbon") == .cc)
        #expect(ElegooKind.of(printerModel: "Elegoo Centauri") == .cc)
        #expect(ElegooKind.of(printerModel: "Elegoo Centauri Carbon 2") == .cc2)
        #expect(ElegooKind.of(printerModel: "Elegoo Centauri 2 ") == .cc2)
        #expect(ElegooKind.of(printerModel: "Elegoo Neptune 4 Pro") == .other)
    }

    @Test func aCentauriCarbonTakesTheFileInPiecesAndStartsItOverItsWebSocket() async throws {
        let http = ElegooHttp(page: "<title>ELEGOO</title>", piece: #"{"code":"000000"}"#)
        let socket = ScriptedSocket(
            #"{"Status":{"CurrentStatus":[8]}}"#,
            #"{"Status":{"CurrentStatus":[0]}}"#,
            #"{"Data":{"Cmd":128,"Data":{"Ack":0}}}"#
        )
        let uploader = PrintHostUploader(http: http, webSocket: socket, elegooStartDelayMillis: 0)
        let printer = printer("Elegoo Centauri Carbon")
        let options = ElegooOptions(timeLapse: true, heatedBedLeveling: false, bedType: ElegooOptions.bedTypePc)

        let outcome = await uploader.upload(printer: printer, gcode: try gcode(2_500_000), name: "cube.gcode", startPrint: true, options: PrintOptions(elegoo: options))

        #expect(outcome == .success(.init(path: "cube.gcode")))
        #expect(http.gets == ["http://192.168.1.20/"])
        #expect(http.parts.map { "\($0.offset) \($0.length)" } == ["0 1048576", "1048576 1048576", "2097152 402848"])
        let first = try #require(http.parts.first)
        #expect(first.url == "http://192.168.1.20/uploadFile/upload")
        #expect(first.fields["Check"] == "1")
        #expect(first.fields["TotalSize"] == "2500000")
        #expect(Set(http.parts.map { $0.fields["Uuid"] }).count == 1)
        // bbl_calc_md5() writes upper-case hex.
        #expect(first.fields["S-File-MD5"] == first.fields["S-File-MD5"]?.uppercased())
        #expect(socket.url == "ws://192.168.1.20:3030/websocket")
        // The status is asked again while the printer checks the file (8), then the print starts.
        #expect(try socket.sent.map { try Json.parseToJsonElement($0).jsonObject.getValue("Data").jsonObject.getValue("Cmd").jsonPrimitive.int } == [0, 0, 128])
        let start = try Json.parseToJsonElement(try #require(socket.sent.last)).jsonObject.getValue("Data").jsonObject.getValue("Data").jsonObject
        #expect(try start.getValue("Filename").jsonPrimitive.content == "/local/cube.gcode")
        #expect(try start.getValue("Tlp_Switch").jsonPrimitive.int == 1)
        #expect(try start.getValue("Calibration_switch").jsonPrimitive.int == 0)
        #expect(try start.getValue("PrintPlatformType").jsonPrimitive.int == 1)
    }

    @Test func aCentauriCarbonThatRefusesThePrintSaysWhy() async throws {
        let http = ElegooHttp(page: "ELEGOO", piece: #"{"code":"000000"}"#)
        let socket = ScriptedSocket(#"{"Status":{"CurrentStatus":[0]}}"#, #"{"Data":{"Cmd":128,"Data":{"Ack":1}}}"#)

        let outcome = await PrintHostUploader(http: http, webSocket: socket, elegooStartDelayMillis: 0)
            .upload(printer: printer("Elegoo Centauri Carbon"), gcode: try gcode(10), name: "cube.gcode", startPrint: true)

        #expect(
            outcome == .failure(
                .init(message: "The printer is busy, Please check the device page for the file and try to start printing again. Error code: 1")
            )
        )
        // uploadPart(): a refused piece names its code and fields.
        #expect(ElegooLink.ccPieceError(#"{"code":"100002","messages":[{"field":"File","message":"bad"}]}"#) == "Error code: 100002\nFile:bad\n")
    }

    @Test func aCentauriCarbon2AnswersItsSerialNumberAndTakesTheFileByPUT() async throws {
        let http = ElegooHttp(info: #"{"error_code":0,"system_info":{"sn":"F01ABC"}}"#, put: #"{"error_code":0}"#)
        let uploader = PrintHostUploader(http: http, webSocket: ScriptedSocket())
        let printer = printer("Elegoo Centauri Carbon 2", host: "192.168.1.21")

        let tested = await uploader.test(printer: printer)
        let outcome = await uploader.upload(printer: printer, gcode: try gcode(1_500_000), name: "cube.gcode", startPrint: true)

        #expect(tested == .success(.init(description: "F01ABC")))
        #expect(http.gets.first == "http://192.168.1.21/system/info?X-Token=123456")
        #expect(http.getHeaders.first?["X-Token"] == "123456")
        #expect(outcome == .success(.init(path: "cube.gcode")))
        #expect(http.puts.map { $0.headers["Content-Range"] } == ["bytes 0-1048575/1500000", "bytes 1048576-1499999/1500000"])
        let md5 = http.puts.first?.headers["X-File-MD5"] ?? ""
        #expect(md5.lowercased() == md5)
        #expect(http.puts.first?.url == "http://192.168.1.21/upload")
        // The page asks the serial number the test learnt, without a request.
        #expect(await uploader.serialNumber(printer: printer, lookUp: false) == "F01ABC")
        // A Centauri Carbon 2 only stores the file.
        #expect(!printer.canStartPrint)
    }

    private func printer(_ model: String, host: String = "192.168.1.20") -> PhysicalPrinter {
        PhysicalPrinter(name: "Test", settings: ModelSettings(["host_type": "elegoolink", "print_host": host, "printer_model": model]))
    }

    private func gcode(_ size: Int) throws -> File {
        let file = try File.createTempFile("orcinus", ".gcode")
        try file.writeBytes(Data((0..<size).map { UInt8($0 % 251) }))
        return file
    }
}

private final class ElegooHttp: HttpClient, @unchecked Sendable {
    private let page: String
    private let piece: String
    private let info: String
    private let put: String
    private let lock = NSLock()
    private var _gets: [String] = []
    private var _getHeaders: [LinkedHashMap<String, String>] = []
    private var _parts: [Part] = []
    private var _puts: [Put] = []

    init(page: String = "", piece: String = "{}", info: String = "{}", put: String = "{}") {
        self.page = page
        self.piece = piece
        self.info = info
        self.put = put
    }

    var gets: [String] { lock.withLock { _gets } }
    var getHeaders: [LinkedHashMap<String, String>] { lock.withLock { _getHeaders } }
    var parts: [Part] { lock.withLock { _parts } }
    var puts: [Put] { lock.withLock { _puts } }

    struct Part {
        let url: String
        let fields: LinkedHashMap<String, String>
        let offset: Int64
        let length: Int64
    }

    struct Put {
        let url: String
        let headers: LinkedHashMap<String, String>
        let size: Int
    }

    func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
        lock.withLock {
            _gets.append(url)
            _getHeaders.append(headers)
        }
        return .success(url.contains("system/info") ? info : page)
    }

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
        lock.withLock { _parts.append(Part(url: url, fields: fields, offset: offset, length: length)) }
        return .success(piece)
    }

    func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error> {
        lock.withLock { _puts.append(Put(url: url, headers: headers, size: body.count)) }
        return .success(put)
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
        .success("{}")
    }

    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        .success("{}")
    }

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error> { .success("{}") }

    func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error> { .success("{}") }
}

/// A WebSocket that answers every receive with the next of its [answers].
private final class ScriptedSocket: WebSocketClient, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [String]
    private var _sent: [String] = []
    private var _url: String?

    init(_ answers: String...) {
        queue = answers
    }

    var sent: [String] { lock.withLock { _sent } }
    var url: String? { lock.withLock { _url } }

    func exchange(url: String, messages: [String], expect: String?) async -> Result<String?, any Error> { .success(nil) }

    func converse<T: Sendable>(url: String, talk: (any WebSocketConversation) async -> T) async -> Result<T, any Error> {
        lock.withLock { _url = url }
        return .success(await talk(Conversation(socket: self)))
    }

    private struct Conversation: WebSocketConversation {
        let socket: ScriptedSocket

        func send(_ text: String) { socket.lock.withLock { socket._sent.append(text) } }

        func receive(timeoutMillis: Int64) async -> String? {
            socket.lock.withLock { socket.queue.isEmpty ? nil : socket.queue.removeFirst() }
        }
    }
}
