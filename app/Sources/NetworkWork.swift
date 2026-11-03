// Port of :app NetworkWorkService.kt of the Android version.
//
// iOS: an app has no foreground service. What NetworkWorkService keeps
// going, NetworkWork keeps as iOS lets an app:
// - every piece of work holds a background task of UIApplication
//   (beginBackgroundTask), so the app runs on for about 30 seconds once its
//   screen is left — a login that waits for Safari to come back, a queue of
//   uploads to a printer on the local network. Then iOS suspends the app, and
//   the work goes on when the app is back;
// - an upload that is one plain request (the file or a form around it,
//   without a digest login or a CA file) goes through the background URLSession
//   (BackgroundUploads, AppNetwork.swift), which the system carries on while
//   the app is suspended and which wakes the app when it ends.
// The upload's notification with its progress and its Cancel button
// (PrintHostUploadNotification) is, on iOS 26, the system's continued
// processing task (UploadBackgroundTask, ContinuedWork.swift), which also lets
// the uploads run on in the background; before iOS 26 the queue's dialog
// shows both in the app alone.

import UIKit

/// Network work the user started that runs on while the app's screen is left:
/// a cloud login that waits while the browser is in front, an upload to a
/// printer. Android 15 and later cut an app off the network as soon as it is
/// in the background (the APP_BACKGROUND firewall chain); the desktop app,
/// whose login dialogs wait behind the browser and whose uploads run in a queue
/// behind its window, never has to mind that. While some such work runs,
/// [NetworkWorkService] keeps the app in the foreground state the network is
/// allowed in.
final class NetworkWork: Sendable {
    /// [block], with the network kept for it; [title] is what the notification says meanwhile
    /// (iOS: the name of the background task).
    func keep<T: Sendable>(_ title: String, _ block: @Sendable () async -> T) async -> T {
        let hold = await BackgroundHold(title)
        let result = await block()
        await hold.end()
        return result
    }
}

/// A background task of UIApplication, ended once: by the work, or by iOS when the time is up.
@MainActor
private final class BackgroundHold {
    private var task: UIBackgroundTaskIdentifier = .invalid

    init(_ title: String) {
        task = UIApplication.shared.beginBackgroundTask(withName: title) { [weak self] in
            // The time is up: the app is suspended with the work, which goes on when it is back.
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
