// Port of :core:model TextureImport.kt of the Android version.

/// TextureFilamentKind of TextureImportDialog: a filament of the project, or one the dialog adds when it is confirmed.
public enum TextureFilamentKind: Hashable, Sendable, CaseIterable {
    case existingPhysical
    case existingMixed
    case newPhysical
    case newMixed

    /// texture_entry_is_physical()
    public var physical: Bool { self == .existingPhysical || self == .newPhysical }

    /// texture_entry_is_mixed()
    public var mixed: Bool { !physical }
}

/// TextureFilamentEntry: a filament TextureImportDialog can map a colour to.
/// `projectIndex` is its place among the project's filaments, -1 for a new
/// one; `color` is "#RRGGBB"; `name` the preset's label, empty for "Filament
/// %d"; `presetName` the preset a new physical filament takes. A mixed one
/// names its components (1-based dialog indices) and their ratios in percent.
public struct TextureFilamentEntry: Hashable, Sendable {
    public var kind: TextureFilamentKind
    public var projectIndex: Int
    public var color: String
    public var name: String
    public var type: String
    public var presetName: String
    public var mixedComponents: [Int]
    public var mixedRatios: [Int]

    public init(
        kind: TextureFilamentKind,
        projectIndex: Int = -1,
        color: String,
        name: String = "",
        type: String = "",
        presetName: String = "",
        mixedComponents: [Int] = [],
        mixedRatios: [Int] = []
    ) {
        self.kind = kind
        self.projectIndex = projectIndex
        self.color = color
        self.name = name
        self.type = type
        self.presetName = presetName
        self.mixedComponents = mixedComponents
        self.mixedRatios = mixedRatios
    }
}

/// What TextureImportDialog opens on: the project's `filaments`, the preset a
/// new physical filament takes, and the textured mesh in its own colours for
/// the "Original" view (a mesh file and its colours file; nil when they could
/// not be written), with its textures when it has them and no colours of its
/// own (`originalTexture`, the texture file of set_texture_render_data()).
public struct TextureImportQuestion: Hashable, Sendable {
    public var filaments: [TextureFilamentEntry]
    public var defaultPreset: String
    public var originalMesh: ScenePath?
    public var originalColors: ScenePath?
    public var originalTexture: ScenePath?

    public init(
        filaments: [TextureFilamentEntry],
        defaultPreset: String = "",
        originalMesh: ScenePath? = nil,
        originalColors: ScenePath? = nil,
        originalTexture: ScenePath? = nil
    ) {
        self.filaments = filaments
        self.defaultPreset = defaultPreset
        self.originalMesh = originalMesh
        self.originalColors = originalColors
        self.originalTexture = originalTexture
    }
}

/// The question of an OBJ file whose MTL files or textures the app could not
/// read (Android's document picker gives the app the picked file alone): the
/// file's `name`, the names of the `missing` files as it gives them, and the
/// folder that holds it, for the folder picker to open in.
public struct ObjFolderQuestion: Hashable, Sendable {
    public var name: String
    public var missing: [String]
    public var folder: ExternalDocumentReference?

    public init(name: String, missing: [String], folder: ExternalDocumentReference? = nil) {
        self.name = name
        self.missing = missing
        self.folder = folder
    }
}

/// The mesh repair question's answer (TexturePaintingSettings::MeshRepairDecision).
public enum TextureMeshRepair: Hashable, Sendable, CaseIterable { case ask, importWithoutRepair, repairAndImport }

/// TextureImportDialog's parameters for a computation: `colorCount` colours, 0 for "Auto", and the smooth level, 0 to 10.
public struct TexturePaintingRequest: Hashable, Sendable {
    public var colorCount: Int
    public var smooth: Int
    public var repair: TextureMeshRepair

    public init(colorCount: Int = 0, smooth: Int = TextureMapping.defaultSmooth, repair: TextureMeshRepair = .ask) {
        self.colorCount = colorCount
        self.smooth = smooth
        self.repair = repair
    }
}

/// A computation of TextureImportDialog.
public enum TexturePaintingOutcome: Hashable, Sendable {
    /// The painting's colours ("#RRGGBB") and its mesh, whose colours file has them for palette.
    case painted(Painted)
    public struct Painted: Hashable, Sendable {
        public var clusterColors: [String]
        public var mesh: ScenePath
        public var colors: ScenePath

        public init(clusterColors: [String], mesh: ScenePath, colors: ScenePath) {
            self.clusterColors = clusterColors
            self.mesh = mesh
            self.colors = colors
        }
    }

    /// The mesh has open boundaries: the dialog asks whether it is repaired first.
    case repairRequired

    case cancelled

    case failed
}

/// TextureImportDialog's answer for a file: OK paints its objects with the
/// filament (from 0, among the project's filaments once the dialog's new ones
/// were added; -1 for none) of each colour of the last computation; "Skip
/// Matching" imports the geometry alone; a failed first computation imports the
/// geometry alone with a warning.
public struct TextureImportChoice: Hashable, Sendable {
    public var answer: TextureImportAnswer
    public var clusterFilaments: [Int]

    public init(answer: TextureImportAnswer, clusterFilaments: [Int] = []) {
        self.answer = answer
        self.clusterFilaments = clusterFilaments
    }
}

public enum TextureImportAnswer: Hashable, Sendable, CaseIterable { case confirmed, skipped, failed }

/// A row of the dialog's filament mapping (FilamentMatch): the colour of the
/// painting `cluster` and the dialog index of the filament it prints with, -1
/// for none, with their CIEDE2000 difference.
public struct TextureMatch: Hashable, Sendable {
    public var cluster: Int
    public var clusterColor: String
    public var filament: Int
    public var deltaE: Double

    public init(cluster: Int, clusterColor: String, filament: Int = -1, deltaE: Double = 0.0) {
        self.cluster = cluster
        self.clusterColor = clusterColor
        self.filament = filament
        self.deltaE = deltaE
    }
}

/// The filaments of TextureImportDialog and its mapping: `entries` are
/// m_filament_entries, whose places are the dialog indices, the project's
/// `existingCount` first and then the ones the dialog adds; `matches` are
/// m_current_matches, one row per colour; `filamentsDropped` is
/// m_filaments_dropped, set when the last match ran into the filament limit.
public struct TextureMapping: Hashable, Sendable {
    public var entries: [TextureFilamentEntry]
    public var existingCount: Int
    public var matches: [TextureMatch]
    public var defaultPreset: String
    public var filamentsDropped: Bool

    public init(
        entries: [TextureFilamentEntry],
        // Kotlin's default is entries.size, which a Swift default cannot name: nil stands for it.
        existingCount: Int? = nil,
        matches: [TextureMatch] = [],
        defaultPreset: String = "",
        filamentsDropped: Bool = false
    ) {
        self.entries = entries
        self.existingCount = existingCount ?? entries.count
        self.matches = matches
        self.defaultPreset = defaultPreset
        self.filamentsDropped = filamentsDropped
    }

    /// can_add_virtual_filament()
    public var canAddFilament: Bool { entries.count < Self.maxFilaments }

    /// has_valid_result() without the painting: every row has a filament.
    public var valid: Bool {
        !matches.isEmpty && matches.allSatisfy { (0..<min(entries.count, Self.maxFilaments)).contains($0.filament) }
    }

    /// compute_display_numbers(): the number each filament will have once the
    /// dialog's are added, as the sidebar orders them: the project's physical
    /// ones, the new physical ones, the project's mixed ones, the new mixed ones.
    public func displayNumbers() -> [Int] {
        var result = [Int](repeating: 0, count: entries.count)
        var next = 1
        func assign(_ kind: TextureFilamentKind, _ byProjectIndex: Bool) {
            let group = entries.indices.filter { entries[$0].kind == kind }
            let ordered = byProjectIndex ? group.stableSorted { entries[$0].projectIndex } : group
            for index in ordered {
                result[index] = next
                next += 1
            }
        }
        assign(.existingPhysical, true)
        assign(.newPhysical, false)
        assign(.existingMixed, true)
        assign(.newMixed, false)
        return result
    }

    /// on_computation_complete() for a painting of `clusterColors`: the
    /// filaments the previous computation added go, and the colours are matched
    /// anew and shown by filament.
    public func computed(_ clusterColors: [String], _ autoMerge: Bool) -> TextureMapping {
        edit { editor in
            editor.matches.removeAll()
            while editor.entries.count > existingCount { editor.entries.removeLast() }
            editor.doAutoMatch(clusterColors, autoMerge)
            editor.compactUsedVirtualFilaments()
            editor.sortCurrentMatchesByFilamentIndex()
        }
    }

    /// on_auto_merge_toggled(): the colours are matched again, the rows keeping their order.
    public func autoMerged(_ clusterColors: [String], _ autoMerge: Bool) -> TextureMapping {
        edit { editor in
            let previous = editor.matches
            editor.doAutoMatch(clusterColors, autoMerge)
            editor.restoreCurrentMatchOrder(previous)
            editor.compactUsedVirtualFilaments()
        }
    }

    /// The filament popup's choice of the filament at `filament` for the row `row`.
    public func select(_ row: Int, _ filament: Int) -> TextureMapping {
        if !matches.indices.contains(row) || !entries.indices.contains(filament) { return self }
        var copy = self
        copy.matches[row].filament = filament
        return copy
    }

    /// The popup's "+ Add Material": a new physical filament of `color` for the row `row`.
    public func addMaterial(_ row: Int, _ color: String) -> TextureMapping {
        edit { editor in
            let added = editor.addVirtualFilament(Self.normalizeColor(color))
            if added < 0 { return }
            if editor.matches.indices.contains(row) { editor.matches[row].filament = added }
        }
    }

    /// apply_auto_standard_mix(): each row whose colour has a recipe of PLA
    /// Basic base colours (`recipes`, by row, from lookup_standard_recipe())
    /// prints with a mix of them, made of the PLA Basic filaments of those
    /// colours there are or new ones, and reusing a mix of the same components
    /// and ratios. `changed` tells whether a row took a mix (m_auto_mix_applied).
    public func autoMixed(_ recipes: [StandardRecipe?]) -> AutoMix {
        var changed = false
        let mixed = edit { editor in
            editor.filamentsDropped = false
            func findOrAddBasePhysical(_ color: String) -> Int {
                let normalized = Self.normalizeColor(color)
                if let existing = editor.entries.firstIndex(where: {
                    $0.kind.physical && Self.normalizeColor($0.color) == normalized && $0.plaBasic
                }) { return existing }
                let added = editor.addVirtualFilament(normalized, defaultPreset)
                if editor.entries.indices.contains(added) {
                    editor.entries[added].type = Self.plaBasicType
                    editor.entries[added].name = Self.defaultVirtualFilamentName
                }
                return added
            }

            func findExistingMixed(_ components: [Int], _ ratios: [Int]) -> Int {
                editor.entries.firstIndex { entry in
                    entry.kind.mixed && entry.mixedComponents == components.map { $0 + 1 } && entry.mixedRatios == ratios
                } ?? -1
            }
            for row in editor.matches.indices {
                guard let recipe = recipes.getOrNull(row) ?? nil else { continue }
                if recipe.colors.count < 2 { continue }
                var components: [Int] = []
                var ratios: [Int] = []
                for (at, color) in recipe.colors.enumerated() {
                    let component = findOrAddBasePhysical(color)
                    if component < 0 {
                        components.removeAll()
                        break
                    }
                    components.append(component)
                    ratios.append(recipe.ratios.getOrNull(at) ?? 0)
                }
                if components.count < 2 || components.count != ratios.count { continue }
                var mix = findExistingMixed(components, ratios)
                if mix < 0 { mix = editor.addVirtualMixedFilament(recipe.matchedColor, components, ratios) }
                if mix < 0 { continue }
                editor.matches[row] = editor.matched(editor.matches[row], mix)
                changed = true
            }
            if changed { editor.compactUsedVirtualFilaments() }
        }
        return AutoMix(mapping: mixed, changed: changed)
    }

    /// apply_auto_standard_mix()'s result: the mapping, and whether a row took a mix.
    public struct AutoMix: Hashable, Sendable {
        public var mapping: TextureMapping
        public var changed: Bool

        public init(mapping: TextureMapping, changed: Bool) {
            self.mapping = mapping
            self.changed = changed
        }
    }

    /// reset_auto_mix(): the rows let go of their mixes and the colours are
    /// matched again, as before the one-click mix, the rows keeping their order.
    public func autoMixReset(_ clusterColors: [String], _ autoMerge: Bool) -> TextureMapping {
        edit { editor in
            for index in editor.matches.indices {
                let filament = editor.matches[index].filament
                if editor.entries.indices.contains(filament) && editor.entries[filament].kind.mixed { editor.matches[index].filament = -1 }
            }
            let previous = editor.matches
            editor.doAutoMatch(clusterColors, autoMerge)
            editor.restoreCurrentMatchOrder(previous)
            editor.compactUsedVirtualFilaments()
        }
    }

    /// set_missing_physical_calculator() of add_decomposed_mixed_filament(): the
    /// base colours of `result` no physical filament of the dialog is an
    /// official Bambu Lab basic one of; `official` tells it of the project's
    /// physical filaments, by their place.
    public func decomposeNewPhysical(_ result: ColorDecomposeResult, _ official: [Bool]) -> Int {
        result.components.count { component in component.filament <= 0 && officialBasicOf(entries, component.color, official) < 0 }
    }

    /// The first physical filament of `color` whose preset is an official Bambu Lab basic one (texture_entry_official_basic()), -1 for none.
    private func officialBasicOf(_ entries: [TextureFilamentEntry], _ color: String, _ official: [Bool]) -> Int {
        let normalized = Self.normalizeColor(color)
        return entries.firstIndex { entry in
            if !entry.kind.physical || Self.normalizeColor(entry.color) != normalized { return false }
            return switch entry.kind {
            case .newPhysical:
                entry.name.contains(ColorDecomposeDialogState.bambuPresetPrefix + Self.plaBasicType) ||
                    entry.name.contains(ColorDecomposeDialogState.bambuPresetPrefix + Self.petgBasicType)
            default: official.getOrNull(entry.projectIndex) ?? false
            }
        } ?? -1
    }

    /// add_decomposed_mixed_filament() after ColorDecomposeDialog's OK for the
    /// row `row`: the components that are project filaments stay them, a base
    /// colour takes an official basic filament of its colour or a new one, and
    /// the row prints with a new mix of them in `result`'s colour.
    public func decomposed(_ row: Int, _ result: ColorDecomposeResult, _ official: [Bool]) -> TextureMapping {
        edit { editor in
            if !editor.matches.indices.contains(row) { return }
            let physical = editor.entries.indices.filter { editor.entries[$0].kind == .existingPhysical }
            if physical.isEmpty { return }
            var components: [Int] = []
            var ratios: [Int] = []
            for component in result.components {
                ratios.append(component.ratio)
                if component.filament > 0 {
                    guard let index = physical.getOrNull(component.filament - 1) else { return }
                    components.append(index)
                    continue
                }
                let hex = Self.normalizeColor(component.color)
                var existing = officialBasicOf(editor.entries, hex, official)
                if existing < 0 {
                    existing = editor.addVirtualFilament(hex)
                    if existing < 0 { return }
                }
                components.append(existing)
            }
            if components.count < 2 || components.count != ratios.count { return }
            let mix = editor.addVirtualMixedFilament(Self.normalizeColor(result.matchedColor), components, ratios)
            if mix < 0 { return }
            editor.matches[row].filament = mix
        }
    }

    /// on_ok_clicked(): the rows' matches with their differences, and only the
    /// added filaments the rows use.
    public func confirmed() -> TextureMapping {
        edit { editor in
            for index in editor.matches.indices {
                let match = editor.matches[index]
                if editor.entries.indices.contains(match.filament) {
                    editor.matches[index].deltaE = deltaE2000(match.clusterColor, editor.entries[match.filament].color)
                } else {
                    editor.matches[index].filament = -1
                    editor.matches[index].deltaE = 0.0
                }
            }
            editor.compactUsedVirtualFilaments()
        }
    }

    private func edit(_ change: (Editor) -> Void) -> TextureMapping {
        let editor = Editor(self)
        change(editor)
        var copy = self
        copy.entries = editor.entries
        copy.matches = editor.matches
        copy.filamentsDropped = editor.filamentsDropped
        return copy
    }

    /// The dialog's members the matching changes, and its methods that change them.
    private final class Editor {
        var entries: [TextureFilamentEntry]
        var matches: [TextureMatch]
        var filamentsDropped: Bool
        // What Kotlin's inner class reads of the mapping it edits.
        private let existingCount: Int
        private let defaultPreset: String

        init(_ mapping: TextureMapping) {
            entries = mapping.entries
            matches = mapping.matches
            filamentsDropped = mapping.filamentsDropped
            existingCount = mapping.existingCount
            defaultPreset = mapping.defaultPreset
        }

        /// find_closest_filament_index()
        func findClosestFilamentIndex(_ color: String) -> Int {
            var best = -1
            var bestDelta = Double.greatestFiniteMagnitude
            for index in 0..<min(entries.count, maxFilaments) {
                let delta = deltaE2000(color, entries[index].color)
                if delta < bestDelta {
                    bestDelta = delta
                    best = index
                }
            }
            return best
        }

        /// add_virtual_filament(): a new physical filament of `color`, unless the limit is reached.
        func addVirtualFilament(_ color: String, _ presetName: String = "") -> Int {
            if entries.count >= maxFilaments {
                filamentsDropped = true
                return -1
            }
            entries.append(TextureFilamentEntry(
                kind: .newPhysical,
                color: normalizeColor(color),
                name: defaultVirtualFilamentName,
                presetName: presetName.ifEmpty(defaultPreset)
            ))
            return entries.count - 1
        }

        /// add_virtual_mixed_filament(): a new mix of `components` (dialog
        /// indices of physical filaments) in `ratios`, of `color`, unless the
        /// limit is reached.
        func addVirtualMixedFilament(_ color: String, _ components: [Int], _ ratios: [Int]) -> Int {
            if components.count < 2 || components.count != ratios.count { return -1 }
            if components.contains(where: { !entries.indices.contains($0) || !entries[$0].kind.physical }) { return -1 }
            if entries.count >= maxFilaments {
                filamentsDropped = true
                return -1
            }
            entries.append(TextureFilamentEntry(
                kind: .newMixed,
                color: normalizeColor(color),
                name: defaultVirtualFilamentName,
                mixedComponents: components.map { $0 + 1 },
                mixedRatios: ratios
            ))
            return entries.count - 1
        }

        /// A match of `cluster` to the filament at `filament`, whose difference counts nothing for a filament the dialog adds.
        func matched(_ match: TextureMatch, _ filament: Int) -> TextureMatch {
            var copy = match
            copy.filament = filament
            if !entries.indices.contains(filament) { return copy }
            copy.deltaE = filament >= existingCount ? 0.0 : deltaE2000(match.clusterColor, entries[filament].color)
            return copy
        }

        /// do_auto_match()
        func doAutoMatch(_ clusterColors: [String], _ autoMerge: Bool) {
            if clusterColors.isEmpty { return }
            filamentsDropped = false
            compactUsedVirtualFilaments()
            let previousMatches = matches
            var previousVirtualByCluster: [String: Int] = [:]
            for match in previousMatches {
                if match.filament >= existingCount && match.filament < entries.count && entries[match.filament].kind.physical {
                    previousVirtualByCluster[match.clusterColor] = match.filament
                }
            }
            func findVirtualFilamentByColor(_ color: String) -> Int {
                entries.indices.dropFirst(existingCount).first { entries[$0].color == color && entries[$0].kind.physical } ?? -1
            }

            func getOrAddVirtualFilament(_ color: String) -> Int {
                if let previous = previousVirtualByCluster[color], previous >= existingCount && previous < entries.count { return previous }
                let existing = findVirtualFilamentByColor(color)
                if existing >= 0 { return existing }
                return addVirtualFilament(color)
            }

            matches.removeAll()
            if autoMerge {
                // match_clusters_to_filaments() over the project's filaments.
                for (cluster, color) in clusterColors.enumerated() {
                    var best = TextureMatch(cluster: cluster, clusterColor: color, deltaE: 1e9)
                    for index in 0..<min(existingCount, entries.count) {
                        let delta = deltaE2000(color, entries[index].color)
                        if delta < best.deltaE {
                            best.filament = index
                            best.deltaE = delta
                        }
                    }
                    matches.append(best)
                }
                // A colour farther than newFilamentThreshold from them gets a filament of its own.
                var virtualColorIndex: [String: Int] = [:]
                for index in matches.indices {
                    let match = matches[index]
                    if match.deltaE <= newFilamentThreshold { continue }
                    let filament: Int
                    if let known = virtualColorIndex[match.clusterColor] {
                        filament = known
                    } else {
                        let added = getOrAddVirtualFilament(match.clusterColor)
                        if added >= 0 { virtualColorIndex[match.clusterColor] = added }
                        filament = added >= 0 ? added : findClosestFilamentIndex(match.clusterColor)
                    }
                    matches[index] = matched(match, filament)
                }
            } else {
                // Every colour a filament of its own, as long as the limit lets it.
                var virtualMap: [String: Int] = [:]
                for (cluster, color) in clusterColors.enumerated() {
                    let filament: Int
                    if let known = virtualMap[color] {
                        filament = known
                    } else {
                        let added = getOrAddVirtualFilament(color)
                        if added >= 0 { virtualMap[color] = added }
                        filament = added >= 0 ? added : findClosestFilamentIndex(color)
                    }
                    matches.append(matched(TextureMatch(cluster: cluster, clusterColor: color), filament))
                }
            }
        }

        /// compact_used_virtual_filaments(): the filaments the dialog added that
        /// no row uses (nor a mixed one a row uses) go, and the rest close up.
        func compactUsedVirtualFilaments() {
            if matches.isEmpty { return }
            let oldEntries = entries
            func validNewMixed(_ entry: TextureFilamentEntry) -> Bool {
                if entry.kind != .newMixed { return true }
                if entry.mixedComponents.count < 2 || entry.mixedComponents.count != entry.mixedRatios.count { return false }
                return entry.mixedComponents.allSatisfy { component in
                    oldEntries.indices.contains(component - 1) && oldEntries[component - 1].kind.physical
                }
            }
            // Kotlin's sortedSetOf(): every loop over it goes in ascending order.
            var used: Set<Int> = []
            for match in matches {
                if match.filament >= existingCount && match.filament < oldEntries.count {
                    if oldEntries[match.filament].kind == .newMixed && !validNewMixed(oldEntries[match.filament]) { continue }
                    used.insert(match.filament)
                }
            }
            var addedDependency = true
            while addedDependency {
                addedDependency = false
                for index in used.sorted() {
                    guard let entry = oldEntries.getOrNull(index) else { continue }
                    if entry.kind != .newMixed || !validNewMixed(entry) { continue }
                    for component in entry.mixedComponents {
                        let componentIndex = component - 1
                        if componentIndex >= existingCount && componentIndex < oldEntries.count && used.insert(componentIndex).inserted {
                            addedDependency = true
                        }
                    }
                }
            }
            var compact = Array(oldEntries.prefix(min(existingCount, oldEntries.count)))
            var oldToNew: [Int: Int] = [:]
            for oldIndex in used.sorted() {
                oldToNew[oldIndex] = compact.count
                compact.append(oldEntries[oldIndex])
            }
            var invalidMixed: Set<Int> = []
            for index in compact.indices {
                let entry = compact[index]
                if entry.kind != .newMixed { continue }
                var valid = entry.mixedComponents.count >= 2 && entry.mixedComponents.count == entry.mixedRatios.count
                var components: [Int] = []
                for component in entry.mixedComponents {
                    let oldComponent = component - 1
                    if oldComponent < 0 {
                        valid = false
                        break
                    }
                    let newComponent = oldToNew[oldComponent] ?? oldComponent
                    if !compact.indices.contains(newComponent) || !compact[newComponent].kind.physical {
                        valid = false
                        break
                    }
                    components.append(newComponent + 1)
                }
                if !valid {
                    invalidMixed.insert(index)
                    continue
                }
                compact[index].mixedComponents = components
            }
            entries = compact
            func findClosestPhysicalFilamentIndex(_ color: String) -> Int {
                var best = -1
                var bestDelta = Double.greatestFiniteMagnitude
                for index in 0..<min(entries.count, maxFilaments) {
                    if !entries[index].kind.physical { continue }
                    let delta = deltaE2000(color, entries[index].color)
                    if delta < bestDelta {
                        bestDelta = delta
                        best = index
                    }
                }
                return best
            }
            for index in matches.indices {
                let match = matches[index]
                var filament = match.filament
                if let moved = oldToNew[filament] {
                    filament = moved
                } else if filament >= existingCount {
                    filament = findClosestFilamentIndex(match.clusterColor)
                }
                if invalidMixed.contains(filament) {
                    let fallback = findClosestPhysicalFilamentIndex(match.clusterColor)
                    filament = fallback >= 0 ? fallback : findClosestFilamentIndex(match.clusterColor)
                }
                // matched() leaves the difference as it is for a filament there is not.
                matches[index] = matched(match, filament)
            }
        }

        /// sort_current_matches_by_filament_index(): by filament, the rows without one last.
        func sortCurrentMatchesByFilamentIndex() {
            matches = matches.stableSorted { lhs, rhs in
                if (lhs.filament < 0) != (rhs.filament < 0) { return rhs.filament < 0 }
                return max(lhs.filament, 0) < max(rhs.filament, 0)
            }
        }

        /// restore_current_match_order(): the rows of the colours shown before keep their order, new ones after.
        func restoreCurrentMatchOrder(_ previous: [TextureMatch]) {
            if previous.isEmpty || matches.count < 2 { return }
            var order: [Int: Int] = [:]
            for (index, match) in previous.enumerated() where match.cluster >= 0 && order[match.cluster] == nil { order[match.cluster] = index }
            matches = matches.stableSorted { lhs, rhs in
                if (order[lhs.cluster] == nil) != (order[rhs.cluster] == nil) { return order[rhs.cluster] == nil }
                return (order[lhs.cluster] ?? 0) < (order[rhs.cluster] ?? 0)
            }
        }
    }

    /// apply_textured_mesh_import_result(): where every filament of the dialog
    /// stands among the project's filaments once the new physical ones were
    /// added before the mixed ones and the new mixed ones after them (-1 for
    /// none).
    public func finalIndices() -> [Int] {
        var remap = [Int](repeating: -1, count: entries.count)
        let existingPhysical = entries.count { $0.kind == .existingPhysical }
        let newPhysical = entries.count { $0.kind == .newPhysical }
        let existingMixed = entries.count { $0.kind == .existingMixed }
        var physicalOrder = 0
        var mixedOrder = 0
        for (index, entry) in entries.enumerated() {
            switch entry.kind {
            case .existingPhysical: remap[index] = entry.projectIndex
            case .existingMixed: remap[index] = entry.projectIndex + newPhysical
            case .newPhysical:
                remap[index] = existingPhysical + physicalOrder
                physicalOrder += 1
            case .newMixed:
                remap[index] = existingPhysical + newPhysical + existingMixed + mixedOrder
                mixedOrder += 1
            }
        }
        return remap
    }

    /// The filament (from 0, among the project's once the new ones were added) of each colour of the painting.
    public func clusterFilaments(_ clusterCount: Int) -> [Int] {
        let remap = finalIndices()
        var result = [Int](repeating: -1, count: clusterCount)
        for match in matches {
            if result.indices.contains(match.cluster) { result[match.cluster] = remap.getOrNull(match.filament) ?? -1 }
        }
        return result
    }

    /// EnforcerBlockerType::ExtruderMax: max_filament_count().
    public static let maxFilaments = 32

    /// m_param_color_count and m_param_smooth to begin with.
    public static let defaultColorCount = 4
    public static let defaultSmooth = 5

    /// do_auto_match(): a colour farther than this from every filament gets its own (CIEDE2000).
    public static let newFilamentThreshold = 5.0

    /// DEFAULT_VIRTUAL_FILAMENT_NAME
    public static let defaultVirtualFilamentName = "Bambu PLA Basic"

    /// DEFAULT_VIRTUAL_FILAMENT_BASIC_TYPE and kDecomposePetgBasicType
    public static let plaBasicType = "PLA Basic"
    public static let petgBasicType = "PETG Basic"

    /// DEFAULT_VIRTUAL_FILAMENT_SHORT_TYPE
    public static let plaShortType = "PLA"

    /// The dialog as it opens on `question`: the project's filaments.
    public static func opened(_ question: TextureImportQuestion) -> TextureMapping {
        TextureMapping(
            entries: question.filaments.map { filament in
                var entry = filament
                entry.color = normalizeColor(filament.color)
                return entry
            },
            defaultPreset: question.defaultPreset
        )
    }

    /// texture_normalize_color_hex(): "#RRGGBB", upper case; grey when empty.
    public static func normalizeColor(_ color: String) -> String {
        if color.isEmpty { return "#808080" }
        let hex = color.hasPrefix("#") ? color : "#\(color)"
        return hex.take(7).uppercased()
    }
}

extension TextureFilamentEntry {
    /// texture_entry_is_pla_basic(): a PLA filament, or one of a Bambu PLA Basic preset.
    public var plaBasic: Bool {
        type == TextureMapping.plaShortType || type == TextureMapping.plaBasicType ||
            name.contains(TextureMapping.plaBasicType) || presetName.contains(TextureMapping.plaBasicType)
    }
}

/// TextureImportState of the dialog.
public enum TextureImportPhase: Hashable, Sendable, CaseIterable { case idle, computing, ready, error }

/// The preview's views (TexturePreviewCanvas::RenderMode): the model in its own
/// colours, the painting's colours, and the colours of the filaments they map
/// to, which a computation shows.
public enum TexturePreviewMode: Hashable, Sendable, CaseIterable { case original, multiColor, filamentMap }

/// TextureImportDialog open on the file `source`, waiting for the load. While
/// the `initial` computation runs, its Cancel cancels the load.
/// `colorCount` and `smooth` are the parameters the user set, and
/// `appliedColorCount` and `appliedSmooth` the ones of the last computation
/// (-1 before one); `clusterColors` and the painted mesh are its result.
public struct TextureImportDialogState: Hashable, Sendable {
    public var source: ModelPath
    public var question: TextureImportQuestion
    public var mapping: TextureMapping
    public var phase: TextureImportPhase
    public var initial: Bool
    /// The running computation's percentage.
    public var progress: Int
    public var colorCount: Int
    public var smooth: Int
    public var appliedColorCount: Int
    public var appliedSmooth: Int
    /// "Auto-merge same filament"
    public var autoMerge: Bool
    /// m_auto_mix_mode, the one-click auto-mix the button offers, and m_auto_mix_applied, which shows its reset.
    public var autoMixMode: TextureAutoMixMode
    public var autoMixApplied: Bool
    public var clusterColors: [String]
    public var paintedMesh: ScenePath?
    public var paintedColors: ScenePath?
    public var view: TexturePreviewMode
    /// The mesh repair question shows.
    public var repairQuestion: Bool
    /// "Computation failed. Please adjust parameters and retry." shows.
    public var failed: Bool

    public init(
        source: ModelPath,
        question: TextureImportQuestion,
        // Kotlin's default is TextureMapping.opened(question), which a Swift default cannot name: nil stands for it.
        mapping: TextureMapping? = nil,
        phase: TextureImportPhase = .computing,
        initial: Bool = true,
        progress: Int = 0,
        colorCount: Int = TextureMapping.defaultColorCount,
        smooth: Int = TextureMapping.defaultSmooth,
        appliedColorCount: Int = -1,
        appliedSmooth: Int = -1,
        autoMerge: Bool = true,
        autoMixMode: TextureAutoMixMode = .cmyw,
        autoMixApplied: Bool = false,
        clusterColors: [String] = [],
        paintedMesh: ScenePath? = nil,
        paintedColors: ScenePath? = nil,
        view: TexturePreviewMode = .original,
        repairQuestion: Bool = false,
        failed: Bool = false
    ) {
        self.source = source
        self.question = question
        self.mapping = mapping ?? TextureMapping.opened(question)
        self.phase = phase
        self.initial = initial
        self.progress = progress
        self.colorCount = colorCount
        self.smooth = smooth
        self.appliedColorCount = appliedColorCount
        self.appliedSmooth = appliedSmooth
        self.autoMerge = autoMerge
        self.autoMixMode = autoMixMode
        self.autoMixApplied = autoMixApplied
        self.clusterColors = clusterColors
        self.paintedMesh = paintedMesh
        self.paintedColors = paintedColors
        self.view = view
        self.repairQuestion = repairQuestion
        self.failed = failed
    }

    /// is_params_dirty(): the parameters changed since the last computation, which Apply has to recompute.
    public var paramsDirty: Bool { appliedColorCount >= 0 && (colorCount != appliedColorCount || smooth != appliedSmooth) }

    /// has_valid_result()
    public var validResult: Bool { paintedMesh != nil && !clusterColors.isEmpty && mapping.valid }

    /// on_ok_clicked() goes on only then.
    public var canConfirm: Bool { phase == .ready && validResult && !paramsDirty }

    public var computing: Bool { phase == .computing }
}

extension TextureImportDialogState {
    /// update_filament_color_map(): the filament map's colour of each colour of the
    /// painting, the colour of the filament its row chose, or its own without one;
    /// nil outside the filament map, which shows the painting's own.
    public func previewPalette() -> [String]? {
        if view != .filamentMap { return nil }
        return clusterColors.enumerated().map { cluster, own in
            mapping.matches.first { $0.cluster == cluster }.flatMap { mapping.entries.getOrNull($0.filament)?.color } ?? own
        }
    }
}
