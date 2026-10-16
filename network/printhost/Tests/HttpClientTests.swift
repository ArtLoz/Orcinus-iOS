// Port of :network:printhost HttpClientTest.kt of the Android version.

import CoreModel
import Foundation
@testable import NetworkPrintHost
import Testing

@Suite struct HttpClientTests {
    @Test(.timeLimit(.minutes(1))) func aCancelledRequestIsAbortedInsteadOfWaitingForTheAnswer() async throws {
        // A server that takes the request and keeps it, as 3DPrinterOS's login_with_token does.
        let server = try HoldingServer()
        defer { server.release() }
        let client = UrlConnectionHttpClient()
        let request = Task {
            await client.sendBytes(url: "http://127.0.0.1:\(server.port)/wait", method: "POST", headers: [:], body: Data("token=t".utf8))
        }
        try await Task.sleep(for: .milliseconds(300))
        let started = nanoTime()
        // The cancel waits for the request's task, which the closed connection frees at once.
        request.cancel()
        _ = await request.value
        #expect(nanoTime() - started < 5_000_000_000)
    }

    @Test func aFileGoesOutWithItsLengthNotInChunksAsCurlSendsIt() async throws {
        let requests = try serve { _ in Reply(200, "{}") }
        let file = try gcode(200_000)
        defer {
            requests.stop()
            file.delete()
        }
        let client = UrlConnectionHttpClient()
        _ = try await client.postMultipart(
            url: requests.url("api/files/local"),
            headers: [:],
            fields: ["print": "false", "path": ""],
            fileField: "file",
            fileName: "plate.gcode",
            file: file
        ).get()
        _ = try await client.sendFile(url: requests.url("api/v1/files/local/plate.gcode"), method: "PUT", headers: [:], file: file).get()

        let received = requests.received
        try #require(received.count == 2)
        let (form, put) = (received[0], received[1])
        // The form: its whole size known in advance, the file whole inside it.
        #expect(form.headers["Transfer-encoding"] == nil)
        #expect(form.headers["Content-length"] == String(form.body.count))
        #expect(String(decoding: form.body, as: UTF8.self).contains(try file.readText()))
        // set_put_body(): CURLOPT_INFILESIZE, the file's size.
        #expect(put.headers["Transfer-encoding"] == nil)
        #expect(put.headers["Content-length"] == String(file.length()))
        #expect(put.body == (try file.readBytes()))
    }

    @Test func aDigestLoginProbesWithAnEmptyBodyBeforeTheFileGoesAsCurlDoes() async throws {
        let requests = try serve { request in
            if request.headers["Authorization"] == nil {
                return Reply(401, headers: [("WWW-Authenticate", #"Digest realm="Printer API", nonce="abc123", qop="auth""#)])
            }
            return Reply(201)
        }
        let file = try gcode(100_000)
        defer {
            requests.stop()
            file.delete()
        }

        let answer = try await UrlConnectionHttpClient().sendFileAnswer(
            url: requests.url("api/v1/files/usb/plate.gcode"),
            method: "PUT",
            headers: [:],
            file: file,
            onProgress: nil,
            auth: HttpAuth(user: "maker", password: "secret")
        ).get()

        #expect(answer.status == 201)
        let received = requests.received
        try #require(received.count == 2, "\(received.map { "\($0.method) \($0.path) \($0.headers) \($0.body.count)" })")
        let (probe, upload) = (received[0], received[1])
        #expect(probe.body.isEmpty)
        #expect(probe.headers["Authorization"] == nil)
        #expect((upload.headers["Authorization"] ?? "").hasPrefix("Digest username=\"maker\""))
        #expect((upload.headers["Authorization"] ?? "").contains("uri=\"/api/v1/files/usb/plate.gcode\""))
        #expect(upload.body.count == Int(file.length()))
    }

    @Test func aHostThatAsksForNoLoginIsSentTheWholeRequestAfterTheProbe() async throws {
        let requests = try serve { _ in Reply(200, "ok") }
        let file = try gcode(1_000)
        defer {
            requests.stop()
            file.delete()
        }
        _ = try await UrlConnectionHttpClient().sendFile(
            url: requests.url("upload"),
            method: "PUT",
            headers: [:],
            file: file,
            onProgress: nil,
            auth: HttpAuth(user: "maker", password: "secret")
        ).get()
        #expect(requests.received.map(\.body.count) == [0, 1_000])
    }

    @Test func anAnswerThatIsNotASuccessIsFormatErrorsStatusAndBody() async throws {
        let requests = try serve { _ in Reply(409, "File exists") }
        defer { requests.stop() }
        let failure = await UrlConnectionHttpClient().get(url: requests.url("api/version"), headers: [:]).exceptionOrNull()
        #expect(failure?.message == "HTTP 409: File exists")
        #expect(formatError(try #require(failure)) == [OrcaText(msgid: "HTTP 409: File exists")])
    }

    @Test(.timeLimit(.minutes(1))) func aRequestThatOutlastsTimeoutMaxIsAbortedWithCurlsTimeout() async throws {
        // A host that takes the request and never answers.
        let server = try HoldingServer()
        defer { server.release() }
        let started = nanoTime()
        let failure = await UrlConnectionHttpClient().withTimeouts(connectMillis: UrlConnectionHttpClient.defaultTimeoutConnectMillis, maxMillis: 500)
            .get(url: "http://127.0.0.1:\(server.port)/info", headers: [:]).exceptionOrNull()
        #expect(nanoTime() - started < 5_000_000_000)
        #expect(failure is SocketTimeoutException)
        #expect(formatError(try #require(failure)) == [OrcaText(msgid: timedOut)])
    }

    /// An HTTP server on this machine whose every request [handle] answers.
    private func serve(_ handle: @escaping @Sendable (Received) -> Reply) throws -> LoopbackHttpServer {
        try LoopbackHttpServer(handle)
    }

    private func gcode(_ size: Int) throws -> File {
        let file = try File.createTempFile("orcinus", ".gcode")
        var text = ""
        while text.utf8.count < size { text += "G1 X\(text.utf8.count % 200) Y0\n" }
        try file.writeText(String(text.prefix(size)))
        return file
    }
}
