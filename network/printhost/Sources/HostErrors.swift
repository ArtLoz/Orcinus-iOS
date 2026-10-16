// Port of :network:printhost HostErrors.kt of the Android version.

import CoreModel
import Foundation

/// PrintHost::format_error(): what a request that failed says. An answer with
/// an HTTP status is "HTTP <status>: <body>", untranslated; a request that got
/// no answer is curl's error, of which a timeout, a host that cannot be
/// resolved and a reset connection are worded for the user.
func formatError(_ error: any Error) -> [OrcaText] {
    if let error = error as? HttpStatusException { return [OrcaText(msgid: "HTTP \(error.status): \(error.body)")] }
    // curl:Timeout was reached
    if error is SocketTimeoutException { return [OrcaText(msgid: timedOut)] }
    // curl:Couldn't resolve host name
    if error is UnknownHostException { return [OrcaText(msgid: unresolved)] }
    // Connection was reset
    if error is SocketException && error.message.orEmpty.containsIgnoringCase("reset") { return [OrcaText(msgid: interrupted)] }
    return [OrcaText(msgid: error.message ?? noAnswer)]
}

/// format_error(body, error, 0) of a request that did not fail: [msgid] as it is.
func orcaError(_ msgid: String, _ args: String...) -> [OrcaText] { [OrcaText(msgid: msgid, args: args)] }

func uploadFailure(_ text: [OrcaText]) -> PrintHostUploadOutcome { .failure(.init(message: english(text), text: text)) }

func uploadFailure(_ error: any Error) -> PrintHostUploadOutcome { uploadFailure(formatError(error)) }

func testFailure(_ text: [OrcaText]) -> PrintHostTestOutcome { .failure(.init(message: english(text), text: text)) }

func testFailure(_ error: any Error) -> PrintHostTestOutcome { testFailure(formatError(error)) }

extension PrintHostTestOutcome.Failure {
    func asUpload() -> PrintHostUploadOutcome { .failure(.init(message: message, text: text)) }
}

/// Orca's texts as the desktop shows them untranslated: each msgid with its %s and %1% filled.
func english(_ text: [OrcaText]) -> String {
    text.map { part in
        var next = 0
        let filled = part.msgid.replacing(placeholder) { match -> String in
            if match.output.0 == "%%" { return "%" }
            if let position = match.output.1 {
                return part.args.getOrNull((Int(position) ?? 0) - 1) ?? ""
            }
            defer { next += 1 }
            return part.args.getOrNull(next) ?? ""
        }
        return part.args.isEmpty ? part.msgid : filled
    }.joined()
}

/// %%, %1% or %s and %d. asciiOnlyDigits(): \d of Kotlin's (Java's) Regex is [0-9].
nonisolated(unsafe) private let placeholder = #/%%|%(\d+)%|%[sd]/#.asciiOnlyDigits()

/// format_error()'s three worded curl errors.
let timedOut =
    "Connection timed out. Please check if the printer and computer network are functioning properly, and confirm that they are on the same network."
let unresolved = "The Hostname/IP/URL could not be parsed, please check it and try again."
let interrupted = "File/data transfer interrupted. Please check the printer and network, then try it again."

/// The app's own words for a request that failed without saying why.
let noAnswer = "The printer did not answer"
