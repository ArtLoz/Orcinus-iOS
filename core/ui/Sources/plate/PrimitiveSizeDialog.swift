// Port of :core:ui plate/PrimitiveSizeDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// PrimitiveSizeDialog of OrcaSlicer 2.5: the dimensions of a shape in
/// millimetres before it is added, with "Uniform scale" (more than one
/// dimension: changing one changes the others in proportion), "Save these
/// settings as default" and "Don't show again"; OK warns of a value that is
/// no number or not above zero. The desktop's tooltips of the boxes show as
/// their second lines, as a phone has no hover.
///
/// A sheet, shown while `question` is set, with Cancel and OK in its bar; as
/// the Android dialog takes no tap outside it, a swipe does not close it. The
/// warning is iOS's alert over it.
public struct PrimitiveSizeDialog: ViewModifier {
    let question: PrimitiveSizeQuestion?
    let onAnswer: (PrimitiveSizeAnswer) -> Void
    let onCancel: () -> Void

    public init(question: PrimitiveSizeQuestion?, onAnswer: @escaping (PrimitiveSizeAnswer) -> Void, onCancel: @escaping () -> Void) {
        self.question = question
        self.onAnswer = onAnswer
        self.onCancel = onCancel
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: question, onDismissRequest: onCancel) { question in
            // remember(question): another question starts the fields again.
            PrimitiveSizeContent(question: question, onAnswer: onAnswer, onCancel: onCancel)
                .id(question)
        }
    }
}

extension View {
    /// PrimitiveSizeDialog while `question` is set.
    public func primitiveSizeDialog(question: PrimitiveSizeQuestion?, onAnswer: @escaping (PrimitiveSizeAnswer) -> Void, onCancel: @escaping () -> Void) -> some View {
        modifier(PrimitiveSizeDialog(question: question, onAnswer: onAnswer, onCancel: onCancel))
    }
}

/// A value the dialog refuses: the message, and the field it is about.
private struct SizeWarning: Equatable {
    let message: String
    let field: Int
}

private struct PrimitiveSizeContent: View {
    let question: PrimitiveSizeQuestion
    let onAnswer: (PrimitiveSizeAnswer) -> Void
    let onCancel: () -> Void
    /// What the fields hold; nil until one is edited, as their first texts are in the locale's separator.
    @State private var edited: [String]?
    /// m_last_values: the last valid value of each field, which uniform scaling multiplies.
    @State private var last: [Double]
    @State private var uniform = false
    @State private var saveDefault = false
    @State private var dontShow = false
    @State private var warning: SizeWarning?
    @FocusState private var focus: Int?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(question: PrimitiveSizeQuestion, onAnswer: @escaping (PrimitiveSizeAnswer) -> Void, onCancel: @escaping () -> Void) {
        self.question = question
        self.onAnswer = onAnswer
        self.onCancel = onCancel
        _last = State(initialValue: question.fields.map(\.value))
    }

    private var texts: [String] { edited ?? question.fields.map { format($0.value) } }

    /// double_to_string(value, 2) in the user's decimal separator.
    private func format(_ value: Double) -> String {
        var text = Substring(localizedFixed(value, 2, locale))
        while text.last == "0" { text.removeLast() }
        while text.last == "." || text.last == "," { text.removeLast() }
        return String(text)
    }

    private func onInput(_ index: Int, _ value: String) {
        var texts = texts
        texts[index] = value
        // on_input_changed()
        if let number = parse(value), number > 0 {
            if uniform {
                let ratio = number / last[index]
                for other in texts.indices where other != index {
                    last[other] *= ratio
                    texts[other] = format(last[other])
                }
            }
            last[index] = number
        }
        edited = texts
    }

    private func confirm() {
        // read_values()
        var values: [Double] = []
        for (index, text) in texts.enumerated() {
            guard let number = parse(text), number > 0 else {
                warning = SizeWarning(message: parse(text) == nil ? "Invalid numeric input." : "The size must be greater than zero", field: index)
                return
            }
            values.append(number)
        }
        onAnswer(PrimitiveSizeAnswer(values: values, saveAsDefault: saveDefault, dontShowAgain: dontShow))
    }

    var body: some View {
        let texts = texts
        DialogSheet(
            catalog.translate(question.shape),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onCancel),
            confirm: DialogButton(catalog.translate("OK"), action: confirm)
        ) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(question.fields.indices, id: \.self) { index in
                    let label = catalog.translate(question.fields[index].label)
                    let isLast = index == question.fields.count - 1
                    HStack(alignment: .center, spacing: 0) {
                        Text(label)
                            .font(theme.typography.body14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityHidden(true)
                        OrcaTextField(texts[index], onValueChange: { onInput(index, $0) }, unit: catalog.translate("mm"))
                            #if os(iOS)
                            .orcaNumberKeyboard(.numbersAndPunctuation)
                            #endif
                            .submitLabel(isLast ? .done : .next)
                            .onSubmit { if isLast { confirm() } else { focus = index + 1 } }
                            .focused($focus, equals: index)
                            .accessibilityLabel(label)
                            .frame(width: 140)
                    }
                }
                if question.fields.count > 1 {
                    CheckRow(
                        catalog.translate("Uniform scale"),
                        hint: catalog.translate("Changing one dimension changes the others in proportion."),
                        checked: uniform
                    ) { uniform = $0 }
                }
                CheckRow(
                    catalog.translate("Save these settings as default"),
                    hint: catalog.translate("If enabled, these dimensions are used for this shape from now on, also when this dialog is not shown."),
                    checked: saveDefault
                ) { saveDefault = $0 }
                CheckRow(
                    catalog.translate("Don't show again"),
                    hint: catalog.translate("If enabled, shapes are added at their default size without asking. The dialog can be turned back on in Preferences."),
                    checked: dontShow
                ) { dontShow = $0 }
            }
        }
        .interactiveDismissDisabled()
        // The first field takes the focus.
        .onAppear { focus = question.fields.isEmpty ? nil : 0 }
        .dialogAlert("", value: warning) { warning in
            Button(catalog.translate("OK")) {
                self.warning = nil
                // The field the warning is about takes the focus.
                focus = warning.field
            }
        } message: { warning in
            Text(catalog.translate(warning.message))
        }
    }
}

private struct CheckRow: View {
    let text: String
    let hint: String
    let checked: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, hint: String, checked: Bool, onChange: @escaping (Bool) -> Void) {
        self.text = text
        self.hint = hint
        self.checked = checked
        self.onChange = onChange
    }

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(alignment: .top, spacing: 8) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                VStack(alignment: .leading, spacing: 0) {
                    Text(text)
                        .font(theme.typography.body14)
                    Text(hint)
                        .font(theme.typography.body12)
                        .foregroundStyle(theme.colors.textDimmed)
                }
            }
        }
        .toggleStyle(RowToggleStyle())
    }
}

/// parse_input(): the number in the field, with either decimal separator; nil when it is not a finite number.
private func parse(_ text: String) -> Double? {
    text.trim().replacingOccurrences(of: ",", with: ".").toDoubleOrNull().flatMap { $0.isFinite ? $0 : nil }
}

/// Kotlin's `String.format(locale, "%.<decimals>f", value)`, in the locale's decimal separator.
internal func localizedFixed(_ value: Double, _ decimals: Int, _ locale: Locale) -> String {
    formatFixed(value, decimals).replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
}
