// Port of :network:printhost FlashforgeTest.kt of the Android version.

import CoreModel
import Foundation
@testable import NetworkPrintHost
import Testing

@Suite struct FlashforgeTests {
    @Test func theSerialConsoleAnnouncesTheFileSendsItInPiecesSavesItAndPrintsIt() async throws {
        let console = RecordingConsole()
        let uploader = PrintHostUploader(http: RecordingHttp(), console: console, flashforgeSaveDelayMillis: 0)
        let printer = printer(host: "192.168.1.30", extra: ["gcode_flavor": "klipper"])
        let gcode = try gcode(5000)

        let tested = await uploader.test(printer: printer)
        let outcome = await uploader.upload(printer: printer, gcode: gcode, name: "Мой куб.gcode", startPrint: true)

        #expect(tested == .success(.init(description: "")))
        // sanitize_flashforge_filename(): every byte but ASCII letters, digits, '.', '_' and '-' becomes '_'.
        let stored = "_____________.gcode"
        #expect(outcome == .success(.init(path: stored)))
        let runs = console.runs
        try #require(runs.count == 5)
        #expect(runs[0].messages == ["~M601 S1\r\n"])
        // connect(): a Klipper firmware is told so with ~M640.
        #expect(runs[1].messages == ["~M601 S1\r\n", "~M115\r\n", "~M640\r\n", "~M119\r\n"])
        #expect(runs[2].messages.first == "~M28 5000 0:/user/\(stored)")
        // Kotlin's length: UTF-16 units, as a String of ISO 8859-1 has one per byte.
        #expect(runs[2].messages.dropFirst().map(\.utf16.count) == [4096, 904])
        #expect(runs[2].types.dropFirst().allSatisfy { $0 == .data })
        #expect(runs[3].messages == ["~M29\r\n"])
        #expect(runs[4].messages == ["~M23 0:/user/\(stored)"])
        #expect(runs.allSatisfy { $0.host == "192.168.1.30" && $0.port == 8899 })
    }

    @Test func theLocalAPITakesTheFileWithTheDialogsChoices() async throws {
        let http = RecordingHttp(answer: #"{"code": 0, "message": "Success"}"#)
        let uploader = PrintHostUploader(http: http, console: RecordingConsole())
        let printer = printer(host: "http://192.168.1.31/", extra: ["flashforge_serial_number": "SNMOMC9900001", "printhost_apikey": "1234"])
        let mapping = FlashforgeMapping(toolId: 0, slotId: 2, materialName: "PLA", toolMaterialColor: "#FF0000", slotMaterialColor: "#FE0000")
        let options = FlashforgeOptions(levelingBeforePrint: true, timeLapseVideo: false, useMaterialStation: true, mappings: [mapping], flowCalibration: true)

        let outcome = await uploader.upload(printer: printer, gcode: try gcode(10), name: "plate.gcode", startPrint: true, options: PrintOptions(flashforge: options))

        #expect(outcome == .success(.init(path: "plate.gcode")))
        let request = try #require(http.multipart.single)
        // make_http_url(): the host of the URL, on port 8898.
        #expect(request.url == "http://192.168.1.31:8898/uploadGcode")
        #expect(request.fileField == "gcodeFile")
        #expect(request.headers["serialNumber"] == "SNMOMC9900001")
        #expect(request.headers["checkCode"] == "1234")
        #expect(request.headers["fileSize"] == "10")
        #expect(request.headers["printNow"] == "true")
        #expect(request.headers["levelingBeforePrint"] == "true")
        #expect(request.headers["flowCalibration"] == "true")
        #expect(request.headers["timeLapseVideo"] == "false")
        #expect(request.headers["useMatlStation"] == "true")
        #expect(request.headers["gcodeToolCnt"] == "1")
        #expect(
            String(decoding: Data(base64Encoded: request.headers["materialMappings"] ?? "") ?? Data(), as: UTF8.self)
                == ##"[{"materialName":"PLA","slotId":2,"slotMaterialColor":"#FE0000","toolId":0,"toolMaterialColor":"#FF0000"}]"##
        )
        // The printer refusing is reported with its code and words.
        let refused = PrintHostUploader(http: RecordingHttp(answer: #"{"code": 3, "msg": "busy"}"#), console: RecordingConsole())
        #expect(
            await refused.upload(printer: printer, gcode: try gcode(10), name: "plate.gcode", startPrint: false)
                == .failure(.init(message: "Flashforge local API error 3: busy"))
        )
    }

    @Test func theLocalAPIReportsTheSlotsOfTheMaterialStation() async throws {
        let http = RecordingHttp(
            answer: """
                {"code":0,"detail":{"hasMatlStation":true,"matlStationInfo":{"slotCnt":4,"slotInfos":[
                    {"slotId":1,"hasFilament":true,"materialName":"PLA","materialColor":"#FFFFFF"},
                    {"slotId":2,"hasFilament":false,"materialName":"","materialColor":""}]}}}
                """
        )
        let printer = printer(extra: ["flashforge_serial_number": "SN1", "printhost_apikey": "code"])

        let outcome = await PrintHostUploader(http: http, console: RecordingConsole()).flashforgeSlots(printer: printer)

        #expect(
            outcome == .success(
                .init(
                    slots: [
                        FlashforgeMaterialSlot(slotId: 1, hasFilament: true, materialName: "PLA", materialColor: "#FFFFFF"),
                        FlashforgeMaterialSlot(slotId: 2, hasFilament: false, materialName: "", materialColor: ""),
                    ],
                    supportsMaterialStation: true
                )
            )
        )
        #expect(http.json.single?.0 == "http://192.168.1.30:8898/detail")
        #expect(http.json.single?.1 == #"{"serialNumber":"SN1","checkCode":"code"}"#)
    }

    @Test func aDiscoveryAnswerNamesThePrinterAndItsSerialNumber() {
        var answer = [UInt8](repeating: 0, count: 0xC4)
        answer.replaceSubrange(0..<13, with: Array("Adventurer 5M".utf8))
        answer.replaceSubrange(0x92..<(0x92 + 13), with: Array("SNMOMC9900001".utf8))

        let printer = Flashforge.parseDiscoveryResponse(answer, "192.168.1.30")

        #expect(printer?.name == "Adventurer 5M")
        #expect(printer?.serialNumber == "SNMOMC9900001")
        #expect(Flashforge.parseDiscoveryResponse([UInt8](repeating: 0, count: 0x40), "192.168.1.30") == nil)
    }

    @Test func theSendDialogFeedsEveryFilamentFromALoadedSlotOfItsKind() {
        let slots = [
            FlashforgeMaterialSlot(slotId: 1, hasFilament: true, materialName: "PLA Silk", materialColor: "#FF0000"),
            FlashforgeMaterialSlot(slotId: 2, hasFilament: true, materialName: "PLA", materialColor: "#00FF00"),
            FlashforgeMaterialSlot(slotId: 3, hasFilament: true, materialName: "PLA", materialColor: "#FF1010"),
            FlashforgeMaterialSlot(slotId: 4, hasFilament: false, materialName: "", materialColor: ""),
        ]
        let filaments = [SentFilament(color: "#FF0000", type: "PLA", tool: 0), SentFilament(color: "#000000", type: "PETG", tool: 1)]

        // normalize_material(): silk is its own kind; ASA counts as ABS.
        #expect(FlashforgeSend.normalizeMaterial(material: "PLA Silk") == "SILK")
        #expect(FlashforgeSend.normalizeMaterial(material: "asa") == "ABS")
        let assigned = FlashforgeSend.autoAssign(filaments: filaments, slots: slots)
        // The red PLA takes the red PLA slot, not the red silk one; nothing holds PETG.
        #expect(assigned == [3, nil])
        #expect(
            FlashforgeSend.validate(useMaterialStation: true, filaments: filaments, assigned: assigned, slots: slots)
                == "Each project material must be assigned to an IFS slot before printing."
        )
        #expect(
            FlashforgeSend.validate(useMaterialStation: false, filaments: filaments, assigned: assigned, slots: slots)
                == "This plate uses multiple materials. Enable IFS and assign each tool to a printer slot."
        )
        #expect(FlashforgeSend.validate(useMaterialStation: true, filaments: Array(filaments.prefix(1)), assigned: Array(assigned.prefix(1)), slots: slots) == nil)
        #expect(
            FlashforgeSend.mappings(filaments: filaments, assigned: assigned, slots: slots)
                == [FlashforgeMapping(toolId: 0, slotId: 3, materialName: "PLA", toolMaterialColor: "#FF0000", slotMaterialColor: "#FF1010")]
        )
    }

    private func printer(host: String = "192.168.1.30", extra: LinkedHashMap<String, String> = [:]) -> PhysicalPrinter {
        let settings: LinkedHashMap<String, String> = ["host_type": "flashforge", "print_host": host]
        return PhysicalPrinter(name: "Test", settings: ModelSettings(settings.merging(extra)))
    }

    private func gcode(_ size: Int) throws -> File {
        let file = try File.createTempFile("orcinus", ".gcode")
        try file.writeBytes(Data(repeating: UInt8(ascii: "G"), count: size))
        return file
    }
}

private final class RecordingConsole: ConsoleClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _runs: [Run] = []

    var runs: [Run] { lock.withLock { _runs } }

    struct Run {
        let host: String
        let port: Int
        let messages: [String]
        let types: [SerialMessage.MessageType]
    }

    func run(host: String, port: Int, messages: any Sequence<SerialMessage>, queueDelayMillis: Int64) async -> Result<Void, any Error> {
        let taken = Array(messages)
        lock.withLock { _runs.append(Run(host: host, port: port, messages: taken.map(\.message), types: taken.map(\.type))) }
        return .success(())
    }
}

private final class RecordingHttp: HttpClient, @unchecked Sendable {
    private let answer: String
    private let lock = NSLock()
    private var _multipart: [Multipart] = []
    private var _json: [(String, String)] = []

    init(answer: String = "{}") {
        self.answer = answer
    }

    var multipart: [Multipart] { lock.withLock { _multipart } }
    var json: [(String, String)] { lock.withLock { _json } }

    struct Multipart {
        let url: String
        let headers: LinkedHashMap<String, String>
        let fileField: String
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
        lock.withLock { _multipart.append(Multipart(url: url, headers: headers, fileField: fileField)) }
        return .success(answer)
    }

    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        .success(answer)
    }

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error> {
        lock.withLock { _json.append((url, body)) }
        return .success(answer)
    }

    func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> { .success(answer) }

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
        .success(answer)
    }

    func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error> { .success(answer) }

    func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error> { .success("{}") }
}
