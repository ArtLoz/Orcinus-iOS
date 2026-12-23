// Port of :feature:preview LayerGcodeMenu.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// What the layer slider's menu does to the layer at a height.
@MainActor
internal final class LayerGcodeActions {
    let addPause: (_ printZ: Double) -> Void
    let addTemplate: (_ printZ: Double) -> Void
    let changeFilament: (_ printZ: Double, _ filament: Int) -> Void
    let setCustom: (_ printZ: Double, _ gcode: String) -> Void
    let delete: (_ printZ: Double) -> Void

    init(
        addPause: @escaping (_ printZ: Double) -> Void,
        addTemplate: @escaping (_ printZ: Double) -> Void,
        changeFilament: @escaping (_ printZ: Double, _ filament: Int) -> Void,
        setCustom: @escaping (_ printZ: Double, _ gcode: String) -> Void,
        delete: @escaping (_ printZ: Double) -> Void
    ) {
        self.addPause = addPause
        self.addTemplate = addTemplate
        self.changeFilament = changeFilament
        self.setCustom = setCustom
        self.delete = delete
    }

    static let none = LayerGcodeActions(addPause: { _ in }, addTemplate: { _ in }, changeFilament: { _, _ in }, setCustom: { _, _ in }, delete: { _ in })
}

/// IMSlider::draw_custom_label_block(): the word a code shows on the slider.
internal func layerGcodeLabel(_ type: LayerGcodeType, _ catalog: OrcaCatalog) -> String {
    let msgid = switch type {
    case .pausePrint: "Pause"
    case .template: "Template"
    case .custom: "Custom"
    case .colorChange, .toolChange: "Color"
    }
    return catalog.translate(msgid)
}

/// IMSlider::render_add_menu() and render_edit_menu() for the layer at
/// [printZ], which the desktop slider opens with a right click on its handle;
/// a phone lists them in a sheet, a larger window in a dialog the size of a
/// menu (the slider does not say where its handle is). A layer without a code offers a pause, G-code
/// of the user's own, the printer's template, a jump to another layer and, with
/// several filaments, a filament change; a layer with one offers to change or
/// delete it. A print by object offers nothing but the jump.
///
/// iOS: OrcaSheet, shown while `layerNumber` is set; the layer's height and
/// code go with it while it goes away.
internal struct LayerGcodeSheet: ViewModifier {
    let layerNumber: Int?
    let printZ: Double
    let code: LayerGcode?
    let rules: LayerGcodeRules
    let filamentColors: [Color]
    let actions: LayerGcodeActions
    let onEditCustom: () -> Void
    let onJumpToLayer: () -> Void
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content.orcaSheet(
            value: layerNumber.map { LayerOfMenu(layerNumber: $0, printZ: printZ, code: code) },
            onDismissRequest: onDismiss,
            dialogWidth: OrcaDialogWidth.small
        ) { layer in
            LayerGcodeItems(
                layer: layer,
                rules: rules,
                filamentColors: filamentColors,
                actions: actions,
                onEditCustom: onEditCustom,
                onJumpToLayer: onJumpToLayer,
                onDismiss: onDismiss
            )
        }
    }
}

extension View {
    /// LayerGcodeSheet while `layerNumber` is set.
    func layerGcodeSheet(
        layerNumber: Int?,
        printZ: Double,
        code: LayerGcode?,
        rules: LayerGcodeRules,
        filamentColors: [Color],
        actions: LayerGcodeActions,
        onEditCustom: @escaping () -> Void,
        onJumpToLayer: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(
            LayerGcodeSheet(
                layerNumber: layerNumber,
                printZ: printZ,
                code: code,
                rules: rules,
                filamentColors: filamentColors,
                actions: actions,
                onEditCustom: onEditCustom,
                onJumpToLayer: onJumpToLayer,
                onDismiss: onDismiss
            )
        )
    }
}

/// The layer the sheet is about.
private struct LayerOfMenu: Equatable {
    let layerNumber: Int
    let printZ: Double
    let code: LayerGcode?
}

/// The content of LayerGcodeSheet's OrcaSheet.
private struct LayerGcodeItems: View {
    let layer: LayerOfMenu
    let rules: LayerGcodeRules
    let filamentColors: [Color]
    let actions: LayerGcodeActions
    let onEditCustom: () -> Void
    let onJumpToLayer: () -> Void
    let onDismiss: () -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    private func run(_ action: @escaping () -> Void) -> () -> Void {
        {
            onDismiss()
            action()
        }
    }

    var body: some View {
        let colors = theme.colors
        let enabled = !rules.sequential
        let printZ = layer.printZ
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(layer.layerNumber) (\(formatFixed(printZ, 2)))")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                switch layer.code?.type {
                case nil:
                    SheetItem(text: catalog.translate("Add Pause"), hint: catalog.translate("Insert a pause command at the beginning of this layer."), enabled: enabled, onClick: run { actions.addPause(printZ) })
                    SheetItem(text: catalog.translate("Add Custom G-code"), hint: catalog.translate("Insert custom G-code at the beginning of this layer."), enabled: enabled, onClick: run(onEditCustom))
                    if rules.hasTemplate {
                        SheetItem(
                            text: catalog.translate("Add Custom Template"),
                            hint: catalog.translate("Insert template custom G-code at the beginning of this layer."),
                            enabled: enabled,
                            onClick: run { actions.addTemplate(printZ) }
                        )
                    }
                    SheetItem(text: catalog.translate("Jump to layer"), hint: nil, enabled: true, onClick: run(onJumpToLayer))
                    FilamentItems(filamentColors: filamentColors, enabled: enabled && rules.canChangeFilament, current: nil) { filament in
                        onDismiss()
                        actions.changeFilament(printZ, filament)
                    }
                case .pausePrint?:
                    SheetItem(text: catalog.translate("Delete Pause"), hint: nil, enabled: true, onClick: run { actions.delete(printZ) })
                case .template?:
                    if rules.hasTemplate {
                        SheetItem(text: catalog.translate("Delete Custom Template"), hint: nil, enabled: true, onClick: run { actions.delete(printZ) })
                    }
                case .custom?:
                    SheetItem(text: catalog.translate("Edit Custom G-code"), hint: nil, enabled: true, onClick: run(onEditCustom))
                    SheetItem(text: catalog.translate("Delete Custom G-code"), hint: nil, enabled: true, onClick: run { actions.delete(printZ) })
                case .toolChange?:
                    if filamentColors.count > 1 {
                        FilamentItems(filamentColors: filamentColors, enabled: rules.canChangeFilament, current: layer.code?.extruder) { filament in
                            onDismiss()
                            actions.changeFilament(printZ, filament)
                        }
                        SheetItem(text: catalog.translate("Delete Filament Change"), hint: nil, enabled: true, onClick: run { actions.delete(printZ) })
                    }
                case .colorChange?:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The submenu "Change Filament": every filament of the plate with its colour.
private struct FilamentItems: View {
    let filamentColors: [Color]
    let enabled: Bool
    let current: Int?
    let onPick: (Int) -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let colors = theme.colors
        if filamentColors.count > 1 {
            Text(catalog.translate("Change Filament"))
                .foregroundStyle(enabled ? colors.textSide : colors.textDisabled)
                .font(theme.typography.body13)
                .padding(.leading, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)
            ForEach(filamentColors.indices, id: \.self) { index in
                let filament = index + 1
                Button(action: { onPick(filament) }) {
                    HStack(alignment: .center, spacing: 0) {
                        OrcaFilamentSlot(filament, color: filamentColors[index])
                            .frame(width: 24, height: 24)
                        Text(catalog.format(OrcaText(msgid: "Filament %d", args: [String(filament)])))
                            .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                            .font(filament == current ? theme.typography.head14 : theme.typography.body14)
                            .padding(.leading, 12)
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.orcaPlain)
                .disabled(!enabled)
            }
        }
    }
}

private struct SheetItem: View {
    let text: String
    let hint: String?
    let enabled: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 0) {
                Text(text)
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .font(theme.typography.body14)
                // The tooltip of the desktop item, which a finger cannot hover.
                if let hint {
                    Text(hint)
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
    }
}

/// IMSlider::render_input_custom_gcode(): the G-code the layer starts with,
/// edited in a multi-line field.
///
/// iOS: AlertDialog with a field is a sheet with Cancel and OK in its
/// navigation bar, shown while `initial` is set.
internal struct CustomGcodeDialog: ViewModifier {
    let initial: String?
    let onDismiss: () -> Void
    let onConfirm: (String) -> Void

    func body(content: Content) -> some View {
        content.dialogSheet(value: initial, onDismissRequest: onDismiss) { initial in
            CustomGcodeForm(initial: initial, onDismiss: onDismiss, onConfirm: onConfirm)
        }
    }
}

extension View {
    /// CustomGcodeDialog while `initial` is set.
    func customGcodeDialog(initial: String?, onDismiss: @escaping () -> Void, onConfirm: @escaping (String) -> Void) -> some View {
        modifier(CustomGcodeDialog(initial: initial, onDismiss: onDismiss, onConfirm: onConfirm))
    }
}

private struct CustomGcodeForm: View {
    let onDismiss: () -> Void
    let onConfirm: (String) -> Void
    @State private var text: String
    // Body13's size in FontFamily.Monospace, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 13
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    init(initial: String, onDismiss: @escaping () -> Void, onConfirm: @escaping (String) -> Void) {
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        _text = State(initialValue: initial)
    }

    var body: some View {
        let colors = theme.colors
        DialogSheet(
            catalog.translate("Custom G-code"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: !text.isBlank, action: { onConfirm(text) })
        ) {
            Text(catalog.translate("Enter Custom G-code used on current layer:"))
                .font(theme.typography.body14)
            TextField(text: $text, axis: .vertical) { EmptyView() }
                .lineLimit(4...)
                .font(.system(size: fontSize, design: .monospaced))
                .foregroundStyle(colors.text)
                .tint(colors.accent)
                // KeyboardOptions.Default: no capitalization.
                .textInputAutocapitalization(.never)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(colors.window, in: theme.shapes.control)
                .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
                .padding(.top, 8)
        }
    }
}

/// IMSlider::render_go_to_layer_dialog(): the layer number, from 1 to [layerCount].
///
/// iOS: AlertDialog with a field is a sheet with Cancel and OK in its
/// navigation bar, shown while `layerCount` is set.
internal struct JumpToLayerDialog: ViewModifier {
    let layerCount: Int?
    let onDismiss: () -> Void
    let onJump: (_ layer: Int) -> Void

    func body(content: Content) -> some View {
        content.dialogSheet(value: layerCount, onDismissRequest: onDismiss) { layerCount in
            JumpToLayerForm(layerCount: layerCount, onDismiss: onDismiss, onJump: onJump)
        }
    }
}

extension View {
    /// JumpToLayerDialog while `layerCount` is set.
    func jumpToLayerDialog(layerCount: Int?, onDismiss: @escaping () -> Void, onJump: @escaping (_ layer: Int) -> Void) -> some View {
        modifier(JumpToLayerDialog(layerCount: layerCount, onDismiss: onDismiss, onJump: onJump))
    }
}

private struct JumpToLayerForm: View {
    let layerCount: Int
    let onDismiss: () -> Void
    let onJump: (_ layer: Int) -> Void
    @State private var text = ""
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let number = toIntOrNull(text).flatMap { $0 >= 1 && $0 <= layerCount ? $0 : nil }
        DialogSheet(
            catalog.translate("Jump to layer"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: number != nil, action: { if let number { onJump(number - 1) } })
        ) {
            Text(catalog.translate("Please enter the layer number.") + " (1 - \(layerCount)):")
                .font(theme.typography.body14)
            OrcaTextField(text, onValueChange: { value in text = digitsOf(value).take(6) })
                // KeyboardType.Number with ImeAction.Done.
                .orcaNumberKeyboard(.numberPad)
                .submitLabel(.done)
                .onSubmit { if let number { onJump(number - 1) } }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }
}

/// Kotlin's filter(Char::isDigit): the UTF-16 units that are decimal digits of any script.
private func digitsOf(_ text: String) -> String {
    String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.value <= 0xFFFF && $0.properties.generalCategory == .decimalNumber }))
}

/// Kotlin's toIntOrNull() of the digits digitsOf() keeps, at most six of them: their value; nil for none.
private func toIntOrNull(_ digits: String) -> Int? {
    if digits.isEmpty { return nil }
    var value = 0
    for scalar in digits.unicodeScalars {
        guard let digit = scalar.properties.numericValue else { return nil }
        value = value * 10 + Int(digit)
    }
    return value
}
