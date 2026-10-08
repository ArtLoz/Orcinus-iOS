// Port of :feature:sidebar Calibration.kt of the Android version.
//
// iOS: the dialogs of the tests are sheets with their title and OK in the
// sheet's bar (core/ui's DialogSheet, copied below), shown while their value
// is set; a swipe down is the sheet's onDismiss. The guide stays under the
// fields. Their messages are iOS's alerts.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// MainFrame's Calibration menu, which the desktop app's top bar opens: the
/// tests in its order, and the calibration guide on the web. Every item wants
/// the 3D view shown (Plater::is_view3D_shown()) `view3D`, and a test, which
/// starts a project of its own, the plate idle as well (`enabled`).
///
/// iOS: the items of iOS's menu, which closes itself, so no `dismiss`; a menu
/// is no view, so it takes the environment's `openURL` (LocalUriHandler) and
/// the `catalog`.
struct CalibrationMenuItems: OrcaMenuComponent {
    let enabled: Bool
    let view3D: Bool
    let onTemperature: () -> Void
    let onRange: (RangeTest) -> Void
    let onPressureAdvance: () -> Void
    let onFlowRate: () -> Void
    let onPrinterTest: (PrinterTest) -> Void
    let openURL: OpenURLAction
    let catalog: OrcaCatalog

    init(
        enabled: Bool,
        view3D: Bool,
        onTemperature: @escaping () -> Void,
        onRange: @escaping (RangeTest) -> Void,
        onPressureAdvance: @escaping () -> Void,
        onFlowRate: @escaping () -> Void,
        onPrinterTest: @escaping (PrinterTest) -> Void,
        openURL: OpenURLAction,
        catalog: OrcaCatalog
    ) {
        self.enabled = enabled
        self.view3D = view3D
        self.onTemperature = onTemperature
        self.onRange = onRange
        self.onPressureAdvance = onPressureAdvance
        self.onFlowRate = onFlowRate
        self.onPrinterTest = onPrinterTest
        self.openURL = openURL
        self.catalog = catalog
    }

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        item("Temperature", onTemperature)
        item("Max flowrate") { onRange(.maxFlowrate) }
        item("Pressure advance", onPressureAdvance)
        item("Flow ratio", onFlowRate)
        item("Retraction") { onRange(.retraction) }
        item("Cornering") { onPrinterTest(.cornering) }
        OrcaSubmenu(catalog.translate("Input Shaping"), enabled: enabled && view3D) {
            item("Input Shaping Frequency") { onPrinterTest(.inputShapingFrequency) }
            item("Input Shaping Damping/zeta factor") { onPrinterTest(.inputShapingDamping) }
        }
        item("VFA") { onRange(.vfa) }
        OrcaMenuItem(catalog.translate("Calibration Guide"), onClick: { [openURL] in openInBrowser(openURL, calibrationGuide) }, enabled: view3D)
    }

    private func item(_ text: String, _ onClick: @escaping () -> Void) -> OrcaMenuItem {
        OrcaMenuItem(catalog.translate(text), onClick: onClick, enabled: enabled && view3D)
    }
}

/// The filament types of Temp_Calibration_Dlg with the temperatures each starts and ends at (on_filament_type_changed).
private let filamentTypes: [(name: String, start: Int, end: Int)] = [
    ("PLA", 230, 190),
    ("ABS/ASA", 270, 230),
    ("PETG", 250, 230),
    ("PCTG", 280, 240),
    ("TPU", 240, 210),
    ("PA-CF", 320, 280),
    ("PET-CF", 320, 280),
    ("Custom", 230, 190),
]

/// Temp_Calibration_Dlg, as a sheet: the filament type, whose choice fills in
/// the temperatures to start and end at, and the step of 5 °C the tower has. A
/// temperature leaving its field is kept between 155 and 500 °C, with the
/// dialog's message, and rounded down to 5 °C; OK wants the start at most
/// 500 °C, the end at least 155 °C, and the start 5 °C above the end.
///
/// iOS: shown while `isPresented`.
struct TemperatureCalibrationSheet: ViewModifier {
    let isPresented: Bool
    let onDismiss: () -> Void
    let onStart: (CalibrationParams) -> Void

    init(isPresented: Bool, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) {
        self.isPresented = isPresented
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: isPresented ? true : nil, onDismissRequest: onDismiss) { _ in
            TemperatureCalibrationContent(onStart: onStart)
        })
    }
}

extension View {
    /// TemperatureCalibrationSheet while `isPresented`.
    func temperatureCalibrationSheet(isPresented: Bool, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) -> some View {
        modifier(TemperatureCalibrationSheet(isPresented: isPresented, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct TemperatureCalibrationContent: View {
    let onStart: (CalibrationParams) -> Void
    @State private var type: Int
    @State private var start: String
    @State private var end: String
    @State private var message: String?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.openURL) private var openURL

    init(onStart: @escaping (CalibrationParams) -> Void) {
        self.onStart = onStart
        let kept = CalibrationDialogs.temperature
        _type = State(initialValue: kept.type)
        _start = State(initialValue: kept.start)
        _end = State(initialValue: kept.end)
    }

    /// validate_text() of a field that loses focus.
    private func validated(_ text: String) -> String {
        guard var value = Compose.longOrNull(text), value >= 0 else { return text }
        if value > 500 || value < 155 {
            let degrees = catalog.translate("℃")
            message = "Supported range: 170\(degrees) - 500\(degrees)"
            value = value > 500 ? 500 : 155
        }
        return String((value / 5) * 5)
    }

    private func ok() {
        // The press takes the focus from the field first, whose
        // validate_text() rounds and limits it; its warning stops the press.
        start = validated(start)
        end = validated(end)
        if message != nil { return }
        let first = Compose.longOrNull(start).flatMap { $0 >= 0 ? $0 : nil }
        let last = Compose.longOrNull(end).flatMap { $0 >= 0 ? $0 : nil }
        if let first, let last, !(first > 500 || last < 155 || last > first - 5) {
            onStart(CalibrationParams(mode: .tempTower, start: Double(first), end: Double(last)))
        } else {
            message = catalog.translate("Please input valid values:\nStart temp: <= 500\nEnd temp: >= 155\nStart temp >= End temp + 5")
        }
    }

    var body: some View {
        let colors = theme.colors
        let degrees = catalog.translate("℃")
        Compose.DialogSheet(
            catalog.translate("Temperature calibration"),
            dismiss: nil,
            confirm: Compose.DialogButton(catalog.translate("OK"), action: ok)
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text(catalog.translate("Filament type"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                OrcaChoiceChips(
                    filamentTypes.map { catalog.translate($0.name) },
                    selected: type,
                    onSelect: { index in
                        type = index
                        start = String(filamentTypes[index].start)
                        end = String(filamentTypes[index].end)
                    }
                )
                Text(catalog.translate("Settings"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                TemperatureField(catalog.translate("Start temp: "), start, degrees, onChange: { start = $0 }, onLeave: { start = validated(start) })
                TemperatureField(catalog.translate("End temp: "), end, degrees, onChange: { end = $0 }, onLeave: { end = validated(end) })
                TemperatureField(catalog.translate("Temp step: "), "5", degrees, enabled: false)
                OrcaButton(catalog.translate("Wiki Guide"), onClick: { openInBrowser(openURL, temperatureGuide) }, style: .regular)
                    .padding(.bottom, 12)
            }
        }
        .modifier(Compose.AlertPresentation(
            title: "",
            value: message,
            actions: { _ in Button(catalog.translate("OK")) { message = nil } },
            message: { Text($0) }
        ))
        .onDisappear { CalibrationDialogs.temperature = TemperatureFigures(type: type, start: start, end: end) }
    }
}

/// A test whose dialog asks for a start, an end and a step
/// (MaxVolumetricSpeed_Test_Dlg, VFA_Test_Dlg and Retraction_Test_Dlg): its
/// texts, the figures the dialog starts with, and what its OK accepts.
enum RangeTest: Hashable, Sendable, CaseIterable {
    case maxFlowrate
    case vfa
    case retraction

    var mode: CalibrationMode {
        switch self {
        case .maxFlowrate: .volSpeedTower
        case .vfa: .vfaTower
        case .retraction: .retractionTower
        }
    }

    var title: String {
        switch self {
        case .maxFlowrate: "Max volumetric speed test"
        case .vfa: "VFA test"
        case .retraction: "Retraction"
        }
    }

    var startLabel: String {
        switch self {
        case .maxFlowrate: "Start volumetric speed: "
        case .vfa: "Start speed: "
        case .retraction: "Start retraction length: "
        }
    }

    var endLabel: String {
        switch self {
        case .maxFlowrate: "End volumetric speed: "
        case .vfa: "End speed: "
        case .retraction: "End retraction length: "
        }
    }

    var unit: String {
        switch self {
        case .maxFlowrate: "mm³/s"
        case .vfa: "mm/s"
        case .retraction: "mm"
        }
    }

    var start: String {
        switch self {
        case .maxFlowrate: "5"
        case .vfa: "40"
        case .retraction: "0"
        }
    }

    var end: String {
        switch self {
        case .maxFlowrate: "20"
        case .vfa: "200"
        case .retraction: "2"
        }
    }

    var step: String {
        switch self {
        case .maxFlowrate: "0.5"
        case .vfa: "10"
        case .retraction: "0.1"
        }
    }

    var guide: String {
        switch self {
        case .maxFlowrate: "https://www.orcaslicer.com/wiki/volumetric_speed_calib"
        case .vfa: "https://www.orcaslicer.com/wiki/vfa_calib"
        case .retraction: "https://www.orcaslicer.com/wiki/retraction_calib"
        }
    }

    var invalidMessage: String {
        switch self {
        case .maxFlowrate: "Please input valid values:\nstart > 0\nstep >= 0\nend > start + step"
        case .vfa: "Please input valid values:\nstart > 10\nstep >= 0\nend > start + step"
        case .retraction: "Please input valid values:\nstart > 0\nstep >= 0\nend > start + step"
        }
    }

    var accepts: (_ start: Double, _ end: Double, _ step: Double) -> Bool {
        switch self {
        case .maxFlowrate: { start, end, step in start > 0 && step > 0 && end >= start + step }
        case .vfa: { start, end, step in start > 10 && step > 0 && end >= start + step }
        case .retraction: { start, end, step in start >= 0 && step > 0 && end >= start + step }
        }
    }
}

/// The dialog of a [RangeTest], as a sheet: its start, end and step, and OK once they are valid.
///
/// iOS: shown while `test` is set.
struct RangeCalibrationSheet: ViewModifier {
    let test: RangeTest?
    let onDismiss: () -> Void
    let onStart: (CalibrationParams) -> Void

    init(test: RangeTest?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) {
        self.test = test
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: test, onDismissRequest: onDismiss) { test in
            RangeCalibrationContent(test: test, onStart: onStart)
        })
    }
}

extension View {
    /// RangeCalibrationSheet while `test` is set.
    func rangeCalibrationSheet(test: RangeTest?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) -> some View {
        modifier(RangeCalibrationSheet(test: test, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct RangeCalibrationContent: View {
    let test: RangeTest
    let onStart: (CalibrationParams) -> Void
    @State private var start: String
    @State private var end: String
    @State private var step: String
    @State private var invalid = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.openURL) private var openURL

    init(test: RangeTest, onStart: @escaping (CalibrationParams) -> Void) {
        self.test = test
        self.onStart = onStart
        let kept = CalibrationDialogs.ranges[test]
        _start = State(initialValue: kept?.start ?? test.start)
        _end = State(initialValue: kept?.end ?? test.end)
        _step = State(initialValue: kept?.step ?? test.step)
    }

    private func ok() {
        let first = Compose.doubleOrNull(start)
        let last = Compose.doubleOrNull(end)
        let by = Compose.doubleOrNull(step)
        if let first, let last, let by, test.accepts(first, last, by) {
            onStart(CalibrationParams(mode: test.mode, start: first, end: last, step: by))
        } else {
            invalid = true
        }
    }

    var body: some View {
        let colors = theme.colors
        let unit = catalog.translate(test.unit)
        Compose.DialogSheet(
            catalog.translate(test.title),
            dismiss: nil,
            confirm: Compose.DialogButton(catalog.translate("OK"), action: ok)
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text(catalog.translate("Settings"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                NumberField(catalog.translate(test.startLabel), start, unit) { start = $0 }
                NumberField(catalog.translate(test.endLabel), end, unit) { end = $0 }
                NumberField(catalog.translate("Step") + ": ", step, unit) { step = $0 }
                OrcaButton(catalog.translate("Wiki Guide"), onClick: { openInBrowser(openURL, test.guide) }, style: .regular)
                    .padding(.bottom, 12)
            }
        }
        .modifier(Compose.AlertPresentation(
            title: "",
            value: invalid ? true : nil,
            actions: { _ in Button(catalog.translate("OK")) { invalid = false } },
            message: { _ in Text(catalog.translate(test.invalidMessage)) }
        ))
        .onDisappear { CalibrationDialogs.ranges[test] = RangeFigures(start: start, end: end, step: step) }
    }
}

/// A figure of a test's dialog with its label beside it; a decimal comma counts as the point the dialog reads.
private struct NumberField: View {
    let label: String
    let value: String
    let unit: String?
    let onChange: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ label: String, _ value: String, _ unit: String?, onChange: @escaping (String) -> Void) {
        self.label = label
        self.value = value
        self.unit = unit
        self.onChange = onChange
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaTextField(
                value,
                onValueChange: { text in
                    onChange(Compose.filtered(text.replacingOccurrences(of: ",", with: ".")) { Compose.isKotlinDigit($0) || $0 == "." || $0 == "-" }.take(8))
                },
                unit: unit
            )
            .keyboardType(.decimalPad)
            .frame(width: 140)
        }
    }
}

/// The tests whose dialogs read the printer (CalibrationPrinter) as they open.
enum PrinterTest: Hashable, Sendable, CaseIterable { case inputShapingFrequency, inputShapingDamping, cornering }

/// The printer's firmware in the dialogs of Input Shaping and Cornering (GCodeFlavor).
private let flavorMarlinLegacy = "marlin"
private let flavorMarlin = "marlin2"
private let flavorKlipper = "klipper"
private let flavorReprap = "reprapfirmware"

/// The test models of the Input Shaping dialogs, and Cornering's third.
private let shapingModels = ["Ringing Tower", "Fast Tower"]
private let corneringModels = shapingModels + ["SCV-V2"]

/// The note of the Input Shaping dialogs on the firmware; `fallback` for a firmware with none.
private func firmwareNote(_ printer: CalibrationPrinter, _ fallback: String, _ catalog: OrcaCatalog) -> String {
    let note = switch printer.gcodeFlavor {
    case flavorMarlin, flavorMarlinLegacy: "Marlin version => 2.1.2\nFixed-Time motion not yet implemented."
    case flavorKlipper: "Klipper version => 0.9.0"
    case flavorReprap: "RepRap firmware version => 3.4.0\nCheck your firmware documentation for supported shaper types."
    default: fallback
    }
    return catalog.translate(note)
}

/// Input_Shaping_Freq_Test_Dlg, as a sheet: the test model, the input shaper
/// type among those the firmware knows, the frequencies to go from and to on
/// each axis (one range for RepRap firmware) and the damping. OK wants
/// frequencies from 0 up to 500 Hz and a damping from 0 below 1.
///
/// iOS: shown while `printer` is set.
struct InputShapingFrequencySheet: ViewModifier {
    let printer: CalibrationPrinter?
    let onDismiss: () -> Void
    let onStart: (CalibrationParams) -> Void

    init(printer: CalibrationPrinter?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) {
        self.printer = printer
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: printer, onDismissRequest: onDismiss) { printer in
            InputShapingFrequencyContent(printer: printer, onStart: onStart)
        })
    }
}

extension View {
    /// InputShapingFrequencySheet while `printer` is set.
    func inputShapingFrequencySheet(printer: CalibrationPrinter?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) -> some View {
        modifier(InputShapingFrequencySheet(printer: printer, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct InputShapingFrequencyContent: View {
    let printer: CalibrationPrinter
    let onStart: (CalibrationParams) -> Void
    @State private var model = 0
    @State private var type = 0
    @State private var startX = "15"
    @State private var endX = "110"
    @State private var startY = "15"
    @State private var endY = "110"
    @State private var damping = "0.150"
    @State private var message: String?
    @Environment(\.orcaCatalog) private var catalog

    private func ok() {
        let reprap = printer.gcodeFlavor == flavorReprap
        let x = (Compose.doubleOrNull(startX), Compose.doubleOrNull(endX))
        // RepRap firmware takes the range of X for both axes.
        let y = reprap ? x : (Compose.doubleOrNull(startY), Compose.doubleOrNull(endY))
        let damp = Compose.doubleOrNull(damping)
        let (fromX, toX) = x
        let (fromY, toY) = y
        guard let fromX, let toX, let fromY, let toY, let damp,
              !(fromX < 0 || toX > 500 || (!reprap && (fromY < 0 || toY > 500)) || fromX >= toX || (!reprap && fromY >= toY))
        else {
            message = catalog.translate("Please input valid values:\n(0 < FreqStart < FreqEnd < 500)")
            return
        }
        if damp < 0 || damp >= 1 {
            message = catalog.translate("Please input a valid damping factor (0 < Damping/zeta factor <= 1)")
            return
        }
        onStart(
            CalibrationParams(
                mode: .inputShapingFreq,
                start: damp,
                freqStartX: fromX,
                freqEndX: toX,
                freqStartY: fromY,
                freqEndY: toY,
                testModel: model,
                shaperType: printer.shaperTypes.getOrNull(type) ?? printer.shaperTypes.first ?? ""
            )
        )
    }

    var body: some View {
        let reprap = printer.gcodeFlavor == flavorReprap
        let hz = catalog.translate("Hz")
        let startEnd = catalog.translate("Start / End")
        TestSheet(title: catalog.translate("Input shaping Frequency test"), guide: inputShapingGuide, onOk: ok) {
            Choices(catalog.translate("Test model"), shapingModels.map { catalog.translate($0) }, model) { model = $0 }
            Choices(catalog.translate("Input shaper type"), printer.shaperTypes, type) { type = $0 }
            Note(firmwareNote(printer, "Please ensure the selected type is compatible with your firmware version.", catalog))
            SectionLabel(catalog.translate("Frequency settings"))
            if reprap {
                RangeFields(catalog.translate("Frequency (Start / End): "), startX, endX, hz, { startX = $0 }, { endX = $0 })
                // The fields' tooltip.
                Note(catalog.translate("RepRap firmware uses the same frequency range for both axes."))
            } else {
                RangeFields("X \(startEnd): ", startX, endX, hz, { startX = $0 }, { endX = $0 })
                RangeFields("Y \(startEnd): ", startY, endY, hz, { startY = $0 }, { endY = $0 })
            }
            NumberField(catalog.translate("Damp: "), damping, nil) { damping = $0 }
            Note(catalog.translate("Recommended: Set Damp to 0.\nThis will use the printer's default or saved value."))
        }
        .modifier(CalibrationMessage(text: message) { message = nil })
    }
}

/// Input_Shaping_Damp_Test_Dlg, as a sheet: the test model, the input shaper
/// type, the frequency of each axis found before (one for RepRap firmware) and
/// the damping to go from and to. OK wants frequencies from 0 up to 500 Hz and
/// a damping range within 0 and 1.
///
/// iOS: shown while `printer` is set.
struct InputShapingDampingSheet: ViewModifier {
    let printer: CalibrationPrinter?
    let onDismiss: () -> Void
    let onStart: (CalibrationParams) -> Void

    init(printer: CalibrationPrinter?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) {
        self.printer = printer
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: printer, onDismissRequest: onDismiss) { printer in
            InputShapingDampingContent(printer: printer, onStart: onStart)
        })
    }
}

extension View {
    /// InputShapingDampingSheet while `printer` is set.
    func inputShapingDampingSheet(printer: CalibrationPrinter?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) -> some View {
        modifier(InputShapingDampingSheet(printer: printer, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct InputShapingDampingContent: View {
    let printer: CalibrationPrinter
    let onStart: (CalibrationParams) -> Void
    @State private var model = 0
    @State private var type = 0
    @State private var frequencyX = "30"
    @State private var frequencyY = "30"
    @State private var dampingStart = "0.000"
    @State private var dampingEnd = "0.400"
    @State private var message: String?
    @Environment(\.orcaCatalog) private var catalog

    private func ok() {
        let reprap = printer.gcodeFlavor == flavorReprap
        let x = Compose.doubleOrNull(frequencyX)
        // RepRap firmware takes the frequency of X for both axes.
        let y = reprap ? x : Compose.doubleOrNull(frequencyY)
        let from = Compose.doubleOrNull(dampingStart)
        let to = Compose.doubleOrNull(dampingEnd)
        guard let x, let y, let from, let to, !(x < 0 || x > 500 || (!reprap && (y < 0 || y > 500))) else {
            message = catalog.translate("Please input valid values:\n(0 < Freq < 500)")
            return
        }
        if from < 0 || to > 1 || from >= to {
            message = catalog.translate("Please input a valid damping factor (0 <= DampingStart < DampingEnd <= 1)")
            return
        }
        onStart(
            CalibrationParams(
                mode: .inputShapingDamp,
                start: from,
                end: to,
                freqStartX: x,
                freqStartY: y,
                testModel: model,
                shaperType: printer.shaperTypes.getOrNull(type) ?? printer.shaperTypes.first ?? ""
            )
        )
    }

    var body: some View {
        let reprap = printer.gcodeFlavor == flavorReprap
        let hz = catalog.translate("Hz")
        TestSheet(title: catalog.translate("Input shaping Damp test"), guide: inputShapingGuide, onOk: ok) {
            Choices(catalog.translate("Test model"), shapingModels.map { catalog.translate($0) }, model) { model = $0 }
            Choices(catalog.translate("Input shaper type"), printer.shaperTypes, type) { type = $0 }
            Note(firmwareNote(printer, "Check firmware compatibility.", catalog))
            SectionLabel(catalog.translate("Frequency settings"))
            if reprap {
                NumberField(catalog.translate("Frequency: "), frequencyX, hz) { frequencyX = $0 }
                // The field's tooltip.
                Note(catalog.translate("RepRap firmware uses the same frequency for both axes."))
            } else {
                RangeFields(catalog.translate("Frequency") + " X / Y: ", frequencyX, frequencyY, hz, { frequencyX = $0 }, { frequencyY = $0 })
            }
            RangeFields(catalog.translate("Damp") + " " + catalog.translate("Start / End") + ": ", dampingStart, dampingEnd, nil, { dampingStart = $0 }, { dampingEnd = $0 })
            Note(catalog.translate("Note: Use previously calculated frequencies."))
        }
        .modifier(CalibrationMessage(text: message) { message = nil })
    }
}

/// Cornering_Test_Dlg, as a sheet: the test model and the jerk to go from and
/// to, or the junction deviation for Marlin 2 with one, with the notes on the
/// firmware. OK wants a range from 0 up to 100 mm/s (0.3 mm), and warns of
/// layer shifts above 20 mm/s (0.25 mm) before the test starts.
///
/// iOS: shown while `printer` is set.
struct CorneringSheet: ViewModifier {
    let printer: CalibrationPrinter?
    let onDismiss: () -> Void
    let onStart: (CalibrationParams) -> Void

    init(printer: CalibrationPrinter?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) {
        self.printer = printer
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: printer, onDismissRequest: onDismiss) { printer in
            CorneringContent(printer: printer, onStart: onStart)
        })
    }
}

extension View {
    /// CorneringSheet while `printer` is set.
    func corneringSheet(printer: CalibrationPrinter?, onDismiss: @escaping () -> Void, onStart: @escaping (CalibrationParams) -> Void) -> some View {
        modifier(CorneringSheet(printer: printer, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct CorneringContent: View {
    let printer: CalibrationPrinter
    let onStart: (CalibrationParams) -> Void
    @State private var model = 0
    @State private var start: String
    @State private var end: String
    @State private var message: String?
    @State private var warned: CalibrationParams?
    @Environment(\.orcaCatalog) private var catalog

    init(printer: CalibrationPrinter, onStart: @escaping (CalibrationParams) -> Void) {
        self.printer = printer
        self.onStart = onStart
        let junctionDeviation = printer.junctionDeviation
        _start = State(initialValue: junctionDeviation ? "0.000" : "1.000")
        _end = State(initialValue: junctionDeviation ? "0.250" : "15.000")
    }

    private var maxEnd: Double { printer.junctionDeviation ? 0.3 : 100.0 }
    private var warningThreshold: Double { printer.junctionDeviation ? 0.25 : 20.0 }

    private func ok() {
        let from = Compose.doubleOrNull(start)
        let to = Compose.doubleOrNull(end)
        if let from, let to, !(from < 0 || to > maxEnd || from >= to) {
            let params = CalibrationParams(mode: .cornering, start: from, end: to, testModel: model)
            if to > warningThreshold { warned = params } else { onStart(params) }
        } else {
            message = catalog.format(OrcaText(msgid: "Please input valid values:\n(0 <= Cornering <= %s)", args: [formatFixed(maxEnd, 3)]))
        }
    }

    var body: some View {
        let junctionDeviation = printer.junctionDeviation
        let warning = catalog.format(OrcaText(msgid: "NOTE: High values may cause Layer shift (>%s)", args: [formatFixed(warningThreshold, 3)]))
        let unit = junctionDeviation ? "mm" : "mm/s"
        TestSheet(title: catalog.translate("Cornering test"), guide: corneringGuide, onOk: ok) {
            Choices(catalog.translate("Test model"), corneringModels.map { catalog.translate($0) }, model) { model = $0 }
            SectionLabel(catalog.translate("Cornering settings"))
            NumberField(catalog.translate("Start: "), start, unit) { start = $0 }
            NumberField(catalog.translate("End: "), end, unit) { end = $0 }
            Note(catalog.translate("Note: Lower values = sharper corners but slower speeds."))
            switch printer.gcodeFlavor {
            case flavorMarlin:
                Note(
                    catalog.translate(
                        junctionDeviation
                            ? "Marlin 2 Junction Deviation detected:\nTo test Classic Jerk, set 'Maximum Junction Deviation' in Motion ability to 0."
                            : "Marlin 2 Classic Jerk detected:\nTo test Junction Deviation, set 'Maximum Junction Deviation' in Motion ability to a value > 0."
                    )
                )
            case flavorReprap:
                Note(catalog.translate("RepRap detected: Jerk in mm/s.\nOrcaSlicer will convert the values to mm/min when necessary."))
            default:
                EmptyView()
            }
        }
        .modifier(CalibrationMessage(text: message) { message = nil })
        // The warning informs; the test starts once it is closed.
        .modifier(CalibrationMessage(text: warned == nil ? nil : warning) {
            let params = warned
            warned = nil
            if let params { onStart(params) }
        })
    }
}

/// A sheet of a test's dialog: its title, its content, and the guide and OK at the bottom.
///
/// iOS: the title and OK stand in the sheet's bar, the guide under the
/// content; the sheet's swipe, Kotlin's `onDismiss`, is its modifier's.
private struct TestSheet<Content: View>: View {
    let title: String
    let guide: String
    let onOk: () -> Void
    let content: Content
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.openURL) private var openURL

    init(title: String, guide: String, onOk: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.guide = guide
        self.onOk = onOk
        self.content = content()
    }

    var body: some View {
        Compose.DialogSheet(title, dismiss: nil, confirm: Compose.DialogButton(catalog.translate("OK"), action: onOk)) {
            VStack(alignment: .leading, spacing: 4) {
                content
                OrcaButton(catalog.translate("Wiki Guide"), onClick: { openInBrowser(openURL, guide) }, style: .regular)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
        }
    }
}

/// A titled group of a dialog's radio buttons, as rows of the sheet.
private struct Choices: View {
    let title: String
    let items: [String]
    let selected: Int
    let onSelect: (Int) -> Void

    init(_ title: String, _ items: [String], _ selected: Int, onSelect: @escaping (Int) -> Void) {
        self.title = title
        self.items = items
        self.selected = selected
        self.onSelect = onSelect
    }

    var body: some View {
        SectionLabel(title)
        ForEach(items.indices, id: \.self) { index in
            ChoiceRow(items[index], selected: selected == index, onSelect: { onSelect(index) })
        }
    }
}

private struct SectionLabel: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.textLabel)
            .font(theme.typography.body14)
            .padding(.top, 8)
    }
}

/// The grey note of a dialog under its fields.
private struct Note: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.textSide)
            .font(theme.typography.body13)
            .padding(.vertical, 4)
    }
}

/// A figure's start and end of a dialog, the label above the two fields.
private struct RangeFields: View {
    let label: String
    let first: String
    let second: String
    let unit: String?
    let onFirst: (String) -> Void
    let onSecond: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ label: String, _ first: String, _ second: String, _ unit: String?, _ onFirst: @escaping (String) -> Void, _ onSecond: @escaping (String) -> Void) {
        self.label = label
        self.first = first
        self.second = second
        self.unit = unit
        self.onFirst = onFirst
        self.onSecond = onSecond
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
            HStack(spacing: 8) {
                field(first, onFirst)
                field(second, onSecond)
            }
        }
        .padding(.vertical, 4)
    }

    private func field(_ value: String, _ onChange: @escaping (String) -> Void) -> some View {
        OrcaTextField(
            value,
            onValueChange: { text in
                onChange(Compose.filtered(text.replacingOccurrences(of: ",", with: ".")) { Compose.isKotlinDigit($0) || $0 == "." || $0 == "-" }.take(8))
            },
            unit: unit
        )
        .keyboardType(.decimalPad)
        .frame(maxWidth: .infinity)
    }
}

/// MessageDialog(wxICON_WARNING | wxOK) of a test's dialog.
///
/// iOS: an alert, shown while `text` is set; its OK is the dialog's
/// onDismiss, as an alert is closed by its button alone.
private struct CalibrationMessage: ViewModifier {
    let text: String?
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.modifier(Compose.AlertPresentation(
            title: "",
            value: text,
            actions: { _ in Button(catalog.translate("OK"), action: onDismiss) },
            message: { Text($0) }
        ))
    }
}

private let inputShapingGuide = "https://www.orcaslicer.com/wiki/input_shaping_calib"
private let corneringGuide = "https://www.orcaslicer.com/wiki/cornering_calib"

/// FlowRateCalibrationDialog's choices, which the dialog keeps from one showing to the next.
struct FlowRateChoice: Hashable, Sendable {
    var type: Int
    var pattern: Int

    init(type: Int = flowYolo, pattern: Int = 0) {
        self.type = type
        self.pattern = pattern
    }
}

/// The test types of FlowRateCalibrationDialog, in its order.
private let flowTypes = ["Pass 1 (Coarse)", "Pass 2 (Fine)", "YOLO (Recommended)", "YOLO (Perfectionist)"]
private let flowYolo = 2

/// Its top surface patterns: the icon, the label and the InfillPattern.
private let flowPatterns: [(icon: String, label: String, pattern: String)] = [
    ("param_archimedeanchords", "Archimedean Chords", "archimedeanchords"),
    ("param_monotonic", "Monotonic", "monotonic"),
]

/// FlowRateCalibrationDialog, as a sheet: the test type (the coarse or fine
/// pass, or a YOLO test) and the top surface pattern, each a list of choices
/// as the dialog's radio group and combo box offer them; OK starts the test.
///
/// iOS: shown while `isPresented`.
struct FlowRateSheet: ViewModifier {
    let isPresented: Bool
    let choice: FlowRateChoice
    let onChoice: (FlowRateChoice) -> Void
    let onDismiss: () -> Void
    let onStart: (FlowRateCalibration) -> Void

    init(
        isPresented: Bool,
        choice: FlowRateChoice,
        onChoice: @escaping (FlowRateChoice) -> Void,
        onDismiss: @escaping () -> Void,
        onStart: @escaping (FlowRateCalibration) -> Void
    ) {
        self.isPresented = isPresented
        self.choice = choice
        self.onChoice = onChoice
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: isPresented ? true : nil, onDismissRequest: onDismiss) { _ in
            FlowRateContent(choice: choice, onChoice: onChoice, onStart: onStart)
        })
    }
}

extension View {
    /// FlowRateSheet while `isPresented`.
    func flowRateSheet(
        isPresented: Bool,
        choice: FlowRateChoice,
        onChoice: @escaping (FlowRateChoice) -> Void,
        onDismiss: @escaping () -> Void,
        onStart: @escaping (FlowRateCalibration) -> Void
    ) -> some View {
        modifier(FlowRateSheet(isPresented: isPresented, choice: choice, onChoice: onChoice, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct FlowRateContent: View {
    let choice: FlowRateChoice
    let onChoice: (FlowRateChoice) -> Void
    let onStart: (FlowRateCalibration) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.openURL) private var openURL

    var body: some View {
        let colors = theme.colors
        let choice = choice
        Compose.DialogSheet(
            catalog.translate("Flow Ratio Calibration"),
            dismiss: nil,
            confirm: Compose.DialogButton(catalog.translate("OK")) {
                // on_start(): the YOLO tests are linear, and every other type is the second pass.
                onStart(FlowRateCalibration(linear: choice.type >= 2, pass: choice.type % 2 + 1, topSurfacePattern: flowPatterns[choice.pattern].pattern))
            }
        ) {
            VStack(alignment: .leading, spacing: 4) {
                Text(catalog.translate("Calibration Test Type"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                    .padding(.top, 8)
                ForEach(flowTypes.indices, id: \.self) { index in
                    ChoiceRow(catalog.translate(flowTypes[index]), selected: choice.type == index, onSelect: {
                        var next = choice
                        next.type = index
                        onChoice(next)
                    })
                }
                Text(catalog.translate("Top Surface Pattern"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                    .padding(.top, 8)
                ForEach(flowPatterns.indices, id: \.self) { index in
                    ChoiceRow(
                        catalog.translate(flowPatterns[index].label),
                        selected: choice.pattern == index,
                        onSelect: {
                            var next = choice
                            next.pattern = index
                            onChoice(next)
                        },
                        icon: OrcaIcon.image(flowPatterns[index].icon)
                    )
                }
                OrcaButton(catalog.translate("Wiki Guide"), onClick: { openInBrowser(openURL, flowRateGuide) }, style: .regular)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
        }
    }
}

/// A choice of a sheet's list, with its icon when it has one: the whole row is the touch target.
private struct ChoiceRow: View {
    let text: String
    let selected: Bool
    let onSelect: () -> Void
    let icon: Image?
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, selected: Bool, onSelect: @escaping () -> Void, icon: Image? = nil) {
        self.text = text
        self.selected = selected
        self.onSelect = onSelect
        self.icon = icon
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .center, spacing: 8) {
                OrcaRadioButton(selected: selected, onClick: nil)
                if let icon {
                    icon
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                }
                Text(text)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private let flowRateGuide = "https://www.orcaslicer.com/wiki/flow_ratio_calib"

/// PA_Calibration_Dlg's choices, which the dialog keeps from one showing to the next.
struct PressureAdvanceChoice: Hashable, Sendable {
    var bowden: Bool
    var method: Int

    init(bowden: Bool = false, method: Int = paTower) {
        self.bowden = bowden
        self.method = method
    }
}

/// Temp_Calibration_Dlg's filament type and temperatures.
struct TemperatureFigures: Hashable, Sendable {
    var type: Int
    var start: String
    var end: String

    init(type: Int = 0, start: String = "230", end: String = "190") {
        self.type = type
        self.start = start
        self.end = end
    }
}

/// The start, end and step of a [RangeTest]'s dialog.
struct RangeFigures: Hashable, Sendable {
    var start: String
    var end: String
    var step: String

    init(start: String, end: String, step: String) {
        self.start = start
        self.end = end
        self.step = step
    }
}

/// MainFrame makes the dialogs of the temperature, volumetric speed, PA, flow
/// ratio, retraction and VFA tests once (m_temp_calib_dlg and the others), so
/// what they show stays from one opening to the next while the app runs; the
/// Input Shaping and Cornering dialogs are made again each time.
///
/// iOS: `pressureAdvance` and `flowRate` are Kotlin's mutableStateOf, which the
/// sidebar shows its sheets with: SwiftUI observes them.
@MainActor
enum CalibrationDialogs {
    static var temperature = TemperatureFigures()
    static var ranges = LinkedHashMap<RangeTest, RangeFigures>()
    static var pressureAdvance: PressureAdvanceChoice {
        get { observed.pressureAdvance }
        set { observed.pressureAdvance = newValue }
    }
    static var accelerations = ""
    static var speeds = ""
    static var flowRate: FlowRateChoice {
        get { observed.flowRate }
        set { observed.flowRate = newValue }
    }

    /// The choices SwiftUI observes.
    private static let observed = ObservedChoices()
}

/// The mutableStateOf of CalibrationDialogs' choices.
@MainActor
@Observable
private final class ObservedChoices {
    var pressureAdvance = PressureAdvanceChoice()
    var flowRate = FlowRateChoice()
}

/// The methods of PA_Calibration_Dlg, in its order.
private let paMethods = ["PA Tower", "PA Line", "PA Pattern"]
private let paTower = 0
private let paLine = 1
private let paPattern = 2

/// PA_Calibration_Dlg, as a sheet: the extruder type and the method, whose
/// choice sets the figures again (reset_params), the PA to start and end at
/// and its step, whether the lines print their numbers, and for the pattern
/// its accelerations and speeds. OK wants a start of 0 or more, a step of at
/// least 0.001 and an end past the start by a step, and accelerations above
/// the speeds.
///
/// iOS: shown while `isPresented`.
struct PressureAdvanceSheet: ViewModifier {
    let isPresented: Bool
    let choice: PressureAdvanceChoice
    let onChoice: (PressureAdvanceChoice) -> Void
    let onDismiss: () -> Void
    let onStart: (CalibrationParams) -> Void

    init(
        isPresented: Bool,
        choice: PressureAdvanceChoice,
        onChoice: @escaping (PressureAdvanceChoice) -> Void,
        onDismiss: @escaping () -> Void,
        onStart: @escaping (CalibrationParams) -> Void
    ) {
        self.isPresented = isPresented
        self.choice = choice
        self.onChoice = onChoice
        self.onDismiss = onDismiss
        self.onStart = onStart
    }

    func body(content: Content) -> some View {
        content.modifier(Compose.SheetPresentation(value: isPresented ? true : nil, onDismissRequest: onDismiss) { _ in
            PressureAdvanceContent(choice: choice, onChoice: onChoice, onStart: onStart)
        })
    }
}

extension View {
    /// PressureAdvanceSheet while `isPresented`.
    func pressureAdvanceSheet(
        isPresented: Bool,
        choice: PressureAdvanceChoice,
        onChoice: @escaping (PressureAdvanceChoice) -> Void,
        onDismiss: @escaping () -> Void,
        onStart: @escaping (CalibrationParams) -> Void
    ) -> some View {
        modifier(PressureAdvanceSheet(isPresented: isPresented, choice: choice, onChoice: onChoice, onDismiss: onDismiss, onStart: onStart))
    }
}

private struct PressureAdvanceContent: View {
    let choice: PressureAdvanceChoice
    let onChoice: (PressureAdvanceChoice) -> Void
    let onStart: (CalibrationParams) -> Void
    @State private var start = "0"
    @State private var end: String
    @State private var step: String
    @State private var printNumbers: Bool
    // on_show() sets the figures again; the lists stay as they were left.
    @State private var accelerations: String
    @State private var speeds: String
    @State private var message: String?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.openURL) private var openURL

    init(choice: PressureAdvanceChoice, onChoice: @escaping (PressureAdvanceChoice) -> Void, onStart: @escaping (CalibrationParams) -> Void) {
        self.choice = choice
        self.onChoice = onChoice
        self.onStart = onStart
        _end = State(initialValue: Self.endOf(choice))
        _step = State(initialValue: Self.stepOf(choice))
        _printNumbers = State(initialValue: choice.method != paTower)
        _accelerations = State(initialValue: CalibrationDialogs.accelerations)
        _speeds = State(initialValue: CalibrationDialogs.speeds)
    }

    // reset_params(): the figures of the method and extruder type.
    private static func endOf(_ choice: PressureAdvanceChoice) -> String {
        if choice.bowden { return "1" }
        if choice.method == paPattern { return "0.08" }
        return "0.1"
    }

    private static func stepOf(_ choice: PressureAdvanceChoice) -> String {
        if choice.bowden && choice.method == paPattern { return "0.05" }
        if choice.bowden { return "0.02" }
        if choice.method == paPattern { return "0.005" }
        return "0.002"
    }

    private func choose(_ next: PressureAdvanceChoice) {
        onChoice(next)
        start = "0"
        end = Self.endOf(next)
        step = Self.stepOf(next)
        printNumbers = next.method != paTower
    }

    private func ok() {
        let first = Compose.doubleOrNull(start)
        let last = Compose.doubleOrNull(end)
        let by = Compose.doubleOrNull(step)
        // ParseStringValues(): the numbers of the comma-separated list above zero.
        let accels = Compose.positives(accelerations)
        let speedList = Compose.positives(speeds)
        guard let first, let last, let by, !(first < 0 || by < 10 * calibEpsilon || last < first + by) else {
            message = catalog.translate("Please input valid values:\nStart PA: >= 0.0\nEnd PA: > Start PA\nPA step: >= 0.001")
            return
        }
        if let lowest = accels.min(), let highest = speedList.max(), lowest <= highest {
            message = catalog.translate("Acceleration values must be greater than speed values.\nPlease verify the inputs.")
            return
        }
        let mode: CalibrationMode = switch choice.method {
        case paLine: .paLine
        case paPattern: .paPattern
        default: .paTower
        }
        onStart(
            CalibrationParams(
                mode: mode,
                start: first,
                end: last,
                step: by,
                printNumbers: printNumbers,
                accelerations: accels,
                speeds: speedList
            )
        )
    }

    var body: some View {
        let colors = theme.colors
        let choice = choice
        Compose.DialogSheet(
            catalog.translate("PA Calibration"),
            dismiss: nil,
            confirm: Compose.DialogButton(catalog.translate("OK"), action: ok)
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text(catalog.translate("Extruder type"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                OrcaChoiceChips(
                    [catalog.translate("DDE"), catalog.translate("Bowden")],
                    selected: choice.bowden ? 1 : 0,
                    onSelect: { index in
                        var next = choice
                        next.bowden = index == 1
                        choose(next)
                    }
                )
                Text(catalog.translate("Method"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                OrcaChoiceChips(
                    paMethods.map { catalog.translate($0) },
                    selected: choice.method,
                    onSelect: { index in
                        var next = choice
                        next.method = index
                        choose(next)
                    }
                )
                Text(catalog.translate("Settings"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body14)
                NumberField(catalog.translate("Start PA: "), start, nil) { start = $0 }
                NumberField(catalog.translate("End PA: "), end, nil) { end = $0 }
                NumberField(catalog.translate("PA step: "), step, nil) { step = $0 }
                HStack(alignment: .center, spacing: 0) {
                    Text(catalog.translate("Print numbers"))
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // Only the lines choose; the pattern always prints its numbers and the tower none.
                    OrcaCheckBox(checked: printNumbers, onCheckedChange: { printNumbers = $0 }, enabled: choice.method == paLine)
                }
                ListField(
                    catalog.translate("Accelerations: "),
                    accelerations,
                    catalog.translate("Comma-separated list of printing accelerations"),
                    choice.method == paPattern
                ) { accelerations = $0 }
                ListField(
                    catalog.translate("Speeds: "),
                    speeds,
                    catalog.translate("Comma-separated list of printing speeds"),
                    choice.method == paPattern
                ) { speeds = $0 }
                OrcaButton(catalog.translate("Wiki Guide"), onClick: { openInBrowser(openURL, pressureAdvanceGuide) }, style: .regular)
                    .padding(.bottom, 12)
            }
        }
        .modifier(Compose.AlertPresentation(
            title: "",
            value: message,
            actions: { _ in Button(catalog.translate("OK")) { message = nil } },
            message: { Text($0) }
        ))
        .onDisappear {
            CalibrationDialogs.accelerations = accelerations
            CalibrationDialogs.speeds = speeds
        }
    }
}

/// A comma-separated list of the PA dialog, its tooltip under it.
///
/// iOS: the keyboard of numbers and punctuation, as iOS's number pad has no comma.
private struct ListField: View {
    let label: String
    let value: String
    let hint: String
    let enabled: Bool
    let onChange: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ label: String, _ value: String, _ hint: String, _ enabled: Bool, onChange: @escaping (String) -> Void) {
        self.label = label
        self.value = value
        self.hint = hint
        self.enabled = enabled
        self.onChange = onChange
    }

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 0) {
                Text(label)
                    .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                    .font(theme.typography.body14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaTextField(
                    value,
                    // The dialog's validator takes digits and commas alone.
                    onValueChange: { text in onChange(Compose.filtered(text) { Compose.isKotlinDigit($0) || $0 == "," }) },
                    enabled: enabled
                )
                .keyboardType(.numbersAndPunctuation)
                .frame(width: 140)
            }
            Text(hint)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
        }
    }
}

/// EPSILON of libslic3r, which the PA dialog's step is checked against.
private let calibEpsilon = 1e-4
private let pressureAdvanceGuide = "https://www.orcaslicer.com/wiki/pressure_advance_calib"

/// A temperature of the dialog, its label beside it, which `onLeave` checks once the field loses focus.
private struct TemperatureField: View {
    let label: String
    let value: String
    let unit: String
    let onChange: (String) -> Void
    let onLeave: () -> Void
    let enabled: Bool
    @FocusState private var focused: Bool
    @Environment(\.orcaTheme) private var theme

    init(
        _ label: String,
        _ value: String,
        _ unit: String,
        onChange: @escaping (String) -> Void = { _ in },
        onLeave: @escaping () -> Void = {},
        enabled: Bool = true
    ) {
        self.label = label
        self.value = value
        self.unit = unit
        self.onChange = onChange
        self.onLeave = onLeave
        self.enabled = enabled
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaTextField(
                value,
                onValueChange: { text in onChange(Compose.filtered(text, Compose.isKotlinDigit).take(4)) },
                unit: unit,
                enabled: enabled
            )
            .keyboardType(.numberPad)
            .focused($focused)
            .onChange(of: focused) { wasFocused, isFocused in
                if wasFocused && !isFocused { onLeave() }
            }
            .frame(width: 140)
        }
    }
}

private let calibrationGuide = "https://www.orcaslicer.com/wiki/calibration_guide"
private let temperatureGuide = "https://www.orcaslicer.com/wiki/temp_calib"

/// How the Android version's dialogs show on iOS and what Kotlin's strings
/// give it, as core/ui's compose/ has them for its own views alone
/// (Dialogs.swift, KotlinStrings.swift).
private enum Compose {
    /// A dialog or a bottom sheet: iOS's sheet of `sheet`, shown while `value`
    /// is set, with the value it shows, which it keeps while it goes away. A
    /// swipe down, or a tap outside a form sheet on an iPad, is Compose's
    /// onDismissRequest, after which the sheet stays away until `value` changes.
    struct SheetPresentation<Value: Equatable, Sheet: View>: ViewModifier {
        let value: Value?
        let onDismissRequest: () -> Void
        let sheet: (Value) -> Sheet
        /// The value shown last, which the sheet keeps while it goes away.
        @State private var shown: Value?
        /// The user dismissed the sheet of the value.
        @State private var dismissed = false

        init(value: Value?, onDismissRequest: @escaping () -> Void, @ViewBuilder sheet: @escaping (Value) -> Sheet) {
            self.value = value
            self.onDismissRequest = onDismissRequest
            self.sheet = sheet
        }

        func body(content: Content) -> some View {
            content
                .sheet(
                    isPresented: Binding(
                        get: { value != nil && !dismissed },
                        set: { presented in
                            // Only the user's dismissal sets it: a sheet the caller's state hides goes by itself.
                            if !presented, value != nil, !dismissed {
                                dismissed = true
                                onDismissRequest()
                            }
                        }
                    )
                ) {
                    if let value = value ?? shown { sheet(value) }
                }
                .onChange(of: value, initial: true) {
                    dismissed = false
                    if let value { shown = value }
                }
        }
    }

    /// AlertDialog with a title, a text and buttons: iOS's alert, shown while
    /// `value` is set, with the `title` (empty for a dialog without one) and the
    /// message and buttons of the value it shows, which it keeps while it goes
    /// away. A button answers it, so it stays away once one was pressed, until
    /// `value` changes.
    struct AlertPresentation<Value: Equatable, Actions: View, Message: View>: ViewModifier {
        let title: String
        let value: Value?
        let actions: (Value) -> Actions
        let message: (Value) -> Message
        /// The value shown last, which the alert keeps while it goes away.
        @State private var shown: Value?
        /// A button answered the alert of the value.
        @State private var answered = false

        init(
            title: String,
            value: Value?,
            @ViewBuilder actions: @escaping (Value) -> Actions,
            @ViewBuilder message: @escaping (Value) -> Message
        ) {
            self.title = title
            self.value = value
            self.actions = actions
            self.message = message
        }

        func body(content: Content) -> some View {
            content
                .alert(
                    title,
                    isPresented: Binding(
                        get: { value != nil && !answered },
                        set: { presented in
                            if !presented { answered = true }
                        }
                    ),
                    presenting: value ?? shown,
                    actions: actions,
                    message: message
                )
                .onChange(of: value, initial: true) {
                    answered = false
                    if let value { shown = value }
                }
        }
    }

    /// A button of a dialog's navigation bar, the OrcaButton of Compose's
    /// confirmButton or dismissButton: its text, whether it can be pressed, and
    /// what it does.
    struct DialogButton {
        let text: String
        let enabled: Bool
        let action: () -> Void

        init(_ text: String, enabled: Bool = true, action: @escaping () -> Void) {
            self.text = text
            self.enabled = enabled
            self.action = action
        }
    }

    /// A dialog as iOS shows it: a sheet whose navigation bar holds its title,
    /// the dismiss button (Cancel) at the start and the confirm button (OK) at
    /// the end, over its content in OrcaSlicer's colours, which scrolls once it
    /// is taller than the screen. The sheet is as tall as its content and bars;
    /// on an iPad it is a form sheet, of the form's size.
    struct DialogSheet<Content: View>: View {
        private let title: String
        private let dismiss: DialogButton?
        private let confirm: DialogButton?
        private let content: Content
        @Environment(\.orcaTheme) private var theme
        @State private var contentHeight: CGFloat = 0
        /// The navigation bar above the content and the inset below it.
        @State private var bars: CGFloat = 0

        init(_ title: String, dismiss: DialogButton?, confirm: DialogButton?, @ViewBuilder content: () -> Content) {
            self.title = title
            self.dismiss = dismiss
            self.confirm = confirm
            self.content = content()
        }

        var body: some View {
            let colors = theme.colors
            let detents: Set<PresentationDetent> = contentHeight > 0 ? [.height(contentHeight + bars)] : [.medium]
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content
                    }
                    // textContentColor
                    .foregroundStyle(colors.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .background {
                    // The safe area of the whole sheet: the bar, and the home
                    // indicator or the keyboard where it covers the sheet.
                    Color.clear
                        .ignoresSafeArea()
                        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { bars = $0 }
                }
                .background(colors.window)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if let dismiss {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(dismiss.text, action: dismiss.action)
                                .disabled(!dismiss.enabled)
                        }
                    }
                    if let confirm {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(confirm.text, action: confirm.action)
                                .disabled(!confirm.enabled)
                        }
                    }
                }
            }
            .tint(colors.accent)
            .presentationDetents(detents)
            .presentationSizing(.form)
            .presentationBackground(colors.window)
        }
    }

    /// Kotlin's toDoubleOrNull(): a Java floating-point literal (digits with a
    /// point and an exponent, a hexadecimal one, NaN or Infinity, with a sign
    /// and an f or d after it), the control characters and spaces around it
    /// left out, read as Double.parseDouble() reads it; nil for anything else.
    static func doubleOrNull(_ string: String) -> Double? {
        let scalars = Array(string.unicodeScalars)
        var start = 0
        var end = scalars.count
        while start < end && scalars[start].value <= 0x20 { start += 1 }
        while end > start && scalars[end - 1].value <= 0x20 { end -= 1 }
        var text = ""
        text.unicodeScalars.append(contentsOf: scalars[start..<end])
        guard let match = text.wholeMatch(of: javaFloatLiteral) else { return nil }
        let sign = match.output.1 == "-" ? -1.0 : 1.0
        let literal = String(match.output.2)
        if literal == "NaN" { return .nan }
        if literal == "Infinity" { return sign * .infinity }
        // The type suffix f, F, d or D says nothing of the value.
        let number = literal.last.map { "fFdD".contains($0) } == true ? String(literal.dropLast()) : literal
        return Double(number).map { sign * $0 }
    }

    /// Kotlin's ScreenFloatValueRegEx without the spaces around it: the sign, then
    /// NaN, Infinity, or a decimal or hexadecimal literal with its type suffix.
    /// Java's \p{Digit} is the ASCII digits alone.
    nonisolated(unsafe) static let javaFloatLiteral = /([+-]?)(NaN|Infinity|(?:(?:[0-9]+\.?[0-9]*(?:[eE][+-]?[0-9]+)?|\.[0-9]+(?:[eE][+-]?[0-9]+)?|(?:0[xX][0-9a-fA-F]+\.?|0[xX][0-9a-fA-F]*\.[0-9a-fA-F]+)[pP][+-]?[0-9]+)[fFdD]?))/

    /// Kotlin's toLongOrNull(): an optional sign and the decimal digits of any
    /// script, as Character.digit() reads them, within Kotlin's 64-bit Long; nil
    /// for anything else.
    static func longOrNull(_ string: String) -> Int64? {
        let units = Array(string.utf16)
        guard let first = units.first else { return nil }
        var start = 0
        var negative = false
        if first < 0x30 {
            if units.count == 1 { return nil }
            start = 1
            if first == 0x2D {
                negative = true
            } else if first != 0x2B {
                return nil
            }
        }
        var result: Int64 = 0
        for unit in units[start...] {
            guard let scalar = Unicode.Scalar(unit), scalar.properties.numericType == .decimal,
                  let value = scalar.properties.numericValue else { return nil }
            // Accumulated negatively, as Kotlin does, so that Long.MIN_VALUE fits.
            let (times, overflowTimes) = result.multipliedReportingOverflow(by: 10)
            let (next, overflowNext) = times.subtractingReportingOverflow(Int64(value))
            if overflowTimes || overflowNext { return nil }
            result = next
        }
        if negative { return result }
        return result == Int64.min ? nil : -result
    }

    /// Kotlin's Char.isDigit() of a character Kotlin holds in one Char: a decimal digit of any script.
    static func isKotlinDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value <= 0xFFFF && scalar.properties.generalCategory == .decimalNumber
    }

    /// Kotlin's filter { } of a string, which goes through its UTF-16 units: a
    /// character of two units, which Kotlin's tests here never keep, goes whole.
    static func filtered(_ text: String, _ keep: (Unicode.Scalar) -> Bool) -> String {
        var result = ""
        result.unicodeScalars.append(contentsOf: text.unicodeScalars.filter(keep))
        return result
    }

    /// ParseStringValues() of the PA dialog: the numbers of a comma-separated
    /// list above zero, each trimmed (split(',').mapNotNull { it.trim().toDoubleOrNull()?.takeIf { > 0 } }).
    static func positives(_ list: String) -> [Double] {
        list.split(separator: ",", omittingEmptySubsequences: false).compactMap { part in
            doubleOrNull(String(part).trim()).flatMap { $0 > 0 ? $0 : nil }
        }
    }
}
