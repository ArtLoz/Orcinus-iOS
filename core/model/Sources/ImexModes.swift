// Port of :core:model ImexModes.kt of the Android version.

import Foundation

/// ImexRole of IMEXHelpers.hpp, in kImexRoleTable's order, with the letter the
/// role carries in imex_mode_active_tools ("0:P,1:C,2:M,3:S"). The table order
/// is the order the modes editor cycles its tiles through and lists its legend in.
public enum ImexRole: Hashable, Sendable, CaseIterable {
    case primary
    case copy
    case mirror
    case span

    public var letter: Character {
        switch self {
        case .primary: "P"
        case .copy: "C"
        case .mirror: "M"
        case .span: "S"
        }
    }
}

/// imex_role_from_suffix(): anything that is not exactly one of the table's
/// letters is Copy, the historical fallback.
public func imexRoleFromSuffix(_ suffix: String) -> ImexRole {
    ImexRole.allCases.first { String($0.letter) == suffix } ?? .copy
}

/// std::stoi(): the number the text starts with, after its leading spaces; nil for none.
private func stoi(_ text: String) -> Int? {
    let trimmed = Array(text.trimStart().unicodeScalars)
    var end = 0
    if end < trimmed.count && (trimmed[end] == "-" || trimmed[end] == "+") { end += 1 }
    while end < trimmed.count && ("0"..."9").contains(trimmed[end]) { end += 1 }
    return Int32(String(String.UnicodeScalarView(trimmed[..<end]))).map(Int.init)
}

/// parse_imex_active_tools(): the physical heads of a mode's active tools and
/// their roles, in the order the string lists them; a bare token is Copy here
/// (the "bare == Primary" rule lives in `imexPrimaryToolForMode`).
public func parseImexActiveTools(_ activeTools: String) -> [(first: Int, second: ImexRole)] {
    if activeTools.isEmpty { return [] }
    var out: [(first: Int, second: ImexRole)] = []
    for raw in activeTools.split(separator: ",", omittingEmptySubsequences: false) {
        let token = String(raw).trim()
        if token.isEmpty { continue }
        let colon = token.indexOf(":")
        guard let phys = stoi(colon < 0 ? token : token.substring(0, colon)) else { continue }
        if phys < 0 || phys >= maximumExtruderNumber { continue }
        out.append((phys, colon < 0 ? .copy : imexRoleFromSuffix(token.substring(colon + 1))))
    }
    return out
}

/// imex_primary_tool_for_mode(): the head marked Primary, or for an old
/// string the first bare index; -1 for none.
public func imexPrimaryToolForMode(_ activeTools: String) -> Int {
    if activeTools.isEmpty { return -1 }
    var firstBare = -1
    for raw in activeTools.split(separator: ",", omittingEmptySubsequences: false) {
        let token = String(raw).trim()
        if token.isEmpty { continue }
        let colon = token.indexOf(":")
        guard let index = stoi(colon < 0 ? token : token.substring(0, colon)) else { continue }
        if index < 0 { continue }
        if colon < 0 {
            // Backwards-compat: a bare index is Primary.
            if firstBare < 0 { firstBare = index }
            continue
        }
        if imexRoleFromSuffix(token.substring(colon + 1)) == .primary { return index }
    }
    return firstBare
}

/// A row of IMEXModesCtrl: the mode's `name` (the reserved Primary row's is
/// fixed), the role of every tool that takes part (`roles`, all_tool_roles, a
/// tool absent from it Inactive), its `gcode`, and the name the row was built
/// with (`origName`), which a delete reports along with the current one.
public struct ImexModeRow: Hashable, Sendable {
    public var name: String
    public var roles: LinkedHashMap<Int, ImexRole>
    public var gcode: String
    public var primary: Bool
    public var origName: String

    public init(
        name: String,
        roles: LinkedHashMap<Int, ImexRole>,
        gcode: String,
        primary: Bool = false,
        // Kotlin's default is name, which a Swift default cannot name: nil stands for it.
        origName: String? = nil
    ) {
        self.name = name
        self.roles = roles
        self.gcode = gcode
        self.primary = primary
        self.origName = origName ?? name
    }
}

/// The editing of the printer's IDEX/IQEX mode table, as IMEXModesCtrl does
/// it: the rows (`rows`, the Primary row first), and the tool grid, `columns`
/// tools per gantry, `gantries` gantries, and the corner tool 1 occupies
/// (`layout`, ImexToolLayout: 0 front-left, 1 front-right, 2 rear-left,
/// 3 rear-right).
public struct ImexModesTable: Hashable, Sendable {
    public var rows: [ImexModeRow]
    public var columns: Int
    public var gantries: Int
    public var layout: Int

    public init(rows: [ImexModeRow], columns: Int = 1, gantries: Int = 1, layout: Int = 0) {
        self.rows = rows
        self.columns = columns
        self.gantries = gantries
        self.layout = layout
    }

    /// get_mode_data(): every row produces exactly one entry of each vector; a
    /// name that arrives empty takes a generated one.
    public func modeData() -> (first: [String], second: [String], third: [String]) {
        var names: [String] = []
        var tools: [String] = []
        var gcodes: [String] = []
        for row in rows {
            var name = row.primary ? Imex.primary : row.name
            if name.isEmpty { name = uniqueModeName(names) }
            names.append(name)
            tools.append(Self.activeToolsString(row.roles))
            gcodes.append(row.gcode)
        }
        return (names, tools, gcodes)
    }

    /// unique_mode_name(): `base` and " N" for the lowest N >= 2 no row and no
    /// name of `alsoTaken` already uses. Mode names are identifiers, so this is
    /// not translated.
    public func uniqueModeName(_ alsoTaken: [String], _ base: String = "Mode") -> String {
        var n = 2
        while true {
            let candidate = "\(base) \(n)"
            if !alsoTaken.contains(candidate) && !rows.contains(where: { !$0.primary && $0.name == candidate }) { return candidate }
            n += 1
        }
    }

    /// fix_row_name(): the name of the row at `index` once its edit is
    /// committed, when it is empty, the reserved Primary name in any case, or
    /// one another row already carries; nil when it can stay.
    public func fixedRowName(_ index: Int) -> String? {
        guard let row = rows.getOrNull(index), !row.primary else { return nil }
        let name = row.name
        // Case-insensitive: a row named "Primary" works, but its menu entry reads the same as the built-in Primary's.
        let reserved = name.caseInsensitiveCompare(Imex.primary) == .orderedSame
        let taken = rows.enumerated().contains { at, other in at != index && !other.primary && other.name == name }
        if !name.isEmpty && !reserved && !taken { return nil }
        var base = name
        // "copy 2" taken becomes "copy 3", not "copy 2 2".
        let units = Array(base.utf16)
        let space = units.lastIndex(of: 0x20) ?? -1
        if space > 0 && space + 1 < units.count && units[(space + 1)...].allSatisfy({ (0x30...0x39).contains($0) }) {
            base = base.substring(0, space)
        }
        return name.isEmpty || reserved ? uniqueModeName([]) : uniqueModeName([], base)
    }

    /// The table with the row at `index` given its fixed name, when it needs one (`fixedRowName`).
    public func withFixedRowName(_ index: Int) -> ImexModesTable {
        guard let fixed = fixedRowName(index) else { return self }
        var copy = self
        copy.rows[index].name = fixed
        return copy
    }

    /// suggested_mode_names(): the names the tool grid can carry, minus those a
    /// row already takes, the row at `skip` aside.
    public func suggestedModeNames(_ skip: Int = -1) -> [String] {
        var pool = ["copy", "mirror"]
        // Four carriages to drive, however they are arranged.
        if columns * gantries >= 4 { pool += ["iq-copy", "iq-mirror"] }
        // Multicolor needs a Span partner beside the primary, and a second gantry to copy the pair onto.
        if columns >= 2 && gantries >= 2 { pool += ["mc-copy", "mc-mirror"] }
        return pool.filter { candidate in
            !rows.enumerated().contains { at, row in !row.primary && at != skip && row.name == candidate }
        }
    }

    /// role_offered(): Span needs a second gantry to be a partner across.
    public func roleOffered(_ role: ImexRole) -> Bool { role == .span ? gantries >= 2 : true }

    /// role_allowed_on_tile(): only one tile may hold Primary, and Span only a
    /// tile sharing the Primary's gantry.
    public func roleAllowedOnTile(_ role: ImexRole, _ tool: Int, _ otherPrimary: Bool, _ primaryGantry: Int) -> Bool {
        if !roleOffered(role) { return false }
        if role == .primary { return !otherPrimary }
        if role == .span { return primaryGantry >= 0 && tool / columns == primaryGantry }
        return true
    }

    /// The grid's tools as add_row() lays them out: top = rear (high Y), the
    /// corner of tool 1 from `layout`; one list per row of tiles.
    public func gridRows() -> [[Int]] {
        let flipX = layout == 1 || layout == 3
        let flipY = layout == 2 || layout == 3
        return (0..<gantries).reversed().map { row in
            (0..<columns).map { column in
                let rawRow = flipY ? gantries - 1 - row : row
                let rawColumn = flipX ? columns - 1 - column : column
                return rawRow * columns + rawColumn
            }
        }
    }

    /// Whether the tile of `tool` in the row at `index` takes a tap: never on
    /// the reserved Primary row, nor the tile that holds Primary.
    public func tileEnabled(_ index: Int, _ tool: Int) -> Bool {
        guard let row = rows.getOrNull(index) else { return false }
        return !row.primary && row.roles[tool] != .primary
    }

    /// A tap on the tile of `tool` in the row at `index`: Inactive → Primary →
    /// Copy → Mirror → Span → Inactive, skipping whatever the tile may not
    /// take right now.
    public func cycleTile(_ index: Int, _ tool: Int) -> ImexModesTable {
        if !tileEnabled(index, tool) { return self }
        let row = rows[index]
        let tiles = 0..<columns * gantries
        var otherPrimary = false
        var primaryGantry = -1
        for other in tiles {
            if row.roles[other] == .primary {
                if other != tool { otherPrimary = true }
                primaryGantry = other / columns
            }
        }
        let next = nextTileRole(row.roles[tool]) { roleAllowedOnTile($0, tool, otherPrimary, primaryGantry) }
        var roles = row.roles
        if let next { roles[tool] = next } else { roles.removeValue(forKey: tool) }
        var copy = self
        copy.rows[index].roles = roles.toSortedMap()
        return copy
    }

    /// next_tile_role(): the role after `current` in kImexRoleTable's order
    /// that `allowed` takes, Inactive (nil) once the table runs out.
    private func nextTileRole(_ current: ImexRole?, _ allowed: (ImexRole) -> Bool) -> ImexRole? {
        let start = current.map { $0.ordinal + 1 } ?? 0
        for index in start..<ImexRole.allCases.count {
            if allowed(ImexRole.allCases[index]) { return ImexRole.allCases[index] }
        }
        return nil
    }

    /// add_row() of "Add Mode": a generated name, tool 1 Primary, no G-code.
    public func withAddedRow() -> ImexModesTable {
        let name = uniqueModeName([])
        var copy = self
        copy.rows.append(ImexModeRow(name: name, roles: [0: .primary], gcode: "", primary: false, origName: name))
        return copy
    }

    /// remove_row(): the table without the row at `index`, and every name the
    /// row could be known by (its build-time name and its current one) that no
    /// surviving row still carries; the plates set to them are stale.
    public func withoutRow(_ index: Int) -> (first: ImexModesTable, second: [String]) {
        guard let row = rows.getOrNull(index), !row.primary else { return (self, []) }
        var copy = self
        copy.rows.remove(at: index)
        let removed = LinkedHashSet([row.origName, row.name].filter { !$0.isEmpty })
            .filter { name in !copy.rows.contains { $0.primary ? name == Imex.primary : $0.name == name } }
        return (copy, Array(removed))
    }

    /// row_differs_from_parent(): the row at `index` differs from the saved
    /// preset's row there (`saved`, names, tools and G-codes); false where the
    /// saved preset has no such row. The Primary row's name does not count.
    public func rowDiffersFromSaved(_ index: Int, _ saved: ImexSavedModes) -> Bool {
        if index < 0 || index >= saved.names.count { return false }
        guard let row = rows.getOrNull(index) else { return false }
        if !row.primary && row.name != saved.names[index] { return true }
        if index < saved.tools.count && Self.activeToolsString(row.roles) != saved.tools[index] { return true }
        if index < saved.gcodes.count && row.gcode != saved.gcodes[index] { return true }
        return false
    }

    /// reset_row_to_parent(): the row at `index` back to the saved preset's
    /// row there; its saved name yields to another row that took it since.
    public func withRowReset(_ index: Int, _ saved: ImexSavedModes) -> ImexModesTable {
        if index < 0 || index >= saved.names.count { return self }
        guard let row = rows.getOrNull(index) else { return self }
        var reset = row
        if !row.primary { reset.name = saved.names[index] }
        if index < saved.gcodes.count { reset.gcode = saved.gcodes[index] }
        if index < saved.tools.count { reset.roles = Self.rolesForMode(saved.tools[index]) }
        var table = self
        table.rows[index] = reset
        return row.primary ? table : table.withFixedRowName(index)
    }

    /// load_from_config(): the Primary row first and non-deletable, with
    /// the table's "primary" row's tools and G-code, then every other row of
    /// imex_mode_names, a sibling array too short for it padded with an
    /// empty string (imex_mode_table()).
    public static func load(
        _ names: [String],
        _ tools: [String],
        _ gcodes: [String],
        _ columns: Int,
        _ gantries: Int,
        _ layout: Int
    ) -> ImexModesTable {
        let primaryIndex = names.firstIndex(of: Imex.primary) ?? -1
        var table = ImexModesTable(rows: [], columns: max(columns, 1), gantries: max(gantries, 1), layout: layout)
        table = table.withRow(Imex.primary, tools.getOrNull(primaryIndex) ?? "", gcodes.getOrNull(primaryIndex) ?? "", primary: true)
        for (index, name) in names.enumerated() where index != primaryIndex {
            table = table.withRow(name, tools.getOrNull(index) ?? "", gcodes.getOrNull(index) ?? "", primary: false)
        }
        return table
    }

    /// IMEXModesCtrl::roles_for_mode(): the slicer's reading of a mode's
    /// active tools, its primary promoted, never a tool the list does not have.
    public static func rolesForMode(_ activeTools: String) -> LinkedHashMap<Int, ImexRole> {
        var roles: LinkedHashMap<Int, ImexRole> = [:]
        for (phys, role) in parseImexActiveTools(activeTools) { roles[phys] = role }
        let primary = imexPrimaryToolForMode(activeTools)
        if primary >= 0 && roles[primary] != nil { roles[primary] = .primary }
        return roles.toSortedMap()
    }

    /// active_tools_string(): "idx:letter" of every tool that takes part, in
    /// the order of the tools, off-grid ones kept.
    public static func activeToolsString(_ roles: LinkedHashMap<Int, ImexRole>) -> String {
        roles.toSortedMap().map { index, role in "\(index):\(role.letter)" }.joined(separator: ",")
    }

    /// add_row() of a row the config holds: a name it lacks generated, and tool 1 Primary when no tool is assigned.
    private func withRow(_ name: String, _ activeTools: String, _ gcode: String, primary: Bool) -> ImexModesTable {
        let shownName = if primary { Imex.primary } else if name.isEmpty { uniqueModeName([]) } else { name }
        var roles = Self.rolesForMode(activeTools)
        if roles.isEmpty { roles = [0: .primary] }
        var copy = self
        copy.rows.append(ImexModeRow(name: shownName, roles: roles, gcode: gcode, primary: primary, origName: shownName))
        return copy
    }
}

/// The modes table of the selected printer preset as it was saved, which a row's reset goes back to.
public struct ImexSavedModes: Hashable, Sendable {
    public var names: [String]
    public var tools: [String]
    public var gcodes: [String]

    public init(names: [String], tools: [String], gcodes: [String]) {
        self.names = names
        self.tools = tools
        self.gcodes = gcodes
    }
}
