// Port of :network:printhost WebSocketClient.kt of the Android version.
//
// iOS: OkHttpWebSocketClient is URLSessionWebSocketClient, on
// URLSessionWebSocketTask, with OkHttp's timeouts: five seconds to open, no
// limit between frames, ten seconds for an expected answer. A text frame is a
// message, a binary one is not (OkHttp's onMessage(ByteString), which the
// Kotlin does not take); a refused handshake is the answer's status other
// than 101.

import CoreModel
import Foundation
import Synchronization

/// The WebSocket exchanges a Creality printer answers on (CrealityPrint's
/// ws_send_and_read): connect, send messages in order, and, when [expect] is
/// given, wait for the first message that contains it. The exchange keeps the
/// uploader testable.
public protocol WebSocketClient: Sendable {
    func exchange(url: String, messages: [String], expect: String?) async -> Result<String?, any Error>

    /// A conversation of its own, as ElegooLink holds one with its
    /// WebSocketClient: [talk] sends and receives until it is done, and the
    /// socket closes after it. A refused connection is a [WebSocketRefused].
    func converse<T: Sendable>(url: String, talk: (any WebSocketConversation) async -> T) async -> Result<T, any Error>
}

public extension WebSocketClient {
    func exchange(url: String, messages: [String]) async -> Result<String?, any Error> {
        await exchange(url: url, messages: messages, expect: nil)
    }

    func converse<T: Sendable>(url: String, talk: (any WebSocketConversation) async -> T) async -> Result<T, any Error> {
        .failure(UnsupportedOperationException("No conversation over \(url)"))
    }
}

/// The two halves of a conversation over a WebSocket.
public protocol WebSocketConversation: Sendable {
    func send(_ text: String)

    /// The next message, or null when none came within [timeoutMillis] or the socket closed.
    func receive(timeoutMillis: Int64) async -> String?
}

/// The server answered the WebSocket handshake with something else than 101 (Switching Protocols).
public struct WebSocketRefused: Throwable, LocalizedError {
    public let message: String?

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}

/// OkHttp's WebSocket, with the timeouts the desktop app gives the printer.
public final class URLSessionWebSocketClient: WebSocketClient {
    private let session: URLSession
    private let events: WebSocketEvents

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        // The printer pushes its status between answers; the wait for the
        // answer is bounded below instead of every frame.
        configuration.timeoutIntervalForRequest = HttpSession.noTimeout
        configuration.timeoutIntervalForResource = HttpSession.noTimeout
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        events = WebSocketEvents()
        session = URLSession(configuration: configuration, delegate: events, delegateQueue: nil)
    }

    public func exchange(url: String, messages: [String], expect: String?) async -> Result<String?, any Error> {
        let socket: WebSocket
        switch open(url) {
        case .success(let opened): socket = opened
        case .failure(let error): return .failure(error)
        }
        defer { socket.close() }
        switch await socket.opened(timeoutMillis: Self.connectTimeoutSeconds * Self.millis) {
        // The K1 family closes the connection right after a command it
        // accepted, so a failure after the messages went out is not an error
        // of the command: the answer is then none.
        case .timedOut: return .failure(IOException("The printer did not answer on \(url)"))
        case .failed(let error, _): return .failure(error)
        case .open: break
        }
        for message in messages { socket.send(message) }
        guard let expect else { return .success(nil) }
        return .success(await socket.first(containing: expect, timeoutMillis: Self.readTimeoutSeconds * Self.millis))
    }

    public func converse<T: Sendable>(url: String, talk: (any WebSocketConversation) async -> T) async -> Result<T, any Error> {
        let socket: WebSocket
        switch open(url) {
        case .success(let opened): socket = opened
        case .failure(let error): return .failure(error)
        }
        defer { socket.close() }
        switch await socket.opened(timeoutMillis: Self.connectTimeoutSeconds * Self.millis) {
        case .timedOut: return .failure(IOException("The printer did not answer on \(url)"))
        case .failed(let error, let status):
            let refused = status != nil && status != Self.switchingProtocols
            return .failure(refused ? WebSocketRefused(error.message.orEmpty) : error)
        case .open: break
        }
        return .success(await talk(socket))
    }

    /// Request.Builder().url(url): a WebSocket of the session, not yet open.
    private func open(_ url: String) -> Result<WebSocket, any Error> {
        guard let target = URL(string: url), let scheme = target.scheme?.lowercased(), ["ws", "wss", "http", "https"].contains(scheme) else {
            return .failure(IllegalArgumentException("Expected URL scheme 'http' or 'https' but was '\(url)'"))
        }
        let task = session.webSocketTask(with: URLRequest(url: target, timeoutInterval: HttpSession.noTimeout))
        task.maximumMessageSize = 16 * 1024 * 1024
        let socket = WebSocket(task)
        events.register(socket, for: task)
        socket.resume()
        return .success(socket)
    }

    static let switchingProtocols = 101

    /// ws_connect() and ws_send_and_read(): five seconds to connect, and up
    /// to twenty reads of three seconds for the answer among the status the
    /// printer pushes.
    static let connectTimeoutSeconds: Int64 = 5
    static let readTimeoutSeconds: Int64 = 10
    static let millis: Int64 = 1000
}

/// A WebSocket of the client: its task, the messages that came, and whether it opened.
private final class WebSocket: WebSocketConversation, Sendable {
    let task: URLSessionWebSocketTask

    enum Opening: Sendable {
        case open
        case timedOut
        /// The handshake failed; [status] is the server's answer to it, when one came.
        case failed(any Error, status: Int?)
    }

    private struct State {
        var opening: Opening?
        var openWaiters: [CheckedContinuation<Opening, Never>] = []
        var messages: [String] = []
        var closed = false
        var receiver: (id: Int, continuation: CheckedContinuation<String?, Never>)?
        var nextReceiver = 0
    }

    private let state = Mutex(State())

    init(_ task: URLSessionWebSocketTask) {
        self.task = task
    }

    func resume() { task.resume() }

    /// onOpen(): the messages are read from now on.
    func didOpen() {
        settle(.open)
        receiveNext()
    }

    /// onFailure() and onClosed(): no more messages come; a socket not yet open failed to open.
    func didEnd(_ error: (any Error)?, status: Int?) {
        settle(.failed(error.map(javaException) ?? IOException("Canceled"), status: status))
        let receiver: CheckedContinuation<String?, Never>? = state.withLock { state in
            state.closed = true
            defer { state.receiver = nil }
            return state.receiver?.continuation
        }
        receiver?.resume(returning: nil)
    }

    private func settle(_ opening: Opening) {
        let waiters = state.withLock { state -> [CheckedContinuation<Opening, Never>] in
            if state.opening != nil { return [] }
            state.opening = opening
            defer { state.openWaiters = [] }
            return state.openWaiters
        }
        for waiter in waiters { waiter.resume(returning: opening) }
    }

    /// The handshake's end within [timeoutMillis].
    func opened(timeoutMillis: Int64) async -> Opening {
        let timer = Task { [self] in
            if await delay(timeoutMillis) { settle(.timedOut) }
        }
        defer { timer.cancel() }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let known: Opening? = state.withLock { state in
                    if let opening = state.opening { return opening }
                    state.openWaiters.append(continuation)
                    return nil
                }
                if let known { continuation.resume(returning: known) }
            }
        } onCancel: {
            settle(.failed(IOException("Canceled"), status: nil))
        }
    }

    private func receiveNext() {
        task.receive { [self] result in
            switch result {
            case .success(.string(let text)):
                let receiver: CheckedContinuation<String?, Never>? = state.withLock { state in
                    guard let waiting = state.receiver else {
                        state.messages.append(text)
                        return nil
                    }
                    state.receiver = nil
                    return waiting.continuation
                }
                receiver?.resume(returning: text)
                receiveNext()
            case .success:
                receiveNext()
            case .failure(let error):
                didEnd(error, status: (task.response as? HTTPURLResponse)?.statusCode)
            }
        }
    }

    func send(_ text: String) {
        task.send(.string(text)) { _ in }
    }

    /// Channel.receiveCatching() within [timeoutMillis]: the next message, nil after the time or the socket's end.
    func receive(timeoutMillis: Int64) async -> String? {
        await withCheckedContinuation { continuation in
            let ready: (taken: String?, ended: Bool, id: Int) = state.withLock { state in
                if !state.messages.isEmpty { return (state.messages.removeFirst(), false, 0) }
                if state.closed { return (nil, true, 0) }
                state.nextReceiver += 1
                state.receiver = (state.nextReceiver, continuation)
                return (nil, false, state.nextReceiver)
            }
            if let taken = ready.taken {
                continuation.resume(returning: taken)
                return
            }
            if ready.ended {
                continuation.resume(returning: nil)
                return
            }
            let id = ready.id
            DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(Int(max(timeoutMillis, 1)))) { [self] in
                let expired: CheckedContinuation<String?, Never>? = state.withLock { state in
                    guard let waiting = state.receiver, waiting.id == id else { return nil }
                    state.receiver = nil
                    return waiting.continuation
                }
                expired?.resume(returning: nil)
            }
        }
    }

    /// onMessage() of exchange(): the first message containing [expect], within [timeoutMillis]; nil after it or the socket's end.
    func first(containing expect: String, timeoutMillis: Int64) async -> String? {
        let deadline = currentTimeMillis() + timeoutMillis
        while true {
            let left = deadline - currentTimeMillis()
            if left <= 0 { return nil }
            guard let message = await receive(timeoutMillis: left) else { return nil }
            if expect.isEmpty || message.contains(expect) { return message }
        }
    }

    /// close(NORMAL_CLOSURE, null)
    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}

/// The delegate of the client's session, which hands each socket its events.
private final class WebSocketEvents: NSObject, URLSessionWebSocketDelegate, Sendable {
    private let sockets = Mutex<[Int: WebSocket]>([:])

    func register(_ socket: WebSocket, for task: URLSessionTask) {
        sockets.withLock { $0[task.taskIdentifier] = socket }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        sockets.withLock { $0[webSocketTask.taskIdentifier] }?.didOpen()
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        sockets.withLock { $0[webSocketTask.taskIdentifier] }?.didEnd(nil, status: nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let socket = sockets.withLock { $0.removeValue(forKey: task.taskIdentifier) }
        socket?.didEnd(error, status: (task.response as? HTTPURLResponse)?.statusCode)
    }
}
