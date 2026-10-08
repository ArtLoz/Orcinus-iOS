// Port of :core:ui network/LocalNetworkAccess.kt of the Android version.

import CoreDesignSystem
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Android 17 asks the user before an app reaches a device of the local
/// network, which a printer on Wi-Fi is. The function this returns asks when
/// the app has not been allowed yet and runs `then` with whether the user
/// refused once they answered; when the app may, it runs `then` at once.
///
/// iOS asks the user itself, the first time the app reaches a device of the
/// local network (with the words of NSLocalNetworkUsageDescription), and gives
/// an app no way to ask before that or to read the answer. The function this
/// returns runs `then` at once, with `denied` false: the sheet opens, and its
/// first Test, Browse or upload brings iOS's question. A refusal shows only in
/// the connections that fail after it; once the caller learns of one, the
/// notice it hands the sheet leads to the switch (LocalNetworkNotice).
@MainActor
public func rememberLocalNetworkAccess(then: @escaping (_ denied: Bool) -> Void) -> () -> Void {
    { then(false) }
}

/// iOS: the notice that the printers of the local network cannot be reached
/// (`text`, printer_host_local_network), in the error colour the sheets show it
/// in, and under it the link to the app's page of the Settings app
/// (UIApplication.openSettingsURLString), where its Local Network switch is.
/// iOS asks only once: a refusal is undone there, where Android asks again.
public struct LocalNetworkNotice: View {
    private let text: String
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .foregroundStyle(theme.colors.error)
                .font(theme.typography.body13)
            #if canImport(UIKit)
            OrcaLink(catalog.translate("Settings")) {
                if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            }
            #endif
        }
    }
}
