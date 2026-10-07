// Port of :core:model ArchiveModels.kt of the Android version.

/// A file of a ZIP archive: its path in the archive and its unzipped size, which tell files of the same path apart.
public struct ArchiveEntry: Hashable, Sendable {
    public var path: String
    public var size: Int64

    public init(path: String, size: Int64) {
        self.path = path
        self.size = size
    }
}

/// FileArchiveDialog ("Archive preview") over the archive [name]: the files of
/// the archive it offers, the model and project files, by their paths, and
/// those it starts with picked — all of them when it offers only one.
public struct ArchivePreview: Hashable, Sendable {
    public var name: String
    public var entries: [ArchiveEntry]
    public var picked: [ArchiveEntry]

    public init(name: String, entries: [ArchiveEntry], picked: [ArchiveEntry]) {
        self.name = name
        self.entries = entries
        self.picked = picked
    }
}
