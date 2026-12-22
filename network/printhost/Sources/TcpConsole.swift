// Port of :network:printhost TcpConsole.kt of the Android version.
//
// iOS: the console's socket is an NWConnection (Socket.swift).

import CoreModel
import Foundation

/// SerialMessage: a line of G-code the console sends and waits for "ok" to
/// ([command], which gets the line ending), or raw data it only writes
/// ([data]), such as the pieces of a file.
public struct SerialMessage: Hashable, Sendable {
    public var message: String
    public var type: MessageType

    public init(message: String, type: MessageType = .command) {
        self.message = message
        self.type = type
    }

    public enum MessageType: Hashable, Sendable, CaseIterable {
        case command
        case data
    }
}

/// What talks to the console of a printer's board, which keeps the hosts that use one testable.
public protocol ConsoleClient: Sendable {
    /// run_queue(): the messages in order, to [host]:[port], with a pause of
    /// [queueDelayMillis] before every one (set_tcp_queue_delay()); the error
    /// when the exchange failed. They are taken once, one at a time as they are
    /// sent, so a file's pieces can be read while it goes.
    func run(host: String, port: Int, messages: any Sequence<SerialMessage>, queueDelayMillis: Int64) async -> Result<Void, any Error>
}

public extension ConsoleClient {
    func run(host: String, port: Int, messages: any Sequence<SerialMessage>) async -> Result<Void, any Error> {
        await run(host: host, port: port, messages: messages, queueDelayMillis: 0)
    }
}

/// OrcaSlicer's TCPConsole: a telnet-like console of a printer's board, which
/// the MKS host sends its G-code to. Every command is written with the line
/// ending and answered with lines until one reads "ok"; data is only written.
/// The run fails at the first error, and on a command that goes unanswered.
public final class TcpConsole: ConsoleClient {
    private let newline: String
    private let doneString: String
    private let connectTimeoutMillis: Int
    private let readTimeoutMillis: Int

    public init(newline: String = "\n", doneString: String = "ok", connectTimeoutMillis: Int = 5_000, readTimeoutMillis: Int = 10_000) {
        self.newline = newline
        self.doneString = doneString
        self.connectTimeoutMillis = connectTimeoutMillis
        self.readTimeoutMillis = readTimeoutMillis
    }

    public func run(host: String, port: Int, messages: any Sequence<SerialMessage>, queueDelayMillis: Int64) async -> Result<Void, any Error> {
        do {
            let socket = try await Socket.connect(host: host, port: port, timeoutMillis: connectTimeoutMillis)
            defer { socket.close() }
            let input = ConsoleInput(socket, readTimeoutMillis, newline)
            for message in messages {
                if queueDelayMillis > 0 {
                    guard await delay(queueDelayMillis) else { return .failure(IOException("Canceled")) }
                }
                let sent = message.type == .command ? message.message + newline : message.message
                // ISO 8859-1: a character it has no byte for goes as "?".
                try await socket.write(sent.data(using: .isoLatin1, allowLossyConversion: true) ?? Data())
                if message.type == .command { try await waitDone(input) }
            }
            return .success(())
        } catch is SocketTimeoutException {
            return .failure(IOException(Self.timedOut))
        } catch let error as IllegalArgumentException {
            return .failure(IOException(error.message ?? "Invalid address"))
        } catch {
            return .failure(error)
        }
    }

    /// handle_read(): the lines the board answers, until the one that says it is done.
    private func waitDone(_ input: ConsoleInput) async throws {
        while true {
            guard let line = try await input.readLine() else { throw IOException("End of file") }
            if line.trim().lowercased() == doneString { return }
        }
    }

    /// boost::asio::error::timed_out's message.
    private static let timedOut = "Connection timed out"
}

/// The board's answer, read a byte at a time as the Kotlin reads its InputStream.
private final class ConsoleInput {
    private let socket: Socket
    private let timeoutMillis: Int
    private let newline: String
    private var buffer: [UInt8] = []
    private var ended = false

    init(_ socket: Socket, _ timeoutMillis: Int, _ newline: String) {
        self.socket = socket
        self.timeoutMillis = timeoutMillis
        self.newline = newline
    }

    /// The next byte, -1 at the end of the stream.
    private func read() async throws -> Int {
        while buffer.isEmpty {
            if ended { return -1 }
            guard let data = try await socket.read(timeoutMillis: timeoutMillis) else {
                ended = true
                return -1
            }
            buffer.append(contentsOf: data)
        }
        return Int(buffer.removeFirst())
    }

    /// async_read_until(newline): one line of the answer, without its ending.
    // By characters as Kotlin compares them: Swift's hasSuffix("\n") is false for "ok\r\n", whose last Character is "\r\n".
    func readLine() async throws -> String? {
        let ending = Array(newline.unicodeScalars)
        var line: [Unicode.Scalar] = []
        while true {
            let byte = try await read()
            if byte < 0 { return line.isEmpty ? nil : String(String.UnicodeScalarView(line)) }
            line.append(Unicode.Scalar(UInt8(byte)))
            if line.count >= ending.count && line.suffix(ending.count).elementsEqual(ending) {
                return String(String.UnicodeScalarView(line.dropLast(ending.count)))
            }
        }
    }
}
