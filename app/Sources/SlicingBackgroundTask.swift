import CoreConcurrency
import CoreModel
import CoreUI
import Domain
import UIKit

/// iOS: a slice goes on once the app leaves the screen, as the Android
/// version's slicing service goes on in the foreground with its notification
/// (SliceNotifications). UIApplication's background task gives it about 30
/// seconds; then iOS suspends the app, and the slice waits for it to come
/// back. On iOS 26 a continued processing task shows the notification's title,
/// text and bar too (ContinuedWork), and lets the slice run on in the
/// background while the system allows; its Cancel cancels the slice, as the
/// notification's does.
@MainActor
final class SlicingBackgroundTask {
    private var task: UIBackgroundTaskIdentifier = .invalid
    private var work: ContinuedWork?

    /// Holds a background task while a plate slices, or Slice all goes from plate to plate.
    func start(observePlate: ObservePlateUseCase, cancelSlicing: CancelPlateSlicingUseCase, scope: AppScope) {
        let work = ContinuedWork(.slicing) { cancelSlicing() }
        self.work = work
        let slicing = observePlate().changes { SliceNotice($0) }
        scope.launch { @MainActor [self] in
            for await notice in slicing {
                if let notice {
                    begin()
                    // SliceNotifications.build(): the title, the stage or "Preparing…", and the percentage.
                    work.show(
                        title: SliceNotificationStrings.slicingNotificationTitle(notice.name),
                        subtitle: notice.detail ?? SliceNotificationStrings.slicingNotificationPreparing,
                        percent: notice.percent
                    )
                } else {
                    work.end(success: true)
                    end()
                }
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

/// What the slicing notification shows of a slice, nil while none runs: the
/// slice's name, its percentage and the stage it is at (update() posts it
/// again only when the percentage or the text changes).
private struct SliceNotice: Equatable, Sendable {
    var name: String
    var percent: Int
    var detail: String?

    init?(_ state: PlateState) {
        guard state.slicing != nil || state.slicingAll else { return nil }
        name = Self.name(state.objects)
        let progress = state.slicing?.progress
        percent = Int(((progress?.fraction ?? 0) * 100).rounded())
        detail = progress?.detail
    }

    /// The title's name, the G-code file's without its extension
    /// (request.output): the file of the first object, as the slice names its
    /// G-code (PrintBase::update_object_placeholders()).
    private static func name(_ objects: [PlateObject]) -> String {
        switch objects.first {
        case .importedModel(let model)?:
            model.inputName.lastIndex(of: ".").map { String(model.inputName[..<$0]) } ?? model.inputName
        case .calibrationCube?:
            CoreUIStrings.calibrationCubeName
        case nil:
            ""
        }
    }
}
