// Port of :core:ui plate/DailyTips.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Observation
import SwiftUI

/// HintDatabase's place among the hints, which lasts as long as the app: the
/// panel opens on a random hint (init_random_hint_id()), every slice that
/// begins draws another one (update_slicing_notif_dailytips()), and its arrows
/// step through them in the file's order.
@MainActor
public enum DailyTips {
    /// mutableIntStateOf(-1): the views that read it follow it.
    private static let place = HintPlace()

    public static func current(_ count: Int) -> Int {
        if count == 0 { return -1 }
        if !(0..<count).contains(place.index) { place.index = Int.random(in: 0..<count) }
        return place.index
    }

    /// HintDataNavigation::Random
    public static func random(_ count: Int) {
        if count > 0 { place.index = Int.random(in: 0..<count) }
    }

    public static func next(_ count: Int) {
        if count > 0 { place.index = current(count) < count - 1 ? place.index + 1 : 0 }
    }

    public static func previous(_ count: Int) {
        if count > 0 { place.index = current(count) > 0 ? place.index - 1 : count - 1 }
    }
}

@MainActor
@Observable
private final class HintPlace {
    var index = -1
}

/// DailyTipsPanel under the slicing progress (can_expand): collapsed, "Daily
/// Tips" with its arrow; expanded (`expanded`, show_hints), the hint — its
/// headline marked, its <b> parts marked, and "For more information, please
/// check out Wiki" with its link — over "Collapse", the hint's number of all
/// and the arrows to the previous and the next.
public struct DailyTipsPanel: View {
    private let expanded: Bool
    private let onExpand: (Bool) -> Void
    @State private var hints: [OrcaHint] = OrcaHintsFile.loaded ?? []
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(expanded: Bool, onExpand: @escaping (Bool) -> Void) {
        self.expanded = expanded
        self.onExpand = onExpand
    }

    public var body: some View {
        let colors = theme.colors
        // Without hints it draws nothing, while it reads them.
        VStack(alignment: .leading, spacing: 0) {
            if !hints.isEmpty {
                if expanded, let hint = hints.getOrNull(DailyTips.current(hints.count)) {
                    HintText(hint)
                }
                HStack(alignment: .center, spacing: 0) {
                    Button { onExpand(!expanded) } label: {
                        HStack(alignment: .center, spacing: 0) {
                            if expanded {
                                Text(catalog.translate("Collapse"))
                                    .foregroundStyle(colors.textSide)
                                    .font(theme.typography.body13)
                            } else {
                                // Body13 in bold is Head13.
                                Text(catalog.translate("Daily Tips"))
                                    .foregroundStyle(colors.onCanvasPanel)
                                    .font(theme.typography.head13)
                            }
                            OrcaIconView(expanded ? .notificationCollapse : .notificationExpand, size: 16)
                                .padding(.leading, 4)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.clickable)
                    if expanded {
                        Text("\(DailyTips.current(hints.count) + 1)/\(hints.count)")
                            .foregroundStyle(colors.onCanvasPanel)
                            .font(theme.typography.body13)
                        Arrow(.notificationArrowLeft) { DailyTips.previous(hints.count) }
                        Arrow(.notificationArrowRight) { DailyTips.next(hints.count) }
                    }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: hints.isEmpty ? 0 : .infinity, alignment: .leading)
        .task { hints = await OrcaHintsFile.load() }
    }
}

/// DailyTipsWindow of Help's "Show Tip of the Day": "Daily Tips" over the
/// hint the panel is on (retrieve_data_from_hint_database(Curr)), its number
/// of all and the arrows; a sheet on a phone, and on a larger window a dialog
/// in the middle as DailyTipsWindow::render() centres its window over the
/// canvas, its panel 400 wide with 25 of padding at each side.
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, on a larger window a dialog 450 points wide in its middle, as
/// tall as the hint; a swipe down, or a tap beside the dialog, is `onDismiss`.
public struct DailyTipsWindow: ViewModifier {
    let isPresented: Bool
    let onDismiss: () -> Void

    public init(isPresented: Bool, onDismiss: @escaping () -> Void) {
        self.isPresented = isPresented
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: tipsWindowWidth) {
            DailyTipsWindowContent()
        }
    }
}

extension View {
    /// DailyTipsWindow while `isPresented`.
    public func dailyTipsWindow(isPresented: Bool, onDismiss: @escaping () -> Void) -> some View {
        modifier(DailyTipsWindow(isPresented: isPresented, onDismiss: onDismiss))
    }
}

private struct DailyTipsWindowContent: View {
    @State private var hints: [OrcaHint] = OrcaHintsFile.loaded ?? []
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Daily Tips"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.bottom, 12)
            if let hint = hints.getOrNull(DailyTips.current(hints.count)) {
                HintText(hint, textColor: colors.text)
            }
            if !hints.isEmpty {
                HStack(alignment: .center, spacing: 0) {
                    Spacer(minLength: 0)
                    Text("\(DailyTips.current(hints.count) + 1)/\(hints.count)")
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body13)
                    Arrow(.notificationArrowLeft) { DailyTips.previous(hints.count) }
                    Arrow(.notificationArrowRight) { DailyTips.next(hints.count) }
                }
                .padding(.top, 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .task { hints = await OrcaHintsFile.load() }
    }
}

/// DailyTipsDataRenderer::render_text()
private struct HintText: View {
    let hint: OrcaHint
    /// The text's colour; nil for the theme's onCanvasPanel.
    let textColor: Color?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(_ hint: OrcaHint, textColor: Color? = nil) {
        self.hint = hint
        self.textColor = textColor
    }

    var body: some View {
        let colors = theme.colors
        let textColor = textColor ?? colors.onCanvasPanel
        let text = OrcaHints.mainText(catalog.translate(hint.text))
        let title = text.substringBefore("\n")
        let body = text.substringAfter("\n", missingDelimiterValue: "")
        Text(marked(title, colors.accent, whole: true))
            .foregroundStyle(textColor)
            .font(theme.typography.head13)
        if !body.isEmpty {
            Text(marked(body, colors.accent))
                .foregroundStyle(textColor)
                .font(theme.typography.body13)
                .padding(.top, 2)
        }
        if !hint.documentationLink.isEmpty {
            let line = catalog.translate("For more information, please check out our Wiki")
            let wiki = catalog.translate("Wiki")
            // The line up to "Wiki", whole where the translation has no "Wiki" in it,
            // and "Wiki" as its link, which wraps with the line.
            Text(linked(line.substringBefore(wiki), wiki, hint.documentationLink, colors.accent))
                .foregroundStyle(textColor)
                .font(theme.typography.body13)
                .padding(.top, 4)
        }
    }
}

/// The text before the link and the link, in the accent colour and
/// underlined, which opens `url` in the browser.
private func linked(_ before: String, _ text: String, _ url: String, _ color: Color) -> AttributedString {
    var link = AttributedString(text)
    link.link = URL(string: url)
    link.foregroundColor = color
    link.underlineStyle = .single
    return AttributedString(before) + link
}

/// The colour markers the hints' <b> marks become; `whole` marks all of it, as the headline is.
private func marked(_ text: String, _ color: Color, whole: Bool = false) -> AttributedString {
    if whole {
        var all = AttributedString(text.replacingOccurrences(of: "<b>", with: "").replacingOccurrences(of: "</b>", with: ""))
        all.foregroundColor = color
        return all
    }
    var result = AttributedString()
    var rest = text
    while !rest.isEmpty {
        let start = rest.indexOf("<b>")
        if start < 0 {
            result += AttributedString(rest)
            break
        }
        result += AttributedString(rest.substring(0, start))
        let after = rest.substring(start).indexOf("</b>")
        let end = after < 0 ? -1 : start + after
        var inner = AttributedString(end < 0 ? rest.substring(start + 3) : rest.substring(start + 3, end))
        inner.foregroundColor = color
        result += inner
        rest = end < 0 ? "" : rest.substring(end + 4)
    }
    return result
}

private struct Arrow: View {
    let icon: OrcaIconName
    let onClick: () -> Void

    init(_ icon: OrcaIconName, onClick: @escaping () -> Void) {
        self.icon = icon
        self.onClick = onClick
    }

    var body: some View {
        Button(action: onClick) {
            OrcaIconView(icon, size: 20)
                .padding(4)
        }
        .buttonStyle(.iconClickable)
        .padding(.leading, 8)
    }
}

/// DailyTipsWindow::render(): the panel's 400 and the window's padding of 25 at each side.
private let tipsWindowWidth: CGFloat = 450
