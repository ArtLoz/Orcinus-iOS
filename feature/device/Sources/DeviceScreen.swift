// Port of :feature:device DeviceScreen.kt of the Android version.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import CoreUI
import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

/// iOS: WebView.setWebContentsDebuggingEnabled() lets every web view of the
/// app be inspected at once; WebKit lets each one be inspected on its own
/// (isInspectable), so the route hands Developer mode down to the page's web
/// view in the environment.
struct DeviceRoute: View {
    let viewModel: DeviceViewModel

    var body: some View {
        let viewModel = self.viewModel
        DeviceScreen(
            state: viewModel.state,
            page: DevicePageActions(
                serialNumber: { await viewModel.serialNumber() },
                upload: { path, onProgress in await viewModel.upload(path, onProgress) }
            )
        )
        // wxWebView::EnableAccessToDevTools(): Android lets every WebView of the app be inspected at once.
        .environment(\.webContentsDebuggingEnabled, viewModel.developerMode)
        // LaunchedEffect(viewModel)
        .task(id: ObjectIdentifier(viewModel)) { viewModel.reload() }
    }
}

/// What a printer's page may ask of the app (ElegooPrinterWebViewHandler).
@MainActor
internal final class DevicePageActions {
    let serialNumber: @MainActor () async -> String
    let upload: @MainActor (_ path: String, _ onProgress: @escaping @Sendable (Float) -> Void) async -> PrintHostUploadOutcome

    init(
        serialNumber: @escaping @MainActor () async -> String,
        upload: @escaping @MainActor (_ path: String, _ onProgress: @escaping @Sendable (Float) -> Void) async -> PrintHostUploadOutcome
    ) {
        self.serialNumber = serialNumber
        self.upload = upload
    }

    static let none = DevicePageActions(serialNumber: { "" }, upload: { _, _ in .failure(PrintHostUploadOutcome.Failure(message: "")) })
}

/// MainFrame's Device tab: for a BambuLab printer BambuLab's own monitor, which
/// needs BambuLab's network plugin the app does not have, and for every other
/// printer PrinterWebView, the page of its host — or OrcaSlicer's page that
/// asks for a connection while the printer preset has none.
struct DeviceScreen: View {
    let state: DeviceUiState
    var page: DevicePageActions = .none
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let connection = state.connection
        ZStack(alignment: .topLeading) {
            if let problem = state.problem {
                Notice(text: problem)
            } else if let connection {
                if connection.bambuDeviceTab {
                    Notice(text: DeviceStrings.deviceBambuMonitor)
                } else {
                    // A page of the printer's own, or Elegoo's page that talks to the printer.
                    LocalNetworkAccess(
                        needed: connection.webUi.indexOf("http", 0, ignoreCase: true) == 0 ||
                            !(connection.settings.values["print_host"] ?? "").isBlank
                    ) { denied in
                        VStack(spacing: 0) {
                            if denied { Notice(text: CoreUIStrings.printerHostLocalNetwork) }
                            // create_printer_webview_handler(): ElegooLink's page gets its handler.
                            let elegoo = connection.settings.values["host_type"] == PrintHostType.elegooLink.key
                            PrinterWebView(url: connection.webUi, apiKey: connection.apiKey, elegoo: elegoo ? page : nil)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else {
                ProgressView()
                    .controlSize(.large)
                    .tint(colors.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(colors.window)
    }
}

private struct Notice: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.body14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
    }
}

/// Android 17 asks the user before an app reaches a device of the local
/// network, which a printer's page is; the page loads once the user answered.
///
/// iOS asks the user itself, the first time the page reaches a device of the
/// local network (with the words of NSLocalNetworkUsageDescription), and gives
/// an app no way to ask before that or to read the answer, as :core:ui's
/// rememberLocalNetworkAccess() tells: the page loads at once, with `denied`
/// false, and a refusal shows only as a page that does not load.
private struct LocalNetworkAccess<Content: View>: View {
    let needed: Bool
    @ViewBuilder let content: (_ denied: Bool) -> Content

    var body: some View {
        content(false)
    }
}

/// PrinterWebView: the page in a browser of its own, with scripts and the
/// page's storage, as the printers' pages (Fluidd, Mainsail and the makers'
/// own) need. Its requests carry the host's API key (SendAPIKey()), a page
/// opening a window of its own opens in the browser (OnNewWindow()), and Back
/// goes back through the pages it went to.
///
/// iOS: the page is WKWebView's. Back is its swipe from the edge, which goes
/// back through the pages, and forward again, as Safari's does. The dialogs
/// of the page's alert(), confirm() and prompt(), which Android's WebView
/// shows itself once the app has a WebChromeClient, are iOS's alerts here, as
/// WebKit leaves them to the app. The system's picker is UIKit's, shown by the
/// web view's coordinator: SwiftUI shows no file importer of a view that lies
/// under another one's, as every tab lies under the workspace's.
private struct PrinterWebView: View {
    let url: String
    let apiKey: String
    let elegoo: DevicePageActions?
    // rememberCoroutineScope()
    @State private var scope = PageScope()
    @State private var dialog: PageDialog?
    @State private var dialogTitle = ""
    @State private var promptText = ""
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        // add_page_strings(): the texts of the page asking for a connection, in the app's language.
        let stringsScript = pageStringsScript([
            "printer_connection": catalog.translate("Printer Connection"),
            "printer_connection_setup": catalog.translate("Please set up your printer connection to view the device."),
        ])
        PrinterWebViewHost(
            url: url,
            apiKey: apiKey,
            stringsScript: stringsScript,
            elegoo: elegoo,
            scope: scope.scope,
            showDialog: { shown in
                dialogTitle = shown.title
                promptText = shown.defaultText
                dialog = shown
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dialogAlert(dialogTitle, value: dialog) { dialog in
            if dialog.prompts {
                TextField(text: $promptText) {}
            }
            if dialog.kind != .alert {
                Button(catalog.translate("Cancel"), role: .cancel) { answer(dialog, false) }
            }
            Button(catalog.translate("OK")) { answer(dialog, true) }
        } message: { dialog in
            Text(dialog.message)
        }
    }

    private func answer(_ shown: PageDialog, _ confirmed: Bool) {
        shown.answer(confirmed, promptText)
        dialog = nil
    }
}

/// AndroidView's WebView, made once and loaded again when the page or its key
/// changes (load_url()), with the settings PrinterWebView gives it:
/// - JavaScript and the page's storage (DOM storage is WebKit's own, kept in
///   the app's website data);
/// - allowFileAccess, as OrcaSlicer's page asking for a connection is a file of
///   its resources: a file is loaded with leave to read the app's bundle,
///   where those resources lie;
/// - multiple windows: a window the page opens goes to the browser;
/// - the page's videos play in the page, as Android's WebView plays them.
private struct PrinterWebViewHost: UIViewRepresentable {
    let url: String
    let apiKey: String
    let stringsScript: String
    let elegoo: DevicePageActions?
    let scope: AppScope
    let showDialog: @MainActor (PageDialog) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        // globalapi.js and Elegoo's page post to window.wx, which
        // PrinterWebView's script message handler takes and hands to the
        // page's handler, when the host has one.
        configuration.userContentController.add(context.coordinator.messages, name: wxHandler)
        let view = WKWebView(frame: .zero, configuration: configuration)
        // BackHandler(enabled = canGoBack) { webView?.goBack() }: WebKit's own swipe, while there is a page to go back to.
        view.allowsBackForwardNavigationGestures = true
        view.uiDelegate = context.coordinator
        context.coordinator.webView = view
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        let coordinator = context.coordinator
        let openURL = context.environment.openURL
        coordinator.openURL = openURL
        coordinator.showDialog = showDialog
        coordinator.scope = scope
        view.isInspectable = context.environment.webContentsDebuggingEnabled
        coordinator.messages.bridge = elegoo.map { actions in
            ElegooPageBridge(
                webView: { [weak coordinator] in coordinator?.webView },
                scope: scope,
                openUrl: { link in openInBrowser(openURL, link) },
                pickFile: { [weak coordinator] onPicked in coordinator?.pickFile(onPicked) },
                serialNumber: actions.serialNumber,
                upload: actions.upload
            )
        }
        // load_url(): the page again, with the key its requests carry.
        let load = PageLoad(url: url, apiKey: apiKey, stringsScript: stringsScript)
        if coordinator.loaded != load {
            coordinator.loaded = load
            let contents = view.configuration.userContentController
            // A script cannot be taken back alone, as SendAPIKey() finds: every one
            // goes, and window.wx comes back with the key of the new page.
            contents.removeAllUserScripts()
            contents.addUserScript(WKUserScript(source: wxBridge, injectionTime: .atDocumentStart, forMainFrameOnly: false))
            if !apiKey.isEmpty {
                contents.addUserScript(WKUserScript(source: apiKeyScript(apiKey), injectionTime: .atDocumentStart, forMainFrameOnly: false))
            }
            contents.addUserScript(WKUserScript(source: stringsScript, injectionTime: .atDocumentStart, forMainFrameOnly: false))
            loadUrl(view, url)
        }
    }

    /// onRelease = WebView::destroy: the page stops, the handler the controller
    /// holds goes, a dialog the page waits on is cancelled, and the picker closes.
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.closePicker()
        view.stopLoading()
        view.configuration.userContentController.removeScriptMessageHandler(forName: wxHandler)
        view.configuration.userContentController.removeAllUserScripts()
        coordinator.cancelDialog()
    }

    /// The WebViewClient and WebChromeClient of the page. iOS: WebKit's
    /// navigation delegate is left to its defaults, as Kotlin's client is: the
    /// page's links and redirects load in the web view, and a page that does
    /// not load stays empty, where Android's WebView shows its own error page.
    @MainActor
    final class Coordinator: NSObject, WKUIDelegate, UIDocumentPickerDelegate {
        let messages = PageMessages()
        weak var webView: WKWebView?
        /// rememberCoroutineScope()
        var scope: AppScope?
        // handle_open_file_dialog_request(): the system's picker, whose document is copied for the upload.
        private var picked: (@MainActor @Sendable (String?) -> Void)?
        private weak var picker: UIDocumentPickerViewController?
        /// The page and key load_url() loaded last (DisposableEffect's keys).
        var loaded: PageLoad?
        var openURL: OpenURLAction?
        var showDialog: (@MainActor (PageDialog) -> Void)?
        private var dialog: PageDialog?

        /// picker.launch(arrayOf("*/*")): the picker of a document of any type,
        /// over whatever the window shows; one that is open already answers
        /// the callback that asked last.
        func pickFile(_ onPicked: @escaping @MainActor @Sendable (String?) -> Void) {
            picked = onPicked
            if picker != nil { return }
            var presenter = webView?.window?.rootViewController
            while let presented = presenter?.presentedViewController { presenter = presented }
            guard let presenter else {
                // No window to show the picker in: no document, as a picker closed without one.
                answerPick(nil)
                return
            }
            let shown = UIDocumentPickerViewController(forOpeningContentTypes: [.item])
            shown.delegate = self
            picker = shown
            presenter.present(shown, animated: true)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            picker = nil
            answerPick(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            picker = nil
            answerPick(nil)
        }

        /// The picker's document, copied for the callback that opened the picker, or null without one.
        private func answerPick(_ document: URL?) {
            let answer = picked
            picked = nil
            scope?.launch { @MainActor in
                guard let answer else { return }
                let path: String? = if let document { await copyForUpload(document) } else { nil }
                // Kotlin's withContext() stops at a cancelled scope before the answer.
                if Task.isCancelled { return }
                answer(path)
            }
        }

        /// The picker goes with the page that asked for it.
        func closePicker() {
            picked = nil
            picker?.dismiss(animated: false)
            picker = nil
        }

        /// onCreateWindow(): the window's page opens in the browser, and no window opens.
        /// iOS: WebKit names the page of the window, where Android's WebView
        /// leaves the app the link under the finger (hitTestResult.extra).
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            let link = navigationAction.request.url?.absoluteString ?? ""
            if !link.isEmpty, let openURL {
                // No browser: the link is not opened, as wxLaunchDefaultBrowser fails.
                openInBrowser(openURL, link)
            }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
            await withCheckedContinuation { answered in
                show(PageDialog(kind: .alert, frame: frame, message: message) { _, _ in answered.resume() })
            }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
            await withCheckedContinuation { answered in
                show(PageDialog(kind: .confirm, frame: frame, message: message) { confirmed, _ in answered.resume(returning: confirmed) })
            }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo
        ) async -> String? {
            await withCheckedContinuation { answered in
                show(PageDialog(kind: .prompt(defaultText ?? ""), frame: frame, message: prompt) { confirmed, text in
                    answered.resume(returning: confirmed ? text : nil)
                })
            }
        }

        /// onPermissionRequest(): WebChromeClient's default denies the page the camera and the microphone.
        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
        ) {
            decisionHandler(.deny)
        }

        /// The page waits on the dialog until it is answered; one the screen cannot show is cancelled.
        private func show(_ shown: PageDialog) {
            cancelDialog()
            guard let showDialog else {
                shown.answer(false, nil)
                return
            }
            dialog = shown
            showDialog(shown)
        }

        /// WebKit waits for every dialog's answer: one still open when the page goes is cancelled.
        func cancelDialog() {
            dialog?.answer(false, nil)
            dialog = nil
        }
    }
}

/// The keys of load_url()'s DisposableEffect.
private struct PageLoad: Equatable {
    let url: String
    let apiKey: String
    let stringsScript: String
}

/// WebView.loadUrl(): a page of the network, or a file, which WebKit reads
/// only within the directory it is given: the app's bundle, which holds
/// OrcaSlicer's resources (the page asking for a connection reads its scripts
/// from beside it), or else the file's own directory.
@MainActor
private func loadUrl(_ view: WKWebView, _ url: String) {
    guard let page = URL(string: url) else { return }
    if page.isFileURL {
        let bundle = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let file = page.resolvingSymlinksInPath()
        let readable = file.path.hasPrefix(bundle.path + "/") ? bundle : page.deletingLastPathComponent()
        view.loadFileURL(page, allowingReadAccessTo: readable)
    } else {
        view.load(URLRequest(url: page))
    }
}

/// PrinterWebView's script message handler "wx": the pages' messages go to the
/// handler of the printer's host (PrinterWebViewHandler), and nowhere without one.
///
/// iOS: WebKit calls the handler on the main thread, where the bridge is set,
/// so Kotlin's @Volatile is not needed. A message that is no text is no JSON
/// object, which the bridge leaves alone.
@MainActor
private final class PageMessages: NSObject, WKScriptMessageHandler {
    var bridge: ElegooPageBridge?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        postMessage(message.body as? String ?? "")
    }

    /// @JavascriptInterface postMessage()
    func postMessage(_ message: String) {
        bridge?.postMessage(message)
    }
}

/// A dialog of the page's script: alert(), confirm() or prompt(), which the
/// page waits on until it is answered, once.
@MainActor
private final class PageDialog: Equatable {
    enum Kind: Equatable {
        case alert
        case confirm
        case prompt(_ defaultText: String)
    }

    let kind: Kind
    /// The JsDialogHelper's title names the page by its scheme and host.
    let title: String
    let message: String
    private var reply: (@MainActor (_ confirmed: Bool, _ text: String?) -> Void)?

    init(kind: Kind, frame: WKFrameInfo, message: String, reply: @escaping @MainActor (_ confirmed: Bool, _ text: String?) -> Void) {
        self.kind = kind
        let origin = frame.securityOrigin
        title = origin.protocol + "://" + origin.host
        self.message = message
        self.reply = reply
    }

    var prompts: Bool {
        if case .prompt = kind { true } else { false }
    }

    var defaultText: String {
        if case .prompt(let text) = kind { text } else { "" }
    }

    func answer(_ confirmed: Bool, _ text: String?) {
        let reply = self.reply
        self.reply = nil
        reply?(confirmed, text)
    }

    nonisolated static func == (first: PageDialog, second: PageDialog) -> Bool {
        first === second
    }
}

/// rememberCoroutineScope(): the page's work, cancelled when the page leaves the screen.
@MainActor
private final class PageScope {
    let scope = AppScope()

    deinit {
        scope.cancelAll()
    }
}

extension EnvironmentValues {
    /// WebView.setWebContentsDebuggingEnabled(): the page's web view may be
    /// inspected (Safari's Web Inspector).
    @Entry fileprivate var webContentsDebuggingEnabled = false
}

/// A copy of the picked document in the app's cache, under its own name, for the upload.
///
/// iOS: the document the picker gives is read while its access lasts, and
/// coordinated, as a document of another app or of iCloud is read.
private func copyForUpload(_ document: URL) async -> String? {
    await Task.detached {
        let name = document.lastPathComponent.isEmpty ? "upload.gcode" : document.lastPathComponent
        guard let caches = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        let directory = caches.appending(path: "page-uploads", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: name.substringAfterLast("/"), directoryHint: .notDirectory)
        let started = document.startAccessingSecurityScopedResource()
        defer { if started { document.stopAccessingSecurityScopedResource() } }
        var copied = false
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: document, options: [], error: nil) { readable in
            // file.outputStream(): a copy of the same name is written over.
            try? FileManager.default.removeItem(at: file)
            copied = (try? FileManager.default.copyItem(at: readable, to: file)) != nil
        }
        return copied ? file.path : nil
    }.value
}

/// The handler window.wx posts to.
private let wxHandler = "wx"

/// window.wx as addJavascriptInterface(messages, "wx") gives it to every page:
/// postMessage() hands the message to the app's handler.
private let wxBridge = "window.\(wxHandler) = { postMessage: function (message) { window.webkit.messageHandlers.\(wxHandler).postMessage(message); } };"

/// WebViewHostDialog::localized_strings_script(): the page's texts as window.ORCA_UI_STRINGS, which i18n.js reads.
private func pageStringsScript(_ strings: [String: String]) -> String {
    let json = (try? JSONSerialization.data(withJSONObject: strings, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    return "window.ORCA_UI_STRINGS = " + json + ";"
}

/// PrinterWebView::SendAPIKey(): every fetch() of the page carries X-API-Key.
private func apiKeyScript(_ apiKey: String) -> String {
    let key = apiKey.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
    return """
        // Check if window.fetch exists before overriding
        if (window.fetch) {
            const originalFetch = window.fetch;
            window.fetch = function(input, init = {}) {
                init.headers = init.headers || {};
                init.headers['X-API-Key'] = '\(key)';
                return originalFetch(input, init);
            };
        }
        """
}
