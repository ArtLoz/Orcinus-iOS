// iOS: what java.io, java.net, java.time and Kotlin's standard library give
// the Android version's :network:printhost and Swift does not, under their
// Java and Kotlin names, so that the ports read as their Kotlin does.

import CoreModel
import CryptoKit
import Foundation
import Synchronization

/// java.io.File: a path, with the operations the hosts use on it. What Java
/// reports with a Boolean or a 0 is reported alike: a file that is gone has
/// the length 0 and is no file.
public struct File: Hashable, Sendable, CustomStringConvertible {
    public let path: String

    public init(_ path: String) {
        self.path = path
    }

    /// The file a file URL names.
    public init(_ url: URL) {
        self.init(url.path(percentEncoded: false))
    }

    public var url: URL { URL(filePath: path) }

    /// getName(): the last name of the path.
    public var name: String { path.substringAfterLast("/") }

    /// Kotlin's File.extension: what follows the last dot of the name, "" without one.
    public var `extension`: String { name.substringAfterLast(".", "") }

    public var description: String { path }

    public func exists() -> Bool { status() != nil }

    public var isFile: Bool { status().map { $0.st_mode & S_IFMT == S_IFREG } ?? false }

    /// The size in bytes; 0 for a file that is gone.
    public func length() -> Int64 { status().map { Int64($0.st_size) } ?? 0 }

    /// A file, or an empty directory, goes.
    @discardableResult
    public func delete() -> Bool { remove(path) == 0 }

    /// rename(2), which replaces a file at [destination].
    public func renameTo(_ destination: File) -> Bool { rename(path, destination.path) == 0 }

    /// Kotlin's readBytes().
    public func readBytes() throws -> Data { try Data(contentsOf: url) }

    /// Kotlin's readText(): UTF-8, a malformed byte read as U+FFFD.
    public func readText() throws -> String { String(decoding: try readBytes(), as: UTF8.self) }

    /// Kotlin's writeText(): the file made or emptied, then the text in UTF-8.
    public func writeText(_ text: String) throws { try writeBytes(Data(text.utf8)) }

    /// Kotlin's writeBytes(): the file made or emptied, then the bytes.
    public func writeBytes(_ bytes: Data) throws { try bytes.write(to: url) }

    /// File.createTempFile(): a new empty file in the temporary directory, named [prefix], digits and [suffix].
    public static func createTempFile(_ prefix: String, _ suffix: String) throws -> File {
        while true {
            let path = NSTemporaryDirectory() + prefix + String(UInt64.random(in: 0..<UInt64.max)) + suffix
            let descriptor = open(path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
            if descriptor >= 0 {
                close(descriptor)
                return File(path)
            }
            if errno != EEXIST { throw IOException(String(cString: strerror(errno))) }
        }
    }

    private func status() -> stat? {
        var information = stat()
        return stat(path, &information) == 0 ? information : nil
    }
}

/// java.lang.Throwable: what every failure the hosts report says, its message.
protocol Throwable: Error {
    var message: String? { get }
}

extension Error {
    /// Throwable.message of a failure: a platform's own error says its description.
    var message: String? {
        if let throwable = self as? any Throwable { return throwable.message }
        if let failure = self as? IllegalStateException { return failure.message }
        return localizedDescription
    }
}

/// java.io.IOException: an exchange with the printer, the cloud or a file that failed, and why.
struct IOException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// java.net.SocketTimeoutException: the printer took longer than it was given.
struct SocketTimeoutException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// java.net.UnknownHostException: the printer's address could not be resolved.
struct UnknownHostException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// java.net.SocketException: the connection broke ("Connection reset").
struct SocketException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// java.lang.IllegalArgumentException.
struct IllegalArgumentException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// java.lang.UnsupportedOperationException.
struct UnsupportedOperationException: Throwable, LocalizedError {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var errorDescription: String? { message }
}

extension Result {
    /// Kotlin's getOrNull().
    func getOrNull() -> Success? {
        if case .success(let value) = self { value } else { nil }
    }

    /// Kotlin's exceptionOrNull().
    func exceptionOrNull() -> Failure? {
        if case .failure(let error) = self { error } else { nil }
    }

    var isSuccess: Bool { getOrNull() != nil }

    var isFailure: Bool { !isSuccess }

    /// Kotlin's fold().
    func fold<R>(onSuccess: (Success) throws -> R, onFailure: (Failure) throws -> R) rethrows -> R {
        switch self {
        case .success(let value): try onSuccess(value)
        case .failure(let error): try onFailure(error)
        }
    }
}

extension Optional where Wrapped == String {
    /// Kotlin's orEmpty().
    var orEmpty: String { self ?? "" }
}

extension String {
    /// Kotlin's substringAfterLast(delimiter, missing): what follows the last [delimiter], or [missing] without one.
    func substringAfterLast(_ delimiter: Character, _ missing: String? = nil) -> String {
        guard let index = lastIndex(of: delimiter) else { return missing ?? self }
        return String(self[self.index(after: index)...])
    }

    /// Kotlin's substringAfter(delimiter): what follows the first [delimiter], or the whole string without one.
    func substringAfter(_ delimiter: String) -> String {
        guard let range = range(of: delimiter) else { return self }
        return String(self[range.upperBound...])
    }

    /// Kotlin's substringBefore(delimiter): what precedes the first [delimiter], or the whole string without one.
    func substringBefore(_ delimiter: Character) -> String {
        guard let index = firstIndex(of: delimiter) else { return self }
        return String(self[..<index])
    }

    /// Kotlin's removePrefix().
    func removePrefix(_ prefix: String) -> String {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : self
    }

    /// Kotlin's lastIndexOf(char): its UTF-16 index, -1 without one.
    func lastIndexOf(_ character: Character) -> Int {
        guard let index = lastIndex(of: character) else { return -1 }
        return utf16.distance(from: utf16.startIndex, to: index)
    }

    /// Kotlin's contains(other, ignoreCase = true).
    func containsIgnoringCase(_ other: String) -> Bool {
        other.isEmpty || range(of: other, options: .caseInsensitive) != nil
    }
}

/// java.net.URLEncoder.encode(text, UTF_8): a form value, a space as "+", every
/// byte but ASCII letters, digits and ".-*_" as %XX.
func urlEncoderEncode(_ text: String) -> String {
    var encoded = ""
    for byte in text.utf8 {
        switch byte {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "*"), UInt8(ascii: "_"):
            encoded.unicodeScalars.append(Unicode.Scalar(byte))
        case UInt8(ascii: " "):
            encoded += "+"
        default:
            encoded += String(format: "%%%02X", byte)
        }
    }
    return encoded
}

/// java.net.URLDecoder.decode(text, UTF_8): "+" as a space, every run of %XX as
/// the UTF-8 it encodes; a malformed escape is an IllegalArgumentException.
func urlDecoderDecode(_ text: String) throws -> String {
    var decoded = ""
    let units = Array(text.unicodeScalars)
    var index = 0
    while index < units.count {
        let scalar = units[index]
        if scalar == "+" {
            decoded += " "
            index += 1
        } else if scalar == "%" {
            var bytes: [UInt8] = []
            while index < units.count && units[index] == "%" {
                guard index + 2 < units.count else {
                    throw IllegalArgumentException("URLDecoder: Incomplete trailing escape (%) pattern")
                }
                // Integer.parseInt(…, 16), which takes a sign too.
                guard let byte = UInt8(String(String.UnicodeScalarView(units[(index + 1)...(index + 2)])), radix: 16) else {
                    throw IllegalArgumentException("URLDecoder: Illegal hex characters in escape (%) pattern")
                }
                bytes.append(byte)
                index += 3
            }
            decoded += String(decoding: bytes, as: UTF8.self)
        } else {
            decoded.unicodeScalars.append(scalar)
            index += 1
        }
    }
    return decoded
}

/// Kotlin's Char + Int ('A' + 2 is 'C'), as text; "?" past what a character can be.
func charPlus(_ base: Unicode.Scalar, _ offset: Int) -> String {
    let code = Int(base.value) + offset
    guard code >= 0, code <= 0xFFFF, let scalar = Unicode.Scalar(UInt32(code)) else { return "?" }
    return String(Character(scalar))
}

/// MessageDigest MD5 of the UTF-8 [text], in lower-case hex.
func md5Hex(_ text: String) -> String { hex(Insecure.MD5.hash(data: Data(text.utf8))) }

/// The lower-case hex of a digest's bytes ("%02x").
func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
    digest.map { String(format: "%02x", $0) }.joined()
}

/// UUID.randomUUID().toString(): Java writes it in lower case.
func randomUUID() -> String { UUID().uuidString.lowercased() }

/// System.currentTimeMillis().
func currentTimeMillis() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) }

/// System.nanoTime(): a clock that only goes forward.
func nanoTime() -> Int64 { Int64(DispatchTime.now().uptimeNanoseconds) }

/// kotlinx's delay(): false when the task was cancelled meanwhile, where
/// Kotlin's throws CancellationException. No pause returns at once.
func delay(_ millis: Int64) async -> Bool {
    if millis <= 0 { return true }
    do {
        try await Task.sleep(for: .milliseconds(millis))
        return true
    } catch {
        return false
    }
}

/// Whether the work a blocking thread does was cancelled, as Kotlin's ensureActive() asks.
final class CancelFlag: Sendable {
    private let flag = Mutex(false)

    var isCancelled: Bool { flag.withLock { $0 } }

    func cancel() { flag.withLock { $0 = true } }
}

/// withContext(Dispatchers.IO) for work that blocks (sockets, polls): [work]
/// runs on a thread of its own, and is told through the flag once the task
/// is cancelled.
func onIoThread<T: Sendable>(_ work: @escaping @Sendable (CancelFlag) -> T) async -> T {
    let flag = CancelFlag()
    return await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: work(flag))
            }
        }
    } onCancel: {
        flag.cancel()
    }
}

/// java.time.LocalDateTime: a date and time of the device's time zone.
struct LocalDateTime: Hashable, Sendable {
    var year: Int
    var monthValue: Int
    var dayOfMonth: Int
    var hour: Int
    var minute: Int
    var second: Int

    /// LocalDateTime.now()
    static func now() -> LocalDateTime {
        let parts = Calendar(identifier: .gregorian).dateComponents(in: .current, from: Date())
        return LocalDateTime(
            year: parts.year ?? 1970,
            monthValue: parts.month ?? 1,
            dayOfMonth: parts.day ?? 1,
            hour: parts.hour ?? 0,
            minute: parts.minute ?? 0,
            second: parts.second ?? 0
        )
    }

    /// LocalDateTime.of()
    static func of(_ year: Int, _ month: Int, _ dayOfMonth: Int, _ hour: Int, _ minute: Int, _ second: Int) -> LocalDateTime {
        LocalDateTime(year: year, monthValue: month, dayOfMonth: dayOfMonth, hour: hour, minute: minute, second: second)
    }
}
