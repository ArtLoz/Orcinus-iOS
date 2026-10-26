// iOS: the URLSessions UrlConnectionHttpClient's requests run on, which stand
// where Kotlin opens an HttpURLConnection for each request, and their delegate,
// which does what the connection does there: it follows a redirect only
// within its scheme, never sends a file again, trusts a printer's CA file,
// reports how much of the body went out, writes a download as it comes, and
// fails a connection that sent nothing and got no answer within
// timeout_connect. BackgroundUploads is the system's background session,
// through which an upload that is one plain request goes on while the app is
// suspended — what the Android version's foreground service keeps going.

import Foundation
import Synchronization

/// A session the requests run on, with the delegate that follows each of them.
final class HttpSession: Sendable {
    /// The app's own session.
    static let shared = HttpSession(.ephemeral)

    /// A request that waits for its answer as long as it takes (curl's DEFAULT_TIMEOUT_MAX of 0).
    static let noTimeout: TimeInterval = 7 * 24 * 60 * 60

    let session: URLSession
    let delegate: HttpSessionDelegate

    init(_ configuration: URLSessionConfiguration) {
        // HttpURLConnection keeps no cookies, cache or credentials of its own.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = Self.noTimeout
        configuration.timeoutIntervalForResource = Self.noTimeout
        delegate = HttpSessionDelegate()
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.name = "app.orcinus.network.http"
        session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: queue)
    }

    /// What a request sends: nothing, bytes held whole, or a file sent from the disk.
    enum Upload: Sendable {
        case none
        case data(Data)
        case file(URL)
    }

    /// [request] on the session, followed by [transfer]; [temporary] is the
    /// form's own file, which goes with the request. The answer, or the error
    /// that came instead.
    func run(_ request: URLRequest, _ upload: Upload, _ transfer: HttpTransfer, temporary: File?, aborter: Aborter) async -> HttpTransfer.Outcome {
        let task: URLSessionTask = switch upload {
        case .none: session.dataTask(with: request)
        case .data(let data): session.uploadTask(with: request, from: data)
        case .file(let url): session.uploadTask(with: request, fromFile: url)
        }
        // A background upload that outlives the app's process leaves its form file to the next one.
        task.taskDescription = temporary?.path
        delegate.register(transfer, for: task)
        return await withCheckedContinuation { continuation in
            transfer.start(task, continuation)
            aborter.opened(task)
            task.resume()
        }
    }
}

/// iOS: the background URLSession of the app, which the system carries on
/// while the app is suspended. An upload that is one plain request — the file,
/// or a form around it, without a digest login or a CA file of the printer —
/// goes through it; a request on it wakes the app when it ends, so the next
/// one (Moonraker's print start) follows. The app makes one at launch with its
/// identifier, before the system hands it the events of an upload that
/// finished while it was not running.
public final class BackgroundUploads: Sendable {
    let session: HttpSession

    public init(identifier: String) {
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        // The user is waiting for it: the system does not choose when it goes.
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        session = HttpSession(configuration)
    }

    /// application(_:handleEventsForBackgroundURLSession:completionHandler:):
    /// [completionHandler] is called on the main thread once the session has
    /// delivered the events that woke the app.
    public func handleEvents(_ completionHandler: @escaping @MainActor @Sendable () -> Void) {
        session.delegate.eventsHandler.withLock { $0 = completionHandler }
    }
}

/// One request on a session: the progress of its body, the trust of its HTTPS,
/// the file a download is written to, and what came back.
final class HttpTransfer: Sendable {
    struct Outcome: Sendable {
        var response: HTTPURLResponse?
        var body: Data
        var error: (any Error)?
    }

    let connectTimeoutMillis: Int
    /// The printer's CA file, which HTTPS trusts instead of the system's; nil for the system's.
    let anchors: TrustAnchors?
    /// The body is a file sent as it is read, which a redirect cannot send again.
    let streamed: Bool
    /// The file a success's body is written to instead of being read as text.
    let sink: File?
    let progress: TransferProgress?

    private struct State {
        var task: URLSessionTask?
        var continuation: CheckedContinuation<Outcome, Never>?
        var response: HTTPURLResponse?
        var body = Data()
        var sinkHandle: FileHandle?
        var connected = false
        /// What failed the request where URLSession would report another error, or none.
        var failure: (any Error)?
        /// The host asked for a login, and its 401 is the answer (without its body, which URLSession does not give).
        var challenged = false
    }

    private let state = Mutex(State())

    init(connectTimeoutMillis: Int, anchors: TrustAnchors?, streamed: Bool, sink: File?, progress: TransferProgress?) {
        self.connectTimeoutMillis = connectTimeoutMillis
        self.anchors = anchors
        self.streamed = streamed
        self.sink = sink
        self.progress = progress
    }

    /// The task goes; Kotlin's copy() reports the file's 0 bytes first.
    func start(_ task: URLSessionTask, _ continuation: CheckedContinuation<Outcome, Never>) {
        state.withLock { state in
            state.task = task
            state.continuation = continuation
        }
        progress?.sent(0)
        // Socket.connect(timeout): a host that took nothing and said nothing in time is not there.
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(connectTimeoutMillis)) { [weak self] in
            self?.connectTimedOut()
        }
    }

    private func connectTimedOut() {
        let task: URLSessionTask? = state.withLock { state in
            if state.connected || state.continuation == nil { return nil }
            state.failure = state.failure ?? SocketTimeoutException("connect timed out")
            return state.task
        }
        task?.cancel()
    }

    /// The host is there: it took a byte of the body, asked for a login or answered.
    func connected() {
        state.withLock { $0.connected = true }
    }

    /// The request fails with [error], which the cancel that follows would hide.
    func fail(_ error: any Error) {
        state.withLock { state in state.failure = state.failure ?? error }
    }

    /// The host's 401 with its challenge, which the cancel that follows ends the request with.
    func challenged(_ response: HTTPURLResponse) {
        state.withLock { state in
            state.connected = true
            state.response = response
            state.challenged = true
        }
    }

    func sent(_ totalBytesSent: Int64) {
        connected()
        progress?.sent(totalBytesSent)
    }

    /// The answer's head: a success that goes to a file opens it.
    func received(_ response: URLResponse) -> Bool {
        let http = response as? HTTPURLResponse
        let opened: Result<FileHandle?, any Error> = if let sink, let http, (200...299).contains(http.statusCode) {
            Result {
                _ = FileManager.default.createFile(atPath: sink.path, contents: nil)
                return try FileHandle(forWritingTo: sink.url)
            }
        } else {
            .success(nil)
        }
        return state.withLock { state in
            state.connected = true
            state.response = http
            switch opened {
            case .success(let handle):
                state.sinkHandle = handle
                return true
            case .failure(let error):
                state.failure = state.failure ?? IOException(error.localizedDescription)
                return false
            }
        }
    }

    /// A piece of the answer's body, kept or written to the file as it comes.
    func received(_ data: Data) -> Bool {
        state.withLock { state in
            guard let handle = state.sinkHandle else {
                state.body.append(data)
                return true
            }
            do {
                try handle.write(contentsOf: data)
                return true
            } catch {
                state.failure = state.failure ?? IOException(error.localizedDescription)
                return false
            }
        }
    }

    /// The request ended: with [response], or with [error] when it got none.
    func complete(_ response: URLResponse?, _ error: (any Error)?) {
        let (continuation, outcome): (CheckedContinuation<Outcome, Never>?, Outcome) = state.withLock { state in
            try? state.sinkHandle?.close()
            state.sinkHandle = nil
            let continuation = state.continuation
            state.continuation = nil
            let http = state.response ?? response as? HTTPURLResponse
            if state.challenged && state.failure == nil { return (continuation, Outcome(response: http, body: Data(), error: nil)) }
            return (continuation, Outcome(response: http, body: state.body, error: state.failure ?? error))
        }
        continuation?.resume(returning: outcome)
    }
}

/// The delegate of a session, which hands each task's events to its transfer.
final class HttpSessionDelegate: NSObject, URLSessionDataDelegate, Sendable {
    private let transfers = Mutex<[Int: HttpTransfer]>([:])

    /// What the app delegate was handed with the background session's events, to call once they are delivered.
    let eventsHandler = Mutex<(@MainActor @Sendable () -> Void)?>(nil)

    func register(_ transfer: HttpTransfer, for task: URLSessionTask) {
        transfers.withLock { $0[task.taskIdentifier] = transfer }
    }

    private func transfer(_ task: URLSessionTask) -> HttpTransfer? {
        transfers.withLock { $0[task.taskIdentifier] }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        transfer(task)?.sent(totalBytesSent)
    }

    /// HttpURLConnection follows a redirect within its protocol only, and
    /// Android's cannot send a streamed body again ("Cannot retry streamed HTTP body").
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        guard let transfer = transfer(task) else {
            completionHandler(request)
            return
        }
        if task.originalRequest?.url?.scheme?.lowercased() != request.url?.scheme?.lowercased() {
            // The answer is the redirect itself.
            completionHandler(nil)
            return
        }
        if transfer.streamed {
            transfer.fail(IOException("Cannot retry streamed HTTP body"))
            completionHandler(nil)
            task.cancel()
            return
        }
        completionHandler(request)
    }

    /// HTTPS trusts the printer's CA file when it has one; a login the host
    /// asks for is answered by the client itself (digest), so the answer 401 comes back.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let transfer = transfer(task)
        transfer?.connected()
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let anchors = transfer?.anchors,
           let trust = challenge.protectionSpace.serverTrust {
            if anchors.evaluate(trust) {
                completionHandler(.useCredential, URLCredential(trust: trust))
            } else {
                // curl's CURLE_PEER_FAILED_VERIFICATION.
                transfer?.fail(IOException("SSL peer certificate or SSH remote key was not OK"))
                completionHandler(.cancelAuthenticationChallenge, nil)
            }
            return
        }
        let method = challenge.protectionSpace.authenticationMethod
        if [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM, NSURLAuthenticationMethodNegotiate]
            .contains(method), let failure = challenge.failureResponse as? HTTPURLResponse {
            // The host's 401 is the answer, once: URLSession, rejecting or handling a
            // login by default, sends the request again first — a file twice.
            transfer?.challenged(failure)
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let transfer = transfer(dataTask) else {
            completionHandler(.allow)
            return
        }
        if transfer.received(response) {
            completionHandler(.allow)
        } else {
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let transfer = transfer(dataTask) else { return }
        if !transfer.received(data) { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let transfer = transfers.withLock { $0.removeValue(forKey: task.taskIdentifier) }
        guard let transfer else {
            // An upload of an earlier process of the app: its form file goes.
            if let path = task.taskDescription { File(path).delete() }
            return
        }
        transfer.complete(task.response, error)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let handler = eventsHandler.withLock { handler in
            defer { handler = nil }
            return handler
        }
        if let handler { Task { @MainActor in handler() } }
    }
}

/// iOS: the form as a file of its own — its head, the part of the file, its
/// tail — which URLSession sends from the disk with its length, as Kotlin
/// writes the three into the connection.
enum FormFile {
    static func write(_ form: UrlConnectionHttpClient.Form, _ file: File, offset: Int64, length: Int64) -> Result<File, any Error> {
        // FileInputStream of a file that is gone.
        guard file.isFile else { return .failure(IOException("\(file.path) (No such file or directory)")) }
        let target = File(NSTemporaryDirectory() + "orcinus-form-\(randomUUID())")
        do {
            guard FileManager.default.createFile(atPath: target.path, contents: nil) else { throw IOException("\(target.path) could not be written") }
            let output = try FileHandle(forWritingTo: target.url)
            defer { try? output.close() }
            try output.write(contentsOf: form.head)
            let input = try FileHandle(forReadingFrom: file.url)
            defer { try? input.close() }
            try input.seek(toOffset: UInt64(max(offset, 0)))
            var copied: Int64 = 0
            while copied < length {
                guard let piece = try input.read(upToCount: Int(min(Int64(uploadBuffer), length - copied))), !piece.isEmpty else { break }
                try output.write(contentsOf: piece)
                copied += Int64(piece.count)
            }
            // The fixed-length stream of a file shorter than it said.
            if copied < length { throw IOException("insufficient data written") }
            try output.write(contentsOf: form.tail)
            return .success(target)
        } catch {
            target.delete()
            return .failure(error is IOException ? error : IOException(error.localizedDescription))
        }
    }

    private static let uploadBuffer = 64 * 1024
}
