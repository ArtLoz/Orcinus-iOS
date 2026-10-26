import dnssd
import Foundation

/// An OctoPrint of the scenarios' own, served by the test's process: the
/// simulator's apps share the Mac's network, so the app reaches it at
/// 127.0.0.1 or at the Mac's address, and the Mac's mDNS announces it for
/// Browse. It answers api/version with the key "orcinus" and takes
/// api/files/local, read slowly so the upload's progress shows; every upload
/// it took is kept. With `failUploads` it refuses them with 409 "File exists".
final class FakeOctoPrint: @unchecked Sendable {
    static let apiKey = "orcinus"

    let port: Int
    private let listener: Int32
    private let readDelay: TimeInterval
    private let lock = NSLock()
    private var taken: [Upload] = []
    private var refusing = false
    private var announcement: DNSServiceRef?
    /// The queue the announcement runs on, which alone may deallocate it.
    private let bonjour = DispatchQueue(label: "app.orcinus.uitests.bonjour")

    /// An upload the host took: the form's fields, the file's name and size.
    struct Upload {
        let fields: [String: String]
        let fileName: String
        let size: Int
    }

    init(readDelay: TimeInterval = 0.05) throws {
        self.readDelay = readDelay
        let descriptor = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        var reuse: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr = in_addr(s_addr: INADDR_ANY)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, listen(descriptor, 8) == 0 else { throw POSIXError(.EADDRINUSE) }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        listener = descriptor
        port = Int(UInt16(bigEndian: address.sin_port))
        Thread.detachNewThread { [self] in
            while true {
                let client = accept(descriptor, nil, nil)
                if client < 0 { return }
                Thread.detachNewThread { [self] in serve(client) }
            }
        }
    }

    var uploads: [Upload] { lock.withLock { taken } }

    var failUploads: Bool {
        get { lock.withLock { refusing } }
        set { lock.withLock { refusing = newValue } }
    }

    /// The host on the Mac's mDNS as `name`, _octoprint._tcp with OctoPrint's TXT path and version.
    func announce(_ name: String) -> Bool {
        var txt = Data()
        for entry in ["path=/", "version=1.9.3", "api=0.1"] {
            txt.append(UInt8(entry.utf8.count))
            txt.append(contentsOf: entry.utf8)
        }
        var reference: DNSServiceRef?
        let error = txt.withUnsafeBytes { bytes in
            DNSServiceRegister(&reference, 0, 0, name, "_octoprint._tcp", nil, nil, UInt16(port).bigEndian, UInt16(bytes.count), bytes.baseAddress, nil, nil)
        }
        guard error == kDNSServiceErr_NoError, let reference else { return false }
        DNSServiceSetDispatchQueue(reference, bonjour)
        lock.withLock { announcement = reference }
        return true
    }

    func stop() {
        if let announcement = lock.withLock({ announcement }) { bonjour.sync { DNSServiceRefDeallocate(announcement) } }
        shutdown(listener, SHUT_RDWR)
        close(listener)
    }

    private func serve(_ client: Int32) {
        defer { close(client) }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        func more() -> Bool {
            let count = read(client, &buffer, buffer.count)
            if count <= 0 { return false }
            data.append(contentsOf: buffer.prefix(count))
            return true
        }
        let separator = Data("\r\n\r\n".utf8)
        while data.range(of: separator) == nil {
            if !more() { return }
        }
        let end = data.range(of: separator)!
        let head = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        var headers: [String: String] = [:]
        for line in head.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let request = head[0].split(separator: " ").map(String.init)
        let length = Int(headers["content-length"] ?? "0") ?? 0
        while data.count - end.upperBound < length {
            if !more() { return }
            // The upload goes in as slowly as a printer's board takes it.
            Thread.sleep(forTimeInterval: readDelay)
        }
        let body = data[end.upperBound...].prefix(length)
        let path = request.count > 1 ? request[1] : ""
        let keyed = headers["x-api-key"] == Self.apiKey
        if path.hasPrefix("/api/version") {
            if !keyed { return reply(client, 403, "Invalid API key") }
            return reply(client, 200, #"{"api": "0.1", "server": "1.9.3", "text": "OctoPrint 1.9.3"}"#)
        }
        if path.hasPrefix("/api/files/local") && request.first == "POST" {
            if !keyed { return reply(client, 403, "Invalid API key") }
            let upload = Self.parse(headers["content-type"] ?? "", Data(body))
            lock.withLock { taken.append(upload) }
            if failUploads { return reply(client, 409, "File exists") }
            return reply(client, 201, #"{"done": true, "files": {"local": {"name": "\#(upload.fileName)", "origin": "local"}}}"#)
        }
        reply(client, 404, "Not Found")
    }

    private func reply(_ client: Int32, _ status: Int, _ body: String) {
        let text = "HTTP/1.1 \(status) \(HTTPURLResponse.localizedString(forStatusCode: status).capitalized)\r\n" +
            "Content-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        let bytes = Array(text.utf8)
        _ = bytes.withUnsafeBytes { write(client, $0.baseAddress, $0.count) }
    }

    /// The fields and the file of a multipart form.
    private static func parse(_ contentType: String, _ body: Data) -> Upload {
        guard let boundary = contentType.components(separatedBy: "boundary=").last else { return Upload(fields: [:], fileName: "", size: 0) }
        var fields: [String: String] = [:]
        var fileName = ""
        var size = 0
        let marker = Data("--\(boundary)".utf8)
        var rest = body[...]
        while let start = rest.range(of: marker) {
            rest = rest[start.upperBound...]
            guard let next = rest.range(of: marker) else { break }
            let part = rest[..<next.lowerBound]
            guard let split = part.range(of: Data("\r\n\r\n".utf8)) else { continue }
            let head = String(decoding: part[..<split.lowerBound], as: UTF8.self)
            let content = part[split.upperBound...].dropLast(2)
            let name = head.components(separatedBy: "name=\"").dropFirst().first?.components(separatedBy: "\"").first ?? ""
            if let file = head.components(separatedBy: "filename=\"").dropFirst().first?.components(separatedBy: "\"").first {
                fileName = file
                size = content.count
            } else {
                fields[name] = String(decoding: content, as: UTF8.self)
            }
        }
        return Upload(fields: fields, fileName: fileName, size: size)
    }
}
