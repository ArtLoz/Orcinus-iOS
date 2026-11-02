// Port of :core:ui ShareDocument.kt of the Android version.

import CoreModel
#if canImport(UIKit)
import UIKit
#endif

#if canImport(UIKit)
/// Android's share sheet for `document`, a file of type `mimeType` the app
/// offers to other apps (FileShare): the app the user picks may read it.
///
/// iOS's share sheet, UIActivityViewController, over the window in front: the
/// document is the URL of the copy the app made to share, in
/// Caches/orca-app/shared, and iOS tells its type by the file's extension,
/// where Android's intent takes `mimeType`. The app's views call it after the
/// copy is made, as the Android version does, so it is presented from code
/// rather than with SwiftUI's ShareLink, which needs the file before the tap.
@MainActor
public func shareDocument(_ document: ExternalDocumentReference, mimeType: String) {
    guard let url = URL(string: document.value) else { return }
    presentShareSheet([url])
}

/// Android's share sheet for `text`, such as a link, to send through the app the user picks.
@MainActor
public func shareText(_ text: String) {
    presentShareSheet([text])
}

/// iOS's share sheet of `items` over the window in front.
@MainActor
private func presentShareSheet(_ items: [Any]) {
    let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
    guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
          var presenter = window.rootViewController else { return }
    while let presented = presenter.presentedViewController { presenter = presented }
    let send = UIActivityViewController(activityItems: items, applicationActivities: nil)
    // An iPad shows the sheet as a popover, which needs a place to point at.
    send.popoverPresentationController?.sourceView = presenter.view
    send.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
    send.popoverPresentationController?.permittedArrowDirections = []
    presenter.present(send, animated: true)
}
#endif
