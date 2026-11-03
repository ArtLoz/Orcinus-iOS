// Port of :core:ui settings/Printer3dOsSendPage.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// 3DPrinterOS's UploadOptionsDialog: the session is checked and the cloud's
/// projects and printer types are read (C3DPrinterOS::upload() gives up with
/// the check's message when it fails), then the file goes up alone or into a
/// project — one of the cloud's, or a new one of the name typed, as the
/// desktop's editable combo box allows — for the printer type chosen, which OK
/// waits for. The combo boxes open searchable lists, since the cloud's lists
/// can be long.
///
/// The lists are bottom sheets over the sheet the page stands in on a phone,
/// and drop down from their fields on a larger window.
struct Printer3dOsSendPage: View {
    let printer: PhysicalPrinter
    let loadLists: @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome
    let onBack: () -> Void
    let onSend: (Printer3dOsChoice) -> Void
    // remember(printer): the lists, read again for another printer.
    @State private var outcome: Printer3dOsListsOutcome?
    @State private var toProject = false
    @State private var project = ""
    @State private var printerType: Int?
    @State private var choosingProject = false
    @State private var choosingType = false
    // The fields the lists of projects and printer types drop down from on a large window.
    @State private var projectAnchor = rememberOrcaPickerAnchor()
    @State private var typeAnchor = rememberOrcaPickerAnchor()
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        printer: PhysicalPrinter,
        loadLists: @escaping @MainActor (PhysicalPrinter) async -> Printer3dOsListsOutcome,
        onBack: @escaping () -> Void,
        onSend: @escaping (Printer3dOsChoice) -> Void
    ) {
        self.printer = printer
        self.loadLists = loadLists
        self.onBack = onBack
        self.onSend = onSend
    }

    var body: some View {
        let colors = theme.colors
        let lists: Printer3dOsListsOutcome.Success? = if case .success(let success) = outcome { success } else { nil }
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("3DPrinterOS Cloud upload options"))
                .foregroundStyle(colors.textLabel)
                .font(theme.typography.body13)
                .padding(.vertical, 4)
            switch outcome {
            case nil:
                ProgressView()
                    .tint(colors.accent)
                    .padding(16)
            case .failure(let answer)?:
                Text(answer.message)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(.vertical, 8)
                OrcaButton(catalog.translate("Cancel"), onClick: onBack, style: .regular)
                    .orcaButtonFillsWidth()
                    .padding(.vertical, 12)
            case .success(let answer)?:
                OrcaSegmentedSwitch(
                    [catalog.translate("Single file"), catalog.translate("Project File")],
                    selectedIndex: toProject ? 1 : 0,
                    onSelect: { toProject = $0 == 1 }
                )
                .padding(.vertical, 8)
                if toProject {
                    Label(catalog.translate("Project:"))
                    if answer.projects.isEmpty {
                        OrcaTextField(project, onValueChange: { project = $0 })
                            .orcaPickerAnchor(projectAnchor)
                    } else {
                        OrcaTextField(project, onValueChange: { project = $0 }, trailing: {
                            Button { choosingProject = true } label: {
                                OrcaIconView(.dropDown, tint: colors.textSide, size: theme.dimensions.iconSmall)
                                    .padding(.horizontal, 8)
                            }
                            .buttonStyle(.iconClickable)
                            .accessibilityLabel(catalog.translate("Project:"))
                        })
                        .orcaPickerAnchor(projectAnchor)
                    }
                }
                Label(catalog.translate("Printer type:"))
                OrcaComboField(
                    printerType.map { answer.printerTypes[$0].description } ?? "",
                    enabled: !answer.printerTypes.isEmpty,
                    onClick: { choosingType = true }
                )
                .orcaPickerAnchor(typeAnchor)
                if answer.asksForPrinterType {
                    Text(catalog.translate("Printer type not found, please select manually."))
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                        .padding(.vertical, 4)
                }
                HStack(alignment: .center, spacing: 8) {
                    OrcaButton(catalog.translate("Cancel"), onClick: onBack, style: .regular)
                        .orcaButtonFillsWidth()
                    // ValidateOkButton(): OK waits for a printer type.
                    let chosenType = printerType
                    OrcaButton(catalog.translate("OK"), onClick: {
                        if let chosenType { onSend(answer.choice(project: toProject ? project : "", printerType: answer.printerTypes[chosenType])) }
                    }, enabled: chosenType != nil)
                    .orcaButtonFillsWidth()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 16)
        .task(id: printer) {
            outcome = nil
            let answer = await loadLists(printer)
            if Task.isCancelled { return }
            outcome = answer
            if case .success(let success) = answer { printerType = success.initialPrinterType(printerModel: printer.printerModel) }
        }
        .choiceListSheet(
            isPresented: choosingProject,
            title: catalog.translate("Project:"),
            items: lists?.projects.map(\.name) ?? [],
            onDismiss: { choosingProject = false },
            onChoose: {
                choosingProject = false
                project = $0
            },
            anchor: projectAnchor
        )
        .background {
            // The second list hangs on a view of its own, as SwiftUI presents one sheet per view.
            let descriptions = lists?.printerTypes.map(\.description) ?? []
            Color.clear.choiceListSheet(
                isPresented: choosingType,
                title: catalog.translate("Printer type:"),
                items: descriptions,
                onDismiss: { choosingType = false },
                onChoose: { picked in
                    choosingType = false
                    printerType = descriptions.firstIndex(of: picked)
                },
                anchor: typeAnchor
            )
        }
    }
}

private struct Label: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.body14)
            .padding(.top, 8)
            .padding(.bottom, 4)
    }
}
