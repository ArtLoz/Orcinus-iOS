// Port of :core:ui plate/PlateSettingsSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// PlateSettingsDialog, as a sheet on a phone and as the dialog, 650 wide, on a
/// larger window: the plate's name, its bed type (the ones
/// the printer model supports, chosen for a Bambu Lab printer alone), its print
/// sequence and spiral vase mode, each "Same as Global" or its own, and the
/// order the filaments print in on the first layer and on ranges of the other
/// layers, "Auto" or customized by dragging the filaments into their order, as
/// the dialog's DragCanvas does. OK asks first before spiral vase mode is
/// enabled (`spiralOn` is the plate's mode now), as PartPlate::set_spiral_vase_mode()
/// does; the name is kept however the sheet closes, as the dialog keeps it.
/// `onlyLayerSequence` shows the filament sequences alone, as the dialog the
/// plate tab's "Customize" opens ("only_layer_sequence"). For an IDEX/IQEX
/// printer the sheet also picks the plate's mode among `imexModes`, which the
/// desktop app picks from its plate's mode icon (its right-click menu).
///
/// Shown while `isPresented`: on a phone a bottom sheet at the whole screen, on
/// a larger window a dialog 650 points wide in its middle, as tall as its
/// settings within the window; the settings scroll, with Cancel and OK under
/// them, and a swipe down, or a tap beside the dialog, is Cancel. Its
/// questions are iOS's alerts.
public struct PlateSettingsSheet: ViewModifier {
    let isPresented: Bool
    let name: String
    let choice: PlateSettingsChoice
    let bedTypes: [BedTypeChoice]
    let bedTypeSelectable: Bool
    let filamentColors: [Color]
    let spiralOn: Bool
    let i3: Bool
    let onlyLayerSequence: Bool
    let imexModes: [ImexModeChoice]
    let imexMode: String
    let onImexMode: (String) -> Void
    let onDismiss: (_ name: String) -> Void
    let onConfirm: (_ name: String, _ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void
    /// The name the sheet holds, which its dismissal keeps.
    @State private var typed = TypedName()

    public init(
        isPresented: Bool,
        name: String,
        choice: PlateSettingsChoice,
        bedTypes: [BedTypeChoice],
        /// PlateSettingsDialog chooses a plate's own type for a Bambu Lab printer alone.
        bedTypeSelectable: Bool,
        filamentColors: [Color],
        spiralOn: Bool,
        /// printer_structure is I3: the question adds that such printers make no timelapse.
        i3: Bool,
        onlyLayerSequence: Bool = false,
        /// The modes an IDEX/IQEX printer's plate can be set to, Primary first; empty for another printer.
        imexModes: [ImexModeChoice] = [],
        /// The mode the plate stores (PartPlate::get_imex_mode()).
        imexMode: String = Imex.primary,
        /// OK with another mode chosen (PartPlate::set_imex_mode()), before `onConfirm`.
        onImexMode: @escaping (String) -> Void = { _ in },
        onDismiss: @escaping (_ name: String) -> Void,
        onConfirm: @escaping (_ name: String, _ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void
    ) {
        self.isPresented = isPresented
        self.name = name
        self.choice = choice
        self.bedTypes = bedTypes
        self.bedTypeSelectable = bedTypeSelectable
        self.filamentColors = filamentColors
        self.spiralOn = spiralOn
        self.i3 = i3
        self.onlyLayerSequence = onlyLayerSequence
        self.imexModes = imexModes
        self.imexMode = imexMode
        self.onImexMode = onImexMode
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(
            isPresented: isPresented,
            onDismissRequest: { onDismiss(typed.name) },
            dialogWidth: plateSettingsWidth,
            skipPartiallyExpanded: true
        ) {
            PlateSettingsContent(
                name: name,
                choice: choice,
                bedTypes: bedTypes,
                bedTypeSelectable: bedTypeSelectable,
                filamentColors: filamentColors,
                spiralOn: spiralOn,
                i3: i3,
                onlyLayerSequence: onlyLayerSequence,
                imexModes: imexModes,
                imexMode: imexMode,
                onImexMode: onImexMode,
                onDismiss: onDismiss,
                onConfirm: onConfirm,
                typed: typed
            )
        }
    }
}

extension View {
    /// PlateSettingsSheet while `isPresented`.
    public func plateSettingsSheet(
        isPresented: Bool,
        name: String,
        choice: PlateSettingsChoice,
        bedTypes: [BedTypeChoice],
        bedTypeSelectable: Bool,
        filamentColors: [Color],
        spiralOn: Bool,
        i3: Bool,
        onlyLayerSequence: Bool = false,
        imexModes: [ImexModeChoice] = [],
        imexMode: String = Imex.primary,
        onImexMode: @escaping (String) -> Void = { _ in },
        onDismiss: @escaping (_ name: String) -> Void,
        onConfirm: @escaping (_ name: String, _ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void
    ) -> some View {
        modifier(
            PlateSettingsSheet(
                isPresented: isPresented,
                name: name,
                choice: choice,
                bedTypes: bedTypes,
                bedTypeSelectable: bedTypeSelectable,
                filamentColors: filamentColors,
                spiralOn: spiralOn,
                i3: i3,
                onlyLayerSequence: onlyLayerSequence,
                imexModes: imexModes,
                imexMode: imexMode,
                onImexMode: onImexMode,
                onDismiss: onDismiss,
                onConfirm: onConfirm
            )
        )
    }
}

/// The plate's name as the sheet holds it, for the swipe that closes it.
private final class TypedName {
    var name = ""
}

private struct PlateSettingsContent: View {
    let bedTypes: [BedTypeChoice]
    let bedTypeSelectable: Bool
    let filamentColors: [Color]
    let spiralOn: Bool
    let i3: Bool
    let onlyLayerSequence: Bool
    let imexModes: [ImexModeChoice]
    let imexMode: String
    let onImexMode: (String) -> Void
    let onDismiss: (_ name: String) -> Void
    let onConfirm: (_ name: String, _ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void
    let typed: TypedName
    @State private var plateName: String
    @State private var bedType: String?
    @State private var printSequence: String?
    @State private var spiral: Bool?
    @State private var firstLayer: [Int]?
    @State private var otherLayers: [LayerSequence]?
    @State private var invalidLayer = false
    @State private var askingSpiral: PlateSettingsChoice?
    @State private var chosenImexMode: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        name: String,
        choice: PlateSettingsChoice,
        bedTypes: [BedTypeChoice],
        bedTypeSelectable: Bool,
        filamentColors: [Color],
        spiralOn: Bool,
        i3: Bool,
        onlyLayerSequence: Bool,
        imexModes: [ImexModeChoice],
        imexMode: String,
        onImexMode: @escaping (String) -> Void,
        onDismiss: @escaping (_ name: String) -> Void,
        onConfirm: @escaping (_ name: String, _ choice: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void,
        typed: TypedName
    ) {
        self.bedTypes = bedTypes
        self.bedTypeSelectable = bedTypeSelectable
        self.filamentColors = filamentColors
        self.spiralOn = spiralOn
        self.i3 = i3
        self.onlyLayerSequence = onlyLayerSequence
        self.imexModes = imexModes
        self.imexMode = imexMode
        self.onImexMode = onImexMode
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        self.typed = typed
        _plateName = State(initialValue: name)
        _bedType = State(initialValue: choice.bedType.flatMap { value in bedTypes.contains { $0.value == value } ? value : nil })
        _printSequence = State(initialValue: choice.printSequence)
        _spiral = State(initialValue: choice.spiralMode)
        _firstLayer = State(initialValue: choice.firstLayerSequence)
        _otherLayers = State(initialValue: choice.otherLayersSequence)
        _chosenImexMode = State(initialValue: imexMode)
    }

    private func finish(_ chosen: PlateSettingsChoice, _ vaseSettingsAgreed: Bool) {
        if chosenImexMode != imexMode { onImexMode(chosenImexMode) }
        onConfirm(plateName, chosen, vaseSettingsAgreed)
    }

    private func confirm() {
        let ranges = otherLayers
        // OtherLayersSeqPanel's EVT_SET_BED_TYPE_CONFIRM: every range needs its layers.
        if let ranges, ranges.contains(where: { $0.begin < LayerSequence.firstLayer || $0.end < LayerSequence.firstLayer }) {
            invalidLayer = true
            return
        }
        let chosen = PlateSettingsChoice(
            bedType: bedType,
            printSequence: printSequence,
            spiralMode: spiral,
            firstLayerSequence: firstLayer,
            otherLayersSequence: ranges?.stableSorted { layerOrder($0, $1) < 0 }
        )
        if spiral == true && !spiralOn { askingSpiral = chosen } else { finish(chosen, false) }
    }

    var body: some View {
        let colors = theme.colors
        let filaments = max(filamentColors.count, 1)
        let plainOrder = Array(1...filaments)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(catalog.translate("Plate Settings"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                if !onlyLayerSequence {
                    SettingRow(catalog.translate("Plate name")) {
                        OrcaTextField(plateName, onValueChange: { plateName = $0.take(plateNameLength) })
                    }
                    SettingRow(catalog.translate("Bed type")) {
                        ChoiceField(
                            options: [catalog.translate("Same as Global Plate Type")] + bedTypes.map { catalog.translate($0.label) },
                            selected: (bedTypes.firstIndex { $0.value == bedType } ?? -1) + 1,
                            onSelect: { bedType = bedTypes.getOrNull($0 - 1)?.value },
                            // PlateSettingsDialog disables it for a printer of another vendor than Bambu Lab.
                            enabled: bedTypeSelectable && !bedTypes.isEmpty
                        )
                    }
                    SettingRow(catalog.translate("Print sequence")) {
                        ChoiceField(
                            options: [catalog.translate("Same as Global Print Sequence"), catalog.translate("By Layer"), catalog.translate("By Object")],
                            selected: max(printSequences.firstIndex(of: printSequence) ?? -1, 0),
                            onSelect: { printSequence = printSequences[$0] }
                        )
                    }
                    SettingRow(catalog.translate("Spiral vase")) {
                        ChoiceField(
                            options: [catalog.translate("Same as Global"), catalog.translate("Enable"), catalog.translate("Disable")],
                            selected: spiral == nil ? 0 : spiral == true ? 1 : 2,
                            onSelect: { spiral = [nil, true, false][$0] }
                        )
                    }
                    // The plate's IDEX/IQEX mode (imex_parallel_mode), whose menu checks the mode
                    // the plate stores, while the printer is an IDEX/IQEX one.
                    if !imexModes.isEmpty {
                        SettingRow(catalog.translate("IDEX/IQEX Print Mode")) {
                            ChoiceField(
                                options: imexModes.map { imexModeLabel($0.name, catalog) },
                                selected: imexModes.firstIndex { $0.name == chosenImexMode } ?? 0,
                                onSelect: { chosenImexMode = imexModes[$0].name }
                            )
                        }
                    }
                }
                SettingRow(catalog.translate("First layer filament sequence")) {
                    ChoiceField(
                        options: [catalog.translate("Auto"), catalog.translate("Customize")],
                        selected: firstLayer == nil ? 0 : 1,
                        onSelect: { firstLayer = $0 == 0 ? nil : firstLayer ?? plainOrder }
                    )
                }
                if let order = firstLayer {
                    FilamentOrder(order: normalized(order, filaments), colors: filamentColors) { firstLayer = $0 }
                }
                SettingRow(catalog.translate("Other layer filament sequence")) {
                    ChoiceField(
                        options: [catalog.translate("Auto"), catalog.translate("Customize")],
                        selected: otherLayers == nil ? 0 : 1,
                        onSelect: {
                            otherLayers = $0 == 0 ? nil : otherLayers ?? [LayerSequence(begin: LayerSequence.firstLayer, end: LayerSequence.endLayer, filaments: plainOrder)]
                        }
                    )
                }
                if let ranges = otherLayers {
                    ForEach(ranges.indices, id: \.self) { index in
                        let range = ranges[index]
                        LayerRangeRow(
                            range: LayerSequence(begin: range.begin, end: range.end, filaments: normalized(range.filaments, filaments)),
                            colors: filamentColors,
                            onChange: { changed in otherLayers = ranges.enumerated().map { at, it in at == index ? changed : it } }
                        )
                    }
                    // OtherLayersSeqPanel's add and delete buttons: a range from no layer to the end, and the last one gone.
                    HStack(spacing: 0) {
                        OrcaIconButton(.add, contentDescription: catalog.translate("Add"), onClick: {
                            otherLayers = ranges + [LayerSequence(begin: -1, end: LayerSequence.endLayer, filaments: plainOrder)]
                        })
                        OrcaIconButton(.delete, contentDescription: catalog.translate("Delete"), onClick: {
                            otherLayers = Array(ranges.dropLast())
                        }, enabled: ranges.count > 1)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                HStack(alignment: .center, spacing: 8) {
                    OrcaButton(catalog.translate("Cancel"), onClick: { onDismiss(plateName) }, style: .regular)
                    OrcaButton(catalog.translate("OK"), onClick: confirm)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.vertical, 8)
            }
            .foregroundStyle(colors.text)
            .padding(.horizontal, 16)
            .dialogAlert("", isPresented: invalidLayer) {
                Button(catalog.translate("OK")) { invalidLayer = false }
            } message: {
                Text(catalog.translate("Please input layer value (>= 2)."))
            }
        }
        .onChange(of: plateName, initial: true) { typed.name = plateName }
        .dialogAlert("", value: askingSpiral) { chosen in
            Button(catalog.translate("Yes")) {
                askingSpiral = nil
                finish(chosen, true)
            }
            Button(catalog.translate("No"), role: .cancel) {
                askingSpiral = nil
                finish(chosen, false)
            }
        } message: { _ in
            // ConfigManipulation::show_spiral_mode_settings_dialog() for the plate.
            Text(spiralQuestion)
        }
    }

    private var spiralQuestion: String {
        var text = catalog.translate("Spiral mode only works when wall loops is 1, support is disabled, clumping detection by probing is disabled, top shell layers is 0, sparse infill density is 0 and timelapse type is traditional.")
        if i3 { text += catalog.translate(" But machines with I3 structure will not generate timelapse videos.") }
        text += "\n\n"
        text += catalog.translate("Change these settings automatically?\nYes - Change these settings and enable spiral/vase mode automatically\nNo  - Cancel enabling spiral mode")
        return text
    }
}

/// A label over its control, as the dialog's grid lines them up.
private struct SettingRow<Control: View>: View {
    let label: String
    let control: Control
    @Environment(\.orcaTheme) private var theme

    init(_ label: String, @ViewBuilder control: () -> Control) {
        self.label = label
        self.control = control()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .foregroundStyle(theme.colors.textLabel)
                .font(theme.typography.body14)
            control
        }
    }
}

/// A read-only ComboBox of the dialog.
private struct ChoiceField: View {
    let options: [String]
    let selected: Int
    let onSelect: (Int) -> Void
    var enabled = true

    var body: some View {
        OrcaComboField(options.getOrNull(selected) ?? options.first!, enabled: enabled) {
            for (index, option) in options.enumerated() {
                OrcaMenuItem(option, onClick: { onSelect(index) })
            }
        }
    }
}

/// OtherLayersSeqPanel's line: "Layer" [begin] "to" [End or a layer], and the
/// order of the filaments on those layers.
private struct LayerRangeRow: View {
    let range: LayerSequence
    let colors: [Color]
    let onChange: (LayerSequence) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(catalog.translate("Layer"))
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
                LayerField(layer: range.begin) { begin in
                    onChange(LayerSequence(begin: begin, end: range.end, filaments: range.filaments))
                }
                .frame(maxWidth: 88)
                Text(catalog.translate("to"))
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
                // LayerNumberTextInput: "End" or a layer of the user's own.
                ChoiceField(
                    options: [catalog.translate("End"), catalog.translate("Customize")],
                    selected: range.end == LayerSequence.endLayer ? 0 : 1,
                    onSelect: { onChange(LayerSequence(begin: range.begin, end: $0 == 0 ? LayerSequence.endLayer : -1, filaments: range.filaments)) }
                )
                .frame(maxWidth: 120)
                if range.end != LayerSequence.endLayer {
                    LayerField(layer: range.end) { end in
                        onChange(LayerSequence(begin: range.begin, end: end, filaments: range.filaments))
                    }
                    .frame(maxWidth: 88)
                }
            }
            FilamentOrder(order: range.filaments, colors: colors) { filaments in
                onChange(LayerSequence(begin: range.begin, end: range.end, filaments: filaments))
            }
        }
    }
}

/// LayerNumberTextInput's text: digits, empty for no layer yet; a layer below
/// MIN_LAYER_VALUE counts as none while it is typed, and takes that value once
/// the field loses focus, as commit_layer_number_from_gui() clamps it.
private struct LayerField: View {
    let onChange: (Int) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(layer: Int, onChange: @escaping (Int) -> Void) {
        self.onChange = onChange
        _text = State(initialValue: layer >= LayerSequence.firstLayer ? String(layer) : "")
    }

    var body: some View {
        OrcaTextField(text, onValueChange: { value in
            text = String(value.filter(\.isKotlinDigit)).take(9)
            onChange(text.toIntOrNull().flatMap { $0 >= LayerSequence.firstLayer ? min($0, LayerSequence.endLayer - 1) : nil } ?? -1)
        })
        #if os(iOS)
        .orcaNumberKeyboard(.numberPad)
        #endif
        .focused($focused)
        .onChange(of: focused) { _, isFocused in
            if !isFocused, let typed = text.toIntOrNull() {
                let clamped = min(max(typed, LayerSequence.firstLayer), LayerSequence.endLayer - 1)
                text = String(clamped)
                onChange(clamped)
            }
        }
    }
}

/// DragCanvas: the filaments as squares of their colours with their numbers, in
/// the order they print; one is dragged along the row to its place.
private struct FilamentOrder: View {
    let order: [Int]
    let colors: [Color]
    let onChange: ([Int]) -> Void
    @State private var dragged = -1
    @State private var offset: CGFloat = 0
    @State private var current: [Int]
    /// The drag's translation the last time it moved; nil before it starts.
    @State private var lastTranslation: CGFloat?
    @Environment(\.orcaTheme) private var theme
    @Environment(\.self) private var environment

    init(order: [Int], colors: [Color], onChange: @escaping ([Int]) -> Void) {
        self.order = order
        self.colors = colors
        self.onChange = onChange
        _current = State(initialValue: order)
    }

    var body: some View {
        let step = slotSize + slotGap
        // One gesture over the row: the square under the finger follows it, and
        // the others make room as it passes their middle.
        HStack(spacing: slotGap) {
            ForEach(Array(current.enumerated()), id: \.offset) { index, filament in
                let color = colors.getOrNull(filament - 1) ?? theme.colors.accent
                Text(String(filament))
                    .foregroundStyle(luminance(color) > 0.5 ? Color.black : Color.white)
                    .font(theme.typography.body14)
                    .frame(width: slotSize, height: slotSize)
                    .background(color, in: theme.shapes.control)
                    .overlay(theme.shapes.control.strokeBorder(theme.colors.border, lineWidth: 1))
                    .opacity(index == dragged ? 0.8 : 1)
                    .offset(x: index == dragged ? offset : 0)
            }
        }
        .gesture(
            DragGesture()
                .onChanged { value in
                    guard let last = lastTranslation else {
                        // onDragStart
                        dragged = min(max(Int(value.location.x / step), 0), current.count - 1)
                        offset = 0
                        lastTranslation = value.translation.width
                        return
                    }
                    let amount = value.translation.width - last
                    lastTranslation = value.translation.width
                    let from = dragged
                    if from < 0 { return }
                    offset += amount
                    let to = min(max(from + Double(offset / step).roundToInt(), 0), current.count - 1)
                    if to != from {
                        var moved = current
                        moved.insert(moved.remove(at: from), at: to)
                        current = moved
                        offset -= CGFloat(to - from) * step
                        dragged = to
                    }
                }
                .onEnded { _ in
                    let moved = dragged >= 0
                    dragged = -1
                    offset = 0
                    lastTranslation = nil
                    if moved { onChange(current) }
                }
        )
        .onChange(of: order) {
            if dragged < 0 { current = order }
        }
    }

    /// Compose's Color.luminance(): the relative luminance of the linear components.
    private func luminance(_ color: Color) -> Float {
        let resolved = color.resolve(in: environment)
        return min(max(0.2126 * resolved.linearRed + 0.7152 * resolved.linearGreen + 0.0722 * resolved.linearBlue, 0), 1)
    }
}

/// The filaments of a sequence, every one of the plate once, in the order given.
private func normalized(_ order: [Int], _ count: Int) -> [Int] {
    distinct(distinct(order.filter { (1...count).contains($0) }) + Array(1...count))
}

/// Kotlin's distinct(): the first of every value, in their order.
private func distinct(_ values: [Int]) -> [Int] {
    var seen = Set<Int>()
    return values.filter { seen.insert($0).inserted }
}

/// LayerSeqInfo::operator<: by the first layer, then the last, the ranges without layers last.
private func layerOrder(_ a: LayerSequence, _ b: LayerSequence) -> Int {
    if a.begin < LayerSequence.firstLayer && b.begin < LayerSequence.firstLayer { return 0 }
    if a.begin < LayerSequence.firstLayer { return 1 }
    if b.begin < LayerSequence.firstLayer { return -1 }
    if a.begin != b.begin { return a.begin < b.begin ? -1 : 1 }
    return a.end < b.end ? -1 : (a.end == b.end ? 0 : 1)
}

/// The print sequences the dialog lists after "Same as Global Print Sequence".
private let printSequences: [String?] = [nil, "by layer", "by object"]

private let slotSize: CGFloat = 36
private let slotGap: CGFloat = 8

/// The length PlateSettingsDialog's name field takes.
private let plateNameLength = 250

/// PlateSettingsDialog's m_line_top: FromDIP(650) wide.
private let plateSettingsWidth: CGFloat = 650
