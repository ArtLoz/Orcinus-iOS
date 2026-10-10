// Port of :feature:device ElegooPageBridge.kt of the Android version.

import CoreConcurrency
import CoreModel
import Foundation
import WebKit

/// OrcaSlicer's ElegooPrinterWebViewHandler: what Elegoo's LAN page asks of
/// the app over window.wx — open a link in the browser, pick a file, upload it
/// to the printer (stored only, with progress events), tell the printer's
/// serial number. Answers go to the page's HandleStudio(), or to
/// window.postMessage when it has none. A message without a method the handler
/// knows is left alone, as the desktop leaves it.
///
/// iOS: WebKit hands the page's messages over on the main thread, where the
/// bridge works, while Android's JavaBridge thread calls the Kotlin one; the
/// answers go out as Kotlin's View.post() sends them, queued on the main
/// thread in their order, from whichever thread gave them.
@MainActor
internal final class ElegooPageBridge {
    private let webView: @MainActor @Sendable () -> WKWebView?
    private let scope: AppScope
    private let openUrl: @MainActor (String) -> Void
    /// The system's file picker: the path of a copy of the picked file, or null when none was picked.
    private let pickFile: @MainActor (_ onPicked: @escaping @MainActor @Sendable (String?) -> Void) -> Void
    private let serialNumber: @MainActor () async -> String
    private let upload: @MainActor (_ path: String, _ onProgress: @escaping @Sendable (Float) -> Void) async -> PrintHostUploadOutcome

    /// Kotlin's AtomicBoolean, which the JavaBridge thread sets and the main
    /// thread clears; both happen on the main thread here.
    private var uploading = false

    init(
        webView: @escaping @MainActor @Sendable () -> WKWebView?,
        scope: AppScope,
        openUrl: @escaping @MainActor (String) -> Void,
        pickFile: @escaping @MainActor (_ onPicked: @escaping @MainActor @Sendable (String?) -> Void) -> Void,
        serialNumber: @escaping @MainActor () async -> String,
        upload: @escaping @MainActor (_ path: String, _ onProgress: @escaping @Sendable (Float) -> Void) async -> PrintHostUploadOutcome
    ) {
        self.webView = webView
        self.scope = scope
        self.openUrl = openUrl
        self.pickFile = pickFile
        self.serialNumber = serialNumber
        self.upload = upload
    }

    /// on_script_message()
    func postMessage(_ message: String) {
        guard let root = (try? JSONSerialization.jsonObject(with: Data(message.utf8))) as? [String: Any] else { return }
        let id = optString(root, "id")
        var method = optString(root, "method")
        var params = root["params"] as? [String: Any] ?? [:]
        if method.isEmpty {
            method = optString(root, "command")
            if params.isEmpty, let data = root["data"] as? [String: Any] { params = data }
        }
        switch method {
        case "open", "common_openurl":
            let url = optString(params, "url").ifEmpty(optString(root, "url"))
            if !url.isEmpty { openUrl(url) }
            if !id.isEmpty { respond(id, method, 0, "success") }
        case "upload_file":
            uploadFile(id, method, params)
        case "open_file_dialog":
            pickFile { path in
                var files = JSONArray()
                if let path { files.put(path) }
                self.respond(id, method, 0, "success", JSONObject().put("files", files))
            }
        case "get_sn":
            scope.launch { @MainActor in
                // The panel waits ten seconds at most: the known number only, no request.
                self.respond(id, method, 0, "success", JSONObject().put("sn", await self.serialNumber()))
            }
        default:
            break
        }
    }

    /// handle_upload_request(): one upload at a time, its progress as events, its end as the answer.
    private func uploadFile(_ id: String, _ method: String, _ params: [String: Any]) {
        // compareAndSet(false, true)
        if uploading {
            respond(id, method, 1, "Upload already in progress")
            return
        }
        uploading = true
        let path = optString(params, "filePath")
        if path.isEmpty {
            uploading = false
            respond(id, method, 1, "Missing filePath")
            return
        }
        let name = optString(params, "fileName").ifEmpty(fileName(path))
        let total = fileLength(path)
        scope.launch { @MainActor in
            let outcome = await self.upload(path) { part in
                let data = JSONObject().put("uploadedBytes", (part * Float(total)).toLong()).put("totalBytes", total)
                self.send("event", id, "upload_progress", 0, "", data)
            }
            self.uploading = false
            switch outcome {
            case .success:
                self.respond(
                    id,
                    method,
                    0,
                    "success",
                    JSONObject().put("success", true).put("filePath", path).put("fileName", name)
                )
            case .failure(let failure):
                self.respond(id, method, 1, failure.message.ifEmpty("Upload failed"))
            }
        }
    }

    private nonisolated func respond(_ id: String, _ method: String, _ code: Int, _ message: String, _ data: JSONObject = JSONObject()) {
        send("response", id, method, code, message, data)
    }

    /// send_ipc_message()
    private nonisolated func send(_ type: String, _ id: String, _ method: String, _ code: Int, _ message: String, _ data: JSONObject) {
        var body = JSONObject().put("type", type)
        if !id.isEmpty { body = body.put("id", id) }
        if !method.isEmpty { body = body.put("method", method) }
        body = body.put("data", data)
        if type == "response" {
            body = body.put("code", code)
            body = body.put("message", message)
        }
        let payload = body.toString()
        let script = "if (typeof HandleStudio === 'function') { HandleStudio(\(payload)); } else { window.postMessage(\(payload), '*'); }"
        let webView = self.webView
        // view.post { view.evaluateJavascript(script, null) }
        DispatchQueue.main.async {
            webView()?.evaluateJavaScript(script, completionHandler: nil)
        }
    }
}

/// JSONObject.optString(): the value as a text, "" without one.
private func optString(_ object: [String: Any], _ name: String) -> String {
    switch object[name] {
    case let text as String:
        return text
    case let number as NSNumber:
        return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue
    case is NSNull:
        return "null"
    case let value?:
        // An object or an array, as its JSON.
        return (try? JSONSerialization.data(withJSONObject: value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    case nil:
        return ""
    }
}

/// File(path).getName(): what follows the last "/", the slashes the path ends with left out.
private func fileName(_ path: String) -> String {
    var trimmed = Substring(path)
    while trimmed.count > 1, trimmed.hasSuffix("/") { trimmed = trimmed.dropLast() }
    return String(trimmed.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
}

/// File(path).length(): the size of the file, 0 when there is none.
private func fileLength(_ path: String) -> Int64 {
    ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.int64Value ?? 0
}

extension Float {
    /// Kotlin's Float.toLong(): toward zero, NaN as 0, and beyond Long its
    /// MIN_VALUE or MAX_VALUE, where Swift's Int64() traps.
    fileprivate func toLong() -> Int64 {
        if isNaN { return 0 }
        if self >= Float(Int64.max) { return .max }
        if self <= Float(Int64.min) { return .min }
        return Int64(self)
    }
}

/// A value of org.json's JSONObject as the bridge's answers hold them.
private enum JSONValue: Sendable {
    case string(String)
    case number(Int64)
    case boolean(Bool)
    case array(JSONArray)
    case object(JSONObject)

    /// JSONStringer's value(): a number as Long.toString() writes it, a text
    /// quoted with ", \ and / escaped and the control characters as escapes.
    func write(_ out: inout String) {
        switch self {
        case .string(let text):
            out += "\""
            for unit in text.unicodeScalars {
                switch unit {
                case "\"", "\\", "/": out += "\\" + String(unit)
                case "\t": out += "\\t"
                case "\u{8}": out += "\\b"
                case "\n": out += "\\n"
                case "\r": out += "\\r"
                case "\u{C}": out += "\\f"
                default:
                    if unit.value <= 0x1F {
                        out += String(format: "\\u%04x", unit.value)
                    } else {
                        out.unicodeScalars.append(unit)
                    }
                }
            }
            out += "\""
        case .number(let number):
            out += String(number)
        case .boolean(let value):
            out += value ? "true" : "false"
        case .array(let array):
            out += "["
            for (index, value) in array.values.enumerated() {
                if index > 0 { out += "," }
                value.write(&out)
            }
            out += "]"
        case .object(let object):
            out += "{"
            for (index, entry) in object.entries.enumerated() {
                if index > 0 { out += "," }
                JSONValue.string(entry.name).write(&out)
                out += ":"
                entry.value.write(&out)
            }
            out += "}"
        }
    }
}

/// org.json's JSONObject as the bridge builds its answers: its names in the
/// order they were put, as Android's keeps them, written by toString() as
/// Android writes them.
private struct JSONObject: Sendable {
    fileprivate var entries: [(name: String, value: JSONValue)] = []

    /// put(): the value under `name`, in the place of the one there before.
    func put(_ name: String, _ value: JSONValue) -> JSONObject {
        var object = self
        if let index = object.entries.firstIndex(where: { $0.name == name }) {
            object.entries[index].value = value
        } else {
            object.entries.append((name, value))
        }
        return object
    }

    func put(_ name: String, _ value: String) -> JSONObject { put(name, .string(value)) }

    func put(_ name: String, _ value: Int) -> JSONObject { put(name, .number(Int64(value))) }

    func put(_ name: String, _ value: Int64) -> JSONObject { put(name, .number(value)) }

    func put(_ name: String, _ value: Bool) -> JSONObject { put(name, .boolean(value)) }

    func put(_ name: String, _ value: JSONArray) -> JSONObject { put(name, .array(value)) }

    func put(_ name: String, _ value: JSONObject) -> JSONObject { put(name, .object(value)) }

    func toString() -> String {
        var out = ""
        JSONValue.object(self).write(&out)
        return out
    }
}

/// org.json's JSONArray of the paths open_file_dialog answers with.
private struct JSONArray: Sendable {
    fileprivate var values: [JSONValue] = []

    mutating func put(_ value: String) {
        values.append(.string(value))
    }
}
