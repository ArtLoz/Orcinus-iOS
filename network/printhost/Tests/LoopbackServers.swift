// iOS: the servers on this machine the Kotlin tests take from the JDK —
// com.sun.net.httpserver.HttpServer and a ServerSocket that holds what it
// accepts — and the browser that comes back to a login's callback, on BSD
// sockets and threads of their own.

import Foundation
import Synchronization

/// A request the local server took: its headers, named as com.sun's Headers names them ("Content-length"), and its body.
struct Received: Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data
}

/// What the local server answers a request with.
struct Reply: Sendable {
    var status: Int
    var headers: [(String, String)] = []
    var body = Data()

    init(_ status: Int, _ body: String = "", headers: [(String, String)] = []) {
        self.status = status
        self.body = Data(body.utf8)
        self.headers = headers
    }
}

/// An HTTP server on 127.0.0.1 whose every request [handle] answers; it closes each connection after its answer.
final class LoopbackHttpServer: Sendable {
    let port: Int
    private let listener: Int32
    private let requests = Recorded()

    init(_ handle: @escaping @Sendable (Received) -> Reply) throws {
        (listener, port) = try listen()
        let listener = listener
        Thread.detachNewThread { [requests] in
            while true {
                let client = accept(listener, nil, nil)
                if client < 0 { return }
                Thread.detachNewThread {
                    defer { close(client) }
                    guard let request = readRequest(client) else { return }
                    requests.list.withLock { $0.append(request) }
                    writeReply(client, handle(request))
                }
            }
        }
    }

    var received: [Received] { requests.list.withLock { $0 } }

    /// The requests the server took, which its threads add to.
    private final class Recorded: Sendable {
        let list = Mutex<[Received]>([])
    }

    func url(_ path: String) -> String { "http://127.0.0.1:\(port)/\(path)" }

    func stop() {
        shutdown(listener, SHUT_RDWR)
        close(listener)
    }
}

/// A host that takes the request and keeps it, never answering (a ServerSocket(0) whose thread sleeps on what it accepted).
final class HoldingServer: Sendable {
    let port: Int
    private let listener: Int32
    private let released = DispatchSemaphore(value: 0)

    init() throws {
        (listener, port) = try listen()
        let listener = listener
        let released = released
        Thread.detachNewThread {
            let client = accept(listener, nil, nil)
            if client < 0 { return }
            // Thread.sleep(10_000), which interrupt() ends.
            _ = released.wait(timeout: .now() + 10)
            close(client)
        }
    }

    /// held.interrupt() and the server's close.
    func release() {
        released.signal()
        shutdown(listener, SHUT_RDWR)
        close(listener)
    }
}

/// ServerSocket(0).use { it.localPort }: a port nothing listens on.
func freePort() throws -> Int {
    let (descriptor, port) = try listen()
    close(descriptor)
    return port
}

/// A browser that asks [url] of the local machine without following its redirect: the Location of the answer.
func location(of url: String) -> String? {
    guard let components = URLComponents(string: url), let port = components.port else { return nil }
    let descriptor = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
    defer { close(descriptor) }
    var address = loopback(port)
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }
    if connected != 0 { return nil }
    let target = components.percentEncodedPath + (components.percentEncodedQuery.map { "?" + $0 } ?? "")
    let request = Array("GET \(target) HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nConnection: close\r\n\r\n".utf8)
    _ = request.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
    var answer = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while true {
        let count = read(descriptor, &buffer, buffer.count)
        if count <= 0 { break }
        answer.append(contentsOf: buffer.prefix(count))
    }
    let text = String(decoding: answer, as: UTF8.self)
    for line in text.components(separatedBy: "\n") where line.lowercased().hasPrefix("location:") {
        return line.dropFirst("location:".count).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return nil
}

private func loopback(_ port: Int) -> sockaddr_in {
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = in_port_t(UInt16(port)).bigEndian
    address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
    return address
}

/// A socket listening on 127.0.0.1 at a port of its own, and the port.
private func listen() throws -> (Int32, Int) {
    let descriptor = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
    var reuse: Int32 = 1
    setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
    var address = loopback(0)
    let bound = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }
    guard bound == 0, Darwin.listen(descriptor, 16) == 0 else { throw POSIXError(.EADDRINUSE) }
    var length = socklen_t(MemoryLayout<sockaddr_in>.size)
    _ = withUnsafeMutablePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
    }
    return (descriptor, Int(UInt16(bigEndian: address.sin_port)))
}

/// The request on [client]: its line, its headers, and its body by its length or its chunks.
private func readRequest(_ client: Int32) -> Received? {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    func more() -> Bool {
        let count = read(client, &buffer, buffer.count)
        if count <= 0 { return false }
        data.append(contentsOf: buffer.prefix(count))
        return true
    }
    let separator = Data("\r\n\r\n".utf8)
    while data.range(of: separator) == nil {
        if !more() { return nil }
    }
    let end = data.range(of: separator)!
    let head = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
    var body = Data(data[end.upperBound...])
    let line = head[0].split(separator: " ").map(String.init)
    var headers: [String: String] = [:]
    for header in head.dropFirst() {
        guard let colon = header.firstIndex(of: ":") else { continue }
        // com.sun's Headers: the first letter upper case, the rest lower case.
        let name = header[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
        headers[name.prefix(1).uppercased() + name.dropFirst()] = header[header.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
    if headers["Transfer-encoding"]?.lowercased() == "chunked" {
        let lineEnd = Data("\r\n".utf8)
        var decoded = Data()
        var cursor = end.upperBound
        while true {
            while data[cursor...].range(of: lineEnd) == nil {
                if !more() { return nil }
            }
            let sizeLine = data[cursor...].range(of: lineEnd)!
            let size = Int(String(decoding: data[cursor..<sizeLine.lowerBound], as: UTF8.self).split(separator: ";").first ?? "", radix: 16) ?? 0
            cursor = sizeLine.upperBound
            if size == 0 { break }
            while data.count < cursor + size + 2 {
                if !more() { return nil }
            }
            decoded.append(data[cursor..<(cursor + size)])
            cursor += size + 2
        }
        return Received(method: line.first ?? "", path: line.count > 1 ? line[1] : "", headers: headers, body: decoded)
    }
    let length = Int(headers["Content-length"] ?? "0") ?? 0
    while body.count < length {
        if !more() { return nil }
        body = Data(data[end.upperBound...])
    }
    return Received(method: line.first ?? "", path: line.count > 1 ? line[1] : "", headers: headers, body: body.prefix(length))
}

private func writeReply(_ client: Int32, _ reply: Reply) {
    var text = "HTTP/1.1 \(reply.status) \(HTTPURLResponse.localizedString(forStatusCode: reply.status).capitalized)\r\n"
    for (name, value) in reply.headers { text += "\(name): \(value)\r\n" }
    text += "Content-Length: \(reply.body.count)\r\nConnection: close\r\n\r\n"
    let bytes = Data(text.utf8) + reply.body
    _ = bytes.withUnsafeBytes { write(client, $0.baseAddress, $0.count) }
}
