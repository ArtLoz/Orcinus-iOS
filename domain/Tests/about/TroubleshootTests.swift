import CoreConcurrency
import CoreModel
@testable import Domain
import Foundation
import SlicingAPI
import Testing

@Suite struct TroubleshootTests {
    private let repository = Repository()
    private let engine = Engine(overview: Self.overview)
    private let files = Files()
    private let saved = Saved()
    private let useCase: TroubleshootUseCase

    init() {
        let saved = saved
        useCase = TroubleshootUseCase(
            appInfo: Self.app,
            device: { Self.phone },
            engine: engine,
            files: files,
            repository: repository,
            saveProject: { saved.append($0); return true },
            now: { Self.now }
        )
    }

    @Test func theSystemInformationIsTheDesktopDialogsWithThePhoneInPlaceOfTheComputer() async {
        let information = await useCase.systemInformation()
        #expect(information.version == "Orcinus 0.1.0")
        #expect(information.engine == "2.4.2")
        #expect(information.build == "8500fcd")
        #expect(information.buildUrl == "https://github.com/OrcaSlicer/OrcaSlicer/commit/8500fcdccaa10b5099ac20d252af3a7c560046f1")
        #expect(information.osType == "Android")
        #expect(
            information.lines == [
                "Android 16 (API 36)",
                "Google Pixel 8 Pro",
                "Local Build",
                "Google Tensor G3 (arm64-v8a)",
                "11.6 GB RAM",
                "Mali-G715  GLSL:OpenGL ES GLSL ES 3.20",
                "1344x2992-281%  TextScaling-115%",
            ]
        )
        #expect(
            information.text == """
            Version   :  Orcinus 0.1.0
            Engine    :  OrcaSlicer 2.4.2 (8500fcd)
            Package   :  Local Build
            Platform  :  Android 16 (API 36)
            Device    :  Google Pixel 8 Pro
            Processor :  Google Tensor G3 (arm64-v8a)
            Memory    :  11.6 GB RAM
            Renderer  :  Mali-G715  GLSL:OpenGL ES GLSL ES 3.20
            Monitors  :  1344x2992-281%  TextScaling-115%
            """
        )
    }

    @Test func memoryScreensAndTheIssuesAddressAreWrittenAsTheDesktopDialogWritesThem() async {
        #expect(ramInfo(16 << 30) == "16.0 GB")
        #expect(ramInfo(12_000_000_000) == "11.2 GB")
        #expect(monitorsInfo([], 1) == "Unknown")
        #expect(
            monitorsInfo([DisplayDetails(width: 1080, height: 2400, scale: 2.625), DisplayDetails(width: 1920, height: 1080, scale: 1)], 1) ==
                "1080x2400-263%  1920x1080-100%  TextScaling-100%"
        )
        #expect(urlEncode("a b/c-_.~ü\n") == "a%20b%2Fc-_.~%C3%BC%0A")

        let information = await useCase.systemInformation()
        #expect(useCase.reportIssueUrl(information) == "https://example.org/orcinus/issues/new?body=" + urlEncode("```\n\(information.text)\n```"))
        var app = Self.app
        app.sourceUrl = nil
        let withoutSource = TroubleshootUseCase(
            appInfo: app, device: { Self.phone }, engine: engine, files: files, repository: repository, saveProject: { _ in true }
        )
        #expect(withoutSource.reportIssueUrl(information) == nil)
    }

    @Test func packAsksWhatPackAllAsksSavesTheProjectFirstAndPacksItsDocument() async {
        #expect(useCase.packQuestion() == .noProject)
        #expect(useCase.packName() == "Orcinus_PackedDebugInfo_20261007_0805.zip")
        _ = await useCase.pack(Self.target)
        #expect(files.packed == [Packed(Self.target, nil)])

        repository.update { $0.project = PlateProject(name: "Benchy", document: Self.project) }
        #expect(useCase.packQuestion() == .none)

        repository.update { state in
            state.objects = [.calibrationCube(PlateObject.CalibrationCube(instances: []))]
            state.project.otherChanges = true
        }
        #expect(useCase.packQuestion() == .saveChanges)
        await useCase.saveProject()
        #expect(saved.all == [Self.project])
        _ = await useCase.pack(Self.target)
        #expect(files.packed.last == Packed(Self.target, Self.project))
    }

    @Test func theOverviewOfTheLoadedProfilesIsExportedAsTheEngineHasItNow() async {
        #expect(useCase.profilesOverviewName == "ProfilesOverview.json")
        #expect(await useCase.exportProfilesOverview(Self.target))
        #expect(files.written == [Written(Self.overview.json, Self.target)])

        engine.overview = nil
        #expect(!(await useCase.exportProfilesOverview(Self.target)))
        #expect(files.written.count == 1)
    }

    // The companion object.

    private static let app = AppInfo(
        name: "Orcinus",
        version: "0.1.0",
        orcaRelease: "2.4.2",
        sourceUrl: "https://example.org/orcinus/",
        license: LicenseId("AGPL-3.0-only"),
        orcaCommit: "8500fcdccaa10b5099ac20d252af3a7c560046f1"
    )
    private static let phone = DeviceDetails(
        androidRelease: "16",
        apiLevel: 36,
        manufacturer: "Google",
        model: "Pixel 8 Pro",
        processor: "Google Tensor G3",
        abi: "arm64-v8a",
        memoryBytes: 12_442_000_000,
        renderer: "Mali-G715",
        shadingLanguage: "OpenGL ES GLSL ES 3.20",
        displays: [DisplayDetails(width: 1344, height: 2992, scale: 2.8125)],
        fontScale: 1.15,
        packageType: "Local Build"
    )
    private static let overview = ProfilesOverview(
        printers: ProfileCounts(active: 1, system: 10, user: 0),
        filaments: ProfileCounts(active: 3, system: 20, user: 1),
        processes: ProfileCounts(active: 5, system: 30, user: 2),
        json: #"{"Overview":{}}"#
    )
    private static let target = ExternalDocumentReference("content://documents/target")
    private static let project = ExternalDocumentReference("content://documents/benchy.3mf")

    /// LocalDateTime.of(2026, 10, 7, 8, 5, 30): the time in the time zone the use case formats it in.
    private static let now: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: 2026, month: 10, day: 7, hour: 8, minute: 5, second: 30))!
    }()
}

private final class Repository: PlateRepository, @unchecked Sendable {
    let state = StateFlow(PlateState())

    func update(_ transform: (inout PlateState) -> Void) {
        state.update(transform)
    }
}

private final class Engine: Troubleshooting, @unchecked Sendable {
    var overview: ProfilesOverview?

    init(overview: ProfilesOverview?) {
        self.overview = overview
    }

    func profilesOverview() async -> ProfilesOverview? { overview }

    func cleanSystemProfiles() async -> Bool { true }
}

/// A text written into a document.
private struct Written: Equatable {
    let text: String
    let document: ExternalDocumentReference

    init(_ text: String, _ document: ExternalDocumentReference) {
        self.text = text
        self.document = document
    }
}

/// A pack into a document, with the project's document it took.
private struct Packed: Equatable {
    let document: ExternalDocumentReference
    let project: ExternalDocumentReference?

    init(_ document: ExternalDocumentReference, _ project: ExternalDocumentReference?) {
        self.document = document
        self.project = project
    }
}

private final class Files: TroubleshootFiles, @unchecked Sendable {
    var written: [Written] = []
    var packed: [Packed] = []

    func writeText(text: String, document: ExternalDocumentReference) async -> Bool {
        written.append(Written(text, document))
        return true
    }

    func pack(document: ExternalDocumentReference, project: ExternalDocumentReference?) async -> Bool {
        packed.append(Packed(document, project))
        return true
    }
}

/// The documents the project was saved into.
private final class Saved: @unchecked Sendable {
    private(set) var all: [ExternalDocumentReference] = []

    func append(_ document: ExternalDocumentReference) {
        all.append(document)
    }
}
