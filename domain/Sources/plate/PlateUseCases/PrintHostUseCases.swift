// Port of :domain PlateUseCases.kt of the Android version, from
// ObservePrinterConnectionUseCase to GcodeSender: the printer's host, its
// Device page, finding printers on the network and sending them G-code.

import CoreConcurrency
import CoreModel
import SlicingAPI

/// The printer's host as the edited printer preset holds it, which
/// PhysicalPrinterDialog edits, sending G-code goes to and the Device tab shows
/// the page of.
public final class ObservePrinterConnectionUseCase: Sendable {
    private let engine: any PresetSettingsEditor

    public init(engine: any PresetSettingsEditor) {
        self.engine = engine
    }

    public func callAsFunction() async -> PrinterConnectionOutcome { await engine.printerConnection() }
}

/// MainFrame's Device tab (PrinterWebView): the page of the printer's host,
/// and what Elegoo's LAN page of a Centauri Carbon 2 asks of the app
/// (ElegooPrinterWebViewHandler). The engine names that page with the printer's
/// access code and address; ElegooLink::get_print_host_webui() adds the
/// printer's serial number, which takes a request to the printer, the panel's
/// id, the app's language ([language], "ru_RU") and, in developer mode, the
/// page's own developer switch.
public final class DevicePageUseCase: Sendable {
    private let engine: any PresetSettingsEditor
    private let uploader: any GcodeSender
    private let preferences: AppPreferences
    private let language: @Sendable () -> String

    public init(
        engine: any PresetSettingsEditor,
        uploader: any GcodeSender,
        preferences: AppPreferences,
        language: @escaping @Sendable () -> String
    ) {
        self.engine = engine
        self.uploader = uploader
        self.preferences = preferences
        self.language = language
    }

    public func callAsFunction() async -> PrinterConnectionOutcome {
        let outcome = await engine.printerConnection()
        guard case .success(let success) = outcome else { return outcome }
        let connection = success.connection
        if !connection.webUi.contains(Self.elegooPage) { return outcome }
        let serial = await uploader.serialNumber(printer: connection.printer(presetName: ""), lookUp: true)
        var url = connection.webUi
        if !serial.isEmpty { url += "&sn=" + serial }
        url += "&id=elegoo_123456"
        let language = language()
        if !language.isEmpty { url += "&lang=" + language }
        if preferences.bool(AppConfigKeys.developerMode) { url += "&dev=true" }
        var page = connection
        page.webUi = url
        return .success(PrinterConnectionOutcome.Success(connection: page))
    }

    /// handle_get_sn_request(): the serial number the app knows, without asking the printer.
    public func serialNumber() async -> String {
        guard case .success(let success) = await engine.printerConnection() else { return "" }
        return await uploader.serialNumber(printer: success.connection.printer(presetName: ""), lookUp: false)
    }

    /// handle_upload_request(): a file the page picked goes to the printer's
    /// host, only stored (PrintHostPostUploadAction::None), under its own name.
    public func upload(_ path: String, _ onProgress: @escaping @Sendable (Float) -> Void) async -> PrintHostUploadOutcome {
        guard case .success(let success) = await engine.printerConnection() else {
            return .failure(PrintHostUploadOutcome.Failure(message: "Could not get a valid Printer Host reference"))
        }
        return await uploader.send(
            printer: success.connection.printer(presetName: ""),
            gcode: OutputPath(path),
            startPrint: false,
            options: PrintOptions(),
            onProgress: onProgress
        )
    }

    private static let elegooPage = "/web/elegoolink/lan_service_web/index.html"
}

/// PhysicalPrinterDialog's Test button.
public final class TestPhysicalPrinterUseCase: Sendable {
    private let uploader: any GcodeSender

    public init(uploader: any GcodeSender) {
        self.uploader = uploader
    }

    public func callAsFunction(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome { await uploader.test(printer: printer) }
}

/// The login of a cloud host outside the app (OAuthDialog), which the Test
/// button starts when the host did not answer, and its Log Out button.
public final class CloudLoginUseCase: Sendable {
    private let uploader: any GcodeSender

    public init(uploader: any GcodeSender) {
        self.uploader = uploader
    }

    /// [openPage] opens the host's login page in the browser; the login is kept when it succeeds.
    public func callAsFunction(_ printer: PhysicalPrinter, _ openPage: @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome {
        await uploader.cloudLogin(printer: printer, openPage: openPage)
    }

    public func isLoggedIn(_ printer: PhysicalPrinter) async -> Bool { await uploader.isLoggedIn(printer: printer) }

    public func logOut(_ printer: PhysicalPrinter) async { await uploader.logOut(printer: printer) }
}

/// PhysicalPrinterDialog::update_printers(), its Refresh button: the printers of a server that serves several.
public final class ListHostPrintersUseCase: Sendable {
    private let uploader: any GcodeSender

    public init(uploader: any GcodeSender) {
        self.uploader = uploader
    }

    public func callAsFunction(_ printer: PhysicalPrinter) async -> HostPrintersOutcome { await uploader.printers(printer: printer) }
}

/// PhysicalPrinterDialog's Browse button, which a host that finds itself on the
/// network offers (PrintHost::has_auto_discovery()): a Creality printer is
/// looked for with Creality's own scan (CrealityDiscoveryDialog), every other
/// host with a Bonjour lookup of OctoPrint's service (BonjourDialog).
public final class BrowsePrintHostsUseCase: Sendable {
    private let discovery: any PrintHostDiscovery

    public init(discovery: any PrintHostDiscovery) {
        self.discovery = discovery
    }

    /// BonjourDialog::show_and_lookup(): three rounds of four seconds, asking
    /// for the TXT version and model. The flow gives the services found so far
    /// as the dialog lists them — once each, without the resin printers (the
    /// model SL1), which an FFF printer is not — and ends with the lookup.
    public func lookup() -> AsyncStream<[BonjourReply]> {
        let discovery = self.discovery
        // Kotlin's flow { } starts on collection; the stream starts its lookup at once.
        return AsyncStream { continuation in
            let task = Task {
                // sortedSetOf(BONJOUR_ORDER): in its order, and a reply the order finds equal to one there stays out.
                var replies: [BonjourReply] = []
                continuation.yield([])
                for await reply in discovery.lookup(service: "octoprint", txtKeys: ["version", "model"], retries: 3, timeoutSeconds: 4) {
                    if reply.txtData["model"] == "SL1" { continue }
                    if replies.contains(where: { Self.bonjourOrder($0, reply) == 0 }) { continue }
                    replies.insert(reply, at: replies.firstIndex(where: { Self.bonjourOrder($0, reply) > 0 }) ?? replies.count)
                    // The dialog inserts every reply of its ordered set at the top.
                    continuation.yield(Array(replies.reversed()))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// CrealityDiscoveryDialog::run_discovery(): the K-series printers, with the model each reports.
    public func scanCreality() async -> [CrealityHost] { await discovery.scanCreality() }

    /// Flashforge::discover_printers(): the Flashforge printers that answer the broadcast.
    public func discoverFlashforge() async -> FlashforgeDiscoveryOutcome { await discovery.discoverFlashforge() }

    /// BonjourReply::operator<: by the address (IPv4 before IPv6), then the full address, then the service's name.
    // Kotlin's Comparator: negative, zero or positive; its strings compare by UTF-16 units.
    private static func bonjourOrder(_ a: BonjourReply, _ b: BonjourReply) -> Int {
        let aIpv6 = a.ip.contains(":")
        let bIpv6 = b.ip.contains(":")
        if aIpv6 != bIpv6 { return aIpv6 ? 1 : -1 }
        let aValue = ipv4Value(a.ip)
        let bValue = ipv4Value(b.ip)
        if aValue != bValue { return aValue < bValue ? -1 : 1 }
        for (x, y) in [(a.ip, b.ip), (a.fullAddress, b.fullAddress), (a.serviceName, b.serviceName)] where !x.utf16.elementsEqual(y.utf16) {
            return x.utf16.lexicographicallyPrecedes(y.utf16) ? -1 : 1
        }
        return 0
    }

    private static func ipv4Value(_ ip: String) -> Int64 {
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return 0 }
        // Kotlin's Long wraps where Swift's would trap.
        return parts.reduce(Int64(0)) { value, part in (value << 8) &+ (Int64(part) ?? 0) }
    }
}

/// What finds the printers of the local network, which the app builds from the platform's sockets.
public protocol PrintHostDiscovery: Sendable {
    /// Bonjour::lookup(): the services of [service] that answer, as they
    /// answer, over [retries] rounds of [timeoutSeconds].
    func lookup(service: String, txtKeys: Set<String>, retries: Int, timeoutSeconds: Int) -> AsyncStream<BonjourReply>

    /// CrealityHostDiscovery::scan(): the K-series printers, each asked its model.
    func scanCreality() async -> [CrealityHost]

    /// Flashforge::discover_printers().
    func discoverFlashforge() async -> FlashforgeDiscoveryOutcome
}

/// PrintHost::upload: the G-code of the last slice is sent to the printer, and
/// the printer is asked to start printing it when the user wants that. The plate
/// must have been sliced, since that is the file that is sent. The upload joins
/// the queue (PrintHostJobQueue), which sends it behind the screen.
public final class SendGcodeUseCase: Sendable {
    private let uploader: any GcodeSender
    private let repository: any PlateRepository
    private let queue: PrintHostJobQueue
    /// Plater::send_gcode(): the .gcode.3mf of a printer that takes one (use_3mf).
    private let saveProject: SaveProjectUseCase?

    public init(
        uploader: any GcodeSender,
        repository: any PlateRepository,
        queue: PrintHostJobQueue,
        saveProject: SaveProjectUseCase? = nil
    ) {
        self.uploader = uploader
        self.repository = repository
        self.queue = queue
        self.saveProject = saveProject
    }

    /// PrintHostQueueDialog: the uploads sent since the app started.
    public var jobs: StateFlow<[PrintHostJob]> { queue.jobs }

    /// "Cancel selected" of the queue, and the cancel button of an upload's notification.
    public func cancel(_ id: Int) { queue.cancel(id) }

    /// The screen has shown how the upload ended.
    public func acknowledge(_ id: Int) { queue.acknowledge(id) }

    /// Plater::send_gcode_legacy() after its dialog: the G-code of the slice,
    /// or the plate's .gcode.3mf, is copied for the upload at once
    /// (BackgroundSlicingProcess::prepare_upload()) and the job is queued.
    public func callAsFunction(_ printer: PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions = PrintOptions()) {
        let gcode = repository.state.value.result?.gcode
        // The dialog's file name, or the G-code's own when it gave none.
        var sent = options
        sent.uploadPath = options.uploadPath.ifEmpty(
            gcode.map { gcode in gcode.value.lastIndex(of: "/").map { String(gcode.value[gcode.value.index(after: $0)...]) } ?? gcode.value } ?? ""
        )
        queue.enqueue(printer, startPrint: startPrint, sent) { [saveProject] files in
            guard let gcode else { return .failure(IllegalStateException("There is no sliced G-code to send")) }
            guard options.use3mf, let saveProject else {
                let copy = files.newUpload(suffix: ".gcode")
                return if files.copy(source: gcode, target: copy) {
                    .success(copy)
                } else {
                    .failure(IllegalStateException("Copying of the temporary G-code to the output G-code failed"))
                }
            }
            let file = files.newUpload(suffix: ".gcode.3mf")
            if await saveProject.writeForUpload(ScenePath(file.value), all: options.allPlates) {
                return .success(file)
            } else {
                files.delete(file: file)
                return .failure(IllegalStateException("Abnormal print file data. Please slice again"))
            }
        }
    }

    /// CrealityPrintHostSendDialog: the slots of the printer's material boxes,
    /// which the filaments of the plate are fed from; empty for a printer
    /// without boxes.
    public func printerSlots(_ printer: PhysicalPrinter) async -> PrinterSlotsOutcome { await uploader.slots(printer: printer) }

    /// Plater::send_gcode_legacy() for a Flashforge printer on its local API:
    /// the slots of its material station, read before the dialog opens.
    public func flashforgeSlots(_ printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome { await uploader.flashforgeSlots(printer: printer) }

    /// C3DPrinterOS::upload() before its UploadOptionsDialog: the session is
    /// checked, and the cloud's projects and printer types are read.
    public func printer3dOsLists(_ printer: PhysicalPrinter) async -> Printer3dOsListsOutcome { await uploader.printer3dOsLists(printer: printer) }

    /// Plater::send_gcode_legacy() before its dialog opens: the groups of a
    /// Repetier server and the storages of the host (get_groups(), get_storage()).
    public func groups(_ printer: PhysicalPrinter) async -> [String] { await uploader.groups(printer: printer) }

    public func storage(_ printer: PhysicalPrinter) async -> HostStorageOutcome { await uploader.storage(printer: printer) }

    /// PhysicalPrinterDialog's Test button: whether the host answers and is what it says it is.
    public func testPrinter(_ printer: PhysicalPrinter) async -> PrintHostTestOutcome { await uploader.test(printer: printer) }
}

/// What sends the file, which the app builds from the platform's HTTP.
public protocol GcodeSender: Sendable {
    func send(
        printer: PhysicalPrinter,
        gcode: OutputPath,
        startPrint: Bool,
        options: PrintOptions,
        onProgress: @escaping @Sendable (Float) -> Void
    ) async -> PrintHostUploadOutcome

    func slots(printer: PhysicalPrinter) async -> PrinterSlotsOutcome

    /// Flashforge::fetch_material_slots().
    func flashforgeSlots(printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome

    /// 3DPrinterOS's session check, projects and printer types.
    func printer3dOsLists(printer: PhysicalPrinter) async -> Printer3dOsListsOutcome

    /// PrintHost::get_groups(): the groups of a Repetier server.
    func groups(printer: PhysicalPrinter) async -> [String]

    /// PrintHost::get_storage(): the storages the file can go into.
    func storage(printer: PhysicalPrinter) async -> HostStorageOutcome

    /// PrintHost::test(): whether the host at the printer's address answers.
    func test(printer: PhysicalPrinter) async -> PrintHostTestOutcome

    /// PrintHost::get_printers(): the printers of a server that serves several.
    func printers(printer: PhysicalPrinter) async -> HostPrintersOutcome

    /// ElegooLink::get_sn(): the serial number of a Centauri Carbon 2, the one
    /// the app knows, or with [lookUp] asked of the printer when it does not.
    func serialNumber(printer: PhysicalPrinter, lookUp: Bool) async -> String

    /// A cloud host's login outside the app, which [openPage] opens the page of.
    func cloudLogin(printer: PhysicalPrinter, openPage: @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome

    /// PrintHost::is_logged_in()
    func isLoggedIn(printer: PhysicalPrinter) async -> Bool

    /// PrintHost::log_out()
    func logOut(printer: PhysicalPrinter) async
}

public extension GcodeSender {
    func send(
        printer: PhysicalPrinter,
        gcode: OutputPath,
        startPrint: Bool,
        options: PrintOptions,
        onProgress: @escaping @Sendable (Float) -> Void = { _ in }
    ) async -> PrintHostUploadOutcome {
        await self.send(printer: printer, gcode: gcode, startPrint: startPrint, options: options, onProgress: onProgress)
    }

    func groups(printer: PhysicalPrinter) async -> [String] { [] }

    func storage(printer: PhysicalPrinter) async -> HostStorageOutcome { .success(HostStorageOutcome.Success(paths: [], names: [])) }
}
