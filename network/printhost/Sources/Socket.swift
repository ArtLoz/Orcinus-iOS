// iOS: java.net.Socket on Network.framework's NWConnection, as TcpConsole
// and OAuthCallbackServer use it: connect within a timeout, write, read what
// comes within a timeout (soTimeout), and close. Its failures are java.net's:
// a timeout is a SocketTimeoutException, a name that does not resolve an
// UnknownHostException, a reset connection a SocketException.

import Foundation
import Network
import Synchronization

/// java.net.Socket: a TCP connection over NWConnection.
final class Socket: Sendable {
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "app.orcinus.network.socket")

    private struct State {
        /// What waits for the connection to be ready.
        var ready: CheckedContinuation<Void, any Error>?
        var failure: (any Error)?
        var isReady = false
    }

    private let state = Mutex(State())

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    /// Socket(); connect(InetSocketAddress(host, port), timeout).
    static func connect(host: String, port: Int, timeoutMillis: Int) async throws -> Socket {
        guard (0...65535).contains(port), let endpointPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw IllegalArgumentException("port out of range:\(port)")
        }
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = max(1, (timeoutMillis + 999) / 1000)
        let socket = Socket(NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: NWParameters(tls: nil, tcp: tcp)))
        try await socket.start(timeoutMillis: timeoutMillis, host: host)
        return socket
    }

    /// The connection is ready, or failed: one that waits for a network it was refused fails at once, as connect(2) does.
    func start(timeoutMillis: Int, host: String = "") async throws {
        connection.stateUpdateHandler = { [self] update in
            switch update {
            case .ready:
                resumeReady(nil)
            case .waiting(let error):
                // NWConnection waits for a better path; a socket's connect fails. While the
                // user is asked for the local network, the path is denied: it waits for the answer.
                if connection.currentPath?.unsatisfiedReason != .localNetworkDenied { resumeReady(Self.javaError(error, host)) }
            case .failed(let error):
                resumeReady(Self.javaError(error, host))
            case .cancelled:
                resumeReady(IOException("Socket closed"))
            default:
                break
            }
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                state.withLock { $0.ready = continuation }
                connection.start(queue: queue)
                queue.asyncAfter(deadline: .now() + .milliseconds(timeoutMillis)) { [self] in
                    resumeReady(SocketTimeoutException("connect timed out"))
                }
            }
        } onCancel: {
            resumeReady(IOException("Canceled"))
        }
    }

    private func resumeReady(_ error: (any Error)?) {
        let continuation = state.withLock { state -> CheckedContinuation<Void, any Error>? in
            if error == nil { state.isReady = true } else if !state.isReady { state.failure = error }
            defer { state.ready = nil }
            return state.ready
        }
        guard let continuation else { return }
        if let error {
            connection.cancel()
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }

    /// OutputStream.write() and flush(): [data] has gone to the system.
    func write(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: Self.javaError(error, "")) } else { continuation.resume() }
            })
        }
    }

    /// InputStream.read() with soTimeout: what came, nil at the end of the
    /// stream; a SocketTimeoutException when nothing came within [timeoutMillis].
    func read(timeoutMillis: Int) async throws -> Data? {
        let once = Once()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data?, any Error>) in
                @Sendable func finish(_ result: Result<Data?, any Error>) {
                    if once.first() { continuation.resume(with: result) }
                }
                connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
                    if let data, !data.isEmpty {
                        finish(.success(data))
                    } else if let error {
                        finish(.failure(Self.javaError(error, "")))
                    } else if isComplete {
                        finish(.success(nil))
                    } else {
                        finish(.success(Data()))
                    }
                }
                // A read that timed out leaves the connection open, as Java's does; its callers read no more.
                queue.asyncAfter(deadline: .now() + .milliseconds(timeoutMillis)) {
                    finish(.failure(SocketTimeoutException("Read timed out")))
                }
            }
        } onCancel: { [connection] in
            connection.cancel()
        }
    }

    /// close()
    func close() { connection.cancel() }

    /// The exception java.net throws where NWConnection fails with [error].
    static func javaError(_ error: NWError, _ host: String) -> any Error {
        switch error {
        case .posix(let code):
            switch code {
            case .ETIMEDOUT: return SocketTimeoutException("Connection timed out")
            case .ECONNRESET: return SocketException("Connection reset")
            default: return SocketCallException(code: code.rawValue)
            }
        case .dns: return UnknownHostException(host.isEmpty ? error.debugDescription : host)
        default: return IOException(error.debugDescription)
        }
    }
}

/// What happens once of several that may: the first to ask is told so.
final class Once: Sendable {
    private let done = Mutex(false)

    func first() -> Bool {
        done.withLock { done in
            defer { done = true }
            return !done
        }
    }
}

/// BufferedReader.readLine() over a socket's bytes as ISO 8859-1: the lines
/// end at "\n", "\r" or "\r\n"; nil at the end of the stream.
final class LineReader {
    private let socket: Socket
    private let timeoutMillis: Int
    private var buffer: [UInt8] = []
    private var ended = false
    private var skipNewline = false

    init(_ socket: Socket, timeoutMillis: Int) {
        self.socket = socket
        self.timeoutMillis = timeoutMillis
    }

    func readLine() async throws -> String? {
        var line: [UInt8] = []
        while true {
            if buffer.isEmpty {
                if ended { return line.isEmpty ? nil : isoLatin1(line) }
                guard let data = try await socket.read(timeoutMillis: timeoutMillis) else {
                    ended = true
                    continue
                }
                buffer.append(contentsOf: data)
                continue
            }
            let byte = buffer.removeFirst()
            if skipNewline {
                skipNewline = false
                if byte == 0x0A { continue }
            }
            if byte == 0x0A { return isoLatin1(line) }
            if byte == 0x0D {
                skipNewline = true
                return isoLatin1(line)
            }
            line.append(byte)
        }
    }
}
