// iOS: the files of a drop, which the Android version reads from the drop's
// ClipData (PlaterDropTarget in PrepareScreen.kt): each item's content URI,
// readable while the activity holds the drop's permissions.

import Foundation
import UniformTypeIdentifiers

/// The files another app drags onto a view, as the Android version takes the
/// URIs of a drop's items: the file of each item that has one, the items
/// without one left out.
///
/// iOS: a drop hands over item providers rather than URIs. The app that drags
/// a file may let it be read where it lies, as the Files app does, and then
/// the provider gives the file itself, which the app keeps its access to while
/// it runs; otherwise the provider gives a copy that is gone once it has been
/// handed over, which is copied into the app's temporary files under its own
/// name. A provider of a file URL alone, as another window of the app or a Mac
/// gives, gives that URL.
public enum DroppedFiles {
    /// The type of the items a drop of files takes: any data, which the open
    /// files sort by their names, as the Android drop target takes every item
    /// (shouldStartDragAndDrop = { true }) and load_files() picks by extension.
    public static let types: [UTType] = [.data]

    /// The items of a drop, which a task of the view loads after the drop:
    /// NSItemProvider loads in the background and answers on any queue.
    public struct Items: @unchecked Sendable {
        fileprivate let providers: [NSItemProvider]

        public init(_ providers: [NSItemProvider]) {
            self.providers = providers
        }
    }

    /// The files of `providers`, in their order.
    public static func load(_ providers: [NSItemProvider]) async -> [URL] {
        await load(Items(providers))
    }

    /// The files of the drop's `items`, in their order.
    public static func load(_ items: Items) async -> [URL] {
        var files: [URL] = []
        for provider in items.providers {
            if let file = await load(provider) { files.append(file) }
        }
        return files
    }

    /// The file of one item, nil for an item that has none.
    private static func load(_ provider: NSItemProvider) async -> URL? {
        // Text dragged out of a field, which a ClipData item holds without a URI:
        // a provider would write it into a file it calls "text".
        if provider.suggestedName == nil && provider.registeredContentTypes.contains(.utf8PlainText)
            && provider.registeredContentTypesForOpenInPlace.isEmpty { return nil }
        let inPlace = provider.registeredContentTypes(conformingTo: .data, openInPlace: true)
        let types = inPlace + provider.registeredContentTypes(conformingTo: .data, openInPlace: false).filter { !inPlace.contains($0) }
        // A file URL is the reference of a file, not its content.
        for type in types where !type.conforms(to: .url) {
            if let file = await loadFile(provider, type) { return file }
        }
        if provider.canLoadObject(ofClass: URL.self), let url = await loadURL(provider), url.isFileURL { return url }
        return nil
    }

    /// The item's file of `type`: the file itself where it may be read in place, else a copy of it.
    private static func loadFile(_ provider: NSItemProvider, _ type: UTType) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadInPlaceFileRepresentation(forTypeIdentifier: type.identifier) { url, inPlace, _ in
                guard let url else {
                    continuation.resume(returning: nil)
                    return
                }
                // The copy is removed once this returns.
                continuation.resume(returning: inPlace ? url : keepCopy(of: url))
            }
        }
    }

    private static func loadURL(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
        }
    }

    /// A copy of `file` that stays: under its own name, which the open files go
    /// by, in a folder of its own among the app's temporary files.
    private static func keepCopy(of file: URL) -> URL? {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "Dropped", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let copy = folder.appending(path: file.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: file, to: copy)
            return copy
        } catch {
            return nil
        }
    }
}

extension NSItemProvider {
    /// The types the item gives a file of that conform to `type`, of those it
    /// lets be opened in place or of all, in the order the item lists them.
    fileprivate func registeredContentTypes(conformingTo type: UTType, openInPlace: Bool) -> [UTType] {
        (openInPlace ? registeredContentTypesForOpenInPlace : registeredContentTypes).filter { $0.conforms(to: type) }
    }
}
