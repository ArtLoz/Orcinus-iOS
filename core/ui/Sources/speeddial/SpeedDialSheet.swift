// Port of :core:ui speeddial/SpeedDialSheet.kt of the Android version.
//
// The model's KeyPress shares its name with SwiftUI's, so this file writes
// SwiftUI.KeyPress.

import CoreDesignSystem
import CoreModel
import SwiftUI

extension OrcaCatalog {
    /// The texts of an action in the app's language, and their English
    /// counterparts where they differ, as ActionRegistry gives the page an action
    /// (action_json()): a command's catalog msgids (CommandAction), a setting's
    /// label and its "Process : Page : Group" breadcrumb (setting_text()), "Go to
    /// Plate N (name)" (materialize_plate_actions()), and a recent project's file
    /// name over its path (materialize_recent_project_actions()).
    public func speedDialAction(_ entry: SpeedDialEntry) -> SpeedDialAction {
        let english = OrcaCatalog.empty
        switch entry {
        case .command(let entry):
            let command = entry.command
            let title = translate(command.title)
            let group = translate(command.group)
            return SpeedDialAction(
                id: entry.id,
                title: title,
                source: SpeedDialCatalog.sourceName,
                group: group,
                input: command.input,
                icon: command.icon,
                titleEn: SpeedDialAction.alias(command.title, title),
                groupEn: SpeedDialAction.alias(command.group, group)
            )
        case .setting(let entry):
            let option = entry.option
            let type = SpeedDialCatalog.settingTypeContext(option.kind)
            func path(_ catalog: OrcaCatalog, _ typeName: String) -> String {
                ([typeName] + [catalog.format(option.page), catalog.format(option.group)].filter { !$0.isEmpty }).joined(separator: " : ")
            }
            let title = format(option.label)
            let source = path(self, translate(type))
            return SpeedDialAction(
                id: entry.id,
                title: title,
                source: source,
                mode: option.mode,
                desc: format(option.tooltip),
                wiki: option.wikiUrl ?? "",
                titleEn: SpeedDialAction.alias(english.format(option.label), title),
                sourceEn: SpeedDialAction.alias(path(english, type), source)
            )
        case .plate(let entry):
            // "Go to Plate N" + " (name)" when the plate is named, as the object list labels it.
            let suffix = " \(entry.index + 1)" + (entry.name.isEmpty ? "" : " (\(entry.name))")
            let title = translate(SpeedDialCatalog.goToPlate) + suffix
            let group = translate(SpeedDialCatalog.plateGroup)
            return SpeedDialAction(
                id: entry.id,
                title: title,
                source: SpeedDialCatalog.sourceName,
                group: group,
                titleEn: SpeedDialAction.alias(SpeedDialCatalog.goToPlate + suffix, title),
                groupEn: SpeedDialAction.alias(SpeedDialCatalog.plateGroup, group)
            )
        case .recentProject(let entry):
            let group = translate(SpeedDialCatalog.recentProjectsGroup)
            return SpeedDialAction(
                id: entry.id,
                title: entry.name.isEmpty ? entry.path : entry.name,
                source: entry.path,
                group: group,
                groupEn: SpeedDialAction.alias(SpeedDialCatalog.recentProjectsGroup, group)
            )
        }
    }
}

/// What the Speed Dial asks of the app (SpeedDialWebDialog::handle_web_command()).
public final class SpeedDialSheetActions: @unchecked Sendable {
    /// run_action: the dial closes, and the app runs `action` with the second phase's `param`.
    public let run: (_ action: SpeedDialAction, _ param: String) -> Void
    /// toggle_favourite: false when the bar is full (favourite_full).
    public let setFavourite: @MainActor (_ id: String, _ on: Bool) async -> Bool
    /// reorder_favourites
    public let reorderFavourites: (_ ids: [String]) -> Void
    /// set_tooltip_expanded
    public let setTooltipExpanded: (Bool) -> Void
    /// open_wiki: the dial closes and the action's wiki page opens.
    public let openWiki: (SpeedDialAction) -> Void

    public init(
        run: @escaping (_ action: SpeedDialAction, _ param: String) -> Void,
        setFavourite: @escaping @MainActor (_ id: String, _ on: Bool) async -> Bool,
        reorderFavourites: @escaping (_ ids: [String]) -> Void,
        setTooltipExpanded: @escaping (Bool) -> Void,
        openWiki: @escaping (SpeedDialAction) -> Void
    ) {
        self.run = run
        self.setFavourite = setFavourite
        self.reorderFavourites = reorderFavourites
        self.setTooltipExpanded = setTooltipExpanded
        self.openWiki = openWiki
    }
}

/// The palette's phase: the commands, "Go to layer"'s percentage, or "Go to tab..."'s pages.
private enum Phase { case commands, percent, tab }

/// The Speed Dial (resources/web/dialog/SpeedDial): one search over every
/// action, setting, plate and recent project; the numbered favourites above it;
/// the recents and the categories while nothing is typed; and the selected
/// action's description and wiki link in the footer. A phone shows it as a
/// sheet, a larger window as a dialog. A tap runs an action; a long press
/// selects it, which shows its description, and on a favourite opens what
/// OrcaSlicer's right click does (Move left, Move right, Unpin). A hardware
/// keyboard has the page's keys: the arrows, Enter, Esc, Tab for the inline
/// completion, ⌘B or Ctrl+B to pin, Option+1..9 and 0 for the favourites, F1
/// for the wiki.
///
/// Shown while `snapshot` is set, whose content it follows. A swipe down, or a
/// tap beside the dialog, is `onDismiss`. iOS has no Back, which leaves a
/// second phase on Android: a back button stands before the field there.
public struct SpeedDialSheet: ViewModifier {
    let snapshot: SpeedDialSnapshot?
    let userMode: SettingsMode
    let tooltipExpanded: Bool
    let tabs: [SpeedDialTab]
    let actions: SpeedDialSheetActions
    let onDismiss: () -> Void

    public init(
        snapshot: SpeedDialSnapshot?,
        userMode: SettingsMode,
        tooltipExpanded: Bool,
        tabs: [SpeedDialTab],
        actions: SpeedDialSheetActions,
        onDismiss: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.userMode = userMode
        self.tooltipExpanded = tooltipExpanded
        self.tabs = tabs
        self.actions = actions
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: snapshot, onDismissRequest: onDismiss, skipPartiallyExpanded: true) { snapshot in
            SpeedDialContent(
                snapshot: snapshot,
                userMode: userMode,
                tooltipExpanded: tooltipExpanded,
                tabs: tabs,
                actions: actions,
                onDismiss: onDismiss
            )
        }
    }
}

extension View {
    /// SpeedDialSheet while `snapshot` is set.
    public func speedDialSheet(
        snapshot: SpeedDialSnapshot?,
        userMode: SettingsMode,
        tooltipExpanded: Bool,
        tabs: [SpeedDialTab],
        actions: SpeedDialSheetActions,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(
            SpeedDialSheet(
                snapshot: snapshot,
                userMode: userMode,
                tooltipExpanded: tooltipExpanded,
                tabs: tabs,
                actions: actions,
                onDismiss: onDismiss
            )
        )
    }
}

/// What the list of the commands is made of, kept while the actions and the query stay the same.
private struct CommandLists {
    let byId: LinkedHashMap<String, SpeedDialAction>
    let list: SpeedDialList
    /// The header above each index of the list.
    let sections: LinkedHashMap<Int, String>
}

/// What puts the list back to its top: a new query or phase (render({resetScroll})).
private struct ListPage: Equatable {
    let query: String
    let phase: Phase
}

private struct SpeedDialContent: View {
    let snapshot: SpeedDialSnapshot
    let userMode: SettingsMode
    let tooltipExpanded: Bool
    let tabs: [SpeedDialTab]
    let actions: SpeedDialSheetActions
    let onDismiss: () -> Void
    @State private var query = ""
    @State private var phase = Phase.commands
    @State private var selection = SpeedDialSelection()
    // The selection moved by the keys, which the list follows.
    @State private var keyed = 0
    @State private var phaseEnteredAt: ContinuousClock.Instant?
    @State private var flash: String?
    @State private var favouriteMenu: String?
    // remember(snapshot.actions, snapshot.recent, query, other)
    @State private var commands = Remembered<CommandLists?>(nil)
    @FocusState private var focus: Bool
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let shownSelection = shownSelection
        VStack(alignment: .leading, spacing: 0) {
            if let flash { flashText(flash) }
            if phase == .commands && !favourites.isEmpty { favouriteBar(favourites, shownSelection) }
            searchHead
            if let count {
                Text(count)
                    .foregroundStyle(theme.colors.textSide)
                    .font(theme.typography.body11)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if phase == .percent {
                percentMessage
            } else if listSize == 0 {
                EmptyMessage(text: emptyText)
            } else {
                list(lists, shownSelection)
            }
            if let detail, SpeedDialModel.hasDetail(detail) {
                Detail(
                    action: detail,
                    expanded: tooltipExpanded,
                    wikiLabel: t("Wiki (F1)"),
                    toggleLabel: tooltipExpanded ? t("Hide details") : t("Show details"),
                    onWiki: { actions.openWiki(detail) },
                    onToggle: { actions.setTooltipExpanded(!tooltipExpanded) }
                )
            }
        }
        // iOS: a phone's sheet is as tall as its detent (sheetListHeight()), and the dial fills it from the top.
        .frame(maxHeight: layout == .compact ? .infinity : maxHeight, alignment: .top)
        // onPreviewKeyEvent: the keys come here from the field that has the focus.
        .onKeyPress(phases: [.down, .repeat], action: { onKey($0) })
        .task(id: flash) {
            if flash == nil { return }
            do { try await Task.sleep(for: flashDuration) } catch { return }
            flash = nil
        }
        // The dial opens with the search focused; a second phase's field, with a keyboard of its own, takes the focus over.
        .task(id: phase) { focus = true }
    }

    private func flashText(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(theme.colors.warning)
            .font(theme.typography.body12)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.colors.warning.opacity(markAlpha), in: theme.shapes.control)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
    }

    @ViewBuilder
    private func favouriteBar(_ favourites: [String], _ shownSelection: SpeedDialSelection) -> some View {
        let byId = lists.byId
        // updateFavEyebrow(): the selected favourite's name above the bar.
        if shownSelection.favourites, let action = byId[favourites[shownSelection.index]] {
            Text(action.title)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body11)
                .lineLimit(1)
                .padding(.horizontal, 16)
        }
        FavouriteBar(
            favourites: favourites,
            byId: byId,
            selected: shownSelection.favourites ? shownSelection.index : nil,
            userMode: userMode,
            menu: favouriteMenu,
            label: { actionLabel($0) },
            slotLabel: { slot in
                let keys = appleShortcutLabel(.combo(ShortcutKeys.Combo(key: .ofDigit(Int(slot) ?? 0), alt: true)))
                return t("Favorite %s (%s)", slot == "0" ? "10" : slot, keys)
            },
            onRun: { index, action in
                selection = SpeedDialSelection(favourites: true, index: index)
                activate(action)
            },
            onMenu: { index, id in
                selection = SpeedDialSelection(favourites: true, index: index)
                favouriteMenu = id
            },
            onDismissMenu: { favouriteMenu = nil },
            menuItems: { favouriteItems($0) }
        )
    }

    private var searchHead: some View {
        let onBack: (() -> Void)? = if phase == .commands { nil } else { { exitPhase() } }
        return SearchHead(
            query: query,
            placeholder: placeholder,
            clearLabel: t("Clear"),
            backLabel: t("Back"),
            completion: completion?.word,
            numeric: phase == .percent,
            focus: $focus,
            onQuery: {
                query = $0
                selection = SpeedDialSelection()
            },
            onClear: { resetPhaseInput() },
            onComplete: { complete() },
            onGo: { runSelected() },
            onBack: onBack
        )
    }

    /// renderPercentList(): what Enter will do, or how to use the field; a tap runs a valid one.
    private var percentMessage: some View {
        let onClick: (() -> Void)? = if SpeedDialModel.layerPercent(query) != nil { { runJumpToLayer() } } else { nil }
        return EmptyMessage(
            text: typed ? t("Go to %s%% of the layer range", query.trim()) : t("Enter a layer percentage (0-100)"),
            onClick: onClick
        )
    }

    private func list(_ lists: CommandLists, _ shownSelection: SpeedDialSelection) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: 0)
                        .accessibilityHidden(true)
                        .id(listTop)
                    if phase == .tab {
                        let tabList = tabList
                        ForEach(tabList.indices, id: \.self) { index in
                            let tab = tabList[index]
                            TabRow(
                                title: SpeedDialModel.tabTitle(tab),
                                hint: SpeedDialModel.tabAliasHint(tab, query),
                                selected: !shownSelection.favourites && shownSelection.index == index,
                                onClick: {
                                    // A double tap's second tap lands on the row the phase put there.
                                    if let phaseEnteredAt, phaseEnteredAt.duration(to: .now) < phaseClickGrace { return }
                                    selection = SpeedDialSelection(index: index)
                                    jumpToTab(tab)
                                }
                            )
                            .id(rowId(index))
                        }
                    } else {
                        ForEach(lists.list.actions.indices, id: \.self) { index in
                            if let header = lists.sections[index] {
                                Text(header.uppercased())
                                    .foregroundStyle(theme.colors.textSide)
                                    .font(theme.typography.head10)
                                    .padding(EdgeInsets(top: 10, leading: 16, bottom: 4, trailing: 16))
                                    .accessibilityAddTraits(.isHeader)
                            }
                            row(lists, index, selected: !shownSelection.favourites && shownSelection.index == index)
                                .id(rowId(index))
                        }
                    }
                }
            }
            // render({resetScroll}): a new query or phase starts at the top of the list.
            .onChange(of: ListPage(query: query, phase: phase)) { scroll.scrollTo(listTop, anchor: .top) }
            // The list follows the cursor the keys move, no further than shows it whole; the first
            // row brings the header above it.
            .onChange(of: keyed) {
                let cursor = self.shownSelection
                if cursor.favourites { return }
                withAnimation {
                    if cursor.index == 0 { scroll.scrollTo(listTop, anchor: .top) } else { scroll.scrollTo(rowId(cursor.index)) }
                }
            }
        }
    }

    private func row(_ lists: CommandLists, _ index: Int, selected: Bool) -> some View {
        let action = lists.list.actions[index]
        let pinned = snapshot.favourites.contains(action.id)
        let pinKeys = appleShortcutLabel(.combo(ShortcutKeys.Combo(key: .b, ctrl: true)))
        return ActionRow(
            action: action,
            match: typed ? lists.list.matches[action.id] : nil,
            selected: selected,
            pinned: pinned,
            badge: catalog.modeBadge(action, userMode),
            // actionLabel(): "Title from Source", which a screen reader reads for the row.
            label: actionLabel(action),
            pinLabel: pinned ? t("Unpin from favorites (%s)", pinKeys) : t("Pin to favorites (%s)", pinKeys),
            onClick: {
                selection = SpeedDialSelection(index: index)
                activate(action)
            },
            // A long press selects the row, whose description the footer shows.
            onLongClick: { selection = SpeedDialSelection(index: index) },
            onPin: { toggleFavourite(action.id) }
        )
    }

    @OrcaMenuBuilder
    private func favouriteItems(_ id: String) -> [OrcaMenuElement] {
        let at = favourites.firstIndex(of: id) ?? -1
        OrcaMenuItem(
            t("Move left"),
            onClick: {
                favouriteMenu = nil
                moveFavourite(id, -1)
            },
            enabled: at > 0
        )
        OrcaMenuItem(
            t("Move right"),
            onClick: {
                favouriteMenu = nil
                moveFavourite(id, 1)
            },
            enabled: at >= 0 && at < favourites.count - 1
        )
        OrcaMenuItem(
            t("Unpin"),
            onClick: {
                favouriteMenu = nil
                toggleFavourite(id)
            }
        )
    }

    /// T(): the page's runtime strings, %s filled in order and %% collapsed.
    private func t(_ msgid: String, _ args: String...) -> String {
        args.isEmpty ? catalog.translate(msgid).replacingOccurrences(of: "%%", with: "%") : catalog.format(OrcaText(msgid: msgid, args: args))
    }

    private func actionLabel(_ action: SpeedDialAction) -> String {
        t("%s from %s", action.title, SpeedDialModel.prettySource(action.source.isEmpty ? action.group : action.source))
    }

    private var placeholder: String {
        switch phase {
        case .commands: t("Search actions")
        case .percent: t("Go to layer %% (0-100)")
        case .tab: t("Go to tab")
        }
    }

    private var emptyText: String {
        if phase == .tab { return typed ? t("No tabs match") : t("No tabs") }
        return typed ? t("No actions match (Total: %s)", String(snapshot.actions.count)) : t("No actions yet")
    }

    /// The count of what the list holds, while a query filters it, and of the pages.
    private var count: String? {
        if phase == .commands && typed && listSize > 0 { return t("Matching actions: %s", String(listSize)) }
        if phase == .tab && listSize > 0 { return typed ? t("Matching tabs: %s", String(listSize)) : t("Tabs: %s", String(listSize)) }
        return nil
    }

    private var favourites: [String] { SpeedDialModel.visibleFavourites(snapshot.favourites, snapshot.actions) }

    private var lists: CommandLists {
        let other = t("Other")
        let recent = t("Recent")
        let keys: [AnyHashable?] = [snapshot.actions, snapshot.recent, query, other, recent]
        if let lists = commands.value(keys) { return lists }
        let list = SpeedDialModel.commandList(snapshot.actions, recents: snapshot.recent, query: query, other: other)
        let lists = CommandLists(
            byId: LinkedHashMap(snapshot.actions.map { ($0.id, $0) }),
            list: list,
            sections: SpeedDialModel.commandSections(list.actions, recentCount: snapshot.recent.count, query: query, recent: recent, other: other)
        )
        commands.set(lists, keys)
        return lists
    }

    private var tabList: [SpeedDialTab] { SpeedDialModel.filterTabs(tabs, query) }

    private var listSize: Int {
        switch phase {
        case .commands: lists.list.actions.count
        case .tab: tabList.count
        case .percent: 0
        }
    }

    /// renderFav() and renderCommandsList(): the cursor stays within what is shown.
    private var shownSelection: SpeedDialSelection {
        var shown = selection
        let favourites = phase == .commands ? favourites : []
        if favourites.isEmpty { shown.favourites = false }
        shown.index = min(max(shown.index, 0), max((shown.favourites ? favourites.count : listSize) - 1, 0))
        return shown
    }

    private var selectedAction: SpeedDialAction? {
        SpeedDialModel.selectedActionId(shownSelection, lists.list.actions, favourites).flatMap { lists.byId[$0] }
    }

    private var detail: SpeedDialAction? { phase == .commands ? selectedAction : nil }

    private var typed: Bool { !query.trim().isEmpty }

    /// updateGhost(): offered for a non-empty query that does not end in a blank.
    private var completion: SpeedDialCompletion? {
        guard phase == .commands, let last = query.last, !last.isWhitespace else { return nil }
        return SpeedDialModel.completionFor(query, lists.list.actions)
    }

    private func complete() {
        if let completion { query += completion.suffix }
        selection = SpeedDialSelection()
    }

    private func resetPhaseInput() {
        query = ""
        selection = SpeedDialSelection()
    }

    private func enterPhase(_ next: Phase) {
        phase = next
        phaseEnteredAt = next == .tab ? .now : nil
        resetPhaseInput()
    }

    private func exitPhase() {
        phase = .commands
        phaseEnteredAt = nil
        resetPhaseInput()
    }

    /// activateEntry(): the two-phase commands switch the palette to their phase; everything else runs.
    private func activate(_ action: SpeedDialAction) {
        switch action.input {
        case .percent?: enterPhase(.percent)
        case .tab?: enterPhase(.tab)
        case nil: actions.run(action, "")
        }
    }

    private func findByInput(_ input: SpeedDialInput) -> SpeedDialAction? { snapshot.actions.first { $0.input == input } }

    private func runJumpToLayer() {
        guard let percent = SpeedDialModel.layerPercent(query) else { return }
        if let action = findByInput(.percent) { actions.run(action, String(percent)) }
    }

    private func jumpToTab(_ tab: SpeedDialTab) {
        if let action = findByInput(.tab) { actions.run(action, tab.id) }
    }

    private func runSelected() {
        switch phase {
        case .percent: runJumpToLayer()
        case .tab: if let tab = tabList.getOrNull(shownSelection.index) { jumpToTab(tab) }
        case .commands: if let action = selectedAction { activate(action) }
        }
    }

    /// toggleFav(): the bar is full past ten pins (favourite_full).
    private func toggleFavourite(_ id: String) {
        let on = !snapshot.favourites.contains(id)
        Task {
            if await !actions.setFavourite(id, on) { flash = t("Favorites are full (%s max)", String(SpeedDialModel.favLimit)) }
        }
    }

    /// moveFav(): a pin swaps with its visible neighbour, kept in the stored order.
    private func moveFavourite(_ id: String, _ direction: Int) {
        let favourites = favourites
        guard let at = favourites.firstIndex(of: id), favourites.indices.contains(at + direction) else { return }
        let target = at + direction
        var stored = snapshot.favourites
        guard let a = stored.firstIndex(of: id), let b = stored.firstIndex(of: favourites[target]) else { return }
        stored[a] = favourites[target]
        stored[b] = id
        actions.reorderFavourites(stored)
        selection = SpeedDialSelection(favourites: true, index: target)
    }

    private func openWiki() {
        if let detail, !detail.wiki.isEmpty { actions.openWiki(detail) } else { flash = t("No wiki page for this action") }
    }

    private func onKey(_ press: SwiftUI.KeyPress) -> SwiftUI.KeyPress.Result {
        let key = press.key
        if favouriteMenu != nil && key == .escape {
            favouriteMenu = nil
            return .handled
        }
        let ctrl = !press.modifiers.isDisjoint(with: [.command, .control])
        let alt = press.modifiers.contains(.option)
        let shift = press.modifiers.contains(.shift)
        if isF1(press) {
            // F1 opens the selected setting's wiki page; one without flashes a hint.
            if phase == .commands { openWiki() }
            return .handled
        }
        // Tab accepts the inline completion; Shift+Tab keeps moving the focus.
        if key == .tab && phase == .commands && completion != nil && !ctrl && !alt && !shift {
            complete()
            return .handled
        }
        // Ctrl+B pins or unpins the highlighted action.
        if phase == .commands && ctrl && !alt && !shift && key.character.lowercased() == "b" {
            if let id = SpeedDialModel.selectedActionId(shownSelection, lists.list.actions, favourites) { toggleFavourite(id) }
            return .handled
        }
        // Alt+digit runs that numbered favourite.
        if phase == .commands && alt && !ctrl,
           let id = favourites.getOrNull(SpeedDialModel.favIndexForDigit(digitOf(key))) {
            if let action = lists.byId[id] { activate(action) }
            return .handled
        }
        switch key {
        case .upArrow, .downArrow, .leftArrow, .rightArrow:
            let cursor = shownSelection
            let across = key == .leftArrow || key == .rightArrow
            // In the percent phase the field owns the caret, and in the list its Left and Right.
            if phase == .percent || (across && !cursor.favourites) { return .ignored }
            let arrow: SpeedDialArrow = switch key {
            case .downArrow: .down
            case .upArrow: .up
            case .leftArrow: .left
            default: .right
            }
            selection = SpeedDialModel.nextSelection(cursor, arrow, listSize, phase == .commands ? favourites.count : 0)
            keyed += 1
        case .return, keypadEnter:
            runSelected()
        case .escape:
            if phase != .commands { exitPhase() } else if !query.isEmpty { resetPhaseInput() } else { onDismiss() }
        default:
            return .ignored
        }
        return .handled
    }
}

/// The digit of a digit key, of the row or the keypad (favDigitFromEvent()); null for any other.
private func digitOf(_ key: KeyEquivalent) -> Int? {
    ("0"..."9").contains(key.character) ? key.character.wholeNumberValue : nil
}

/// iOS: SwiftUI names no function key: F1 is AppKit's NSF1FunctionKey, or UIKit's UIKeyCommand.inputF1.
private func isF1(_ press: SwiftUI.KeyPress) -> Bool {
    press.key == KeyEquivalent("\u{F704}") || press.characters == "UIKeyInputF1"
}

/// The keypad's Enter (NSEnterCharacter), which types another character than Return.
private let keypadEnter = KeyEquivalent("\u{3}")

/// The rows the list scrolls to: its top, and each row by its place.
private let listTop = "top"

private func rowId(_ index: Int) -> String { "row:\(index)" }

extension OrcaCatalog {
    /// modeBadge(): the mode an action needs above the user's (_u8L_CONTEXT(..., "Settings Mode")), "" when none.
    fileprivate func modeBadge(_ action: SpeedDialAction, _ userMode: SettingsMode) -> String {
        if !SpeedDialModel.needsModeSwitch(action.mode, userMode) { return "" }
        return switch action.mode {
        case .develop: translate("Developer", context: settingsModeContext)
        case .expert: translate("Expert", context: settingsModeContext)
        case .advanced: translate("Advanced", context: settingsModeContext)
        case .simple: ""
        }
    }
}

/// The context of the settings modes' names.
public let settingsModeContext = "Settings Mode"

/// The search field with its icon, the inline completion and the clear button.
///
/// iOS: in a second phase the back button stands where the icon does (`onBack`),
/// as Android's Back leaves it.
private struct SearchHead: View {
    let query: String
    let placeholder: String
    let clearLabel: String
    let backLabel: String
    let completion: String?
    let numeric: Bool
    let focus: FocusState<Bool>.Binding
    let onQuery: (String) -> Void
    let onClear: () -> Void
    let onComplete: () -> Void
    let onGo: () -> Void
    let onBack: (() -> Void)?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 8) {
            if let onBack {
                OrcaIconButton(.caliPageCaptionPrev, contentDescription: backLabel, onClick: onBack)
            } else {
                OrcaIconView(.search, tint: colors.textSide, size: 18)
            }
            OrcaTextField(
                query,
                onValueChange: onQuery,
                trailing: {
                    // The ghost of the inline completion, which a tap (or Tab) takes.
                    if let completion {
                        Button(action: onComplete) {
                            Text(completion)
                                .foregroundStyle(colors.textSide)
                                .font(theme.typography.body12)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .frame(maxHeight: .infinity)
                        }
                        .buttonStyle(.orcaPlain)
                    }
                    if !query.isEmpty {
                        Button(action: onClear) {
                            OrcaIconView(.cross, tint: colors.textSide, size: 12)
                                .frame(width: theme.dimensions.parameterControlHeight, height: theme.dimensions.parameterControlHeight)
                        }
                        .buttonStyle(.orcaPlain)
                        .accessibilityLabel(clearLabel)
                    }
                },
                hint: placeholder
            )
            .searchKeyboard(numeric: numeric)
            .submitLabel(.go)
            .onSubmit {
                onGo()
                // The field keeps the focus, as Android's does: a second phase, or a percentage that is none, is typed on.
                focus.wrappedValue = true
            }
            .focused(focus)
            // A keyboard that is up keeps its kind: the percentage's field is another one.
            .id(numeric)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

extension View {
    /// KeyboardOptions(keyboardType = Decimal or Text, autoCorrectEnabled = false).
    ///
    /// iOS: the keyboard of numbers and punctuation, as the one of decimals has no Go key.
    @ViewBuilder
    fileprivate func searchKeyboard(numeric: Bool) -> some View {
        #if os(iOS)
        if numeric {
            orcaNumberKeyboard(.numbersAndPunctuation)
        } else {
            autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        #else
        autocorrectionDisabled()
        #endif
    }
}

/// The numbered favourites (the pinned quick-bar), each with its slot's badge.
private struct FavouriteBar: View {
    let favourites: [String]
    let byId: LinkedHashMap<String, SpeedDialAction>
    let selected: Int?
    let userMode: SettingsMode
    let menu: String?
    let label: (SpeedDialAction) -> String
    let slotLabel: (String) -> String
    let onRun: (Int, SpeedDialAction) -> Void
    let onMenu: (Int, String) -> Void
    let onDismissMenu: () -> Void
    let menuItems: (String) -> [OrcaMenuElement]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(favourites, id: \.self) { id in
                    if let action = byId[id], let index = favourites.firstIndex(of: id) {
                        let slot = SpeedDialModel.favSlotForIndex(index)
                        FavouriteTile(
                            action: action,
                            slot: slot,
                            selected: selected == index,
                            badged: SpeedDialModel.needsModeSwitch(action.mode, userMode),
                            label: label(action) + (slot.map { ", " + slotLabel($0) } ?? ""),
                            onClick: { onRun(index, action) },
                            onLongClick: { onMenu(index, id) }
                        )
                        .accessibilityActions { OrcaMenuContent(menuItems(id)) }
                        .orcaContextMenu(expanded: menu == id, position: .zero, onDismissRequest: onDismissMenu) { menuItems(id) }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
}

private struct FavouriteTile: View {
    let action: SpeedDialAction
    let slot: String?
    let selected: Bool
    let badged: Bool
    let label: String
    let onClick: () -> Void
    let onLongClick: () -> Void
    @State private var pressed = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        TileIcon(icon: action.icon, size: 22)
            .frame(width: favTile, height: favTile)
            .overlay(alignment: .topTrailing) {
                if let slot {
                    Text(slot)
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body9)
                        .padding(.horizontal, 3)
                        .background(colors.textSide.opacity(0.18), in: RoundedRectangle(cornerRadius: 3, style: .circular))
                        .padding(2)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if badged {
                    Circle()
                        .fill(colors.warning)
                        .frame(width: 5, height: 5)
                        .padding(3)
                }
            }
            .background(selected ? colors.accentSelected : colors.buttonBackground, in: theme.shapes.compact)
            .contentShape(Rectangle())
            .indication(in: theme.shapes.compact, pressed: pressed)
            .onTapGesture(perform: onClick)
            .onLongPressGesture(perform: onLongClick, onPressingChanged: { pressed = $0 })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, onClick)
    }
}

/// An action's row: its tile, its eyebrow over its name, the mode it needs, and its bookmark.
private struct ActionRow: View {
    let action: SpeedDialAction
    let match: SpeedDialMatch?
    let selected: Bool
    let pinned: Bool
    let badge: String
    let label: String
    let pinLabel: String
    let onClick: () -> Void
    let onLongClick: () -> Void
    let onPin: () -> Void
    @State private var pressed = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                TileIcon(icon: action.icon, size: 18)
                    .frame(width: tileSize, height: tileSize)
                    .background(colors.buttonBackground, in: theme.shapes.control)
                texts
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 12)
            .padding(.vertical, 4)
            .padding(.trailing, 10)
            .frame(minHeight: theme.dimensions.minimumTouchTarget)
            .contentShape(Rectangle())
            .indication(pressed: pressed)
            .onTapGesture(perform: onClick)
            .onLongPressGesture(perform: onLongClick, onPressingChanged: { pressed = $0 })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, onClick)
            Button(action: onPin) {
                Bookmark(filled: pinned, color: pinned ? colors.accent : colors.textSide)
                    .frame(width: theme.dimensions.minimumTouchTarget, height: theme.dimensions.minimumTouchTarget)
            }
            .buttonStyle(.orcaPlain)
            .accessibilityLabel(pinLabel)
        }
        .padding(.trailing, 4)
        .background(selected ? colors.accentSelected : Color.clear)
    }

    private var texts: some View {
        let colors = theme.colors
        let eyebrow = SpeedDialModel.actionEyebrow(action)
        let eyebrowRanges = match.flatMap { $0.ranges[$0.useEyebrowGroup ? .group : .source] }
        let titleRanges = match?.ranges[.title]
        let breadcrumb = SpeedDialModel.englishBreadcrumb(action, match)
        let hint = SpeedDialModel.englishHint(action, match, titleRanges != nil || eyebrowRanges != nil)
        return VStack(alignment: .leading, spacing: 0) {
            if !eyebrow.isEmpty || breadcrumb != nil {
                HStack(alignment: .center, spacing: 6) {
                    Text(marked(eyebrow, eyebrowRanges, colors.warning))
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body10)
                        .lineLimit(1)
                    if let breadcrumb {
                        BreadcrumbHint(hint: breadcrumb)
                            .layoutPriority(1)
                    }
                }
            }
            HStack(alignment: .center, spacing: 6) {
                Text(marked(action.title, titleRanges, colors.warning))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .lineLimit(1)
                if let hint {
                    Text(marked(hint.text, hint.ranges, colors.warning))
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body11)
                        .lineLimit(1)
                }
                if !badge.isEmpty {
                    Text(badge)
                        .foregroundStyle(colors.warning)
                        .font(theme.typography.body10)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 4)
                        .background(colors.warning.opacity(markAlpha), in: RoundedRectangle(cornerRadius: 3, style: .circular))
                }
            }
        }
    }
}

/// The English breadcrumb a row matched through, beside the translated one.
private struct BreadcrumbHint: View {
    let hint: SpeedDialHint
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(marked(hint.text, hint.ranges, theme.colors.warning))
            .foregroundStyle(theme.colors.textSide)
            .font(theme.typography.body10)
            .lineLimit(1)
    }
}

/// A page of "Go to tab...": its title, and the English one it matched through.
private struct TabRow: View {
    let title: String
    let hint: SpeedDialHint?
    let selected: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .lineLimit(1)
                if let hint {
                    Text(marked(hint.text, hint.ranges, colors.warning))
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body11)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
            .background(selected ? colors.accentSelected : Color.clear)
        }
        .buttonStyle(.orcaPlain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The list's placeholder (renderEmpty()); with `onClick`, a tap does what Enter does.
private struct EmptyMessage: View {
    let text: String
    var onClick: (() -> Void)?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let message = Text(text)
            .foregroundStyle(onClick != nil ? theme.colors.accent : theme.colors.textSide)
            .font(theme.typography.body13)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 64)
        if let onClick {
            Button(action: onClick) { message }
                .buttonStyle(.orcaPlain)
        } else {
            message
        }
    }
}

/// renderDetail(): the description while expanded, the wiki link, and the arrow that expands or collapses every description.
private struct Detail: View {
    let action: SpeedDialAction
    let expanded: Bool
    let wikiLabel: String
    let toggleLabel: String
    let onWiki: () -> Void
    let onToggle: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let hasDesc = !action.desc.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
                .padding(.top, 4)
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if hasDesc && expanded {
                        Text(action.desc)
                            .foregroundStyle(colors.textSide)
                            .font(theme.typography.body12)
                            .lineLimit(descLines)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // The wiki link belongs to the expanded detail; an action with a wiki alone always shows it.
                    if !action.wiki.isEmpty && (!hasDesc || expanded) {
                        Button(action: onWiki) {
                            Text(wikiLabel)
                                .foregroundStyle(colors.accent)
                                .font(theme.typography.body12)
                                .padding(.vertical, 6)
                                .frame(minHeight: 32)
                        }
                        .buttonStyle(.orcaPlain)
                        .accessibilityAddTraits(.isLink)
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if hasDesc {
                    Button(action: onToggle) {
                        OrcaIconView(.dropDown, tint: colors.textSide, size: 14)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                            .frame(width: theme.dimensions.minimumTouchTarget, height: theme.dimensions.minimumTouchTarget)
                    }
                    .buttonStyle(.orcaPlain)
                    .accessibilityLabel(toggleLabel)
                }
            }
            .padding(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 4))
        }
    }
}

/// fillTile(): the action's own pictogram, or the placeholder (action_default.svg).
private struct TileIcon: View {
    let icon: String
    let size: CGFloat

    var body: some View {
        if let image = OrcaIcon.image(icon.isEmpty ? defaultIcon : icon) ?? OrcaIcon.image(defaultIcon) {
            OrcaIconView(image: image, size: size)
        }
    }
}

/// pinSvg(): a bookmark, outlined when unpinned and filled when saved to favourites.
private struct Bookmark: View {
    let filled: Bool
    let color: Color

    var body: some View {
        BookmarkShape()
            .fill(filled ? color : Color.clear)
            .stroke(color, style: StrokeStyle(lineWidth: 1.7 * bookmarkSize / 24, lineJoin: .round))
            .frame(width: bookmarkSize, height: bookmarkSize)
    }
}

private struct BookmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 24
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit) }
        var path = Path()
        path.move(to: at(6, 3.5))
        path.addQuadCurve(to: at(7.5, 2), control: at(6, 2))
        path.addLine(to: at(16.5, 2))
        path.addQuadCurve(to: at(18, 3.5), control: at(18, 2))
        path.addLine(to: at(18, 21))
        path.addLine(to: at(12, 16.8))
        path.addLine(to: at(6, 21))
        path.closeSubpath()
        return path
    }
}

private let bookmarkSize: CGFloat = 16

/// markedText(): the text with the matched ranges marked as the page's <mark> is, in `warning`.
private func marked(_ text: String, _ ranges: [ClosedRange<Int>]?, _ warning: Color) -> AttributedString {
    guard let ranges, !ranges.isEmpty else { return AttributedString(text) }
    var mark = AttributeContainer()
    mark.foregroundColor = warning
    mark.backgroundColor = warning.opacity(markAlpha)
    let length = text.utf16.count
    let spans = ranges.compactMap { range -> TextSpan? in
        let start = min(max(range.lowerBound, 0), length)
        let end = min(max(range.upperBound + 1, start), length)
        return end > start ? TextSpan(start..<end, mark) : nil
    }
    return annotatedString(text, spans)
}

/// DEFAULT_ICON: the placeholder of an action without a pictogram.
private let defaultIcon = "action_default"

/// flashHint()'s 2.5 seconds.
private let flashDuration = Duration.milliseconds(2_500)

/// PHASE_CLICK_GRACE_MS
private let phaseClickGrace = Duration.milliseconds(500)

/// The page's highlight: --plugin-status-warn-bg over --plugin-status-warn.
private let markAlpha = 0.22

/// The description's lines before it is cut, so the list keeps its room.
private let descLines = 6

/// The dial's height, about kPopupMaxHeight's rows and a footer, on a touch screen's rows.
private let maxHeight: CGFloat = 640
private let tileSize: CGFloat = 32
private let favTile: CGFloat = 44
