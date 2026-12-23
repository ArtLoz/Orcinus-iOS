// Port of :core:ui settings/PrintHostDiscoverySheets.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// BonjourDialog ("Network lookup"), which the Browse button opens for OctoPrint
/// and the hosts built on it: the OctoPrint services of the local network as
/// they answer, each with its address, host name, service name and OctoPrint
/// version, the desktop list's columns. A tap on one takes its address, as the
/// dialog's OK does.
///
/// Shown while `isPresented`, as DiscoverySheet shows the lookups.
struct BonjourLookupSheet: ViewModifier {
    let isPresented: Bool
    let lookup: @MainActor () -> AsyncStream<[BonjourReply]>
    let onChoose: (String) -> Void
    let onDismiss: () -> Void

    init(
        isPresented: Bool,
        lookup: @escaping @MainActor () -> AsyncStream<[BonjourReply]>,
        onChoose: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.isPresented = isPresented
        self.lookup = lookup
        self.onChoose = onChoose
        self.onDismiss = onDismiss
    }

    func body(content: Content) -> some View {
        // DiscoverySheet's OrcaSheet.
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: OrcaDialogWidth.medium) {
            BonjourLookupContent(lookup: lookup, onChoose: onChoose)
        }
    }
}

extension View {
    /// BonjourLookupSheet while `isPresented`.
    func bonjourLookupSheet(
        isPresented: Bool,
        lookup: @escaping @MainActor () -> AsyncStream<[BonjourReply]>,
        onChoose: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(BonjourLookupSheet(isPresented: isPresented, lookup: lookup, onChoose: onChoose, onDismiss: onDismiss))
    }
}

/// What tells the services of the list apart: their address, full address and service name.
private struct ReplyKey: Hashable {
    let ip: String
    let fullAddress: String
    let serviceName: String
}

extension BonjourReply {
    fileprivate var lookupKey: ReplyKey { ReplyKey(ip: ip, fullAddress: fullAddress, serviceName: serviceName) }
}

private struct BonjourLookupContent: View {
    let lookup: @MainActor () -> AsyncStream<[BonjourReply]>
    let onChoose: (String) -> Void
    @State private var replies: [BonjourReply] = []
    @State private var finished = false
    // The dialog's timer: one to three dots, a second apart, while it looks.
    @State private var dots = 1
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let searching = catalog.translate("Searching for devices")
        DiscoverySheet(
            title: catalog.translate("Network lookup"),
            status: finished ? "\(searching): \(catalog.translate("Finished"))." : searching + String(repeating: ".", count: dots),
            busy: !finished
        ) {
            ForEach(replies, id: \.lookupKey) { reply in
                let details = [
                    "\(catalog.translate("Hostname")): \(reply.hostname)",
                    "\(catalog.translate("Service name")): \(reply.serviceName)",
                    reply.txtData["version"].map { "\(catalog.translate("OctoPrint version")): \($0)" },
                ].compactMap { $0 }
                DiscoveredRow(title: reply.fullAddress, details: details.joined(separator: detailsSeparator)) { onChoose(reply.fullAddress) }
            }
        }
        .task {
            for await found in lookup() { replies = found }
            if Task.isCancelled { return }
            finished = true
        }
        .task(id: finished) {
            while !finished {
                do { try await Task.sleep(for: .milliseconds(dotsMillis)) } catch { return }
                dots = dots % 3 + 1
            }
        }
    }
}

/// CrealityDiscoveryDialog ("Detect Creality K-series printer"), which the
/// Browse button opens for Creality's firmware: the scan runs at once and again
/// with Scan, and lists every printer by its model, host name and IP. A tap on
/// one takes it, as Use Selected does.
///
/// Shown while `isPresented`, as DiscoverySheet shows the lookups, with Scan at
/// its foot.
struct CrealityDiscoverySheet: ViewModifier {
    let isPresented: Bool
    let scan: @MainActor () async -> [CrealityHost]
    let onChoose: (_ ip: String) -> Void
    let onDismiss: () -> Void

    init(
        isPresented: Bool,
        scan: @escaping @MainActor () async -> [CrealityHost],
        onChoose: @escaping (_ ip: String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.isPresented = isPresented
        self.scan = scan
        self.onChoose = onChoose
        self.onDismiss = onDismiss
    }

    func body(content: Content) -> some View {
        // DiscoverySheet's OrcaSheet.
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: OrcaDialogWidth.medium) {
            CrealityDiscoveryContent(scan: scan, onChoose: onChoose)
        }
    }
}

extension View {
    /// CrealityDiscoverySheet while `isPresented`.
    func crealityDiscoverySheet(
        isPresented: Bool,
        scan: @escaping @MainActor () async -> [CrealityHost],
        onChoose: @escaping (_ ip: String) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(CrealityDiscoverySheet(isPresented: isPresented, scan: scan, onChoose: onChoose, onDismiss: onDismiss))
    }
}

private struct CrealityDiscoveryContent: View {
    let scan: @MainActor () async -> [CrealityHost]
    let onChoose: (_ ip: String) -> Void
    @State private var hosts: [CrealityHost] = []
    // Every press of Scan runs run_discovery() again.
    @State private var round = 0
    @State private var scanning = true
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let unknownModel = CoreUIStrings.crealityDiscoveryUnknownModel
        let status = if scanning {
            CoreUIStrings.crealityDiscoveryScanning
        } else if hosts.isEmpty {
            CoreUIStrings.crealityDiscoveryNone
        } else {
            CoreUIStrings.crealityDiscoveryFound(hosts.count)
        }
        DiscoverySheet(
            title: CoreUIStrings.crealityDiscoveryTitle,
            status: status,
            busy: scanning,
            footer: {
                OrcaButton(CoreUIStrings.crealityDiscoveryScan, onClick: { round += 1 }, style: .regular, enabled: !scanning)
                    .orcaButtonFillsWidth()
                    .padding(16)
            }
        ) {
            ForEach(hosts, id: \.ip) { host in
                let model = if !host.modelName.isEmpty {
                    host.modelName
                } else if host.cfsCapable {
                    unknownModel
                } else {
                    "Creality"
                }
                let details = "\(catalog.translate("Hostname")): \(host.hostname)\(detailsSeparator)\(catalog.translate("IP")): \(host.ip)"
                DiscoveredRow(title: model, details: details) { onChoose(host.ip) }
            }
        }
        .task(id: round) {
            scanning = true
            hosts = []
            let found = await scan()
            if Task.isCancelled { return }
            hosts = found
            scanning = false
        }
    }
}

/// The Browse button of a Flashforge printer: the printers that answered the
/// broadcast (Flashforge::discover_printers()), in the list the desktop's
/// "Discovered Printers" choice shows — name, address and serial number. A tap
/// takes the address and the serial number; nothing found is the error the
/// desktop shows.
///
/// Shown while `isPresented`, as DiscoverySheet shows the lookups.
struct FlashforgeDiscoverySheet: ViewModifier {
    let isPresented: Bool
    let discover: @MainActor () async -> FlashforgeDiscoveryOutcome
    let onChoose: (FlashforgeDiscoveredPrinter) -> Void
    let onDismiss: () -> Void

    init(
        isPresented: Bool,
        discover: @escaping @MainActor () async -> FlashforgeDiscoveryOutcome,
        onChoose: @escaping (FlashforgeDiscoveredPrinter) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.isPresented = isPresented
        self.discover = discover
        self.onChoose = onChoose
        self.onDismiss = onDismiss
    }

    func body(content: Content) -> some View {
        // DiscoverySheet's OrcaSheet.
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: OrcaDialogWidth.medium) {
            FlashforgeDiscoveryContent(discover: discover, onChoose: onChoose)
        }
    }
}

extension View {
    /// FlashforgeDiscoverySheet while `isPresented`.
    func flashforgeDiscoverySheet(
        isPresented: Bool,
        discover: @escaping @MainActor () async -> FlashforgeDiscoveryOutcome,
        onChoose: @escaping (FlashforgeDiscoveredPrinter) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(FlashforgeDiscoverySheet(isPresented: isPresented, discover: discover, onChoose: onChoose, onDismiss: onDismiss))
    }
}

private struct FlashforgeDiscoveryContent: View {
    let discover: @MainActor () async -> FlashforgeDiscoveryOutcome
    let onChoose: (FlashforgeDiscoveredPrinter) -> Void
    @State private var outcome: FlashforgeDiscoveryOutcome?
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let found: [FlashforgeDiscoveredPrinter] = if case .success(let success) = outcome { success.printers } else { [] }
        let status = switch outcome {
        case nil: catalog.translate("Searching for devices") + "..."
        case .failure(let answer)?: answer.message.ifEmpty(catalog.translate("No Flashforge printers were discovered on the local network."))
        case .success?: catalog.translate("Select a Flashforge printer")
        }
        DiscoverySheet(
            title: catalog.translate("Discovered Printers"),
            status: status,
            busy: outcome == nil
        ) {
            ForEach(found, id: \.ipAddress) { printer in
                // "%1% (%2%) [%3%]" of the desktop's list.
                DiscoveredRow(title: printer.name, details: "(\(printer.ipAddress)) [\(printer.serialNumber)]") { onChoose(printer) }
            }
        }
        .task {
            let answer = await discover()
            if Task.isCancelled { return }
            outcome = answer
        }
    }
}

/// The sheet of the lookups; a larger window shows it as a dialog. The desktop
/// dialogs are tables of a column per detail (BonjourDialog's list 80 em wide,
/// CrealityDiscoveryDialog's 50 em); a row here holds the details on a line
/// under the name, which a dialog of a list's width has room for.
///
/// The lookups' modifiers present it with OrcaSheet: on a phone a bottom sheet
/// at half the screen or all of it, the list taking the rest of it; on a
/// larger window a dialog 560 points wide in its middle, the list up to 420
/// points high. A swipe down, or a tap beside the dialog, is `onDismiss`.
private struct DiscoverySheet<Footer: View, Rows: View>: View {
    let title: String
    let status: String
    let busy: Bool
    let footer: Footer
    let rows: Rows
    @Environment(\.orcaTheme) private var theme

    init(title: String, status: String, busy: Bool, @ViewBuilder footer: () -> Footer, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.status = status
        self.busy = busy
        self.footer = footer()
        self.rows = rows()
    }

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .accessibilityAddTraits(.isHeader)
            Text(status)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                // iOS: all of its lines, which the list under it would take the room of.
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            if busy {
                // LinearProgressIndicator(), which has no end: iOS's activity indicator.
                ProgressView()
                    .tint(colors.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    rows
                }
            }
            .sheetListHeight(max: 420)
            footer
        }
    }
}

extension DiscoverySheet where Footer == EmptyView {
    init(title: String, status: String, busy: Bool, @ViewBuilder rows: () -> Rows) {
        self.init(title: title, status: status, busy: busy, footer: { EmptyView() }, rows: rows)
    }
}

/// A host of the list: what it is, and what the desktop list's other columns say of it.
private struct DiscoveredRow: View {
    let title: String
    let details: String
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                Text(details)
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
        Rectangle()
            .fill(colors.separator)
            .frame(height: 1)
    }
}

private let dotsMillis = 1_000

/// Between the columns of the desktop list, which a row shows on one line.
private let detailsSeparator = " · "
