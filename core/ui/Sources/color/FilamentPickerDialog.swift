// Port of :core:ui color/FilamentPickerDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// OrcaSlicer 2.5's FilamentPickerDialog, which the swatch of a sidebar slot
/// opens instead of ColorPickerDialog for a Bambu Lab filament whose official
/// colours are known (FilamentColorCodes.dataLoaded): the slot's colour with
/// its name and code, the official colours of the filament in a grid of nine
/// columns, and "More Colors", which opens ColorPickerDialog for any other
/// colour. `ordered` is the slot's colours in their order
/// (filament_color_picker_value()). OK hands `onConfirm` the colours chosen and
/// whether they fade, as sync_colour_config() takes them, once a colour was
/// chosen (HasSelectionChanged()).
///
/// iOS: shown while `codes` is set; ColorPickerDialog opens over it, where
/// Compose shows it in its place.
public struct FilamentPickerDialog: ViewModifier {
    let codes: FilamentColorCodes?
    let ordered: FilamentColorPickerValue
    let onConfirm: (_ colors: [String], _ gradient: Bool) -> Void
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(
        codes: FilamentColorCodes?,
        ordered: FilamentColorPickerValue,
        onConfirm: @escaping (_ colors: [String], _ gradient: Bool) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.codes = codes
        self.ordered = ordered
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: codes, onDismissRequest: onDismiss, skipPartiallyExpanded: true) { codes in
            // remember(codes): the colours of another filament start again.
            FilamentPickerContent(codes: codes, ordered: ordered, unknown: catalog.translate("Unknown"), onConfirm: onConfirm, onDismiss: onDismiss)
                .id(codes)
        }
    }
}

extension View {
    /// FilamentPickerDialog while `codes` is set.
    public func filamentPickerDialog(
        codes: FilamentColorCodes?,
        ordered: FilamentColorPickerValue,
        onConfirm: @escaping (_ colors: [String], _ gradient: Bool) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(FilamentPickerDialog(codes: codes, ordered: ordered, onConfirm: onConfirm, onDismiss: onDismiss))
    }
}

private struct FilamentPickerContent: View {
    let codes: FilamentColorCodes
    let onConfirm: (_ colors: [String], _ gradient: Bool) -> Void
    let onDismiss: () -> Void
    private let nameOf: (FilamentColorCode) -> String
    @State private var page: FilamentPickerState
    @State private var choosingMore = false
    /// The grid's whole height.
    @State private var gridHeight: CGFloat = 0
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        codes: FilamentColorCodes,
        ordered: FilamentColorPickerValue,
        unknown: String,
        onConfirm: @escaping (_ colors: [String], _ gradient: Bool) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.codes = codes
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        // FilamentColorCode::GetFilaColorName() goes by the app's language.
        let language = orcaLanguageOf(appLocale()).catalog
        let nameOf = { (code: FilamentColorCode) in code.name(language) ?? unknown }
        self.nameOf = nameOf
        _page = State(initialValue: FilamentPickerState.open(codes, ordered, nameOf))
    }

    /// What ColorPickerDialog opens with: the colours as they stand, in their
    /// order where the slot's are still the ones shown.
    private var current: FilamentColorPickerValue {
        page.ordered ?? FilamentColorPickerValue(colors: page.colors.map(htmlSyntax), gradient: page.type == .gradient)
    }

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Select Filament"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.bottom, 12)
                .accessibilityAddTraits(.isHeader)
            // CreatePreviewPanel(): the colour, its name and code, and the filament.
            HStack(alignment: .center, spacing: 12) {
                Swatch(hexes: page.previewColors, gradient: page.previewGradient)
                    .frame(width: 50, height: 50)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 2) {
                        Text(labelText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if !page.code.isEmpty {
                            Text(verbatim: "(\(page.code))")
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14.weight(.bold))
                    Text(codes.filamentType)
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body13)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            // CreateSeparatorLine()
            HStack(alignment: .center, spacing: 8) {
                Text(catalog.translate("Official Filament"))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                Rectangle()
                    .fill(colors.separator)
                    .frame(height: 1)
            }
            .padding(.top, 12)
            grid
                .padding(.vertical, 8)
            // CreateMoreInfoButton()
            OrcaButton("+ " + catalog.translate("More Colors"), onClick: { choosingMore = true }, style: .regular)
                .orcaButtonFillsWidth()
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                OrcaButton(catalog.translate("OK"), onClick: {
                    if let result = page.result() { onConfirm(result.colors, result.gradient) } else { onDismiss() }
                })
                OrcaButton(catalog.translate("Cancel"), onClick: onDismiss, style: .regular)
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        // The "More Colors" button: ColorPickerDialog.
        .colorPickerDialog(
            initial: choosingMore ? FilamentColorPicker.initial(current) : nil,
            onConfirm: { selection in
                let initial = FilamentColorPicker.initial(current)
                choosingMore = false
                if FilamentColorPicker.changed(initial, selection) { page.chooseCustom(selection) }
            },
            onDismiss: { choosingMore = false },
            options: FilamentColorPicker.options,
            preserveMultiColor: FilamentColorPicker.selection(current) == nil
        )
    }

    private var labelText: String {
        switch page.label {
        case .plain(let text): text
        case .msgid(let msgid): catalog.translate(msgid)
        }
    }

    /// CreateColorGrid(): `gridColumns` columns, a scroll past `maxVisibleRows` rows.
    private var grid: some View {
        let height = min(gridHeight, cellSize * CGFloat(maxVisibleRows) + gridGap * CGFloat(maxVisibleRows - 1))
        let rows = (codes.codes.count + gridColumns - 1) / gridColumns
        return ScrollView {
            VStack(spacing: gridGap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gridGap) {
                        ForEach(0..<gridColumns, id: \.self) { column in
                            let index = row * gridColumns + column
                            if let code = codes.codes.getOrNull(index) {
                                cell(index, code)
                            } else {
                                Color.clear.aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { gridHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // On a short screen (a phone held sideways) the grid gives up rows, not the buttons under it.
        .frame(idealHeight: height, maxHeight: height)
    }

    private func cell(_ index: Int, _ code: FilamentColorCode) -> some View {
        let name = nameOf(code)
        let chosen = page.highlighted.contains(index)
        let shape = RoundedRectangle(cornerRadius: 2, style: .circular)
        return Button { page.chooseCode(index, code, name) } label: {
            GeometryReader { geometry in
                Swatch(hexes: code.colors, gradient: code.type == .gradient)
                    .frame(width: geometry.size.width * 0.8, height: geometry.size.height * 0.8)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .aspectRatio(1, contentMode: .fit)
            // OnButtonPaint(): the selected colour's green border.
            .overlay { if chosen { shape.strokeBorder(selectedBorder, lineWidth: 2) } }
        }
        .buttonStyle(.orcaPlain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// What the preview's first label holds: a colour's name or colours, or one of the dialog's own texts.
private enum PreviewLabel {
    case plain(String)
    case msgid(String)
}

/// The dialog's state: m_cur_filament_color (its colours, in the order its set
/// keeps them, and type), m_ordered_color, m_custom_selection,
/// m_selection_changed, the preview and the grid's selected colours.
private struct FilamentPickerState {
    private(set) var colors: [String]
    private(set) var type: FilamentColorType
    private(set) var ordered: FilamentColorPickerValue?
    private(set) var custom: ColorSelection?
    private(set) var changed = false
    private(set) var previewColors: [String]
    private(set) var previewGradient: Bool
    private(set) var label: PreviewLabel
    private(set) var code: String
    private(set) var highlighted: Set<Int>

    private init(colors: [String], type: FilamentColorType, ordered: FilamentColorPickerValue?, label: PreviewLabel, code: String, highlighted: Set<Int>) {
        self.colors = colors
        self.type = type
        self.ordered = ordered
        previewColors = colors
        previewGradient = type == .gradient
        self.label = label
        self.code = code
        self.highlighted = highlighted
    }

    /// A button of the grid: its colour becomes the one chosen (UpdatePreview(), UpdateButtonStates()).
    mutating func chooseCode(_ index: Int, _ code: FilamentColorCode, _ name: String) {
        changed = true
        ordered = nil
        custom = nil
        colors = code.colors
        type = code.type
        preview(code, name)
        highlighted = [index]
    }

    /// ColorPickerDialog's OK of "More Colors": a colour of the user's own (UpdateCustomColorPreview()).
    mutating func chooseCustom(_ selection: ColorSelection) {
        let value = FilamentColorPicker.result(selection)
        custom = selection
        ordered = value
        changed = true
        var distinct: [String] = []
        for hex in value.colors.compactMap({ ColorPickerModel.parseHex($0).map(ColorPickerModel.toHex) }) where !distinct.contains(hex) {
            distinct.append(hex)
        }
        colors = distinct.stableSorted(by: hsvOrder)
        type = value.gradient ? .gradient : .single
        previewColors = value.colors
        previewGradient = value.gradient
        label = .plain(value.colors.map(htmlSyntax).joined(separator: " / "))
        code = ""
        highlighted = []
    }

    /// OK: the custom selection as filament_color_picker_result() writes it, or
    /// the chosen colour's colours in HTML syntax and whether they fade; nil
    /// when nothing was chosen.
    func result() -> FilamentColorPickerValue? {
        if !changed { return nil }
        if let custom { return FilamentColorPicker.result(custom) }
        if colors.isEmpty { return nil }
        return FilamentColorPickerValue(colors: colors.map(htmlSyntax), gradient: type == .gradient)
    }

    private mutating func preview(_ code: FilamentColorCode, _ name: String) {
        previewColors = code.colors
        previewGradient = code.type == .gradient
        label = .plain(name)
        self.code = code.code
    }

    /// The constructor: the slot's colours and their name in the catalogue
    /// (m_cur_color_name), SetupLabelsContent(), and CreateColorGrid(),
    /// which takes the colour of a button named so as the one chosen.
    static func open(_ codes: FilamentColorCodes, _ ordered: FilamentColorPickerValue, _ nameOf: (FilamentColorCode) -> String) -> FilamentPickerState {
        let current = codes.codes.getOrNull(codes.currentCode)
        let currentName = current.map(nameOf) ?? ""
        let label: PreviewLabel = if !currentName.isEmpty {
            .plain(currentName)
        } else if codes.currentColors.isEmpty {
            .msgid("Null Color")
        } else if codes.currentColors.count == 1 {
            .plain(htmlSyntax(codes.currentColors[0]))
        } else {
            .msgid("Multiple Color")
        }
        var state = FilamentPickerState(
            colors: codes.currentColors,
            type: codes.currentType,
            ordered: ordered,
            label: label,
            code: currentName.isEmpty ? "" : current?.code ?? "",
            highlighted: []
        )
        if !currentName.isEmpty {
            let matching = codes.codes.indices.filter { nameOf(codes.codes[$0]) == currentName }
            if let last = matching.last {
                let code = codes.codes[last]
                state.colors = code.colors
                state.type = code.type
                state.preview(code, currentName)
            }
            state.highlighted = Set(matching)
        }
        return state
    }
}

/// create_filament_bitmap() of colours given as hex.
private struct Swatch: View {
    let hexes: [String]
    let gradient: Bool
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = hexes.compactMap { hex in
            ColorPickerModel.parseHex(hex).map {
                Color(.sRGB, red: Double($0.red) / 255, green: Double($0.green) / 255, blue: Double($0.blue) / 255, opacity: Double($0.alpha) / 255)
            }
        }
        OrcaFilamentSwatch(colors, gradient: gradient)
            .overlay(Rectangle().strokeBorder(theme.colors.border, lineWidth: 1))
    }
}

/// wxColour::GetAsString(wxC2S_HTML_SYNTAX): "#RRGGBB" in capitals for an
/// opaque colour, "#RRGGBBAA" for a translucent one.
private func htmlSyntax(_ hex: String) -> String {
    guard let color = ColorPickerModel.parseHex(hex) else { return hex }
    let full = ColorPickerModel.toHex(color)
    return color.alpha == 255 ? full.substring(0, 7) : full
}

/// wxColorSorter: by hue, saturation, value, then alpha (wxColourToHSV()).
private func hsvOrder(_ left: String, _ right: String) -> Bool {
    let a = ColorPickerModel.parseHex(left)!
    let b = ColorPickerModel.parseHex(right)!
    let ha = hsv(a.red, a.green, a.blue)
    let hb = hsv(b.red, b.green, b.blue)
    if ha.h != hb.h { return ha.h < hb.h }
    if ha.s != hb.s { return ha.s < hb.s }
    if ha.v != hb.v { return ha.v < hb.v }
    return a.alpha < b.alpha
}

/// wxColourToHSV()
private func hsv(_ red: Int, _ green: Int, _ blue: Int) -> (h: Double, s: Double, v: Double) {
    let r = Double(red) / 255
    let g = Double(green) / 255
    let b = Double(blue) / 255
    let maxc = max(r, g, b)
    let minc = min(r, g, b)
    let delta = maxc - minc
    var h = 0.0
    var s = 0.0
    if delta > 0.00001 {
        h = switch maxc {
        case r: 60 * ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        case g: 60 * ((b - r) / delta + 2)
        default: 60 * ((r - g) / delta + 4)
        }
        if h < 0 { h += 360 }
        s = delta / maxc
    }
    return (h, s, maxc)
}

/// COLS and MAX_VISIBLE_ROWS of FilamentPickerDialog.cpp.
private let gridColumns = 9
private let maxVisibleRows = 7

/// COLOR_BTN_SIZE and GRID_GAP, a finger's size on a phone.
private let cellSize: CGFloat = 34
private let gridGap: CGFloat = 2

/// OnButtonPaint()'s pen, "#009688".
private let selectedBorder = Color(.sRGB, red: 0, green: Double(0x96) / 255, blue: Double(0x88) / 255, opacity: 1)
