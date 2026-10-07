import CoreModel
import SlicingAPI
import StorageAPI

/// StyleManager's styles (EmbossStyleManager.cpp): the styles in the order the
/// text tool lists them, and the index of the last stored style loaded
/// (m_last_style_index), which a new text takes when the tool's style is a
/// temporary one.
public struct TextStyleList: Hashable, Sendable {
    public var styles: [TextStyle]
    public var lastIndex: Int

    public init(styles: [TextStyle], lastIndex: Int) {
        self.styles = styles
        self.lastIndex = lastIndex
    }
}

/// StyleManager's dealings with the app configuration and the fonts: the
/// styles it keeps, read when the text tool first needs them (init()), with
/// OrcaSlicer's default styles of the phone's fonts while none is kept; a
/// style loads when the phone has its font file (load_style()).
public final class TextStylesUseCase: Sendable {
    private let editor: EmbossEditor
    private let fonts: TextFontsUseCase
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository

    public init(editor: EmbossEditor, fonts: TextFontsUseCase, sceneFiles: SceneFiles, repository: PlateRepository) {
        self.editor = editor
        self.fonts = fonts
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    /// StyleManager::init(): the kept styles, or the default styles with names
    /// of their own ([names] translates theirs); the active style must load,
    /// else it leaves the list and the first that loads is taken
    /// (load_valid_style()). Null when no font of the phone loads.
    public func `init`(_ names: @Sendable (String) -> String) async -> TextStyleList? {
        let kept: StoredTextStyles? = if case .success(let success) = await editor.textStyles() { success.stored } else { nil }
        var styles = kept?.styles ?? []
        if styles.isEmpty {
            // No styles loaded from ini file so use default
            for style in await fonts.defaultStyles(names) {
                var named = style
                named.name = makeUniqueName(styles, style.name)
                styles.append(named)
            }
        }
        var active = kept?.active ?? 0
        if active >= styles.count { active = 0 }
        // find valid font item
        if !styles.isEmpty, await canLoad(styles[active]) { return TextStyleList(styles: styles, lastIndex: active) }
        // Try to fix that style can't be loaded
        if !styles.isEmpty { styles.remove(at: active) }
        return await loadValidStyle(styles, names)
    }

    /// load_valid_style(): the first style that loads, the ones before it gone; the defaults when none does.
    public func loadValidStyle(_ styles: [TextStyle], _ names: @Sendable (String) -> String) async -> TextStyleList? {
        var remaining = styles
        // iterate over all known styles
        while !remaining.isEmpty {
            if await canLoad(remaining[0]) { return TextStyleList(styles: remaining, lastIndex: 0) }
            // can't load so erase it from list
            remaining.remove(at: 0)
        }
        // no one style is loadable, set up default font list
        for style in await fonts.defaultStyles(names) {
            var named = style
            named.name = makeUniqueName(remaining, style.name)
            remaining.append(named)
        }
        while !remaining.isEmpty {
            if await canLoad(remaining[0]) { return TextStyleList(styles: remaining, lastIndex: 0) }
            remaining.remove(at: 0)
        }
        return nil
    }

    /// StyleManager::load_style(): the style's font file is one the phone has (create_font_file()).
    public func canLoad(_ style: TextStyle) async -> Bool {
        await fonts.faces().contains { $0.path == style.fontPath }
    }

    /// store_styles_to_app_config()'s writing: [styles] kept, with [active] the active one's index.
    // The editor does not throw: what Kotlin caught as a failure is its
    // outcome, and a cancelled store leaves nothing to undo.
    public func store(_ styles: [TextStyle], _ active: Int) async -> Bool {
        if case .success = await editor.storeTextStyles(styles: styles, active: active) { return true }
        return false
    }

    /// draw_style_rename_popup(): every text of the plate whose style is
    /// [oldName] takes [newName], with no step of Undo, as the desktop app
    /// renames them in its model. Returns the meshes of the objects written
    /// anew, by the meshes they had.
    public func renameInVolumes(_ oldName: String, _ newName: String) async -> LinkedHashMap<ScenePath, ScenePath> {
        var renamed = LinkedHashMap<ScenePath, ScenePath>()
        let meshes = repository.state.value.objects.filter { $0.hasText() }.map { $0.mesh }
        for mesh in meshes {
            let state = repository.state.value
            guard let profiles = state.profiles else { break }
            let index = state.objects.firstIndex { $0.mesh == mesh } ?? -1
            if state.busy || index < 0 { continue }
            let source = state.objects[index]
            let prefix = sceneFiles.newImportPrefix()
            // The editor does not throw: what Kotlin caught as a failure is its outcome.
            let outcome = await editor.renameTextStyle(
                plate: state.objects.map { $0.placed() },
                index: index,
                oldName: oldName,
                newName: newName,
                profiles: profiles,
                prefix: prefix
            )
            if Task.isCancelled {
                sceneFiles.deleteImport(prefix: prefix)
                return renamed
            }
            let made: PlateObject? = if case .success(let success) = outcome, success.objects.count == 1 {
                success.objects[0].toPlateObjectOf(source)
            } else {
                nil
            }
            guard let made else {
                sceneFiles.deleteImport(prefix: prefix)
                continue
            }
            var replaced = false
            repository.update { now in
                replaced = now.objects.withMesh(mesh) != nil
                if !replaced { return }
                now.objects = now.objects.map { $0.mesh == mesh ? made : $0 }
                // The selection follows the object to its new files.
                now.selectedInstances = LinkedHashSet(
                    now.selectedInstances.map { $0.mesh == mesh ? PlateInstanceId(mesh: made.mesh, instance: $0.instance) : $0 }
                )
                now.selectedPart = now.selectedPart.map { $0.mesh == mesh ? ObjectPartId(mesh: made.mesh, index: $0.index) : $0 }
                now.selectedRange = now.selectedRange.map { $0.mesh == mesh ? LayerRangeId(mesh: made.mesh, index: $0.index) : $0 }
            }
            if replaced { renamed[mesh] = made.mesh } else { sceneFiles.deleteImport(prefix: prefix) }
        }
        return renamed
    }
}

extension PlateObject {
    /// Whether a volume of the object is a text (ModelVolume::is_text()).
    fileprivate func hasText() -> Bool {
        volume.emboss?.kind == .text || parts.contains { $0.emboss?.kind == .text }
    }
}

/// make_unique_name() of EmbossStyleManager.cpp: [name], or "Text style" for
/// none, numbered " (2)", " (3)", ... while a style of [styles] has it.
public func makeUniqueName(_ styles: [TextStyle], _ name: String) -> String {
    func isUnique(_ name: String) -> Bool { !styles.contains { $0.name == name } }
    // Style name can't be empty so default name is set
    var base = name.ifEmpty("Text style")
    // When name is already unique, nothing need to be changed
    if isUnique(base) { return base }
    // when there is previous version of style name only find number
    let pos = base.utf16.lastIndex { $0 == 0x20 || $0 == 0x28 }.map { base.utf16.distance(from: base.utf16.startIndex, to: $0) } ?? -1
    if base.hasSuffix(")") && pos >= 0 {
        // short name by ord number
        base = base.substring(0, pos)
    }
    var order = 1 // start with value 2 to represents same font name
    var newName: String
    repeat {
        order += 1
        newName = "\(base) (\(order))"
    } while !isUnique(newName)
    return newName
}

extension TextStyle {
    /// StyleManager::Style::operator==(), by which the text tool tells a modified
    /// style: the name and the font, FontProp's values (the size, boldness and
    /// skew nearly), the projection, and the distance and angle. A face of a font
    /// collection is a font of its own here, as the desktop app's wxFont
    /// descriptor names the face.
    public func sameStyleAs(_ other: TextStyle) -> Bool {
        name == other.name && fontPath == other.fontPath && collectionNumber == other.collectionNumber &&
            charGap == other.charGap && lineGap == other.lineGap && perGlyph == other.perGlyph &&
            horizontalAlign == other.horizontalAlign && verticalAlign == other.verticalAlign &&
            isApprox(sizeInMm, other.sizeInMm) && isApprox(boldness, other.boldness) && isApprox(skew, other.skew) &&
            depth == other.depth && useSurface == other.useSurface && distance == other.distance && angle == other.angle
    }
}

/// is_approx() of libslic3r with its EPSILON; two unset values are alike.
private func isApprox(_ value: Double?, _ test: Double?) -> Bool {
    guard let value, let test else { return value == test }
    return abs(value - test) < approxEpsilon
}

private let approxEpsilon = 1e-4
