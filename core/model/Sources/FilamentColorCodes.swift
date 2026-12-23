// Port of :core:model FilamentColorCodes.kt of the Android version.

// Bambu Lab's official filament colours (EncodedFilament.hpp,
// resources/profiles/BBL/filament/filaments_color_codes.json), which
// FilamentPickerDialog offers for the filament of a sidebar slot.

/// FilamentColor::ColorType
public enum FilamentColorType: Hashable, Sendable, CaseIterable {
    case single
    case multi
    case gradient
}

/// A colour of the catalogue (FilamentColorCode).
public struct FilamentColorCode: Hashable, Sendable {
    /// fila_color_code, e.g. "10300".
    public var code: String
    /// The FilamentColor's colours, "#RRGGBBAA" in the order its set keeps them (by hue, saturation, value and alpha).
    public var colors: [String]
    public var type: FilamentColorType
    /// fila_color_name: the name by language code ("en", "de", ...).
    public var names: LinkedHashMap<String, String>

    public init(code: String, colors: [String], type: FilamentColorType, names: LinkedHashMap<String, String>) {
        self.code = code
        self.colors = colors
        self.type = type
        self.names = names
    }

    /// FilamentColorCode::GetFilaColorName(): the name in the app's `language`
    /// ("uk_UA" goes by "uk"), or else the English one; nil where neither is
    /// (_L("Unknown")).
    public func name(_ language: String) -> String? {
        // substringBefore('_')
        let code = String(language.prefix { $0 != "_" })
        return names[code].flatMap { $0.isEmpty ? nil : $0 } ?? names["en"]
    }
}

/// What PlaterPresetComboBox's clr_picker hands FilamentPickerDialog for the filament of a slot.
public struct FilamentColorCodes: Hashable, Sendable {
    /// fila_type: the combo box's value without the modified mark.
    public var filamentType: String
    /// is_official: the preset's name starts with "Bambu", and the dialog is offered instead of ColorPickerDialog.
    public var official: Bool
    /// get_cur_color_info(): the slot's colours, as `FilamentColorCode.colors`, and their type.
    public var currentColors: [String]
    public var currentType: FilamentColorType
    /// The catalogue's colours of the preset's filament, in the order the
    /// dialog's grid shows them; none: IsDataLoaded() is false, and the
    /// general colour picker opens instead.
    public var codes: [FilamentColorCode]
    /// GetColorCode() of the slot's colours: their entry of `codes`, or -1.
    public var currentCode: Int

    public init(
        filamentType: String,
        official: Bool,
        currentColors: [String],
        currentType: FilamentColorType,
        codes: [FilamentColorCode],
        currentCode: Int = -1
    ) {
        self.filamentType = filamentType
        self.official = official
        self.currentColors = currentColors
        self.currentType = currentType
        self.codes = codes
        self.currentCode = currentCode
    }

    /// IsDataLoaded()
    public var dataLoaded: Bool { !codes.isEmpty }
}

public enum FilamentColorCodesOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var codes: FilamentColorCodes

        public init(codes: FilamentColorCodes) {
            self.codes = codes
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}
