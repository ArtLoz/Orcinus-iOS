// Port of :feature:sidebar PlateSidebar.kt of the Android version, from
// LayerRangeSheet on: the sidebar's dialogs, the project title and the
// filament slots, PlateSidebar and PlateSidebarContent. SidebarUiState and
// SidebarViewModel come before them, in SidebarViewModel.swift.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The heights a range spans (ObjectList::edit_layer_range), which the desktop
/// app edits in two fields of its object list.
///
/// Shown while `range` is set: a bottom sheet on a phone, a small dialog of its
/// own on a larger window, with Kotlin's column, the title first and Apply
/// across it under the fields. A swipe down, or a tap beside the dialog, is
/// `onDismiss`. The fields start from the heights of the range shown, as
/// rememberSaveable(range) starts them.
private struct LayerRangeSheet: ViewModifier {
    let range: LayerRange?
    let onFocus: (LayerRangeEditor) -> Void
    let onDismiss: () -> Void
    let onApply: (Double, Double) -> Void

    func body(content: Content) -> some View {
        // A small dialog of its own on a large window (OrcaSheet).
        content.orcaSheet(value: range, onDismissRequest: onDismiss, dialogWidth: OrcaDialogWidth.small) { range in
            LayerRangeContent(range: range, onFocus: onFocus, onApply: onApply)
                .id(range)
        }
    }
}

extension View {
    /// LayerRangeSheet while `range` is set.
    fileprivate func layerRangeSheet(
        range: LayerRange?,
        onFocus: @escaping (LayerRangeEditor) -> Void,
        onDismiss: @escaping () -> Void,
        onApply: @escaping (Double, Double) -> Void
    ) -> some View {
        modifier(LayerRangeSheet(range: range, onFocus: onFocus, onDismiss: onDismiss, onApply: onApply))
    }
}

/// The field of LayerRangeSheet that has the focus.
private enum LayerRangeField: Hashable { case bottom, top }

private struct LayerRangeContent: View {
    let range: LayerRange
    let onFocus: (LayerRangeEditor) -> Void
    let onApply: (Double, Double) -> Void
    @State private var bottom: String
    @State private var top: String
    @State private var invalid = false
    @FocusState private var focus: LayerRangeField?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(range: LayerRange, onFocus: @escaping (LayerRangeEditor) -> Void, onApply: @escaping (Double, Double) -> Void) {
        self.range = range
        self.onFocus = onFocus
        self.onApply = onApply
        _bottom = State(initialValue: formatHeight(range.bottom))
        _top = State(initialValue: formatHeight(range.top))
    }

    private func apply() {
        // LayerRangeEditor::get_value(): a field left as it was keeps its height;
        // one that is no height of zero or more says so and takes its height back.
        let from = bottom == formatHeight(range.bottom) ? range.bottom : layerRangeValue(bottom)
        let to = top == formatHeight(range.top) ? range.top : layerRangeValue(top)
        if from == nil { bottom = formatHeight(range.bottom) }
        if to == nil { top = formatHeight(range.top) }
        invalid = from == nil || to == nil
        if let from, let to { onApply(from, to) }
    }

    var body: some View {
        let colors = theme.colors
        // iOS: the column scrolls where the keyboard leaves it too little of the sheet.
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(SidebarStrings.objectMenuEditRange)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                    .padding(.vertical, 4)
                ForEach([true, false], id: \.self) { isBottom in
                    HStack(alignment: .center, spacing: 0) {
                        Text(isBottom ? SidebarStrings.objectRangeBottom : SidebarStrings.objectRangeTop)
                            .foregroundStyle(colors.text)
                            .font(theme.typography.body14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        OrcaTextField(
                            isBottom ? bottom : top,
                            onValueChange: { if isBottom { bottom = $0 } else { top = $0 } },
                            unit: SidebarStrings.objectRangeUnit
                        )
                        // KeyboardType.Decimal with ImeAction.Done: iOS's decimal pad has no Done key.
                        .orcaNumberKeyboard(.numbersAndPunctuation)
                        .submitLabel(.done)
                        .onSubmit(apply)
                        .focused($focus, equals: isBottom ? .bottom : .top)
                        .frame(width: 160)
                    }
                    .padding(.vertical, 6)
                }
                // show_error() of LayerRangeEditor::get_value(), which a phone shows under the fields.
                if invalid {
                    Text(catalog.translate("Invalid numeric."))
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body14)
                }
                OrcaButton(SidebarStrings.objectRangeApply, onClick: apply)
                    .orcaButtonFillsWidth()
                    .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        // LayerRangeEditor's wxEVT_SET_FOCUS: the 3D view shows this height's plane solid.
        .onChange(of: focus) {
            switch focus {
            case .bottom: onFocus(.minZ)
            case .top: onFocus(.maxZ)
            case nil: break
            }
        }
    }
}

/// The heights of a range as the desktop app writes them: two decimals.
private func formatHeight(_ value: Double) -> String { formatFixed(value, 2) }

/// LayerRangeEditor::get_value(): either decimal separator, "." for 0; null for no height of zero or more.
private func layerRangeValue(_ text: String) -> Double? {
    let value = text.replacingOccurrences(of: ",", with: ".")
    if value == "." { return 0.0 }
    return value.toDoubleOrNull().flatMap { $0 >= 0.0 ? $0 : nil }
}

/// The engine could not describe the flushing volumes; its message is shown as it is.
///
/// iOS's alert, shown while `message` is set; it writes the message in the
/// alert's own colour, where the Android version writes it in the error colour.
private struct FlushVolumesFailureDialog: ViewModifier {
    let message: String?
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate("Flushing volumes"), value: message) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { message in
            Text(message)
        }
    }
}

extension View {
    /// FlushVolumesFailureDialog while `message` is set.
    fileprivate func flushVolumesFailureDialog(message: String?, onDismiss: @escaping () -> Void) -> some View {
        modifier(FlushVolumesFailureDialog(message: message, onDismiss: onDismiss))
    }
}

/// ConfigsOverwriteConfirmDialog: the import met a preset that is already there.
/// Its buttons say what happens to that one, or to every one that follows.
///
/// iOS's alert, shown while `preset` is set, its four buttons under each other
/// as the Android dialog's column has them. An alert takes no tap outside it,
/// which is the Android dialog's `onDismiss`: one of the buttons answers it.
private struct ConfigsOverwriteConfirmDialog: ViewModifier {
    let preset: String?
    let onAnswer: (ConfigOverwriteAnswer) -> Void
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate("Overwrite config"), value: preset) { _ in
            Button(catalog.translate("Yes")) { onAnswer(.yes) }
            Button(catalog.translate("Yes to All")) { onAnswer(.yesToAll) }
            Button(catalog.translate("No")) { onAnswer(.no) }
            Button(catalog.translate("No to All")) { onAnswer(.noToAll) }
        } message: { preset in
            Text(catalog.format(OrcaText(msgid: "A config exists with the same name: %s. Do you want to overwrite it?", args: [preset])))
        }
    }
}

extension View {
    /// ConfigsOverwriteConfirmDialog while `preset` is set.
    fileprivate func configsOverwriteConfirmDialog(
        preset: String?,
        onAnswer: @escaping (ConfigOverwriteAnswer) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(ConfigsOverwriteConfirmDialog(preset: preset, onAnswer: onAnswer, onDismiss: onDismiss))
    }
}

/// What the import or the export did, as the desktop app reports it:
/// MainFrame::load_config_file()'s "Import result", which counts the [files]
/// picked, and ExportConfigsDialog::show_export_result().
///
/// iOS's alert, shown while `outcome` is set; it writes a failure in the
/// alert's own colour, where the Android version writes it in the error colour.
private struct ConfigTransferDialog: ViewModifier {
    let outcome: ConfigTransferOutcome?
    let exported: Bool
    let files: Int
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate(exported ? "Info" : "Import result"), value: outcome) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { outcome in
            Text(message(outcome))
        }
    }

    private func message(_ outcome: ConfigTransferOutcome) -> String {
        switch outcome {
        case .failure(let failure): return catalog.translate(failure.message)
        // An import that still waits for an answer shows no result.
        case .overwrite: return ""
        case .success:
            if exported { return catalog.translate("Export successful") }
            let imported = catalog.format(
                OrcaText(
                    msgid: "There is %d config imported. (Only non-system and compatible configs)",
                    args: [String(files)],
                    msgidPlural: "There are %d configs imported. (Only non-system and compatible configs)",
                    count: Int64(files)
                )
            )
            return imported + (files == 0 ? catalog.translate("\nHint: Make sure you have added the corresponding printer before importing the configs.") : "")
        }
    }
}

extension View {
    /// ConfigTransferDialog while `outcome` is set.
    fileprivate func configTransferDialog(outcome: ConfigTransferOutcome?, exported: Bool, files: Int, onDismiss: @escaping () -> Void) -> some View {
        modifier(ConfigTransferDialog(outcome: outcome, exported: exported, files: files, onDismiss: onDismiss))
    }
}

/// A line of the sidebar's footer: an icon and what it does.
private struct SidebarAction: View {
    let icon: OrcaIconName
    let text: String
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ icon: OrcaIconName, _ text: String, onClick: @escaping () -> Void) {
        self.icon = icon
        self.text = text
        self.onClick = onClick
    }

    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                OrcaIconView(icon, tint: theme.colors.textSide, size: theme.dimensions.icon)
                Text(text)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.body14)
                    .padding(.leading, 8)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
    }
}

/// The OBJ file of "Export toolpaths as OBJ" is written: its materials, the
/// colours of the toolpaths, are saved beside it under the [name] it gives them.
///
/// iOS's alert, shown while `name` is set, Skip its cancel button; as the
/// Android dialog, it takes no tap outside it.
private struct ToolpathMaterialsDialog: ViewModifier {
    let name: String?
    let onSave: () -> Void
    let onSkip: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate("Export toolpaths as OBJ"), value: name) { _ in
            Button(catalog.translate("Save"), action: onSave)
            Button(catalog.translate("Skip"), role: .cancel, action: onSkip)
        } message: { name in
            Text(CoreUIStrings.toolpathsMaterials(name))
        }
    }
}

extension View {
    /// ToolpathMaterialsDialog while `name` is set.
    fileprivate func toolpathMaterialsDialog(name: String?, onSave: @escaping () -> Void, onSkip: @escaping () -> Void) -> some View {
        modifier(ToolpathMaterialsDialog(name: name, onSave: onSave, onSkip: onSkip))
    }
}

/// The desktop app's File menu for the project: its quick-access Save and "Save Project as".
final class ProjectActions: @unchecked Sendable {
    let save: () -> Void
    let saveAs: () -> Void
    let new: () -> Void
    let open: () -> Void
    /// Android's share sheet for the project, written as "Save Project as" writes it.
    let share: () -> Void
    /// "Export plate sliced file" (all = false) and "Export all plate sliced file" of the Export menu.
    let exportSliced: (_ all: Bool) -> Void
    /// The File menu's "Export G-code" of the current plate.
    let exportGcode: () -> Void
    /// "Export all objects as one STL" (multi = false) or "as STLs", and their DRC kin.
    let exportMeshes: (_ format: MeshFormat, _ multi: Bool) -> Void
    /// "Export Generic 3MF".
    let exportGeneric: () -> Void
    /// "Export toolpaths as OBJ" of the Export menu; null while the preview shows no toolpaths.
    let exportToolpaths: (() -> Void)?
    /// A test of the Calibration menu, which starts a project of its own.
    let calibrate: (CalibrationParams) -> Void
    /// The flow ratio test of the Calibration menu, which starts a project of its own.
    let calibrateFlowRate: (FlowRateCalibration) -> Void
    /// What the dialogs of Input Shaping and Cornering read of the printer as they open.
    let describeCalibrationPrinter: @MainActor () async -> CalibrationPrinterOutcome

    init(
        save: @escaping () -> Void,
        saveAs: @escaping () -> Void,
        new: @escaping () -> Void,
        open: @escaping () -> Void,
        share: @escaping () -> Void = {},
        exportSliced: @escaping (_ all: Bool) -> Void = { _ in },
        exportGcode: @escaping () -> Void = {},
        exportMeshes: @escaping (_ format: MeshFormat, _ multi: Bool) -> Void = { _, _ in },
        exportGeneric: @escaping () -> Void = {},
        exportToolpaths: (() -> Void)? = nil,
        calibrate: @escaping (CalibrationParams) -> Void = { _ in },
        calibrateFlowRate: @escaping (FlowRateCalibration) -> Void = { _ in },
        describeCalibrationPrinter: @escaping @MainActor () async -> CalibrationPrinterOutcome = {
            .failure(CalibrationPrinterOutcome.Failure(message: ""))
        }
    ) {
        self.save = save
        self.saveAs = saveAs
        self.new = new
        self.open = open
        self.share = share
        self.exportSliced = exportSliced
        self.exportGcode = exportGcode
        self.exportMeshes = exportMeshes
        self.exportGeneric = exportGeneric
        self.exportToolpaths = exportToolpaths
        self.calibrate = calibrate
        self.calibrateFlowRate = calibrateFlowRate
        self.describeCalibrationPrinter = describeCalibrationPrinter
    }

    static let none = ProjectActions(save: {}, saveAs: {}, new: {}, open: {})
}

/// The project the plate is, named as the desktop app's title bar names it
/// ("Untitled" until it has a name), with the Save button of its quick-access
/// bar, the Calibration menu of its top bar, and its File menu under the arrow.
///
/// The menus are iOS's, which their buttons open.
private struct ProjectTitle: View {
    let name: String?
    let dirty: Bool
    let canSave: Bool
    let actions: ProjectActions
    let canExportSliced: Bool
    let canExportAllSliced: Bool
    let canExportModel: Bool
    /// Kotlin's default is canSave.
    let canStartProject: Bool?
    /// BBLTopbar::EnableUndoRedoItems(): the Calibration button works on the Prepare tab alone.
    let prepareShown: Bool
    /// Plater::is_view3D_shown(), which every item of the Calibration menu wants.
    let view3DShown: Bool
    /// The dialogs the Calibration menu opens, which stand outside the sidebar's list.
    let calibration: CalibrationSheetState
    /// GUI_App::open_speed_dial(): the File menu's "Open Speed Dial" (MainFrame's File menu on a Mac); null for none.
    let onOpenSpeedDial: (() -> Void)?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.openURL) private var openURL

    init(
        name: String?,
        dirty: Bool,
        canSave: Bool,
        actions: ProjectActions,
        canExportSliced: Bool = false,
        canExportAllSliced: Bool = false,
        canExportModel: Bool = false,
        canStartProject: Bool? = nil,
        prepareShown: Bool = true,
        view3DShown: Bool = true,
        calibration: CalibrationSheetState = CalibrationSheetState(),
        onOpenSpeedDial: (() -> Void)? = nil
    ) {
        self.name = name
        self.dirty = dirty
        self.canSave = canSave
        self.actions = actions
        self.canExportSliced = canExportSliced
        self.canExportAllSliced = canExportAllSliced
        self.canExportModel = canExportModel
        self.canStartProject = canStartProject
        self.prepareShown = prepareShown
        self.view3DShown = view3DShown
        self.calibration = calibration
        self.onOpenSpeedDial = onOpenSpeedDial
    }

    var body: some View {
        let canStartProject = self.canStartProject ?? canSave
        // Plater::priv::update_title_dirty_status()
        let title = (dirty ? "*" : "") + (name ?? catalog.translate("Untitled"))
        OrcaSidebarTitle(title, icon: .openProject) {
            // MainFrame::can_save(): a project with changes to save.
            OrcaIconButton(.save, contentDescription: catalog.translate("Save Project"), onClick: actions.save, enabled: canSave && dirty)
            IconMenuButton(.calibSf, contentDescription: catalog.translate("Calibration"), enabled: prepareShown) {
                CalibrationMenuItems(
                    enabled: canStartProject,
                    view3D: view3DShown,
                    onTemperature: { calibration.temperature = true },
                    onRange: { calibration.rangeTest = $0 },
                    onPressureAdvance: { calibration.pressureAdvance = true },
                    onFlowRate: { calibration.flowRate = true },
                    onPrinterTest: { calibration.printerTest = $0 },
                    openURL: openURL,
                    catalog: catalog
                )
            }
            IconMenuButton(.dropDown, contentDescription: catalog.translate("File")) {
                fileMenu(canStartProject: canStartProject)
            }
        }
    }

    @OrcaMenuBuilder
    private func fileMenu(canStartProject: Bool) -> [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("New Project"), onClick: actions.new, enabled: canStartProject)
        OrcaMenuItem(catalog.translate("Open Project") + "…", onClick: actions.open, enabled: canStartProject)
        OrcaMenuSeparator()
        OrcaMenuItem(catalog.translate("Save Project as"), onClick: actions.saveAs, enabled: canSave)
        OrcaMenuItem(CoreUIStrings.shareProject, onClick: actions.share, enabled: canSave)
        // MainFrame's Export menu.
        OrcaMenuSeparator()
        for (label, format, multi) in meshExports {
            OrcaMenuItem(catalog.translate(label) + "…", onClick: { actions.exportMeshes(format, multi) }, enabled: canExportModel)
        }
        OrcaMenuItem(catalog.translate("Export Generic 3MF") + "…", onClick: actions.exportGeneric, enabled: canExportModel)
        OrcaMenuItem(catalog.translate("Export plate sliced file") + "…", onClick: { actions.exportSliced(false) }, enabled: canExportSliced)
        OrcaMenuItem(catalog.translate("Export all plate sliced file") + "…", onClick: { actions.exportSliced(true) }, enabled: canExportAllSliced)
        // MainFrame::can_export_gcode(): the plate's G-code is ready for print.
        OrcaMenuItem(catalog.translate("Export G-code") + "…", onClick: actions.exportGcode, enabled: canExportSliced)
        OrcaMenuItem(
            catalog.translate("Export toolpaths as OBJ") + "…",
            onClick: { actions.exportToolpaths?() },
            enabled: actions.exportToolpaths != nil
        )
        // MainFrame's File menu on a Mac: a separator, then "Open Speed Dial".
        if let onOpenSpeedDial {
            OrcaMenuSeparator()
            OrcaMenuItem(catalog.translate("Open Speed Dial"), onClick: onOpenSpeedDial)
        }
    }
}

/// The Export menu's meshes: the label, the format, and a file each.
private let meshExports: [(String, MeshFormat, Bool)] = [
    ("Export all objects as one STL", .stl, false),
    ("Export all objects as STLs", .stl, true),
    ("Export all objects as one DRC", .drc, false),
    ("Export all objects as DRCs", .drc, true),
]

/// The Calibration menu's dialogs (MainFrame::run_calibration()), which the
/// menu and the Speed Dial's calibration commands open (CalibrationSheetState.open).
@MainActor
@Observable
final class CalibrationSheetState {
    var temperature = false
    var rangeTest: RangeTest?
    var pressureAdvance = false
    var flowRate = false
    var printerTest: PrinterTest?

    /// CalibKind's dialog, as the menu's item of it opens it.
    func open(_ kind: CalibrationKind) {
        switch kind {
        case .temperature: temperature = true
        case .maxVolumetric: rangeTest = .maxFlowrate
        case .pressureAdvance: pressureAdvance = true
        case .flowRatio: flowRate = true
        case .retraction: rangeTest = .retraction
        case .cornering: printerTest = .cornering
        case .inputShapingFrequency: printerTest = .inputShapingFrequency
        case .inputShapingDamping: printerTest = .inputShapingDamping
        case .vfa: rangeTest = .vfa
        }
    }
}

/// The dialogs `calibration` has open, each starting its test's project through `actions`.
///
/// iOS: the dialogs of the tests are sheets, and the message of a printer they
/// cannot read is iOS's alert.
private struct CalibrationSheets: ViewModifier {
    let calibration: CalibrationSheetState
    let actions: ProjectActions
    @State private var calibrationPrinter: CalibrationPrinterOutcome?
    // is_belt_printer_selected() as the temperature and PA dialogs show (on_show()).
    @State private var beltPrinter = false

    func body(content: Content) -> some View {
        // var pressureAdvanceChoice by CalibrationDialogs::pressureAdvance, read here so that a choice redraws the sheet.
        let pressureAdvanceChoice = CalibrationDialogs.pressureAdvance
        let flowRateChoice = CalibrationDialogs.flowRate
        let asksForBelt = calibration.temperature || calibration.pressureAdvance
        content
            .task(id: asksForBelt) {
                if !asksForBelt { return }
                let outcome = await actions.describeCalibrationPrinter()
                if Task.isCancelled { return }
                beltPrinter = if case .success(let success) = outcome { success.printer.beltPrinter } else { false }
            }
            .temperatureCalibrationSheet(
                isPresented: calibration.temperature,
                onDismiss: { calibration.temperature = false },
                onStart: { params in
                    calibration.temperature = false
                    actions.calibrate(params)
                },
                belt: beltPrinter
            )
            .pressureAdvanceSheet(
                isPresented: calibration.pressureAdvance,
                choice: pressureAdvanceChoice,
                onChoice: { CalibrationDialogs.pressureAdvance = $0 },
                onDismiss: { calibration.pressureAdvance = false },
                onStart: { params in
                    calibration.pressureAdvance = false
                    actions.calibrate(params)
                },
                belt: beltPrinter
            )
            .flowRateSheet(
                isPresented: calibration.flowRate,
                choice: flowRateChoice,
                onChoice: { CalibrationDialogs.flowRate = $0 },
                onDismiss: { calibration.flowRate = false },
                onStart: { test in
                    calibration.flowRate = false
                    actions.calibrateFlowRate(test)
                }
            )
            .modifier(PrinterTestDialogs(test: calibration.printerTest, printer: $calibrationPrinter, actions: actions, onClose: closePrinterTest))
            .rangeCalibrationSheet(
                test: calibration.rangeTest,
                onDismiss: { calibration.rangeTest = nil },
                onStart: { params in
                    calibration.rangeTest = nil
                    actions.calibrate(params)
                }
            )
    }

    private func closePrinterTest() {
        calibration.printerTest = nil
        calibrationPrinter = nil
    }
}

/// The dialogs of Input Shaping and Cornering, once they read the printer:
/// the test's sheet, or iOS's alert of why the printer could not be read.
private struct PrinterTestDialogs: ViewModifier {
    let test: PrinterTest?
    @Binding var printer: CalibrationPrinterOutcome?
    let actions: ProjectActions
    let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        let failure: String? = if test != nil, case .failure(let failure)? = printer { failure.message } else { nil }
        let read: CalibrationPrinter? = if test != nil, case .success(let success)? = printer { success.printer } else { nil }
        let start = { (params: CalibrationParams) in
            onClose()
            actions.calibrate(params)
        }
        content
            .task(id: test) {
                if test == nil { return }
                let outcome = await actions.describeCalibrationPrinter()
                if Task.isCancelled { return }
                printer = outcome
            }
            .dialogAlert("", value: failure) { _ in
                Button(catalog.translate("OK"), action: onClose)
            } message: { message in
                Text(message)
            }
            .inputShapingFrequencySheet(printer: test == .inputShapingFrequency ? read : nil, onDismiss: onClose, onStart: start)
            .inputShapingDampingSheet(printer: test == .inputShapingDamping ? read : nil, onDismiss: onClose, onStart: start)
            .corneringSheet(printer: test == .cornering ? read : nil, onDismiss: onClose, onStart: start)
    }
}

/// The filaments of the plate, as the sidebar changes them.
final class FilamentActions: @unchecked Sendable {
    let add: () -> Void
    let remove: (Int) -> Void
    let select: (Int, ProfileId) -> Void
    /// PlaterPresetComboBox::sync_colour_config(): the slot's colours, fading when the flag is set.
    let setColor: (_ index: Int, _ colors: [String], _ gradient: Bool) -> Void
    /// "Merge with": the slot leaves, and the other one takes its objects.
    let merge: (_ index: Int, _ into: Int) -> Void
    /// "Edit": the filament tab edits the slot.
    let edit: (Int) -> Void
    /// WipingDialog: the flushing volumes of the plate, read when its sheet opens.
    let describeFlushVolumes: @MainActor () async -> FlushVolumesOutcome
    let setFlushVolumes: (_ matrix: [Double], _ multipliers: [Double]) -> Void
    /// MixedFilamentDialog's OK: a new mix, or the mix of a mixed slot.
    let addMixed: (MixedFilament) -> Void
    let editMixed: (_ slot: Int, MixedFilament) -> Void
    /// Sidebar::remove_all_mixed_filaments() after its question.
    let removeAllMixed: () -> Void
    /// The dialog's preview, OK state and recommendations.
    let previewMixed: @MainActor (MixedFilament) async -> MixedFilamentPreview?
    /// "Decompose Color": ColorDecomposeDialog's results for a slot and a type, and its OK.
    let decomposition: @MainActor (_ slot: Int, _ preferredType: String) async -> ColorDecomposition?
    let decompose: (ColorDecomposeResult) -> Void
    /// The swatch's FilamentPickerDialog: the official colours of a slot's filament; null leaves ColorPickerDialog.
    let colorCodes: @MainActor (_ index: Int) async -> FilamentColorCodes?
    /// confirm_create_decompose_missing_components()'s "Don't show again": whether it is ticked, and ticking it.
    let decomposeTipOff: () -> Bool
    let turnDecomposeTipOff: () -> Void

    init(
        add: @escaping () -> Void,
        remove: @escaping (Int) -> Void,
        select: @escaping (Int, ProfileId) -> Void,
        setColor: @escaping (_ index: Int, _ colors: [String], _ gradient: Bool) -> Void,
        merge: @escaping (_ index: Int, _ into: Int) -> Void = { _, _ in },
        edit: @escaping (Int) -> Void = { _ in },
        describeFlushVolumes: @escaping @MainActor () async -> FlushVolumesOutcome = { .failure(FlushVolumesOutcome.Failure(message: "")) },
        setFlushVolumes: @escaping (_ matrix: [Double], _ multipliers: [Double]) -> Void = { _, _ in },
        addMixed: @escaping (MixedFilament) -> Void = { _ in },
        editMixed: @escaping (_ slot: Int, MixedFilament) -> Void = { _, _ in },
        removeAllMixed: @escaping () -> Void = {},
        previewMixed: @escaping @MainActor (MixedFilament) async -> MixedFilamentPreview? = { _ in nil },
        decomposition: @escaping @MainActor (_ slot: Int, _ preferredType: String) async -> ColorDecomposition? = { _, _ in nil },
        decompose: @escaping (ColorDecomposeResult) -> Void = { _ in },
        colorCodes: @escaping @MainActor (_ index: Int) async -> FilamentColorCodes? = { _ in nil },
        decomposeTipOff: @escaping () -> Bool = { false },
        turnDecomposeTipOff: @escaping () -> Void = {}
    ) {
        self.add = add
        self.remove = remove
        self.select = select
        self.setColor = setColor
        self.merge = merge
        self.edit = edit
        self.describeFlushVolumes = describeFlushVolumes
        self.setFlushVolumes = setFlushVolumes
        self.addMixed = addMixed
        self.editMixed = editMixed
        self.removeAllMixed = removeAllMixed
        self.previewMixed = previewMixed
        self.decomposition = decomposition
        self.decompose = decompose
        self.colorCodes = colorCodes
        self.decomposeTipOff = decomposeTipOff
        self.turnDecomposeTipOff = turnDecomposeTipOff
    }

    static let none = FilamentActions(add: {}, remove: { _ in }, select: { _, _ in }, setColor: { _, _, _ in })
}

/// The edit button of a slot with several materials and its menu
/// (MenuFactory::create_filament_action_menu()): "Edit", "Merge with" the other
/// slots, each by its preset's name and colour, "Decompose Color" with two
/// physical filaments or more, and "Delete" last, apart.
///
/// The menu is iOS's, which the button opens.
private struct FilamentSlotMenu: View {
    let slot: Int
    let labels: [String]
    let colors: [Color]
    let enabled: Bool
    let onEdit: () -> Void
    let onMerge: (Int) -> Void
    let onDecompose: () -> Void
    let onDelete: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        IconMenuButton(.menuFilament, contentDescription: catalog.translate("Click to edit preset"), enabled: enabled) {
            OrcaMenuItem(catalog.translate("Edit"), onClick: onEdit)
            OrcaSubmenu(catalog.translate("Merge with"), enabled: labels.count > 1) {
                for (other, label) in labels.enumerated() {
                    if other != slot {
                        OrcaMenuItem(
                            label.ifEmpty(catalog.format(OrcaText(msgid: "Filament %d", args: [String(other + 1)]))),
                            onClick: { onMerge(other) },
                            leading: .filamentSlot(other + 1, colors[other])
                        )
                    }
                }
            }
            OrcaMenuItem(catalog.translate("Decompose Color"), onClick: onDecompose, enabled: labels.count >= 2)
            OrcaMenuItem(catalog.translate("Delete"), onClick: onDelete)
        }
    }
}

/// The colour of a filament slot, as project_config keeps it; `colors` is
/// OrcaTheme.colors, which a composable reads and a function is given.
func slotColor(_ presets: Presets?, _ state: SidebarUiState, _ index: Int, colors: OrcaColors) -> Color {
    let color: Color? = presets?.filamentColors.getOrNull(index).flatMap(parseFilamentColor)
    // The plate is drawn with the colour of the first filament, which the
    // engine reports with its description.
    let plate = state.filamentColor.map { Color(.sRGB, red: Double($0.red), green: Double($0.green), blue: Double($0.blue), opacity: Double($0.alpha)) }
    return color ?? (index == 0 ? plate : nil) ?? colors.accent
}

/// "#RRGGBB" as OrcaSlicer writes a colour.
private func parseFilamentColor(_ value: String) -> Color? {
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    if hex.utf16.count < 6 { return nil }
    guard let rgb = Int64(hex.take(6), radix: 16) else { return nil }
    return Color(.sRGB, red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, opacity: 1)
}

/// The type of the documents "Export as one STL/DRC" writes: any file, so the
/// document provider keeps the extension the suggested name has.
private let meshMimeType = "application/octet-stream"

/// The media type of a 3MF project.
private let projectMimeType = "model/3mf"

/// The G-code the File menu exports.
private let gcodeMimeType = "text/x-gcode"

/// The OBJ file of "Export toolpaths as OBJ" and its materials.
private let objMimeType = "model/obj"
private let materialsMimeType = "model/mtl"

/// Which Setup Wizard page a preset list opens: its printers or its filaments;
/// or Help's "Setup Wizard" (GUI_App::ShowUserGuide()), the whole guide.
public enum PresetWizardPage: Hashable, Sendable, CaseIterable { case printers, filaments, guide }

/// OrcaSlicer's sidebar: printer, nozzle, material, and process of the plate,
/// each chosen from the lists of OrcaSlicer's preset combo boxes. It is shared
/// by Prepare and Preview, so the app shell places it; [createViewModel] builds
/// its view model from the app's dependencies. [onOpenWizard] opens the Setup
/// Wizard, and [onOpenAbout] the About page, which OrcaSlicer keeps in its Help menu.
///
/// iOS: the app keeps `viewModel`, as the Android activity's ViewModelStore
/// keeps the one createViewModel builds: SwiftUI lets the views of a hidden
/// sidebar go, with their state, and the view model outlives them. Android's
/// document launchers are iOS's document picker and, for CreateDocument, its
/// export of an empty document the app then writes; the share sheet is iOS's.
public struct PlateSidebar: View {
    private let viewModel: SidebarViewModel
    private let onOpenWizard: (PresetWizardPage) -> Void
    private let onOpenSettings: (PresetKind) -> Void
    private let onOpenSetting: (SearchOption) -> Void
    private let onOpenAbout: () -> Void
    private let onOpenPreferences: () -> Void
    private let onOpenTroubleshoot: () -> Void
    private let onShowCanvas: () -> Void
    private let onShowPrepare: () -> Void
    private let onOpenObjectTable: (SettingsItem?) -> Void
    private let prepareShown: Bool
    private let view3DShown: Bool
    private let onOpenNetworkTest: () -> Void
    private let createPrinterPending: Bool
    private let onCreatePrinterTaken: () -> Void
    private let onOpenSpeedDial: (() -> Void)?
    // rememberSaveable keeps strings, which a Bundle holds; @State keeps the values.
    @State private var meshExport: (mesh: ScenePath, format: MeshFormat)?
    @State private var replacingAll: PlateInstanceId?
    @State private var replacingPlate: Int?
    @State private var loadingPart: (mesh: ScenePath, type: VolumeType)?
    @State private var replacing: (copy: PlateInstanceId, volume: Int)?
    @State private var exportingAll = false
    @State private var nameError: String?
    @State private var meshesFormat = MeshFormat.stl
    @State private var meshesFromSelection = false
    @State private var toolpathsExported: Bool?
    @State private var materials: ExportToolpathsUseCase.Materials?
    @State private var exporting = false
    @State private var exportChoice: (kind: ConfigExportKind, names: [String])?
    @State private var presetBundlesOpen = false
    /// The launch of a document launcher that waits for its picker (DocumentLaunchers.swift).
    @State private var documentLaunch: DocumentLaunch?
    /// rememberCoroutineScope()
    @State private var shareScope = ViewScope()
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.toolpathsExport) private var toolpathsExport

    public init(
        viewModel: SidebarViewModel,
        onOpenWizard: @escaping (PresetWizardPage) -> Void,
        onOpenSettings: @escaping (PresetKind) -> Void,
        onOpenSetting: @escaping (SearchOption) -> Void = { _ in },
        onOpenAbout: @escaping () -> Void,
        /// OrcaSlicer's Preferences, which its top menu opens.
        onOpenPreferences: @escaping () -> Void = {},
        /// The Troubleshoot Center of OrcaSlicer's Help menu (GUI_App::troubleshoot()).
        onOpenTroubleshoot: @escaping () -> Void = {},
        /// A tool of the canvas opened from the sidebar: a drawer over the canvas gets out of its way.
        onShowCanvas: @escaping () -> Void = {},
        /// A calibration starts its project: the 3D view shows it (Plater::new_project selects tp3DEditor).
        onShowPrepare: @escaping () -> Void = {},
        /// Plater::PopupObjectTable(): the Parameter Table, on the row of the item or on none.
        onOpenObjectTable: @escaping (SettingsItem?) -> Void = { _ in },
        /// The Prepare tab shows, and on it the 3D view rather than the assembly view, which the Calibration menu wants.
        prepareShown: Bool = true,
        view3DShown: Bool = true,
        /// Help's "Open Network Test" (NetworkTestDialog).
        onOpenNetworkTest: @escaping () -> Void = {},
        /// The Setup Wizard's "Create" asked for CreatePrinterPresetDialog
        /// (Sidebar::create_printer_preset()), which opens once the sidebar shows
        /// and [onCreatePrinterTaken] is told.
        createPrinterPending: Bool = false,
        onCreatePrinterTaken: @escaping () -> Void = {},
        /// GUI_App::open_speed_dial(), which the top menu's and the File menu's "Open Speed Dial" run; null for none.
        onOpenSpeedDial: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onOpenWizard = onOpenWizard
        self.onOpenSettings = onOpenSettings
        self.onOpenSetting = onOpenSetting
        self.onOpenAbout = onOpenAbout
        self.onOpenPreferences = onOpenPreferences
        self.onOpenTroubleshoot = onOpenTroubleshoot
        self.onShowCanvas = onShowCanvas
        self.onShowPrepare = onShowPrepare
        self.onOpenObjectTable = onOpenObjectTable
        self.prepareShown = prepareShown
        self.view3DShown = view3DShown
        self.onOpenNetworkTest = onOpenNetworkTest
        self.createPrinterPending = createPrinterPending
        self.onCreatePrinterTaken = onCreatePrinterTaken
        self.onOpenSpeedDial = onOpenSpeedDial
    }

    public var body: some View {
        let state = viewModel.state
        let canvas = viewModel.canvas
        PlateSidebarContent(
            state: state,
            onChoose: { viewModel.choose($0) },
            onChooseScope: { viewModel.chooseSettingsScope($0) },
            onChooseBedType: { viewModel.chooseBedType($0) },
            extruderCards: ExtruderCardActions(
                onDiameter: { viewModel.chooseExtruderDiameter($0, $1) },
                onFlow: { viewModel.chooseNozzleVolumeType($0, $1) },
                onAmsCount: { viewModel.setAmsCount($0, $1, $2) }
            ),
            objectList: objectListActions(),
            onOpenWizard: onOpenWizard,
            onOpenSettings: onOpenSettings,
            onOpenSetting: onOpenSetting,
            searchCatalog: { await viewModel.searchCatalog() },
            onOpenAbout: onOpenAbout,
            onOpenPreferences: onOpenPreferences,
            onOpenTroubleshoot: onOpenTroubleshoot,
            onOpenPresetBundles: { presetBundlesOpen = true },
            onOpenObjectTable: onOpenObjectTable,
            autoArrange: canvas.autoArrange,
            onImportConfig: { configPicker.launch() },
            onExportConfig: { exporting = true },
            settings: settingsActions(),
            presetChange: PresetChangeActions(
                resolve: { viewModel.resolvePresetChange($0, $1) },
                save: { viewModel.savePresetChange($0, $1) },
                cancel: { viewModel.cancelPresetChange() }
            ),
            filaments: filamentActions(),
            comparison: PresetComparisonActions(
                compare: { await viewModel.comparePresets($0, $1, $2) },
                transfer: { viewModel.transferPresetOptions($0) }
            ),
            printers: customPrinterActions(),
            network: networkPrinterActions(),
            project: projectActions(),
            prepareShown: prepareShown,
            view3DShown: view3DShown,
            onOpenNetworkTest: onOpenNetworkTest,
            filamentsPreferredCount: viewModel.filamentsPreferredCount,
            onOpenSpeedDial: onOpenSpeedDial
        )
        .onChange(of: createPrinterPending, initial: true) {
            if createPrinterPending {
                viewModel.openCreatePrinter()
                onCreatePrinterTaken()
            }
        }
        // Plater::export_gcode() and export_gcode_3mf(): a template that could not name the file shows its error.
        .nameErrorDialog(message: nameError, onDismiss: { nameError = nil })
        .toolpathMaterialsDialog(
            name: materials?.name,
            onSave: { if let waiting = materials { materialsPicker.launch(waiting.name) } },
            onSkip: {
                guard let waiting = materials else { return }
                materials = nil
                shareScope.launch { _ = await viewModel.saveToolpathMaterials(waiting, nil) }
            }
        )
        .exportResultDialog(
            title: catalog.translate("Export toolpaths as OBJ"),
            written: toolpathsExported,
            success: CoreUIStrings.toolpathsExported,
            onDismiss: { toolpathsExported = nil }
        )
        // The top menu's Preset Bundle (GUI_App::open_presetbundledialog()).
        .presetBundleDialog(
            isPresented: presetBundlesOpen,
            load: { await viewModel.listPresetBundles() },
            delete: { await viewModel.deletePresetBundle($0) },
            onDismiss: { presetBundlesOpen = false }
        )
        // The dialog picks what to export; the folder is asked for after its OK.
        .exportConfigsDialog(
            isPresented: exporting,
            loadOptions: { await viewModel.configExportOptions($0) },
            onExport: { kind, names in
                exporting = false
                exportChoice = (kind, names)
                folderPicker.launch()
            },
            onDismiss: { exporting = false }
        )
        .configsOverwriteConfirmDialog(
            preset: viewModel.configOverwrite,
            onAnswer: { viewModel.answerOverwrite($0) },
            onDismiss: { viewModel.cancelOverwrite() }
        )
        .configTransferDialog(
            outcome: viewModel.configTransfer,
            exported: viewModel.configExported,
            files: viewModel.configImportFiles,
            onDismiss: { viewModel.dismissConfigTransfer() }
        )
        .documentLaunches($documentLaunch)
    }

    /// rememberLauncherForActivityResult(contract) { result -> }, whose launches the view shows.
    private func launcher(_ contract: DocumentContract, onResult: @escaping ([ExternalDocumentReference]) -> Void) -> DocumentLauncher {
        DocumentLauncher(contract: contract, launches: $documentLaunch, onResult: onResult)
    }

    // "Export as one STL/DRC" and "Replace 3D file": the object waits for the
    // document the user picks, as the desktop app waits for its file dialog.
    private var meshExportPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: meshMimeType)) { uris in
            let target = meshExport
            meshExport = nil
            if let uri = uris.first, let target { viewModel.exportMesh(target.mesh, target.format, uri) }
        }
    }

    private var replacementFolderPicker: DocumentLauncher {
        launcher(.openDocumentTree) { uris in
            let target = replacingAll
            replacingAll = nil
            if let uri = uris.first, let target { viewModel.replaceAllVolumes(target, uri) }
        }
    }

    private var selectionFolderPicker: DocumentLauncher {
        launcher(.openDocumentTree) { uris in
            if let uri = uris.first { viewModel.replaceAllInSelection(uri) }
        }
    }

    // The plate menu's "Replace all with 3D files" (Plater::priv::replace_all_with_stl of a plate item).
    private var plateFolderPicker: DocumentLauncher {
        launcher(.openDocumentTree) { uris in
            let index = replacingPlate
            replacingPlate = nil
            if let uri = uris.first, let index { viewModel.replaceAllOnPlate(index, uri) }
        }
    }

    // ObjectList::load_subobject()'s file dialog (GUI_App::import_model), which takes several files at once.
    private var partPicker: DocumentLauncher {
        launcher(.openMultipleDocuments) { uris in
            let target = loadingPart
            loadingPart = nil
            if !uris.isEmpty, let target { viewModel.loadPart(target.mesh, target.type, uris) }
        }
    }

    private var replacementPicker: DocumentLauncher {
        launcher(.openDocument) { uris in
            let target = replacing
            replacing = nil
            if let uri = uris.first, let target { viewModel.replaceVolume(target.copy, target.volume, uri) }
        }
    }

    // "Save Project as" asks for the document; "Save Project" does too until
    // the project has one (Plater::save_project with saveAs).
    private var projectPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: projectMimeType)) { uris in
            if let uri = uris.first { viewModel.saveProject(uri) }
        }
    }

    private var untitled: String { catalog.translate("Untitled") }

    private func saveProjectAs() { projectPicker.launch(viewModel.projectFileName(untitled)) }

    private func shareProject() {
        let name = viewModel.state.projectName ?? untitled
        shareScope.launch {
            if let document = await viewModel.shareProject(name) {
                #if canImport(UIKit)
                shareDocument(document, mimeType: projectMimeType)
                #endif
            }
        }
    }

    // Plater::export_gcode_3mf()'s file dialog ("Save Sliced file as:"), for the current plate or all.
    private var slicedPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: projectMimeType)) { uris in
            if let uri = uris.first { viewModel.exportSliced(uri, exportingAll) }
        }
    }

    private var gcodePicker: DocumentLauncher {
        launcher(.createDocument(mimeType: gcodeMimeType)) { uris in
            if let uri = uris.first { viewModel.exportGcode(uri) }
        }
    }

    private func exportGcode() {
        if let error = viewModel.gcodeNameError() { nameError = error } else { gcodePicker.launch(viewModel.gcodeName()) }
    }

    private func exportSliced(_ all: Bool) {
        if let error = viewModel.slicedNameError() {
            nameError = error
        } else {
            exportingAll = all
            slicedPicker.launch(viewModel.slicedName() ?? ((viewModel.state.projectName ?? untitled) + ".gcode.3mf"))
        }
    }

    // Plater::export_stl()'s file dialog for every object merged, or its folder dialog for a file each.
    private var meshesPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: meshMimeType)) { uris in
            if let uri = uris.first { viewModel.exportAllMeshes(meshesFormat, uri, selection: meshesFromSelection) }
        }
    }

    private var meshesFolderPicker: DocumentLauncher {
        launcher(.openDocumentTree) { uris in
            if let uri = uris.first { viewModel.exportEachMesh(meshesFormat, uri, selection: meshesFromSelection) }
        }
    }

    private func exportMeshes(_ format: MeshFormat, _ multi: Bool) {
        meshesFormat = format
        meshesFromSelection = false
        if multi { meshesFolderPicker.launch() } else { meshesPicker.launch(viewModel.allMeshesName(format, untitled)) }
    }

    // The multi-selection menu's "Export as one STL" and "Export as STLs", into the same pickers.
    private func exportSelection(_ format: MeshFormat, _ multi: Bool) {
        meshesFormat = format
        meshesFromSelection = true
        if multi { meshesFolderPicker.launch() } else { meshesPicker.launch(viewModel.allMeshesName(format, untitled)) }
    }

    // Plater::export_core_3mf(): get_export_file(FT_3MF), named after the project.
    private var genericPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: projectMimeType)) { uris in
            if let uri = uris.first { viewModel.exportGeneric(uri) }
        }
    }

    private func exportGeneric() { genericPicker.launch(viewModel.projectFileName(untitled)) }

    // "Export toolpaths as OBJ": the preview's toolpaths go into the OBJ file
    // the user picks, and their materials into a second document beside it,
    // as a phone's picker grants the one document picked.
    private var materialsPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: materialsMimeType)) { uris in
            guard let waiting = materials else { return }
            materials = nil
            shareScope.launch {
                toolpathsExported = await viewModel.saveToolpathMaterials(waiting, uris.first)
            }
        }
    }

    private var toolpathsPicker: DocumentLauncher {
        launcher(.createDocument(mimeType: objMimeType)) { uris in
            let write = toolpathsExport.wrappedValue
            if let uri = uris.first, let write {
                shareScope.launch {
                    let written = await viewModel.exportToolpaths(uri, untitled, write)
                    if written == nil { toolpathsExported = false } else { materials = written }
                }
            }
        }
    }

    // Open Project's file dialog (GUI_App::load_project).
    private var openPicker: DocumentLauncher {
        launcher(.openDocument) { uris in
            if let uri = uris.first { viewModel.openProject(uri) }
        }
    }

    // The plate menu's Add Models (Plater::add_file), whose file dialog takes several files at once.
    private var modelPicker: DocumentLauncher {
        launcher(.openMultipleDocuments) { uris in
            if !uris.isEmpty { viewModel.addModels(uris) }
        }
    }

    // Import Configs takes a document, Export Preset Bundle a folder.
    // The file dialog of the desktop app takes several files at once.
    private var configPicker: DocumentLauncher {
        launcher(.openMultipleDocuments) { uris in
            if !uris.isEmpty { viewModel.importConfig(uris) }
        }
    }

    private var folderPicker: DocumentLauncher {
        launcher(.openDocumentTree) { uris in
            let chosen = exportChoice
            if let uri = uris.first, let chosen { viewModel.exportConfigs(chosen.kind, chosen.names, uri) }
            exportChoice = nil
        }
    }

    /// The object list's actions of PlateSidebarContent, in ObjectListActions' order.
    private func objectListActions() -> ObjectListActions {
        let viewModel = self.viewModel
        let onShowCanvas = self.onShowCanvas
        return ObjectListActions(
            selection: viewModel.selectionActions(
                openSettings: {},
                replaceAll: { if viewModel.toolsClosedForReplace() { selectionFolderPicker.launch() } },
                export: { exportSelection($0, $1) }
            ),
            volumes: viewModel.volumesActions(
                openSettings: {},
                replaceAll: { if viewModel.toolsClosedForReplace() { selectionFolderPicker.launch() } }
            ),
            select: { viewModel.chooseSettingsTarget($0, add: $1) },
            selectAlone: { viewModel.chooseSettingsTarget($0, add: false) },
            selectSettings: { viewModel.openSettingsOf($0) },
            setPrintable: { viewModel.setObjectPrintable($0, $1) },
            setAutoDrop: { viewModel.setObjectAutoDrop($0, $1) },
            setWholeObjectAutoDrop: { viewModel.setWholeObjectAutoDrop($0, $1) },
            addInstance: { viewModel.addInstance($0) },
            removeInstance: { viewModel.removeInstance($0) },
            setNumberOfInstances: { viewModel.setInstances($0, $1) },
            removeCopy: { viewModel.removeObjectCopy($0) },
            fillBed: { viewModel.fillBed($0) },
            setAsIndividual: { viewModel.setAsIndividual($0, $1) },
            setAsIndividualOver: { viewModel.setAsIndividualOver($0) },
            clone: { viewModel.clone($0, $1, $2) },
            copyObjects: { viewModel.copyObjects($0, $1) },
            copyVolumes: { viewModel.copyVolumes($0, $1, $2) },
            paste: { viewModel.paste($0) },
            manipulate: { viewModel.manipulate($0, $1) },
            rename: { viewModel.rename($0, $1) },
            renamePart: { viewModel.renamePart($0, $1) },
            editObject: { viewModel.editObject($0, $1, $2) },
            addPart: { viewModel.addPart($0, $1, $2, $3) },
            loadPart: { mesh, type in
                loadingPart = (mesh, type)
                partPicker.launch()
            },
            removePart: { viewModel.removePart($0) },
            selectPart: { viewModel.chooseSettingsPart($0) },
            pickCopy: { viewModel.pickCopy($0, $1) },
            pickPart: { viewModel.pickPart($0) },
            pickRange: { viewModel.pickRange($0) },
            selectPartSettings: { viewModel.openSettingsOfPart($0) },
            addRange: { viewModel.addRange($0, $1) },
            removeRange: { viewModel.removeRange($0) },
            removeSelectedRanges: { viewModel.removeSelectedRanges() },
            removeAllRanges: { viewModel.removeAllRanges($0) },
            selectRange: { viewModel.chooseSettingsRange($0) },
            selectRangeSettings: { viewModel.openSettingsOfRange($0) },
            resetSettings: { kind in viewModel.requestSettings(kind, .reset(SettingsRequest.Reset(ids: []))) },
            editRange: { viewModel.editRange($0, $1, $2) },
            selectConnectors: { viewModel.selectCutConnectors($0) },
            deleteConnectors: { viewModel.deleteCutConnectors($0) },
            setConnectorsExtruder: { viewModel.setConnectorsExtruder($0, $1) },
            setObjectExtruder: { viewModel.setObjectExtruder($0, $1) },
            setPartExtruder: { viewModel.setPartExtruder($0, $1) },
            setRangeExtruder: { viewModel.setRangeExtruder($0, $1) },
            delete: { viewModel.deleteObject($0) },
            setObjectPrintable: { viewModel.setWholeObjectPrintable($0, $1) },
            toggleFlushOption: { viewModel.toggleFlushOption($0, $1) },
            editProcessSettings: { viewModel.editProcessSettings($0) },
            copyProcessSettings: { viewModel.copyProcessSettings($0) },
            editInParameterTable: { onOpenObjectTable($0) },
            canMoveObject: { viewModel.canMoveObject($0, $1) },
            moveObject: { viewModel.moveObject($0, $1) },
            moveVolume: { viewModel.moveVolume($0, $1, $2) },
            focusRangeField: { viewModel.focusRangeField($0) },
            copyRange: { viewModel.copyRange($0) },
            copySelectedRanges: { viewModel.copySelectedRanges() },
            copyRanges: { viewModel.copyRanges($0) },
            pasteProcessSettings: { viewModel.pasteProcessSettings($0) },
            replaceVolume: { copy, volume in
                if viewModel.toolsClosedForReplace() {
                    replacing = (copy, volume)
                    replacementPicker.launch()
                }
            },
            replaceAllVolumes: { copy in
                if viewModel.toolsClosedForReplace() {
                    replacingAll = copy
                    replacementFolderPicker.launch()
                }
            },
            reloadFromDisk: { viewModel.reloadFromDisk($0, $1) },
            reloadAll: { viewModel.reloadAll() },
            exportObject: { mesh, format, name in
                meshExport = (mesh, format)
                meshExportPicker.launch(exportFileName(name, format))
            },
            simplifyObject: { mesh in
                viewModel.simplifyObject(mesh)
                onShowCanvas()
            },
            simplifyVolume: { id in
                viewModel.simplifyVolume(id)
                onShowCanvas()
            },
            centerVolume: { viewModel.centerVolume($0) },
            dropVolume: { viewModel.dropVolume($0) },
            mirrorVolume: { viewModel.mirrorVolume($0, $1) },
            changeVolumeType: { viewModel.setVolumeType($0, $1) },
            setPreciseSeamType: { viewModel.setPreciseSeamType($0, $1) },
            selectPlate: { viewModel.choosePlate($0) },
            selectPlateSettings: { viewModel.openPlateSettings($0) },
            selectPlateObjects: { viewModel.selectPlateObjects() },
            selectAllPlates: { viewModel.selectAllPlates() },
            deletePlateObjects: { viewModel.deletePlateObjects() },
            arrangePlate: { viewModel.arrangePlate($0) },
            orientPlate: { viewModel.orientPlate($0) },
            deletePlate: { viewModel.removePlate($0) },
            lockPlate: { viewModel.togglePlateLock($0) },
            renamePlate: { viewModel.setPlateName($0, $1) },
            addPrimitive: { viewModel.addShape($0, $1) },
            addHandyModel: { viewModel.addHandyModel($0) },
            // The text tool and the SVG's file picker are of the canvas.
            addTextObject: {
                viewModel.addTextObject()
                onShowCanvas()
            },
            addSvgObject: {
                viewModel.addSvgObject()
                onShowCanvas()
            },
            addModels: { modelPicker.launch() },
            replaceAllOnPlate: { index in
                if viewModel.toolsClosedForReplace() {
                    replacingPlate = index
                    plateFolderPicker.launch()
                }
            },
            invalidateCutInfo: { viewModel.invalidateCutInfoOf($0) },
            // The bar is a window of the canvas.
            editLayers: { mesh in
                viewModel.editLayersOf(mesh)
                onShowCanvas()
            },
            // The painting tools are windows of the canvas.
            paint: { mesh, kind in
                viewModel.paint(mesh, kind)
                onShowCanvas()
            },
            shiftToBed: { viewModel.shiftToBed($0) },
            // The 3D view frames the selection where the drawer lets it show.
            zoomToSelection: {
                viewModel.zoomToSelection()
                onShowCanvas()
            },
            // The text tool is a window of the canvas.
            editText: { id in
                viewModel.editTextOf(id)
                onShowCanvas()
            },
            addText: { mesh, type in
                viewModel.addTextTo(mesh, type)
                onShowCanvas()
            },
            editSvg: { id in
                viewModel.editSvgOf(id)
                onShowCanvas()
            },
            addSvg: { mesh, type in
                viewModel.addSvgTo(mesh, type)
                onShowCanvas()
            }
        )
    }

    private func projectActions() -> ProjectActions {
        let viewModel = self.viewModel
        let onShowPrepare = self.onShowPrepare
        return ProjectActions(
            save: { if viewModel.projectNeedsDocument { saveProjectAs() } else { viewModel.saveProject() } },
            saveAs: { saveProjectAs() },
            new: { viewModel.newProject() },
            open: { openPicker.launch() },
            share: { shareProject() },
            exportSliced: { exportSliced($0) },
            exportGcode: { exportGcode() },
            exportMeshes: { exportMeshes($0, $1) },
            exportGeneric: { exportGeneric() },
            exportToolpaths: toolpathsExport.wrappedValue == nil ? nil : { toolpathsPicker.launch(viewModel.toolpathsName(untitled)) },
            calibrate: { params in
                viewModel.calibrate(params)
                onShowPrepare()
            },
            calibrateFlowRate: { test in
                viewModel.calibrateFlowRate(test)
                onShowPrepare()
            },
            describeCalibrationPrinter: { await viewModel.describeCalibrationPrinter() }
        )
    }

    private func filamentActions() -> FilamentActions {
        let viewModel = self.viewModel
        return FilamentActions(
            add: { viewModel.addFilament() },
            remove: { viewModel.removeFilament($0) },
            select: { viewModel.selectFilament($0, $1) },
            setColor: { viewModel.setFilamentColor($0, $1, $2) },
            merge: { viewModel.mergeFilament($0, $1) },
            edit: { viewModel.editFilament($0) },
            describeFlushVolumes: { await viewModel.describeFlushVolumes() },
            setFlushVolumes: { viewModel.setFlushVolumes($0, $1) },
            addMixed: { viewModel.addMixedFilament($0) },
            editMixed: { viewModel.editMixedFilament($0, $1) },
            removeAllMixed: { viewModel.removeAllMixedFilaments() },
            previewMixed: { await viewModel.previewMixedFilament($0) },
            decomposition: { await viewModel.colorDecomposition($0, $1) },
            decompose: { viewModel.decomposeColor($0) },
            colorCodes: { await viewModel.filamentColorCodes($0) },
            decomposeTipOff: { viewModel.decomposeTipOff() },
            turnDecomposeTipOff: { viewModel.turnDecomposeTipOff() }
        )
    }

    private func settingsActions() -> SettingsActions {
        let viewModel = self.viewModel
        return SettingsActions(
            request: { viewModel.requestSettings($0, $1) },
            answer: { viewModel.answerSettingsQuestion($0, $1) },
            dismissNotice: { viewModel.dismissSettingsNotice($0) },
            tooltip: { await viewModel.settingTooltip($0, $1) },
            checkPresetName: { await viewModel.checkPresetName($0, $1) },
            compatibleChoices: { await viewModel.compatiblePresetChoices($0, $1) },
            bedShape: { await viewModel.bedShape() },
            setBedShape: { await viewModel.setBedShape($0) },
            bedShapeFiles: viewModel.bedFiles,
            gcodePlaceholders: { await viewModel.gcodePlaceholders($0, $1) },
            gcodePlaceholder: { await viewModel.gcodePlaceholder($0, $1) },
            extruderSync: { await viewModel.extruderSync($0) }
        )
    }

    private func customPrinterActions() -> CustomPrinterActions {
        let viewModel = self.viewModel
        return CustomPrinterActions(
            options: { await viewModel.printerOptions($0) },
            check: { viewModel.checkPrinterPage($0) },
            create: { viewModel.createPrinter($0) },
            keepBedFile: { await viewModel.keepPrinterBedFile($0, $1) },
            answer: { viewModel.answerPrinterQuestion($0) },
            question: viewModel.printerQuestion,
            message: viewModel.printerMessage,
            dismissMessage: { viewModel.dismissPrinterMessage() },
            page: viewModel.printerPage,
            returnToFirstPage: { viewModel.returnToPrinterPage() },
            creating: viewModel.creatingPrinter,
            created: viewModel.printerCreated,
            dismissCreated: { viewModel.dismissPrinterCreated() },
            open: { viewModel.openCreatePrinter() },
            close: { viewModel.closeCreatePrinter() }
        )
    }

    private func networkPrinterActions() -> NetworkPrinterActions {
        let viewModel = self.viewModel
        return NetworkPrinterActions(
            load: { await viewModel.printerConnection() },
            checkName: { await viewModel.checkPrinterName($0) },
            save: { viewModel.savePrinterConnection($0, $1) },
            test: { await viewModel.testNetworkPrinter($0) },
            lookup: { viewModel.lookupPrintHosts() },
            scanCreality: { await viewModel.scanCrealityPrinters() },
            printers: { await viewModel.hostPrinters($0) },
            discoverFlashforge: { await viewModel.discoverFlashforge() },
            cloudLogin: { await viewModel.cloudLogin($0, $1) },
            loggedIn: { await viewModel.cloudLoggedIn($0) },
            logOut: { await viewModel.cloudLogOut($0) },
            keepCaFile: { await viewModel.keepCaFile($0) }
        )
    }
}

/// rememberCoroutineScope(), kept in a view's @State: the work the view
/// starts, cancelled once the view goes and its state with it, as a
/// composable's scope is once it leaves the composition.
private final class ViewScope: @unchecked Sendable {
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

/// PhysicalPrinterDialog as the sidebar opens it: the printer's host on its
/// edited preset, and the preset saved with it.
final class NetworkPrinterActions: @unchecked Sendable {
    let load: @MainActor () async -> PrinterConnectionOutcome
    let checkName: @MainActor (String) async -> PresetNameOutcome
    let save: (ModelSettings, String) -> Void
    let test: @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome
    let lookup: @MainActor () -> AsyncStream<[BonjourReply]>
    let scanCreality: @MainActor () async -> [CrealityHost]
    let printers: @MainActor (PhysicalPrinter) async -> HostPrintersOutcome
    let discoverFlashforge: @MainActor () async -> FlashforgeDiscoveryOutcome
    let cloudLogin: @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome
    let loggedIn: @MainActor (PhysicalPrinter) async -> Bool
    let logOut: @MainActor (PhysicalPrinter) async -> Void
    /// The HTTPS CA file the Browse button picked, kept for the preset.
    let keepCaFile: @MainActor (ExternalDocumentReference) async -> String?

    init(
        load: @escaping @MainActor () async -> PrinterConnectionOutcome,
        checkName: @escaping @MainActor (String) async -> PresetNameOutcome,
        save: @escaping (ModelSettings, String) -> Void,
        test: @escaping @MainActor (PhysicalPrinter) async -> PrintHostTestOutcome,
        lookup: @escaping @MainActor () -> AsyncStream<[BonjourReply]>,
        scanCreality: @escaping @MainActor () async -> [CrealityHost],
        printers: @escaping @MainActor (PhysicalPrinter) async -> HostPrintersOutcome,
        discoverFlashforge: @escaping @MainActor () async -> FlashforgeDiscoveryOutcome,
        cloudLogin: @escaping @MainActor (PhysicalPrinter, @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome,
        loggedIn: @escaping @MainActor (PhysicalPrinter) async -> Bool,
        logOut: @escaping @MainActor (PhysicalPrinter) async -> Void,
        keepCaFile: @escaping @MainActor (ExternalDocumentReference) async -> String? = { _ in nil }
    ) {
        self.load = load
        self.checkName = checkName
        self.save = save
        self.test = test
        self.lookup = lookup
        self.scanCreality = scanCreality
        self.printers = printers
        self.discoverFlashforge = discoverFlashforge
        self.cloudLogin = cloudLogin
        self.loggedIn = loggedIn
        self.logOut = logOut
        self.keepCaFile = keepCaFile
    }

    static let none = NetworkPrinterActions(
        load: { .failure(PrinterConnectionOutcome.Failure(message: "")) },
        checkName: { _ in .failure(PresetNameOutcome.Failure(message: "")) },
        save: { _, _ in },
        test: { _ in .failure(PrintHostTestOutcome.Failure(message: "")) },
        lookup: { AsyncStream { $0.finish() } },
        scanCreality: { [] },
        printers: { _ in .success(HostPrintersOutcome.Success(printers: [])) },
        discoverFlashforge: { .failure(FlashforgeDiscoveryOutcome.Failure(message: "")) },
        cloudLogin: { _, _ in .failure(CloudLoginOutcome.Failure(message: "")) },
        loggedIn: { _ in false },
        logOut: { _ in }
    )
}

private enum PresetList: Hashable { case printers, filaments, processes }

/// What the sidebar's extruder cards change (ExtruderGroup's combo boxes and AMSCountPopupWindow).
final class ExtruderCardActions: @unchecked Sendable {
    let onDiameter: (_ extruder: Int, _ diameter: String) -> Void
    let onFlow: (_ extruder: Int, _ volumeType: Int) -> Void
    let onAmsCount: (_ extruder: Int, _ ams4: Int, _ ams1: Int) -> Void

    init(
        onDiameter: @escaping (_ extruder: Int, _ diameter: String) -> Void = { _, _ in },
        onFlow: @escaping (_ extruder: Int, _ volumeType: Int) -> Void = { _, _ in },
        onAmsCount: @escaping (_ extruder: Int, _ ams4: Int, _ ams1: Int) -> Void = { _, _, _ in }
    ) {
        self.onDiameter = onDiameter
        self.onFlow = onFlow
        self.onAmsCount = onAmsCount
    }
}

/// The sidebar itself, its state and what it asks for given (PlateSidebar
/// gives the view model's): the sections of the printer, the filaments and the
/// process, the object list, the settings tab and the footer, as one list.
///
/// iOS: Compose's LazyColumn is a LazyVStack in a ScrollView, whose rows keep
/// Kotlin's keys as their ids, which the list scrolls by; the dialogs are as
/// core/ui presents them, the preset lists bottom sheets on a phone and
/// drop-downs from their combo boxes on a larger window.
struct PlateSidebarContent: View {
    let state: SidebarUiState
    let onChoose: (PresetChoice) -> Void
    let onChooseScope: (SettingsScope) -> Void
    /// The sidebar's plate type (Plater::priv::on_select_bed_type).
    let onChooseBedType: (String) -> Void
    /// The combo boxes and the AMS of the printer's extruder cards.
    let extruderCards: ExtruderCardActions
    let objectList: ObjectListActions
    let onOpenWizard: (PresetWizardPage) -> Void
    let onOpenSettings: (PresetKind) -> Void
    let onOpenSetting: (SearchOption) -> Void
    let searchCatalog: @MainActor () async -> SearchCatalogOutcome
    let onOpenAbout: () -> Void
    let onOpenPreferences: () -> Void
    let onOpenTroubleshoot: () -> Void
    /// The top menu's Preset Bundle.
    let onOpenPresetBundles: () -> Void
    /// ParamsPanel's table button and the object menus: the Parameter Table, on the row of the item or on none.
    let onOpenObjectTable: (SettingsItem?) -> Void
    /// The Preferences' "Auto arrange plate after cloning", which the clone dialog starts with.
    let autoArrange: Bool
    let onImportConfig: () -> Void
    let onExportConfig: () -> Void
    let settings: SettingsActions
    let presetChange: PresetChangeActions
    let filaments: FilamentActions
    let comparison: PresetComparisonActions
    let printers: CustomPrinterActions
    let network: NetworkPrinterActions
    let project: ProjectActions
    /// The Prepare tab shows (MainFrame's tp3DEditor), and on it the 3D view rather than the assembly view.
    let prepareShown: Bool
    let view3DShown: Bool
    /// Help's "Open Network Test" (NetworkTestDialog).
    let onOpenNetworkTest: () -> Void
    /// filaments_area_preferred_count, up to which the filament title leaves out the count.
    let filamentsPreferredCount: Int
    /// GUI_App::open_speed_dial() of the top menu and the File menu; null for none.
    let onOpenSpeedDial: (() -> Void)?

    // DiffPresetDialog, which the compare button of the process panel opens.
    @State private var comparing = false
    // Plater::PopupObjectTable()'s "Not available" of a printer with several extruders.
    @State private var tableUnavailable = false
    @State private var showingTips = false
    // The Calibration menu's dialogs, outside the list, which the Speed Dial opens too.
    @State private var calibration = CalibrationSheetState()
    // Search::SearchDialog, which the search button of the panel opens.
    @State private var searching = false
    // PhysicalPrinterDialog, which the Connection button of the printer opens
    // once Android 17 has asked for the local network its Test and Browse reach.
    @State private var openNetworkPrinters = false
    @State private var localNetworkDenied = false
    @State private var openList: PresetList?
    // Whether a tap on a row adds the object to the selection or picks it alone.
    @State private var picking = false
    // The object a part is being added to, and what kind of part it is.
    @State private var addingPart: (mesh: ScenePath, type: VolumeType)?
    // Which filament slot the preset list is opened for.
    @State private var editingSlot = 0
    // The filament whose colour is being picked (the combo box's clr_picker).
    @State private var pickingColor: Int?
    // FilamentPickerDialog of a Bambu Lab filament: the slot and its official colours.
    @State private var pickingFilament: (index: Int, codes: FilamentColorCodes)?
    /// rememberCoroutineScope()
    @State private var colorScope = ViewScope()
    // MixedFilamentDialog: a new mix (slot null) or the mix of a mixed slot.
    @State private var mixedDialog: (slot: Int?, mix: MixedFilament)?
    @State private var removingAllMixed = false
    // ColorDecomposeDialog of a physical slot, then its question about the base colours the project lacks.
    @State private var decomposingSlot: Int?
    @State private var decomposeQuestion: ColorDecomposeResult?
    // The height range whose heights are being edited.
    @State private var editingRange: LayerRangeId?
    // The drag of a row of the object list onto another, which its rows share.
    @State private var rowDrag = ObjectListDrag()
    // The search bar above the object list, and the rows it goes through while it is open.
    @State private var objectSearch = ObjectListSearchState()
    // The folds of the object list.
    @State private var objectTree = ObjectListTree()
    // Plater::set_number_of_copies() and ObjectList::rename_item() ask first.
    @State private var askingCopies: ScenePath?
    @State private var cloning: ScenePath?
    @State private var renaming: RenameRequest?
    // The flushing volumes are asked for when their sheet opens.
    @State private var openFlushVolumes = false
    @State private var flushVolumes: FlushVolumesOutcome?
    // m_panel_printer_title folds the printer's settings until another printer
    // is selected (Sidebar::priv::layout_printer()): the printer it was folded over.
    @State private var printerFoldedOver: String?
    // m_panel_filament_title folds the filaments.
    @State private var filamentsFolded = false
    // Sidebar::add_filament() and delete_filament(): the list unfolds, and shows its end once the count changes.
    @State private var revealFilaments = false
    // The combo boxes the preset lists drop down from on a large window.
    @State private var printerAnchor = rememberOrcaPickerAnchor()
    @State private var processAnchor = rememberOrcaPickerAnchor()
    // The search button, which Search::SearchDialog pops up under.
    @State private var searchAnchor = rememberOrcaPickerAnchor()
    // remember(slotCount) { List(slotCount) { OrcaPickerAnchor() } }: an anchor
    // per slot, asked for by the slots there are (filamentAnchor(_:slotCount:)).
    @State private var filamentAnchors = PickerAnchors<Int>()
    // ParamsPanel::switch_to_object(true): its Highlighter blinks the arrow at
    // the switch, shown and hidden every 300 ms until it has turned 11 times.
    @State private var arrowHints: Int
    @State private var arrowShown: Bool?
    // rememberSettingsTab() of the process and of the plate's or an object's settings.
    @State private var processTab = SettingsTabUi()
    @State private var modelTab = SettingsTabUi()
    // Where the list stands, which LazyListState's layout tells.
    @State private var scroll = SidebarScroll()
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    // LocalKeyboardShortcuts.current
    @Environment(\.keyboardShortcuts) private var shortcuts

    init(
        state: SidebarUiState,
        onChoose: @escaping (PresetChoice) -> Void,
        onChooseScope: @escaping (SettingsScope) -> Void,
        onChooseBedType: @escaping (String) -> Void = { _ in },
        extruderCards: ExtruderCardActions = ExtruderCardActions(),
        objectList: ObjectListActions,
        onOpenWizard: @escaping (PresetWizardPage) -> Void,
        onOpenSettings: @escaping (PresetKind) -> Void,
        onOpenSetting: @escaping (SearchOption) -> Void = { _ in },
        searchCatalog: @escaping @MainActor () async -> SearchCatalogOutcome = { .failure(SearchCatalogOutcome.Failure(message: "")) },
        onOpenAbout: @escaping () -> Void,
        onOpenPreferences: @escaping () -> Void = {},
        onOpenTroubleshoot: @escaping () -> Void = {},
        onOpenPresetBundles: @escaping () -> Void = {},
        onOpenObjectTable: @escaping (SettingsItem?) -> Void = { _ in },
        autoArrange: Bool = true,
        onImportConfig: @escaping () -> Void,
        onExportConfig: @escaping () -> Void,
        settings: SettingsActions,
        presetChange: PresetChangeActions,
        filaments: FilamentActions = FilamentActions.none,
        comparison: PresetComparisonActions = PresetComparisonActions.none,
        printers: CustomPrinterActions = CustomPrinterActions.none,
        network: NetworkPrinterActions = NetworkPrinterActions.none,
        project: ProjectActions = ProjectActions.none,
        prepareShown: Bool = true,
        view3DShown: Bool = true,
        onOpenNetworkTest: @escaping () -> Void = {},
        filamentsPreferredCount: Int = AppConfigKeys.filamentsAreaPreferredCount(value: nil),
        onOpenSpeedDial: (() -> Void)? = nil
    ) {
        self.state = state
        self.onChoose = onChoose
        self.onChooseScope = onChooseScope
        self.onChooseBedType = onChooseBedType
        self.extruderCards = extruderCards
        self.objectList = objectList
        self.onOpenWizard = onOpenWizard
        self.onOpenSettings = onOpenSettings
        self.onOpenSetting = onOpenSetting
        self.searchCatalog = searchCatalog
        self.onOpenAbout = onOpenAbout
        self.onOpenPreferences = onOpenPreferences
        self.onOpenTroubleshoot = onOpenTroubleshoot
        self.onOpenPresetBundles = onOpenPresetBundles
        self.onOpenObjectTable = onOpenObjectTable
        self.autoArrange = autoArrange
        self.onImportConfig = onImportConfig
        self.onExportConfig = onExportConfig
        self.settings = settings
        self.presetChange = presetChange
        self.filaments = filaments
        self.comparison = comparison
        self.printers = printers
        self.network = network
        self.project = project
        self.prepareShown = prepareShown
        self.view3DShown = view3DShown
        self.onOpenNetworkTest = onOpenNetworkTest
        self.filamentsPreferredCount = filamentsPreferredCount
        self.onOpenSpeedDial = onOpenSpeedDial
        _arrowHints = State(initialValue: state.objectProcessHints)
    }

    var body: some View {
        let presets = state.presets
        let enabled = state.canChoose && presets != nil
        let process = state.processSettings
        let global = state.settingsScope == .global
        let tab = global ? processTab : modelTab
        let content = list(presets: presets, enabled: enabled, process: process, global: global, tab: tab)
            .background(theme.colors.window)
            // The Speed Dial's commands of the File menu, the top menu and Help that the sidebar holds,
            // each when its item is enabled; a calibration on the Prepare tab's 3D view alone.
            .shortcutHandler { action in
                switch action {
                case .calibrate(let action):
                    if !prepareShown || !view3DShown { return false }
                    if state.canStartProject { calibration.open(action.kind) }
                case .showTipOfTheDay: showingTips = true
                case .openPresetBundles: onOpenPresetBundles()
                case .importConfigs: onImportConfig()
                case .exportPresetBundle: onExportConfig()
                case .exportGcode: if state.canExportSliced { project.exportGcode() }
                case .exportAllSlicedFiles: if state.canExportAllSliced { project.exportSliced(true) }
                case .exportMeshes(let action): if state.canExportModel { project.exportMeshes(action.format, action.multi) }
                case .exportGeneric3mf: if state.canExportModel { project.exportGeneric() }
                case .exportToolpaths: project.exportToolpaths?()
                default: return false
                }
                return true
            }
            // Sidebar::show_object_list(false) hides the search bar with the list, which ends a search.
            .onChange(of: global, initial: true) {
                if global && objectSearch.active { objectSearch.close() }
            }
            // ParamsPanel::switch_to_object(true): the arrow blinks for each hint.
            .task(id: state.objectProcessHints) {
                if state.objectProcessHints == arrowHints { return }
                arrowHints = state.objectProcessHints
                defer { arrowShown = nil }
                arrowShown = false
                for _ in 0..<(arrowBlinks - 1) {
                    do { try await Task.sleep(for: .milliseconds(arrowBlinkMillis)) } catch { return }
                    arrowShown = arrowShown == false
                }
            }
            .rememberSettingsTab(processTab, state: process, actions: settings, enabled: enabled)
            .rememberSettingsTab(modelTab, state: state.modelSettings, actions: settings, enabled: enabled)
            // The settings of the plate and of an object are described for what the
            // plate has selected, and again when the user picks other objects, or
            // another plate (ObjectList::on_plate_selected() refreshes the panel with
            // part_selection_changed(), so Plate Settings show the plate picked in the 3D view).
            .onChange(
                of: DescribeKey(
                    global: global,
                    modelKind: state.modelKind,
                    selectedInstances: state.selectedInstances,
                    selectedParts: state.selectedParts,
                    selectedRanges: state.selectedRanges,
                    currentPlate: state.currentPlate,
                    enabled: enabled
                ),
                initial: true
            ) {
                if !global && enabled { settings.request(state.modelKind, .describe) }
            }
        objectDialogs(presetDialogs(mixedDialogs(settingsDialogs(content, tab: tab, process: process, presets: presets), presets: presets), presets: presets))
    }

    /// The LazyColumn of the sidebar: its items, by Kotlin's keys. The rows
    /// scroll into view by their ids, so the list needs no count of its items
    /// (ObjectListTree.counted).
    private func list(presets: Presets?, enabled: Bool, process: SettingsTabState, global: Bool, tab: SettingsTabUi) -> some View {
        let openConnection = rememberLocalNetworkAccess { denied in
            localNetworkDenied = denied
            openNetworkPrinters = true
        }
        let searchedRows = objectSearchRows(state, objectSearch, catalog: catalog)
        // ObjectList::update_selections(): what the plate selects unfolds in the
        // list, whose current row then shows (ensure_current_item_visible()).
        let selectionRows = state.selectionRows()
        let slotCount = presets?.selection.allFilaments.count ?? 0
        // The filament column of the object list is painted with the colours of the
        // plate's filaments, and is only there when the printer has several
        // (ObjectList::set_filament_column_hidden).
        let filamentColors = (presets?.selection.allFilaments ?? []).indices.map { slotColor(presets, state, $0, colors: theme.colors) }
        // "Change Filament" names every filament after its preset, as the combo box shows it.
        let menuFilaments = (presets?.selection.allFilaments ?? []).enumerated().map { index, id in
            MenuFilament(name: (presets?.filaments ?? []).labelOf(id.value), color: filamentColors[index])
        }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ProjectTitle(
                        name: state.projectName,
                        dirty: state.projectDirty,
                        canSave: state.canSaveProject,
                        actions: project,
                        canExportSliced: state.canExportSliced,
                        canExportAllSliced: state.canExportAllSliced,
                        canExportModel: state.canExportModel,
                        canStartProject: state.canStartProject,
                        prepareShown: prepareShown,
                        view3DShown: view3DShown,
                        calibration: calibration,
                        onOpenSpeedDial: onOpenSpeedDial
                    )
                    .id("project")
                    printerItem(presets: presets, enabled: enabled, openConnection: openConnection)
                        .id("printer")
                    filamentItem(presets: presets, enabled: enabled, slotCount: slotCount)
                        .id("filament")
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { scroll.filamentFrame = $0 }
                        .onDisappear { scroll.filamentFrame = nil }
                    processItem(presets: presets, enabled: enabled, process: process, global: global)
                        .id("process")
                    // Sidebar::show_object_list(): the list and its search bar show in the
                    // objects' mode alone (ParamsPanel::set_active_tab()).
                    if !global {
                        objectsTitle(enabled: enabled)
                            .id("objects")
                        objectSearchItems(objectSearch, searchedRows, onChoose: { objectList.jumpTo($0) })
                    }
                    if !global && !objectSearch.active {
                        objectListItems(
                            state: state,
                            enabled: enabled,
                            // ObjectList::show_context_menu() opens nothing over Preview's canvas; the
                            // sidebar of another tab, which the desktop app has none of, neither.
                            preview: !prepareShown,
                            tree: objectTree,
                            drag: rowDrag,
                            picking: picking,
                            filaments: filamentColors,
                            menuFilaments: menuFilaments,
                            paintedKinds: state.paintedKinds,
                            actions: objectList,
                            onChooseShape: { mesh, type in addingPart = (mesh, type) },
                            // The desktop app edits the heights of the selected range.
                            onEditRange: { id in
                                objectList.selectRange(id)
                                editingRange = id
                            },
                            onAskNumberOfInstances: { askingCopies = $0 },
                            onAskClone: { cloning = $0 },
                            onAskRename: { renaming = $0 }
                        )
                    }
                    settingsTabItems(tab)
                    engineItem
                        .id("engine")
                }
            }
            .onScrollGeometryChange(for: CGFloat.self, of: { $0.containerSize.height }) { _, height in scroll.viewportHeight = height }
            .task(id: selectionRows) {
                guard let current = selectionRows.last else { return }
                objectTree.expand(selectionRows.flatMap(\.ancestors))
                // The rows the folds let out are laid out first.
                await nextFrame()
                if Task.isCancelled { return }
                objectTree.reveal(proxy, current.key)
            }
            // Sidebar::jump_to_object(): the row the search picked shows, once the list's rows are back.
            .task(id: objectSearch.reveal) {
                guard let target = objectSearch.reveal else { return }
                let row = state.rowOf(target)
                objectTree.expand(row.ancestors)
                await nextFrame()
                if Task.isCancelled { return }
                objectTree.reveal(proxy, row.key)
                objectSearch.reveal = nil
            }
            .task(id: slotCount) {
                if !revealFilaments { return }
                revealFilaments = false
                await nextFrame()
                if Task.isCancelled { return }
                // The item shows, and its end is below the list's: the list scrolls by what is below.
                guard let shown = scroll.filamentFrame, shown.maxY > 0, shown.minY < scroll.viewportHeight else { return }
                let below = shown.maxY - scroll.viewportHeight
                if below > 0 { withAnimation { proxy.scrollTo("filament", anchor: .bottom) } }
            }
        }
    }

    @ViewBuilder
    private func printerItem(presets: Presets?, enabled: Bool, openConnection: @escaping () -> Void) -> some View {
        let colors = theme.colors
        let printerLabel = presets.map { $0.printers.selectedLabel($0.selection.printer.value) } ?? ""
        let printerFolded = printerFoldedOver != nil && printerFoldedOver == presets?.selection.printer.value
        VStack(alignment: .leading, spacing: 0) {
            // A tap on the title folds the printer's settings, and the folded title names the printer.
            OrcaSidebarTitle(SidebarStrings.sectionPrinter + (printerFolded ? "  |  \(printerLabel)" : ""), icon: .printer) {
                // Plater's m_printer_connect: the printers of the network the app
                // sends the sliced G-code to.
                OrcaIconButton(.monitorSignalStrong, contentDescription: catalog.translate("Connection"), onClick: openConnection, enabled: enabled)
            }
            .contentShape(Rectangle())
            .onTapGesture { printerFoldedOver = printerFolded ? nil : presets?.selection.printer.value }
            if !printerFolded {
                OrcaSidebarSection {
                    HStack(alignment: .center, spacing: 0) {
                        // Sidebar::update_printer_thumbnail(): the cover of the printer's model.
                        PrinterThumbnail(presets?.printerCover ?? "")
                        Color.clear.frame(width: 8, height: 0)
                        OrcaComboField(printerLabel, enabled: enabled, onClick: { openList = .printers })
                            .orcaPickerAnchor(printerAnchor)
                        // The edit button of the sidebar, which opens the tab of the preset.
                        OrcaIconButton(.edit, contentDescription: catalog.translate("Click to edit preset"), onClick: { onOpenSettings(.printer) }, enabled: enabled)
                    }
                    // Sidebar::priv::layout_printer(): the nozzle of a printer of one
                    // extruder (panel_nozzle_dia), with its type under it (label_nozzle_type).
                    if let presets, !presets.nozzleDiameters.isEmpty, presets.extruderCount < 2 {
                        HStack(alignment: .center, spacing: 0) {
                            Text(SidebarStrings.nozzleDiameter)
                                .foregroundStyle(colors.textLabel)
                                .font(theme.typography.body14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            // The type takes the width it needs under the combo, as the
                            // nozzle combo is narrower than "Hardened Steel" in some languages.
                            VStack(alignment: .trailing, spacing: 0) {
                                OrcaComboBox(
                                    items: presets.nozzleDiameters,
                                    selected: presets.nozzleDiameter,
                                    label: { $0 },
                                    onSelect: { onChoose(.nozzleDiameter(PresetChoice.NozzleDiameter(diameter: $0))) },
                                    enabled: enabled && presets.nozzleDiameters.count > 1
                                )
                                .frame(width: 96)
                                if !presets.nozzleType.isEmpty {
                                    Text(presets.nozzleType == "-" ? "-" : catalog.translate(presets.nozzleType))
                                        .foregroundStyle(colors.textSide)
                                        .font(theme.typography.body12)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .multilineTextAlignment(.trailing)
                                        .padding(.top, 2)
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                    // Sidebar::priv::layout_printer(): the card of a printer that is
                    // not a dual one, shown for its flow variants, under its nozzle;
                    // the left and right cards of a Bambu Lab printer with two extruders.
                    let extruderCardList = presets?.extruderCards ?? []
                    if extruderCardList.count == 1, let card = extruderCardList.first, card.flowShown {
                        NozzleFlowRow(card: card, enabled: enabled, onFlow: extruderCards.onFlow)
                    }
                    if extruderCardList.count == 2 {
                        DualExtruderCards(
                            cards: extruderCardList,
                            enabled: enabled,
                            onDiameter: extruderCards.onDiameter,
                            onFlow: extruderCards.onFlow,
                            onAmsCount: extruderCards.onAmsCount
                        )
                    }
                    // Sidebar's plate type (combo_printer_bed), which a Bambu Lab printer and
                    // one that supports several plate types show (panel_printer_bed).
                    if let presets, presets.bedTypeSelectable, !presets.bedTypes.isEmpty {
                        let bedLabels = LinkedHashMap(presets.bedTypes.map { ($0.value, catalog.translate($0.label)) })
                        WeightedRow(weights: [0, 1, 1.6]) {
                            // Sidebar::get_cur_select_bed_image(): the picture of the plate type.
                            OrcaIcon.picture(bedTypeThumbnail(presets.bedType))
                                .resizable()
                                .scaledToFit()
                                .frame(width: printerThumbnail, height: printerThumbnail)
                                .padding(.trailing, 8)
                                .accessibilityHidden(true)
                            Text(catalog.translate("Bed type"))
                                .foregroundStyle(colors.textLabel)
                                .font(theme.typography.body14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            OrcaComboBox(
                                items: presets.bedTypes.map(\.value),
                                selected: presets.bedType,
                                label: { bedLabels[$0] ?? $0 },
                                onSelect: onChooseBedType,
                                enabled: enabled
                            )
                        }
                        .padding(.top, 8)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func filamentItem(presets: Presets?, enabled: Bool, slotCount: Int) -> some View {
        // Sidebar: one row per filament of the plate, with the buttons that add
        // one and take one away (Sidebar::add_custom_filament / delete_filament).
        // Sidebar::show_SEMM_buttons(): one extruder printing several materials,
        // or a Bambu Lab printer, adds filaments, and with several removes the
        // last one, edits the flushing volumes and has a menu on each slot;
        // another printer's slots each open their own preset.
        let colors = theme.colors
        // Sidebar::combos_filament: the physical filaments; mixed ones follow them in a section of their own.
        let physicalCount = presets.map { $0.mixedFilaments.isEmpty ? slotCount : $0.physicalFilaments } ?? 0
        let semm = presets?.multiMaterialButtons == true
        let multiMaterial = semm && physicalCount > 1
        // Sidebar::update_presets(): a pellet printer's section is "Pellets";
        // update_filaments_counter(): the count follows the title while the
        // list is folded or longer than filaments_area_preferred_count.
        let pellets = presets?.pelletPrinter == true
        let filamentTitle = pellets ? catalog.translate("Pellets") : SidebarStrings.sectionFilament
        VStack(alignment: .leading, spacing: 0) {
            // A tap on the title folds the filaments.
            OrcaSidebarTitle(
                filamentTitle + (filamentsFolded || physicalCount > filamentsPreferredCount ? " (\(physicalCount))" : ""),
                icon: pellets ? .pellets : .filament
            ) {
                if multiMaterial {
                    // set_flushing_volume_warning(): OrcaSlicer's orange marks volumes of the project's own.
                    OrcaIconButton(
                        .paramFlush,
                        contentDescription: catalog.translate("Flushing volumes"),
                        onClick: { openFlushVolumes = true },
                        enabled: enabled,
                        tint: state.flushVolumesModified ? colors.secondary : colors.textSide
                    )
                    OrcaIconButton(
                        .deleteFilament,
                        contentDescription: catalog.translate("Remove last filament"),
                        onClick: {
                            filamentsFolded = false
                            revealFilaments = true
                            filaments.remove(physicalCount - 1)
                        },
                        enabled: enabled
                    )
                }
                if semm {
                    OrcaIconButton(
                        .addFilament,
                        contentDescription: catalog.translate("Add one filament"),
                        onClick: {
                            filamentsFolded = false
                            revealFilaments = true
                            filaments.add()
                        },
                        enabled: enabled
                    )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { filamentsFolded.toggle() }
            if !filamentsFolded {
                OrcaSidebarSection {
                    let slots = Array((presets?.selection.allFilaments ?? []).prefix(max(physicalCount, 0)))
                    ForEach(slots.indices, id: \.self) { index in
                        filamentRow(presets: presets, slots: slots, index: index, enabled: enabled, multiMaterial: multiMaterial)
                            .padding(.top, index == 0 ? 0 : 6)
                    }
                    // Sidebar::update_mixed_filament_list(): two physical filaments can be mixed.
                    if let presets {
                        MixedFilamentSection(
                            presets: presets,
                            colorOf: colorOfFilaments(presets),
                            enabled: enabled,
                            onAdd: { mixedDialog = (nil, MixedFilamentEditing.initial(physicalCount)) },
                            onEdit: { slot in mixedDialog = (slot.slot, slot.mix) },
                            onRemove: { slot in filaments.remove(slot) },
                            onRemoveAll: { removingAllMixed = true }
                        )
                    }
                }
            }
        }
    }

    /// The colour of every filament of the plate, a mixed one included, by its index.
    private func colorOfFilaments(_ presets: Presets?) -> (Int) -> Color {
        let mixColors = (presets?.selection.allFilaments ?? []).indices.map { slotColor(presets, state, $0, colors: theme.colors) }
        let fallback = theme.colors.accent
        return { mixColors.getOrNull($0) ?? fallback }
    }

    /// clr_picker's click: an official filament whose colours the catalogue
    /// holds opens FilamentPickerDialog; any other, or when FilamentPicker
    /// fails, the default colour picker.
    private func pickColor(_ index: Int) {
        let filaments = self.filaments
        colorScope.launch {
            let codes = await filaments.colorCodes(index)
            if Task.isCancelled { return }
            if let codes, codes.official, codes.dataLoaded { pickingFilament = (index, codes) } else { pickingColor = index }
        }
    }

    private func filamentRow(presets: Presets?, slots: [ProfileId], index: Int, enabled: Bool, multiMaterial: Bool) -> some View {
        let slot = slots[index]
        // PresetComboBox's clr_picker shows the filament's colours as get_extruder_color_icons() draws them.
        let swatch = presets.flatMap { FilamentSwatch.of($0, index) }
        let colors = swatch?.colors.map { Color(.sRGB, red: Double($0.red), green: Double($0.green), blue: Double($0.blue), opacity: Double($0.alpha)) }
            ?? [slotColor(presets, state, index, colors: theme.colors)]
        let picture = OrcaFilamentSlot(index + 1, colors: colors, gradient: swatch?.gradient == true)
        // The slot's edit button: with several materials, the filament
        // action menu (MenuFactory::create_filament_action_menu());
        // otherwise the filament tab on the slot's preset.
        let edit = {
            filaments.edit(index)
            onOpenSettings(.filament)
        }
        return HStack(alignment: .center, spacing: 0) {
            OrcaComboField(
                // PlaterPresetComboBox of the slot shows the preset of that slot; the list
                // marks the first slot's, which the filament tab edits.
                presets.map { index == 0 ? $0.filaments.selectedLabel(slot.value) : $0.filaments.labelOf(slot.value) } ?? "",
                enabled: enabled,
                onClick: {
                    openList = .filaments
                    editingSlot = index
                }
            ) {
                // The swatch's place: its button lies over the field, as a button
                // inside the field's own would not take the tap.
                picture.hidden()
                Color.clear.frame(width: 8, height: 0)
            }
            // filamentAnchors.getOrNull(index): the row is one of the slots.
            .orcaPickerAnchor(filamentAnchors(index))
            .overlay(alignment: .leading) {
                // PresetComboBox's clr_picker: the swatch picks the filament's colour.
                Button { pickColor(index) } label: { picture }
                .buttonStyle(.orcaPlain)
                .disabled(!enabled)
                .accessibilityHint(catalog.translate("Click to select filament color"))
                // ComboFieldBody's padding before its leading content.
                .padding(.leading, 8)
            }
            if multiMaterial {
                FilamentSlotMenu(
                    slot: index,
                    labels: slots.map { presets?.filaments.labelOf($0.value) ?? "" },
                    colors: slots.indices.map { slotColor(presets, state, $0, colors: theme.colors) },
                    enabled: enabled,
                    onEdit: edit,
                    onMerge: { into in filaments.merge(index, into) },
                    onDecompose: { decomposingSlot = index },
                    onDelete: {
                        revealFilaments = true
                        filaments.remove(index)
                    }
                )
            } else {
                OrcaIconButton(.edit, contentDescription: catalog.translate("Click to edit preset"), onClick: edit, enabled: enabled)
            }
        }
    }

    @ViewBuilder
    private func processItem(presets: Presets?, enabled: Bool, process: SettingsTabState, global: Bool) -> some View {
        // ParamsPanel::notify_object_config_changed(): an object or a volume has
        // settings of its own (SettingsFactory::get_bundle() of its config).
        let objectDefinitions = (state.objectSettings.tab ?? process.tab)?.definitions ?? [:]
        let objectConfigs = state.objects.contains { plateObject in
            ([plateObject.settings, plateObject.volume.settings] + plateObject.parts.map(\.settings)).contains { !$0.categories(objectDefinitions).isEmpty }
        }
        VStack(alignment: .leading, spacing: 0) {
            OrcaSidebarTitle(SidebarStrings.sectionProcess, icon: .process) {
                let shown = global ? process : state.modelSettings
                if let shownSettings = shown.settings {
                    SettingsModeSwitch(kind: shown.kind, settings: shownSettings, enabled: enabled, actions: settings)
                }
                // ParamsPanel's table button (m_setting_btn) after the mode switch:
                // Plater::PopupObjectTable() with no row, which a printer of several
                // extruders (one min_layer_height each) does not offer.
                OrcaIconButton(
                    .table,
                    contentDescription: catalog.translate("View all object's settings"),
                    onClick: { if (presets?.minLayerHeights.count ?? 0) > 1 { tableUnavailable = true } else { onOpenObjectTable(nil) } },
                    enabled: enabled
                )
                // The search button of the tab (Tab::m_btn_search), which finds a
                // setting and opens its page.
                OrcaIconButton(.search, contentDescription: catalog.translate("Search in preset"), onClick: { searching = true }, enabled: enabled)
                    .orcaPickerAnchor(searchAnchor)
                // ParamsPanel's compare button (m_compare_btn).
                OrcaIconButton(.compare, contentDescription: catalog.translate("Compare presets"), onClick: { comparing = true }, enabled: enabled)
            }
            OrcaSidebarSection {
                HStack(alignment: .center, spacing: 0) {
                    OrcaComboField(
                        presets.map { $0.processes.selectedLabel($0.selection.process.value) } ?? "",
                        enabled: enabled,
                        onClick: { openList = .processes }
                    )
                    .orcaPickerAnchor(processAnchor)
                    if let processSettings = process.settings {
                        SettingsPresetButtons(kind: .print, settings: processSettings, enabled: enabled, actions: settings)
                    }
                }
                // ParamsPanel's switch: the settings of the presets, or the ones
                // the plate and its objects override them with.
                HStack(alignment: .center, spacing: 0) {
                    OrcaSegmentedSwitch(
                        [catalog.translate("Global"), catalog.translate("Objects")],
                        selectedIndex: global ? 0 : 1,
                        onSelect: { onChooseScope($0 == 0 ? .global : .object) },
                        enabled: enabled,
                        // "Objects" in the modified colour while an object or a volume has settings of its own.
                        modifiedIndex: objectConfigs ? 1 : nil
                    )
                    // ParamsPanel's m_tips_arrow, there while it blinks.
                    if let shown = arrowShown {
                        OrcaIconView(.tipsArrow, size: theme.dimensions.iconSmall)
                            .opacity(shown ? 1 : 0)
                            .padding(.leading, 6)
                    }
                    if !global, let model = state.modelSettings.settings, model.dirty {
                        OrcaIconButton(
                            .undo,
                            contentDescription: catalog.translate("Click the icon to reset all settings of the object"),
                            onClick: { settings.request(state.modelKind, .reset(SettingsRequest.Reset(ids: []))) },
                            enabled: enabled
                        )
                    }
                }
            }
        }
    }

    private func objectsTitle(enabled: Bool) -> some View {
        OrcaSidebarTitle(SidebarStrings.sectionObjects, icon: .splitObjects) {
            // The desktop app adds to its selection with a Ctrl-click; a
            // phone has no modifier, so the list is switched to picking
            // several objects, as its file managers do.
            OrcaIconButton(
                .checked,
                contentDescription: catalog.translate("Select multiple objects"),
                onClick: { picking.toggle() },
                enabled: enabled && !state.objects.isEmpty,
                tint: picking ? theme.colors.accent : theme.colors.textSide
            )
        }
    }

    private var engineItem: some View {
        let engineText = switch state.engine.availability {
        case .starting: SidebarStrings.engineStarting
        case .ready: SidebarStrings.engineReady(state.engine.version?.value ?? "")
        case .unavailable: SidebarStrings.engineUnavailable
        }
        return VStack(alignment: .leading, spacing: 0) {
            Text(engineText)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body12)
                .padding(12)
            // Import Configs and Export Preset Bundle of the desktop app's File menu.
            SidebarAction(.add, catalog.translate("Import Configs"), onClick: onImportConfig)
            SidebarAction(.save, catalog.translate("Export Preset Bundle"), onClick: onExportConfig)
            // The top menu's Preferences (MainFrame's ConfigMenuPreferences).
            SidebarAction(.cog, catalog.translate("Preferences"), onClick: onOpenPreferences)
            // Its "Open Speed Dial", between Preferences and Preset Bundle (MainFrame's top menu).
            if let onOpenSpeedDial { SidebarAction(.search, catalog.translate("Open Speed Dial"), onClick: onOpenSpeedDial) }
            // Its Preset Bundle, after Preferences (MainFrame's top menu).
            SidebarAction(.menuEditPreset, catalog.translate("Preset Bundle"), onClick: onOpenPresetBundles)
            // Help's "Keyboard Shortcuts" (GUI_App::keyboard_shortcuts()), first of generate_help_menu()'s items.
            if let shortcuts {
                SidebarAction(.help, catalog.translate("Keyboard Shortcuts")) { shortcuts.perform(.showShortcuts) }
            }
            // Its "Setup Wizard" (GUI_App::ShowUserGuide()).
            SidebarAction(.help, catalog.translate("Setup Wizard")) { onOpenWizard(.guide) }
            // Its "Troubleshoot Center" and "Open Network Test", before "Show Tip of the Day".
            SidebarAction(.help, SidebarStrings.troubleshoot, onClick: onOpenTroubleshoot)
            SidebarAction(.help, catalog.translate("Open Network Test"), onClick: onOpenNetworkTest)
            // Help's "Show Tip of the Day" (DailyTipsWindow::open()).
            SidebarAction(.help, catalog.translate("Show Tip of the Day")) { showingTips = true }
            SidebarAction(.help, SidebarStrings.about, onClick: onOpenAbout)
        }
    }

    /// SettingsTabDialogs(tab) and the dialogs of the process panel and of the printer.
    private func settingsDialogs(_ content: some View, tab: SettingsTabUi, process: SettingsTabState, presets: Presets?) -> some View {
        content
            .settingsTabDialogs(tab)
            .modifier(CalibrationSheets(calibration: calibration, actions: project))
            .dailyTipsWindow(isPresented: showingTips, onDismiss: { showingTips = false })
            .diffPresetDialog(isPresented: comparing, actions: comparison, onDismiss: { comparing = false })
            // Plater::PopupObjectTable(): MessageDialog(..., _L("Not available"), wxOK | wxICON_WARNING).
            .settingsNoticeDialog(dialog: tableUnavailable ? objectTableUnavailable : nil, onDismiss: { tableUnavailable = false })
            .printerConnectionSheet(
                isPresented: openNetworkPrinters,
                load: network.load,
                checkName: network.checkName,
                onSave: { settings, name in
                    openNetworkPrinters = false
                    network.save(settings, name)
                },
                onDismiss: { openNetworkPrinters = false },
                onTest: network.test,
                lookup: network.lookup,
                scanCreality: network.scanCreality,
                loadPrinters: network.printers,
                discoverFlashforge: network.discoverFlashforge,
                cloudLogin: network.cloudLogin,
                cloudLoggedIn: network.loggedIn,
                cloudLogOut: network.logOut,
                notice: localNetworkDenied ? CoreUIStrings.printerHostLocalNetwork : nil,
                keepCaFile: network.keepCaFile
            )
            // CreatePrinterPresetDialog, which the printer list opens. It closes itself
            // once the printer is made, so a question keeps the filled-in pages. iOS
            // presents the question over the dialog from within it.
            .createPrinterDialog(actions: printers, above: SettingsQuestionDialog(dialog: printers.question, onAnswer: printers.answer))
            .settingsQuestionDialog(dialog: printers.creating ? nil : printers.question, onAnswer: printers.answer)
            // Sidebar::create_printer_preset(): "Printer Setting" opens the printer's tab.
            .createPresetSuccessfulDialog(
                isPresented: printers.created,
                printer: true,
                onOk: {
                    printers.dismissCreated()
                    onOpenSettings(.printer)
                },
                onDismiss: printers.dismissCreated
            )
            .settingsSearchSheet(
                isPresented: searching,
                mode: process.settings?.mode ?? .simple,
                loadCatalog: searchCatalog,
                onChoose: { option in
                    searching = false
                    onOpenSetting(option)
                },
                onDismiss: { searching = false },
                // Tab::m_btn_search of the process tab (or of an object's, which
                // edits process settings): Plater::search(false, m_type).
                kind: .print,
                anchor: searchAnchor
            )
    }

    /// The mixed filaments' dialog, "Decompose Color" with its question, and the
    /// question before every mixed filament goes.
    private func mixedDialogs(_ content: some View, presets: Presets?) -> some View {
        content
            .mixedFilamentDialog(
                initial: mixedDialog?.mix,
                editing: mixedDialog?.slot != nil,
                presets: presets,
                colorOf: colorOfFilaments(presets),
                preview: filaments.previewMixed,
                onConfirm: { result in
                    guard let dialog = mixedDialog else { return }
                    mixedDialog = nil
                    if let slot = dialog.slot { filaments.editMixed(slot, result) } else { filaments.addMixed(result) }
                },
                onDismiss: { mixedDialog = nil }
            )
            .colorDecomposeDialog(
                value: decomposingSlot,
                load: { slot, type in await filaments.decomposition(slot, type) },
                maxFilaments: maxFilaments,
                onConfirm: { _, _, result in
                    decomposingSlot = nil
                    // prepare_decompose_mixed_result(), then confirm_create_decompose_missing_components().
                    if result.mix != nil {
                        if result.missing.isEmpty || filaments.decomposeTipOff() { filaments.decompose(result) } else { decomposeQuestion = result }
                    }
                },
                onDismiss: { decomposingSlot = nil }
            )
            .decomposeMissingQuestion(
                result: decomposeQuestion,
                onAnswer: { ok, dontShowAgain in
                    guard let result = decomposeQuestion else { return }
                    decomposeQuestion = nil
                    if ok && dontShowAgain { filaments.turnDecomposeTipOff() }
                    if ok { filaments.decompose(result) }
                }
            )
            // Sidebar::remove_all_mixed_filaments(): painting of a mixed filament falls back to a plain one.
            .dialogAlert(catalog.translate("Mixed Filament"), value: removingAllMixed ? presets?.mixedFilaments.count ?? 0 : nil) { _ in
                Button(catalog.translate("Yes")) {
                    removingAllMixed = false
                    filaments.removeAllMixed()
                }
                Button(catalog.translate("No"), role: .cancel) { removingAllMixed = false }
            } message: { count in
                Text(
                    catalog.format(
                        OrcaText(
                            msgid: "Remove %1% mixed filament?",
                            args: [String(count)],
                            msgidPlural: "Remove all %1% mixed filaments?",
                            count: Int64(count)
                        )
                    )
                )
            }
    }

    /// The filament's colour, the flushing volumes, and the preset lists with the preset change they make.
    private func presetDialogs(_ content: some View, presets: Presets?) -> some View {
        let flushFailure: String? = if openFlushVolumes, case .failure(let failure)? = flushVolumes { failure.message } else { nil }
        let flushTable: FlushVolumes? = if openFlushVolumes, case .success(let success)? = flushVolumes { success.volumes } else { nil }
        let closeFlushVolumes = {
            openFlushVolumes = false
            flushVolumes = nil
        }
        let value = pickingColor.map { index in presets.map { FilamentColorPicker.value($0, index) } ?? FilamentColorPickerValue(colors: []) }
        let initial = value.map { FilamentColorPicker.initial($0) }
        return content
            // The colour of a filament, which the plate then paints its objects with
            // and works the flushing volumes out again for (on_filament_color_changed).
            // PlaterPresetComboBox::show_default_color_picker(): the slot's colours, a gradient and
            // transparency allowed; colours the picker cannot hold stay until another is chosen.
            .colorPickerDialog(
                initial: initial,
                onConfirm: { selection in
                    guard let index = pickingColor, let initial else { return }
                    pickingColor = nil
                    if FilamentColorPicker.changed(initial, selection) {
                        let selected = FilamentColorPicker.result(selection)
                        filaments.setColor(index, selected.colors, selected.gradient)
                    }
                },
                onDismiss: { pickingColor = nil },
                options: FilamentColorPicker.options,
                preserveMultiColor: value.map { FilamentColorPicker.selection($0) == nil } ?? false
            )
            // PlaterPresetComboBox's clr_picker for an official filament: FilamentPickerDialog,
            // whose OK with a colour chosen writes it as sync_colour_config() does.
            .filamentPickerDialog(
                codes: pickingFilament?.codes,
                ordered: pickingFilament.flatMap { picking in presets.map { FilamentColorPicker.value($0, picking.index) } }
                    ?? FilamentColorPickerValue(colors: []),
                onConfirm: { colors, gradient in
                    guard let index = pickingFilament?.index else { return }
                    pickingFilament = nil
                    filaments.setColor(index, colors, gradient)
                },
                onDismiss: { pickingFilament = nil }
            )
            // WipingDialog: the flushing volumes of the plate, read when the sheet opens.
            .task(id: openFlushVolumes) {
                if !openFlushVolumes { return }
                let outcome = await filaments.describeFlushVolumes()
                if Task.isCancelled { return }
                flushVolumes = outcome
            }
            .flushVolumesFailureDialog(message: flushFailure, onDismiss: closeFlushVolumes)
            .flushVolumesSheet(
                volumes: flushTable,
                colors: (0..<(flushTable?.filaments ?? 0)).map { slotColor(presets, state, $0, colors: theme.colors) },
                onDismiss: closeFlushVolumes,
                onApply: { matrix, multipliers in
                    closeFlushVolumes()
                    filaments.setFlushVolumes(matrix, multipliers)
                }
            )
            .presetListSheet(
                isPresented: presets != nil && openList == .printers,
                title: SidebarStrings.sectionPrinter,
                items: presets?.printers ?? [],
                onDismiss: { openList = nil },
                onChoose: { item in
                    openList = nil
                    onChoose(
                        item.group == .system
                            ? .printerModel(PresetChoice.PrinterModel(model: item.name))
                            : .printer(PresetChoice.Printer(preset: ProfileId(item.name)))
                    )
                },
                action: SidebarStrings.selectPrinters,
                onAction: {
                    openList = nil
                    onOpenWizard(.printers)
                },
                // "Create printer" of the printer combo box.
                secondAction: catalog.translate("Create printer"),
                onSecondAction: {
                    openList = nil
                    printers.open()
                },
                anchor: printerAnchor
            )
            .presetListSheet(
                isPresented: presets != nil && openList == .filaments,
                title: SidebarStrings.sectionFilament,
                // The list of a slot marks the preset of that slot.
                items: slotFilaments(presets),
                onDismiss: { openList = nil },
                onChoose: { item in
                    openList = nil
                    // Plater::priv::on_select_preset(): the only filament goes through
                    // the filament tab, which asks about its changes; with several the
                    // slot takes the preset alone.
                    if (presets?.selection.allFilaments.count ?? 0) <= 1 {
                        onChoose(.slotFilament(PresetChoice.SlotFilament(preset: ProfileId(item.name))))
                    } else {
                        filaments.select(editingSlot, ProfileId(item.name))
                    }
                },
                action: SidebarStrings.selectFilaments,
                onAction: {
                    openList = nil
                    onOpenWizard(.filaments)
                },
                anchor: filamentAnchor(editingSlot, slotCount: presets?.selection.allFilaments.count ?? 0)
            )
            .presetListSheet(
                isPresented: presets != nil && openList == .processes,
                title: SidebarStrings.sectionProcess,
                items: presets?.processes ?? [],
                onDismiss: { openList = nil },
                onChoose: { item in
                    openList = nil
                    onChoose(.process(PresetChoice.Process(preset: ProfileId(item.name))))
                },
                anchor: processAnchor
            )
            .presetChangeDialog(change: state.presetChange, presets: presets, actions: presetChange, settings: settings)
    }

    /// filamentAnchors.getOrNull(slot): the anchor of a slot's combo box, none for a slot the plate has not.
    private func filamentAnchor(_ slot: Int, slotCount: Int) -> OrcaPickerAnchor? {
        slot >= 0 && slot < slotCount ? filamentAnchors(slot) : nil
    }

    /// The dialogs the object list asks for: a range's heights, the copies, a clone, a name and a part's shape.
    private func objectDialogs(_ content: some View) -> some View {
        let range: LayerRange? = editingRange.flatMap { id in state.objects.first { $0.mesh == id.mesh }?.layerRanges.getOrNull(id.index) }
        let copiesTarget = askingCopies.flatMap { mesh in state.objects.first { $0.mesh == mesh } }
        let plateName: String? = if case .plate(let plate)? = renaming { plate.name } else { nil }
        let itemName: String? = if let renaming, case .plate = renaming { nil } else { renaming?.name }
        return content
            // The heights of a range, which the desktop app edits in its object list.
            .onChange(of: editingRange != nil && range == nil, initial: true) { _, gone in
                if gone { editingRange = nil }
            }
            .layerRangeSheet(
                range: range,
                onFocus: objectList.focusRangeField,
                onDismiss: { editingRange = nil },
                onApply: { bottom, top in
                    guard let id = editingRange else { return }
                    editingRange = nil
                    objectList.editRange(id, bottom, top)
                }
            )
            .onChange(of: askingCopies != nil && copiesTarget == nil, initial: true) { _, gone in
                if gone { askingCopies = nil }
            }
            .numberOfInstancesDialog(
                current: copiesTarget?.instances.count,
                onDismiss: { askingCopies = nil },
                onConfirm: { number in
                    guard let mesh = askingCopies else { return }
                    askingCopies = nil
                    objectList.setNumberOfInstances(mesh, number)
                }
            )
            .cloneDialog(
                isPresented: cloning != nil,
                autoArrange: autoArrange,
                onDismiss: { cloning = nil },
                onFill: {
                    guard let mesh = cloning else { return }
                    cloning = nil
                    objectList.fillBed(mesh)
                },
                onClone: { count, arrange in
                    guard let mesh = cloning else { return }
                    cloning = nil
                    objectList.clone(mesh, count, arrange)
                }
            )
            // PlateNameEditDialog, as the plate's own "Edit Plate Name" opens it.
            .plateNameDialog(
                name: plateName,
                onDismiss: { renaming = nil },
                onConfirm: { name in
                    guard case .plate(let request)? = renaming else { return }
                    renaming = nil
                    objectList.renamePlate(request.index, name)
                }
            )
            .renameDialog(
                name: itemName,
                onDismiss: { renaming = nil },
                onRename: { name in
                    guard let request = renaming else { return }
                    renaming = nil
                    switch request {
                    case .object(let object): objectList.rename(object.mesh, name)
                    case .volume(let volume): objectList.renamePart(volume.id, name)
                    case .plate: break
                    }
                }
            )
            // The submenu of shapes of the desktop app, as a sheet.
            .partShapeSheet(
                type: addingPart?.type,
                onDismiss: { addingPart = nil },
                onChoose: { shape, name in
                    guard let (mesh, type) = addingPart else { return }
                    addingPart = nil
                    objectList.addPart(mesh, shape, type, name)
                },
                onText: {
                    guard let (mesh, type) = addingPart else { return }
                    addingPart = nil
                    objectList.addText(mesh, type)
                },
                onSvg: {
                    guard let (mesh, type) = addingPart else { return }
                    addingPart = nil
                    objectList.addSvg(mesh, type)
                },
                onLoad: {
                    guard let (mesh, type) = addingPart else { return }
                    addingPart = nil
                    objectList.loadPart(mesh, type)
                }
            )
    }

    /// The filament list of the slot being edited, which marks the preset of that slot.
    private func slotFilaments(_ presets: Presets?) -> [PresetListItem] {
        guard let presets else { return [] }
        guard let slot = presets.selection.allFilaments.getOrNull(editingSlot) else { return presets.filaments }
        return presets.filaments.map { item in
            var marked = item
            marked.selected = item.name == slot.value
            return marked
        }
    }
}

/// Plater::PopupObjectTable()'s message box of a printer with several extruders.
private let objectTableUnavailable = SettingsDialog(
    id: "object_table_multi_extruder",
    icon: .warning,
    title: [OrcaText(msgid: "Not available")],
    text: [OrcaText(msgid: "Currently, the object configuration form cannot be used with a multiple-extruder printer.")],
    question: false,
    yes: nil,
    no: nil
)

/// LaunchedEffect(global, state.modelKind, state.selectedInstances, state.selectedParts, state.selectedRanges, state.currentPlate, enabled)
private struct DescribeKey: Hashable {
    let global: Bool
    let modelKind: PresetKind
    let selectedInstances: LinkedHashSet<PlateInstanceId>
    let selectedParts: [ObjectPartId]
    let selectedRanges: [LayerRangeId]
    let currentPlate: Int
    let enabled: Bool
}

extension [PresetListItem] {
    /// The label the combo box shows for its selected entry.
    fileprivate func selectedLabel(_ fallback: String) -> String { first(where: \.selected)?.label ?? fallback }

    func labelOf(_ name: String) -> String { first { $0.name == name }?.label ?? name }
}

/// PRINTER_THUMBNAIL_SIZE of the sidebar's printer and plate pictures.
private let printerThumbnail: CGFloat = 40

/// The turns of ParamsPanel's Highlighter, and the time between them.
private let arrowBlinks = 11
private let arrowBlinkMillis = 300

#if canImport(UIKit)
/// The covers read so far, by their file.
@MainActor private let printerCovers = CoverCache(maxSize: 8)

/// android.util.LruCache: at most `maxSize` covers; the one used least lately goes first.
@MainActor
private final class CoverCache {
    private let maxSize: Int
    private var entries = LinkedHashMap<String, UIImage>()

    init(maxSize: Int) {
        self.maxSize = maxSize
    }

    func get(_ path: String) -> UIImage? {
        guard let cover = entries.removeValue(forKey: path) else { return nil }
        entries[path] = cover
        return cover
    }

    func put(_ path: String, _ cover: UIImage) {
        entries.removeValue(forKey: path)
        entries[path] = cover
        while entries.count > maxSize, let eldest = entries.keys.first { entries.removeValue(forKey: eldest) }
    }
}
#endif

/// Sidebar's image_printer: the cover at [path], read off the main thread, or printer_placeholder without one.
///
/// As produceState(printerCovers.get(path), path) keeps its value when the
/// path changes, the cover read first stays (a Kotlin bug carried over).
private struct PrinterThumbnail: View {
    let path: String
    #if canImport(UIKit)
    @State private var cover: UIImage?
    #endif

    init(_ path: String) {
        self.path = path
        #if canImport(UIKit)
        _cover = State(initialValue: printerCovers.get(path))
        #endif
    }

    var body: some View {
        #if canImport(UIKit)
        Group {
            if let cover {
                Image(uiImage: cover).resizable().scaledToFit()
            } else {
                OrcaIcon.picture(.printerPlaceholder).resizable().scaledToFit()
            }
        }
        .frame(width: printerThumbnail, height: printerThumbnail)
        .accessibilityHidden(true)
        .task(id: path) {
            if cover == nil && !path.isEmpty {
                let path = self.path
                let decoded = await Task.detached { UIImage(contentsOfFile: path)?.preparingForDisplay() }.value
                if Task.isCancelled { return }
                if let decoded { printerCovers.put(path, decoded) }
                cover = decoded
            }
        }
        #else
        OrcaIcon.picture(.printerPlaceholder)
            .resizable()
            .scaledToFit()
            .frame(width: printerThumbnail, height: printerThumbnail)
            .accessibilityHidden(true)
        #endif
    }
}

/// bed_type_thumbnails of curr_bed_type's value; printer_placeholder for a type without a picture.
private func bedTypeThumbnail(_ value: String) -> OrcaPictureName {
    switch value {
    case "Cool Plate": .bedCool
    case "Engineering Plate": .bedEngineering
    case "High Temp Plate": .bedHighTempl
    case "Textured PEI Plate": .bedPei
    case "Textured Cool Plate": .bedPeiCool
    case "Supertack Plate": .bedCoolSupertack
    default: .printerPlaceholder
    }
}

// MARK: - iOS

/// OrcaIconButton whose tap opens a menu: the Android version's OrcaIconButton
/// with the OrcaContextMenu its onClick expands, as iOS's menu, which closes
/// itself when an item is chosen.
private struct IconMenuButton: View {
    private let icon: OrcaIconName
    private let contentDescription: String
    private let enabled: Bool
    private let menu: [OrcaMenuElement]

    init(_ icon: OrcaIconName, contentDescription: String, enabled: Bool = true, @OrcaMenuBuilder menu: () -> [OrcaMenuElement]) {
        self.icon = icon
        self.contentDescription = contentDescription
        self.enabled = enabled
        self.menu = menu()
    }

    var body: some View {
        Menu {
            OrcaMenuContent(menu)
        } label: {
            OrcaIcon.image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
        }
        .menuStyle(.button)
        .buttonStyle(IconMenuButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(contentDescription)
    }
}

/// OrcaIconButton's look: the icon in textSide, in its 26 point box, which
/// takes the button colour while pressed, within the touch target.
private struct IconMenuButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.colors
        configuration.label
            .foregroundStyle(enabled ? colors.textSide : colors.textDisabledOnBox)
            .frame(width: theme.dimensions.icon, height: theme.dimensions.icon)
            .frame(width: 26, height: 26)
            .background(configuration.isPressed ? colors.buttonBackground : Color.clear, in: theme.shapes.control)
            .orcaMinimumTouchTarget()
    }
}

/// Compose's Row whose children have weight(): a child of weight 0 is as wide
/// as it wants, the others share the width left by their weights; each stands
/// centred in the row's height.
struct WeightedRow: Layout {
    let weights: [CGFloat]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = widths(proposal.width, subviews)
        let height = subviews.indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: widths[$0], height: proposal.height)).height }.max() ?? 0
        return CGSize(width: widths.reduce(0, +), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = widths(bounds.width, subviews)
        var x = bounds.minX
        for index in subviews.indices {
            subviews[index].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: widths[index], height: bounds.height))
            x += widths[index]
        }
    }

    /// The width of each child in `width`; without one, the width each wants.
    private func widths(_ width: CGFloat?, _ subviews: Subviews) -> [CGFloat] {
        let total = subviews.indices.reduce(0) { $0 + weight($1) }
        let own = subviews.indices.map { weight($0) == 0 || width == nil || total == 0 ? subviews[$0].sizeThatFits(.unspecified).width : 0 }
        guard let width, total > 0 else { return own }
        let left = max(width - own.reduce(0, +), 0)
        return subviews.indices.map { weight($0) == 0 ? own[$0] : left * weight($0) / total }
    }

    private func weight(_ index: Int) -> CGFloat { weights.getOrNull(index) ?? 0 }
}

/// Where the sidebar's list stands, as LazyListState's layout info tells it:
/// the filament item's frame in the list's viewport, and the viewport's
/// height. The views do not read it, so a scroll redraws nothing.
private final class SidebarScroll {
    var filamentFrame: CGRect?
    var viewportHeight: CGFloat = 0
}

/// Compose's withFrameNanos {}: returns once the next frame is drawn, by which
/// what changed before it is laid out.
@MainActor
private func nextFrame() async {
    #if canImport(UIKit)
    await withCheckedContinuation { continuation in FrameWaiter.wait(continuation) }
    #else
    await Task.yield()
    #endif
}

#if canImport(UIKit)
/// A display link that resumes its waiter at the next frame, then stops.
@MainActor
private final class FrameWaiter: NSObject {
    private var continuation: CheckedContinuation<Void, Never>?
    private var link: CADisplayLink?

    static func wait(_ continuation: CheckedContinuation<Void, Never>) {
        let waiter = FrameWaiter()
        waiter.continuation = continuation
        // The link keeps its target until it is invalidated.
        let link = CADisplayLink(target: waiter, selector: #selector(frame))
        waiter.link = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func frame() {
        link?.invalidate()
        link = nil
        continuation?.resume()
        continuation = nil
    }
}
#endif

private struct PlateSidebarPreview: View {
    let dark: Bool

    var body: some View {
        let selection = SlicingProfileSelection(
            printer: ProfileId("Creality K2 Plus 0.4 nozzle"),
            filament: ProfileId("Generic PLA @K2 Plus-all"),
            process: ProfileId("0.20mm Standard @Creality K2 Plus 0.4 nozzle")
        )
        PlateSidebarContent(
            state: SidebarUiState(
                engine: EngineState(availability: .ready, version: EngineVersion("orca-upstream/2.4.2")),
                presets: Presets(
                    selection: selection,
                    setupRequired: false,
                    printers: [PresetListItem(name: "Creality K2 Plus", label: "Creality K2 Plus", group: .system, subgroup: "", selected: true)],
                    filaments: [PresetListItem(name: selection.filament.value, label: "Generic PLA", group: .system, subgroup: "Generic", selected: true)],
                    processes: [PresetListItem(name: selection.process.value, label: selection.process.value, group: .system, subgroup: "", selected: true)],
                    nozzleDiameters: ["0.2", "0.4", "0.6", "0.8"],
                    nozzleDiameter: "0.4"
                ),
                canChoose: true
            ),
            onChoose: { _ in },
            onChooseScope: { _ in },
            objectList: ObjectListActions(
                select: { _, _ in },
                selectAlone: { _ in },
                selectSettings: { _ in },
                setPrintable: { _, _ in },
                setAutoDrop: { _, _ in },
                addInstance: { _ in },
                removeInstance: { _ in },
                setNumberOfInstances: { _, _ in },
                removeCopy: { _ in },
                fillBed: { _ in },
                setAsIndividual: { _, _ in },
                clone: { _, _, _ in },
                copyObjects: { _, _ in },
                copyVolumes: { _, _, _ in },
                paste: { _ in },
                manipulate: { _, _ in },
                rename: { _, _ in },
                renamePart: { _, _ in },
                editObject: { _, _, _ in },
                addPart: { _, _, _, _ in },
                removePart: { _ in },
                selectPart: { _ in },
                selectPartSettings: { _ in },
                addRange: { _, _ in },
                removeRange: { _ in },
                selectRange: { _ in },
                selectRangeSettings: { _ in },
                editRange: { _, _, _ in },
                setObjectExtruder: { _, _ in },
                setPartExtruder: { _, _ in },
                setRangeExtruder: { _, _ in },
                delete: { _ in }
            ),
            onOpenWizard: { _ in },
            onOpenSettings: { _ in },
            onOpenAbout: {},
            onImportConfig: {},
            onExportConfig: {},
            settings: SettingsActions(
                request: { _, _ in },
                answer: { _, _ in },
                dismissNotice: { _ in },
                tooltip: { _, _ in [] },
                checkPresetName: { _, _ in .failure(PresetNameOutcome.Failure(message: "preview")) },
                compatibleChoices: { _, _ in .failure(PresetNamesOutcome.Failure(message: "preview")) },
                bedShape: { .failure(BedShapeOutcome.Failure(message: "preview")) },
                setBedShape: { _ in },
                gcodePlaceholders: { _, _ in .failure(GcodePlaceholdersOutcome.Failure(message: "preview")) },
                gcodePlaceholder: { _, _ in GcodePlaceholderInfo(label: [], type: "", description: [], undefined: true) }
            ),
            presetChange: PresetChangeActions(resolve: { _, _ in }, save: { _, _ in }, cancel: {})
        )
        .frame(width: 320, height: 480)
        .orcinusTheme(darkTheme: dark)
    }
}

#Preview("Light") { PlateSidebarPreview(dark: false) }
#Preview("Dark") { PlateSidebarPreview(dark: true) }
