// Port of :feature:objecttable ObjectTableScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import Observation
import SwiftUI

/// What the table does to the plate and to its settings tabs (ObjectGridTable).
@MainActor
final class ObjectTableActions {
    let select: (ObjectTableRow) -> Void
    let change: (ObjectTableRow, ObjectTableColumn, String) -> Void
    let reset: (ObjectTableRow, ObjectTableColumn) -> Void
    let setPrintable: (ScenePath, Bool) -> Void
    let setFilament: (ObjectTableRow, Int) -> Void
    let rename: (ObjectTableRow, String) -> Void
    /// The side panel's requests, which stay on the row's item.
    let requestSettings: (SettingsItem, SettingsRequest) -> Void
    let answer: (PresetKind, Bool) -> Void
    let dismissNotice: (PresetKind) -> Void
    let tooltip: @MainActor (PresetKind, String) async -> [OrcaText]
    let checkPresetName: @MainActor (PresetKind, String) async -> PresetNameOutcome
    let compatibleChoices: @MainActor (PresetKind, String) async -> PresetNamesOutcome
    let bedShape: @MainActor () async -> BedShapeOutcome
    let gcodePlaceholders: @MainActor (PresetKind, String) async -> GcodePlaceholdersOutcome
    let gcodePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo

    init(
        select: @escaping (ObjectTableRow) -> Void,
        change: @escaping (ObjectTableRow, ObjectTableColumn, String) -> Void,
        reset: @escaping (ObjectTableRow, ObjectTableColumn) -> Void,
        setPrintable: @escaping (ScenePath, Bool) -> Void,
        setFilament: @escaping (ObjectTableRow, Int) -> Void,
        rename: @escaping (ObjectTableRow, String) -> Void,
        requestSettings: @escaping (SettingsItem, SettingsRequest) -> Void,
        answer: @escaping (PresetKind, Bool) -> Void,
        dismissNotice: @escaping (PresetKind) -> Void,
        tooltip: @escaping @MainActor (PresetKind, String) async -> [OrcaText],
        checkPresetName: @escaping @MainActor (PresetKind, String) async -> PresetNameOutcome,
        compatibleChoices: @escaping @MainActor (PresetKind, String) async -> PresetNamesOutcome,
        bedShape: @escaping @MainActor () async -> BedShapeOutcome,
        gcodePlaceholders: @escaping @MainActor (PresetKind, String) async -> GcodePlaceholdersOutcome,
        gcodePlaceholder: @escaping @MainActor (String, Bool) async -> GcodePlaceholderInfo
    ) {
        self.select = select
        self.change = change
        self.reset = reset
        self.setPrintable = setPrintable
        self.setFilament = setFilament
        self.rename = rename
        self.requestSettings = requestSettings
        self.answer = answer
        self.dismissNotice = dismissNotice
        self.tooltip = tooltip
        self.checkPresetName = checkPresetName
        self.compatibleChoices = compatibleChoices
        self.bedShape = bedShape
        self.gcodePlaceholders = gcodePlaceholders
        self.gcodePlaceholder = gcodePlaceholder
    }

    /// The actions of the tab of [item], whose requests go to that item; none for no item.
    func settingsOf(_ item: SettingsItem?) -> SettingsActions {
        SettingsActions(
            request: { [requestSettings] _, request in
                if let item { requestSettings(item, request) }
            },
            answer: answer,
            dismissNotice: dismissNotice,
            tooltip: tooltip,
            checkPresetName: checkPresetName,
            compatibleChoices: compatibleChoices,
            bedShape: bedShape,
            // The tab of an object or a volume has no printable area.
            setBedShape: { _ in },
            gcodePlaceholders: gcodePlaceholders,
            gcodePlaceholder: gcodePlaceholder
        )
    }
}

/// OrcaSlicer's Parameter Table (ObjectTableDialog "Object/Part Settings"):
/// every object of the plate and the volumes of the objects that have several,
/// with their printable state, plate, name, filament and the settings they
/// override most often. [openOn] is the row Plater::PopupObjectTable() selects.
public struct ObjectTableRoute: View {
    private let viewModel: ObjectTableViewModel
    private let onBack: () -> Void
    private let openOn: SettingsItem?

    public init(viewModel: ObjectTableViewModel, onBack: @escaping () -> Void, openOn: SettingsItem? = nil) {
        self.viewModel = viewModel
        self.onBack = onBack
        self.openOn = openOn
    }

    public var body: some View {
        let viewModel = self.viewModel
        ObjectTableScreen(
            state: viewModel.state,
            onBack: onBack,
            openOn: openOn,
            actions: ObjectTableActions(
                select: { viewModel.select($0) },
                change: { viewModel.change($0, $1, $2) },
                reset: { viewModel.reset($0, $1) },
                setPrintable: { viewModel.setPrintable($0, $1) },
                setFilament: { viewModel.setFilament($0, $1) },
                rename: { viewModel.rename($0, $1) },
                requestSettings: { viewModel.requestSettings($0, $1) },
                answer: { viewModel.answerSettingsQuestion($0, $1) },
                dismissNotice: { viewModel.dismissSettingsNotice($0) },
                tooltip: { await viewModel.settingTooltip($0, $1) },
                checkPresetName: { await viewModel.checkPresetName($0, $1) },
                compatibleChoices: { await viewModel.compatiblePresetChoices($0, $1) },
                bedShape: { await viewModel.bedShape() },
                gcodePlaceholders: { await viewModel.gcodePlaceholders($0, $1) },
                gcodePlaceholder: { await viewModel.gcodePlaceholder($0, $1) }
            )
        )
    }
}

/// The grid of ObjectTablePanel as a phone shows it: the name column stays at
/// the start while the other columns scroll sideways under their headers, and
/// a cell edits in place (a check box), in a list (the filament, the brim) or
/// in a small dialog (a number, the name). The panel beside the desktop grid
/// (ObjectTableSettings), the settings of the selected cell's row on the page
/// of its setting, docks beside the grid where the window is wide and opens as
/// a sheet (a dialog on a tablet in portrait) from the bar otherwise.
///
/// iOS: a page of the app's navigation stack, with iOS's navigation bar in the
/// tab bar's colours for OrcaPageTopBar, as the app's pages have it, and the
/// panel's button at its end. The bar's back button is iOS's own, whose
/// gesture closes the page, which is what `onBack` does on Android.
struct ObjectTableScreen: View {
    let state: ObjectTableUiState
    let onBack: () -> Void
    let openOn: SettingsItem?
    let actions: ObjectTableActions
    // iOS: rememberSaveable's values are the view's state, which lives as long
    // as the page; SelectionSaver and OrderSaver kept the selection and the
    // order across Android's configuration changes, which iOS does not make.
    @State private var order = ObjectTableOrder()
    @State private var opened = false
    @State private var selection: TableSelection?
    @State private var panelOpen = false
    // rememberLazyListState()
    @State private var list = TableListState()
    // rememberSettingsTab() of the tab of an object and of a volume.
    @State private var objectTab = SettingsTabUi()
    @State private var partTab = SettingsTabUi()
    // The window's height, which the panel's dialog takes its share of.
    @State private var windowHeight: CGFloat = 0
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(state: ObjectTableUiState, onBack: @escaping () -> Void, openOn: SettingsItem?, actions: ObjectTableActions) {
        self.state = state
        self.onBack = onBack
        self.openOn = openOn
        self.actions = actions
        _selection = State(initialValue: openOn.map { TableSelection(item: $0, column: nil) })
    }

    var body: some View {
        let colors = theme.colors
        let objects = LinkedHashMap(state.objects.map { ($0.mesh, $0) })
        // The names the rows sort by and show: ModelObject::name and ModelVolume::name, as the object list names them.
        let names = LinkedHashMap(
            state.rows.map { row -> (SettingsItem, String) in
                let plateObject = objects[row.mesh]
                let volume = row.volume
                let name =
                    if let plateObject {
                        if let volume { plateObject.volumeName(at: volume, catalog: catalog) } else { plateObject.displayName() }
                    } else {
                        ""
                    }
                return (row.item, name)
            }
        )
        let nameOf = { (row: ObjectTableRow) in names[row.item] ?? "" }
        let rows = order.arrange(state.rows)
        let selectedRow = rows.first { $0.item == selection?.item }
        // OnSelectCell(): no panel for the header or the filament column.
        let panelShown = selectedRow != nil && selection?.column != .filament
        let selectedTab: SettingsTabUi? = if let selectedRow, panelShown { selectedRow.volume == nil ? objectTab : partTab } else { nil }
        let select: (ObjectTableRow, ObjectTableColumn) -> Void = { row, column in
            if selection != TableSelection(item: row.item, column: column) {
                selection = TableSelection(item: row.item, column: column)
                actions.select(row)
            }
        }
        // The panel docks beside the grid on a large window, where the settings
        // pages list their pages beside the page too; otherwise it opens over it.
        let docked = layout == .expanded
        let sheet = docked || !panelOpen || selectedTab == nil
            ? nil
            : selectedRow.map { row in PanelSheet(item: row.item, name: names[row.item], column: selection?.column) }
        // iOS: the Row's windowInsetsPadding is the safe area, which the views keep to.
        HStack(spacing: 0) {
            ObjectGrid(
                rows: rows,
                names: names,
                filaments: state.filaments,
                enabled: state.enabled,
                selection: selection,
                list: list,
                onSelect: select,
                onSort: { column in order = order.by(column, state.rows, nameOf) },
                actions: actions
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if docked {
                // VerticalDivider
                Rectangle()
                    .fill(colors.separator)
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
                RowSettingsPanel(
                    name: selectedRow.flatMap { names[$0.item] },
                    column: selection?.column,
                    item: selectedRow?.item,
                    tab: selectedTab,
                    actions: actions
                )
                .frame(width: dockedPanelWidth)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(colors.window)
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { windowHeight = $0 }
        }
        .rememberSettingsTab(objectTab, state: state.objectTab, actions: actions.settingsOf(selectedRow?.item.takeIf(\.isObject)), enabled: state.enabled)
        .rememberSettingsTab(partTab, state: state.partTab, actions: actions.settingsOf(selectedRow?.item.takeIf(\.isVolume)), enabled: state.enabled)
        .navigationTitle(catalog.translate("Object/Part Settings"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !docked {
                ToolbarItem(placement: .topBarTrailing) {
                    OrcaIconButton(
                        .cog,
                        contentDescription: ObjectTableStrings.objectTableRowSettings,
                        onClick: { panelOpen = true },
                        enabled: panelShown,
                        tint: colors.onTabBar
                    )
                }
            }
        }
        .toolbarBackground(colors.tabBar, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        // ObjectTableDialog::Popup(): sort_by_default(), then SetSelection() selects the row and makes it visible.
        .task {
            if opened { return }
            opened = true
            order = order.byDefault(state.rows, nameOf)
            if let row = order.arrange(state.rows).first(where: { $0.item == openOn }) { list.scrollToItem(row.key) }
        }
        // A sheet whose row went away stays closed for the next row selected.
        .onChange(of: sheet != nil, initial: true) {
            if sheet == nil { panelOpen = false }
        }
        // A dialog the width of a settings page on a tablet in portrait.
        .orcaSheet(value: sheet, onDismissRequest: { panelOpen = false }, dialogWidth: OrcaPageWidth.settings, skipPartiallyExpanded: true) { sheet in
            RowSettingsPanel(
                name: sheet.name,
                column: sheet.column,
                item: sheet.item,
                tab: sheet.item.isVolume ? partTab : objectTab,
                actions: actions
            )
            // iOS: a phone's sheet is as tall as its detent, which the panel
            // fills; the dialog of a larger window is as tall as its content,
            // which is the panel's share of the window.
            .frame(maxWidth: .infinity)
            .frame(height: layout == .compact ? nil : windowHeight * sheetHeight, alignment: .topLeading)
            .frame(maxHeight: layout == .compact ? .infinity : nil, alignment: .topLeading)
            // iOS: a sheet presents what opens over it, so the message boxes
            // of the panel are the sheet's own while it is open.
            .settingsTabDialogs(objectTab)
            .settingsTabDialogs(partTab)
        }
        // The message boxes of the table's edits and of the panel, which the tab of the row's item raises.
        .background {
            if sheet == nil {
                Color.clear
                    .settingsTabDialogs(objectTab)
                    .settingsTabDialogs(partTab)
            }
        }
    }
}

/// iOS: what the panel's sheet shows, which it keeps while it goes away: the
/// row's item and name, and the column of the selected cell.
private struct PanelSheet: Equatable {
    let item: SettingsItem
    let name: String?
    let column: ObjectTableColumn?
}

/// iOS: LazyListState of the grid's rows, for what the screen asks of it: the
/// row it scrolls to the top (scrollToItem()), by the row's key, which the
/// grid's ScrollViewReader scrolls to once the rows stand in their order.
@MainActor
@Observable
private final class TableListState {
    /// The row asked for last, and which request it was.
    private(set) var request: ScrollRequest?

    struct ScrollRequest: Equatable {
        let key: String
        let count: Int
    }

    func scrollToItem(_ key: String) {
        request = ScrollRequest(key: key, count: (request?.count ?? 0) + 1)
    }
}

/// ObjectGrid: the header row, then a row for each object and volume.
///
/// iOS: Kotlin gives the header and every row a sideways scroll of their own
/// over one ScrollState, beside a name cell that stands outside it. Here one
/// sideways ScrollView holds the header and, under it, the vertical ScrollView
/// of the rows (a lazy stack, as LazyColumn builds the rows in view alone), so
/// the columns stay under their headers by layout and the header stays over
/// the rows; the name cells are in the sideways scroll too and keep to its
/// start (pinnedToStart()), over the cells that pass under them. A window
/// wider than the columns is filled by the rows, as fillMaxWidth(). The
/// scroll views bounce at their ends as iOS's do, the name column with the
/// rows at the start of the columns.
private struct ObjectGrid: View {
    let rows: [ObjectTableRow]
    let names: LinkedHashMap<SettingsItem, String>
    let filaments: [ObjectTableFilament]
    let enabled: Bool
    let selection: TableSelection?
    let list: TableListState
    let onSelect: (ObjectTableRow, ObjectTableColumn) -> Void
    let onSort: (ObjectTableColumn) -> Void
    let actions: ObjectTableActions
    // The cell whose number or name a dialog edits.
    @State private var editing: EditedCell?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let edited = editing
        // One sideways scroll for the header and every row, so the columns stay under their headers.
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                HeaderRow(onSort: onSort)
                // HorizontalDivider
                Rectangle()
                    .fill(colors.separator)
                    .frame(height: 1)
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(rows, id: \.key) { row in
                                VStack(alignment: .leading, spacing: 0) {
                                    GridRow(
                                        row: row,
                                        name: names[row.item] ?? "",
                                        filaments: filaments,
                                        enabled: enabled,
                                        selected: selection?.item == row.item,
                                        selectedColumn: selection.flatMap { $0.item == row.item ? $0.column : nil },
                                        onSelect: { column in onSelect(row, column) },
                                        onEdit: { column in
                                            onSelect(row, column)
                                            editing = EditedCell(row: row, column: column)
                                        },
                                        actions: actions
                                    )
                                    // HorizontalDivider
                                    Rectangle()
                                        .fill(colors.separator.opacity(0.5))
                                        .frame(height: 1)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    // list.scrollToItem(index)
                    .onChange(of: list.request) {
                        if let request = list.request { proxy.scrollTo(request.key, anchor: .top) }
                    }
                }
            }
            // fillMaxWidth() of the header and the rows, in a window wider than the columns.
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in max(width, tableWidth) }
        }
        .scrollIndicators(.hidden)
        // iOS: a scroll view draws on beside it, under the cutout of a phone on
        // its side; the cells end at the grid's sides, as Kotlin's scroll
        // clips them, and run on under the home indicator as iOS's lists do.
        .mask { Rectangle().ignoresSafeArea(edges: .bottom) }
        .renameDialog(
            name: edited.flatMap { $0.column == .name ? names[$0.row.item] ?? "" : nil },
            onDismiss: { editing = nil },
            onRename: { renamed in
                editing = nil
                if let edited { actions.rename(edited.row, renamed) }
            }
        )
        .valueDialog(
            edit: edited.flatMap { cell in
                cell.column == .name
                    ? nil
                    : ValueEdit(
                        title: columnLabel(cell.column, catalog),
                        name: names[cell.row.item] ?? "",
                        value: cellText(cell.row, cell.column, catalog),
                        integer: cell.column == .wallLoops
                    )
            },
            onDismiss: { editing = nil },
            onApply: { text in
                editing = nil
                if let edited { actions.change(edited.row, edited.column, text) }
            }
        )
    }
}

/// The row and the column of the cell a dialog edits (Kotlin's Pair).
private struct EditedCell: Equatable {
    let row: ObjectTableRow
    let column: ObjectTableColumn
}

/// The column labels (ObjectTablePanel::load_data()), the sorting ones marked "↑↓"; a tap sorts by them.
private struct HeaderRow: View {
    let onSort: (ObjectTableColumn) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            HeaderCell(column: .name, onSort: onSort)
                .background(theme.colors.window)
                .pinnedToStart()
            ForEach(scrolledColumns, id: \.self) { column in HeaderCell(column: column, onSort: onSort) }
        }
        .frame(height: headerHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.colors.window)
    }
}

private struct HeaderCell: View {
    let column: ObjectTableColumn
    let onSort: (ObjectTableColumn) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let label = columnLabel(column, catalog)
        let sortLabel = ObjectTableStrings.objectTableSort(label)
        let text = Text(column.sortable ? "\(label)\(sortMark)" : label)
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.head13)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, cellPadding)
            .frame(width: column.width, alignment: .leading)
            .frame(maxHeight: .infinity)
        if column.sortable {
            Button(action: { onSort(column) }) { text }
                .buttonStyle(.orcaPlain)
                .accessibilityHint(sortLabel)
        } else {
            text
        }
    }
}

/// A row of the grid: the name, then the scrolled cells.
private struct GridRow: View {
    let row: ObjectTableRow
    let name: String
    let filaments: [ObjectTableFilament]
    let enabled: Bool
    let selected: Bool
    let selectedColumn: ObjectTableColumn?
    let onSelect: (ObjectTableColumn) -> Void
    let onEdit: (ObjectTableColumn) -> Void
    let actions: ObjectTableActions
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let background = selected ? colors.accentSelected : colors.window
        HStack(alignment: .center, spacing: 0) {
            // A tap on the name of the selected row edits it, as a second click does on the desktop.
            Cell(
                column: .name,
                highlighted: selectedColumn == .name,
                onClick: { if selected && enabled { onEdit(.name) } else { onSelect(.name) } }
            ) {
                Text(name)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body13)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    // ObjectGridTable::GetValue(): a volume's name is indented.
                    .padding(.leading, row.volume != nil ? volumeIndent : 0)
            }
            .background(background)
            .pinnedToStart()
            ForEach(scrolledColumns, id: \.self) { column in
                GridCell(
                    row: row,
                    column: column,
                    filaments: filaments,
                    enabled: enabled,
                    highlighted: selectedColumn == column,
                    onSelect: onSelect,
                    onEdit: onEdit,
                    actions: actions
                )
            }
        }
        .frame(height: rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
    }
}

/// One cell, as the editor and renderer load_data() gives its column show and edit it.
private struct GridCell: View {
    let row: ObjectTableRow
    let column: ObjectTableColumn
    let filaments: [ObjectTableFilament]
    let enabled: Bool
    let highlighted: Bool
    let onSelect: (ObjectTableColumn) -> Void
    let onEdit: (ObjectTableColumn) -> Void
    let actions: ObjectTableActions
    @State private var choosing = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let editable = enabled && row.editable(column)
        let onClick: () -> Void = {
            if !editable {
                onSelect(column)
            } else if column == .printable {
                // GridCellSupportEditor: a tap checks or clears the box.
                onSelect(column)
                actions.setPrintable(row.mesh, !row.printable)
            } else if column == .support {
                onSelect(column)
                actions.change(row, column, row.values[column] == checked ? unchecked : checked)
            } else if column == .filament || column == .brim {
                // GridCellFilamentsEditor and GridCellChoiceEditor: a list of the choices.
                onSelect(column)
                choosing = true
            } else {
                // GridCellTextEditor
                onEdit(column)
            }
        }
        Cell(column: column, highlighted: highlighted, onClick: onClick) {
            if row.shows(column) {
                switch column {
                case .printable, .support:
                    let boxChecked = column == .printable ? row.printable : row.values[column] == checked
                    OrcaCheckBox(checked: boxChecked, onCheckedChange: nil, enabled: editable)
                        .frame(maxWidth: .infinity)
                case .filament:
                    FilamentCell(row: row, filaments: filaments, enabled: editable)
                default:
                    Text(cellText(row, column, catalog))
                        .foregroundStyle(editable || column == .plate ? colors.text : colors.textDisabled)
                        .font(theme.typography.body13)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // GridCellIconRenderer: the lock of a value that is not the one the row takes resets it.
                if row.modified(column) {
                    Button {
                        onSelect(column)
                        actions.reset(row, column)
                    } label: {
                        OrcaIconView(.lockNormal, size: theme.dimensions.iconSmall)
                            .frame(width: resetSize, height: resetSize)
                    }
                    .buttonStyle(.orcaPlain)
                    .disabled(!enabled)
                    // A lock that does not reset leaves the tap to its cell.
                    .allowsHitTesting(enabled)
                    .accessibilityLabel(catalog.translate("Reset parameter"))
                }
            }
        }
        // The menu's items are made while it is open alone.
        .orcaContextMenu(expanded: choosing, position: .zero, onDismissRequest: { choosing = false }) {
            choosing ? choices : []
        }
    }

    /// The choices of the filament column and of the brim's.
    @OrcaMenuBuilder private var choices: [OrcaMenuElement] {
        if column == .filament {
            for (index, filament) in filaments.enumerated() {
                OrcaMenuItem(
                    filament.name,
                    onClick: {
                        choosing = false
                        actions.setFilament(row, index + 1)
                    },
                    leading: .filamentSlot(index + 1, toColor(filament.color))
                )
            }
        } else {
            for (key, label) in brimTypes {
                OrcaMenuCheckItem(
                    catalog.translate(label),
                    checked: row.values[column] == key,
                    onClick: {
                        choosing = false
                        actions.change(row, column, key)
                    }
                )
            }
        }
    }
}

/// GridCellFilamentsRenderer: the colour of the row's filament with its number;
/// a modifier that takes its object's says "Default", and a volume that takes
/// no filament shows none.
private struct FilamentCell: View {
    let row: ObjectTableRow
    let filaments: [ObjectTableFilament]
    let enabled: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if row.volumeType != nil && row.volumeType != .part && row.volumeType != .modifier {
            EmptyView()
        } else if row.volumeType == .modifier && !row.ownFilament {
            Text(catalog.translate("Default"))
                .foregroundStyle(enabled ? theme.colors.text : theme.colors.textDisabled)
                .font(theme.typography.body13)
        } else {
            OrcaFilamentSlot(row.filament, color: toColor(filaments.getOrNull(row.filament - 1)?.color))
        }
    }
}

/// A cell of the grid, the width of its column; the selected cell is outlined.
///
/// iOS: a tap on the cell is a tap gesture, not a button, as the lock of a
/// cell is a button inside it, which takes its own taps.
private struct Cell<Content: View>: View {
    let column: ObjectTableColumn
    let highlighted: Bool
    let onClick: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            content
        }
        .padding(.horizontal, cellPadding)
        .frame(width: column.width, alignment: .leading)
        .frame(maxHeight: .infinity)
        .overlay {
            if highlighted { Rectangle().strokeBorder(theme.colors.accent, lineWidth: 1) }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onClick)
    }
}

/// ObjectTableSettings beside the grid: the settings of the selected cell's
/// row, as the tab of its object or volume shows them, opened on the page of
/// the cell's setting with the setting marked; the other columns keep the page
/// the tab shows (the desktop panel lists every modified setting for them).
///
/// iOS: Kotlin's LazyColumn and its state: a lazy stack in a scroll view,
/// whose rows are those of settingsTabItems, taken one by one, so that the
/// index Kotlin scrolls to names the row it scrolls to.
private struct RowSettingsPanel: View {
    let name: String?
    let column: ObjectTableColumn?
    let item: SettingsItem?
    let tab: SettingsTabUi?
    let actions: ObjectTableActions
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        if let tab, let item {
            VStack(alignment: .leading, spacing: 0) {
                Text(name ?? "")
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head14)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                Group(subviews: settingsTabItems(tab)) { lines in
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(lines) { line in line }
                            }
                        }
                        // Tab::activate_option(): the list scrolls to the marked setting once its page shows.
                        .task(id: HighlightedLine(option: tab.highlighted, page: tab.page?.title)) {
                            guard let id = tab.highlighted else { return }
                            guard let index = tab.indexOf(id), lines.indices.contains(index) else { return }
                            withAnimation { proxy.scrollTo(lines[index].id, anchor: .top) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // ObjectTableSettings::UpdateAndShow() of the cell's row and category.
            .task(id: PanelCell(item: item, column: column)) {
                let page = column?.page
                actions.requestSettings(item, page.map { .selectPage(SettingsRequest.SelectPage(page: $0)) } ?? .describe)
                if let column, column.isSetting { tab.highlighted = column.key }
            }
        } else {
            Text(ObjectTableStrings.objectTablePickCell)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// What the panel's requests follow: the row's item and the column of the selected cell.
private struct PanelCell: Equatable {
    let item: SettingsItem
    let column: ObjectTableColumn?
}

/// What the scroll to the marked setting follows: the setting and the page shown.
private struct HighlightedLine: Equatable {
    let option: String?
    let page: String?
}

/// GridCellTextEditor: a number of the row's setting, which the tab of its item reads as its field does.
///
/// A sheet, shown while `edit` is set, with Cancel and OK in its bar.
private struct ValueDialog: ViewModifier {
    let edit: ValueEdit?
    let onDismiss: () -> Void
    let onApply: (String) -> Void

    func body(content: Content) -> some View {
        content.dialogSheet(value: edit, onDismissRequest: onDismiss) { edit in
            ValueContent(edit: edit, onDismiss: onDismiss, onApply: onApply)
        }
    }
}

extension View {
    /// ValueDialog while `edit` is set.
    fileprivate func valueDialog(edit: ValueEdit?, onDismiss: @escaping () -> Void, onApply: @escaping (String) -> Void) -> some View {
        modifier(ValueDialog(edit: edit, onDismiss: onDismiss, onApply: onApply))
    }
}

/// What ValueDialog is called with: the column's label, the row's name, the cell's text and whether it is a whole number.
private struct ValueEdit: Equatable {
    let title: String
    let name: String
    let value: String
    let integer: Bool
}

private struct ValueContent: View {
    let edit: ValueEdit
    let onDismiss: () -> Void
    let onApply: (String) -> Void
    @State private var text: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(edit: ValueEdit, onDismiss: @escaping () -> Void, onApply: @escaping (String) -> Void) {
        self.edit = edit
        self.onDismiss = onDismiss
        self.onApply = onApply
        _text = State(initialValue: edit.value)
    }

    var body: some View {
        DialogSheet(
            edit.title,
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: !text.isBlank) { onApply(text) }
        ) {
            Text(edit.name)
                .font(theme.typography.body14)
                .lineLimit(2)
            OrcaTextField(text, onValueChange: { text = $0 })
                // KeyboardOptions(keyboardType = Number or Decimal, imeAction = Done):
                // iOS's number pads have no return key, which Done needs, so the
                // field takes the keyboard of numbers and punctuation, as the
                // settings' fields do.
                .keyboardType(.numbersAndPunctuation)
                .submitLabel(.done)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit { if !text.isBlank { onApply(text) } }
                .padding(.top, 8)
        }
    }
}

/// ObjectTablePanel::load_data()'s column labels.
@MainActor
private func columnLabel(_ column: ObjectTableColumn, _ catalog: OrcaCatalog) -> String {
    let label = switch column {
    case .printable: "Printable"
    case .plate: "Plate"
    case .name: "Name"
    case .filament: "Filament"
    case .layerHeight: "Layer height"
    case .wallLoops: "Wall loops"
    case .fillDensity: "Infill density(%)"
    case .support: "Support"
    case .brim: "Brim"
    case .outerWallSpeed: "Outer wall speed"
    }
    return catalog.translate(label)
}

/// What a cell shows, as its renderer draws it: the plate's number or
/// "Outside", the brim's choice, and the numbers with the decimals of
/// wxGridCellFloatRenderer (two for the layer height, one for the density, none
/// for the speed).
@MainActor
private func cellText(_ row: ObjectTableRow, _ column: ObjectTableColumn, _ catalog: OrcaCatalog) -> String {
    let value = row.values[column] ?? ""
    let number = value.toSettingNumber()
    return switch column {
    case .plate: row.plate.map { String($0 + 1) } ?? catalog.translate("Outside")
    case .brim: brimTypes.first { $0.0 == value }.map { catalog.translate($0.1) } ?? value
    case .layerHeight: number.map { formatFixed($0, 2) } ?? value
    case .fillDensity: number.map { formatFixed($0, 1) } ?? value
    case .outerWallSpeed: number.map { formatFixed($0, 0) } ?? value
    case .wallLoops: number.map { String(toLong($0)) } ?? value
    default: value
    }
}

/// Kotlin's toLong(): toward zero, NaN as 0, and beyond a Long its MIN_VALUE
/// or MAX_VALUE, where Swift's Int64() traps.
private func toLong(_ value: Double) -> Int64 {
    if value.isNaN { return 0 }
    if value >= Double(Int64.max) { return Int64.max }
    if value <= Double(Int64.min) { return Int64.min }
    return Int64(value)
}

/// The colour of a filament; OrcaSlicer's green for one it cannot read (ObjectTablePanel::init_filaments_and_colors()).
private func toColor(_ color: ColorRgba?) -> Color {
    color.map { Color(.sRGB, red: Double($0.red), green: Double($0.green), blue: Double($0.blue), opacity: Double($0.alpha)) }
        // Color.Green
        ?? Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
}

extension ObjectTableColumn {
    /// The page of the process tabs (TabPrint::build()) a column's setting is on,
    /// which the panel opens; ObjectTableSettings shows the category of the column
    /// ("Quality", "Strength", "Support" with the brim, "Speed").
    fileprivate var page: String? {
        switch self {
        case .layerHeight: "Quality"
        case .wallLoops, .fillDensity: "Strength"
        case .support: "Support"
        case .brim: "Others"
        case .outerWallSpeed: "Speed"
        default: nil
        }
    }

    /// The width of a column on a phone; the name's is the desktop's FromDIP(140).
    fileprivate var width: CGFloat {
        switch self {
        case .name: 140
        case .printable, .plate: 76
        case .filament: 84
        case .layerHeight, .wallLoops, .support: 92
        case .fillDensity, .outerWallSpeed: 108
        case .brim: 136
        }
    }
}

/// The columns after the name, in the desktop's order.
private let scrolledColumns = ObjectTableColumn.allCases.filter { $0 != .name }

/// The brim's choices in the column's order (init_cols()), by the key brim_type writes for each.
private let brimTypes = [
    ("auto_brim", "Auto"),
    ("brim_ears", "Mouse ear"),
    ("painted", "Painted"),
    ("outer_only", "Outer brim only"),
    ("inner_only", "Inner brim only"),
    ("outer_and_inner", "Outer and inner brim"),
    ("no_brim", "No-brim"),
]

/// ConfigOptionBool as the settings write it.
private let checked = "1"
private let unchecked = "0"

/// The mark of a column that sorts (load_data()'s "↑↓").
private let sortMark = "↑↓"

private let headerHeight: CGFloat = 52
private let rowHeight: CGFloat = 48
private let cellPadding: CGFloat = 6
private let volumeIndent: CGFloat = 16
private let resetSize: CGFloat = 32

/// The panel beside the grid, as the desktop dialog shows it.
private let dockedPanelWidth: CGFloat = 340

/// The share of the window the panel's sheet takes.
private let sheetHeight: CGFloat = 0.85

/// iOS: the width of every column, which the header and the rows have in a window narrower than them.
private let tableWidth = ObjectTableColumn.allCases.reduce(0) { $0 + $1.width }

/// The cell the grid has selected (ObjectGridTable's m_current_row and m_current_col); a row SetSelection() selected has no column.
private struct TableSelection: Hashable {
    var item: SettingsItem
    var column: ObjectTableColumn?
}

// SelectionSaver and OrderSaver, the selection and the order across a
// configuration change, have no counterpart: the view's state keeps both.

extension ObjectTableRow {
    /// The key of the row in the grid's list: its mesh and its volume, or -1.
    fileprivate var key: String { "\(mesh.value):\(volume ?? -1)" }
}

extension SettingsItem {
    /// `as? SettingsItem.Object` and `as? SettingsItem.Volume`.
    fileprivate var isObject: Bool {
        if case .object = self { true } else { false }
    }

    fileprivate var isVolume: Bool {
        if case .volume = self { true } else { false }
    }

    /// Kotlin's takeIf().
    fileprivate func takeIf(_ predicate: (SettingsItem) -> Bool) -> SettingsItem? {
        predicate(self) ? self : nil
    }
}

extension View {
    /// iOS: keeps the view at the start of the sideways scroll it is in, over
    /// what scrolls by: the name column, which Kotlin lays out beside the
    /// sideways scroll. The view is drawn back by as much as the scroll has
    /// moved it, where it also takes its taps; past the start of the columns,
    /// where the scroll bounces, it goes with the rows.
    fileprivate func pinnedToStart() -> some View {
        visualEffect { content, proxy in
            content.offset(x: max(0, -proxy.frame(in: .scrollView(axis: .horizontal)).minX))
        }
        .zIndex(1)
    }
}
