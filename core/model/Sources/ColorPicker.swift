// Port of :core:model ColorPicker.kt of the Android version.

import Foundation

/*
 * OrcaSlicer 2.5's colour picker: ColorPickerDialog.cpp/.hpp, which opens it
 * and keeps its favorites, and the page it shows,
 * resources/web/dialog/ColorPickerDialog (colorpicker-model.js for the state
 * below, colorpicker.js for what its controls do with it).
 */

/// COLOR_PICKER_MAX_GRADIENT_COLORS (ColorPickerDialog.hpp), MAX_GRADIENT_COLORS of colorpicker-model.js.
public let colorPickerMaxGradientColors = 7

/// colorpicker-model.js's NEW_GRADIENT_HUE_SHIFT: the hue step of every colour a gradient gains.
public let newGradientHueShift = 75.0

/// ColorPickerOptions: what a caller lets the picker choose.
public struct ColorPickerOptions: Hashable, Sendable {
    public var allowGradient: Bool
    public var allowAlpha: Bool
    public var maxGradientColors: Int

    public init(
        allowGradient: Bool = false,
        allowAlpha: Bool = false,
        maxGradientColors: Int = colorPickerMaxGradientColors
    ) {
        self.allowGradient = allowGradient
        self.allowAlpha = allowAlpha
        self.maxGradientColors = maxGradientColors
    }

    /// gradient_color_limit()
    public var gradientColorLimit: Int { min(max(maxGradientColors, 2), colorPickerMaxGradientColors) }

    /// supports_gradient()
    public func supportsGradient(_ count: Int) -> Bool { allowGradient && count >= 2 && count <= gradientColorLimit }
}

/// The "type" of a selection: one colour, or a gradient of several in order.
public enum ColorSelectionType: Hashable, Sendable, CaseIterable {
    case solid
    case gradient

    public var value: String {
        switch self {
        case .solid: "solid"
        case .gradient: "gradient"
        }
    }

    public static func of(_ value: String) -> ColorSelectionType? { allCases.first { $0.value == value } }
}

/// ColorSelection as the page and the app configuration hold it, {type,
/// colors}: a solid has one colour, a gradient 2 to 7; a normalized one has
/// each as "#RRGGBBAA" in capitals.
public struct ColorSelection: Hashable, Sendable {
    public var type: ColorSelectionType
    public var colors: [String]

    public init(type: ColorSelectionType, colors: [String]) {
        self.type = type
        self.colors = colors
    }

    public static func solid(_ color: String) -> ColorSelection { ColorSelection(type: .solid, colors: [color]) }
}

/// A colour of the page as its bytes, colorpicker-model.js's [r, g, b, a].
public struct ColorBytes: Hashable, Sendable {
    public var red: Int
    public var green: Int
    public var blue: Int
    public var alpha: Int

    public init(red: Int, green: Int, blue: Int, alpha: Int = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public var rgb: [Int] { [red, green, blue] }

    public func toColorRgba() -> ColorRgba {
        ColorRgba(red: Float(red) / 255, green: Float(green) / 255, blue: Float(blue) / 255, alpha: Float(alpha) / 255)
    }
}

/// The functions of colorpicker-model.js.
public enum ColorPickerModel {
    // iOS: Kotlin's HEX, "^#[0-9a-f]{6}([0-9a-f]{2})?$" whatever the case,
    // checked unit by unit: Regex is not Sendable, and a palette asks for hundreds at once.
    private static func matchesHex(_ hex: [UInt16]) -> Bool {
        (hex.count == 7 || hex.count == 9) && hex[0] == 0x23 && hex.dropFirst().allSatisfy {
            (0x30...0x39).contains($0) || (0x41...0x46).contains($0) || (0x61...0x66).contains($0)
        }
    }

    /// parseHex(): "#RRGGBB" (opaque) or "#RRGGBBAA"; null for anything else.
    public static func parseHex(_ hex: String?) -> ColorBytes? {
        guard let units = hex.map({ Array($0.utf16) }), matchesHex(units) else { return nil }
        func byte(_ offset: Int) -> Int { Int(String(decoding: units[offset..<offset + 2], as: UTF16.self), radix: 16)! }
        return ColorBytes(red: byte(1), green: byte(3), blue: byte(5), alpha: units.count == 7 ? 255 : byte(7))
    }

    /// toHex(): "#RRGGBBAA" in capitals.
    public static func toHex(_ color: ColorBytes) -> String {
        "#" + [color.red, color.green, color.blue, color.alpha].map { byte in
            let text = String(byte, radix: 16)
            return String(repeating: "0", count: max(0, 2 - text.count)) + text
        }.joined().uppercased()
    }

    /// normalizeSelection(), and color_selection_from_json() with
    /// normalize_color_selection() of ColorPickerDialog.cpp, which agree: null
    /// for a selection [options] cannot hold, otherwise its colours as
    /// "#RRGGBBAA", opaque unless the options allow alpha.
    public static func normalize(_ value: ColorSelection?, _ options: ColorPickerOptions) -> ColorSelection? {
        guard let value else { return nil }
        if value.type == .gradient && !options.allowGradient { return nil }
        let count = value.colors.count
        if value.type == .solid ? count != 1 : count < 2 || count > options.gradientColorLimit { return nil }
        var colors: [ColorBytes] = []
        for color in value.colors {
            guard let bytes = parseHex(color) else { return nil }
            colors.append(bytes)
        }
        return ColorSelection(type: value.type, colors: colors.map { color in
            var color = color
            if !options.allowAlpha { color.alpha = 255 }
            return toHex(color)
        })
    }

    /// rgbToHsl(): hue 0..360, saturation and lightness 0..100.
    public static func rgbToHsl(_ red: Int, _ green: Int, _ blue: Int) -> [Double] {
        let r = Double(red) / 255.0
        let g = Double(green) / 255.0
        let b = Double(blue) / 255.0
        let max = Swift.max(r, Swift.max(g, b))
        let min = Swift.min(r, Swift.min(g, b))
        let delta = max - min
        var h = 0.0
        var s = 0.0
        let l = (max + min) / 2
        if delta != 0.0 {
            s = delta / (1 - abs(2 * l - 1))
            switch max {
            case r: h = ((g - b) / delta + (g < b ? 6 : 0)) / 6
            case g: h = ((b - r) / delta + 2) / 6
            default: h = ((r - g) / delta + 4) / 6
            }
        }
        return [h * 360, s * 100, l * 100]
    }

    /// hslToRgb(): the bytes, rounded as Math.round().
    public static func hslToRgb(_ hue: Double, _ saturation: Double, _ lightness: Double) -> [Int] {
        let turned = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let h = turned / 60
        let s = saturation / 100
        let l = lightness / 100
        let c = (1 - abs(2 * l - 1)) * s
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = l - c / 2
        let sector: [Double] = switch floor(h).toInt() {
        case 0: [c, x, 0.0]
        case 1: [x, c, 0.0]
        case 2: [0.0, c, x]
        case 3: [0.0, x, c]
        case 4: [x, 0.0, c]
        default: [c, 0.0, x]
        }
        return sector.map { round(($0 + m) * 255) }
    }

    public static func hslToRgb(_ hsl: [Double]) -> [Int] { hslToRgb(hsl[0], hsl[1], hsl[2]) }

    /// contrastColor(): [color] turned [hueShift] degrees round and its
    /// lightness moved that far towards the opposite; a grey goes towards
    /// white or black instead.
    public static func contrastColor(_ color: ColorBytes, _ hueShift: Double = 90.0) -> ColorBytes {
        let degrees = min(max(hueShift.isFinite ? hueShift : 90.0, -180.0), 180.0)
        let amount = abs(degrees) / 180
        let hsl = rgbToHsl(color.red, color.green, color.blue)
        let (h, s, l) = (hsl[0], hsl[1], hsl[2])
        let grey = s < 10
        let target = grey ? (l < 50 ? 100.0 : 0.0) : 100 - l
        let rgb = hslToRgb(h + degrees, grey ? 0.0 : s, l + (target - l) * amount)
        return ColorBytes(red: rgb[0], green: rgb[1], blue: rgb[2], alpha: color.alpha)
    }

    /// normalizeFavorites(): at most 24, each with every capability; those that are none dropped.
    public static func normalizeFavorites(_ values: [ColorSelection]) -> [ColorSelection] {
        values.prefix(maxStoredFavorites).compactMap { normalize($0, fullOptions) }
    }

    /// colorpicker.js's displayHsl(): the HSL last shown or set while it still
    /// gives [color] (hue 360 and 0 are both red, and a grey has no hue in
    /// RGB), the colour's own otherwise.
    public static func displayHsl(_ memory: [Double], _ color: ColorBytes) -> [Double] {
        hslToRgb(memory) == color.rgb ? memory : rgbToHsl(color.red, color.green, color.blue)
    }

    /// Math.round()
    public static func round(_ value: Double) -> Int { floor(value + 0.5).toInt() }

    /// colorpicker.js's round1().
    public static func round1(_ value: Double) -> Double { Double((value * 10).roundToLong()) / 10.0 }

    /// What favorites are normalized with: a gradient of up to 7 colours, and alpha.
    public static let fullOptions = ColorPickerOptions(allowGradient: true, allowAlpha: true)

    /// The favorites the app configuration holds at most (color_favorites_from_json(), normalizeFavorites()).
    public static let maxStoredFavorites = 24

    /// colorpicker.js's FAVORITE_SLOTS: the favorites the page shows and keeps when it saves one.
    public static let favoriteSlots = 16
}

/// The state of colorpicker-model.js (createState()): what the caller allows,
/// whether a solid colour or a gradient is edited, which of the gradient's
/// colours, and both, as the solid colour stays while a gradient is edited
/// and the other way round. [gradient] is null until a selection gives one or
/// the gradient mode is chosen.
public struct ColorPickerState: Hashable, Sendable {
    public var options: ColorPickerOptions
    public var mode: ColorSelectionType
    public var active: Int
    public var solid: ColorBytes
    public var gradient: [ColorBytes]?

    public init(
        options: ColorPickerOptions,
        mode: ColorSelectionType = .solid,
        active: Int = 0,
        solid: ColorBytes = ColorBytes(red: 128, green: 128, blue: 128),
        gradient: [ColorBytes]? = nil
    ) {
        self.options = options
        self.mode = mode
        self.active = active
        self.solid = solid
        self.gradient = gradient
    }

    /// activeColor()
    public var activeColor: ColorBytes { mode == .solid ? solid : gradient![active] }

    /// applySelection(): null when the selection is none the caller allows.
    public func applySelection(_ value: ColorSelection?) -> ColorPickerState? {
        guard let selection = ColorPickerModel.normalize(value, options) else { return nil }
        let colors = selection.colors.map { ColorPickerModel.parseHex($0)! }
        var copy = self
        copy.mode = selection.type
        if selection.type == .solid {
            copy.solid = colors[0]
        } else {
            // A gradient with fewer colours must not leave the selected one past its end.
            copy.gradient = colors
            copy.active = min(active, colors.count - 1)
        }
        return copy
    }

    /// setMode(): a new gradient starts at the solid colour and ends at its contrast colour.
    public func setMode(_ mode: ColorSelectionType) -> ColorPickerState? {
        if mode == .gradient && !options.allowGradient { return nil }
        var copy = self
        copy.mode = mode
        if mode == .gradient && gradient == nil {
            copy.gradient = [solid, ColorPickerModel.contrastColor(solid, newGradientHueShift)]
        }
        return copy
    }

    /// addGradientColor(): after the selected colour, its contrast colour, which is then selected.
    public func addGradientColor() -> ColorPickerState? {
        guard mode == .gradient, let colors = gradient, colors.count < options.gradientColorLimit else { return nil }
        var added = colors
        added.insert(ColorPickerModel.contrastColor(colors[active], newGradientHueShift), at: active + 1)
        var copy = self
        copy.gradient = added
        copy.active = active + 1
        return copy
    }

    /// removeGradientColor(): the selected colour leaves; a gradient keeps two.
    public func removeGradientColor() -> ColorPickerState? {
        guard mode == .gradient, let colors = gradient, colors.count > 2 else { return nil }
        var removed = colors
        removed.remove(at: active)
        var copy = self
        copy.gradient = removed
        copy.active = min(active, removed.count - 1)
        return copy
    }

    /// setRgb(): the active colour's red, green and blue, each 0..255; its alpha stays.
    public func setRgb(_ rgb: [Double]) -> ColorPickerState? {
        if rgb.count != 3 || rgb.contains(where: { !$0.isFinite || $0 < 0 || $0 > 255 }) { return nil }
        let color = activeColor
        return withActive(ColorBytes(
            red: ColorPickerModel.round(rgb[0]),
            green: ColorPickerModel.round(rgb[1]),
            blue: ColorPickerModel.round(rgb[2]),
            alpha: color.alpha
        ))
    }

    /// setAlphaPercent(): the active colour's opacity, 0..100, where the caller allows alpha.
    public func setAlphaPercent(_ value: Double) -> ColorPickerState? {
        if !options.allowAlpha || !value.isFinite || value < 0 || value > 100 { return nil }
        var color = activeColor
        color.alpha = ColorPickerModel.round(value * 255 / 100)
        return withActive(color)
    }

    /// setHex(): "#RRGGBB" keeps the active colour's alpha, "#RRGGBBAA" sets it where alpha is allowed.
    public func setHex(_ hex: String) -> ColorPickerState? {
        guard var color = ColorPickerModel.parseHex(hex) else { return nil }
        if hex.utf16.count == 7 { color.alpha = activeColor.alpha }
        if !options.allowAlpha { color.alpha = 255 }
        return withActive(color)
    }

    /// exportSelection()
    public func exportSelection() -> ColorSelection? {
        let colors = mode == .solid ? [solid] : gradient ?? []
        return ColorPickerModel.normalize(ColorSelection(type: mode, colors: colors.map(ColorPickerModel.toHex)), options)
    }

    private func withActive(_ color: ColorBytes) -> ColorPickerState {
        var copy = self
        if mode == .solid {
            copy.solid = color
        } else {
            copy.gradient![active] = color
        }
        return copy
    }

    /// createState(): the options of the caller (a gradient's colours
    /// limited by maxGradientColors) and the selection it opens with; null
    /// when that is none they allow.
    public static func create(_ options: ColorPickerOptions, _ selection: ColorSelection = ColorSelection.solid("#808080")) -> ColorPickerState? {
        var limited = options
        limited.maxGradientColors = options.gradientColorLimit
        return ColorPickerState(options: limited).applySelection(selection)
    }
}

/// The value a filament's colour picker opens with and writes
/// (FilamentColorPickerValue): the colours of filament_multi_colour in order,
/// whether filament_colour_type makes them a gradient, and filament_colour.
public struct FilamentColorPickerValue: Hashable, Sendable {
    public var colors: [String]
    public var gradient: Bool
    public var primary: String

    public init(colors: [String], gradient: Bool = false, primary: String = "") {
        self.colors = colors
        self.gradient = gradient
        self.primary = primary
    }
}

/// The filament helpers of ColorPickerDialog.cpp and PresetComboBoxes.cpp.
public enum FilamentColorPicker {
    /// The options the sidebar's and FilamentPickerDialog's picker open with: a gradient, and alpha.
    public static let options = ColorPickerOptions(allowGradient: true, allowAlpha: true)

    /// filament_color_picker_value() of PresetComboBoxes.cpp: the filament at [index] of the project's presets.
    public static func value(_ presets: Presets, _ index: Int) -> FilamentColorPickerValue {
        let primary = presets.filamentColors.getOrNull(index) ?? ""
        var colors = presets.filamentMultiColors.getOrNull(index).map(splitAtWhitespace) ?? []
        if colors.isEmpty && !primary.isEmpty { colors = [primary] }
        let gradient = colors.count > 1 && presets.filamentColorTypes.getOrNull(index) == "0"
        return FilamentColorPickerValue(colors: colors, gradient: gradient, primary: primary)
    }

    /// filament_color_picker_selection(): the value as a selection; null when the picker cannot hold it.
    public static func selection(_ value: FilamentColorPickerValue) -> ColorSelection? {
        ColorPickerModel.normalize(
            ColorSelection(type: value.gradient ? .gradient : .solid, colors: value.colors),
            ColorPickerModel.fullOptions
        )
    }

    /// filament_color_picker_initial(): the value itself, or else its first
    /// colour, or filament_colour, opaque; black when none of them is a colour.
    public static func initial(_ value: FilamentColorPickerValue) -> ColorSelection {
        if let selection = selection(value) { return selection }
        let primaryOnly = ColorPickerOptions(allowGradient: false, allowAlpha: true)
        if let first = value.colors.first, let selection = ColorPickerModel.normalize(ColorSelection.solid(first), primaryOnly) { return selection }
        if let selection = ColorPickerModel.normalize(ColorSelection.solid(value.primary), primaryOnly) { return selection }
        return ColorSelection.solid("#000000FF")
    }

    /// filament_color_picker_result(): opaque colours keep their "#RRGGBB" spelling, translucent ones "#RRGGBBAA".
    public static func result(_ selection: ColorSelection) -> FilamentColorPickerValue {
        guard let canonical = ColorPickerModel.normalize(selection, ColorPickerModel.fullOptions) else {
            preconditionFailure("Invalid color selection channels")
        }
        return FilamentColorPickerValue(
            colors: canonical.colors.map { hex in hex.substring(7, 9) == "FF" ? hex.substring(0, 7) : hex },
            gradient: canonical.type == .gradient
        )
    }

    /// filament_color_picker_changed(): the picker's OK gave a selection whose
    /// bytes differ from the one it opened with; one it could not hold stays
    /// as it is otherwise.
    public static func changed(_ initial: ColorSelection, _ result: ColorSelection?) -> Bool {
        result != nil && ColorPickerModel.normalize(initial, ColorPickerModel.fullOptions) != ColorPickerModel.normalize(result, ColorPickerModel.fullOptions)
    }

    // iOS: Kotlin's split(WHITESPACE), "\\s+", without the empty parts: \s of
    // Java's patterns is ASCII, and Regex is not Sendable.
    private static func splitAtWhitespace(_ text: String) -> [String] {
        text.unicodeScalars.split { $0.properties.isWhitespace }.map { String($0) }
    }
}

/// The swatch of a filament (get_extruder_color_icons() of wxExtensions.cpp):
/// its colours, and whether they fade from one to the next
/// (create_filament_bitmap()); otherwise one colour fills it, two halve it,
/// three and four split it, and more fade as well.
public struct FilamentSwatch: Hashable, Sendable {
    public var colors: [ColorRgba]
    public var gradient: Bool

    public init(colors: [ColorRgba], gradient: Bool = false) {
        self.colors = colors
        self.gradient = gradient
    }

    /// The swatch of the filament at [index]: from filament_multi_colour and
    /// filament_colour_type while they list as many filaments as each other,
    /// from filament_colour otherwise; null where neither has the filament.
    public static func of(_ presets: Presets, _ index: Int) -> FilamentSwatch? {
        let packs = presets.filamentMultiColors
        let types = presets.filamentColorTypes
        if !packs.isEmpty && !types.isEmpty && packs.count == types.count {
            guard let pack = packs.getOrNull(index) else { return nil }
            // read_color_pack(): split_string() at every space, as std::getline() reads
            // them (no colour of an empty pack, none after a trailing space).
            var colors = pack.isEmpty ? [] : pack.unicodeScalars.split(separator: " ", omittingEmptySubsequences: false).map { String($0) }
            if colors.last?.isEmpty == true { colors.removeLast() }
            if colors.count == 1 { return parseFilamentColor(colors[0]).map { FilamentSwatch(colors: [$0]) } }
            // get_extruder_color_icon(): wxColour of each; the default grey for none.
            var parsed = colors.compactMap(parseFilamentColor)
            if parsed.isEmpty { parsed = [parseFilamentColor(defaultColor)!] }
            return FilamentSwatch(colors: parsed, gradient: types[index] == "0")
        }
        return presets.filamentColors.getOrNull(index).flatMap(parseFilamentColor).map { FilamentSwatch(colors: [$0]) }
    }

    /// get_extruder_color_icon()'s colour for a filament without colours.
    private static let defaultColor = "#636363"
}

/// What ColorPickerDialog keeps in the app configuration between its
/// openings: the favorites of its "color_picker" section, whether it may write
/// them, and its palette sidebar ("color_picker_ui"), open or closed and the
/// palette chosen ("" for the first).
public struct ColorPickerSaved: Hashable, Sendable {
    public var favorites: [ColorSelection]
    public var favoritesWritable: Bool
    public var sidebarOpen: Bool
    public var palette: String

    public init(
        favorites: [ColorSelection] = [],
        favoritesWritable: Bool = false,
        sidebarOpen: Bool = false,
        palette: String = ""
    ) {
        self.favorites = favorites
        self.favoritesWritable = favoritesWritable
        self.sidebarOpen = sidebarOpen
        self.palette = palette
    }
}

/// Where ColorPickerDialog reads and writes [ColorPickerSaved].
public protocol ColorPickerStore: Sendable {
    /// load_color_picker_favorites() and the sidebar's state, as the dialog opens.
    func load() async -> ColorPickerSaved

    /// The page's update_favorites: the favorites as saved, normalized; null when they were not.
    func saveFavorites(_ favorites: [ColorSelection]) async -> [ColorSelection]?

    /// The page's update_ui: the sidebar open or closed and the palette chosen.
    func saveUi(sidebarOpen: Bool, palette: String) async
}

extension Double {
    /// Kotlin's roundToLong(): Math.round(), which rounds a half up, and beyond
    /// a Long its MIN_VALUE or MAX_VALUE; NaN cannot be rounded.
    fileprivate func roundToLong() -> Int64 {
        precondition(!isNaN, "Cannot round NaN value.")
        if self >= Double(Int64.max) { return Int64.max }
        if self <= Double(Int64.min) { return Int64.min }
        // floor(x + 1/2) without the rounding of the addition.
        let floor = rounded(.down)
        return Int64(self - floor >= 0.5 ? floor + 1 : floor)
    }
}
