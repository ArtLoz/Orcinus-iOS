// iOS: the objects the Android version's AppContainer.kt builds inline over
// :network:printhost — the GcodeSender over PrintHostUploader, the
// PrintHostDiscovery over Bonjour, CrealityHostDiscovery and
// FlashforgeDiscovery, the ProfileUpdateSource over ProfileUpdateClient and
// NetworkTestDialog's requests over NetworkTestClient — which AppContainer
// takes from here.

import CoreModel
import Domain
import Foundation
import NetworkPrintHost

/// PrintHost::upload: the sliced G-code goes to the printer over the network
/// (the Android version's `object : GcodeSender` over PrintHostUploader).
struct AppGcodeSender: GcodeSender {
    /// iOS: the background session plain uploads go through, one for the app,
    /// which the app delegate hands the session's events to.
    static let backgroundUploads = BackgroundUploads(identifier: "app.orcinus.shadow.uploads")

    private let uploader: PrintHostUploader
    private let networkWork: NetworkWork

    /// [files]: filesDir, where SimplyPrint and 3DPrinterOS keep their logins.
    init(files: URL, networkWork: NetworkWork) {
        // SimplyPrint and 3DPrinterOS keep their logins in the app's own files, as the desktop keeps them in its data directory.
        uploader = PrintHostUploader(
            http: UrlConnectionHttpClient(background: Self.backgroundUploads),
            simplyPrintCredentials: File(files.appending(path: "simplyprint_oauth.json")),
            printer3dOsCredentials: File(files.appending(path: "3dprinteros_api_cred.json"))
        )
        self.networkWork = networkWork
    }

    func send(
        printer: PhysicalPrinter,
        gcode: OutputPath,
        startPrint: Bool,
        options: PrintOptions,
        onProgress: @escaping @Sendable (Float) -> Void
    ) async -> PrintHostUploadOutcome {
        let file = File(gcode.value)
        return await networkWork.keep(AppStrings.networkNotificationSend(printer.name)) { [uploader] in
            await uploader.upload(printer: printer, gcode: file, name: options.uploadPath.ifEmpty(file.name), startPrint: startPrint, options: options) { sent, total in
                if total > 0 { onProgress(Float(sent) / Float(total)) }
            }
        }
    }

    func slots(printer: PhysicalPrinter) async -> PrinterSlotsOutcome { await uploader.printerSlots(printer: printer) }

    func flashforgeSlots(printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome { await uploader.flashforgeSlots(printer: printer) }

    func printer3dOsLists(printer: PhysicalPrinter) async -> Printer3dOsListsOutcome { await uploader.printer3dOsLists(printer: printer) }

    func groups(printer: PhysicalPrinter) async -> [String] { await uploader.groups(printer: printer) }

    func storage(printer: PhysicalPrinter) async -> HostStorageOutcome { await uploader.storage(printer: printer) }

    func test(printer: PhysicalPrinter) async -> PrintHostTestOutcome { await uploader.test(printer: printer) }

    func printers(printer: PhysicalPrinter) async -> HostPrintersOutcome { await uploader.printers(printer: printer) }

    func serialNumber(printer: PhysicalPrinter, lookUp: Bool) async -> String { await uploader.serialNumber(printer: printer, lookUp: lookUp) }

    func cloudLogin(printer: PhysicalPrinter, openPage: @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome {
        let host = printer.hostType?.label ?? ""
        return await networkWork.keep(AppStrings.networkNotificationLogin(host)) { [uploader] in
            do {
                return try await uploader.cloudLogin(printer: printer, openPage: openPage)
            } catch {
                // iOS: what SimplyPrint's callback server throws (its port taken, the browser
                // gone while it answers) is the login's failure, where Kotlin's throws on.
                return .failure(.init(message: error.localizedDescription))
            }
        }
    }

    func isLoggedIn(printer: PhysicalPrinter) async -> Bool { uploader.isLoggedIn(printer: printer) }

    func logOut(printer: PhysicalPrinter) async { uploader.logOut(printer: printer) }
}

/// PhysicalPrinterDialog's Browse button: the printers of the local network
/// (the Android version's `object : PrintHostDiscovery`). iOS: there is no
/// Wi-Fi multicast lock to hold. The system's mDNS takes Bonjour's replies
/// (NSBonjourServices lists _octoprint._tcp); the Creality and Flashforge scans
/// send datagrams of their own, to every address of the network too, since iOS
/// refuses multicast and broadcast without an entitlement (docs/architecture.md, "Сеть").
struct AppPrintHostDiscovery: PrintHostDiscovery {
    func lookup(service: String, txtKeys: Set<String>, retries: Int, timeoutSeconds: Int) -> AsyncStream<BonjourReply> {
        Bonjour(service: service, txtKeys: txtKeys, timeoutSeconds: timeoutSeconds, retries: retries).lookup()
    }

    func scanCreality() async -> [CrealityHost] { await CrealityHostDiscovery().scan() }

    func discoverFlashforge() async -> FlashforgeDiscoveryOutcome { await FlashforgeDiscovery().discover() }
}

/// The Android version's ProfileUpdateSource object over ProfileUpdateClient:
/// PresetUpdater's requests of check-version.orcaslicer.com and of the bundle
/// it names.
struct AppProfileUpdateSource: ProfileUpdateSource {
    private let client = ProfileUpdateClient()

    func check(url: String) async -> ProfileCheckAnswer { await client.check(url: url) }

    func download(url: String, target: String) async -> Bool { await client.download(url: url, target: File(target)) }
}

/// NetworkTestDialog's requests over NetworkTestClient.
func appNetworkProbe() -> NetworkProbe {
    let client = NetworkTestClient()
    return { url in
        let answer = await client.get(url: url)
        return ProbeAnswer(status: answer.status, body: answer.body, error: answer.error, ip: answer.ip)
    }
}
