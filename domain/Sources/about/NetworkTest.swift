import CoreModel

/// Port: NetworkTestDialog's request of a page (Http::get() with its callbacks).
public typealias NetworkProbe = @Sendable (_ url: String) async -> ProbeAnswer

/// What the page answered: its HTTP [status] and [body], or [status] 0 with
/// the [error] when the request failed; [ip] is the address it connected to.
public struct ProbeAnswer: Hashable, Sendable {
    public var status: Int
    public var body: String
    public var error: String
    public var ip: String?

    public init(status: Int, body: String = "", error: String = "", ip: String? = nil) {
        self.status = status
        self.body = body
        self.error = error
        self.ip = ip
    }
}

/// NetworkTestDialog's jobs: the name its statuses give a test, and the page it requests.
public enum NetworkTest: Hashable, Sendable, CaseIterable {
    /// TEST_ORCA_JOB
    case orca

    /// TEST_BING_JOB
    case bing

    public var title: String {
        switch self {
        case .orca: "OrcaSlicer(GitHub)"
        case .bing: "Bing"
        }
    }

    public var url: String {
        switch self {
        case .orca: "https://github.com/OrcaSlicer/OrcaSlicer"
        case .bing: "http://www.bing.com"
        }
    }
}

/// OrcaSlicer's Network Test (NetworkTestDialog), which Help's "Open Network
/// Test" and the Preferences' "Network test" open: the app's version and the
/// system's, and the requests of GitHub and Bing the user starts, whose
/// statuses come as the dialog words them, untranslated.
public final class NetworkTestUseCase: Sendable {
    private let appInfo: AppInfo
    private let device: DeviceInformation
    private let probe: NetworkProbe

    public init(appInfo: AppInfo, device: @escaping DeviceInformation, probe: @escaping NetworkProbe) {
        self.appInfo = appInfo
        self.device = device
        self.probe = probe
    }

    /// get_studio_version(): the OrcaSlicer release the engine is.
    public var version: String { appInfo.orcaRelease }

    /// get_os_info() of the phone.
    ///
    /// iOS: the iOS version, as the Troubleshoot Center's platform line words
    /// it, where the Android version tells the Android release and its API level.
    public func systemVersion() async -> String {
        let details = await device()
        return "iOS \(details.androidRelease)"
    }

    /// start_test_url(): [report] hears every status update_status() gives,
    /// of the [test] (whose line shows the latest) or of the log alone (null).
    public func run(_ test: NetworkTest, _ report: (NetworkTest?, String) -> Void) async {
        report(test, "test \(test.title) start...")
        report(nil, "[test \(test.title)]: url=\(test.url)")
        let answer = await probe(test.url)
        // Http::priv::http_perform(): a success completes and tells its address, an error or a status from 400 fails.
        if Self.success.contains(answer.status) {
            if let ip = answer.ip { report(test, "test \(test.title) ip resolved = \(ip)") }
            if answer.status == Self.httpOk { report(test, "test \(test.title) ok") }
        } else if answer.status == 0 || answer.status >= Self.httpError {
            report(test, "test \(test.title) failed")
            report(nil, "status=\(answer.status), body=\(answer.body), error=\(answer.error)")
        }
    }

    // The companion object.

    private static let success = 200...299
    private static let httpOk = 200
    private static let httpError = 400
}
