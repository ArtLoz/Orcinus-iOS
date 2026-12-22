// Port of :network:printhost PrintHostUploaderTest.kt of the Android version.

import CoreModel
import Foundation
@testable import NetworkPrintHost
import Synchronization
import Testing

@Suite struct PrintHostUploaderTests {
    @Test func octoPrintTakesTheFileAndWhetherToPrintInOneRequest() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "OctoPrint 1.9.3"}"#)
        let printer = printer("octoprint", "http://192.168.1.50", "abcdef")

        let outcome = await PrintHostUploader(http: http).upload(printer: printer, gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        let request = try #require(http.multipart.single)
        #expect(request.url == "http://192.168.1.50/api/files/local")
        #expect(request.headers["X-Api-Key"] == "abcdef")
        #expect(request.fields["print"] == "true")
        #expect(request.fileName == "plate.gcode")
    }

    @Test func octoPrintTrustsThePrintersHTTPSCAFileDuetDoesNotTakeOne() async throws {
        final class Trusting: HttpClientForwarder, @unchecked Sendable {
            let trusted = Mutex<[String]>([])

            override func withCaFile(_ path: String) -> any HttpClient {
                trusted.withLock { $0.append(path) }
                return self
            }
        }
        let http = Trusting(FakeHttpClient(answer: .success("{}")))
        let ca: LinkedHashMap<String, String> = ["printhost_cafile": "/certificates/home.pem"]

        _ = await PrintHostUploader(http: http).upload(printer: printer("octoprint", "https://octopi.local", "key", ca), gcode: try gcode(), name: "plate.gcode", startPrint: false)
        _ = await PrintHostUploader(http: http).test(printer: printer("duet", "duet.local", "", ca))

        #expect(http.trusted.withLock { $0 } == ["/certificates/home.pem"])
    }

    @Test func aCAFileThatCannotBeReadFailsTheHTTPSRequestAsCurlsCAINFODoes() async throws {
        let file = try File.createTempFile("orcinus", ".pem")
        try file.writeText("not a certificate")
        defer { file.delete() }

        let answer = await UrlConnectionHttpClient().withCaFile(file.path).get(url: "https://127.0.0.1:9/", headers: [:])

        #expect((answer.exceptionOrNull()?.message ?? "").hasPrefix("Problem with the SSL CA cert"))
    }

    @Test func moonrakerUploadsIntoTheGcodesRootAndStartsThePrintWithThePathTheHostStored() async throws {
        let http = FakeHttpClient(answer: .success(#"{"result": {"item": {"path": "orcinus/plate.gcode"}}}"#), info: #"{"result": {"klippy_state": "ready"}}"#)
        let printer = printer("moonraker", "192.168.1.60", "key")

        let outcome = await PrintHostUploader(http: http).upload(printer: printer, gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "orcinus/plate.gcode")))
        let upload = try #require(http.multipart.single)
        // A host without a scheme is reached over http (OctoPrint::make_url).
        #expect(upload.url == "http://192.168.1.60/server/files/upload")
        #expect(upload.fields["root"] == "gcodes")
        let start = try #require(http.json.single)
        #expect(start.url == "http://192.168.1.60/printer/print/start")
        #expect(start.body == #"{"filename":"orcinus/plate.gcode"}"#)
    }

    @Test func moonrakerOnlyUploadsWhenThePrintIsNotToStart() async throws {
        let http = FakeHttpClient(answer: .success(#"{"result": {"item": {"path": "plate.gcode"}}}"#), info: #"{"result": {"klippy_state": "ready"}}"#)

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("moonraker", "http://host/", "k"), gcode: try gcode(), name: "plate.gcode", startPrint: false)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        #expect(http.json.isEmpty)
        // A host that ends with a slash keeps its one separator.
        #expect(http.multipart.single?.url == "http://host/server/files/upload")
    }

    @Test func aHostThatRefusesTheUploadIsReported() async throws {
        let http = FakeHttpClient(answer: .failure(HttpStatusException(status: 403, body: "Forbidden")), info: #"{"api": "0.1", "text": "OctoPrint 1.9.3"}"#)

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("octoprint", "http://host", "k"), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        // PrintHost::format_error(): the status and the body, untranslated.
        #expect(outcome == .failure(.init(message: "HTTP 403: Forbidden", text: [OrcaText(msgid: "HTTP 403: Forbidden")])))
    }

    @Test func aK2TakesTheFileWithoutAFolderAndPrintsEveryFilamentFromTheSlotChosenForIt() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"model": "F008"}"#)
        let socket = FakeWebSocket()
        let slots = [
            PrinterSlot(toolId: "T1C", type: "PLA", color: "#FFFFFF", boxId: 1, materialId: 2),
            PrinterSlot(toolId: "T1A", type: "PETG", color: "#000000", boxId: 1, materialId: 0),
        ]

        let outcome = await PrintHostUploader(http: http, webSocket: socket).upload(
            printer: printer("crealityprint", "192.168.1.70", "token"),
            gcode: try gcode(),
            name: "my plate.gcode",
            startPrint: true,
            options: PrintOptions(selfTest: true, slots: slots)
        )

        // safe_filename(): the printer stores no spaces.
        #expect(outcome == .success(.init(path: "my_plate.gcode")))
        #expect(http.gets == ["http://192.168.1.70/info"])
        let upload = try #require(http.multipart.single)
        #expect(upload.url == "http://192.168.1.70/upload/my_plate.gcode")
        #expect(upload.headers["Authorization"] == "Bearer token")
        // A K2 prints from its boxes and takes no folder.
        #expect(upload.fields["path"] == nil)
        // start_print(): the slots of the filaments, then the print.
        let exchange = try #require(socket.exchanges.single)
        #expect(exchange.url == "ws://192.168.1.70:9999/")
        try #require(exchange.messages.count == 2)
        let colorMatch = try parse(exchange.messages[0]).getValue("params").jsonObject.getValue("colorMatch").jsonObject
        #expect(try colorMatch.getValue("path").jsonPrimitive.content == "/mnt/UDISK/printer_data/gcodes/my_plate.gcode")
        let first = try colorMatch.getValue("list").jsonArray[0].jsonObject
        // The id is the G-code's own tool, not the slot: the firmware matches by it.
        #expect(try first.getValue("id").jsonPrimitive.content == "T1A")
        #expect(try first.getValue("materialId").jsonPrimitive.content == "2")
        #expect(try colorMatch.getValue("list").jsonArray[1].jsonObject.getValue("id").jsonPrimitive.content == "T1B")
        let print = try parse(exchange.messages[1]).getValue("params").jsonObject.getValue("multiColorPrint").jsonObject
        #expect(try print.getValue("enableSelfTest").jsonPrimitive.content == "1")
    }

    @Test func aPrintFromTheSpoolHolderOnlyOpensTheFile() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"model": "F008"}"#)
        let socket = FakeWebSocket()

        _ = await PrintHostUploader(http: http, webSocket: socket).upload(
            printer: printer("crealityprint", "http://k2.local/", ""),
            gcode: try gcode(),
            name: "plate.gcode",
            startPrint: true,
            options: PrintOptions(slots: [PrinterSlot(toolId: "T0A", type: "PLA", color: "#FFFFFF", boxId: 0, materialId: 0)])
        )

        let messages = try #require(socket.exchanges.single).messages
        #expect(messages.count == 1)
        #expect(messages.first?.contains("printprt:/mnt/UDISK/printer_data/gcodes/plate.gcode") == true)
        #expect(socket.exchanges.single?.url == "ws://k2.local:9999/")
    }

    @Test func aCrealityPrinterWithoutMaterialBoxesPrintsFromItsOwnFolder() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"model": "K1C"}"#)
        let socket = FakeWebSocket()

        _ = await PrintHostUploader(http: http, webSocket: socket).upload(printer: printer("crealityprint", "10.0.0.2", ""), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(http.multipart.single?.fields["path"] == "")
        #expect(socket.exchanges.single?.messages.single?.contains("printprt:/usr/data/printer_data/gcodes/plate.gcode") == true)
    }

    @Test func theSlotsOfTheMaterialBoxesAreReadAsTheDesktopDialogReadsThem() async throws {
        let socket = FakeWebSocket(
            answer: """
                {"boxsInfo": {"materialBoxs": [
                  {"id": 0, "type": 1, "materials": [{"id": 0, "type": "PLA", "color": "#0FFFFFF"}]},
                  {"id": 1, "type": 0, "state": 1, "materials": [
                    {"id": 0, "type": "PLA", "color": "#0112233"},
                    {"id": 1, "type": "PETG", "color": "#0AABBCC"}
                  ]},
                  {"id": 2, "type": 0, "state": 0, "materials": [{"id": 0, "type": "ABS", "color": "#0000000"}]}
                ]}}
                """
        )

        let outcome = await PrintHostUploader(http: FakeHttpClient(answer: .success("{}"), info: #"{"model": "F008"}"#), webSocket: socket)
            .printerSlots(printer: printer("crealityprint", "k2", ""))

        guard case .success(let found) = outcome else { Issue.record("\(outcome)"); return }
        let slots = found.slots
        // A K2 Plus, which prints from its boxes (supports_multi_color_print()).
        #expect(found.multiColor)
        #expect(found.modelName == "K2 Plus")
        // The inactive box 2 is left out; Creality's "#0RRGGBB" becomes "#RRGGBB".
        #expect(slots.map(\.toolId) == ["T0A", "T1A", "T1B"])
        #expect(slots[1].color == "#112233")
        #expect(slots[0].label == "Ext - PLA")
        #expect(slots[2].label == "1B - PETG")
        #expect(socket.exchanges.single?.messages.single?.contains("boxsInfo") == true)

        // A printer of another platform maps nothing, and its boxes are not asked for.
        let k1 = FakeWebSocket(answer: "{}")
        guard case .success(let other) = await PrintHostUploader(http: FakeHttpClient(answer: .success("{}"), info: #"{"model": "K1C"}"#), webSocket: k1)
            .printerSlots(printer: printer("crealityprint", "k1", "")) else { Issue.record("no slots"); return }
        #expect(!other.multiColor)
        #expect(other.modelName == "unknown (K1C)")
        #expect(other.slots.isEmpty)
        #expect(k1.exchanges.isEmpty)
    }

    @Test func aHostIsTestedBeforeTheFileGoesAndAFailedTestIsTheUploadsError() async throws {
        // OctoPrint::upload_inner_with_host(): test() first; another host there is a mismatch.
        let klipper = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "Klipper"}"#)
        let mismatched = await PrintHostUploader(http: klipper).upload(printer: printer("octoprint", "host", ""), gcode: try gcode(), name: "plate.gcode", startPrint: true)
        #expect(
            mismatched == .failure(
                .init(message: "Mismatched type of print host: Klipper", text: [OrcaText(msgid: "Mismatched type of print host: %s", args: ["Klipper"])])
            )
        )
        #expect(klipper.multipart.isEmpty)

        // Moonraker::upload(): server/info without result.klippy_state.
        let notMoonraker = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1"}"#)
        let moonraker = await PrintHostUploader(http: notMoonraker).upload(printer: printer("moonraker", "host", ""), gcode: try gcode(), name: "plate.gcode", startPrint: false)
        #expect(failureMessage(moonraker)?.contains("klippy_state") == true)
        #expect(notMoonraker.multipart.isEmpty)

        // Repetier::upload(): the server's software names another host.
        let other = FakeHttpClient(answer: .success("{}"), info: #"{"name": "MyPrinter", "software": "Something"}"#)
        let repetier = await PrintHostUploader(http: other).upload(printer: printer("repetier", "host", ""), gcode: try gcode(), name: "plate.gcode", startPrint: false)
        #expect(failureMessage(repetier) == "Mismatched type of print host: Something")

        // PrusaLink::validate_version_text(): a host without a version text is not PrusaLink.
        let bare = FakeHttpClient(answer: .success("{}"), info: #"{"api": "2.0"}"#)
        let prusa = await PrintHostUploader(http: bare).upload(printer: printer("prusalink", "host", "key"), gcode: try gcode(), name: "plate.gcode", startPrint: false)
        #expect(failureMessage(prusa) == "Mismatched type of print host: OctoPrint")
    }

    @Test func aRequestThatGotNoAnswerSaysWhyAsFormatErrorWordsIt() {
        #expect(formatError(SocketTimeoutException("Read timed out")) == [OrcaText(msgid: timedOut)])
        #expect(formatError(UnknownHostException("octopi.local")) == [OrcaText(msgid: unresolved)])
        #expect(formatError(SocketException("Connection reset")) == [OrcaText(msgid: interrupted)])
        #expect(formatError(HttpStatusException(status: 404, body: "Not Found")) == [OrcaText(msgid: "HTTP 404: Not Found")])
        #expect(english([OrcaText(msgid: "Mismatched type of print host: %s", args: ["Klipper"])]) == "Mismatched type of print host: Klipper")
        #expect(english([OrcaText(msgid: "%1% : read only", args: ["/usb"])]) == "/usb : read only")
    }

    @Test func anElegooPrinterThatIsNotACentauriTakesOctoPrintsUploadWithThePlateOfAGcode3mf() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "Elegoo Link 1.0"}"#)
        let printer = printer("elegoolink", "192.168.1.30", "", ["printer_model": "Elegoo Neptune 4"])

        let outcome = await PrintHostUploader(http: http).upload(
            printer: printer,
            gcode: try gcode(),
            name: "plate.gcode.3mf",
            startPrint: true,
            options: PrintOptions(use3mf: true, plateIndex: 2)
        )

        #expect(outcome == .success(.init(path: "plate.gcode.3mf")))
        #expect(http.gets == ["http://192.168.1.30/api/version"])
        #expect(http.multipart.single?.fields["plateindex"] == "2")
    }

    @Test func duetSaysWhatRrConnectsErrorMeansWants201FromDSFAndPrintsWithM32() async throws {
        let refused = FakeHttpClient(answer: .success("{}"), info: #"{"err": 1}"#)
        let wrong = await PrintHostUploader(http: refused).upload(printer: printer("duet", "duet", "nope"), gcode: try gcode(), name: "plate.gcode", startPrint: true)
        guard case .failure(let wrongFailure) = wrong else { Issue.record("\(wrong)"); return }
        #expect(wrongFailure.text == [OrcaText(msgid: "Wrong password")])
        #expect(refused.files.isEmpty)
        let busy = FakeHttpClient(answer: .success("{}"), info: #"{"err": 2}"#)
        guard case .failure(let busyFailure) = await PrintHostUploader(http: busy).test(printer: printer("duet", "duet", "")) else {
            Issue.record("Duet's test passed")
            return
        }
        #expect(busyFailure.message == "Could not get resources to create a new connection")

        // A board that does not answer rr_connect is a DSF host, which answers a stored file with 201.
        final class Dsf: HttpClientForwarder, @unchecked Sendable {
            let inner = FakeHttpClient(answer: .success("{}"), fileStatus: 200)

            override func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
                if url.contains("rr_connect") { return .failure(HttpStatusException(status: 404, body: "")) }
                return await inner.get(url: url, headers: headers, auth: auth)
            }

            override func sendFileAnswer(
                url: String,
                method: String,
                headers: LinkedHashMap<String, String>,
                file: File,
                onProgress: HttpProgress?,
                auth: HttpAuth?
            ) async -> Result<HttpAnswer, any Error> {
                await inner.sendFileAnswer(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: auth)
            }
        }
        let dsf = Dsf(FakeHttpClient(answer: .success("{}")))
        let notCreated = await PrintHostUploader(http: dsf).upload(printer: printer("duet", "dsf.local", ""), gcode: try gcode(), name: "plate one.gcode", startPrint: true)
        #expect(failureMessage(notCreated) == "Unknown error occurred")
        #expect(dsf.inner.files.single?.url == "http://dsf.local/machine/file/gcodes/plate%20one.gcode")
        #expect(dsf.inner.files.single?.method == "PUT")

        // rr_gcode with M32 and the file of the gcodes folder, escaped.
        let rr = FakeHttpClient(answer: .success(#"{"err": 0}"#), info: #"{"err": 0}"#)
        _ = await PrintHostUploader(http: rr).upload(printer: printer("duet", "192.168.1.80", ""), gcode: try gcode(), name: "plate one.gcode", startPrint: true)
        #expect(rr.gets.contains("http://192.168.1.80/rr_gcode?gcode=M32%20\"0:/gcodes/plate%20one.gcode\""))
    }

    @Test func prusaLinkWithALoginAnswersTheDigestInsteadOfGivingTheKeyAndPrusaConnectHasNoStorages() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"api": "2.0", "text": "PrusaLink 0.7.0", "capabilities": {"upload-by-put": true}}"#)
        let login = printer(
            "prusalink",
            "host",
            "key",
            ["printhost_authorization_type": "user", "printhost_user": "maker", "printhost_password": "secret"]
        )

        _ = await PrintHostUploader(http: http).upload(printer: login, gcode: try gcode(), name: "plate.gcode", startPrint: false)

        let sent = try #require(http.files.single)
        #expect(sent.headers["X-Api-Key"] == nil)
        #expect(sent.auth == HttpAuth(user: "maker", password: "secret"))
        #expect(http.getAuth == [HttpAuth(user: "maker", password: "secret")])

        let connect = FakeHttpClient(answer: .success("{}"))
        #expect(
            await PrintHostUploader(http: connect).storage(printer: printer("prusaconnect", "https://connect.prusa3d.com", "key"))
                == .success(.init(paths: [], names: []))
        )
        #expect(connect.gets.isEmpty)
    }

    /// The requests the uploader made, and the one answer it gets.
    @Test func theTestButtonAsksEachHostWhatItIs() async throws {
        // OctoPrint::test(): api/version, and the text has to start with OctoPrint.
        let octo = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "OctoPrint 1.9.3"}"#)
        let ok = await PrintHostUploader(http: octo).test(printer: printer("octoprint", "http://192.168.1.50", "abcdef"))
        #expect(ok == .success(.init(description: "OctoPrint 1.9.3")))
        #expect(octo.gets == ["http://192.168.1.50/api/version"])

        // Another host answering there is not OctoPrint (validate_version_text).
        let other = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "Klipper"}"#)
        let mismatched = await PrintHostUploader(http: other).test(printer: printer("octoprint", "host", ""))
        #expect(testFailureMessage(mismatched)?.contains("Klipper") == true)

        // Moonraker::test(): server/info with result.klippy_state.
        let moonraker = FakeHttpClient(answer: .success("{}"), info: #"{"result": {"klippy_state": "ready"}}"#)
        let state = await PrintHostUploader(http: moonraker).test(printer: printer("moonraker", "192.168.1.60", "key"))
        #expect(state == .success(.init(description: "ready")))
        #expect(moonraker.gets == ["http://192.168.1.60/server/info"])

        // An OctoPrint answering where Moonraker is expected is a mismatch.
        let wrong = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1"}"#)
        #expect(testFailureMessage(await PrintHostUploader(http: wrong).test(printer: printer("moonraker", "host", ""))) != nil)

        // CrealityPrint::test(): info, which reports the model.
        let creality = FakeHttpClient(answer: .success("{}"), info: #"{"model": "F008"}"#)
        #expect(await PrintHostUploader(http: creality).test(printer: printer("crealityprint", "192.168.8.180", "")) == .success(.init(description: "F008")))
    }

    @Test func aHostThatDoesNotAnswerIsReportedWithItsError() async throws {
        final class Unreachable: HttpClientForwarder, @unchecked Sendable {
            override func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
                .failure(IOException("failed to connect"))
            }
        }

        let outcome = await PrintHostUploader(http: Unreachable(FakeHttpClient(answer: .success("{}")))).test(printer: printer("octoprint", "host", ""))

        #expect(testFailureMessage(outcome)?.contains("failed to connect") == true)
    }

    @Test func prusaLinkPutsTheFileWhenTheHostTakesItByPut() async throws {
        let http = FakeHttpClient(
            answer: .success("{}"),
            info: #"{"api": "2.0", "text": "PrusaLink 0.7.0", "capabilities": {"upload-by-put": "true"}}"#
        )

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("prusalink", "http://192.168.1.70", "key"), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        let sent = try #require(http.files.single)
        #expect(sent.url == "http://192.168.1.70/api/v1/files/local/plate.gcode")
        #expect(sent.method == "PUT")
        #expect(sent.headers["Content-Type"] == "text/x.gcode")
        #expect(sent.headers["Overwrite"] == "?1")
        #expect(sent.headers["Print-After-Upload"] == "?1")
        #expect(sent.headers["X-Api-Key"] == "key")
    }

    @Test func prusaLinkPostsTheFileToAHostThatDoesNotTakeItByPut() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"api": "2.0", "text": "OctoPrint 1.9.3"}"#)

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("prusalink", "host", "key"), gcode: try gcode(), name: "plate.gcode", startPrint: false)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        #expect(http.files.isEmpty)
        #expect(http.multipart.single?.url == "http://host/api/files/local")
    }

    @Test func theUploadPathsFolderGoesWhereEachHostTakesItWithTheStorageAndTheGroupTheDialogChose() async throws {
        let octo = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "OctoPrint 1.9.3"}"#)
        _ = await PrintHostUploader(http: octo).upload(printer: printer("octoprint", "host", "key"), gcode: try gcode(), name: "parts/plate.gcode", startPrint: false)
        #expect(octo.multipart.single?.fields["path"] == "parts")
        #expect(octo.multipart.single?.fileName == "plate.gcode")

        // PrusaLink's PUT: the storage, then every element of the path escaped on its own.
        let link = FakeHttpClient(answer: .success("{}"), info: #"{"api": "2.0", "text": "PrusaLink 0.7.0", "capabilities": {"upload-by-put": "true"}}"#)
        _ = await PrintHostUploader(http: link).upload(
            printer: printer("prusalink", "host", "key"),
            gcode: try gcode(),
            name: "my parts/plate one.gcode",
            startPrint: false,
            options: PrintOptions(storage: "/usb")
        )
        #expect(link.files.single?.url == "http://host/api/v1/files/usb/my%20parts/plate%20one.gcode")

        // Moonraker: the root chosen, the file by its name alone.
        let moon = FakeHttpClient(answer: .success("{}"), info: #"{"result": {"klippy_state": "ready"}}"#)
        _ = await PrintHostUploader(http: moon).upload(
            printer: printer("moonraker", "host", "key"),
            gcode: try gcode(),
            name: "parts/plate.gcode",
            startPrint: false,
            options: PrintOptions(storage: "timelapse")
        )
        #expect(moon.multipart.single?.fields["root"] == "timelapse")
        #expect(moon.multipart.single?.fileName == "plate.gcode")

        // Repetier: a group of its own; its default group ("#") is not sent.
        let repetier = FakeHttpClient(answer: .success("{}"))
        let server = printer("repetier", "host", "key", ["printhost_port": "mk3"])
        _ = await PrintHostUploader(http: repetier).upload(printer: server, gcode: try gcode(), name: "plate.gcode", startPrint: false, options: PrintOptions(group: "Parts"))
        _ = await PrintHostUploader(http: repetier).upload(printer: server, gcode: try gcode(), name: "plate.gcode", startPrint: false, options: PrintOptions(group: "#"))
        try #require(repetier.multipart.count == 2)
        #expect(repetier.multipart[0].fields["group"] == "Parts")
        #expect(repetier.multipart[1].fields["group"] == nil)
    }

    @Test func prusaLinkOffersItsWritableStoragesWithFreeSpaceAndFailsWhenItHasNone() async throws {
        let listing = """
            {"storage_list": [
                {"name": "USB", "path": "/usb", "read_only": false, "free_space": "1000", "available": true},
                {"name": "SD", "path": "/sdcard", "ro": true, "available": true},
                {"name": "Gone", "path": "/gone", "available": false}]}
            """
        let http = FakeHttpClient(answer: .success("{}"), info: listing)
        #expect(await PrintHostUploader(http: http).storage(printer: printer("prusalink", "host", "key")) == .success(.init(paths: ["/usb"], names: ["USB"])))

        let full = FakeHttpClient(answer: .success("{}"), info: #"{"storage_list": [{"name": "SD", "path": "/sdcard", "ro": true}]}"#)
        let failed = await PrintHostUploader(http: full).storage(printer: printer("prusalink", "host", "key"))
        #expect(
            failed == .failure(.init(message: "Upload has failed. There is no suitable storage found at host.\n\nStorages found: \n/sdcard : read only\n"))
        )

        // Moonraker: the roots a file can be written to.
        let roots = FakeHttpClient(
            answer: .success("{}"),
            info: #"{"result": [{"name": "gcodes", "permissions": "rw"}, {"name": "config", "permissions": "r"}]}"#
        )
        #expect(await PrintHostUploader(http: roots).storage(printer: printer("moonraker", "host", "")) == .success(.init(paths: ["gcodes"], names: ["gcodes"])))
    }

    @Test func duetConnectsUploadsIntoTheGcodesFolderAndPrintsTheFileWithM32() async throws {
        let http = FakeHttpClient(answer: .success(#"{"err": 0}"#), info: #"{"err": 0}"#)

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("duet", "192.168.1.80", ""), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        // Duet::get_connect_url(): the board's own password when none is given.
        #expect(http.gets.first?.hasPrefix("http://192.168.1.80/rr_connect?password=reprap&time=") == true)
        let sent = try #require(http.files.single)
        #expect(sent.url.hasPrefix("http://192.168.1.80/rr_upload?name=0:/gcodes/plate.gcode&time="))
        #expect(sent.method == "POST")
        #expect(http.gets.contains { $0.contains("rr_gcode?gcode=M32") && $0.contains("plate.gcode") })
        #expect(http.gets.last?.hasSuffix("rr_disconnect") == true)
    }

    @Test func duetTakesItsPasswordFromTheKeyField() async throws {
        let http = FakeHttpClient(answer: .success(#"{"err": 0}"#), info: #"{"err": 0}"#)

        _ = await PrintHostUploader(http: http).test(printer: printer("duet", "192.168.1.80", "secret"))

        #expect(http.gets.first?.hasPrefix("http://192.168.1.80/rr_connect?password=secret&time=") == true)
    }

    @Test func mksPostsTheFileAndPrintsItWithM23AndM24OnItsConsole() async throws {
        let http = FakeHttpClient(answer: .success(#"{"err": 0}"#))
        let console = FakeConsole()
        let uploader = PrintHostUploader(http: http, console: console, mksStartDelayMillis: 0)

        let tested = await uploader.test(printer: printer("mks", "192.168.1.40", ""))
        let outcome = await uploader.upload(printer: printer("mks", "192.168.1.40", ""), gcode: try gcode(), name: "plate one.gcode", startPrint: true)

        #expect(tested == .success(.init(description: "")))
        #expect(outcome == .success(.init(path: "plate one.gcode")))
        let sent = try #require(http.files.single)
        #expect(sent.url == "http://192.168.1.40/upload?X-Filename=plate%20one.gcode")
        #expect(sent.method == "POST")
        #expect(
            console.runs == [
                FakeConsole.Run(host: "192.168.1.40", port: 8080, messages: ["M105"]),
                FakeConsole.Run(host: "192.168.1.40", port: 8080, messages: ["M23 plate one.gcode", "M24"]),
            ]
        )
    }

    @Test func mksStopsAtAnErrorCodeOfTheBoard() async throws {
        let console = FakeConsole()
        let uploader = PrintHostUploader(http: FakeHttpClient(answer: .success(#"{"err": 1}"#)), console: console, mksStartDelayMillis: 0)

        let outcome = await uploader.upload(printer: printer("mks", "host", ""), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(failureMessage(outcome) != nil)
        #expect(console.runs.isEmpty)
    }

    @Test func prusaConnectPostsToPrintInTheLanguageOfTheApp() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"api": "2.0", "text": "PrusaLink 2.1"}"#)

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("prusaconnect", "https://connect.prusa3d.com", "key"), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        let request = try #require(http.multipart.single)
        #expect(request.url == "https://connect.prusa3d.com/api/files/local")
        #expect(request.fields["to_print"] == "True")
        #expect(request.fields["print"] == nil)
        // Java's Locale.getDefault().language is Locale.current's language code.
        #expect(request.headers["Accept-Language"] == (Locale.current.language.languageCode?.identifier ?? "").take(2))
    }

    @Test func repetierListsThePrintersOfTheServerByTheirSlug() async throws {
        let http = FakeHttpClient(
            answer: .success("{}"),
            info: #"{"data": [{"name": "Left", "slug": "Left_i3"}, {"name": "Right", "slug": "Right_i3"}]}"#
        )

        let outcome = await PrintHostUploader(http: http).printers(printer: printer("repetier", "192.168.1.90", "key"))

        #expect(outcome == .success(.init(printers: ["Left_i3", "Right_i3"])))
        #expect(http.gets == ["http://192.168.1.90/printer/list"])
        // A server that says what went wrong is reported with its words.
        let refused = FakeHttpClient(answer: .success("{}"), info: #"{"error": "Access denied"}"#)
        #expect(await PrintHostUploader(http: refused).printers(printer: printer("repetier", "host", "")) == .failure(.init(message: "Access denied")))
    }

    @Test func repetierPostsToTheJobOfThePrinterWhenItIsToPrintAtOnce() async throws {
        let http = FakeHttpClient(answer: .success("{}"), info: #"{"software": "Repetier-Server"}"#)
        let printer = printer("repetier", "http://192.168.1.90", "key", ["printhost_port": "Printer1"])

        let outcome = await PrintHostUploader(http: http).upload(printer: printer, gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        let request = try #require(http.multipart.single)
        #expect(request.url == "http://192.168.1.90/printer/job/Printer1")
        #expect(request.fields["a"] == "upload")
        #expect(request.fields["autostart"] == "true")
        #expect(request.headers["X-Api-Key"] == "key")
    }

    @Test func repetierPostsToTheModelsOfThePrinterWhenItOnlyStores() async throws {
        let http = FakeHttpClient(answer: .success("{}"))
        let printer = printer("repetier", "host", "key", ["printhost_port": "Printer1"])

        _ = await PrintHostUploader(http: http).upload(printer: printer, gcode: try gcode(), name: "plate.gcode", startPrint: false)

        #expect(http.multipart.single?.url == "http://host/printer/model/Printer1")
        #expect(http.multipart.single?.fields["autostart"] == nil)
    }

    @Test func esp3DShortensTheNameAndPrintsItWithM23AndM24() async throws {
        let http = FakeHttpClient(answer: .success("ok"))

        let outcome = await PrintHostUploader(http: http, esp3dStartDelayMillis: 0).upload(printer: printer("esp3d", "192.168.1.95", ""), gcode: try gcode(), name: "plate one.gcode", startPrint: true)

        // get_short_name(): the stem cut to 8 characters, the extension to 3, as they are.
        #expect(outcome == .success(.init(path: "plate on.gco")))
        #expect(http.multipart.single?.url == "http://192.168.1.95/upload_serial")
        #expect(http.multipart.single?.fileName == "plate on.gco")
        // ESP3D::upload() does not test the board first.
        #expect(http.gets == ["http://192.168.1.95/command?plain=M23%20plate%20on.gco", "http://192.168.1.95/command?plain=M24"])
        #expect(PrintHostUploader.shortName("parts/a.b.gcode.3mf") == "a.b.gcod.3mf")
        #expect(PrintHostUploader.shortName("noextension") == "noextens")
    }

    @Test func flashAirTestsAndPreparesTheCardBeforeTheFileAndNeverPrints() async throws {
        let http = FakeHttpClient(answer: .success("SUCCESS"), routes: ["command.cgi?op=118": "1", "upload.cgi": "SUCCESS"])

        let outcome = await PrintHostUploader(http: http).upload(printer: printer("flashair", "192.168.1.99", ""), gcode: try gcode(), name: "plate.gcode", startPrint: true)

        #expect(outcome == .success(.init(path: "plate.gcode")))
        try #require(http.gets.count == 3)
        #expect(http.gets[0] == "http://192.168.1.99/command.cgi?op=118")
        #expect(http.gets[1].contains("upload.cgi?WRITEPROTECT=ON&FTIME=0x"))
        #expect(http.gets[2] == "http://192.168.1.99/upload.cgi?UPDIR=/")
        #expect(http.multipart.single?.url == "http://192.168.1.99/upload.cgi")

        // A folder gets its leading slash; an answer without SUCCESS stops the upload.
        let refused = FakeHttpClient(answer: .success("SUCCESS"), routes: ["command.cgi?op=118": "1", "UPDIR": "ERROR", "upload.cgi": "SUCCESS"])
        let failed = await PrintHostUploader(http: refused).upload(printer: printer("flashair", "card", ""), gcode: try gcode(), name: "parts/plate.gcode", startPrint: false)
        guard case .failure(let failure) = failed else { Issue.record("\(failed)"); return }
        #expect(failure.text == [OrcaText(msgid: "Unknown error occurred")])
        try #require(refused.gets.count == 3)
        #expect(refused.gets[2] == "http://card/upload.cgi?UPDIR=/parts")
        #expect(refused.multipart.isEmpty)
        // FlashAir::timestamp_str(): the FAT date and time as "%#x".
        #expect(PrintHostUploader.fatTime(LocalDateTime.of(2024, 5, 6, 7, 8, 10)) == "0x58a63905")
    }

    @Test func theTestButtonKnowsTheHostsThatTookOctoPrintsAPIApart() async throws {
        // AstroBox::validate_version_text()
        let astro = FakeHttpClient(answer: .success("{}"), info: #"{"api": "0.1", "text": "AstroBox 1.0"}"#)
        #expect(await PrintHostUploader(http: astro).test(printer: printer("astrobox", "host", "")) == .success(.init(description: "AstroBox 1.0")))
        // A PrusaLink host answering where AstroBox is expected is a mismatch.
        let prusa = FakeHttpClient(answer: .success("{}"), info: #"{"api": "2.0", "text": "PrusaLink 0.7.0"}"#)
        #expect(testFailureMessage(await PrintHostUploader(http: prusa).test(printer: printer("astrobox", "host", ""))) != nil)
        // …and the same answer is right for PrusaLink itself.
        #expect(testFailureMessage(await PrintHostUploader(http: prusa).test(printer: printer("prusalink", "host", ""))) == nil)
        // validate_repetier(): a rebranded server still says Repetier-Server.
        let repetier = FakeHttpClient(answer: .success("{}"), info: #"{"name": "MyPrinter", "software": "Repetier-Server"}"#)
        #expect(testFailureMessage(await PrintHostUploader(http: repetier).test(printer: printer("repetier", "host", ""))) == nil)
        let other = FakeHttpClient(answer: .success("{}"), info: #"{"name": "MyPrinter", "software": "Something"}"#)
        #expect(testFailureMessage(await PrintHostUploader(http: other).test(printer: printer("repetier", "host", ""))) != nil)
        // FlashAir::test(): op 118 answers 1 while uploads are allowed.
        let card = FakeHttpClient(answer: .success("{}"), info: "0")
        #expect(testFailureMessage(await PrintHostUploader(http: card).test(printer: printer("flashair", "host", ""))) != nil)
    }

    @Test func aDigestChallengeIsAnsweredAsCurlAnswersIt() throws {
        let header = try #require(
            digestHeader(
                challenge: #"Digest realm="Printer API", nonce="abc123", qop="auth", opaque="xyz""#,
                method: "PUT",
                path: "/api/v1/files/local/plate.gcode",
                auth: HttpAuth(user: "maker", password: "secret"),
                cnonce: "0a4f113b"
            )
        )

        #expect(header.hasPrefix("Digest username=\"maker\""))
        #expect(header.contains(#"realm="Printer API""#))
        #expect(header.contains(#"uri="/api/v1/files/local/plate.gcode""#))
        #expect(header.contains("qop=auth, nc=00000001, cnonce=\"0a4f113b\""))
        #expect(header.contains(#"opaque="xyz""#))
        // The response is the MD5 chain of RFC 2617.
        let ha1 = md5Of("maker:Printer API:secret")
        let ha2 = md5Of("PUT:/api/v1/files/local/plate.gcode")
        let expected = md5Of("\(ha1):abc123:00000001:0a4f113b:auth:\(ha2)")
        #expect(header.contains("response=\"\(expected)\""))
    }

    private func md5Of(_ text: String) -> String { md5Hex(text) }

    private func parse(_ message: String) throws -> JsonObject { try Json.parseToJsonElement(message).jsonObject }

    private func printer(_ hostType: String, _ host: String, _ key: String, _ extra: LinkedHashMap<String, String> = [:]) -> PhysicalPrinter {
        let settings: LinkedHashMap<String, String> = ["host_type": hostType, "print_host": host, "printhost_apikey": key]
        return PhysicalPrinter(name: "Test", settings: ModelSettings(settings.merging(extra)))
    }

    private func gcode() throws -> File {
        let file = try File.createTempFile("orcinus", ".gcode")
        try file.writeText("; test\nG1 X0 Y0\n")
        return file
    }

    private func failureMessage(_ outcome: PrintHostUploadOutcome) -> String? {
        if case .failure(let failure) = outcome { failure.message } else { nil }
    }

    private func testFailureMessage(_ outcome: PrintHostTestOutcome) -> String? {
        if case .failure(let failure) = outcome { failure.message } else { nil }
    }
}

/// Kotlin's `object : HttpClient by inner { override … }`: every call goes to [inner] but the ones a subclass takes over.
class HttpClientForwarder: HttpClient, @unchecked Sendable {
    let base: any HttpClient

    init(_ base: any HttpClient) {
        self.base = base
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
        await base.postMultipart(url: url, headers: headers, fields: fields, fileField: fileField, fileName: fileName, file: file, onProgress: onProgress, auth: auth)
    }

    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        await base.sendFile(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: auth)
    }

    func sendFileAnswer(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<HttpAnswer, any Error> {
        await base.sendFileAnswer(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: auth)
    }

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error> {
        await base.postJson(url: url, headers: headers, body: body, auth: auth)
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
        await base.postMultipartPart(
            url: url,
            headers: headers,
            fields: fields,
            fileField: fileField,
            fileName: fileName,
            file: file,
            offset: offset,
            length: length,
            onProgress: onProgress
        )
    }

    func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error> {
        await base.sendBytes(url: url, method: method, headers: headers, body: body)
    }

    func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error> {
        await base.postFields(url: url, headers: headers, fields: fields)
    }

    func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
        await base.get(url: url, headers: headers, auth: auth)
    }

    func download(url: String, target: File) async -> Result<Void, any Error> { await base.download(url: url, target: target) }

    func withCaFile(_ path: String) -> any HttpClient { base.withCaFile(path) }

    func withTimeouts(connectMillis: Int, maxMillis: Int) -> any HttpClient { base.withTimeouts(connectMillis: connectMillis, maxMillis: maxMillis) }
}

/// The requests the uploader made, and the one answer it gets.
private final class FakeHttpClient: HttpClient, @unchecked Sendable {
    private let answer: Result<String, any Error>
    private let info: String
    /// GETs whose URL holds a key are answered with its value instead of [info].
    private let routes: LinkedHashMap<String, String>
    /// The status a file sent as the whole body is answered with.
    private let fileStatus: Int

    init(answer: Result<String, any Error>, info: String = "{}", routes: LinkedHashMap<String, String> = [:], fileStatus: Int = 200) {
        self.answer = answer
        self.info = info
        self.routes = routes
        self.fileStatus = fileStatus
    }

    private let lock = NSLock()
    private var _multipart: [Multipart] = []
    private var _json: [Json] = []
    private var _gets: [String] = []
    private var _files: [Sent] = []
    private var _getAuth: [HttpAuth?] = []
    private var _bytes: [(String, String)] = []

    var multipart: [Multipart] { lock.withLock { _multipart } }
    var json: [Json] { lock.withLock { _json } }
    var gets: [String] { lock.withLock { _gets } }
    var files: [Sent] { lock.withLock { _files } }
    var getAuth: [HttpAuth?] { lock.withLock { _getAuth } }

    func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
        lock.withLock {
            _gets.append(url)
            _getAuth.append(auth)
        }
        return .success(routes.first { url.contains($0.key) }?.value ?? info)
    }

    struct Multipart: Hashable {
        let url: String
        let headers: LinkedHashMap<String, String>
        let fields: LinkedHashMap<String, String>
        let fileName: String
    }

    struct Json: Hashable {
        let url: String
        let body: String
    }

    /// A file sent as the whole body (Duet, PrusaLink).
    struct Sent: Hashable {
        let url: String
        let method: String
        let headers: LinkedHashMap<String, String>
        var auth: HttpAuth?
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
        lock.withLock { _multipart.append(Multipart(url: url, headers: headers, fields: fields, fileName: fileName)) }
        onProgress?(file.length(), file.length())
        return answer
    }

    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        lock.withLock { _files.append(Sent(url: url, method: method, headers: headers, auth: auth)) }
        onProgress?(file.length(), file.length())
        return answer
    }

    func sendFileAnswer(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<HttpAnswer, any Error> {
        await sendFile(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: auth).map { HttpAnswer(status: fileStatus, body: $0) }
    }

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error> {
        lock.withLock { _json.append(Json(url: url, body: body)) }
        return answer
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
        answer
    }

    func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error> {
        lock.withLock { _bytes.append((url, String(decoding: body, as: UTF8.self))) }
        return answer
    }

    func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error> {
        .success("{}")
    }
}

/// The console exchanges the uploader made, all answered "ok".
private final class FakeConsole: ConsoleClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _runs: [Run] = []

    var runs: [Run] { lock.withLock { _runs } }

    struct Run: Hashable {
        let host: String
        let port: Int
        let messages: [String]
    }

    func run(host: String, port: Int, messages: any Sequence<SerialMessage>, queueDelayMillis: Int64) async -> Result<Void, any Error> {
        let taken = messages.map(\.message)
        lock.withLock { _runs.append(Run(host: host, port: port, messages: taken)) }
        return .success(())
    }
}

/// The WebSocket exchanges the uploader made, and the one answer it gets.
private final class FakeWebSocket: WebSocketClient, @unchecked Sendable {
    private let answer: String?
    private let lock = NSLock()
    private var _exchanges: [Exchange] = []

    init(answer: String? = nil) {
        self.answer = answer
    }

    var exchanges: [Exchange] { lock.withLock { _exchanges } }

    struct Exchange: Hashable {
        let url: String
        let messages: [String]
        let expect: String?
    }

    func exchange(url: String, messages: [String], expect: String?) async -> Result<String?, any Error> {
        lock.withLock { _exchanges.append(Exchange(url: url, messages: messages, expect: expect)) }
        return .success(expect == nil ? nil : answer)
    }
}

extension Array {
    /// Kotlin's single(): the only element; nil (a failed #require) when there is not exactly one.
    var single: Element? { count == 1 ? first : nil }
}
