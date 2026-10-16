// Port of :network:printhost SimplyPrint.kt of the Android version.

import CoreModel
import CryptoKit
import Foundation
import Synchronization

/// OrcaSlicer's SimplyPrint host (SimplyPrint.cpp): an account linked with
/// OAuth (PKCE, S256) through the browser, whose tokens are kept in
/// simplyprint_oauth.json ([credentials]); a refused token is refreshed once
/// and the call made again. The G-code goes up as a temporary file — in 100 MB
/// pieces when it is bigger — and SimplyPrint's panel is opened to import it.
final class SimplyPrint: Sendable {
    private let http: any HttpClient
    private let credentials: File?
    private let callbackPort: Int

    init(http: any HttpClient, credentials: File?, callbackPort: Int = SimplyPrint.callbackPort) {
        self.http = http
        self.credentials = credentials
        self.callbackPort = callbackPort
        tokenHttp = http.withTimeouts(connectMillis: Self.tokenTimeoutMillis, maxMillis: Self.tokenTimeoutMillis)
    }

    /// is_logged_in(): a credential is kept.
    func isLoggedIn() -> Bool { credential() != nil }

    /// log_out(): the credential file goes.
    func logOut() {
        credentials?.delete()
    }

    /// OAuthDialog: [openPage] opens the login page in the browser while the
    /// callback server waits for the browser to come back with the code
    /// (OAuthJob::process()), which is exchanged for the tokens.
    ///
    /// iOS: what the server throws — its port taken, the browser gone while it
    /// answers — is thrown on, as Kotlin's is.
    func login(_ openPage: @Sendable (String) -> Void) async throws -> CloudLoginOutcome {
        let verification = Self.randomHex()
        let state = Self.randomHex()
        let query = [
            ("client_id", Self.clientId),
            ("redirect_uri", Self.callbackUrl),
            ("scope", Self.clientScopes),
            ("response_type", Self.responseType),
            ("state", state),
            ("code_challenge", Self.codeChallenge(verification)),
            ("code_challenge_method", "S256"),
        ]
        var result: CloudLoginOutcome = .failure(.init(message: "Unknown error"))
        let server = OAuthCallbackServer(port: callbackPort)
        openPage("\(Self.urlBaseHome)/panel/oauth2/authorize?" + Self.urlEncode(query))
        try await server.serve { url in
            if !url.contains("/callback") {
                result = .failure(.init(message: ""))
                return OAuthCallbackServer.Reply(redirect: nil, done: true)
            }
            let code = OAuthCallbackServer.urlParam(url, "code")
            let returned = OAuthCallbackServer.urlParam(url, "state")
            if returned != state {
                result = .failure(.init(message: "The provided state is not correct."))
                return OAuthCallbackServer.Reply(redirect: Self.loginSuccess, done: true)
            }
            if code.isEmpty {
                result = .failure(
                    .init(
                        message: OAuthCallbackServer.urlParam(url, "error_code") == "user_denied"
                            ? "Please give the required permissions when authorizing this application."
                            : "Something unexpected happened when trying to log in, please try again."
                    )
                )
                return OAuthCallbackServer.Reply(redirect: Self.loginSuccess, done: true)
            }
            // Request the access token from the authorization server.
            let answer = await tokenHttp.postFields(
                url: Self.tokenUrl,
                headers: [:],
                fields: [
                    "client_id": Self.clientId,
                    "redirect_uri": Self.callbackUrl,
                    "grant_type": "authorization_code",
                    "code": code,
                    "code_verifier": verification,
                    "scope": Self.clientScopes,
                ]
            )
            switch Self.parseTokenResponse(answer) {
            case .success(let tokens):
                try save(tokens.access, tokens.refresh)
                result = .success
            case .failure(let error):
                result = .failure(.init(message: error.message.orEmpty))
            }
            return OAuthCallbackServer.Reply(redirect: Self.loginSuccess, done: true)
        }
        return result
    }

    /// test(): the token's info, which only answers a valid token.
    func test() async -> PrintHostTestOutcome {
        if credential() == nil { return .failure(.init(message: "")) }
        return await apiCall { token in
            await self.http.get(url: "\(Self.urlBaseApi)/oauth2/TokenInfo", headers: self.headers(token).merging(["Accept": "application/json"]))
        }.fold(
            onSuccess: { _ in .success(.init(description: "")) },
            onFailure: { _ in .failure(.init(message: "")) }
        )
    }

    /// upload(): a temporary upload, in pieces above 100 MB, then the panel that imports it.
    func upload(_ gcode: File, _ name: String, _ onProgress: HttpProgress?) async -> PrintHostUploadOutcome {
        if credential() == nil { return .failure(.init(message: "SimplyPrint account not linked. Go to Connect options to set it up.")) }
        return gcode.length() > Self.maxSingleUploadFileSize
            ? await chunkUpload(gcode, name, onProgress)
            : await tempUpload(gcode, nil, name, onProgress)
    }

    /// do_temp_upload(): the file, or the chunk id of a file sent in pieces,
    /// becomes a temporary file of the account, whose uuid the panel imports.
    private func tempUpload(_ gcode: File?, _ chunkId: String?, _ name: String, _ onProgress: HttpProgress?) async -> PrintHostUploadOutcome {
        let body: String
        switch await apiCall({ token in
            if let gcode {
                await self.http.postMultipart(
                    url: "\(Self.urlBaseHome)/api/files/TempUpload",
                    headers: self.headers(token),
                    fields: [:],
                    fileField: "file",
                    fileName: name,
                    file: gcode,
                    onProgress: onProgress
                )
            } else {
                await self.http.postFields(url: "\(Self.urlBaseHome)/api/files/TempUpload", headers: self.headers(token), fields: ["chunkId": chunkId ?? ""])
            }
        }) {
        case .success(let answer): body = answer
        case .failure(let error): return .failure(.init(message: error.message.orEmpty))
        }
        guard let uuid = ((Self.parse(body) as? JsonObject)?["uuid"] as? JsonPrimitive)?.content else {
            return .failure(.init(message: "Unknown error"))
        }
        // Launch external browser for file importing after uploading
        return .success(.init(path: name, openUrl: "\(Self.urlBaseHome)/panel?" + Self.urlEncode([("import", "tmp:\(uuid)"), ("filename", name)])))
    }

    /// do_chunk_upload(): pieces of just under 100 MB to ChunkReceive, the
    /// first one naming the file and answering the chunk id and a delete token,
    /// which throws the pieces away when a later step fails.
    private func chunkUpload(_ gcode: File, _ name: String, _ onProgress: HttpProgress?) async -> PrintHostUploadOutcome {
        let size = gcode.length()
        let count = Int((size + Self.chunkSize - 1) / Self.chunkSize)
        var chunkId = ""
        var deleteToken = ""
        func cleanUp() async {
            if chunkId.isEmpty { return }
            let query = Self.urlEncode([("id", chunkId), ("temp", "true"), ("delete", deleteToken)])
            _ = await apiCall { token in await self.http.get(url: "\(Self.chunkReceiveUrl)?\(query)", headers: self.headers(token)) }
        }
        for index in 0..<count {
            var query = [("i", String(index)), ("temp", "true")]
            if index == 0 {
                query += [("filename", name), ("chunks", String(count)), ("totalsize", String(size))]
            } else {
                query.append(("id", chunkId))
            }
            let offset = Int64(index) * Self.chunkSize
            let length = index == count - 1 ? size - offset : Self.chunkSize
            let piece: HttpProgress? = onProgress.map { report -> HttpProgress in { sent, _ in report(offset + sent, size) } }
            let encoded = Self.urlEncode(query)
            let body: String
            switch await apiCall({ token in
                await self.http.postMultipartPart(
                    url: "\(Self.chunkReceiveUrl)?" + encoded,
                    headers: self.headers(token),
                    fields: [:],
                    fileField: "file",
                    fileName: name,
                    file: gcode,
                    offset: offset,
                    length: length,
                    onProgress: piece
                )
            }) {
            case .success(let answer): body = answer
            case .failure(let error):
                await cleanUp()
                return .failure(.init(message: error.message.orEmpty))
            }
            if index == 0 {
                let answer = Self.parse(body) as? JsonObject
                guard let id = (answer?["id"] as? JsonPrimitive)?.longOrNull, let token = (answer?["delete_token"] as? JsonPrimitive)?.content else {
                    return .failure(.init(message: "Unknown error"))
                }
                chunkId = String(id)
                deleteToken = token
            }
        }
        let done = await tempUpload(nil, chunkId, name, onProgress)
        if case .failure = done { await cleanUp() }
        return done
    }

    /// do_api_call(): the call with the access token; a 401 refreshes the
    /// token (grant_type refresh_token), saves it and makes the call again.
    private func apiCall(_ call: @Sendable (_ token: String) async -> Result<String, any Error>) async -> Result<String, any Error> {
        guard let (access, refresh) = credential() else { return .failure(IllegalStateException("No SimplyPrint login")) }
        let first = await call(access)
        if (first.exceptionOrNull() as? HttpStatusException)?.status != Self.unauthorized { return first }
        let renewed: (access: String, refresh: String)
        switch Self.parseTokenResponse(
            await tokenHttp.postFields(
                url: Self.tokenUrl,
                headers: [:],
                fields: ["grant_type": "refresh_token", "client_id": Self.clientId, "refresh_token": refresh]
            )
        ) {
        case .success(let tokens): renewed = tokens
        case .failure(let error): return .failure(error)
        }
        // iOS: a login that cannot be written is not kept, where Kotlin's write throws on.
        try? save(renewed.access, renewed.refresh)
        return await call(renewed.access)
    }

    /// set_auth() and the plugin's user agent.
    private func headers(_ token: String) -> LinkedHashMap<String, String> {
        ["Authorization": "Bearer \(token)", "User-Agent": "SimplyPrint Orca Plugin"]
    }

    /// load_oauth_credential(): the access and refresh tokens, when both are kept.
    private func credential() -> (String, String)? {
        guard let file = credentials, file.isFile else { return nil }
        guard let root = Self.parse((try? file.readText()) ?? "") as? JsonObject else { return nil }
        guard let access = (root["access_token"] as? JsonPrimitive)?.content else { return nil }
        guard let refresh = (root["refresh_token"] as? JsonPrimitive)?.content else { return nil }
        return (access, refresh)
    }

    /// save_oauth_credential()
    private func save(_ access: String, _ refresh: String) throws {
        try credentials?.writeText(
            buildJsonObject {
                $0.put("access_token", access)
                $0.put("refresh_token", refresh)
            }.toString() + "\n"
        )
    }

    /// The token requests' own timeout of five seconds.
    private let tokenHttp: any HttpClient

    static let urlBaseHome = "https://simplyprint.io"
    static let urlBaseApi = "https://api.simplyprint.io"
    static let callbackPort = 21328
    static let callbackUrl = "http://localhost:21328/callback"
    static let responseType = "code"
    static let clientId = "simplyprintorcaslicer"
    static let clientScopes = "user.read files.temp_upload"
    static let tokenUrl = "\(urlBaseApi)/oauth2/Token"
    static let chunkReceiveUrl = "\(urlBaseApi)/0/files/ChunkReceive"
    static let loginSuccess = "\(urlBaseHome)/login-success"
    static let maxSingleUploadFileSize: Int64 = 100_000_000
    static let chunkSize: Int64 = maxSingleUploadFileSize - 1_000_000
    private static let tokenTimeoutMillis = 5_000
    private static let unauthorized = 401

    /// generate_verification_code(): 32 random bytes as hex.
    static func randomHex() -> String {
        var generator = SystemRandomNumberGenerator()
        return hex((0..<32).map { _ in UInt8.random(in: 0...255, using: &generator) })
    }

    /// sha256b64(): the URL-safe base64 of the code's SHA-256, without padding (RFC 7636).
    static func codeChallenge(_ verification: String) -> String {
        Data(SHA256.hash(data: Data(verification.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// url_encode(): key=value pairs, each part escaped as curl escapes it.
    static func urlEncode(_ query: [(String, String)]) -> String {
        query.map { key, value in value.isEmpty ? escape(key) : escape(key) + "=" + escape(value) }.joined(separator: "&")
    }

    /// Http::url_encode(): curl_easy_escape, which leaves letters, digits and -._~ alone.
    static func escape(_ text: String) -> String {
        urlEncoderEncode(text)
            .replacingOccurrences(of: "+", with: "%20")
            .replacingOccurrences(of: "*", with: "%2A")
            .replacingOccurrences(of: "%7E", with: "~")
    }

    /// OAuthJob::parse_token_response(): the access and refresh tokens, or why there are none.
    static func parseTokenResponse(_ answer: Result<String, any Error>) -> Result<(access: String, refresh: String), any Error> {
        let body = answer.getOrNull() ?? (answer.exceptionOrNull() as? HttpStatusException)?.body
        guard let root = parse(body ?? "") as? JsonObject else { return .failure(IllegalStateException("Unknown error")) }
        if answer.isFailure {
            let description = (root["error_description"] as? JsonPrimitive)?.content ?? "Unknown error"
            return .failure(IllegalStateException(description))
        }
        let access = (root["access_token"] as? JsonPrimitive)?.content
        let refresh = (root["refresh_token"] as? JsonPrimitive)?.content
        guard let access, let refresh else { return .failure(IllegalStateException("Unknown error")) }
        return .success((access, refresh))
    }

    private static func parse(_ body: String) -> JsonElement? { try? Json.parseToJsonElement(body) }
}
