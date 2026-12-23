// Port of :core:ui settings/ImexModesEditor.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The keys of the modes table's columns, as the line's options name them.
private let namesKey = "imex_mode_names"
private let toolsKey = "imex_mode_active_tools"
private let gcodesKey = "imex_mode_gcodes"

/// The key EditGCodeDialog lists the placeholders of a mode's G-code for.
private let modeGcodeKey = "imex_mode_gcode"

/// The three lists of the modes table as the preset holds them (Kotlin's Triple).
private struct ImexConfig: Equatable {
    var names: [String]
    var tools: [String]
    var gcodes: [String]
}

/// What the editor wrote last, and the names its rows were built with then.
private struct ImexSession {
    let written: ImexConfig
    let names: [String]
}

/// The row a sheet edits: the table as it is, and the row's place in it.
private struct ImexModeEdit: Equatable {
    let table: ImexModesTable
    let index: Int
}

/// TabPrinter's "Modes" line (IMEXModesCtrl): the printer's IDEX/IQEX modes as
/// a list, the reserved Primary row first, each row a tap away from a sheet
/// editing its name, the roles of its tools and its G-code. "Add Mode" adds a
/// row, and a row differing from the saved preset can be reset to it. Every
/// edit writes the whole table back to the preset (IMEXModesCtrl::on_change),
/// a deleted row's names with it, whose plates go back to Primary.
struct ImexModesLine: View {
    let view: SettingsView
    let line: SettingsLine
    let enabled: Bool
    let onRequest: (SettingsRequest) -> Void
    let loadPlaceholders: @MainActor (String) async -> GcodePlaceholdersOutcome
    let describePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    // Row::orig_name: a row keeps the name it was built with across the editor's own writes,
    // so a delete still reports the name a plate was set from after the row was renamed. The
    // rows are built anew (load_from_config()) once the config no longer matches what the
    // editor wrote (matches_config()), as after a preset switch or a reset.
    @State private var session: ImexSession?
    @State private var editing: Int?
    @State private var helpShown = false
    @State private var roleHint: ImexRole?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let table = table
        let saved = saved
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate(line.label))
                    .foregroundStyle(colors.labelDefault)
                    .font(theme.typography.body14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Add Mode, then the "?" carrying the overview.
                OrcaButton(catalog.translate("Add Mode"), onClick: { write(table.withAddedRow()) }, size: .compact, enabled: enabled)
                OrcaIconButton(.question, contentDescription: catalog.translate("Help"), onClick: { helpShown.toggle() })
            }
            if helpShown {
                Text(
                    catalog.translate(
                        "Each mode names the tool heads that take part and the role each one plays. "
                            + "Click a tool button to cycle its role — hover a color below for what each role does."
                    )
                )
                .foregroundStyle(colors.textDimmed)
                .font(theme.typography.body12)
            }
            RoleLegend(table: table, shownHint: roleHint) { roleHint = roleHint == $0 ? nil : $0 }
            ForEach(table.rows.indices, id: \.self) { index in
                ModeRowCard(
                    table: table,
                    index: index,
                    row: table.rows[index],
                    enabled: enabled,
                    dirty: table.rowDiffersFromSaved(index, saved),
                    onEdit: { editing = index },
                    onReset: { write(table.withRowReset(index, saved)) }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 4, leading: 24, bottom: 8, trailing: 12))
        .imexModeSheet(
            value: editing.flatMap { table.rows.indices.contains($0) ? ImexModeEdit(table: table, index: $0) : nil },
            enabled: enabled,
            loadPlaceholders: { await loadPlaceholders(modeGcodeKey) },
            describePlaceholder: describePlaceholder,
            onApply: { edited in
                editing = nil
                if edited != table { write(edited) }
            },
            onRemove: { index in
                editing = nil
                let (remaining, removed) = table.withoutRow(index)
                write(remaining, removed: removed)
            },
            onDismiss: { editing = nil }
        )
    }

    private var states: LinkedHashMap<String, SettingState> {
        LinkedHashMap(line.options.compactMap { view.state($0) }.map { ($0.key, $0) })
    }

    private var config: ImexConfig {
        let states = states
        return ImexConfig(
            names: states[namesKey]?.listValues ?? [],
            tools: states[toolsKey]?.listValues ?? [],
            gcodes: states[gcodesKey]?.listValues ?? []
        )
    }

    private var saved: ImexSavedModes {
        let states = states
        return ImexSavedModes(
            names: states[namesKey]?.savedListValues ?? [],
            tools: states[toolsKey]?.savedListValues ?? [],
            gcodes: states[gcodesKey]?.savedListValues ?? []
        )
    }

    private var table: ImexModesTable {
        let settings = LinkedHashMap(view.settings.settings.map { ($0.key, $0) })
        // imex_grid_shape(): the grid the editor lays the tools on.
        let columns = max(settings["imex_tools_per_gantry"]?.value.toIntOrNull() ?? 1, 1)
        let gantries = max(settings["imex_gantry_count"]?.value.toIntOrNull() ?? 1, 1)
        let layout = settings["imex_tool_layout"].flatMap { view.tab.definitions["imex_tool_layout"]?.enumValues.firstIndex(of: $0.value) } ?? 0
        let config = config
        var table = ImexModesTable.load(config.names, config.tools, config.gcodes, columns, gantries, layout)
        if let session, session.written == config, session.names.count == table.rows.count {
            for index in table.rows.indices { table.rows[index].origName = session.names[index] }
        }
        return table
    }

    /// IMEXModesCtrl::notify(): the table as the editor holds it goes to the preset.
    private func write(_ changed: ImexModesTable, removed: [String] = []) {
        let data = changed.modeData()
        session = ImexSession(written: ImexConfig(names: data.first, tools: data.second, gcodes: data.third), names: changed.rows.map(\.origName))
        onRequest(.setImexModes(SettingsRequest.SetImexModes(names: data.first, tools: data.second, gcodes: data.third, removed: removed)))
    }
}

/// An sRGB colour of OrcaSlicer's, its channels 0 to 255 (wxColour(r, g, b)).
private func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
    Color(.sRGB, red: red / 255, green: green / 255, blue: blue / 255)
}

/// IMEXModesCtrl::role_style(): the colours of a tile and the legend's name of
/// its role; null is Inactive, the tool taking no part in the mode.
private func roleColor(_ role: ImexRole?) -> Color {
    switch role {
    case nil: rgb(90, 90, 90)
    case .primary?: rgb(50, 160, 50)
    case .copy?: rgb(60, 120, 210)
    case .mirror?: rgb(210, 130, 20)
    case .span?: rgb(180, 180, 40)
    }
}

private func roleLabel(_ role: ImexRole?, _ catalog: OrcaCatalog) -> String {
    switch role {
    case nil: catalog.translate("Inactive", context: "IDEX/IQEX role")
    case .primary?: catalog.translate("Primary", context: "IDEX/IQEX role")
    case .copy?: catalog.translate("Copy", context: "IDEX/IQEX role")
    case .mirror?: catalog.translate("Mirror", context: "IDEX/IQEX role")
    case .span?: catalog.translate("Span", context: "IDEX/IQEX role")
    }
}

/// IMEXModesCtrl::role_hint(): what a role does, which the legend's swatch tells.
private func roleHint(_ role: ImexRole, _ catalog: OrcaCatalog) -> String {
    switch role {
    case .primary:
        catalog.translate(
            "Drives every sliced path. Always tool 1 — use Tool 1 Position above to choose "
                + "which corner of the bed it occupies. It cannot be moved from the grid."
        )
    case .copy:
        catalog.translate(
            "Follows the Primary at the firmware level, printing the same paths offset into "
                + "its own zone."
        )
    case .mirror:
        catalog.translate(
            "Follows the Primary at the firmware level, printing the same paths reflected "
                + "across the boundary between the two zones."
        )
    case .span:
        catalog.translate(
            "Marks a tool on the Primary's gantry as its multicolor partner. Required to "
                + "allow multi-color printing in paired-gantry modes."
        )
    }
}

/// The colour legend of rebuild_info_and_header(): one entry per role the
/// printer offers, in kImexRoleTable's order; a tap on an entry tells what the
/// role does, as its tooltip does.
private struct RoleLegend: View {
    let table: ImexModesTable
    let shownHint: ImexRole?
    let onHint: (ImexRole) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView(.horizontal) {
            HStack(alignment: .center, spacing: 12) {
                ForEach(ImexRole.allCases.filter(table.roleOffered), id: \.self) { role in
                    Button { onHint(role) } label: {
                        HStack(alignment: .center, spacing: 4) {
                            RoundedRectangle(cornerRadius: 2, style: .circular)
                                .fill(roleColor(role))
                                .frame(width: 12, height: 12)
                            Text(roleLabel(role, catalog))
                                .foregroundStyle(colors.text)
                                .font(theme.typography.body12)
                        }
                        .frame(minHeight: 32)
                    }
                    .buttonStyle(.clickable)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        if let shownHint {
            Text(roleHint(shownHint, catalog))
                .foregroundStyle(colors.textDimmed)
                .font(theme.typography.body12)
        }
    }
}

/// A row of the table in the list: its name, its tools in their roles, the start of its G-code, and its reset.
///
/// iOS: the reset stands beside the button that opens the row, as SwiftUI nests no buttons.
private struct ModeRowCard: View {
    let table: ImexModesTable
    let index: Int
    let row: ImexModeRow
    let enabled: Bool
    let dirty: Bool
    let onEdit: () -> Void
    let onReset: () -> Void
    // Body12's size, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var gcodeSize: CGFloat = 12
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.primary ? catalog.translate("Primary") : row.name)
                        .foregroundStyle(colors.text)
                        // Body14 in bold is Head14.
                        .font(row.primary ? theme.typography.head14 : theme.typography.body14)
                        .lineLimit(1)
                    ToolGrid(table: table, index: index, tileSize: 22, onTap: nil)
                    let gcode = firstLine(row.gcode)
                    if !gcode.isEmpty {
                        Text(gcode)
                            .foregroundStyle(colors.textDimmed)
                            .font(.system(size: gcodeSize, design: .monospaced))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.clickable(in: theme.shapes.control))
            .disabled(!enabled)
            // The per-row reset, which shows while the row differs from the saved preset.
            if dirty {
                OrcaIconButton(
                    .undo,
                    contentDescription: catalog.translate("Discard in-session edits to this mode (snap back to saved value)"),
                    onClick: onReset,
                    enabled: enabled
                )
                .padding(.trailing, 10)
            }
        }
        .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
    }

    /// row.gcode.lineSequence().firstOrNull()
    private func firstLine(_ gcode: String) -> String {
        String(gcode.prefix { $0 != "\n" && $0 != "\r\n" && $0 != "\r" })
    }
}

/// add_row()'s tool grid: a tile per tool, T1 to TN, top = rear, the corner of
/// tool 1 from imex_tool_layout, coloured by the tool's role; a tap cycles the
/// role of a tile that takes one (`onTap` nil shows the grid alone).
private struct ToolGrid: View {
    let table: ImexModesTable
    let index: Int
    let tileSize: CGFloat
    let onTap: ((Int) -> Void)?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let roles = table.rows[index].roles
        VStack(alignment: .leading, spacing: 2) {
            ForEach(table.gridRows(), id: \.self) { tiles in
                HStack(spacing: 2) {
                    ForEach(tiles, id: \.self) { tool in
                        let tile = RoundedRectangle(cornerRadius: 3, style: .circular)
                        // Always labelled T{n}: the colour encodes the role.
                        let face = Text(verbatim: "T\(tool + 1)")
                            .foregroundStyle(Color.white)
                            .font(theme.typography.body12)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                            .frame(width: tileSize, height: tileSize)
                            .background(roleColor(roles[tool]), in: tile)
                        Group {
                            if let onTap, table.tileEnabled(index, tool) {
                                Button { onTap(tool) } label: { face }
                                    .buttonStyle(.clickable(in: tile))
                            } else {
                                face
                            }
                        }
                        // The colour's role, for VoiceOver.
                        .accessibilityValue(roleLabel(roles[tool], catalog))
                    }
                }
            }
        }
    }
}

/// The editing of one row: its name (the reserved Primary row's is fixed),
/// with the names the tool grid suggests; its tools, a tap cycling a tile's
/// role; its G-code, with EditGCodeDialog for the placeholders; and, but for
/// the Primary row, its removal. OK commits the row, a name it was given
/// fixed as the desktop field's leaving does (fix_row_name()).
///
/// Shown while `value`, the row to edit, is set.
private struct ImexModeSheet: ViewModifier {
    let value: ImexModeEdit?
    let enabled: Bool
    let loadPlaceholders: @MainActor () async -> GcodePlaceholdersOutcome
    let describePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    let onApply: (ImexModesTable) -> Void
    let onRemove: (Int) -> Void
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content.orcaSheet(value: value, onDismissRequest: onDismiss, skipPartiallyExpanded: true) { edit in
            ImexModeContent(
                table: edit.table,
                index: edit.index,
                enabled: enabled,
                loadPlaceholders: loadPlaceholders,
                describePlaceholder: describePlaceholder,
                onApply: onApply,
                onRemove: { onRemove(edit.index) },
                onDismiss: onDismiss
            )
        }
    }
}

extension View {
    /// ImexModeSheet while `value` is set.
    fileprivate func imexModeSheet(
        value: ImexModeEdit?,
        enabled: Bool,
        loadPlaceholders: @escaping @MainActor () async -> GcodePlaceholdersOutcome,
        describePlaceholder: @escaping @MainActor (String, Bool) async -> GcodePlaceholderInfo,
        onApply: @escaping (ImexModesTable) -> Void,
        onRemove: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(
            ImexModeSheet(
                value: value,
                enabled: enabled,
                loadPlaceholders: loadPlaceholders,
                describePlaceholder: describePlaceholder,
                onApply: onApply,
                onRemove: onRemove,
                onDismiss: onDismiss
            )
        )
    }
}

private struct ImexModeContent: View {
    let table: ImexModesTable
    let index: Int
    let enabled: Bool
    let loadPlaceholders: @MainActor () async -> GcodePlaceholdersOutcome
    let describePlaceholder: @MainActor (String, Bool) async -> GcodePlaceholderInfo
    let onApply: (ImexModesTable) -> Void
    let onRemove: () -> Void
    let onDismiss: () -> Void
    @State private var edited: ImexModesTable
    @State private var gcodeEditor = false
    @FocusState private var gcodeFocused: Bool
    // Body13's size, scaled with the text as the theme's fonts are.
    @ScaledMetric(relativeTo: .body) private var gcodeSize: CGFloat = 13
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        table: ImexModesTable,
        index: Int,
        enabled: Bool,
        loadPlaceholders: @escaping @MainActor () async -> GcodePlaceholdersOutcome,
        describePlaceholder: @escaping @MainActor (String, Bool) async -> GcodePlaceholderInfo,
        onApply: @escaping (ImexModesTable) -> Void,
        onRemove: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.table = table
        self.index = index
        self.enabled = enabled
        self.loadPlaceholders = loadPlaceholders
        self.describePlaceholder = describePlaceholder
        self.onApply = onApply
        self.onRemove = onRemove
        self.onDismiss = onDismiss
        _edited = State(initialValue: table)
    }

    var body: some View {
        // The sheet opens anew for another row (remember(table, index)): `edited` is of this table.
        let shown = edited.rows.indices.contains(index) ? edited : table
        let row = shown.rows[index]
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(row.primary ? catalog.translate("Primary") : row.name.isEmpty ? catalog.translate("Mode") : row.name)
                    .foregroundStyle(theme.colors.text)
                    .font(theme.typography.head16)
                    .accessibilityAddTraits(.isHeader)
                mode(shown, row)
                tools(shown)
                gcode
                buttons(shown, row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onChange(of: ImexModeEdit(table: table, index: index)) { edited = table }
        .editGcodeDialog(
            key: gcodeEditor ? modeGcodeKey : nil,
            loadPlaceholders: loadPlaceholders,
            describePlaceholder: describePlaceholder,
            onApply: { gcode in
                gcodeEditor = false
                update { $0.gcode = gcode }
            },
            onDismiss: { gcodeEditor = false },
            initial: row.gcode
        )
    }

    /// The mode column: the name, or "Primary" for the fixed row.
    @ViewBuilder
    private func mode(_ edited: ImexModesTable, _ row: ImexModeRow) -> some View {
        let colors = theme.colors
        ModeSectionTitle(
            title: catalog.translate("Mode"),
            tooltip: catalog.translate("How the mode is labeled in the plate's IDEX/IQEX mode selector. Required — a mode with no name cannot be selected.")
        )
        if row.primary {
            Text(catalog.translate("Primary"))
                .foregroundStyle(colors.text)
                // Body14 in bold is Head14.
                .font(theme.typography.head14)
        } else {
            OrcaTextField(
                row.name,
                onValueChange: { name in update { $0.name = name } },
                enabled: enabled,
                hint: catalog.translate("Mode name (required)")
            )
            .frame(maxWidth: .infinity)
            Text(
                catalog.translate(
                    "Name of this parallel mode, as it appears in the plate's IDEX/IQEX mode "
                        + "selector. Stored in the project by name, so renaming a mode that "
                        + "plates already use makes them fall back to Primary. Cannot be empty "
                        + "— a blank name is replaced with a generated one."
                )
            )
            .foregroundStyle(colors.textDimmed)
            .font(theme.typography.body12)
            // suggested_mode_names(): the names the tool grid can carry that no other row takes.
            let suggestions = edited.suggestedModeNames(index)
            if !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { name in
                            OrcaButton(name, onClick: { update { $0.name = name } }, style: .regular, size: .compact, enabled: enabled)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
    }

    @ViewBuilder
    private func tools(_ edited: ImexModesTable) -> some View {
        ModeSectionTitle(
            title: catalog.translate("Tools", context: "IDEX/IQEX modes"),
            tooltip: catalog.translate("Which tool heads take part in the mode and what role each one plays. Click a tile to cycle its role.")
        )
        ToolGrid(table: edited, index: index, tileSize: 40, onTap: enabled ? { tool in self.edited = edited.cycleTile(index, tool) } : nil)
        RoleLegend(table: edited, shownHint: nil) { _ in }
    }

    @ViewBuilder
    private var gcode: some View {
        let colors = theme.colors
        ModeSectionTitle(
            title: catalog.translate("G-code"),
            tooltip: catalog.translate(
                "G-code emitted once at the start of a print that uses this mode, before "
                    + "the machine start G-code. This is where the printer is put into the "
                    + "matching firmware mode — for example a Klipper SET_PRINT_MODE call or a "
                    + "RepRapFirmware M567 — since the slicer only emits the Primary tool's "
                    + "paths and the firmware drives the Copy / Mirror tools.\n\nPlaceholders are "
                    + "supported; use the edit button to browse them. Leave empty if the mode "
                    + "needs no firmware setup."
            )
        )
        HStack(alignment: .top, spacing: 0) {
            TextField(
                // The state itself, as the field reads an edit back before the sheet is drawn again.
                text: Binding(get: { edited.rows.getOrNull(index)?.gcode ?? "" }, set: { gcode in update { $0.gcode = gcode } }),
                axis: .vertical
            ) { Text(catalog.translate("G-code")) }
                .labelsHidden()
                .lineLimit(3...)
                .font(.system(size: gcodeSize, design: .monospaced))
                .foregroundStyle(enabled ? colors.text : colors.textDisabled)
                .tint(colors.accent)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .disabled(!enabled)
                .focused($gcodeFocused)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(enabled ? colors.window : colors.controlDisabledBackground, in: theme.shapes.control)
                .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
                .editsFieldOnTap($gcodeFocused, enabled: enabled)
            OrcaIconButton(
                .edit,
                contentDescription: catalog.translate("Edit G-code / browse placeholders"),
                onClick: { gcodeEditor = true },
                enabled: enabled
            )
        }
    }

    private func buttons(_ edited: ImexModesTable, _ row: ImexModeRow) -> some View {
        let original = table.rows[index]
        return HStack(alignment: .center, spacing: 8) {
            if !original.primary {
                OrcaButton(catalog.translate("Remove mode"), onClick: onRemove, style: .alert, enabled: enabled)
            }
            Spacer(minLength: 0)
            OrcaButton(catalog.translate("Cancel"), onClick: onDismiss, style: .regular)
            OrcaButton(
                catalog.translate("OK"),
                onClick: {
                    // The name field's kill-focus: only an edit is checked, so a hand-edited
                    // profile's duplicate the user did not touch keeps its name.
                    onApply(row.name.isEmpty || row.name != original.name ? edited.withFixedRowName(index) : edited)
                },
                enabled: enabled
            )
        }
        .padding(.vertical, 8)
    }

    private func update(_ change: (inout ImexModeRow) -> Void) {
        guard edited.rows.indices.contains(index) else { return }
        change(&edited.rows[index])
    }
}

/// A column header of the editor, with its tooltip under it.
/// iOS: SectionTitle is CreateFilamentDialog's in the module.
private struct ModeSectionTitle: View {
    let title: String
    let tooltip: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .foregroundStyle(theme.colors.labelDefault)
                .font(theme.typography.body14)
                .accessibilityAddTraits(.isHeader)
            Text(tooltip)
                .foregroundStyle(theme.colors.textDimmed)
                .font(theme.typography.body12)
        }
    }
}
