// Port of :app Telemetry.kt of the Android version.

import CoreConcurrency
@preconcurrency import FirebaseAnalytics
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseCrashlytics
import Foundation

/// Firebase Analytics and Crashlytics of a build that has the Firebase project's
/// configuration (app/GoogleService-Info.plist). The Info.plist keeps both off;
/// they collect while Stealth mode is off, as Stealth mode stops every online
/// request of the app, and Firebase keeps the choice across starts. A build
/// without the configuration has no Firebase app, and nothing is collected.
///
/// iOS: the engine runs in the app's own process, so its native crashes are
/// Crashlytics' too, without the Android version's startInSlicerProcess().
@MainActor
final class Telemetry {
    /// Whether the build has a Firebase app: Analytics and Crashlytics are reached only then.
    private let configured: Bool

    private init(configured: Bool) {
        self.configured = configured
    }

    /// Collection follows `allowed`: on while true, off while false, unchanged while nil (not read yet).
    func follow(_ allowed: AsyncStream<Bool?>, _ scope: AppScope) {
        if !configured { return }
        scope.launch { @MainActor in
            var last: Bool?
            for await on in allowed {
                guard let on, on != last else { continue }
                last = on
                Analytics.setAnalyticsCollectionEnabled(on)
                Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(on)
            }
        }
    }

    /// A page of the main window shown, by a name that stays the same in every language.
    func screen(_ name: String) {
        if !configured { return }
        Analytics.logEvent(AnalyticsEventScreenView, parameters: [AnalyticsParameterScreenName: name, AnalyticsParameterScreenClass: name])
    }

    /// The telemetry of the app.
    static func start() -> Telemetry {
        Telemetry(configured: firebaseApp != nil)
    }

    /// The Firebase app, configured once for the process; none without the configuration file,
    /// which FirebaseApp.configure() raises without.
    private static let firebaseApp: FirebaseApp? = {
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else { return nil }
        FirebaseApp.configure()
        return FirebaseApp.app()
    }()
}
