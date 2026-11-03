// Port of :storage:android AppProjectInfoFiles.kt of the Android version.

import CoreGraphics
import CoreModel
import Foundation
import ImageIO
import StorageAPI
import UniformTypeIdentifiers

/// The project's information as the engine keeps it between a load and the
/// next save (keep_project_info() and restore_project_info() of
/// project_3mf.cpp): info.json with the model's designer, information and
/// profile, and the Auxiliaries folder, which the 3MF file carries as it is.
///
/// iOS: info.json is written with its keys in order, as the engine writes it,
/// where org.json keeps the order it read them in; the cover's pictures are
/// drawn with Core Graphics and written with ImageIO, as Android's Bitmap does.
public final class AppProjectInfoFiles: ProjectInfoFiles {
    private let bookmarks: DocumentBookmarks
    private let objects: File

    public init(directories: AppDirectories) {
        bookmarks = DocumentBookmarks.shared(in: directories)
        objects = File(File(directories.noBackup, "scene"), "objects")
    }

    public func newDirectory() -> ScenePath {
        let directory = File(objects, "project-\(randomUUID())")
        File(directory, Self.auxiliaries).mkdirs()
        return ScenePath(directory.absolutePath)
    }

    public func read(directory: ScenePath) -> ProjectInfo {
        let info = readJson(directory)
        let design = info["design_info"] as? JSONObject
        let model = info["model_info"] as? JSONObject
        let profile = info["profile_info"] as? JSONObject
        return ProjectInfo(
            designer: Self.optString(design, "Designer"),
            modelInfo: model != nil,
            modelName: Self.optString(model, "model_name"),
            license: Self.optString(model, "license"),
            description: Self.optString(model, "description"),
            coverFile: Self.optString(model, "cover_file"),
            origin: Self.optString(model, "origin"),
            copyrightAuthor: Self.copyrightAuthor(Self.optString(model, "copyright")),
            profileName: Self.optString(profile, "ProfileTile"),
            profileAuthor: Self.optString(profile, "ProfileUserName"),
            profileDescription: Self.optString(profile, "ProfileDescription"),
            profileCover: Self.optString(profile, "ProfileCover"),
            files: LinkedHashMap(AuxiliaryFolder.allCases.map { folder in (folder, filesOf(folderOf(directory, folder))) })
        )
    }

    public func setDesigner(directory: ScenePath, designer: String) {
        edit(directory) { info in
            var design = info["design_info"] as? JSONObject ?? [:]
            design["Designer"] = designer
            design["DesignerUserId"] = ""
            info["design_info"] = design
        }
    }

    public func setModelName(directory: ScenePath, name: String) {
        editModel(directory) { $0["model_name"] = name }
    }

    public func setLicense(directory: ScenePath, license: String) {
        editModel(directory) { $0["license"] = license }
    }

    public func setDescription(directory: ScenePath, description: String) {
        editModel(directory) { $0["description"] = description }
    }

    public func `import`(directory: ScenePath, folder: AuxiliaryFolder, document: ExternalDocumentReference) -> Bool {
        guard let uri = URL(string: document.value) else { return false }
        let imported = try? bookmarks.reading(document) { url -> Bool in
            let name = displayNameOf(url) ?? uri.lastPathComponent
            let target = folderOf(directory, folder)
            target.mkdirs()
            var file = File(target, name)
            if file.exists() {
                // The file's name with the time of day ("%T", its colons made underscores).
                let time = Self.timeOfDay()
                let substring = name.substringAfterLast(".", "")
                let fileExtension = substring.isEmpty ? "" : ".\(substring)"
                file = File(target, name.replacingOccurrences(of: fileExtension, with: "") + "_" + time + fileExtension)
            }
            let copied: Bool
            do {
                let input = try FileHandle(forReadingFrom: url)
                defer { try? input.close() }
                let output = try file.outputStream()
                defer { try? output.close() }
                try copyStream(from: input, to: output)
                copied = true
            } catch {
                copied = false
            }
            if !copied { file.delete() }
            return copied
        }
        return imported ?? false
    }

    public func rename(file: ScenePath, name: String) -> AuxiliaryRename {
        let old = File(file.value)
        if Self.unusableSymbols.contains(where: { name.contains($0) }) {
            return invalid(
                OrcaText(msgid: "Name is invalid;"),
                OrcaText(msgid: "%s", args: ["\n"]),
                OrcaText(msgid: "illegal characters:"),
                OrcaText(msgid: "%s", args: [" \(Self.unusableSymbols)"])
            )
        }
        if name.contains(Self.suffixModified) {
            return invalid(
                OrcaText(msgid: "Name is invalid;"),
                OrcaText(msgid: "%s", args: ["\n"]),
                OrcaText(msgid: "illegal suffix:"),
                OrcaText(msgid: "%s", args: ["\n\t\(Self.suffixModified)"])
            )
        }
        let substring = old.name.substringAfterLast(".", "")
        let fileExtension = substring.isEmpty ? "" : ".\(substring)"
        let renamed = old.parentFile.map { File($0, name + fileExtension) } ?? File(name + fileExtension)
        if renamed.exists() { return invalid(OrcaText(msgid: "The name \"%1%\" already exists.", args: [name])) }
        if name.isEmpty { return invalid(OrcaText(msgid: "The name is not allowed to be empty.")) }
        if name.hasPrefix(" ") { return invalid(OrcaText(msgid: "The name is not allowed to start with space character.")) }
        if name.hasSuffix(" ") { return invalid(OrcaText(msgid: "The name is not allowed to end with space character.")) }
        return old.renameTo(renamed) ? .renamed : invalid(OrcaText(msgid: "%s", args: [name]))
    }

    public func delete(directory: ScenePath, file: ScenePath) {
        let removed = File(file.value)
        removed.delete()
        var info = readJson(directory)
        guard var model = info["model_info"] as? JSONObject else { return }
        // A cover is the file of that name, whatever its folder.
        if Self.optString(model, "cover_file") == removed.name {
            for (picture, _) in Self.thumbnails { File(thumbnailsOf(directory), picture).delete() }
            model["cover_file"] = ""
            info["model_info"] = model
            writeJson(directory, info)
        }
    }

    public func setCover(directory: ScenePath, file: ScenePath) {
        let picture = File(file.value)
        editModel(directory) { $0["cover_file"] = picture.name }
        let thumbnails = thumbnailsOf(directory)
        thumbnails.mkdirs()
        // BitmapFactory.decodeFile(): the picture as it is stored, nil for no picture.
        guard let decoder = CGImageSourceCreateWithURL(picture.url as CFURL, nil),
              let source = CGImageSourceCreateImageAtIndex(decoder, 0, nil)
        else { return }
        for (name, size) in Self.thumbnails {
            guard let image = coverImage(source, size.width, size.height) else { continue }
            // Bitmap.compress(PNG, 100).
            guard let encoder = CGImageDestinationCreateWithURL(File(thumbnails, name).url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                continue
            }
            CGImageDestinationAddImage(encoder, image, nil)
            CGImageDestinationFinalize(encoder)
        }
    }

    /// generate_image() with GERNERATE_IMAGE_RESIZE: the picture scaled until
    /// it covers the whole size, then its middle.
    private func coverImage(_ source: CGImage, _ width: Int, _ height: Int) -> CGImage? {
        let factor = min(Float(source.height) / Float(height), Float(source.width) / Float(width))
        let targetWidth = Int(Float(source.width) / factor)
        let targetHeight = Int(Float(source.height) / factor)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        let left = (width - targetWidth) / 2
        let top = (height - targetHeight) / 2
        // Paint.FILTER_BITMAP_FLAG; Core Graphics counts rows from the bottom.
        image.interpolationQuality = .medium
        image.draw(source, in: CGRect(x: left, y: height - top - targetHeight, width: targetWidth, height: targetHeight))
        return image.makeImage()
    }

    private func editModel(_ directory: ScenePath, _ change: (inout JSONObject) -> Void) {
        edit(directory) { info in
            // ensure_model_info()
            var model = info["model_info"] as? JSONObject ?? [:]
            change(&model)
            info["model_info"] = model
        }
    }

    private func edit(_ directory: ScenePath, _ change: (inout JSONObject) -> Void) {
        var info = readJson(directory)
        change(&info)
        writeJson(directory, info)
    }

    private func readJson(_ directory: ScenePath) -> JSONObject {
        let file = File(File(directory.value), Self.infoFile)
        if !file.exists() { return [:] }
        guard let data = try? Data(contentsOf: file.url),
              let info = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject
        else { return [:] }
        return info
    }

    private func writeJson(_ directory: ScenePath, _ info: JSONObject) {
        File(directory.value).mkdirs()
        guard JSONSerialization.isValidJSONObject(info),
              let data = try? JSONSerialization.data(withJSONObject: info, options: [.sortedKeys])
        else { return }
        // iOS: written whole, by a rename, so a read never meets the file
        // emptied for its rewrite (Kotlin's writeText() truncates it first).
        try? data.write(to: File(File(directory.value), Self.infoFile).url, options: .atomic)
    }

    private func folderOf(_ directory: ScenePath, _ folder: AuxiliaryFolder) -> File {
        File(File(File(directory.value), Self.auxiliaries), folder.directory)
    }

    private func thumbnailsOf(_ directory: ScenePath) -> File {
        File(File(File(directory.value), Self.auxiliaries), ".thumbnails")
    }

    /// The files of a folder, which Reload() makes when it is missing.
    private func filesOf(_ folder: File) -> [AuxiliaryFile] {
        folder.mkdirs()
        return (folder.listFiles() ?? []).filter(\.isFile).stableSorted { $0.name.precedesInUTF16($1.name) }.map {
            AuxiliaryFile(path: ScenePath($0.absolutePath), name: $0.name, size: $0.length())
        }
    }

    private func invalid(_ message: OrcaText...) -> AuxiliaryRename {
        .invalid(AuxiliaryRename.Invalid(message: message))
    }

    /// org.json's JSONObject, as JSONSerialization reads it.
    private typealias JSONObject = [String: Any]

    private static let infoFile = "info.json"
    private static let auxiliaries = "Auxiliaries"

    /// unusable_symbols of AuFile::on_input_enter().
    private static let unusableSymbols = "<>[]:/\\|?*\""

    /// PresetCollection::get_suffix_modified()
    private static let suffixModified = " (modified)"

    /// The cover's pictures: _3MF_COVER_SIZE, PRINTER_THUMBNAIL_SMALL_SIZE and PRINTER_THUMBNAIL_MIDDLE_SIZE.
    private static let thumbnails: [(name: String, size: (width: Int, height: Int))] = [
        ("thumbnail_3mf.png", (240, 240)),
        ("thumbnail_small.png", (252, 188)),
        ("thumbnail_middle.png", (680, 680)),
    ]

    /// SimpleDateFormat("HH_mm_ss", Locale.ROOT) of now, in the device's time zone.
    private static func timeOfDay() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "HH_mm_ss"
        return format.string(from: Date())
    }

    /// JSONObject.optString(): the value as text, "" for none.
    private static func optString(_ object: JSONObject?, _ key: String) -> String {
        guard let value = object?[key] else { return "" }
        switch value {
        case let text as String:
            return text
        case is NSNull:
            return "null"
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
            return number.stringValue
        default:
            guard JSONSerialization.isValidJSONObject(value), let data = try? JSONSerialization.data(withJSONObject: value) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }
    }

    /// on_reload(): the author is the last "author" of the copyright's list.
    static func copyrightAuthor(_ copyright: String) -> String {
        if copyright.isEmpty { return "" }
        guard let list = (try? JSONSerialization.jsonObject(with: Data(copyright.utf8))) as? [Any] else { return "" }
        var author = ""
        for element in list {
            if let object = element as? JSONObject, object["author"] != nil { author = optString(object, "author") }
        }
        return author
    }
}
