// Port of :feature:sidebar MixedFilaments.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import SwiftUI

/// The mixed filaments of OrcaSlicer 2.5's sidebar (Sidebar::update_mixed_filament_list()):
/// "Add Mixed Filament" while there are none and two physical filaments or more,
/// then a title with its buttons and a row per mix, which a tap edits and a long
/// press offers to edit or delete.
struct MixedFilamentSection: View {
    private let presets: Presets
    private let colorOf: (Int) -> Color
    private let enabled: Bool
    private let onAdd: () -> Void
    private let onEdit: (MixedFilamentSlot) -> Void
    private let onRemove: (_ slot: Int) -> Void
    private let onRemoveAll: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        presets: Presets,
        colorOf: @escaping (Int) -> Color,
        enabled: Bool,
        onAdd: @escaping () -> Void,
        onEdit: @escaping (MixedFilamentSlot) -> Void,
        onRemove: @escaping (_ slot: Int) -> Void,
        onRemoveAll: @escaping () -> Void
    ) {
        self.presets = presets
        self.colorOf = colorOf
        self.enabled = enabled
        self.onAdd = onAdd
        self.onEdit = onEdit
        self.onRemove = onRemove
        self.onRemoveAll = onRemoveAll
    }

    var body: some View {
        let mixed = presets.mixedFilaments
        let physical = mixed.isEmpty ? presets.selection.allFilaments.count : presets.physicalFilaments
        let canMix = physical >= 2
        // EnforcerBlockerType::ExtruderMax: a plate prints with at most 64 filaments.
        let atLimit = presets.selection.allFilaments.count >= maxFilaments
        if canMix {
            if !mixed.isEmpty {
                list(mixed, atLimit: atLimit)
            } else if !atLimit {
                addButton
            }
        }
    }

    /// iOS: one button, where the Android row holds an icon button of the same click.
    private var addButton: some View {
        Button(action: onAdd) {
            HStack(alignment: .center, spacing: 0) {
                OrcaIconView(.addFilament, tint: enabled ? theme.colors.textSide : theme.colors.textDisabledOnBox, size: theme.dimensions.icon)
                    .frame(width: 26, height: 26)
                    .orcaMinimumTouchTarget()
                Text(catalog.translate("Add Mixed Filament"))
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.colors.buttonBackground, in: theme.shapes.control)
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
        .disabled(!enabled)
        .padding(.top, 8)
    }

    private func list(_ mixed: [MixedFilamentSlot], atLimit: Bool) -> some View {
        // OrcaSidebarSection's Arrangement.spacedBy(8.dp), whose children these are.
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Mixed Filament"))
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.head14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                OrcaIconButton(
                    .deleteFilament,
                    contentDescription: catalog.translate("Remove last mixed filament"),
                    onClick: { if let last = mixed.last { onRemove(last.slot) } },
                    enabled: enabled
                )
                OrcaIconButton(
                    .deleteAllFilaments,
                    contentDescription: catalog.translate("Remove all mixed filaments"),
                    onClick: onRemoveAll,
                    enabled: enabled
                )
                OrcaIconButton(
                    .addFilament,
                    contentDescription: catalog.translate("Add mixed filament"),
                    onClick: onAdd,
                    enabled: enabled && !atLimit
                )
            }
            .padding(.top, 12)
            if mixed.contains(where: \.broken) {
                // The desktop app's BBLMixedFilamentBroken notification.
                Text(catalog.translate("Mixed filament has invalid or mismatched components. Please re-edit affected entries."))
                    .foregroundStyle(theme.colors.error)
                    .font(theme.typography.body13)
                    .padding(.vertical, 4)
            }
            ForEach(mixed, id: \.slot) { slot in
                MixedFilamentRow(
                    slot: slot,
                    presets: presets,
                    colorOf: colorOf,
                    enabled: enabled,
                    onEdit: { onEdit(slot) },
                    onRemove: { onRemove(slot.slot) }
                )
            }
        }
    }
}

private struct MixedFilamentRow: View {
    let slot: MixedFilamentSlot
    let presets: Presets
    let colorOf: (Int) -> Color
    let enabled: Bool
    let onEdit: () -> Void
    let onRemove: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let gradient = !slot.ramp.isEmpty
        Button(action: onEdit) {
            HStack(alignment: .center, spacing: 0) {
                // The slot's swatch, its gradient from the bottom up when it fades.
                MixedSwatch(number: slot.slot + 1, color: colorOf(slot.slot), ramp: slot.ramp)
                Color.clear.frame(width: 10, height: 0)
                ForEach(slot.mix.components.indices, id: \.self) { index in
                    let component = slot.mix.components[index]
                    if index > 0 {
                        Text(verbatim: gradient ? "→" : "+")
                            .foregroundStyle(colors.text)
                            .font(theme.typography.body13)
                            .padding(.horizontal, 4)
                    }
                    let valid = component >= 1 && component <= presets.physicalFilaments
                    if valid {
                        OrcaFilamentSlot(component, color: colorOf(component - 1))
                    } else {
                        // A component that was deleted: a dash in an empty box.
                        Text(verbatim: "—")
                            .foregroundStyle(colors.textDimmed)
                            .font(theme.typography.body13)
                            .frame(width: 22, height: 22)
                            .overlay(Rectangle().strokeBorder(colors.textDimmed, lineWidth: 1))
                    }
                    if !gradient {
                        Text(verbatim: "\(slot.mix.ratios.getOrNull(index) ?? 0)%")
                            .foregroundStyle(colors.text)
                            .font(theme.typography.body13)
                            .padding(.leading, 4)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
        .disabled(!enabled)
        // onLongClick, which opens nothing while the row is disabled.
        .orcaContextMenu {
            if enabled {
                OrcaMenuItem(catalog.translate("Edit"), onClick: onEdit)
                OrcaMenuItem(catalog.translate("Delete"), onClick: onRemove)
            }
        }
        .padding(.top, 6)
    }
}

/// A mix's swatch with its number: its blend, or its gradient from the bottom up.
private struct MixedSwatch: View {
    let number: Int
    let color: Color
    let ramp: [String]
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if ramp.isEmpty {
            OrcaFilamentSlot(number, color: color)
        } else {
            let colors = Array(ramp.compactMap(hexColor).reversed())
            Text(String(number))
                .foregroundStyle(Color.white)
                .font(theme.typography.body13)
                .frame(width: 22, height: 22)
                .background(LinearGradient(colors: colors.isEmpty ? [color, color] : colors, startPoint: .top, endPoint: .bottom))
        }
    }
}

/// MixedFilamentDialog of OrcaSlicer 2.5: the components, two or three, their
/// ratio by a slider of two or a triangle of three, the gradient of two, the
/// recommended blends and the preview, which the engine draws as the mix
/// changes; OK waits for a filament in every row, all of one type.
///
/// iOS: shown while `initial` and `presets` are set.
struct MixedFilamentDialog: ViewModifier {
    let initial: MixedFilament?
    let editing: Bool
    let presets: Presets?
    let colorOf: (Int) -> Color
    let preview: @MainActor (MixedFilament) async -> MixedFilamentPreview?
    let onConfirm: (MixedFilament) -> Void
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content.orcaSheet(value: presets == nil ? nil : initial, onDismissRequest: onDismiss, skipPartiallyExpanded: true) { initial in
            if let presets {
                MixedFilamentContent(
                    initial: initial,
                    editing: editing,
                    presets: presets,
                    colorOf: colorOf,
                    preview: preview,
                    onConfirm: onConfirm,
                    onDismiss: onDismiss
                )
                // Another mix starts the dialog's state again.
                .id(initial)
            }
        }
    }
}

extension View {
    /// MixedFilamentDialog while `initial` and `presets` are set.
    func mixedFilamentDialog(
        initial: MixedFilament?,
        editing: Bool,
        presets: Presets?,
        colorOf: @escaping (Int) -> Color,
        preview: @escaping @MainActor (MixedFilament) async -> MixedFilamentPreview?,
        onConfirm: @escaping (MixedFilament) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(MixedFilamentDialog(
            initial: initial,
            editing: editing,
            presets: presets,
            colorOf: colorOf,
            preview: preview,
            onConfirm: onConfirm,
            onDismiss: onDismiss
        ))
    }
}

private struct MixedFilamentContent: View {
    let presets: Presets
    let colorOf: (Int) -> Color
    let preview: @MainActor (MixedFilament) async -> MixedFilamentPreview?
    let onConfirm: (MixedFilament) -> Void
    let onDismiss: () -> Void
    /// Kept as the dialog opened, as the caller lets the mix go before the sheet has gone.
    @State private var editing: Bool
    @State private var mix: MixedFilament
    @State private var shown: MixedFilamentPreview?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.displayScale) private var displayScale

    init(
        initial: MixedFilament,
        editing: Bool,
        presets: Presets,
        colorOf: @escaping (Int) -> Color,
        preview: @escaping @MainActor (MixedFilament) async -> MixedFilamentPreview?,
        onConfirm: @escaping (MixedFilament) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.presets = presets
        self.colorOf = colorOf
        self.preview = preview
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        _editing = State(initialValue: editing)
        _mix = State(initialValue: MixedFilamentEditing.forEditing(initial))
    }

    private var physical: Int {
        presets.mixedFilaments.isEmpty ? presets.selection.allFilaments.count : presets.physicalFilaments
    }

    var body: some View {
        let colors = theme.colors
        let n = mix.components.count
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(catalog.translate(editing ? "Edit Mixed Filament" : "Add Mixed Filament"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
                previewPanel(n)
                materials(n)
                ratio(n)
                // create_gradient_section(): two colours only.
                if n == 2 { gradientSection }
                warning
                recommendationGrid
                buttonPanel
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: mix) {
            let next = await preview(mix)
            if Task.isCancelled { return }
            shown = next
        }
    }

    /// create_preview_panel()
    private func previewPanel(_ n: Int) -> some View {
        let ramp = Array((shown?.ramp ?? []).compactMap(hexColor).reversed())
        let blend = shown.flatMap { hexColor($0.color) } ?? theme.colors.buttonBackground
        return VStack(alignment: .center, spacing: 0) {
            RoundedRectangle(cornerRadius: 6, style: .circular)
                .fill(LinearGradient(colors: mix.gradient && n == 2 && ramp.count >= 2 ? ramp : [blend, blend], startPoint: .top, endPoint: .bottom))
                .frame(width: 96, height: 96)
            Text(catalog.translate("Effect Preview"))
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body13)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    /// create_material_selection()
    @ViewBuilder
    private func materials(_ n: Int) -> some View {
        let physical = self.physical
        let names = (0..<physical).map { index in presets.filaments.labelOf(presets.selection.allFilaments[index].value) }
        // collect_physical_filament_info(): the coarse type of each, "PLA" when unknown.
        let types = (0..<physical).map { presets.filamentTypes.getOrNull($0)?.ifEmpty("PLA") ?? "PLA" }
        let selectText = catalog.translate("-- Select --")
        Text(catalog.translate("Select Mixed Materials"))
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.head14)
        ForEach(mix.components.indices, id: \.self) { index in
            let component = mix.components[index]
            let choices = MixedFilamentEditing.choices(mix, index, types)
            if let selected = choices.first(where: { $0.filament == component }) ?? choices.first {
                OrcaComboBox(
                    items: choices,
                    selected: selected,
                    label: { choice in choice.filament == 0 ? selectText : names.getOrNull(choice.filament - 1) ?? "" },
                    onSelect: { choice in mix = MixedFilamentEditing.select(mix, index, choice.filament) },
                    leading: {
                        if component >= 1 {
                            OrcaFilamentSlot(component, color: colorOf(component - 1))
                            Color.clear.frame(width: 8, height: 0)
                        }
                    },
                    itemLeading: { choice in choiceImage(choice) }
                )
            }
        }
        HStack(spacing: 8) {
            OrcaOutlinedButton(
                catalog.translate("+ Add Material"),
                onClick: { if let added = MixedFilamentEditing.addMaterial(mix, physical) { mix = added } },
                enabled: n < MixedFilamentEditing.maxComponents && physical > n
            )
            if n >= 3 {
                OrcaOutlinedButton(catalog.translate("- Delete Material"), onClick: { mix = MixedFilamentEditing.removeMaterial(mix) })
            }
        }
    }

    /// The filament's slot as the picture iOS's menu draws beside an item; an
    /// empty one of its size beside "-- Select --".
    private func choiceImage(_ choice: MixedFilamentEditing.Choice) -> Image {
        let slot = ZStack {
            Color.clear.frame(width: 22, height: 22)
            if choice.filament >= 1 {
                // DD_ITEM_STYLE_DIMMED: a filament of another type than the others'.
                OrcaFilamentSlot(choice.filament, color: colorOf(choice.filament - 1))
                    .opacity(choice.dimmed ? 0.4 : 1)
            }
        }
        let renderer = ImageRenderer(content: slot.environment(\.orcaTheme, theme))
        renderer.scale = displayScale
        guard let picture = renderer.cgImage else { return Image(systemName: "square.fill") }
        return Image(decorative: picture, scale: displayScale).renderingMode(.original)
    }

    /// create_ratio_slider() and create_triangle_picker()
    @ViewBuilder
    private func ratio(_ n: Int) -> some View {
        let colors = theme.colors
        if n == 2 && !mix.gradient {
            Text(catalog.translate("Ratio"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head14)
            HStack(alignment: .center, spacing: 0) {
                Text(verbatim: "\(mix.ratios[0])%")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .frame(width: 44, alignment: .leading)
                Slider(
                    value: Binding(get: { Double(mix.ratios[0]) }, set: { mix = MixedFilamentEditing.setRatio(mix, $0.roundToInt()) }),
                    in: Double(MixedFilamentEditing.minComponentRatio)...Double(100 - MixedFilamentEditing.minComponentRatio)
                ) {
                    Text(catalog.translate("Ratio"))
                }
                .accessibilityValue(Text(verbatim: "\(mix.ratios[0])%"))
                // The track in the first component's colour up to the thumb and in
                // the second's after it, which shows through iOS's own track.
                .tint(colorOf(mix.components[0] - 1))
                .background {
                    Capsule(style: .circular)
                        .fill(colorOf(mix.components[1] - 1))
                        .frame(height: 4)
                }
                .frame(maxWidth: .infinity)
                Text(verbatim: "\(mix.ratios[1])%")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .frame(width: 44, alignment: .leading)
                    .padding(.leading, 8)
            }
        } else if n >= 3 {
            Text(catalog.translate("Ratio"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head14)
            RatioTriangle(
                ratios: mix.ratios,
                colors: mix.components.map { $0 >= 1 ? colorOf($0 - 1) : colors.buttonBackground },
                numbers: mix.components,
                onRatios: { r0, r1, r2 in mix = MixedFilamentEditing.setTriangle(mix, r0, r1, r2) }
            )
        }
    }

    @ViewBuilder
    private var gradientSection: some View {
        CheckRow(catalog.translate("Gradient Effect"), checked: mix.gradient) { mix = MixedFilamentEditing.setGradient(mix, $0) }
        if mix.gradient {
            // update_gradient_direction_items(): "first → second" and back.
            let a = mix.components[0]
            let b = mix.components[1]
            OrcaComboBox(
                items: [0, 1],
                selected: mix.gradientDirection,
                label: { direction in direction == 0 ? "\(a) → \(b)" : "\(b) → \(a)" },
                onSelect: { mix = MixedFilamentEditing.setDirection(mix, $0) }
            )
            // The custom curve editor, between the direction and the per-part toggle.
            GradientCurveEditor(
                curve: GradientCurve.of(mix.gradientCurve, mix.gradientDirection),
                colorLow: componentColor(a, physical, colorOf),
                colorHigh: componentColor(b, physical, colorOf),
                onChange: { mix = MixedFilamentEditing.setCurve(mix, $0) }
            )
            CheckRow(catalog.translate("Enable per-part gradient effect"), checked: mix.perPartGradient) {
                mix = MixedFilamentEditing.setPerPartGradient(mix, $0)
            }
        }
    }

    /// paint_warning_panel(): the components' types do not match.
    @ViewBuilder
    private var warning: some View {
        if let current = shown, current.mismatchedTypes.count > 1 {
            let parts = zip(current.mismatchedTypes, current.mismatchedSlots).map { type, slots in
                catalog.format(OrcaText(msgid: "Slot %s (%s)", args: [slots.map { String($0) }.joined(separator: ", "), type]))
            }.joined(separator: "; ")
            Text(catalog.format(OrcaText(msgid: "Different filament types cannot be mixed: %s. Please select the same filament type.", args: [parts])))
                .foregroundStyle(theme.colors.error)
                .font(theme.typography.body13)
        }
    }

    /// create_recommendation_grid()
    @ViewBuilder
    private var recommendationGrid: some View {
        let recommendations = shown?.recommendations ?? []
        if !recommendations.isEmpty {
            Text(catalog.translate("Mixing Recommendations"))
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.head14)
            FlowRow(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(recommendations.indices, id: \.self) { index in
                    let recommendation = recommendations[index]
                    let shape = RoundedRectangle(cornerRadius: 4, style: .circular)
                    Button { mix = MixedFilamentEditing.recommend(mix, recommendation) } label: {
                        shape
                            .fill(hexColor(recommendation.color) ?? theme.colors.buttonBackground)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.clickable(in: shape))
                    .accessibilityLabel(recommendation.names)
                }
            }
        }
    }

    /// create_button_panel(), with update_ok_button_state()'s reason under it.
    @ViewBuilder
    private var buttonPanel: some View {
        let reason: String? = if shown?.hasUnselected == true {
            catalog.translate("Please select a filament for all components")
        } else if let shown, shown.mismatchedTypes.count > 1 {
            catalog.translate("Cannot mix different filament types")
        } else {
            nil
        }
        if let reason {
            Text(reason)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
        }
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            OrcaButton(catalog.translate("Cancel"), onClick: onDismiss, style: .regular)
            OrcaButton(catalog.translate("OK"), onClick: { onConfirm(mix) }, enabled: shown?.canConfirm == true)
        }
        .padding(.bottom, 12)
    }
}

/// OrcaCheckBox with its text beside it.
///
/// iOS: the whole row toggles, and VoiceOver reads the text with the box.
private struct CheckRow: View {
    let text: String
    let checked: Bool
    let onCheckedChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, checked: Bool, onCheckedChange: @escaping (Bool) -> Void) {
        self.text = text
        self.checked = checked
        self.onCheckedChange = onCheckedChange
    }

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onCheckedChange($0) })) {
            HStack(alignment: .center, spacing: 8) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(text)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body13)
            }
        }
        .toggleStyle(RowToggleStyle())
    }
}

/// comp_colour(): a component's filament colour, #D9D9D9 while none is chosen.
private func componentColor(_ component: Int, _ physical: Int, _ colorOf: (Int) -> Color) -> Color {
    component >= 1 && component <= physical ? colorOf(component - 1) : Color(.sRGB, white: 217.0 / 255, opacity: 1)
}

/// confirm_create_decompose_missing_components(): the base colours the project
/// lacks join it as physical filaments once OK goes on; "Don't show again"
/// turns the question off.
///
/// iOS: a sheet, as an alert holds no check box, shown while `result` is set,
/// with Cancel and OK in its bar; a swipe down is Cancel.
struct DecomposeMissingQuestion: ViewModifier {
    let result: ColorDecomposeResult?
    let onAnswer: (_ ok: Bool, _ dontShowAgain: Bool) -> Void

    func body(content: Content) -> some View {
        content.dialogSheet(value: result, onDismissRequest: { onAnswer(false, false) }) { result in
            DecomposeMissingContent(result: result, onAnswer: onAnswer)
        }
    }
}

extension View {
    /// DecomposeMissingQuestion while `result` is set.
    func decomposeMissingQuestion(result: ColorDecomposeResult?, onAnswer: @escaping (_ ok: Bool, _ dontShowAgain: Bool) -> Void) -> some View {
        modifier(DecomposeMissingQuestion(result: result, onAnswer: onAnswer))
    }
}

private struct DecomposeMissingContent: View {
    let result: ColorDecomposeResult
    let onAnswer: (_ ok: Bool, _ dontShowAgain: Bool) -> Void
    @State private var dontShowAgain = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // TRN %1% is a color name such as "Cyan", %2% is a filament type such as "PLA Basic"
        let names = result.missing.map { missing in
            catalog.format(OrcaText(msgid: "%1% %2%", args: [catalog.translate(missing.base.msgid), missing.basicType], context: "Color and filament type"))
        }.joined(separator: catalog.translate(", "))
        DialogSheet(
            catalog.translate("Tip"),
            dismiss: DialogButton(catalog.translate("Cancel")) { onAnswer(false, false) },
            confirm: DialogButton(catalog.translate("OK")) { onAnswer(true, dontShowAgain) }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text(
                    catalog.format(
                        OrcaText(
                            msgid: "The current filament list does not contain %s. A project filament required by the mixed filament will be created "
                                + "automatically after decomposition.",
                            args: [names],
                            msgidPlural: "The current filament list does not contain %s. Project filaments required by the mixed filament will be "
                                + "created automatically after decomposition.",
                            count: Int64(result.missing.count)
                        )
                    )
                )
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                CheckRow(catalog.translate("Don't show again"), checked: dontShowAgain) { dontShowAgain = $0 }
            }
        }
    }
}

/// The triangle picker of three components: a corner per component, its
/// colour and number; a touch or drag inside sets the ratios by how near it
/// is to each corner (barycentric weights), which apply_dragged_triangle_ratio()
/// keeps at ten percent each.
private struct RatioTriangle: View {
    let ratios: [Int]
    let colors: [Color]
    let numbers: [Int]
    let onRatios: (Int, Int, Int) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let ink = theme.colors.text
        // The sizes in pixels, which Kotlin draws in, as points.
        let pixel = 1 / displayScale
        VStack(alignment: .center, spacing: 0) {
            Canvas { context, size in
                let corners = triangleCorners(size.width, size.height, 18 * pixel)
                let path = Path { path in
                    path.move(to: corners[0])
                    path.addLine(to: corners[1])
                    path.addLine(to: corners[2])
                    path.closeSubpath()
                }
                var faded = context
                faded.opacity = 0.35
                faded.fill(path, with: .linearGradient(Gradient(colors: Array(colors.prefix(3))), startPoint: corners[1], endPoint: corners[2]))
                context.stroke(path, with: .color(ink), lineWidth: 2 * pixel)
                for (index, corner) in corners.enumerated() {
                    context.fill(circle(corner, 14 * pixel), with: .color(colors.getOrNull(index) ?? ink))
                }
                let sum = CGFloat(max(ratios.prefix(3).reduce(0, +), 1))
                var point = CGPoint.zero
                for (index, corner) in corners.enumerated() {
                    let share = CGFloat(ratios.getOrNull(index) ?? 0) / sum
                    point.x += corner.x * share
                    point.y += corner.y * share
                }
                context.fill(circle(point, 10 * pixel), with: .color(.white))
                context.stroke(circle(point, 10 * pixel), with: .color(ink), lineWidth: 2 * pixel)
            }
            .frame(width: triangleSize.width, height: triangleSize.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { pick($0.location, 18 * pixel) })
            .accessibilityElement()
            .accessibilityLabel(catalog.translate("Ratio"))
            HStack(spacing: 12) {
                ForEach(Array(numbers.prefix(3).enumerated()), id: \.offset) { index, number in
                    HStack(alignment: .center, spacing: 0) {
                        OrcaFilamentSlot(number, color: colors.getOrNull(index) ?? ink)
                        Text(verbatim: "\(ratios.getOrNull(index) ?? 0)%")
                            .foregroundStyle(ink)
                            .font(theme.typography.body13)
                            .padding(.leading, 4)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func pick(_ position: CGPoint, _ margin: CGFloat) {
        let weights = barycentric(position, triangleCorners(triangleSize.width, triangleSize.height, margin))
        onRatios(Double(weights[0] * 100).roundToInt(), Double(weights[1] * 100).roundToInt(), Double(weights[2] * 100).roundToInt())
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }
}

private let triangleSize = CGSize(width: 220, height: 190)

/// The first component at the top, the second at the bottom left, the third at the bottom right.
private func triangleCorners(_ width: CGFloat, _ height: CGFloat, _ margin: CGFloat) -> [CGPoint] {
    [CGPoint(x: width / 2, y: margin), CGPoint(x: margin, y: height - margin), CGPoint(x: width - margin, y: height - margin)]
}

/// How near [point] is to each corner, clamped into the triangle and summing to one.
private func barycentric(_ point: CGPoint, _ corners: [CGPoint]) -> [CGFloat] {
    let (a, b, c) = (corners[0], corners[1], corners[2])
    let det = (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
    let w0 = ((b.y - c.y) * (point.x - c.x) + (c.x - b.x) * (point.y - c.y)) / det
    let w1 = ((c.y - a.y) * (point.x - c.x) + (a.x - c.x) * (point.y - c.y)) / det
    let weights = [w0, w1, 1 - w0 - w1].map { max($0, 0) }
    let total = weights.reduce(0, +)
    let sum = total > 0 ? total : 1
    return weights.map { $0 / sum }
}

/// "#RRGGBB" as OrcaSlicer writes a colour.
private func hexColor(_ value: String) -> Color? {
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    if hex.utf16.count < 6 { return nil }
    guard let rgb = Int64(hex.take(6), radix: 16) else { return nil }
    return Color(.sRGB, red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, opacity: 1)
}

/// EnforcerBlockerType::ExtruderMax
let maxFilaments = 64
