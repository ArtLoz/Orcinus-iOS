// Port of :network:printhost NetworkTestClient.kt of the Android version.
//
// iOS: OkHttp's call is a URLSession task with the same limits (ten seconds
// to connect and for the whole request, through redirects, from http to
// https as well, which URLSession follows by itself); the address the last
// connection went to is the remote address of the task's last transaction
// (URLSessionTaskTransactionMetrics), OkHttp's connectionAcquired().

import CoreModel
import Foundation
import Synchronization

/// What a page answered NetworkTestDialog's request with: [status] 0 and the [error] when none came.
public struct NetworkTestAnswer: Hashable, Sendable {
    public var status: Int
    public var body: String
    public var error: String
    public var ip: String?

    public init(status: Int, body: String, error: String, ip: String?) {
        self.status = status
        self.body = body
        self.error = error
        self.ip = ip
    }
}

/// NetworkTestDialog::start_test_url()'s request: a GET with ten seconds to
/// connect (Http's DEFAULT_TIMEOUT_CONNECT) and for the whole of it
/// (timeout_max(10)), following redirects, from http to https as well, as
/// curl's FOLLOWLOCATION does; [NetworkTestAnswer.ip] is the address the last
/// connection went to (CURLINFO_PRIMARY_IP).
public final class NetworkTestClient: Sendable {
    private let session: URLSession
    private let metrics: TestMetrics

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.timeoutSeconds
        configuration.timeoutIntervalForResource = Self.timeoutSeconds
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        metrics = TestMetrics()
        session = URLSession(configuration: configuration, delegate: metrics, delegateQueue: nil)
    }

    public func get(url: String) async -> NetworkTestAnswer {
        guard let target = URL(string: url), let scheme = target.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            // Request.Builder().url(): an address OkHttp cannot read.
            return NetworkTestAnswer(status: 0, body: "", error: "Expected URL scheme 'http' or 'https' but no scheme was found for \(url)", ip: nil)
        }
        let task = session.dataTask(with: URLRequest(url: target, timeoutInterval: Self.timeoutSeconds))
        let answer = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<NetworkTestAnswer, Never>) in
                metrics.start(task, continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        return answer
    }

    private static let timeoutSeconds: TimeInterval = 10
}

/// The delegate of the client's session: each task's body, and the address its last transaction went to.
private final class TestMetrics: NSObject, URLSessionDataDelegate, Sendable {
    private struct Running {
        var continuation: CheckedContinuation<NetworkTestAnswer, Never>
        var body = Data()
        var ip: String?
    }

    private let running = Mutex<[Int: Running]>([:])

    func start(_ task: URLSessionTask, _ continuation: CheckedContinuation<NetworkTestAnswer, Never>) {
        running.withLock { $0[task.taskIdentifier] = Running(continuation: continuation) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        running.withLock { $0[dataTask.taskIdentifier]?.body.append(data) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        let ip = metrics.transactionMetrics.last(where: { $0.remoteAddress != nil })?.remoteAddress
        running.withLock { $0[task.taskIdentifier]?.ip = ip }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let ended = running.withLock({ $0.removeValue(forKey: task.taskIdentifier) }) else { return }
        if let error {
            ended.continuation.resume(returning: NetworkTestAnswer(status: 0, body: "", error: error.localizedDescription, ip: ended.ip))
            return
        }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        ended.continuation.resume(returning: NetworkTestAnswer(status: status, body: String(decoding: ended.body, as: UTF8.self), error: "", ip: ended.ip))
    }
}
