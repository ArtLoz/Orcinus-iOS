import CoreModel
import Domain
import Testing

@Suite struct NetworkTestTests {
    private let reports = Reports()

    private func useCase(_ answer: ProbeAnswer) -> NetworkTestUseCase {
        NetworkTestUseCase(appInfo: Self.app, device: { Self.phone }, probe: { _ in answer })
    }

    @Test func aPageThatAnswersTellsItsAddressAndPassesAsStartTestUrlReports() async {
        await useCase(ProbeAnswer(status: 200, body: "<html>", ip: "140.82.121.4")).run(.orca) { test, info in reports.append(test, info) }

        #expect(
            reports.all == [
                Report(.orca, "test OrcaSlicer(GitHub) start..."),
                Report(nil, "[test OrcaSlicer(GitHub)]: url=https://github.com/OrcaSlicer/OrcaSlicer"),
                Report(.orca, "test OrcaSlicer(GitHub) ip resolved = 140.82.121.4"),
                Report(.orca, "test OrcaSlicer(GitHub) ok"),
            ]
        )
    }

    @Test func anErrorOrAStatusFrom400FailsWithItsDetailsInTheLogAlone() async {
        await useCase(ProbeAnswer(status: 0, error: "Unable to resolve host")).run(.bing) { test, info in reports.append(test, info) }
        await useCase(ProbeAnswer(status: 503, body: "busy")).run(.bing) { test, info in reports.append(test, info) }

        #expect(
            reports.all.filter { $0.info.contains("failed") || $0.info.hasPrefix("status=") } == [
                Report(.bing, "test Bing failed"),
                Report(nil, "status=0, body=, error=Unable to resolve host"),
                Report(.bing, "test Bing failed"),
                Report(nil, "status=503, body=busy, error="),
            ]
        )
    }

    @Test func aSuccessOtherThan200TellsItsAddressWithoutPassing() async {
        await useCase(ProbeAnswer(status: 204, ip: "13.107.21.200")).run(.bing) { test, info in reports.append(test, info) }

        #expect(reports.all.last == Report(.bing, "test Bing ip resolved = 13.107.21.200"))
    }

    @Test func theVersionsAreTheOrcaSlicerReleaseAndThePhonesAndroid() async {
        let test = useCase(ProbeAnswer(status: 200))

        #expect(test.version == "2.4.2")
        // iOS: the phone's iOS version.
        #expect(await test.systemVersion() == "iOS 18.6")
    }

    // The companion object.

    private static let app = AppInfo(
        name: "Orcinus",
        version: "0.1.0",
        orcaRelease: "2.4.2",
        sourceUrl: nil,
        license: LicenseId("AGPL-3.0-only"),
        orcaCommit: nil
    )
    /// iOS: an iPhone, as the app's AppDeviceInformation fills the Android version's fields.
    private static let phone = DeviceDetails(
        androidRelease: "18.6",
        apiLevel: 18,
        manufacturer: "Apple",
        model: "iPhone16,2",
        processor: "",
        abi: "arm64",
        memoryBytes: 8_000_000_000,
        renderer: nil,
        shadingLanguage: nil,
        displays: [],
        fontScale: 1,
        packageType: "Local Build"
    )
}

/// A status a run reported: the Kotlin test's pair of the test and its text.
private struct Report: Equatable {
    let test: NetworkTest?
    let info: String

    init(_ test: NetworkTest?, _ info: String) {
        self.test = test
        self.info = info
    }
}

/// The statuses the runs of a test reported, in order.
private final class Reports: @unchecked Sendable {
    private(set) var all: [Report] = []

    func append(_ test: NetworkTest?, _ info: String) {
        all.append(Report(test, info))
    }
}
