// Port of :core:ui settings/CreatePrinterDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// What CreatePrinterPresetDialog asks of the app.
public final class CustomPrinterActions: @unchecked Sendable {
    /// What its pages offer for what they are filled in with.
    public let options: @MainActor (CreatePrinterRequest) async -> CreatePrinterOptionsOutcome
    /// The first page's OK, which shows the second page once the first is right.
    public let check: (CreatePrinterRequest) -> Void
    /// The second page's Create.
    public let create: (CreatePrinterRequest) -> Void
    /// load_texture() (true) and load_model_stl(): the file kept for the printer, or why it is not.
    public let keepBedFile: @MainActor (ExternalDocumentReference, Bool) async -> BedFileOutcome
    /// The Yes or No of the question OrcaSlicer asks while it checks or creates.
    public let answer: (Bool) -> Void
    public let question: SettingsDialog?
    /// The dialog's message box, which OK closes.
    public let message: String?
    public let dismissMessage: () -> Void
    /// The page the dialog shows: 1, or 2 once the first page's OK is through.
    public let page: Int
    /// The second page's Return.
    public let returnToFirstPage: () -> Void
    /// Whether the dialog is open. It stays open until the printer is created
    /// (upstream ends it with EndModal only then), so the Cancel of a question
    /// comes back to the pages the user has filled in.
    public let creating: Bool
    /// CreatePresetSuccessfulDialog, once the printer is created.
    public let created: Bool
    public let dismissCreated: () -> Void
    public let open: () -> Void
    public let close: () -> Void

    public init(
        options: @escaping @MainActor (CreatePrinterRequest) async -> CreatePrinterOptionsOutcome,
        check: @escaping (CreatePrinterRequest) -> Void,
        create: @escaping (CreatePrinterRequest) -> Void,
        keepBedFile: @escaping @MainActor (ExternalDocumentReference, Bool) async -> BedFileOutcome,
        answer: @escaping (Bool) -> Void,
        question: SettingsDialog?,
        message: String? = nil,
        dismissMessage: @escaping () -> Void = {},
        page: Int = 1,
        returnToFirstPage: @escaping () -> Void = {},
        creating: Bool = false,
        created: Bool = false,
        dismissCreated: @escaping () -> Void = {},
        open: @escaping () -> Void = {},
        close: @escaping () -> Void = {}
    ) {
        self.options = options
        self.check = check
        self.create = create
        self.keepBedFile = keepBedFile
        self.answer = answer
        self.question = question
        self.message = message
        self.dismissMessage = dismissMessage
        self.page = page
        self.returnToFirstPage = returnToFirstPage
        self.creating = creating
        self.created = created
        self.dismissCreated = dismissCreated
        self.open = open
        self.close = close
    }

    public static let none = CustomPrinterActions(
        options: { _ in .failure(CreatePrinterOptionsOutcome.Failure(message: "")) },
        check: { _ in },
        create: { _ in },
        keepBedFile: { _, _ in .failure(BedFileOutcome.Failure(message: "")) },
        answer: { _ in },
        question: nil
    )
}

/// OrcaSlicer's CreatePrinterPresetDialog: a printer of the user's own, or a
/// nozzle for a printer that is installed. Its first page names the printer —
/// a vendor and model chosen or typed, or the installed printer — its nozzle,
/// and the plate it prints on; its second page picks the printer preset it is
/// made from, whether its presets come from the templates or from that
/// printer, and the filament and process presets it gets.
///
/// Shown while `actions.creating`: on a phone a cover of the whole screen, on a
/// larger window a sheet of 720 × 760 points in its middle, with Cancel and OK
/// (Create on the second page) in its bar; on a larger window a swipe down, or
/// a tap beside it, is `actions.close`. The lists of its combo boxes are bottom
/// sheets over it on a phone and drop down from their combo boxes on a larger
/// window, Load... is the system's document picker, and its message boxes are
/// iOS's alerts.
/// `above` is what the caller shows over the dialog, such as OrcaSlicer's
/// question (`actions.question`, answered with `actions.answer`): iOS
/// presents an alert or a sheet over this one only from within it.
public struct CreatePrinterDialog<Above: ViewModifier>: ViewModifier {
    let actions: CustomPrinterActions
    let above: Above

    public init(actions: CustomPrinterActions, above: Above) {
        self.actions = actions
        self.above = above
    }

    public func body(content: Content) -> some View {
        // CreatePrinterPresetDialog takes the size of its pages: the template panel
        // FromDIP(660) wide (create_printer_page2()) in a scrolled window up to 600 high.
        content.orcaFullScreenDialog(isPresented: actions.creating, onDismissRequest: actions.close, width: 720, height: 760) {
            CreatePrinterContent(actions: actions)
                .modifier(above)
        }
    }
}

extension CreatePrinterDialog where Above == EmptyModifier {
    public init(actions: CustomPrinterActions) {
        self.init(actions: actions, above: EmptyModifier())
    }
}

extension View {
    /// CreatePrinterDialog while `actions.creating`.
    public func createPrinterDialog(actions: CustomPrinterActions) -> some View {
        modifier(CreatePrinterDialog(actions: actions))
    }

    /// CreatePrinterDialog while `actions.creating`, with what the caller shows over it.
    public func createPrinterDialog<Above: ViewModifier>(actions: CustomPrinterActions, above: Above) -> some View {
        modifier(CreatePrinterDialog(actions: actions, above: above))
    }
}

/// LaunchedEffect(vendor, createNozzle, existingPrinter, nozzle, presetVendor, printerPreset, request.fromTemplate)
private struct OptionsKey: Hashable {
    let vendor: String
    let createNozzle: Bool
    let existingPrinter: String
    let nozzle: String
    let presetVendor: String
    let printerPreset: String
    let fromTemplate: Bool
}

/// LaunchedEffect(page, options?.printerPresets, printerPreset)
private struct PresetKey: Equatable {
    let page: Int
    let printerPresets: [String]?
    let printerPreset: String
}

private struct CreatePrinterContent: View {
    let actions: CustomPrinterActions
    @State private var scope = LaunchedTasks()
    // The first page: the Create Type, the printer, the nozzle, and the
    // printer's plate, with the values the desktop dialog's fields open with.
    @State private var createNozzle = false
    @State private var customPrinter = false
    @State private var vendor = ""
    @State private var model = ""
    @State private var customVendor = ""
    @State private var customModel = ""
    @State private var existingPrinter = ""
    @State private var nozzle = ""
    @State private var customNozzle = false
    @State private var customNozzleDiameter = ""
    @State private var sizeX = "200"
    @State private var sizeY = "200"
    @State private var originX = "0"
    @State private var originY = "0"
    @State private var height = "200"
    // m_custom_texture and m_custom_model, and what stands next to their
    // Load... buttons: the file's name, "Empty", or why the file was not taken.
    @State private var texture = ""
    @State private var bedModel = ""
    @State private var textureTip = ""
    @State private var modelTip = ""
    @State private var fileError: String?
    // The second page.
    @State private var presetVendor = ""
    @State private var printerPreset = ""
    @State private var fromTemplate = true
    @State private var outcome: CreatePrinterOptionsOutcome?
    @State private var loads = 0
    @State private var loading = true
    @State private var choosing: PrinterChoice?
    /// The list shown last, which its sheet keeps while it goes away.
    @State private var shownChoice = PrinterChoice.vendor
    // remember(loads): the check boxes of a list update_presets_list() made, none checked.
    @State private var chosenFilaments: [Bool] = []
    @State private var chosenProcesses: [Bool] = []
    // The pickers of the two Load... buttons, which iOS shows as one: whether
    // it is open, and whether it picks the texture or the model.
    @State private var bedFilePicker = false
    @State private var pickingTexture = false
    // The combo boxes the lists drop down from on a large window.
    @State private var anchors = PickerAnchors<PrinterChoice>()
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let page = actions.page
        let nozzleUnit = catalog.translate("mm")
        let tooLarge = catalog.translate("The file exceeds %d MB, please import again.")

        let options: CreatePrinterOptionsOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        // data_init(): a printer of several nozzles is not made from the templates.
        let templateAllowed = options?.templateAllowed ?? true
        let filaments = options?.filamentPresets ?? []
        let processes = options?.processPresets ?? []
        let request = CreatePrinterRequest(
            createNozzle: createNozzle,
            customPrinter: customPrinter,
            vendor: customPrinter ? customVendor : vendor,
            model: customPrinter ? customModel : model,
            existingPrinter: existingPrinter,
            nozzle: nozzle,
            customNozzle: customNozzle,
            customNozzleDiameter: customNozzleDiameter,
            // ToDouble() leaves 0 for a field without a number.
            sizeX: sizeX.toDoubleOrNull() ?? 0.0,
            sizeY: sizeY.toDoubleOrNull() ?? 0.0,
            originX: originX.toDoubleOrNull() ?? 0.0,
            originY: originY.toDoubleOrNull() ?? 0.0,
            maxPrintHeight: height.toDoubleOrNull() ?? 0.0,
            customTexture: texture,
            customModel: bedModel,
            presetVendor: presetVendor,
            printerPreset: printerPreset,
            fromTemplate: fromTemplate && templateAllowed,
            filamentPresets: filaments.enumerated().filter { index, _ in chosenFilaments.getOrNull(index) ?? false }.map(\.element),
            processPresets: processes.enumerated().filter { index, _ in chosenProcesses.getOrNull(index) ?? false }.map(\.element)
        )

        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Create Printer/Nozzle"),
                okEnabled: true,
                onCancel: actions.close,
                onOk: { if page == 1 { actions.check(request) } else { actions.create(request) } },
                okText: page == 1 ? catalog.translate("OK") : catalog.translate("Create")
            )
            StepSwitch(page: page)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if page == 1 {
                        firstPage(nozzleUnit: nozzleUnit)
                    } else {
                        secondPage(request: request, templateAllowed: templateAllowed, options: options, filaments: filaments, processes: processes)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            if page == 2 {
                HStack(alignment: .center, spacing: 0) {
                    OrcaButton(catalog.translate("Return"), onClick: actions.returnToFirstPage, style: .regular)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
        }
        .task(
            id: OptionsKey(
                vendor: vendor,
                createNozzle: createNozzle,
                existingPrinter: existingPrinter,
                nozzle: nozzle,
                presetVendor: presetVendor,
                printerPreset: printerPreset,
                fromTemplate: request.fromTemplate
            )
        ) {
            loading = true
            let answer = await actions.options(request)
            if Task.isCancelled { return }
            outcome = answer
            loads += 1
            let loaded: CreatePrinterOptionsOutcome.Success? = if case .success(let success) = answer { success } else { nil }
            chosenFilaments = (loaded?.filamentPresets ?? []).map { _ in false }
            chosenProcesses = (loaded?.processPresets ?? []).map { _ in false }
            loading = false
        }
        // The nozzle list opens on its first nozzle, and a vendor's model list on
        // its first model (SetSelection(0)).
        .onChange(of: options?.nozzleDiameters, initial: true) {
            if nozzle.isEmpty { nozzle = options?.nozzleDiameters.first ?? "" }
        }
        .onChange(of: options?.models, initial: true) {
            guard let models = options?.models else { return }
            if !models.contains(model) { model = models.first ?? "" }
        }
        // data_init(): the second page opens on the vendor's printer preset
        // nearest the nozzle, made from the templates when it can be.
        .onChange(of: page, initial: true) {
            if page == 2 {
                printerPreset = ""
                fromTemplate = true
            }
        }
        .onChange(of: PresetKey(page: page, printerPresets: options?.printerPresets, printerPreset: printerPreset), initial: true) {
            let presets = options?.printerPresets ?? []
            if page == 2 && !presets.isEmpty && !presets.contains(printerPreset) { printerPreset = presets[0] }
        }
        .onChange(of: choosing) {
            if let choosing { shownChoice = choosing }
        }
        .documentPicker(isPresented: $bedFilePicker) { document in
            let isTexture = pickingTexture
            if isTexture {
                texture = ""
                textureTip = ""
            } else {
                bedModel = ""
                modelTip = ""
            }
            scope.launch {
                let kept = await actions.keepBedFile(document, isTexture)
                if Task.isCancelled { return }
                switch kept {
                case .kept(let kept):
                    if isTexture {
                        texture = kept.path
                        textureTip = kept.path.substringAfterLast("/")
                    } else {
                        bedModel = kept.path
                        modelTip = kept.path.substringAfterLast("/")
                    }
                case .failure(let failure):
                    fileError = failure.message
                case .tooLarge(let large):
                    let tip = tooLarge.replacingOccurrences(of: "%d", with: String(large.limitMb))
                    if isTexture { textureTip = tip } else { modelTip = tip }
                }
            }
        }
        // The lists open in the dialog's window, so on a large window they drop
        // down from their combo boxes inside it.
        .modifier(choiceList(options: options, nozzleUnit: nozzleUnit))
        .modifier(CreatePrinterAlert(title: catalog.translate("Info"), message: actions.message.map { catalog.translate($0) }, onDismiss: actions.dismissMessage))
        .background {
            // show_error(): a file of another type. Its alert hangs on a view of its own.
            Color.clear.modifier(CreatePrinterAlert(title: catalog.translate("Error"), message: fileError.map { catalog.translate($0) }, onDismiss: { fileError = nil }))
        }
    }

    /// The first page: the Create Type, the printer, the nozzle, and the printer's plate.
    @ViewBuilder
    private func firstPage(nozzleUnit: String) -> some View {
        PrinterField(catalog.translate("Create Type")) {
            RadioLine(text: catalog.translate("Create Printer"), selected: !createNozzle, onClick: { createNozzle = false })
            RadioLine(text: catalog.translate("Create Nozzle for Existing Printer"), selected: createNozzle, onClick: { createNozzle = true })
        }
        .id("type")
        PrinterField(catalog.translate("Printer")) {
            if createNozzle {
                OrcaComboField(existingPrinter.ifEmpty(catalog.translate("Select Printer")), onClick: { choosing = .existingPrinter })
                    .orcaPickerAnchor(anchors(.existingPrinter))
            } else {
                if customPrinter {
                    OrcaTextField(
                        customVendor,
                        onValueChange: { customVendor = $0.withoutKeys(cannotInput) },
                        hint: catalog.translate("Input Custom Vendor")
                    )
                    Spacer().frame(height: 6)
                    OrcaTextField(
                        customModel,
                        onValueChange: { customModel = $0.withoutKeys(cannotInput) },
                        hint: catalog.translate("Input Custom Model")
                    )
                } else {
                    OrcaComboField(vendor.ifEmpty(catalog.translate("Select Vendor")), onClick: { choosing = .vendor })
                        .orcaPickerAnchor(anchors(.vendor))
                    Spacer().frame(height: 6)
                    OrcaComboField(model.ifEmpty(catalog.translate("Select Model")), onClick: { choosing = .model })
                        .orcaPickerAnchor(anchors(.model))
                }
                CheckLine(text: catalog.translate("Can't find my printer model"), checked: customPrinter) { customPrinter = $0 }
            }
        }
        .id("printer")
        PrinterField(catalog.translate("Nozzle Diameter")) {
            if customNozzle {
                OrcaTextField(
                    customNozzleDiameter,
                    // The decimal separators are let through here.
                    onValueChange: { customNozzleDiameter = $0.withoutKeys(cannotInput.subtracting([",", "."])) },
                    hint: catalog.translate("Input Custom Nozzle Diameter")
                )
            } else {
                OrcaComboField(nozzle.isEmpty ? "" : "\(nozzle) \(nozzleUnit)", onClick: { choosing = .nozzle })
                    .orcaPickerAnchor(anchors(.nozzle))
            }
            CheckLine(text: catalog.translate("Can't find my nozzle diameter"), checked: customNozzle) { customNozzle = $0 }
        }
        .id("nozzle")
        // m_printer_info_panel, which a nozzle for an installed printer has no use for.
        if !createNozzle {
            VStack(alignment: .leading, spacing: 0) {
                PrinterField(catalog.translate("Bed Shape")) {
                    Text(catalog.translate("Rectangle"))
                        .foregroundStyle(theme.colors.text)
                        .font(theme.typography.body14)
                }
                PointRow(label: catalog.translate("Printable Space"), unit: nozzleUnit, x: sizeX, onX: { sizeX = $0 }, y: sizeY, onY: { sizeY = $0 })
                PointRow(label: catalog.translate("Origin"), unit: nozzleUnit, x: originX, onX: { originX = $0 }, y: originY, onY: { originY = $0 })
                BedFileLine(label: catalog.translate("Hot Bed STL"), tip: modelTip) {
                    pickingTexture = false
                    bedFilePicker = true
                }
                BedFileLine(label: catalog.translate("Hot Bed SVG"), tip: textureTip) {
                    pickingTexture = true
                    bedFilePicker = true
                }
                PrinterField(catalog.translate("Max Print Height")) {
                    OrcaTextField(height, onValueChange: { if $0.allSatisfy(\.isKotlinDigit) { height = $0 } }, unit: nozzleUnit)
                }
            }
            .id("plate")
        }
    }

    /// The second page: the printer preset it is made from, where its presets
    /// come from, and the filament and process presets it gets.
    private func secondPage(
        request: CreatePrinterRequest,
        templateAllowed: Bool,
        options: CreatePrinterOptionsOutcome.Success?,
        filaments: [String],
        processes: [String]
    ) -> some View {
        let colors = theme.colors
        let problem: String? = if case .failure(let failure)? = outcome { failure.message } else { options?.message }
        return VStack(alignment: .leading, spacing: 0) {
            PrinterField(catalog.translate("Printer Preset")) {
                // The title upstream gives the two combo boxes.
                Text(catalog.translate("Create Based on Current Printer"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .padding(.bottom, 4)
                OrcaComboField(presetVendor.ifEmpty(catalog.translate("Select Vendor")), onClick: { choosing = .presetVendor })
                    .orcaPickerAnchor(anchors(.presetVendor))
                Spacer().frame(height: 6)
                OrcaComboField(printerPreset.ifEmpty(catalog.translate("Select Model")), onClick: { choosing = .printerPreset })
                    .orcaPickerAnchor(anchors(.printerPreset))
            }
            PrinterField(catalog.translate("Presets")) {
                RadioLine(
                    text: catalog.translate("Create from Template"),
                    selected: request.fromTemplate,
                    onClick: { fromTemplate = true },
                    enabled: templateAllowed
                )
                RadioLine(text: catalog.translate("Create Based on Current Printer"), selected: !request.fromTemplate, onClick: { fromTemplate = false })
            }
            if loading {
                ProgressView()
                    .tint(colors.accent)
                    .padding(16)
            }
            if let problem, !problem.isEmpty {
                Text(catalog.translate(problem))
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(16)
            }
            PresetSection(title: catalog.translate("Filament Preset Template"), presets: filaments, chosen: $chosenFilaments)
            PresetSection(title: catalog.translate("Process Preset Template"), presets: processes, chosen: $chosenProcesses)
        }
        .id("preset")
    }

    /// The list `choosing` opens, with what choosing an item of it does.
    private func choiceList(options: CreatePrinterOptionsOutcome.Success?, nozzleUnit: String) -> ChoiceListSheet {
        let which = choosing ?? shownChoice
        let items: [String] = switch which {
        case .vendor: options?.vendors ?? []
        case .model: options?.models ?? []
        case .existingPrinter: options?.existingPrinters ?? []
        // The list reads "0.4 mm", as the desktop combo box does.
        case .nozzle: (options?.nozzleDiameters ?? []).map { "\($0) \(nozzleUnit)" }
        case .presetVendor: options?.presetVendors ?? []
        case .printerPreset: options?.printerPresets ?? []
        }
        let title = switch which {
        case .model, .printerPreset: catalog.translate("Model")
        case .nozzle: catalog.translate("Nozzle Diameter")
        case .existingPrinter: catalog.translate("Printer")
        default: catalog.translate("Vendor")
        }
        return ChoiceListSheet(
            isPresented: choosing != nil,
            title: title,
            items: items,
            onDismiss: { choosing = nil },
            onChoose: { picked in
                choosing = nil
                switch which {
                case .vendor:
                    vendor = picked
                    model = ""
                    // The vendor's choice clears the installed printer (m_select_printer->SetSelection(-1)).
                    existingPrinter = ""
                case .model:
                    model = picked
                case .existingPrinter:
                    existingPrinter = picked
                case .nozzle:
                    nozzle = picked.removeSuffix(" \(nozzleUnit)")
                case .presetVendor:
                    presetVendor = picked
                    printerPreset = ""
                case .printerPreset:
                    printerPreset = picked
                }
            },
            anchor: anchors(which)
        )
    }
}

/// Which of the dialog's lists is open.
private enum PrinterChoice { case vendor, model, existingPrinter, nozzle, presetVendor, printerPreset }

/// cannot_input_key: what a typed vendor, model or nozzle cannot hold.
private let cannotInput: Set<Unicode.Scalar> = [
    "\t", "\n", "\r", "!", "#", "$", "%", "&", "(", ")", "*", ",", ".", "/", ";", "<", ">", "?", "@", "\\", "^", "_", "|", "~",
]

extension String {
    /// filterNot { it in keys }, character by character as Kotlin's Chars are.
    fileprivate func withoutKeys(_ keys: Set<Unicode.Scalar>) -> String {
        String(String.UnicodeScalarView(unicodeScalars.filter { !keys.contains($0) }))
    }

    /// Kotlin's removeSuffix(): the text without `suffix` at its end, or the whole text.
    fileprivate func removeSuffix(_ suffix: String) -> String {
        let units = Array(utf16)
        let tail = Array(suffix.utf16)
        guard units.count >= tail.count, units[(units.count - tail.count)...].elementsEqual(tail) else { return self }
        return substring(0, units.count - tail.count)
    }
}

/// create_step_switch_item(): the two steps, the first done once the second page shows.
private struct StepSwitch: View {
    let page: Int
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            OrcaIconView(page == 1 ? .step1 : .stepIsOk, size: 20)
            Text(catalog.translate("Create Printer"))
                .foregroundStyle(colors.text)
                .font(theme.typography.body13)
                .padding(.horizontal, 6)
            Rectangle()
                .fill(colors.border)
                .frame(width: 40, height: 1)
            OrcaIconView(page == 1 ? .step2Ready : .step2, size: 20)
                .padding(.leading, 6)
            Text(catalog.translate("Import Preset"))
                .foregroundStyle(colors.text)
                .font(theme.typography.body13)
                .padding(.leading, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}

/// A line of the dialog: its label over its fields.
private struct PrinterField<Field: View>: View {
    let label: String
    let field: Field
    @Environment(\.orcaTheme) private var theme

    init(_ label: String, @ViewBuilder field: () -> Field) {
        self.label = label
        self.field = field()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
                .padding(.leading, 4)
                .padding(.bottom, 4)
            field
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

private struct RadioLine: View {
    let text: String
    let selected: Bool
    let onClick: () -> Void
    var enabled = true
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                OrcaRadioButton(selected: selected, onClick: nil, enabled: enabled)
                Text(text)
                    .foregroundStyle(enabled ? theme.colors.text : theme.colors.textDisabled)
                    .font(theme.typography.body14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct CheckLine: View {
    let text: String
    let checked: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(text)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
                    .padding(.leading, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        }
        .toggleStyle(RowToggleStyle())
        .padding(.top, 4)
    }
}

/// The x and y of the printable space, or of its origin, which take digits only.
private struct PointRow: View {
    let label: String
    let unit: String
    let x: String
    let onX: (String) -> Void
    let y: String
    let onY: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        PrinterField(label) {
            HStack(alignment: .center, spacing: 0) {
                Text("X")
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                    .padding(.trailing, 6)
                OrcaTextField(x, onValueChange: { if $0.allSatisfy(\.isKotlinDigit) { onX($0) } }, unit: unit)
                    .frame(maxWidth: .infinity)
                Text("Y")
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                    .padding(.horizontal, 6)
                OrcaTextField(y, onValueChange: { if $0.allSatisfy(\.isKotlinDigit) { onY($0) } }, unit: unit)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// "Hot Bed STL" and "Hot Bed SVG": Load..., and the file's name, or "Empty".
private struct BedFileLine: View {
    let label: String
    let tip: String
    let onLoad: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        PrinterField(label) {
            HStack(alignment: .center, spacing: 0) {
                OrcaButton(catalog.translate("Load..."), onClick: onLoad, style: .regular)
                Text(tip.ifEmpty(catalog.translate("Empty")))
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body13)
                    .lineLimit(1)
                    .padding(.leading, 10)
            }
        }
    }
}

/// The presets of the second page, none checked to begin with, with the
/// "Select All" and "Deselect All" of the desktop dialog under them.
private struct PresetSection: View {
    let title: String
    let presets: [String]
    @Binding var chosen: [Bool]
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Text(title)
            .foregroundStyle(colors.text)
            .font(theme.typography.head13)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        ForEach(presets.indices, id: \.self) { index in
            Toggle(
                isOn: Binding(
                    get: { chosen.getOrNull(index) ?? false },
                    set: { checked in if chosen.indices.contains(index) { chosen[index] = checked } }
                )
            ) {
                HStack(alignment: .center, spacing: 0) {
                    OrcaCheckBox(checked: chosen.getOrNull(index) ?? false, onCheckedChange: nil)
                    Text(presets[index])
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body12)
                        .padding(.leading, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 1)
            }
            .toggleStyle(RowToggleStyle())
        }
        FlowRow(horizontalSpacing: 8, verticalSpacing: 0) {
            OrcaButton(catalog.translate("Select All"), onClick: { chosen = chosen.map { _ in true } }, style: .regular)
            OrcaButton(catalog.translate("Deselect All"), onClick: { chosen = chosen.map { _ in false } }, style: .regular)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

/// CreatePrinterAlert(): the dialog's message box, "Info" or "Error", shown
/// while `message` is set, with OK.
private struct CreatePrinterAlert: ViewModifier {
    let title: String
    let message: String?
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert(title, value: message) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { message in
            Text(message.trim())
        }
    }
}

/// CreatePresetSuccessfulDialog: the printer or filament is made. A printer's
/// "Printer Setting" opens the printer's settings; a filament's dialog has OK
/// alone.
///
/// iOS's alert, shown while `isPresented`: the dialog's bold "Printer Created"
/// (or "Filament Created") is the first line of its message, over the hint,
/// and the dialog's success icon is left out, as an alert shows neither; a
/// printer's Cancel is the alert's cancel button.
public struct CreatePresetSuccessfulDialog: ViewModifier {
    let isPresented: Bool
    let printer: Bool
    let onOk: () -> Void
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(isPresented: Bool, printer: Bool, onOk: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.isPresented = isPresented
        self.printer = printer
        self.onOk = onOk
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogAlert(
            printer ? catalog.translate("Printer Created Successfully") : catalog.translate("Filament Created Successfully"),
            isPresented: isPresented
        ) {
            Button(printer ? catalog.translate("Printer Setting") : catalog.translate("OK"), action: onOk)
            if printer {
                Button(catalog.translate("Cancel"), role: .cancel, action: onDismiss)
            }
        } message: {
            let hint = printer
                ? catalog.translate("Please go to printer settings to edit your presets")
                : catalog.translate(
                    "Please go to filament setting to edit your presets if you need.\nPlease note that nozzle temperature, hot bed " +
                        "temperature, and maximum volumetric speed has a significant impact on printing quality. Please set them carefully."
                )
            Text((printer ? catalog.translate("Printer Created") : catalog.translate("Filament Created")) + "\n" + hint)
        }
    }
}

extension View {
    /// CreatePresetSuccessfulDialog while `isPresented`.
    public func createPresetSuccessfulDialog(isPresented: Bool, printer: Bool, onOk: @escaping () -> Void, onDismiss: @escaping () -> Void) -> some View {
        modifier(CreatePresetSuccessfulDialog(isPresented: isPresented, printer: printer, onOk: onOk, onDismiss: onDismiss))
    }
}

/// rememberCoroutineScope(), kept in a view's @State: the work the view
/// starts, cancelled once the view goes and its state with it, as a
/// composable's scope is once it leaves the composition. A view that only
/// disappears under another presentation keeps it, where SwiftUI's task
/// would end.
private final class LaunchedTasks: @unchecked Sendable {
    // Touched on the main actor alone, and by deinit once nothing else holds it.
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var next = 0

    @MainActor
    func launch(_ work: @escaping @MainActor () async -> Void) {
        let id = next
        next += 1
        tasks[id] = Task { @MainActor [weak self] in
            await work()
            self?.ended(id)
        }
    }

    @MainActor
    private func ended(_ id: Int) {
        tasks[id] = nil
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }
}
