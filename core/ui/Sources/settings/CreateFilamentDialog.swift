// Port of :core:ui settings/CreateFilamentDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// OrcaSlicer's CreateFilamentPresetDialog: a filament of the user's own, made
/// from one that is installed. The vendor, the type and the serial become its
/// name, and it is created for every printer whose preset is picked — either the
/// presets of a filament ("Create Based on Current Filament") or, for each
/// printer, a preset of that type it chooses ("Copy Current Filament Preset").
///
/// Shown while `isPresented`: on a phone a cover of the whole screen, on a
/// larger window a sheet of 640 × 720 points in its middle, with Cancel and
/// Create in its bar; on a larger window a swipe down, or a tap beside it, is
/// `onDismiss`. The lists of its combo boxes are bottom sheets over it on a
/// phone, and drop down from their combo boxes on a larger window. `above` is
/// what the caller shows over the dialog, such as the question OrcaSlicer asks
/// while it creates the filament: iOS presents an alert or a sheet over this
/// one only from within it.
public struct CreateFilamentDialog<Above: ViewModifier>: ViewModifier {
    let isPresented: Bool
    let loadOptions: @MainActor (_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome
    let onCreate: (CreateFilamentRequest) -> Void
    let onDismiss: () -> Void
    let above: Above

    public init(
        isPresented: Bool,
        loadOptions: @escaping @MainActor (_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome,
        onCreate: @escaping (CreateFilamentRequest) -> Void,
        onDismiss: @escaping () -> Void,
        above: Above
    ) {
        self.isPresented = isPresented
        self.loadOptions = loadOptions
        self.onCreate = onCreate
        self.onDismiss = onDismiss
        self.above = above
    }

    public func body(content: Content) -> some View {
        // CreateFilamentPresetDialog::CreateFilamentPresetDialog(): SetSize(FromDIP(600), FromDIP(480)),
        // and its preset list grows to FromDIP(350) under it.
        content.orcaFullScreenDialog(isPresented: isPresented, onDismissRequest: onDismiss, width: 640, height: 720) {
            CreateFilamentContent(loadOptions: loadOptions, onCreate: onCreate, onDismiss: onDismiss)
                .modifier(above)
        }
    }
}

extension CreateFilamentDialog where Above == EmptyModifier {
    public init(
        isPresented: Bool,
        loadOptions: @escaping @MainActor (_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome,
        onCreate: @escaping (CreateFilamentRequest) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.init(isPresented: isPresented, loadOptions: loadOptions, onCreate: onCreate, onDismiss: onDismiss, above: EmptyModifier())
    }
}

extension View {
    /// CreateFilamentDialog while `isPresented`.
    public func createFilamentDialog(
        isPresented: Bool,
        loadOptions: @escaping @MainActor (_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome,
        onCreate: @escaping (CreateFilamentRequest) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(CreateFilamentDialog(isPresented: isPresented, loadOptions: loadOptions, onCreate: onCreate, onDismiss: onDismiss))
    }

    /// CreateFilamentDialog while `isPresented`, with what the caller shows over it.
    public func createFilamentDialog<Above: ViewModifier>(
        isPresented: Bool,
        loadOptions: @escaping @MainActor (_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome,
        onCreate: @escaping (CreateFilamentRequest) -> Void,
        onDismiss: @escaping () -> Void,
        above: Above
    ) -> some View {
        modifier(CreateFilamentDialog(isPresented: isPresented, loadOptions: loadOptions, onCreate: onCreate, onDismiss: onDismiss, above: above))
    }
}

/// LaunchedEffect(type, baseFilament)
private struct OptionsKey: Hashable {
    let type: String
    let baseFilament: String
}

private struct CreateFilamentContent: View {
    let loadOptions: @MainActor (_ type: String, _ baseFilament: String) async -> CreateFilamentOptionsOutcome
    let onCreate: (CreateFilamentRequest) -> Void
    let onDismiss: () -> Void
    @State private var vendor = ""
    @State private var customVendor = false
    @State private var customVendorName = ""
    @State private var type = ""
    @State private var serial = ""
    // The two radio buttons: from a filament, or from any preset of the type.
    @State private var copyPreset = false
    @State private var baseFilament = ""
    @State private var outcome: CreateFilamentOptionsOutcome?
    @State private var choosing: FilamentChoice?
    /// The list shown last, which its sheet keeps while it goes away.
    @State private var shownChoice = FilamentChoice.vendor
    // remember(presets): the indices of the presets checked, none at first.
    @State private var chosen = Remembered(Set<Int>())
    // create_select_filament_preset_checkbox(): every printer with its check
    // box and the preset its combo box selected, which checks the box
    // (remember(copyPresets)).
    @State private var copyChecked = Remembered([String: Bool]())
    @State private var copyChosen = Remembered([String: String]())
    @State private var redraws = 0
    @State private var choosingCopyFor: String?
    /// The printer whose list was shown last, which its sheet keeps while it goes away.
    @State private var shownCopyFor = ""
    // The combo boxes the lists drop down from on a large window: one of each
    // FilamentChoice, and one of each printer (remember(copyPrinters)).
    @State private var anchors = PickerAnchors<FilamentChoice>()
    @State private var copyAnchors = PickerAnchors<String>()
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let options: CreateFilamentOptionsOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        let presets = options?.presets ?? []
        let copyPresets = options?.copyPresets ?? []
        let _ = redraws
        let presetKeys: [AnyHashable?] = [presets]
        let checked = chosen.value(presetKeys)
        let copyKeys: [AnyHashable?] = [copyPresets]
        let checkedCopies = copyChecked.value(copyKeys)
        let chosenCopies = copyChosen.value(copyKeys)
        let copyPrinters = Array(LinkedHashSet(copyPresets.map(\.printer)))
        let requested = if copyPreset {
            copyPrinters.filter { checkedCopies[$0] == true }.compactMap { printer in chosenCopies[printer].map { FilamentPresetChoice(printer: printer, preset: $0) } }
        } else {
            presets.indices.filter { checked.contains($0) }.map { presets[$0] }
        }
        let vendorName = customVendor ? customVendorName : vendor
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: catalog.translate("Create Filament"),
                okEnabled: !vendorName.isBlank && !type.isEmpty && !serial.isBlank && !requested.isEmpty,
                onCancel: onDismiss,
                onOk: {
                    onCreate(
                        CreateFilamentRequest(
                            vendor: vendorName.trim(),
                            customVendor: customVendor,
                            type: type,
                            serial: serial.trim(),
                            presets: requested
                        )
                    )
                },
                okText: catalog.translate("Create")
            )
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(catalog.translate("Basic Information"))
                        // The vendor from the list, or the one the user writes.
                        FieldRow(catalog.translate("Vendor")) {
                            if customVendor {
                                OrcaTextField(customVendorName, onValueChange: { customVendorName = $0 }, hint: catalog.translate("Input Custom Vendor"))
                            } else {
                                OrcaComboField(vendor.ifEmpty(catalog.translate("Select Vendor")), onClick: { choosing = .vendor })
                                    .orcaPickerAnchor(anchors(.vendor))
                            }
                        }
                        Toggle(isOn: $customVendor) {
                            HStack(alignment: .center, spacing: 0) {
                                OrcaCheckBox(checked: customVendor, onCheckedChange: nil)
                                Text(catalog.translate("Can't find vendor I want"))
                                    .foregroundStyle(colors.text)
                                    .font(theme.typography.body13)
                                    .padding(.leading, 4)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                        }
                        .toggleStyle(RowToggleStyle())
                        FieldRow(catalog.translate("Type")) {
                            OrcaComboField(type.ifEmpty(catalog.translate("Select Type")), onClick: { choosing = .type })
                                .orcaPickerAnchor(anchors(.type))
                        }
                        FieldRow(catalog.translate("Serial")) {
                            OrcaTextField(serial, onValueChange: { serial = $0 }, hint: catalog.translate("e.g. Basic, Matte, Silk, Marble"))
                        }
                    }
                    .id("basic")
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(catalog.translate("Add Filament Preset under this filament"))
                        RadioLine(text: catalog.translate("Create Based on Current Filament"), selected: !copyPreset) { copyPreset = false }
                        if !copyPreset {
                            FieldRow(catalog.translate("Filament Preset")) {
                                OrcaComboField(
                                    baseFilament.ifEmpty(catalog.translate("Select Filament Preset")),
                                    enabled: !type.isEmpty,
                                    onClick: { choosing = .baseFilament }
                                )
                                .orcaPickerAnchor(anchors(.baseFilament))
                            }
                        }
                        RadioLine(text: catalog.translate("Copy Current Filament Preset "), selected: copyPreset) { copyPreset = true }
                        // select_curr_radiobox(): m_filament_preset_text of either way.
                        Text(
                            copyPreset
                                ? catalog.translate(
                                    "We would rename the presets as \"Vendor Type Serial @printer you selected\".\nTo add preset for more printers, please go to printer selection"
                                )
                                : catalog.translate("We could create the filament presets for your following printer:")
                        )
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body12)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                    }
                    .id("presets")
                    if outcome == nil {
                        ProgressView()
                            .tint(colors.accent)
                            .padding(16)
                            .id("loading")
                    }
                    if case .failure(let failure)? = outcome {
                        Text(failure.message)
                            .foregroundStyle(colors.error)
                            .font(theme.typography.body13)
                            .padding(16)
                            .id("problem")
                    }
                    if copyPreset {
                        ForEach(copyPrinters, id: \.self) { printer in
                            HStack(alignment: .center, spacing: 0) {
                                OrcaCheckBox(checked: checkedCopies[printer] == true, onCheckedChange: { on in
                                    var changed = checkedCopies
                                    changed[printer] = on
                                    copyChecked.set(changed, copyKeys)
                                    redraws += 1
                                })
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(printer)
                                        .foregroundStyle(colors.text)
                                        .font(theme.typography.body13)
                                    OrcaComboField(chosenCopies[printer] ?? catalog.translate("Select filament preset"), onClick: { choosingCopyFor = printer })
                                        .orcaPickerAnchor(copyAnchors(printer))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 4)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                            .id("printer:\(printer)")
                        }
                    }
                    ForEach(copyPreset ? [] : Array(presets.indices), id: \.self) { index in
                        let choice = presets[index]
                        Toggle(
                            isOn: Binding(
                                get: { checked.contains(index) },
                                set: { on in
                                    var changed = checked
                                    if on { changed.insert(index) } else { changed.remove(index) }
                                    chosen.set(changed, presetKeys)
                                    redraws += 1
                                }
                            )
                        ) {
                            HStack(alignment: .center, spacing: 0) {
                                OrcaCheckBox(checked: checked.contains(index), onCheckedChange: nil)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(choice.printer)
                                        .foregroundStyle(colors.text)
                                        .font(theme.typography.body13)
                                    Text(choice.preset)
                                        .foregroundStyle(colors.textSide)
                                        .font(theme.typography.body12)
                                }
                                .padding(.leading, 4)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                        }
                        .toggleStyle(RowToggleStyle())
                    }
                }
            }
        }
        .task(id: OptionsKey(type: type, baseFilament: baseFilament)) {
            let answer = await loadOptions(type, baseFilament)
            if Task.isCancelled { return }
            outcome = answer
        }
        .onChange(of: choosing) {
            if let choosing { shownChoice = choosing }
        }
        .onChange(of: choosingCopyFor) {
            if let choosingCopyFor { shownCopyFor = choosingCopyFor }
        }
        // The lists open in the dialog's window, so on a large window they drop
        // down from their combo boxes inside it.
        .choiceListSheet(
            isPresented: choosingCopyFor != nil,
            title: choosingCopyFor ?? shownCopyFor,
            items: copyPresets.filter { $0.printer == (choosingCopyFor ?? shownCopyFor) }.map(\.preset),
            onDismiss: { choosingCopyFor = nil },
            onChoose: { picked in
                guard let printer = choosingCopyFor else { return }
                choosingCopyFor = nil
                var picks = copyChosen.value(copyKeys)
                picks[printer] = picked
                copyChosen.set(picks, copyKeys)
                var checks = copyChecked.value(copyKeys)
                checks[printer] = true
                copyChecked.set(checks, copyKeys)
                redraws += 1
            },
            anchor: choosingCopyFor.map { copyAnchors($0) }
        )
        .background {
            // The other lists hang on a view of their own, which keeps the two sheets' presentations apart.
            let which = choosing ?? shownChoice
            let items: [String] = switch which {
            case .vendor: options?.vendors ?? []
            case .type: options?.types ?? []
            case .baseFilament: options?.baseFilaments ?? []
            }
            let title = switch which {
            case .vendor: catalog.translate("Vendor")
            case .type: catalog.translate("Type")
            case .baseFilament: catalog.translate("Filament Preset")
            }
            Color.clear.choiceListSheet(
                isPresented: choosing != nil,
                title: title,
                items: items,
                onDismiss: { choosing = nil },
                onChoose: { picked in
                    choosing = nil
                    switch which {
                    case .vendor:
                        vendor = picked
                    case .type:
                        type = picked
                        baseFilament = ""
                    case .baseFilament:
                        baseFilament = picked
                    }
                },
                anchor: anchors(which)
            )
        }
    }
}

/// Which of the dialog's lists is open.
private enum FilamentChoice { case vendor, type, baseFilament }

/// A caption of the dialog ("Basic Information").
struct SectionTitle: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.head15)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }
}

/// A line of the dialog: its label over the field, as a phone lays them out.
private struct FieldRow<Field: View>: View {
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
                .padding(.bottom, 2)
            field
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

/// One of the two radio buttons of the dialog.
private struct RadioLine: View {
    let text: String
    let selected: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                OrcaRadioButton(selected: selected, onClick: nil)
                Text(text)
                    .foregroundStyle(theme.colors.text)
                    // Body13 in bold is Head13.
                    .font(selected ? theme.typography.head13 : theme.typography.body13)
                    .padding(.leading, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
        }
        .buttonStyle(.clickable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
