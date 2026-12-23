// Port of :storage:api ObjCompanions.kt of the Android version.

import CoreModel
import Foundation

/// iOS: what [ObjCompanions.fromZip] reads of java.util.zip.ZipFile, which
/// Foundation has no counterpart of: the archive's entries, and one of them
/// unzipped into a file. StorageApple's reader of ZIP archives is one.
public protocol ZipFile {
    associatedtype Entry: ZipEntry

    var entries: [Entry] { get }

    /// getInputStream(entry) copied into [output].
    func copy(_ entry: Entry, to output: FileHandle) throws
}

/// iOS: java.util.zip.ZipEntry of a [ZipFile].
public protocol ZipEntry {
    var name: String { get }
    var isDirectory: Bool { get }
}

/// The files an OBJ file names beside it: the MTL files of its "mtllib"
/// statements, which load_obj() looks for in the OBJ file's folder, and the
/// texture of every material of theirs ("map_Kd"), which
/// obj_to_textured_mesh() looks for there too, a name at a time without
/// regard to case. The desktop app finds them on the disk; Android gives the
/// app the one document the user picked, and the app brings them beside its
/// copy of the OBJ file itself, from a folder the user grants or from the
/// archive the file came in.
public enum ObjCompanions {
    /// Writes the file at [path] from the OBJ file's folder, a name a folder, to [target] when it finds it.
    public typealias Fetch = (_ path: [String], _ target: URL) throws -> Void

    /// Brings the files the OBJ file [obj] names beside it: each MTL file that
    /// is not there, then each texture of the MTL files there that is not, is
    /// asked of [fetch] with its path from the OBJ file's folder, a name a
    /// folder, and the file it is to be copied to, which [fetch] writes when
    /// it finds it. Answers the names of the files still missing, as the
    /// files give them, with no name twice.
    public static func complete(_ obj: URL, _ fetch: Fetch) throws -> [String] {
        let folder = obj.deletingLastPathComponent()
        var missing = LinkedHashSet<String>()
        let libraries = try reading(obj, materialLibraries)
        for library in LinkedHashSet(libraries) {
            guard let path = materialPath(library) else { continue }
            // load_obj(): dir + "/" + mtl_name, which must exist as it is named.
            let target = file(folder, path)
            if !isFile(target) { fetchQuietly(fetch, path, target) }
            if !isFile(target) {
                missing.insert(library)
                continue
            }
            guard let textures = try? reading(target, textures) else { continue }
            for texture in LinkedHashSet(textures) {
                guard let texturePath = texturePath(texture) else { continue }
                if resolve(folder, texturePath) != nil { continue }
                fetchQuietly(fetch, texturePath, file(folder, texturePath))
                if resolve(folder, texturePath) == nil { missing.insert(texture) }
            }
        }
        return Array(missing)
    }

    /// The fetch of [complete] for the OBJ file at [objEntry] of [zip]: a
    /// file named beside it is the entry at that path from the entry's folder,
    /// found a name at a time as [resolve] finds a file.
    public static func fromZip<Zip: ZipFile>(_ zip: Zip, _ objEntry: String) -> Fetch {
        let entries = LinkedHashMap(zip.entries.filter { !$0.isDirectory }.map { ($0.name.replacingOccurrences(of: "\\", with: "/"), $0) })
        let base = objEntry.replacingOccurrences(of: "\\", with: "/").components(separatedBy: "/").dropLast().filter { !$0.isEmpty }
        return { path, target in
            guard let name = match(entries.keys, base + path), let entry = entries[name] else { return }
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: target)
            let output = try FileHandle(forWritingTo: target)
            defer { try? output.close() }
            try zip.copy(entry, to: output)
        }
    }

    /// The path of an MTL file an OBJ file names, a name a folder, from the
    /// OBJ file's folder; null for an absolute one, which is not the
    /// document's neighbour, or one that leaves the folder.
    public static func materialPath(_ name: String) -> [String]? { relative(name.components(separatedBy: "/")) }

    /// The path of a texture an MTL file names from the OBJ file's folder,
    /// with Windows' separators too (portable_path_copy()); null for an
    /// absolute one, which the device has not, or one that leaves the folder.
    public static func texturePath(_ name: String) -> [String]? {
        let portable = name.replacingOccurrences(of: "\\", with: "/")
        // looks_like_windows_absolute_path()
        let start = Array(portable.prefix(3))
        if start.count == 3 && start[0].isLetter && start[1] == ":" && start[2] == "/" { return nil }
        return relative(portable.components(separatedBy: "/"))
    }

    private static func relative(_ parts: [String]) -> [String]? {
        if parts.first?.isEmpty == true && parts.count > 1 { return nil }
        var path: [String] = []
        for part in parts {
            switch part {
            case "", ".": break
            case "..": if path.isEmpty { return nil } else { path.removeLast() }
            default: path.append(part)
            }
        }
        return path.isEmpty ? nil : path
    }

    /// resolve_existing_relative_path_case_insensitive(): the file at [path]
    /// from [folder], each name the one of that name or, failing it, the only
    /// one of that name without regard to case (find_child_case_insensitive());
    /// null when there is none.
    public static func resolve(_ folder: URL, _ path: [String]) -> URL? {
        var current = folder
        for part in path {
            let exact = file(current, [part])
            if FileManager.default.fileExists(atPath: exact.path(percentEncoded: false)) {
                current = exact
            } else {
                let lower = part.asciiLowercase()
                let names = (try? FileManager.default.contentsOfDirectory(atPath: current.path(percentEncoded: false))) ?? []
                let same = names.filter { $0.asciiLowercase() == lower }
                guard same.count == 1 else { return nil }
                current = file(current, same)
            }
        }
        return isFile(current) ? current : nil
    }

    /// [resolve] among [names], the paths of an archive's files.
    private static func match(_ names: LinkedHashSet<String>, _ path: [String]) -> String? {
        let wanted = path.joined(separator: "/")
        if names.contains(wanted) { return wanted }
        let lower = wanted.asciiLowercase()
        let same = names.filter { $0.asciiLowercase() == lower }
        return same.count == 1 ? same.first : nil
    }

    /// ObjParser::objparse()'s "mtllib" statements: the rest of the line
    /// after the keyword and the blanks that follow it, as it is.
    public static func materialLibraries(_ obj: InputStream) throws -> [String] {
        var libraries: [String] = []
        try forEachLine(obj, "m") { line in
            if let library = line.value(after: mtllib) { libraries.append(library) }
        }
        return libraries
    }

    /// ObjParser::mtlparse(): the "map_Kd" of every material ("newmtl") the
    /// MTL file defines, by mtl_parse_texture_name(), a material defined anew
    /// taking the place of the one before; the materials without one name none.
    public static func textures(_ mtl: InputStream) throws -> [String] {
        var textures = LinkedHashMap<String, String>()
        var material: String?
        try forEachLine(mtl, "n", "m") { line in
            if let name = line.value(after: newmtl) {
                material = name
                textures.removeValue(forKey: name)
                textures[name] = ""
            } else if let value = line.value(after: mapKd), let name = material, textures[name] != nil {
                textures[name] = textureName(value)
            }
        }
        return textures.values.filter { !$0.isEmpty }
    }

    /// mtl_parse_texture_name(): the texture after the options of a "map_Kd"
    /// statement (-o, -s and -t with up to three numbers, -mm with two
    /// arguments, -bm, -boost, -texres, -clamp, -blendu, -blendv, -cc,
    /// -imfchan and -type with one); the whole value when an option is not
    /// one of them or lacks its arguments.
    public static func textureName(_ value: String) -> String {
        // Kotlin's indices of a string, which count its characters one by one.
        let value = Array(value.unicodeScalars)
        let original = skipBlanks(value, 0)
        var current = original
        while current < value.count && value[current] == "-" {
            let end = skipToken(value, current)
            let option = String(value[current..<end])
            current = end
            if option == "-o" || option == "-s" || option == "-t" {
                var skipped = 0
                while skipped < 3 {
                    guard let next = skipNumber(value, current) else { break }
                    current = next
                    skipped += 1
                }
                if skipped == 0 { return trimBlanks(value[original...]) }
                continue
            }
            let arguments = switch option {
            case "-mm": 2
            case "-bm", "-boost", "-texres", "-clamp", "-blendu", "-blendv", "-cc", "-imfchan", "-type": 1
            default: -1
            }
            if arguments < 0 { return trimBlanks(value[original...]) }
            // mtl_skip_required_tokens()
            for _ in 0..<arguments {
                current = skipBlanks(value, current)
                if current >= value.count { return trimBlanks(value[original...]) }
                current = skipToken(value, current)
            }
            current = skipBlanks(value, current)
        }
        return trimBlanks(value[current...])
    }

    /// mtl_is_space()
    private static func isBlank(_ char: Unicode.Scalar) -> Bool { char == " " || char == "\t" || char == "\r" }

    private static func skipBlanks(_ value: [Unicode.Scalar], _ from: Int) -> Int {
        var at = from
        while at < value.count && isBlank(value[at]) { at += 1 }
        return at
    }

    private static func skipToken(_ value: [Unicode.Scalar], _ from: Int) -> Int {
        var at = from
        while at < value.count && !isBlank(value[at]) { at += 1 }
        return at
    }

    private static func trimBlanks(_ value: ArraySlice<Unicode.Scalar>) -> String {
        guard let first = value.firstIndex(where: { !isBlank($0) }), let last = value.lastIndex(where: { !isBlank($0) }) else { return "" }
        return String(value[first...last])
    }

    /// mtl_skip_numeric_token(): a token strtod() reads whole, and the blanks after it; null for another.
    private static func skipNumber(_ value: [Unicode.Scalar], _ from: Int) -> Int? {
        let begin = skipBlanks(value, from)
        if begin >= value.count { return nil }
        let end = skipToken(value, begin)
        if String(value[begin..<end]).wholeMatch(of: cNumber) == nil { return nil }
        return skipBlanks(value, end)
    }

    /// The lines of [input] that end with '\r' or '\n', the blanks before
    /// them left out, as objparse() and mtlparse() split the file: a last line
    /// without an end is not read. Only the lines that start with one of
    /// [first] are decoded, as UTF-8, and handed to [action].
    private static func forEachLine(_ input: InputStream, _ first: Unicode.Scalar..., action: (String) -> Void) throws {
        // A Java stream reads once it is made, a Foundation stream once it is opened.
        if input.streamStatus == .notOpen { input.open() }
        let first = first.map { UInt8(ascii: $0) }
        var buffer = [UInt8](repeating: 0, count: 1 << 16)
        var line: [UInt8] = []
        var start = true
        var wanted = false
        while true {
            let read = input.read(&buffer, maxLength: buffer.count)
            if read < 0 { throw input.streamError ?? CocoaError(.fileReadUnknown) }
            if read == 0 { return }
            for index in 0..<read {
                let byte = buffer[index]
                if byte == UInt8(ascii: "\r") || byte == UInt8(ascii: "\n") {
                    if wanted { action(String(decoding: line, as: UTF8.self)) }
                    line.removeAll(keepingCapacity: true)
                    start = true
                    wanted = false
                } else if start {
                    if byte != UInt8(ascii: " ") && byte != UInt8(ascii: "\t") {
                        start = false
                        wanted = first.contains(byte)
                        if wanted { line.append(byte) }
                    }
                } else if wanted {
                    line.append(byte)
                }
            }
        }
    }

    private static func fetchQuietly(_ fetch: Fetch, _ path: [String], _ target: URL) {
        do {
            try fetch(path, target)
        } catch {
            try? FileManager.default.removeItem(at: target)
        }
    }

    private static let mtllib = "mtllib"
    private static let newmtl = "newmtl"
    private static let mapKd = "map_Kd"

    /// What strtod() reads whole: a decimal or hexadecimal number, an infinity or a NaN.
    // Computed rather than stored as in Kotlin: Regex is not Sendable.
    private static var cNumber: Regex<Substring> {
        #/[+\-]?(?:(?:\d+\.?\d*|\.\d+)(?:[eE][+\-]?\d+)?|0[xX](?:[0-9a-fA-F]+\.?[0-9a-fA-F]*|\.[0-9a-fA-F]+)(?:[pP][+\-]?\d+)?|[iI][nN][fF](?:[iI][nN][iI][tT][yY])?|[nN][aA][nN](?:\([0-9A-Za-z_]*\))?)/#
    }

    // java.io.File's parts.

    /// File(folder, path.joinToString("/"))
    private static func file(_ folder: URL, _ path: [String]) -> URL {
        path.reduce(folder) { $0.appending(path: $1, directoryHint: .notDirectory) }
    }

    /// File.isFile
    private static func isFile(_ file: URL) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: file.path(percentEncoded: false), isDirectory: &directory) && !directory.boolValue
    }

    /// file.inputStream().buffered().use(read)
    private static func reading(_ file: URL, _ read: (InputStream) throws -> [String]) throws -> [String] {
        guard let stream = InputStream(url: file) else { throw CocoaError(.fileNoSuchFile) }
        stream.open()
        defer { stream.close() }
        return try read(stream)
    }
}

private extension String {
    init(_ scalars: some Sequence<Unicode.Scalar>) {
        var view = UnicodeScalarView()
        view.append(contentsOf: scalars)
        self.init(view)
    }

    /// line.substring(KEYWORD.length).trimStart(' ', '\t') of a line that starts with [keyword]; null for another.
    func value(after keyword: String) -> String? {
        guard unicodeScalars.starts(with: keyword.unicodeScalars) else { return nil }
        return String(unicodeScalars.dropFirst(keyword.unicodeScalars.count).drop { $0 == " " || $0 == "\t" })
    }

    /// ascii_lower_copy()
    func asciiLowercase() -> String {
        String(unicodeScalars.map { ("A"..."Z").contains($0) ? Unicode.Scalar($0.value + 0x20)! : $0 })
    }
}
