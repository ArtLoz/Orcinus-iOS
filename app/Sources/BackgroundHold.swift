import UIKit

/// A background task of UIApplication (beginBackgroundTask): the app runs on for
/// about 30 seconds once its screen is left. It is held until the work ends, or
/// iOS says that the time is up.
///
/// While the system runs a continued processing task of the app (ContinuedWork),
/// that task keeps it running, and every hold is given up: iOS then tells no hold
/// that its time is up, and closes the app 30 seconds after it was left for the
/// one still held. A hold whose work goes on is taken again with the end of it.
@MainActor
final class BackgroundHold {
    /// The system runs a continued processing task of the app.
    static var continued = false {
        didSet {
            guard continued != oldValue else { return }
            for hold in holds.values {
                if continued { hold.release() } else { hold.take() }
            }
        }
    }

    /// The holds whose work goes on.
    private static var holds: [ObjectIdentifier: BackgroundHold] = [:]

    private let title: String
    private var task: UIBackgroundTaskIdentifier = .invalid

    init(_ title: String) {
        self.title = title
        Self.holds[ObjectIdentifier(self)] = self
        take()
    }

    /// Takes the background task, or takes it again once iOS has ended it.
    func take() {
        guard task == .invalid, !Self.continued else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: title) { [weak self] in
            // The time is up: the app is suspended with the work, which goes on when it is back.
            MainActor.assumeIsolated { self?.release() }
        }
    }

    /// The work has ended.
    func end() {
        Self.holds[ObjectIdentifier(self)] = nil
        release()
    }

    private func release() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
