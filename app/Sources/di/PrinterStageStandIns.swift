// iOS: what AppContainer wires until stage M8, the printers and the network,
// ports :network:printhost, NetworkWork and the upload queue's worker. Each
// stands where the Android version builds its object over the network, and
// fails every call plainly, "Not available yet", or finds nothing. The upload
// queue, the Device tab and the printer dialogs are wired already, so M8
// replaces only these.

import CoreModel
import Domain

/// What every stand-in answers.
let notAvailableYet = "Not available yet"

/// The Android version's GcodeSender object over PrintHostUploader: the upload
/// (PrintHost::upload) and the hosts' questions. SimplyPrint and 3DPrinterOS
/// keep their logins in the app's own files there (simplyprint_oauth.json,
/// 3dprinteros_api_cred.json), as the desktop keeps them in its data directory.
struct GcodeSenderStandIn: GcodeSender {
    func send(
        printer: PhysicalPrinter,
        gcode: OutputPath,
        startPrint: Bool,
        options: PrintOptions,
        onProgress: @escaping @Sendable (Float) -> Void
    ) async -> PrintHostUploadOutcome {
        .failure(.init(message: notAvailableYet))
    }

    func slots(printer: PhysicalPrinter) async -> PrinterSlotsOutcome { .failure(.init(message: notAvailableYet)) }

    func flashforgeSlots(printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome { .failure(.init(message: notAvailableYet)) }

    func printer3dOsLists(printer: PhysicalPrinter) async -> Printer3dOsListsOutcome { .failure(.init(message: notAvailableYet)) }

    func groups(printer: PhysicalPrinter) async -> [String] { [] }

    func storage(printer: PhysicalPrinter) async -> HostStorageOutcome { .failure(.init(message: notAvailableYet)) }

    func test(printer: PhysicalPrinter) async -> PrintHostTestOutcome { .failure(.init(message: notAvailableYet)) }

    func printers(printer: PhysicalPrinter) async -> HostPrintersOutcome { .failure(.init(message: notAvailableYet)) }

    func serialNumber(printer: PhysicalPrinter, lookUp: Bool) async -> String { "" }

    func cloudLogin(printer: PhysicalPrinter, openPage: @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome {
        .failure(.init(message: notAvailableYet))
    }

    func isLoggedIn(printer: PhysicalPrinter) async -> Bool { false }

    func logOut(printer: PhysicalPrinter) async {}
}

/// The Android version's PrintHostDiscovery object over Bonjour,
/// CrealityHostDiscovery and FlashforgeDiscovery, with Wi-Fi's multicast lock
/// held for their replies: PhysicalPrinterDialog's Browse button. iOS needs
/// the multicast entitlement for the last two (docs/architecture.md, "Сеть").
struct PrintHostDiscoveryStandIn: PrintHostDiscovery {
    func lookup(service: String, txtKeys: Set<String>, retries: Int, timeoutSeconds: Int) -> AsyncStream<BonjourReply> {
        AsyncStream { $0.finish() }
    }

    func scanCreality() async -> [CrealityHost] { [] }

    func discoverFlashforge() async -> FlashforgeDiscoveryOutcome { .failure(.init(message: notAvailableYet)) }
}

/// The Android version's ProfileUpdateSource object over ProfileUpdateClient:
/// PresetUpdater's requests of check-version.orcaslicer.com and of the bundle
/// it names. The check fails as one without an answer does, status 0.
struct ProfileUpdateSourceStandIn: ProfileUpdateSource {
    func check(url: String) async -> ProfileCheckAnswer { ProfileCheckAnswer(status: 0, body: "", error: notAvailableYet) }

    func download(url: String, target: String) async -> Bool { false }
}

/// NetworkTestClient's get(): NetworkTestDialog's requests, which fail as one without an answer does.
let networkProbeStandIn: NetworkProbe = { _ in ProbeAnswer(status: 0, error: notAvailableYet) }

/// NetworkWork: the foreground service that keeps the network while an upload
/// or a login in the browser goes on, with [title] in its notification. The
/// work runs as it is; on iOS an upload goes on through a background URLSession.
struct NetworkWorkStandIn: Sendable {
    func keep<T: Sendable>(_ title: String, _ block: @Sendable () async -> T) async -> T {
        await block()
    }
}
