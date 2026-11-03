// Port of :feature:setup SetupWizardScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI
import UIKit

/// OrcaSlicer's Setup Wizard with its printer and filament pages, laid out for
/// touch: printer cards by vendor, and filaments filtered with chips. [onClose]
/// runs once the wizard has done its work, after [onCreatePrinter] when its
/// "Create" asked for CreatePrinterPresetDialog.
///
/// iOS: a page of the app's navigation stack, with iOS's navigation bar for
/// OrcaPageTopBar. Its back button is the wizard's own (BackHandler): it goes
/// back a page, or closes the wizard as the view model decides, where iOS's
/// would leave the page whatever it showed; so the edge swipe that pops a
/// page is off here.
public struct SetupWizardRoute: View {
    private let viewModel: SetupWizardViewModel
    private let onClose: () -> Void
    private let onCreatePrinter: () -> Void
    /// A page covers the wizard, as the filament tab EditFilamentPresetDialog opens does.
    private let covered: Bool
    /// EditFilamentPresetDialog's "Edit Preset": the filament tab opens on the preset of the filament.
    private let onEditFilamentPreset: (_ filamentId: String, _ preset: String) -> Void

    public init(
        viewModel: SetupWizardViewModel,
        onClose: @escaping () -> Void,
        onCreatePrinter: @escaping () -> Void = {},
        covered: Bool = false,
        onEditFilamentPreset: @escaping (_ filamentId: String, _ preset: String) -> Void = { _, _ in }
    ) {
        self.viewModel = viewModel
        self.onClose = onClose
        self.onCreatePrinter = onCreatePrinter
        self.covered = covered
        self.onEditFilamentPreset = onEditFilamentPreset
    }

    public var body: some View {
        let state = viewModel.state
        SetupWizardScreen(state: state, viewModel: viewModel, covered: covered, onEditFilamentPreset: onEditFilamentPreset)
            // LaunchedEffect(state.finished)
            .onChange(of: state.finished, initial: true) { _, finished in
                if finished {
                    if viewModel.state.creatingPrinter { onCreatePrinter() }
                    onClose()
                }
            }
        // BackHandler(enabled = !state.finished) { viewModel.back() } is the
        // screen's back button, which stands for iOS's own.
    }
}

private struct SetupWizardScreen: View {
    let state: SetupUiState
    let viewModel: SetupWizardViewModel
    let covered: Bool
    let onEditFilamentPreset: (_ filamentId: String, _ preset: String) -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWebText) private var webText

    var body: some View {
        let colors = theme.colors
        VStack(spacing: 0) {
            ZStack {
                switch state.page {
                case .printers: PrinterPageContent(state: state, viewModel: viewModel)
                case .filaments: FilamentPageContent(page: state.filaments, viewModel: viewModel, covered: covered, onEditFilamentPreset: onEditFilamentPreset)
                case .stealth: StealthPageContent(enabled: state.stealthMode, onChange: { viewModel.setStealthMode($0) })
                }
                if state.applying {
                    Progress(text: SetupStrings.installing, scrim: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
            HStack(spacing: 8) {
                let printersOnly = state.start == .printers
                if state.page == .printers && printersOnly {
                    // guide/24's Create.
                    OrcaButton(SetupStrings.createPrinter, onClick: { viewModel.createPrinter() }, style: .regular, enabled: !state.applying)
                } else if state.page == .stealth || (state.page == .filaments && state.start != .filaments) {
                    OrcaButton(SetupStrings.back, onClick: { viewModel.back() }, style: .regular, enabled: !state.applying)
                }
                Spacer(minLength: 0)
                switch state.page {
                case .printers:
                    if printersOnly {
                        // guide/24's Cancel and Confirm.
                        OrcaButton(SetupStrings.cancel, onClick: { viewModel.back() }, style: .regular, enabled: !state.applying)
                        OrcaButton(SetupStrings.confirm, onClick: { viewModel.confirm() }, enabled: !state.loadingPrinters && !state.applying)
                    } else {
                        OrcaButton(SetupStrings.next, onClick: { viewModel.next() }, enabled: !state.loadingPrinters)
                    }
                // The whole guide's filament page shows Next, as guide/22 does without the network plug-in.
                case .filaments:
                    if state.wholeGuide {
                        OrcaButton(SetupStrings.next, onClick: { viewModel.next() }, enabled: !state.filaments.loading)
                    } else {
                        OrcaButton(
                            SetupStrings.finish,
                            onClick: { viewModel.finish() },
                            enabled: !state.filaments.loading && !state.applying
                        )
                    }
                case .stealth:
                    OrcaButton(SetupStrings.finish, onClick: { viewModel.finish() }, enabled: !state.applying)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(colors.window)
        // OrcaPageTopBar: iOS's navigation bar in the tab bar's colours, as the
        // app's pages have it, with the wizard's own back button.
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: { viewModel.back() }) {
                    Image(systemName: "chevron.backward")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel(SetupStrings.back)
            }
        }
        .toolbarBackground(colors.tabBar, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .wizardDialog(
            text: state.notice == .noPrinter ? SetupStrings.noPrinterSelected : nil,
            confirm: SetupStrings.ok,
            onConfirm: { viewModel.dismissNotice() },
            onDismiss: { viewModel.dismissNotice() }
        )
        .wizardDialog(
            text: state.notice == .noFilament ? SetupStrings.noFilamentSelected + "\n" + SetupStrings.useDefaultFilaments : nil,
            confirm: SetupStrings.yes,
            onConfirm: { viewModel.useDefaultFilaments() },
            onDismiss: { viewModel.dismissNotice() },
            dismiss: SetupStrings.no
        )
        .wizardDialog(text: state.error, confirm: SetupStrings.ok, onConfirm: { viewModel.dismissError() }, onDismiss: { viewModel.dismissError() })
    }

    private var title: String {
        switch state.page {
        case .printers: SetupStrings.printerSelection
        case .filaments: SetupStrings.filamentSelection
        case .stealth: webText("orca3", "Stealth Mode")
        }
    }
}

private struct PrinterPageContent: View {
    let state: SetupUiState
    let viewModel: SetupWizardViewModel
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if state.loadingPrinters {
            Progress(text: SetupStrings.loading)
        } else {
            let colors = theme.colors
            let vendors = state.vendors
            // The grid's keys of the vendors' banners.
            let keyed = vendors.map { (key: "vendor:\($0.vendor)", vendor: $0) }
            ScrollViewReader { grid in
                VStack(spacing: 0) {
                    SearchField(value: state.keyword, onValueChange: { viewModel.setKeyword($0) })
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                    // The desktop page's vendor sidebar: a vendor scrolls into view.
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(keyed, id: \.vendor.vendor) { key, vendor in
                                let selected = vendor.models.count { state.chosen.contains($0.id) }
                                ToggleChip(
                                    label: selected > 0 ? "\(PrinterPage.vendorTitle(vendor.vendor)) · \(selected)" : PrinterPage.vendorTitle(vendor.vendor),
                                    checked: selected > 0,
                                    onClick: { withAnimation { grid.scrollTo(key, anchor: .top) } },
                                    role: .button
                                )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .fixedSize(horizontal: false, vertical: true)
                    if vendors.isEmpty {
                        Text(SetupStrings.nothingFound)
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body14)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 8, alignment: .top)], spacing: 8) {
                            ForEach(keyed, id: \.key) { _, vendor in
                                Section {
                                    ForEach(vendor.models, id: \.id) { model in
                                        PrinterCard(model: model, checked: state.chosen.contains(model.id)) { viewModel.toggleModel(model.id) }
                                    }
                                } header: {
                                    VendorHeader(vendor: vendor, chosen: state.chosen) { viewModel.toggleVendor(vendor) }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }
}

/// CreateVendorBlock(): the vendor's banner with "selected / all" and its check box.
private struct VendorHeader: View {
    let vendor: PrinterVendor
    let chosen: Set<String>
    let onToggle: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let selected = vendor.models.count { chosen.contains($0.id) }
        let title = PrinterPage.vendorTitle(vendor.vendor)
        let checked: Bool? = switch selected {
        case 0: false
        case vendor.models.count: true
        default: nil
        }
        HStack(spacing: 0) {
            Text(title)
                .foregroundStyle(colors.text)
                .font(theme.typography.head15)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(SetupStrings.selectedCount(selected, vendor.models.count))
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
            OrcaCheckBox(checked: checked, onCheckedChange: { _ in onToggle() })
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

/// CreatePrinterBlock(): the model's cover, name, and nozzle diameters; a tap chooses the model.
private struct PrinterCard: View {
    let model: SetupPrinterModel
    let checked: Bool
    let onToggle: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shape = theme.shapes.compact
        Toggle(isOn: Binding(get: { checked }, set: { _ in onToggle() })) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    Cover(path: model.cover)
                    OrcaCheckBox(checked: checked, onCheckedChange: nil)
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                Text(PrinterPage.modelTitle(model))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .lineLimit(2)
                    .padding(.top, 4)
                Text(SetupStrings.nozzles(model.nozzleDiameters.joined(separator: " · ")))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body11)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(checked ? colors.accentSubtle : colors.window, in: shape)
            .overlay(shape.strokeBorder(checked ? colors.accent : colors.border, lineWidth: checked ? 2 : 1))
            .clipShape(shape)
        }
        .toggleStyle(RowToggleStyle(in: shape))
    }
}

/// The covers are small PNG files; decoded ones are kept while the process lives.
@MainActor private let covers: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 160
    return cache
}()

private struct Cover: View {
    let path: String
    /// produceState(covers.get(path), path): the picture of the path it was decoded for.
    @State private var bitmap: (path: String, image: UIImage?)?

    var body: some View {
        let image = if let bitmap, bitmap.path == path { bitmap.image } else { covers.object(forKey: path as NSString) }
        // Box(modifier) until the picture is there.
        ZStack {
            Color.clear
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: path) {
            if let cached = covers.object(forKey: path as NSString) {
                bitmap = (path, cached)
                return
            }
            let decoded = await Task.detached { UIImage(contentsOfFile: path)?.preparingForDisplay() }.value
            if Task.isCancelled { return }
            if let decoded { covers.setObject(decoded, forKey: path as NSString) }
            bitmap = (path, decoded)
        }
    }
}

/// guide/4orca: what Stealth Mode does, and its check box.
private struct StealthPageContent: View {
    let enabled: Bool
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWebText) private var webText

    var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(
                    webText(
                        "orca4",
                        "This disables all cloud features, including Orca Cloud profile syncing. Users who prefer to work entirely offline can enable this option."
                    )
                )
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
                Text(webText("orca12", "Note: When Stealth Mode is enabled, your user profiles will not be backed up to Orca Cloud."))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                Toggle(isOn: Binding(get: { enabled }, set: { onChange($0) })) {
                    HStack(spacing: 0) {
                        OrcaCheckBox(checked: enabled, onCheckedChange: nil)
                        Text(webText("orca5", "Enable Stealth Mode."))
                            .foregroundStyle(colors.text)
                            .font(theme.typography.body14)
                    }
                    .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
                }
                .toggleStyle(RowToggleStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .orcaContentWidth(OrcaPageWidth.text)
            .padding(16)
        }
    }
}

/// The filament page (guide/22): the custom filaments, the filters and the
/// filaments they list. A phone has them in one list; a larger window lays the
/// filaments out in columns, and a large one puts the filters in a pane beside
/// them, as the desktop page has its filter block over a wide table.
private struct FilamentPageContent: View {
    let page: FilamentPageState
    let viewModel: SetupWizardViewModel
    let covered: Bool
    let onEditFilamentPreset: (_ filamentId: String, _ preset: String) -> Void
    @Environment(\.orcaTheme) private var theme
    @Environment(\.orcaWindowLayout) private var layout

    var body: some View {
        ZStack {
            if page.loading {
                Progress(text: SetupStrings.loading)
            } else {
                list
            }
        }
        // iOS: the dialogs stay while the page loads the filaments again after
        // a change, where Kotlin's return before them closes and reopens them.
        .modifier(CustomFilamentDialogs(viewModel: viewModel, covered: covered, onEditFilamentPreset: onEditFilamentPreset))
    }

    /// iOS: LazyVerticalGrid's items of the whole line (GridItemSpan(maxLineSpan))
    /// are the header of the grid's section, which spans its columns.
    @ViewBuilder private var list: some View {
        let listed = page.listedLines
        // GridCells.Adaptive(minSize = FILAMENT_COLUMN_WIDTH)
        let columns = [GridItem(.adaptive(minimum: filamentColumnWidth), spacing: 0, alignment: .topLeading)]
        switch layout {
        case .compact:
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // item(key = "custom")
                    CustomFilaments(viewModel: viewModel)
                    // item(key = "filters")
                    FilamentFilters(page: page, visible: listed.count, viewModel: viewModel, wrap: false)
                    if listed.isEmpty { NothingFound() }
                    ForEach(listed, id: \.self) { index in FilamentLineRow(page: page, index: index, viewModel: viewModel) }
                }
                .padding(.bottom, 12)
            }
        case .medium:
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                    Section {
                        ForEach(listed, id: \.self) { index in FilamentLineRow(page: page, index: index, viewModel: viewModel) }
                    } header: {
                        VStack(alignment: .leading, spacing: 0) {
                            // item(key = "custom")
                            CustomFilaments(viewModel: viewModel)
                            // item(key = "filters")
                            FilamentFilters(page: page, visible: listed.count, viewModel: viewModel, wrap: false)
                            if listed.isEmpty { NothingFound() }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.bottom, 12)
            }
        case .expanded:
            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        CustomFilaments(viewModel: viewModel)
                        FilamentFilters(page: page, visible: listed.count, viewModel: viewModel, wrap: true)
                    }
                    .padding(.bottom, 12)
                }
                .frame(width: filterPaneWidth)
                .frame(maxHeight: .infinity)
                // VerticalDivider
                Rectangle()
                    .fill(theme.colors.separator)
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                        Section {
                            ForEach(listed, id: \.self) { index in FilamentLineRow(page: page, index: index, viewModel: viewModel) }
                        } header: {
                            if listed.isEmpty {
                                NothingFound()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// "Custom Filaments" with its "Create New" and the filaments the user made, each with its edit button.
private struct CustomFilaments: View {
    let viewModel: SetupWizardViewModel
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(SetupStrings.customFilaments)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrcaButton(
                    SetupStrings.createNewFilament,
                    onClick: { viewModel.openCreateFilament() },
                    style: .regular
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            ForEach(viewModel.custom.indices, id: \.self) { index in
                let filament = viewModel.custom[index]
                HStack(spacing: 0) {
                    Text(filament.name)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrcaIconButton(
                        .edit,
                        contentDescription: catalog.translate("Edit Filament"),
                        onClick: { viewModel.editFilament(filament.id) }
                    )
                }
                .padding(.leading, 16)
                .padding(.trailing, 4)
            }
        }
        .padding(.top, 4)
    }
}

/// The filters of the page (printer, type, vendor), the search, which lines
/// show, and UpdateStats()'s count with "All" and "Clear all". `wrap` lays the
/// chips out in lines, as the pane beside the filaments has the height for them.
private struct FilamentFilters: View {
    let page: FilamentPageState
    let visible: Int
    let viewModel: SetupWizardViewModel
    let wrap: Bool
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            FilterChips(
                title: SetupStrings.printer,
                items: Array(page.models.indices),
                label: { page.models[$0].id },
                checked: { page.machines.contains($0) },
                allChecked: page.machines.count == page.models.count,
                onToggle: { viewModel.toggleMachine($0) },
                onToggleAll: { viewModel.toggleAllMachines() },
                wrap: wrap
            )
            FilterChips(
                title: SetupStrings.filamentType,
                items: page.types,
                label: { $0 },
                checked: { page.checkedTypes.contains($0) },
                allChecked: page.checkedTypes.count == page.types.count,
                onToggle: { viewModel.toggleType($0) },
                onToggleAll: { viewModel.toggleAllTypes() },
                wrap: wrap
            )
            FilterChips(
                title: SetupStrings.vendor,
                items: page.vendors,
                label: { $0 },
                checked: { page.checkedVendors.contains($0) },
                allChecked: page.checkedVendors.count == page.vendors.count,
                onToggle: { viewModel.toggleFilamentVendor($0) },
                onToggleAll: { viewModel.toggleAllFilamentVendors() },
                wrap: wrap
            )
            SearchField(value: page.search, onValueChange: { viewModel.setSearch($0) })
                .padding(.horizontal, 12)
                .padding(.top, 8)
            OrcaChoiceChips(
                [SetupStrings.showAll, SetupStrings.showChecked, SetupStrings.showUnchecked],
                selected: page.filter.ordinal,
                onSelect: { viewModel.setFilter(FilamentFilter.allCases[$0]) }
            )
            .padding(.top, 8)
            // UpdateStats(): checked / all [shown].
            HStack(spacing: 0) {
                Text(
                    page.lines.count > visible
                        ? SetupStrings.selectedCountFiltered(page.checked.count, page.lines.count, visible)
                        : SetupStrings.selectedCount(page.checked.count, page.lines.count)
                )
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
                .frame(maxWidth: .infinity, alignment: .leading)
                OrcaLink(SetupStrings.all, onClick: { viewModel.checkListed(true) })
                Spacer()
                    .frame(width: 16)
                OrcaLink(SetupStrings.clearAll, onClick: { viewModel.checkListed(false) })
            }
            .padding(.horizontal, 16)
            if !wrap {
                Rectangle()
                    .fill(colors.separator)
                    .frame(height: 1)
            }
        }
        .padding(.top, 4)
    }
}

/// A filament of the list: its check box, name, vendor and type.
///
/// iOS: Kotlin's composable FilamentLine; a Swift type cannot share the name
/// of the page's FilamentLine (SetupPages.swift), as a Kotlin function can.
private struct FilamentLineRow: View {
    let page: FilamentPageState
    let index: Int
    let viewModel: SetupWizardViewModel
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let line = page.lines[index]
        Toggle(isOn: Binding(get: { page.checked.contains(index) }, set: { _ in viewModel.toggleLine(index) })) {
            HStack(spacing: 0) {
                OrcaCheckBox(checked: page.checked.contains(index), onCheckedChange: nil)
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.name)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .lineLimit(1)
                    Text(verbatim: "\(line.vendor) · \(line.type)")
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body11)
                        .orcaFirstLine()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 4)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .toggleStyle(RowToggleStyle())
    }
}

private struct NothingFound: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(SetupStrings.nothingFound)
            .foregroundStyle(theme.colors.textSide)
            .font(theme.typography.body14)
            .padding(16)
    }
}

/// The least width of a column of filaments, which a name and its vendor fit.
private let filamentColumnWidth: CGFloat = 280

/// The pane of the filters beside the filaments.
private let filterPaneWidth: CGFloat = 360

/// The dialog on top of the filament page, which presents what shows over it:
/// iOS presents an alert or a sheet over a sheet only from within it.
private enum FilamentDialogLayer {
    case page, create, edit, addPreset
}

/// The dialogs the "Custom Filaments" of the filament page open.
///
/// CreateFilamentDialog, EditFilamentDialog and AddFilamentPresetDialog over
/// it are sheets; the question and the problem show over whichever of them is
/// on top, and over the page while none is.
private struct CustomFilamentDialogs: ViewModifier {
    let viewModel: SetupWizardViewModel
    let covered: Bool
    let onEditFilamentPreset: (_ filamentId: String, _ preset: String) -> Void

    func body(content: Content) -> some View {
        // Plater::priv::on_modify_filament(): the dialog is there again once the
        // filament tab it opened a preset on closes (ParamsDialog's EVT_MODIFY_FILAMENT).
        let editing = covered ? nil : viewModel.editingFilament
        let top: FilamentDialogLayer =
            if viewModel.creatingFilament {
                .create
            } else if editing != nil {
                viewModel.addingFilamentPreset ? .addPreset : .edit
            } else {
                .page
            }
        content
            // The dialog closes itself once the filament is made, so a question that
            // the user refuses keeps what they have filled in.
            .createFilamentDialog(
                isPresented: viewModel.creatingFilament,
                loadOptions: { await viewModel.filamentOptions($0, $1) },
                onCreate: { viewModel.createFilament($0) },
                onDismiss: { viewModel.closeCreateFilament() },
                above: FilamentPrompts(viewModel: viewModel, shown: top == .create)
            )
            .editFilamentDialog(
                filamentId: editing,
                loadPresets: { await viewModel.filamentPresets($0) },
                onEditPreset: { preset in
                    if let editing { onEditFilamentPreset(editing, preset) }
                },
                onDeletePreset: { viewModel.deleteFilamentPreset($0) },
                onDismiss: { viewModel.closeEditFilament() },
                revision: viewModel.filamentPresetsRevision,
                onAddPreset: { viewModel.openAddFilamentPreset() },
                onDeleteFilament: { viewModel.deleteFilament() },
                above: EditFilamentAbove(viewModel: viewModel, filamentId: editing, top: top)
            )
            .createPresetSuccessfulDialog(
                isPresented: viewModel.filamentCreated,
                printer: false,
                onOk: { viewModel.dismissFilamentCreated() },
                onDismiss: { viewModel.dismissFilamentCreated() }
            )
            .modifier(FilamentPrompts(viewModel: viewModel, shown: top == .page))
    }
}

/// What EditFilamentDialog shows over it: AddFilamentPresetDialog while it is
/// open, and the question and the problem while it is on top.
private struct EditFilamentAbove: ViewModifier {
    let viewModel: SetupWizardViewModel
    let filamentId: String?
    let top: FilamentDialogLayer

    func body(content: Content) -> some View {
        content
            .addFilamentPresetDialog(
                filamentId: viewModel.addingFilamentPreset ? filamentId : nil,
                loadSources: { await viewModel.filamentPresetSources($0) },
                onAdd: { viewModel.addFilamentPreset($0, $1) },
                onDismiss: { viewModel.closeAddFilamentPreset() },
                above: FilamentPrompts(viewModel: viewModel, shown: top == .addPreset)
            )
            .modifier(FilamentPrompts(viewModel: viewModel, shown: top == .edit))
    }
}

/// The question the creation or the deletion waits for, and the problem it
/// met, over the dialog that is on top (`shown`).
///
/// The problem is iOS's alert: Create Filament over the text, which an alert
/// shows in its own colour, not the error colour.
private struct FilamentPrompts: ViewModifier {
    let viewModel: SetupWizardViewModel
    let shown: Bool
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content
            .settingsQuestionDialog(dialog: shown ? viewModel.filamentQuestion : nil, onAnswer: { viewModel.answerFilamentQuestion($0) })
            .dialogAlert(catalog.translate("Create Filament"), value: shown ? viewModel.filamentProblem : nil) { _ in
                Button(catalog.translate("OK")) { viewModel.dismissFilamentProblem() }
            } message: { problem in
                Text(catalog.translate(problem))
            }
    }
}

/// A filter of the filament page: "All" and a chip per value, in one scrolling line or, with `wrap`, in lines.
private struct FilterChips<T: Hashable>: View {
    let title: String
    let items: [T]
    let label: (T) -> String
    let checked: (T) -> Bool
    let allChecked: Bool
    let onToggle: (T) -> Void
    let onToggleAll: () -> Void
    var wrap = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Text(title)
            .foregroundStyle(colors.textSide)
            .font(theme.typography.body12)
            .padding(.leading, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
        if wrap {
            FlowRow(horizontalSpacing: 8, verticalSpacing: 8) { chips }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { chips }
                    .padding(.horizontal, 12)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    @ViewBuilder private var chips: some View {
        ToggleChip(label: SetupStrings.all, checked: allChecked, onClick: onToggleAll)
        ForEach(items, id: \.self) { item in
            ToggleChip(label: label(item), checked: checked(item), onClick: { onToggle(item) })
        }
    }
}

/// Compose's semantic Role of a chip: a check box, or a button.
private enum Role {
    case checkbox, button
}

private struct ToggleChip: View {
    let label: String
    let checked: Bool
    let onClick: () -> Void
    var role: Role = .checkbox
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if role == .checkbox {
            Toggle(isOn: Binding(get: { checked }, set: { _ in onClick() })) { chip }
                .toggleStyle(RowToggleStyle(in: chipShape))
        } else {
            Button(action: onClick) { chip }
                .buttonStyle(.clickable(in: chipShape))
        }
    }

    private var chipShape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .circular) }

    private var chip: some View {
        let colors = theme.colors
        let shape = chipShape
        return Text(label)
            .foregroundStyle(checked ? colors.onAccent : colors.text)
            .font(theme.typography.body13)
            .orcaFirstLine()
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(checked ? colors.accent : Color.clear, in: shape)
            .overlay(shape.strokeBorder(checked ? colors.accent : colors.border, lineWidth: 1))
            .contentShape(shape)
    }
}

private struct SearchField: View {
    let value: String
    let onValueChange: (String) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            OrcaIconView(.search, tint: colors.textSide, size: theme.dimensions.iconSmall)
            ZStack(alignment: .leading) {
                if value.isEmpty {
                    Text(SetupStrings.search)
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body14)
                        .accessibilityHidden(true)
                }
                TextField("", text: Binding(get: { value }, set: { onValueChange($0) }))
                    .textFieldStyle(.plain)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .tint(colors.accent)
                    .accessibilityLabel(SetupStrings.search)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)
            if !value.isEmpty {
                OrcaIconButton(.cross, contentDescription: SetupStrings.clearSearch, onClick: { onValueChange("") })
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(colors.buttonBackground, in: RoundedRectangle(cornerRadius: 20, style: .circular))
    }
}

private struct Progress: View {
    let text: String
    var scrim = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ZStack {
            if scrim {
                colors.window.opacity(0.85)
                    // Blocks taps on the page underneath.
                    .contentShape(Rectangle())
                    .onTapGesture {}
            }
            VStack(spacing: 0) {
                ProgressView()
                    .controlSize(.large)
                    .tint(colors.accent)
                Text(text)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// AlertDialog of the wizard's notices and errors: iOS's alert, shown while
/// `text` is set, under the title Error; `dismiss`, when it has one, is its
/// cancel button. An alert has no room for OrcaButtons and keeps iOS's colours.
private struct WizardDialog: ViewModifier {
    let text: String?
    let confirm: String
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    var dismiss: String?

    func body(content: Content) -> some View {
        content.dialogAlert(SetupStrings.error, value: text) { _ in
            Button(confirm, action: onConfirm)
            if let dismiss {
                Button(dismiss, role: .cancel, action: onDismiss)
            }
        } message: { text in
            Text(text)
        }
    }
}

extension View {
    /// WizardDialog while `text` is set.
    fileprivate func wizardDialog(
        text: String?,
        confirm: String,
        onConfirm: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        dismiss: String? = nil
    ) -> some View {
        modifier(WizardDialog(text: text, confirm: confirm, onConfirm: onConfirm, onDismiss: onDismiss, dismiss: dismiss))
    }
}

