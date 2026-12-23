import CoreModel
import Foundation
import Testing

/// The engine ports OrcaSlicer's settings tabs by hand, keeping the statements
/// of their build functions. This test reads the pinned Tab.cpp and the port and
/// compares what they lay out, so an OrcaSlicer update that adds a page, a group
/// or a setting fails here instead of silently hiding it from the app.
///
/// The Android version's TabPortTest. Its sources are found from the checkout
/// the engine's tests find: the OrcaSlicer submodule and the facade the app
/// shares with the Android version (upstream/android).
struct TabPortTests {
    private let upstream: String
    private let adapter: URL

    init() throws {
        let repository = NativeSlicerEngineTests.repository
        upstream = try String(contentsOf: repository.appending(path: "upstream/OrcaSlicer/src/slic3r/GUI/Tab.cpp"), encoding: .utf8)
        adapter = repository.appending(path: "upstream/android/slicing/native/src/main/cpp", directoryHint: .isDirectory)
    }

    @Test func theProcessTabIsLaidOutAsTabPrintDoes() throws {
        try assertLayoutMatches("void TabPrint::build()", "tab_print.cpp", "void TabPrint::build()")
    }

    @Test func theFilamentTabIsLaidOutAsTabFilamentDoes() throws {
        try assertLayoutMatches("void TabFilament::build()", "tab_filament.cpp", "void TabFilament::build()")
        try assertLayoutMatches(
            "void TabFilament::add_filament_overrides_page()",
            "tab_filament.cpp",
            "void TabFilament::add_filament_overrides_page()"
        )
    }

    @Test func thePrinterTabIsLaidOutAsTabPrinterDoes() throws {
        try assertLayoutMatches("void TabPrinter::build_fff()", "tab_printer.cpp", "void TabPrinter::build_fff()")
        try assertLayoutMatches("PageShp TabPrinter::build_kinematics_page()", "tab_printer.cpp", "PageShp TabPrinter::build_kinematics_page()")
        try assertLayoutMatches(
            "void TabPrinter::build_unregular_pages(bool from_initial_build/* = false*/)",
            "tab_printer.cpp",
            "void TabPrinter::build_unregular_pages(const bool from_initial_build)"
        )
    }

    private func assertLayoutMatches(_ upstreamSignature: String, _ portFile: String, _ portSignature: String) throws {
        let expected = try layoutOf(functionBody(upstream, upstreamSignature)).filter { !Self.notPorted.contains($0) }
        let actual = try layoutOf(functionBody(String(contentsOf: adapter.appending(path: portFile), encoding: .utf8), portSignature)).filter { !Self.widgetOptions.contains($0) }
        try #require(!expected.isEmpty, "\(upstreamSignature) lays out nothing")
        try #require(expected == actual, "The port of \(upstreamSignature) differs from OrcaSlicer's")
    }

    /// The body of the function whose definition starts with [signature], without its braces.
    private func functionBody(_ source: String, _ signature: String) throws -> String {
        // Kotlin's String indices: UTF-16 code units.
        let source = Array(source.utf16)
        let start = Self.indexOf(source, signature, 0)
        guard start >= 0 else { throw TabPortFailure("\(signature) is not in the source") }
        let open = Self.indexOf(source, "{", start + signature.utf16.count)
        var depth = 0
        var index = open
        while index >= 0 && index < source.count {
            switch source[index] {
            case Self.openBrace: depth += 1
            case Self.closeBrace:
                depth -= 1
                if depth == 0 { return String(decoding: source[(open + 1)..<index], as: UTF16.self) }
            default: break
            }
            index += 1
        }
        throw TabPortFailure("The body of \(signature) does not end")
    }

    /// What the statements of a build function lay out, in order: the pages,
    /// the option groups, and the settings their lines show. Comments and the
    /// code the desktop app needs for its controls are left out, since only the
    /// layout is ported.
    private func layoutOf(_ body: String) -> [String] {
        let code = withoutComments(body)
        let laidOut = code.matches(of: Self.layoutCalls).map { match in
            let argument = match.output.2
            let item = switch match.output.1 {
            case "add_options_page": "page \(argument)"
            case "new_optgroup": "group \(argument)"
            default: "option \(argument)"
            }
            return (match.range.lowerBound, item)
        }
        // The groups whose custom G-codes open EditGCodeDialog.
        let editable = code.matches(of: Self.editCustomGcode).map { ($0.range.lowerBound, "edit custom G-code") }
        // The settings a group appends in a loop over a list of their keys.
        let listed = code.matches(of: Self.literalLists).flatMap { list in
            list.output.1.matches(of: Self.literal)
                .map { String($0.output.1) }
                .filter { $0.wholeMatch(of: Self.settingKey) != nil }
                .map { (list.range.lowerBound, "option \($0)") }
        }
        return (laidOut + editable + listed).stableSorted { $0.0 }.map(\.1)
    }

    private func withoutComments(_ body: String) -> String {
        let body = Array(body.utf16)
        var code: [UInt16] = []
        var index = 0
        while index < body.count {
            if Self.startsWith(body, "//", index) {
                let end = Self.indexOf(body, "\n", index)
                index = end < 0 ? body.count : end
            } else if Self.startsWith(body, "/*", index) {
                let end = Self.indexOf(body, "*/", index)
                index = end < 0 ? body.count : end + 2
            } else if body[index] == Self.quote {
                var end = index + 1
                while end < body.count && body[end] != Self.quote {
                    if body[end] == Self.backslash { end += 1 }
                    end += 1
                }
                code.append(contentsOf: body[index..<min(end + 1, body.count)])
                index = end + 1
            } else {
                code.append(body[index])
                index += 1
            }
        }
        return String(decoding: code, as: UTF16.self)
    }

    /// Kotlin's indexOf(): where [text] starts in [source] from [start] on, -1 when it does not.
    private static func indexOf(_ source: [UInt16], _ text: String, _ start: Int) -> Int {
        var index = start
        while index + text.utf16.count <= source.count {
            if startsWith(source, text, index) { return index }
            index += 1
        }
        return -1
    }

    /// Kotlin's startsWith(prefix, startIndex).
    private static func startsWith(_ source: [UInt16], _ prefix: String, _ index: Int) -> Bool {
        index + prefix.utf16.count <= source.count && source[index..<(index + prefix.utf16.count)].elementsEqual(prefix.utf16)
    }

    /// What the port leaves out on purpose: the settings of OrcaSlicer's
    /// Python plugins, which the app does not run (slicing pipeline and
    /// printer connection plugins, and their configuration overrides).
    private static let notPorted: Set<String> = [
        "group Slicing Pipeline Plugin",
        "option slicing_pipeline_plugin",
        "group Plugin Configuration",
        "option print_plugin_config_overrides",
        "option filament_plugin_config_overrides",
        "option printer_plugin_config_overrides",
        "option printer_agent",
    ]

    /// What the port adds to a line whose widget reads and writes settings
    /// itself: TabPrinter's "Modes" (IMEXModesCtrl) has no option upstream,
    /// while the app's editor gets the modes table as the line's options.
    private static let widgetOptions: Set<String> = [
        "option imex_mode_names",
        "option imex_mode_active_tools",
        "option imex_mode_gcodes",
    ]

    private static let openBrace = UInt16(UInt8(ascii: "{"))
    private static let closeBrace = UInt16(UInt8(ascii: "}"))
    private static let quote = UInt16(UInt8(ascii: "\""))
    private static let backslash = UInt16(UInt8(ascii: "\\"))

    // The Kotlin companion's patterns, computed rather than stored: Regex is not
    // Sendable. Java's patterns match by code points with ASCII classes.

    /// The calls that lay a tab out; OrcaSlicer marks its texts for
    /// translation with L(), which the port drops since the engine passes
    /// them untranslated.
    private static var layoutCalls: Regex<(Substring, Substring, Substring)> {
        #/(add_options_page|new_optgroup|append_single_option_line|get_option|create_line_with_widget)\((?:optgroup(?:\.get\(\))?,\s*)?(?:L\(|L)?"([^"]*)"/#
            .matchingSemantics(.unicodeScalar).asciiOnlyCharacterClasses()
    }

    /// A group given the edit button of its custom G-codes: upstream assigns
    /// the function that opens the dialog, the port a flag.
    private static var editCustomGcode: Regex<Substring> {
        #/optgroup->edit_custom_gcode\s*=/#.matchingSemantics(.unicodeScalar).asciiOnlyCharacterClasses()
    }

    /// A list of settings keys, which a loop appends to a group.
    private static var literalLists: Regex<(Substring, Substring)> {
        #/\{\s*("(?:[^"\\]|\\.)*"(?:\s*,\s*"(?:[^"\\]|\\.)*")*)\s*,?\s*}/#.matchingSemantics(.unicodeScalar).asciiOnlyCharacterClasses()
    }

    private static var literal: Regex<(Substring, Substring)> {
        #/"((?:[^"\\]|\\.)*)"/#.matchingSemantics(.unicodeScalar).asciiOnlyCharacterClasses()
    }

    /// A settings key, which the labels and the wiki paths of a line never look like.
    private static var settingKey: Regex<Substring> {
        #/[a-z][a-z0-9_]*/#.matchingSemantics(.unicodeScalar).asciiOnlyCharacterClasses()
    }
}

/// Kotlin's check() and error() failing: the test fails with the message.
private struct TabPortFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
