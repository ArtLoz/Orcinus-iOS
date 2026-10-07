// Port of :core:model ProjectInfo.kt of the Android version.

import OrderedCollections

/// The folders of a project's auxiliary files (s_default_folders of
/// Auxiliary.cpp and ProjectPanel::Reload()), as the 3MF file keeps them under
/// Auxiliaries.
public enum AuxiliaryFolder: Hashable, Sendable, CaseIterable {
    case modelPictures
    case billOfMaterials
    case assemblyGuide
    case others
    case profilePictures

    public var directory: String {
        switch self {
        case .modelPictures: "Model Pictures"
        case .billOfMaterials: "Bill of Materials"
        case .assemblyGuide: "Assembly Guide"
        case .others: "Others"
        case .profilePictures: "Profile Pictures"
        }
    }
}

/// A file of a folder: where it is, its name, and its size in bytes.
public struct AuxiliaryFile: Hashable, Sendable {
    public var path: ScenePath
    public var name: String
    public var size: Int64

    public init(path: ScenePath, name: String, size: Int64) {
        self.path = path
        self.name = name
        self.size = size
    }
}

/// What a project holds besides its objects, as ProjectPanel::on_reload()
/// reads it from the model: the designer (ModelDesignInfo), the model's
/// information (ModelInfo: its name, licence, description, cover and upload
/// type), the profile's (ModelProfileInfo), and the auxiliary files by folder.
/// [modelInfo] says whether the model has its information at all
/// (Model::model_info), which the editor's fields read as empty without it.
public struct ProjectInfo: Hashable, Sendable {
    public var designer: String
    public var modelInfo: Bool
    public var modelName: String
    public var license: String
    public var description: String
    public var coverFile: String
    /// ModelInfo::origin, the upload type: "remix", "shared", or the model's own.
    public var origin: String
    /// The author the copyright (ModelInfo::copyright, a JSON list) names last.
    public var copyrightAuthor: String
    public var profileName: String
    public var profileAuthor: String
    public var profileDescription: String
    public var profileCover: String
    public var files: OrderedDictionary<AuxiliaryFolder, [AuxiliaryFile]>

    public init(
        designer: String = "",
        modelInfo: Bool = false,
        modelName: String = "",
        license: String = "",
        description: String = "",
        coverFile: String = "",
        origin: String = "",
        copyrightAuthor: String = "",
        profileName: String = "",
        profileAuthor: String = "",
        profileDescription: String = "",
        profileCover: String = "",
        files: OrderedDictionary<AuxiliaryFolder, [AuxiliaryFile]> = [:]
    ) {
        self.designer = designer
        self.modelInfo = modelInfo
        self.modelName = modelName
        self.license = license
        self.description = description
        self.coverFile = coverFile
        self.origin = origin
        self.copyrightAuthor = copyrightAuthor
        self.profileName = profileName
        self.profileAuthor = profileAuthor
        self.profileDescription = profileDescription
        self.profileCover = profileCover
        self.files = files
    }

    /// on_reload(): the model's author is the copyright's, or else the designer.
    public var author: String { copyrightAuthor.isEmpty ? designer : copyrightAuthor }

    public func filesIn(_ folder: AuxiliaryFolder) -> [AuxiliaryFile] { files[folder] ?? [] }

    /// on_reload()'s has_content: anything to show, or "No model information".
    public var hasContent: Bool {
        [origin, license, modelName, author, coverFile, description, profileName, profileAuthor, profileDescription, profileCover]
            .contains { !$0.isEmpty } || files.values.contains { !$0.isEmpty }
    }

    /// license_list of Auxiliary.cpp: the licences DesignerPanel offers, none first.
    public static let licenses = ["", "CC0", "BY", "BY-SA", "BY-ND", "BY-NC", "BY-NC-SA", "BY-NC-ND"]
}

/// Why AuFile::on_input_enter() keeps a file's name: Orca's message, or none for a renamed file.
public enum AuxiliaryRename: Hashable, Sendable {
    case renamed
    case invalid(Invalid)

    public struct Invalid: Hashable, Sendable {
        public var message: [OrcaText]

        public init(message: [OrcaText]) {
            self.message = message
        }
    }
}
