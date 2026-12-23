// Port of :core:model ColorDecompose.kt of the Android version.

/// DecomposeMode of OrcaSlicer 2.5's ColorDecomposeDialog: a mix of the project's own filaments, or of the standard CMYW or RYBW base colours.
public enum ColorDecomposeMode: Hashable, Sendable, CaseIterable {
    case materialList
    case cmyw
    case rybw
}

/// DecomposeBaseColor; `msgid` is decompose_base_color_display()'s name of it.
public enum DecomposeBaseColor: Hashable, Sendable, CaseIterable {
    case none
    case cyan
    case magenta
    case yellow
    case white
    case red
    case green
    case blue

    public var msgid: String {
        switch self {
        case .none: ""
        case .cyan: "Cyan"
        case .magenta: "Magenta"
        case .yellow: "Yellow"
        case .white: "White"
        case .red: "Red"
        case .green: "Green"
        case .blue: "Blue"
        }
    }
}

/// DecomposeComponent: its colour ("#RRGGBB"), its share in percent, the
/// physical filament it is (numbered from 1 among the physical filaments the
/// dialog was given, -1 for a standard base colour) and that base colour.
public struct DecomposeComponent: Hashable, Sendable {
    public var color: String
    public var ratio: Int
    public var filament: Int
    public var base: DecomposeBaseColor

    public init(color: String, ratio: Int, filament: Int = -1, base: DecomposeBaseColor = .none) {
        self.color = color
        self.ratio = ratio
        self.filament = filament
        self.base = base
    }
}

/// DecomposeMissingComponent: a standard base colour the project has no
/// filament of, which the sidebar's OK adds as a physical filament: the
/// component of the mix it becomes, its official colour, the preset it takes
/// (empty for the default one), and the colour and basic type the question
/// names it by ("%1% %2%", "Color and filament type").
public struct DecomposeMissingComponent: Hashable, Sendable {
    public var component: Int
    public var color: String
    public var preset: String
    public var base: DecomposeBaseColor
    public var basicType: String

    public init(component: Int, color: String, preset: String, base: DecomposeBaseColor, basicType: String) {
        self.component = component
        self.color = color
        self.preset = preset
        self.base = base
        self.basicType = basicType
    }
}

/// ColorDecomposeResult of a mode. `newPhysical` is
/// count_decompose_new_physical_filaments(), which the filament limit warning
/// counts; `mix` is what prepare_decompose_mixed_result() makes of it for the
/// sidebar (components numbered from 1 among all filaments, 0 for each one of
/// `missing`), nil when it makes none.
public struct ColorDecomposeResult: Hashable, Sendable {
    public var mode: ColorDecomposeMode
    public var matchedColor: String
    public var components: [DecomposeComponent]
    public var newPhysical: Int
    public var mix: MixedFilament?
    public var missing: [DecomposeMissingComponent]

    public init(
        mode: ColorDecomposeMode,
        matchedColor: String,
        components: [DecomposeComponent],
        newPhysical: Int = 0,
        mix: MixedFilament? = nil,
        missing: [DecomposeMissingComponent] = []
    ) {
        self.mode = mode
        self.matchedColor = matchedColor
        self.components = components
        self.newPhysical = newPhysical
        self.mix = mix
        self.missing = missing
    }
}

/// What ColorDecomposeDialog shows for `target`: the physical filaments with
/// the types the dialog goes by (filament_type_for_color_decompose()) and
/// whether their preset is an official Bambu Lab basic one; the `source`
/// filament among them, -1 for none; the number of filaments of the plate;
/// the type the `results` were computed for, and the result of each mode in
/// `ColorDecomposeMode`'s order.
public struct ColorDecomposition: Hashable, Sendable {
    public var target: String
    public var colors: [String]
    public var names: [String]
    public var types: [String]
    public var official: [Bool]
    public var source: Int
    public var filamentCount: Int
    public var preferredType: String
    public var results: [ColorDecomposeResult]

    public init(
        target: String,
        colors: [String],
        names: [String],
        types: [String],
        official: [Bool] = [],
        source: Int = -1,
        // Kotlin's default is colors.size, which a Swift default cannot name: nil stands for it.
        filamentCount: Int? = nil,
        preferredType: String,
        results: [ColorDecomposeResult]
    ) {
        self.target = target
        self.colors = colors
        self.names = names
        self.types = types
        self.official = official
        self.source = source
        self.filamentCount = filamentCount ?? colors.count
        self.preferredType = preferredType
        self.results = results
    }

    public func result(_ mode: ColorDecomposeMode) -> ColorDecomposeResult? { results.getOrNull(mode.ordinal) }
}

/// lookup_standard_recipe() of a colour: the colour the recipe gives, and its base colours with their shares.
public struct StandardRecipe: Hashable, Sendable {
    public var matchedColor: String
    public var colors: [String]
    public var ratios: [Int]

    public init(matchedColor: String, colors: [String], ratios: [Int]) {
        self.matchedColor = matchedColor
        self.colors = colors
        self.ratios = ratios
    }
}

/// The texture import's one-click auto-mix (TextureAutoMixMode), with
/// auto_mix_mode_label()'s text; CMYW is the one the dialog starts with.
public enum TextureAutoMixMode: Hashable, Sendable, CaseIterable {
    case cmyw
    case rybw

    public var mode: ColorDecomposeMode {
        switch self {
        case .cmyw: .cmyw
        case .rybw: .rybw
        }
    }

    public var msgid: String {
        switch self {
        case .cmyw: "One-click CMYW auto-mix"
        case .rybw: "One-click RYBW auto-mix"
        }
    }
}

/// An entry of the dialog's type list (create_filament_selector()): a group
/// title, which cannot be chosen, or a type by the name of the filament that
/// has it.
public struct DecomposeTypeItem: Hashable, Sendable {
    public var label: String
    public var type: String
    public var title: Bool

    public init(label: String, type: String, title: Bool = false) {
        self.label = label
        self.type = type
        self.title = title
    }
}

/// ColorDecomposeDialog of OrcaSlicer 2.5 as it is used: the type its results
/// go by, the mode cards it shows, the mode chosen, and whether OK goes on or
/// the filament limit stops it.
public struct ColorDecomposeDialogState: Hashable, Sendable {
    public var decomposition: ColorDecomposition
    public var selected: ColorDecomposeMode

    public init(decomposition: ColorDecomposition, selected: ColorDecomposeMode = .materialList) {
        self.decomposition = decomposition
        self.selected = selected
    }

    /// update_card_visibility(): the material list wants two other filaments of the type; CMYW and RYBW want PLA Basic.
    public var visible: [ColorDecomposeMode] {
        let preferred = decomposition.preferredType
        let sameType = decomposition.types.enumerated().count { index, type in
            index != decomposition.source && Self.materialTypeMatches(type, preferred)
        }
        var modes: [ColorDecomposeMode] = []
        if sameType >= 2 { modes.append(.materialList) }
        if preferred == Self.plaBasicType {
            modes.append(.cmyw)
            modes.append(.rybw)
        }
        return modes
    }

    /// m_result: the chosen mode's result.
    public var result: ColorDecomposeResult? { decomposition.result(selected) }

    /// select_mode()
    public func select(_ mode: ColorDecomposeMode) -> ColorDecomposeDialogState {
        var copy = self
        copy.selected = mode
        return copy
    }

    /// update_card_visibility() after another type: a chosen mode whose card
    /// hides gives way to the first one shown.
    public func shown() -> ColorDecomposeDialogState {
        let shown = visible
        if shown.isEmpty || shown.contains(selected) { return self }
        var copy = self
        copy.selected = shown[0]
        return copy
    }

    /// update_filament_limit_warning(): a result of two components or more
    /// makes a mixed filament, and the base colours `newPhysical` adds with it
    /// must fit under `maxFilaments` beside the `filamentCount` there are.
    public func limitExceeded(_ filamentCount: Int, _ maxFilaments: Int, _ newPhysical: Int) -> Bool {
        guard let current = result else { return false }
        return current.components.count >= 2 && filamentCount + newPhysical + 1 > maxFilaments
    }

    /// update_ok_button_state(): a card shows and the limit lets the mix be made.
    public func canConfirm(_ filamentCount: Int, _ maxFilaments: Int, _ newPhysical: Int) -> Bool {
        !visible.isEmpty && !limitExceeded(filamentCount, maxFilaments, newPhysical)
    }

    /// kDecomposePlaBasicType
    public static let plaBasicType = "PLA Basic"

    /// kDecomposeBambuPresetPrefix
    public static let bambuPresetPrefix = "Bambu "

    /// The dialog as it opens on `decomposition`, its first card shown chosen.
    public static func opened(_ decomposition: ColorDecomposition) -> ColorDecomposeDialogState {
        ColorDecomposeDialogState(decomposition: decomposition).shown()
    }

    /// material_type_matches()
    public static func materialTypeMatches(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return false }
        return a == b || a == "\(b) Basic" || b == "\(a) Basic"
    }

    /// create_filament_selector(): "Project Filament List" with a filament
    /// of each type, then "Standard Mode Recommendations" with Bambu PLA
    /// Basic; the titles are msgids.
    public static func typeItems(_ names: [String], _ types: [String]) -> [DecomposeTypeItem] {
        var items: [DecomposeTypeItem] = []
        items.append(DecomposeTypeItem(label: "Project Filament List", type: "", title: true))
        var seen: Set<String> = []
        for (index, name) in names.enumerated() {
            let type = types.getOrNull(index) ?? "PLA"
            if seen.insert(type).inserted { items.append(DecomposeTypeItem(label: name, type: type)) }
        }
        items.append(DecomposeTypeItem(label: "Standard Mode Recommendations", type: "", title: true))
        items.append(DecomposeTypeItem(label: bambuPresetPrefix + plaBasicType, type: plaBasicType))
        return items
    }
}
