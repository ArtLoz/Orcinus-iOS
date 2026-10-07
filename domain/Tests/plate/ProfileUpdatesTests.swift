import CoreConcurrency
import CoreModel
import Domain
import SlicingAPI
import Testing

@Suite struct ProfileUpdatesTests {
    private let repository = Repository()
    private let updater = FakeUpdater()
    private let source = Source()
    private let applied = Box<[SlicingProfileSelection?]>([])
    private let saveAnswer = Box(true)

    // Immediate: the launched work runs at once, as the fakes never wait.
    private let scope = AppScope(immediate: true)
    private let useCase: ProfileUpdatesUseCase

    init() {
        let applied = applied
        let saveAnswer = saveAnswer
        useCase = ProfileUpdatesUseCase(
            updater: updater,
            source: source,
            repository: repository,
            platePresets: { before, _ in applied.value.append(before) },
            savePresetChanges: { saveAnswer.value },
            applicationScope: scope
        )
    }

    @Test func anOfferedUpdateIsNotifiedAndOKInstallsItAndLoadsThePresets() async throws {
        useCase.syncAtStartup()
        useCase.syncAtStartup()
        #expect(source.checked.count == 1)
        let notice = repository.state.value.profileUpdates
        #expect(notice?.updates == [Self.update])
        #expect(try #require(notice).notified)
        #expect(updater.performed == 0)

        // "Detail." opens the dialog, whose OK installs.
        DismissPlateProblemUseCase(repository: repository).profileUpdates(true)
        #expect(try #require(repository.state.value.profileUpdates).confirming)
        useCase.answer(install: true)
        // The reload waits for the plate's questions (StateFlow.first) before it asks its own.
        await scope.idle()
        #expect(repository.state.value.profileUpdates == nil)
        #expect(updater.performed == 1)
        #expect(updater.reloaded == 1)
        #expect(applied.value == [nil])
    }

    @Test func aForcedUpdateInstallsAtOnceAndTellsWhatItInstalled() async {
        var forced = Self.update
        forced.forced = true
        updater.updates = [forced]
        useCase.printerChanged()
        await scope.idle()
        #expect(repository.state.value.profileUpdates == nil)
        #expect(updater.performed == 1)
        #expect(updater.reloaded == 1)
        #expect(repository.state.value.profileUpdatesInstalled == [forced])
    }

    @Test func cancellingTheQuestionAboutUnsavedChangesLoadsNothingAnew() async {
        saveAnswer.value = false
        useCase.syncAtStartup()
        useCase.answer(install: true)
        await scope.idle()
        #expect(updater.performed == 1)
        #expect(updater.reloaded == 0)
        #expect(applied.value.isEmpty)
    }

    @Test func cancelAndARequestWithoutAnAddressLeaveEverythingAsItWas() {
        updater.request = ProfileUpdateRequest(enabled: false, vendor: "Creality", url: "")
        useCase.syncAtStartup()
        #expect(source.checked.isEmpty)
        #expect(repository.state.value.profileUpdates == nil)

        repository.update { $0.profileUpdates = ProfileUpdatesNotice(updates: [Self.update]) }
        useCase.answer(install: false)
        #expect(repository.state.value.profileUpdates == nil)
        #expect(updater.performed == 0)
    }

    // The companion object.

    fileprivate static let update = ProfileUpdate(vendor: "Creality", version: "2.3.2.76", changelog: "Changes", forced: false)
}

private final class Repository: PlateRepository, @unchecked Sendable {
    let state = StateFlow(PlateState())

    func update(_ transform: (inout PlateState) -> Void) {
        state.update(transform)
    }
}

/// The Kotlin test's object of ProfileUpdateSource, with the addresses it checked.
private final class Source: ProfileUpdateSource, @unchecked Sendable {
    var checked: [String] = []

    func check(url: String) async -> ProfileCheckAnswer {
        checked.append(url)
        return ProfileCheckAnswer(status: 200, body: #"{"vendor_version":"02.03.02.76","download_url":"https://example.invalid/Creality.zip"}"#)
    }

    func download(url: String, target: String) async -> Bool { true }
}

private final class FakeUpdater: ProfileUpdater, @unchecked Sendable {
    var request = ProfileUpdateRequest(enabled: true, vendor: "Creality", url: "https://check-version.orcaslicer.com/profile?vendor=Creality")
    var updates = [ProfileUpdatesTests.update]
    var performed = 0
    var reloaded = 0

    func profileUpdateRequest(startup: Bool) async -> ProfileUpdateRequest { request }

    func profileUpdateAnswer(vendor: String, answer: ProfileCheckAnswer) async -> ProfileDownload? {
        answer.status == 200 ? ProfileDownload(url: "https://example.invalid/Creality.zip", path: "/data/ota/Creality.data") : nil
    }

    func cacheProfileUpdate(vendor: String) async -> Bool { true }

    func profileUpdates() async -> [ProfileUpdate] { updates }

    func performProfileUpdates() async -> Bool {
        performed += 1
        return true
    }

    func reloadSystemPresets() async -> PresetsOutcome {
        reloaded += 1
        return .failure(PresetsOutcome.Failure(message: "not loaded in the test"))
    }
}

/// A property of the Kotlin test that its lambdas read and write.
private final class Box<Value>: @unchecked Sendable {
    var value: Value

    init(_ value: Value) {
        self.value = value
    }
}
