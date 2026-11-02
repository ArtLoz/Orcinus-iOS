import CoreConcurrency
import CoreModel
import Foundation
import SlicingAPI
import StorageAPI
import Synchronization

/// The fonts OrcaSlicer's text tool offers (init_face_names()): the phone's
/// font files as the engine reads them, a face it can't read left out, by
/// family in the order of their names.
public final class TextFontsUseCase: Sendable {
    private let systemFonts: SystemFonts
    private let editor: EmbossEditor

    public init(systemFonts: @escaping SystemFonts, editor: EmbossEditor) {
        self.systemFonts = systemFonts
        self.editor = editor
    }

    private let lock = AsyncLock()
    private let faces = Mutex<[FontFace]?>(nil)

    public func faces() async -> [FontFace] {
        await lock.withLock {
            if let faces = self.faces.withLock({ $0 }) { return faces }
            // iOS: Apple's font collections hold faces of the system's own families, whose names
            // begin with "." (".Al Nile PUA" beside "Al Nile"), which its font panels do not show;
            // AppleSystemFonts leaves out the files that hold nothing else.
            let described = await self.editor.describeFonts(paths: await self.systemFonts()).filter { !$0.family.hasPrefix(".") }
            if !described.isEmpty { self.faces.withLock { $0 = described } }
            return described
        }
    }

    public func families() async -> [TextFontFamily] {
        LinkedHashMap(grouping: await faces(), by: { $0.family })
            .map { name, faces in
                TextFontFamily(
                    name: name,
                    faces: faces.stableSorted { lhs, rhs in
                        if lhs.italic != rhs.italic { return !lhs.italic }
                        return abs(lhs.weight - Self.regular) < abs(rhs.weight - Self.regular)
                    }
                )
            }
            // String.compareTo(): by UTF-16 units.
            .stableSorted { $0.name.lowercased().utf16.lexicographicallyPrecedes($1.name.lowercased().utf16) }
    }

    /// GLGizmoEmboss::create_default_styles(): NORMAL, SMALL (2 points smaller),
    /// ITALIC, SWISS and MODERN, each of a font that loads; the desktop app takes
    /// them from wxWidgets' fonts of the computer, the phone from its own:
    /// Roboto for the sans-serif fonts, Noto Serif for the italic roman one,
    /// Droid Sans Mono for the bold modern one. Without them, the first font of
    /// the list ("First font"). Their sizes are those of wxWidgets' fonts on
    /// Windows, in points as millimetres. [name] translates a style's name.
    ///
    /// iOS: Helvetica, Times New Roman and Courier New, the system's families
    /// of those kinds, which every iPhone and iPad has; the Android version's
    /// are not there.
    public func defaultStyles(_ name: @Sendable (String) -> String) async -> [TextStyle] {
        let families = await families()
        func face(_ family: String, italic: Bool) -> FontFace? {
            families.first { $0.name == family }?.faces.first { $0.italic == italic }
        }
        let sans = face(Self.sans, italic: false)
        let styles = [
            sans.map { styleOf(name("NORMAL"), $0, Self.normalSize) },
            sans.map { styleOf(name("SMALL"), $0, Self.smallSize) },
            face(Self.serif, italic: true).map { styleOf(name("ITALIC"), $0, Self.normalSize, family: "roman", style: "italic") },
            sans.map { styleOf(name("SWISS"), $0, Self.normalSize, family: "swiss") },
            face(Self.monospace, italic: false).map { styleOf(name("MODERN"), $0, Self.modernSize, family: "modern", weight: "bold") },
        ].compactMap { $0 }
        if !styles.isEmpty { return styles }
        // use first alphabetic sorted installed font
        return [families.first?.faces.first.map { styleOf(name("First font"), $0, Self.normalSize) }].compactMap { $0 }
    }

    private static let regular = 400
    // iOS: the system's sans-serif, serif and monospaced families in place of
    // Android's Roboto, Noto Serif and Droid Sans Mono.
    private static let sans = "Helvetica"
    private static let serif = "Times New Roman"
    private static let monospace = "Courier New"
    private static let normalSize = 9.0
    private static let smallSize = 7.0
    private static let modernSize = 10.0
}

extension TextStyle {
    /// StyleManager::set_wx_font() with a [face] of the phone: the style takes its
    /// file, and WxFontUtils::update_property() its family's name, and its style
    /// and weight where they are not the normal ones, which leave the style's.
    public func withFace(_ face: FontFace) -> TextStyle {
        var copy = self
        copy.fontPath = face.path
        copy.collectionNumber = face.index > 0 ? face.index : nil
        copy.faceName = face.family.ifEmpty(faceName)
        copy.style = face.italic ? italic : style
        copy.weight = weightName(face.weight) ?? weight
        return copy
    }

    /// GLGizmoEmboss::select_facename(): the family's face of normal style and weight, the style's skew and boldness kept.
    public func withFamily(_ family: TextFontFamily) -> TextStyle? {
        family.match(italic: false, weight: regularWeight).map(withFace)
    }

    /// draw_italic_button(): an italic style (skewed, or of an italic face) is
    /// unset: no skew, and the family's upright face of its weight; otherwise the
    /// family's italic face of its weight (WxFontUtils::set_italic()), or a skew
    /// of 0.2 when the family has none.
    public func toggledItalic(_ families: [TextFontFamily]) -> TextStyle {
        guard let found = faceOf(families) else { return self }
        let (family, face) = found
        if skew != nil || face.italic {
            let upright = family.match(italic: false, weight: face.weight)
            var unskewed = self
            unskewed.skew = nil
            if face.italic, let upright { return unskewed.withFace(upright) }
            return unskewed
        }
        let italic = family.match(italic: true, weight: face.weight).flatMap { $0 != face ? $0 : nil }
        if let italic { return withFace(italic) }
        var skewed = self
        skewed.skew = italicSkew
        return skewed
    }

    /// draw_bold_button(): a bold style (with boldness, or of a face of other
    /// than the normal weight, WxFontUtils::is_bold()) is unset: no boldness, and
    /// the family's face of normal weight; otherwise the family's face for bold,
    /// heavy, extra bold or extra heavy that is another face
    /// (WxFontUtils::set_bold()), or a boldness of 20 when there is none.
    public func toggledBold(_ families: [TextFontFamily]) -> TextStyle {
        guard let found = faceOf(families) else { return self }
        let (family, face) = found
        if boldness != nil || weightName(face.weight) != nil {
            let regular = family.match(italic: face.italic, weight: regularWeight)
            var unbold = self
            unbold.boldness = nil
            if weightName(face.weight) != nil, let regular { return unbold.withFace(regular) }
            return unbold
        }
        let bold = boldWeights.lazy.compactMap { weight in family.match(italic: face.italic, weight: weight).flatMap { $0 != face ? $0 : nil } }.first
        if let bold { return withFace(bold) }
        var emboldened = self
        // The file's BOLDNESS, which the style's own boldness hides here.
        emboldened.boldness = Domain.boldness
        return emboldened
    }

    /// The family and face of the style's font among [families]; null for a font the phone has not.
    private func faceOf(_ families: [TextFontFamily]) -> (first: TextFontFamily, second: FontFace)? {
        for family in families {
            guard let face = family.faces.first(where: { $0.path == fontPath && $0.index == (collectionNumber ?? 0) }) else { continue }
            return (family, face)
        }
        return nil
    }
}

extension TextFontFamily {
    /// The face the system's font matching gives for a style and a weight: of the
    /// family's faces of that style, the one of the nearest weight; null for none.
    fileprivate func match(italic: Bool, weight: Int) -> FontFace? {
        faces.filter { $0.italic == italic }.min { abs($0.weight - weight) < abs($1.weight - weight) }
    }
}

/// WxFontUtils::type_to_weight of the wxFontWeight a face's weight rounds to
/// (wxFontInfo::GetWeightClosestToNumericValue()); null for the normal one.
private func weightName(_ weight: Int) -> String? {
    switch min(max((weight + 50) / 100 * 100, 100), 1000) {
    case 100: "thin"
    case 200: "extraLight"
    case 300: "light"
    case 400: nil
    case 500: "medium"
    case 600: "semibold"
    case 700: "bold"
    case 800: "extraBold"
    case 900: "heavy"
    default: "extraHeavy"
    }
}

private let italic = "italic"
private let regularWeight = 400

/// The weights WxFontUtils::set_bold() asks for in turn: bold, heavy, extra bold, extra heavy.
private let boldWeights = [700, 900, 800, 1000]

/// draw_italic_button()'s skew and draw_bold_button()'s boldness of a family without such a face.
private let italicSkew = 0.2
private let boldness = 20.0

/// WxFontUtils::create_emboss_style() for a [face] of the phone: the style
/// [name] of the font file, [size] millimetres high, with the font's
/// description (FontProp::face_name, family, style and weight).
public func styleOf(_ name: String, _ face: FontFace, _ size: Double, family: String = "", style: String = "", weight: String = "") -> TextStyle {
    TextStyle(
        name: name,
        fontPath: face.path,
        sizeInMm: size,
        collectionNumber: face.index > 0 ? face.index : nil,
        family: family,
        faceName: face.family,
        style: style,
        weight: weight
    )
}

/// GLGizmoEmboss and GLGizmoSVG with their jobs (EmbossJob.cpp): a text or an
/// SVG joins an object as a volume or the plate as an object of its own, and an
/// edit embosses it anew; each is one step of Undo, as the jobs take their
/// snapshots ("Add Emboss text Volume", "Add Emboss text object", "Emboss
/// attribute change"). The engine writes the object anew, so the volume edited
/// afterwards is the one returned.
public final class EmbossUseCase: Sendable {
    private let editor: EmbossEditor
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let importModel: ImportModelUseCase
    private let documents: DocumentExport

    public init(
        editor: EmbossEditor,
        inspector: PlateInspector,
        sceneFiles: SceneFiles,
        repository: PlateRepository,
        importModel: ImportModelUseCase,
        documents: DocumentExport
    ) {
        self.editor = editor
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.importModel = importModel
        self.documents = documents
    }

    /// GLGizmoEmboss::set_volume_by_selection(): what the text [volume] is.
    public func describe(_ volume: ObjectPartId) async -> EmbossVolumeOutcome {
        let state = repository.state.value
        guard let profiles = state.profiles else { return .failure(EmbossVolumeOutcome.Failure(message: "The presets are not loaded")) }
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        if index < 0 { return .failure(EmbossVolumeOutcome.Failure(message: "The object is not on the plate")) }
        return await editor.describeEmboss(plate: state.objects.map { $0.placed() }, index: index, volume: volume.index, profiles: profiles)
    }

    /// GLGizmoEmboss::create_volume(): [text] in [style] as a volume of [type]
    /// at [placement], selected; the volume, or null when it could not be made.
    public func create(_ placement: EmbossPlacement, _ type: VolumeType, _ text: String, _ style: TextStyle) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        guard !state.busy, let profiles, !state.objects.contains(where: { $0.placing }) else { return nil }
        let source = state.objects.getOrNull(placement.objectIndex)
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await editor.createText(
                plate: state.objects.map { $0.placed() },
                placement: placement,
                type: type,
                text: text,
                style: style,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        // An object of no file names its G-code after itself.
        return joined(outcome, prefix, source, newObjectName: text.replacingOccurrences(of: "\n", with: " "))
    }

    /// GLGizmoEmboss::process(): the text [volume] embossed anew; [placement] places it first.
    public func update(_ volume: ObjectPartId, _ text: String, _ style: TextStyle, _ placement: Transform3? = nil) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        guard !state.busy, let profiles, index >= 0 else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await editor.updateText(
                plate: state.objects.map { $0.placed() },
                index: index,
                volume: volume.index,
                text: text,
                style: style,
                placement: placement,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        return joined(outcome, prefix, state.objects[index], newObjectName: "", edited: volume)
    }

    /// The text [volume], seen on its copy [instance], turned and moved as
    /// [transform] says (the Rotation and From surface sliders, "Set text to
    /// face camera", fix_transformation() of another style), and embossed anew
    /// from [text] and [style] when [reEmboss] is set or the engine has to.
    public func transform(
        _ volume: ObjectPartId,
        _ instance: Int,
        _ transform: EmbossTransform,
        _ text: String,
        _ style: TextStyle,
        reEmboss: Bool
    ) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        guard !state.busy, let profiles, index >= 0 else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await editor.transformEmboss(
                plate: state.objects.map { $0.placed() },
                index: index,
                instance: instance,
                volume: volume.index,
                transform: transform,
                text: text,
                style: style,
                reEmboss: reEmboss,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        return joined(outcome, prefix, state.objects[index], newObjectName: "", edited: volume)
    }

    /// GLGizmoSVG::create_volume(): the SVG file [svg] as a volume of [type] at
    /// [placement], or as an object named after the file; the volume, or null.
    public func createSvg(_ placement: EmbossPlacement, _ type: VolumeType, _ svg: ImportedModelFile) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        guard !state.busy, let profiles, !state.objects.contains(where: { $0.placing }) else { return nil }
        let source = state.objects.getOrNull(placement.objectIndex)
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await editor.createSvg(
                plate: state.objects.map { $0.placed() },
                placement: placement,
                type: type,
                svg: svg.path,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        // volume_name(): the file's name without its extension.
        let name = svg.displayName
        let dot = name.unicodeScalars.lastIndex(of: ".")
        return joined(outcome, prefix, source, newObjectName: dot.map { String(name.unicodeScalars[..<$0]) } ?? name)
    }

    /// GLGizmoSVG::process(): the SVG [volume] [depth] deep, on the surface or
    /// not, from another file [svg] when given ("Change file", reload).
    public func updateSvg(
        _ volume: ObjectPartId,
        _ depth: Double,
        _ useSurface: Bool,
        _ svg: ModelPath? = nil,
        placement: Transform3? = nil
    ) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        guard !state.busy, let profiles, index >= 0 else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await editor.updateSvg(
                plate: state.objects.map { $0.placed() },
                index: index,
                volume: volume.index,
                depth: depth,
                useSurface: useSurface,
                svg: svg,
                placement: placement,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        return joined(outcome, prefix, state.objects[index], newObjectName: "", edited: volume)
    }

    /// choose_svg_file(): the SVG [document] the user picked, copied into the
    /// app; null, with the reason shown, for a document of no ".svg" name.
    public func importSvg(_ document: ExternalDocumentReference) async -> ImportedModelFile? {
        let message: String
        switch await importModel(document) {
        case .success(let outcome):
            if outcome.model.displayName.lowercased().hasSuffix(svgExtension) { return outcome.model }
            message = "Filename has to end with \".svg\" but you selected \(outcome.model.displayName)"
        case .failure(let outcome):
            message = outcome.message
        }
        repository.update { $0.problem = PlateProblem(kind: .placementFailed, detail: message) }
        return nil
    }

    /// "Save as" of the SVG window: the SVG [volume] written to a file named
    /// [name], which it reloads from afterwards, and that file into [document].
    public func saveSvgAs(_ volume: ObjectPartId, _ name: String, _ document: ExternalDocumentReference) async -> ObjectPartId? {
        let path = sceneFiles.newSavedSvg(name: name)
        guard let saved = await editSvgFile(volume, .saveAs, path.value) else { return nil }
        if !(await documents.copyTo(path: path.value, document: document)) {
            repository.update { $0.problem = PlateProblem(kind: .placementFailed, detail: "Opening file: \"\(name)\" Failed") }
        }
        return saved
    }

    /// GLGizmoSVG::draw_model_type(): the SVG [volume] takes [type] ("Change SVG
    /// Type"); one that goes into or out of the part side is embossed anew.
    public func changeSvgType(_ volume: ObjectPartId, _ type: VolumeType, _ depth: Double, _ useSurface: Bool) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        let old = state.objects.getOrNull(index)?.volumeAt(volume.index)?.type
        guard !state.busy, let profiles, let old, old != type else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await inspector.setVolumeType(
                plate: state.objects.map { $0.placed() },
                index: index,
                volume: volume.index,
                type: type,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        guard let changed = joined(outcome, prefix, state.objects[index], newObjectName: "", edited: volume) else { return nil }
        // Update volume position when switch (from part) or (into part)
        if old != .part && type != .part { return changed }
        let updated = await updateSvg(changed, depth, useSurface)
        if Task.isCancelled { return nil }
        return updated ?? changed
    }

    /// The SVG window's file menu: "Forget the file path", "Bake" (the volume
    /// is a mesh alone afterwards) and "Save as" into [path].
    public func editSvgFile(_ volume: ObjectPartId, _ edit: SvgFileEdit, _ path: String = "") async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        guard !state.busy, let profiles, index >= 0 else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await editor.editSvgFile(
                plate: state.objects.map { $0.placed() },
                index: index,
                volume: volume.index,
                edit: edit,
                path: path,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        return joined(outcome, prefix, state.objects[index], newObjectName: "", edited: volume)
    }

    /// GLGizmoSVG::draw_preview() and draw_filename(): the SVG [volume]'s picture, at most [maxSize] pixels, and its warnings.
    public func previewSvg(_ volume: ObjectPartId, _ maxSize: Int) async -> SvgPreviewOutcome {
        let state = repository.state.value
        guard let profiles = state.profiles else { return .failure(SvgPreviewOutcome.Failure(message: "The presets are not loaded")) }
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        if index < 0 { return .failure(SvgPreviewOutcome.Failure(message: "The object is not on the plate")) }
        return await editor.previewSvg(
            plate: state.objects.map { $0.placed() },
            index: index,
            volume: volume.index,
            picture: sceneFiles.svgPreview(),
            maxSize: maxSize,
            profiles: profiles
        )
    }

    /// A new file the SVG [name]d so is saved to before it goes into a document.
    public func newSavedSvg(name: String) -> ScenePath {
        sceneFiles.newSavedSvg(name: name)
    }

    /// GLGizmoEmboss::draw_model_type(): the text [volume] takes [type] and the
    /// volumes are sorted by type ("Change Text Type"); a text that goes into or
    /// out of the part side is embossed anew for its side of the surface.
    public func changeType(_ volume: ObjectPartId, _ type: VolumeType, _ text: String, _ style: TextStyle) async -> ObjectPartId? {
        let state = repository.state.value
        let profiles = state.profiles
        let index = state.objects.firstIndex { $0.mesh == volume.mesh } ?? -1
        let old = state.objects.getOrNull(index)?.volumeAt(volume.index)?.type
        guard !state.busy, let profiles, let old, old != type else { return nil }
        let prefix = sceneFiles.newImportPrefix()
        let outcome = await run(prefix) {
            await inspector.setVolumeType(
                plate: state.objects.map { $0.placed() },
                index: index,
                volume: volume.index,
                type: type,
                profiles: profiles,
                prefix: prefix
            )
        }
        if Task.isCancelled { return nil }
        guard let changed = joined(outcome, prefix, state.objects[index], newObjectName: "", edited: volume) else { return nil }
        // Update volume position when switch (from part) or (into part)
        if old != .part && type != .part { return changed }
        let updated = await update(changed, text, style)
        if Task.isCancelled { return nil }
        return updated ?? changed
    }

    /// The engine's call, its files gone when it is cancelled.
    // The ports do not throw: what Kotlin caught as a failure is the call's
    // outcome, and its CancellationException is the task's cancellation, which
    // the callers then stop at.
    private func run(_ prefix: ScenePath, _ call: () async -> ModelLoadOutcome) async -> ModelLoadOutcome {
        let outcome = await call()
        if Task.isCancelled { sceneFiles.deleteImport(prefix: prefix) }
        return outcome
    }

    /// The edited object in the place of [source], or a new object at the end
    /// of the plate, selected with its embossed volume: the one the engine
    /// names, or else the [edited] volume, which an edit leaves in its place;
    /// null when the engine made nothing, with its message shown.
    private func joined(
        _ outcome: ModelLoadOutcome,
        _ prefix: ScenePath,
        _ source: PlateObject?,
        newObjectName: String,
        edited: ObjectPartId? = nil
    ) -> ObjectPartId? {
        let success: ModelLoadOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        let loaded = success.flatMap { $0.objects.count == 1 ? $0.objects[0] : nil }
        let made: PlateObject? = if let loaded, let success {
            if success.appended {
                loaded.toPlateObject(newObjectName)
            } else if let source {
                loaded.toPlateObjectOf(source)
            } else {
                nil
            }
        } else {
            nil
        }
        guard let made else {
            sceneFiles.deleteImport(prefix: prefix)
            let message: String? = if case .failure(let failure) = outcome { failure.message } else { nil }
            repository.update { $0.problem = PlateProblem(kind: .placementFailed, detail: message) }
            return nil
        }
        let volume = ObjectPartId(mesh: made.mesh, index: success?.selectedVolume.flatMap { $0 >= 0 ? $0 : nil } ?? edited?.index ?? 0)
        var placed = false
        repository.update { state in
            placed = false
            let appended = success?.appended == true
            if !appended, let source, state.objects.withMesh(source.mesh) == nil { return }
            placed = true
            // A new text is an Action ("Add Emboss text object"); an edit of one a GizmoAction ("Emboss attribute change").
            var recorded = state.recorded(gizmoAction: edited != nil)
            recorded.objects = appended ? state.objects + [made] : state.objects.replaced(source!.mesh, made)
            recorded.selectedInstances = [PlateInstanceId(mesh: made.mesh)]
            // An object made of the text is selected whole.
            recorded.selectedPart = made.parts.isEmpty ? nil : volume
            recorded.selectedRange = nil
            recorded.result = nil
            state = recorded
        }
        return placed ? volume : nil
    }
}

/// The object list's "Edit text", "Edit SVG" and "Add part" > "Text" or "SVG":
/// the request waits for the canvas's tool, which takes it ([done]).
public final class RequestEmbossUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    /// The list selects the volume (its object's first copy), as a click on its row does, for the tool to open on.
    public func edit(_ volume: ObjectPartId) {
        repository.update { state in
            guard let target = state.objects.withMesh(volume.mesh) else { return }
            state.embossRequest = .edit(EmbossRequest.Edit(volume: volume))
            state.selectedInstances = [PlateInstanceId(mesh: volume.mesh)]
            state.selectedPart = target.parts.isEmpty ? nil : volume
            state.selectedRange = nil
        }
    }

    public func add(_ kind: EmbossKind, _ mesh: ScenePath, _ type: VolumeType) {
        repository.update { state in
            if state.objects.withMesh(mesh) != nil { state.embossRequest = .add(EmbossRequest.Add(kind: kind, mesh: mesh, type: type)) }
        }
    }

    /// "Text" or "SVG" of the plate menu's "Add Primitive" (append_submenu_add_generic()
    /// of ModelVolumeType::INVALID): with nothing selected, an object of its own.
    public func addObject(_ kind: EmbossKind) {
        repository.update { state in
            state.selectedInstances = []
            state.selectedPart = nil
            state.selectedPartGroup = []
            state.selectedRange = nil
            state.selectedConnectors = nil
            state.embossRequest = .add(EmbossRequest.Add(kind: kind, mesh: nil, type: .part))
        }
    }

    public func done() {
        repository.update { state in
            if state.embossRequest != nil { state.embossRequest = nil }
        }
    }
}

extension Array where Element == PlateObject {
    /// The list with [made] in the place of the object with the [mesh] file.
    func replaced(_ mesh: ScenePath, _ made: PlateObject) -> [PlateObject] {
        map { $0.mesh == mesh ? made : $0 }
    }
}

/// FT_SVG of the desktop app's file dialogs.
private let svgExtension = ".svg"

extension PlateState {
    /// ModelVolume::is_text() of the [volume] (0 for the object's own mesh) of the
    /// object with its mesh file, as the plate holds it.
    public func isTextVolume(volume: ObjectPartId) -> Bool {
        embossKindOf(volume) == .text
    }

    /// What the [volume] of the object with its mesh file was embossed from; null for neither text nor SVG.
    public func embossKindOf(_ volume: ObjectPartId) -> EmbossKind? {
        guard let target = objects.withMesh(volume.mesh) else { return nil }
        let emboss = volume.index == 0 ? target.volume.emboss : target.parts.getOrNull(volume.index - 1)?.emboss
        return emboss?.kind
    }

    /// The text or SVG volume the canvas's tool opens on for the selection: the
    /// selected part, or the object's own mesh of an object that is a text or SVG
    /// alone (a volume selected alone, as the desktop selection holds it).
    public func selectedEmbossVolume(_ kind: EmbossKind) -> ObjectPartId? {
        if let selectedPart, embossKindOf(selectedPart) == kind { return selectedPart }
        let meshes = LinkedHashSet(selectedInstances.map { $0.mesh })
        guard meshes.count == 1, let mesh = meshes.first else { return nil }
        guard let target = objects.withMesh(mesh) else { return nil }
        return target.parts.isEmpty && target.volume.emboss?.kind == kind ? ObjectPartId(mesh: mesh, index: 0) : nil
    }
}
