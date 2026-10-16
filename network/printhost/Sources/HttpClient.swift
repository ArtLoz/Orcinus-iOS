// Port of :network:printhost HttpClient.kt of the Android version.
//
// iOS: UrlConnectionHttpClient keeps its name, though it makes its requests
// with URLSession (HttpSessions.swift) instead of HttpURLConnection. What
// Kotlin's connection does, it does alike: a file goes out in pieces from the
// disk with its length (never in chunks), with progress; a cancelled call
// aborts its request; a digest login probes with an empty body first; the
// printer's CA file is trusted for HTTPS instead of the system's; a redirect
// is followed only within its scheme, and a request whose body is a file is
// not sent again (Android's "Cannot retry streamed HTTP body"). What differs:
// URLSession has no connect timeout of its own. A connection that has sent no
// byte and got no answer after timeout_connect fails as Java's connect does;
// a request without a body only learns it is connected from its answer, so
// it fails when the host takes longer than timeout_connect to start
// answering. A plain upload (no digest, no CA file) of a client given
// BackgroundUploads goes through the system's background session, which
// carries it on while the app is suspended.

import CoreModel
import Foundation
import Security
import Synchronization

/// An answer of the host with an HTTP status that is not a success, which a host
/// may act on (a 401 refreshes a token); its message is format_error()'s
/// "HTTP <status>: <body>".
public struct HttpStatusException: Throwable, LocalizedError, Hashable {
    public let status: Int
    public let body: String
    public let message: String?

    public init(status: Int, body: String, message: String? = nil) {
        self.status = status
        self.body = body
        self.message = message ?? "HTTP \(status): \(body)"
    }

    public var errorDescription: String? { message }
}

/// The user and password a host asks for when it does not take a key (atUserPassword).
public struct HttpAuth: Hashable, Sendable {
    public var user: String
    public var password: String

    public init(user: String, password: String) {
        self.user = user
        self.password = password
    }
}

/// What a host answered a request with: its HTTP status and its body, as Http's on_complete() gets them.
public struct HttpAnswer: Hashable, Sendable {
    public var status: Int
    public var body: String

    public init(status: Int, body: String) {
        self.status = status
        self.body = body
    }
}

/// Http::on_progress: how much of the file has gone out, of its whole size.
public typealias HttpProgress = @Sendable (_ sent: Int64, _ total: Int64) -> Void

/// What the print host requests need of the network, which keeps the uploader
/// testable: a multipart post that carries a file, a post or put of the file
/// itself, and a post of a JSON body. The answer's body comes back on success.
public protocol HttpClient: Sendable {
    func postMultipart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        /// Http::on_progress: how much of the file has gone out, of its whole size.
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error>

    /// Http::set_post_body / set_put_body: the file is the whole body, as Duet's
    /// rr_upload and PrusaLink's api/v1/files take it.
    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error>

    /// sendFile() with the status of the answer besides its body, which Duet's DSF checks for 201.
    func sendFileAnswer(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<HttpAnswer, any Error>

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error>

    /// Http::form_add_file(path, name, offset, length): a multipart post whose
    /// file is [length] bytes of [file] from [offset], as ElegooLink sends a file
    /// in pieces.
    func postMultipartPart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        offset: Int64,
        length: Int64,
        onProgress: HttpProgress?
    ) async -> Result<String, any Error>

    /// Http::set_post_body(std::string): [body] as the whole request, with [method].
    func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error>

    /// Http::form_add() without a file: a multipart form of [fields] alone, as OAuth's token requests post.
    func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error>

    func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error>

    /// Http::get() of a file: the answer's body written to [target] as it
    /// comes, as the profile updater saves a bundle. Nothing is left of a
    /// download that failed.
    func download(url: String, target: File) async -> Result<Void, any Error>

    /// Http::ca_file(): the same client trusting the certificates of the file
    /// at [path] for HTTPS instead of the system's, as curl's CAINFO does.
    func withCaFile(_ path: String) -> any HttpClient

    /// Http::timeout_connect() and Http::timeout_max(): the same client with
    /// [connectMillis] to connect and [maxMillis] for a whole request (0 for
    /// no limit), as a host sets them for some of its requests.
    func withTimeouts(connectMillis: Int, maxMillis: Int) -> any HttpClient
}

// Kotlin's default arguments of the interface: no progress, no login.
public extension HttpClient {
    static var httpOk: Int { 200 }

    func sendFileAnswer(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<HttpAnswer, any Error> {
        await sendFile(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: auth)
            .map { HttpAnswer(status: Self.httpOk, body: $0) }
    }

    func download(url: String, target: File) async -> Result<Void, any Error> {
        .failure(UnsupportedOperationException("download"))
    }

    func withCaFile(_ path: String) -> any HttpClient { self }

    func withTimeouts(connectMillis: Int, maxMillis: Int) -> any HttpClient { self }

    func postMultipart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        onProgress: HttpProgress? = nil
    ) async -> Result<String, any Error> {
        await postMultipart(url: url, headers: headers, fields: fields, fileField: fileField, fileName: fileName, file: file, onProgress: onProgress, auth: nil)
    }

    func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress? = nil
    ) async -> Result<String, any Error> {
        await sendFile(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: nil)
    }

    func sendFileAnswer(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress? = nil
    ) async -> Result<HttpAnswer, any Error> {
        await sendFileAnswer(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: nil)
    }

    func postJson(url: String, headers: LinkedHashMap<String, String>, body: String) async -> Result<String, any Error> {
        await postJson(url: url, headers: headers, body: body, auth: nil)
    }

    func postMultipartPart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        offset: Int64,
        length: Int64
    ) async -> Result<String, any Error> {
        await postMultipartPart(
            url: url,
            headers: headers,
            fields: fields,
            fileField: fileField,
            fileName: fileName,
            file: file,
            offset: offset,
            length: length,
            onProgress: nil
        )
    }

    func get(url: String, headers: LinkedHashMap<String, String>) async -> Result<String, any Error> {
        await get(url: url, headers: headers, auth: nil)
    }
}

/// The platform's own HTTP, which needs no dependency of its own.
public final class UrlConnectionHttpClient: HttpClient {
    /// Http::timeout_connect(): curl's CURLOPT_CONNECTTIMEOUT.
    private let connectTimeoutMillis: Int
    /// Http::timeout_max(): curl's CURLOPT_TIMEOUT for the whole request; 0 for none (DEFAULT_TIMEOUT_MAX).
    private let maxMillis: Int
    /// printhost_cafile: the certificates HTTPS trusts instead of the system's; null for the system's.
    private let caFile: String?
    /// iOS: the background session a plain upload goes through; none sends every request on the app's own session.
    private let background: BackgroundUploads?

    public init(
        connectTimeoutMillis: Int = UrlConnectionHttpClient.defaultTimeoutConnectMillis,
        maxMillis: Int = 0,
        caFile: String? = nil,
        background: BackgroundUploads? = nil
    ) {
        self.connectTimeoutMillis = connectTimeoutMillis
        self.maxMillis = maxMillis
        self.caFile = caFile
        self.background = background
    }

    public func withCaFile(_ path: String) -> any HttpClient {
        UrlConnectionHttpClient(connectTimeoutMillis: connectTimeoutMillis, maxMillis: maxMillis, caFile: path, background: background)
    }

    public func withTimeouts(connectMillis: Int, maxMillis: Int) -> any HttpClient {
        UrlConnectionHttpClient(connectTimeoutMillis: connectMillis, maxMillis: maxMillis, caFile: caFile, background: background)
    }

    /// The certificates of [caFile], read when the first HTTPS request needs them.
    private let caCertificates = Mutex<Result<TrustAnchors, any Error>??>(nil)

    private func caTrust() -> Result<TrustAnchors, any Error>? {
        guard let path = caFile else { return nil }
        return caCertificates.withLock { cached in
            if let cached { return cached }
            let loaded = Result { try TrustAnchors.read(File(path)) }
            cached = .some(loaded)
            return loaded
        }
    }

    public func postMultipart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        await postForm(url, headers, fields, fileField, fileName, file, 0, file.length(), onProgress, auth)
    }

    public func postMultipartPart(
        url: String,
        headers: LinkedHashMap<String, String>,
        fields: LinkedHashMap<String, String>,
        fileField: String,
        fileName: String,
        file: File,
        offset: Int64,
        length: Int64,
        onProgress: HttpProgress?
    ) async -> Result<String, any Error> {
        await postForm(url, headers, fields, fileField, fileName, file, offset, length, onProgress, nil)
    }

    private func postForm(
        _ url: String,
        _ headers: LinkedHashMap<String, String>,
        _ fields: LinkedHashMap<String, String>,
        _ fileField: String,
        _ fileName: String,
        _ file: File,
        _ offset: Int64,
        _ length: Int64,
        _ onProgress: HttpProgress?,
        _ auth: HttpAuth?
    ) async -> Result<String, any Error> {
        await cancellable { aborter in
            let form = Form(boundary: "orcinus-\(randomUUID())", fields: fields, fileField: fileField, fileName: fileName)
            return await self.request(
                url,
                "POST",
                headers,
                form.contentType,
                length: Int64(form.head.count) + length + Int64(form.tail.count),
                auth: auth,
                aborter: aborter,
                body: .form(form, file, offset: offset, length: length, onProgress: onProgress)
            ).result()
        }
    }

    public func sendBytes(url: String, method: String, headers: LinkedHashMap<String, String>, body: Data) async -> Result<String, any Error> {
        await cancellable { aborter in
            await self.request(url, method, headers, nil, aborter: aborter, body: .bytes(body)).result()
        }
    }

    public func postFields(url: String, headers: LinkedHashMap<String, String>, fields: LinkedHashMap<String, String>) async -> Result<String, any Error> {
        await cancellable { aborter in
            let boundary = "orcinus-\(randomUUID())"
            var text = ""
            for (name, value) in fields {
                text += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
            }
            text += "--\(boundary)--\r\n"
            return await self.request(url, "POST", headers, "multipart/form-data; boundary=\(boundary)", aborter: aborter, body: .bytes(Data(text.utf8)))
                .result()
        }
    }

    public func sendFile(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<String, any Error> {
        await sendFileAnswer(url: url, method: method, headers: headers, file: file, onProgress: onProgress, auth: auth).map(\.body)
    }

    public func sendFileAnswer(
        url: String,
        method: String,
        headers: LinkedHashMap<String, String>,
        file: File,
        onProgress: HttpProgress?,
        auth: HttpAuth?
    ) async -> Result<HttpAnswer, any Error> {
        await cancellable { aborter in
            // set_put_body(): CURLOPT_INFILESIZE, the file's size; set_post_body(): the file as the post's fields.
            let size = file.length()
            return await self.request(url, method, headers, nil, length: size, auth: auth, aborter: aborter, body: .file(file, onProgress: onProgress))
                .answer()
        }
    }

    public func postJson(url: String, headers: LinkedHashMap<String, String>, body: String, auth: HttpAuth?) async -> Result<String, any Error> {
        await cancellable { aborter in
            await self.request(url, "POST", headers, "application/json", auth: auth, aborter: aborter, body: .bytes(Data(body.utf8))).result()
        }
    }

    public func get(url: String, headers: LinkedHashMap<String, String>, auth: HttpAuth?) async -> Result<String, any Error> {
        await cancellable { aborter in
            await self.request(url, "GET", headers, nil, auth: auth, aborter: aborter, body: nil).result()
        }
    }

    public func download(url: String, target: File) async -> Result<Void, any Error> {
        // Kotlin deletes the target of a cancelled download as well; cancelling is a failure here.
        let downloaded = await cancellable { aborter in
            await self.perform(url, "GET", [:], nil, length: nil, aborter: aborter, body: nil, sink: target).result()
        }.map { _ in () }
        if downloaded.isFailure { target.delete() }
        return downloaded
    }

    /// Http::cancel(): a request whose task is cancelled is aborted, its
    /// connection closed under the read or write it waits in — a login that
    /// waits on a long answer, an upload — instead of running on unseen. One
    /// that outlasts [maxMillis] is aborted the same way and fails with curl's
    /// "Timeout was reached".
    private func cancellable<T: Sendable>(_ work: @escaping @Sendable (Aborter) async -> Result<T, any Error>) async -> Result<T, any Error> {
        let aborter = Aborter()
        let timer: Task<Void, Never>? = maxMillis <= 0 ? nil : Task { [maxMillis] in
            guard await delay(Int64(maxMillis)) else { return }
            aborter.abort(timedOut: true)
        }
        let result = await withTaskCancellationHandler {
            await work(aborter)
        } onCancel: {
            aborter.abort()
        }
        timer?.cancel()
        if aborter.timedOut { return .failure(SocketTimeoutException(Self.timeoutReached)) }
        return result
    }

    /// curl's multipart form (Http::form_add, form_add_file): the fields and the
    /// head of the file's part, the file, then the closing boundary, whose size
    /// is known before it goes out, as curl knows it.
    struct Form: Sendable {
        let contentType: String
        let head: Data
        let tail: Data

        init(boundary: String, fields: LinkedHashMap<String, String>, fileField: String, fileName: String) {
            contentType = "multipart/form-data; boundary=\(boundary)"
            var head = ""
            for (name, value) in fields {
                head += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
            }
            head += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(fileName)\"\r\n"
            head += "Content-Type: application/octet-stream\r\n\r\n"
            self.head = Data(head.utf8)
            tail = Data("\r\n--\(boundary)--\r\n".utf8)
        }
    }

    private func request(
        _ url: String,
        _ method: String,
        _ headers: LinkedHashMap<String, String>,
        _ contentType: String?,
        /// The size of a body that is a file, which goes out in pieces with that length instead of being buffered.
        length: Int64? = nil,
        auth: HttpAuth? = nil,
        aborter: Aborter,
        body: RequestBody?
    ) async -> Answer {
        if let auth, body != nil {
            // Http::auth_digest(): curl sends no body before it has answered the
            // host's challenge, and asks with an empty one first.
            let probe = await perform(url, method, headers, contentType, length: nil, aborter: aborter, body: .bytes(Data()))
            // A host that asks for nothing is sent the whole request (Curl_http_auth_act()).
            if case .ok = probe { return await perform(url, method, headers, contentType, length: length, aborter: aborter, body: body) }
            return await answered(probe, url, method, headers, contentType, length, auth, aborter, body)
        }
        let answer = await perform(url, method, headers, contentType, length: length, aborter: aborter, body: body, plain: auth == nil)
        return await answered(answer, url, method, headers, contentType, length, auth, aborter, body)
    }

    /// Http::auth_digest: a host that asks for digest is answered with a
    /// second request that carries the computed response.
    private func answered(
        _ answer: Answer,
        _ url: String,
        _ method: String,
        _ headers: LinkedHashMap<String, String>,
        _ contentType: String?,
        _ length: Int64?,
        _ auth: HttpAuth?,
        _ aborter: Aborter,
        _ body: RequestBody?
    ) async -> Answer {
        guard case .unauthorized(let challenge, _) = answer, let auth, challenge.lowercased().hasPrefix("digest ") else { return answer }
        guard let header = digestHeader(challenge: challenge, method: method, path: urlFile(url), auth: auth) else {
            return .failed(IOException("The host asked for an authorization the app cannot give"))
        }
        return await perform(url, method, headers.merging(["Authorization": header]), contentType, length: length, aborter: aborter, body: body)
    }

    private func perform(
        _ url: String,
        _ method: String,
        _ headers: LinkedHashMap<String, String>,
        _ contentType: String?,
        length: Int64?,
        aborter: Aborter,
        body: RequestBody?,
        /// The file a success's body is written to instead of being read as text.
        sink: File? = nil,
        /// iOS: no digest is involved, so an upload may go through the background session.
        plain: Bool = false
    ) async -> Answer {
        if aborter.aborted || Task.isCancelled { return .failed(IOException("Canceled")) }
        // URL(url).openConnection(): an address URL cannot read fails as one that cannot be resolved.
        guard let target = URL(string: url), let scheme = target.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return .failed(UnknownHostException(url))
        }
        var anchors: TrustAnchors?
        if scheme == "https", let trust = caTrust() {
            // curl's "error setting certificate verify locations" for a file it cannot read.
            switch trust {
            case .success(let read): anchors = read
            case .failure: return .failed(IOException("Problem with the SSL CA cert (path? access rights?): \(caFile ?? "")"))
            }
        }
        var request = URLRequest(url: target)
        request.httpMethod = method
        // DEFAULT_TIMEOUT_MAX: curl waits for the answer as long as it takes, unless the request has a limit.
        request.timeoutInterval = maxMillis > 0 ? Double(maxMillis) / 1000 : HttpSession.noTimeout
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        // A G-code file is tens of megabytes: it goes out in pieces from the
        // disk instead of being held in memory whole, with its length
        // (CURLOPT_INFILESIZE, the form's size) rather than in chunks, which
        // the servers of printer boards may not take.
        let upload: HttpSession.Upload
        var temporary: File?
        switch body {
        case nil: upload = .none
        case .bytes(let data): upload = .data(data)
        case .file(let file, _):
            guard file.isFile else { return .failed(IOException("\(file.path) (No such file or directory)")) }
            upload = .file(file.url)
        case .form(let form, let file, let offset, let partLength, _):
            switch FormFile.write(form, file, offset: offset, length: partLength) {
            case .success(let written):
                temporary = written
                upload = .file(written.url)
            case .failure(let error): return .failed(error)
            }
        }
        defer { temporary?.delete() }
        let transfer = HttpTransfer(
            connectTimeoutMillis: connectTimeoutMillis,
            anchors: anchors,
            streamed: length != nil,
            sink: sink,
            progress: body?.progress
        )
        // iOS: a plain upload from the disk goes on while the app is suspended.
        let session: HttpSession = if case .file = upload, plain, caFile == nil, let background { background.session } else { .shared }
        let outcome = await session.run(request, upload, transfer, temporary: temporary, aborter: aborter)
        if let error = outcome.error { return .failed(javaException(error)) }
        guard let response = outcome.response else { return .failed(IOException(noAnswer)) }
        let code = response.statusCode
        if (200...299).contains(code) && sink != nil { return .ok(status: code, body: "") }
        if (200...299).contains(code) { return .ok(status: code, body: String(decoding: outcome.body, as: UTF8.self)) }
        let failure = HttpStatusException(status: code, body: String(decoding: outcome.body, as: UTF8.self))
        if code == 401 {
            return .unauthorized(challenge: response.value(forHTTPHeaderField: "WWW-Authenticate") ?? "", failure: failure)
        }
        return .failed(failure)
    }

    /// Java's URL.getFile(): the path of [url] and its query, as written.
    private func urlFile(_ url: String) -> String {
        guard let components = URLComponents(string: url) else { return "" }
        return components.percentEncodedPath + (components.percentEncodedQuery.map { "?" + $0 } ?? "")
    }

    private enum Answer {
        case ok(status: Int, body: String)
        case unauthorized(challenge: String, failure: HttpStatusException)
        case failed(any Error)

        func answer() -> Result<HttpAnswer, any Error> {
            switch self {
            case .ok(let status, let body): .success(HttpAnswer(status: status, body: body))
            case .unauthorized(_, let failure): .failure(failure)
            case .failed(let error): .failure(error)
            }
        }

        func result() -> Result<String, any Error> { answer().map(\.body) }
    }

    /// Http::priv::DEFAULT_TIMEOUT_CONNECT: ten seconds.
    public static let defaultTimeoutConnectMillis = 10_000

    /// curl's text for CURLE_OPERATION_TIMEDOUT, which PrintHost::format_error() words for the user.
    public static let timeoutReached = "Timeout was reached"
}

/// The body of a request, which Kotlin's writeBody writes into the connection.
enum RequestBody: Sendable {
    /// Bytes held whole: a JSON body, a form of fields, a piece of a file, the empty body of a probe.
    case bytes(Data)
    /// The file whole, as it is on the disk (set_put_body(), set_post_body()).
    case file(File, onProgress: HttpProgress?)
    /// curl's multipart form around [length] bytes of the file from [offset].
    case form(UrlConnectionHttpClient.Form, File, offset: Int64, length: Int64, onProgress: HttpProgress?)

    /// Http::on_progress of the file in the body: from the bytes of the whole body sent, the file's.
    var progress: TransferProgress? {
        switch self {
        case .bytes: nil
        case .file(let file, let onProgress): onProgress.map { TransferProgress(skip: 0, length: file.length(), report: $0) }
        case .form(let form, _, _, let length, let onProgress): onProgress.map { TransferProgress(skip: Int64(form.head.count), length: length, report: $0) }
        }
    }
}

/// How much of the file has gone out, which Kotlin's copy() reports as it writes: 0 first, then after every piece.
final class TransferProgress: Sendable {
    /// The bytes of the body before the file: the head of the form.
    private let skip: Int64
    private let length: Int64
    private let report: HttpProgress
    private let last = Mutex<Int64>(-1)

    init(skip: Int64, length: Int64, report: @escaping HttpProgress) {
        self.skip = skip
        self.length = length
        self.report = report
    }

    /// [totalBytesSent] of the whole body have gone out.
    func sent(_ totalBytesSent: Int64) {
        let sent = min(max(totalBytesSent - skip, 0), length)
        let changed = last.withLock { last in
            if last == sent { return false }
            last = sent
            return true
        }
        if changed { report(sent, length) }
    }
}

/// The connection a cancelled request closes.
final class Aborter: Sendable {
    private struct State {
        var task: URLSessionTask?
        var aborted = false
        var timedOut = false
    }

    private let state = Mutex(State())

    func opened(_ task: URLSessionTask) {
        let aborted = state.withLock { state in
            state.task = task
            return state.aborted
        }
        if aborted { task.cancel() }
    }

    func abort(timedOut: Bool = false) {
        let task = state.withLock { state in
            state.aborted = true
            if timedOut { state.timedOut = true }
            return state.task
        }
        task?.cancel()
    }

    var aborted: Bool { state.withLock { $0.aborted } }

    /// The request outlasted timeout_max.
    var timedOut: Bool { state.withLock { $0.timedOut } }
}

/// The certificates of a printer's CA file (printhost_cafile), which HTTPS
/// trusts instead of the system's, as CertificateFactory reads them: PEM
/// blocks, or the file's DER.
final class TrustAnchors: @unchecked Sendable {
    let certificates: [SecCertificate]

    private init(_ certificates: [SecCertificate]) {
        self.certificates = certificates
    }

    static func read(_ file: File) throws -> TrustAnchors {
        let data = try file.readBytes()
        let text = String(decoding: data, as: UTF8.self)
        var blocks: [Data] = []
        if text.contains("-----BEGIN CERTIFICATE-----") {
            for part in text.components(separatedBy: "-----BEGIN CERTIFICATE-----").dropFirst() {
                guard let end = part.range(of: "-----END CERTIFICATE-----") else { throw IOException("Could not parse certificate") }
                let base64 = part[..<end.lowerBound].filter { !$0.isWhitespace }
                guard let der = Data(base64Encoded: String(base64)) else { throw IOException("Could not parse certificate") }
                blocks.append(der)
            }
        } else if !data.isEmpty {
            blocks.append(data)
        }
        let certificates = try blocks.map { block in
            guard let certificate = SecCertificateCreateWithData(nil, block as CFData) else { throw IOException("Could not parse certificate") }
            return certificate
        }
        return TrustAnchors(certificates)
    }

    /// The host's chain checked against these certificates alone, its name included.
    func evaluate(_ trust: SecTrust) -> Bool {
        SecTrustSetAnchorCertificates(trust, certificates as CFArray)
        SecTrustSetAnchorCertificatesOnly(trust, true)
        return SecTrustEvaluateWithError(trust, nil)
    }
}

/// The exception java.net throws where URLSession fails with [error].
func javaException(_ error: any Error) -> any Error {
    guard let error = error as? URLError else { return error }
    switch error.code {
    case .timedOut: return SocketTimeoutException(error.localizedDescription)
    case .cannotFindHost, .dnsLookupFailed: return UnknownHostException(error.failingURL?.host() ?? error.localizedDescription)
    case .networkConnectionLost: return SocketException("Connection reset")
    case .cancelled: return IOException("Canceled")
    default: return IOException(error.localizedDescription)
    }
}

/// RFC 2617 digest, which libcurl does for OrcaSlicer (CURLAUTH_DIGEST): the
/// answer to a challenge, or null when the host asks for something else than
/// MD5. Only the qop values curl itself sends are answered.
func digestHeader(challenge: String, method: String, path: String, auth: HttpAuth, cnonce: String = randomUUID().take(16)) -> String? {
    let parts = challenge.removePrefix("Digest ").removePrefix("digest ").splitParameters()
    guard let realm = parts["realm"], let nonce = parts["nonce"] else { return nil }
    let algorithm = parts["algorithm"]?.uppercased() ?? "MD5"
    if algorithm != "MD5" { return nil }
    let qop = parts["qop"]?.components(separatedBy: ",").map { $0.trim() }.first { $0 == "auth" }
    let ha1 = md5Hex("\(auth.user):\(realm):\(auth.password)")
    let ha2 = md5Hex("\(method):\(path)")
    let nc = "00000001"
    let response = if let qop { md5Hex("\(ha1):\(nonce):\(nc):\(cnonce):\(qop):\(ha2)") } else { md5Hex("\(ha1):\(nonce):\(ha2)") }
    var header = "Digest username=\"\(auth.user)\", realm=\"\(realm)\", nonce=\"\(nonce)\", uri=\"\(path)\", response=\"\(response)\""
    if let opaque = parts["opaque"] { header += ", opaque=\"\(opaque)\"" }
    if let qop { header += ", qop=\(qop), nc=\(nc), cnonce=\"\(cnonce)\"" }
    return header
}

extension String {
    /// The comma-separated name="value" pairs of a challenge.
    fileprivate func splitParameters() -> [String: String] {
        let units = Array(utf16)
        func indexOf(_ unit: Character, _ from: Int) -> Int {
            let target = UInt16(unit.asciiValue ?? 0)
            var at = max(from, 0)
            while at < units.count {
                if units[at] == target { return at }
                at += 1
            }
            return -1
        }
        func text(_ from: Int, _ to: Int) -> String { String(decoding: units[from..<to], as: UTF16.self) }
        var values: [String: String] = [:]
        var index = 0
        while index < units.count {
            let equals = indexOf("=", index)
            if equals < 0 { break }
            let name = text(index, equals).trim().lowercased()
            var value: String
            if equals + 1 < units.count && units[equals + 1] == UInt16(UInt8(ascii: "\"")) {
                let end = indexOf("\"", equals + 2)
                if end < 0 { break }
                value = text(equals + 2, end)
                let comma = indexOf(",", end)
                index = comma + 1 > 0 ? comma + 1 : units.count
            } else {
                let comma = indexOf(",", equals + 1)
                let end = comma >= 0 ? comma : units.count
                value = text(equals + 1, end).trim()
                index = end + 1
            }
            values[name] = value
        }
        return values
    }
}
