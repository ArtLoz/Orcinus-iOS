// Port of :network:printhost OAuthCallbackServer.kt of the Android version.
//
// iOS: the server is an NWListener on 127.0.0.1, its clients NWConnections
// (Socket.swift). The app must be running for the browser to reach it: in an
// ASWebAuthenticationSession it is; behind Safari, the background time
// NetworkWork holds for the login.

import CoreModel
import Foundation
import Network
import Synchronization

/// OrcaSlicer's HttpServer as OAuthJob runs it: a server on IPv4 (as the
/// desktop's acceptor, but on 127.0.0.1 alone, which the phone's own browser
/// comes back to) that waits for the browser to come back to its callback URL, and
/// answers it with what [handle] returns for the (URL-decoded) path — a
/// redirect to the host's page after a login, "404 Not Found" for anything
/// else. The desktop listens on its port for the whole login; so does this,
/// until [handle] says it is done or the task is cancelled (the dialog's
/// Cancel).
final class OAuthCallbackServer: Sendable {
    private let port: Int

    init(port: Int) {
        self.port = port
    }

    /// A response, and whether the login is over with it.
    struct Reply: Hashable, Sendable {
        var redirect: String?
        var done: Bool
    }

    /// ServerSocket(port, backlog, 127.0.0.1): a port that cannot be had fails with an IOException, as its bind does.
    func serve(_ handle: (_ url: String) async throws -> Reply) async throws {
        guard let endpointPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)), (1...65535).contains(port) else {
            throw IllegalArgumentException("Port value out of range: \(port)")
        }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: endpointPort)
        // ServerSocket's SO_REUSEADDR.
        parameters.allowLocalEndpointReuse = true
        let listener: NWListener
        do {
            listener = try NWListener(using: parameters)
        } catch {
            throw IOException(error.localizedDescription)
        }
        let incoming = Incoming()
        listener.newConnectionHandler = { incoming.push($0) }
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: incoming.ready()
            case .failed(let error): incoming.fail(IOException(error.debugDescription))
            case .cancelled: incoming.fail(IOException("Socket closed"))
            default: break
            }
        }
        listener.start(queue: DispatchQueue(label: "app.orcinus.network.oauth"))
        defer { listener.cancel() }
        try await incoming.waitReady()
        while true {
            // ensureActive()
            try Task.checkCancellation()
            let client = Socket(try await incoming.next())
            // socket.use { }: the client is closed after its answer, or what failed it.
            defer { client.close() }
            if try await answer(client, handle) { break }
        }
    }

    /// session::read_first_line() and read_next_line(): the request line and its headers, then the response.
    private func answer(_ client: Socket, _ handle: (_ url: String) async throws -> Reply) async throws -> Bool {
        do {
            try await client.start(timeoutMillis: Self.readMillis)
        } catch {
            return false
        }
        let reader = LineReader(client, timeoutMillis: Self.readMillis)
        guard let requestLine = try? await reader.readLine() else { return false }
        while true {
            guard let header = try? await reader.readLine() else { break }
            if header.isEmpty { break }
        }
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        // Ignore http OPTIONS
        if parts.first == "OPTIONS" || parts.count < 2 { return false }
        let url = try urlDecoderDecode(parts[1])
        let reply = try await handle(url)
        try await client.write(Data(Self.response(reply.redirect).utf8))
        return reply.done
    }

    private static let readMillis = 5_000

    /// ResponseRedirect::write_response() and ResponseNotFound::write_response().
    static func response(_ redirect: String?) -> String {
        guard let redirect else {
            let html = "<html><body><h1>404 Not Found</h1><p>There's nothing here.</p></body></html>"
            return "HTTP/1.1 404 Not Found\ncontent-type: text/html\ncontent-length: \(html.utf16.count)\n\n\(html)"
        }
        let html = "<html><head><meta charset=\"utf-8\">" +
            "<meta http-equiv=\"refresh\" content=\"0;url=\(redirect)\">" +
            "<style>body{font-family:Arial,sans-serif;background:#f7f7f7;color:#222;margin:32px;}" +
            "a.button{display:inline-block;padding:10px 16px;margin-top:12px;background:#0f8bff;color:#fff;text-decoration:none;border-radius:6px;}" +
            "</style></head><body><div class=\"container\">" +
            "<h2>Authentication complete</h2>" +
            "<p>You can return to OrcaSlicer. If your browser does not redirect automatically, use the button below.</p>" +
            "<a class=\"button\" href=\"\(redirect)\">Continue</a>" +
            "<script>setTimeout(function(){try{window.close();}catch(e){}},1500);</script>" +
            "</div></body></html>"
        return "HTTP/1.1 302 Found\nLocation: \(redirect)\ncontent-type: text/html\ncontent-length: \(html.utf8.count)\n\n\(html)"
    }

    /// url_get_param(): the value of [key] in [url], as the desktop reads it.
    static func urlParam(_ url: String, _ key: String) -> String {
        var start = url.indexOf(key)
        if start < 0 { return "" }
        guard let eq = utf16Index(url, of: "=", from: start) else { return "" }
        if url.substring(start, eq) != key { return "" }
        start += key.utf16.count + 1
        let end = utf16Index(url, of: "&", from: start) ?? url.utf16.count
        return url.substring(start, end)
    }

    /// Kotlin's indexOf(char, startIndex): the UTF-16 index of [character] at or after [from].
    private static func utf16Index(_ text: String, of character: Character, from: Int) -> Int? {
        let target = UInt16(character.asciiValue ?? 0)
        let units = Array(text.utf16)
        var at = max(from, 0)
        while at < units.count {
            if units[at] == target { return at }
            at += 1
        }
        return nil
    }

    /// The connections the listener accepted, waiting for the server's turn, as a ServerSocket's backlog holds them.
    private final class Incoming: Sendable {
        private struct State {
            var connections: [NWConnection] = []
            var waiter: CheckedContinuation<NWConnection, any Error>?
            var readyWaiter: CheckedContinuation<Void, any Error>?
            var isReady = false
            var failure: (any Error)?
        }

        private let state = Mutex(State())

        func push(_ connection: NWConnection) {
            let waiter: CheckedContinuation<NWConnection, any Error>? = state.withLock { state in
                guard let waiter = state.waiter else {
                    state.connections.append(connection)
                    return nil
                }
                state.waiter = nil
                return waiter
            }
            waiter?.resume(returning: connection)
        }

        func ready() {
            let waiter: CheckedContinuation<Void, any Error>? = state.withLock { state in
                state.isReady = true
                defer { state.readyWaiter = nil }
                return state.readyWaiter
            }
            waiter?.resume()
        }

        func fail(_ error: any Error) {
            let (waiter, readyWaiter): (CheckedContinuation<NWConnection, any Error>?, CheckedContinuation<Void, any Error>?) = state.withLock { state in
                state.failure = state.failure ?? error
                defer {
                    state.waiter = nil
                    state.readyWaiter = nil
                }
                return (state.waiter, state.readyWaiter)
            }
            waiter?.resume(throwing: error)
            readyWaiter?.resume(throwing: error)
        }

        func waitReady() async throws {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    let known: Result<Void, any Error>? = state.withLock { state in
                        if let failure = state.failure { return .failure(failure) }
                        if state.isReady { return .success(()) }
                        state.readyWaiter = continuation
                        return nil
                    }
                    if let known { continuation.resume(with: known) }
                }
            } onCancel: {
                fail(CancellationError())
            }
        }

        /// accept(): the next connection, or the listener's failure; a cancelled task stops waiting.
        func next() async throws -> NWConnection {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<NWConnection, any Error>) in
                    let known: Result<NWConnection, any Error>? = state.withLock { state in
                        if !state.connections.isEmpty { return .success(state.connections.removeFirst()) }
                        if let failure = state.failure { return .failure(failure) }
                        state.waiter = continuation
                        return nil
                    }
                    if let known { continuation.resume(with: known) }
                }
            } onCancel: {
                fail(CancellationError())
            }
        }
    }
}
