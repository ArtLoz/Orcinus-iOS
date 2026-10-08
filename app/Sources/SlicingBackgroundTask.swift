import CoreConcurrency
import Domain
import UIKit

/// iOS: a slice goes on for a while once the app leaves the screen, as the
/// Android version's slicing service goes on in the foreground with its
/// notification. UIApplication's background task gives it about 30 seconds;
/// then iOS suspends the app, and the slice waits for it to come back.
/// BGContinuedProcessingTask of iOS 26, with the system's progress and its
/// Cancel, comes with stage M9.
@MainActor
final class SlicingBackgroundTask {
    private var task: UIBackgroundTaskIdentifier = .invalid

    /// Holds a background task while a plate slices, or Slice all goes from plate to plate.
    func start(observePlate: ObservePlateUseCase, scope: AppScope) {
        let slicing = observePlate().changes { $0.slicing != nil || $0.slicingAll }
        scope.launch { @MainActor [self] in
            for await busy in slicing {
                if busy { begin() } else { end() }
            }
        }
    }

    private func begin() {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "Slicing") { [weak self] in
            // The time is up: the app is suspended with the slice.
            MainActor.assumeIsolated { self?.end() }
        }
    }

    private func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
