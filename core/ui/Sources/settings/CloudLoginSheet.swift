// Port of :core:ui settings/CloudLoginSheet.kt of the Android version.

import CoreDesignSystem
import Foundation
import SwiftUI
#if os(iOS)
import WebKit
#endif

/// PrinterCloudAuthDialog ("Login"): the cloud host's login page in a browser
/// of its own. The page hands the token back over window.wx with the command
/// login_token, and any message it sends closes the dialog; `onClose` gets the
/// token, or an empty one when the page gave none or the sheet was closed —
/// the dialog's GetApiKey() then, which the desktop writes into the key field
/// either way. A phone shows it as a sheet, a larger window as the dialog,
/// FromDIP(650) wide.
///
/// Shown while `url` is set: on a phone a bottom sheet at the whole screen,
/// the page filling it under the title (the Android sheet holds it at 560
/// points); on a larger window a dialog 650 points wide in its middle, the
/// page 560 points high under the title. A swipe down, or a tap beside the
/// dialog, closes it without a token. The page is WKWebView's, which gets its
/// window.wx as the desktop's wxWebView gives it (AddScriptMessageHandler):
/// the page's window.wx.postMessage() reaches the app's handler of that name.
struct CloudLoginSheet: ViewModifier {
    let url: String?
    let onClose: (_ token: String) -> Void

    init(url: String?, onClose: @escaping (_ token: String) -> Void) {
        self.url = url
        self.onClose = onClose
    }

    func body(content: Content) -> some View {
        content.orcaSheet(value: url, onDismissRequest: { onClose("") }, dialogWidth: loginWidth, skipPartiallyExpanded: true) { url in
            CloudLoginContent(url: url, onClose: onClose)
        }
    }
}

extension View {
    /// CloudLoginSheet while `url` is set.
    func cloudLoginSheet(url: String?, onClose: @escaping (_ token: String) -> Void) -> some View {
        modifier(CloudLoginSheet(url: url, onClose: onClose))
    }
}

private struct CloudLoginContent: View {
    let url: String
    let onClose: (_ token: String) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Login"))
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.head16)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            #if os(iOS)
            LoginPage(url: url) { message in onClose(loginToken(message)) }
                // height(LOGIN_HEIGHT) in the dialog, which is as tall as its content; the rest of a phone's sheet.
                .frame(maxWidth: .infinity, idealHeight: loginHeight, maxHeight: .infinity)
            #endif
        }
    }
}

#if os(iOS)
/// The page in WKWebView, JavaScript and the page's storage on as they are by
/// default, links opening in it (Android's WebViewClient), and window.wx.
private struct LoginPage: UIViewRepresentable {
    let url: String
    let onMessage: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onMessage: onMessage)
    }

    func makeUIView(context: Context) -> WKWebView {
        let contents = WKUserContentController()
        contents.addUserScript(WKUserScript(source: wxBridge, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        contents.add(context.coordinator, name: wxHandler)
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contents
        let view = WKWebView(frame: .zero, configuration: configuration)
        if let page = URL(string: url) { view.load(URLRequest(url: page)) }
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        // rememberUpdatedState(onClose): a message reaches the latest one.
        context.coordinator.onMessage = onMessage
    }

    /// WebView::destroy: the page stops, and the handler, which the controller holds, goes.
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.configuration.userContentController.removeScriptMessageHandler(forName: wxHandler)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        var onMessage: (String) -> Void

        init(onMessage: @escaping (String) -> Void) {
            self.onMessage = onMessage
        }

        /// OnScriptMessage(): the page's message, as the text Android's interface takes; anything else is no text.
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            onMessage(message.body as? String ?? "")
        }
    }
}

/// The handler window.wx posts to.
private let wxHandler = "wx"

/// window.wx as wxWebView's AddScriptMessageHandler("wx") makes it: postMessage() hands the message to the app.
private let wxBridge = "window.\(wxHandler) = { postMessage: function (message) { window.webkit.messageHandlers.\(wxHandler).postMessage(message); } };"
#endif

/// The token of a message whose command is login_token; empty for any other
/// message, or one that is no JSON object.
private func loginToken(_ message: String) -> String {
    guard let root = (try? JSONSerialization.jsonObject(with: Data(message.utf8))) as? [String: Any] else { return "" }
    guard optString(root, "command") == "login_token" else { return "" }
    // getJSONObject("data"), which throws for a value that is no object.
    guard let data = root["data"] as? [String: Any] else { return "" }
    return optString(data, "token")
}

/// JSONObject.optString(): the value as a text, "" without one.
private func optString(_ object: [String: Any], _ name: String) -> String {
    switch object[name] {
    case let text as String:
        return text
    case let number as NSNumber:
        return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue
    case is NSNull:
        return "null"
    case let value?:
        // An object or an array, as its JSON.
        return (try? JSONSerialization.data(withJSONObject: value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    case nil:
        return ""
    }
}

/// PrinterCloudAuthDialog: FromDIP(wxSize(650, 840)); the height near it on a phone's sheet.
private let loginWidth: CGFloat = 650
private let loginHeight: CGFloat = 560
