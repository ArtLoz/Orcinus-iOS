import CoreGraphics
import CoreModel
import Foundation
import ImageIO
@testable import StorageApple
import StorageAPI
import Testing
import UniformTypeIdentifiers

@Suite struct AppProjectInfoFilesTests {
    /// What the engine's keep_project_info() writes, as its test of project_3mf.cpp writes it.
    private static let engineInfo = #"""
        {"design_info":{"DesignId":"","Designer":"Orcinus","DesignerUserId":"42"},\#
        "md_name":[],"md_value":[],"mk_name":"","mk_version":"",\#
        "model_info":{"cover_file":"cover.png","copyright":"[{\"author\":\"First\"},{\"license\":\"BY\"},{\"author\":\"Last\"}]",\#
        "description":"A cube","license":"CC-BY","metadata_items":{},"model_name":"Cube","origin":"remix"},\#
        "profile_info":{"ProfileCover":"profile.png","ProfileDescription":"Fast","ProfileTile":"0.2 mm","ProfileUserId":"7","ProfileUserName":"Maker"},\#
        "stl_design_country":"","stl_design_id":"d-1"}
        """#

    private func project(_ sandbox: Sandbox, info: String? = engineInfo) throws -> ScenePath {
        let directory = AppProjectInfoFiles(directories: sandbox.directories).newDirectory()
        if let info { try sandbox.file(URL(filePath: directory.value), "info.json", info) }
        return directory
    }

    private func json(_ directory: ScenePath) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: URL(filePath: directory.value).appending(path: "info.json"))) as? [String: Any])
    }

    private func png(_ url: URL, width: Int, height: Int) throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    private func size(_ url: URL) -> (Int, Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return (image.width, image.height)
    }

    @Test func aNewDirectoryIsAProjectFolderOfTheObjectsWithItsAuxiliaries() throws {
        let sandbox = try Sandbox()
        let directory = AppProjectInfoFiles(directories: sandbox.directories).newDirectory()

        let url = URL(filePath: directory.value)
        #expect(url.lastPathComponent.hasPrefix("project-"))
        #expect(plainPath(url.deletingLastPathComponent()) == plainPath(sandbox.directories.noBackup.appending(path: "scene/objects")))
        #expect(names(url) == ["Auxiliaries"])
    }

    @Test func theInformationTheEngineKeptIsReadWithTheFilesOfEveryFolder() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)
        let pictures = URL(filePath: directory.value).appending(path: "Auxiliaries/Model Pictures")
        try sandbox.file(pictures, "b.png", "bb")
        try sandbox.file(pictures, "a.png", "a")
        try FileManager.default.createDirectory(at: pictures.appending(path: "folder"), withIntermediateDirectories: true)

        let info = files.read(directory: directory)

        #expect(info.designer == "Orcinus")
        #expect(info.modelInfo)
        #expect(info.modelName == "Cube")
        #expect(info.license == "CC-BY")
        #expect(info.description == "A cube")
        #expect(info.coverFile == "cover.png")
        #expect(info.origin == "remix")
        #expect(info.copyrightAuthor == "Last")
        #expect(info.profileName == "0.2 mm")
        #expect(info.profileAuthor == "Maker")
        #expect(info.profileDescription == "Fast")
        #expect(info.profileCover == "profile.png")
        #expect(info.files.map(\.key) == AuxiliaryFolder.allCases)
        #expect(info.filesIn(.modelPictures) == [
            AuxiliaryFile(path: ScenePath(pictures.appending(path: "a.png").path(percentEncoded: false)), name: "a.png", size: 1),
            AuxiliaryFile(path: ScenePath(pictures.appending(path: "b.png").path(percentEncoded: false)), name: "b.png", size: 2),
        ])
        // Reload() makes the folders that are missing.
        #expect(names(URL(filePath: directory.value).appending(path: "Auxiliaries")) == AuxiliaryFolder.allCases.map(\.directory).sorted())
    }

    @Test func aProjectWithoutInformationReadsEmpty() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)

        #expect(files.read(directory: try project(sandbox, info: nil)).modelInfo == false)
        let broken = files.read(directory: try project(sandbox, info: "{not json"))
        #expect(broken.designer.isEmpty && !broken.modelInfo)
    }

    @Test func theEditorsChangesGoIntoInfoJsonAndTheRestStays() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)

        files.setDesigner(directory: directory, designer: "Someone")
        files.setModelName(directory: directory, name: "Benchy")
        files.setLicense(directory: directory, license: "BY-SA")
        files.setDescription(directory: directory, description: "A boat")

        let info = files.read(directory: directory)
        #expect(info.designer == "Someone")
        #expect(info.modelName == "Benchy")
        #expect(info.license == "BY-SA")
        #expect(info.description == "A boat")
        let written = try json(directory)
        #expect((written["design_info"] as? [String: Any])?["DesignerUserId"] as? String == "")
        #expect(written["stl_design_id"] as? String == "d-1")
        #expect((written["model_info"] as? [String: Any])?["origin"] as? String == "remix")
    }

    @Test func theModelsInformationIsMadeWhereThereIsNone() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox, info: nil)

        files.setModelName(directory: directory, name: "Cube")

        let info = files.read(directory: directory)
        #expect(info.modelInfo)
        #expect(info.modelName == "Cube")
        #expect(info.designer.isEmpty)
    }

    @Test func aDocumentIsImportedUnderItsNameOrWithTheTimeOfDayWhenTheNameIsTaken() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)
        let document = reference(try sandbox.document("Manual.pdf", "pdf"))

        #expect(files.import(directory: directory, folder: .assemblyGuide, document: document))
        #expect(files.import(directory: directory, folder: .assemblyGuide, document: document))
        #expect(!files.import(directory: directory, folder: .others, document: reference(sandbox.documents.appending(path: "gone.pdf"))))

        let guide = files.read(directory: directory).filesIn(.assemblyGuide).map(\.name)
        #expect(guide.count == 2)
        #expect(guide.contains("Manual.pdf"))
        let timed = try #require(guide.first { $0 != "Manual.pdf" })
        #expect(timed.wholeMatch(of: /Manual_\d\d_\d\d_\d\d\.pdf/) != nil)
        #expect(files.read(directory: directory).filesIn(.others).isEmpty)
        #expect(sandbox.bookmarks.activeAccesses == 0)
    }

    @Test func aFileIsRenamedUnlessOrcaRefusesTheName() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)
        let others = URL(filePath: directory.value).appending(path: "Auxiliaries/Others")
        let file = ScenePath(try sandbox.file(others, "notes.txt", "notes").path(percentEncoded: false))
        try sandbox.file(others, "taken.txt", "taken")

        #expect(files.rename(file: file, name: "a:b") == .invalid(.init(message: [
            OrcaText(msgid: "Name is invalid;"), OrcaText(msgid: "%s", args: ["\n"]),
            OrcaText(msgid: "illegal characters:"), OrcaText(msgid: "%s", args: [" <>[]:/\\|?*\""]),
        ])))
        #expect(files.rename(file: file, name: "notes (modified)") == .invalid(.init(message: [
            OrcaText(msgid: "Name is invalid;"), OrcaText(msgid: "%s", args: ["\n"]),
            OrcaText(msgid: "illegal suffix:"), OrcaText(msgid: "%s", args: ["\n\t (modified)"]),
        ])))
        #expect(files.rename(file: file, name: "taken") == .invalid(.init(message: [OrcaText(msgid: "The name \"%1%\" already exists.", args: ["taken"])])))
        #expect(files.rename(file: file, name: "") == .invalid(.init(message: [OrcaText(msgid: "The name is not allowed to be empty.")])))
        #expect(files.rename(file: file, name: " a") == .invalid(.init(message: [OrcaText(msgid: "The name is not allowed to start with space character.")])))
        #expect(files.rename(file: file, name: "a ") == .invalid(.init(message: [OrcaText(msgid: "The name is not allowed to end with space character.")])))

        #expect(files.rename(file: file, name: "assembly notes") == .renamed)
        #expect(names(others) == ["assembly notes.txt", "taken.txt"])
    }

    @Test func aPictureBecomesTheCoverWithItsPicturesAndGoesWithThem() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)
        let pictures = URL(filePath: directory.value).appending(path: "Auxiliaries/Model Pictures")
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        let picture = pictures.appending(path: "photo.png")
        try png(picture, width: 400, height: 300)

        files.setCover(directory: directory, file: ScenePath(picture.path(percentEncoded: false)))

        #expect(files.read(directory: directory).coverFile == "photo.png")
        let thumbnails = URL(filePath: directory.value).appending(path: "Auxiliaries/.thumbnails")
        #expect(size(thumbnails.appending(path: "thumbnail_3mf.png")) ?? (0, 0) == (240, 240))
        #expect(size(thumbnails.appending(path: "thumbnail_small.png")) ?? (0, 0) == (252, 188))
        #expect(size(thumbnails.appending(path: "thumbnail_middle.png")) ?? (0, 0) == (680, 680))

        files.delete(directory: directory, file: ScenePath(picture.path(percentEncoded: false)))

        #expect(!exists(picture))
        #expect(files.read(directory: directory).coverFile.isEmpty)
        #expect(names(thumbnails).isEmpty)
    }

    @Test func aFileThatIsNoPictureIsTheCoverWithoutPictures() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)
        let text = try sandbox.file(URL(filePath: directory.value), "Auxiliaries/Others/notes.txt", "notes")

        files.setCover(directory: directory, file: ScenePath(text.path(percentEncoded: false)))

        #expect(files.read(directory: directory).coverFile == "notes.txt")
        #expect(names(URL(filePath: directory.value).appending(path: "Auxiliaries/.thumbnails")).isEmpty)
    }

    @Test func deletingAFileThatIsNoCoverLeavesTheCover() throws {
        let sandbox = try Sandbox()
        let files = AppProjectInfoFiles(directories: sandbox.directories)
        let directory = try project(sandbox)
        let other = try sandbox.file(URL(filePath: directory.value), "Auxiliaries/Others/notes.txt", "notes")

        files.delete(directory: directory, file: ScenePath(other.path(percentEncoded: false)))

        #expect(!exists(other))
        #expect(files.read(directory: directory).coverFile == "cover.png")
    }

    @Test func theCopyrightsAuthorIsTheLastOneItNames() {
        #expect(AppProjectInfoFiles.copyrightAuthor("") == "")
        #expect(AppProjectInfoFiles.copyrightAuthor("not json") == "")
        #expect(AppProjectInfoFiles.copyrightAuthor(#"{"author":"Object"}"#) == "")
        #expect(AppProjectInfoFiles.copyrightAuthor(#"[{"author":"First"},{"author":"Last"},{"name":"x"}]"#) == "Last")
        #expect(AppProjectInfoFiles.copyrightAuthor(#"[{"author":null}]"#) == "null")
    }
}
