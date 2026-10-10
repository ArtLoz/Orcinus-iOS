// Port of :core:ui settings/PrinterConnectionSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI
#if os(iOS)
import AuthenticationServices
import UIKit
#endif

/// OrcaSlicer's PhysicalPrinterDialog, which the Connection button of the
/// sidebar's printer opens. Its settings are the host's on the edited printer
/// preset (m_config is that preset's configuration), and OK saves the preset
/// under the name the dialog asks for (Tab::save_preset()): a system preset is
/// saved as a copy of its own, "<name> - Copy". The desktop dialog lays out the
/// whole "Print Host upload" group; a phone shows the fields the hosts the app
/// sends to take — the kind of host, its address and page, its key or login.
/// A phone shows it as a sheet, a larger window as the dialog, 45 em wide.
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, on a larger window a dialog 460 points wide in its middle, as
/// tall as its form within the window; its form scrolls, and a swipe down, or
/// a tap beside the dialog, is `onDismiss`. The lookups of Browse, a host's
/// login and the wait for it are sheets over it, the lists of its combo boxes
/// too on a phone, which drop down from them on a larger window; its questions
/// are iOS's alerts, and the Browse of the CA file the system's document
/// picker. Next on the keyboard goes to the next field, as ImeAction.Next does.
public struct PrinterConnectionSheet: ViewModifier {
    let isPresented: Bool
    let load: @MainActor () async -> PrinterConnectionOutcome
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onSave: (ModelSettings, _ name: String) -> Void
    let onDismiss: () -> Void
    let onTest: @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome
    let lookup: @MainActor () -> AsyncStream<[BonjourReply]>
    let scanCreality: @MainActor () async -> [CrealityHost]
    let loadPrinters: @MainActor (PhysicalPrinter) async -> HostPrintersOutcome
    let discoverFlashforge: @MainActor () async -> FlashforgeDiscoveryOutcome
    let cloudLogin: @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome
    let cloudLoggedIn: @MainActor (PhysicalPrinter) async -> Bool
    let cloudLogOut: @MainActor (PhysicalPrinter) async -> Void
    let notice: String?
    let keepCaFile: @MainActor (ExternalDocumentReference) async -> String?

    public init(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        /// PhysicalPrinterDialog::update_preset_input(), as SavePresetDialog checks a name.
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onSave: @escaping (ModelSettings, _ name: String) -> Void,
        onDismiss: @escaping () -> Void,
        /// Its Test button (PrintHost::test).
        onTest: @escaping @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome = { _ in .failure(PrintHostTestOutcome.Failure(message: "")) },
        /// Its Browse button: BonjourDialog's lookup of OctoPrint's service.
        lookup: @escaping @MainActor () -> AsyncStream<[BonjourReply]> = { AsyncStream { $0.finish() } },
        /// Its Browse button for Creality's firmware: CrealityDiscoveryDialog's scan.
        scanCreality: @escaping @MainActor () async -> [CrealityHost] = { [] },
        /// The Refresh button of its printer (update_printers()).
        loadPrinters: @escaping @MainActor (PhysicalPrinter) async -> HostPrintersOutcome = { _ in .success(HostPrintersOutcome.Success(printers: [])) },
        /// Its Browse button for Flashforge: the printers that answer the broadcast.
        discoverFlashforge: @escaping @MainActor () async -> FlashforgeDiscoveryOutcome = { .failure(FlashforgeDiscoveryOutcome.Failure(message: "")) },
        /// The login of a cloud host outside the app (OAuthDialog), which gets the page to open in the browser.
        cloudLogin: @escaping @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome = { _, _ in
            .failure(CloudLoginOutcome.Failure(message: ""))
        },
        /// is_logged_in() and log_out() of such a host, for the Log Out button.
        cloudLoggedIn: @escaping @MainActor (PhysicalPrinter) async -> Bool = { _ in false },
        cloudLogOut: @escaping @MainActor (PhysicalPrinter) async -> Void = { _ in },
        /// Why the printers of the local network cannot be reached, when the system says so.
        notice: String? = nil,
        /// The Browse button of the HTTPS CA file: the path of the copy the app keeps.
        keepCaFile: @escaping @MainActor (ExternalDocumentReference) async -> String? = { _ in nil }
    ) {
        self.isPresented = isPresented
        self.load = load
        self.checkName = checkName
        self.onSave = onSave
        self.onDismiss = onDismiss
        self.onTest = onTest
        self.lookup = lookup
        self.scanCreality = scanCreality
        self.loadPrinters = loadPrinters
        self.discoverFlashforge = discoverFlashforge
        self.cloudLogin = cloudLogin
        self.cloudLoggedIn = cloudLoggedIn
        self.cloudLogOut = cloudLogOut
        self.notice = notice
        self.keepCaFile = keepCaFile
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: dialog45Em) {
            PrinterConnectionContent(sheet: self)
        }
    }
}

extension View {
    /// PrinterConnectionSheet while `isPresented`.
    public func printerConnectionSheet(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onSave: @escaping (ModelSettings, _ name: String) -> Void,
        onDismiss: @escaping () -> Void,
        onTest: @escaping @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome = { _ in .failure(PrintHostTestOutcome.Failure(message: "")) },
        lookup: @escaping @MainActor () -> AsyncStream<[BonjourReply]> = { AsyncStream { $0.finish() } },
        scanCreality: @escaping @MainActor () async -> [CrealityHost] = { [] },
        loadPrinters: @escaping @MainActor (PhysicalPrinter) async -> HostPrintersOutcome = { _ in .success(HostPrintersOutcome.Success(printers: [])) },
        discoverFlashforge: @escaping @MainActor () async -> FlashforgeDiscoveryOutcome = { .failure(FlashforgeDiscoveryOutcome.Failure(message: "")) },
        cloudLogin: @escaping @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome = { _, _ in
            .failure(CloudLoginOutcome.Failure(message: ""))
        },
        cloudLoggedIn: @escaping @MainActor (PhysicalPrinter) async -> Bool = { _ in false },
        cloudLogOut: @escaping @MainActor (PhysicalPrinter) async -> Void = { _ in },
        notice: String? = nil,
        keepCaFile: @escaping @MainActor (ExternalDocumentReference) async -> String? = { _ in nil }
    ) -> some View {
        modifier(
            PrinterConnectionSheet(
                isPresented: isPresented,
                load: load,
                checkName: checkName,
                onSave: onSave,
                onDismiss: onDismiss,
                onTest: onTest,
                lookup: lookup,
                scanCreality: scanCreality,
                loadPrinters: loadPrinters,
                discoverFlashforge: discoverFlashforge,
                cloudLogin: cloudLogin,
                cloudLoggedIn: cloudLoggedIn,
                cloudLogOut: cloudLogOut,
                notice: notice,
                keepCaFile: keepCaFile
            )
        )
    }
}

private struct PrinterConnectionContent: View {
    let sheet: PrinterConnectionSheet
    @State private var connection: PrinterConnection?
    @State private var problem: String?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(catalog.translate("Physical Printer"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                if let problem {
                    Text(problem)
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                        .padding(.horizontal, 16)
                }
                if let notice = sheet.notice {
                    LocalNetworkNotice(notice)
                        .padding(.horizontal, 16)
                }
                if let loaded = connection {
                    ConnectionForm(
                        connection: loaded,
                        checkName: sheet.checkName,
                        onSave: sheet.onSave,
                        onTest: sheet.onTest,
                        lookup: sheet.lookup,
                        scanCreality: sheet.scanCreality,
                        loadPrinters: sheet.loadPrinters,
                        discoverFlashforge: sheet.discoverFlashforge,
                        cloud: CloudActions(login: sheet.cloudLogin, loggedIn: sheet.cloudLoggedIn, logOut: sheet.cloudLogOut),
                        keepCaFile: sheet.keepCaFile,
                        catalog: catalog
                    )
                } else if problem == nil {
                    ProgressView()
                        .tint(colors.accent)
                        .padding(16)
                }
            }
        }
        .task {
            let outcome = await sheet.load()
            if Task.isCancelled { return }
            switch outcome {
            case .success(let success): connection = success.connection
            case .failure(let failure): problem = failure.message
            }
        }
    }
}

/// What the Test button last found out, for the printer it tested.
private struct Tested {
    let printer: PhysicalPrinter
    let outcome: PrintHostTestOutcome
}

/// A printer of a cloud host and what its test said, which a login or a question follows.
private struct LoginPrinter: Hashable {
    let printer: PhysicalPrinter
    let message: String
}

/// The fields of the form, in their order, which Next on the keyboard goes through.
private enum ConnectionField: Hashable {
    case name, host, webUi, user, password, apiKey, serialNumber, port, caFile
}

/// produceState(false, type, loginChanges)
private struct LoginKey: Hashable {
    let type: PrintHostType
    let loginChanges: Int
}

/// The dialog's name of the preset and its "Print Host upload" group, with OK.
private struct ConnectionForm: View {
    let connection: PrinterConnection
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let onSave: (ModelSettings, _ name: String) -> Void
    let onTest: @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome
    let lookup: @MainActor () -> AsyncStream<[BonjourReply]>
    let scanCreality: @MainActor () async -> [CrealityHost]
    let loadPrinters: @MainActor (PhysicalPrinter) async -> HostPrintersOutcome
    let discoverFlashforge: @MainActor () async -> FlashforgeDiscoveryOutcome
    let cloud: CloudActions
    let keepCaFile: @MainActor (ExternalDocumentReference) async -> String?
    @State private var scope = LaunchedTasks()
    // The login outside the app the Test button started (OAuthDialog).
    @State private var authorizing: PhysicalPrinter?
    // is_logged_in(), read again after a login or a log-out.
    @State private var loginChanges = 0
    @State private var confirmingLogOut = false
    @State private var name: String
    // update() runs as the dialog opens: a cloud host fills in its address.
    @State private var settings: ModelSettings
    @State private var validation: PresetNameValidation?
    @State private var checkedName: String?
    // What the Test button last found out, for the printer it tested; the
    // desktop shows it in a message box.
    @State private var tested: Tested?
    @State private var testing = false
    // The desktop combo box lists every host; there are too many for a switch.
    @State private var choosingType = false
    // The lookup the Browse button opened.
    @State private var browsing = false
    // update_printers(): what the Refresh button found, or why it found nothing.
    @State private var hostPrinters: [String]?
    // The fields the lists of the host types and of the server's printers drop down from on a large window.
    @State private var typeAnchor = rememberOrcaPickerAnchor()
    @State private var printersAnchor = rememberOrcaPickerAnchor()
    @State private var printersProblem: String?
    @State private var refreshing = false
    // A cloud host whose Test asks for a login first (PrinterCloudAuthDialog), with what the test said.
    @State private var loggingIn: LoginPrinter?
    // 3DPrinterOS's question before its login, with what the test said.
    @State private var proceeding: LoginPrinter?
    // update_printhost_buttons(): Log Out while the host keeps a login.
    @State private var loggedIn = false
    // The Browse button's file dialog ("Open CA certificate file").
    @State private var caFilePicker = false
    // iOS: the browser a cloud host's login page opens in.
    @State private var browser = LoginBrowser()
    @FocusState private var focus: ConnectionField?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        connection: PrinterConnection,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        onSave: @escaping (ModelSettings, _ name: String) -> Void,
        onTest: @escaping @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome,
        lookup: @escaping @MainActor () -> AsyncStream<[BonjourReply]>,
        scanCreality: @escaping @MainActor () async -> [CrealityHost],
        loadPrinters: @escaping @MainActor (PhysicalPrinter) async -> HostPrintersOutcome,
        discoverFlashforge: @escaping @MainActor () async -> FlashforgeDiscoveryOutcome,
        cloud: CloudActions,
        keepCaFile: @escaping @MainActor (ExternalDocumentReference) async -> String?,
        /// The catalogue the name's " - Copy" is translated with, as the environment is not there yet.
        catalog: OrcaCatalog
    ) {
        self.connection = connection
        self.checkName = checkName
        self.onSave = onSave
        self.onTest = onTest
        self.lookup = lookup
        self.scanCreality = scanCreality
        self.loadPrinters = loadPrinters
        self.discoverFlashforge = discoverFlashforge
        self.cloud = cloud
        self.keepCaFile = keepCaFile
        let copy = catalog.translate("Copy", context: "PresetName")
        _name = State(initialValue: connection.saveNameCopySuffix ? "\(connection.saveName) - \(copy)" : connection.saveName)
        _settings = State(initialValue: connection.settings.withHostDefaults())
    }

    // m_on_change: update() when the kind of host or of its login changes,
    // update_ports() when the printer of an Obico account does.
    private func set(_ key: String, _ value: String) {
        var next = ModelSettings(settings.values.merging([key: value]))
        if key == "host_type" || key == "printhost_authorization_type" { next = next.withHostDefaults() }
        if key == "printhost_port" && PrintHostType.of(key: next.values["host_type"] ?? "") == .obico {
            next = ModelSettings(next.values.merging(["print_host_webui": ObicoHost.webUi(host: next.values["print_host"] ?? "", port: value)]))
        }
        settings = next
        // What Test said was about another host; the desktop's message box is gone by now.
        if key == "host_type" || key == "print_host" { tested = nil }
    }

    /// The fields the form shows, in their order, those that take no input left out.
    private func fields(_ type: PrintHostType, _ printer: PhysicalPrinter) -> [ConnectionField] {
        var fields: [ConnectionField] = [.name]
        if type.hostEditable { fields.append(.host) }
        if type.showsWebUi { fields.append(.webUi) }
        if type.takesUserPassword && printer.usesUserPassword {
            fields.append(contentsOf: [.user, .password])
        } else if type.showsApiKey {
            fields.append(.apiKey)
        }
        if type.takesSerialNumber { fields.append(.serialNumber) }
        if type.supportsMultiplePrinters { fields.append(.port) }
        if type != .simplyprint { fields.append(.caFile) }
        return fields
    }

    /// ImeAction.Next: the field after `field`, none after the last.
    private func next(after field: ConnectionField, in fields: [ConnectionField]) -> ConnectionField? {
        fields.firstIndex(of: field).flatMap { fields.getOrNull($0 + 1) }
    }

    /// CloudAuthorizingSheet's onDone: the wait ends with the login's outcome, as the test's.
    private func finishLogin(_ loginPrinter: PhysicalPrinter, _ outcome: CloudLoginOutcome) {
        guard authorizing == loginPrinter else { return }
        browser.close()
        authorizing = nil
        loginChanges += 1
        tested = switch outcome {
        case .success: Tested(printer: loginPrinter, outcome: .success(PrintHostTestOutcome.Success(description: "")))
        case .failure(let failure): Tested(printer: loginPrinter, outcome: .failure(PrintHostTestOutcome.Failure(message: failure.message)))
        }
    }

    var body: some View {
        let printer = PhysicalPrinter(name: name, settings: settings)
        let type = printer.hostType ?? .octoprint
        lists(questions(form(printer, type), printer), type)
            .task(id: name) {
                do { try await Task.sleep(for: .milliseconds(nameCheckDelayMillis)) } catch { return }
                let outcome = await checkName(name)
                if Task.isCancelled { return }
                validation = switch outcome {
                case .success(let success): success.validation
                case .failure(let failure): PresetNameValidation(check: .invalid, info: [OrcaText(msgid: failure.message)])
                }
                checkedName = name
            }
            .task(id: LoginKey(type: type, loginChanges: loginChanges)) {
                let value = type.logsInOutside ? await cloud.loggedIn(printer) : false
                if Task.isCancelled { return }
                loggedIn = value
            }
    }

    /// The form, from the preset's name to OK.
    private func form(_ printer: PhysicalPrinter, _ type: PrintHostType) -> some View {
        let shown = fields(type, printer)
        let current = checkedName == name ? validation : nil
        return VStack(alignment: .leading, spacing: 0) {
            nameRows(current, shown)
            hostRows(printer, type, shown)
            loginRows(printer, type, shown)
            caFileRows(type, shown)
            OrcaButton(catalog.translate("OK"), onClick: { onSave(settings, name) }, enabled: current != nil && current?.check != .invalid)
                .orcaButtonFillsWidth()
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
    }

    /// "Save Machine as", the name, and what its check says of it.
    @ViewBuilder
    private func nameRows(_ current: PresetNameValidation?, _ shown: [ConnectionField]) -> some View {
        let colors = theme.colors
        Text(catalog.format(OrcaText(msgid: "Save %s as", args: [PresetKind.printer.tabTitle], translateArgs: true)))
            .foregroundStyle(colors.text)
            .font(theme.typography.body14)
            .padding(.top, 8)
        OrcaTextField(name, onValueChange: { name = $0 })
            .submitLabel(.next)
            .focused($focus, equals: .name)
            .onSubmit { focus = next(after: .name, in: shown) }
            .padding(.top, 8)
        if let info = current?.info, !info.isEmpty {
            // m_valid_label, in the dialog's orange.
            Text(catalog.format(info))
                .foregroundStyle(colors.secondary)
                .font(theme.typography.body13)
                .padding(.top, 4)
        }
    }

    /// The kind of host, its address with Browse, Test and Log Out, what Test said, and the host's page.
    @ViewBuilder
    private func hostRows(_ printer: PhysicalPrinter, _ type: PrintHostType, _ shown: [ConnectionField]) -> some View {
        let colors = theme.colors
        Text(catalog.translate("Print Host upload"))
            .foregroundStyle(colors.textLabel)
            .font(theme.typography.body13)
            .padding(.top, 12)
            .padding(.bottom, 4)
        HStack(alignment: .center, spacing: 0) {
            Text(catalog.translate("Host Type"))
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaComboField(catalog.translate(type.label), onClick: { choosingType = true })
                .frame(width: 200)
                .orcaPickerAnchor(typeAnchor)
        }
        .padding(.vertical, 6)
        Field(label: catalog.translate("Hostname, IP or URL"), value: printer.host, enabled: type.hostEditable) { set("print_host", $0.trim()) }
            .focused($focus, equals: .host)
            .onSubmit { focus = next(after: .host, in: shown) }
        // update_printhost_buttons(): Browse for a host that finds itself on
        // the network, Test once there is an address.
        HStack(alignment: .center, spacing: 8) {
            if type.hasAutoDiscovery {
                OrcaButton(catalog.translate("Browse") + " ...", onClick: { browsing = true }, style: .regular, icon: .printerHostBrowser)
            }
            OrcaButton(
                // update_printhost_buttons(): a cloud host logs in with it.
                catalog.translate(type.isCloud ? "Login/Test" : "Test"),
                onClick: { test(printer) },
                style: .regular,
                enabled: !printer.host.isBlank && !testing,
                icon: .printerHostTest
            )
            if loggedIn {
                OrcaButton(catalog.translate("Log Out"), onClick: { confirmingLogOut = true }, style: .regular)
            }
        }
        .padding(.vertical, 4)
        if let tested {
            Text(testedText(tested))
                .foregroundStyle(tested.outcome.isSuccess ? colors.text : colors.error)
                .font(theme.typography.body12)
                .padding(.vertical, 4)
        }
        if type.showsWebUi {
            Field(label: catalog.translate("Device UI"), value: settings.values["print_host_webui"] ?? "") { set("print_host_webui", $0.trim()) }
                .focused($focus, equals: .webUi)
                .onSubmit { focus = next(after: .webUi, in: shown) }
        }
    }

    /// The Test button: the host is tested, or a cloud host that did not answer logs in.
    private func test(_ printer: PhysicalPrinter) {
        tested = nil
        testing = true
        let testedPrinter = printer
        scope.launch {
            let outcome = await onTest(testedPrinter)
            if Task.isCancelled { return }
            // A cloud host that did not answer logs in (Obico's PrinterCloudAuthDialog,
            // SimplyPrint's OAuthDialog); 3DPrinterOS asks first.
            if case .failure(let failure) = outcome, testedPrinter.hostType == .obico {
                loggingIn = LoginPrinter(printer: testedPrinter, message: failure.message)
            } else if case .failure(let failure) = outcome, testedPrinter.hostType == .printer3dOs {
                proceeding = LoginPrinter(printer: testedPrinter, message: failure.message)
            } else if case .failure = outcome, testedPrinter.hostType?.logsInOutside == true {
                authorizing = testedPrinter
            } else {
                tested = Tested(printer: testedPrinter, outcome: outcome)
            }
            testing = false
        }
    }

    /// update(): a host that takes a login shows the fields for it instead of
    /// the key; then the serial number of a Flashforge printer and the printer
    /// of a server of several, with Refresh.
    @ViewBuilder
    private func loginRows(_ printer: PhysicalPrinter, _ type: PrintHostType, _ shown: [ConnectionField]) -> some View {
        let colors = theme.colors
        if type.takesUserPassword {
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Authorization Type"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaSegmentedSwitch(
                    [catalog.translate("API key"), catalog.translate("HTTP digest")],
                    selectedIndex: printer.usesUserPassword ? 1 : 0,
                    onSelect: { set("printhost_authorization_type", $0 == 1 ? "user" : "key") }
                )
            }
            .padding(.vertical, 6)
        }
        if type.takesUserPassword && printer.usesUserPassword {
            Field(label: catalog.translate("User"), value: printer.user) { set("printhost_user", $0) }
                .focused($focus, equals: .user)
                .onSubmit { focus = next(after: .user, in: shown) }
            Field(label: catalog.translate("Password"), value: printer.password) { set("printhost_password", $0) }
                .focused($focus, equals: .password)
                .onSubmit { focus = next(after: .password, in: shown) }
        } else if type.showsApiKey {
            Field(label: catalog.translate("API Key / Password"), value: printer.apiKey) { set("printhost_apikey", $0) }
                .focused($focus, equals: .apiKey)
                .onSubmit { focus = next(after: .apiKey, in: shown) }
        }
        if type.takesSerialNumber {
            Field(label: catalog.translate("Serial Number"), value: settings.values["flashforge_serial_number"] ?? "") {
                set("flashforge_serial_number", $0.trim())
            }
            .focused($focus, equals: .serialNumber)
            .onSubmit { focus = next(after: .serialNumber, in: shown) }
        }
        if type.supportsMultiplePrinters {
            Field(label: catalog.translate("Printer"), value: printer.port) { set("printhost_port", $0) }
                .focused($focus, equals: .port)
                .onSubmit { focus = next(after: .port, in: shown) }
            // The Refresh button beside it, which lists the server's printers.
            OrcaButton(
                catalog.translate("Refresh") + " ...",
                onClick: {
                    printersProblem = nil
                    refreshing = true
                    scope.launch {
                        let outcome = await loadPrinters(printer)
                        if Task.isCancelled { return }
                        switch outcome {
                        case .success(let success): hostPrinters = success.printers.isEmpty ? nil : success.printers
                        case .failure(let failure): printersProblem = failure.message
                        }
                        refreshing = false
                    }
                },
                style: .regular,
                enabled: !printer.host.isBlank && !refreshing,
                icon: .monitorSignalStrong
            )
            .orcaPickerAnchor(printersAnchor)
            .padding(.vertical, 4)
            if let printersProblem {
                Text(catalog.translate("Connection to printers connected via the print host failed.") + "\n\n" + printersProblem)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body12)
                    .padding(.vertical, 4)
            }
        }
    }

    /// "HTTPS CA File", which Http::ca_file_supported() offers with curl's
    /// OpenSSL as on Android, with its Browse button and the hint under it;
    /// SimplyPrint does not use it.
    @ViewBuilder
    private func caFileRows(_ type: PrintHostType, _ shown: [ConnectionField]) -> some View {
        let caFileEnabled = type != .simplyprint
        Field(label: catalog.translate("HTTPS CA File"), value: settings.values["printhost_cafile"] ?? "", enabled: caFileEnabled) { set("printhost_cafile", $0) }
            .focused($focus, equals: .caFile)
            .onSubmit { focus = next(after: .caFile, in: shown) }
        OrcaButton(catalog.translate("Browse") + " ...", onClick: { caFilePicker = true }, style: .regular, enabled: caFileEnabled, icon: .monitorSignalStrong)
            .padding(.vertical, 4)
        Text(catalog.translate("HTTPS CA file is optional. It is only needed if you use HTTPS with a self-signed certificate."))
            .foregroundStyle(theme.colors.textSide)
            .font(theme.typography.body12)
            .padding(.bottom, 4)
    }

    /// The logins the Test button starts and the questions of the form, over `content`.
    private func questions(_ content: some View, _ printer: PhysicalPrinter) -> some View {
        content
            // CloudAuthorizingSheet's OrcaSheet.
            .orcaSheet(
                value: authorizing,
                onDismissRequest: { if let authorizing { finishLogin(authorizing, .failure(CloudLoginOutcome.Failure(message: loginWords(authorizing).canceled))) } },
                dialogWidth: dialog45Em
            ) { loginPrinter in
                let words = loginWords(loginPrinter)
                CloudAuthorizingSheet(
                    title: words.title,
                    canceled: words.canceled,
                    login: {
                        // Closing the browser is the wait's Cancel.
                        browser.onCancel = { finishLogin(loginPrinter, .failure(CloudLoginOutcome.Failure(message: words.canceled))) }
                        let browser = browser
                        return await cloud.login(loginPrinter) { url in Task { @MainActor in browser.open(url) } }
                    },
                    onDone: { outcome in finishLogin(loginPrinter, outcome) }
                )
            }
            .background {
                // print_host_logout: "Are you sure to log out?"
                Color.clear.dialogAlert("", isPresented: confirmingLogOut) {
                    Button(catalog.translate("Yes")) {
                        confirmingLogOut = false
                        scope.launch {
                            await cloud.logOut(printer)
                            if Task.isCancelled { return }
                            loginChanges += 1
                        }
                    }
                    Button(catalog.translate("No"), role: .cancel) { confirmingLogOut = false }
                } message: {
                    Text(catalog.translate("Are you sure to log out?"))
                }
            }
            .background {
                // "Valid session not detected. Proceed with login to 3DPrinterOS?"; No keeps what the test said.
                Color.clear.dialogAlert(catalog.translate("Proceed"), value: proceeding) { login in
                    Button(catalog.translate("Yes")) {
                        proceeding = nil
                        authorizing = login.printer
                    }
                    Button(catalog.translate("No"), role: .cancel) {
                        proceeding = nil
                        tested = Tested(printer: login.printer, outcome: .failure(PrintHostTestOutcome.Failure(message: login.message)))
                    }
                } message: { _ in
                    Text(catalog.translate("Valid session not detected. Proceed with login to 3DPrinterOS?"))
                }
            }
            .background {
                Color.clear.cloudLoginSheet(url: loggingIn.map { ObicoHost.loginUrl(host: $0.printer.host) }) { token in
                    guard let login = loggingIn else { return }
                    loggingIn = nil
                    // The key field takes whatever the login gave, even nothing.
                    set("printhost_apikey", token)
                    tested = Tested(
                        printer: login.printer,
                        outcome: token.isEmpty ? .failure(PrintHostTestOutcome.Failure(message: login.message)) : .success(PrintHostTestOutcome.Success(description: ""))
                    )
                }
            }
    }

    /// The form's lists — the kinds of host, the server's printers, the
    /// lookups of Browse — and the CA file's document picker, over `content`.
    private func lists(_ content: some View, _ type: PrintHostType) -> some View {
        let types = PrintHostType.allCases
        // update_host_type(): the combo box lists every host, with its label translated.
        let typeLabels = types.map { catalog.translate($0.label) }
        return content
            // The Browse button's file dialog ("Open CA certificate file").
            .documentPicker(isPresented: $caFilePicker) { document in
                scope.launch {
                    let path = await keepCaFile(document)
                    if Task.isCancelled { return }
                    if let path { set("printhost_cafile", path) }
                }
            }
            .choiceListSheet(
                isPresented: choosingType,
                title: catalog.translate("Host Type"),
                items: typeLabels,
                onDismiss: { choosingType = false },
                onChoose: { label in
                    choosingType = false
                    if let chosen = typeLabels.firstIndex(of: label).flatMap({ types.getOrNull($0) }) { set("host_type", chosen.key) }
                },
                anchor: typeAnchor
            )
            .background {
                Color.clear.choiceListSheet(
                    isPresented: hostPrinters != nil,
                    title: catalog.translate("Printer"),
                    items: hostPrinters ?? [],
                    onDismiss: { hostPrinters = nil },
                    onChoose: { slug in
                        hostPrinters = nil
                        set("printhost_port", slug)
                    },
                    // The server's printers drop down from the Refresh button that listed them.
                    anchor: printersAnchor
                )
            }
            // A Creality printer is found by its own scan, which the dialog gives an address of http://<ip>.
            .background {
                // A Flashforge printer answers a broadcast of its own and brings its serial number.
                Color.clear.flashforgeDiscoverySheet(
                    isPresented: browsing && type == .flashforge,
                    discover: discoverFlashforge,
                    onChoose: { found in
                        browsing = false
                        set("print_host", found.ipAddress)
                        set("flashforge_serial_number", found.serialNumber)
                    },
                    onDismiss: { browsing = false }
                )
            }
            .background {
                Color.clear.crealityDiscoverySheet(
                    isPresented: browsing && type == .crealityPrint,
                    scan: scanCreality,
                    onChoose: { ip in
                        browsing = false
                        set("print_host", "http://\(ip)")
                    },
                    onDismiss: { browsing = false }
                )
            }
            .background {
                Color.clear.bonjourLookupSheet(
                    isPresented: browsing && type != .flashforge && type != .crealityPrint,
                    lookup: lookup,
                    onChoose: { address in
                        browsing = false
                        set("print_host", address)
                    },
                    onDismiss: { browsing = false }
                )
            }
    }

    /// The dialog's words for the login of `loginPrinter`: TokenAuthDialog is
    /// titled 3DPrinterOS; a cancelled one leaves login() nothing to read.
    private func loginWords(_ loginPrinter: PhysicalPrinter) -> (title: String, canceled: String) {
        let tokenAuth = loginPrinter.hostType == .printer3dOs
        return (tokenAuth ? "3DPrinterOS" : catalog.translate("Login"), tokenAuth ? "Could not parse server response." : "User canceled.")
    }

    /// What the Test button says of the printer it tested.
    private func testedText(_ tested: Tested) -> String {
        let testedType = tested.printer.hostType ?? .octoprint
        switch tested.outcome {
        case .success(let success):
            // get_test_ok_msg() and get_test_failed_msg() of the host.
            return catalog.translate(tested.printer.testOkMessage ?? testedType.testOkMessage) +
                // 3DPrinterOS names the account of the session it had before the test.
                (testedType == .printer3dOs && !success.description.isEmpty ? catalog.translate(" Logined as user: ") + success.description : "")
        case .failure(let failure):
            let note = testedType.testFailedNote.map { catalog.translate($0) }
            let gap = testedType == .flashair ? "\n" : "\n\n"
            // The host's message as format_error() words it, in the app's language when it is Orca's.
            let message = failure.text.isEmpty ? failure.message : catalog.format(failure.text)
            return "\(catalog.translate(tested.printer.testFailedMessage ?? testedType.testFailedMessage)): \(message)" + (note.map { gap + $0 } ?? "")
        }
    }
}

extension PrintHostTestOutcome {
    fileprivate var isSuccess: Bool {
        if case .success = self { true } else { false }
    }
}

/// The login of a cloud host outside the app, with the dialog's words for it.
final class CloudActions: @unchecked Sendable {
    let login: @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome
    let loggedIn: @MainActor (PhysicalPrinter) async -> Bool
    let logOut: @MainActor (PhysicalPrinter) async -> Void

    init(
        login: @escaping @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome,
        loggedIn: @escaping @MainActor (PhysicalPrinter) async -> Bool,
        logOut: @escaping @MainActor (PhysicalPrinter) async -> Void
    ) {
        self.login = login
        self.loggedIn = loggedIn
        self.logOut = logOut
    }
}

/// wxLaunchDefaultBrowser(): the page in the browser; nothing without one.
///
/// iOS: `openURL`, the environment's OpenURLAction, hands the page to the
/// browser; a text that is no URL opens nothing.
@MainActor
public func openInBrowser(_ openURL: OpenURLAction, _ url: String) {
    if let page = URL(string: url) { openURL(page) }
}

/// The login page of a cloud host, which the Android version opens in the
/// phone's browser (openInBrowser): iOS opens it in the browser it gives a
/// login (ASWebAuthenticationSession), over the app, which stays in the
/// foreground for what the host's login needs of it — SimplyPrint's callback
/// to its server on localhost, 3DPrinterOS's polling. It closes once the
/// login ends; closing it is `onCancel`.
@MainActor
private final class LoginBrowser: NSObject {
    /// What closing the browser does.
    var onCancel: (() -> Void)?
    #if os(iOS)
    private var session: ASWebAuthenticationSession?
    /// The page opened last, which tells its session's end from an earlier one's.
    private var opened = 0
    #endif

    func open(_ page: String) {
        #if os(iOS)
        guard let url = URL(string: page) else { return }
        close()
        opened += 1
        let token = opened
        // A scheme the page never comes back with: the host's own callback ends the login, and close() the browser.
        let session = ASWebAuthenticationSession(url: url, callback: .customScheme(loginCallbackScheme)) { @Sendable [weak self] _, error in
            let canceled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            Task { @MainActor in self?.ended(token, canceled: canceled) }
        }
        session.presentationContextProvider = self
        self.session = session
        start(token, attempts: settleAttempts)
        #endif
    }

    func close() {
        #if os(iOS)
        let open = session
        session = nil
        open?.cancel()
        #endif
    }

    #if os(iOS)
    /// Starts the session of `token` once the sheets over the window stand
    /// still: the wait's sheet comes up as the login opens its page, and UIKit
    /// presents nothing over a sheet that is still moving.
    private func start(_ token: Int, attempts: Int) {
        guard token == opened, let session else { return }
        if attempts > 0 && transitioning {
            DispatchQueue.main.asyncAfter(deadline: .now() + settleMillis / 1000) { [weak self] in self?.start(token, attempts: attempts - 1) }
            return
        }
        session.start()
    }

    /// Whether the controller a presentation over the window would come from is still coming or going.
    private var transitioning: Bool {
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top?.isBeingPresented == true || top?.isBeingDismissed == true || top?.transitionCoordinator != nil
    }

    /// The window of the scene the user works in.
    private var window: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return active?.windows.first { $0.isKeyWindow } ?? active?.windows.first
    }

    private func ended(_ token: Int, canceled: Bool) {
        // close() ends the session itself, and an earlier page's end comes too late.
        guard token == opened, session != nil else { return }
        session = nil
        if canceled { onCancel?() }
    }
    #endif
}

#if os(iOS)
extension LoginBrowser: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window ?? ASPresentationAnchor()
    }
}

/// How long the browser waits for the sheets to stand still, a tenth of a second at a time.
private let settleMillis = 100.0
private let settleAttempts = 20

/// The scheme of the login's callback, which no page uses.
private let loginCallbackScheme = "orcinus-login"
#endif

/// OAuthDialog: "Authorizing..." with Cancel while the login page is open in
/// the browser and the app waits for it to come back; Cancel stops the wait,
/// which the desktop reports as "User canceled.". A larger window shows it as
/// the dialog, 45 em wide.
///
/// On a phone a bottom sheet at half the screen or all of it, on a larger
/// window a dialog 460 points wide in its middle, under the login's browser; a
/// swipe down, or a tap beside the dialog, is Cancel. ConnectionForm presents
/// it.
private struct CloudAuthorizingSheet: View {
    let title: String
    let canceled: String
    let login: @MainActor () async -> CloudLoginOutcome
    let onDone: (CloudLoginOutcome) -> Void
    // LaunchedEffect(Unit): the login runs once while the sheet is there,
    // also while the browser covers it, which can end SwiftUI's task.
    @State private var effect = LaunchedTasks()
    @State private var launched = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.vertical, 4)
            HStack(alignment: .center, spacing: 0) {
                ProgressView()
                    .tint(colors.accent)
                    .frame(width: 20, height: 20)
                Text(catalog.translate("Authorizing..."))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.leading, 8)
            }
            .padding(.vertical, 8)
            OrcaButton(catalog.translate("Cancel"), onClick: { onDone(.failure(CloudLoginOutcome.Failure(message: canceled))) }, style: .regular)
                .orcaButtonFillsWidth()
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        .onAppear {
            if launched { return }
            launched = true
            effect.launch {
                let outcome = await login()
                if Task.isCancelled { return }
                onDone(outcome)
            }
        }
    }
}

/// Plater::send_gcode_legacy(): the G-code of the plate goes to the host of the
/// printer preset, with a switch for starting the print at once
/// (PrintHostPostUploadAction::StartPrint). A preset without a host has
/// nothing to send to; its host is set up with the Connection button. A larger
/// window shows it as a dialog of PrintHostSendDialog's width (the Flashforge
/// one's SetMinSize(560, 420)).
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, on a larger window a dialog 560 points wide in its middle, as
/// tall as its content within the window; its content scrolls, and a swipe
/// down, or a tap beside the dialog, is `onDismiss`. Its questions are iOS's
/// alerts, and the lists of the printer's pages bottom sheets over it on a
/// phone, which drop down from their fields on a larger window. `above` is
/// what the caller shows over the sheet, such as PrintHostJobsReport: iOS
/// presents an alert or a sheet over this one only from within it.
public struct SendToPrinterSheet<Above: ViewModifier>: ViewModifier {
    let isPresented: Bool
    let load: @MainActor () async -> PrinterConnectionOutcome
    let onSend: (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void
    let onDismiss: () -> Void
    let loadSlots: @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome
    let filaments: [SentFilament]
    let notice: String?
    let loadFlashforgeSlots: @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome
    let plateBedType: Int
    let loadPrinter3dOsLists: @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome
    let loadRecent: @MainActor ([String]) async -> LinkedHashMap<String, String>
    let keepRecent: (LinkedHashMap<String, String>) -> Void
    let uploadName: String
    let loadGroups: @MainActor (PhysicalPrinter) async -> [String]
    let loadStorage: @MainActor (PhysicalPrinter) async -> HostStorageOutcome
    let switchToDeviceTab: Bool
    let keepSwitchToDeviceTab: (Bool) -> Void
    let above: Above

    public init(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        onSend: @escaping (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void,
        onDismiss: @escaping () -> Void,
        /// The slots of a printer's material boxes (CrealityPrint::query_boxes_info).
        loadSlots: @escaping @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome = { _ in .success(PrinterSlotsOutcome.Success(slots: [])) },
        /// The filaments of the plate, which the slots are matched to.
        filaments: [SentFilament] = [],
        /// Why the printers of the local network cannot be reached, when the system says so.
        notice: String? = nil,
        /// The slots of a Flashforge printer's material station (Flashforge::fetch_material_slots).
        loadFlashforgeSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome = { _ in .failure(FlashforgeSlotsOutcome.Failure(message: "")) },
        /// The plate's type as a BedType value, which the Elegoo dialog compares its plate side with (curr_bed_type).
        plateBedType: Int = 1,
        /// 3DPrinterOS's session check and the cloud's projects and printer types.
        loadPrinter3dOsLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome = { _ in
            .failure(Printer3dOsListsOutcome.Failure(message: ""))
        },
        /// The send dialogs' last choices, which OrcaSlicer.conf keeps in its "recent" section.
        loadRecent: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String> = { _ in [:] },
        keepRecent: @escaping (LinkedHashMap<String, String>) -> Void = { _ in },
        /// The name the G-code goes by (output_filepath_for_project()), which the upload path ends in.
        uploadName: String = "plate.gcode",
        /// get_groups() and get_storage() of the host, which the dialog offers.
        loadGroups: @escaping @MainActor (PhysicalPrinter) async -> [String] = { _ in [] },
        loadStorage: @escaping @MainActor (PhysicalPrinter) async -> HostStorageOutcome = { _ in .success(HostStorageOutcome.Success(paths: [], names: [])) },
        /// open_device_tab_post_upload, and its keeping when the dialog uploads.
        switchToDeviceTab: Bool = false,
        keepSwitchToDeviceTab: @escaping (Bool) -> Void = { _ in },
        above: Above
    ) {
        self.isPresented = isPresented
        self.load = load
        self.onSend = onSend
        self.onDismiss = onDismiss
        self.loadSlots = loadSlots
        self.filaments = filaments
        self.notice = notice
        self.loadFlashforgeSlots = loadFlashforgeSlots
        self.plateBedType = plateBedType
        self.loadPrinter3dOsLists = loadPrinter3dOsLists
        self.loadRecent = loadRecent
        self.keepRecent = keepRecent
        self.uploadName = uploadName
        self.loadGroups = loadGroups
        self.loadStorage = loadStorage
        self.switchToDeviceTab = switchToDeviceTab
        self.keepSwitchToDeviceTab = keepSwitchToDeviceTab
        self.above = above
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: OrcaDialogWidth.medium) {
            SendToPrinterContent(
                load: load,
                onSend: onSend,
                loadSlots: loadSlots,
                filaments: filaments,
                notice: notice,
                loadFlashforgeSlots: loadFlashforgeSlots,
                plateBedType: plateBedType,
                loadPrinter3dOsLists: loadPrinter3dOsLists,
                loadRecent: loadRecent,
                keepRecent: keepRecent,
                uploadName: uploadName,
                loadGroups: loadGroups,
                loadStorage: loadStorage,
                switchToDeviceTab: switchToDeviceTab,
                keepSwitchToDeviceTab: keepSwitchToDeviceTab
            )
            .modifier(above)
        }
    }
}

extension SendToPrinterSheet where Above == EmptyModifier {
    public init(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        onSend: @escaping (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void,
        onDismiss: @escaping () -> Void,
        loadSlots: @escaping @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome = { _ in .success(PrinterSlotsOutcome.Success(slots: [])) },
        filaments: [SentFilament] = [],
        notice: String? = nil,
        loadFlashforgeSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome = { _ in .failure(FlashforgeSlotsOutcome.Failure(message: "")) },
        plateBedType: Int = 1,
        loadPrinter3dOsLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome = { _ in
            .failure(Printer3dOsListsOutcome.Failure(message: ""))
        },
        loadRecent: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String> = { _ in [:] },
        keepRecent: @escaping (LinkedHashMap<String, String>) -> Void = { _ in },
        uploadName: String = "plate.gcode",
        loadGroups: @escaping @MainActor (PhysicalPrinter) async -> [String] = { _ in [] },
        loadStorage: @escaping @MainActor (PhysicalPrinter) async -> HostStorageOutcome = { _ in .success(HostStorageOutcome.Success(paths: [], names: [])) },
        switchToDeviceTab: Bool = false,
        keepSwitchToDeviceTab: @escaping (Bool) -> Void = { _ in }
    ) {
        self.init(
            isPresented: isPresented,
            load: load,
            onSend: onSend,
            onDismiss: onDismiss,
            loadSlots: loadSlots,
            filaments: filaments,
            notice: notice,
            loadFlashforgeSlots: loadFlashforgeSlots,
            plateBedType: plateBedType,
            loadPrinter3dOsLists: loadPrinter3dOsLists,
            loadRecent: loadRecent,
            keepRecent: keepRecent,
            uploadName: uploadName,
            loadGroups: loadGroups,
            loadStorage: loadStorage,
            switchToDeviceTab: switchToDeviceTab,
            keepSwitchToDeviceTab: keepSwitchToDeviceTab,
            above: EmptyModifier()
        )
    }
}

extension View {
    /// SendToPrinterSheet while `isPresented`.
    public func sendToPrinterSheet(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        onSend: @escaping (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void,
        onDismiss: @escaping () -> Void,
        loadSlots: @escaping @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome = { _ in .success(PrinterSlotsOutcome.Success(slots: [])) },
        filaments: [SentFilament] = [],
        notice: String? = nil,
        loadFlashforgeSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome = { _ in .failure(FlashforgeSlotsOutcome.Failure(message: "")) },
        plateBedType: Int = 1,
        loadPrinter3dOsLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome = { _ in
            .failure(Printer3dOsListsOutcome.Failure(message: ""))
        },
        loadRecent: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String> = { _ in [:] },
        keepRecent: @escaping (LinkedHashMap<String, String>) -> Void = { _ in },
        uploadName: String = "plate.gcode",
        loadGroups: @escaping @MainActor (PhysicalPrinter) async -> [String] = { _ in [] },
        loadStorage: @escaping @MainActor (PhysicalPrinter) async -> HostStorageOutcome = { _ in .success(HostStorageOutcome.Success(paths: [], names: [])) },
        switchToDeviceTab: Bool = false,
        keepSwitchToDeviceTab: @escaping (Bool) -> Void = { _ in }
    ) -> some View {
        modifier(
            SendToPrinterSheet(
                isPresented: isPresented,
                load: load,
                onSend: onSend,
                onDismiss: onDismiss,
                loadSlots: loadSlots,
                filaments: filaments,
                notice: notice,
                loadFlashforgeSlots: loadFlashforgeSlots,
                plateBedType: plateBedType,
                loadPrinter3dOsLists: loadPrinter3dOsLists,
                loadRecent: loadRecent,
                keepRecent: keepRecent,
                uploadName: uploadName,
                loadGroups: loadGroups,
                loadStorage: loadStorage,
                switchToDeviceTab: switchToDeviceTab,
                keepSwitchToDeviceTab: keepSwitchToDeviceTab
            )
        )
    }

    /// SendToPrinterSheet while `isPresented`, with what the caller shows over it.
    public func sendToPrinterSheet<Above: ViewModifier>(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        onSend: @escaping (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void,
        onDismiss: @escaping () -> Void,
        loadSlots: @escaping @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome = { _ in .success(PrinterSlotsOutcome.Success(slots: [])) },
        filaments: [SentFilament] = [],
        notice: String? = nil,
        loadFlashforgeSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome = { _ in .failure(FlashforgeSlotsOutcome.Failure(message: "")) },
        plateBedType: Int = 1,
        loadPrinter3dOsLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome = { _ in
            .failure(Printer3dOsListsOutcome.Failure(message: ""))
        },
        loadRecent: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String> = { _ in [:] },
        keepRecent: @escaping (LinkedHashMap<String, String>) -> Void = { _ in },
        uploadName: String = "plate.gcode",
        loadGroups: @escaping @MainActor (PhysicalPrinter) async -> [String] = { _ in [] },
        loadStorage: @escaping @MainActor (PhysicalPrinter) async -> HostStorageOutcome = { _ in .success(HostStorageOutcome.Success(paths: [], names: [])) },
        switchToDeviceTab: Bool = false,
        keepSwitchToDeviceTab: @escaping (Bool) -> Void = { _ in },
        above: Above
    ) -> some View {
        modifier(
            SendToPrinterSheet(
                isPresented: isPresented,
                load: load,
                onSend: onSend,
                onDismiss: onDismiss,
                loadSlots: loadSlots,
                filaments: filaments,
                notice: notice,
                loadFlashforgeSlots: loadFlashforgeSlots,
                plateBedType: plateBedType,
                loadPrinter3dOsLists: loadPrinter3dOsLists,
                loadRecent: loadRecent,
                keepRecent: keepRecent,
                uploadName: uploadName,
                loadGroups: loadGroups,
                loadStorage: loadStorage,
                switchToDeviceTab: switchToDeviceTab,
                keepSwitchToDeviceTab: keepSwitchToDeviceTab,
                above: above
            )
        )
    }
}

/// What follows the answer to a question of the sheet; asked again, it is another question.
private struct Proceed: Equatable {
    let id = UUID()
    let run: () -> Void

    static func == (first: Proceed, second: Proceed) -> Bool { first.id == second.id }
}

private struct SendToPrinterContent: View {
    let load: @MainActor () async -> PrinterConnectionOutcome
    let onSend: (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void
    let loadSlots: @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome
    let filaments: [SentFilament]
    let notice: String?
    let loadFlashforgeSlots: @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome
    let plateBedType: Int
    let loadPrinter3dOsLists: @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome
    let loadRecent: @MainActor ([String]) async -> LinkedHashMap<String, String>
    let keepRecent: (LinkedHashMap<String, String>) -> Void
    let uploadName: String
    let loadGroups: @MainActor (PhysicalPrinter) async -> [String]
    let loadStorage: @MainActor (PhysicalPrinter) async -> HostStorageOutcome
    let switchToDeviceTab: Bool
    let keepSwitchToDeviceTab: (Bool) -> Void
    @State private var printer: PhysicalPrinter?
    // PrintHostSendDialog: the upload path, the group of a Repetier server and
    // the storage of the host, and the check box of the Device tab.
    @State private var uploadPath: String
    @State private var validSuffix = ""
    @State private var groups: [String] = []
    @State private var group = ""
    @State private var storage = HostStorageOutcome.Success(paths: [], names: [])
    @State private var storageIndex = 0
    @State private var storageFailed = false
    @State private var switchToDevice: Bool
    // validate_path(): the question when the name does not end with the G-code's suffix, and what follows a Yes.
    @State private var suffixQuestion: Proceed?
    // send_gcode_legacy()'s question before PrusaConnect prints, and what follows its OK.
    @State private var readyQuestion: Proceed?
    // use_3mf: the plate goes as a .gcode.3mf.
    @State private var use3mf = false
    // Preset::get_printer_type(), which ElegooPrintHostSendDialog offers its options by.
    @State private var printerType = ""
    @State private var elegoo = ElegooOptions()
    @State private var problem: String?
    @State private var startPrint = false
    // A Creality printer asks which slot feeds every filament before it prints.
    @State private var mapping = false
    // So does a Flashforge printer on its local API, with the options of its dialog.
    @State private var flashforge = false
    // 3DPrinterOS asks for the cloud's project and printer type.
    @State private var cloudOptions = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        onSend: @escaping (PhysicalPrinter, _ startPrint: Bool, _ options: PrintOptions) -> Void,
        loadSlots: @escaping @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome,
        filaments: [SentFilament],
        notice: String?,
        loadFlashforgeSlots: @escaping @MainActor (PhysicalPrinter) async -> FlashforgeSlotsOutcome,
        plateBedType: Int,
        loadPrinter3dOsLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome,
        loadRecent: @escaping @MainActor ([String]) async -> LinkedHashMap<String, String>,
        keepRecent: @escaping (LinkedHashMap<String, String>) -> Void,
        uploadName: String,
        loadGroups: @escaping @MainActor (PhysicalPrinter) async -> [String],
        loadStorage: @escaping @MainActor (PhysicalPrinter) async -> HostStorageOutcome,
        switchToDeviceTab: Bool,
        keepSwitchToDeviceTab: @escaping (Bool) -> Void
    ) {
        self.load = load
        self.onSend = onSend
        self.loadSlots = loadSlots
        self.filaments = filaments
        self.notice = notice
        self.loadFlashforgeSlots = loadFlashforgeSlots
        self.plateBedType = plateBedType
        self.loadPrinter3dOsLists = loadPrinter3dOsLists
        self.loadRecent = loadRecent
        self.keepRecent = keepRecent
        self.uploadName = uploadName
        self.loadGroups = loadGroups
        self.loadStorage = loadStorage
        self.switchToDeviceTab = switchToDeviceTab
        self.keepSwitchToDeviceTab = keepSwitchToDeviceTab
        _uploadPath = State(initialValue: uploadName)
        _switchToDevice = State(initialValue: switchToDeviceTab)
    }

    // storage(): the path of the storage chosen, or of the one storage found.
    private var storagePath: String {
        if storage.names.count > 1 { return storage.paths.getOrNull(storageIndex) ?? "" }
        if storage.names.count == 1 { return storage.paths[0] }
        return ""
    }

    // filename(), group() and storage() go with the upload, and EndModal(wxID_OK) keeps them.
    private func uploading(_ options: PrintOptions) -> PrintOptions {
        let slash = uploadPath.lastIndexOf("/")
        let folder = slash < 0 ? "" : uploadPath.substring(0, slash + 1)
        var recent: LinkedHashMap<String, String> = [recentPathKey: folder]
        if !groups.isEmpty { recent[recentGroupKey] = group }
        if storage.names.count > 1 { recent[recentStorageKey] = storage.names.getOrNull(storageIndex) ?? "" }
        keepRecent(recent)
        keepSwitchToDeviceTab(switchToDevice)
        var uploaded = options
        uploaded.uploadPath = uploadPath
        uploaded.group = group
        uploaded.storage = storagePath
        uploaded.switchToDeviceTab = switchToDevice
        uploaded.use3mf = use3mf
        return uploaded
    }

    var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(catalog.translate("Send G-code to printer host"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                if let problem {
                    Text(problem)
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                        .padding(.horizontal, 16)
                }
                if let notice {
                    LocalNetworkNotice(notice)
                        .padding(.horizontal, 16)
                }
                if let host = printer {
                    page(host)
                } else if problem == nil {
                    ProgressView()
                        .tint(colors.accent)
                        .padding(16)
                }
            }
        }
        .task {
            let outcome = await load()
            if Task.isCancelled { return }
            switch outcome {
            case .success(let success):
                let connection = success.connection
                printer = connection.printer(presetName: connection.settings.values["print_host"] ?? "")
                printerType = connection.printerType
                use3mf = connection.use3mf
                // ElegooPrintHostSendDialog::init(): a Centauri opens with the choices it last uploaded with.
                if printer?.hostType == .elegooLink && ElegooOptions.printerTypes.contains(printerType) {
                    let recent = await loadRecent(elegooKeys)
                    if Task.isCancelled { return }
                    func recentInt(_ key: String) -> Int? { recent[key].flatMap { $0.isEmpty ? nil : $0.toIntOrNull() } }
                    // PrintHostPostUploadAction::StartPrint
                    if let value = recentInt(ElegooOptions.uploadAndPrintKey) { startPrint = value == 1 }
                    var recentOptions = elegoo
                    recentOptions.timeLapse = recentInt(ElegooOptions.timelapseKey).map { $0 != 0 } ?? elegoo.timeLapse
                    recentOptions.heatedBedLeveling = recentInt(ElegooOptions.heatedBedLevelingKey).map { $0 != 0 } ?? elegoo.heatedBedLeveling
                    recentOptions.bedType = recentInt(ElegooOptions.bedTypeKey) ?? elegoo.bedType
                    elegoo = recentOptions
                }
            case .failure(let failure):
                problem = failure.message
            }
            // Plater::send_gcode_legacy() asks the host's groups and storages before
            // the dialog opens; a storage it cannot offer stops the upload.
            guard let host = printer else { return }
            if !host.canSend { return }
            let hostGroups = await loadGroups(host)
            if Task.isCancelled { return }
            groups = hostGroups
            let stored = await loadStorage(host)
            if Task.isCancelled { return }
            switch stored {
            case .success(let success):
                storage = success
            case .failure(let failure):
                problem = failure.message
                storageFailed = true
                return
            }
            // init(): the folder of the last upload in front of the name, the group and the storage it went to.
            let recent = await loadRecent([recentPathKey, recentGroupKey, recentStorageKey])
            if Task.isCancelled { return }
            var recentPath = recent[recentPathKey] ?? ""
            if !recentPath.isEmpty && !recentPath.hasSuffix("/") { recentPath += "/" }
            // default_output_file.replace_extension(".gcode.3mf") for a printer that takes one.
            let dot = uploadName.lastIndexOf(".")
            let name = use3mf ? (dot > 0 ? uploadName.substring(0, dot) : uploadName) + ".gcode.3mf" : uploadName
            uploadPath = recentPath + name
            let suffix = uploadPath.lastIndexOf(".")
            validSuffix = suffix >= 0 ? uploadPath.substring(suffix) : ""
            if let recentGroup = recent[recentGroupKey], !recentGroup.isEmpty && !groups.isEmpty { group = recentGroup }
            if let recentStorage = recent[recentStorageKey], !recentStorage.isEmpty && storage.names.count > 1 {
                storageIndex = storage.names.firstIndex(of: recentStorage) ?? -1
            }
        }
        .dialogAlert(catalog.translate("Upload and Print"), value: readyQuestion) { proceed in
            Button(catalog.translate("OK")) {
                readyQuestion = nil
                proceed.run()
            }
            Button(catalog.translate("Cancel"), role: .cancel) { readyQuestion = nil }
        } message: { _ in
            Text(catalog.translate("Is the printer ready? Is the print sheet in place, empty and clean?"))
        }
        .background {
            Color.clear.dialogAlert("", value: suffixQuestion) { proceed in
                Button(catalog.translate("Yes")) {
                    suffixQuestion = nil
                    proceed.run()
                }
                Button(catalog.translate("No"), role: .cancel) { suffixQuestion = nil }
            } message: { _ in
                Text(catalog.translate("Upload filename doesn't end with \"%s\". Do you wish to continue?").replacingOccurrences(of: "%s", with: validSuffix))
            }
        }
    }

    /// What the sheet shows of `host` under its title.
    @ViewBuilder
    private func page(_ host: PhysicalPrinter) -> some View {
        let colors = theme.colors
        if storageFailed {
            EmptyView()
        } else if mapping {
            SlotMapping(
                printer: host,
                filaments: filaments,
                loadSlots: loadSlots,
                loadRecent: loadRecent,
                keepRecent: keepRecent,
                onBack: { mapping = false },
                onSend: { options in onSend(host, startPrint && host.canStartPrint, uploading(options)) }
            )
        } else if flashforge {
            FlashforgeSendPage(
                printer: host,
                filaments: filaments,
                loadSlots: loadFlashforgeSlots,
                onBack: { flashforge = false },
                onSend: { options in onSend(host, startPrint, uploading(PrintOptions(flashforge: options))) },
                loadRecent: loadRecent,
                keepRecent: keepRecent
            )
        } else if cloudOptions {
            Printer3dOsSendPage(
                printer: host,
                loadLists: loadPrinter3dOsLists,
                onBack: { cloudOptions = false },
                onSend: { choice in onSend(host, startPrint && host.canStartPrint, uploading(PrintOptions(printer3dOs: choice))) }
            )
        } else if !host.canSend {
            Text(CoreUIStrings.printerHostEmpty)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                .padding(16)
        } else {
            Text((host.hostType.map { catalog.translate($0.label) } ?? host.settings.values["host_type"] ?? "") + SettingsSearch.separator + host.host)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            UploadChoices(
                path: uploadPath,
                onPath: { uploadPath = $0 },
                groups: groups,
                group: group,
                onGroup: { group = $0 },
                storageNames: storage.names,
                storageIndex: storageIndex,
                onStorage: { storageIndex = $0 },
                switchToDevice: switchToDevice,
                onSwitchToDevice: { switchToDevice = $0 }
            )
            // PrintHostSendDialog offers "Upload and Print" to a host that can start a print.
            if host.canStartPrint {
                HStack(alignment: .center, spacing: 0) {
                    Text(CoreUIStrings.printerHostStart)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrcaSwitch(checked: startPrint, onCheckedChange: { startPrint = $0 })
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            let printNow = startPrint && host.canStartPrint
            // ElegooPrintHostSendDialog: a Centauri prints with its own options.
            let elegooOptions = host.hostType == .elegooLink && ElegooOptions.printerTypes.contains(printerType)
            if elegooOptions && printNow {
                ElegooPrintOptions(options: elegoo, plateBedType: plateBedType) { elegoo = $0 }
            }
            let proceed = {
                // CrealityPrintHostSendDialog: a Creality printer is told
                // which slot of its boxes feeds every filament.
                if host.hostType == .crealityPrint {
                    mapping = true
                } else if host.usesFlashforgeLocalApi {
                    // FlashforgePrintHostSendDialog, for the local API only.
                    flashforge = true
                } else if host.hostType == .printer3dOs {
                    // UploadOptionsDialog, which C3DPrinterOS::upload() opens.
                    cloudOptions = true
                } else {
                    // ElegooPrintHostSendDialog::EndModal(wxID_OK) keeps its choices.
                    if elegooOptions {
                        keepRecent([
                            ElegooOptions.uploadAndPrintKey: printNow ? "1" : "0",
                            ElegooOptions.timelapseKey: elegoo.timeLapse ? "1" : "0",
                            ElegooOptions.heatedBedLevelingKey: elegoo.heatedBedLeveling ? "1" : "0",
                            ElegooOptions.bedTypeKey: String(elegoo.bedType),
                        ])
                    }
                    let options = uploading(elegooOptions && printNow ? PrintOptions(elegoo: elegoo) : PrintOptions())
                    if host.hostType == .prusaConnect && printNow {
                        readyQuestion = Proceed { onSend(host, true, options) }
                    } else {
                        onSend(host, printNow, options)
                    }
                }
            }
            OrcaButton(CoreUIStrings.printerHostSend, onClick: {
                if uploadPath.lowercased().hasSuffix(validSuffix.lowercased()) { proceed() } else { suffixQuestion = Proceed(run: proceed) }
            })
            .orcaButtonFillsWidth()
            .padding(16)
        }
    }
}

/// PrintHostSendDialog::init(): the upload path under "Upload to Printer Host
/// with the following filename:" with its hint, the group of a Repetier server
/// ("#" is its "Default"), the storage — a choice among several, the name of
/// the only one — and "Switch to Device tab after upload.".
private struct UploadChoices: View {
    let path: String
    let onPath: (String) -> Void
    let groups: [String]
    let group: String
    let onGroup: (String) -> Void
    let storageNames: [String]
    let storageIndex: Int
    let onStorage: (Int) -> Void
    let switchToDevice: Bool
    let onSwitchToDevice: (Bool) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Upload to Printer Host with the following filename:"))
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
            OrcaTextField(path, onValueChange: onPath)
                .padding(.top, 6)
            Text(catalog.translate("Use forward slashes ( / ) as a directory separator if needed."))
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
                .padding(.top, 4)
            let defaultGroup = catalog.translate("Default")
            if !groups.isEmpty {
                Text(catalog.translate("Group"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.top, 8)
                OrcaComboBox(
                    items: groups,
                    // A read-only combo box without the group of a last upload shows none.
                    selected: group,
                    label: { $0 == repetierDefaultGroup ? defaultGroup : $0 },
                    onSelect: onGroup
                )
                .padding(.top, 4)
            }
            if storageNames.count > 1 {
                Text(catalog.translate("Upload to storage") + ":")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.top, 8)
                OrcaComboBox(
                    items: Array(storageNames.indices),
                    selected: storageIndex,
                    // A remembered storage the host no longer offers selects none.
                    label: { storageNames.getOrNull($0) ?? "" },
                    onSelect: onStorage
                )
                .padding(.top, 4)
            } else if storageNames.count == 1 {
                Text(catalog.translate("Upload to storage") + ": " + storageNames[0])
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.top, 8)
            }
            Toggle(isOn: Binding(get: { switchToDevice }, set: { onSwitchToDevice($0) })) {
                HStack(alignment: .center, spacing: 0) {
                    OrcaCheckBox(checked: switchToDevice, onCheckedChange: nil)
                    Text(catalog.translate("Switch to Device tab after upload."))
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                        .padding(.leading, 6)
                }
            }
            .toggleStyle(RowToggleStyle())
            .padding(.top, 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

/// PrintHostSendDialog's CONFIG_KEY_*: what it keeps in OrcaSlicer.conf's "recent" section.
private let recentPathKey = "printhost_path"
private let recentGroupKey = "printhost_group"
private let recentStorageKey = "printhost_storage"

/// Repetier's default model group, which the dialog calls "Default".
private let repetierDefaultGroup = "#"

/// CrealityPrintHostSendDialog::CONFIG_KEY_ENABLESELFTEST, which "recent" keeps.
private let enableSelfTestKey = "crealityprint_enable_self_test"

/// The keys ElegooPrintHostSendDialog::init() reads.
private let elegooKeys = [
    ElegooOptions.uploadAndPrintKey,
    ElegooOptions.timelapseKey,
    ElegooOptions.heatedBedLevelingKey,
    ElegooOptions.bedTypeKey,
]

/// CrealityPrintHostSendDialog::init(): the printer is asked what it is. A
/// printer of the K2 platform (supports_multi_color_print()) adds the group
/// named after its model: the switch that has it calibrate first
/// (enableSelfTest), which OrcaSlicer.conf keeps in "recent" as it changes, and
/// every filament of the plate fed from the slot the desktop dialog would
/// choose (the same type and colour in a CFS box first), which the user may
/// change. A filament fed from the spool holder prints alone, so the other rows
/// lock. When the printer does not report its boxes, the print is sent without
/// a mapping; another printer is sent to at once, as the dialog has nothing
/// more to ask. OrcaSlicer's Russian catalogue has no words for the group's
/// three labels, so they are the app's own: shown in English among the Russian
/// sheet, the calibration switch went unnoticed.
private struct SlotMapping: View {
    let printer: PhysicalPrinter
    let filaments: [SentFilament]
    let loadSlots: @MainActor (PhysicalPrinter) async -> PrinterSlotsOutcome
    let loadRecent: @MainActor ([String]) async -> LinkedHashMap<String, String>
    let keepRecent: (LinkedHashMap<String, String>) -> Void
    let onBack: () -> Void
    let onSend: (PrintOptions) -> Void
    // remember(printer): the slots and the filaments' choices, read again for another printer.
    @State private var outcome: PrinterSlotsOutcome?
    @State private var selfTest = false
    @State private var chosen: [Int] = []
    @Environment(\.displayScale) private var displayScale
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let found: PrinterSlotsOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        let slots = found?.slots ?? []
        // The row that feeds from the spool holder locks the others.
        let spoolHolderRow = chosen.firstIndex { slots.getOrNull($0)?.isSpoolHolder == true } ?? -1
        VStack(alignment: .leading, spacing: 0) {
            if let found {
                Text(CoreUIStrings.printerHostPrinter(found.modelName))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.vertical, 4)
            }
            if outcome != nil {
                HStack(alignment: .center, spacing: 0) {
                    Text(CoreUIStrings.printerHostSelfTest)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrcaSwitch(checked: selfTest, onCheckedChange: {
                        selfTest = $0
                        keepRecent([enableSelfTestKey: $0 ? "1" : "0"])
                    })
                }
                .padding(.vertical, 4)
            }
            switch outcome {
            case nil:
                ProgressView()
                    .tint(colors.accent)
                    .padding(16)
            case .failure(let answer)?:
                Text(answer.message)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
            case .success?:
                if !slots.isEmpty && !filaments.isEmpty {
                    Text(CoreUIStrings.printerHostFilamentMapping)
                        .foregroundStyle(colors.textLabel)
                        .font(theme.typography.body13)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                    ForEach(filaments.indices, id: \.self) { index in
                        let filament = filaments[index]
                        let selected = min(max(chosen.getOrNull(index) ?? 0, 0), slots.count - 1)
                        HStack(alignment: .center, spacing: 0) {
                            Swatch(color: filament.color)
                            Text("\(index + 1) (\(filament.type.ifEmpty("?")))")
                                .foregroundStyle(colors.text)
                                .font(theme.typography.body13)
                                .frame(width: 88, alignment: .leading)
                                .padding(.leading, 8)
                            Text("→")
                                .foregroundStyle(colors.textSide)
                                .font(theme.typography.body13)
                                .padding(.trailing, 8)
                            OrcaComboBox(
                                items: Array(slots.indices),
                                selected: selected,
                                label: { slots[$0].label },
                                onSelect: { pick in chosen = chosen.enumerated().map { at, value in at == index ? pick : value } },
                                enabled: spoolHolderRow < 0 || spoolHolderRow == index,
                                leading: {
                                    Swatch(color: slots[selected].color)
                                    Spacer().frame(width: 8)
                                },
                                itemLeading: { swatchImage(slots[$0].color, theme, displayScale) }
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            HStack(alignment: .center, spacing: 8) {
                OrcaButton(catalog.translate("Cancel"), onClick: onBack, style: .regular)
                    .orcaButtonFillsWidth()
                OrcaButton(CoreUIStrings.printerHostSend, onClick: {
                    let picked = if spoolHolderRow >= 0 {
                        // The spool holder prints the one filament alone.
                        [slots[chosen[spoolHolderRow]]]
                    } else {
                        chosen.compactMap { slots.getOrNull($0) }
                    }
                    onSend(PrintOptions(selfTest: selfTest, slots: picked))
                }, enabled: outcome != nil)
                .orcaButtonFillsWidth()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        .task(id: printer) {
            outcome = nil
            chosen = []
            let answer = await loadSlots(printer)
            if Task.isCancelled { return }
            if case .success(let success) = answer, !success.multiColor {
                onSend(PrintOptions())
                return
            }
            let recent = await loadRecent([enableSelfTestKey])
            if Task.isCancelled { return }
            if let value = recent[enableSelfTestKey].flatMap({ $0.toIntOrNull() }) { selfTest = value != 0 }
            outcome = answer
            if case .success(let success) = answer {
                chosen = filaments.enumerated().map { index, filament in defaultSlotFor(index: index, color: filament.color, type: filament.type, slots: success.slots) }
            }
        }
    }
}

/// ElegooPrintHostSendDialog's options under "Upload and Print": time-lapse,
/// heated bed leveling, the side of the build plate, and the warning when that
/// side is not the plate type the file was sliced for.
private struct ElegooPrintOptions: View {
    let options: ElegooOptions
    let plateBedType: Int
    let onChange: (ElegooOptions) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let switches = [
            (catalog.translate("Time-lapse"), options.timeLapse),
            (catalog.translate("Heated Bed Leveling"), options.heatedBedLeveling),
        ]
        let plates = [
            (ElegooOptions.bedTypePte, catalog.translate("Textured Build Plate (Side A)")),
            (ElegooOptions.bedTypePc, catalog.translate("Smooth Build Plate (Side B)")),
        ]
        VStack(alignment: .leading, spacing: 0) {
            ForEach(switches.indices, id: \.self) { index in
                HStack(alignment: .center, spacing: 0) {
                    Text(switches[index].0)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrcaSwitch(checked: switches[index].1, onCheckedChange: { value in
                        var changed = options
                        if index == 0 { changed.timeLapse = value } else { changed.heatedBedLeveling = value }
                        onChange(changed)
                    })
                }
                .padding(.vertical, 2)
            }
            ForEach(plates.indices, id: \.self) { index in
                let bedType = plates[index].0
                HStack(alignment: .center, spacing: 0) {
                    OrcaRadioButton(selected: options.bedType == bedType, onClick: {
                        var changed = options
                        changed.bedType = bedType
                        onChange(changed)
                    })
                    Text(plates[index].1)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .padding(.leading, 4)
                }
                .padding(.vertical, 2)
            }
            if options.bedType != plateBedType {
                Text(catalog.translate("The selected bed type does not match the file. Please confirm before starting the print."))
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(.vertical, 4)
            }
        }
        .padding(.leading, 32)
        .padding(.trailing, 16)
    }
}

/// A colour square, as the desktop dialog draws a filament or a slot.
private struct Swatch: View {
    let color: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(swatchColor(color) ?? theme.colors.border)
            .frame(width: 16, height: 16)
            .overlay(Rectangle().strokeBorder(theme.colors.border, lineWidth: 1))
    }
}

/// The colour of "#RRGGBB": its first six digits after the "#", opaque
/// (Color(0xFF000000L or it)); nil for one that is no number.
private func swatchColor(_ color: String) -> Color? {
    // removePrefix("#")
    let hex = color.utf16.first == 0x23 ? color.substring(1) : color
    guard let value = Int64(hex.take(6), radix: 16) else { return nil }
    let argb = UInt32(truncatingIfNeeded: 0xFF00_0000 | value)
    return Color(
        .sRGB,
        red: Double((argb >> 16) & 0xFF) / 255,
        green: Double((argb >> 8) & 0xFF) / 255,
        blue: Double(argb & 0xFF) / 255,
        opacity: Double(argb >> 24) / 255
    )
}

/// Swatch as the picture iOS's menu draws beside an item, at `scale` pixels per point.
@MainActor
private func swatchImage(_ color: String, _ theme: OrcaTheme, _ scale: CGFloat) -> Image {
    let renderer = ImageRenderer(content: Swatch(color: color).environment(\.orcaTheme, theme))
    renderer.scale = scale
    guard let picture = renderer.cgImage else { return Image(systemName: "square.fill") }
    return Image(decorative: picture, scale: scale).renderingMode(.original)
}

private struct Field: View {
    let label: String
    let value: String
    var enabled = true
    let onValueChange: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaTextField(value, onValueChange: onValueChange, enabled: enabled)
                .submitLabel(.next)
                .frame(width: 200)
        }
        .padding(.vertical, 6)
    }
}

private let nameCheckDelayMillis = 150

/// PhysicalPrinterDialog and OAuthDialog: wxSize(45 * em_unit(), -1).
private let dialog45Em: CGFloat = 460

/// rememberCoroutineScope(), kept in a view's @State: the work the view
/// starts, cancelled once the view goes and its state with it, as a
/// composable's scope is once it leaves the composition. A view that only
/// disappears under another presentation keeps it, where SwiftUI's task
/// would end.
private final class LaunchedTasks: @unchecked Sendable {
    // Touched on the main actor alone, and by deinit once nothing else holds it.
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var next = 0

    @MainActor
    func launch(_ work: @escaping @MainActor () async -> Void) {
        let id = next
        next += 1
        tasks[id] = Task { @MainActor [weak self] in
            await work()
            self?.ended(id)
        }
    }

    @MainActor
    private func ended(_ id: Int) {
        tasks[id] = nil
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }
}
