// Port of :core:ui settings/SettingsSearchSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// OrcaSlicer's settings search (Search::SearchDialog): what the user types is
/// matched against every setting of the process, filament and printer tabs, and
/// the best matches come first. Choosing one opens the setting on its tab, as
/// the desktop app's jump-to-option does.
///
/// `mode` keeps the settings the tabs show in that mode, and `loadCatalog` asks
/// the engine for the settings once the sheet opens. The search button of a tab
/// ("Search in preset", Plater::search(false, m_type)) finds the settings of
/// its `kind` alone, and without a query lists only them.
///
/// A phone shows it as a sheet; a larger window drops it down from the search
/// button of `anchor`, as SearchDialog pops up under the sidebar's search, 41 em
/// wide (POPUP_WIDTH), or shows it as a dialog of that width without one.
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, the results filling it below the field; on a larger window iOS's
/// popover from the search button of `anchor`, at least 410 points wide, or
/// without one a dialog in its middle, the results up to 420 points high. A
/// swipe down, or a tap beside it, is `onDismiss`.
public struct SettingsSearchSheet: ViewModifier {
    let isPresented: Bool
    let mode: SettingsMode
    let loadCatalog: @MainActor () async -> SearchCatalogOutcome
    let onChoose: (SearchOption) -> Void
    let onDismiss: () -> Void
    let kind: PresetKind?
    let anchor: OrcaPickerAnchor?

    public init(
        isPresented: Bool,
        mode: SettingsMode,
        loadCatalog: @escaping @MainActor () async -> SearchCatalogOutcome,
        onChoose: @escaping (SearchOption) -> Void,
        onDismiss: @escaping () -> Void,
        kind: PresetKind? = nil,
        anchor: OrcaPickerAnchor? = nil
    ) {
        self.isPresented = isPresented
        self.mode = mode
        self.loadCatalog = loadCatalog
        self.onChoose = onChoose
        self.onDismiss = onDismiss
        self.kind = kind
        self.anchor = anchor
    }

    public func body(content: Content) -> some View {
        content.orcaPickerSheet(isPresented: isPresented, anchor: anchor, onDismissRequest: onDismiss, minPopupWidth: searchPopupWidth) {
            SettingsSearchContent(mode: mode, loadCatalog: loadCatalog, onChoose: onChoose, kind: kind)
        }
    }
}

extension View {
    /// SettingsSearchSheet while `isPresented`.
    public func settingsSearchSheet(
        isPresented: Bool,
        mode: SettingsMode,
        loadCatalog: @escaping @MainActor () async -> SearchCatalogOutcome,
        onChoose: @escaping (SearchOption) -> Void,
        onDismiss: @escaping () -> Void,
        kind: PresetKind? = nil,
        anchor: OrcaPickerAnchor? = nil
    ) -> some View {
        modifier(SettingsSearchSheet(isPresented: isPresented, mode: mode, loadCatalog: loadCatalog, onChoose: onChoose, onDismiss: onDismiss, kind: kind, anchor: anchor))
    }
}

private struct SettingsSearchContent: View {
    let mode: SettingsMode
    let loadCatalog: @MainActor () async -> SearchCatalogOutcome
    let onChoose: (SearchOption) -> Void
    let kind: PresetKind?
    @State private var query = ""
    @State private var options: [SearchOption]?
    @State private var problem: String?
    // The texts are translated with the catalogue the app holds, which the
    // search matches the query against.
    @Environment(\.orcaCatalog) private var texts
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let catalog = options
        let results = catalog.map { SettingsSearch.search(query, $0, mode, { texts.format($0) }) } ?? []
        VStack(alignment: .leading, spacing: 0) {
            OrcaTextField(query, onValueChange: { query = $0 }, enabled: catalog != nil)
                .submitLabel(.search)
                .onSubmit {}
                .autocorrectionDisabled()
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            if let problem {
                Text(problem)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
                    .padding(.horizontal, 16)
            }
            if catalog == nil && problem == nil {
                ProgressView()
                    .tint(colors.accent)
                    .padding(16)
            } else if results.isEmpty {
                Text(CoreUIStrings.settingsSearchEmpty)
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body13)
                    .padding(16)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(results, id: \.key) { result in
                            SearchResultRow(result: result) { onChoose(result.option) }
                        }
                    }
                }
                .sheetListHeight(max: 420)
            }
        }
        .task {
            switch await loadCatalog() {
            case .success(let outcome): options = outcome.options.filter { kind == nil || $0.kind == kind }
            case .failure(let outcome): problem = outcome.message
            }
        }
    }
}

extension SearchResult {
    /// The key of its row: the tab and the setting.
    fileprivate var key: String { "\(option.kind):\(option.id)" }
}

/// One found setting: its "Group : Label", with the matched characters marked, over the page it is on.
private struct SearchResultRow: View {
    let result: SearchResult
    let onClick: () -> Void
    @Environment(\.orcaCatalog) private var texts
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        // Body14 in bold is Head14.
        var match = AttributeContainer()
        match.font = theme.typography.head14
        match.foregroundColor = colors.accent
        let length = result.text.utf16.count
        // mark_string() of Search.cpp marks the characters the query matched.
        let spans = result.matches.filter { (0..<length).contains($0) }.map { TextSpan($0..<$0 + 1, match) }
        return Button(action: onClick) {
            VStack(alignment: .leading, spacing: 0) {
                Text(annotatedString(result.text, spans))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                Text(texts.translate(result.option.kind.tabTitle) + SettingsSearch.separator + texts.format(result.option.page))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body12)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
    }
}

/// SearchDialog's POPUP_WIDTH: 41 em.
private let searchPopupWidth: CGFloat = 410
