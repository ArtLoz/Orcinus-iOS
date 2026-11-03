// Port of :core:ui plate/StepMeshDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What counts the triangles a STEP file makes with the linear and angle
/// deflections; 0 for a count that was stopped.
public typealias StepTriangleCount = @MainActor (_ linear: Double, _ angle: Double) async -> Int64

/// StepMeshDialog: the linear and angle deflections a STEP file is meshed with,
/// each a slider with its field (0.001–0.1 and 0.01–1), whether its compounds
/// split into objects, and the triangles the file makes with them, counted
/// again when a slider is let go or a field is left (`countTriangles` gives 0
/// for a count that was stopped, which leaves "Calculating, please wait...").
/// A field left with a value out of range says so and takes its last value
/// back. OK answers with the values, "Don't show again" turning the dialog off;
/// Cancel and closing the dialog answer nil.
///
/// A sheet, shown while `question` is set, with Cancel and OK in its bar; as
/// the Android dialog takes no tap outside it, a swipe does not close it. The
/// warning of a field is iOS's alert over it. The sliders are iOS's, in the
/// accent colour, with iOS's white thumb.
public struct StepMeshDialog: ViewModifier {
    let question: StepMeshQuestion?
    let countTriangles: StepTriangleCount
    let onAnswer: (StepMeshChoice?) -> Void

    public init(question: StepMeshQuestion?, countTriangles: @escaping StepTriangleCount, onAnswer: @escaping (StepMeshChoice?) -> Void) {
        self.question = question
        self.countTriangles = countTriangles
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: question, onDismissRequest: { onAnswer(nil) }) { question in
            StepMeshContent(question: question, countTriangles: countTriangles, onAnswer: onAnswer)
        }
    }
}

extension View {
    /// StepMeshDialog while `question` is set.
    public func stepMeshDialog(
        question: StepMeshQuestion?,
        countTriangles: @escaping StepTriangleCount,
        onAnswer: @escaping (StepMeshChoice?) -> Void
    ) -> some View {
        modifier(StepMeshDialog(question: question, countTriangles: countTriangles, onAnswer: onAnswer))
    }
}

/// The values counted last.
private struct Counted: Equatable {
    let first: Double
    let second: Double
}

/// The field of a deflection, which has the focus.
private enum DeflectionField: Hashable {
    case linear
    case angle
}

private struct StepMeshContent: View {
    let countTriangles: StepTriangleCount
    let onAnswer: (StepMeshChoice?) -> Void
    // m_linear_last and m_angle_last: the values the dialog works with.
    @State private var linearLast: String
    @State private var angleLast: String
    @State private var linearText: String
    @State private var angleText: String
    @State private var split: Bool
    @State private var dontShowAgain = false
    @State private var warning: String?
    // update_mesh_number_text(): the values counted last, and their count.
    @State private var counted: Counted
    @State private var count: Int64?
    @FocusState private var focus: DeflectionField?
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(question: StepMeshQuestion, countTriangles: @escaping StepTriangleCount, onAnswer: @escaping (StepMeshChoice?) -> Void) {
        self.countTriangles = countTriangles
        self.onAnswer = onAnswer
        let initial = question.options
        let linearLast = format(initial.linearDeflection, 3)
        let angleLast = format(initial.angleDeflection, 2)
        _linearLast = State(initialValue: linearLast)
        _angleLast = State(initialValue: angleLast)
        _linearText = State(initialValue: linearLast)
        _angleText = State(initialValue: angleLast)
        _split = State(initialValue: initial.splitCompound)
        _counted = State(initialValue: Counted(first: linearLast.toDoubleOrNull()!, second: angleLast.toDoubleOrNull()!))
    }

    var body: some View {
        let colors = theme.colors
        let linear = Deflection(
            title: "Linear Deflection",
            text: linearText,
            slider: sliderLinear,
            decimals: 3,
            range: 0.001...0.1,
            warning: "Please input a valid value (0.001 < linear deflection < 0.1)",
            onText: { linearText = $0 },
            onValue: { linearText = $0; linearLast = $0 },
            onLeft: { valid in
                if valid { linearLast = linearText } else { linearText = linearLast }
                counted = Counted(first: linearLast.toDoubleOrNull()!, second: angleLast.toDoubleOrNull()!)
            }
        )
        let angle = Deflection(
            title: "Angle Deflection",
            text: angleText,
            slider: sliderAngle,
            decimals: 2,
            range: 0.01...1.0,
            warning: "Please input a valid value (0.01 < angle deflection < 1.0)",
            onText: { angleText = $0 },
            onValue: { angleText = $0; angleLast = $0 },
            onLeft: { valid in
                if valid { angleLast = angleText } else { angleText = angleLast }
                counted = Counted(first: linearLast.toDoubleOrNull()!, second: angleLast.toDoubleOrNull()!)
            }
        )
        DialogSheet(
            catalog.translate("Step file import parameters"),
            dismiss: DialogButton(catalog.translate("Cancel")) { onAnswer(nil) },
            confirm: DialogButton(catalog.translate("OK")) {
                // The fields leave their focus before OK takes their values.
                focus = nil
                let linearValue = linearText.toDoubleOrNull().flatMap { linear.range.contains($0) ? $0 : nil }
                let angleValue = angleText.toDoubleOrNull().flatMap { angle.range.contains($0) ? $0 : nil }
                if let linearValue, let angleValue {
                    onAnswer(StepMeshChoice(options: StepMeshOptions(linearDeflection: linearValue, angleDeflection: angleValue, splitCompound: split), dontShowAgain: dontShowAgain))
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(catalog.translate("Smaller linear and angular deflections result in higher-quality transformations but increase the processing time."))
                        .font(theme.typography.body14)
                    OrcaLink(catalog.translate("Wiki Guide")) {
                        if let url = URL(string: wikiGuide) { openURL(url) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(colors.sidebarBackground, in: theme.shapes.control)
                DeflectionRow(deflection: linear, field: .linear, focus: $focus) { warning = $0 }
                DeflectionRow(deflection: angle, field: .angle, focus: $focus) { warning = $0 }
                CheckRow(catalog.translate("Split compound and compsolid into multiple objects"), checked: split) { split = $0 }
                Text(catalog.translate("Number of triangular facets") + ": " + (count.map { String($0) } ?? catalog.translate("Calculating, please wait...")))
                    .font(theme.typography.body14)
                CheckRow(catalog.translate("Don't show again"), checked: dontShowAgain) { dontShowAgain = $0 }
            }
        }
        .interactiveDismissDisabled()
        .task(id: counted) {
            count = nil
            let triangles = await countTriangles(counted.first, counted.second)
            if Task.isCancelled { return }
            count = triangles != 0 ? triangles : nil
        }
        .dialogAlert("", value: warning) { _ in
            Button(catalog.translate("OK")) { warning = nil }
        } message: { message in
            Text(catalog.translate(message))
        }
    }
}

/// A deflection of the dialog: its slider's scale, its field's decimals and range, and what changes it.
private final class Deflection {
    let title: String
    let text: String
    /// SLIDER_SCALE: the value of one step of the slider, which runs from 1 to 100 steps.
    let slider: Double
    let decimals: Int
    let range: ClosedRange<Double>
    let warning: String
    let onText: (String) -> Void
    let onValue: (String) -> Void
    /// The field or the slider was left; valid tells whether the field's value is in range.
    let onLeft: (_ valid: Bool) -> Void

    init(
        title: String,
        text: String,
        slider: Double,
        decimals: Int,
        range: ClosedRange<Double>,
        warning: String,
        onText: @escaping (String) -> Void,
        onValue: @escaping (String) -> Void,
        onLeft: @escaping (_ valid: Bool) -> Void
    ) {
        self.title = title
        self.text = text
        self.slider = slider
        self.decimals = decimals
        self.range = range
        self.warning = warning
        self.onText = onText
        self.onValue = onValue
        self.onLeft = onLeft
    }
}

private struct DeflectionRow: View {
    let deflection: Deflection
    let field: DeflectionField
    let focus: FocusState<DeflectionField?>.Binding
    let onWarning: (String) -> Void
    @State private var position: Float
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(deflection: Deflection, field: DeflectionField, focus: FocusState<DeflectionField?>.Binding, onWarning: @escaping (String) -> Void) {
        self.deflection = deflection
        self.field = field
        self.focus = focus
        self.onWarning = onWarning
        _position = State(initialValue: Float(Self.steps(deflection) ?? 1))
    }

    /// The slider follows the field while its text is a value in the slider's range.
    private static func steps(_ deflection: Deflection) -> Int? {
        deflection.text.toDoubleOrNull().map { ($0 / deflection.slider).roundToInt() }.flatMap { (1...100).contains($0) ? $0 : nil }
    }

    var body: some View {
        let colors = theme.colors
        let steps = Self.steps(deflection)
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate(deflection.title) + ": ")
                .font(theme.typography.body14)
            HStack(alignment: .center, spacing: 0) {
                Slider(
                    value: Binding(
                        get: { steps.map(Float.init) ?? position },
                        set: { value in
                            position = value
                            deflection.onValue(format(Double(Double(value).roundToInt()) * deflection.slider, deflection.decimals))
                        }
                    ),
                    in: 1...100,
                    onEditingChanged: { editing in
                        if !editing { deflection.onLeft(true) }
                    }
                )
                .tint(colors.accent)
                .frame(maxWidth: .infinity)
                OrcaTextField(deflection.text, onValueChange: deflection.onText)
                    #if os(iOS)
                    .orcaNumberKeyboard(.numbersAndPunctuation)
                    #endif
                    .submitLabel(.done)
                    .onSubmit { focus.wrappedValue = nil }
                    .focused(focus, equals: field)
                    .onChange(of: focus.wrappedValue == field) { wasFocused, isFocused in
                        if wasFocused && !isFocused {
                            let valid = deflection.text.toDoubleOrNull().map { deflection.range.contains($0) } == true
                            if !valid { onWarning(deflection.warning) }
                            deflection.onLeft(valid)
                        }
                    }
                    .frame(width: 80)
                    .padding(.leading, 8)
            }
        }
        .onChange(of: steps) {
            if let steps, Float(steps) != position { position = Float(steps) }
        }
    }
}

private struct CheckRow: View {
    let text: String
    let checked: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, checked: Bool, onChange: @escaping (Bool) -> Void) {
        self.text = text
        self.checked = checked
        self.onChange = onChange
    }

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(text)
                    .font(theme.typography.body14)
                    .padding(.leading, 8)
            }
        }
        .toggleStyle(RowToggleStyle())
    }
}

/// wxString::Format("%.3f") and "%.2f", with a point whatever the language.
private func format(_ value: Double, _ decimals: Int) -> String { formatFixed(value, decimals) }

// StepMeshDialog.cpp: SLIDER_SCALE and SLIDER_SCALE_10.
private let sliderLinear = 0.001
private let sliderAngle = 0.01
private let wikiGuide = "https://www.orcaslicer.com/wiki/import_export#step"
