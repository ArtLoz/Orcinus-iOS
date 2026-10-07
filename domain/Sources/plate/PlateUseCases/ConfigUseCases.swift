// Port of :domain PlateUseCases.kt of the Android version, from
// ImportConfigUseCase to BedShapeFilesUseCase: the configuration files the
// File menu imports and exports, the preset bundles, the bed's shape and the
// files the printer's dialogs keep.

import CoreModel
import SlicingAPI
import StorageAPI

/// Import Configs of the desktop app's File menu: the presets a document the
/// user picked holds are added to the installed ones, and the plate follows
/// them, since a preset of the same name is replaced. The document is copied in
/// first, because the engine reads plain files.
public final class ImportConfigUseCase: Sendable {
    private let engine: any PresetSettingsEditor
    private let presetManager: any PresetManager
    private let configFiles: any ConfigFiles
    private let platePresets: PlatePresets

    public init(
        engine: any PresetSettingsEditor,
        presetManager: any PresetManager,
        configFiles: any ConfigFiles,
        platePresets: PlatePresets
    ) {
        self.engine = engine
        self.presetManager = presetManager
        self.configFiles = configFiles
        self.platePresets = platePresets
    }

    /// The documents the user picked are copied in and imported together, as the
    /// desktop app's file dialog takes several files. [answers] is what the user
    /// has said about the presets that are already there; an import that meets
    /// one it has no answer for comes back with it (ConfigTransferOutcome.Overwrite),
    /// and runs again once it is answered.
    public func callAsFunction(
        _ references: [ExternalDocumentReference],
        _ answers: LinkedHashMap<String, ConfigOverwriteAnswer> = [:]
    ) async -> ConfigTransferOutcome {
        var paths: [String] = []
        for reference in references {
            if let path = await configFiles.copyIn(reference: reference) { paths.append(path) }
        }
        if paths.isEmpty { return .failure(ConfigTransferOutcome.Failure(message: "The selected document could not be read")) }
        let outcome = await engine.importPresets(paths: paths, answers: answers)
        if case .failure = outcome { return outcome }
        // The installed presets changed, so the sidebar and the plate follow them.
        await platePresets.apply(before: nil, outcome: presetManager.presets())
        return outcome
    }
}

/// PresetBundleDialog, which the desktop app's top menu opens as "Preset
/// Bundle": the preset bundles the user has, and its "Delete bundle", after
/// which the sidebar and the plate follow the presets as after an import.
public final class PresetBundlesUseCase: Sendable {
    private let engine: any PresetSettingsEditor
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets

    public init(engine: any PresetSettingsEditor, presetManager: any PresetManager, platePresets: PlatePresets) {
        self.engine = engine
        self.presetManager = presetManager
        self.platePresets = platePresets
    }

    public func list() async -> PresetBundlesOutcome { await engine.presetBundles() }

    public func delete(_ id: String) async -> PresetBundlesOutcome {
        let outcome = await engine.deletePresetBundle(id: id)
        if case .success = outcome {
            // The presets were loaded anew (OnFSWatch()), so the sidebar and the plate follow them.
            await platePresets.apply(before: nil, outcome: presetManager.presets())
        }
        return outcome
    }
}

/// Export Preset Bundle of the desktop app's File menu: the user's own presets
/// of the selection are written as files and copied into the folder the user
/// picked. System presets are not exported, as the desktop app does not export
/// them either.
public final class ExportConfigUseCase: Sendable {
    private let engine: any PresetSettingsEditor
    private let configFiles: any ConfigFiles

    public init(engine: any PresetSettingsEditor, configFiles: any ConfigFiles) {
        self.engine = engine
        self.configFiles = configFiles
    }

    /// ExportConfigsDialog: the printers or filaments it offers for [kind].
    public func options(_ kind: ConfigExportKind) async -> ConfigExportOptionsOutcome { await engine.configExportOptions(kind: kind) }

    /// Its OK: the entries chosen by name are written as the files the desktop
    /// app writes, and those go into the folder the user picked.
    public func callAsFunction(_ kind: ConfigExportKind, _ names: [String], _ folder: ExternalDocumentReference) async -> ConfigTransferOutcome {
        let outcome = await engine.exportConfigs(kind: kind, names: names, directory: configFiles.exportDirectory())
        guard case .success(let success) = outcome else { return outcome }
        let written = await configFiles.copyOut(files: success.names, folder: folder)
        return if written == success.names.count {
            outcome
        } else {
            .failure(ConfigTransferOutcome.Failure(message: "Only \(written) of \(success.names.count) files could be written"))
        }
    }
}

/// TabPrinter::create_bed_shape_widget(): the shape of the printable area, which
/// BedShapeDialog sets. The printer preset then holds another plate, so the
/// plate is described again and the objects on it are judged against the new
/// build volume, as Plater::on_config_change() does.
public final class SetBedShapeUseCase: Sendable {
    private let settingsTabs: PresetSettingsTabs
    private let presetManager: any PresetManager
    private let platePresets: PlatePresets

    public init(settingsTabs: PresetSettingsTabs, presetManager: any PresetManager, platePresets: PlatePresets) {
        self.settingsTabs = settingsTabs
        self.presetManager = presetManager
        self.platePresets = platePresets
    }

    public func callAsFunction(_ shape: BedShape) async {
        let set = await settingsTabs.setBedShape(shape)
        if !set { return }
        await platePresets.apply(before: nil, outcome: presetManager.presets())
    }
}

/// PhysicalPrinterDialog's Browse button for the HTTPS CA file: the path of the kept copy.
public final class PrintHostCertificateUseCase: Sendable {
    private let files: any CertificateFiles

    public init(files: any CertificateFiles) {
        self.files = files
    }

    public func keep(_ document: ExternalDocumentReference) async -> String? { await files.keep(document: document) }
}

/// BedShapePanel's files: load_stl() reads the shape of an STL file;
/// load_texture() and load_model() take a PNG or SVG texture and an STL model,
/// which the app keeps a copy of for the preset to name; and Bed_2D's grid.
public final class BedShapeFilesUseCase: Sendable {
    private let files: any BedFiles
    private let editor: any PresetSettingsEditor

    public init(files: any BedFiles, editor: any PresetSettingsEditor) {
        self.files = files
        self.editor = editor
    }

    /// load_stl(): the shape of the STL file [document], or Orca's message why it has none.
    public func loadShape(_ document: ExternalDocumentReference) async -> BedShapeOutcome {
        guard let path = await files.keep(document: document) else {
            return .failure(BedShapeOutcome.Failure(message: "Error! Invalid model"))
        }
        return await editor.loadBedShape(path: ModelPath(path))
    }

    /// load_texture() ([texture]) and load_model(): the path of the kept file,
    /// or Orca's "Invalid file format." for a file of another type.
    public func keep(_ document: ExternalDocumentReference, _ texture: Bool) async -> BedFileOutcome {
        guard let path = await files.keep(document: document) else {
            return .failure(BedFileOutcome.Failure(message: "Invalid file format."))
        }
        // Kotlin's endsWith(suffix, ignoreCase = true).
        let lowercased = path.lowercased()
        let accepted = texture ? lowercased.hasSuffix(".png") || lowercased.hasSuffix(".svg") : lowercased.hasSuffix(".stl")
        return accepted ? .kept(BedFileOutcome.Kept(path: path)) : .failure(BedFileOutcome.Failure(message: "Invalid file format."))
    }

    /// CreatePrinterPresetDialog's load_texture() ([texture]) and
    /// load_model_stl(): as [keep], and a file over STL_SVG_MAX_FILE_SIZE_MB is
    /// not taken.
    public func keepForPrinter(_ document: ExternalDocumentReference, _ texture: Bool) async -> BedFileOutcome {
        let kept = await keep(document, texture)
        guard case .kept(let file) = kept else { return kept }
        return if Double(files.size(path: file.path)) / 1024 / 1024 > Double(Self.stlSvgMaxFileSizeMb) {
            .tooLarge(BedFileOutcome.TooLarge(limitMb: Self.stlSvgMaxFileSizeMb))
        } else {
            kept
        }
    }

    public func preview(_ points: [Point2]) async -> BedPreview { await editor.bedPreview(points: points) }

    public func exists(_ path: String) -> Bool { files.exists(path: path) }

    /// FileHelp.hpp
    private static let stlSvgMaxFileSizeMb = 3
}
