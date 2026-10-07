import CoreConcurrency
import CoreModel
import Synchronization

/// "Auto slice after changes" (Plater::priv::schedule_auto_reslice_if_needed()
/// and trigger_auto_reslice_now()), which a change of the settings calls
/// (Plater::on_config_change()). While Preview is shown and the current plate
/// prints something, the plate is sliced again once the delay the Preferences
/// set (auto_slice_change_delay_seconds) has passed with no further change, or
/// at once for 0. A slice that is running is cancelled, and the plate is sliced
/// once it has stopped (on_process_completed()). Plater::reslice() restarts
/// nothing whose G-code still applies, so a plate whose G-code the change left
/// is not sliced again.
public final class AutoSliceUseCase: Sendable {
    private let preferences: AppPreferences
    private let slicePlate: SlicePlateUseCase
    private let cancelSlicing: CancelPlateSlicingUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(
        preferences: AppPreferences,
        slicePlate: SlicePlateUseCase,
        cancelSlicing: CancelPlateSlicingUseCase,
        repository: any PlateRepository,
        applicationScope: AppScope
    ) {
        self.preferences = preferences
        self.slicePlate = slicePlate
        self.cancelSlicing = cancelSlicing
        self.repository = repository
        self.applicationScope = applicationScope
    }

    // The fields `synchronized(lock)` guards.
    private struct Fields {
        var previewShown = false

        // auto_reslice_pending, auto_reslice_after_cancel and auto_reslice_timer.
        var pending = false
        var afterCancel = false
        var timer: Task<Void, Never>?

        // The number of the timer launched last. A timer starts once the lock is
        // released, so the one a later change replaced meanwhile is cancelled
        // as it is kept.
        var timerNumber = 0

        // `timer?.cancel()` before `timer = launch { }`: the timer to cancel, and the number of the next one.
        mutating func replacedTimer() -> (Task<Void, Never>?, Int) {
            defer {
                timer = nil
                timerNumber += 1
            }
            return (timer, timerNumber + 1)
        }
    }

    private let lock = Mutex(Fields())

    /// Plater::priv::is_preview_shown(): whether the workspace shows Preview.
    /// Showing it slices the current plate (set_current_panel()'s do_reslice()).
    public func setPreviewShown(_ shown: Bool) {
        let shownNow = lock.withLock { fields in
            let was = fields.previewShown
            fields.previewShown = shown
            return shown && !was
        }
        if shownNow { doReslice() }
    }

    /// do_reslice(): a plate with objects that fit its build volume, with a
    /// printable copy, is sliced unless a slice runs; Plater::reslice() then
    /// restarts nothing whose G-code still applies.
    private func doReslice() {
        let state = repository.state.value
        let fits = !state.copies().contains { $0.inspection.fit == .partlyOutside }
        if state.objects.isEmpty || !fits || !state.hasPrintableInstances() || state.running { return }
        if state.result != nil { return }
        slicePlate()
    }

    // What schedule_auto_reslice_if_needed() does once the lock is released:
    // Kotlin launches under its synchronized, which a task the scope runs at
    // once may enter again, and a Mutex may not.
    private enum Scheduled {
        case nothing
        // The running slice cancelled, and watched for its end when [watch].
        case cancel(watch: Bool)
        // The timer [number] launched after [seconds], [previous] cancelled.
        case timer(seconds: Int, previous: Task<Void, Never>?, number: Int)
    }

    /// schedule_auto_reslice_if_needed(): the settings changed.
    public func onConfigChange() {
        let scheduled: Scheduled = lock.withLock { fields in
            if !enabled(fields) { return .nothing }
            let state = repository.state.value
            if state.objects.isEmpty || !state.hasPrintableInstances() { return .nothing }

            if state.running {
                // Remember to restart once the current slice stops, and cancel it now.
                if !fields.afterCancel {
                    fields.afterCancel = true
                    return .cancel(watch: true)
                }
                return .cancel(watch: false)
            }

            let seconds = AppConfigKeys.autoSliceDelaySeconds(value: preferences[AppConfigKeys.autoSliceChangeDelaySeconds])
            if seconds > 0 {
                fields.pending = true
                let (previous, number) = fields.replacedTimer()
                return .timer(seconds: seconds, previous: previous, number: number)
            }

            if fields.pending { return .nothing }
            fields.pending = true
            let (previous, number) = fields.replacedTimer()
            return .timer(seconds: 0, previous: previous, number: number)
        }
        switch scheduled {
        case .nothing:
            return
        case .cancel(let watch):
            if watch {
                applicationScope.launch {
                    do { _ = try await self.repository.state.first { !$0.running } } catch { return }
                    self.lock.withLock { $0.afterCancel = false }
                    self.onConfigChange()
                }
            }
            cancelSlicing()
        case .timer(let seconds, let previous, let number):
            previous?.cancel()
            let timer = applicationScope.launch {
                if seconds > 0 {
                    do { try await Task.sleep(for: .milliseconds(seconds * 1000)) } catch { return }
                } else if Task.isCancelled {
                    // A job cancelled before it started does not run.
                    return
                }
                self.trigger()
            }
            lock.withLock { fields in
                if fields.timerNumber == number { fields.timer = timer } else { timer.cancel() }
            }
        }
    }

    /// trigger_auto_reslice_now()
    private func trigger() {
        let enabled = lock.withLock { fields in
            fields.pending = false
            return self.enabled(fields)
        }
        if !enabled { return }
        let state = repository.state.value
        if state.objects.isEmpty || state.running || !state.hasPrintableInstances() { return }
        // Plater::reslice(): the background process restarts only when the change invalidated its G-code.
        if state.result != nil { return }
        slicePlate()
    }

    private func enabled(_ fields: Fields) -> Bool { preferences.bool(AppConfigKeys.autoSliceAfterChange) && fields.previewShown }
}

private extension PlateState {
    /// background_process.running() || m_is_slicing: a slice of the plate, or "Slice all", is running.
    var running: Bool { slicing != nil || slicingAll }

    /// PartPlate::has_printable_instances(): a copy on the current plate that is
    /// printed and lies within it.
    func hasPrintableInstances() -> Bool { copies().contains { $0.printable && $0.inspection.fit == .inside } }
}
