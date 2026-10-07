// Port of :domain plate/NoticeNotificationsTest.kt of the Android version.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import Testing

@Suite struct NoticeNotificationsTests {
    private final class Repository: PlateRepository, @unchecked Sendable {
        let state = StateFlow(PlateState())

        func update(_ transform: (inout PlateState) -> Void) {
            state.update(transform)
        }
    }

    private final class ConfigStore: AppConfigStore, @unchecked Sendable {
        func appConfigValues(keys: [String], section: String) async -> AppConfigOutcome {
            .success(AppConfigOutcome.Success(values: [:]))
        }

        func setAppConfigValue(key: String, value: String, section: String) async -> AppConfigOutcome {
            .success(AppConfigOutcome.Success(values: [key: value]))
        }
    }

    private let repository = Repository()
    private let preferences = AppPreferences(store: ConfigStore())

    @Test func theNoticesOrcaSlicerShowsOnThe3DViewHaveTheirLevelsTheOthersAreMessageBoxes() {
        #expect(notice("3mf_invalid_values").notificationLevel == .error)
        // A load of several files follows the id with the file's place.
        #expect(notice("3mf_invalid_values@1").notificationLevel == .error)
        #expect(notice("pa_pattern_accelerations").notificationLevel == .regular)
        #expect(notice("pa_pattern_speeds").notificationLevel == .regular)
        #expect(notice("paint_removed").notificationLevel == .regular)
        #expect(notice("load_failed").notificationLevel == nil)
        var question = notice("paint_removed")
        question.question = true
        #expect(question.notificationLevel == nil)
    }

    @Test func okDismissesTheFirstMessageBoxAndANotificationClosesOnItsOwn() {
        let invalid = notice("3mf_invalid_values")
        let failed = notice("load_failed")
        let removed = notice("paint_removed")
        repository.update { $0.plateNotices = [invalid, failed, removed] }

        DismissPlateNoticeUseCase(repository: repository, preferences: preferences, applicationScope: AppScope(immediate: true))()
        #expect(repository.state.value.plateNotices == [invalid, removed])

        DismissPlateProblemUseCase(repository: repository).notice(removed)
        #expect(repository.state.value.plateNotices == [invalid])

        // No message box is left for OK to dismiss.
        DismissPlateNoticeUseCase(repository: repository, preferences: preferences, applicationScope: AppScope(immediate: true))()
        #expect(repository.state.value.plateNotices == [invalid])
    }

    private func notice(_ id: String) -> SettingsDialog {
        SettingsDialog(id: id, icon: .info, title: [], text: [OrcaText(msgid: id)], question: false, yes: nil, no: nil)
    }
}
