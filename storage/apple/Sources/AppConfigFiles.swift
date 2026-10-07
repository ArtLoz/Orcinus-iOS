// Port of :storage:android AppConfigFiles.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI

/// Configuration documents of the user, which the engine reads and writes as
/// plain files: a picked document is copied into the app, and the files an
/// export wrote are copied into the folder the user picked. A folder that
/// already holds a file of the same name keeps it, and the new one arrives
/// beside it, named as the system names a copy beside one of the same name
/// ("name 2.ext").
public final class AppConfigFiles: ConfigFiles {
    private let directory: File
    private let bookmarks: DocumentBookmarks

    public init(directories: AppDirectories) {
        directory = File(directories.noBackup, "configs")
        bookmarks = DocumentBookmarks.shared(in: directories)
    }

    public func copyIn(reference: ExternalDocumentReference) async -> String? {
        let copied = try? bookmarks.reading(reference) { url -> String? in
            let destination = File(directory, toSafeFileName(documentName(url)))
            do {
                directory.mkdirs()
                let input = try FileHandle(forReadingFrom: url)
                defer { try? input.close() }
                let output = try destination.outputStream()
                defer { try? output.close() }
                try copyStream(from: input, to: output)
            } catch {
                return nil
            }
            return destination.absolutePath
        }
        return copied ?? nil
    }

    public func exportDirectory() -> String {
        directory.mkdirs()
        return directory.absolutePath
    }

    public func copyOut(files: [String], folder: ExternalDocumentReference) async -> Int {
        let written = try? bookmarks.accessing(folder) { parent -> Int in
            var written = 0
            for path in files {
                let source = File(path)
                if !source.exists() { continue }
                // DocumentsContract.createDocument(): the file under its own name, whole.
                guard let document = createUniqueFile(in: parent, name: source.name) else { continue }
                do {
                    try DocumentBookmarks.coordinateWriting(document) { url in
                        let input = try source.inputStream()
                        defer { try? input.close() }
                        let output = try File.openForWriting(url.path(percentEncoded: false), flags: O_WRONLY | O_TRUNC)
                        defer { try? output.close() }
                        try copyStream(from: input, to: output)
                    }
                } catch {
                    continue
                }
                written += 1
            }
            return written
        }
        return written ?? 0
    }

    // mimeTypeOf(): the type a document is created with, which makes Android's
    // provider keep the name whole; a file of iOS is made under its name as it is.

    /// The document's own name, which the preset keeps.
    private func documentName(_ url: URL) -> String {
        displayNameOf(url) ?? Self.defaultName
    }

    /// Keeps the document's name, without what a file name cannot hold.
    private func toSafeFileName(_ name: String) -> String {
        // Kotlin maps the name's UTF-16 units: half of a surrogate pair is no letter.
        let units = name.utf16.map { unit -> UInt16 in
            guard let scalar = Unicode.Scalar(unit) else { return Self.underscore }
            let character = Character(scalar)
            return Self.isLetterOrDigit(scalar) || Self.allowedNameChars.contains(character) ? unit : Self.underscore
        }
        return String(decoding: units, as: UTF16.self).ifBlank(Self.defaultName)
    }

    /// Character.isLetterOrDigit() of Java: a letter of any case or kind, or a decimal digit.
    private static func isLetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber:
            true
        default:
            false
        }
    }

    private static let defaultName = "config.json"
    private static let allowedNameChars: Set<Character> = [".", "-", "_", " ", "@", "(", ")"]
    private static let underscore = UInt16(UInt8(ascii: "_"))
}

/// A new empty file named [name] in [directory], or, while the name is taken,
/// "name 2.ext", "name 3.ext" and so on, as the system names a copy beside a
/// file of the same name; nil when none could be made.
func createUniqueFile(in directory: URL, name: String) -> URL? {
    let base = (name as NSString).deletingPathExtension
    let pathExtension = (name as NSString).pathExtension
    for number in 1...maxNumberedNames {
        let candidate: String
        if number == 1 {
            candidate = name
        } else {
            candidate = pathExtension.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(pathExtension)"
        }
        let file = directory.appending(path: candidate)
        do {
            try DocumentBookmarks.coordinateWriting(file) { url in
                try Data().write(to: url, options: .withoutOverwriting)
            }
            return file
        } catch CocoaError.fileWriteFileExists {
            continue
        } catch {
            return nil
        }
    }
    return nil
}

/// How many numbered names a new file tries before it gives up.
private let maxNumberedNames = 10_000
