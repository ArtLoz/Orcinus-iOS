// Port of :network:printhost ProfileUpdateClient.kt of the Android version.

import CoreModel

/// The requests of OrcaSlicer's PresetUpdater::priv::sync_vendor_config(): the
/// check of a vendor's system profiles at check-version.orcaslicer.com and the
/// download of the bundle its answer names, each given 5 seconds to connect
/// (timeout_connect(5)).
public final class ProfileUpdateClient: Sendable {
    private let http: any HttpClient

    public init(http: any HttpClient = UrlConnectionHttpClient(connectTimeoutMillis: ProfileUpdateClient.connectTimeoutMillis)) {
        self.http = http
    }

    /// The answer to the check at [url]: its status and body, or the error that came instead (on_error).
    public func check(url: String) async -> ProfileCheckAnswer {
        await http.get(url: url, headers: [:]).fold(
            onSuccess: { body in ProfileCheckAnswer(status: Self.httpOk, body: body) },
            onFailure: { error in
                if let error = error as? HttpStatusException {
                    ProfileCheckAnswer(status: error.status, body: error.body, error: error.message.orEmpty)
                } else {
                    ProfileCheckAnswer(status: 0, body: "", error: error.message ?? String(describing: error))
                }
            }
        )
    }

    /// The bundle at [url] written to [target]; false when it could not be.
    public func download(url: String, target: File) async -> Bool { await http.download(url: url, target: target).isSuccess }

    // iOS: public, as the default of the public init names it.
    public static let connectTimeoutMillis = 5_000
    private static let httpOk = 200
}
